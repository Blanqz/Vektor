separate (Lang.VM.Allocator)
   function Alloc_Str (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is
      S : Natural;
   begin
      if P.Str_Free_Top = 0 then
         Grow_Str (P);
         P.GC_Pending := True;
      end if;
      if P.Str_Free_Top * 8 < P.Str_Cap then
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
      if M.GC_Stress_Interval > 0 and then P.Allocs_Since_GC >= M.GC_Stress_Interval then
         P.GC_Pending := True;
      end if;
      return S;
   end Alloc_Str;