with Ada.Real_Time;
with Interfaces;

-- each worker only writes its own counter shard.
package Lang.VM.Observation is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type Unsigned_64;

   subtype Nanoseconds is Unsigned_64;
   subtype Counter is Natural;

   subtype Source_Text is String (1 .. 64);

   Max_Workers : constant Positive := 64;
   Max_Records : constant := 4096;
   Max_Ids     : constant := 1024;
   Obs_Mem_Max_Bytes : constant := 8_000_000;
   Overhead_Max_Pct  : constant Long_Float := 5.0;
   Stale_Threshold_Ns : constant Nanoseconds := 30_000_000_000;

   Decay_Half_Life_Ns : constant Nanoseconds := 60_000_000_000;

   subtype Tier is Natural range 0 .. 4;
   Observation_Tier : Tier := 0;

   type Event_Kind is (Counter_Call, Counter_Backedge, Counter_Allocation,
                       Collection_Activity, Scheduling, Deoptimization,
                       Native_Transition, Argument_Tag, Call_Target,
                       Object_Lifetime, Contention);

   type Counter_Block is record
      Calls            : Counter := 0;
      Backedges        : Counter := 0;
      Allocations      : Counter := 0;
      Alloc_Bytes      : Counter := 0;
      Collections      : Counter := 0;
      Pause_Ns         : Nanoseconds := 0;
      Scheduling_Events: Counter := 0;
      Deoptimizations  : Counter := 0;
   end record;

   type Snapshot_Record is record
      Window_Start_Ns   : Nanoseconds := 0;
      Window_End_Ns     : Nanoseconds := 0;
      Worker_Count      : Positive := 1;
      Generation        : Nanoseconds := 0;
      Total_Calls       : Counter := 0;
      Total_Backedges   : Counter := 0;
      Total_Allocations : Counter := 0;
      Total_Alloc_Bytes : Counter := 0;
      Total_Pause_Ns    : Nanoseconds := 0;
      Total_Collections : Counter := 0;
   end record;

   type Summary is record
      Calls        : Counter := 0;
      Alloc_Rate   : Long_Float := 0.0;
      Pause_Max_Ms : Long_Float := 0.0;
      Survival     : Long_Float := 0.0;
      Ref_Density  : Long_Float := 0.0;
   end record;

   type Id_Kind is (Func_Id, CallSite_Id, AllocSite_Id, Object_Id, Region_Id);
   type Id_Value is range 0 .. Max_Ids - 1;
   subtype Stable_Id is Id_Value;

   type Id_Record is record
      Kind             : Id_Kind;
      Value            : Stable_Id;
      Source_Location  : Source_Text := (others => ' ');
      Bytecode_Offset  : Natural := 0;
      Generation       : Natural := 0;
      Last_Observed_Ns : Nanoseconds := 0;
   end record;

   type Record_Kind is (Counter_Call_R, Counter_Backedge_R, Counter_Allocation_R,
                        Collection_Activity_R, Scheduling_R, Deoptimization_R,
                        Native_Transition_R, Argument_Tag_R, Call_Target_R,
                        Object_Lifetime_R, Contention_R);

   type Profile_Record is record
      Kind     : Record_Kind;
      Worker   : Positive;
      Ts_Ns    : Nanoseconds;
      Value    : Long_Float;
      Payload  : Interfaces.Unsigned_64 := 0;
   end record;

   type Record_Store is limited private;

   function Can_Admit (Kind : Record_Kind; Bytes : Natural) return Boolean;

   function Admit (Kind : Record_Kind; Worker : Positive; Ts_Ns : Nanoseconds;
                   Value : Long_Float; Payload : Interfaces.Unsigned_64 := 0)
                   return Boolean;

   type Admission_Stats is record
      Admitted : Natural := 0;
      Rejected : Natural := 0;
      Bytes_Used : Natural := 0;
   end record;
   function Admission_Statistics return Admission_Stats;

   type Id_Table is limited private;

   procedure Record_Call    (Worker : Positive; N : Counter := 1);
   procedure Record_Backedge(Worker : Positive; N : Counter := 1);
   procedure Record_Allocation(Worker : Positive; Bytes : Counter);
   procedure Record_Collection(Worker : Positive; Pause_Ns : Nanoseconds);
   procedure Record_Scheduling(Worker : Positive; N : Counter := 1);
   procedure Record_Deoptimization(Worker : Positive; N : Counter := 1);
   procedure Record_Native_Transition(Worker : Positive; N : Counter := 1);

   procedure Register_Id (Table : in out Id_Table; Id : Stable_Id; Kind : Id_Kind;
                          Location : Source_Text := (others => ' ');
                          Offset : Natural := 0);
   procedure Observe_Id (Table : in out Id_Table; Id : Stable_Id; Now_Ns : Nanoseconds);
   function Last_Observed (Table : Id_Table; Id : Stable_Id) return Nanoseconds;
   function Is_Stale (Table : Id_Table; Id : Stable_Id; Now_Ns : Nanoseconds) return Boolean;

   function Snapshot (Worker_Count : Positive) return Snapshot_Record;
   function Current_Generation return Nanoseconds;
   procedure Reset;

   function Phase_Changed (Prev, Cur : Summary) return Boolean;

   procedure Export_Profiles (Path : String);

   function Now return Nanoseconds;

private

   type Worker_Shards is array (Positive range 1 .. Max_Workers) of Counter_Block;

   type Id_Entry is record
      Kind             : Id_Kind := Id_Kind'First;
      Value            : Stable_Id := 0;
      Source_Location  : Source_Text := (others => ' ');
      Bytecode_Offset  : Natural := 0;
      Generation       : Natural := 0;
      Last_Observed_Ns : Nanoseconds := 0;
      In_Use           : Boolean := False;
   end record;

   type Id_Entry_Array is array (0 .. Max_Ids - 1) of Id_Entry;

   type Id_Table is limited record
      Entries : Id_Entry_Array;
   end record;

   type Record_Buffer is array (0 .. Max_Records - 1) of Profile_Record;

   type Record_Store is limited record
      Buffer   : Record_Buffer;
      Head     : Natural := 0;
      Count    : Natural := 0;
      Bytes    : Natural := 0;
      Full     : Boolean := False;
   end record;

   Record_Stores : array (Record_Kind) of Record_Store;

   Obs_Mem_Used : Natural := 0;

end Lang.VM.Observation;
