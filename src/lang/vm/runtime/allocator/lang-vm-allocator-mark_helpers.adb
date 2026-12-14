with Ada.Unchecked_Deallocation;
with Interfaces.C;
with System;

package body Lang.VM.Allocator.Mark_Helpers is

   procedure Free_Marks_Of is new Ada.Unchecked_Deallocation (Mark_Array, Mark_Access);
   procedure Free_Pool is new Ada.Unchecked_Deallocation (Pool_Type, Pool_Access);

   procedure Free_Marks (A : in out Mark_Access) is
   begin
      Free_Marks_Of (A);
   end Free_Marks;

   function Claim_C (A : System.Address) return Interfaces.C.int;
   pragma Import (C, Claim_C, "vektor_mark_test_and_set");

   function Claim (M : Mark_Access; I : Natural) return Boolean is
     (Interfaces.C."/=" (Claim_C (M.all (I)'Address), 0));

   protected body Pool_Type is

      procedure Init (Markers : Positive) is
      begin
         if Store = null then
            Store := new Index_Array (1 .. 1024);
         end if;
         Pending   := 0;
         Idle      := 0;
         Markers_N := Markers;
         Stopped   := 0;
         Scans_Sum := 0;
         Done      := False;
         Broken    := False;
      end Init;

      procedure Put (Items : Index_Array; N : Natural) is
      begin
         if Pending + N > Store'Last then
            declare
               Bigger : constant Index_Array_Access := new Index_Array (1 .. 2 * (Pending + N));
            begin
               Bigger (1 .. Pending) := Store (1 .. Pending);
               Free_Index (Store);
               Store := Bigger;
            end;
         end if;
         for I in 1 .. N loop
            Pending := Pending + 1;
            Store (Pending) := Items (Items'First + I - 1);
         end loop;
      end Put;

      procedure Going_Idle is
      begin
         Idle := Idle + 1;
         if Idle = Markers_N and then Pending = 0 then
            Done := True;
         end if;
      end Going_Idle;

      entry Take (Batch : out Index_Array; N : out Natural; Finished : out Boolean)
        when Pending > 0 or else Done is
      begin
         if Pending = 0 then
            N := 0;
            Finished := True;
         else
            N := Natural'Min (Batch'Length, Pending);
            for I in 1 .. N loop
               Batch (Batch'First + I - 1) := Store (Pending - N + I);
            end loop;
            Pending := Pending - N;
            Idle := Idle - 1;
            Finished := False;
         end if;
      end Take;

      procedure Stop (Scans : Natural) is
      begin
         Stopped := Stopped + 1;
         Scans_Sum := Scans_Sum + Scans;
      end Stop;

      procedure Fail is
      begin
         Broken := True;
      end Fail;

      entry Wait_Stopped when Stopped >= Markers_N - 1 is
      begin
         null;
      end Wait_Stopped;

      function Total_Scans return Natural is (Scans_Sum);
      function Failed return Boolean is (Broken);

      procedure Release is
      begin
         Free_Index (Store);
      end Release;

   end Pool_Type;

   procedure Begin_Job (C : in out Context_Type; P : Process_Access;
                        Str_Marks, Obj_Marks, Box_Marks, VT_Marks : Mark_Access;
                        Helpers : Natural) is
   begin
      C.P := P;
      C.Str_Marks := Str_Marks;
      C.Obj_Marks := Obj_Marks;
      C.Box_Marks := Box_Marks;
      C.VT_Marks  := VT_Marks;
      C.Helpers   := Helpers;
      if Helpers > 0 then
         C.Pool := new Pool_Type;
         C.Pool.Init (Helpers + 1);
      else
         C.Pool := null;
      end if;
   end Begin_Job;

   procedure End_Job (C : in out Context_Type) is
   begin
      if C.Pool /= null then
         C.Pool.Release;
         Free_Pool (C.Pool);
      end if;
   end End_Job;

   procedure Init_Stack (St : in out Stack_Rec) is
   begin
      St.Items := new Index_Array (1 .. Local_Cap);
      St.Top := 0;
      St.Scans := 0;
   end Init_Stack;

   procedure Free_Stack (St : in out Stack_Rec) is
   begin
      Free_Index (St.Items);
   end Free_Stack;

   procedure Push (C : Context_Type; St : in out Stack_Rec; S : Natural) is
   begin
      if St.Top = St.Items'Last then
         if C.Helpers = 0 then
            declare
               Bigger : constant Index_Array_Access := new Index_Array (1 .. 2 * St.Items'Last);
            begin
               Bigger (1 .. St.Top) := St.Items (1 .. St.Top);
               Free_Index (St.Items);
               St.Items := Bigger;
            end;
         else
            declare
               Tmp : Index_Array (1 .. Batch_Cap);
            begin
               for I in 1 .. Batch_Cap loop
                  Tmp (I) := St.Items (St.Top - Batch_Cap + I);
               end loop;
               C.Pool.Put (Tmp, Batch_Cap);
               St.Top := St.Top - Batch_Cap;
            end;
         end if;
      end if;
      St.Top := St.Top + 1;
      St.Items (St.Top) := S;
   end Push;

   procedure Share (C : Context_Type; St : in out Stack_Rec) is
      Tmp : Index_Array (1 .. Batch_Cap);
      N   : Natural;
   begin
      while St.Top > 0 loop
         N := Natural'Min (Batch_Cap, St.Top);
         for I in 1 .. N loop
            Tmp (I) := St.Items (St.Top - N + I);
         end loop;
         C.Pool.Put (Tmp, N);
         St.Top := St.Top - N;
      end loop;
   end Share;

   function Must_Trace (P : Process_Access; S : Natural) return Boolean is
      E : constant access Obj_Entry := Obj_At (P, S);
   begin
      return P.Major_GC or else E.Remembered or else E.Gen + 1 >= P.GC_Generation;
   end Must_Trace;

   function Leaf_Traced (P : Process_Access; Gen : Natural) return Boolean is
     (P.Major_GC or else Gen + 1 >= P.GC_Generation);

   procedure Mark_Remembered (C : Context_Type; Own : in out Stack_Rec) is
      P : constant Process_Access := C.P;
      S : Natural;
   begin
      for K in 1 .. P.Remembered_N loop
         S := P.Remembered_List (K);
         if Obj_At (P, S).In_Use and then Obj_At (P, S).Remembered and then Claim (C.Obj_Marks, S) then
            Push (C, Own, S);
         end if;
      end loop;
   end Mark_Remembered;

   procedure Mark_To (C : Context_Type; W : TW; St : in out Stack_Rec) is
      P : constant Process_Access := C.P;
      S : Natural;
   begin
      if Is_Box (W) then
         S := Box_Slot (P, W);
         if S > 0 and then Leaf_Traced (P, Box_At (P, S).Gen) then
            declare Ignored : constant Boolean := Claim (C.Box_Marks, S); begin null; end;
         end if;
         return;
      end if;
      if not Is_Heap_Pointer (W) then
         return;
      end if;
      S := Str_Slot (P, W);
      if S > 0 then
         if Leaf_Traced (P, Str_At (P, S).Gen) then
            declare Ignored : constant Boolean := Claim (C.Str_Marks, S); begin null; end;
         end if;
      else
         S := Obj_Slot (P, W);
         if S > 0 then
            if not Must_Trace (P, S) then
               return;
            end if;
            if Claim (C.Obj_Marks, S) then
               Push (C, St, S);
            end if;
         else
            S := Box_Slot (P, W);
            if S > 0 and then Leaf_Traced (P, Box_At (P, S).Gen) then
               declare Ignored : constant Boolean := Claim (C.Box_Marks, S); begin null; end;
            end if;
         end if;
      end if;
   end Mark_To;

   procedure Pin_All (C : Context_Type; Own : in out Stack_Rec) is
      P : constant Process_Access := C.P;
   begin
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use and then Obj_At (P, I).Pinned and then Claim (C.Obj_Marks, I) then
            Push (C, Own, I);
         end if;
      end loop;
      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use and then Str_At (P, I).Pinned then
            declare Ignored : constant Boolean := Claim (C.Str_Marks, I); begin null; end;
         end if;
      end loop;
   end Pin_All;

   procedure Mark_Root (C : Context_Type; Own : in out Stack_Rec; W : TW) is
   begin
      Mark_To (C, W, Own);
   end Mark_Root;

   procedure Drain (C : Context_Type; St : in out Stack_Rec) is
      P        : constant Process_Access := C.P;
      S        : Natural;
      Batch    : Index_Array (1 .. Batch_Cap);
      N        : Natural;
      Finished : Boolean;
   begin
      loop
         while St.Top > 0 loop
            S := St.Items (St.Top);
            St.Top := St.Top - 1;
            St.Scans := St.Scans + 1;
            for I in 1 .. Obj_At (P, S).Count loop
               Mark_To (C, Obj_At (P, S).Fields (I), St);
            end loop;
            if Obj_At (P, S).Count >= 2 and then Is_Small_Int (Obj_At (P, S).Fields (2)) then
               declare
                  VIdx : constant Natural := Natural (Unbox_Small_Int (Obj_At (P, S).Fields (2)));
               begin
                  if VIdx >= 1 and then VIdx <= P.VT_Cap and then VT_At (P, VIdx).In_Use then
                     declare Ignored : constant Boolean := Claim (C.VT_Marks, VIdx); begin null; end;
                  end if;
               end;
            end if;
         end loop;
         exit when C.Helpers = 0;
         C.Pool.Going_Idle;
         C.Pool.Take (Batch, N, Finished);
         exit when Finished;
         for I in 1 .. N loop
            Push (C, St, Batch (I));
         end loop;
      end loop;
   end Drain;

   task type Helper is
      entry Start (C : Context_Type);
   end Helper;
   type Helper_Access is access Helper;

   task body Helper is
      St  : Stack_Rec;
      Job : Context_Type;
   begin
      Init_Stack (St);
      loop
         select
            accept Start (C : Context_Type) do
               Job := C;
            end Start;
            St.Top := 0;
            St.Scans := 0;
            begin
               Drain (Job, St);
               Job.Pool.Stop (St.Scans);
            exception
               when others =>
                  Job.Pool.Fail;
                  Job.Pool.Stop (0);
            end;
         or
            terminate;
         end select;
      end loop;
   end Helper;

   type Helper_Row is array (1 .. Max_Helpers) of Helper_Access;
   Rows : array (Worker_Index) of Helper_Row := (others => (others => null));

   procedure Run_Job (C : in out Context_Type; Own : in out Stack_Rec;
                      Worker : Positive; Scans : out Natural) is
   begin
      if C.Helpers = 0 then
         Drain (C, Own);
         Scans := Own.Scans;
         return;
      end if;
      Share (C, Own);
      for H in 1 .. C.Helpers loop
         if Rows (Worker_Index (Worker)) (H) = null then
            Rows (Worker_Index (Worker)) (H) := new Helper;
         end if;
         Rows (Worker_Index (Worker)) (H).Start (C);
      end loop;
      Drain (C, Own);
      C.Pool.Wait_Stopped;
      if C.Pool.Failed then
         raise Program_Error with "parallel marking: a helper failed";
      end if;
      Scans := Own.Scans + C.Pool.Total_Scans;
   end Run_Job;

end Lang.VM.Allocator.Mark_Helpers;
