with Lang.VM.Machine; use Lang.VM.Machine;
with Interfaces; use Interfaces;

package body Lang.VM.Logical_Identity is

   Lid_Cap   : constant := 65536;
   Lid_Store : Logical_Table (1 .. Lid_Cap) := (others => <>);
   Lid_Top   : Natural := 0;

   function Null_Ref return Object_Ref is
   begin
      return (Logical => Null_Logical_Id, Gen => Null_Generation);
   end Null_Ref;

   function Is_Null (R : Object_Ref) return Boolean is
   begin
      return R.Logical = Null_Logical_Id;
   end Is_Null;

   function Assign_Logical_Id (P : Process_Access; Slot : Natural) return Logical_Id is
      Lid : Logical_Id;
   begin
      Lid := Logical_Id (Next_Lid);
      Next_Lid := Next_Lid + 1;
      if Lid = Null_Logical_Id then
         Lid := 1;
         Next_Lid := 2;
      end if;
      if Lid_Top >= Lid_Cap then
         Lid_Top := 0;
      end if;
      Lid_Top := Lid_Top + 1;
      Lid_Store (Lid_Top) := (Lid => Lid, Gen => 1, Slot => Slot, In_Use => True);
      return Lid;
   end Assign_Logical_Id;

   function Logical_Id_Of (P : Process_Access; Slot : Natural) return Logical_Id is
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use and then Lid_Store (I).Slot = Slot then
            return Lid_Store (I).Lid;
         end if;
      end loop;
      return Null_Logical_Id;
   end Logical_Id_Of;

   function Slot_Of_Logical_Id (P : Process_Access; Lid : Logical_Id) return Natural is
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use and then Lid_Store (I).Lid = Lid then
            return Lid_Store (I).Slot;
         end if;
      end loop;
      return 0;
   end Slot_Of_Logical_Id;

   function Is_Valid (P : Process_Access; Lid : Logical_Id; Gen : Generation) return Boolean is
   begin
      if Lid = Null_Logical_Id then
         return False;
      end if;
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use and then Lid_Store (I).Lid = Lid then
            return Lid_Store (I).Gen = Gen;
         end if;
      end loop;
      return False;
   end Is_Valid;

   function Same_Identity (A, B : Object_Ref) return Boolean is
   begin
      return A.Logical = B.Logical;
   end Same_Identity;

   function Hash (R : Object_Ref) return Interfaces.Unsigned_64 is
   begin
      return Interfaces.Unsigned_64 (R.Logical);
   end Hash;

   procedure Retire_Logical_Id (P : Process_Access; Slot : Natural) is
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use and then Lid_Store (I).Slot = Slot then
            Lid_Store (I).In_Use := False;
            exit;
         end if;
      end loop;
   end Retire_Logical_Id;

   procedure Bump_Generation (P : Process_Access; Slot : Natural) is
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use and then Lid_Store (I).Slot = Slot then
            Lid_Store (I).Gen := Lid_Store (I).Gen + 1;
            exit;
         end if;
      end loop;
   end Bump_Generation;

   function Generation_Of (P : Process_Access; Slot : Natural) return Generation is
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use and then Lid_Store (I).Slot = Slot then
            return Lid_Store (I).Gen;
         end if;
      end loop;
      return Null_Generation;
   end Generation_Of;

   function Live_Count (P : Process_Access) return Natural is
      C : Natural := 0;
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use then
            C := C + 1;
         end if;
      end loop;
      return C;
   end Live_Count;

   procedure Snapshot (P : Process_Access; S : out Identity_Snapshot) is
   begin
      S.Count := Lid_Top;
      for I in 1 .. Lid_Top loop
         S.Lids (I) := Lid_Store (I);
      end loop;
   end Snapshot;

   procedure Free_Snapshot (S : in out Identity_Snapshot) is
   begin
      null;
   end Free_Snapshot;

   function Verify (P : Process_Access) return Boolean is
   begin
      for I in 1 .. Lid_Top loop
         if Lid_Store (I).In_Use then
            for J in I + 1 .. Lid_Top loop
               if Lid_Store (J).In_Use and then Lid_Store (J).Lid = Lid_Store (I).Lid then
                  return False;
               end if;
            end loop;
         end if;
      end loop;
      return True;
   end Verify;

   function Report (P : Process_Access) return String is
   begin
      return "identity: live=" & Natural'Image (Live_Count (P))
        & " next_lid=" & Logical_Id'Image (Next_Lid);
   end Report;

end Lang.VM.Logical_Identity;
