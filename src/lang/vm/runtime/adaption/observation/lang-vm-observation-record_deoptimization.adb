separate (Lang.VM.Observation)
procedure Record_Deoptimization (Worker : Positive; N : Counter := 1) is
begin
   if Observation_Tier >= 2 then
      Counter_State.Accumulate (Worker, Deoptimization, N);
   end if;
end Record_Deoptimization;
