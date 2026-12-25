with Lang.VM.Machine;
with Lang.VM.Specialization;
with Lang.VM.Vertumnus.Policy;
with Lang.VM.Vertumnus.State;
with Lang.VM.Vertumnus.Observation;

package Lang.VM.Vertumnus.Adaptive_Strategies is


   type Hot_Path_Kind is (HP_Allocation, HP_Survival, HP_Pause, HP_Region);

   type Hot_Path is record
      Kind       : Hot_Path_Kind;
      Func_Id    : Natural;
      Call_Site  : Natural;
      Hit_Count  : Natural;
      Last_Hit   : Natural;
      Threshold  : Natural;
      Active     : Boolean := False;
   end record;

   type Hot_Path_Table is array (Positive range <>) of Hot_Path;

   function Detect_Hot_Paths (S : Observation.Summary; C : State.Controller;
                              Max_Paths : Positive := 8) return Hot_Path_Table;

   procedure Trigger_Specialization (M : in out Lang.VM.Machine.Machine;
                                     C : in out State.Controller;
                                     S : Observation.Summary;
                                     Func_Id : Natural);

   function Should_Specialize (S : Observation.Summary; Func_Id : Natural) return Boolean;

   function Region_Class_Hint (S : Observation.Summary) return Lang.VM.Gc_Policy.Region_Class;

   type Version_Selector is record
      Func_Id  : Natural;
      Guard    : Natural;
      Version  : Natural;
      Active   : Boolean := False;
   end record;

   procedure Register_Version (Func_Id : Natural; Guard_Value : Natural; Version_Id : Natural);
   function Select_Version (Func_Id : Natural; Guard_Value : Natural) return Natural;

end Lang.VM.Vertumnus.Adaptive_Strategies;
