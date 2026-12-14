separate (Lang.VM.Machine)
function Jit_Object_Step (M : in out Machine; P : Process_Access; Idx : Natural) return Boolean is
   Fr   : constant Frame := P.Frames (P.Depth);
   Ins  : VC.Code_Instr renames M.Prog.Funcs (Fr.Func).Code.all (Idx + 1);
   Base : constant Natural := Fr.Base;
begin
   case Ins.Op is
      when Op_Const_Str =>
         declare
            Slot : constant Natural := Alloc_Str (M, P);
         begin
            Lang.VM.Text.Assign (Str_At (P, Slot).Chars, To_String (M.Prog.Strings (Ins.Str)));
            Str_At (P, Slot).Pinned := True;
            Promote_To_Large (P, Slot);
            P.Stack (Base + Ins.Dest) := Str_Ptr (Slot);
         end;

      when Op_New =>
         declare
            Slot : constant Natural := Alloc_Obj (M, P);
            N    : constant Natural := Ins.Args_Count;
            F    : constant Value_Array_Access := new Value_Array (1 .. N);
         begin
            for I in 1 .. N loop
               F (I) := P.Stack (Base + M.Prog.Args (Ins.Args_First + I - 1));
            end loop;
            Obj_At (P, Slot).Fields := F;
            Obj_At (P, Slot).Count := N;
            Obj_At (P, Slot).Drop := M.Prog.Drops (Ins.Str);
            Lang.VM.Text.Assign (Obj_At (P, Slot).Type_Name, To_String (M.Prog.Strings (Ins.Str)));
            P.Stack (Base + Ins.Dest) := Obj_Ptr (Slot);
         end;

      when Op_FieldGet =>
         declare
            O : constant Natural := Obj_Slot (P, P.Stack (Base + Ins.Src1));
         begin
            if O > 0 and then Ins.Field_Index < Obj_At (P, O).Count then
               P.Stack (Base + Ins.Dest) := Obj_At (P, O).Fields (Ins.Field_Index + 1);
            end if;
         end;

      when Op_FieldSet =>
         declare
            O : constant Natural := Obj_Slot (P, P.Stack (Base + Ins.Src1));
         begin
            if O > 0 and then Ins.Field_Index < Obj_At (P, O).Count then
               Obj_At (P, O).Fields (Ins.Field_Index + 1) := P.Stack (Base + Ins.Src2);
               Note_Field_Store (P, O, P.Stack (Base + Ins.Src2));
            end if;
         end;

      when Op_RefNew =>
         declare
            Slot : constant Natural := Alloc_Obj (M, P);
            F    : constant Value_Array_Access := new Value_Array (1 .. 1);
         begin
            if Ins.Has_Src1 then
               F (1) := P.Stack (Base + Ins.Src1);
            else
               F (1) := Zero;
            end if;
            Obj_At (P, Slot).Fields := F;
            Obj_At (P, Slot).Count := 1;
            P.Stack (Base + Ins.Dest) := Obj_Ptr (Slot);
         end;

      when Op_RefGet =>
         declare
            O : constant Natural := Obj_Slot (P, P.Stack (Base + Ins.Src1));
         begin
            if O > 0 and then Obj_At (P, O).Count >= 1 then
               P.Stack (Base + Ins.Dest) := Obj_At (P, O).Fields (1);
            end if;
         end;

      when Op_RefSet =>
         declare
            O : constant Natural := Obj_Slot (P, P.Stack (Base + Ins.Src1));
         begin
            if O > 0 and then Obj_At (P, O).Count >= 1 then
               Obj_At (P, O).Fields (1) := P.Stack (Base + Ins.Src2);
               Note_Field_Store (P, O, P.Stack (Base + Ins.Src2));
            end if;
         end;

      when Op_DynNew =>
         declare
            Slot : constant Natural := Alloc_Obj (M, P);
            F    : constant Value_Array_Access := new Value_Array (1 .. 2);
         begin
            F (1) := P.Stack (Base + Ins.Src1);
            F (2) := P.Stack (Base + Ins.Src2);
            Obj_At (P, Slot).Fields := F;
            Obj_At (P, Slot).Count := 2;
            P.Stack (Base + Ins.Dest) := Obj_Ptr (Slot);
         end;

      when Op_VTableNew =>
         declare
            Slot    : constant Natural := Alloc_VT (M, P);
            Methods : constant VC.Natural_Array_Access :=
              new VC.Natural_Array (1 .. Ins.Args_Count);
         begin
            for I in 1 .. Ins.Args_Count loop
               Methods (I) := M.Prog.Args (Ins.Args_First + I - 1);
            end loop;
            VT_At (P, Slot).Methods := Methods;
            P.Stack (Base + Ins.Dest) := Make_Small_Int (Integer_64 (Slot));
         end;

      when Op_Drop =>
         declare
            O0     : constant Natural := Obj_Slot (P, P.Stack (Base + Ins.Src1));
            O      : Natural := O0;
            DropFn : Natural := 0;
         begin
            if O0 > 0 and then Obj_At (P, O0).Count = 2
              and then Is_Small_Int (Obj_At (P, O0).Fields (2))
            then
               declare
                  VIdx : constant Natural := Natural (Unbox_Small_Int (Obj_At (P, O0).Fields (2)));
                  Data : constant TW := Obj_At (P, O0).Fields (1);
               begin
                  if VIdx >= 1 and then VIdx <= P.VT_Cap and then VT_At (P, VIdx).In_Use then
                     O := Obj_Slot (P, Data);
                  end if;
               end;
            end if;
            if O > 0 then
               DropFn := Obj_At (P, O).Drop;
               if DropFn = 0 then
                  declare
                     TypeName : constant String := Lang.VM.Text.Value (Obj_At (P, O).Type_Name);
                     Cand1    : constant String := TypeName & ".drop";
                  begin
                     if M.Func_Names.Contains (Cand1) then
                        DropFn := M.Func_Names.Element (Cand1);
                     elsif M.Func_Names.Contains ("drop") then
                        DropFn := M.Func_Names.Element ("drop");
                     end if;
                  end;
               end if;
            end if;
            return DropFn not in 1 .. M.Prog.Funcs.all'Length;
         end;

      when Op_Self =>
         P.Stack (Base + Ins.Dest) := Make_Pid (Unsigned_64 (P.Id));

      when Op_Spawn =>
         declare
            NewPid : Natural;
         begin
            Create_Process (M, Ins.Callee, NewPid);
            P.Stack (Base + Ins.Dest) := Make_Pid (Unsigned_64 (NewPid));
         end;

      when Op_Send =>
         if Send_Message (M, P, Natural (Unbox_Pid (P.Stack (Base + Ins.Src1))),
                          P.Stack (Base + Ins.Src2))
         then
            null;
         end if;

      when others =>
         return False;
   end case;
   return True;
exception
   when others =>
      return False;
end Jit_Object_Step;
