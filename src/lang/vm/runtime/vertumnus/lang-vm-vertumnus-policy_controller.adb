with Ada.Numerics.Long_Elementary_Functions;
with Interfaces;
with Lang.VM.Vertumnus.Decision_Record;
with Lang.VM.Vertumnus.Policy;
with Lang.VM.Vertumnus.Qualification;
with Lang.VM.Vertumnus.Reversal;
with Lang.VM.Vertumnus.Transition_Manager;

package body Lang.VM.Vertumnus.Policy_Controller is

   use Lang.VM.Vertumnus.Decision_Record;
   use Ada.Numerics.Long_Elementary_Functions;
   use type Interfaces.Unsigned_64;
   use type State.Mode_Kind;

   Eps_App   : constant Long_Float := 0.1;     
   Eps_GC    : constant Long_Float := 10.0;    
   Eps_L     : constant Long_Float := 0.5;     --  in milliseconds
   Eps_M     : constant Long_Float := 0.5;     
   Eps_F     : constant Long_Float := 0.05;    
   Ratio_Cap : constant Long_Float := 4.0;

   Min_Pairs : constant Positive := 4;

   function Ratio (X, R, Eps : Long_Float) return Long_Float is
     (Long_Float'Min (Ratio_Cap, Long_Float'Max (0.0, (X + Eps) / (R + Eps))));

   function Objective (T, Ref : Observation.Terms; P : Profile_Kind) return Long_Float is
      W : constant Policy.Weights := Policy.Weights_Of (P);
   begin
      return W.W_App * Ratio (T.T_App, Ref.T_App, Eps_App)
           + W.W_GC * Ratio (T.T_GC, Ref.T_GC, Eps_GC)
           + W.W_Pause * Ratio (T.L_Pause_Ms, Ref.L_Pause_Ms, Eps_L)
           + W.W_Mem * Ratio (T.M_Over, Ref.M_Over, Eps_M)
           + W.W_Frag * Ratio (T.F_Frag, Ref.F_Frag, Eps_F);
   end Objective;

   function Violates (T : Observation.Terms; L : Policy.Limits) return Boolean is
     (T.L_Pause_Ms > L.L_Max_Ms or else T.M_Over > L.M_Max or else T.Util < L.U_Min);

   procedure Adjust_Survival_Promo (C : in out State.Controller; S : Observation.Summary) is
      Over : constant Policy.Promo_Override := Policy.Promo_Override_Of (C.Profile);
      Survival_Metric : Long_Float;
   begin
      if not Over.Enabled then
         return;
      end if;
      if S.Region_Survival > 0.0 then
         Survival_Metric := S.Region_Survival;
      elsif S.N_Survival > 0 then
         Survival_Metric := S.Survival;
      else
         return;
      end if;
      if C.Survival_Promo_Active and then C.Windows - C.Survival_Promo_Last_Adj < 4 then
         return;
      end if;
      C.Survival_Hist_N := C.Survival_Hist_N + 1;
      C.Survival_Hist_Sum := C.Survival_Hist_Sum + Survival_Metric;
      C.Survival_Hist_Sq := C.Survival_Hist_Sq + Survival_Metric * Survival_Metric;
      declare
         Avg : constant Long_Float := C.Survival_Hist_Sum / Long_Float (C.Survival_Hist_N);
      begin
         if Avg > Over.Survival_High then
            if C.Active < Policy.Id_Range'Last then
               C.Survival_Promo_Active := True;
               C.Survival_Promo_Last_Adj := C.Windows;
               Write (Dec_Noop, C.Windows, 0, Policy.Profile_Name (C.Profile), C.Active, C.Active,
                      "promo", "survival-high",
                      Avg, 0.0, 0.0, "survival-promotion",
                      "survival " & Long_Float'Image (Avg) & " above " & Long_Float'Image (Over.Survival_High)
                      & "; consider higher promotion threshold");
            end if;
         elsif Avg < Over.Survival_Low then
            if C.Active > 0 then
               C.Survival_Promo_Active := True;
               C.Survival_Promo_Last_Adj := C.Windows;
               Write (Dec_Noop, C.Windows, 0, Policy.Profile_Name (C.Profile), C.Active, C.Active,
                      "promo", "survival-low",
                      Avg, 0.0, 0.0, "survival-promotion",
                      "survival " & Long_Float'Image (Avg) & " below " & Long_Float'Image (Over.Survival_Low)
                      & "; consider lower promotion threshold");
            end if;
         end if;
      end;
   end Adjust_Survival_Promo;

   function Blend (Old, New_T : Observation.Terms) return Observation.Terms is
      A : constant Long_Float := 0.25;
   begin
      return (T_App => (1.0 - A) * Old.T_App + A * New_T.T_App,
              T_GC => (1.0 - A) * Old.T_GC + A * New_T.T_GC,
              L_Pause_Ms => (1.0 - A) * Old.L_Pause_Ms + A * New_T.L_Pause_Ms,
              M_Over => (1.0 - A) * Old.M_Over + A * New_T.M_Over,
              F_Frag => (1.0 - A) * Old.F_Frag + A * New_T.F_Frag,
              Util => (1.0 - A) * Old.Util + A * New_T.Util);
   end Blend;

   function Add (A, B : Observation.Terms) return Observation.Terms is
     (T_App => A.T_App + B.T_App, T_GC => A.T_GC + B.T_GC,
      L_Pause_Ms => A.L_Pause_Ms + B.L_Pause_Ms, M_Over => A.M_Over + B.M_Over,
      F_Frag => A.F_Frag + B.F_Frag, Util => A.Util + B.Util);

   function Scale (A : Observation.Terms; K : Long_Float) return Observation.Terms is
     (T_App => A.T_App * K, T_GC => A.T_GC * K, L_Pause_Ms => A.L_Pause_Ms * K,
      M_Over => A.M_Over * K, F_Frag => A.F_Frag * K, Util => A.Util * K);

   function Effective_N (X : State.Hist_Array; N : Natural) return Long_Float is
      Mean : Long_Float := 0.0;
      Den  : Long_Float := 0.0;
      Num  : Long_Float := 0.0;
      Rho  : Long_Float;
   begin
      if N < 3 then
         return Long_Float (N);
      end if;
      for I in 1 .. N loop
         Mean := Mean + X (I);
      end loop;
      Mean := Mean / Long_Float (N);
      for I in 1 .. N loop
         Den := Den + (X (I) - Mean) * (X (I) - Mean);
         if I > 1 then
            Num := Num + (X (I) - Mean) * (X (I - 1) - Mean);
         end if;
      end loop;
      Rho := (if Den > 0.0 then Num / Den else 0.0);
      Rho := Long_Float'Max (0.0, Long_Float'Min (0.95, Rho));
      return Long_Float'Max (1.0, Long_Float (N) * (1.0 - Rho) / (1.0 + Rho));
   end Effective_N;

   function Sample_Var (X : State.Hist_Array; N : Natural) return Long_Float is
      Mean : Long_Float := 0.0;
      Acc  : Long_Float := 0.0;
   begin
      for I in 1 .. N loop
         Mean := Mean + X (I);
      end loop;
      Mean := Mean / Long_Float (N);
      for I in 1 .. N loop
         Acc := Acc + (X (I) - Mean) * (X (I) - Mean);
      end loop;
      return Acc / Long_Float (N - 1);
   end Sample_Var;

   procedure Pair_Se (C : State.Controller; Se : out Long_Float) is
   begin
      if C.J_N < 2 then
         Se := Long_Float'Last;
         return;
      end if;
      Se := Sqrt (Sample_Var (C.Trial_Hist, C.J_N) / Effective_N (C.Trial_Hist, C.J_N));
   end Pair_Se;

   procedure Trial_Stats (C : State.Controller; Mean, Se : out Long_Float) is
   begin
      if C.J_N = 0 then
         Mean := 0.0;
      else
         Mean := C.J_Sum / Long_Float (C.J_N);
      end if;
      Pair_Se (C, Se);
   end Trial_Stats;

   procedure Reset_Trial (C : in out State.Controller) is
   begin
      C.Trial_Windows := 0;
      C.J_N := 0;
      C.J_Sum := 0.0;
      C.J_Sq := 0.0;
      C.Trial_Terms := (others => 0.0);
      C.Persist := 0;
      C.Breach := 0;
      C.Side_Cand := True;
      C.Block_N := 0;
      C.Block_Sum := (others => 0.0);
      C.Cand_Block := (others => 0.0);
      C.Cand_Valid := False;
   end Reset_Trial;

   function Overhead_Over (C : State.Controller) return Boolean is
     (C.Wall_Ns >= 100_000_000
      and then Long_Float (C.Overhead_Ns) > State.Overhead_Ceiling * Long_Float (C.Wall_Ns));

   procedure Retain (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                     Mean, Se : Long_Float; Epoch : Natural)
   is
      Cand : constant Policy.Id_Range := C.Candidate;
      Proto : Transition_Manager.Protocol_Class;
      N    : constant Long_Float := Long_Float (C.J_N);
   begin
      if not C.Side_Cand then
         Transition_Manager.Prepare_Transition (M, Cand, Proto);
         Transition_Manager.Complete_Transition (M, Cand, Proto);
         C.Pending_Tag := True;
      end if;
      C.Side_Cand := True;
      C.Active := Cand;
      C.Previous_Good := C.Known_Good;
      C.Known_Good := Cand;
      C.Ref := Scale (C.Trial_Terms, 1.0 / N);
      C.Ref_Set := True;
      C.Steady_N := 0;
      C.Steady_Sum := 0.0;
      C.Steady_Sq := 0.0;
      C.Mode := State.Mode_Normal;
      C.Retained := C.Retained + 1;
      C.Hist_N (Cand) := C.Hist_N (Cand) + 1;
      C.Hist_Sum (Cand) := C.Hist_Sum (Cand) + Mean;
      if C.Pred_From_History then
         C.Pred_Err_Sum := C.Pred_Err_Sum + abs (C.Predicted - Mean);
         C.Pred_N := C.Pred_N + 1;
      end if;
      Record_Signal_Yield (C, Cand, Proposed => False, Accepted => True, Cost_Ns => 0.0);
      Write (Dec_Retain, C.Windows, Epoch, Policy.Profile_Name (C.Profile),
             Cand, Cand, "none", "paired", Mean, Se, C.Predicted, "retained",
             "paired pairs below the known-good by the margin, sustained and significant");
      Reset_Trial (C);
   end Retain;

   procedure Trial_Step (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                         S : Observation.Summary; Epoch : Natural)
   is
      Band   : constant Long_Float := Policy.Hysteresis_Band (C.Profile);
      Lim    : constant Policy.Limits := Policy.Limits_Of (C.Profile);
      Req    : constant Positive := Policy.Required_Persistence (C.Profile);
      Max_P  : constant Positive := Policy.Max_Trial_Windows (C.Profile);
      Proto  : Transition_Manager.Protocol_Class;
      Mean, Se : Long_Float;
      Jp     : Long_Float := 0.0;
      Other  : Policy.Id_Range;
   begin
      C.Trial_Total := C.Trial_Total + 1;
      C.Trial_Windows := C.Trial_Windows + 1;

      if S.Transition_Window then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, C.Predicted, "settling", "transition window excluded");
         return;
      end if;

      if C.Side_Cand then
         C.Cand_Block := S.J_Terms;
         C.Cand_Valid := True;
         if Violates (S.J_Terms, Lim) and then not Violates (C.Ref, Lim) then
            C.Breach := C.Breach + 1;
         else
            C.Breach := 0;
         end if;
         if C.Breach >= 2 then
            Trial_Stats (C, Mean, Se);
            Reversal.Revert (M, C, Reversal.Trig_Constraint, Epoch, Mean, Se);
            return;
         end if;
          Other := C.Known_Good;
          Transition_Manager.Prepare_Transition (M, Other, Proto);
          Transition_Manager.Complete_Transition (M, Other, Proto);
         C.Side_Cand := False;
         C.Pending_Tag := True;
         Write (Dec_Transition, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Candidate, Other,
                "paired", Transition_Manager.Protocol_Name (Proto), 0.0, 0.0, C.Predicted,
                "switch-to-known-good", "paired block: known-good window");
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, C.Predicted, "measuring",
                "candidate window; known-good window next");
         return;
      end if;

      if C.Cand_Valid then
         Jp := Objective (C.Cand_Block, S.J_Terms, C.Profile);
         C.Cand_Valid := False;
         C.J_N := C.J_N + 1;
         C.Trial_Hist (C.J_N) := Jp;
         C.J_Sum := C.J_Sum + Jp;
         C.J_Sq := C.J_Sq + Jp * Jp;
         C.Trial_Terms := Add (C.Trial_Terms, C.Cand_Block);
      end if;

      Trial_Stats (C, Mean, Se);
      if C.J_N > 0 and then Jp > 1.0 + Band then
         Reversal.Revert (M, C, Reversal.Trig_J_Degradation, Epoch, Mean, Se);
         return;
      end if;
      if C.J_N > 0 then
         if Jp < 1.0 - Band then
            C.Persist := C.Persist + 1;
         else
            C.Persist := 0;
         end if;
      end if;

      if C.Persist >= Req and then C.J_N >= Min_Pairs
        and then (1.0 - Mean) > Band and then (1.0 - Mean) > 2.0 * Se
      then
         Retain (M, C, Mean, Se, Epoch);
         return;
      end if;

      if C.J_N >= Max_P then
         Reversal.Revert (M, C, Reversal.Trig_No_Advantage, Epoch, Mean, Se);
         return;
      end if;

      Transition_Manager.Prepare_Transition (M, C.Candidate, Proto);
      Transition_Manager.Complete_Transition (M, C.Candidate, Proto);
      C.Side_Cand := True;
      C.Pending_Tag := True;
      Write (Dec_Transition, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Known_Good, C.Candidate,
             "paired", Transition_Manager.Protocol_Name (Proto), 0.0, 0.0, C.Predicted,
             "switch-to-candidate", "paired block: candidate window");
      Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
             "none", "none", Mean, Se, C.Predicted, "measuring",
             "pair" & Natural'Image (C.J_N) & " of" & Natural'Image (Max_P));
   end Trial_Step;

   procedure Normal_Step (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                          S : Observation.Summary; Epoch : Natural)
   is
      Found     : Boolean := False;
      Best      : Policy.Id_Range := 0;
      Best_Pred : Long_Float := 0.0;
      Pred      : Long_Float;
      Proto     : Transition_Manager.Protocol_Class;
      Elapsed   : Natural;
   begin
      if not C.Adaptive or else C.Pinned then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op",
                (if C.Pinned then "policy pinned by the operator" else "adaptation not requested"));
         return;
      end if;
      if C.Suspended then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op", "adaptation suspended by the operator");
         return;
      end if;
      if S.Transition_Window then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op", "transition window excluded");
         return;
      end if;
      if not C.Ref_Set then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op", "reference not yet established");
         return;
      end if;
      if Overhead_Over (C) then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op",
                "observation and controller overhead above the ceiling; experimentation suspended");
         return;
      end if;
      if Long_Float (C.Trial_Total) > Policy.Exploration_Budget * Long_Float (C.Windows) + 2.0 then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op", "exploration budget spent");
         return;
      end if;

      Elapsed := C.Windows - C.Policy_Last_Obs (C.Active);
      if Elapsed > 0 then
         for Id in Policy.Id_Range loop
            C.Policy_Confidence (Id) :=
              Long_Float'Max (0.0,
                C.Policy_Confidence (Id) * (Policy.Default_Decay_Rate ** Elapsed));
         end loop;
      end if;

      C.Policy_Evidence (C.Active) := C.Policy_Evidence (C.Active) + 1;
      C.Policy_Last_Obs (C.Active) := C.Windows;
      C.Policy_Phase_Id (C.Active) := C.Current_Phase;
      declare
         New_Conf : constant Long_Float :=
            Long_Float'Min (1.0, Long_Float (C.Policy_Evidence (C.Active)) /
                              Long_Float (Policy.Min_Samples_For_Confidence));
      begin
         C.Policy_Confidence (C.Active) :=
           Long_Float'Max (C.Policy_Confidence (C.Active), New_Conf);
      end;

      for Id in Policy.Id_Range loop
         if Id /= C.Known_Good and then not C.Retired (Id) and then C.Rejects (Id) < 2
           and then Qualification.Admitted (Id)
         then
            if C.Policy_Confidence (Id) >= Policy.Min_Confidence_For (C.Profile) then
               Pred := (if C.Hist_N (Id) > 0 then C.Hist_Sum (Id) / Long_Float (C.Hist_N (Id)) else 1.0);
               if not Found or else Pred < Best_Pred then
                  Best := Id;
                  Best_Pred := Pred;
                  Found := True;
               end if;
            end if;
         end if;
      end loop;
      if not Found then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "no-op", "no admissible candidate");
         Policy_Controller.Record_Signal_Yield (C, C.Active, Proposed => False, Accepted => False,
                                                Cost_Ns => 0.0);
         return;
      end if;

      Policy_Controller.Record_Signal_Yield (C, Best, Proposed => True, Accepted => False,
                                             Cost_Ns => Long_Float (C.Overhead_Ns));

      if C.Policy_Confidence (Best) < Policy.Min_Confidence_For (C.Profile) then
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, Best_Pred, "no-op",
                "candidate confidence below threshold (" & Long_Float'Image (C.Policy_Confidence (Best))
                & " < " & Long_Float'Image (Policy.Min_Confidence_For (C.Profile)) & ")");
         return;
      end if;

      Transition_Manager.Prepare_Transition (M, Best, Proto);
      Transition_Manager.Complete_Transition (M, Best, Proto);
      C.Active := Best;
      C.Candidate := Best;
      C.Trial_Protocol := Transition_Manager.Protocol_Class'Pos (Proto);
      C.Mode := State.Mode_Trial;
      C.Predicted := Best_Pred;
      C.Pred_From_History := C.Hist_N (Best) > 0;
      C.Pending_Tag := True;
      C.Transitions := C.Transitions + 1;
      Reset_Trial (C);
      Write (Dec_Transition, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Known_Good, Best,
             "none", Transition_Manager.Protocol_Name (Proto), 0.0, 0.0, Best_Pred,
             "trial-started", "paired trial of " & Policy.Name (Best) & " (" & Policy.Family (Best) & ")");
   end Normal_Step;

   procedure Decide (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                      S : Observation.Summary; Epoch : Natural)
   is
      Mean, Se : Long_Float;
   begin
      C.Pending_Tag := False;

      if not C.Warmup_Complete then
         C.Progressive_Phase := C.Progressive_Phase + 1;
         if C.Progressive_Phase >= 8 then
             C.Warmup_Complete := True;
             declare
               P : constant Policy.Dimension_Preset := Policy.Dimension_Preset_Of (C.Profile);
             begin
                C.Dim_Control.Observation := P.Observation;
                C.Dim_Control.Exploration := P.Exploration;
                C.Dim_Control.Commitment  := P.Commitment;
             end;
            Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                   "none", "none", 0.0, 0.0, 0.0, "warmup-complete",
                   "progressive phase complete, dim=" & Natural'Image (C.Dim_Control.Observation)
                   & "/" & Natural'Image (C.Dim_Control.Exploration)
                   & "/" & Natural'Image (C.Dim_Control.Commitment));
         else
            Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                   "none", "none", 0.0, 0.0, 0.0, "warmup",
                   "progressive phase " & Natural'Image (C.Progressive_Phase));
         end if;
      end if;

      if S.Violations > 0 then
         C.Violation_Total := C.Violation_Total + S.Violations;
         if not C.Adaptive or else C.Pinned then
            Write (Dec_Critical, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                   "invariant", "none", 0.0, 0.0, 0.0, "recorded",
                   "invariant violations under a fixed policy; no change made");
         elsif C.Mode = State.Mode_Trial then
            Trial_Stats (C, Mean, Se);
            Reversal.Revert (M, C, Reversal.Trig_Invariant, Epoch, Mean, Se);
         else
            Reversal.Enter_Conservative (M, C, "invariant violated by the known-good policy", Epoch);
         end if;
         return;
      end if;

      if C.Mode = State.Mode_Normal and then not S.Transition_Window then
         if C.Ref_Set then
            declare
               Jsteady : constant Long_Float := Objective (S.J_Terms, C.Ref, C.Profile);
            begin
               C.Steady_N := C.Steady_N + 1;
               C.Steady_Sum := C.Steady_Sum + Jsteady;
               C.Steady_Sq := C.Steady_Sq + Jsteady * Jsteady;
            end;
            C.Ref := Blend (C.Ref, S.J_Terms);
         else
            C.Ref := S.J_Terms;
            C.Ref_Set := True;
         end if;
          Adjust_Survival_Promo (C, S);
       end if;

      if C.Have_Prev and then Observation.Phase_Changed (C.Prev, S) then
         C.Current_Phase := Policy.Phase_Id ((C.Current_Phase + 1) mod Policy.Max_Phases);
         C.Phase_Start_Window := C.Windows;
         C.Samples_In_Phase := 0;
         for Id in Policy.Id_Range loop
            C.Signal_Yield (Id) := 0.0;
            C.Signal_Cost (Id) := 0.0;
         end loop;
         Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                "none", "none", 0.0, 0.0, 0.0, "phase-change",
                "new phase " & Natural'Image (C.Current_Phase) & " at window " & Natural'Image (C.Windows));
      end if;
      if not C.Have_Prev then
         C.Have_Prev := True;
      end if;
      C.Prev := S;

      case C.Mode is
         when State.Mode_Conservative =>
            Write (Dec_Noop, C.Windows, Epoch, Policy.Profile_Name (C.Profile), C.Active, C.Candidate,
                   "none", "none", 0.0, 0.0, 0.0, "no-op", "conservative mode");
         when State.Mode_Trial =>
            Trial_Step (M, C, S, Epoch);
         when State.Mode_Normal =>
            Normal_Step (M, C, S, Epoch);
      end case;
   end Decide;

   procedure Record_Signal_Yield (C : in out State.Controller; Policy_Id : Policy.Id_Range;
                                  Proposed : Boolean; Accepted : Boolean; Cost_Ns : Long_Float)
   is
   begin
      if Policy_Id > Policy.Id_Range'Last then
         return;
      end if;
      if Proposed then
          C.Signal_Proposed (Policy_Id) := C.Signal_Proposed (Policy_Id) + 1.0;
          C.Signal_Cost (Policy_Id) := C.Signal_Cost (Policy_Id) + Cost_Ns;
       end if;
       if Accepted then
          C.Signal_Accepted (Policy_Id) := C.Signal_Accepted (Policy_Id) + 1.0;
       end if;
       declare
          Prop : constant Natural := Natural (C.Signal_Proposed (Policy_Id));
          Acc  : constant Natural := Natural (C.Signal_Accepted (Policy_Id));
       begin
          if Prop > 0 then
             C.Signal_Yield (Policy_Id) := Long_Float (Acc) / Long_Float (Prop);
          end if;
       end;
   end Record_Signal_Yield;

   function Observation_Allowed (C : State.Controller; Policy_Id : Policy.Id_Range) return Boolean is
   begin
      if C.Dim_Control.Observation = 0 then
         return False;   
      end if;
       if C.Signal_Proposed (Policy_Id) = 0.0 then
         return True;   
      end if;
      if C.Signal_Yield (Policy_Id) >= 0.1 then
         return True;
      end if;
      if Long_Float (C.Signal_Proposed (Policy_Id)) < 4.0 then
         return True;   
      end if;
      return False;   
   end Observation_Allowed;

end Lang.VM.Vertumnus.Policy_Controller;
