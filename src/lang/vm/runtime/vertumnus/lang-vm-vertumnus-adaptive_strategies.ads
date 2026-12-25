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

   type Workload_Class is
     (Wc_Short_Lived,   
      Wc_Long_Lived,    
      Wc_Bursty,        
      Wc_Large_Object,  
      Wc_Mixed,         
      Wc_Unknown);      

   type Workload_Signals is record
      Allocation_Rate   : Natural := 0;    
      Alloc_Bytes       : Natural := 0;    
      Survival_Rate     : Long_Float := 0.0;
      Promotion_Rate    : Long_Float := 0.0;
      Pause_Time_Ns     : Long_Float := 0.0;
      Mutator_Util      : Long_Float := 1.0;
      Fragmentation     : Long_Float := 0.0;
      Large_Object_Pct  : Long_Float := 0.0;
      Window_Ns         : Long_Float := 0.0;
   end record;

   type GC_Policy_Hint is record
      Strategy          : Lang.VM.Gc_Policy.Strategy_Kind := Lang.VM.Gc_Policy.Strat_StopTheWorld;
      Promotion         : Positive := 1;
      Minors_Per_Major  : Positive := 9;
      Growth_Pct        : Positive := 200;
      Growth_Base       : Natural := 64;
      Mark_Workers      : Natural := 0;
      Reason            : String (1 .. 128) := (others => ' ');
      Confidence        : Long_Float := 0.0;
   end record;

   procedure Record_Pass_Signals (P : Lang.VM.Machine.Process_Access;
                                  Allocs : Natural; Alloc_Bytes : Natural;
                                  Young_Seen : Natural; Young_Survived : Natural;
                                  Promoted : Natural; Pause_Ns : Natural;
                                  Fragmentation : Long_Float := 0.0);

   function Classify_Workload (P : Lang.VM.Machine.Process_Access) return Workload_Class;

   function Compute_GC_Policy_Hint (P : Lang.VM.Machine.Process_Access;
                                    Cur : Lang.VM.Gc_Policy.Params)
                                     return GC_Policy_Hint;

   procedure Apply_Policy (M : Lang.VM.Machine.Machine;
                           P : Lang.VM.Machine.Process_Access;
                           Hint : GC_Policy_Hint);

   function Current_Class (P : Lang.VM.Machine.Process_Access) return Workload_Class;

end Lang.VM.Vertumnus.Adaptive_Strategies;
