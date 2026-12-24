separate (Lang.VM.Machine)
   procedure Run_Builtin_Text (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is
      function Arg (I : Positive) return TW is
      begin
         return P.Stack (Base + M.Prog.Args (Ins.Args_First + I - 1));
      end Arg;

      procedure Set_Dest (W : TW) is
      begin
         P.Stack (Base + Ins.Dest) := W;
      end Set_Dest;
begin
      case Ins.Builtin is
         when VC.Bi_Puts =>
            if Ins.Args_Count >= 1 then
               declare
                  V : constant TW := Arg (1);
               begin
                  if Is_Heap_Pointer (V) then
                     M.Shared.Console.Put_Line (To_String (Chars_Of (P, V)));
                  elsif V = Make_None then
                     M.Shared.Console.Put_Line ("none");
                  elsif V = Make_None then
                     M.Shared.Console.Put_Line ("none");
                  else
                     M.Shared.Console.Put_Line (Integer_64'Image (Unbox_Int (P, V)));
                  end if;
               end;
            end if;
            if Ins.Has_Dest then
               Set_Dest (Zero);
            end if;

         when VC.Bi_Concat =>
            if Ins.Args_Count >= 2 then
               declare
                  A    : constant Unbounded_String := Chars_Of (P, Arg (1));
                  B    : constant Unbounded_String := Chars_Of (P, Arg (2));
                  Slot : constant Natural := Allocator.Alloc_Str (M, P);
               begin
                  Lang.VM.Text.Assign (Str_At (P, Slot).Chars, To_String (A & B));
                  Allocator.Promote_To_Large (P, Slot);
                  if Ins.Has_Dest then
                     Set_Dest (Str_Ptr (Slot));
                  end if;
               end;
            end if;

         when VC.Bi_Len =>
            if Ins.Args_Count >= 1 then
               declare
                  S : constant Natural := Str_Slot (P, Arg (1));
                  L : constant Natural := (if S > 0 then Lang.VM.Text.Length (Allocator.Text_Of (P, S)) else 0);
               begin
                  if Ins.Has_Dest then
                     Set_Dest (Make_Small_Int (Integer_64 (L)));
                  end if;
               end;
            end if;

         when VC.Bi_Int_To_String =>
            if Ins.Args_Count >= 1 then
               declare
                  Img  : constant String :=
                    (if Arg (1) = Make_None then "none"
                     else Ada.Strings.Fixed.Trim (Integer_64'Image (Unbox_Int (P, Arg (1))),
                                                  Ada.Strings.Left));
                  Slot : constant Natural := Allocator.Alloc_Str (M, P);
               begin
                  Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                  Allocator.Promote_To_Large (P, Slot);
                  if Ins.Has_Dest then
                     Set_Dest (Str_Ptr (Slot));
                  end if;
               end;
            end if;

         when VC.Bi_String_Get =>
            if Ins.Args_Count >= 2 then
               declare
                  S : constant Natural := Str_Slot (P, Arg (1));
                  I : constant Integer_64 := Unbox_Int (P, Arg (2));
                  L : constant Natural := (if S > 0 then Lang.VM.Text.Length (Allocator.Text_Of (P, S)) else 0);
               begin
                  if S > 0 and then I >= 0 and then I < Integer_64 (L) then
                     if Ins.Has_Dest then
                        Set_Dest (Make_Small_Int (Integer_64 (Character'Pos (Lang.VM.Text.Element (Allocator.Text_Of (P, S), Natural (I) + 1)))));
                     end if;
                  else
                     raise Constraint_Error with "text index " & Index_Text (I) & " out of range";
                  end if;
               end;
            end if;

         when VC.Bi_String_Slice =>
            if Ins.Args_Count >= 3 then
               declare
                  S : constant Natural := Str_Slot (P, Arg (1));
                  Start : constant Integer_64 := Unbox_Int (P, Arg (2));
                  Len   : constant Integer_64 := Unbox_Int (P, Arg (3));
                  Src : constant Unbounded_String := (if S > 0 then Chars_Of (P, Arg (1)) else To_Unbounded_String (""));
                  L : constant Natural := Length (Src);
                  Lo : constant Natural := Natural'Min (L, Natural'Max (0, Integer (Start)));
                  Hi : constant Natural := Natural'Min (L, Lo + Natural (Len));
                  Slot : constant Natural := Allocator.Alloc_Str (M, P);
               begin
                  Lang.VM.Text.Assign (Str_At (P, Slot).Chars, To_String (Unbounded_Slice (Src, Lo + 1, Hi)));
                  Allocator.Promote_To_Large (P, Slot);
                  if Ins.Has_Dest then
                     Set_Dest (Str_Ptr (Slot));
                  end if;
               end;
            end if;

         when VC.Bi_Float_To_String =>
            if Ins.Args_Count >= 1 then
               declare
                  Img  : constant String :=
                    (if Arg (1) = Make_None then "none"
                     else Format_Decimal (Unbox_Float (P, Arg (1))));
                  Slot : constant Natural := Allocator.Alloc_Str (M, P);
               begin
                  Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                  Allocator.Promote_To_Large (P, Slot);
                  if Ins.Has_Dest then
                     Set_Dest (Str_Ptr (Slot));
                  end if;
               end;
            end if;

         when VC.Bi_Text_Hash =>
            if Ins.Args_Count >= 1 then
               declare
                  S : constant Natural := Str_Slot (P, Arg (1));
                  H : Integer_64 := 7;
               begin
                  if S > 0 then
                     for I in 1 .. Lang.VM.Text.Length (Allocator.Text_Of (P, S)) loop
                        H := (H * 31 + Integer_64 (Character'Pos (Lang.VM.Text.Element (Allocator.Text_Of (P, S), I))))
                             mod 1_000_000_007;
                     end loop;
                  end if;
                  if Ins.Has_Dest then
                     Set_Dest (Make_Small_Int (H));
                  end if;
               end;
            end if;

         when VC.Bi_String_Compare =>
            if Ins.Args_Count >= 2 then
               declare
                  A : constant String := To_String (Chars_Of (P, Arg (1)));
                  B : constant String := To_String (Chars_Of (P, Arg (2)));
                  R : Integer_64 := 0;
               begin
                  if A < B then
                     R := -1;
                  elsif A > B then
                     R := 1;
                  end if;
                  if Ins.Has_Dest then
                     Set_Dest (Make_Small_Int (R));
                  end if;
               end;
            end if;

         when VC.Bi_String_From_Code =>
            if Ins.Args_Count >= 1 then
               declare
                  N    : constant Integer_64 := Unbox_Int (P, Arg (1));
                  Img  : constant String :=
                    (if N >= 0 and then N <= 255 then (1 => Character'Val (Integer (N))) else "");
                  Slot : constant Natural := Allocator.Alloc_Str (M, P);
               begin
                  Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                  Allocator.Promote_To_Large (P, Slot);
                  if Ins.Has_Dest then
                     Set_Dest (Str_Ptr (Slot));
                  end if;
               end;
            end if;

          when VC.Bi_String_Upper | VC.Bi_String_Lower =>
             if Ins.Args_Count >= 1 then
                declare
                   Src  : constant String := To_String (Chars_Of (P, Arg (1)));
                   Img  : String := Src;
                   Slot : constant Natural := Allocator.Alloc_Str (M, P);
                begin
                   for I in Img'Range loop
                      if Ins.Builtin = VC.Bi_String_Upper then
                         Img (I) := Ada.Characters.Handling.To_Upper (Img (I));
                      else
                         Img (I) := Ada.Characters.Handling.To_Lower (Img (I));
                      end if;
                   end loop;
                   Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                   Allocator.Promote_To_Large (P, Slot);
                   if Ins.Has_Dest then
                      Set_Dest (Str_Ptr (Slot));
                   end if;
                end;
             end if;

          when VC.Bi_String_Len =>
             if Ins.Args_Count >= 1 then
                declare
                   S : constant Natural := Str_Slot (P, Arg (1));
                   L : constant Natural := (if S > 0 then Lang.VM.Text.Length (Allocator.Text_Of (P, S)) else 0);
                begin
                   if Ins.Has_Dest then
                      Set_Dest (Make_Small_Int (Integer_64 (L)));
                   end if;
                end;
             end if;

          when VC.Bi_String_Starts_With =>
             if Ins.Args_Count >= 2 then
                declare
                   S : constant String := To_String (Chars_Of (P, Arg (1)));
                   Prefix : constant String := To_String (Chars_Of (P, Arg (2)));
                   R : Boolean := False;
                begin
                   if S'Length >= Prefix'Length then
                      R := S (S'First .. S'First + Prefix'Length - 1) = Prefix;
                   end if;
                   if Ins.Has_Dest then
                      Set_Dest (Make_Bool (R));
                   end if;
                end;
             end if;

          when VC.Bi_String_Ends_With =>
             if Ins.Args_Count >= 2 then
                declare
                   S : constant String := To_String (Chars_Of (P, Arg (1)));
                   Suffix : constant String := To_String (Chars_Of (P, Arg (2)));
                   R : Boolean := False;
                begin
                   if S'Length >= Suffix'Length then
                      R := S (S'Last - Suffix'Length + 1 .. S'Last) = Suffix;
                   end if;
                   if Ins.Has_Dest then
                      Set_Dest (Make_Bool (R));
                   end if;
                end;
             end if;

          when VC.Bi_String_Contains =>
             if Ins.Args_Count >= 2 then
                declare
                   S : constant String := To_String (Chars_Of (P, Arg (1)));
                   Sub  : constant String := To_String (Chars_Of (P, Arg (2)));
                   R : Boolean := False;
                begin
                   R := (Sub'Length > 0) and then (Ada.Strings.Fixed.Index (S, Sub) > 0);
                   if Ins.Has_Dest then
                      Set_Dest (Make_Bool (R));
                   end if;
                end;
             end if;

          when VC.Bi_String_Index_Of =>
             if Ins.Args_Count >= 2 then
                declare
                   S : constant String := To_String (Chars_Of (P, Arg (1)));
                   Sub  : constant String := To_String (Chars_Of (P, Arg (2)));
                   R : Integer_64 := -1;
                begin
                   declare
                      Idx : constant Natural := Ada.Strings.Fixed.Index (S, Sub);
                   begin
                      if Idx > 0 then
                         R := Integer_64 (Idx) - 1;
                      end if;
                   end;
                   if Ins.Has_Dest then
                      Set_Dest (Make_Small_Int (R));
                   end if;
                end;
             end if;

          when VC.Bi_String_Last_Index_Of =>
             if Ins.Args_Count >= 2 then
                declare
                   S : constant String := To_String (Chars_Of (P, Arg (1)));
                   Sub  : constant String := To_String (Chars_Of (P, Arg (2)));
                   R : Integer_64 := -1;
                begin
                   declare
                      Idx : constant Natural := Ada.Strings.Fixed.Index (S, Sub, Ada.Strings.Backward);
                   begin
                      if Idx > 0 then
                         R := Integer_64 (Idx) - 1;
                      end if;
                   end;
                   if Ins.Has_Dest then
                      Set_Dest (Make_Small_Int (R));
                   end if;
                end;
             end if;

          when VC.Bi_String_Trim =>
             if Ins.Args_Count >= 1 then
                declare
                   Src  : constant String := To_String (Chars_Of (P, Arg (1)));
                   Img  : String := Ada.Strings.Fixed.Trim (Src, Ada.Strings.Both);
                   Slot : constant Natural := Allocator.Alloc_Str (M, P);
                begin
                   Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                   Allocator.Promote_To_Large (P, Slot);
                   if Ins.Has_Dest then
                      Set_Dest (Str_Ptr (Slot));
                   end if;
                end;
             end if;

          when VC.Bi_String_Trim_Start =>
             if Ins.Args_Count >= 1 then
                declare
                   Src  : constant String := To_String (Chars_Of (P, Arg (1)));
                   Img  : String := Ada.Strings.Fixed.Trim (Src, Ada.Strings.Left);
                   Slot : constant Natural := Allocator.Alloc_Str (M, P);
                begin
                   Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                   Allocator.Promote_To_Large (P, Slot);
                   if Ins.Has_Dest then
                      Set_Dest (Str_Ptr (Slot));
                   end if;
                end;
             end if;

          when VC.Bi_String_Trim_End =>
             if Ins.Args_Count >= 1 then
                declare
                   Src  : constant String := To_String (Chars_Of (P, Arg (1)));
                   Img  : String := Ada.Strings.Fixed.Trim (Src, Ada.Strings.Right);
                   Slot : constant Natural := Allocator.Alloc_Str (M, P);
                begin
                   Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
                   Allocator.Promote_To_Large (P, Slot);
                   if Ins.Has_Dest then
                      Set_Dest (Str_Ptr (Slot));
                   end if;
                end;
             end if;

          when VC.Bi_String_Split =>
             if Ins.Args_Count >= 2 then
                declare
                   Src   : constant String := To_String (Chars_Of (P, Arg (1)));
                   Sep   : constant String := To_String (Chars_Of (P, Arg (2)));
                   Obj   : constant Natural := Allocator.Alloc_Obj (M, P);
                   Start : Natural := Src'First;
                   Stop  : Natural;

                   procedure Append_Part (W : TW) is
                      Old_Count : constant Natural := Obj_At (P, Obj).Count;
                      Cap       : constant Natural :=
                        (if Obj_At (P, Obj).Fields = null then 0 else Obj_At (P, Obj).Fields.all'Length);
                   begin
                      if Old_Count >= Cap then
                         declare
                            New_Cap : constant Natural := Natural'Max (4, 2 * Old_Count);
                            F       : constant Value_Array_Access := new Value_Array (1 .. New_Cap);
                         begin
                            if Old_Count > 0 then
                               F (1 .. Old_Count) := Obj_At (P, Obj).Fields (1 .. Old_Count);
                            end if;
                            if Obj_At (P, Obj).Fields /= null then
                               Free_Values (Obj_At (P, Obj).Fields);
                            end if;
                            Obj_At (P, Obj).Fields := F;
                         end;
                      end if;
                      Obj_At (P, Obj).Fields (Old_Count + 1) := W;
                      Note_Field_Store (P, Obj, W);
                      Obj_At (P, Obj).Count := Old_Count + 1;
                   end Append_Part;
                begin
                   loop
                      if Sep'Length = 0 then
                         Stop := 0;
                      else
                         Stop := Ada.Strings.Fixed.Index (Src (Start .. Src'Last), Sep);
                      end if;

                      declare
                         Part : constant String :=
                           (if Stop = 0 then Src (Start .. Src'Last) else Src (Start .. Stop - 1));
                         Slot : constant Natural := Allocator.Alloc_Str (M, P);
                      begin
                         Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Part);
                         Append_Part (Str_Ptr (Slot));
                      end;

                      exit when Stop = 0;
                      Start := Stop + Sep'Length;
                   end loop;
                   if Ins.Has_Dest then
                      Set_Dest (Obj_Ptr (Obj));
                   end if;
                end;
             end if;

          when VC.Bi_String_Replace =>
             if Ins.Args_Count >= 3 then
                declare
                   Src  : constant String := To_String (Chars_Of (P, Arg (1)));
                   OldV : constant String := To_String (Chars_Of (P, Arg (2)));
                   NewV : constant String := To_String (Chars_Of (P, Arg (3)));
                   Acc  : Ada.Strings.Unbounded.Unbounded_String :=
                     Ada.Strings.Unbounded.Null_Unbounded_String;
                   Pos  : Natural := Src'First;
                   Hit  : Natural;
                   Slot : constant Natural := Allocator.Alloc_Str (M, P);
                begin
                   if OldV'Length > 0 then
                      loop
                         Hit := Ada.Strings.Fixed.Index (Src (Pos .. Src'Last), OldV);
                         exit when Hit = 0;
                         Ada.Strings.Unbounded.Append (Acc, Src (Pos .. Hit - 1));
                         Ada.Strings.Unbounded.Append (Acc, NewV);
                         Pos := Hit + OldV'Length;
                         exit when Standard.False;
                      end loop;
                   end if;
                   Ada.Strings.Unbounded.Append (Acc, Src (Pos .. Src'Last));
                   Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Ada.Strings.Unbounded.To_String (Acc));
                   Allocator.Promote_To_Large (P, Slot);
                   if Ins.Has_Dest then
                      Set_Dest (Str_Ptr (Slot));
                   end if;
                end;
             end if;

          when VC.Bi_String_Replace_First =>
             if Ins.Args_Count >= 3 then
                declare
                   Src  : constant String := To_String (Chars_Of (P, Arg (1)));
                   OldV : constant String := To_String (Chars_Of (P, Arg (2)));
                   NewV : constant String := To_String (Chars_Of (P, Arg (3)));
                   Acc  : Ada.Strings.Unbounded.Unbounded_String :=
                     Ada.Strings.Unbounded.Null_Unbounded_String;
                   Pos  : Natural := Src'First;
                   Hit  : Natural;
                   Slot : constant Natural := Allocator.Alloc_Str (M, P);
                begin
                   if OldV'Length > 0 then
                      loop
                         Hit := Ada.Strings.Fixed.Index (Src (Pos .. Src'Last), OldV);
                         exit when Hit = 0;
                         Ada.Strings.Unbounded.Append (Acc, Src (Pos .. Hit - 1));
                         Ada.Strings.Unbounded.Append (Acc, NewV);
                         Pos := Hit + OldV'Length;
                         exit when Standard.True;
                      end loop;
                   end if;
                   Ada.Strings.Unbounded.Append (Acc, Src (Pos .. Src'Last));
                   Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Ada.Strings.Unbounded.To_String (Acc));
                   Allocator.Promote_To_Large (P, Slot);
                   if Ins.Has_Dest then
                      Set_Dest (Str_Ptr (Slot));
                   end if;
                end;
             end if;
          when others => null;
       end case;
end Run_Builtin_Text;
