with Lang.VM.Allocator.Mark_Helpers;
separate (Lang.VM.Allocator)
   procedure Collect (M : in out Lang.VM.Machine.Machine; Only : Process_Access) is
      T0      : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
      Elapsed : Interfaces.Unsigned_64;
      Mark_End  : Ada.Real_Time.Time := T0;
      Last_Live : Natural := 0;

      function Ns (Span : Ada.Real_Time.Time_Span) return Interfaces.Unsigned_64 is
      begin
         return Interfaces.Unsigned_64 (Long_Float (Ada.Real_Time.To_Duration (Span)) * 1.0E9);
      end Ns;

      function Young_Ref (P : Process_Access; W : TW) return Boolean is
         S : Natural;
      begin
         if Is_Box (W) then
            S := Box_Slot (P, W);
            return S > 0 and then Box_At (P, S).Gen + 1 >= P.GC_Generation;
         elsif not Is_Heap_Pointer (W) then
            return False;
         end if;
         S := Str_Slot (P, W);
         if S > 0 then
            return Str_At (P, S).Gen + 1 >= P.GC_Generation;
         end if;
         S := Obj_Slot (P, W);
         if S > 0 then
            return Obj_At (P, S).Gen + 1 >= P.GC_Generation;
         end if;
         S := Box_Slot (P, W);
         return S > 0 and then Box_At (P, S).Gen + 1 >= P.GC_Generation;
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

   begin
      for PI in 1 .. 1 loop
         declare
            P : constant Process_Access := Only;
            Ctx : Mark_Helpers.Context_Type;
            Own : Mark_Helpers.Stack_Rec;
            Scans : Natural := 0;
            Helper_Count : constant Natural :=
              (if P.Live_Hint >= M.Mark_Min_Live
               then Natural'Min (Mark_Helpers.Max_Helpers, Natural'Max (M.Mark_Workers, 1) - 1)
               else 0);

            Str_Marks : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.Str_Cap => 0);
            Obj_Marks : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.Obj_Cap => 0);
            Box_Marks : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.Box_Cap => 0);
            VT_Marks  : Mark_Helpers.Mark_Access := new Mark_Helpers.Mark_Array'(0 .. P.VT_Cap => 0);

            procedure Mark (W : TW) is
            begin
               Mark_Helpers.Mark_Root (Ctx, Own, W);
            end Mark;

            procedure Mark_Pinned is
            begin
               Mark_Helpers.Pin_All (Ctx, Own);
            end Mark_Pinned;

            procedure Sweep_Str (Freed : in out Natural) is
            begin
               for I in 1 .. P.Str_Cap loop
                  if Str_At (P, I).In_Use and then not Str_At (P, I).Pinned and then Str_Marks (I) = 0 then
                     if P.Major_GC or else Str_At (P, I).Gen >= P.GC_Generation - 1 then
                        if Str_At (P, I).Large and then Str_At (P, I).Buf_Id > 0 then
                           Release_Large_Buffer (P, Str_At (P, I).Buf_Id);
                        end if;
                        Str_At (P, I).In_Use := False;
                        Freed := Freed + 1;
                        Lang.VM.Text.Release (Str_At (P, I).Chars);
                        Str_At (P, I).Large := False;
                        Str_At (P, I).Buf_Id := 0;
                     end if;
                  end if;
               end loop;
               P.Str_Free_Top := 0;
               for I in reverse 1 .. P.Str_Cap loop
                  if not Str_At (P, I).In_Use then
                     P.Str_Free_Top := P.Str_Free_Top + 1;
                     P.Str_Free (P.Str_Free_Top) := I;
                  end if;
               end loop;
            end Sweep_Str;

            procedure Sweep_Obj (Freed : in out Natural) is
            begin
               for I in 1 .. P.Obj_Cap loop
                  if Obj_At (P, I).In_Use and then Obj_Marks (I) = 0 then
                     if P.Major_GC or else Obj_At (P, I).Gen >= P.GC_Generation - 1 then
                        Obj_At (P, I).In_Use := False;
                        Freed := Freed + 1;
                        Obj_At (P, I).Count := 0;
                        Lang.VM.Text.Release (Obj_At (P, I).Type_Name);
                        Free_Values (Obj_At (P, I).Fields);
                        Obj_At (P, I).Fields := null;
                     end if;
                  end if;
               end loop;
               P.Obj_Free_Top := 0;
               for I in reverse 1 .. P.Obj_Cap loop
                  if not Obj_At (P, I).In_Use then
                     P.Obj_Free_Top := P.Obj_Free_Top + 1;
                     P.Obj_Free (P.Obj_Free_Top) := I;
                  end if;
               end loop;
            end Sweep_Obj;

            procedure Sweep_VT (Freed : in out Natural) is
               pragma Unreferenced (Freed);
            begin
               for I in 1 .. P.VT_Cap loop
                  if VT_At (P, I).In_Use and then VT_Marks (I) = 0 then
                     if P.Major_GC then
                        VT_At (P, I).In_Use := False;
                        Free_Natural_Array (VT_At (P, I).Methods);
                        VT_At (P, I).Methods := null;
                     end if;
                  end if;
               end loop;
               P.VT_Free_Top := 0;
               for I in reverse 1 .. P.VT_Cap loop
                  if not VT_At (P, I).In_Use then
                     P.VT_Free_Top := P.VT_Free_Top + 1;
                     P.VT_Free (P.VT_Free_Top) := I;
                  end if;
               end loop;
            end Sweep_VT;

            procedure Sweep_Box (Freed : in out Natural) is
            begin
               for I in 1 .. P.Box_Cap loop
                  if Box_At (P, I).In_Use and then Box_Marks (I) = 0 then
                     if P.Major_GC or else Box_At (P, I).Gen >= P.GC_Generation - 1 then
                        Box_At (P, I).In_Use := False;
                        Freed := Freed + 1;
                        Box_At (P, I).Value := 0;
                     end if;
                  end if;
               end loop;
               P.Box_Free_Top := 0;
               for I in reverse 1 .. P.Box_Cap loop
                  if not Box_At (P, I).In_Use then
                     P.Box_Free_Top := P.Box_Free_Top + 1;
                     P.Box_Free (P.Box_Free_Top) := I;
                  end if;
               end loop;
            end Sweep_Box;

            protected Tally is
               procedure Add (N : Natural);
               procedure Fail;
               function Total return Natural;
               function Failed return Boolean;
            private
               Sum    : Natural := 0;
               Broken : Boolean := False;
            end Tally;

            protected body Tally is
               procedure Add (N : Natural) is
               begin
                  Sum := Sum + N;
               end Add;
               procedure Fail is
               begin
                  Broken := True;
               end Fail;
               function Total return Natural is (Sum);
               function Failed return Boolean is (Broken);
            end Tally;

            task type Sweeper (Kind : Positive) is
            end Sweeper;

            task body Sweeper is
               N : Natural := 0;
            begin
               case Kind is
                  when 1 => Sweep_Str (N);
                  when 2 => Sweep_Obj (N);
                  when 3 => Sweep_VT (N);
                  when others => Sweep_Box (N);
               end case;
               Tally.Add (N);
            exception
               when others =>
                  Tally.Fail;
            end Sweeper;

            procedure Parallel_Sweep (Freed : in out Natural) is
               S1 : Sweeper (1);
               S2 : Sweeper (2);
               S3 : Sweeper (3);
               S4 : Sweeper (4);
            begin
               null;
               if Tally.Failed then
                  raise Program_Error with "parallel sweep: a sweep task failed";
               end if;
               Freed := Freed + Tally.Total;
            end Parallel_Sweep;
         begin
            Mark_Helpers.Begin_Job (Ctx, P, Str_Marks, Obj_Marks, Box_Marks, VT_Marks, Helper_Count);
            Mark_Helpers.Init_Stack (Own);
            P.GC_Generation := P.GC_Generation + 1;
            P.Major_GC := P.Force_Major
              or else P.Minors_Since_Major >= 9
              or else P.Live_After > 2 * P.Live_After_Major + 64;
            P.Force_Major := False;
            Mark_Pinned;
            Mark (P.Result);
            M.Gc.Heaps_Walked := M.Gc.Heaps_Walked + 1;
            if P.Major_GC then
               M.Gc.Major_Heaps := M.Gc.Major_Heaps + 1;
            end if;
            if M.Verify_Roots then
               declare
                  Stale : Boolean := False;
               begin
                  for I in 1 .. P.Str_Cap loop
                     Stale := Stale or else (Str_At (P, I).In_Use and then Str_At (P, I).Gen > P.GC_Generation);
                  end loop;
                  for I in 1 .. P.Obj_Cap loop
                     Stale := Stale or else (Obj_At (P, I).In_Use and then Obj_At (P, I).Gen > P.GC_Generation);
                  end loop;
                  for I in 1 .. P.Box_Cap loop
                     Stale := Stale or else (Box_At (P, I).In_Use and then Box_At (P, I).Gen > P.GC_Generation);
                  end loop;
                  if Stale then
                     M.Shared.Console.Put_Line ("verify: generation stamp from a later generation in process"
                                                & Natural'Image (P.Id));
                  end if;
               end;
            end if;
            if M.Verify_Roots and then (P.Assigned_Thread /= M.Worker_Id
                                        or else M.Shared.Registry.Owner_Of (P.Id) /= M.Worker_Id)
            then
               M.Gc.Foreign_Walks := M.Gc.Foreign_Walks + 1;
               M.Shared.Console.Put_Line ("verify: collector walks a heap owned by another worker"
                                          & Natural'Image (P.Id));
            end if;
            if P.Status /= Proc_Dead then
               for F in 1 .. P.Depth loop
                  for I in 0 .. P.Frames (F).Reg_Count - 1 loop
                     Mark (P.Stack (P.Frames (F).Base + I));
                  end loop;
               end loop;
            end if;

            if not P.Major_GC then
               Mark_Helpers.Mark_Remembered (Ctx, Own);
            end if;
            if M.Verify_Roots then
               declare
                  Bad : Natural := 0;
               begin
                  for I in 1 .. P.Obj_Cap loop
                     if Obj_At (P, I).In_Use and then not Obj_At (P, I).Remembered
                       and then Obj_At (P, I).Gen + 1 < P.GC_Generation
                       and then Qualifies (P, Obj_At (P, I))
                     then
                        Bad := Bad + 1;
                     end if;
                  end loop;
                  if Bad > 0 then
                     M.Shared.Console.Put_Line ("verify: old object outside the remembered set holds a young reference in process"
                                                & Natural'Image (P.Id) & ", count" & Natural'Image (Bad));
                  end if;
               end;
            end if;
            Mark_Helpers.Run_Job (Ctx, Own, Positive (Natural'Max (1, M.Worker_Id)), Scans);
            if M.Verify_Roots then
               declare
                  Claimed : Natural := 0;
               begin
                  for I in 1 .. P.Obj_Cap loop
                     if Obj_Marks (I) /= 0 then
                        Claimed := Claimed + 1;
                     end if;
                  end loop;
                  if Scans /= Claimed then
                     M.Shared.Console.Put_Line ("verify: marked objects and scans differ in process"
                                                & Natural'Image (P.Id));
                  end if;
               end;
            end if;

            Mark_Helpers.Free_Stack (Own);
            Mark_Helpers.End_Job (Ctx);

            Mark_End := Ada.Real_Time.Clock;
            if M.Gc_Report then
               for I in 1 .. P.Str_Cap loop
                  if Str_At (P, I).In_Use and then not P.Major_GC and then not Str_At (P, I).Pinned
                    and then Str_At (P, I).Gen >= P.GC_Generation - 1
                  then
                     M.Gc.Young_Seen := M.Gc.Young_Seen + 1;
                     if Str_Marks (I) /= 0 then
                        M.Gc.Young_Survived := M.Gc.Young_Survived + 1;
                     end if;
                  end if;
               end loop;
               for I in 1 .. P.Obj_Cap loop
                  if Obj_At (P, I).In_Use and then not P.Major_GC and then not Obj_At (P, I).Pinned
                    and then Obj_At (P, I).Gen >= P.GC_Generation - 1
                  then
                     M.Gc.Young_Seen := M.Gc.Young_Seen + 1;
                     if Obj_Marks (I) /= 0 then
                        M.Gc.Young_Survived := M.Gc.Young_Survived + 1;
                     end if;
                  end if;
               end loop;
               for I in 1 .. P.Box_Cap loop
                  if Box_At (P, I).In_Use and then not P.Major_GC and then Box_At (P, I).Gen >= P.GC_Generation - 1 then
                     M.Gc.Young_Seen := M.Gc.Young_Seen + 1;
                     if Box_Marks (I) /= 0 then
                        M.Gc.Young_Survived := M.Gc.Young_Survived + 1;
                     end if;
                  end if;
               end loop;
               if not P.Major_GC then
                  for I in 1 .. P.Str_Cap loop
                     if Str_At (P, I).In_Use and then Str_Marks (I) /= 0 then
                        M.Gc.Marked_Minor := M.Gc.Marked_Minor + 1;
                        if Str_At (P, I).Gen < P.GC_Generation - 1 then
                           M.Gc.Old_Marked := M.Gc.Old_Marked + 1;
                        end if;
                     end if;
                  end loop;
                  for I in 1 .. P.Obj_Cap loop
                     if Obj_At (P, I).In_Use and then Obj_Marks (I) /= 0 then
                        M.Gc.Marked_Minor := M.Gc.Marked_Minor + 1;
                        if Obj_At (P, I).Gen < P.GC_Generation - 1 then
                           M.Gc.Old_Marked := M.Gc.Old_Marked + 1;
                        end if;
                     end if;
                  end loop;
                  for I in 1 .. P.Box_Cap loop
                     if Box_At (P, I).In_Use and then Box_Marks (I) /= 0 then
                        M.Gc.Marked_Minor := M.Gc.Marked_Minor + 1;
                        if Box_At (P, I).Gen < P.GC_Generation - 1 then
                           M.Gc.Old_Marked := M.Gc.Old_Marked + 1;
                        end if;
                     end if;
                  end loop;
               end if;
            end if;

            declare
               Freed : Natural := 0;
            begin
               if Helper_Count > 0 and then P.Live_Hint >= 4 * M.Mark_Min_Live then
                  Parallel_Sweep (Freed);
               else
                  Sweep_Str (Freed);
                  Sweep_Obj (Freed);
                  Sweep_VT (Freed);
                  Sweep_Box (Freed);
               end if;
               if P.Major_GC then
                  M.Gc.Freed_Major := M.Gc.Freed_Major + Freed;
               else
                  M.Gc.Freed_Minor := M.Gc.Freed_Minor + Freed;
               end if;
            end;
            if P.Major_GC then
               Compact_Strings (M, P);
            end if;
            Rebuild_Remembered (P);
            Last_Live := (P.Str_Cap - P.Str_Free_Top) + (P.Obj_Cap - P.Obj_Free_Top)
              + (P.Box_Cap - P.Box_Free_Top);
            P.Live_Hint := Last_Live;
            P.Live_After := Last_Live;
            if P.Major_GC then
               P.Live_After_Major := Last_Live;
               P.Minors_Since_Major := 0;
            else
               P.Minors_Since_Major := P.Minors_Since_Major + 1;
            end if;
            if P.Major_GC then
               if P.Str_Free_Top * 4 < P.Str_Cap then Grow_Str (P); end if;
               if P.Obj_Free_Top * 4 < P.Obj_Cap then Grow_Obj (P); end if;
               if P.VT_Free_Top * 4 < P.VT_Cap then Grow_VT (P); end if;
               if P.Box_Free_Top * 4 < P.Box_Cap then Grow_Box (P); end if;
            end if;

            Mark_Helpers.Free_Marks (Str_Marks);
            Mark_Helpers.Free_Marks (Obj_Marks);
            Mark_Helpers.Free_Marks (Box_Marks);
            Mark_Helpers.Free_Marks (VT_Marks);
            null;
         end;
      end loop;
      Elapsed := Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, T0));
      M.Gc.Passes := M.Gc.Passes + 1;
      M.Gc.Pause_Total_Ns := M.Gc.Pause_Total_Ns + Elapsed;
      M.Gc.Pause_Samples (M.Gc.Pause_Count mod Pause_Sample_Count) := Elapsed;
      M.Gc.Pause_Count := M.Gc.Pause_Count + 1;
      declare
         Mark_Ns : constant Interfaces.Unsigned_64 := Ns (Ada.Real_Time."-" (Mark_End, T0));
         Bucket  : Natural := 0;
         X       : Natural := Last_Live;
      begin
         M.Gc.Mark_Total_Ns := M.Gc.Mark_Total_Ns + Mark_Ns;
         while X > 1 and then Bucket < 20 loop
            X := X / 2;
            Bucket := Bucket + 1;
         end loop;
         M.Gc.Bucket_Passes (Bucket) := M.Gc.Bucket_Passes (Bucket) + 1;
         M.Gc.Bucket_Ns (Bucket) := M.Gc.Bucket_Ns (Bucket) + Elapsed;
      end;
      M.Gc.Allocs_Total := M.Gc.Allocs_Total + Only.Allocs_Since_GC;
      if Only.Major_GC then
         M.Gc.Pause_Major_Ns := M.Gc.Pause_Major_Ns + Elapsed;
      end if;
      if Elapsed > M.Gc.Pause_Max_Ns then
         M.Gc.Pause_Max_Ns := Elapsed;
      end if;
      if Only.Major_GC then
         Only.Allocs_Since_Major := 0;
      else
         Only.Allocs_Since_Major := Only.Allocs_Since_Major + Only.Allocs_Since_GC;
      end if;
      Only.Allocs_Since_GC := 0;
   end Collect;