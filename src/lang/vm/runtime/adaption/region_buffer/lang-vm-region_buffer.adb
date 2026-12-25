with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;

package body Lang.VM.Region_Buffer is

   use Interfaces;

   function Alloc_From_Buffer (B : in out Region_Buffer;
                               Size : Natural; Alignment : Natural := 8)
                               return Natural is
      Aligned_Size : Natural :=
        (Size + Alignment - 1) / Alignment * Alignment;
     begin
        if B.State = Buf_Exhausted or B.State = Buf_Full then
           return 0;
        end if;
        if B.Ptr + Aligned_Size > B.Limit then
           B.State := Buf_Full;
           return 0;
        end if;
        declare
           Slot : constant Natural := B.Ptr;
        begin
           B.Ptr := B.Ptr + Aligned_Size;
           B.Alloc_Count := B.Alloc_Count + 1;
           B.Alloc_Bytes := B.Alloc_Bytes + Aligned_Size;
           if B.Ptr >= B.Limit then
              B.State := Buf_Full;
           end if;
           return Slot;
        end;
     end Alloc_From_Buffer;

   function Refill_Buffer (B : in out Region_Buffer) return Boolean is
      Chunk : constant Natural := 128; 
   begin
      if B.State = Buf_Exhausted then
         return False;
      end if;
      if B.Ptr + Chunk > B.Limit then
         B.State := Buf_Exhausted;
         return False;
      end if;
      B.Refill_Count := B.Refill_Count + 1;
      B.State := Buf_Partial;
      return True;
   end Refill_Buffer;

   function Make_Buffer (Region_Id : Gc_Policy.Region_Id; Owner : Positive;
                         Class : Region_Class := Rc_None;
                         Size_Class : Natural := 0)
                         return Region_Buffer is
   begin
      return (Region_Id => Region_Id, Owner => Owner,
              Class => Class, Size_Class => Size_Class,
              Base => 0, Limit => 0, Ptr => 0,
              Alloc_Count => 0, Alloc_Bytes => 0,
              Refill_Count => 0, State => Buf_Empty,
              Pinned => False);
   end Make_Buffer;

   procedure Note_Refill (B : in out Region_Buffer; Bytes : Natural) is
   begin
      B.Refill_Count := B.Refill_Count + 1;
      B.Alloc_Bytes := B.Alloc_Bytes + Bytes;
   end Note_Refill;

   function Occupancy (B : Region_Buffer) return Long_Float is
   begin
      if B.Limit = 0 then
         return 0.0;
      end if;
      return Long_Float (B.Ptr - B.Base) / Long_Float (B.Limit - B.Base);
   end Occupancy;

   function Buffer_Count return Natural is
   begin
      return Buffer_Top;
   end Buffer_Count;

end Lang.VM.Region_Buffer;