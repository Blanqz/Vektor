with Lang.VM.Transformation; use Lang.VM.Transformation;
with Lang.VM.Representation; use Lang.VM.Representation;
with Lang.VM.Logical_Identity; use Lang.VM.Logical_Identity;
with Lang.VM.Machine;
with Lang.VM.Observation; use Lang.VM.Observation;
with Interfaces;

package Lang.VM.Layout_Conversion is

   pragma Assertion_Policy (Check);

   use Interfaces;

   type Migration_State is
     (Mig_Idle, Mig_Preparing, Mig_Quiesced, Mig_Converting,
      Mig_Validating, Mig_Publishing, Mig_Retiring, Mig_Rolled_Back,
      Mig_Complete);

   type Migration_Txn is record
      Id            : Natural := 0;
      P             : Lang.VM.Machine.Process_Access := null;
      Region_Slot   : Natural := 0;       
      Old_Layout    : Natural := 0;
      New_Layout    : Natural := 0;
      Epoch         : Natural := 0;
      State         : Migration_State := Mig_Idle;
      Converted     : Natural := 0;
      Total         : Natural := 0;
      Start_Ns      : Nanoseconds := 0;
      Convert_Ns    : Nanoseconds := 0;
      Validate_Ok   : Boolean := False;
      Rollback_Reason: String (1 .. 128) := (others => ' ');
      Transaction_Id: Lang.VM.Transformation.Transaction_Id := 0;
   end record;

   type Migration_Table is array (Positive range <>) of Migration_Txn;

   Max_Migrations : constant := 64;

   function Begin_Migration (P : Lang.VM.Machine.Process_Access; Region_Slot : Natural;
                             Old_Layout, New_Layout : Natural)
                             return Natural;

   procedure Prepare_Migration (Txn_Id : Natural);

   procedure Quiesce_Migration (Txn_Id : Natural);

   procedure Convert_Migration (Txn_Id : Natural);

   function Validate_Migration (Txn_Id : Natural) return Boolean;

   procedure Publish_Migration (Txn_Id : Natural);

   procedure Retire_Migration (Txn_Id : Natural);

   procedure Rollback_Migration (Txn_Id : Natural; Reason : String);

   function Migrate_Layout (P : Lang.VM.Machine.Process_Access; Region_Slot : Natural;
                            Old_Layout, New_Layout : Natural)
                            return Boolean;

   function Migration_Eligible (P : Lang.VM.Machine.Process_Access; Region_Slot : Natural;
                                Target_Layout : Natural)
                                return Boolean;

   function Migration_State_Of (Txn_Id : Natural) return Migration_State;

   type Migration_Stats_Record is record
      Total_Migrations   : Natural := 0;
      Successful         : Natural := 0;
      Rolled_Back        : Natural := 0;
      Total_Convert_Ns   : Nanoseconds := 0;
      Total_Validate_Fail: Natural := 0;
   end record;

   function Get_Migration_Stats return Migration_Stats_Record;

   function Report return String;

private

   Migrations : Migration_Table (1 .. Max_Migrations) := (others => <>);
   Migration_Top : Natural := 0;
   Next_Migration_Id : Natural := 1;

   Stats : Migration_Stats_Record;

end Lang.VM.Layout_Conversion;
