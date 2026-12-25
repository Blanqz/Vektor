with Interfaces;
with Lang.VM.Gc_Policy;

package Lang.VM.Vertumnus.Observation is

   type Terms is record
      T_App      : Long_Float := 0.0;  
      T_GC       : Long_Float := 0.0;  
      L_Pause_Ms : Long_Float := 0.0;  
      M_Over     : Long_Float := 0.0; 
      F_Frag     : Long_Float := 0.0;  
      Util       : Long_Float := 1.0;  
   end record;

   type Summary is record
      Passes            : Natural := 0;
      Majors            : Natural := 0;
      Wall_Ns           : Interfaces.Unsigned_64 := 0;
      Alloc_Rate        : Long_Float := 0.0;  
      Alloc_Per_Pass    : Long_Float := 0.0;  
      Survival          : Long_Float := 0.0;  
      Promotion_Rate    : Long_Float := 0.0;  
      Ref_Density       : Long_Float := 0.0; 
      Fragmentation     : Long_Float := 0.0;
      Mutator_Util      : Long_Float := 1.0;
      Pause_Max_Ms      : Long_Float := 0.0;
      Pause_Mean_Ms     : Long_Float := 0.0;
      Mark_Mean_Ms      : Long_Float := 0.0; 
      Memory_Pressure   : Long_Float := 0.0;  
      Reclaim_Eff       : Long_Float := 0.0;  
      Floating_Ratio    : Long_Float := 0.0;  
      Violations        : Natural := 0;
      Transition_Window : Boolean := False;
      Survival_Var      : Long_Float := 0.0;  
      Ref_Var           : Long_Float := 0.0;
      Alloc_Var         : Long_Float := 0.0;
      N_Survival        : Natural := 0;
      Region_Survival   : Long_Float := 0.0;  
      J_Terms           : Terms;             
      Confidence        : Long_Float := 0.0;   
   end record;

   type Accumulator is private;

   procedure Reset (A : out Accumulator);
   procedure Add
     (A             : in out Accumulator;
      S             : Lang.VM.Gc_Policy.Pass_Sample;
      In_Transition : Boolean);
   function Passes (A : Accumulator) return Natural;
   function Close
     (A          : Accumulator;
      Wall_Ns    : Interfaces.Unsigned_64;
      Threads    : Positive;
      Max_Memory : Natural) return Summary;

   function Phase_Changed (Prev, Cur : Summary) return Boolean;

private

   type Accumulator is record
      N              : Natural := 0;
      Majors         : Natural := 0;
      Has_Transition : Boolean := False;
      Allocs         : Natural := 0;
      Alloc_Bytes    : Natural := 0;
      Seen           : Natural := 0;
      Survived       : Natural := 0;
      Promoted       : Natural := 0;
      Freed_Bytes    : Natural := 0;
      Pause_Sum      : Interfaces.Unsigned_64 := 0;
      Pause_Max      : Interfaces.Unsigned_64 := 0;
      Mark_Sum       : Interfaces.Unsigned_64 := 0;
      Objs           : Natural := 0;
      Refs           : Natural := 0;
      Remembered_Sum : Natural := 0;
      Frag_Sum       : Long_Float := 0.0;
      Over_Sum       : Long_Float := 0.0;
      Float_Sum      : Long_Float := 0.0;
      Float_Live     : Long_Float := 0.0;
      Violations     : Natural := 0;
      Pressure_Sum   : Long_Float := 0.0;
      Surv_N         : Natural := 0;
      Surv_Sum       : Long_Float := 0.0;
      Surv_Sq        : Long_Float := 0.0;
      Region_Surv_Sum : Long_Float := 0.0;
      Region_Surv_N   : Natural := 0;
      Ref_N          : Natural := 0;
      Ref_Sum        : Long_Float := 0.0;
      Ref_Sq         : Long_Float := 0.0;
      Bytes_Sum      : Long_Float := 0.0;
      Bytes_Sq       : Long_Float := 0.0;
   end record;

end Lang.VM.Vertumnus.Observation;
