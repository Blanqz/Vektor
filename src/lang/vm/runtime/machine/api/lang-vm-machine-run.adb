separate (Lang.VM.Machine)
   procedure Run (M : in out Machine; Entry_Name : String; Thread_Count : Natural := 1) is
      Workers  : constant Positive :=
        Positive (Natural'Min (Max_Workers, Natural'Max (1, Thread_Count)));
      Main_Pid : Natural;
      Main_P   : Process_Access;

      function Next_Random (W : in out Machine) return Interfaces.Unsigned_64 is
         X : Interfaces.Unsigned_64 := W.Rng;
      begin
         X := X xor Interfaces.Shift_Left (X, 13);
         X := X xor Interfaces.Shift_Right (X, 7);
         X := X xor Interfaces.Shift_Left (X, 17);
         W.Rng := X;
         return X;
      end Next_Random;

      procedure Pick (W : in out Machine; P : out Process_Access) is
         Q   : Process_Lists.List renames W.Sched.Runq;
         Cur : Process_Lists.Cursor;
      begin
         P := null;
         while not Q.Is_Empty loop
            declare
               Draw : constant Interfaces.Unsigned_64 := (if W.Seed = 0 then 0 else Next_Random (W));
               Want : constant Positive :=
                 W.Executor.Pick ((Queued => Positive (Q.Length), Randomized => W.Seed /= 0, Draw => Draw));
               Index : constant Positive := (if Want <= Positive (Q.Length) then Want else 1);
            begin
               Cur := Q.First;
               for I in 2 .. Index loop
                  Cur := Process_Lists.Next (Cur);
               end loop;
            end;
            declare
               X : constant Process_Access := Process_Lists.Element (Cur);
            begin
               Q.Delete (Cur);
               X.Queued := False;
               if X.Status = Proc_Runnable then
                  P := X;
                  return;
               end if;
            end;
         end loop;
      end Pick;

   begin
      Ensure_Compiled (M);
      M.Shared := new Shared_Object;
      M.Shared.Policy.Set (M.Params);
      M.Sched := new Sched_State;
      Lang.VM.Jit.Set_Verify (M.Verify_Roots);
      M.Thread_Count := Workers;
      M.Worker_Id := 1;
      Spawn_Process (M, Entry_Name, Main_Pid);
      Main_P := M.Shared.Registry.Lookup (Main_Pid);
      M.Owned.Clear;
      M.Sched.Runq.Clear;
      M.Sched.Runnable := 0;
      M.Sched.Timers.Clear;
      Main_P.Queued := False;
      M.Shared.Dispatch.Start (Workers);
      Post_Item (M.Shared, 1, (Kind => Inbound_Adopt, Proc => Main_P, Msg => null, Thief => 0, Pid => 0, Root => Lang.VM.Tagged_Word.Make_Small_Int (0)));

      declare
         Template : constant Machine := M;

         task type Worker_Task (Id : Positive);
         type Worker_Ptr is access Worker_Task;

         task body Worker_Task is
            W        : Machine := Template;
            P        : Process_Access;
            Stop     : Boolean;
            Sleeping : Boolean;
            Wake     : Worker_Flags;
         begin
            W.Worker_Id := Id;
            W.Sched := new Sched_State;
            W.Rng := Interfaces.Unsigned_64 (W.Seed) * 16#9E37_79B9_7F4A_7C15#
                     + Interfaces.Unsigned_64 (Id) + 1;
            loop
               Drain_Inbox (W);
               for T in 1 .. Natural (W.Thieves.Length) loop
                  Give_Work (W, W.Thieves (T));
               end loop;
               W.Thieves.Clear;
               Timer_Expire (W);
               Pick (W, P);
               if P = null then
                  if not W.Steal_Out and then W.Thread_Count > 1
                    and then W.Denials + 1 < W.Thread_Count
                  then
                     declare
                        Draw   : constant Interfaces.Unsigned_64 :=
                          (if W.Seed = 0 then 0 else Next_Random (W));
                        Raw    : constant Natural := W.Executor.Victim
                          ((Thread_Count => W.Thread_Count, Worker => Id, Denials => W.Denials,
                            Randomized => W.Seed /= 0, Draw => Draw));
                        Offset : constant Natural := 1 + Raw mod (W.Thread_Count - 1);
                        Victim : constant Positive := ((Id - 1 + Offset) mod W.Thread_Count) + 1;
                     begin
                        Post_Item (W.Shared, Victim,
                                   (Kind => Inbound_Steal, Proc => null, Msg => null, Thief => Id, Pid => 0, Root => Lang.VM.Tagged_Word.Make_Small_Int (0)));
                        W.Steal_Out := True;
                     end;
                  end if;
                  W.Shared.Dispatch.Go_Idle (Id, Timer_Earliest (W), Stop, Sleeping, Wake);
                  Signal_Workers (W.Shared, Wake);
                  exit when Stop;
                  if Sleeping then
                     W.Shared.Sleepers (Id).Wait;
                  end if;
                  exit when W.Shared.Dispatch.Finished;
               else
                  if W.Serialize then
                     W.Shared.Interp.Acquire;
                  end if;
                  W.Params := W.Shared.Policy.Current;
                  Run_Slice (W, P);
                  if P.Status = Proc_Dead then
                     Reclaim (W, P);
                  else
                     if P.Status = Proc_Blocked
                       and then P.Allocs_Since_GC > 0
                       and then P.Allocs_Since_Major + P.Allocs_Since_GC >=
                         Natural'Max (Quiet_Collect_Allocs, P.Live_Hint / 4)
                     then
                        P.Force_Major := True;
                        Lang.VM.Allocator.Collect (W, P);
                     end if;
                     if P.Status = Proc_Runnable and then not P.Queued then
                        W.Sched.Runq.Append (P);
                        P.Queued := True;
                     end if;
                  end if;
                  if W.Serialize then
                     W.Shared.Interp.Release;
                  end if;
                  if W.Seed /= 0 and then (Next_Random (W) mod 3) = 0 then
                     delay 0.0;
                  end if;
               end if;
            end loop;
            W.Shared.Gc_Stats (Id) := W.Gc;
            W.Shared.Migr_Stats (Id) := W.Migr;
            W.Shared.Dispatch.Exit_Worker;
         exception
            when E : others =>
               W.Shared.Console.Put_Line ("panic: " & Ada.Exceptions.Exception_Message (E));
               W.Shared.Console.Flush_All;
               C_Exit (1);
         end Worker_Task;

         Ws : array (1 .. Workers) of Worker_Ptr;
      begin
         for I in 1 .. Workers loop
            Ws (I) := new Worker_Task (I);
         end loop;
         M.Shared.Dispatch.Join;
         if M.Gc_Report then
            for I in 1 .. Workers loop
               declare
                  S : constant Gc_Stat := M.Shared.Gc_Stats (I);
                  function Img (N : Interfaces.Unsigned_64) return String is
                     Text : constant String := Interfaces.Unsigned_64'Image (N);
                  begin
                     return Text (Text'First + 1 .. Text'Last);
                  end Img;
                  function Percentile (G : Gc_Stat; Q : Natural) return Interfaces.Unsigned_64 is
                     N    : constant Natural := Natural'Min (G.Pause_Count, Pause_Sample_Count);
                     Work : Pause_Sample_Array := G.Pause_Samples;
                     Gap  : Natural := N / 2;
                     Tmp  : Interfaces.Unsigned_64;
                     J    : Natural;
                  begin
                     if N = 0 then
                        return 0;
                     end if;
                     while Gap > 0 loop
                        for K in Gap .. N - 1 loop
                           Tmp := Work (K);
                           J := K;
                           while J >= Gap and then Work (J - Gap) > Tmp loop
                              Work (J) := Work (J - Gap);
                              J := J - Gap;
                           end loop;
                           Work (J) := Tmp;
                        end loop;
                        Gap := Gap / 2;
                     end loop;
                     return Work (Natural'Min (N - 1, (N * Q + 99) / 100 - 1));
                  end Percentile;
                  function Buckets (G : Gc_Stat) return String is
                     Text : Unbounded_String;
                  begin
                     for K in G.Bucket_Passes'Range loop
                        if G.Bucket_Passes (K) > 0 then
                           Append (Text, Img (Interfaces.Unsigned_64 (K)) & ":"
                                   & Img (Interfaces.Unsigned_64 (G.Bucket_Passes (K))) & ":"
                                   & Img (G.Bucket_Ns (K)) & ";");
                        end if;
                     end loop;
                     return To_String (Text);
                  end Buckets;
               begin
                  M.Shared.Console.Put_Line
                    ("gc worker=" & Img (Interfaces.Unsigned_64 (I))
                     & " passes=" & Img (Interfaces.Unsigned_64 (S.Passes))
                     & " heaps_walked=" & Img (Interfaces.Unsigned_64 (S.Heaps_Walked))
                     & " major_heaps=" & Img (Interfaces.Unsigned_64 (S.Major_Heaps))
                     & " freed_minor=" & Img (Interfaces.Unsigned_64 (S.Freed_Minor))
                     & " freed_major=" & Img (Interfaces.Unsigned_64 (S.Freed_Major))
                     & " pause_total_ns=" & Img (S.Pause_Total_Ns)
                     & " pause_major_ns=" & Img (S.Pause_Major_Ns)
                     & " allocs=" & Img (Interfaces.Unsigned_64 (S.Allocs_Total))
                     & " young_seen=" & Img (Interfaces.Unsigned_64 (S.Young_Seen))
                     & " young_survived=" & Img (Interfaces.Unsigned_64 (S.Young_Survived))
                     & " mark_ns=" & Img (S.Mark_Total_Ns)
                     & " minor_passes=" & Img (Interfaces.Unsigned_64 (S.Minor_Passes))
                     & " major_passes=" & Img (Interfaces.Unsigned_64 (S.Major_Passes))
                     & " freed_bytes=" & Img (Interfaces.Unsigned_64 (S.Freed_Bytes))
                     & " alloc_bytes=" & Img (Interfaces.Unsigned_64 (S.Alloc_Bytes))
                     & " promoted=" & Img (Interfaces.Unsigned_64 (S.Promoted))
                     & " objects_scanned=" & Img (Interfaces.Unsigned_64 (S.Objects_Scanned))
                     & " refs_scanned=" & Img (Interfaces.Unsigned_64 (S.Refs_Scanned))
                     & " remembered_scanned=" & Img (Interfaces.Unsigned_64 (S.Remembered_Scanned))
                     & " violations=" & Img (Interfaces.Unsigned_64 (S.Violations))
                     & " buckets=" & Buckets (S)
                     & " foreign_walks=" & Img (Interfaces.Unsigned_64 (S.Foreign_Walks))
                     & " pause_max_ns=" & Img (S.Pause_Max_Ns)
                     & " pause_p50_ns=" & Img (Percentile (S, 50))
                     & " pause_p95_ns=" & Img (Percentile (S, 95))
                     & " pause_p99_ns=" & Img (Percentile (S, 99))
                     & " migrations=" & Img (Interfaces.Unsigned_64 (M.Shared.Migr_Stats (I).Count))
                     & " migrated_entries="
                     & Img (Interfaces.Unsigned_64 (M.Shared.Migr_Stats (I).Entries)));
               end;
            end loop;
            M.Shared.Console.Flush_All;
         end if;

         Lang.VM.Jit.Drain;
         if M.Jit_Stats then
            M.Shared.Console.Put_Line (Lang.VM.Jit.Report);
         end if;
         if M.Jit_Deopts then
            declare
               Names : Lang.VM.Jit.Name_List (0 .. M.Prog.Funcs.all'Length) :=
                 (others => Ada.Strings.Unbounded.Null_Unbounded_String);
            begin
               for C in M.Func_Names.Iterate loop
                  if Name_Maps.Element (C) <= M.Prog.Funcs.all'Length then
                     Names (Name_Maps.Element (C)) :=
                       Ada.Strings.Unbounded.To_Unbounded_String (Name_Maps.Key (C));
                  end if;
               end loop;
               M.Shared.Console.Put_Line (Lang.VM.Jit.Deopt_Report (Names));
            end;
            M.Shared.Console.Flush_All;
         end if;
      end;
   end Run;
