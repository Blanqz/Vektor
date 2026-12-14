separate (Lang.VM.Machine)
   function Last_Result (M : Machine) return TW is
   begin
      return M.Shared.Registry.Main_Result;
   end Last_Result;
