separate (Lang.VM.Allocator)
   function Alloc_Box (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is
      S : Natural;
   begin
      if P.Box_Free_Top = 0 then
         Grow_Box (P);
         P.GC_Pending := True;
      end if;
      if P.Box_Free_Top * 8 < P.Box_Cap then
         P.GC_Pending := True;
      end if;
      S := P.Box_Free (P.Box_Free_Top);
      P.Box_Free_Top := P.Box_Free_Top - 1;
      Box_At (P, S).Header := Lang.VM.Box_Header.Make (Lang.VM.Box_Header.Kind_Float64);
      Box_At (P, S).Value := 0;
      Box_At (P, S).In_Use := True;
      Box_At (P, S).Gen := P.GC_Generation;
      P.Allocs_Since_GC := P.Allocs_Since_GC + 1;
      if M.GC_Stress_Interval > 0 and then P.Allocs_Since_GC >= M.GC_Stress_Interval then
         P.GC_Pending := True;
      end if;
      return S;
   end Alloc_Box;