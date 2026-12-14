separate (Lang.VM.Allocator)
   function Alloc_Large_Buffer (P : Process_Access) return Natural is
   begin
      if P.Large_Buffers = null then
         P.Large_Buffers := new Large_Buffer_Array;
      end if;
      for I in 1 .. 64 loop
         if not P.Large_Buffers (I).In_Use then
            P.Large_Buffers (I).In_Use := True;
            P.Large_Buffers (I).RefCnt := 1;
            Lang.VM.Text.Release (P.Large_Buffers (I).Data);
            return I;
         end if;
      end loop;
      return 0;
   end Alloc_Large_Buffer;