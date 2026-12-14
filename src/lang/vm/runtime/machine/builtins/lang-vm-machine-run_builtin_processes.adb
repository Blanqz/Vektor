separate (Lang.VM.Machine)
   procedure Run_Builtin_Processes (M    : in out Machine;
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
         when VC.Bi_Process_Spawn =>
            declare
               Name : constant String :=
                 (if Ins.Args_Count >= 1 then To_String (Chars_Of (P, Arg (1))) else "");
               NewPid : Natural;
            begin
               Spawn_Process (M, Name, NewPid);
               if Ins.Has_Dest then
                  Set_Dest (Make_Small_Int (Integer_64 (NewPid)));
               end if;
            end;

         when VC.Bi_Process_Send =>
            declare
               Exists : constant Boolean :=
                 Ins.Args_Count >= 1
                 and then Find_Process (M, Natural (Unbox_Int (P, Arg (1)))) /= null;
            begin
               if Exists and then Ins.Args_Count >= 2 then
                  if not Send_Message (M, P, Natural (Unbox_Int (P, Arg (1))), Arg (2)) then
                     null;
                  end if;
               end if;
               if Ins.Has_Dest then
                  Set_Dest (Make_Bool (Exists));
               end if;
            end;

         when VC.Bi_Process_Receive =>
            begin
               Drain_Inbox (M);
               if P.Mail_Count > 0 then
                  if Ins.Has_Dest then
                     Set_Dest (Take_Message (M, P, 0));
                  end if;
               else
                  if P.Depth > 0 then
                     P.Frames (P.Depth).Pc := P.Frames (P.Depth).Pc - 1;
                  end if;
                  Set_Status (M, P, Proc_Blocked);
                  if P.Blocked_Until = 0 then
                     P.Blocked_Until := Natural'Last;
                  end if;
               end if;
            end;

         when VC.Bi_Process_Try_Receive =>
            begin
               Drain_Inbox (M);
               if P.Mail_Count > 0 then
                  if Ins.Has_Dest then
                     Set_Dest (Take_Message (M, P, 0));
                  end if;
               else
                  if Ins.Has_Dest then
                     Set_Dest (Make_None);
                  end if;
               end if;
            end;

         when VC.Bi_Process_Mail_Count =>
            Drain_Inbox (M);
            if Ins.Has_Dest then
               Set_Dest (Make_Small_Int (Integer_64 (P.Mail_Count)));
            end if;

         when others => null;
      end case;
end Run_Builtin_Processes;
