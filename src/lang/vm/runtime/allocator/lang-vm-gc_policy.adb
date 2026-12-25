package body Lang.VM.Gc_Policy is

   function Same (A, B : Params) return Boolean is
   begin
       return A.Strategy = B.Strategy
        and then A.Promotion = B.Promotion
        and then A.Minors_Per_Major = B.Minors_Per_Major
        and then A.Growth_Pct = B.Growth_Pct
        and then A.Growth_Base = B.Growth_Base
        and then A.Free_Shift = B.Free_Shift
        and then A.Nursery_Allocs = B.Nursery_Allocs
        and then A.Mark_Workers = B.Mark_Workers
        and then A.Concurrent_Quantum = B.Concurrent_Quantum
        and then A.Satb_Barrier = B.Satb_Barrier
        and then A.Region_Count = B.Region_Count
        and then A.Region_Size = B.Region_Size
        and then A.Region_Select = B.Region_Select
        and then A.Region_Class_Hint = B.Region_Class_Hint
        and then A.Survival_Promo = B.Survival_Promo
        and then A.Survival_High = B.Survival_High
        and then A.Survival_Low = B.Survival_Low
        and then A.Evacuation_Threshold = B.Evacuation_Threshold
        and then A.Compaction_Enabled = B.Compaction_Enabled
        and then A.Compaction_Threshold = B.Compaction_Threshold
        and then A.Compaction_Pause_Budget = B.Compaction_Pause_Budget;
   end Same;

   function Low (Free, Cap : Natural; Shift : Natural) return Boolean is
   begin
      return Long_Long_Integer (Free) * (2 ** Shift) < Long_Long_Integer (Cap);
   end Low;

   protected body Store is
      procedure Set (P : Params) is
      begin
         Cur := P;
         Ep := Ep + 1;
      end Set;

      function Current return Params is (Cur);
      function Epoch return Natural is (Ep);
   end Store;

end Lang.VM.Gc_Policy;
