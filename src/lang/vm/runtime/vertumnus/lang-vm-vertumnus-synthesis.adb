with Ada.Numerics.Long_Elementary_Functions;
with Interfaces;
with Lang.VM.Gc_Policy;
with Lang.VM.Vertumnus.Policy;

package body Lang.VM.Vertumnus.Synthesis is

   use Ada.Numerics.Long_Elementary_Functions;
   use type Interfaces.Unsigned_64;
   use Lang.VM.Gc_Policy;

   function Synthesize_From_Features (F : Features) return Lang.VM.Gc_Policy.Params is
      P : Lang.VM.Gc_Policy.Params := Baseline;
   begin
      if F.Survival > 0.70 then
         P.Promotion := Natural'Min (4, P.Promotion + 1);
      elsif F.Survival < 0.30 then
         P.Promotion := Natural'Max (1, P.Promotion - 1);
      end if;

      if F.Alloc_Rate > 1_000_000.0 then
         P.Minors_Per_Major := Natural'Max (1, P.Minors_Per_Major - 4);
      elsif F.Alloc_Rate > 100_000.0 then
         P.Minors_Per_Major := Natural'Max (1, P.Minors_Per_Major - 2);
      else
         P.Minors_Per_Major := Natural'Min (64, P.Minors_Per_Major + 2);
      end if;

      if F.Pause_Max_Ms > 50.0 then
         P.Strategy := Strat_Concurrent;
         P.Mark_Workers := Natural'Max (2, P.Mark_Workers);
         P.Concurrent_Quantum := 5000;
         P.Satb_Barrier := True;
      elsif F.Pause_Max_Ms > 10.0 then
         P.Strategy := Strat_Parallel;
         P.Mark_Workers := 2;
      else
         P.Strategy := Strat_StopTheWorld;
         P.Mark_Workers := 0;
      end if;

      if F.Ref_Density > 5.0 then
         P.Region_Count := Natural'Min (32, Natural'Max (4, P.Region_Count + 4));
      elsif F.Ref_Density > 2.0 then
         P.Region_Count := Natural'Min (32, P.Region_Count + 2);
      end if;

      if F.Memory_Pressure > 0.80 then
         P.Growth_Pct := Natural'Max (100, P.Growth_Pct - 50);
      elsif F.Memory_Pressure < 0.30 then
         P.Growth_Pct := Natural'Min (400, P.Growth_Pct + 50);
      end if;

      if F.Fragmentation > 0.5 then
         P.Compaction_Enabled := True;
         P.Compaction_Threshold := F.Fragmentation;
      else
         P.Compaction_Enabled := False;
      end if;

      if F.Mutator_Util < 0.70 then
         P.Mark_Workers := Natural'Max (P.Mark_Workers, 2);
      end if;

      return P;
   end Synthesize_From_Features;

   function Normalize (X, Lo, Hi : Long_Float) return Long_Float is
   begin
      if Hi <= Lo then
         return 0.0;
      end if;
      return Long_Float'Max (0.0, Long_Float'Min (1.0, (X - Lo) / (Hi - Lo)));
   end Normalize;

   function Field_Dist (A, B : Lang.VM.Gc_Policy.Params) return Long_Float is
   begin
      return
         abs (Normalize (Long_Float (A.Promotion), 1.0, 4.0) -
              Normalize (Long_Float (B.Promotion), 1.0, 4.0)) * 0.15 +
         abs (Normalize (Long_Float (A.Minors_Per_Major), 1.0, 64.0) -
              Normalize (Long_Float (B.Minors_Per_Major), 1.0, 64.0)) * 0.10 +
         abs (Normalize (Long_Float (A.Growth_Pct), 100.0, 400.0) -
              Normalize (Long_Float (B.Growth_Pct), 100.0, 400.0)) * 0.10 +
         abs (Normalize (Long_Float (A.Region_Count), 1.0, 32.0) -
              Normalize (Long_Float (B.Region_Count), 1.0, 32.0)) * 0.15 +
         abs (Normalize (Long_Float (A.Mark_Workers), 0.0, 16.0) -
              Normalize (Long_Float (B.Mark_Workers), 0.0, 16.0)) * 0.10 +
         abs (if A.Strategy = Strat_Concurrent then 1.0 else 0.0 -
              if B.Strategy = Strat_Concurrent then 1.0 else 0.0) * 0.15 +
         abs (if A.Compaction_Enabled then 1.0 else 0.0 -
              if B.Compaction_Enabled then 1.0 else 0.0) * 0.05 +
         abs (A.Evacuation_Threshold - B.Evacuation_Threshold) * 0.10 +
         abs (A.Survival_High - B.Survival_High) * 0.05 +
         abs (A.Survival_Low - B.Survival_Low) * 0.05;
   end Field_Dist;

   function Find_Nearest
     (Candidate : Lang.VM.Gc_Policy.Params; out Distance : Long_Float)
     return Policy.Id_Range is
      Best_Id : Policy.Id_Range := 0;
      Best_Dist : Long_Float := Long_Float'Last;
      D : Long_Float;
   begin
      for Id in Policy.Id_Range loop
         D := Field_Dist (Candidate, Policy.Table (Id));
         if D < Best_Dist then
            Best_Dist := D;
            Best_Id := Id;
         end if;
      end loop;
      Distance := Best_Dist;
      return Best_Id;
   end Find_Nearest;

   function Synthesize_Candidate (F : Features) return Synth_Result is
      P      : constant Lang.VM.Gc_Policy.Params := Synthesize_From_Features (F);
      Dist   : Long_Float;
      Nearest : Policy.Id_Range;
   begin
      Nearest := Find_Nearest (P, Dist);
      return (Id       => Nearest,
              Params   => P,
              Distance => Dist,
              Novel    => Dist > Synth_Distance_Threshold);
   end Synthesize_Candidate;

end Lang.VM.Vertumnus.Synthesis;
