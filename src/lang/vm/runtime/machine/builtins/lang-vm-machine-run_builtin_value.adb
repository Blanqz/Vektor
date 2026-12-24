with Interfaces;
separate (Lang.VM.Machine)
procedure Run_Builtin_Value (M    : in out Machine;
                             P    : Process_Access;
                             Base : Natural;
                             Ins  : VC.Code_Instr) is
   use type Interfaces.Unsigned_64;

   function Arg (I : Positive) return TW is
   begin
      return P.Stack (Base + M.Prog.Args (Ins.Args_First + I - 1));
   end Arg;

   procedure Set_Dest (W : TW) is
   begin
      P.Stack (Base + Ins.Dest) := W;
   end Set_Dest;
begin
   case Ins.Builtin is
      when VC.Bi_Value_Hash =>
         if Ins.Args_Count >= 1 then
            declare
               W : constant TW := Arg (1);
               S : constant Natural := Str_Slot (P, W);
               H : Interfaces.Integer_64;
            begin
               if S > 0 then
                  H := 7;
                  declare
                     Text : constant String := To_String (Chars_Of (P, W));
                  begin
                     for C of Text loop
                        H := (H * 31 + Interfaces.Integer_64 (Character'Pos (C))) mod 1_000_000_007;
                     end loop;
                  end;
               else
                  declare
                     U : Interfaces.Unsigned_64 :=
                       Interfaces.Unsigned_64 (Unbox_Int (P, W));
                  begin
                     U := U xor Interfaces.Shift_Right (U, 29);
                     U := U xor Interfaces.Shift_Left (U, 13);
                     U := U xor Interfaces.Shift_Right (U, 33);
                     H := Interfaces.Integer_64 (U mod 2 ** 62);
                  end;
               end if;
               if Ins.Has_Dest then
                  Set_Dest (Make_Small_Int (H));
               end if;
            end;
         end if;

      when VC.Bi_Value_Same =>
         if Ins.Args_Count >= 2 then
            declare
               A  : constant TW := Arg (1);
               B  : constant TW := Arg (2);
               SA : constant Natural := Str_Slot (P, A);
               SB : constant Natural := Str_Slot (P, B);
               Eq : Boolean;
            begin
               if SA > 0 and then SB > 0 then
                  Eq := To_String (Chars_Of (P, A)) = To_String (Chars_Of (P, B));
               elsif SA = 0 and then SB = 0 then
                  Eq := Unbox_Int (P, A) = Unbox_Int (P, B);
               else
                  Eq := False;
               end if;
               if Ins.Has_Dest then
                  Set_Dest (Make_Small_Int (if Eq then 1 else 0));
               end if;
            end;
         end if;

      when others =>
         null;
   end case;
end Run_Builtin_Value;
