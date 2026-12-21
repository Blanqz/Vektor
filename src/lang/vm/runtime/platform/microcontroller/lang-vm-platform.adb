with Interfaces;
with System;

package body Lang.VM.Platform
is

   use type System.Address;

   function Resolve_Symbol (Name : String) return System.Address
   is
   begin
      return System.Null_Address;
   end Resolve_Symbol;

   function Current_Process_Id return Interfaces.Integer_64
   is
   begin
      return 0;
   end Current_Process_Id;

end Lang.VM.Platform;
