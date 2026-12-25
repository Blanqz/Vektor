with Ada.Real_Time;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Interfaces;
with Lang.VM.Allocator.Mark_Helpers;
with Lang.VM.Text;
with Lang.VM.Vertumnus;
with Lang.VM.Vertumnus.Adaptive_Strategies;
with Lang.VM.Vertumnus.Transition_Manager;
with Lang.VM.Layout_Conversion;
with Lang.VM.Logical_Identity;
with System; use System;
with Ada.Unchecked_Conversion;

with Lang.VM.Allocation_Site;
with Lang.VM.PCMM;
separate (Lang.VM.Allocator)
procedure Collect (M : in out Lang.VM.Machine.Machine; Only : Process_Access) is
   Pol    : constant Lang.VM.Gc_Policy.Params := M.Shared.Policy.Current;
   P      : constant Process_Access := Only;
   Sample : Lang.VM.Gc_Policy.Pass_Sample;
   Snap   : Heap_Snapshot;

   function To_Stack_Access is new Ada.Unchecked_Conversion (System.Address, Mark_Helpers.Stack_Rec_Access);
   function To_Address is new Ada.Unchecked_Conversion (Mark_Helpers.Stack_Rec_Access, System.Address);
   function To_Mgr_Access is new Ada.Unchecked_Conversion (System.Address, Mark_Helpers.Concurrent_Mark_Manager_Access);
   function To_Markers_Access is new Ada.Unchecked_Conversion (System.Address, Mark_Helpers.Marker_Addrs_Access);
   Major  : Boolean;
   Helper_Count : Natural;
   Ctx    : Mark_Helpers.Context_Type;
   Own    : Mark_Helpers.Stack_Rec;
   Scans, Refs : Natural := 0;
   Viol, Floating : Natural := 0;

   Str_Marks : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.Str_Cap => 0);
   Obj_Marks : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.Obj_Cap => 0);
   Box_Marks : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.Box_Cap => 0);
   VT_Marks  : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.VT_Cap => 0);

   Freed, Freed_Bytes, Seen, Survived, Promoted : Natural := 0;
   Live_Total : Natural := 0;
   Pause_T0, Mark_T0 : Ada.Real_Time.Time;
   Mark_Ns, Pause_Ns : Interfaces.Unsigned_64 := 0;

   function Ns (Span : Ada.Real_Time.Time_Span) return Interfaces.Unsigned_64 is
   begin
      return Interfaces.Unsigned_64 (Long_Float (Ada.Real_Time.To_Duration (Span)) * 1.0E9);
   end Ns;

   function Young (Gen : Natural) return Boolean is
      (Gen + P.Young_K >= P.GC_Generation);

   procedure Push_Root_To_Manager (Slot : Natural; Mgr : Mark_Helpers.Concurrent_Mark_Manager_Access) is
   begin
      if Slot > 0 and then Slot <= P.Obj_Cap then
         Mgr.Push_Work (Slot);
      end if;
    end Push_Root_To_Manager;

    procedure Sweep_Str;
    procedure Sweep_Obj;
    procedure Sweep_Box;
    procedure Sweep_VT;
    procedure Rebuild_Free_Lists;

    procedure Complete_Concurrent_Collection is
      Mgr : constant Mark_Helpers.Concurrent_Mark_Manager_Access :=
         To_Mgr_Access (P.Concurrent_Mgr);
      function To_Markers_Access is new Ada.Unchecked_Conversion (System.Address, Mark_Helpers.Marker_Addrs_Access);
      Markers : constant Mark_Helpers.Marker_Addrs_Access :=
         To_Markers_Access (P.Concurrent_Markers);
   begin
      Mgr.Wait_For_Completion;

      Mgr.Set_Marking_Complete;

      Mark_Helpers.Shutdown_Concurrent_Markers (Markers);

      Mark_Helpers.Begin_Job (Ctx, P, Str_Marks, Obj_Marks, Box_Marks, VT_Marks, 0);
      Mark_Helpers.Init_Stack (Own);
      Mark_Helpers.Pin_All (Ctx, Own);
      Mark_Helpers.Mark_Root (Ctx, Own, P.Result);
    if P.Status /= Proc_Dead then
       for F in 1 .. P.Depth loop
          if not Major and then F < P.Min_Dirty_Depth
            and then not P.Frames (F).Held_Young_Last_GC then
             null;  -- if frame was not written since last GC and holds no young pointers then we don't collect
          else
             for I in 0 .. P.Frames (F).Reg_Count - 1 loop
                declare
                   W0 : constant TW := P.Stack (P.Frames (F).Base + I);
                begin
                   if Is_Box (W0) or else Is_Heap_Pointer (W0) then
                      Mark_Helpers.Mark_Root (Ctx, Own, W0);
                   end if;
                   if not Major then
                      if Is_Box (W0) then
                         declare
                            S : constant Natural := Box_Slot (P, W0);
                         begin
                            if S > 0 and then Young (Box_At (P, S).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            end if;
                         end;
                      elsif Is_Heap_Pointer (W0) then
                         declare
                            Ss : constant Natural := Str_Slot (P, W0);
                            Oo : constant Natural := Obj_Slot (P, W0);
                         begin
                            if Ss > 0 and then Young (Str_At (P, Ss).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            elsif Oo > 0 and then Young (Obj_At (P, Oo).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            end if;
                         end;
                      end if;
                   end if;
                end;
             end loop;
          end if;
       end loop;
    end if;
      if P.Handle_Table /= null then
         for H in 1 .. P.Handle_Top loop
            if P.Handle_Table (H).In_Use then
               Mark_Helpers.Mark_Root (Ctx, Own, P.Handle_Table (H).Target);
            end if;
         end loop;
      end if;

      Mark_Helpers.Mark_Remembered (Ctx, Own);
      Sample.Remembered_Scanned := Own.Remembered_Seen;

      Mark_Helpers.Drain (Ctx, Own);
      Scans := Own.Scans;
      Refs := Own.Refs;

      Mark_Helpers.Free_Stack (Own);
      Mark_Helpers.End_Job (Ctx);
      Mark_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Mark_T0));
      Sample.Objects_Scanned := Scans;
      Sample.Refs_Scanned := Refs;

      Sweep_Str;
      Sweep_Obj;
      Sweep_Box;
      Sweep_VT;
      Rebuild_Free_Lists;

      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use then Live_Total := Live_Total + 1; end if;
      end loop;
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then Live_Total := Live_Total + 1; end if;
      end loop;
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use then Live_Total := Live_Total + 1; end if;
      end loop;

      P.Live_After := Live_Total;
      P.Live_After_Major := Live_Total;
      P.Live_Hint := Live_Total;
      P.Minors_Since_Major := 0;
      P.Allocs_Since_Major := 0;

      Rebuild_Remembered (P);

      Pause_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Pause_T0));

      Mark_Helpers.Free_Marks (Str_Marks);
      Mark_Helpers.Free_Marks (Obj_Marks);
      Mark_Helpers.Free_Marks (Box_Marks);
      Mark_Helpers.Free_Marks (VT_Marks);

      P.Concurrent_Marking := False;
      P.Concurrent_Mgr := System.Null_Address;
      P.Concurrent_Markers := System.Null_Address;
      P.Concurrent_Workers := 1;

      M.Gc.Passes := M.Gc.Passes + 1;
      M.Gc.Heaps_Walked := M.Gc.Heaps_Walked + 1;
      M.Gc.Major_Passes := M.Gc.Major_Passes + 1;
      M.Gc.Major_Heaps := M.Gc.Major_Heaps + 1;
      M.Gc.Pause_Major_Ns := M.Gc.Pause_Major_Ns + Pause_Ns;
      M.Gc.Freed_Major := M.Gc.Freed_Major + Freed;
      M.Gc.Freed_Bytes := M.Gc.Freed_Bytes + Freed_Bytes;
      M.Gc.Alloc_Bytes := M.Gc.Alloc_Bytes + P.Bytes_Since_GC;
      M.Gc.Allocs_Total := M.Gc.Allocs_Total + P.Allocs_Since_GC;
      M.Gc.Promoted := M.Gc.Promoted + Promoted;
      M.Gc.Young_Seen := M.Gc.Young_Seen + Seen;
      M.Gc.Young_Survived := M.Gc.Young_Survived + Survived;
      M.Gc.Mark_Total_Ns := M.Gc.Mark_Total_Ns + Mark_Ns;
      M.Gc.Objects_Scanned := M.Gc.Objects_Scanned + Scans;
      M.Gc.Refs_Scanned := M.Gc.Refs_Scanned + Refs;
      M.Gc.Remembered_Scanned := M.Gc.Remembered_Scanned + Sample.Remembered_Scanned;
      M.Gc.Pause_Total_Ns := M.Gc.Pause_Total_Ns + Pause_Ns;
      if Pause_Ns > M.Gc.Pause_Max_Ns then
         M.Gc.Pause_Max_Ns := Pause_Ns;
      end if;
      M.Gc.Pause_Samples (M.Gc.Pause_Count mod Pause_Sample_Count) := Pause_Ns;
      M.Gc.Pause_Count := M.Gc.Pause_Count + 1;

      Sample.Major := True;
      Sample.Young_Seen := Seen;
      Sample.Young_Survived := Survived;
      Sample.Promoted := Promoted;
      Sample.Freed := Freed;
      Sample.Freed_Bytes := Freed_Bytes;
      Sample.Pause_Ns := Pause_Ns;
      Sample.Mark_Ns := Mark_Ns;
      Sample.In_Use_After := Live_Total;
      Sample.Capacity := P.Str_Cap + P.Obj_Cap + P.Box_Cap;
   end Complete_Concurrent_Collection;

   procedure Sweep_Str is
   begin
      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use then
            declare
               Is_Young : constant Boolean := Young (Str_At (P, I).Gen);
            begin
               if Is_Young then
                  Seen := Seen + 1;
               end if;
               if Str_Marks (I) /= 0 or else Str_At (P, I).Pinned then
                  if Is_Young then
                     Survived := Survived + 1;
                     if Str_At (P, I).Gen + P.Young_K = P.GC_Generation then
                        Promoted := Promoted + 1;
                     end if;
                  end if;
                elsif Major or else Is_Young then
                   if Str_At (P, I).Large and then Str_At (P, I).Buf_Id > 0 then
                      Release_Large_Buffer (P, Str_At (P, I).Buf_Id);
                   end if;
                   Lang.VM.Logical_Identity.Retire_Logical_Id (P, I);
                   Str_At (P, I).In_Use := False;
                   Freed := Freed + 1;
                   Freed_Bytes := Freed_Bytes + Lang.VM.Gc_Policy.Str_Bytes;
                   Lang.VM.Text.Release (Str_At (P, I).Chars);
                   Str_At (P, I).Large := False;
                   Str_At (P, I).Buf_Id := 0;
               end if;
            end;
         end if;
      end loop;
   end Sweep_Str;

   procedure Sweep_Obj is
   begin
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then
            declare
               Is_Young : constant Boolean := Young (Obj_At (P, I).Gen);
            begin
               if Is_Young then
                  Seen := Seen + 1;
               end if;
               if Obj_Marks (I) /= 0 or else Obj_At (P, I).Pinned then
                  if Is_Young then
                     Survived := Survived + 1;
                     if Obj_At (P, I).Gen + P.Young_K = P.GC_Generation then
                        Promoted := Promoted + 1;
                     end if;
                  end if;
                elsif Major or else Is_Young then
                   Lang.VM.Logical_Identity.Retire_Logical_Id (P, I);
                   Obj_At (P, I).In_Use := False;
                   Freed := Freed + 1;
                   Freed_Bytes := Freed_Bytes + Lang.VM.Gc_Policy.Obj_Bytes;
                   Obj_At (P, I).Count := 0;
                   Lang.VM.Text.Release (Obj_At (P, I).Type_Name);
                   Recycle_Fields (M, Obj_At (P, I).Fields);
                   Obj_At (P, I).Fields := null;
               end if;
            end;
         end if;
      end loop;
   end Sweep_Obj;

   procedure Sweep_Box is
   begin
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use then
            declare
               Is_Young : constant Boolean := Young (Box_At (P, I).Gen);
            begin
               if Is_Young then
                  Seen := Seen + 1;
               end if;
               if Box_Marks (I) /= 0 or else Box_At (P, I).Pinned then
                  if Is_Young then
                     Survived := Survived + 1;
                     if Box_At (P, I).Gen + P.Young_K = P.GC_Generation then
                        Promoted := Promoted + 1;
                     end if;
                  end if;
                elsif Major or else Is_Young then
                   Lang.VM.Logical_Identity.Retire_Logical_Id (P, I);
                   Box_At (P, I).In_Use := False;
                   Freed := Freed + 1;
                   Freed_Bytes := Freed_Bytes + Lang.VM.Gc_Policy.Box_Bytes;
                   Box_At (P, I).Value := 0;
               end if;
            end;
         end if;
      end loop;
   end Sweep_Box;

   procedure Sweep_VT is
   begin
      if Major then
         for I in 1 .. P.VT_Cap loop
            if VT_At (P, I).In_Use and then VT_Marks (I) = 0 then
               VT_At (P, I).In_Use := False;
               Free_Natural_Array (VT_At (P, I).Methods);
               VT_At (P, I).Methods := null;
            end if;
         end loop;
      end if;
   end Sweep_VT;

   procedure Rebuild_Free_Lists is
   begin
      P.Str_Free_Top := 0;
      for I in reverse 1 .. P.Str_Cap loop
         if not Str_At (P, I).In_Use then
            P.Str_Free_Top := P.Str_Free_Top + 1;
            P.Str_Free (P.Str_Free_Top) := I;
         end if;
      end loop;
      P.Obj_Free_Top := 0;
      for I in reverse 1 .. P.Obj_Cap loop
         if not Obj_At (P, I).In_Use then
            P.Obj_Free_Top := P.Obj_Free_Top + 1;
            P.Obj_Free (P.Obj_Free_Top) := I;
         end if;
      end loop;
      P.Box_Free_Top := 0;
      for I in reverse 1 .. P.Box_Cap loop
         if not Box_At (P, I).In_Use then
            P.Box_Free_Top := P.Box_Free_Top + 1;
            P.Box_Free (P.Box_Free_Top) := I;
         end if;
      end loop;
      P.VT_Free_Top := 0;
      for I in reverse 1 .. P.VT_Cap loop
         if not VT_At (P, I).In_Use then
            P.VT_Free_Top := P.VT_Free_Top + 1;
            P.VT_Free (P.VT_Free_Top) := I;
         end if;
      end loop;
   end Rebuild_Free_Lists;

   procedure Do_Concurrent_Yield is
      Mgr : constant Mark_Helpers.Concurrent_Mark_Manager_Access :=
         To_Mgr_Access (P.Concurrent_Mgr);
   begin
      if not P.Concurrent_Marking then
         return;
      end if;
      if Mgr.Marking_Complete then
         P.Concurrent_Marking := False;
         P.Force_Major := True;  
         return;
      end if;
      declare
         More : Boolean;
      begin
         Mark_Helpers.Concurrent_Yield (Ctx, Own,
                                        Pol.Concurrent_Quantum, More);
         P.Concurrent_Allocs_Since_Yield := 0;
         if not More then
            null;
         end if;
      end;
   end Do_Concurrent_Yield;

