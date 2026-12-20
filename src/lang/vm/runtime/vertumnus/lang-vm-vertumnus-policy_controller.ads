with Lang.VM.Machine;
with Lang.VM.Vertumnus.State;
with Lang.VM.Vertumnus.Observation;

-- a candidate is ran as a trial, a trial reverts on a constraint breach, on J above 1 plus the band, when the trial runs out
-- of windows, or on an invariant violation 
package Lang.VM.Vertumnus.Policy_Controller is

   procedure Decide (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                     S : Observation.Summary; Epoch : Natural);
   function Objective (T, Ref : Observation.Terms; P : Profile_Kind) return Long_Float;

end Lang.VM.Vertumnus.Policy_Controller;
