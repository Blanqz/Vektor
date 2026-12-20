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
         Refs_Sum  := 0;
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

      procedure Stop (Scans, Refs : Natural) is
      begin
         Stopped := Stopped + 1;
         Scans_Sum := Scans_Sum + Scans;
         Refs_Sum := Refs_Sum + Refs;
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
      function Total_Refs return Natural is (Refs_Sum);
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
      St.Refs := 0;
      St.Remembered_Seen := 0;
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

   function Young (P : Process_Access; Gen : Natural) return Boolean is
     (Gen + P.Young_K >= P.GC_Generation);

   function Must_Trace (P : Process_Access; S : Natural) return Boolean is
      E : constant access Obj_Entry := Obj_At (P, S);
   begin
      return P.Major_GC or else E.Remembered or else Young (P, E.Gen);
   end Must_Trace;

   procedure Mark_Remembered (C : Context_Type; Own : in out Stack_Rec) is
      P : constant Process_Access := C.P;
      S : Natural;
   begin
      Own.Remembered_Seen := Own.Remembered_Seen + P.Remembered_N;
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
         if S > 0 and then (P.Major_GC or else Young (P, Box_At (P, S).Gen)) then
            declare Ignored : constant Boolean := Claim (C.Box_Marks, S); begin null; end;
         end if;
         return;
      end if;
      if not Is_Heap_Pointer (W) then
         return;
      end if;
      S := Str_Slot (P, W);
      if S > 0 then
         if P.Major_GC or else Young (P, Str_At (P, S).Gen) then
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
            if S > 0 and then (P.Major_GC or else Young (P, Box_At (P, S).Gen)) then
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
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use and then Box_At (P, I).Pinned then
            declare Ignored : constant Boolean := Claim (C.Box_Marks, I); begin null; end;
         end if;
      end loop;
   end Pin_All;

   procedure Mark_Root (C : Context_Type; Own : in out Stack_Rec; W : TW) is
   begin
      Mark_To (C, W, Own);
   end Mark_Root;

   procedure Drain (C : in out Context_Type; St : in out Stack_Rec) is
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
            St.Refs := St.Refs + Obj_At (P, S).Count;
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
            St.Refs := 0;
            begin
               Drain (Job, St);
               Job.Pool.Stop (St.Scans, St.Refs);
            exception
               when others =>
                  Job.Pool.Fail;
                  Job.Pool.Stop (0, 0);
            end;
         or
            terminate;
         end select;
      end loop;
   end Helper;

   type Helper_Row is array (1 .. Max_Helpers) of Helper_Access;
   Rows : array (Worker_Index) of Helper_Row := (others => (others => null));

   procedure Run_Job (C : in out Context_Type; Own : in out Stack_Rec;
                      Worker : Positive; Scans, Refs : out Natural) is
   begin
      if C.Helpers = 0 then
         Drain (C, Own);
         Scans := Own.Scans;
         Refs := Own.Refs;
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
      Refs := Own.Refs + C.Pool.Total_Refs;
    end Run_Job;

    procedure Free_Stack (St : in out Stack_Rec_Access) is
    begin
       if St /= null then
          Free_Index (St.Items);
       end if;
    end Free_Stack;

    procedure Concurrent_Yield (C : in out Context_Type; Own : in out Stack_Rec;
                                Quantum : Natural; More : out Boolean) is
       Steps : Natural := 0;
    begin
       if C.Helpers = 0 then
          while Own.Top > 0 and then Steps < Quantum loop
             Drain (C, Own);
             Steps := Steps + 1;
          end loop;
          More := Own.Top > 0;
          return;
       end if;
       if C.Pool /= null then
          declare
             Batch : Index_Array (1 .. Batch_Cap);
             N : Natural;
             Finished : Boolean;
          begin
             C.Pool.Going_Idle;
             C.Pool.Take (Batch, N, Finished);
             if not Finished and then N > 0 then
                for I in 1 .. N loop
                   Push (C, Own, Batch (I));
                end loop;
                while Own.Top > 0 and then Steps < Quantum loop
                   Drain (C, Own);
                   Steps := Steps + 1;
                end loop;
             end if;
             More := (not Finished) or else Own.Top > 0;
          end;
       else
          More := False;
       end if;
     end Concurrent_Yield;


   protected body Concurrent_Mark_Manager is

      procedure Init (Workers : Positive) is
      begin
         if Work_Store = null then
            Work_Store := new Index_Array (1 .. 1024);
         end if;
         Work_Pend   := 0;
         Workers_N   := Workers;
         Workers_Done := 0;
         Roots_Done  := False;
         Marking_Done := False;
      end Init;

      procedure Push_Work (Item : Natural) is
      begin
         if Work_Pend >= Work_Store'Last then
            declare
               Bigger : constant Index_Array_Access := new Index_Array (1 .. 2 * Work_Store'Last);
            begin
               Bigger (1 .. Work_Pend) := Work_Store (1 .. Work_Pend);
               Free_Index (Work_Store);
               Work_Store := Bigger;
            end;
         end if;
         Work_Pend := Work_Pend + 1;
         Work_Store (Work_Pend) := Item;
      end Push_Work;

      procedure Pop_Work (Item : out Natural; Found : out Boolean) is
      begin
         if Work_Pend = 0 then
            if Marking_Done then
               Found := False;
            else
               Found := True;  
            end if;
         else
            Item := Work_Store (Work_Pend);
            Work_Pend := Work_Pend - 1;
            Found := True;
         end if;
      end Pop_Work;

      procedure Set_Roots_Complete is
      begin
         Roots_Done := True;
      end Set_Roots_Complete;

      function Roots_Complete return Boolean is (Roots_Done);

      procedure Set_Marking_Complete is
      begin
         Marking_Done := True;
      end Set_Marking_Complete;

      function Marking_Complete return Boolean is (Marking_Done);

      procedure Wait_For_Completion is
      begin
         null;
      end Wait_For_Completion;

      function Work_Available return Boolean is (Work_Pend > 0);

   end Concurrent_Mark_Manager;

   task body Concurrent_Marker is
      Mgr_Ref : Concurrent_Mark_Manager_Access;
      Ctx : Context_Type;
      Own : Stack_Rec;
      Str_Marks : Mark_Access := new Mark_Array'(0 => 0);
      Obj_Marks : Mark_Access := new Mark_Array'(0 => 0);
      Box_Marks : Mark_Access := new Mark_Array'(0 => 0);
      VT_Marks  : Mark_Access := new Mark_Array'(0 => 0);
   begin
      accept Start (Mgr : Concurrent_Mark_Manager_Access; P : Process_Access) do
         Mgr_Ref := Mgr;
         Ctx.P := P;
      end Start;

      Ctx.Str_Marks := Str_Marks;
      Ctx.Obj_Marks := Obj_Marks;
      Ctx.Box_Marks := Box_Marks;
      Ctx.VT_Marks  := VT_Marks;
      Ctx.Pool      := null;
      Ctx.Helpers   := 0;
      Init_Stack (Own);

       loop
          declare
             Item : Natural;
             Got  : Boolean;
          begin
             Mgr_Ref.Pop_Work (Item, Got);
             if Got then
                if Ctx.P /= null then
                   declare
                      S : Natural;
                   begin
                      if Claim (Ctx.Obj_Marks, Item) then
                         Push (Ctx, Own, Item);

                         while Own.Top > 0 loop
                            S := Own.Items (Own.Top);
                            Own.Top := Own.Top - 1;
                            Own.Scans := Own.Scans + 1;
                            if S > 0 and then S <= Ctx.P.Obj_Cap and then Obj_At (Ctx.P, S).In_Use then
                               Own.Refs := Own.Refs + Obj_At (Ctx.P, S).Count;
                               for I in 1 .. Obj_At (Ctx.P, S).Count loop
                                  Mark_To (Ctx, Obj_At (Ctx.P, S).Fields (I), Own);
                               end loop;
                            end if;
                         end loop;
                      end if;
                   end;
                end if;
             else
                exit when Mgr_Ref.Marking_Complete and then not Mgr_Ref.Work_Available;
                delay 0.005; 
             end if;
          end;
       end loop;

       Free_Stack (Own);
    end Concurrent_Marker;

   procedure Spawn_Concurrent_Markers (Mgr : Concurrent_Mark_Manager_Access;
                                       P   : Process_Access;
                                       Workers : Positive;
                                       Markers : out Marker_Addrs_Access) is
   begin
      Markers := new Marker_Addrs;
      Markers.Count := Workers;
      for I in 1 .. Workers loop
         declare
            New_Marker : Concurrent_Marker_Access := new Concurrent_Marker;
         begin
            Markers.Addrs (I) := New_Marker;
            New_Marker.all.Start (Mgr, P);
         end;
      end loop;
   end Spawn_Concurrent_Markers;

   procedure Shutdown_Concurrent_Markers (Markers : Marker_Addrs_Access) is
   begin
      if Markers /= null then
         for I in 1 .. Markers.Count loop
            if Markers.Addrs (I) /= null then
               abort Markers.Addrs (I).all;
            end if;
         end loop;
      end if;
   end Shutdown_Concurrent_Markers;

end Lang.VM.Allocator.Mark_Helpers;
