separate (Lang.VM.Allocator)
   procedure Compact_Heap (M : in out Lang.VM.Machine.Machine; P : Process_Access) is
      Obj_Map : Index_Array_Access := new Index_Array'(1 .. P.Obj_Cap => 0);
      Obj_New_Top : Natural := 0;

      function Any_Move return Boolean is
      begin
         for I in 1 .. P.Obj_Cap loop
            if Obj_At (P, I).In_Use and then Obj_Map (I) /= I then
               return True;
            end if;
         end loop;
         return False;
      end Any_Move;

      function Update_Ref (W : TW) return TW is
         S : Natural;
      begin
         if Is_Heap_Pointer (W) then
            S := Obj_Slot (P, W);
            if S > 0 and then Obj_Map (S) > 0 and then Obj_Map (S) /= S then
               return Obj_Ptr (Obj_Map (S));
            end if;
         end if;
         return W;
      end Update_Ref;
   begin
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then
            if Obj_At (P, I).Pinned then
               Obj_Map (I) := I;
            else
               Obj_New_Top := Obj_New_Top + 1;
               Obj_Map (I) := Obj_New_Top;
            end if;
         else
            Obj_Map (I) := 0;
         end if;
      end loop;

      if not Any_Move then
         Free_Index (Obj_Map);
         return;
      end if;

      for F in 1 .. P.Depth loop
         for I in 0 .. P.Frames (F).Reg_Count - 1 loop
            P.Stack (P.Frames (F).Base + I) := Update_Ref (P.Stack (P.Frames (F).Base + I));
         end loop;
      end loop;
      P.Result := Update_Ref (P.Result);
      if P.Handle_Table /= null then
         for H in 1 .. P.Handle_Top loop
            if P.Handle_Table (H).In_Use then
               P.Handle_Table (H).Target := Update_Ref (P.Handle_Table (H).Target);
            end if;
         end loop;
      end if;
      if P.Mail /= null then
         for I in 0 .. P.Mail_Count - 1 loop
            declare
               Idx : constant Natural := (P.Mail_Head + I) mod P.Mail.all'Length + 1;
            begin
               P.Mail (Idx).Root := Update_Ref (P.Mail (Idx).Root);
            end;
         end loop;
      end if;

      for O in 1 .. P.Obj_Cap loop
         if Obj_At (P, O).In_Use and then Obj_At (P, O).Fields /= null then
            for I in 1 .. Obj_At (P, O).Count loop
               Obj_At (P, O).Fields (I) := Update_Ref (Obj_At (P, O).Fields (I));
            end loop;
         end if;
      end loop;

      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use and then Obj_Map (I) /= I then
            declare
               Target : constant Natural := Obj_Map (I);
            begin
               Obj_At (P, Target).Type_Name := Obj_At (P, I).Type_Name;
               Obj_At (P, Target).Drop := Obj_At (P, I).Drop;
               Obj_At (P, Target).Count := Obj_At (P, I).Count;
               Obj_At (P, Target).In_Use := True;
               Obj_At (P, Target).Pinned := Obj_At (P, I).Pinned;
               Obj_At (P, Target).Gen := Obj_At (P, I).Gen;
               Obj_At (P, Target).Remembered := Obj_At (P, I).Remembered;
               Obj_At (P, Target).Fwd := 0;
               if Obj_At (P, I).Fields /= null then
                  Obj_At (P, Target).Fields := new Value_Array (1 .. Obj_At (P, I).Count);
                  Obj_At (P, Target).Fields (1 .. Obj_At (P, I).Count) :=
                     Obj_At (P, I).Fields (1 .. Obj_At (P, I).Count);
               end if;

               Obj_At (P, I).In_Use := False;
               Obj_At (P, I).Count := 0;
               Lang.VM.Text.Release (Obj_At (P, I).Type_Name);
               Obj_At (P, I).Type_Name := Lang.VM.Text.Empty;
               Obj_At (P, I).Fields := null;
               Obj_At (P, I).Fwd := 0;
            end;
         end if;
      end loop;

      declare
         Keep : Natural := 0;
         New_List : Index_Array_Access;
      begin
         if P.Remembered_List /= null then
            New_List := new Index_Array (1 .. P.Remembered_List'Last);
            for K in 1 .. P.Remembered_N loop
               declare
                  O : constant Natural := P.Remembered_List (K);
                  NO : Natural := 0;
               begin
                  if O >= 1 and then O <= P.Obj_Cap then
                     NO := Obj_Map (O);
                  end if;
                  if NO > 0 then
                     Keep := Keep + 1;
                     New_List (Keep) := NO;
                  end if;
               end;
            end loop;
            Free_Index (P.Remembered_List);
            P.Remembered_List := New_List;
            P.Remembered_N := Keep;
         end if;
      end;

      P.Str_Free_Top := 0;
      for I in reverse 1 .. P.Str_Cap loop
         if not Str_At (P, I).In_Use then
            P.Str_Free_Top := P.Str_Free_Top + 1;
            P.Str_Free (P.Str_Free_Top) := I;
         end if;
      end loop;
      P.Obj_Free_Top := 0;
      for I in reverse 1 .. P.Obj_Cap loop
         if not Obj_At (P, I).In_Use then
            P.Obj_Free_Top := P.Obj_Free_Top + 1;
            P.Obj_Free (P.Obj_Free_Top) := I;
         end if;
      end loop;
      P.Box_Free_Top := 0;
      for I in reverse 1 .. P.Box_Cap loop
         if not Box_At (P, I).In_Use then
            P.Box_Free_Top := P.Box_Free_Top + 1;
            P.Box_Free (P.Box_Free_Top) := I;
         end if;
      end loop;

      Free_Index (Obj_Map);
   end Compact_Heap;
