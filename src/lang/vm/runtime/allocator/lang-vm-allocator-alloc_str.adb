with Lang.VM.Gc_Policy;
separate (Lang.VM.Allocator)
   function Alloc_Str (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is
      S : Natural;
   begin
      if P.Str_Free_Top = 0 then
         Grow_Str (P);
         P.GC_Pending := True;
      end if;
      if Lang.VM.Gc_Policy.Low (P.Str_Free_Top, P.Str_Cap, M.Params.Free_Shift)
        and then P.Allocs_Since_GC >= Natural'Max (64, P.Str_Cap / 8)
      then
         P.GC_Pending := True;
      end if;
      S := P.Str_Free (P.Str_Free_Top);
      P.Str_Free_Top := P.Str_Free_Top - 1;
      Lang.VM.Text.Assign (Str_At (P, S).Chars, "");
      Str_At (P, S).In_Use := True;
      Str_At (P, S).Pinned := False;
      Str_At (P, S).Large := False;
      Str_At (P, S).Buf_Id := 0;
      Str_At (P, S).Gen := P.GC_Generation;
      P.Allocs_Since_GC := P.Allocs_Since_GC + 1;
      P.Bytes_Since_GC := P.Bytes_Since_GC + Lang.VM.Gc_Policy.Str_Bytes;
      if M.Params.Nursery_Allocs > 0 and then P.Allocs_Since_GC >= M.Params.Nursery_Allocs then
         P.GC_Pending := True;
      end if;
      if M.GC_Stress_Interval > 0 and then P.Allocs_Since_GC >= M.GC_Stress_Interval then
         P.GC_Pending := True;
      end if;
      return S;
   end Alloc_Str;