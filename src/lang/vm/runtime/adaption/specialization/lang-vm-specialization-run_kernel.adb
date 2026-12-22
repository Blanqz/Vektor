separate (Lang.VM.Specialization)
procedure Run_Kernel (Index       : Natural;
                      Frame_Size  : Natural;
                      Code        : Lang.VM.Code.Code_Access;
                      Args        : Arg_Array;
                      Arity       : Natural;
                      Reductions  : in out Natural;
                      M           : in out Lang.VM.Machine.Machine;
                      P           : Lang.VM.Machine.Process_Access;
                      Status      : out Kernel_Status;
                      Ret_Value   : out Word;
                      Ret_Is_Bool : out Boolean;
                      Resume_Pc   : out Natural;
                      Cause       : out Deopt_Cause)
is
   procedure Kernel_Body (Frame_Size  : Natural;
                          Code        : Lang.VM.Code.Code_Access;
                          Args        : Arg_Array;
                          Arity       : Natural;
                          Reductions  : in out Natural;
                          M           : in out Lang.VM.Machine.Machine;
                          P           : Lang.VM.Machine.Process_Access;
                          Status      : out Kernel_Status;
                          Ret_Value   : out Word;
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

      function Int_Of (R : Natural) return Small_Value is
      begin
         return Unbox_Small_Int (Val_Of (R));
      end Int_Of;

      function Bool_Of (R : Natural) return Boolean is
      begin
         return Unbox_Bool (Val_Of (R));
      end Bool_Of;

   begin
      Status := Kernel_Deopt;
      Ret_Value := Make_Small_Int (0);
      Ret_Is_Bool := False;
      Resume_Pc := 1;
      Cause := Cause_None;

      for R in 0 .. Natural'Max (Frame_Size, Arity) - 1 loop
         Kind_Of (R) := Reg_Undef;
      end loop;
      for A in 0 .. Arity - 1 loop
         Val_Of (A) := Args (A);
         Kind_Of (A) := Classify (Args (A));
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
            if Ins.Safepoint and then P.GC_Pending then
               Deopt (Pc, Cause_Control, Refund => True);
               return;
            end if;

            case Ins.Op is
               when Lang.VM.IR.Op_Label =>
                  null;

               when Lang.VM.IR.Op_Const_Int =>
                  Kind_Of (Ins.Dest) := Reg_Int;
                  Val_Of (Ins.Dest) := Make_Small_Int (Ins.Imm_Int);

               when Lang.VM.IR.Op_Const_Bool =>
                  Kind_Of (Ins.Dest) := Reg_Bool;
                  Val_Of (Ins.Dest) := Make_Bool (Ins.Imm_Bool);

               when Lang.VM.IR.Op_Const_None =>
                  Kind_Of (Ins.Dest) := Reg_Imm;
                  Val_Of (Ins.Dest) := Make_None;

               when Lang.VM.IR.Op_Move =>
                  Kind_Of (Ins.Dest) := Kind_Of (Ins.Src1);
                  Val_Of (Ins.Dest) := Val_Of (Ins.Src1);

               when Lang.VM.IR.Op_Add_Int | Lang.VM.IR.Op_Sub_Int | Lang.VM.IR.Op_Mul_Int
                  | Lang.VM.IR.Op_Div_Int | Lang.VM.IR.Op_Mod_Int =>
                  declare
                     K1 : constant Reg_Kind := Kind_Of (Ins.Src1);
                     K2 : constant Reg_Kind := Kind_Of (Ins.Src2);
                  begin
                     if K1 = Reg_Int and then K2 = Reg_Int then
                        declare
                           A : constant Small_Value := Int_Of (Ins.Src1);
                           B : constant Small_Value := Int_Of (Ins.Src2);
                           R : Small_Value := 0;
                           Ok : Boolean := True;
                        begin
                           if Ins.Op = Lang.VM.IR.Op_Add_Int then
                              R := A + B;
                           elsif Ins.Op = Lang.VM.IR.Op_Sub_Int then
                              R := A - B;
                           elsif Ins.Op = Lang.VM.IR.Op_Mul_Int then
                              if abs A > Mul_Safe or else abs B > Mul_Safe then
                                 Ok := False;
                              else
                                 R := A * B;
                              end if;
                           elsif Ins.Op = Lang.VM.IR.Op_Div_Int then
                              if B = 0 then
                                 Ok := False;
                              else
                                 R := A / B;
                              end if;
                           elsif Ins.Op = Lang.VM.IR.Op_Mod_Int then
                              if B = 0 then
                                 Ok := False;
                              else
                                 R := A mod B;
                              end if;
                           end if;
                           if not Ok or else not Is_Small (R) then
                              Fault := Cause_Range;
                           else
                              Kind_Of (Ins.Dest) := Reg_Int;
                              Val_Of (Ins.Dest) := Make_Small_Int (R);
                           end if;
                        end;
                     else
                        Fault := Cause_Type;
                     end if;
                  end;

               when Lang.VM.IR.Op_Icmp =>
                  declare
                     K1 : constant Reg_Kind := Kind_Of (Ins.Src1);
                     K2 : constant Reg_Kind := Kind_Of (Ins.Src2);
                  begin
                      if K1 = Reg_Undef or else K2 = Reg_Undef then
                         Fault := Cause_Type;
                      elsif K1 = Reg_Int and then K2 = Reg_Int then
                         declare
                            A : constant Small_Value := Int_Of (Ins.Src1);
                            B : constant Small_Value := Int_Of (Ins.Src2);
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
                            Val_Of (Ins.Dest) := Make_Bool (T);
                         end;
                      elsif K1 = K2 then
                        declare
                           T : Boolean := False;
                        begin
                           case Ins.Cmp is
                              when Lang.VM.IR.Cmp_Eq => T := Val_Of (Ins.Src1) = Val_Of (Ins.Src2);
                              when Lang.VM.IR.Cmp_Ne => T := Val_Of (Ins.Src1) /= Val_Of (Ins.Src2);
                              when others => Fault := Cause_Type;
                           end case;
                           if Fault = Cause_None then
                              Kind_Of (Ins.Dest) := Reg_Bool;
                              Val_Of (Ins.Dest) := Make_Bool (T);
                           end if;
                        end;
                     else
                        Fault := Cause_Type;
                     end if;
                  end;

               when Lang.VM.IR.Op_Br =>
                  declare
                     K : constant Reg_Kind := Kind_Of (Ins.Src1);
                  begin
                     if K = Reg_Bool then
                        if Bool_Of (Ins.Src1) then
                           Next := Ins.Target;
                        else
                           Next := Ins.Target_F;
                        end if;
                     elsif K = Reg_Int then
                        if Int_Of (Ins.Src1) /= 0 then
                           Next := Ins.Target;
                        else
                           Next := Ins.Target_F;
                        end if;
                     else
                        Fault := Cause_Type;
                     end if;
                  end;

               when Lang.VM.IR.Op_Jmp =>
                  Next := Ins.Target;

               when Lang.VM.IR.Op_New =>
                  declare
                     Nf   : constant Natural := Ins.Args_Count;
                     Slot : constant Natural := Allocator.Alloc_Obj (M, P);
                     F    : constant Lang.VM.Machine.Value_Array_Access :=
                        new Lang.VM.Machine.Value_Array (1 .. Nf);
                  begin
                     for I in 1 .. Nf loop
                        F (I) := Val_Of (M.Prog.Args (Ins.Args_First + I - 1));
                     end loop;
                     Lang.VM.Machine.Obj_At (P, Slot).Fields := F;
                     Lang.VM.Machine.Obj_At (P, Slot).Count := Nf;
                     Lang.VM.Machine.Obj_At (P, Slot).Drop := M.Prog.Drops (Ins.Str);
                     Lang.VM.Machine.Obj_At (P, Slot).Type_Name := Lang.VM.Text.Empty;
                     Kind_Of (Ins.Dest) := Reg_Heap;
                     Val_Of (Ins.Dest) := Lang.VM.Machine.Obj_Ptr (Slot);
                  end;

               when Lang.VM.IR.Op_FieldGet =>
                  declare
                     O : constant Natural := Lang.VM.Machine.Obj_Slot (P, Val_Of (Ins.Src1));
                  begin
                     if O > 0 and then Ins.Field_Index < Lang.VM.Machine.Obj_At (P, O).Count then
                        Val_Of (Ins.Dest) :=
                          Lang.VM.Machine.Obj_At (P, O).Fields (Ins.Field_Index + 1);
                        Kind_Of (Ins.Dest) := Classify (Val_Of (Ins.Dest));
                     end if;
                  end;

               when Lang.VM.IR.Op_FieldSet =>
                  declare
                     O : constant Natural := Lang.VM.Machine.Obj_Slot (P, Val_Of (Ins.Src1));
                  begin
                     if O > 0 and then Ins.Field_Index < Lang.VM.Machine.Obj_At (P, O).Count then
                        Lang.VM.Machine.Obj_At (P, O).Fields (Ins.Field_Index + 1) :=
                          Val_Of (Ins.Src2);
                     end if;
                  end;

               when Lang.VM.IR.Op_Ret =>
                  case Kind_Of (Ins.Src1) is
                     when Reg_Int | Reg_Bool | Reg_Imm | Reg_Heap | Reg_Box =>
                        Ret_Value := Val_Of (Ins.Src1);
                        Ret_Is_Bool := Kind_Of (Ins.Src1) = Reg_Bool;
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
   Kernel_Body (Frame_Size, Code, Args, Arity, Reductions, M, P, Status, Ret_Value,
                Ret_Is_Bool, Resume_Pc, Cause);

   if Sampled and then Status = Kernel_Returned then
      Record_Sample (Kernel_Owner (Index), Kernel => True,
                     Elapsed => Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, T0)));
   end if;
end Run_Kernel;
