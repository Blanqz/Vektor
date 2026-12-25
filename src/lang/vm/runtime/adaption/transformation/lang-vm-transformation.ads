with Interfaces;
with System;

package Lang.VM.Transformation is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type System.Address;

   Max_Guards        : constant := 64;
   Max_Assumptions   : constant := 64;
   Max_Dependencies  : constant := 64;
   Max_State_Locals  : constant := 256;
   Max_Stack_Slots   : constant := 512;
   Max_Objects       : constant := 256;
   Max_Layout_Guards : constant := 32;

   subtype Guard_Id   is Natural range 0 .. Max_Guards - 1;
   subtype Assumption_Id is Natural range 0 .. Max_Assumptions - 1;
   subtype Dependency_Id is Natural range 0 .. Max_Dependencies - 1;
   subtype Local_Id   is Natural range 0 .. Max_State_Locals - 1;
   subtype Stack_Id   is Natural range 0 .. Max_Stack_Slots - 1;
   subtype Object_Id  is Natural range 0 .. Max_Objects - 1;

   type Transformation_Id is range 0 .. 4095;
   subtype Transformation_Index is Natural range 0 .. 4095;

   type Transaction_Id is range 0 .. 4095;

   type Legality_Category is (Statically_Proven, Runtime_Guarded,
                              Restricted_By_Pinning, Rejected);

   type Transaction_State is
     (Discovering, Budgeting, Proving_Legality, Generating,
      Validating_Recovery, Preparing, Committing, Publishing,
      Measuring, Retaining, Retiring, Failed, Rolled_Back);

   type Guard_Status is (Guard_Active, Guard_Invalid, Guard_Retired);

   type Guard_Record is record
      Id             : Guard_Id := 0;
      Condition      : Unsigned_64 := 0;
      Invalidation_Tag : Unsigned_64 := 0;
      Status         : Guard_Status := Guard_Active;
      Transform      : Transformation_Id := 0;
   end record;

   type Layout_Guard_Kind is
     (LG_Layout_Epoch,      
      LG_Layout_Pinned,     
      LG_Layout_Identity,   
      LG_Layout_Movable);   

   type Layout_Guard_Status is (LG_Active, LG_Invalid, LG_Retired);

   type Layout_Guard_Record is record
      Id          : Natural := 0;
      Kind        : Layout_Guard_Kind := LG_Layout_Epoch;
      Layout_Id   : Natural := 0;
      Expected_Epoch: Natural := 0;
      Expected_Lid: Natural := 0;
      Status      : Layout_Guard_Status := LG_Active;
      Transform   : Transformation_Id := 0;
   end record;

   type Assumption_Record is record
      Id             : Assumption_Id := 0;
      Kind           : Unsigned_64 := 0;
      Value          : Unsigned_64 := 0;
      Valid          : Boolean := True;
   end record;

   type Dependency_Record is record
      Id             : Dependency_Id := 0;
      Depends_On     : Transformation_Id := 0;
      Kind           : Unsigned_64 := 0;
   end record;

   type Transformation_Descriptor is record
      Id             : Transformation_Id := 0;
      Target_Function: Natural := 0;
      Target_Version : Natural := 0;
      Category       : Legality_Category := Rejected;
      Guard_Count    : Natural := 0;
      Assumption_Count: Natural := 0;
      Dependency_Count: Natural := 0;
      Expected_Benefit : Long_Float := 0.0;
      Resource_Cost   : Long_Float := 0.0;
      Recovery_Strategy: Unsigned_64 := 0;
      Affected_Locals : Unsigned_64 := 0;
      Affected_Stack  : Unsigned_64 := 0;
      Active          : Boolean := False;
   end record;

   type Deopt_Statepoint is record
      Transform_Id   : Transformation_Id := 0;
      Pc             : Natural := 0;
      Frame_Depth    : Natural := 0;
      Local_Count    : Natural := 0;
      Stack_Count    : Natural := 0;
      Object_Count   : Natural := 0;
      Pending_Exception : Boolean := False;
      Reduction_Count: Natural := 0;
      Valid          : Boolean := False;
   end record;

   type State_Local is record
      Id      : Local_Id := 0;
      Value   : Unsigned_64 := 0;
      Tag     : Unsigned_64 := 0;
   end record;

   type State_Stack_Slot is record
      Id   : Stack_Id := 0;
      Value: Unsigned_64 := 0;
      Tag  : Unsigned_64 := 0;
   end record;

   type State_Object is record
      Id     : Object_Id := 0;
      Handle : Unsigned_64 := 0;
      Pinned : Boolean := False;
   end record;

   type Transformation_Transaction is record
      Id             : Transaction_Id := 0;
      Transform      : Transformation_Id := 0;
      State          : Transaction_State := Discovering;
      Statepoint     : Deopt_Statepoint;
      Guard_Snapshot : Unsigned_64 := 0;
      Attempts       : Natural := 0;
      Last_Failure   : Unsigned_64 := 0;
      Valid          : Boolean := False;
   end record;

   function Register_Transformation
     (Target_Function : Natural; Target_Version : Natural := 0;
      Category        : Legality_Category := Runtime_Guarded;
      Expected_Benefit: Long_Float := 0.0;
      Resource_Cost   : Long_Float := 0.0;
      Recovery_Strategy: Unsigned_64 := 0)
      return Transformation_Id;

   function Add_Guard
     (Transform : Transformation_Id; Condition : Unsigned_64;
      Invalidation_Tag : Unsigned_64 := 0) return Guard_Id;

   function Add_Assumption
     (Transform : Transformation_Id; Kind : Unsigned_64; Value : Unsigned_64)
      return Assumption_Id;

   function Add_Dependency
     (Transform : Transformation_Id; Depends_On : Transformation_Id;
      Kind : Unsigned_64 := 0) return Dependency_Id;

   function Prove_Legality (Transform : Transformation_Id)
      return Legality_Category;

   function Guard_Is_Valid (Guard : Guard_Id) return Boolean;

   function Any_Guard_Invalid (Transform : Transformation_Id) return Boolean;

   procedure Invalidate_Guard (Guard : Guard_Id);

   procedure Invalidate_By_Tag (Tag : Unsigned_64);

   procedure Invalidate_Transform_Guards (Transform : Transformation_Id);

   function Begin_Transaction (Transform : Transformation_Id)
      return Transaction_Id;

   function Commit_Transaction (Txn : Transaction_Id) return Boolean;

   procedure Rollback_Transaction (Txn : Transaction_Id);

   procedure Record_Statepoint
     (Txn       : Transaction_Id;
      Pc        : Natural;
      Frame_Depth: Natural;
      Local_Count: Natural;
      Stack_Count: Natural;
      Object_Count: Natural;
      Pending_Exception: Boolean := False;
      Reduction_Count: Natural := 0);

   function Reconstruct_State
     (Txn : Transaction_Id; Pc : Natural) return Boolean;

   function Transaction_State_Of (Txn : Transaction_Id) return Transaction_State;

   function Transformation_Category (Transform : Transformation_Id)
      return Legality_Category;

   function Guard_Count_Of (Transform : Transformation_Id) return Natural;

   function Get_Descriptor (Transform : Transformation_Id)
      return Transformation_Descriptor;

   procedure Deactivate_Transformation (Transform : Transformation_Id);

   function Transformation_Count return Natural;

   function Find_Transformation_For_Function
      (Func : Natural; Found : out Boolean) return Transformation_Id;

   function Transaction_Count return Natural;

   function Add_Layout_Guard
     (Transform : Transformation_Id; Kind : Layout_Guard_Kind;
      Layout_Id : Natural; Expected_Epoch : Natural := 0;
      Expected_Lid : Natural := 0) return Natural;

   function Layout_Guard_Is_Valid (Guard_Id : Natural) return Boolean;

   procedure Invalidate_Layout_Guard (Guard_Id : Natural);

   function Any_Layout_Guard_Invalid (Transform : Transformation_Id)
      return Boolean;

end Lang.VM.Transformation;
