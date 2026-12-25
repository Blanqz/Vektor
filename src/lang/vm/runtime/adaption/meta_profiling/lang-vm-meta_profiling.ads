with Ada.Real_Time;
with Interfaces;
with Lang.VM.Transformation;

package Lang.VM.Meta_Profiling is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type Interfaces.Unsigned_64;

   subtype Nanoseconds is Unsigned_64;
   subtype Window_Id is Natural range 0 .. 2_000_000_000;

   type Policy_Profile is (Profile_Off, Profile_Low, Profile_Medium,
                           Profile_High, Profile_Max, Profile_Dangerous);

   type Control_Dimension is (Dim_Observation, Dim_Exploration, Dim_Commitment);
   subtype Dimension_Level is Natural range 0 .. 4;

    type Dimension_Control is record
       Observation : Dimension_Level := 1;
       Exploration : Dimension_Level := 1;
       Commitment  : Dimension_Level := 1;
    end record;

   type Cost_Kind is (Cost_Profiling, Cost_Candidate_Analysis, Cost_Compilation,
                      Cost_Validation, Cost_Publication, Cost_Migration,
                      Cost_Invalidation, Cost_Retirement, Cost_Self_Profiling);

   type Cost_Record is record
      Kind         : Cost_Kind;
      Calls        : Natural := 0;
      Total_Ns     : Nanoseconds := 0;
      Min_Ns       : Nanoseconds := 0;
      Max_Ns       : Nanoseconds := 0;
      Bytes        : Natural := 0;
      Last_Ns      : Nanoseconds := 0;
   end record;

   type Impact_Metrics is record
      Cpu_Ns            : Nanoseconds := 0;
      Wall_Ns           : Nanoseconds := 0;
      Memory_Bytes      : Natural := 0;
      Code_Cache_Bytes  : Natural := 0;
      Bandwidth_Bytes   : Natural := 0;
      Alloc_Bytes       : Natural := 0;
      Gc_Pause_Ns       : Nanoseconds := 0;
      Startup_Ns        : Nanoseconds := 0;
      Throughput_Samples: Natural := 0;
      Tail_Latency_Ns   : Nanoseconds := 0;
      P50_Latency_Ns    : Nanoseconds := 0;
      P99_Latency_Ns    : Nanoseconds := 0;
      P999_Latency_Ns   : Nanoseconds := 0;
   end record;

   type Payback_Estimate is record
      One_Time_Cost_Ns      : Nanoseconds := 0;
      Recurring_Saving_Ns   : Nanoseconds := 0;
      Recurring_Cost_Ns     : Nanoseconds := 0;
      Executions_To_Break_Even : Natural := 0;
      Payback_Ns            : Nanoseconds := 0;
      Net_Benefit           : Long_Float := 0.0;
      Positive              : Boolean := False;
   end record;

   type Subsystem_Budget is record
      Cpu_Pct        : Long_Float := 0.0;
      Memory_Bytes   : Natural := 0;
      Code_Cache_Bytes : Natural := 0;
      Latency_Ms     : Long_Float := 0.0;
   end record;

   type Global_Budget is record
      Adaptation_Cpu_Pct   : Long_Float := 5.0;
      Meta_Profiler_Cpu_Pct: Long_Float := 1.0;
      Code_Cache_Bytes     : Natural := 32_000_000;
      Adaptation_Debt_Max  : Natural := 1_000_000;
   end record;

   procedure Enable (Profile : Policy_Profile);
   procedure Disable;
   procedure Set_Profile (Profile : Policy_Profile);
   function Active_Profile return Policy_Profile;
   function Adaptation_Enabled return Boolean;

   procedure Set_Dimension (D : Control_Dimension; Level : Dimension_Level);
   function Dimension_Level_Of (D : Control_Dimension) return Dimension_Level;
   function Preset_Of (Profile : Policy_Profile) return Dimension_Control;

   procedure Record_Cost (Kind : Cost_Kind; Elapsed_Ns : Nanoseconds;
                          Bytes : Natural := 0);
   function Cost_Of (Kind : Cost_Kind) return Cost_Record;
   procedure Reset_Costs;

   function Self_Profiling_Active return Boolean;
   procedure Enter_Self_Profiling;
   procedure Leave_Self_Profiling;
   function Self_Profiling_Overhead_Pct return Long_Float;

   procedure Record_Impact (M : in out Impact_Metrics);
   function Current_Impact return Impact_Metrics;

   procedure Set_Global_Budget (B : Global_Budget);
   function Global_Budget_Of return Global_Budget;
   procedure Set_Subsystem_Budget (Kind : Cost_Kind; B : Subsystem_Budget);
   function Subsystem_Budget_Of (Kind : Cost_Kind) return Subsystem_Budget;
   function Budget_Violation (Kind : Cost_Kind) return Boolean;

   procedure Record_Payback (Transform : Lang.VM.Transformation.Transformation_Id;
                             Investment_Ns : Nanoseconds;
                             Saving_Ns : Nanoseconds;
                             Overhead_Ns : Nanoseconds;
                             Executions : Natural);
   function Payback_Of (Transform : Lang.VM.Transformation.Transformation_Id)
                        return Payback_Estimate;

   procedure Set_Min_Residence (Windows : Natural);
   procedure Set_Cooldown (Windows : Natural);
   function Cooldown_Remaining (Transform : Lang.VM.Transformation.Transformation_Id;
                                Now : Window_Id) return Natural;
   function Adaptation_Debt return Natural;
   procedure Charge_Debt (Ns : Natural);
   function Debt_Bounded return Boolean;

   function Can_Observe (Now : Window_Id) return Boolean;
   function Can_Explore (Now : Window_Id) return Boolean;
   function Can_Commit (Now : Window_Id) return Boolean;

   function Headroom_Pct return Long_Float;

   function Report return String;

   procedure Tick (Now : Window_Id);

private

   type Cost_Table is array (Cost_Kind) of Cost_Record;

   type Payback_Entry is record
      Transform       : Lang.VM.Transformation.Transformation_Id := 0;
      One_Time_Cost   : Nanoseconds := 0;
      Recurring_Saving: Nanoseconds := 0;
      Recurring_Cost  : Nanoseconds := 0;
      Executions      : Natural := 0;
      Positive        : Boolean := False;
   end record;

   type Payback_Table is array (Lang.VM.Transformation.Transformation_Id) of Payback_Entry;

   type Cooldown_Table is array (Lang.VM.Transformation.Transformation_Id) of Window_Id;

   type Subsystem_Budget_Array is array (Cost_Kind) of Subsystem_Budget;

   type Profile_Control is record
      Profile      : Policy_Profile := Profile_Off;
      Enabled      : Boolean := False;
      Control      : Dimension_Control := (1, 1, 1);
      Self_Active  : Boolean := False;
      Self_Ns      : Nanoseconds := 0;
      Self_Wall_Ns : Nanoseconds := 0;
      Debt         : Natural := 0;
      Global       : Global_Budget;
      Subsystem    : Subsystem_Budget_Array;
      Costs        : Cost_Table;
      Impact       : Impact_Metrics;
      Paybacks     : Payback_Table;
      Cooldowns    : Cooldown_Table;
      Min_Residence: Natural := 4;
      Cooldown     : Natural := 8;
      Last_Tick    : Window_Id := 0;
   end record;

   The_Control : Profile_Control;

end Lang.VM.Meta_Profiling;
