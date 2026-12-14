separate (Lang.VM.Allocator)
   procedure Grow_Str (P : Process_Access) is
      Old_Cap    : constant Natural := P.Str_Cap;
      Batch      : constant Positive := Positive'Max (1, P.String_Chunks / 8);
      New_Chunks : constant Natural := P.String_Chunks + Batch;
      New_Cap    : constant Natural := Old_Cap + Batch * Str_Chunk_Size;
      Fresh      : constant Str_Chunk_Table_Access := new Str_Chunk_Table (1 .. New_Chunks);
   begin
      if P.String_Pool /= null then
         Fresh (1 .. P.String_Chunks) := P.String_Pool (1 .. P.String_Chunks);
         Free_Str_Table (P.String_Pool);
      end if;
      for K in P.String_Chunks + 1 .. New_Chunks loop
         Fresh (K) := new Str_Chunk;
      end loop;
      P.String_Pool := Fresh;
      P.String_Chunks := New_Chunks;
      P.Str_Cap := New_Cap;
      Resize_Free (P.Str_Free, P.Str_Free_Top, New_Cap);
      for I in reverse Old_Cap + 1 .. New_Cap loop
         P.Str_Free_Top := P.Str_Free_Top + 1;
         P.Str_Free (P.Str_Free_Top) := I;
      end loop;
   end Grow_Str;
