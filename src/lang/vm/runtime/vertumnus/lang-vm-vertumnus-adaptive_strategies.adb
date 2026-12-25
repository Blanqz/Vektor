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

   type Workload_State is record
      Signals       : Workload_Signals;
      Class         : Workload_Class := Wc_Unknown;
      Last_Classified_Ns : Long_Float := 0.0;
      Confidence    : Long_Float := 0.0;
   end record;

   Workload_History : Workload_State;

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

   procedure Record_Pass_Signals (P : Lang.VM.Machine.Process_Access;
                                  Allocs : Natural; Alloc_Bytes : Natural;
                                  Young_Seen : Natural; Young_Survived : Natural;
                                  Promoted : Natural; Pause_Ns : Natural;
                                  Fragmentation : Long_Float := 0.0) is
   begin
      Workload_History.Signals.Allocation_Rate := Allocs;
      Workload_History.Signals.Alloc_Bytes := Alloc_Bytes;
      if Young_Seen > 0 then
         Workload_History.Signals.Survival_Rate :=
           Long_Float (Young_Survived) / Long_Float (Young_Seen);
      end if;
      if Allocs > 0 then
         Workload_History.Signals.Promotion_Rate :=
           Long_Float (Promoted) / Long_Float (Allocs);
      end if;
      Workload_History.Signals.Pause_Time_Ns := Long_Float (Pause_Ns);
      Workload_History.Signals.Fragmentation := Fragmentation;
      Workload_History.Signals.Window_Ns := Long_Float (Pause_Ns);
   end Record_Pass_Signals;

   function Classify_Workload (P : Lang.VM.Machine.Process_Access) return Workload_Class is
      S : Workload_Signals := Workload_History.Signals;
   begin
      if S.Allocation_Rate = 0 then
         return Wc_Unknown;
      end if;
      if S.Survival_Rate < 0.10 then
         return Wc_Short_Lived;
      elsif S.Survival_Rate > 0.80 then
         return Wc_Long_Lived;
      elsif S.Large_Object_Pct > 0.30 then
         return Wc_Large_Object;
      elsif S.Promotion_Rate > 0.50 then
         return Wc_Bursty;
      else
         return Wc_Mixed;
      end if;
   end Classify_Workload;

   function Compute_GC_Policy_Hint (P : Lang.VM.Machine.Process_Access;
                                    Cur : Lang.VM.Gc_Policy.Params)
                                     return GC_Policy_Hint is
      Decision : GC_Policy_Hint;
      Wc       : Workload_Class := Classify_Workload (P);
   begin
      Decision.Strategy := Cur.Strategy;
      Decision.Promotion := Cur.Promotion;
      Decision.Minors_Per_Major := Cur.Minors_Per_Major;
      Decision.Growth_Pct := Cur.Growth_Pct;
      Decision.Growth_Base := Cur.Growth_Base;
      Decision.Mark_Workers := Cur.Mark_Workers;
      Decision.Confidence := Workload_History.Confidence;

      case Wc is
         when Wc_Short_Lived =>
            Decision.Minors_Per_Major := Natural'Max (4, Cur.Minors_Per_Major - 2);
            Decision.Promotion := Natural'Max (1, Cur.Promotion - 1);
            Decision.Growth_Pct := Natural'Min (300, Cur.Growth_Pct + 50);
            Decision.Reason := "short-lived workload: frequent minors, lower promotion";
            Decision.Confidence := 0.8;

         when Wc_Long_Lived =>
            Decision.Minors_Per_Major := Natural'Min (16, Cur.Minors_Per_Major + 4);
            Decision.Promotion := Natural'Min (4, Cur.Promotion + 1);
            Decision.Growth_Pct := Natural'Max (150, Cur.Growth_Pct - 50);
            Decision.Reason := "long-lived workload: fewer minors, higher promotion";
            Decision.Confidence := 0.8;

         when Wc_Bursty =>
            Decision.Growth_Base := Natural'Min (4096, Cur.Growth_Base * 2);
            Decision.Mark_Workers := Natural'Min (4, Cur.Mark_Workers + 2);
            Decision.Reason := "bursty workload: larger growth base, parallel marking";
            Decision.Confidence := 0.7;

         when Wc_Large_Object =>
            Decision.Growth_Pct := Natural'Min (400, Cur.Growth_Pct + 100);
            Decision.Reason := "large-object workload: larger growth";
            Decision.Confidence := 0.7;

         when Wc_Mixed =>
            Decision.Reason := "mixed workload: keep baseline policy";
            Decision.Confidence := 0.5;

         when Wc_Unknown =>
            Decision.Reason := "unknown workload: keep baseline policy";
            Decision.Confidence := 0.0;
      end case;

      Workload_History.Class := Wc;
      return Decision;
   end Compute_GC_Policy_Hint;

   function Current_Class (P : Lang.VM.Machine.Process_Access) return Workload_Class is
   begin
      return Workload_History.Class;
   end Current_Class;

   procedure Apply_Policy (M : Lang.VM.Machine.Machine;
                           P : Lang.VM.Machine.Process_Access;
                           Hint : GC_Policy_Hint) is
      Cur : Lang.VM.Gc_Policy.Params := M.Shared.Policy.Current;
   begin
      Cur.Strategy         := Hint.Strategy;
      Cur.Promotion        := Hint.Promotion;
      Cur.Minors_Per_Major := Hint.Minors_Per_Major;
      Cur.Growth_Pct       := Hint.Growth_Pct;
      Cur.Growth_Base      := Hint.Growth_Base;
      Cur.Mark_Workers     := Hint.Mark_Workers;
      M.Shared.Policy.Set (Cur);
   end Apply_Policy;

end Lang.VM.Vertumnus.Adaptive_Strategies;
