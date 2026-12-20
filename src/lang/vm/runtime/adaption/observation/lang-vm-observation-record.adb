separate (Lang.VM.Observation)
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
