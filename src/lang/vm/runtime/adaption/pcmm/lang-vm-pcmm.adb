with Ada.Containers.Vectors;
with Interfaces;
with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Lang.VM.Allocation_Site; use Lang.VM.Allocation_Site;
with Lang.VM.Machine;
with Lang.VM.Region_Buffer; use Lang.VM.Region_Buffer;
with Lang.VM.Observation;

package body Lang.VM.PCMM is

   use Interfaces;

   function Now_Ns return Interfaces.Unsigned_64 is
   begin
      return 0;
   end Now_Ns;

   procedure Init_PCMM (P : Process_Access) is
   begin
      declare
         Initial : constant Natural := 64 * 1024;
         R : Natural;
      begin
         if Extent_Top = 0 then
            R := Reserve_Extent (P, Initial);
         end if;
      end;
   end Init_PCMM;

   function Reserve_Extent (P : Process_Access; Size_Bytes : Natural)
                            return Natural is
      Id : Natural;
   begin
      if Extent_Top >= Max_Extents then
         return 0;
      end if;
      Id := Next_Extent_Id;
      Next_Extent_Id := Next_Extent_Id + 1;
      Extent_Top := Extent_Top + 1;
      Extents (Extent_Top) := (Id => Id, Base_Addr => 0,
        Size_Bytes => Interfaces.Unsigned_64 (Size_Bytes),
        Committed => 0, Reserved => Interfaces.Unsigned_64 (Size_Bytes),
        Live => 0, Active => True);
      return Id;
   end Reserve_Extent;

   function Commit_Pages (P : Process_Access; Extent_Id : Natural;
                          Bytes : Natural) return Boolean is
   begin
      for I in 1 .. Extent_Top loop
         if Extents (I).Active and then Extents (I).Id = Extent_Id then
            Extents (I).Committed :=
              Extents (I).Committed + Interfaces.Unsigned_64 (Bytes);
            return True;
         end if;
      end loop;
      return False;
   end Commit_Pages;

   procedure Decommit_Extent (P : Process_Access; Extent_Id : Natural) is
   begin
      for I in 1 .. Extent_Top loop
         if Extents (I).Active and then Extents (I).Id = Extent_Id then
            if Safe_To_Decommit (P, Extent_Id) then
               Extents (I).Committed := 0;
               Extents (I).Live := 0;
            end if;
            exit;
         end if;
      end loop;
   end Decommit_Extent;

   function Expand_Reservation (P : Process_Access; Needed_Bytes : Natural)
                                return Boolean is
   begin
      if Extent_Top >= Max_Extents then
         return False;
      end if;
      declare
         Total_Reserved : Interfaces.Unsigned_64 := 0;
      begin
         for I in 1 .. Extent_Top loop
            if Extents (I).Active then
               Total_Reserved := Total_Reserved + Extents (I).Reserved;
            end if;
         end loop;
         if Interfaces.Unsigned_64 (Needed_Bytes) > Total_Reserved then
            return Reserve_Extent (P, Needed_Bytes) /= 0;
         end if;
      end;
      return True;
   end Expand_Reservation;

   procedure Contract_Reservation (P : Process_Access) is
   begin
      for I in 1 .. Extent_Top loop
         if Extents (I).Active then
            declare
               Util : constant Long_Float :=
                 Long_Float (Extents (I).Live) /
                 Long_Float (Natural (Extents (I).Committed));
            begin
               if Util < 0.30 then
                  Decommit_Extent (P, Extents (I).Id);
               end if;
            end;
         end if;
      end loop;
   end Contract_Reservation;

   procedure Analyze_Allocation_Sites (P : Process_Access) is
   begin
      for I in 1 .. Allocation_Site.Site_Count loop
         declare
            Found : Boolean;
            Prof  : constant Allocation_Site.Site_Profile :=
              Allocation_Site.Profile_Of (I, Found);
         begin
            if Found then
               null;
            end if;
         end;
      end loop;
   end Analyze_Allocation_Sites;

   function Accounting (P : Process_Access) return Memory_Accounting is
      Acc : Memory_Accounting;
   begin
      for I in 1 .. Extent_Top loop
         if Extents (I).Active then
            Acc.Reserved_Bytes := Acc.Reserved_Bytes + Extents (I).Reserved;
            Acc.Committed_Bytes := Acc.Committed_Bytes + Extents (I).Committed;
            Acc.Live_Bytes := Acc.Live_Bytes + Extents (I).Live;
         end if;
      end loop;
      return Acc;
   end Accounting;

   function Can_Allocate (P : Process_Access; Bytes : Natural) return Boolean is
   begin
      return Expand_Reservation (P, Bytes);
   end Can_Allocate;

   function Safe_To_Decommit (P : Process_Access; Extent_Id : Natural)
                              return Boolean is
      Live_Count : Natural := 0;
   begin
      for I in 1 .. P.Obj_Cap loop
         if Obj_At (P, I).In_Use then
            Live_Count := Live_Count + 1;
         end if;
      end loop;
      for I in 1 .. P.Str_Cap loop
         if Str_At (P, I).In_Use then
            Live_Count := Live_Count + 1;
         end if;
      end loop;
      for I in 1 .. P.Box_Cap loop
         if Box_At (P, I).In_Use then
            Live_Count := Live_Count + 1;
         end if;
      end loop;
      return Live_Count = 0;
   end Safe_To_Decommit;

   function Report (P : Process_Access) return String is
      Acc : Memory_Accounting := Accounting (P);
   begin
      return "pcmm: reserved=" & Interfaces.Unsigned_64'Image (Acc.Reserved_Bytes)
        & " committed=" & Interfaces.Unsigned_64'Image (Acc.Committed_Bytes)
        & " live=" & Interfaces.Unsigned_64'Image (Acc.Live_Bytes)
        & " extents=" & Natural'Image (Extent_Top);
   end Report;

   procedure Record_Strategy_Result (Result : Strategy_Result) is
   begin
      if Strategy_Top >= Max_Strategy_Results then
         return;
      end if;
      Strategy_Top := Strategy_Top + 1;
      Strategy_Results (Strategy_Top) := Result;
   end Record_Strategy_Result;

   function Compare_Strategies (P : Process_Access)
                                return Allocation_Strategy is
      Best : Allocation_Strategy := AS_Conventional;
      Best_Score : Long_Float := 0.0;
   begin
      for I in 1 .. Strategy_Top loop
         declare
            R : constant Strategy_Result := Strategy_Results (I);
            Score : Long_Float :=
              Long_Float (R.Committed_Bytes) / 1024.0 +
              R.Fragmentation * 1000.0 +
              Long_Float (R.Page_Faults) * 10.0 +
              Long_Float (R.Alloc_Latency_Ns) / 1000000.0;
         begin
            if Best_Score = 0.0 or Score < Best_Score then
               Best_Score := Score;
               Best := R.Strategy;
            end if;
         end;
      end loop;
      return Best;
   end Compare_Strategies;

   function Strategy_Report return String is
   begin
      return "strategy_comparison: results=" & Natural'Image (Strategy_Top)
        & " best=" & Allocation_Strategy'Image (Compare_Strategies (null));
   end Strategy_Report;

end Lang.VM.PCMM;