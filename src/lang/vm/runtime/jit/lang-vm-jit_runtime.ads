with Interfaces;
with System;
with Lang.VM.Machine;

package Lang.VM.Jit_Runtime is
   pragma Elaborate_Body;

   type Jit_View is record
      Frames     : System.Address := System.Null_Address;
      Frames_Len : Interfaces.Integer_64 := 0;
      Stack      : System.Address := System.Null_Address;
      Stack_Len  : Interfaces.Integer_64 := 0;
      Depth      : System.Address := System.Null_Address;
      Sp         : System.Address := System.Null_Address;
      Args       : System.Address := System.Null_Address;
      Calls      : System.Address := System.Null_Address;
      Calls_Len  : Interfaces.Integer_64 := 0;
      Zero       : Interfaces.Unsigned_64 := 0;
   end record;
   pragma Convention (C, Jit_View);

   type Env is record
      View : Jit_View;
      M    : System.Address;
      P    : Lang.VM.Machine.Process_Access;
   end record;
   pragma Convention (C, Env);

   function Make_Env (M : System.Address; P : Lang.VM.Machine.Process_Access) return Env;

end Lang.VM.Jit_Runtime;
