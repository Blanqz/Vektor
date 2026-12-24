separate (Lang.VM.Machine)
procedure Run_Builtin_Atomic (M    : in out Machine;
                              P    : Process_Access;
                              Base : Natural;
                              Ins  : VC.Code_Instr) is
   function Arg (I : Positive) return TW is
   begin
      return P.Stack (Base + M.Prog.Args (Ins.Args_First + I - 1));
   end Arg;

   procedure Set_Dest (W : TW) is
   begin
      P.Stack (Base + Ins.Dest) := W;
   end Set_Dest;
begin
   if Ins.Args_Count < 1 then
      return;
   end if;

   declare
      O : constant Natural := Obj_Slot (P, Arg (1));
   begin
      if O = 0 or else Obj_At (P, O).Count < 1 then
         return;
      end if;

      case Ins.Builtin is
         when VC.Bi_Atomic_Load =>
            if Ins.Has_Dest then
               Set_Dest (Obj_At (P, O).Fields (1));
            end if;

         when VC.Bi_Atomic_Store =>
            if Ins.Args_Count >= 2 then
               Obj_At (P, O).Fields (1) := Arg (2);
            end if;

         when VC.Bi_Atomic_Add =>
            if Ins.Args_Count >= 2 then
               declare
                  Old   : constant TW := Obj_At (P, O).Fields (1);
                  Delta_Value : constant Interfaces.Integer_64 := Unbox_Int (P, Arg (2));
                  Sum   : constant TW :=
                    Make_Int (M, P, Unbox_Int (P, Old) + Delta_Value);
               begin
                  Obj_At (P, O).Fields (1) := Sum;
                  if Ins.Has_Dest then
                     Set_Dest (Old);
                  end if;
               end;
            end if;

         when VC.Bi_Atomic_Cas =>
            if Ins.Args_Count >= 3 then
               declare
                  Old : constant TW := Obj_At (P, O).Fields (1);
               begin
                  if Unbox_Int (P, Old) = Unbox_Int (P, Arg (2)) then
                     Obj_At (P, O).Fields (1) := Arg (3);
                  end if;
                  if Ins.Has_Dest then
                     Set_Dest (Old);
                  end if;
               end;
            end if;

         when others =>
            null;
      end case;
   end;
end Run_Builtin_Atomic;
