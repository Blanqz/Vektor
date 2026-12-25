with Ada.Real_Time;
with Interfaces;
with Lang.VM.Transformation;

package body Lang.VM.Execution_Strategy is

   use Lang.VM.Transformation;

   Enabled_Flag : Boolean := False;

   Max_Paths : constant := 256;
   type Hot_Path_Array is array (1 .. Max_Paths) of Hot_Path;
   Paths      : Hot_Path_Array := (others => <>);
   Path_Count : Natural := 0;

   type Inline_Table is array (1 .. 512) of Inline_Site;
   Inlinings : Inline_Table := (others => <>);
   Inline_Count : Natural := 0;

   type Call_Target_Table is array (1 .. 512) of Call_Target_Spec;
   Targets : Call_Target_Table := (others => <>);
   Target_Count : Natural := 0;

   The_Cost_Model : Arch_Cost_Model;

   type Legality_Table is array (1 .. 256) of Loop_Legality;
   Legalities : Legality_Table := (others => <>);
   Legal_Count  : Natural := 0;

   type Osr_Table is array (1 .. 128) of Osr_Entry;
   Osrs      : Osr_Table := (others => <>);
   Osr_Count : Natural := 0;

   Results : Policy_Comparison;

   The_Size_Budget : Size_Budget := (Max_Code_Bytes => 16_000_000,
                                     Max_Icache_Bytes => 32_768,
                                     others => 0);

   procedure Enable is
   begin
      Enabled_Flag := True;
   end Enable;

   procedure Disable is
   begin
      Enabled_Flag := False;
   end Disable;

   function Enabled return Boolean is
   begin
      return Enabled_Flag;
   end Enabled;

   function Discover_Hot_Paths (Max_Paths : Positive := 16)
                                return Hot_Path_Table is
      Result : Hot_Path_Table (1 .. Max_Paths);
      Count  : Natural := 0;
      Empty  : constant Hot_Path := (Kind => HP_Branch, Func_Id => 0, Block_Id => 0,
                                     Call_Site => 0, Target => 0, Hit_Count => 0,
                                     Last_Hit => 0, Threshold => 1000, Active => False,
                                     Backedges => 0);
   begin
      for I in 1 .. Path_Count loop
         if Count >= Max_Paths then
            exit;
         end if;
         if Paths (I).Hit_Count >= Paths (I).Threshold then
            Count := Count + 1;
            Result (Count) := Paths (I);
         end if;
      end loop;
      if Count = 0 then
         return (1 => Empty);
      end if;
      return Result (1 .. Count);
   end Discover_Hot_Paths;

   procedure Record_Hit (Kind : Hot_Path_Kind; Func_Id : Natural;
                         Block_Id : Natural := 0; Call_Site : Natural := 0;
                         Target : Natural := 0) is
   begin
      if not Enabled_Flag then
         return;
      end if;
      declare
         Found : Boolean := False;
         I     : Natural := 0;
      begin
         for J in 1 .. Path_Count loop
            if Paths (J).Kind = Kind and then Paths (J).Func_Id = Func_Id
              and then Paths (J).Block_Id = Block_Id
              and then Paths (J).Call_Site = Call_Site
              and then Paths (J).Target = Target then
               Found := True;
               I := J;
               exit;
            end if;
         end loop;
         if not Found then
            if Path_Count >= Max_Paths then
               return;
            end if;
            Path_Count := Path_Count + 1;
            I := Path_Count;
            Paths (I) := (Kind => Kind, Func_Id => Func_Id, Block_Id => Block_Id,
                          Call_Site => Call_Site, Target => Target,
                          Hit_Count => 0, Last_Hit => 0, Threshold => 1000,
                          Active => False, Backedges => 0);
         end if;
         Paths (I).Hit_Count := Paths (I).Hit_Count + 1;
      end;
   end Record_Hit;

   function Candidate_Inlining (Func_Id : Natural; Call_Site : Natural)
                                return Inline_Kind is
   begin
      for I in 1 .. Inline_Count loop
         if Inlinings (I).Func_Id = Func_Id and then Inlinings (I).Call_Site = Call_Site then
            return Inlinings (I).Kind;
         end if;
      end loop;
      return IK_None;
   end Candidate_Inlining;

   function Candidate_Call_Target (Call_Site : Natural) return Natural is
   begin
      for I in 1 .. Target_Count loop
         if Targets (I).Call_Site = Call_Site then
            return Targets (I).Target;
         end if;
      end loop;
      return 0;
   end Candidate_Call_Target;

   procedure Register_Inlining (Site : Inline_Site) is
   begin
      if not Enabled_Flag then
         return;
      end if;
      if Inline_Count >= Inlinings'Length then
         return;
      end if;
      Inline_Count := Inline_Count + 1;
      Inlinings (Inline_Count) := Site;
   end Register_Inlining;

   procedure Register_Call_Target (Spec : Call_Target_Spec) is
   begin
      if not Enabled_Flag then
         return;
      end if;
      if Target_Count >= Targets'Length then
         return;
      end if;
       Target_Count := Target_Count + 1;
       Targets (Target_Count) := Spec;
    end Register_Call_Target;

   function Inlining_Accepted (Added_Bytes : Natural) return Boolean is
   begin
      return Code_Growth_Acceptable (Added_Bytes);
   end Inlining_Accepted;

   procedure Apply_Inlining (Func_Id : Natural; Call_Site : Natural; Callee : Natural;
                             Added_Bytes : Natural) is
      Found : Boolean := False;
      I     : Natural := 0;
   begin
      if not Enabled_Flag then
         return;
      end if;
      if not Inlining_Accepted (Added_Bytes) then
         return;
      end if;
      for J in 1 .. Inline_Count loop
         if Inlinings (J).Func_Id = Func_Id and then
           Inlinings (J).Call_Site = Call_Site then
          Found := True;
          I := J;
          exit;
         end if;
      end loop;
      if not Found then
         if Inline_Count >= Inlinings'Length then
            return;
         end if;
         Inline_Count := Inline_Count + 1;
         I := Inline_Count;
         Inlinings (I) := (Func_Id => Func_Id, Call_Site => Call_Site,
                           Callee => Callee, Kind => IK_Always,
                           Guard_Tag => 0, Inlined => False,
                           Deopt_Reconstructible => True, Added_Bytes => 0);
      end if;
      Inlinings (I).Inlined := True;
      Inlinings (I).Added_Bytes := Added_Bytes;
      Record_Code_Growth (Added_Bytes);
   end Apply_Inlining;

   function Inlined_Site (Func_Id : Natural; Call_Site : Natural) return Boolean is
   begin
      for I in 1 .. Inline_Count loop
         if Inlinings (I).Func_Id = Func_Id and then
           Inlinings (I).Call_Site = Call_Site and then
           Inlinings (I).Inlined then
          return True;
         end if;
      end loop;
      return False;
   end Inlined_Site;

   function Inlining_Count return Natural is
   begin
      return Inline_Count;
   end Inlining_Count;

   function Inlined_Code_Bytes return Natural is
      Total : Natural := 0;
   begin
      for I in 1 .. Inline_Count loop
         if Inlinings (I).Inlined then
            Total := Total + Inlinings (I).Added_Bytes;
         end if;
      end loop;
      return Total;
   end Inlined_Code_Bytes;

   procedure Set_Cost_Model (Model : Arch_Cost_Model) is
   begin
      The_Cost_Model := Model;
   end Set_Cost_Model;

   function Cost_Model return Arch_Cost_Model is
   begin
      return The_Cost_Model;
   end Cost_Model;

   procedure Record_Branch (Func_Id : Natural; Block_Id : Natural;
                            Taken : Boolean) is
   begin
      Record_Hit (HP_Branch, Func_Id, Block_Id);
   end Record_Branch;

   function Layout_Decisions (Max_Funcs : Positive := 64)
                              return Layout_Decision_Array is
      Result : Layout_Decision_Array (1 .. Max_Funcs);
      Count  : Natural := 0;
      Empty  : constant Layout_Decision := (Func_Id => 0, Block_Order => 0,
                                            Hot_Block => False, Cold_Block => False);
   begin
      for I in 1 .. Path_Count loop
         if Count >= Max_Funcs then
            exit;
         end if;
         if Paths (I).Kind = HP_Branch and then Paths (I).Hit_Count >= Paths (I).Threshold then
            Count := Count + 1;
            Result (Count) := (Func_Id => Paths (I).Func_Id,
                               Block_Order => 0,
                               Hot_Block => Paths (I).Hit_Count >= 2 * Paths (I).Threshold,
                               Cold_Block => False);
         end if;
      end loop;
      if Count = 0 then
         return (1 => Empty);
      end if;
      return Result (1 .. Count);
   end Layout_Decisions;

   function Check_Loop_Legality (Func_Id : Natural; Loop_Id : Natural;
                                 Kind : Loop_Transform_Kind)
                                 return Loop_Legality is
      L : Loop_Legality := (Func_Id => Func_Id, Loop_Id => Loop_Id, Kind => Kind,
                            Semantics_Preserved => False, Overflow_Safe => False,
                            Exceptions_Safe => False, Memory_Order_Safe => False,
                            Legal => False);
   begin
      return L;
   end Check_Loop_Legality;

   procedure Apply_Loop_Transform (Legality : Loop_Legality) is
   begin
      if not Legality.Legal then
         return;
      end if;
      if Legal_Count >= Legalities'Length then
         return;
      end if;
      Legal_Count := Legal_Count + 1;
      Legalities (Legal_Count) := Legality;
   end Apply_Loop_Transform;

   procedure Register_Osr_Entry (Func_Id : Natural; Loop_Id : Natural;
                                 Entry_Pc : Natural; Map : Osr_State_Map) is
   begin
      if not Enabled_Flag then
         return;
      end if;
      if Osr_Count >= Osrs'Length then
         return;
      end if;
      Osr_Count := Osr_Count + 1;
      Osrs (Osr_Count) := (Func_Id => Func_Id, Loop_Id => Loop_Id,
                           Entry_Pc => Entry_Pc, State_Map => Map,
                           Active => Map.Valid, Hits => 0);
   end Register_Osr_Entry;

   function Find_Osr_Entry (Func_Id : Natural; Loop_Id : Natural;
                            Found : out Boolean) return Osr_Entry is
   begin
      Found := False;
      for I in 1 .. Osr_Count loop
         if Osrs (I).Func_Id = Func_Id and then Osrs (I).Loop_Id = Loop_Id then
            Found := True;
            return Osrs (I);
         end if;
      end loop;
       return (Func_Id => 0, Loop_Id => 0, Entry_Pc => 0,
               State_Map => (others => <>), Active => False, Hits => 0);
   end Find_Osr_Entry;

   procedure Invalidate_Assumption (Tag : Unsigned_64) is
   begin
      Lang.VM.Transformation.Invalidate_By_Tag (Tag);
   end Invalidate_Assumption;

   procedure Invalidate_Transform (Transform : Transformation_Id) is
   begin
      Lang.VM.Transformation.Deactivate_Transformation (Transform);
   end Invalidate_Transform;

   procedure Record_Policy_Result (Source : Policy_Source; Applied : Boolean;
                                   Benefit_Ns : Nanoseconds; Cost_Ns : Nanoseconds) is
   begin
      Results (Source).Source := Source;
      Results (Source).Applied := Applied;
      Results (Source).Benefit_Ns := Results (Source).Benefit_Ns + Benefit_Ns;
      Results (Source).Cost_Ns := Results (Source).Cost_Ns + Cost_Ns;
   end Record_Policy_Result;

   function Comparison return Policy_Comparison is
   begin
      return Results;
   end Comparison;

   function Best_Source return Policy_Source is
      Best : Policy_Source := Static_Heuristic;
      Best_Net : Long_Float := -1.0;
   begin
      for S in Policy_Source loop
         declare
            Net : constant Long_Float :=
              Long_Float (Results (S).Benefit_Ns) -
              Long_Float (Results (S).Cost_Ns);
         begin
            if Net > Best_Net then
               Best_Net := Net;
               Best := S;
            end if;
         end;
      end loop;
      return Best;
   end Best_Source;

   procedure Set_Size_Budget (B : Size_Budget) is
   begin
      The_Size_Budget := B;
   end Set_Size_Budget;

   function Size_Budget_Of return Size_Budget is
   begin
      return The_Size_Budget;
   end Size_Budget_Of;

   function Code_Growth_Acceptable (Added_Bytes : Natural) return Boolean is
   begin
      return The_Size_Budget.Current_Code_Bytes + Natural (Added_Bytes)
             <= The_Size_Budget.Max_Code_Bytes;
   end Code_Growth_Acceptable;

   procedure Record_Code_Growth (Bytes : Natural) is
   begin
      The_Size_Budget.Current_Code_Bytes :=
        The_Size_Budget.Current_Code_Bytes + Bytes;
      The_Size_Budget.Growth_Bytes :=
        The_Size_Budget.Growth_Bytes + Bytes;
   end Record_Code_Growth;

   function Report return String is
   begin
      return "exec: enabled=" & Boolean'Image (Enabled_Flag)
        & " paths=" & Natural'Image (Path_Count)
        & " inlines=" & Natural'Image (Inline_Count)
        & " targets=" & Natural'Image (Target_Count)
        & " osr=" & Natural'Image (Osr_Count)
        & " code_bytes=" & Natural'Image (The_Size_Budget.Current_Code_Bytes);
   end Report;

end Lang.VM.Execution_Strategy;
