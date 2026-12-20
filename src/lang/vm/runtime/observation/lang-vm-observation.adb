with Ada.Numerics.Long_Elementary_Functions;
with Ada.Text_IO;
with Interfaces;

package body Lang.VM.Observation is

   use Ada.Numerics.Long_Elementary_Functions;
   use type Interfaces.Unsigned_64;
   use Ada.Real_Time;
   
   protected Counter_State is
      procedure Accumulate (Worker : Positive; Kind : Event_Kind; N : Counter := 1;
                            Bytes : Counter := 0; Pause_Ns : Nanoseconds := 0);
      function Snapshot (Worker_Count : Positive) return Snapshot_Record;
      function Generation return Nanoseconds;
      procedure Reset;
      function Now return Nanoseconds;
      procedure Advance_Clock (N : Nanoseconds := 1);
   private
      Shards    : Worker_Shards;
      Gen_Count : Nanoseconds := 0;
      Wall_Ns   : Nanoseconds := 0;
      Tick      : Nanoseconds := 0;   
   end Counter_State;

   protected body Counter_State is

      procedure Accumulate (Worker : Positive; Kind : Event_Kind; N : Counter := 1;
                            Bytes : Counter := 0; Pause_Ns : Nanoseconds := 0) is
      begin
         Advance_Clock;
         Gen_Count := Now;
         Wall_Ns    := Gen_Count;

         case Kind is
            when Counter_Call =>
               Shards (Worker).Calls := Shards (Worker).Calls + N;
            when Counter_Backedge =>
               Shards (Worker).Backedges := Shards (Worker).Backedges + N;
            when Counter_Allocation =>
               Shards (Worker).Allocations := Shards (Worker).Allocations + 1;
               Shards (Worker).Alloc_Bytes := Shards (Worker).Alloc_Bytes + Bytes;
            when Collection_Activity =>
               Shards (Worker).Collections := Shards (Worker).Collections + 1;
               Shards (Worker).Pause_Ns := Shards (Worker).Pause_Ns + Pause_Ns;
            when Scheduling =>
               Shards (Worker).Scheduling_Events := Shards (Worker).Scheduling_Events + N;
            when Deoptimization =>
               Shards (Worker).Deoptimizations := Shards (Worker).Deoptimizations + N;
            when Native_Transition =>
               null; 
            when Argument_Tag | Call_Target | Object_Lifetime | Contention =>
               null; 
         end case;
      end Accumulate;

      function Snapshot (Worker_Count : Positive) return Snapshot_Record is
         Gen1, Gen2 : Nanoseconds;
         Start_Ns   : Nanoseconds;
         Result     : Snapshot_Record;
      begin
         loop
            Gen1 := Gen_Count;
            Start_Ns := Wall_Ns;

            Result.Total_Calls       := 0;
            Result.Total_Backedges   := 0;
            Result.Total_Allocations := 0;
            Result.Total_Alloc_Bytes := 0;
            Result.Total_Pause_Ns    := 0;
            Result.Total_Collections := 0;

            for I in 1 .. Worker_Count loop
               Result.Total_Calls       := Result.Total_Calls       + Shards (I).Calls;
               Result.Total_Backedges   := Result.Total_Backedges   + Shards (I).Backedges;
               Result.Total_Allocations := Result.Total_Allocations + Shards (I).Allocations;
               Result.Total_Alloc_Bytes := Result.Total_Alloc_Bytes + Shards (I).Alloc_Bytes;
               Result.Total_Pause_Ns    := Result.Total_Pause_Ns    + Shards (I).Pause_Ns;
               Result.Total_Collections := Result.Total_Collections + Shards (I).Collections;
            end loop;

            Result.Window_Start_Ns   := Start_Ns;
            Result.Window_End_Ns     := Now;
            Result.Worker_Count      := Worker_Count;
            Result.Generation        := Gen1;

            Gen2 := Gen_Count;
            exit when Gen1 = Gen2;
         end loop;
         return Result;
      end Snapshot;

      function Generation return Nanoseconds is (Gen_Count);

      procedure Reset is
      begin
         Shards := (others => (Calls => 0, Backedges => 0, Allocations => 0,
                               Alloc_Bytes => 0, Collections => 0,
                               Pause_Ns => 0, Scheduling_Events => 0,
                               Deoptimizations => 0));
         Gen_Count := 0;
         Wall_Ns    := 0;
         Tick       := 0;
      end Reset;

      function Now return Nanoseconds is
      begin
         return Tick;
      end Now;

      procedure Advance_Clock (N : Nanoseconds := 1) is
      begin
         Tick := Tick + N;
      end Advance_Clock;

   end Counter_State;
   
   function Now return Nanoseconds is
   begin
      return Counter_State.Now;
   end Now;

   function Snapshot (Worker_Count : Positive) return Snapshot_Record is
   begin
      return Counter_State.Snapshot (Worker_Count);
   end Snapshot;

   function Current_Generation return Nanoseconds is
   begin
      return Counter_State.Generation;
   end Current_Generation;

   procedure Reset is
   begin
      Counter_State.Reset;
   end Reset;

   procedure Record_Call (Worker : Positive; N : Counter := 1) is
   begin
      if Observation_Tier >= 1 then
         Counter_State.Accumulate (Worker, Counter_Call, N);
      end if;
   end Record_Call;

   procedure Record_Backedge (Worker : Positive; N : Counter := 1) is
   begin
      if Observation_Tier >= 1 then
         Counter_State.Accumulate (Worker, Counter_Backedge, N);
      end if;
   end Record_Backedge;

   procedure Record_Allocation (Worker : Positive; Bytes : Counter) is
   begin
      if Observation_Tier >= 1 then
         Counter_State.Accumulate (Worker, Counter_Allocation, 0, Bytes);
      end if;
   end Record_Allocation;

   procedure Record_Collection (Worker : Positive; Pause_Ns : Nanoseconds) is
   begin
      if Observation_Tier >= 1 then
         Counter_State.Accumulate (Worker, Collection_Activity, 0, 0, Pause_Ns);
      end if;
   end Record_Collection;

   procedure Record_Scheduling (Worker : Positive; N : Counter := 1) is
   begin
      if Observation_Tier >= 2 then
         Counter_State.Accumulate (Worker, Scheduling, N);
      end if;
   end Record_Scheduling;

   procedure Record_Deoptimization (Worker : Positive; N : Counter := 1) is
   begin
      if Observation_Tier >= 2 then
         Counter_State.Accumulate (Worker, Deoptimization, N);
      end if;
   end Record_Deoptimization;

   procedure Record_Native_Transition (Worker : Positive; N : Counter := 1) is
   begin
      if Observation_Tier >= 3 then
         Counter_State.Accumulate (Worker, Native_Transition, N);
      end if;
   end Record_Native_Transition;
   
   function Decay_Value (Value : Long_Float; Last_Ns, Now_Ns : Nanoseconds) return Long_Float is
      Elapsed : constant Long_Float := Long_Float (Now_Ns - Last_Ns);
      Half    : constant Long_Float := Long_Float (Decay_Half_Life_Ns);
   begin
      if Half <= 0.0 or else Now_Ns <= Last_Ns then
         return Value;
      end if;
      return Value * Exp (-0.6931471805599453 * Elapsed / Half);
   end Decay_Value;
   
   procedure Register_Id (Table : in out Id_Table; Id : Stable_Id; Kind : Id_Kind;
                          Location : Source_Text := (others => ' ');
                       Offset : Natural := 0) is
   begin
      Table.Entries (Natural (Id)).Kind             := Kind;
      Table.Entries (Natural (Id)).Value            := Id;
      Table.Entries (Natural (Id)).Source_Location  := Location;
      Table.Entries (Natural (Id)).Bytecode_Offset  := Offset;
      Table.Entries (Natural (Id)).Generation       :=
         Table.Entries (Natural (Id)).Generation + 1;
      Table.Entries (Natural (Id)).Last_Observed_Ns := Counter_State.Now;
      Table.Entries (Natural (Id)).In_Use           := True;
   end Register_Id;

   procedure Observe_Id (Table : in out Id_Table; Id : Stable_Id; Now_Ns : Nanoseconds) is
   begin
      Table.Entries (Natural (Id)).Last_Observed_Ns := Now_Ns;
      Table.Entries (Natural (Id)).Generation       :=
         Table.Entries (Natural (Id)).Generation + 1;
   end Observe_Id;

   function Last_Observed (Table : Id_Table; Id : Stable_Id) return Nanoseconds is
   begin
      return Table.Entries (Natural (Id)).Last_Observed_Ns;
   end Last_Observed;

   function Is_Stale (Table : Id_Table; Id : Stable_Id; Now_Ns : Nanoseconds) return Boolean is
   begin
      return (if Now_Ns >= Table.Entries (Natural (Id)).Last_Observed_Ns
              then (Now_Ns - Table.Entries (Natural (Id)).Last_Observed_Ns) > Stale_Threshold_Ns
              else True);
   end Is_Stale;

   
   function Shifted (A, VA : Long_Float; NA : Natural;
                     B, VB : Long_Float; NB : Natural) return Boolean is
      Diff : constant Long_Float := abs (A - B);
      Rel  : constant Long_Float := 0.10 * Long_Float'Max (abs A, abs B) + 0.01;
      SE2  : constant Long_Float :=
        (if NA > 0 then VA / Long_Float (NA) else 0.0)
        + (if NB > 0 then VB / Long_Float (NB) else 0.0);
   begin
      if Diff <= Rel then
         return False;
      end if;
      if SE2 <= 0.0 then
         return True;
      end if;
      return Diff / Sqrt (SE2) > 3.0;
   end Shifted;

   function Phase_Changed (Prev, Cur : Summary) return Boolean is
   begin
      if Prev.Calls > 0 and then Cur.Calls > 0
        and then Shifted (Long_Float (Prev.Calls), 0.0, Natural (Prev.Calls),
                          Long_Float (Cur.Calls),  0.0, Natural (Cur.Calls))
      then
         return True;
      end if;
      if Shifted (Prev.Alloc_Rate, 0.0, 1, Cur.Alloc_Rate, 0.0, 1) then
         return True;
      end if;
      if Shifted (Prev.Pause_Max_Ms, 0.0, 1, Cur.Pause_Max_Ms, 0.0, 1) then
         return True;
      end if;
      if Shifted (Prev.Survival, 0.0, 1, Cur.Survival, 0.0, 1) then
         return True;
      end if;
      return Shifted (Prev.Ref_Density, 0.0, 1, Cur.Ref_Density, 0.0, 1);
   end Phase_Changed;
   
   function Record_Size (Kind : Record_Kind) return Natural is
   begin
      return Profile_Record'Size / 8;
   end Record_Size;

   function Can_Admit (Kind : Record_Kind; Bytes : Natural) return Boolean is
   begin
      return Obs_Mem_Used + Bytes <= Obs_Mem_Max_Bytes;
   end Can_Admit;

   function Admit (Kind : Record_Kind; Worker : Positive; Ts_Ns : Nanoseconds;
                   Value : Long_Float; Payload : Interfaces.Unsigned_64 := 0)
                   return Boolean is
      Idx : Natural;
   begin
      if Kind /= Counter_Call_R and then Kind /= Counter_Backedge_R
         and then Kind /= Counter_Allocation_R and then Kind /= Collection_Activity_R
         and then Observation_Tier < 2 then
         return False;
      end if;

      if not Can_Admit (Kind, Record_Size (Kind)) then
         return False;
      end if;

      if Record_Stores (Kind).Count >= Max_Records then
         Idx := Record_Stores (Kind).Head;
         Record_Stores (Kind).Head :=
           (Record_Stores (Kind).Head + 1) mod Max_Records;
         Record_Stores (Kind).Bytes :=
           Record_Stores (Kind).Bytes - Record_Size (Kind);
      else
         Idx := (Record_Stores (Kind).Head + Record_Stores (Kind).Count)
           mod Max_Records;
         Record_Stores (Kind).Count := Record_Stores (Kind).Count + 1;
      end if;

      Record_Stores (Kind).Buffer (Idx).Kind     := Kind;
      Record_Stores (Kind).Buffer (Idx).Worker   := Worker;
      Record_Stores (Kind).Buffer (Idx).Ts_Ns    := Ts_Ns;
      Record_Stores (Kind).Buffer (Idx).Value    := Value;
      Record_Stores (Kind).Buffer (Idx).Payload  := Payload;
      Record_Stores (Kind).Bytes := Record_Stores (Kind).Bytes + Record_Size (Kind);

      Obs_Mem_Used := Obs_Mem_Used + Record_Size (Kind);
      return True;
   end Admit;

   function Admission_Statistics return Admission_Stats is
   begin
      return (Admitted => Natural (Obs_Mem_Used / Record_Size (Counter_Call_R)),
              Rejected => 0,
              Bytes_Used => Obs_Mem_Used);
   end Admission_Statistics;
   
   procedure Export_Profiles (Path : String) is
      Export_File : Ada.Text_IO.File_Type;
      Snap  : constant Snapshot_Record := Counter_State.Snapshot (Max_Workers);
      Now_Ns : constant Nanoseconds := Counter_State.Now;
   begin
      Ada.Text_IO.Create (Export_File, Ada.Text_IO.Out_File, Path);
      Ada.Text_IO.Put_Line (Export_File, "{");
      Ada.Text_IO.Put (Export_File, "  ""version"": 1,");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""tier"": " & Natural'Image (Observation_Tier) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""window_start_ns"": " & Nanoseconds'Image (Snap.Window_Start_Ns) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""window_end_ns"": " & Nanoseconds'Image (Snap.Window_End_Ns) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""worker_count"": " & Positive'Image (Snap.Worker_Count) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""generation"": " & Nanoseconds'Image (Snap.Generation) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""total_calls"": " & Natural'Image (Snap.Total_Calls) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""total_backedges"": " & Natural'Image (Snap.Total_Backedges) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""total_allocations"": " & Natural'Image (Snap.Total_Allocations) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""total_alloc_bytes"": " & Natural'Image (Snap.Total_Alloc_Bytes) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""total_pause_ns"": " & Nanoseconds'Image (Snap.Total_Pause_Ns) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""total_collections"": " & Natural'Image (Snap.Total_Collections) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""obs_mem_used_bytes"": " & Natural'Image (Obs_Mem_Used) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""obs_mem_max_bytes"": " & Natural'Image (Obs_Mem_Max_Bytes) & ",");
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put (Export_File, "  ""now_ns"": " & Nanoseconds'Image (Now_Ns));
      Ada.Text_IO.New_Line (Export_File);
      Ada.Text_IO.Put_Line (Export_File, "}");
      Ada.Text_IO.Close (Export_File);
   end Export_Profiles;

end Lang.VM.Observation;
