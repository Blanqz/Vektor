with Interfaces;
with Ada.Containers.Vectors;

package Lang.VM.Gc_Policy is

   type Strategy_Kind is (Strat_StopTheWorld, Strat_Parallel, Strat_Concurrent);

   type Region_Class is
     (Rc_None, Rc_Transient, Rc_Persistent, Rc_Locality, Rc_Array, Rc_Pinned);

   Max_Regions : constant := 32;
   type Region_Id_Type is range 0 .. Max_Regions;
   type Region_Count_Type is range 0 .. Max_Regions;
   subtype Region_Id  is Region_Id_Type;
   subtype Region_Count is Region_Count_Type;

   package Region_Vectors is new Ada.Containers.Vectors (Positive, Region_Id);

   type Region is record
      Id       : Region_Id := 0;
      Obj_Start, Obj_End   : Natural := 0;
      Str_Start, Str_End   : Natural := 0;
      Box_Start, Box_End   : Natural := 0;
      Policy_Id : Natural := 0;
      Live_Count     : Natural := 0;
      Free_Count     : Natural := 0;
      Alloc_Rate     : Natural := 0;    
      Survival_Rate  : Long_Float := 0.0;
      Fragmentation  : Long_Float := 0.0;
      Remembered_From : Region_Count := 0;
      Remembered_List : Region_Vectors.Vector := Region_Vectors.Empty_Vector;
      Active : Boolean := False;
      Class       : Region_Class := Rc_None;
      Class_Hints : Natural := 0;
   end record;

   type Region_Array is array (Region_Id) of Region;

   type Params is record
      Strategy         : Strategy_Kind       := Strat_StopTheWorld;
      Promotion        : Positive range 1 .. 4    := 1;
      Minors_Per_Major : Positive range 1 .. 64   := 9;
      Growth_Pct       : Positive range 100 .. 400 := 200;
      Growth_Base      : Natural range 0 .. 4096  := 64;
      Free_Shift       : Natural range 0 .. 6     := 3;
      Nursery_Allocs   : Natural                  := 0;
      Mark_Workers     : Natural range 0 .. 16    := 0;
      Concurrent_Quantum : Natural range 0 .. 10000 := 0;
      Satb_Barrier     : Boolean                := False;
      Region_Count     : Region_Count_Type           := 1;    
      Region_Size      : Natural                := 0;    
      Region_Select    : Natural                := 1;    
      Region_Class_Hint : Region_Class := Rc_None;
      Survival_Promo   : Boolean                := False;
      Survival_High    : Long_Float             := 0.80;
      Survival_Low     : Long_Float             := 0.30;
      Evacuation_Threshold : Long_Float         := 0.75;   
      Compaction_Enabled : Boolean                := False;  
      Compaction_Threshold : Long_Float          := 0.5;     
      Compaction_Pause_Budget : Natural          := 100000000; 
   end record;

   Baseline : constant Params :=
        (Strategy => Strat_StopTheWorld, Promotion => 1, Minors_Per_Major => 9, Growth_Pct => 200,
         Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0,
         Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False,
         Region_Count => 1, Region_Size => 0, Region_Select => 1,
          Region_Class_Hint => Rc_None,
         Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Evacuation_Threshold => 0.75,
         Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000);

   function Same (A, B : Params) return Boolean;

   Str_Bytes : constant := 48;
   Obj_Bytes : constant := 48;
   Box_Bytes : constant := 16;

   function Low (Free, Cap : Natural; Shift : Natural) return Boolean;

    type Pass_Sample is record
       Major              : Boolean := False;
       Promotion          : Positive := 1;
       Allocs             : Natural := 0;
       Alloc_Bytes        : Natural := 0;
       Young_Seen         : Natural := 0;
       Young_Survived     : Natural := 0;
       Promoted           : Natural := 0;
       Freed              : Natural := 0;
       Freed_Bytes        : Natural := 0;
       Pause_Ns           : Interfaces.Unsigned_64 := 0;
       Mark_Ns            : Interfaces.Unsigned_64 := 0;
       Objects_Scanned    : Natural := 0;
       Refs_Scanned       : Natural := 0;
       Remembered_Scanned : Natural := 0;
       In_Use_After       : Natural := 0;
       Capacity           : Natural := 0;
       Live_At_Major      : Natural := 0;
       Floating           : Natural := 0;   
       Violations         : Natural := 0;
         Region_Id          : Region_Id_Type := 0;
         Regions_Collected  : Region_Count_Type := 0;
         Region_Live_Before : Natural := 0;
         Region_Live_After  : Natural := 0;
         Compacted          : Boolean := False;   
         Compacted_Objects  : Natural := 0;       
         Compacted_Pause_Ns : Interfaces.Unsigned_64 := 0; 
         Fragmentation_Ratio: Long_Float := 0.0; 
         Region_Survival_Rate : Long_Float := 0.0;  
         Region_Count_Used  : Natural := 0;      
    end record;

    protected type Store is
       procedure Set (P : Params);
       function Current return Params;
       function Epoch return Natural;
    private
       Cur : Params := Baseline;
       Ep  : Natural := 0;
    end Store;

end Lang.VM.Gc_Policy;
