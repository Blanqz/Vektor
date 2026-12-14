separate (Lang.VM.Machine)
procedure Jit_Enter (M    : in out Machine;
                     P    : Process_Access;
                     Idx  : Natural;
                     Ok   : out Boolean;
                     Slot : out System.Address;
                     Regs : out System.Address)
is
   D        : constant Natural := P.Depth;
   Caller_Base : constant Natural := P.Frames (D).Base;
   Ins      : VC.Code_Instr renames M.Prog.Funcs (P.Frames (D).Func).Code.all (Idx + 1);
   Callee   : Natural := 0;
   Obj      : Natural := 0;
   Captures : Natural := 0;
   Prefix   : Natural := 0;
   Self     : TW := Zero;
   Extent   : Natural;
   New_Base : Natural;
begin
   Ok   := False;
   Slot := System.Null_Address;
   Regs := System.Null_Address;

   if Ins.Op = Op_Call then
      if Ins.Builtin /= VC.Bi_None then
         return;
      end if;
      Callee := Ins.Callee;
   elsif Ins.Op = Op_Call_Indirect then
      Obj := Obj_Slot (P, P.Stack (Caller_Base + Ins.Src1));
      if Obj > 0 and then Obj_At (P, Obj).Count >= 1
        and then Is_Small_Int (Obj_At (P, Obj).Fields (1))
      then
         Callee   := Natural (Unbox_Small_Int (Obj_At (P, Obj).Fields (1)));
         Captures := Obj_At (P, Obj).Count - 1;
      end if;
   elsif Ins.Op = Op_DynCall then
      Obj := Obj_Slot (P, P.Stack (Caller_Base + Ins.Src1));
      declare
         VIdx : Natural := 0;
      begin
         if Obj > 0 then
            if Obj_At (P, Obj).Count >= 1 then
               Self := Obj_At (P, Obj).Fields (1);
            end if;
            if Obj_At (P, Obj).Count >= 2 and then Is_Small_Int (Obj_At (P, Obj).Fields (2)) then
               VIdx := Natural (Unbox_Small_Int (Obj_At (P, Obj).Fields (2)));
            end if;
         end if;
         if VIdx in 1 .. P.VT_Cap and then VT_At (P, VIdx).In_Use
           and then Ins.Method_Index < VT_At (P, VIdx).Methods.all'Length
         then
            Callee := VT_At (P, VIdx).Methods (Ins.Method_Index + 1);
         end if;
      end;
      Prefix := 1;
   else
      return;
   end if;

   if Callee = 0 or else Callee not in M.Prog.Funcs.all'Range then
      return;
   end if;
   declare
      CF : VC.Func_Code renames M.Prog.Funcs (Callee);
   begin
      if CF.Jit = null or else not Lang.VM.Jit.Is_Compiled (CF.Jit) then
         return;
      end if;
      Extent := Natural'Max (1, Natural'Max (CF.Frame_Size, Prefix + Captures + Ins.Args_Count));
      P.Frames (D).Pc := Idx + 2;
      Push_Frame (M, P, Callee, Extent, Ins.Has_Dest, Ins.Dest, New_Base);
      if Lang.VM.Jit.Alternate then
         Slot := CF.Jit.Alt;
      else
         Slot := CF.Jit.Native;
      end if;
   end;
   if Prefix > 0 then
      P.Stack (New_Base) := Self;
   end if;
   for C in 1 .. Captures loop
      P.Stack (New_Base + C - 1) := Obj_At (P, Obj).Fields (C + 1);
   end loop;
   for A in 1 .. Ins.Args_Count loop
      P.Stack (New_Base + Prefix + Captures + A - 1) :=
        P.Stack (Caller_Base + M.Prog.Args (Ins.Args_First + A - 1));
   end loop;

   Ok   := True;
   Regs := P.Stack (New_Base)'Address;
end Jit_Enter;
