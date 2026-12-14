separate (Lang.VM.Allocator)
   procedure Destroy_Heap (P : Process_Access) is
      Victim : Process_Access := P;
   begin
      if P.String_Pool /= null then
         for C in P.String_Pool'Range loop
            if P.String_Pool (C) /= null then
               for I in 1 .. Str_Chunk_Size loop
                  Lang.VM.Text.Release (P.String_Pool (C) (I).Chars);
               end loop;
               Free_Str_Chunk (P.String_Pool (C));
            end if;
         end loop;
         Free_Str_Table (P.String_Pool);
      end if;
      if P.Large_Buffers /= null then
         for I in P.Large_Buffers'Range loop
            Lang.VM.Text.Release (P.Large_Buffers (I).Data);
         end loop;
         Free_Large_Table (P.Large_Buffers);
      end if;
      if P.Object_Pool /= null then
         for C in P.Object_Pool'Range loop
            if P.Object_Pool (C) /= null then
               for I in 1 .. Obj_Chunk_Size loop
                  Lang.VM.Text.Release (P.Object_Pool (C) (I).Type_Name);
                  if P.Object_Pool (C) (I).Fields /= null then
                     Free_Values (P.Object_Pool (C) (I).Fields);
                  end if;
               end loop;
               Free_Obj_Chunk (P.Object_Pool (C));
            end if;
         end loop;
         Free_Obj_Table (P.Object_Pool);
      end if;
      if P.VTable_Pool /= null then
         for C in P.VTable_Pool'Range loop
            if P.VTable_Pool (C) /= null then
               for I in 1 .. VT_Chunk_Size loop
                  Free_Natural_Array (P.VTable_Pool (C) (I).Methods);
               end loop;
               Free_VT_Chunk (P.VTable_Pool (C));
            end if;
         end loop;
         Free_VT_Table (P.VTable_Pool);
      end if;
      if P.Box_Pool /= null then
         for C in P.Box_Pool'Range loop
            if P.Box_Pool (C) /= null then
               Free_Box_Chunk (P.Box_Pool (C));
            end if;
         end loop;
         Free_Box_Table (P.Box_Pool);
      end if;
      if P.Str_Free /= null then
         Free_Index (P.Str_Free);
      end if;
      if P.Obj_Free /= null then
         Free_Index (P.Obj_Free);
      end if;
      if P.VT_Free /= null then
         Free_Index (P.VT_Free);
      end if;
      if P.Box_Free /= null then
         Free_Index (P.Box_Free);
      end if;
      if P.Frames /= null then
         Free_Frames (P.Frames);
      end if;
      if P.Stack /= null then
         Free_Values (P.Stack);
      end if;
      if P.Mail /= null then
         Free_Mail (P.Mail);
      end if;
      Free_Process (Victim);
   end Destroy_Heap;
