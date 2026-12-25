with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Lang.VM.Observation; use Lang.VM.Observation;
with Lang.VM.Allocation_Site; use Lang.VM.Allocation_Site;
with Lang.VM.Layout_Conversion; use Lang.VM.Layout_Conversion;
with Lang.VM.Machine; use Lang.VM.Machine;
with Interfaces;

package Lang.VM.GC_Adaptive is

   pragma Assertion_Policy (Check);

   use Interfaces;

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
      Remembered_Set_Size: Natural := 0;
      Pause_Time_Ns     : Nanoseconds := 0;
      Mutator_Util      : Long_Float := 1.0;
      Fragmentation     : Long_Float := 0.0;
      Large_Object_Pct  : Long_Float := 0.0;
      Window_Ns         : Nanoseconds := 0;
   end record;

   type Policy_Decision is record
      Strategy          : Strategy_Kind := Strat_StopTheWorld;
      Promotion         : Positive := 1;
      Minors_Per_Major  : Positive := 9;
      Growth_Pct        : Positive := 200;
      Growth_Base       : Natural := 64;
      Mark_Workers      : Natural := 0;
      Region_Select     : Natural := 1;
      Reason            : String (1 .. 128) := (others => ' ');
      Confidence        : Long_Float := 0.0;
   end record;

   procedure Record_Pass (P : Process_Access; Sample : Gc_Policy.Pass_Sample);

   function Classify_Workload (P : Process_Access) return Workload_Class;

   function Compute_Policy (P : Process_Access; Cur : Params)
                            return Policy_Decision;

   procedure Apply_Policy (P : Process_Access; Decision : Policy_Decision);

   function GC_Priority_Over_Migration (P : Process_Access) return Boolean;

   function Concurrent_Moving_Gated (P : Process_Access) return Boolean;

   function Current_Class (P : Process_Access) return Workload_Class;

   function Report return String;

private

   type Workload_History is record
      Class          : Workload_Class := Wc_Unknown;
      Signals        : Workload_Signals;
      Last_Classified_Ns : Nanoseconds := 0;
      Confidence     : Long_Float := 0.0;
   end record;

   Current_Workload : Workload_History;

end Lang.VM.GC_Adaptive;
