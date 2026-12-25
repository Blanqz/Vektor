with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Observation; use Lang.VM.Observation;
with Lang.VM.Gc_Policy;

package Lang.VM.Allocation_Site is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type Interfaces.Unsigned_64;

   type Site_Class is
     (Sc_Transient,   -- short lived
      Sc_Persistent,  -- long lived
      Sc_Bursty,      -- allocation burst
      Sc_Large,       -- large objects
      Sc_Unknown);    

    type Site_Profile is record
       Site_Id        : Natural := 0;
       Alloc_Count    : Natural := 0;
       Alloc_Bytes    : Natural := 0;
       Avg_Size       : Natural := 0;
       Max_Size       : Natural := 0;
       Escape_Rate    : Long_Float := 0.0;   
       Lifetime_Conf  : Long_Float := 0.0;   
       Survival_Rate  : Long_Float := 0.0;   
       Class          : Site_Class := Sc_Unknown;
       Last_Seen_Ns   : Nanoseconds := 0;
       Region_Hint    : Natural := 0;        
       Refill_Count   : Natural := 0;        
       Refill_Bytes   : Natural := 0;
       Alloc_Latency_Ns: Nanoseconds := 0;   
       Fragmentation  : Long_Float := 0.0;   
       Resident_Bytes : Natural := 0;        
       Confirmed      : Boolean := False;    
    end record;

   type Site_Table is array (Positive range <>) of Site_Profile;

   function Register_Site (Site_Id : Natural) return Boolean;

   procedure Note_Allocation (Site_Id : Natural; Size : Natural;
                              Worker : Positive := 1;
                              Escaped : Boolean := False;
                              Latency_Ns : Nanoseconds := 0);

   procedure Note_Survival (Site_Id : Natural; Survived : Boolean);

   function Profile_Of (Site_Id : Natural; Found : out Boolean) return Site_Profile;

   procedure Classify_Site (Site_Id : Natural);

   function Region_For_Site (Site_Id : Natural) return Natural;

   procedure Confirm_Site (Site_Id : Natural);

   procedure Compute_Region_Hints;

   function Site_Count return Natural;

   function Report return String;

private

   Max_Sites : constant := 4096;
   Sites     : Site_Table (1 .. Max_Sites) := (others => <>);
   Site_Top  : Natural := 0;
   Next_Site : Natural := 1;

end Lang.VM.Allocation_Site;
