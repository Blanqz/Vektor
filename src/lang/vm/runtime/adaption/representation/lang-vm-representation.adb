with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Logical_Identity;

package body Lang.VM.Representation is

   use Lang.VM.Logical_Identity;
   use Interfaces;

   function Register_Layout (Kind : Layout_Kind; Version : Natural := 0;
                             Record_Size : Natural := 0; Field_Count : Natural := 0;
                             Pinned : Boolean := False) return Natural is
      Id : Natural;
   begin
      if Layout_Top >= Layouts'Length then
         return 0;
      end if;
      Id := Next_Layout_Id;
      Next_Layout_Id := Next_Layout_Id + 1;
      Layout_Top := Layout_Top + 1;
      Layouts (Layout_Top) := (Id => Id, Kind => Kind, Version => Version,
                                        Record_Size => Record_Size,
                                        Field_Count => Field_Count,
                                        Field_Offsets => 0,
                                        Element_Size => 0,
                                        Block_Size => 0,
                                        Hot_Field_Count => 0,
                                        Pinned => Pinned,
                                        Movable => not Pinned,
                                        Active => True,
                                        Epoch => 0);
      return Id;
   end Register_Layout;

   function Layout_Of (Id : Natural; Found : out Boolean) return Layout_Descriptor is
      Empty : constant Layout_Descriptor := (others => <>);
   begin
      Found := False;
      for I in 1 .. Layout_Top loop
         if Layouts (I).Active and then Layouts (I).Id = Id then
            Found := True;
            return Layouts (I);
         end if;
      end loop;
      return Empty;
   end Layout_Of;

   function Begin_Epoch (Layout_Id : Natural) return Natural is
   begin
      Next_Epoch := Next_Epoch + 1;
      return Next_Epoch;
   end Begin_Epoch;

   procedure End_Epoch (Layout_Id : Natural; Epoch : Natural;
                        New_Descriptor : Layout_Descriptor) is
   begin
      for I in 1 .. Layout_Top loop
         if Layouts (I).Active and then Layouts (I).Id = Layout_Id then
            Layouts (I) := New_Descriptor;
            Layouts (I).Epoch := Epoch;
            exit;
         end if;
      end loop;
   end End_Epoch;

   function Check_Compatibility (Source_Layout : Natural; Target_Layout : Natural;
                                 Object_Slot : Natural := 0;
                                 P : Process_Access := null)
                                 return Compatibility_Result is
      Result : Compatibility_Result := (Compatible => True, Reason_Code => 0,
        Reason => "layout conversion is legal",
        Requires_Pin => False, Requires_Handle => False,
        Max_Pause_Ns => 1000000);
      Src_Desc : Layout_Descriptor;
      Tgt_Desc : Layout_Descriptor;
      Found_S, Found_T : Boolean;
   begin
      Src_Desc := Layout_Of (Source_Layout, Found_S);
      Tgt_Desc := Layout_Of (Target_Layout, Found_T);

      if not Found_S then
         Result.Compatible := False;
         Result.Reason_Code := 1;
         Result.Reason := "source layout not found";
         return Result;
      end if;
      if not Found_T then
         Result.Compatible := False;
         Result.Reason_Code := 2;
         Result.Reason := "target layout not found";
         return Result;
      end if;

      if Src_Desc.Kind = LK_Generic then
         Result.Compatible := True;
         Result.Reason := "generic source has no address constraints";
         return Result;
      end if;

      if Tgt_Desc.Kind = LK_Generic then
         Result.Compatible := True;
         Result.Reason := "generic target accepts any source";
         return Result;
      end if;

      if Src_Desc.Pinned then
         Result.Compatible := False;
         Result.Reason_Code := 3;
         Result.Reason := "source layout is pinned; conversion blocked";
         Result.Requires_Pin := True;
         return Result;
      end if;

      if Object_Slot > 0 and then P /= null then
         null; 
      end if;

       if Src_Desc.Kind = LK_AoS and then Tgt_Desc.Kind = LK_SoA then
         Result.Compatible := True;
         Result.Reason := "AoS/SoA conversion legal with identity guard";
         Result.Max_Pause_Ns := 50000000;
       elsif Src_Desc.Kind = LK_SoA and then Tgt_Desc.Kind = LK_AoS then
         Result.Compatible := True;
         Result.Reason := "SoA/AoS conversion legal with identity guard";
         Result.Max_Pause_Ns := 50000000;
       end if;

      if Tgt_Desc.Kind = LK_Hot_Cold then
         Result.Requires_Handle := True;
         Result.Reason := "hot/cold split requires handle indirection";
      end if;

      return Result;
   end Check_Compatibility;

   function Preferred_Reference_Form (Layout_Id : Natural; Slot : Natural := 0;
                                      P : Process_Access := null)
                                      return Reference_Form is
      Desc : Layout_Descriptor;
      Found : Boolean;
   begin
      Desc := Layout_Of (Layout_Id, Found);
      if not Found then
         return RF_Managed_Direct;
      end if;

      if Desc.Pinned then
         return RF_Pinned_Ref;
      end if;

      if Desc.Kind = LK_Compressed or Desc.Kind = LK_SoA then
         return RF_Stable_Handle;
      end if;

      return RF_Managed_Direct;
   end Preferred_Reference_Form;

   procedure Note_Layout_Change (P : Process_Access; Slot : Natural;
                                 Old_Layout : Natural; New_Layout : Natural;
                                 Epoch : Natural) is
   begin
      if Slot >= 1 and then Slot <= P.Obj_Cap then
         if Obj_At (P, Slot).In_Use then
            Obj_At (P, Slot).Layout_Id := New_Layout;
            Obj_At (P, Slot).Epoch := Epoch;
         end if;
      end if;
      if Slot >= 1 and then Slot <= P.Str_Cap then
         if Str_At (P, Slot).In_Use then
            Str_At (P, Slot).Layout_Id := New_Layout;
            Str_At (P, Slot).Epoch := Epoch;
         end if;
      end if;
      if Slot >= 1 and then Slot <= P.Box_Cap then
         if Box_At (P, Slot).In_Use then
            Box_At (P, Slot).Layout_Id := New_Layout;
            Box_At (P, Slot).Epoch := Epoch;
         end if;
      end if;
   end Note_Layout_Change;

   function Layout_Id_Of (P : Process_Access; Slot : Natural) return Natural is
   begin
      if Slot >= 1 and then Slot <= P.Obj_Cap then
         if Obj_At (P, Slot).In_Use then
            return Obj_At (P, Slot).Layout_Id;
         end if;
      end if;
      if Slot >= 1 and then Slot <= P.Str_Cap then
         if Str_At (P, Slot).In_Use then
            return Str_At (P, Slot).Layout_Id;
         end if;
      end if;
      if Slot >= 1 and then Slot <= P.Box_Cap then
         if Box_At (P, Slot).In_Use then
            return Box_At (P, Slot).Layout_Id;
         end if;
      end if;
      return 0;
   end Layout_Id_Of;

   function Epoch_Of (P : Process_Access; Slot : Natural) return Natural is
   begin
      if Slot >= 1 and then Slot <= P.Obj_Cap then
         if Obj_At (P, Slot).In_Use then
            return Obj_At (P, Slot).Epoch;
         end if;
      end if;
      if Slot >= 1 and then Slot <= P.Str_Cap then
         if Str_At (P, Slot).In_Use then
            return Str_At (P, Slot).Epoch;
         end if;
      end if;
      if Slot >= 1 and then Slot <= P.Box_Cap then
         if Box_At (P, Slot).In_Use then
            return Box_At (P, Slot).Epoch;
         end if;
      end if;
      return 0;
   end Epoch_Of;

   function Verify_Epochs (P : Process_Access) return Boolean is
   begin
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then
            if Obj_At (P, I).Layout_Id /= 0 and then Obj_At (P, I).Epoch = 0 then
               return False;
            end if;
         end if;
      end loop;
      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use then
            if Str_At (P, I).Layout_Id /= 0 and then Str_At (P, I).Epoch = 0 then
               return False;
            end if;
         end if;
      end loop;
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use then
            if Box_At (P, I).Layout_Id /= 0 and then Box_At (P, I).Epoch = 0 then
               return False;
            end if;
         end if;
      end loop;
      return True;
   end Verify_Epochs;

   function Report return String is
   begin
      return "representation: layouts=" & Natural'Image (Layout_Top);
   end Report;

   function Layout_Count return Natural is
   begin
      return Layout_Top;
   end Layout_Count;

end Lang.VM.Representation;
