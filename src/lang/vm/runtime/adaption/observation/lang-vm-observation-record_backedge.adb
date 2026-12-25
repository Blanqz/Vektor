separate (Lang.VM.Observation)
procedure Record_Backedge (Worker : Positive; N : Counter := 1) is
begin
   if Observation_Tier >= 1 then
      Counter_State.Accumulate (Worker, Counter_Backedge, N);
   end if;
end Record_Backedge;
