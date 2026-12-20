separate (Lang.VM.Allocator)
   procedure Init_Heap (M : in out Lang.VM.Machine.Machine; P : Process_Access) is
      Pol : constant Lang.VM.Gc_Policy.Params := M.Shared.Policy.Current;
   begin
      Init_Regions (P, Natural (Pol.Region_Count));
   end Init_Heap;
