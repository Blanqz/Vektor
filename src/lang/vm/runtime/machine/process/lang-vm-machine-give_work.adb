separate (Lang.VM.Machine)
   procedure Give_Work (M : in out Machine; Thief : Natural) is
      Q    : Process_Lists.List renames M.Sched.Runq;
      Cur  : Process_Lists.Cursor := Q.Last;
      Want : Natural := 0;
      Sent : Natural := 0;
   begin
      if M.Sched.Runnable >= 2 then
         Want := Natural'Min (M.Executor.Steal_Amount (M.Sched.Runnable), M.Sched.Runnable - 1);
      end if;
      while Want > 0 and then Process_Lists.Has_Element (Cur) loop
         declare
            P    : constant Process_Access := Process_Lists.Element (Cur);
            Prev : Process_Lists.Cursor := Process_Lists.Previous (Cur);
         begin
            Q.Delete (Cur);
            P.Queued := False;
            if P.Status = Proc_Runnable then
               M.Sched.Runnable := M.Sched.Runnable - 1;
               for I in 1 .. Natural (M.Owned.Length) loop
                  if M.Owned (I) = P then
                     M.Owned.Delete (I);
                     exit;
                  end if;
               end loop;
               M.Migr.Count := M.Migr.Count + 1;
               M.Migr.Entries := M.Migr.Entries + P.Str_Cap + P.Obj_Cap + P.VT_Cap + P.Box_Cap;
               M.Shared.Registry.Reassign (P.Id, Thief);
               Post_Item (M.Shared, Thief, (Kind => Inbound_Adopt, Proc => P, Msg => null, Thief => 0, Pid => 0, Root => Lang.VM.Tagged_Word.Make_Small_Int (0)));
               Sent := Sent + 1;
               Want := Want - 1;
            end if;
            Cur := Prev;
         end;
      end loop;
      if Sent = 0 then
         Post_Item (M.Shared, Thief, (Kind => Inbound_Denied, Proc => null, Msg => null, Thief => 0, Pid => 0, Root => Lang.VM.Tagged_Word.Make_Small_Int (0)));
      end if;
   end Give_Work;
