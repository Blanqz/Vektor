with Ada.Numerics.Long_Elementary_Functions;

package body Lang.VM.Vertumnus.Observation is

   use Ada.Numerics.Long_Elementary_Functions;
   use type Interfaces.Unsigned_64;

   function Sample_Var (Sum, Sq : Long_Float; N : Natural) return Long_Float is
   begin
      if N < 2 then
         return 0.0;
      end if;
      return Long_Float'Max (0.0, (Sq - Sum * Sum / Long_Float (N)) / Long_Float (N - 1));
   end Sample_Var;

   procedure Reset (A : out Accumulator) is
   begin
      A := (others => <>);
   end Reset;

   procedure Add (A : in out Accumulator; S : Lang.VM.Gc_Policy.Pass_Sample; In_Transition : Boolean) is
      In_Use   : constant Natural := S.In_Use_After;
      Cap      : constant Natural := S.Capacity;
      Survival : Long_Float;
      Refs_Per : Long_Float;
      Bytes    : constant Long_Float := Long_Float (S.Alloc_Bytes);
   begin
      A.N := A.N + 1;
      if S.Major then
         A.Majors := A.Majors + 1;
      end if;
      A.Has_Transition := A.Has_Transition or else In_Transition;
      A.Allocs := A.Allocs + S.Allocs;
      A.Alloc_Bytes := A.Alloc_Bytes + S.Alloc_Bytes;
      A.Seen := A.Seen + S.Young_Seen;
      A.Survived := A.Survived + S.Young_Survived;
      A.Promoted := A.Promoted + S.Promoted;
      A.Freed_Bytes := A.Freed_Bytes + S.Freed_Bytes;
      A.Pause_Sum := A.Pause_Sum + S.Pause_Ns;
      if S.Pause_Ns > A.Pause_Max then
         A.Pause_Max := S.Pause_Ns;
      end if;
      A.Mark_Sum := A.Mark_Sum + S.Mark_Ns;
      A.Objs := A.Objs + S.Objects_Scanned;
      A.Refs := A.Refs + S.Refs_Scanned;
      A.Remembered_Sum := A.Remembered_Sum + S.Remembered_Scanned;
      A.Violations := A.Violations + S.Violations;

      if Cap > 0 then
         A.Frag_Sum := A.Frag_Sum + Long_Float (Cap - Natural'Min (Cap, In_Use)) / Long_Float (Cap);
      end if;
      A.Pressure_Sum := A.Pressure_Sum + Long_Float (Cap);

      if S.Live_At_Major > 0 then
         A.Over_Sum := A.Over_Sum + Long_Float'Max (0.0, Long_Float (In_Use) / Long_Float (S.Live_At_Major) - 1.0);
      end if;

      if In_Use > 0 then
         A.Float_Sum := A.Float_Sum + Long_Float (S.Floating) / Long_Float (In_Use);
      end if;

      if S.Young_Seen > 0 then
         Survival := Long_Float (S.Young_Survived) / Long_Float (S.Young_Seen);
      A.Surv_N := A.Surv_N + 1;
      A.Surv_Sum := A.Surv_Sum + Survival;
      A.Surv_Sq := A.Surv_Sq + Survival * Survival;
      if S.Region_Count_Used > 0 then
         A.Region_Surv_Sum := A.Region_Surv_Sum + S.Region_Survival_Rate;
         A.Region_Surv_N := A.Region_Surv_N + S.Region_Count_Used;
      end if;
      end if;
      if S.Objects_Scanned > 0 then
         Refs_Per := Long_Float (S.Refs_Scanned) / Long_Float (S.Objects_Scanned);
         A.Ref_N := A.Ref_N + 1;
         A.Ref_Sum := A.Ref_Sum + Refs_Per;
         A.Ref_Sq := A.Ref_Sq + Refs_Per * Refs_Per;
      end if;
      A.Bytes_Sum := A.Bytes_Sum + Bytes;
      A.Bytes_Sq := A.Bytes_Sq + Bytes * Bytes;
   end Add;

   function Passes (A : Accumulator) return Natural is (A.N);

   function Close (A : Accumulator; Wall_Ns : Interfaces.Unsigned_64; Threads : Positive;
                   Max_Memory : Natural) return Summary
   is
      use type Interfaces.Unsigned_64;
      N      : constant Long_Float := Long_Float (Natural'Max (1, A.N));
      Wall_S : Long_Float := Long_Float (Wall_Ns) / 1.0E9;
      Pause_Ms_Sum : constant Long_Float := Long_Float (A.Pause_Sum) / 1.0E6;
      Util : Long_Float;
      Result : Summary;
   begin
      if Wall_S <= 0.0 then
         Wall_S := 1.0E-9;
      end if;

      Result.Passes := A.N;
      Result.Majors := A.Majors;
      Result.Wall_Ns := Wall_Ns;
      Result.Transition_Window := A.Has_Transition;
      Result.Violations := A.Violations;

      Result.Alloc_Rate := Long_Float (A.Alloc_Bytes) / Wall_S;
      Result.Alloc_Per_Pass := A.Bytes_Sum / N;
      Result.Alloc_Var := Sample_Var (A.Bytes_Sum, A.Bytes_Sq, A.N);
      Result.Promotion_Rate := Long_Float (A.Promoted) * Long_Float (Lang.VM.Gc_Policy.Obj_Bytes) / Wall_S;

       if A.Surv_N > 0 then
          Result.Survival := A.Surv_Sum / Long_Float (A.Surv_N);
       end if;
       Result.Survival_Var := Sample_Var (A.Surv_Sum, A.Surv_Sq, A.Surv_N);
       Result.N_Survival := A.Surv_N;

       if A.Region_Surv_N > 0 then
          Result.Region_Survival := A.Region_Surv_Sum / Long_Float (A.Region_Surv_N);
       end if;

      if A.Ref_N > 0 then
         Result.Ref_Density := A.Ref_Sum / Long_Float (A.Ref_N);
      end if;
      Result.Ref_Var := Sample_Var (A.Ref_Sum, A.Ref_Sq, A.Ref_N);

      Result.Fragmentation := A.Frag_Sum / N;
      if Max_Memory > 0 then
         Result.Memory_Pressure := (A.Pressure_Sum / N) / Long_Float (Max_Memory);
      end if;

      Result.Pause_Max_Ms := Long_Float (A.Pause_Max) / 1.0E6;
      Result.Pause_Mean_Ms := Pause_Ms_Sum / N;
      Result.Mark_Mean_Ms := Long_Float (A.Mark_Sum) / 1.0E6 / N;

      Util := 1.0 - Long_Float (A.Pause_Sum) / (Wall_S * 1.0E9 * Long_Float (Threads));
      Result.Mutator_Util := Long_Float'Max (0.0, Long_Float'Min (1.0, Util));

      if A.Pause_Sum > 0 then
         Result.Reclaim_Eff := Long_Float (A.Freed_Bytes) / Pause_Ms_Sum;
      end if;
      Result.Floating_Ratio := A.Float_Sum / N;

      Result.J_Terms.T_App := (if A.Allocs > 0 then Long_Float (A.Remembered_Sum) / Long_Float (A.Allocs) else 0.0);
      Result.J_Terms.T_GC := (if A.Allocs > 0 then Long_Float (A.Pause_Sum) / Long_Float (A.Allocs) else 0.0);
      Result.J_Terms.L_Pause_Ms := Result.Pause_Max_Ms;
      Result.J_Terms.M_Over := A.Over_Sum / N;
      Result.J_Terms.F_Frag := Result.Fragmentation;
      Result.J_Terms.Util := Result.Mutator_Util;
      declare
         Conf : Long_Float := 0.0;
      begin
         if A.N > 0 then
            Conf := Long_Float'Min (1.0, Long_Float (A.N) / 16.0);   
            if A.Surv_N > 1 then
               Conf := Conf * (1.0 - Long_Float'Min (0.5, A.Surv_Sq / Long_Float (A.Surv_N)));
            end if;
            if A.Ref_N > 1 then
               Conf := Conf * (1.0 - Long_Float'Min (0.5, A.Ref_Sq / Long_Float (A.Ref_N)));
            end if;
         end if;
         Result.Confidence := Long_Float'Max (0.0, Long_Float'Min (1.0, Conf));
      end;
      return Result;
   end Close;

   function Phase_Changed (Prev, Cur : Summary) return Boolean is
      -- a change is considered significant when the difference exceeds three standard
      -- errors and ten percent of the larger value (plus a small floor)
      function Shifted (A, VA : Long_Float; NA : Natural;
                        B, VB : Long_Float; NB : Natural) return Boolean
      is
         Diff : constant Long_Float := abs (A - B);
         Rel  : constant Long_Float := 0.10 * Long_Float'Max (abs A, abs B) + 0.01;
         SE2  : constant Long_Float :=
           (if NA > 0 then VA / Long_Float (NA) else 0.0)
           + (if NB > 0 then VB / Long_Float (NB) else 0.0);
      begin
         if Diff <= Rel then
            return False;
         end if;
         if SE2 <= 0.0 then
            return True;
         end if;
         return Diff / Sqrt (SE2) > 3.0;
      end Shifted;
   begin
      if Prev.N_Survival > 0 and then Cur.N_Survival > 0
        and then Shifted (Prev.Survival, Prev.Survival_Var, Prev.N_Survival,
                          Cur.Survival, Cur.Survival_Var, Cur.N_Survival)
      then
         return True;
      end if;
      if Prev.Passes > 0 and then Cur.Passes > 0
        and then Shifted (Prev.Ref_Density, Prev.Ref_Var, Prev.Passes,
                          Cur.Ref_Density, Cur.Ref_Var, Cur.Passes)
      then
         return True;
      end if;
      return Prev.Passes > 0 and then Cur.Passes > 0
        and then Shifted (Prev.Alloc_Per_Pass, Prev.Alloc_Var, Prev.Passes,
                          Cur.Alloc_Per_Pass, Cur.Alloc_Var, Cur.Passes);
   end Phase_Changed;

end Lang.VM.Vertumnus.Observation;
