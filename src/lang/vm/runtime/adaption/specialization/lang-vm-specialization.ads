with Interfaces;
with Lang.VM.Code;

package Lang.VM.Specialization is

   --  set by the VM when --specialize is given. 
   Enabled : Boolean := False;

   Max_Tracked_Funcs   : constant := 1024;
   Max_Arity           : constant := 8;
   Min_Samples         : constant := 64;
   Stability_Pct       : constant := 95;
   Guard_Fail_Pct      : constant := 10;
   Max_Specializations : constant := 16;
   Max_Kernel_Regs     : constant := 256;

   Sample_Every        : constant := 16;
   Benefit_Samples     : constant := 64;

   type Arg_Array is array (0 .. Max_Arity - 1) of Interfaces.Integer_64;

   type Stats is record
      Installed      : Natural := 0;
      Rejected       : Natural := 0;
      Retired        : Natural := 0;
      Hits           : Natural := 0;
      Guard_Failures : Natural := 0;
      Kernel_Runs    : Natural := 0;
      Kernel_Deopts  : Natural := 0;
      Kernel_Yields  : Natural := 0;
      Compile_Us     : Natural := 0;
   end record;

   type Kernel_Status is (Kernel_Returned, Kernel_Deopt);

   type Deopt_Cause is (Cause_None, Cause_Budget, Cause_Control, Cause_Type, Cause_Range);

   type Reg_Kind is (Reg_Undef, Reg_Int, Reg_Bool);

   function Observing (Prog : Lang.VM.Code.Program; Callee : Natural) return Boolean;
   pragma Inline (Observing);

   procedure Note_Call (Prog      : in out Lang.VM.Code.Program;
                        Callee    : Natural;
                        Arity     : Natural;
                        All_Small : Boolean;
                        Target    : out Natural;
                        Timed     : out Boolean);

   procedure Note_Slice;
   procedure Start_Sample (Depth : Natural);
   procedure Note_Return (Depth : Natural);
   pragma Inline (Note_Slice);
   pragma Inline (Note_Return);
   pragma Inline (Start_Sample);

   function Kernel_Ready (Index : Natural) return Boolean;

   procedure Run_Kernel (Index       : Natural;
                         Frame_Size  : Natural;
                         Code        : Lang.VM.Code.Code_Access;
                         Args        : Arg_Array;
                         Arity       : Natural;
                         Reductions  : in out Natural;
                         Gc_Pending  : Boolean;
                         Status      : out Kernel_Status;
                         Ret_Value   : out Interfaces.Integer_64;
                         Ret_Is_Bool : out Boolean;
                         Resume_Pc   : out Natural;
                         Cause       : out Deopt_Cause);

   function Reg_Kind_Of (R : Natural) return Reg_Kind;
   function Reg_Int_Of (R : Natural) return Interfaces.Integer_64;

   procedure Note_Kernel (Index : Natural; Cause : Deopt_Cause);

   function Statistics return Stats;

   function Report return String;

end Lang.VM.Specialization;
