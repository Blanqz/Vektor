with Ada.Real_Time;
with Ada.Strings;
with Ada.Strings.Fixed;
with Interfaces;
with Ada.Text_IO;
with Lang.VM.Vertumnus.Decision_Record;
with Lang.VM.Vertumnus.Observation;
with Lang.VM.Vertumnus.Policy;
with Lang.VM.Vertumnus.Policy_Controller;
with Lang.VM.Vertumnus.Qualification;
with Lang.VM.Vertumnus.State;
with Lang.VM.Vertumnus.Adaptive_Strategies;

package body Lang.VM.Vertumnus is

   Ctl : State.Controller;

   Window_Max : constant Duration := 2.0;

   protected Gate is
      procedure Step (M : in out Lang.VM.Machine.Machine; S : Lang.VM.Gc_Policy.Pass_Sample);
   end Gate;

   protected body Gate is

      procedure Step (M : in out Lang.VM.Machine.Machine; S : Lang.VM.Gc_Policy.Pass_Sample) is
         use type Ada.Real_Time.Time;
         T0  : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
         Now : Ada.Real_Time.Time;
         Wall : Ada.Real_Time.Time_Span;
         Sum : Observation.Summary;
         use type Interfaces.Unsigned_64;
      begin
         if not Ctl.Acc_Started then
            Observation.Reset (Ctl.Acc);
            Ctl.Acc_Start := T0;
            Ctl.Acc_Started := True;
         end if;
         Observation.Add (Ctl.Acc, S, Ctl.Pending_Tag);

         Now := Ada.Real_Time.Clock;
         Wall := Now - Ctl.Acc_Start;
         if Observation.Passes (Ctl.Acc) >= Policy.Window_Passes
           or else (Observation.Passes (Ctl.Acc) > 0 and then Ada.Real_Time.To_Duration (Wall) >= Window_Max)
         then
            declare
               Wall_Ns : constant Interfaces.Unsigned_64 :=
                 Interfaces.Unsigned_64 (Long_Float (Ada.Real_Time.To_Duration (Wall)) * 1.0E9);
            begin
               Sum := Observation.Close (Ctl.Acc, Wall_Ns, Natural'Max (1, M.Thread_Count),
                                         M.Max_Memory);
               Ctl.Wall_Ns := Ctl.Wall_Ns + Wall_Ns;
               Ctl.Windows := Ctl.Windows + 1;
               declare
                  Phase : constant Boolean := Ctl.Have_Prev and then Ctl.Phase_Cooldown = 0
                    and then Observation.Phase_Changed (Ctl.Prev, Sum);
               begin
                  Decision_Record.Write_Window (Ctl.Windows, M.Shared.Policy.Epoch, Ctl.Active, Sum, Phase);
                  if Phase then
                     Ctl.Phase_Cooldown := 1;
                  elsif Ctl.Phase_Cooldown > 0 then
                     Ctl.Phase_Cooldown := Ctl.Phase_Cooldown - 1;
                  end if;
               end;
               Ctl.Prev := Sum;
               Ctl.Have_Prev := True;

               if Ctl.Adaptive then
                  declare
                     Hot_Paths : constant Lang.VM.Vertumnus.Adaptive_Strategies.Hot_Path_Table
                       := Lang.VM.Vertumnus.Adaptive_Strategies.Detect_Hot_Paths (Sum, Ctl, 4);
                  begin
                     for I in Hot_Paths'Range loop
                        if Hot_Paths (I).Active then
                           case Hot_Paths (I).Kind is
                              when Lang.VM.Vertumnus.Adaptive_Strategies.HP_Allocation =>
                                 Lang.VM.Vertumnus.Adaptive_Strategies.Trigger_Specialization
                                   (M, Ctl, Sum, Hot_Paths (I).Func_Id);
                              when others =>
                                 null;
                           end case;
                        end if;
                     end loop;
                  end;
               end if;

               Policy_Controller.Decide (M, Ctl, Sum, M.Shared.Policy.Epoch);
               Observation.Reset (Ctl.Acc);
               Ctl.Acc_Started := False;
            end;
         end if;

         Ctl.Overhead_Ns := Ctl.Overhead_Ns +
           Interfaces.Unsigned_64 (Long_Float (Ada.Real_Time.To_Duration (Ada.Real_Time.Clock - T0)) * 1.0E9);
      end Step;

   end Gate;

   procedure Enable_Adaptation is
   begin
      Ctl.Adaptive := True;
      Ctl.Observe := True;
   end Enable_Adaptation;

   procedure Configure_Profile (Profile : Profile_Kind) is
   begin
      Ctl.Profile := Profile;
   end Configure_Profile;

   procedure Pin (Id : Natural) is
   begin
      Ctl.Pinned := True;
      Ctl.Observe := True;
      Ctl.Active := Id;
      Ctl.Known_Good := 0;
      Ctl.Candidate := Id;
   end Pin;

   procedure Suspend_Adaptation is
   begin
      Ctl.Suspended := True;
   end Suspend_Adaptation;

   procedure Set_Log (Path : String) is
   begin
      Decision_Record.Set_Path (Path);
      Ctl.Observe := True;
   end Set_Log;

   procedure Load_Qualification (Path : String) is
   begin
      if not Qualification.Load (Path) then
         Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error,
           "vertumnus: cannot read qualification record " & Path);
      end if;
   end Load_Qualification;

   procedure Inject_Fault (Name : String) is
   begin
      if Name = "reversal" then
         Ctl.Fault_Reversal := True;
      else
         Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error,
           "vertumnus: unknown fault " & Name & " (known: reversal)");
      end if;
   end Inject_Fault;

   function Adaptation_Enabled return Boolean is (Ctl.Adaptive or else Ctl.Pinned);

   procedure On_Collection_End (M : in out Lang.VM.Machine.Machine;
                                S : Lang.VM.Gc_Policy.Pass_Sample) is
   begin
      if Ctl.Observe then
         Gate.Step (M, S);
      end if;
   end On_Collection_End;

   procedure Report (M : in out Lang.VM.Machine.Machine) is
      use Ada.Text_IO;
      Passes : Natural := 0;
      Majors : Natural := 0;
      Violations : Natural := 0;
      Overhead : Long_Float := 0.0;
      Wall : constant Long_Float := Long_Float (Ctl.Wall_Ns) / 1.0E9;

      function Img (N : Natural) return String is
        (Ada.Strings.Fixed.Trim (Natural'Image (N), Ada.Strings.Left));

      function Pct (X : Long_Float) return String is (Decision_Record.Fixed (X * 100.0, 2));
   begin
      Decision_Record.Flush_All;
      if not Adaptation_Enabled then
         return;
      end if;
      for W in Lang.VM.Machine.Worker_Index loop
         Passes := Passes + M.Shared.Gc_Stats (W).Passes;
         Majors := Majors + M.Shared.Gc_Stats (W).Major_Passes;
         Violations := Violations + M.Shared.Gc_Stats (W).Violations;
      end loop;
      if Wall > 0.0 then
         Overhead := Long_Float (Ctl.Overhead_Ns) / 1.0E9 / Wall;
      end if;

      Put_Line ("vertumnus: profile=" & Policy.Profile_Name (Ctl.Profile)
                & " mode=" & (if Ctl.Conservative then "conservative"
                              elsif Ctl.Pinned then "pinned"
                              elsif Ctl.Suspended then "suspended"
                              else "adaptive"));
      Put_Line ("vertumnus: active=" & Policy.Name (Ctl.Active)
                & " known_good=" & Policy.Name (Ctl.Known_Good)
                & " candidate=" & Policy.Name (Ctl.Candidate));
      Put_Line ("vertumnus: passes=" & Img (Passes) & " major=" & Img (Majors)
                & " windows=" & Img (Ctl.Windows) & " violations=" & Img (Violations));
      Put_Line ("vertumnus: transitions=" & Img (Ctl.Transitions) & " retained=" & Img (Ctl.Retained)
                & " reversals=" & Img (Ctl.Reversals) & " decision_records=" & Img (Decision_Record.Count));
      Put_Line ("vertumnus: overhead_percent=" & Pct (Overhead) & " ceiling_percent="
                & Pct (State.Overhead_Ceiling));
      if Ctl.Pred_N > 0 then
         Put_Line ("vertumnus: cost_model_mean_abs_error="
                   & Pct (Ctl.Pred_Err_Sum / Long_Float (Ctl.Pred_N)) & "% over" & Natural'Image (Ctl.Pred_N)
                   & " history-based predictions");
      end if;
      Put_Line ("vertumnus: qualification_records=" & Img (Qualification.Records)
                & " loaded=" & (if Qualification.Loaded then "yes" else "no"));
      for Id in Policy.Id_Range loop
          if Ctl.Retired (Id) then
             Put_Line ("vertumnus: retired=" & Policy.Name (Id));
          end if;
       end loop;
       Put_Line ("vertumnus: adaptive_strategies=" & (if Ctl.Adaptive then "enabled" else "disabled")
                 & " warmup=" & (if Ctl.Warmup_Complete then "complete" else "in-progress(" & Natural'Image (Ctl.Progressive_Phase) & ")")
                 & " dim=" & Natural'Image (Ctl.Dim_Control.Observation) & "/"
                 & Natural'Image (Ctl.Dim_Control.Exploration) & "/"
                 & Natural'Image (Ctl.Dim_Control.Commitment));
    end Report;

end Lang.VM.Vertumnus;
