with Ada.Real_Time;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Lang.VM.Machine;
with Lang.VM.Specialization;
with Lang.VM.Vertumnus.Policy;
with Lang.VM.Vertumnus.State;
with Lang.VM.Vertumnus.Observation;

package body Lang.VM.Vertumnus.Adaptive_Strategies is

   use Lang.VM.Vertumnus.Policy;

   type Version_Entry is record
      Func_Id    : Natural;
      Guard_Value: Natural;
      Version_Id : Natural;
   end record;

   type Version_Table is array (Positive range <>) of Version_Entry;

   Versions : Version_Table (1 .. 256) := (others => (Func_Id => 0, Guard_Value => 0, Version_Id => 0));
   Version_Count : Natural := 0;

   function Detect_Hot_Paths (S : Observation.Summary; C : State.Controller;
                               Max_Paths : Positive := 8) return Hot_Path_Table is
      Result : Hot_Path_Table (1 .. Max_Paths) := (others => (Kind => HP_Allocation, Func_Id => 0,
                                                              Call_Site => 0, Hit_Count => 0,
                                                              Last_Hit => 0, Threshold => 0,
                                                              Active => False));
      Count  : Natural := 0;
   begin
      if S.Alloc_Rate > 1_000_000.0 and then Count < Max_Paths then
         Count := Count + 1;
         Result (Count) := (Kind => HP_Allocation, Func_Id => 0, Call_Site => 0,
                            Hit_Count => Natural (Long_Float'Rounding (S.Alloc_Rate / 1000.0)),
                            Last_Hit => C.Windows, Threshold => 1000, Active => True);
      end if;


      if S.Survival < 0.30 and then Count < Max_Paths then
         Count := Count + 1;
         Result (Count) := (Kind => HP_Survival, Func_Id => 0, Call_Site => 0,
                            Hit_Count => Natural (Long_Float'Rounding ((1.0 - S.Survival) * 1000.0)),
                            Last_Hit => C.Windows, Threshold => 500, Active => True);
      end if;

      if S.Pause_Max_Ms > 10.0 and then Count < Max_Paths then
         Count := Count + 1;
         Result (Count) := (Kind => HP_Pause, Func_Id => 0, Call_Site => 0,
                            Hit_Count => Natural (Long_Float'Rounding (S.Pause_Max_Ms * 100.0)),
                            Last_Hit => C.Windows, Threshold => 100, Active => True);
      end if;

      if S.Fragmentation > 0.5 and then Count < Max_Paths then
         Count := Count + 1;
         Result (Count) := (Kind => HP_Region, Func_Id => 0, Call_Site => 0,
                            Hit_Count => Natural (Long_Float'Rounding (S.Fragmentation * 1000.0)),
                            Last_Hit => C.Windows, Threshold => 500, Active => True);
      end if;

      return Result (1 .. Count);
   end Detect_Hot_Paths;

   function Region_Class_Hint (S : Observation.Summary) return Region_Class is
   begin
      if S.Fragmentation > 0.6 then
         return Rc_Pinned;        
      elsif S.Survival < 0.20 then
         return Rc_Transient;     
      elsif S.Survival > 0.80 then
         return Rc_Persistent;    
      elsif S.Alloc_Rate > 5_000_000.0 then
         return Rc_Array;         
      else
         return Rc_None;
      end if;
   end Region_Class_Hint;

   function Should_Specialize (S : Observation.Summary; Func_Id : Natural) return Boolean is
   begin
      return S.Alloc_Rate > 500_000.0
        and then S.Survival < 0.50
        and then S.Mutator_Util > 0.50;
   end Should_Specialize;

   procedure Trigger_Specialization (M : in out Lang.VM.Machine.Machine;
                                     C : in out State.Controller;
                                     S : Observation.Summary;
                                     Func_Id : Natural) is
   begin
      if not Should_Specialize (S, Func_Id) then
         return;
      end if;

      Lang.VM.Specialization.Enabled := True;
      null;
   end Trigger_Specialization;

   procedure Register_Version (Func_Id : Natural; Guard_Value : Natural; Version_Id : Natural) is
   begin
      if Version_Count >= Versions'Length then
         return;  
      end if;
      Version_Count := Version_Count + 1;
      Versions (Version_Count) := (Func_Id => Func_Id, Guard_Value => Guard_Value, Version_Id => Version_Id);
   end Register_Version;

   function Select_Version (Func_Id : Natural; Guard_Value : Natural) return Natural is
   begin
      for I in 1 .. Version_Count loop
         if Versions (I).Func_Id = Func_Id and then Versions (I).Guard_Value = Guard_Value then
            return Versions (I).Version_Id;
         end if;
      end loop;
      return 0;   
   end Select_Version;

end Lang.VM.Vertumnus.Adaptive_Strategies;
