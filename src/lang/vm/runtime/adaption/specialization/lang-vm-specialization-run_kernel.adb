separate (Lang.VM.Specialization)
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
                      Cause       : out Deopt_Cause)
is
   procedure Kernel_Body (Frame_Size  : Natural;
                          Code        : Lang.VM.Code.Code_Access;
                          Args        : Arg_Array;
                         Arity       : Natural;
                         Reductions  : in out Natural;
                         Gc_Pending  : Boolean;
                         Status      : out Kernel_Status;
                         Ret_Value   : out Interfaces.Integer_64;
                         Ret_Is_Bool : out Boolean;
                         Resume_Pc   : out Natural;
                         Cause       : out Deopt_Cause)
   is
      N  : constant Natural := Code.all'Length;
      Pc : Natural := 1;

      procedure Deopt (At_Pc : Natural; Why : Deopt_Cause; Refund : Boolean) is
      begin
         if Refund then
            Reductions := Reductions + 1;
         end if;
         Status := Kernel_Deopt;
         Resume_Pc := At_Pc;
         Cause := Why;
      end Deopt;
   begin
      Status := Kernel_Deopt;
      Ret_Value := 0;
      Ret_Is_Bool := False;
      Resume_Pc := 1;
      Cause := Cause_None;

      for R in 0 .. Natural'Max (Frame_Size, Arity) - 1 loop
         Kind_Of (R) := Reg_Undef;
      end loop;
      for A in 0 .. Arity - 1 loop
         Kind_Of (A) := Reg_Int;
         Val_Of (A) := Args (A);
      end loop;

      loop
         if Pc > N then
            Deopt (Pc, Cause_Control, Refund => False);
            return;
         end if;
         if Reductions = 0 then
            Deopt (Pc, Cause_Budget, Refund => False);
            return;
         end if;
         Reductions := Reductions - 1;

         declare
            Ins   : Code_Instr renames Code.all (Pc);
            Next  : Natural := Pc + 1;
            Fault : Deopt_Cause := Cause_None;
         begin
            if Ins.Safepoint and then Gc_Pending then
               Deopt (Pc, Cause_Control, Refund => True);
               return;
            end if;

            case Ins.Op is
               when Lang.VM.IR.Op_Label =>
                  null;

               when Lang.VM.IR.Op_Const_Int =>
                  Kind_Of (Ins.Dest) := Reg_Int;
                  Val_Of (Ins.Dest) := Ins.Imm_Int;

               when Lang.VM.IR.Op_Move =>
                  Kind_Of (Ins.Dest) := Reg_Kind_Of (Ins.Src1);
                  Val_Of (Ins.Dest) := Val_Of (Ins.Src1);

               when Lang.VM.IR.Op_Add_Int | Lang.VM.IR.Op_Sub_Int | Lang.VM.IR.Op_Mul_Int =>
                  if Reg_Kind_Of (Ins.Src1) /= Reg_Int or else Reg_Kind_Of (Ins.Src2) /= Reg_Int then
                     Fault := Cause_Type;
                  else
                     declare
                        A : constant Small_Value := Val_Of (Ins.Src1);
                        B : constant Small_Value := Val_Of (Ins.Src2);
                        R : Small_Value := 0;
                        Ok : Boolean := True;
                     begin
                        if Ins.Op = Lang.VM.IR.Op_Add_Int then
                           R := A + B;
                        elsif Ins.Op = Lang.VM.IR.Op_Sub_Int then
                           R := A - B;
                        elsif abs A > Mul_Safe or else abs B > Mul_Safe then
                           Ok := False;
                        else
                           R := A * B;
                        end if;
                        if not Ok or else not Is_Small (R) then
                           Fault := Cause_Range;
                        else
                           Kind_Of (Ins.Dest) := Reg_Int;
                  Val_Of (Ins.Dest) := R;
                        end if;
                     end;
                  end if;

               when Lang.VM.IR.Op_Icmp =>
                  if Reg_Kind_Of (Ins.Src1) /= Reg_Int or else Reg_Kind_Of (Ins.Src2) /= Reg_Int then
                     Fault := Cause_Type;
                  else
                     declare
                        A : constant Small_Value := Val_Of (Ins.Src1);
                        B : constant Small_Value := Val_Of (Ins.Src2);
                        T : Boolean := False;
                     begin
                        case Ins.Cmp is
                           when Lang.VM.IR.Cmp_Eq => T := A = B;
                           when Lang.VM.IR.Cmp_Ne => T := A /= B;
                           when Lang.VM.IR.Cmp_Lt => T := A < B;
                           when Lang.VM.IR.Cmp_Le => T := A <= B;
                           when Lang.VM.IR.Cmp_Gt => T := A > B;
                           when Lang.VM.IR.Cmp_Ge => T := A >= B;
                        end case;
                        Kind_Of (Ins.Dest) := Reg_Bool;
                        Val_Of (Ins.Dest) := (if T then 1 else 0);
                     end;
                  end if;

               when Lang.VM.IR.Op_Br =>
                  if Reg_Kind_Of (Ins.Src1) /= Reg_Bool then
                     Fault := Cause_Type;
                  elsif Val_Of (Ins.Src1) /= 0 then
                     Next := Ins.Target;
                  else
                     Next := Ins.Target_F;
                  end if;

               when Lang.VM.IR.Op_Jmp =>
                  Next := Ins.Target;

               when Lang.VM.IR.Op_Ret =>
                  case Reg_Kind_Of (Ins.Src1) is
                     when Reg_Int =>
                        Ret_Value := Val_Of (Ins.Src1);
                        Ret_Is_Bool := False;
                        Status := Kernel_Returned;
                        return;
                     when Reg_Bool =>
                        Ret_Value := Val_Of (Ins.Src1);
                        Ret_Is_Bool := True;
                        Status := Kernel_Returned;
                        return;
                     when Reg_Undef =>
                        Fault := Cause_Type;
                  end case;

               when others =>
                  Fault := Cause_Type;
            end case;

            if Fault /= Cause_None then
               Deopt (Pc, Fault, Refund => True);
               return;
            end if;
            Pc := Next;
         end;
      end loop;
   end Kernel_Body;
   Sampled : Boolean;
   T0      : Ada.Real_Time.Time;
begin
   Kernel_Calls := Sat_Inc (Kernel_Calls);
   Sampled := Kernel_Calls mod Sample_Every = 0 and then Kernel_Ready (Index);
   if Sampled then
      T0 := Ada.Real_Time.Clock;
   end if;
   Kernel_Body (Frame_Size, Code, Args, Arity, Reductions, Gc_Pending, Status, Ret_Value,
                Ret_Is_Bool, Resume_Pc, Cause);

   if Sampled and then Status = Kernel_Returned then
      Record_Sample (Kernel_Owner (Index), Kernel => True,
                     Elapsed => Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, T0)));
   end if;
end Run_Kernel;
