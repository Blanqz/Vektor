with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Lang.VM.Allocation_Site; use Lang.VM.Allocation_Site;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Region_Buffer; use Lang.VM.Region_Buffer;

package Lang.VM.PCMM is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type Interfaces.Unsigned_64;

   type Memory_Accounting is record
      Reserved_Bytes  : Interfaces.Unsigned_64 := 0;
      Committed_Bytes : Interfaces.Unsigned_64 := 0;
      Live_Bytes      : Interfaces.Unsigned_64 := 0;
      Page_Faults     : Natural := 0;
      Syscalls        : Natural := 0;
      Expansion_Count : Natural := 0;
      Contraction_Count : Natural := 0;
   end record;

   type Evidence_Class is (Ec_Provable, Ec_Estimated, Ec_Unknown);

   type Reservation_Extent is record
      Id          : Natural := 0;
      Base_Addr   : Interfaces.Unsigned_64 := 0;
      Size_Bytes  : Interfaces.Unsigned_64 := 0;
      Committed   : Interfaces.Unsigned_64 := 0;
      Reserved    : Interfaces.Unsigned_64 := 0;
      Live        : Interfaces.Unsigned_64 := 0;
      Active      : Boolean := False;
   end record;

   type Extent_Table is array (Positive range <>) of Reservation_Extent;

   Max_Extents : constant := 32;

   type Site_Analysis is record
      Site_Id        : Natural := 0;
      Size_Bytes     : Natural := 0;
      Alignment      : Natural := 8;
      Frequency      : Natural := 0;
      Loop_Nesting   : Natural := 0;
      Bounded_Multiplicity: Natural := 0;
      Escape_Hint    : Boolean := False;
      Confidence     : Long_Float := 0.0;
      Evidence       : Evidence_Class := Ec_Unknown;
      Region_Hint    : Region_Class := Rc_None;
   end record;

   procedure Init_PCMM (P : Process_Access);

   function Reserve_Extent (P : Process_Access; Size_Bytes : Natural)
                            return Natural; 

   function Commit_Pages (P : Process_Access; Extent_Id : Natural;
                          Bytes : Natural) return Boolean;

   procedure Decommit_Extent (P : Process_Access; Extent_Id : Natural);

   function Expand_Reservation (P : Process_Access; Needed_Bytes : Natural)
                                return Boolean;

   procedure Contract_Reservation (P : Process_Access);

   procedure Analyze_Allocation_Sites (P : Process_Access);

   function Accounting (P : Process_Access) return Memory_Accounting;

   function Can_Allocate (P : Process_Access; Bytes : Natural) return Boolean;

   function Safe_To_Decommit (P : Process_Access; Extent_Id : Natural)
                              return Boolean;

   type Allocation_Strategy is
     (AS_Conventional, AS_Fixed_Arena, AS_Guided_Reservation,
      AS_Lazy_Commitment, AS_Adaptive_Expansion, AS_Contraction);

   type Strategy_Result is record
      Strategy          : Allocation_Strategy;
      Reserved_Bytes    : Interfaces.Unsigned_64 := 0;
      Committed_Bytes   : Interfaces.Unsigned_64 := 0;
      Live_Bytes        : Interfaces.Unsigned_64 := 0;
      Page_Faults       : Natural := 0;
      Syscalls          : Natural := 0;
      Fragmentation     : Long_Float := 0.0;
      Alloc_Latency_Ns  : Interfaces.Unsigned_64 := 0;
      Gc_Pause_Ns       : Interfaces.Unsigned_64 := 0;
   end record;

   type Strategy_Table is array (Positive range <>) of Strategy_Result;

   Max_Strategy_Results : constant := 64;

   procedure Record_Strategy_Result (Result : Strategy_Result);

   function Compare_Strategies (P : Process_Access)
                                return Allocation_Strategy;

   function Strategy_Report return String;

private

   Extents : Extent_Table (1 .. Max_Extents) := (others => <>);
   Extent_Top : Natural := 0;
   Next_Extent_Id : Natural := 1;

   Strategy_Results : Strategy_Table (1 .. Max_Strategy_Results) := (others => <>);
   Strategy_Top : Natural := 0;

   Min_Residence_Ns : constant Interfaces.Unsigned_64 := 300_000_000_000;
   Safety_Margin_Pct : constant Natural := 20;
   Cooldown_Ns : constant Interfaces.Unsigned_64 := 600_000_000_000;

end Lang.VM.PCMM;
