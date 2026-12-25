with Ada.Containers.Hashed_Maps;
with Ada.Strings.Hash;
with Interfaces;
with Lang.VM.Machine;

package Lang.VM.Logical_Identity is

   pragma Assertion_Policy (Check);

   subtype Logical_Id is Interfaces.Unsigned_64;
   Null_Logical_Id : constant Logical_Id := 0;

   subtype Generation is Interfaces.Unsigned_64;
   Null_Generation : constant Generation := 0;

   type Object_Ref is record
      Logical : Logical_Id := Null_Logical_Id;
      Gen     : Generation := Null_Generation;
   end record;

   type Object_Ref_Access is access all Object_Ref;

   function Null_Ref return Object_Ref;
   function Is_Null (R : Object_Ref) return Boolean;

   function Assign_Logical_Id (P : Lang.VM.Machine.Process_Access; Slot : Natural) return Logical_Id;

   function Logical_Id_Of (P : Lang.VM.Machine.Process_Access; Slot : Natural) return Logical_Id;

   function Slot_Of_Logical_Id (P : Lang.VM.Machine.Process_Access; Lid : Logical_Id) return Natural;

   function Is_Valid (P : Lang.VM.Machine.Process_Access; Lid : Logical_Id; Gen : Generation) return Boolean;

   function Same_Identity (A, B : Object_Ref) return Boolean;

   function Hash (R : Object_Ref) return Interfaces.Unsigned_64;

   procedure Retire_Logical_Id (P : Lang.VM.Machine.Process_Access; Slot : Natural);

   procedure Bump_Generation (P : Lang.VM.Machine.Process_Access; Slot : Natural);

   function Generation_Of (P : Lang.VM.Machine.Process_Access; Slot : Natural) return Generation;

   function Live_Count (P : Lang.VM.Machine.Process_Access) return Natural;

   type Identity_Snapshot is limited private;
   procedure Snapshot (P : Lang.VM.Machine.Process_Access; S : out Identity_Snapshot);
   procedure Free_Snapshot (S : in out Identity_Snapshot);

   function Verify (P : Lang.VM.Machine.Process_Access) return Boolean;

   function Report (P : Lang.VM.Machine.Process_Access) return String;

private

   type Logical_Entry is record
      Lid     : Logical_Id := Null_Logical_Id;
      Gen     : Generation := Null_Generation;
      Slot    : Natural := 0;
      In_Use  : Boolean := False;
   end record;

   type Logical_Table is array (Positive range <>) of Logical_Entry;

   type Identity_Snapshot is limited record
      Lids   : Logical_Table (1 .. 65536);
      Count  : Natural := 0;
   end record;

   Next_Lid : Logical_Id := 1;

end Lang.VM.Logical_Identity;
