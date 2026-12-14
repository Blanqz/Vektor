separate (Lang.VM.Allocator)
   function Text_Of (P : Process_Access; Slot : Natural) return Lang.VM.Text.Handle is
      Id : constant Natural := Str_At (P, Slot).Buf_Id;
   begin
      if Str_At (P, Slot).Large and then Id > 0 then
         return P.Large_Buffers (Id).Data;
      end if;
      return Str_At (P, Slot).Chars;
   end Text_Of;
