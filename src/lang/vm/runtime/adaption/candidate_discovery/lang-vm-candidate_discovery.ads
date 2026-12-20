with Interfaces;
with Lang.VM.Observation;
with Lang.VM.Transformation;

package Lang.VM.Candidate_Discovery is

   pragma Assertion_Policy (Check);

   Max_Candidates : constant := 4096;
   Max_Rejected   : constant := 4096;

   type Candidate_Kind is (Argument_Type, Call_Target, Constant_Propagation,
                           Hot_Loop);

   type Candidate_Status is (Open, Pending, Rejected, Retired);

   type Candidate_Id is range 0 .. Max_Candidates - 1;

   type Rejection_Reason is (Unstable_Types, Insufficient_Samples,
                             Low_Confidence, Negative_Benefit, Code_Cache_Full,
                             Conflicting_Transformation, Hotness_Only);

   type Decision_Kind is (Commit, Reject);

   type Decision_Record is record
      Id        : Natural := 0;
      Kind      : Decision_Kind := Reject;
      Candidate : Candidate_Id := 0;
      Reason    : Rejection_Reason := Unstable_Types;
      Time_Ns   : Long_Float := 0.0;
      Benefit   : Long_Float := 0.0;
      Cost      : Long_Float := 0.0;
   end record;

   type Candidate_Record is record
      Id             : Candidate_Id := 0;
      Kind           : Candidate_Kind := Candidate_Kind'First;
      Target_Func    : Natural := 0;
      Target_Callsite: Natural := 0;
      Status         : Candidate_Status := Open;
      Sample_Count   : Natural := 0;
      Confidence     : Long_Float := 0.0;
      Expected_Savings: Long_Float := 0.0;
      Compile_Cost   : Long_Float := 0.0;
      Guard_Cost     : Long_Float := 0.0;
      Last_Seen_Ns   : Long_Float := 0.0;
      Cooldown_Until : Long_Float := 0.0;
      Transformation : Lang.VM.Transformation.Transformation_Id := 0;
      Rejections     : Natural := 0;
      Deopt_Count    : Natural := 0;
      Recompile_Count: Natural := 0;
      Last_Decision_Time : Long_Float := 0.0;
      Arg_Tag_Counts : Interfaces.Unsigned_64 := 0;
      Call_Target    : Interfaces.Unsigned_64 := 0;
      Loop_Iters     : Natural := 0;
      Const_Value    : Interfaces.Unsigned_64 := 0;
   end record;

   type Candidate_Table is private;

   type Decision_Log is private;

   function Create_Table return Candidate_Table;

   procedure Register_Candidate (Table    : in out Candidate_Table;
                                 Kind     : Candidate_Kind;
                                 Func     : Natural;
                                 Callsite : Natural := 0);

   function Candidate_For (Table   : Candidate_Table;
                           Kind    : Candidate_Kind;
                           Func    : Natural;
                           Callsite: Natural := 0)
                           return Candidate_Id;

   procedure Observe_Argument (Table : in out Candidate_Table;
                               Id    : Candidate_Id;
                               Tag   : Interfaces.Unsigned_64;
                               Now   : Long_Float);

   procedure Observe_CallTarget (Table : in out Candidate_Table;
                                 Id    : Candidate_Id;
                                 Target: Interfaces.Unsigned_64;
                                 Now   : Long_Float);

   procedure Observe_Loop (Table : in out Candidate_Table;
                           Id    : Candidate_Id;
                           Iterations : Natural;
                           Now   : Long_Float);

   procedure Observe_Constant (Table : in out Candidate_Table;
                               Id    : Candidate_Id;
                               Value : Interfaces.Unsigned_64;
                               Now   : Long_Float);

   function Confidence (Table : Candidate_Table; Id : Candidate_Id)
                        return Long_Float;

   function Estimate_Benefit (Table : Candidate_Table; Id : Candidate_Id)
                              return Long_Float;

   function Estimate_Cost (Table : Candidate_Table; Id : Candidate_Id)
                           return Long_Float;

   function Is_Ready (Table : Candidate_Table; Id : Candidate_Id;
                      Now : Long_Float) return Boolean;

   function Is_Hotness_Only (Table : Candidate_Table; Id : Candidate_Id)
                             return Boolean;

   type Candidate_Id_Array is array (Natural range <>) of Candidate_Id;

   function Rank_Candidates (Table : Candidate_Table;
                             Out_Ids   : out Candidate_Id_Array;
                             Max_Out   : Natural) return Natural;

   procedure Mark_Rejected (Table     : in out Candidate_Table;
                            Id        : Candidate_Id;
                            Reason    : Rejection_Reason;
                            Now       : Long_Float := 0.0);

   function Rejection_Reason_Of (Table : Candidate_Table; Id : Candidate_Id)
                                 return Rejection_Reason;

   function Cooldown_Remaining (Table : Candidate_Table; Id : Candidate_Id;
                                Now : Long_Float) return Long_Float;

   function Candidate_Count (Table : Candidate_Table) return Natural;

   function Create_Decision_Log return Decision_Log;

   procedure Log_Decision (Log   : in out Decision_Log;
                           Kind  : Decision_Kind;
                           Cand  : Candidate_Id;
                           Reason: Rejection_Reason;
                           Time  : Long_Float;
                           Benefit: Long_Float;
                           Cost  : Long_Float);

   function Decision_Count (Log : Decision_Log) return Natural;

   function Has_Oscillation (Table : Candidate_Table; Id : Candidate_Id)
                             return Boolean;

   function Create_Transformation (Table   : in out Candidate_Table;
                                   Id      : Candidate_Id;
                                   Func    : Natural)
                                   return Lang.VM.Transformation.Transformation_Id;

private

   type Candidate_Entry is record
      Id             : Candidate_Id := 0;
      Kind           : Candidate_Kind := Candidate_Kind'First;
      Target_Func    : Natural := 0;
      Target_Callsite: Natural := 0;
      Status         : Candidate_Status := Open;
      Sample_Count   : Natural := 0;
      Confidence     : Long_Float := 0.0;
      Expected_Savings: Long_Float := 0.0;
      Compile_Cost   : Long_Float := 0.0;
      Guard_Cost     : Long_Float := 0.0;
      Last_Seen_Ns   : Long_Float := 0.0;
      Cooldown_Until : Long_Float := 0.0;
      Transformation : Lang.VM.Transformation.Transformation_Id := 0;
      Rejections     : Natural := 0;
      Deopt_Count    : Natural := 0;
      Recompile_Count: Natural := 0;
      Last_Decision_Time : Long_Float := 0.0;
      Arg_Tag_Counts : Interfaces.Unsigned_64 := 0;
      Call_Target    : Interfaces.Unsigned_64 := 0;
      Loop_Iters     : Natural := 0;
      Const_Value    : Interfaces.Unsigned_64 := 0;
   end record;

   type Candidate_Array is array (Candidate_Id) of Candidate_Entry;

   type Candidate_Table is record
      Entries : Candidate_Array;
      Next_Id : Candidate_Id := Candidate_Id'First;
   end record;

   type Decision_Array is array (0 .. Max_Rejected - 1) of Decision_Record;

   type Decision_Log is record
      Entries : Decision_Array;
      Next_Id : Natural := 0;
   end record;

end Lang.VM.Candidate_Discovery;
