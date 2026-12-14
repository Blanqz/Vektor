separate (Lang.VM.Allocator)
   procedure Grow_Obj (P : Process_Access) is
      Old_Cap    : constant Natural := P.Obj_Cap;
      Batch      : constant Positive := Positive'Max (1, P.Object_Chunks / 8);
      New_Chunks : constant Natural := P.Object_Chunks + Batch;
      New_Cap    : constant Natural := Old_Cap + Batch * Obj_Chunk_Size;
      Fresh      : constant Obj_Chunk_Table_Access := new Obj_Chunk_Table (1 .. New_Chunks);
   begin
      if P.Object_Pool /= null then
         Fresh (1 .. P.Object_Chunks) := P.Object_Pool (1 .. P.Object_Chunks);
         Free_Obj_Table (P.Object_Pool);
      end if;
      for K in P.Object_Chunks + 1 .. New_Chunks loop
         Fresh (K) := new Obj_Chunk;
      end loop;
      P.Object_Pool := Fresh;
      P.Object_Chunks := New_Chunks;
      P.Obj_Cap := New_Cap;
      Resize_Free (P.Obj_Free, P.Obj_Free_Top, New_Cap);
      for I in reverse Old_Cap + 1 .. New_Cap loop
         P.Obj_Free_Top := P.Obj_Free_Top + 1;
         P.Obj_Free (P.Obj_Free_Top) := I;
      end loop;
   end Grow_Obj;
