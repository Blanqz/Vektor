separate (Lang.VM.Allocator)
   procedure Grow_VT (P : Process_Access) is
      Old_Cap    : constant Natural := P.VT_Cap;
      Batch      : constant Positive := Positive'Max (1, P.VTable_Chunks / 8);
      New_Chunks : constant Natural := P.VTable_Chunks + Batch;
      New_Cap    : constant Natural := Old_Cap + Batch * VT_Chunk_Size;
      Fresh      : constant VT_Chunk_Table_Access := new VT_Chunk_Table (1 .. New_Chunks);
   begin
      if P.VTable_Pool /= null then
         Fresh (1 .. P.VTable_Chunks) := P.VTable_Pool (1 .. P.VTable_Chunks);
         Free_VT_Table (P.VTable_Pool);
      end if;
      for K in P.VTable_Chunks + 1 .. New_Chunks loop
         Fresh (K) := new VT_Chunk;
      end loop;
      P.VTable_Pool := Fresh;
      P.VTable_Chunks := New_Chunks;
      P.VT_Cap := New_Cap;
      Resize_Free (P.VT_Free, P.VT_Free_Top, New_Cap);
      for I in reverse Old_Cap + 1 .. New_Cap loop
         P.VT_Free_Top := P.VT_Free_Top + 1;
         P.VT_Free (P.VT_Free_Top) := I;
      end loop;
   end Grow_VT;
