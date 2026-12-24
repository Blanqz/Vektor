with Ada.Command_Line;
separate (Lang.VM.Machine)
   procedure Run_Builtin_Console (M    : in out Machine;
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
      case Ins.Builtin is
         when VC.Bi_Read_Line =>
            declare
               Buf  : Unbounded_String;
               Slot : constant Natural := Allocator.Alloc_Str (M, P);
            begin
               M.Shared.Console.Read_Line (Buf);
               Lang.VM.Text.Assign (Str_At (P, Slot).Chars, To_String (Buf));
               if Ins.Has_Dest then
                  Set_Dest (Str_Ptr (Slot));
               end if;
            end;

         when VC.Bi_Read_Int =>
            declare
               Buf : Unbounded_String;
               Val : Integer_64;
            begin
               M.Shared.Console.Read_Line (Buf);
               Val := Integer_64'Value (Ada.Strings.Fixed.Trim (To_String (Buf), Ada.Strings.Both));
               if Ins.Has_Dest then
                  Set_Dest (Make_Small_Int (Val));
               end if;
            exception
               when others =>
                  if Ins.Has_Dest then
                     Set_Dest (Zero);
                  end if;
            end;

         when VC.Bi_Panic =>
            declare
               Msg : constant String :=
                 (if Ins.Args_Count >= 1 and then Is_Heap_Pointer (Arg (1))
                  then "panic: " & To_String (Chars_Of (P, Arg (1)))
                  else "panic");
            begin
               M.Shared.Console.Put_Error_Line (Msg);
               Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
               P.Status := Proc_Dead;
               P.Depth := 0;
            end;
         when VC.Bi_Err_Puts =>
            if Ins.Args_Count >= 1 then
               declare
                  V   : constant TW := Arg (1);
                  Msg : constant String :=
                    (if Is_Heap_Pointer (V) then To_String (Chars_Of (P, V))
                     elsif V = Make_None then "none"
                     elsif V = Make_None then "none"
                     else Integer_64'Image (Unbox_Int (P, V)));
               begin
                  M.Shared.Console.Put_Error_Line (Msg);
               end;
            end if;
            if Ins.Has_Dest then
               Set_Dest (Zero);
            end if;

         when VC.Bi_Clock_Mono_Ms =>
            if Ins.Has_Dest then
               declare
                  Span : constant Ada.Real_Time.Time_Span :=
                    Ada.Real_Time."-" (Ada.Real_Time.Clock, Mono_Epoch);
               begin
                  Set_Dest (Make_Small_Int (Integer_64 (
                    Long_Float (Ada.Real_Time.To_Duration (Span)) * 1000.0)));
               end;
            end if;

         when VC.Bi_Clock_Sleep_Ms =>
            declare
               Ms : constant Integer_64 := Unbox_Int (P, Arg (1));
            begin
               if Ms > 0 then
                  delay Duration (Long_Float (Ms) / 1000.0);
               end if;
               if Ins.Has_Dest then
                  Set_Dest (Make_Unit);
               end if;
            end;

         when VC.Bi_None =>
            null;



         when others => null;
      end case;
end Run_Builtin_Console;