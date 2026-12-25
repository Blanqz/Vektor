with Ada.Real_Time;
with Interfaces;
with Lang.VM.Vertumnus.Policy;
with Lang.VM.Vertumnus.Observation;

package Lang.VM.Vertumnus.State is

   type Mode_Kind is (Mode_Normal, Mode_Trial, Mode_Conservative);

   type Id_Counts is array (Policy.Id_Range) of Natural;
   type Id_Sums   is array (Policy.Id_Range) of Long_Float;
   type Id_Flags  is array (Policy.Id_Range) of Boolean;

   type Hist_Array is array (1 .. 64) of Long_Float;

   type Conf_Array    is array (Policy.Id_Range) of Long_Float;
   type Last_Obs_Array is array (Policy.Id_Range) of Natural;
   type Phase_Id_Array is array (Policy.Id_Range) of Policy.Phase_Id;

   type Signal_Yield_Array is array (Policy.Id_Range) of Long_Float;

   type Profiling_Tier is (Tier_Off, Tier_Baseline, Tier_Low_Cost, Tier_Sampled, Tier_Targeted, Tier_Experimental);
   type Control_Dimension is (Dim_Observation, Dim_Exploration, Dim_Commitment);

   type Dimension_Control is record
      Observation : Natural range 0 .. 4 := 1;
      Exploration : Natural range 0 .. 4 := 1;
      Commitment  : Natural range 0 .. 4 := 1;
   end record;

   type Dimension_Preset is record
      Observation : Natural range 0 .. 4;
      Exploration : Natural range 0 .. 4;
      Commitment  : Natural range 0 .. 4;
   end record;

   type Controller is record
      Profile         : Profile_Kind := Prof_Balanced;
      Adaptive        : Boolean := False;   --  given by --vertumnus 
      Pinned          : Boolean := False;   --  given by --vertumnus-pin 
      Suspended       : Boolean := False;   
      Fault_Reversal  : Boolean := False;   
      Mode            : Mode_Kind := Mode_Normal;
      Active          : Policy.Id_Range := 0;
      Known_Good      : Policy.Id_Range := 0;
      Previous_Good   : Policy.Id_Range := 0;
      Candidate       : Policy.Id_Range := 0;
      Trial_Protocol  : Natural := 0;

      Acc             : Observation.Accumulator;
      Acc_Started     : Boolean := False;
      Acc_Start       : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
      Pending_Tag     : Boolean := False;  
      Observe         : Boolean := False;   
      Prev            : Observation.Summary;
      Have_Prev       : Boolean := False;
      Phase_Cooldown  : Natural := 0;

      Windows         : Natural := 0;       
      Ref             : Observation.Terms;  
      Ref_Set         : Boolean := False;

      Steady_N        : Natural := 0;       
      Steady_Hist     : Hist_Array := (others => 0.0);  
      Trial_Hist      : Hist_Array := (others => 0.0);  
      Steady_Sum      : Long_Float := 0.0;
      Steady_Sq       : Long_Float := 0.0;
      Trial_Windows   : Natural := 0;      
      Trial_Total     : Natural := 0;       
      J_N             : Natural := 0;
      J_Sum           : Long_Float := 0.0;
      J_Sq            : Long_Float := 0.0;
      Trial_Terms     : Observation.Terms;  
      Persist         : Natural := 0;       
      Breach          : Natural := 0;       
      Predicted       : Long_Float := 1.0;  
      Side_Cand       : Boolean := True;   
      Block_Sum       : Observation.Terms;  
      Block_N         : Natural := 0;
      Cand_Block      : Observation.Terms;  
      Cand_Valid      : Boolean := False;
      Pred_From_History : Boolean := False;

      Hist_N          : State.Id_Counts := (others => 0);
      Hist_Sum        : State.Id_Sums := (others => 0.0);
      Reverts         : State.Id_Counts := (others => 0);
      Rejects         : State.Id_Counts := (others => 0);
      Retired         : State.Id_Flags := (others => False);

      Pred_Err_Sum    : Long_Float := 0.0;
      Pred_N          : Natural := 0;

      Transitions     : Natural := 0;
      Retained        : Natural := 0;
      Reversals       : Natural := 0;
      Conservative    : Boolean := False;
      Violation_Total : Natural := 0;
      Overhead_Ns     : Interfaces.Unsigned_64 := 0;
      Wall_Ns         : Interfaces.Unsigned_64 := 0;

      Survival_Promo_Active   : Boolean := False;
      Survival_Promo_Last_Adj : Natural := 0;
      Survival_Hist_N         : Natural := 0;
      Survival_Hist_Sum       : Long_Float := 0.0;
      Survival_Hist_Sq        : Long_Float := 0.0;

      Policy_Evidence   : Id_Counts := (others => 0);  
      Policy_Confidence : Conf_Array := (others => 0.0);
      Policy_Last_Obs   : Last_Obs_Array := (others => 0);
      Policy_Phase_Id   : Phase_Id_Array := (others => 0);
      Current_Phase     : Policy.Phase_Id := 0;
      Phase_Start_Window : Natural := 0;
      Samples_In_Phase  : Natural := 0;
      Global_Decay_Rate : Long_Float := Policy.Default_Decay_Rate;

      Current_Tier      : Profiling_Tier := Tier_Low_Cost;
      Signal_Yield        : Signal_Yield_Array := (others => 0.0);
      Signal_Cost         : Signal_Yield_Array := (others => 0.0);
      Signal_Accepted     : Signal_Yield_Array := (others => 0.0);
      Signal_Proposed     : Signal_Yield_Array := (others => 0.0);
      Dim_Control         : Dimension_Control := (Observation => 1, Exploration => 1, Commitment => 1);
      Dim_Preset          : Dimension_Preset := (Observation => 1, Exploration => 1, Commitment => 1);
      Warmup_Complete     : Boolean := False;
      Progressive_Phase   : Natural := 0;
      Min_Residence       : Natural := 0;
      Cooldown_Remaining  : Natural := 0;
      Negative_Payback    : Long_Float := 0.0;
   end record;

   Overhead_Ceiling : constant Long_Float := 0.05;   

end Lang.VM.Vertumnus.State;
