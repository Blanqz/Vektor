with Lang.VM.Machine;
with Lang.VM.Gc_Policy;
with Lang.VM.Vertumnus.Policy;

package Lang.VM.Vertumnus.Transition_Manager is

   type Protocol_Class is (Proto_Incremental, Proto_Handshake, Proto_Safepoint, Proto_DrainThenSwitch);

   function Protocol_Name (P : Protocol_Class) return String;

   function Classify (From, To : Lang.VM.Gc_Policy.Params) return Protocol_Class;

   procedure Prepare_Transition (M : in out Lang.VM.Machine.Machine; Id : Policy.Id_Range;
                                 Protocol : out Protocol_Class);

   procedure Complete_Transition (M : in out Lang.VM.Machine.Machine; Id : Policy.Id_Range;
                                  Protocol : out Protocol_Class);

   procedure Arm_Shadow_Barrier (M : in out Lang.VM.Machine.Machine;
                                  Slot, Field : Natural; Old_Value : Lang.VM.Machine.TW);

   procedure Disarm_Shadow_Barrier (M : in out Lang.VM.Machine.Machine);

   function Verify_Shadow_Barrier (M : Lang.VM.Machine.Machine) return Boolean;

   procedure Set_Handshake_Deadline (P : Lang.VM.Machine.Process_Access; Deadline : Natural);

   function Handshake_Timed_Out (P : Lang.VM.Machine.Process_Access; Now : Natural) return Boolean;

   procedure Handshake_Ack (P : Lang.VM.Machine.Process_Access);

end Lang.VM.Vertumnus.Transition_Manager;
