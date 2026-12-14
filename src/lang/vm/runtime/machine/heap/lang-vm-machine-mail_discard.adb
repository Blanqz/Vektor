separate (Lang.VM.Machine)
   procedure Mail_Discard (P : Process_Access) is
   begin
      while P.Mail_Count > 0 loop
         declare
            E : constant Mail_Entry := Mail_Take_At (P, 0);
         begin
            if E.Block /= null then
               Allocator.Destroy_Heap (E.Block);
            end if;
         end;
      end loop;
   end Mail_Discard;
