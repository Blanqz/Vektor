with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Transformation;
with Lang.VM.Machine; use Lang.VM.Machine;

package Lang.VM.Representation is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use Lang.VM.Transformation;

   type Layout_Kind is
     (LK_Generic, LK_AoS, LK_SoA, LK_AoSoA, LK_Hot_Cold,
      LK_Flattened, LK_Compressed, LK_Pinned);

   type Reference_Form is
     (RF_Managed_Direct,    
      RF_Stable_Handle,     
      RF_Pinned_Ref,        
      RF_Opaque_Native);    

   type Layout_Descriptor is record
      Id             : Natural := 0;
      Kind           : Layout_Kind := LK_Generic;
      Version        : Natural := 0;
      Epoch          : Natural := 0;
      Record_Size    : Natural := 0;
      Field_Count    : Natural := 0;
      Field_Offsets  : Interfaces.Unsigned_64 := 0;  
      Element_Size   : Natural := 0;
      Block_Size     : Natural := 0;    
      Hot_Field_Count: Natural := 0;    
      Pinned         : Boolean := False;
      Movable        : Boolean := True;
      Active         : Boolean := False;
   end record;

   type Layout_Table is array (Positive range <>) of Layout_Descriptor;

   type Compatibility_Result is record
      Compatible   : Boolean := False;
      Reason_Code  : Natural := 0;
      Reason       : String (1 .. 128) := (others => ' ');
      Requires_Pin : Boolean := False;
      Requires_Handle : Boolean := False;
      Max_Pause_Ns : Interfaces.Unsigned_64 := 0;
   end record;

   function Register_Layout (Kind : Layout_Kind; Version : Natural := 0;
                             Record_Size : Natural := 0; Field_Count : Natural := 0;
                             Pinned : Boolean := False) return Natural;

   function Layout_Of (Id : Natural; Found : out Boolean) return Layout_Descriptor;

   function Begin_Epoch (Layout_Id : Natural) return Natural;

   procedure End_Epoch (Layout_Id : Natural; Epoch : Natural;
                        New_Descriptor : Layout_Descriptor);

   function Check_Compatibility (Source_Layout : Natural; Target_Layout : Natural;
                                 Object_Slot : Natural := 0;
                                 P : Lang.VM.Machine.Process_Access := null)
                                 return Compatibility_Result;

   function Preferred_Reference_Form (Layout_Id : Natural; Slot : Natural := 0;
                                      P : Lang.VM.Machine.Process_Access := null)
                                      return Reference_Form;

    procedure Note_Layout_Change (P : Lang.VM.Machine.Process_Access; Slot : Natural;
                                 Old_Layout : Natural; New_Layout : Natural;
                                 Epoch : Natural);

   function Layout_Id_Of (P : Process_Access; Slot : Natural) return Natural;

   function Epoch_Of (P : Process_Access; Slot : Natural) return Natural;

   function Verify_Epochs (P : Process_Access) return Boolean;

   function Report return String;

private

   type Layout_Entry is record
      Desc   : Layout_Descriptor;
      In_Use : Boolean := False;
   end record;

   Layouts : Layout_Table (1 .. 4096) := (others => <>);
   Layout_Top : Natural := 0;
   Next_Layout_Id : Natural := 1;
   Next_Epoch     : Natural := 1;

end Lang.VM.Representation;
