with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Observation; use Lang.VM.Observation;

package body Lang.VM.Allocation_Site is

   use Interfaces;

   function Register_Site (Site_Id : Natural) return Boolean is
   begin
      if Site_Id = 0 then
         return False;
      end if;
       
      for I in 1 .. Site_Top loop
         if Sites (I).Site_Id = Site_Id then
            return True;
         end if;
      end loop;
      if Site_Top >= Max_Sites then
         return False;
      end if;
      Site_Top := Site_Top + 1;
      Sites (Site_Top) := (others => <>);
      Sites (Site_Top).Site_Id := Site_Id;
      Sites (Site_Top).Class := Sc_Unknown;
      Sites (Site_Top).Confirmed := False;
      return True;
   end Register_Site;

   procedure Note_Allocation (Site_Id : Natural; Size : Natural;
                              Worker : Positive := 1;
                              Escaped : Boolean := False;
                              Latency_Ns : Nanoseconds := 0) is
      Found : Boolean := False;
      I     : Natural := 0;
   begin
      for J in 1 .. Site_Top loop
         if Sites (J).Site_Id = Site_Id then
            Found := True;
            I := J;
            exit;
         end if;
      end loop;
      if not Found then
         if not Register_Site (Site_Id) then
            return;
         end if;
         I := Site_Top;
      end if;
      Sites (I).Alloc_Count := Sites (I).Alloc_Count + 1;
      Sites (I).Alloc_Bytes := Sites (I).Alloc_Bytes + Size;
      if Size > Sites (I).Max_Size then
         Sites (I).Max_Size := Size;
      end if;
      Sites (I).Avg_Size :=
        (Sites (I).Avg_Size * (Sites (I).Alloc_Count - 1) + Size)
          / Sites (I).Alloc_Count;
      if Escaped then
         Sites (I).Escape_Rate :=
           (Sites (I).Escape_Rate * Long_Float (Sites (I).Alloc_Count - 1) + 1.0)
             / Long_Float (Sites (I).Alloc_Count);
      else
         Sites (I).Escape_Rate :=
           (Sites (I).Escape_Rate * Long_Float (Sites (I).Alloc_Count - 1))
             / Long_Float (Sites (I).Alloc_Count);
      end if;
      Sites (I).Last_Seen_Ns := Now;
      if Latency_Ns > 0 then
          declare
             Prev : constant Long_Float := Long_Float (Sites (I).Alloc_Latency_Ns);
             Cnt  : constant Long_Float := Long_Float (Sites (I).Alloc_Count - 1);
             New_Val : constant Long_Float := Long_Float (Latency_Ns);
          begin
             Sites (I).Alloc_Latency_Ns := Nanoseconds (Long_Float'Rounding
               ((Prev * Cnt + New_Val) / Long_Float (Sites (I).Alloc_Count)));
          end;
      end if;
      Record_Allocation (Worker, Size);
   end Note_Allocation;

   procedure Record_Fragmentation (Site_Id : Natural; Ratio : Long_Float) is
      Found : Boolean := False;
      I     : Natural := 0;
   begin
      for J in 1 .. Site_Top loop
         if Sites (J).Site_Id = Site_Id then
            Found := True;
            I := J;
            exit;
         end if;
      end loop;
      if not Found then
         return;
      end if;
      Sites (I).Fragmentation := Ratio;
   end Record_Fragmentation;

   procedure Record_Resident (Site_Id : Natural; Bytes : Natural) is
      Found : Boolean := False;
      I     : Natural := 0;
   begin
      for J in 1 .. Site_Top loop
         if Sites (J).Site_Id = Site_Id then
            Found := True;
            I := J;
            exit;
         end if;
      end loop;
      if not Found then
         return;
      end if;
      Sites (I).Resident_Bytes := Bytes;
   end Record_Resident;

   procedure Note_Survival (Site_Id : Natural; Survived : Boolean) is
      Found : Boolean := False;
      I     : Natural := 0;
   begin
      for J in 1 .. Site_Top loop
         if Sites (J).Site_Id = Site_Id then
            Found := True;
            I := J;
            exit;
         end if;
      end loop;
      if not Found then
         return;
      end if;
      if Survived then
         Sites (I).Survival_Rate :=
           (Sites (I).Survival_Rate * Long_Float (Sites (I).Alloc_Count) + 1.0)
             / Long_Float (Sites (I).Alloc_Count + 1);
      else
         Sites (I).Survival_Rate :=
           (Sites (I).Survival_Rate * Long_Float (Sites (I).Alloc_Count))
             / Long_Float (Sites (I).Alloc_Count + 1);
      end if;
   end Note_Survival;

   function Profile_Of (Site_Id : Natural; Found : out Boolean) return Site_Profile is
      Empty : constant Site_Profile := (others => <>);
   begin
      Found := False;
      for I in 1 .. Site_Top loop
         if Sites (I).Site_Id = Site_Id then
            Found := True;
            return Sites (I);
         end if;
      end loop;
      return Empty;
   end Profile_Of;

   procedure Classify_Site (Site_Id : Natural) is
      P : Site_Profile;
      F : Boolean;
   begin
      P := Profile_Of (Site_Id, F);
      if not F then
         return;
      end if;
      if P.Alloc_Count < 10 then
         Sites (P.Site_Id).Class := Sc_Unknown;
         return;
      end if;
      if P.Survival_Rate < 0.10 then
         Sites (P.Site_Id).Class := Sc_Transient;
      elsif P.Survival_Rate > 0.80 then
         Sites (P.Site_Id).Class := Sc_Persistent;
      elsif P.Escape_Rate > 0.50 then
         Sites (P.Site_Id).Class := Sc_Bursty;
      elsif P.Avg_Size > Lang.VM.Gc_Policy.Large_Buffer_Threshold then
         Sites (P.Site_Id).Class := Sc_Large;
      else
         Sites (P.Site_Id).Class := Sc_Unknown;
      end if;
      Sites (P.Site_Id).Lifetime_Conf :=
        Long_Float (P.Alloc_Count) / Long_Float (P.Alloc_Count + 100);
      if Sites (P.Site_Id).Lifetime_Conf > 0.9 then
         Sites (P.Site_Id).Confirmed := True;
      end if;
   end Classify_Site;

   function Region_For_Site (Site_Id : Natural) return Natural is
      P : Site_Profile;
      F : Boolean;
   begin
      P := Profile_Of (Site_Id, F);
      if not F then
         return 0;
      end if;
      case P.Class is
         when Sc_Transient =>
            return 1; -- transient arena
         when Sc_Persistent =>
            return 2; -- persistent arena
         when Sc_Large =>
            return 4; -- array arena
         when Sc_Bursty =>
            return 3; -- locality arena
         when Sc_Unknown =>
            return 0; -- general allocator
      end case;
      return 0;
   end Region_For_Site;

    procedure Confirm_Site (Site_Id : Natural) is
   begin
      for I in 1 .. Site_Top loop
         if Sites (I).Site_Id = Site_Id then
            Sites (I).Confirmed := True;
            case Sites (I).Class is
               when Sc_Transient =>
                  Sites (I).Region_Hint := 1; 
               when Sc_Persistent =>
                  Sites (I).Region_Hint := 2; 
               when Sc_Large =>
                  Sites (I).Region_Hint := 4; 
               when Sc_Bursty =>
                  Sites (I).Region_Hint := 3; 
               when Sc_Unknown =>
                  Sites (I).Region_Hint := 0; 
            end case;
            exit;
         end if;
      end loop;
   end Confirm_Site;

   procedure Compute_Region_Hints is
   begin
      for I in 1 .. Site_Top loop
         if Sites (I).Confirmed then
            case Sites (I).Class is
               when Sc_Transient =>
                  Sites (I).Region_Hint := 1;
               when Sc_Persistent =>
                  Sites (I).Region_Hint := 2;
               when Sc_Large =>
                  Sites (I).Region_Hint := 4;
               when Sc_Bursty =>
                  Sites (I).Region_Hint := 3;
               when Sc_Unknown =>
                  Sites (I).Region_Hint := 0;
            end case;
         end if;
      end loop;
   end Compute_Region_Hints;

   function Site_Count return Natural is
   begin
      return Site_Top;
   end Site_Count;

   function Report return String is
   begin
      return "allocation_sites: registered=" & Natural'Image (Site_Top);
   end Report;

end Lang.VM.Allocation_Site;
