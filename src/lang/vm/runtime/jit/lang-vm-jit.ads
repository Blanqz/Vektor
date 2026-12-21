with Interfaces;
with System;
with Lang.VM.Code;
with Lang.VM.Tagged_Word;
with Ada.Strings.Unbounded;

package Lang.VM.Jit is

   type Outcome is (Jit_Returned, Jit_Deopt);

   function Count_Cold (Slot : Lang.VM.Code.Jit_Slot_Access; Threshold : Natural) return Boolean;

   function Count_Call (Slot : Lang.VM.Code.Jit_Slot_Access; Start : Natural) return Boolean;

   function Is_Compiled (Slot : Lang.VM.Code.Jit_Slot_Access) return Boolean;

   procedure Compile (Slot : Lang.VM.Code.Jit_Slot_Access; Code : Lang.VM.Code.Code_Access);

   procedure Promote (Slot : Lang.VM.Code.Jit_Slot_Access);

   procedure Run_Frame (Slot       : Lang.VM.Code.Jit_Slot_Access;
                        Worker     : Natural;
                        Regs       : System.Address;
                        Env        : System.Address;
                        Self_Word  : Interfaces.Unsigned_64;
                        Start      : Natural;
                        Reductions : in out Natural;
                        Gc_Pending : Boolean;
                        Result     : out Lang.VM.Tagged_Word.Tagged_Word;
                        Resume_At  : out Natural;
                        Kind       : out Outcome);

   Resumed_In_Frame : constant Natural := Natural'Last;

   procedure Install_Calls (Enter    : System.Address;
                            Leave    : System.Address;
                            Resume   : System.Address;
                            Func_Ref : System.Address);

   procedure Install_Objects (Step : System.Address);

   procedure Install_Float (Step : System.Address);

   procedure Install_Promote (Step : System.Address);

   procedure Install_Builtin (Step : System.Address);

   function Count_Back_Edge (Slot      : Lang.VM.Code.Jit_Slot_Access;
                             Threshold : Natural) return Boolean;

   type Name_List is array (Natural range <>) of Ada.Strings.Unbounded.Unbounded_String;
   procedure Count_Deopt (Func : Natural; Op_Name : String);
   function Deopt_Report (Names : Name_List) return String;

   procedure Install_Runtime (Make_Float  : System.Address;
                              Unbox_Float : System.Address);

   procedure Drain;

   procedure Set_Verify (On : Boolean);

   function Report return String;

   procedure Select_Tier (Slot : in out Lang.VM.Code.Jit_Slot_Access;
                          Call_Count : Natural;
                          Backedge_Count : Natural;
                          Inst_Count : Natural);

   function Set_Tier (Slot : in out Lang.VM.Code.Jit_Slot_Access;
                      Name : String) return Boolean;

   function Tier_Name (Tier : Natural) return String;

   function Is_Adaptive (Slot : Lang.VM.Code.Jit_Slot_Access) return Boolean;
end Lang.VM.Jit;
