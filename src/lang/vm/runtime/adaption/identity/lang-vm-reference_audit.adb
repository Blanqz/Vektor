with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Logical_Identity; use Lang.VM.Logical_Identity;
with Lang.VM.Observation;

package body Lang.VM.Reference_Audit is

   use Interfaces;

   procedure Record_Boundary (Kind : Boundary_Kind; Slot : Natural;
                              Lid : Logical_Id := Null_Logical_Id;
                              Gen : Generation := Null_Generation;
                              Worker : Positive := 1) is
   begin
      if Audit_Top >= Max_Audit_Entries then
         for I in 1 .. Max_Audit_Entries - 1 loop
            Audit_Store (I) := Audit_Store (I + 1);
         end loop;
         Audit_Top := Max_Audit_Entries - 1;
      end if;
      Audit_Top := Audit_Top + 1;
      Audit_Store (Audit_Top) := (Kind => Kind, Slot => Slot,
         Logical_Id => Lid, Generation => Gen,
         Ts_Ns => 0, Worker => Worker);
   end Record_Boundary;

   function Audit_Heap (P : Process_Access) return Boolean is
   begin
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then
            if Obj_At (P, I).Logical_Id = 0 then
               return False;
            end if;
            if not Is_Valid (P, Logical_Id (Obj_At (P, I).Logical_Id),
                             Generation (Obj_At (P, I).Gen)) then
               return False;
            end if;
         end if;
      end loop;
      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use then
            if Str_At (P, I).Logical_Id = 0 then
               return False;
            end if;
            if not Is_Valid (P, Logical_Id (Str_At (P, I).Logical_Id),
                             Generation (Str_At (P, I).Gen)) then
               return False;
            end if;
         end if;
      end loop;
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use then
            if Box_At (P, I).Logical_Id = 0 then
               return False;
            end if;
            if not Is_Valid (P, Logical_Id (Box_At (P, I).Logical_Id),
                             Generation (Box_At (P, I).Gen)) then
               return False;
            end if;
         end if;
      end loop;
      return True;
   end Audit_Heap;

   function Audit_Count return Natural is
   begin
      return Audit_Top;
   end Audit_Count;

   function Report return String is
   begin
      return "reference_audit: entries=" & Natural'Image (Audit_Top);
   end Report;

end Lang.VM.Reference_Audit;