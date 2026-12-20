with Lang.VM.Machine;
with Lang.VM.Gc_Policy;

package Lang.VM.Vertumnus is

   type Profile_Kind is (Prof_Throughput, Prof_Latency, Prof_Footprint,
                         Prof_Balanced, Prof_Constrained);

   procedure Enable_Adaptation;
   procedure Configure_Profile (Profile : Profile_Kind);
   procedure Pin (Id : Natural);
   procedure Suspend_Adaptation;
   procedure Set_Log (Path : String);
   procedure Load_Qualification (Path : String);
   procedure Inject_Fault (Name : String);

   function Adaptation_Enabled return Boolean;

   procedure On_Collection_End (M : in out Lang.VM.Machine.Machine;
                                S : Lang.VM.Gc_Policy.Pass_Sample);

   procedure Report (M : in out Lang.VM.Machine.Machine);

end Lang.VM.Vertumnus;
