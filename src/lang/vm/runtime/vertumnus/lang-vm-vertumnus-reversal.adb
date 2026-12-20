with Ada.Text_IO;
with Lang.VM.Vertumnus.Decision_Record;
with Lang.VM.Vertumnus.Policy;
with Lang.VM.Vertumnus.Transition_Manager;

package body Lang.VM.Vertumnus.Reversal is

   use Lang.VM.Vertumnus.Decision_Record;

   function Trigger_Name (T : Trigger_Kind) return String is
   begin
      case T is
         when Trig_Invariant => return "invariant";
         when Trig_Constraint => return "constraint";
         when Trig_J_Degradation => return "j-degradation";
         when Trig_No_Advantage => return "no-advantage";
         when Trig_Operator => return "operator";
      end case;
   end Trigger_Name;

   procedure Enter_Conservative (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                                  Reason : String; Epoch : Natural)
   is
      Proto : Transition_Manager.Protocol_Class;
      Rec_Proto : Transition_Manager.Protocol_Class;
   begin
      Transition_Manager.Prepare_Transition (M, 0, Proto);
      Transition_Manager.Complete_Transition (M, 0, Proto);
      Rec_Proto := (if C.Trial_Protocol /= 0 then Transition_Manager.Protocol_Class'Val (C.Trial_Protocol) else Proto);
      C.Active := 0;
      C.Known_Good := 0;
      C.Mode := State.Mode_Conservative;
      C.Suspended := True;
      C.Conservative := True;
      C.Pending_Tag := True;
      Write (Dec_Critical, C.Windows, Epoch, Policy.Profile_Name (C.Profile), 0, 0,
             "fallback", Transition_Manager.Protocol_Name (Rec_Proto), 0.0, 0.0, 0.0,
             "conservative", Reason);
      Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error,
        "vertumnus: critical: " & Reason & "; adaptation suspended, baseline policy in force");
   end Enter_Conservative;

   procedure Revert (M : in out Lang.VM.Machine.Machine; C : in out State.Controller;
                     Trigger : Trigger_Kind; Epoch : Natural;
                     J_Mean, J_Se : Long_Float)
   is
      Cand  : constant Policy.Id_Range := C.Candidate;
      Proto : Transition_Manager.Protocol_Class;
      Rec_Proto : Transition_Manager.Protocol_Class;
      Fault : constant Boolean := C.Fault_Reversal;
   begin
      C.Fault_Reversal := False;
      if Fault then
         Enter_Conservative (M, C, "reverse transition failed (injected fault)", Epoch);
         return;
      end if;

      Transition_Manager.Prepare_Transition (M, C.Known_Good, Proto);
      Transition_Manager.Complete_Transition (M, C.Known_Good, Proto);
      Rec_Proto := (if C.Trial_Protocol /= 0 then Transition_Manager.Protocol_Class'Val (C.Trial_Protocol) else Proto);
      C.Active := C.Known_Good;
      C.Mode := State.Mode_Normal;
      C.Pending_Tag := True;
      C.Reversals := C.Reversals + 1;
      C.Reverts (Cand) := C.Reverts (Cand) + 1;
      C.Rejects (Cand) := C.Rejects (Cand) + 1;
      if C.J_N > 0 then
         C.Hist_N (Cand) := C.Hist_N (Cand) + 1;
         C.Hist_Sum (Cand) := C.Hist_Sum (Cand) + J_Mean;
         if C.Pred_From_History then
            C.Pred_Err_Sum := C.Pred_Err_Sum + abs (C.Predicted - J_Mean);
            C.Pred_N := C.Pred_N + 1;
         end if;
      end if;

      Write (Dec_Reverse, C.Windows, Epoch, Policy.Profile_Name (C.Profile),
             Cand, C.Known_Good, Trigger_Name (Trigger), Transition_Manager.Protocol_Name (Rec_Proto),
             J_Mean, J_Se, C.Predicted, "reverted", "reversal to the known-good policy");

      if C.Reverts (Cand) >= Policy.Retire_After and then not C.Retired (Cand) then
         C.Retired (Cand) := True;
         Write (Dec_Retire, C.Windows, Epoch, Policy.Profile_Name (C.Profile),
                Cand, Cand, Trigger_Name (Trigger), "none", J_Mean, J_Se, 0.0,
                "retired", "reverted" & Natural'Image (C.Reverts (Cand)) & " times (spec 15.3)");
      end if;

      C.Trial_Windows := 0;
      C.J_N := 0;
      C.J_Sum := 0.0;
      C.J_Sq := 0.0;
      C.Persist := 0;
      C.Breach := 0;
      C.Side_Cand := True;
      C.Block_N := 0;
      C.Cand_Valid := False;
   end Revert;

end Lang.VM.Vertumnus.Reversal;
