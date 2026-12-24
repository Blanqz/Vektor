with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Containers.Vectors;
with Ada.Strings.Hash;

package body Lang.VM.Code is

   use Ada.Strings.Unbounded;

   function C_Slot_New return System.Address;
   pragma Import (C, C_Slot_New, "jitstore_slot_new");

   procedure C_Set_Owner (Slot : System.Address; Owner : System.Address);
   pragma Import (C, C_Set_Owner, "jitstore_set_owner");

   function New_Jit_Slot return Jit_Slot_Access is
      S : constant Jit_Slot_Access := new Jit_Slot'(Native => C_Slot_New, Alt => System.Null_Address, Tier => 0);
   begin
      C_Set_Owner (S.Native, S.all'Address);
      return S;
   end New_Jit_Slot;

   package Name_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type        => String,
      Element_Type    => Natural,
      Hash            => Ada.Strings.Hash,
      Equivalent_Keys => "=");

   package Str_Vec is new Ada.Containers.Vectors (Positive, Unbounded_String);
   package Nat_Vec is new Ada.Containers.Vectors (Positive, Natural);

   function Builtin_Of (Name : String) return Builtin_Id is
   begin
      if Name = "IO.puts" or Name = "puts" then
         return Bi_Puts;
      elsif Name = "String.concat" or Name = "concat" then
         return Bi_Concat;
      elsif Name = "String.len" or Name = "len" then
         return Bi_Len;
      elsif Name = "Int.to_string" or Name = "to_string" then
         return Bi_Int_To_String;
      elsif Name = "List.append" or Name = "List_Append" then
         return Bi_List_Append;
      elsif Name = "List.get" or Name = "List_Get" then
         return Bi_List_Get;
      elsif Name = "List.len" or Name = "List_Len" or Name = "List.length" then
         return Bi_List_Len;
      elsif Name = "String.get" or Name = "String_Get" then
         return Bi_String_Get;
      elsif Name = "String.slice" or Name = "String_Slice" then
         return Bi_String_Slice;
      elsif Name = "IO.read_line" or Name = "read_line" then
         return Bi_Read_Line;
      elsif Name = "IO.read_int" or Name = "read_int" then
         return Bi_Read_Int;
      elsif Name = "Decimal.from_int" then
         return Bi_Float_From_Int;
      elsif Name = "Decimal.to_string" or Name = "Decimal_to_string" then
         return Bi_Float_To_String;
      elsif Name = "IO.eputs" or Name = "eputs" then
         return Bi_Err_Puts;
      elsif Name = "Valkane.panic" or Name = "panic" then
         return Bi_Panic;
      elsif Name = "Atomic.load" then
         return Bi_Atomic_Load;
      elsif Name = "Atomic.store" then
         return Bi_Atomic_Store;
      elsif Name = "Atomic.add" then
         return Bi_Atomic_Add;
      elsif Name = "Atomic.cas" then
         return Bi_Atomic_Cas;
      elsif Name = "Value.hash" then
         return Bi_Value_Hash;
      elsif Name = "Value.same" then
         return Bi_Value_Same;
      elsif Name = "IO.read_file" or Name = "read_file" then
         return Bi_Read_File;
      elsif Name = "Bit.and" or Name = "Bit_and" or Name = "and" then
         return Bi_Bit_And;
      elsif Name = "Bit.or" or Name = "Bit_or" or Name = "or" then
         return Bi_Bit_Or;
      elsif Name = "Bit.xor" or Name = "Bit_xor" or Name = "xor" then
         return Bi_Bit_Xor;
      elsif Name = "Bit.not" or Name = "Bit_not" or Name = "not" then
         return Bi_Bit_Not;
      elsif Name = "Bit.shl" or Name = "Bit_shl" or Name = "shl" then
         return Bi_Bit_Shl;
      elsif Name = "Bit.shr" or Name = "Bit_shr" or Name = "shr" then
         return Bi_Bit_Shr;
      elsif Name = "String.hash" or Name = "Text.hash" then
         return Bi_Text_Hash;
      elsif Name = "List.pop" or Name = "List_Pop" then
         return Bi_List_Pop;
      elsif Name = "List.set" or Name = "List_Set" then
         return Bi_List_Set;
      elsif Name = "String.compare" then
         return Bi_String_Compare;
      elsif Name = "String.from_code" then
         return Bi_String_From_Code;
      elsif Name = "String.upper" then
         return Bi_String_Upper;
      elsif Name = "String.lower" then
         return Bi_String_Lower;
      elsif Name = "Decimal.parse" then
         return Bi_Float_Parse;
      elsif Name = "Decimal.sqrt" then
         return Bi_Float_Sqrt;
      elsif Name = "Decimal.exp" then
         return Bi_Float_Exp;
      elsif Name = "Decimal.ln" then
         return Bi_Float_Ln;
      elsif Name = "Decimal.sin" then
         return Bi_Float_Sin;
      elsif Name = "Decimal.cos" then
         return Bi_Float_Cos;
      elsif Name = "Decimal.tan" then
         return Bi_Float_Tan;
      elsif Name = "Decimal.atan" then
         return Bi_Float_Atan;
      elsif Name = "Decimal.floor" then
         return Bi_Float_Floor;
      elsif Name = "Decimal.ceil" then
         return Bi_Float_Ceil;
      elsif Name = "Decimal.round" then
         return Bi_Float_Round;
      elsif Name = "Decimal.trunc" then
         return Bi_Float_Trunc;
      elsif Name = "Decimal.pow" then
         return Bi_Float_Pow;
      elsif Name = "Decimal.atan2" then
         return Bi_Float_Atan2;
      elsif Name = "Decimal.to_int" then
         return Bi_Float_To_Int;
      elsif Name = "Clock.monotonic_ms" then
         return Bi_Clock_Mono_Ms;
      elsif Name = "Clock.sleep_ms" then
         return Bi_Clock_Sleep_Ms;
      elsif Name = "Char.to_text" then
         return Bi_Char_To_Text;
      elsif Name = "Char.code" then
         return Bi_Char_Code;
      elsif Name = "Char.from_code" then
         return Bi_Char_From_Code;
      elsif Name = "Os.write_file" then
         return Bi_Os_Write_File;
      elsif Name = "Os.file_exists" then
         return Bi_Os_File_Exists;
      elsif Name = "Os.list_dir" then
         return Bi_Os_List_Dir;
      elsif Name = "Os.get_env" then
         return Bi_Os_Get_Env;
      elsif Name = "Os.cwd" then
         return Bi_Os_Cwd;
      elsif Name = "Os.remove_file" then
         return Bi_Os_Remove_File;
      elsif Name = "Os.make_dir" then
         return Bi_Os_Make_Dir;
      elsif Name = "Os.append_file" then
         return Bi_Os_Append_File;
      elsif Name = "Os.copy_file" then
         return Bi_Os_Copy_File;
      elsif Name = "Os.move_file" then
         return Bi_Os_Move_File;
      elsif Name = "Os.file_size" then
         return Bi_Os_File_Size;
      elsif Name = "Os.is_dir" then
         return Bi_Os_Is_Dir;
      elsif Name = "Process.spawn" then
         return Bi_Process_Spawn;
      elsif Name = "Process.send" then
         return Bi_Process_Send;
      elsif Name = "Process.try_receive" then
         return Bi_Process_Try_Receive;
      elsif Name = "Process.receive" then
         return Bi_Process_Receive;
      elsif Name = "Process.mail_count" then
         return Bi_Process_Mail_Count;
      elsif Name = "Net.connect" then
         return Bi_Net_Connect;
      elsif Name = "Net.send" then
         return Bi_Net_Send;
      elsif Name = "Net.recv" then
         return Bi_Net_Recv;
      elsif Name = "Net.close" then
         return Bi_Net_Close;
      elsif Name = "Net.listen" then
         return Bi_Net_Listen;
      elsif Name = "Net.accept" then
         return Bi_Net_Accept;
      elsif Name = "Os.is_dir" then
         return Bi_Os_Is_Dir;
      elsif Name = "File.read" then
         return Bi_File_Read;
      elsif Name = "File.write" then
         return Bi_File_Write;
      elsif Name = "File.append" then
         return Bi_File_Append;
      elsif Name = "File.exists" then
         return Bi_File_Exists;
      elsif Name = "File.remove" then
         return Bi_File_Remove;
      elsif Name = "File.size" then
         return Bi_File_Size;
      elsif Name = "File.copy" then
         return Bi_File_Copy;
      elsif Name = "File.move" then
         return Bi_File_Move;
      elsif Name = "File.copy_overwrite" then
         return Bi_File_Copy_Overwrite;
      elsif Name = "File.copy_overwrite" then
         return Bi_File_Copy_Overwrite;
      elsif Name = "String.len" then
         return Bi_String_Len;
      elsif Name = "String.get" then
         return Bi_String_Get;
      elsif Name = "String.slice" then
         return Bi_String_Slice;
      elsif Name = "String.compare" then
         return Bi_String_Compare;
      elsif Name = "String.starts_with" then
         return Bi_String_Starts_With;
      elsif Name = "String.ends_with" then
         return Bi_String_Ends_With;
      elsif Name = "String.contains" then
         return Bi_String_Contains;
      elsif Name = "String.index_of" then
         return Bi_String_Index_Of;
      elsif Name = "String.last_index_of" then
         return Bi_String_Last_Index_Of;
      elsif Name = "String.to_upper" then
         return Bi_String_Upper;
      elsif Name = "String.to_lower" then
         return Bi_String_Lower;
      elsif Name = "String.trim" then
         return Bi_String_Trim;
      elsif Name = "String.trim_start" then
         return Bi_String_Trim_Start;
      elsif Name = "String.trim_end" then
         return Bi_String_Trim_End;
      elsif Name = "String.split" then
         return Bi_String_Split;
      elsif Name = "String.replace" then
         return Bi_String_Replace;
      elsif Name = "String.replace_first" then
         return Bi_String_Replace_First;
      else
         return Bi_None;
      end if;
   end Builtin_Of;

   procedure Check_Supported (Op : Ir_Op; Func_Name : String) is
   begin
      case Op is
         when Op_Phi =>
            raise Compile_Error with
              Ir_Op'Image (Op) & " is not implemented by the VM (in " & Func_Name & ")";
         when others =>
            null;
      end case;
   end Check_Supported;

   function Compile (M : Ir_Module) return Program is
      N       : constant Natural := Natural (M.Funcs.Length);
      Func_Ix : Name_Maps.Map;
      Strs    : Str_Vec.Vector;
      Pool    : Nat_Vec.Vector;
      Funcs   : constant Func_Array_Access := new Func_Array (1 .. N);
      Result  : Program;
   begin
      for I in 1 .. N loop
         declare
            S : constant String := To_String (M.Funcs (I).Name);
         begin
            if not Func_Ix.Contains (S) then
               Func_Ix.Insert (S, I);
            end if;
         end;
      end loop;

      for FI in 1 .. N loop
         declare
            Src    : constant Ir_Func := M.Funcs (FI);
            Labels : Name_Maps.Map;
            Live   : Natural := 0;
            Code   : Code_Access;

            function Resolve (Label : Unbounded_String) return Natural is
               L : constant String := To_String (Label);
            begin
               if not Labels.Contains (L) then
                  raise Compile_Error with
                    "unknown label " & L & " in " & To_String (Src.Name);
               end if;
               return Labels.Element (L);
            end Resolve;

            function Intern (S : Unbounded_String) return Natural is
            begin
               Str_Vec.Append (Strs, S);
               return Natural (Str_Vec.Length (Strs));
            end Intern;

            function Lookup (Name : Unbounded_String) return Natural is
               S : constant String := To_String (Name);
            begin
               if not Func_Ix.Contains (S) then
                  raise Compile_Error with "unknown function " & S;
               end if;
               return Func_Ix.Element (S);
            end Lookup;

            procedure Push_Args (Args : Natural_Vectors.Vector;
                                 First, Count : out Natural) is
            begin
               First := Natural (Nat_Vec.Length (Pool)) + 1;
               Count := Natural (Args.Length);
               for A of Args loop
                  Nat_Vec.Append (Pool, A);
               end loop;
            end Push_Args;

            function Translate (Ins : Ir_Instr) return Code_Instr is
               R : Code_Instr;
            begin
               R.Op           := Ins.Op;
               R.Has_Dest     := Ins.Has_Dest;
               R.Dest         := Ins.Dest;
               R.Has_Src1     := Ins.Has_Src1;
               R.Src1         := Ins.Src1;
               R.Has_Src2     := Ins.Has_Src2;
               R.Src2         := Ins.Src2;
               R.Imm_Int      := Ins.Imm_Int;
               R.Imm_Float    := Ins.Imm_Float;
               R.Imm_Bool     := Ins.Imm_Bool;
               R.Cmp          := Ins.Cmp;
               R.Field_Index  := Ins.Field_Index;
               R.Method_Index := Ins.Method_Index;

               case Ins.Op is
                  when Op_Const_Str =>
                     R.Str := Intern (Ins.Imm_Str);
                  when Op_Br =>
                     R.Target   := Resolve (Ins.Label);
                     R.Target_F := Resolve (Ins.Imm_Str);
                  when Op_Jmp =>
                     R.Target := Resolve (Ins.Label);
                  when Op_Call =>
                     R.Builtin := Builtin_Of (To_String (Ins.Func_Name));
                     if R.Builtin = Bi_None then
                        R.Callee := Lookup (Ins.Func_Name);
                     end if;
                     Push_Args (Ins.Args, R.Args_First, R.Args_Count);
                  when Op_Spawn =>
                     R.Callee := Lookup (Ins.Spawn_Func);
                  when Op_New =>
                     R.Str := Intern (Ins.New_Type);
                     Push_Args (Ins.Args, R.Args_First, R.Args_Count);
                  when Op_DynCall | Op_VTableNew =>
                     Push_Args (Ins.Args, R.Args_First, R.Args_Count);
                  when Op_FfiCall =>
                     R.Str := Intern (Ins.Func_Name);
                     Push_Args (Ins.Args, R.Args_First, R.Args_Count);
                  when Op_FuncRef =>
                     R.Callee := Lookup (Ins.Func_Name);
                     Push_Args (Ins.Args, R.Args_First, R.Args_Count);
                  when Op_Call_Indirect =>
                     R.Has_Src1 := True;
                     R.Src1 := Ins.Src1;
                     Push_Args (Ins.Args, R.Args_First, R.Args_Count);
                  when Op_Send =>
                     R.Has_Src1 := True;
                     R.Src1     := Ins.Send_Target;
                     R.Has_Src2 := True;
                     R.Src2     := Ins.Send_Msg;
                  when Op_Receive =>
                     R.Has_Dest := True;
                     R.Dest     := Ins.Recv_Dest;
                     R.Recv_Timeout := Ins.Recv_Timeout;
                     R.Has_Recv_Timeout := Ins.Has_Recv_Timeout;
                     R.Recv_Pattern := Ins.Recv_Pattern;
                     R.Recv_Guard   := Ins.Recv_Guard;
                  when others =>
                     null;
               end case;
               return R;
            end Translate;

         begin
            declare
               Len       : constant Natural := Natural (Src.Instrs.Length);
               Back_Edge : array (1 .. Len) of Boolean := (others => False);

               function Is_Back_Edge (Ins : Ir_Instr) return Boolean is
               begin
                  case Ins.Op is
                     when Op_Jmp =>
                        return Labels.Contains (To_String (Ins.Label));
                     when Op_Br =>
                        return Labels.Contains (To_String (Ins.Label))
                          or else Labels.Contains (To_String (Ins.Imm_Str));
                     when others =>
                        return False;
                  end case;
               end Is_Back_Edge;

               J : Natural := 0;
            begin
               for K in 1 .. Len loop
                  declare
                     Ins : constant Ir_Instr := Src.Instrs (K);
                  begin
                     Check_Supported (Ins.Op, To_String (Src.Name));
                     if Ins.Op = Op_Label then
                        Labels.Include (To_String (Ins.Label), Live + 1);
                     else
                        Back_Edge (K) := Is_Back_Edge (Ins);
                        Live := Live + 1;
                     end if;
                  end;
               end loop;

               Code := new Code_Array (1 .. Live);
               for K in 1 .. Len loop
                  declare
                     Ins : constant Ir_Instr := Src.Instrs (K);
                  begin
                     if Ins.Op /= Op_Label then
                        J := J + 1;
                        Code (J) := Translate (Ins);
                        Code (J).Safepoint := Back_Edge (K);
                     end if;
                  end;
               end loop;

               if Live > 0 then
                  Code (1).Safepoint := True;
               end if;
            end;

            declare
               Max_R : Natural := 0;
               K     : Natural;
            begin
               for C of Code.all loop
                  Max_R := Natural'Max (Max_R, Natural'Max (C.Dest, Natural'Max (C.Src1, C.Src2)));
                  for J in 1 .. C.Args_Count loop
                     K := C.Args_First + J - 1;
                     Max_R := Natural'Max (Max_R, Pool (K));
                  end loop;
               end loop;
               Funcs (FI) := (Code       => Code,
                              Frame_Size => Natural'Max (Max_R + 1, Natural (Src.Params.Length)),
                              Owned_Mask => Src.Owned_Mask,
                              Flags      => Src.Flags,
                              Limits     => Src.Limits,
                              Jit        => New_Jit_Slot);
            end;
         end;
      end loop;

      Result.Funcs := Funcs;

      Result.Calls := new Call_Info_Array (0 .. Funcs.all'Last);
      Result.Calls.all := (others => (Native     => System.Null_Address,
                                      Frame_Size => 0,
                                      Owned_Mask => 0));
      for I in Funcs.all'Range loop
         if Funcs (I).Jit /= null then
            Result.Calls (I) := (Native     => Funcs (I).Jit.Native,
                                 Frame_Size => Funcs (I).Frame_Size,
                                 Owned_Mask => Funcs (I).Owned_Mask);
         end if;
      end loop;

      Result.Strings := new String_Array (1 .. Natural (Str_Vec.Length (Strs)));
      Result.Name_Handles := new Handle_Array (1 .. Natural (Str_Vec.Length (Strs)));
      for I in 1 .. Natural (Str_Vec.Length (Strs)) loop
         Result.Strings (I) := Strs (I);
         Result.Name_Handles (I) := Lang.VM.Text.Make_Immortal (To_String (Strs (I)));
      end loop;

      Result.Args := new Natural_Array (1 .. Natural (Nat_Vec.Length (Pool)));
      for I in 1 .. Natural (Nat_Vec.Length (Pool)) loop
         Result.Args (I) := Pool (I);
      end loop;

      Result.Drops := new Natural_Array (1 .. Natural (Str_Vec.Length (Strs)));
      for I in 1 .. Natural (Str_Vec.Length (Strs)) loop
         declare
            S : constant String := To_String (Strs (I));
         begin
            if Func_Ix.Contains (S & ".drop") then
               Result.Drops (I) := Func_Ix.Element (S & ".drop");
            elsif Func_Ix.Contains ("drop") then
               Result.Drops (I) := Func_Ix.Element ("drop");
            else
               Result.Drops (I) := 0;
            end if;
         end;
      end loop;

      return Result;
   end Compile;

end Lang.VM.Code;
