separate (Lang.VM.Observation)
procedure Record_Native_Transition (Worker : Positive; N : Counter := 1) is
begin
   if Observation_Tier >= 3 then
      Counter_State.Accumulate (Worker, Native_Transition, N);
   end if;
end Record_Native_Transition;
