with Lang.VM.Gc_Policy;

package Lang.VM.Vertumnus.Policy is

   Size : constant := 64;
   subtype Id_Range is Natural range 0 .. Size - 1;

   Table : constant array (Id_Range) of Lang.VM.Gc_Policy.Params :=
     (
       0 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       1 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       2 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       3 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       4 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       5 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       6 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       7 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       8 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       9 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      10 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      11 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      12 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      13 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      14 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      15 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      16 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      17 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      18 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      19 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      20 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      21 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      22 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      23 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      24 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      25 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      26 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      27 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      28 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      29 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      30 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      31 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      32 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      33 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      34 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      35 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      36 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      37 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      38 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      39 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 3, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      40 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      41 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      42 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      43 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      44 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      45 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      46 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      47 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 4, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      48 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      49 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      50 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      51 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      52 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      53 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      54 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      55 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 4, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      56 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      57 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      58 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      59 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      60 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      61 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
      62 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30),
       63 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000, Region_Class_Hint => Lang.VM.Gc_Policy.Rc_None, Survival_Promo => False, Survival_High => 0.80, Survival_Low => 0.30,
         Adaptive_Sizing => False, Min_Buffer_Size => 64, Max_Buffer_Size => 4096,
         Fragmentation_Target => 0.30, Retention_Pct => 75,
         Hysteresis_High => 0.80, Hysteresis_Low => 0.30));

    Names : constant array (Id_Range) of String (1 .. 24) :=
      (
        0 => "y-base+o-base           ",
        1 => "y-base+o-m4             ",
        2 => "y-base+o-g150           ",
        3 => "y-base+o-m16            ",
        4 => "y-gen2+o-base           ",
        5 => "y-gen2+o-m4             ",
        6 => "y-gen2+o-g150           ",
        7 => "y-gen2+o-m16            ",
        8 => "y-gen3+o-base           ",
        9 => "y-gen3+o-m4             ",
       10 => "y-gen3+o-g150           ",
       11 => "y-gen3+o-m16            ",
       12 => "y-nursery+o-base        ",
       13 => "y-nursery+o-m4          ",
       14 => "y-nursery+o-g150        ",
       15 => "y-nursery+o-m16         ",
       16 => "par-y1+o-base           ",
       17 => "par-y1+o-m4             ",
       18 => "par-y2+o-base           ",
       19 => "par-y2+o-m4             ",
       20 => "par-y1+nurs+o-base      ",
       21 => "par-y1+nurs+o-m4        ",
       22 => "par-y2+nurs+o-base      ",
       23 => "par-y2+nurs+o-m4        ",
       24 => "con-y1+o-base           ",
       25 => "con-y1+o-m4             ",
       26 => "con-y2+o-base           ",
       27 => "con-y2+o-m4             ",
       28 => "con-y1+nurs+o-base      ",
       29 => "con-y1+nurs+o-m4        ",
       30 => "con-y2+nurs+o-base      ",
       31 => "con-y2+nurs+o-m4        ",
       32 => "reg4-stw-y1+o-base      ",
       33 => "reg4-stw-y1+o-m4        ",
       34 => "reg4-stw-y2+o-base      ",
       35 => "reg4-stw-y2+o-m4        ",
       36 => "reg4-stw-y1+nurs+o-base ",
       37 => "reg4-stw-y1+nurs+o-m4   ",
       38 => "reg4-stw-y1+o-base-sel2 ",
       39 => "reg4-stw-y1+o-base-sel3 ",
       40 => "reg4-par-y1+o-base      ",
       41 => "reg4-par-y1+o-m4        ",
       42 => "reg4-par-y2+o-base      ",
       43 => "reg4-par-y2+o-m4        ",
       44 => "reg4-par-y1+nurs+o-base ",
       45 => "reg4-par-y1+nurs+o-m4   ",
       46 => "reg4-par-y1+o-base-sel2 ",
       47 => "reg4-par-y1+o-base-sel4 ",
       48 => "reg4-con-y1+o-base      ",
       49 => "reg4-con-y1+o-m4        ",
       50 => "reg4-con-y2+o-base      ",
       51 => "reg4-con-y2+o-m4        ",
       52 => "reg4-con-y1+nurs+o-base ",
       53 => "reg4-con-y1+nurs+o-m4   ",
       54 => "reg4-con-y1+o-base-sel2 ",
       55 => "reg4-con-y1+o-base-sel4 ",
       56 => "reg4-stw-y1+o-base-evac ",
       57 => "reg4-par-y1+o-base-evac ",
       58 => "reg4-con-y1+o-base-evac ",
       59 => "reg4-stw-y2+o-base-evac ",
       60 => "reg4-par-y2+o-base-evac ",
       61 => "reg4-con-y2+o-base-evac ",
       62 => "reg4-stw-y1+nurs-evac   ",
       63 => "reg4-par-y1+nurs-evac   ");

    function Name (Id : Id_Range) return String;
   function Profile_Name (P : Profile_Kind) return String;
   function Family (Id : Id_Range) return String;

   type Weights is record
      W_App, W_GC, W_Pause, W_Mem, W_Frag : Long_Float;
   end record;

   type Limits is record
      L_Max_Ms : Long_Float;   
      M_Max    : Long_Float;   
      U_Min    : Long_Float;   
   end record;

   type Promo_Override is record
      Enabled     : Boolean := False;
      Survival_High : Long_Float := 0.80;
      Survival_Low  : Long_Float := 0.30;
      Min_Promo   : Positive := 1;
      Max_Promo   : Positive := 4;
   end record;

   type Region_Class_Select is
     (Rcs_None, Rcs_Transient, Rcs_Persistent, Rcs_Locality, Rcs_Array, Rcs_Pinned);

   function Weights_Of (P : Profile_Kind) return Weights;
   function Limits_Of (P : Profile_Kind) return Limits;
   function Hysteresis_Band (P : Profile_Kind) return Long_Float;
   function Required_Persistence (P : Profile_Kind) return Positive;
   function Max_Trial_Windows (P : Profile_Kind) return Positive;
   function Promo_Override_Of (P : Profile_Kind) return Promo_Override;
   function Region_Class_Select_Of (P : Profile_Kind) return Region_Class_Select;

   Window_Passes : constant := 16;

   Exploration_Budget : constant Long_Float := 0.25;

   Retire_After : constant := 3;

   Max_Phases : constant := 16;
   subtype Phase_Id is Natural range 0 .. Max_Phases - 1;

   type Profile_Evidence is record
      Sample_Count     : Natural := 0;    
      Confidence       : Long_Float := 0.0; 
      Last_Observed    : Natural := 0;    
      Observed_Phase   : Phase_Id := 0;   
      Decay_Rate       : Long_Float := 0.95; 
   end record;

   type Phase_Record is record
      Id             : Phase_Id := 0;
      Start_Window   : Natural := 0;
      Active_Policy  : Id_Range := 0;
      Phase_Conf     : Long_Float := 0.0;
      Samples_In_Phase : Natural := 0;
   end record;

   Default_Decay_Rate : constant Long_Float := 0.95;
   Min_Confidence_To_Adopt : constant Long_Float := 0.60;
   Min_Confidence_To_Keep  : constant Long_Float := 0.30;
   Min_Samples_For_Confidence : constant Natural := 4;

   type Profiling_Tier is (Tier_Off, Tier_Baseline, Tier_Low_Cost, Tier_Sampled, Tier_Targeted, Tier_Experimental);
   type Control_Dimension is (Dim_Observation, Dim_Exploration, Dim_Commitment);

   type Dimension_Preset is record
      Observation : Natural range 0 .. 4;
      Exploration : Natural range 0 .. 4;
      Commitment  : Natural range 0 .. 4;
   end record;

   Min_Residence_Windows : constant Natural := 4;
   Default_Cooldown_Windows : constant Natural := 8;

   function Dimension_Preset_Of (P : Profile_Kind) return Dimension_Preset;

   function Default_Evidence return Profile_Evidence;
   function Apply_Decay (E : Profile_Evidence; Elapsed_Windows : Natural) return Profile_Evidence;
   function Update_Evidence (E : Profile_Evidence; Cur_Window : Natural; Cur_Phase : Phase_Id) return Profile_Evidence;
   function Confidence_Of (E : Profile_Evidence) return Long_Float;
   function Min_Confidence_For (P : Profile_Kind) return Long_Float;

end Lang.VM.Vertumnus.Policy;
