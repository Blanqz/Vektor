separate (Lang.VM.Observation)
procedure Record_Allocation (Worker : Positive; Bytes : Counter) is
begin
   if Observation_Tier >= 1 then
      Counter_State.Accumulate (Worker, Counter_Allocation, 0, Bytes);
   end if;
end Record_Allocation;
