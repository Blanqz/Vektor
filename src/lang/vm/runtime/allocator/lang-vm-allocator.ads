with Lang.VM.Machine;
with Lang.VM.Gc_Policy;
with Lang.VM.Text;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;
with Interfaces;

package Lang.VM.Allocator is
   procedure Init_Heap (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access);
   procedure Grow_Str (P : Lang.VM.Machine.Process_Access);
   procedure Grow_Obj (P : Lang.VM.Machine.Process_Access);
   procedure Grow_VT (P : Lang.VM.Machine.Process_Access);
   procedure Grow_Box (P : Lang.VM.Machine.Process_Access);
   function Alloc_Str (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access) return Natural;
   function Alloc_Obj (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access) return Natural;
   function Alloc_VT (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access) return Natural;
   function Alloc_Box (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access) return Natural;
   procedure Collect (M : in out Lang.VM.Machine.Machine; Only : Lang.VM.Machine.Process_Access);
   procedure Destroy_Heap (P : Lang.VM.Machine.Process_Access);
   procedure Compact_Strings (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access);
    procedure Compact_Heap (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access);
    procedure Evacuate_Regions (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access);
    procedure Rebuild_Remembered (P : Lang.VM.Machine.Process_Access);
    procedure Write_Barrier (P : Lang.VM.Machine.Process_Access; O : Natural; Field : Natural; Old_Value : Lang.VM.Machine.TW);
    function Qualifies (P : Lang.VM.Machine.Process_Access; E : access Lang.VM.Machine.Obj_Entry) return Boolean;
    procedure Remember_Append (P : Lang.VM.Machine.Process_Access; O : Natural);
    procedure Pin_Str (P : Lang.VM.Machine.Process_Access; Index : Natural);
    procedure Unpin_Str (P : Lang.VM.Machine.Process_Access; Index : Natural);
    procedure Pin_Obj (P : Lang.VM.Machine.Process_Access; Index : Natural);
    procedure Unpin_Obj (P : Lang.VM.Machine.Process_Access; Index : Natural);
    procedure Pin_Box (P : Lang.VM.Machine.Process_Access; Index : Natural);
    procedure Unpin_Box (P : Lang.VM.Machine.Process_Access; Index : Natural);
    function Alloc_Handle (P : Lang.VM.Machine.Process_Access; Target : Lang.VM.Machine.TW) return Natural;
    function Deref_Handle (P : Lang.VM.Machine.Process_Access; Handle : Natural) return Lang.VM.Machine.TW;
    procedure Release_Handle (P : Lang.VM.Machine.Process_Access; Handle : Natural);
   procedure Maybe_GC_At_Safepoint (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access);
   function Alloc_Large_Buffer (P : Lang.VM.Machine.Process_Access) return Natural;
   procedure Retain_Large_Buffer (P : Lang.VM.Machine.Process_Access; Id : Natural);
   procedure Release_Large_Buffer (P : Lang.VM.Machine.Process_Access; Id : Natural);
   procedure Promote_To_Large (P : Lang.VM.Machine.Process_Access; Slot : Natural);
   function Text_Of (P : Lang.VM.Machine.Process_Access; Slot : Natural) return Lang.VM.Text.Handle;
   procedure Check_Concurrent_Yield (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access);
   procedure Init_Regions (P : Lang.VM.Machine.Process_Access; Count : Natural := 1);
   function Region_Of (P : Lang.VM.Machine.Process_Access; Slot : Natural; Kind : Natural) return Lang.VM.Gc_Policy.Region_Id;
   procedure Remember_Region_Ref (P : Lang.VM.Machine.Process_Access; From_Region, To_Region : Lang.VM.Gc_Policy.Region_Id);
   procedure Rebuild_Region_Remembered (P : Lang.VM.Machine.Process_Access);
   procedure Select_Collection_Set (P : Lang.VM.Machine.Process_Access; Pol : Lang.VM.Gc_Policy.Params; Selected : out Lang.VM.Gc_Policy.Region_Vectors.Vector);
   function Alloc_Native (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access; Size : Natural) return Interfaces.Unsigned_64;
   procedure Free_Native (P : Lang.VM.Machine.Process_Access; Addr : Interfaces.Unsigned_64);
   function Native_Load (P : Lang.VM.Machine.Process_Access; Addr : Interfaces.Unsigned_64; Offset : Natural) return Interfaces.Integer_64;
   procedure Native_Store (P : Lang.VM.Machine.Process_Access; Addr : Interfaces.Unsigned_64; Offset : Natural; Value : Interfaces.Integer_64);
   procedure Free_Native_All (P : Lang.VM.Machine.Process_Access);
   function Native_Bytes_Total (P : Lang.VM.Machine.Process_Access) return Natural;
   -- violations counts references to freed slots, dangling VT indices and missing remembered set entries
   type Audit_Flags is array (Natural range <>) of Boolean;
   type Audit_Flags_Access is access Audit_Flags;
   type Audit_Fields is array (Natural range <>) of Lang.VM.Machine.Value_Array_Access;
   type Audit_Fields_Access is access Audit_Fields;
   type Audit_Index is array (Natural range <>) of Natural;
   type Audit_Index_Access is access Audit_Index;

   type Heap_Snapshot is record
      Str_R : Audit_Flags_Access := null;
      Obj_R : Audit_Flags_Access := null;
      Box_R : Audit_Flags_Access := null;
      Obj_F : Audit_Fields_Access := null;
   end record;

   procedure Snapshot (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access;
                       S : out Heap_Snapshot);
   procedure Free_Snapshot (S : in out Heap_Snapshot);
   procedure Audit (M : in out Lang.VM.Machine.Machine; P : Lang.VM.Machine.Process_Access;
                    S : Heap_Snapshot; Violations, Floating : out Natural);

end Lang.VM.Allocator;
