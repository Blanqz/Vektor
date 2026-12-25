with Ada.Real_Time;
with Ada.Strings;         use Ada.Strings;
with Ada.Strings.Fixed;   use Ada.Strings.Fixed;
with Interfaces;
with Lang.VM.Transformation;

package body Lang.VM.Meta_Profiling is

   use Lang.VM.Transformation;

   function Preset_Of (Profile : Policy_Profile) return Dimension_Control is
   begin
      case Profile is
         when Profile_Off      => return (0, 0, 0);
         when Profile_Low      => return (1, 1, 1);
         when Profile_Medium   => return (2, 2, 2);
         when Profile_High     => return (3, 3, 2);
         when Profile_Max      => return (4, 4, 3);
         when Profile_Dangerous => return (4, 4, 4);
      end case;
   end Preset_Of;

   procedure Enable (Profile : Policy_Profile) is
   begin
      The_Control.Profile   := Profile;
      The_Control.Enabled   := Profile /= Profile_Off;
      The_Control.Control   := Preset_Of (Profile);
   end Enable;

   procedure Disable is
   begin
      The_Control.Enabled := False;
   end Disable;

   procedure Set_Profile (Profile : Policy_Profile) is
   begin
      Enable (Profile);
   end Set_Profile;

   function Active_Profile return Policy_Profile is
   begin
      return The_Control.Profile;
   end Active_Profile;

   function Adaptation_Enabled return Boolean is
   begin
      return The_Control.Enabled;
   end Adaptation_Enabled;

   procedure Set_Dimension (D : Control_Dimension; Level : Dimension_Level) is
   begin
      case D is
         when Dim_Observation => The_Control.Control.Observation := Level;
         when Dim_Exploration => The_Control.Control.Exploration := Level;
         when Dim_Commitment  => The_Control.Control.Commitment  := Level;
      end case;
   end Set_Dimension;

   function Dimension_Level_Of (D : Control_Dimension) return Dimension_Level is
   begin
      case D is
         when Dim_Observation => return The_Control.Control.Observation;
         when Dim_Exploration => return The_Control.Control.Exploration;
         when Dim_Commitment  => return The_Control.Control.Commitment;
      end case;
   end Dimension_Level_Of;

procedure Record_Cost (Kind : Cost_Kind; Elapsed_Ns : Nanoseconds;
                       Bytes : Natural := 0) is
   R : Cost_Record renames The_Control.Costs (Kind);
begin
   if R.Calls = 0 then
      R.Min_Ns := Elapsed_Ns;
      R.Max_Ns := Elapsed_Ns;
   else
      if Elapsed_Ns < R.Min_Ns then R.Min_Ns := Elapsed_Ns; end if;
      if Elapsed_Ns > R.Max_Ns then R.Max_Ns := Elapsed_Ns; end if;
   end if;
   R.Calls   := R.Calls + 1;
   R.Total_Ns := R.Total_Ns + Elapsed_Ns;
   R.Last_Ns  := Elapsed_Ns;
   R.Bytes    := R.Bytes + Bytes;
end Record_Cost;

function Cost_Of (Kind : Cost_Kind) return Cost_Record is
begin
   return The_Control.Costs (Kind);
end Cost_Of;

procedure Reset_Costs is
begin
   for K in Cost_Kind loop
      The_Control.Costs (K) := (Kind => K, others => <>);
   end loop;
