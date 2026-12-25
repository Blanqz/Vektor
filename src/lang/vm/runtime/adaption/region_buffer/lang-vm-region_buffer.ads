with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;

package Lang.VM.Region_Buffer is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type Interfaces.Unsigned_64;

   type Buffer_State is (Buf_Empty, Buf_Partial, Buf_Full, Buf_Exhausted);

   type Region_Buffer is record
      Region_Id   : Gc_Policy.Region_Id := 0;
      Owner       : Positive := 1;       
      Base        : Natural := 0;        
      Limit       : Natural := 0;        
      Ptr         : Natural := 0;        
      Class       : Region_Class := Rc_None;
      Size_Class  : Natural := 0;        
      Alloc_Count : Natural := 0;
      Alloc_Bytes : Natural := 0;
      Refill_Count: Natural := 0;
      State       : Buffer_State := Buf_Empty;
      Pinned      : Boolean := False;
   end record;

   type Buffer_Table is array (Positive range <>) of Region_Buffer;

   Max_Buffers : constant := 256;
    
   function Alloc_From_Buffer (B : in out Region_Buffer;
                               Size : Natural; Alignment : Natural := 8)
                               return Natural;

   function Refill_Buffer (B : in out Region_Buffer) return Boolean;

   function Make_Buffer (Region_Id : Gc_Policy.Region_Id; Owner : Positive;
                         Class : Region_Class := Rc_None;
                         Size_Class : Natural := 0)
                         return Region_Buffer;

   procedure Note_Refill (B : in out Region_Buffer; Bytes : Natural);

   function Occupancy (B : Region_Buffer) return Long_Float;

   function Buffer_Count return Natural;

private

   Buffers : Buffer_Table (1 .. Max_Buffers) := (others => <>);
   Buffer_Top : Natural := 0;
   Next_Buffer_Id : Natural := 1;

end Lang.VM.Region_Buffer;