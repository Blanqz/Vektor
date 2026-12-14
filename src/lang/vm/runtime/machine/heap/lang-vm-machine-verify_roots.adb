separate (Lang.VM.Machine)
   procedure Verify_Roots (M : in out Machine) is
   begin
      for I in 1 .. Natural (M.Owned.Length) loop
         declare
            P : constant Process_Access := M.Owned (I);
         begin
            if P.Assigned_Thread /= M.Worker_Id
              or else M.Shared.Registry.Owner_Of (P.Id) /= M.Worker_Id
            then
               M.Shared.Console.Put_Line ("verify: process owned by another worker" & Natural'Image (P.Id));
            end if;
            if M.Shared.Registry.Status_Of (P.Id) /= P.Status then
               M.Shared.Console.Put_Line ("verify: registry status differs in process" & Natural'Image (P.Id));
            end if;
            for F in 1 .. P.Depth loop
               if P.Frames (F).Base < 1 or else P.Frames (F).Base + P.Frames (F).Reg_Count - 1 > P.Stack.all'Length then
                  M.Shared.Console.Put_Line ("verify: bad frame layout in process" & Natural'Image (P.Id));
               end if;
               if P.Frames (F).Func > Natural (M.Prog.Funcs'Length) then
                  M.Shared.Console.Put_Line ("verify: bad function id in process" & Natural'Image (P.Id));
               end if;
            end loop;
            if P.Mail_Head >= P.Mail.all'Length or else P.Mail_Count > P.Mail.all'Length then
               M.Shared.Console.Put_Line ("verify: bad mailbox in process" & Natural'Image (P.Id));
            end if;
         end;
      end loop;
   end Verify_Roots;