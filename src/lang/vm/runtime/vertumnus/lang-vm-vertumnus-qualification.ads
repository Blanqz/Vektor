
package Lang.VM.Vertumnus.Qualification is

   Gate_Count : constant := 8;   

   function Load (Path : String) return Boolean;

   function Loaded return Boolean;

   function Admitted (Id : Natural) return Boolean;

   function Gate_Passed (Id : Natural; Gate : Positive) return Boolean;

   function Records return Natural;

end Lang.VM.Vertumnus.Qualification;
