with Lang.VM.Gc_Policy;
with Lang.VM.Logical_Identity;
with Lang.VM.Observation;
with Lang.VM.Allocation_Site;
with Lang.VM.Region_Buffer;
with Lang.VM.PCMM;
separate (Lang.VM.Allocator)
   function Alloc_Str (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is
      S : Natural;
      Region_Hint : Natural;
      Buffer_Id : Natural;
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

      Region_Hint := Lang.VM.Allocation_Site.Region_For_Site (1);
      Buffer_Id := 0;
      for I in 1 .. P.Buffer_Top loop
         if P.Region_Buffers (I).Class = Lang.VM.Gc_Policy.Region_Class'Val(Region_Hint)
            and then P.Region_Buffers (I).Owner = 1 then
            Buffer_Id := I;
            exit;
         end if;
      end loop;
      if Buffer_Id = 0 and then P.Buffer_Top < Lang.VM.Region_Buffer.Max_Buffers then
         P.Buffer_Top := P.Buffer_Top + 1;
         Buffer_Id := P.Buffer_Top;
         P.Region_Buffers (Buffer_Id) := Lang.VM.Region_Buffer.Make_Buffer
          (Region_Id => Lang.VM.Gc_Policy.Region_Id(Region_Hint), Owner => 1,
           Class => Lang.VM.Gc_Policy.Region_Class'Val(Region_Hint),
           Size_Class => Lang.VM.Gc_Policy.Str_Bytes);
         P.Next_Buffer_Id := P.Next_Buffer_Id + 1;
      end if;

      if Buffer_Id /= 0 then
         S := Lang.VM.Region_Buffer.Alloc_From_Buffer
           (P.Region_Buffers (Buffer_Id), Lang.VM.Gc_Policy.Str_Bytes);
      else
         S := 0;
      end if;

      if S = 0 and then Buffer_Id /= 0 then
         if Lang.VM.PCMM.Expand_Reservation (P, Lang.VM.Gc_Policy.Str_Bytes * 128) then
            P.PCMM_Reserved := P.PCMM_Reserved + Lang.VM.Gc_Policy.Str_Bytes * 128;
            if Lang.VM.Region_Buffer.Refill_Buffer
               (P.Region_Buffers (Buffer_Id)) then
               S := Lang.VM.Region_Buffer.Alloc_From_Buffer
                 (P.Region_Buffers (Buffer_Id), Lang.VM.Gc_Policy.Str_Bytes);
            end if;
         end if;
      end if;

      if S = 0 then
         S := P.Str_Free (P.Str_Free_Top);
         P.Str_Free_Top := P.Str_Free_Top - 1;
      end if;

      Lang.VM.Text.Assign (Str_At (P, S).Chars, "");
      Str_At (P, S).In_Use := True;
      Str_At (P, S).Pinned := False;
      Str_At (P, S).Large := False;
      Str_At (P, S).Buf_Id := 0;
      Str_At (P, S).Gen := P.GC_Generation;
      Str_At (P, S).Logical_Id := Natural (Lang.VM.Logical_Identity.Assign_Logical_Id (P, S));
      P.Allocs_Since_GC := P.Allocs_Since_GC + 1;
      P.Bytes_Since_GC := P.Bytes_Since_GC + Lang.VM.Gc_Policy.Str_Bytes;
      Lang.VM.Observation.Record_Allocation (1, Lang.VM.Gc_Policy.Str_Bytes);
      Lang.VM.Allocation_Site.Note_Allocation (1, Lang.VM.Gc_Policy.Str_Bytes);
      if M.Params.Nursery_Allocs > 0 and then P.Allocs_Since_GC >= M.Params.Nursery_Allocs then
         P.GC_Pending := True;
      end if;
      if M.GC_Stress_Interval > 0 and then P.Allocs_Since_GC >= M.GC_Stress_Interval then
         P.GC_Pending := True;
      end if;
      return S;
   end Alloc_Str;
