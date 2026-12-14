separate (Lang.VM.Machine)
   function Now (M : Machine) return Natural is
   begin
      return M.Shared.Dispatch.Now;
   end Now;
