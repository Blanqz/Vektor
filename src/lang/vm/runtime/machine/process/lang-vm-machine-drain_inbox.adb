separate (Lang.VM.Machine)
   procedure Drain_Inbox (M : in out Machine) is
   begin
      M.Shared.Dispatch.Take (M.Worker_Id, M.Inbox_Items);
      for I in 1 .. Natural (M.Inbox_Items.Length) loop
         declare
            Item : constant Inbound := M.Inbox_Items (I);
         begin
            case Item.Kind is
               when Inbound_Adopt =>
                  Adopt_Local (M, Item.Proc);
                  M.Steal_Out := False;
                  M.Denials := 0;

               when Inbound_Deliver =>
                  declare
                     Owner  : Natural;
                     Target : Process_Access;
                  begin
                     M.Shared.Registry.Route (Item.Pid, Target, Owner);
                     if Target = null then
                        if Item.Msg /= null then
                           Allocator.Destroy_Heap (Item.Msg);
                        end if;
                     elsif Owner /= M.Worker_Id then
                        Post_Item (M.Shared, Owner, Item);
                     elsif Target.Status = Proc_Dead then
                        if Item.Msg /= null then
                           Allocator.Destroy_Heap (Item.Msg);
                        end if;
                     elsif Target.Mail_Count >= Target.Lim_Mailbox then
                        if Item.Msg /= null then
                           Allocator.Destroy_Heap (Item.Msg);
                        end if;
                        Violate (M, Target, "mailbox");
                        if Target /= M.Current then
                           Mail_Discard (Target);
                           Reclaim (M, Target);
                        end if;
                     else
                        if Item.Msg = null then
                           Mail_Push (Target, (Block => null, Root => Item.Root));
                        else
                           if M.Verify_Roots and then Is_Heap_Pointer (Item.Msg.Result)
                             and then Str_Slot (Item.Msg, Item.Msg.Result) = 0
                             and then Obj_Slot (Item.Msg, Item.Msg.Result) = 0
                           then
                              M.Shared.Console.Put_Line ("verify: message root not in its block");
                           end if;
                           Mail_Push (Target, (Block => Item.Msg, Root => Item.Msg.Result));
                        end if;
                        M.Denials := 0;
                        if Target.Status = Proc_Blocked then
                           Set_Status (M, Target, Proc_Runnable);
                        end if;
                     end if;
                  end;

               when Inbound_Steal =>
                  M.Thieves.Append (Item.Thief);

               when Inbound_Denied =>
                  M.Steal_Out := False;
                  M.Denials := M.Denials + 1;
            end case;
         end;
      end loop;
   end Drain_Inbox;
