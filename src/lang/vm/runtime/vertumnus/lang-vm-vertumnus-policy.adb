with Ada.Strings;
with Ada.Strings.Fixed;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;

package body Lang.VM.Vertumnus.Policy is

   function Name (Id : Id_Range) return String is
   begin
      return Ada.Strings.Fixed.Trim (Names (Id), Ada.Strings.Right);
   end Name;

   function Profile_Name (P : Profile_Kind) return String is
   begin
      case P is
         when Prof_Throughput => return "throughput";
         when Prof_Latency => return "latency";
         when Prof_Footprint => return "footprint";
         when Prof_Balanced => return "balanced";
         when Prof_Constrained => return "constrained";
      end case;
   end Profile_Name;

    function Family (Id : Id_Range) return String is
       P : constant Lang.VM.Gc_Policy.Params := Table (Id);
    begin
       if Id = 0 then
          return "baseline";
       elsif P.Strategy = Lang.VM.Gc_Policy.Strat_Parallel then
          if P.Region_Count > 1 then
             return "parallel-regional";
          end if;
          return "parallel";
       elsif P.Strategy = Lang.VM.Gc_Policy.Strat_Concurrent then
          if P.Region_Count > 1 then
             return "concurrent-regional";
          end if;
          return "concurrent";
       elsif P.Region_Count > 1 then
          return "regional";
       elsif P.Promotion > 1 then
          return "generational";
       elsif P.Nursery_Allocs > 0 then
          return "nursery";
       else
          return "tuned";
       end if;
    end Family;

   function Weights_Of (P : Profile_Kind) return Weights is
   begin
      case P is
         when Prof_Throughput  => return (0.30, 0.40, 0.10, 0.10, 0.10);
         when Prof_Latency     => return (0.10, 0.20, 0.50, 0.10, 0.10);
         when Prof_Footprint   => return (0.10, 0.10, 0.10, 0.35, 0.35);
         when Prof_Balanced    => return (0.20, 0.20, 0.20, 0.20, 0.20);
         when Prof_Constrained => return (0.10, 0.15, 0.15, 0.40, 0.20);
      end case;
   end Weights_Of;

   function Limits_Of (P : Profile_Kind) return Limits is
   begin
      case P is
         when Prof_Throughput  => return (100.0, 4.0, 0.50);
         when Prof_Latency     => return (10.0, 2.0, 0.80);
         when Prof_Footprint   => return (50.0, 1.0, 0.60);
         when Prof_Balanced    => return (50.0, 2.5, 0.70);
         when Prof_Constrained => return (20.0, 1.0, 0.70);
      end case;
   end Limits_Of;

   function Hysteresis_Band (P : Profile_Kind) return Long_Float is
   begin
      case P is
         when Prof_Throughput  => return 0.05;
         when Prof_Latency     => return 0.10;
         when Prof_Footprint   => return 0.08;
         when Prof_Balanced    => return 0.05;
         when Prof_Constrained => return 0.15;
      end case;
   end Hysteresis_Band;

   function Required_Persistence (P : Profile_Kind) return Positive is
   begin
      case P is
         when Prof_Throughput  => return 2;
         when Prof_Latency     => return 5;
         when Prof_Footprint   => return 4;
         when Prof_Balanced    => return 3;
         when Prof_Constrained => return 6;
      end case;
   end Required_Persistence;

    function Max_Trial_Windows (P : Profile_Kind) return Positive is
    begin
       case P is
          when Prof_Throughput  => return 6;
          when Prof_Latency     => return 12;
          when Prof_Footprint   => return 10;
          when Prof_Balanced    => return 8;
          when Prof_Constrained => return 16;
       end case;
    end Max_Trial_Windows;

    function Promo_Override_Of (P : Profile_Kind) return Promo_Override is
    begin
       case P is
          when Prof_Throughput  =>
             return (Enabled => True, Survival_High => 0.75, Survival_Low => 0.35,
                     Min_Promo => 1, Max_Promo => 4);
          when Prof_Latency     =>
             return (Enabled => True, Survival_High => 0.85, Survival_Low => 0.40,
                     Min_Promo => 2, Max_Promo => 4);
          when Prof_Footprint   =>
             return (Enabled => True, Survival_High => 0.70, Survival_Low => 0.25,
                     Min_Promo => 1, Max_Promo => 3);
          when Prof_Balanced    =>
             return (Enabled => True, Survival_High => 0.80, Survival_Low => 0.30,
                     Min_Promo => 1, Max_Promo => 4);
          when Prof_Constrained =>
             return (Enabled => False, Survival_High => 0.80, Survival_Low => 0.30,
                     Min_Promo => 1, Max_Promo => 4);
       end case;
    end Promo_Override_Of;

      function Region_Class_Select_Of (P : Profile_Kind) return Region_Class_Select is
      begin
          case P is
             when Prof_Throughput  => return Rcs_Persistent;
             when Prof_Latency     => return Rcs_None;
             when Prof_Footprint   => return Rcs_Transient;
             when Prof_Balanced    => return Rcs_None;
             when Prof_Constrained => return Rcs_Transient;
          end case;
       end Region_Class_Select_Of;

   function Dimension_Preset_Of (P : Profile_Kind) return Dimension_Preset is
   begin
      case P is
         when Prof_Throughput  =>
            return (Observation => 2, Exploration => 3, Commitment => 2);
         when Prof_Latency     =>
            return (Observation => 3, Exploration => 2, Commitment => 4);   
         when Prof_Footprint   =>
            return (Observation => 1, Exploration => 2, Commitment => 3);
         when Prof_Balanced    =>
            return (Observation => 2, Exploration => 2, Commitment => 2);
         when Prof_Constrained =>
            return (Observation => 1, Exploration => 1, Commitment => 5);   
      end case;
   end Dimension_Preset_Of;

   function Default_Evidence return Profile_Evidence is
   begin
      return (Sample_Count => 0, Confidence => 0.0, Last_Observed => 0,
              Observed_Phase => 0, Decay_Rate => Default_Decay_Rate);
   end Default_Evidence;

   function Apply_Decay (E : Profile_Evidence; Elapsed_Windows : Natural) return Profile_Evidence is
      Result : Profile_Evidence := E;
   begin
      if Elapsed_Windows > 0 then
         Result.Confidence := Result.Confidence * (Result.Decay_Rate ** Elapsed_Windows);
         if Result.Confidence < 0.0 then
            Result.Confidence := 0.0;
         end if;
      end if;
      return Result;
   end Apply_Decay;

   function Update_Evidence (E : Profile_Evidence; Cur_Window : Natural; Cur_Phase : Phase_Id) return Profile_Evidence is
      Result : Profile_Evidence := E;
   begin
      Result.Sample_Count := Result.Sample_Count + 1;
      Result.Last_Observed := Cur_Window;
      Result.Observed_Phase := Cur_Phase;
      declare
         New_Conf : constant Long_Float :=
            Long_Float'Min (1.0, Long_Float (Result.Sample_Count) /
                              Long_Float (Min_Samples_For_Confidence));
      begin
         Result.Confidence := Long_Float'Max (Result.Confidence, New_Conf);
      end;
      return Result;
   end Update_Evidence;

   function Confidence_Of (E : Profile_Evidence) return Long_Float is
   begin
      return E.Confidence;
   end Confidence_Of;

   function Min_Confidence_For (P : Profile_Kind) return Long_Float is
   begin
      case P is
         when Prof_Throughput  => return 0.55;
         when Prof_Latency     => return 0.70;   
         when Prof_Footprint   => return 0.50;
         when Prof_Balanced    => return 0.60;
         when Prof_Constrained => return 0.75;   
      end case;
   end Min_Confidence_For;

end Lang.VM.Vertumnus.Policy;
