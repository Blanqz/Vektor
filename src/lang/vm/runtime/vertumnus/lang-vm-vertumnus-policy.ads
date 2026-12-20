with Lang.VM.Gc_Policy;

package Lang.VM.Vertumnus.Policy is

   Size : constant := 64;
   subtype Id_Range is Natural range 0 .. Size - 1;

   Table : constant array (Id_Range) of Lang.VM.Gc_Policy.Params :=
     (
       0 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       1 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       2 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       3 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       4 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       5 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       6 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       7 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       8 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       9 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      10 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      11 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 3, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      12 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      13 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      14 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 150, Growth_Base => 32, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      15 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major => 16, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      16 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      17 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      18 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      19 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      20 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      21 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      22 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      23 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      24 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      25 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      26 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      27 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      28 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      29 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      30 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      31 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 1, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      32 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      33 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      34 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      35 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      36 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      37 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      38 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      39 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 3, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      40 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      41 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      42 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      43 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      44 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      45 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      46 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      47 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 4, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      48 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      49 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      50 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      51 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      52 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      53 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  4, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 1, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      54 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      55 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 4, Evacuation_Threshold => 0.75, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      56 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      57 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      58 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      59 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      60 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      61 => (Strategy => Lang.VM.Gc_Policy.Strat_Concurrent, Promotion => 2, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 0, Mark_Workers => 1, Concurrent_Quantum => 1000, Satb_Barrier => True, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
      62 => (Strategy => Lang.VM.Gc_Policy.Strat_StopTheWorld, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 0, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000),
       63 => (Strategy => Lang.VM.Gc_Policy.Strat_Parallel, Promotion => 1, Minors_Per_Major =>  9, Growth_Pct => 200, Growth_Base => 64, Free_Shift => 3, Nursery_Allocs => 1024, Mark_Workers => 2, Concurrent_Quantum => 0, Satb_Barrier => False, Region_Count => 4, Region_Size => 0, Region_Select => 2, Evacuation_Threshold => 0.5, Compaction_Enabled => False, Compaction_Threshold => 0.5, Compaction_Pause_Budget => 100000000));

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

   function Weights_Of (P : Profile_Kind) return Weights;
   function Limits_Of (P : Profile_Kind) return Limits;
   function Hysteresis_Band (P : Profile_Kind) return Long_Float;
   function Required_Persistence (P : Profile_Kind) return Positive;
   function Max_Trial_Windows (P : Profile_Kind) return Positive;

   Window_Passes : constant := 16;

   Exploration_Budget : constant Long_Float := 0.25;

   Retire_After : constant := 3;

end Lang.VM.Vertumnus.Policy;
