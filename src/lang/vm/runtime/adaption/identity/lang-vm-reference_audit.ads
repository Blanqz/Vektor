with Ada.Containers.Vectors;
with Interfaces;
use Interfaces;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Logical_Identity; use Lang.VM.Logical_Identity;
with Lang.VM.Observation;

package Lang.VM.Reference_Audit is

   pragma Assertion_Policy (Check);

   type Boundary_Kind is
      (BK_Heap_Store,
       BK_Heap_Compare,
       BK_Heap_Hash,
       BK_Heap_Expose,
       BK_Heap_Serialize,
       BK_Stack_Store,
       BK_Register_Store,
       BK_Finalizer,
       BK_Weak_Ref,
       BK_Native_Pointer);

   type Audit_Entry is record
      Kind       : Boundary_Kind;
      Slot       : Natural := 0;
      Logical_Id : Lang.VM.Logical_Identity.Logical_Id := 0;
      Generation : Lang.VM.Logical_Identity.Generation := 0;
      Ts_Ns      : Interfaces.Unsigned_64 := 0;
      Worker     : Positive := 1;
   end record;

   type Audit_Table is array (Positive range <>) of Audit_Entry;

   Max_Audit_Entries : constant := 4096;

   procedure Record_Boundary (Kind : Boundary_Kind; Slot : Natural;
                              Lid : Logical_Id := Null_Logical_Id;
                              Gen : Generation := Null_Generation;
                              Worker : Positive := 1);

   function Audit_Heap (P : Process_Access) return Boolean;

   function Audit_Count return Natural;

   function Report return String;

private

   Audit_Store : Audit_Table (1 .. Max_Audit_Entries) := (others => <>);
   Audit_Top   : Natural := 0;

end Lang.VM.Reference_Audit;
