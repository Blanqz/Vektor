separate (Lang.VM.Machine)
   procedure Note_Field_Store (P : Process_Access; O : Natural; W : TW) is
   begin
      if not (Is_Heap_Pointer (W) or else Is_Box (W)) then
         return;
      end if;
      declare
         E : constant access Obj_Entry := Obj_At (P, O);
      begin
         if not E.Remembered then
            E.Remembered := True;
            if P.Remembered_List = null then
               P.Remembered_List := new Index_Array (1 .. 64);
            elsif P.Remembered_N = P.Remembered_List'Last then
               declare
                  Bigger : constant Index_Array_Access := new Index_Array (1 .. 2 * P.Remembered_List'Last);
               begin
                  Bigger (1 .. P.Remembered_N) := P.Remembered_List (1 .. P.Remembered_N);
                  Free_Index (P.Remembered_List);
                  P.Remembered_List := Bigger;
               end;
            end if;
            P.Remembered_N := P.Remembered_N + 1;
            P.Remembered_List (P.Remembered_N) := O;
         end if;
      end;
   end Note_Field_Store;
