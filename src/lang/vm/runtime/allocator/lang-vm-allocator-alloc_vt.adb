separate (Lang.VM.Allocator)
   function Alloc_VT (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is
      S : Natural;
   begin
      if P.VT_Free_Top = 0 then
         Grow_VT (P);
         P.GC_Pending := True;
      end if;
      if P.VT_Free_Top * 8 < P.VT_Cap then
         P.GC_Pending := True;
      end if;
      S := P.VT_Free (P.VT_Free_Top);
      P.VT_Free_Top := P.VT_Free_Top - 1;
      VT_At (P, S).Methods := null;
      VT_At (P, S).In_Use := True;
      P.Allocs_Since_GC := P.Allocs_Since_GC + 1;
      if M.GC_Stress_Interval > 0 and then P.Allocs_Since_GC >= M.GC_Stress_Interval then
         P.GC_Pending := True;
      end if;
      return S;
   end Alloc_VT;