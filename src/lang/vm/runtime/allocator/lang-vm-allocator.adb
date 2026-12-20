with Ada.Text_IO; use Ada.Text_IO;
with Ada.Unchecked_Deallocation;
with Ada.Unchecked_Conversion;
with Ada.Real_Time;
with Lang.VM.Machine;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Lang.VM.Text;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Interfaces; use Interfaces;
use type Lang.VM.Machine.Machine;
use Lang.VM.Machine;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;
with Lang.VM.IR; use Lang.VM.IR;
with Lang.VM.Box_Header; use Lang.VM.Box_Header;
with System; use System;
with Lang.VM.Allocator.Mark_Helpers;

package body Lang.VM.Allocator is

   procedure Collect (M : in out Lang.VM.Machine.Machine; Only : Lang.VM.Machine.Process_Access) is separate;

    procedure Maybe_GC_At_Safepoint (M : in out Lang.VM.Machine.Machine; P : Process_Access) is

    begin
       if P.GC_Pending then
          P.GC_Pending := False;
          Collect (M, P);
       end if;
    end Maybe_GC_At_Safepoint;


   procedure Compact_Strings (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   procedure Compact_Heap (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   procedure Destroy_Heap (P : Process_Access) is separate;

   procedure Resize_Free (Free : in out Index_Array_Access; Top : Natural; New_Cap : Natural) is separate;

   procedure Grow_Str (P : Process_Access) is separate;

   procedure Grow_Obj (P : Process_Access) is separate;

   procedure Grow_VT (P : Process_Access) is separate;

   procedure Grow_Box (P : Process_Access) is separate;

   procedure Init_Heap (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   function Alloc_Str (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   function Alloc_Large_Buffer (P : Process_Access) return Natural is separate;

   procedure Retain_Large_Buffer (P : Process_Access; Id : Natural) is separate;

   procedure Release_Large_Buffer (P : Process_Access; Id : Natural) is separate;

   procedure Promote_To_Large (P : Process_Access; Slot : Natural) is separate;

   function Text_Of (P : Process_Access; Slot : Natural) return Lang.VM.Text.Handle is separate;

   function Alloc_Obj (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   function Alloc_VT (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   function Alloc_Box (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   procedure Evacuate_Regions (M : in out Lang.VM.Machine.Machine; P : Process_Access) is
   begin
      Compact_Heap (M, P);
   end Evacuate_Regions;

   procedure Pin_Str (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Str_Cap then
         Str_At (P, Index).Pinned := True;
         P.Pinned_Str_Count := P.Pinned_Str_Count + 1;
      end if;
   end Pin_Str;

   procedure Unpin_Str (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Str_Cap and then Str_At (P, Index).Pinned then
         Str_At (P, Index).Pinned := False;
         if P.Pinned_Str_Count > 0 then P.Pinned_Str_Count := P.Pinned_Str_Count - 1; end if;
      end if;
   end Unpin_Str;

   procedure Pin_Obj (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Obj_Cap then
         Obj_At (P, Index).Pinned := True;
         P.Pinned_Obj_Count := P.Pinned_Obj_Count + 1;
      end if;
   end Pin_Obj;

   procedure Unpin_Obj (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Obj_Cap and then Obj_At (P, Index).Pinned then
         Obj_At (P, Index).Pinned := False;
         if P.Pinned_Obj_Count > 0 then P.Pinned_Obj_Count := P.Pinned_Obj_Count - 1; end if;
      end if;
   end Unpin_Obj;

   procedure Pin_Box (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Box_Cap then
         Box_At (P, Index).Pinned := True;
         P.Pinned_Box_Count := P.Pinned_Box_Count + 1;
      end if;
   end Pin_Box;

   procedure Unpin_Box (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Box_Cap and then Box_At (P, Index).Pinned then
         Box_At (P, Index).Pinned := False;
         if P.Pinned_Box_Count > 0 then P.Pinned_Box_Count := P.Pinned_Box_Count - 1; end if;
      end if;
   end Unpin_Box;

   function Alloc_Handle (P : Process_Access; Target : TW) return Natural is
      Cap : Natural;
      Slot : Natural;
   begin
      if P.Handle_Table = null then
         P.Handle_Table := new Handle_Array (1 .. 16);
         P.Handle_Cap := 16;
      end if;
      for I in 1 .. P.Handle_Cap loop
         if not P.Handle_Table (I).In_Use then
            P.Handle_Table (I).Target := Target;
            P.Handle_Table (I).Epoch := P.GC_Generation;
            P.Handle_Table (I).RefCount := 1;
            P.Handle_Table (I).In_Use := True;
            if I > P.Handle_Top then P.Handle_Top := I; end if;
            return I;
         end if;
      end loop;
      Cap := P.Handle_Cap * 2;
      declare
         New_T : Handle_Array_Access := new Handle_Array (1 .. Cap);
      begin
         New_T (1 .. P.Handle_Cap) := P.Handle_Table (1 .. P.Handle_Cap);
         P.Handle_Table := New_T;
         P.Handle_Cap := Cap;
      end;
      Slot := P.Handle_Cap / 2 + 1;
      P.Handle_Table (Slot).Target := Target;
      P.Handle_Table (Slot).Epoch := P.GC_Generation;
      P.Handle_Table (Slot).RefCount := 1;
      P.Handle_Table (Slot).In_Use := True;
      if Slot > P.Handle_Top then P.Handle_Top := Slot; end if;
      return Slot;
   end Alloc_Handle;

    function Deref_Handle (P : Process_Access; Handle : Natural) return TW is
    begin
       if Handle < 1 or else Handle > P.Handle_Cap or else P.Handle_Table = null
         or else not P.Handle_Table (Handle).In_Use
       then
          return Lang.VM.Tagged_Word.Make_Small_Int (0);
       end if;
       return P.Handle_Table (Handle).Target;
    end Deref_Handle;

    function Young_Ref (P : Process_Access; W : TW) return Boolean is
       S : Natural;
    begin
       if Is_Box (W) then
          S := Box_Slot (P, W);
          return S > 0 and then Box_At (P, S).Gen + P.Young_K >= P.GC_Generation;
       elsif not Is_Heap_Pointer (W) then
          return False;
       end if;
       S := Str_Slot (P, W);
       if S > 0 then
          return Str_At (P, S).Gen + P.Young_K >= P.GC_Generation;
       end if;
       S := Obj_Slot (P, W);
       if S > 0 then
          return Obj_At (P, S).Gen + P.Young_K >= P.GC_Generation;
       end if;
       S := Box_Slot (P, W);
       return S > 0 and then Box_At (P, S).Gen + P.Young_K >= P.GC_Generation;
    end Young_Ref;

    function Qualifies (P : Process_Access; E : access Obj_Entry) return Boolean is
    begin
       for I in 1 .. E.Count loop
          if Young_Ref (P, E.Fields (I)) then
             return True;
          end if;
       end loop;
       return False;
    end Qualifies;

    procedure Remember_Append (P : Process_Access; O : Natural) is
    begin
       if P.Remembered_List = null then
          P.Remembered_List := new Index_Array (1 .. 64);
       elsif P.Remembered_N = P.Remembered_List'Last then
          declare
             Bigger : constant Index_Array_Access := new Index_Array (1 .. 2 * P.Remembered_List'Last);
          begin
             Bigger (1 .. P.Remembered_N) := P.Remembered_List (1 .. P.Remembered_N);
             Free_Index (P.Remembered_List);
             P.Remembered_List := Bigger;
          end;
       end if;
       P.Remembered_N := P.Remembered_N + 1;
       P.Remembered_List (P.Remembered_N) := O;
    end Remember_Append;


    procedure Release_Handle (P : Process_Access; Handle : Natural) is
   begin
      if Handle >= 1 and then Handle <= P.Handle_Cap and then P.Handle_Table /= null
        and then P.Handle_Table (Handle).In_Use
      then
         if P.Handle_Table (Handle).RefCount > 1 then
            P.Handle_Table (Handle).RefCount := P.Handle_Table (Handle).RefCount - 1;
         else
            P.Handle_Table (Handle).In_Use := False;
            P.Handle_Table (Handle).Target := Lang.VM.Tagged_Word.Make_Small_Int (0);
         end if;
      end if;
   end Release_Handle;

   procedure Rebuild_Remembered (P : Process_Access) is
      Keep : Natural := 0;
      S    : Natural;
   begin
      if P.Major_GC then
         P.Remembered_N := 0;
         for I in 1 .. P.Obj_Cap loop
            if Obj_At (P, I).In_Use then
               if Qualifies (P, Obj_At (P, I)) then
                  Obj_At (P, I).Remembered := True;
                  Remember_Append (P, I);
               else
                  Obj_At (P, I).Remembered := False;
               end if;
            else
               Obj_At (P, I).Remembered := False;
               end if;
         end loop;
      else
         for K in 1 .. P.Remembered_N loop
            S := P.Remembered_List (K);
            if Obj_At (P, S).In_Use and then Obj_At (P, S).Remembered
              and then Qualifies (P, Obj_At (P, S))
            then
               Keep := Keep + 1;
               P.Remembered_List (Keep) := S;
            else
               Obj_At (P, S).Remembered := False;
            end if;
         end loop;
         P.Remembered_N := Keep;
      end if;
end Rebuild_Remembered;

    procedure Write_Barrier (P : Process_Access; O : Natural; Field : Natural; Old_Value : TW) is
       S : Natural;
       From_R, To_R : Lang.VM.Gc_Policy.Region_Id;
    begin
       if P.Shadow_Barrier_Active then
          P.Shadow_Barrier_Slot   := O;
          P.Shadow_Barrier_Field  := Field;
          P.Shadow_Barrier_Old    := Old_Value;
          if Is_Box (Old_Value) or else Is_Heap_Pointer (Old_Value) then
             P.Shadow_Barrier_Hits := P.Shadow_Barrier_Hits + 1;
          else
             P.Shadow_Barrier_Misses := P.Shadow_Barrier_Misses + 1;
          end if;
          return;
        end if;

        if P.Regions (2).Active then
           From_R := Region_Of (P, O, 1);   
           if Is_Box (Old_Value) then
              S := Box_Slot (P, Old_Value);
              if S > 0 and then Box_At (P, S).In_Use then
                 To_R := Region_Of (P, S, 2);
                 if To_R /= 0 and then To_R /= From_R then
                    Remember_Region_Ref (P, From_R, To_R);
                 end if;
                 if Box_At (P, S).Gen + P.Young_K >= P.GC_Generation then
                    if O > 0 and then O <= P.Obj_Cap and then Obj_At (P, O).In_Use then
                       if not Obj_At (P, O).Remembered then
                          Obj_At (P, O).Remembered := True;
                          Remember_Append (P, O);
                       end if;
                    end if;
                 end if;
              end if;
           elsif Is_Heap_Pointer (Old_Value) then
              S := Str_Slot (P, Old_Value);
              if S > 0 and then Str_At (P, S).In_Use then
                 To_R := Region_Of (P, S, 0);
                 if To_R /= 0 and then To_R /= From_R then
                    Remember_Region_Ref (P, From_R, To_R);
                 end if;
                 if Str_At (P, S).Gen + P.Young_K >= P.GC_Generation then
                    if O > 0 and then O <= P.Obj_Cap and then Obj_At (P, O).In_Use then
                       if not Obj_At (P, O).Remembered then
                          Obj_At (P, O).Remembered := True;
                          Remember_Append (P, O);
                       end if;
                    end if;
                 end if;
              end if;
              S := Obj_Slot (P, Old_Value);
              if S > 0 and then Obj_At (P, S).In_Use then
                 To_R := Region_Of (P, S, 1);
                 if To_R /= 0 and then To_R /= From_R then
                    Remember_Region_Ref (P, From_R, To_R);
                 end if;
                 if Obj_At (P, S).Gen + P.Young_K >= P.GC_Generation then
                    if O > 0 and then O <= P.Obj_Cap and then Obj_At (P, O).In_Use then
                       if not Obj_At (P, O).Remembered then
                          Obj_At (P, O).Remembered := True;
                          Remember_Append (P, O);
                       end if;
                    end if;
                 end if;
              end if;
           end if;
        end if;
    end Write_Barrier;

   procedure Reach
     (P : Process_Access;
      Str_R, Obj_R, Box_R : Audit_Flags_Access;
      Obj_Order : in out Audit_Index_Access;
      Count : out Natural;
      Dangling : out Natural)
   is
      Top : Natural := 0;

      procedure Push (S : Natural) is
      begin
         Top := Top + 1;
         Obj_Order (Top) := S;
      end Push;

      procedure Visit (W : TW) is
         S : Natural;
      begin
         if Is_Box (W) then
            S := Box_Slot (P, W);
            if S > 0 and then not Box_R (S) then
               Box_R (S) := True;
               if not Box_At (P, S).In_Use then
                  Dangling := Dangling + 1;
               end if;
            end if;
            return;
         end if;
         if not Is_Heap_Pointer (W) then
            return;
         end if;
         S := Str_Slot (P, W);
         if S > 0 then
            if not Str_R (S) then
               Str_R (S) := True;
               if not Str_At (P, S).In_Use then
                  Dangling := Dangling + 1;
               end if;
            end if;
            return;
         end if;
         S := Obj_Slot (P, W);
         if S > 0 then
            if not Obj_R (S) then
               Obj_R (S) := True;
               if not Obj_At (P, S).In_Use then
                  Dangling := Dangling + 1;
               else
                  Push (S);
               end if;
            end if;
            return;
         end if;
         S := Box_Slot (P, W);
         if S > 0 and then not Box_R (S) then
            Box_R (S) := True;
            if not Box_At (P, S).In_Use then
               Dangling := Dangling + 1;
            end if;
         end if;
      end Visit;

      I : Natural := 1;
   begin
      Dangling := 0;
      Visit (P.Result);
      if P.Status /= Proc_Dead then
         for F in 1 .. P.Depth loop
            for R in 0 .. P.Frames (F).Reg_Count - 1 loop
               Visit (P.Stack (P.Frames (F).Base + R));
            end loop;
         end loop;
      end if;
      if P.Handle_Table /= null then
         for H in 1 .. P.Handle_Top loop
            if P.Handle_Table (H).In_Use then
               Visit (P.Handle_Table (H).Target);
            end if;
         end loop;
      end if;
      while I <= Top loop
         declare
            S : constant Natural := Obj_Order (I);
         begin
            for F in 1 .. Obj_At (P, S).Count loop
               Visit (Obj_At (P, S).Fields (F));
            end loop;
            if Obj_At (P, S).Count >= 2 and then Is_Small_Int (Obj_At (P, S).Fields (2)) then
               declare
                  V : constant Integer := Integer (Unbox_Small_Int (Obj_At (P, S).Fields (2)));
               begin
                  if V >= 1 and then V <= P.VT_Cap and then not VT_At (P, V).In_Use then
                     Dangling := Dangling + 1;
                  end if;
               end;
            end if;
         end;
         I := I + 1;
      end loop;
      Count := Top;
   end Reach;

   procedure Free_Audit_Flags is new Ada.Unchecked_Deallocation (Audit_Flags, Audit_Flags_Access);
   procedure Free_Audit_Fields is new Ada.Unchecked_Deallocation (Audit_Fields, Audit_Fields_Access);
   procedure Free_Audit_Index is new Ada.Unchecked_Deallocation (Audit_Index, Audit_Index_Access);

   procedure Snapshot (M : in out Lang.VM.Machine.Machine; P : Process_Access; S : out Heap_Snapshot) is
      pragma Unreferenced (M);
      Str_R : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Str_Cap => False);
      Obj_R : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Obj_Cap => False);
      Box_R : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Box_Cap => False);
      Order : Audit_Index_Access := new Audit_Index'(1 .. P.Obj_Cap + 1 => 0);
      Count, Dangling : Natural;
   begin
      Reach (P, Str_R, Obj_R, Box_R, Order, Count, Dangling);
      Free_Audit_Index (Order);
      S.Str_R := Str_R;
      S.Obj_R := Obj_R;
      S.Box_R := Box_R;
      S.Obj_F := new Audit_Fields'(0 .. P.Obj_Cap => null);
      for I in 1 .. P.Obj_Cap loop
         if Obj_R (I) then
            S.Obj_F (I) := Obj_At (P, I).Fields;
         end if;
      end loop;
   end Snapshot;

   procedure Free_Snapshot (S : in out Heap_Snapshot) is
   begin
      Free_Audit_Flags (S.Str_R);
      Free_Audit_Flags (S.Obj_R);
      Free_Audit_Flags (S.Box_R);
      Free_Audit_Fields (S.Obj_F);
   end Free_Snapshot;

   procedure Audit (M : in out Lang.VM.Machine.Machine; P : Process_Access; S : Heap_Snapshot;
                    Violations, Floating : out Natural)
   is
      pragma Unreferenced (M);
      Str_R : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Str_Cap => False);
      Obj_R : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Obj_Cap => False);
      Box_R : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Box_Cap => False);
      Order : Audit_Index_Access := new Audit_Index'(1 .. P.Obj_Cap + 1 => 0);
      Count, Dangling : Natural;
      In_List : constant Audit_Flags_Access := new Audit_Flags'(0 .. P.Obj_Cap => False);
      Reach_Objs, Reach_Strs, Reach_Boxes, In_Use_Total : Natural := 0;
      Missing_Rem : Natural := 0;

      function Young_Next (Gen : Natural) return Boolean is (Gen + P.Young_K > P.GC_Generation);

      function Refers_Young (W : TW) return Boolean is
         S2 : Natural;
      begin
         if Is_Box (W) then
            S2 := Box_Slot (P, W);
            return S2 > 0 and then Young_Next (Box_At (P, S2).Gen);
         elsif not Is_Heap_Pointer (W) then
            return False;
         end if;
         S2 := Str_Slot (P, W);
         if S2 > 0 then
            return Young_Next (Str_At (P, S2).Gen);
         end if;
         S2 := Obj_Slot (P, W);
         if S2 > 0 then
            return Young_Next (Obj_At (P, S2).Gen);
         end if;
         S2 := Box_Slot (P, W);
         return S2 > 0 and then Young_Next (Box_At (P, S2).Gen);
      end Refers_Young;
   begin
      Violations := 0;
      Reach (P, Str_R, Obj_R, Box_R, Order, Count, Dangling);
      Violations := Violations + Dangling;

      for I in 1 .. P.Obj_Cap loop
         if S.Obj_R /= null and then I <= S.Obj_R'Last and then S.Obj_R (I) then
            if not Obj_At (P, I).In_Use or else Obj_At (P, I).Fields /= S.Obj_F (I) then
               Violations := Violations + 1;
            end if;
         end if;
      end loop;
      for I in 1 .. P.Str_Cap loop
         if S.Str_R /= null and then I <= S.Str_R'Last and then S.Str_R (I) and then not Str_At (P, I).In_Use then
            Violations := Violations + 1;
         end if;
      end loop;
      for I in 1 .. P.Box_Cap loop
         if S.Box_R /= null and then I <= S.Box_R'Last and then S.Box_R (I) and then not Box_At (P, I).In_Use then
            Violations := Violations + 1;
         end if;
      end loop;

      if P.Remembered_List /= null then
         for K in 1 .. P.Remembered_N loop
            if P.Remembered_List (K) <= P.Obj_Cap then
               In_List (P.Remembered_List (K)) := True;
            end if;
         end loop;
      end if;
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use and then not Young_Next (Obj_At (P, I).Gen) then
            for F in 1 .. Obj_At (P, I).Count loop
               if Refers_Young (Obj_At (P, I).Fields (F)) then
                  if not (Obj_At (P, I).Remembered and then In_List (I)) then
                     Missing_Rem := Missing_Rem + 1;
                  end if;
                  exit;
               end if;
            end loop;
         end if;
      end loop;
      Violations := Violations + Missing_Rem;

      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then
            In_Use_Total := In_Use_Total + 1;
            if Obj_R (I) then Reach_Objs := Reach_Objs + 1; end if;
         end if;
      end loop;
      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use then
            In_Use_Total := In_Use_Total + 1;
            if Str_R (I) then Reach_Strs := Reach_Strs + 1; end if;
         end if;
      end loop;
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use then
            In_Use_Total := In_Use_Total + 1;
            if Box_R (I) then Reach_Boxes := Reach_Boxes + 1; end if;
         end if;
      end loop;
      Floating := In_Use_Total - (Reach_Objs + Reach_Strs + Reach_Boxes);

       Free_Audit_Index (Order);
    end Audit;

    procedure Check_Concurrent_Yield (M : in out Lang.VM.Machine.Machine; P : Process_Access) is
       Pol : constant Lang.VM.Gc_Policy.Params := M.Shared.Policy.Current;
       function To_Mgr_Access is new Ada.Unchecked_Conversion (System.Address, Mark_Helpers.Concurrent_Mark_Manager_Access);
    begin
       if Pol.Strategy = Lang.VM.Gc_Policy.Strat_Concurrent and then P.Concurrent_Marking then
          P.Concurrent_Allocs_Since_Yield := P.Concurrent_Allocs_Since_Yield + 1;
          if P.Concurrent_Allocs_Since_Yield >= Pol.Concurrent_Quantum then
             P.Concurrent_Allocs_Since_Yield := 0;
             if P.Concurrent_Mgr /= System.Null_Address then
                declare
                   Mgr : constant Mark_Helpers.Concurrent_Mark_Manager_Access :=
                     To_Mgr_Access (P.Concurrent_Mgr);
                begin
                   if Mgr.Marking_Complete then
                      P.Concurrent_Marking := False;
                      P.Force_Major := True;
                   end if;
                end;
             end if;
          end if;
       end if;
    end Check_Concurrent_Yield;

    procedure Init_Regions (P : Process_Access; Count : Natural := 1) is
       Obj_Per_Region : Natural;
       Str_Per_Region : Natural;
       Box_Per_Region : Natural;
       Region_Count : Natural := Count;
    begin
       if Region_Count > Lang.VM.Gc_Policy.Max_Regions then
          Region_Count := Lang.VM.Gc_Policy.Max_Regions;
       end if;
       if Region_Count < 1 then
          Region_Count := 1;
       end if;
       Obj_Per_Region := P.Obj_Cap / Region_Count;
       Str_Per_Region := P.Str_Cap / Region_Count;
       Box_Per_Region := P.Box_Cap / Region_Count;
       for I in 1 .. Region_Count loop
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Id := Lang.VM.Gc_Policy.Region_Id (I);
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Active := True;
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Obj_Start := (I - 1) * Obj_Per_Region + 1;
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Obj_End := (if I = Region_Count then P.Obj_Cap else I * Obj_Per_Region);
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Str_Start := (I - 1) * Str_Per_Region + 1;
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Str_End := (if I = Region_Count then P.Str_Cap else I * Str_Per_Region);
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Box_Start := (I - 1) * Box_Per_Region + 1;
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Box_End := (if I = Region_Count then P.Box_Cap else I * Box_Per_Region);
          P.Regions (Lang.VM.Gc_Policy.Region_Id (I)).Remembered_List := Gc_Policy.Region_Vectors.Empty_Vector;
       end loop;
       P.Region_Next := Lang.VM.Gc_Policy.Region_Id (Region_Count + 1);
    end Init_Regions;

    function Region_Of (P : Process_Access; Slot : Natural; Kind : Natural) return Lang.VM.Gc_Policy.Region_Id is
       use Lang.VM.Gc_Policy;
    begin
       for R in Region_Id loop
          if not P.Regions (R).Active then
             exit;
          end if;
          case Kind is
             when 0 =>  -- string
                if Slot >= P.Regions (R).Str_Start and then Slot <= P.Regions (R).Str_End then
                   return R;
                end if;
             when 1 =>  -- object
                if Slot >= P.Regions (R).Obj_Start and then Slot <= P.Regions (R).Obj_End then
                   return R;
                end if;
             when 2 =>  -- box
                if Slot >= P.Regions (R).Box_Start and then Slot <= P.Regions (R).Box_End then
                   return R;
                end if;
             when others => null;
          end case;
       end loop;
       return 0;
    end Region_Of;

    procedure Remember_Region_Ref (P : Process_Access; From_Region, To_Region : Lang.VM.Gc_Policy.Region_Id) is
       use Lang.VM.Gc_Policy;
       Vec : Gc_Policy.Region_Vectors.Vector;
    begin
       if From_Region = To_Region or else From_Region = 0 or else To_Region = 0 then
          return;
       end if;
       Vec := P.Regions (To_Region).Remembered_List;
       for I in Vec.First_Index .. Vec.Last_Index loop
          if Vec.Element (I) = From_Region then
             return; 
          end if;
       end loop;
       Vec.Append (From_Region);
       P.Regions (To_Region).Remembered_List := Vec;
       P.Regions (To_Region).Remembered_From := P.Regions (To_Region).Remembered_From + 1;
    end Remember_Region_Ref;

    procedure Rebuild_Region_Remembered (P : Process_Access) is
       use Lang.VM.Gc_Policy;
    begin
       for R in Region_Id loop
          if not P.Regions (R).Active then
             exit;
          end if;
          P.Regions (R).Remembered_List := Gc_Policy.Region_Vectors.Empty_Vector;
          P.Regions (R).Remembered_From := 0;
       end loop;
       for R in Region_Id loop
          if not P.Regions (R).Active then
             exit;
          end if;
          for I in P.Regions (R).Obj_Start .. P.Regions (R).Obj_End loop
             if Obj_At (P, I).In_Use then
                for F in 1 .. Obj_At (P, I).Count loop
                   declare
                      W : constant TW := Obj_At (P, I).Fields (F);
                      To_R : Region_Id;
                   begin
                      To_R := Region_Of (P, Obj_Slot (P, W), 1);
                      if To_R /= 0 and then To_R /= R then
                         Remember_Region_Ref (P, R, To_R);
                      else
                         To_R := Region_Of (P, Str_Slot (P, W), 0);
                         if To_R /= 0 and then To_R /= R then
                            Remember_Region_Ref (P, R, To_R);
                         else
                            To_R := Region_Of (P, Box_Slot (P, W), 2);
                            if To_R /= 0 and then To_R /= R then
                               Remember_Region_Ref (P, R, To_R);
                            end if;
                         end if;
                      end if;
                   end;
                end loop;
             end if;
          end loop;
       end loop;
    end Rebuild_Region_Remembered;

    procedure Select_Collection_Set (P : Process_Access; Pol : Lang.VM.Gc_Policy.Params; Selected : out Gc_Policy.Region_Vectors.Vector) is
       use Lang.VM.Gc_Policy;
    begin
       Selected := Gc_Policy.Region_Vectors.Empty_Vector;
       case Pol.Region_Select is
          when 1 =>  -- all regions
             for R in Region_Id loop
                if P.Regions (R).Active then
                   Selected.Append (R);
                else
                   exit;
                end if;
             end loop;
          when 2 =>  -- regions with high fragmentation
             for R in Region_Id loop
                if P.Regions (R).Active then
                   if P.Regions (R).Fragmentation > Pol.Evacuation_Threshold then
                      Selected.Append (R);
                   end if;
                else
                   exit;
                end if;
             end loop;
          when 3 =>  -- Regions with high allocation rate
             for R in Region_Id loop
                if P.Regions (R).Active then
                   if P.Regions (R).Alloc_Rate > (P.Regions (R).Live_Count * 2) then
                      Selected.Append (R);
                   end if;
                else
                   exit;
                end if;
             end loop;
          when 4 =>  -- young regions
             for R in Region_Id loop
                if P.Regions (R).Active then
                   if P.Regions (R).Survival_Rate < 0.1 then
                      Selected.Append (R);
                   end if;
                else
                   exit;
                end if;
             end loop;
          when others =>  
             for R in Region_Id loop
                if P.Regions (R).Active then
                   Selected.Append (R);
                else
                   exit;
                end if;
             end loop;
         end case;
      end Select_Collection_Set;

   function Alloc_Native (M : in out Lang.VM.Machine.Machine; P : Process_Access; Size : Natural) return Interfaces.Unsigned_64 is
      I : Natural;
      Addr_Int : Unsigned_64;
      function Addr_To_U64 is new Ada.Unchecked_Conversion (System.Address, Unsigned_64);
   begin
      pragma Unreferenced (M);
      if P.Native_Pool = null then
         P.Native_Pool := new Native_Allocation_Array;
      end if;
      for I in 1 .. Max_Native_Allocs loop
         if not P.Native_Pool (I).In_Use then
            P.Native_Pool (I).Buf := new Lang.VM.Machine.Native_Buffer (1 .. Size);
            Addr_Int := Addr_To_U64 (P.Native_Pool (I).Buf.all'Address);
            P.Native_Pool (I).Addr := Addr_Int;
            P.Native_Pool (I).Size := Size;
            P.Native_Pool (I).In_Use := True;
            P.Native_Count := P.Native_Count + 1;
            P.Native_Bytes := P.Native_Bytes + Size;
            return Addr_Int;
         end if;
      end loop;
      return 0;
   end Alloc_Native;

   procedure Free_Native (P : Process_Access; Addr : Unsigned_64) is
      I : Natural;
      procedure Free_Native_Buffer is new Ada.Unchecked_Deallocation (Lang.VM.Machine.Native_Buffer, Lang.VM.Machine.Native_Buffer_Access);
   begin
      if P.Native_Pool = null then
         return;
      end if;
      for I in 1 .. Max_Native_Allocs loop
         if P.Native_Pool (I).In_Use and then P.Native_Pool (I).Addr = Addr then
            Free_Native_Buffer (P.Native_Pool (I).Buf);
            P.Native_Pool (I).Buf := null;
            P.Native_Pool (I).Addr := 0;
            P.Native_Pool (I).Size := 0;
            P.Native_Pool (I).In_Use := False;
            P.Native_Count := P.Native_Count - 1;
            P.Native_Bytes := P.Native_Bytes - P.Native_Pool (I).Size;
            return;
         end if;
      end loop;
   end Free_Native;

   function Native_Load (P : Process_Access; Addr : Unsigned_64; Offset : Natural) return Integer_64 is
      pragma Unreferenced (P);
      type Int64_Access is access all Integer_64;
      function Addr_To_Ptr is new Ada.Unchecked_Conversion (Unsigned_64, Int64_Access);
      Ptr : constant Int64_Access := Addr_To_Ptr (Addr + Unsigned_64 (Offset));
   begin
      return Ptr.all;
   end Native_Load;

   procedure Native_Store (P : Process_Access; Addr : Unsigned_64; Offset : Natural; Value : Integer_64) is
      pragma Unreferenced (P);
      type Int64_Access is access all Integer_64;
      function Addr_To_Ptr is new Ada.Unchecked_Conversion (Unsigned_64, Int64_Access);
      Ptr : constant Int64_Access := Addr_To_Ptr (Addr + Unsigned_64 (Offset));
   begin
      Ptr.all := Value;
   end Native_Store;

   procedure Free_Native_All (P : Process_Access) is
      I : Natural;
      procedure Free_Native_Buffer is new Ada.Unchecked_Deallocation (Lang.VM.Machine.Native_Buffer, Lang.VM.Machine.Native_Buffer_Access);
   begin
      if P.Native_Pool = null then
         return;
      end if;
      for I in 1 .. Max_Native_Allocs loop
         if P.Native_Pool (I).In_Use then
            Free_Native_Buffer (P.Native_Pool (I).Buf);
            P.Native_Pool (I).Buf := null;
            P.Native_Pool (I).In_Use := False;
         end if;
      end loop;
      P.Native_Count := 0;
      P.Native_Bytes := 0;
   end Free_Native_All;

   function Native_Bytes_Total (P : Process_Access) return Natural is
   begin
      return P.Native_Bytes;
   end Native_Bytes_Total;

end Lang.VM.Allocator;
