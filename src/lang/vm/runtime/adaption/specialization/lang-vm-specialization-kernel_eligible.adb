separate (Lang.VM.Specialization)
function Kernel_Eligible (Body_Copy : Code_Array; Frame_Size : Natural;
                          Limits : Lang.VM.IR.Limit_Set) return Boolean
is
   N : constant Natural := Body_Copy'Length;
begin
   if Frame_Size = 0 or else Frame_Size > Max_Kernel_Regs
     or else Limits /= Lang.VM.IR.No_Limits
   then
      return False;
   end if;
   for I in Body_Copy'Range loop
      declare
         Ins : Code_Instr renames Body_Copy (I);
      begin
         case Ins.Op is
            when Lang.VM.IR.Op_Label =>
               null;
            when Lang.VM.IR.Op_Const_Int =>
               if Ins.Imm_Int < Small_Min or else Ins.Imm_Int > Small_Max
                 or else Ins.Dest >= Frame_Size
               then
                  return False;
               end if;
            when Lang.VM.IR.Op_Const_Bool | Lang.VM.IR.Op_Const_None =>
               if Ins.Dest >= Frame_Size then
                  return False;
               end if;
            when Lang.VM.IR.Op_Move =>
               if Ins.Dest >= Frame_Size or else Ins.Src1 >= Frame_Size then
                  return False;
               end if;
            when Lang.VM.IR.Op_Add_Int | Lang.VM.IR.Op_Sub_Int | Lang.VM.IR.Op_Mul_Int
               | Lang.VM.IR.Op_Div_Int | Lang.VM.IR.Op_Mod_Int | Lang.VM.IR.Op_Icmp =>
               if Ins.Dest >= Frame_Size or else Ins.Src1 >= Frame_Size
                 or else Ins.Src2 >= Frame_Size
               then
                  return False;
               end if;
            when Lang.VM.IR.Op_New =>
               if Ins.Dest >= Frame_Size or else Ins.Args_Count = 0
                 or else Ins.Args_Count > Frame_Size
               then
                  return False;
               end if;
            when Lang.VM.IR.Op_FieldGet | Lang.VM.IR.Op_FieldSet =>
               if (Lang.VM.IR.Op_FieldGet = Ins.Op and then (not Ins.Has_Dest or else Ins.Dest >= Frame_Size))
                 or else Ins.Src1 >= Frame_Size
                 or else (Lang.VM.IR.Op_FieldSet = Ins.Op and then Ins.Src2 >= Frame_Size)
               then
                  return False;
               end if;
            when Lang.VM.IR.Op_Br =>
               if Ins.Src1 >= Frame_Size or else Ins.Target = 0 or else Ins.Target > N + 1
                 or else Ins.Target_F = 0 or else Ins.Target_F > N + 1
               then
                  return False;
               end if;
            when Lang.VM.IR.Op_Jmp =>
               if Ins.Target = 0 or else Ins.Target > N + 1 then
                  return False;
               end if;
            when Lang.VM.IR.Op_Ret =>
               if not Ins.Has_Src1 or else Ins.Src1 >= Frame_Size then
                  return False;
               end if;
            when others =>
               return False;
         end case;
      end;
   end loop;
   return True;
end Kernel_Eligible;
