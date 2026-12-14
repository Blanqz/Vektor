separate (Lang.VM.Machine)
procedure Jit_Leave (P : Process_Access; Value : TW; Regs : out System.Address) is
   D  : constant Natural := P.Depth;
begin
   P.Sp    := P.Frames (D).Base;
   P.Depth := D - 1;
   if P.Frames (D).Has_Ret then
      P.Stack (P.Frames (P.Depth).Base + P.Frames (D).Ret_Dest) := Value;
   end if;

   if P.Frames (P.Depth).Base in P.Stack.all'Range then
      Regs := P.Stack (P.Frames (P.Depth).Base)'Address;
   else
      Regs := P.Stack (P.Stack.all'First)'Address;
   end if;
end Jit_Leave;
