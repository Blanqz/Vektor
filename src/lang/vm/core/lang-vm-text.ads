package Lang.VM.Text is

   type Handle is private;

   Empty : constant Handle;

   function Make (S : String) return Handle;

   procedure Assign (H : in out Handle; S : String);

   procedure Release (H : in out Handle);

   function Value (H : Handle) return String;

   function Length (H : Handle) return Natural;

   function Element (H : Handle; I : Positive) return Character;

   function Is_Empty (H : Handle) return Boolean;

private

   type Buffer (Len : Natural) is record
      Data : String (1 .. Len);
   end record;

   type Buffer_Access is access Buffer;

   type Handle is access all Buffer;

   Empty : constant Handle := null;

end Lang.VM.Text;