end Reset_Costs;

   function Self_Profiling_Active return Boolean is
   begin
      return The_Control.Self_Active;
   end Self_Profiling_Active;

   procedure Enter_Self_Profiling is
      Start : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
   begin
      The_Control.Self_Active := True;
      pragma Unreferenced (Start);
   end Enter_Self_Profiling;

   procedure Leave_Self_Profiling is
      Finished : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
      Span     : constant Ada.Real_Time.Time_Span :=
        Ada.Real_Time."-" (Finished, Ada.Real_Time.Time_First);
   begin
      pragma Unreferenced (Finished);
      The_Control.Self_Active := False;
      pragma Unreferenced (Span);
   end Leave_Self_Profiling;

   function Self_Profiling_Overhead_Pct return Long_Float is
   begin
      if The_Control.Self_Wall_Ns = 0 then
         return 0.0;
      end if;
      return 100.0 * Long_Float (The_Control.Self_Ns) /
             Long_Float (The_Control.Self_Wall_Ns);
   end Self_Profiling_Overhead_Pct;

   procedure Record_Impact (M : in out Impact_Metrics) is
   begin
      The_Control.Impact := M;
   end Record_Impact;

   function Current_Impact return Impact_Metrics is
   begin
      return The_Control.Impact;
   end Current_Impact;

   procedure Set_Global_Budget (B : Global_Budget) is
   begin
      The_Control.Global := B;
   end Set_Global_Budget;

   function Global_Budget_Of return Global_Budget is
   begin
      return The_Control.Global;
   end Global_Budget_Of;

   procedure Set_Subsystem_Budget (Kind : Cost_Kind; B : Subsystem_Budget) is
   begin
      The_Control.Subsystem (Kind) := B;
   end Set_Subsystem_Budget;

   function Subsystem_Budget_Of (Kind : Cost_Kind) return Subsystem_Budget is
   begin
      return The_Control.Subsystem (Kind);
   end Subsystem_Budget_Of;

   function Budget_Violation (Kind : Cost_Kind) return Boolean is
      B  : constant Subsystem_Budget := The_Control.Subsystem (Kind);
      R  : constant Cost_Record      := The_Control.Costs (Kind);
      G  : constant Global_Budget    := The_Control.Global;
   begin
      if R.Calls > 0 then
         if G.Adaptation_Cpu_Pct > 0.0 then
            declare
               Pct : constant Long_Float :=
                 100.0 * Long_Float (R.Total_Ns) /
                 Long_Float (The_Control.Impact.Wall_Ns + 1);
            begin
               if Pct > G.Adaptation_Cpu_Pct then
                  return True;
               end if;
            end;
         end if;
      end if;
      if B.Code_Cache_Bytes > 0 and then R.Bytes > B.Code_Cache_Bytes then
         return True;
      end if;
      return False;
   end Budget_Violation;

   procedure Record_Payback (Transform : Transformation_Id;
                             Investment_Ns : Nanoseconds;
                             Saving_Ns : Nanoseconds;
                             Overhead_Ns : Nanoseconds;
                             Executions : Natural) is
      E : Payback_Entry renames The_Control.Paybacks (Transform);
   begin
      E.Transform        := Transform;
      E.One_Time_Cost    := E.One_Time_Cost + Investment_Ns;
      E.Recurring_Saving := E.Recurring_Saving + Saving_Ns;
      E.Recurring_Cost   := E.Recurring_Cost + Overhead_Ns;
      E.Executions       := E.Executions + Executions;
      declare
         Net : constant Long_Float :=
           Long_Float (E.Recurring_Saving) - Long_Float (E.Recurring_Cost)
           - Long_Float (E.One_Time_Cost);
      begin
         E.Positive := Net > 0.0;
      end;
   end Record_Payback;

   function Payback_Of (Transform : Transformation_Id) return Payback_Estimate is
      E : constant Payback_Entry := The_Control.Paybacks (Transform);
   begin
      return (One_Time_Cost_Ns     => E.One_Time_Cost,
              Recurring_Saving_Ns  => E.Recurring_Saving,
              Recurring_Cost_Ns    => E.Recurring_Cost,
              Executions_To_Break_Even =>
                (if E.Recurring_Saving > E.Recurring_Cost and then E.Executions > 0
                 then Natural
                   ((Long_Float (E.One_Time_Cost) * Long_Float (E.Executions)) /
                    Long_Float (E.Recurring_Saving - E.Recurring_Cost))
                 else 0),
              Payback_Ns            => E.Recurring_Saving - E.Recurring_Cost
                                         - E.One_Time_Cost,
              Net_Benefit           =>
                Long_Float (E.Recurring_Saving - E.Recurring_Cost)
                - Long_Float (E.One_Time_Cost),
              Positive              => E.Positive);
   end Payback_Of;

   procedure Set_Min_Residence (Windows : Natural) is
   begin
      The_Control.Min_Residence := Windows;
   end Set_Min_Residence;

   procedure Set_Cooldown (Windows : Natural) is
   begin
      The_Control.Cooldown := Windows;
   end Set_Cooldown;

   function Cooldown_Remaining (Transform : Transformation_Id;
                                Now : Window_Id) return Natural is
      C : constant Window_Id := The_Control.Cooldowns (Transform);
   begin
      if C = 0 or else Now >= C then
         return 0;
      end if;
      return Natural (C - Now);
   end Cooldown_Remaining;

   function Adaptation_Debt return Natural is
   begin
      return The_Control.Debt;
   end Adaptation_Debt;

   procedure Charge_Debt (Ns : Natural) is
   begin
      The_Control.Debt := The_Control.Debt + Ns;
      if The_Control.Debt > The_Control.Global.Adaptation_Debt_Max then
         The_Control.Debt := The_Control.Global.Adaptation_Debt_Max;
      end if;
   end Charge_Debt;

   function Debt_Bounded return Boolean is
   begin
      return The_Control.Debt <= The_Control.Global.Adaptation_Debt_Max;
   end Debt_Bounded;

   function Can_Observe (Now : Window_Id) return Boolean is
   begin
      return The_Control.Enabled and then
             The_Control.Control.Observation > 0;
   end Can_Observe;

   function Can_Explore (Now : Window_Id) return Boolean is
   begin
      return The_Control.Enabled and then
             The_Control.Control.Exploration > 0 and then
             Debt_Bounded;
   end Can_Explore;

   function Can_Commit (Now : Window_Id) return Boolean is
   begin
      return The_Control.Enabled and then
             The_Control.Control.Commitment > 0 and then
             Debt_Bounded and then
             not Budget_Violation (Cost_Compilation);
   end Can_Commit;

   function Headroom_Pct return Long_Float is
   begin
      if The_Control.Impact.Wall_Ns = 0 then
         return 0.0;
      end if;
      declare
         Used : constant Long_Float :=
           Long_Float (The_Control.Impact.Cpu_Ns) /
           Long_Float (The_Control.Impact.Wall_Ns);
      begin
         if Used >= 1.0 then
            return 0.0;
         end if;
         return 100.0 * (1.0 - Used);
      end;
   end Headroom_Pct;

   procedure Tick (Now : Window_Id) is
   begin
      The_Control.Last_Tick := Now;
      for T in Transformation_Id loop
         if The_Control.Cooldowns (T) /= 0 and then Now >= The_Control.Cooldowns (T) then
            The_Control.Cooldowns (T) := 0;
         end if;
      end loop;
   end Tick;

   function Report return String is
   begin
      return "meta: profile=" & Policy_Profile'Image (The_Control.Profile)
        & " obs=" & Natural'Image (The_Control.Control.Observation)
        & " expl=" & Natural'Image (The_Control.Control.Exploration)
        & " commit=" & Natural'Image (The_Control.Control.Commitment)
        & " debt=" & Natural'Image (The_Control.Debt)
        & " self_pct="
        & Trim (Long_Float'Image (Self_Profiling_Overhead_Pct), Both);
   end Report;

end Lang.VM.Meta_Profiling;
