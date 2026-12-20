with Ada.Text_IO; use Ada.Text_IO;
with Lang.VM.Machine;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Interfaces; use Interfaces;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;
with Lang.VM.IR; use Lang.VM.IR;
with Lang.VM.Box_Header; use Lang.VM.Box_Header;
with Lang.VM.Vertumnus;
use type Lang.VM.Machine.Machine;
use Lang.VM.Machine;

package body Lang.VM.Allocator is

   procedure Collect (M : in out Lang.VM.Machine.Machine) is separate;

   procedure Maybe_GC_At_Safepoint (M : in out Lang.VM.Machine.Machine; P : Process_Access) is
   begin
      if M.GC_Safepoint_Pending then
         Lang.VM.Vertumnus.On_Collection_Start (M);
         Collect (M);
         Lang.VM.Vertumnus.On_Collection_End (M);
         M.GC_Safepoint_Pending := False;
      elsif M.GC_Stress_Interval > 0 and then M.Allocations_Since_GC >= M.GC_Stress_Interval then
         Lang.VM.Vertumnus.On_Collection_Start (M);
         Collect (M);
         Lang.VM.Vertumnus.On_Collection_End (M);
      end if;
   end Maybe_GC_At_Safepoint;

   procedure Run_Process_Drops (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   procedure Compact_Strings (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   procedure Compact_Heap (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   procedure Evacuate_Regions (M : in out Lang.VM.Machine.Machine; P : Process_Access) is
   begin
      Compact_Heap (M, P);
   end Evacuate_Regions;

   procedure Pin_Str (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Str_Cap then
         Str_At (P, Index).Pinned := True;
         P.Pinned_Str_Count := P.Pinned_Str_Count + 1;
      end if;
   end Pin_Str;

   procedure Unpin_Str (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Str_Cap and then Str_At (P, Index).Pinned then
         Str_At (P, Index).Pinned := False;
         if P.Pinned_Str_Count > 0 then P.Pinned_Str_Count := P.Pinned_Str_Count - 1; end if;
      end if;
   end Unpin_Str;

   procedure Pin_Obj (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Obj_Cap then
         Obj_At (P, Index).Pinned := True;
         P.Pinned_Obj_Count := P.Pinned_Obj_Count + 1;
      end if;
   end Pin_Obj;

   procedure Unpin_Obj (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Obj_Cap and then Obj_At (P, Index).Pinned then
         Obj_At (P, Index).Pinned := False;
         if P.Pinned_Obj_Count > 0 then P.Pinned_Obj_Count := P.Pinned_Obj_Count - 1; end if;
      end if;
   end Unpin_Obj;

   procedure Pin_Box (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Box_Cap then
         Box_At (P, Index).Pinned := True;
         P.Pinned_Box_Count := P.Pinned_Box_Count + 1;
      end if;
   end Pin_Box;

   procedure Unpin_Box (P : Process_Access; Index : Natural) is
   begin
      if Index >= 1 and then Index <= P.Box_Cap and then Box_At (P, Index).Pinned then
         Box_At (P, Index).Pinned := False;
         if P.Pinned_Box_Count > 0 then P.Pinned_Box_Count := P.Pinned_Box_Count - 1; end if;
      end if;
   end Unpin_Box;

   function Alloc_Handle (P : Process_Access; Target : TW) return Natural is
      Cap : Natural;
      Slot : Natural;
   begin
      if P.Handle_Table = null then
         P.Handle_Table := new Handle_Array (1 .. 16);
         P.Handle_Cap := 16;
      end if;
      for I in 1 .. P.Handle_Cap loop
         if not P.Handle_Table (I).In_Use then
            P.Handle_Table (I).Target := Target;
            P.Handle_Table (I).Epoch := P.GC_Generation;
            P.Handle_Table (I).RefCount := 1;
            P.Handle_Table (I).In_Use := True;
            if I > P.Handle_Top then P.Handle_Top := I; end if;
            return I;
         end if;
      end loop;
      Cap := P.Handle_Cap * 2;
      declare
         New_T : Handle_Array_Access := new Handle_Array (1 .. Cap);
      begin
         New_T (1 .. P.Handle_Cap) := P.Handle_Table (1 .. P.Handle_Cap);
         P.Handle_Table := New_T;
         P.Handle_Cap := Cap;
      end;
      Slot := P.Handle_Cap / 2 + 1;
      P.Handle_Table (Slot).Target := Target;
      P.Handle_Table (Slot).Epoch := P.GC_Generation;
      P.Handle_Table (Slot).RefCount := 1;
      P.Handle_Table (Slot).In_Use := True;
      if Slot > P.Handle_Top then P.Handle_Top := Slot; end if;
      return Slot;
   end Alloc_Handle;

   function Deref_Handle (P : Process_Access; Handle : Natural) return TW is
   begin
      if Handle < 1 or else Handle > P.Handle_Cap or else P.Handle_Table = null
        or else not P.Handle_Table (Handle).In_Use
      then
         return Lang.VM.Tagged_Word.Make_Small_Int (0);
      end if;
      return P.Handle_Table (Handle).Target;
   end Deref_Handle;

   procedure Release_Handle (P : Process_Access; Handle : Natural) is
   begin
      if Handle >= 1 and then Handle <= P.Handle_Cap and then P.Handle_Table /= null
        and then P.Handle_Table (Handle).In_Use
      then
         if P.Handle_Table (Handle).RefCount > 1 then
            P.Handle_Table (Handle).RefCount := P.Handle_Table (Handle).RefCount - 1;
         else
            P.Handle_Table (Handle).In_Use := False;
            P.Handle_Table (Handle).Target := Lang.VM.Tagged_Word.Make_Small_Int (0);
         end if;
      end if;
   end Release_Handle;

   procedure Resize_Free (Free : in out Index_Array_Access; Top : Natural; New_Cap : Natural) is separate;

   procedure Grow_Str (P : Process_Access) is separate;

   procedure Grow_Obj (P : Process_Access) is separate;

   procedure Grow_VT (P : Process_Access) is separate;

   procedure Grow_Box (P : Process_Access) is separate;

   procedure Init_Heap (M : in out Lang.VM.Machine.Machine; P : Process_Access) is separate;

   function Alloc_Str (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   function Alloc_Large_Buffer (P : Process_Access) return Natural is separate;

   procedure Retain_Large_Buffer (P : Process_Access; Id : Natural) is separate;

   procedure Release_Large_Buffer (P : Process_Access; Id : Natural) is separate;

   procedure Promote_To_Large (P : Process_Access; Slot : Natural) is separate;

   function Alloc_Obj (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   function Alloc_VT (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

   function Alloc_Box (M : in out Lang.VM.Machine.Machine; P : Process_Access) return Natural is separate;

end Lang.VM.Allocator;
