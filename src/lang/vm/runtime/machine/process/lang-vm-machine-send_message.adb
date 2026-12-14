separate (Lang.VM.Machine)
   function Send_Message (M : in out Machine; Src : Process_Access;
                          Target_Pid : Natural; Value : TW) return Boolean is
      Target : Process_Access;
      Owner  : Natural;
      Msg    : Process_Access := null;
   begin
      M.Shared.Registry.Route (Target_Pid, Target, Owner);
      if Target = null then
         return False;
      end if;
      if Is_Heap_Pointer (Value) or else Is_Box (Value) then
         Msg := new Process;
         Allocator.Init_Heap (M, Msg);
         Msg.Result := Deep_Copy (M, Src, Msg, Value);
      end if;
      Post_Item (M.Shared, Owner,
                 (Kind => Inbound_Deliver, Proc => null, Msg => Msg, Thief => 0,
                  Pid => Target_Pid, Root => Value));
      if Owner = M.Worker_Id then
         Drain_Inbox (M);
      end if;
      return True;
   end Send_Message;
