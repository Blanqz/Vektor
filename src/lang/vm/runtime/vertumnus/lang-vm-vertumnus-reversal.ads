with Lang.VM.Machine;
with Lang.VM.Vertumnus.State;

-- if the reversal itself fails, the collector drops to the baseline
-- in conservative mode with adaptation suspended, and a critical record is written.
package Lang.VM.Vertumnus.Reversal is

   type Trigger_Kind is (Trig_Invariant, Trig_Constraint, Trig_J_Degradation,
                         Trig_No_Advantage, Trig_Operator);

   function Trigger_Name (T : Trigger_Kind) return String;

   procedure Revert (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                     Trigger : Trigger_Kind; Epoch : Natural;
                     J_Mean, J_Se : Long_Float);

   procedure Enter_Conservative (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                                 Reason : String; Epoch : Natural);

end Lang.VM.Vertumnus.Reversal;
