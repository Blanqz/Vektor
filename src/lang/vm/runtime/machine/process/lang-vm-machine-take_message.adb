separate (Lang.VM.Machine)
   function Take_Message (M : in out Machine; P : Process_Access; Index : Natural) return TW is
      E : constant Mail_Entry := Mail_Take_At (P, Index);
   begin
      if E.Block = null then
         return E.Root;
      end if;
      declare
         V : constant TW := Deep_Copy (M, E.Block, P, E.Root);
      begin
         Allocator.Destroy_Heap (E.Block);
         return V;
      end;
   end Take_Message;
