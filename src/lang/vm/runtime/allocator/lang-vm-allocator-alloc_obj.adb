with Lang.VM.Gc_Policy;
separate (Lang.VM.Allocator)
   function Alloc_Obj (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is
      Min_Obj_Interval : constant Natural := Natural'Max (64, P.Obj_Cap / 8);
      S : Natural;
   begin
      if P.Obj_Free_Top = 0 then
         Grow_Obj (P);
         if P.Allocs_Since_GC >= Min_Obj_Interval then
            P.GC_Pending := True;
         end if;
      end if;
      if Lang.VM.Gc_Policy.Low (P.Obj_Free_Top, P.Obj_Cap, M.Params.Free_Shift)
        and then P.Allocs_Since_GC >= Min_Obj_Interval
      then
         P.GC_Pending := True;
      end if;
      S := P.Obj_Free (P.Obj_Free_Top);
      P.Obj_Free_Top := P.Obj_Free_Top - 1;
      Lang.VM.Text.Release (Obj_At (P, S).Type_Name);
      Obj_At (P, S).Drop := 0;
      Obj_At (P, S).Count := 0;
      Obj_At (P, S).Fields := null;
      Obj_At (P, S).In_Use := True;
      Obj_At (P, S).Pinned := False;
      Obj_At (P, S).Remembered := False;
      Obj_At (P, S).Gen := P.GC_Generation;
      P.Allocs_Since_GC := P.Allocs_Since_GC + 1;
      P.Bytes_Since_GC := P.Bytes_Since_GC + Lang.VM.Gc_Policy.Obj_Bytes;
      if M.Params.Nursery_Allocs > 0 and then P.Allocs_Since_GC >= M.Params.Nursery_Allocs then
         P.GC_Pending := True;
      end if;
      if M.GC_Stress_Interval > 0 and then P.Allocs_Since_GC >= M.GC_Stress_Interval then
         P.GC_Pending := True;
      end if;
      return S;
   end Alloc_Obj;