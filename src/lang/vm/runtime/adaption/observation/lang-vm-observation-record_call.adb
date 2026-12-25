separate (Lang.VM.Observation)
procedure Record_Call (Worker : Positive; N : Counter := 1) is
begin
   if Observation_Tier >= 1 then
      Counter_State.Accumulate (Worker, Counter_Call, N);
   end if;
end Record_Call;