begin
   if P.Last_K /= Pol.Promotion then
      P.Force_Major := True;
   end if;
   P.Last_K := Pol.Promotion;
   P.Young_K := Pol.Promotion;

   if M.Verify_Roots then
      Snapshot (M, P, Snap);
   end if;

   Pause_T0 := Ada.Real_Time.Clock;

   P.GC_Generation := P.GC_Generation + 1;
   Major := P.Force_Major
     or else P.Minors_Since_Major >= Pol.Minors_Per_Major
     or else Long_Long_Integer (P.Live_After) >
               Long_Long_Integer (P.Live_After_Major) * Long_Long_Integer (Pol.Growth_Pct) / 100
                 + Long_Long_Integer (Pol.Growth_Base);
   P.Force_Major := False;
   P.Major_GC := Major;

   Sample.Major := Major;
   Sample.Promotion := Pol.Promotion;
   Sample.Allocs := P.Allocs_Since_GC;
   Sample.Alloc_Bytes := P.Bytes_Since_GC;
   Sample.Live_At_Major := P.Live_After_Major;

   if Pol.Strategy = Lang.VM.Gc_Policy.Strat_Concurrent and then not Major then
      if P.Concurrent_Marking then
         declare
            Mgr : constant Mark_Helpers.Concurrent_Mark_Manager_Access :=
               To_Mgr_Access (P.Concurrent_Mgr);
         begin
             if Mgr.Marking_Complete then
                for F in 1 .. P.Depth loop
                   P.Frames (F).Dirty_Since_GC := False;
                   P.Frames (F).Held_Young_Last_GC := False;
                end loop;
                P.Min_Dirty_Depth := 0;
                Complete_Concurrent_Collection;
                Lang.VM.Vertumnus.On_Collection_End (M, Sample);
                return;
            end if;
         end;
         Do_Concurrent_Yield;
         Pause_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Pause_T0));
         Sample.Pause_Ns := Pause_Ns;
         Sample.Mark_Ns := 0;
         Sample.Objects_Scanned := 0;
         Sample.Refs_Scanned := 0;
         Sample.Young_Seen := 0;
         Sample.Young_Survived := 0;
         Sample.Promoted := 0;
         Sample.Freed := 0;
         Sample.Freed_Bytes := 0;
         Sample.In_Use_After := P.Live_After;
         Sample.Capacity := P.Str_Cap + P.Obj_Cap + P.Box_Cap;

         Mark_Helpers.Free_Marks (Str_Marks);
         Mark_Helpers.Free_Marks (Obj_Marks);
         Mark_Helpers.Free_Marks (Box_Marks);
         Mark_Helpers.Free_Marks (VT_Marks);

          Lang.VM.Vertumnus.On_Collection_End (M, Sample);
          for F in 1 .. P.Depth loop
             P.Frames (F).Dirty_Since_GC := False;
             P.Frames (F).Held_Young_Last_GC := False;
          end loop;
          P.Min_Dirty_Depth := 0;
          return;
       else
         P.Concurrent_Marking := True;
         P.Concurrent_Allocs_Since_Yield := 0;
         P.Force_Major := False;

         declare
            Mgr : Mark_Helpers.Concurrent_Mark_Manager_Access :=
               new Mark_Helpers.Concurrent_Mark_Manager;
            Workers : constant Positive := Natural'Max (Pol.Mark_Workers, 1);
            Markers : Mark_Helpers.Marker_Addrs_Access;
            function Mgr_To_Addr is new Ada.Unchecked_Conversion (Mark_Helpers.Concurrent_Mark_Manager_Access, System.Address);
            function Markers_To_Addr is new Ada.Unchecked_Conversion (Mark_Helpers.Marker_Addrs_Access, System.Address);
         begin
            Mgr.Init (Workers);
            Mark_Helpers.Spawn_Concurrent_Markers (Mgr, P, Workers, Markers);
            P.Concurrent_Mgr := Mgr_To_Addr (Mgr);
            P.Concurrent_Markers := Markers_To_Addr (Markers);
            P.Concurrent_Workers := Workers;
         end;

         Mark_Helpers.Begin_Job (Ctx, P, Str_Marks, Obj_Marks, Box_Marks, VT_Marks, 0);
         Mark_Helpers.Init_Stack (Own);
         Mark_Helpers.Pin_All (Ctx, Own);
         Mark_Helpers.Mark_Root (Ctx, Own, P.Result);
          if P.Status /= Proc_Dead then
             for F in 1 .. P.Depth loop
                for I in 0 .. P.Frames (F).Reg_Count - 1 loop
                   declare
                      W0 : constant TW := P.Stack (P.Frames (F).Base + I);
                   begin
                      if Is_Box (W0) or else Is_Heap_Pointer (W0) then
                         Mark_Helpers.Mark_Root (Ctx, Own, W0);
                      end if;
                      if Is_Box (W0) then
                         declare
                            S : constant Natural := Box_Slot (P, W0);
                         begin
                            if S > 0 and then Young (Box_At (P, S).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            end if;
                         end;
                      elsif Is_Heap_Pointer (W0) then
                         declare
                            Ss : constant Natural := Str_Slot (P, W0);
                            Oo : constant Natural := Obj_Slot (P, W0);
                         begin
                            if Ss > 0 and then Young (Str_At (P, Ss).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            elsif Oo > 0 and then Young (Obj_At (P, Oo).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            end if;
                         end;
                      end if;
                   end;
                end loop;
             end loop;
          end if;
         if P.Handle_Table /= null then
            for H in 1 .. P.Handle_Top loop
               if P.Handle_Table (H).In_Use then
                  Mark_Helpers.Mark_Root (Ctx, Own, P.Handle_Table (H).Target);
               end if;
            end loop;
         end if;

         while Own.Top > 0 loop
            Push_Root_To_Manager (Own.Items (Own.Top), To_Mgr_Access (P.Concurrent_Mgr));
            Own.Top := Own.Top - 1;
         end loop;
         Mark_Helpers.Free_Stack (Own);

         To_Mgr_Access (P.Concurrent_Mgr).Set_Roots_Complete;

         Mark_Helpers.End_Job (Ctx);
         Mark_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Mark_T0));

         Pause_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Pause_T0));
         Sample.Pause_Ns := Pause_Ns;
         Sample.Mark_Ns := Mark_Ns;
         Sample.Objects_Scanned := 0;
         Sample.Refs_Scanned := 0;
         Sample.Remembered_Scanned := 0;
         Sample.Young_Seen := 0;
         Sample.Young_Survived := 0;
         Sample.Promoted := 0;
         Sample.Freed := 0;
         Sample.Freed_Bytes := 0;
         Sample.In_Use_After := P.Live_After;
         Sample.Capacity := P.Str_Cap + P.Obj_Cap + P.Box_Cap;

         Mark_Helpers.Free_Marks (Str_Marks);
         Mark_Helpers.Free_Marks (Obj_Marks);
         Mark_Helpers.Free_Marks (Box_Marks);
         Mark_Helpers.Free_Marks (VT_Marks);

          Lang.VM.Vertumnus.On_Collection_End (M, Sample);
          for F in 1 .. P.Depth loop
             P.Frames (F).Dirty_Since_GC := False;
             P.Frames (F).Held_Young_Last_GC := False;
          end loop;
          P.Min_Dirty_Depth := 0;
          return;
       end if;
    end if;

   if M.Transition_Pending then
      Lang.VM.Vertumnus.Transition_Manager.Handshake_Ack (P);
   end if;

    Helper_Count := 0;
    case Pol.Strategy is
       when Lang.VM.Gc_Policy.Strat_Parallel =>
          if P.Live_Hint >= M.Mark_Min_Live then
             Helper_Count := Natural'Min (Mark_Helpers.Max_Helpers,
                                          Natural'Max (Pol.Mark_Workers, 1) - 1);
          end if;
       when Lang.VM.Gc_Policy.Strat_Concurrent =>
          Helper_Count := 0;
       when Lang.VM.Gc_Policy.Strat_StopTheWorld =>
          if P.Live_Hint >= M.Mark_Min_Live then
             Helper_Count := Natural'Min (Mark_Helpers.Max_Helpers,
                                          Natural'Max (M.Mark_Workers, 1) - 1);
          end if;
    end case;

   Mark_T0 := Ada.Real_Time.Clock;
   Mark_Helpers.Begin_Job (Ctx, P, Str_Marks, Obj_Marks, Box_Marks, VT_Marks, Helper_Count);
   Mark_Helpers.Init_Stack (Own);
   Mark_Helpers.Pin_All (Ctx, Own);
   Mark_Helpers.Mark_Root (Ctx, Own, P.Result);
    if P.Status /= Proc_Dead then
       for F in 1 .. P.Depth loop
          if not Major and then F < P.Min_Dirty_Depth
            and then not P.Frames (F).Held_Young_Last_GC then
             null;  
          else
             for I in 0 .. P.Frames (F).Reg_Count - 1 loop
                declare
                   W0 : constant TW := P.Stack (P.Frames (F).Base + I);
                begin
                   if Is_Box (W0) or else Is_Heap_Pointer (W0) then
                      Mark_Helpers.Mark_Root (Ctx, Own, W0);
                   end if;
                   if not Major then
                      if Is_Box (W0) then
                         declare
                            S : constant Natural := Box_Slot (P, W0);
                         begin
                            if S > 0 and then Young (Box_At (P, S).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            end if;
                         end;
                      elsif Is_Heap_Pointer (W0) then
                         declare
                            Ss : constant Natural := Str_Slot (P, W0);
                            Oo : constant Natural := Obj_Slot (P, W0);
                         begin
                            if Ss > 0 and then Young (Str_At (P, Ss).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            elsif Oo > 0 and then Young (Obj_At (P, Oo).Gen) then
                               P.Frames (F).Held_Young_Last_GC := True;
                            end if;
                         end;
                      end if;
                   end if;
                end;
             end loop;
          end if;
       end loop;
    end if;
   if P.Handle_Table /= null then
      for H in 1 .. P.Handle_Top loop
         if P.Handle_Table (H).In_Use then
            Mark_Helpers.Mark_Root (Ctx, Own, P.Handle_Table (H).Target);
         end if;
      end loop;
   end if;

    if Pol.Strategy = Lang.VM.Gc_Policy.Strat_Concurrent and then not Major then
       null;
    end if;

   if not Major then
      Mark_Helpers.Mark_Remembered (Ctx, Own);
      Sample.Remembered_Scanned := Own.Remembered_Seen;
   end if;
   Mark_Helpers.Run_Job (Ctx, Own, Positive (Natural'Max (1, M.Worker_Id)), Scans, Refs);
   Mark_Helpers.Free_Stack (Own);
   Mark_Helpers.End_Job (Ctx);
   Mark_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Mark_T0));
   Sample.Objects_Scanned := Scans;
   Sample.Refs_Scanned := Refs;

   Sweep_Str;
   Sweep_Obj;
   Sweep_Box;
   Sweep_VT;
   if Pol.Region_Count = 1 and then Pol.Compaction_Enabled and then Major then
      declare
         Free_Count : Natural := 0;
      begin
         for I in 1 .. P.Obj_Cap loop
            if not Obj_At (P, I).In_Use then
               Free_Count := Free_Count + 1;
            end if;
         end loop;
         Sample.Fragmentation_Ratio := Long_Float (Free_Count) / Long_Float (P.Obj_Cap);
         if Sample.Fragmentation_Ratio >= Pol.Compaction_Threshold then
            Compact_Heap (M, P);
            Sample.Compacted := True;
            Sample.Compacted_Objects := M.Gc.Compacted_Objects;
            Sample.Compacted_Pause_Ns := M.Gc.Compact_Pause_Ns;
         end if;
      end;
   end if;
   Rebuild_Free_Lists;

   for I in 1 .. P.Str_Cap loop
      if Str_At (P, I).In_Use then Live_Total := Live_Total + 1; end if;
   end loop;
   for I in 1 .. P.Obj_Cap loop
      if Obj_At (P, I).In_Use then Live_Total := Live_Total + 1; end if;
   end loop;
    for I in 1 .. P.Box_Cap loop
       if Box_At (P, I).In_Use then Live_Total := Live_Total + 1; end if;
    end loop;

    P.Live_After := Live_Total;
    if Major then
       P.Live_After_Major := Live_Total;
       P.Live_Hint := Live_Total;
       P.Minors_Since_Major := 0;
       P.Allocs_Since_Major := 0;
    else
       P.Minors_Since_Major := P.Minors_Since_Major + 1;
       P.Allocs_Since_Major := P.Allocs_Since_Major + P.Allocs_Since_GC;
    end if;

    for R in Region_Id loop
       if not P.Regions (R).Active then
          exit;
       end if;
       declare
          Live_Before : constant Natural := P.Regions (R).Live_Count;
          Live_After  : Natural := 0;
       begin
          for I in P.Regions (R).Obj_Start .. P.Regions (R).Obj_End loop
             if Obj_At (P, I).In_Use then
                Live_After := Live_After + 1;
             end if;
          end loop;
          for I in P.Regions (R).Str_Start .. P.Regions (R).Str_End loop
             if Str_At (P, I).In_Use then
                Live_After := Live_After + 1;
             end if;
          end loop;
          for I in P.Regions (R).Box_Start .. P.Regions (R).Box_End loop
             if Box_At (P, I).In_Use then
                Live_After := Live_After + 1;
             end if;
          end loop;
          if Live_Before > 0 then
             P.Regions (R).Survival_Rate := Long_Float (Live_After) / Long_Float (Live_Before);
          else
             P.Regions (R).Survival_Rate := 0.0;
          end if;
           P.Regions (R).Live_Count := Live_After;
        end;
     end loop;
     declare
        Surv_Sum : Long_Float := 0.0;
        Surv_N   : Natural := 0;
     begin
        for R in Region_Id loop
           if not P.Regions (R).Active then
              exit;
           end if;
           Surv_Sum := Surv_Sum + P.Regions (R).Survival_Rate;
           Surv_N := Surv_N + 1;
        end loop;
        if Surv_N > 0 then
           Sample.Region_Survival_Rate := Surv_Sum / Long_Float (Surv_N);
        end if;
        Sample.Region_Count_Used := Surv_N;
     end;

    Rebuild_Remembered (P);

   Pause_Ns := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Pause_T0));

   Mark_Helpers.Free_Marks (Str_Marks);
   Mark_Helpers.Free_Marks (Obj_Marks);
   Mark_Helpers.Free_Marks (Box_Marks);
   Mark_Helpers.Free_Marks (VT_Marks);

   if M.Shared.Registry.Owner_Of (P.Id) /= M.Worker_Id then
      M.Gc.Foreign_Walks := M.Gc.Foreign_Walks + 1;
   end if;
   M.Gc.Passes := M.Gc.Passes + 1;
   M.Gc.Heaps_Walked := M.Gc.Heaps_Walked + 1;
   if Major then
      M.Gc.Major_Passes := M.Gc.Major_Passes + 1;
      M.Gc.Major_Heaps := M.Gc.Major_Heaps + 1;
      M.Gc.Pause_Major_Ns := M.Gc.Pause_Major_Ns + Pause_Ns;
      M.Gc.Freed_Major := M.Gc.Freed_Major + Freed;
   else
      M.Gc.Minor_Passes := M.Gc.Minor_Passes + 1;
      M.Gc.Freed_Minor := M.Gc.Freed_Minor + Freed;
   end if;
   M.Gc.Freed_Bytes := M.Gc.Freed_Bytes + Freed_Bytes;
   M.Gc.Alloc_Bytes := M.Gc.Alloc_Bytes + P.Bytes_Since_GC;
   M.Gc.Allocs_Total := M.Gc.Allocs_Total + P.Allocs_Since_GC;
   M.Gc.Promoted := M.Gc.Promoted + Promoted;
   M.Gc.Young_Seen := M.Gc.Young_Seen + Seen;
   M.Gc.Young_Survived := M.Gc.Young_Survived + Survived;
   M.Gc.Mark_Total_Ns := M.Gc.Mark_Total_Ns + Mark_Ns;
   M.Gc.Objects_Scanned := M.Gc.Objects_Scanned + Scans;
   M.Gc.Refs_Scanned := M.Gc.Refs_Scanned + Refs;
   M.Gc.Remembered_Scanned := M.Gc.Remembered_Scanned + Sample.Remembered_Scanned;
   M.Gc.Pause_Total_Ns := M.Gc.Pause_Total_Ns + Pause_Ns;
   if Pause_Ns > M.Gc.Pause_Max_Ns then
      M.Gc.Pause_Max_Ns := Pause_Ns;
   end if;
   M.Gc.Pause_Samples (M.Gc.Pause_Count mod Pause_Sample_Count) := Pause_Ns;
   M.Gc.Pause_Count := M.Gc.Pause_Count + 1;
   declare
      Bucket : Natural := 0;
      X      : Natural := Live_Total;
   begin
      while X > 1 and then Bucket < 20 loop
         X := X / 2;
         Bucket := Bucket + 1;
      end loop;
      M.Gc.Bucket_Passes (Bucket) := M.Gc.Bucket_Passes (Bucket) + 1;
      M.Gc.Bucket_Ns (Bucket) := M.Gc.Bucket_Ns (Bucket) + Pause_Ns;
   end;

   Sample.Major := Major;
   Sample.Young_Seen := Seen;
   Sample.Young_Survived := Survived;
   Sample.Promoted := Promoted;
   Sample.Freed := Freed;
   Sample.Freed_Bytes := Freed_Bytes;
   Sample.Pause_Ns := Pause_Ns;
   Sample.Mark_Ns := Mark_Ns;
   Sample.In_Use_After := Live_Total;
   Sample.Capacity := P.Str_Cap + P.Obj_Cap + P.Box_Cap;

   if M.Verify_Roots then
      Audit (M, P, Snap, Viol, Floating);
      Free_Snapshot (Snap);
      Sample.Violations := Viol;
      Sample.Floating := Floating;
      M.Gc.Violations := M.Gc.Violations + Viol;
      if Viol > 0 then
         M.Shared.Console.Put_Line
           ("verify: heap audit failed in process" & Natural'Image (P.Id)
            & " pass" & Natural'Image (P.GC_Generation)
            & " violations" & Natural'Image (Viol));
      end if;
   end if;

    P.Allocs_Since_GC := 0;
    P.Bytes_Since_GC := 0;

    for F in 1 .. P.Depth loop
       P.Frames (F).Dirty_Since_GC := False;
       P.Frames (F).Held_Young_Last_GC := False;
    end loop;
    P.Min_Dirty_Depth := 0;

    if P.Concurrent_Marking = False then
       if P.Concurrent_Mgr /= System.Null_Address then
          declare
             Mgr : constant Mark_Helpers.Concurrent_Mark_Manager_Access :=
               To_Mgr_Access (P.Concurrent_Mgr);
             function To_Markers_Access is new Ada.Unchecked_Conversion (System.Address, Mark_Helpers.Marker_Addrs_Access);
             Markers : constant Mark_Helpers.Marker_Addrs_Access :=
               To_Markers_Access (P.Concurrent_Markers);
          begin
             Mark_Helpers.Shutdown_Concurrent_Markers (Markers);
          end;
          P.Concurrent_Mgr := System.Null_Address;
          P.Concurrent_Markers := System.Null_Address;
          P.Concurrent_Workers := 1;
       end if;
    end if;

    Lang.VM.Vertumnus.On_Collection_End (M, Sample);
    Lang.VM.Vertumnus.Adaptive_Strategies.Record_Pass_Signals
      (P, Sample.Allocs, Sample.Alloc_Bytes,
       Sample.Young_Seen, Sample.Young_Survived,
       Sample.Promoted, Natural (Sample.Pause_Ns),
       Sample.Fragmentation_Ratio);

    Lang.VM.Allocation_Site.Classify_Site (1);
    Lang.VM.Allocation_Site.Compute_Region_Hints;

    declare
      Hint : constant Lang.VM.Vertumnus.Adaptive_Strategies.GC_Policy_Hint :=
        Lang.VM.Vertumnus.Adaptive_Strategies.Compute_GC_Policy_Hint (P, Pol);
    begin
      Lang.VM.Vertumnus.Adaptive_Strategies.Apply_Policy (M, P, Hint);
    end;

    Lang.VM.PCMM.Contract_Reservation (P);

    if Lang.VM.Layout_Conversion.Migration_Eligible (P, 1, 1) then
      declare
        Migrated : Boolean := Lang.VM.Layout_Conversion.Migrate_Layout (P, 1, 0, 1);
      begin
        null;
      end;
    end if;
end Collect;
