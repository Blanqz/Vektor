separate (Lang.VM.Observation)
procedure Record_Collection (Worker : Positive; Pause_Ns : Nanoseconds) is
begin
   if Observation_Tier >= 1 then
      Counter_State.Accumulate (Worker, Collection_Activity, 0, 0, Pause_Ns);
   end if;
end Record_Collection;
