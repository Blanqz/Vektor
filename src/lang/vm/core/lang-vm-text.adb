with Ada.Unchecked_Deallocation;

package body Lang.VM.Text is

   procedure Free is new Ada.Unchecked_Deallocation (Buffer, Handle);

   function Make (S : String) return Handle is
   begin
      if S'Length = 0 then
         return null;
      end if;
      return new Buffer'(Len => S'Length, Data => S, Immortal => False);
   end Make;

   function Make_Immortal (S : String) return Handle is
   begin
      if S'Length = 0 then
         return null;
      end if;
      return new Buffer'(Len => S'Length, Data => S, Immortal => True);
   end Make_Immortal;

   Closure_Handle : constant Handle := Make_Immortal ("Closure");

   function Closure_Name return Handle is
   begin
      return Closure_Handle;
   end Closure_Name;

   procedure Release (H : in out Handle) is
   begin
      if H /= null and then not H.Immortal then
         Free (H);
      end if;
   end Release;

   procedure Assign (H : in out Handle; S : String) is
      Fresh : constant Handle := Make (S);
   begin
      Release (H);
      H := Fresh;
   end Assign;

   function Value (H : Handle) return String is
   begin
      if H = null then
         return "";
      end if;
      return H.Data;
   end Value;

   function Length (H : Handle) return Natural is
   begin
      if H = null then
         return 0;
      end if;
      return H.Len;
   end Length;

   function Element (H : Handle; I : Positive) return Character is
   begin
      return H.Data (I);
   end Element;

   function Is_Empty (H : Handle) return Boolean is
   begin
      return H = null;
   end Is_Empty;

end Lang.VM.Text;
