separate (Lang.VM.Allocator)
   procedure Grow_Box (P : Process_Access) is
      Old_Cap    : constant Natural := P.Box_Cap;
      Batch      : constant Positive := Positive'Max (1, P.Box_Chunks / 8);
      New_Chunks : constant Natural := P.Box_Chunks + Batch;
      New_Cap    : constant Natural := Old_Cap + Batch * Box_Chunk_Size;
      Fresh      : constant Box_Chunk_Table_Access := new Box_Chunk_Table (1 .. New_Chunks);
   begin
      if P.Box_Pool /= null then
         Fresh (1 .. P.Box_Chunks) := P.Box_Pool (1 .. P.Box_Chunks);
         Free_Box_Table (P.Box_Pool);
      end if;
      for K in P.Box_Chunks + 1 .. New_Chunks loop
         Fresh (K) := new Box_Chunk;
      end loop;
      P.Box_Pool := Fresh;
      P.Box_Chunks := New_Chunks;
      P.Box_Cap := New_Cap;
      Resize_Free (P.Box_Free, P.Box_Free_Top, New_Cap);
      for I in reverse Old_Cap + 1 .. New_Cap loop
         P.Box_Free_Top := P.Box_Free_Top + 1;
         P.Box_Free (P.Box_Free_Top) := I;
      end loop;
   end Grow_Box;
