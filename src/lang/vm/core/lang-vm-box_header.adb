with Interfaces;


use Interfaces;package body Lang.VM.Box_Header is

   Kind_Mask : constant Unsigned_64 := 3;
   Mark_Mask : constant Unsigned_64 := 16#4#;

   function Make (Kind : Box_Kind) return Box_Header is
    begin
       return Box_Header (Interfaces.Unsigned_64 (Box_Kind'Pos (Kind)));
    end Make;

   function Kind_Of (H : Box_Header) return Box_Kind is
       K : constant Unsigned_64 := Unsigned_64 (H) and Kind_Mask;
    begin
       if K = 0 then
          return Kind_Int64;
       elsif K = 1 then
          return Kind_Float64;
       elsif K = 2 then
          return Kind_NativePtr;
       else
          return Kind_Int64;
       end if;
    end Kind_Of;

   function Is_Marked (H : Box_Header) return Boolean is
   begin
      return (Unsigned_64 (H) and Mark_Mask) /= 0;
   end Is_Marked;

   procedure Set_Marked (H : in out Box_Header; Value : Boolean) is
   begin
      if Value then
         H := Box_Header (Unsigned_64 (H) or Mark_Mask);
      else
         H := Box_Header (Unsigned_64 (H) and (not Mark_Mask));
      end if;
   end Set_Marked;

end Lang.VM.Box_Header;