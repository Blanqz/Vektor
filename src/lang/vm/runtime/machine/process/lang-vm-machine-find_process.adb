separate (Lang.VM.Machine)
   function Find_Process (M : Machine; Pid : Natural) return Process_Access is
   begin
      return M.Shared.Registry.Lookup (Pid);
   end Find_Process;
