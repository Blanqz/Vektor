with Interfaces;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;
with System;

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
      Refs  : Natural := 0;    
      Remembered_Seen : Natural := 0;    
   end record;
   type Stack_Rec_Access is access Stack_Rec;

   protected type Pool_Type is
      procedure Init (Markers : Positive);
      procedure Put (Items : Index_Array; N : Natural);
      procedure Going_Idle;
      entry Take (Batch : out Index_Array; N : out Natural; Finished : out Boolean);
      procedure Stop (Scans, Refs : Natural);
      procedure Fail;
      entry Wait_Stopped;
      function Total_Scans return Natural;
      function Total_Refs return Natural;
      function Failed return Boolean;
      procedure Release;
   private
      Store     : Index_Array_Access := null;
      Pending   : Natural := 0;
      Idle      : Natural := 0;
      Markers_N : Natural := 1;
      Stopped   : Natural := 0;
      Scans_Sum : Natural := 0;
      Refs_Sum  : Natural := 0;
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
   procedure Free_Stack (St : in out Stack_Rec_Access);

   procedure Pin_All (C : Context_Type; Own : in out Stack_Rec);
   procedure Mark_Root (C : Context_Type; Own : in out Stack_Rec; W : TW);

   procedure Mark_Remembered (C : Context_Type; Own : in out Stack_Rec);

    procedure Run_Job (C : in out Context_Type; Own : in out Stack_Rec;
                       Worker : Positive; Scans, Refs : out Natural);

    procedure Drain (C : in out Context_Type; St : in out Stack_Rec);

   procedure Concurrent_Yield (C : in out Context_Type; Own : in out Stack_Rec;
                               Quantum : Natural; More : out Boolean);

   protected type Concurrent_Mark_Manager is
      procedure Init (Workers : Positive);
      procedure Push_Work (Item : Natural);
      procedure Pop_Work (Item : out Natural; Found : out Boolean);
      procedure Set_Roots_Complete;
      function Roots_Complete return Boolean;
      procedure Set_Marking_Complete;
      function Marking_Complete return Boolean;
      procedure Wait_For_Completion;
      function Work_Available return Boolean;
   private
      Work_Store  : Index_Array_Access := null;
      Work_Pend   : Natural := 0;
      Workers_N   : Positive := 1;
      Workers_Done: Natural := 0;
      Roots_Done  : Boolean := False;
      Marking_Done: Boolean := False;
   end Concurrent_Mark_Manager;
   type Concurrent_Mark_Manager_Access is access all Concurrent_Mark_Manager;

   task type Concurrent_Marker is
      entry Start (Mgr : Concurrent_Mark_Manager_Access; P : Process_Access);
   end Concurrent_Marker;
   type Concurrent_Marker_Access is access all Concurrent_Marker;
   type Concurrent_Marker_Access_Array is array (Positive range <>) of Concurrent_Marker_Access;

   type Marker_Access_Array is array (1 .. 8) of Concurrent_Marker_Access;
   type Marker_Addrs is record
      Count  : Natural := 0;
      Addrs  : Marker_Access_Array;
   end record;
   type Marker_Addrs_Access is access all Marker_Addrs;

   procedure Spawn_Concurrent_Markers (Mgr : Concurrent_Mark_Manager_Access;
                                       P   : Process_Access;
                                       Workers : Positive;
                                       Markers : out Marker_Addrs_Access);

   procedure Shutdown_Concurrent_Markers (Markers : Marker_Addrs_Access);

end Lang.VM.Allocator.Mark_Helpers;
