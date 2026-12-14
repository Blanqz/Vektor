separate (Lang.VM.Machine)
function Jit_Func_Ref (M : in out Machine; P : Process_Access; Idx : Natural) return Boolean is
   Fr    : constant Frame := P.Frames (P.Depth);
   Fn    : constant VC.Func_Code := M.Prog.Funcs (Fr.Func);
   Ins   : VC.Code_Instr renames Fn.Code.all (Idx + 1);
   Base  : constant Natural := Fr.Base;
   Slot  : constant Natural := Alloc_Obj (M, P);
   Count : constant Natural := 1 + Ins.Args_Count;
   F     : constant Value_Array_Access := new Value_Array (1 .. Count);
begin
   Lang.VM.Text.Assign (Obj_At (P, Slot).Type_Name, "Closure");
   Obj_At (P, Slot).Count := Count;
   F (1) := Make_Small_Int (Integer_64 (Ins.Callee));
   for A in 1 .. Ins.Args_Count loop
      F (A + 1) := P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
   end loop;
   Obj_At (P, Slot).Fields := F;
   P.Stack (Base + Ins.Dest) := Obj_Ptr (Slot);
   return True;
exception
   when others =>
      return False;
end Jit_Func_Ref;
