with Interfaces;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;

package Lang.VM.Allocator.Mark_Helpers is

   Local_Cap   : constant Positive := 256;
   Batch_Cap   : constant Positive := 128;
   Max_Helpers : constant := 7;

   type Mark_Array  is array (Natural range <>) of Interfaces.Unsigned_8;
   type Mark_Access is access Mark_Array;
   procedure Free_Marks (A : in out Mark_Access);

   type Stack_Rec is record
      Items : Index_Array_Access := null;
      Top   : Natural := 0;
      Scans : Natural := 0;
   end record;

   protected type Pool_Type is
      procedure Init (Markers : Positive);
      procedure Put (Items : Index_Array; N : Natural);
      procedure Going_Idle;
      entry Take (Batch : out Index_Array; N : out Natural; Finished : out Boolean);
      procedure Stop (Scans : Natural);
      procedure Fail;
      entry Wait_Stopped;
      function Total_Scans return Natural;
      function Failed return Boolean;
      procedure Release;
   private
      Store     : Index_Array_Access := null;
      Pending   : Natural := 0;
      Idle      : Natural := 0;
      Markers_N : Natural := 1;
      Stopped   : Natural := 0;
      Scans_Sum : Natural := 0;
      Done      : Boolean := False;
      Broken    : Boolean := False;
   end Pool_Type;
   type Pool_Access is access Pool_Type;

   type Context_Type is record
      P       : Process_Access := null;
      Str_Marks : Mark_Access := null;
      Obj_Marks : Mark_Access := null;
      Box_Marks : Mark_Access := null;
      VT_Marks  : Mark_Access := null;
      Pool    : Pool_Access := null;
      Helpers : Natural := 0;
   end record;

   procedure Begin_Job (C : in out Context_Type; P : Process_Access;
                        Str_Marks, Obj_Marks, Box_Marks, VT_Marks : Mark_Access;
                        Helpers : Natural);
   procedure End_Job (C : in out Context_Type);

   procedure Init_Stack (St : in out Stack_Rec);
   procedure Free_Stack (St : in out Stack_Rec);

   procedure Pin_All (C : Context_Type; Own : in out Stack_Rec);
   procedure Mark_Root (C : Context_Type; Own : in out Stack_Rec; W : TW);

   procedure Mark_Remembered (C : Context_Type; Own : in out Stack_Rec);

   procedure Run_Job (C : in out Context_Type; Own : in out Stack_Rec;
                      Worker : Positive; Scans : out Natural);

end Lang.VM.Allocator.Mark_Helpers;
