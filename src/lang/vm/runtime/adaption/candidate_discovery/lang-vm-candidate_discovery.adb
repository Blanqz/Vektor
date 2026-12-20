with Ada.Numerics.Long_Elementary_Functions;

package body Lang.VM.Candidate_Discovery is

   use Ada.Numerics.Long_Elementary_Functions;

   Min_Samples      : constant Natural := 10;
   Confidence_Threshold : constant Long_Float := 0.75;
   Decay_Half_Life  : constant Long_Float := 60.0;
   Cooldown_Seconds : constant Long_Float := 30.0;

   function Decay (Value : Long_Float; Age : Long_Float) return Long_Float is
      Lambda : constant Long_Float := 0.6931471805599453 / Decay_Half_Life;
   begin
      if Age <= 0.0 then return Value; end if;
      return Value * Exp (-Lambda * Age);
   end Decay;

   function Create_Table return Candidate_Table is
      T : Candidate_Table;
   begin
      for I in Candidate_Entry loop
         T.Entries (I).Id := Candidate_Id (I);
      end loop;
      T.Next_Id := Candidate_Id'First;
      return T;
   end Create_Table;

   function Find_Open (Table : Candidate_Table; Kind : Candidate_Kind;
                       Func : Natural; Callsite : Natural;
                       Found : out Boolean) return Candidate_Id is
   begin
      Found := False;
      for I in Candidate_Id'Range loop
         if Table.Entries (I).Status = Open and then
           Table.Entries (I).Kind = Kind and then
           Table.Entries (I).Target_Func = Func and then
           Table.Entries (I).Target_Callsite = Callsite then
            Found := True;
            return I;
         end if;
      end loop;
      return Candidate_Id'First;
   end Find_Open;

   procedure Register_Candidate (Table    : in out Candidate_Table;
                                 Kind     : Candidate_Kind;
                                 Func     : Natural;
                                 Callsite : Natural := 0) is
      Id  : Candidate_Id;
      Fnd : Boolean;
   begin
      Id := Find_Open (Table, Kind, Func, Callsite, Fnd);
      if Fnd then return; end if;
      if Table.Next_Id >= Max_Candidates then return; end if;
      Id := Table.Next_Id;
      Table.Next_Id := Candidate_Id'Succ (Table.Next_Id);
      Table.Entries (Id).Id             := Id;
      Table.Entries (Id).Kind           := Kind;
      Table.Entries (Id).Target_Func    := Func;
      Table.Entries (Id).Target_Callsite:= Callsite;
      Table.Entries (Id).Status         := Open;
      Table.Entries (Id).Sample_Count   := 0;
      Table.Entries (Id).Confidence     := 0.0;
      Table.Entries (Id).Expected_Savings := 0.0;
      Table.Entries (Id).Compile_Cost   := 0.0;
      Table.Entries (Id).Guard_Cost     := 0.0;
      Table.Entries (Id).Last_Seen_Ns   := 0.0;
      Table.Entries (Id).Cooldown_Until := 0.0;
   end Register_Candidate;

   function Candidate_For (Table   : Candidate_Table;
                           Kind    : Candidate_Kind;
                           Func    : Natural;
                           Callsite: Natural := 0)
                           return Candidate_Id is
      Fnd : Boolean;
   begin
      return Find_Open (Table, Kind, Func, Callsite, Fnd);
   end Candidate_For;

   procedure Observe_Argument (Table : in out Candidate_Table;
                               Id    : Candidate_Id;
                               Tag   : Interfaces.Unsigned_64;
                               Now   : Long_Float) is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      if E.Status /= Open then return; end if;
      if Now < E.Cooldown_Until then return; end if;
      E.Sample_Count := E.Sample_Count + 1;
      E.Last_Seen_Ns := Now;
      E.Arg_Tag_Counts := Tag;
      E.Confidence := Decay (E.Confidence, Now - E.Last_Seen_Ns) + 0.1;
      if E.Confidence > 1.0 then E.Confidence := 1.0; end if;
   end Observe_Argument;

   procedure Observe_CallTarget (Table : in out Candidate_Table;
                                 Id    : Candidate_Id;
                                 Target: Interfaces.Unsigned_64;
                                 Now   : Long_Float) is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      if E.Status /= Open then return; end if;
      if Now < E.Cooldown_Until then return; end if;
      E.Sample_Count := E.Sample_Count + 1;
      E.Last_Seen_Ns := Now;
      E.Call_Target := Target;
      E.Confidence := Decay (E.Confidence, Now - E.Last_Seen_Ns) + 0.1;
      if E.Confidence > 1.0 then E.Confidence := 1.0; end if;
   end Observe_CallTarget;

   procedure Observe_Loop (Table : in out Candidate_Table;
                           Id    : Candidate_Id;
                           Iterations : Natural;
                           Now   : Long_Float) is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      if E.Status /= Open then return; end if;
      if Now < E.Cooldown_Until then return; end if;
      E.Sample_Count := E.Sample_Count + 1;
      E.Last_Seen_Ns := Now;
      E.Loop_Iters := Iterations;
      E.Confidence := Decay (E.Confidence, Now - E.Last_Seen_Ns) + 0.1;
      if E.Confidence > 1.0 then E.Confidence := 1.0; end if;
   end Observe_Loop;

   procedure Observe_Constant (Table : in out Candidate_Table;
                               Id    : Candidate_Id;
                               Value : Interfaces.Unsigned_64;
                               Now   : Long_Float) is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      if E.Status /= Open then return; end if;
      if Now < E.Cooldown_Until then return; end if;
      E.Sample_Count := E.Sample_Count + 1;
      E.Last_Seen_Ns := Now;
      E.Const_Value := Value;
      E.Confidence := Decay (E.Confidence, Now - E.Last_Seen_Ns) + 0.1;
      if E.Confidence > 1.0 then E.Confidence := 1.0; end if;
   end Observe_Constant;

   function Confidence (Table : Candidate_Table; Id : Candidate_Id)
                        return Long_Float is
   begin
      return Table.Entries (Id).Confidence;
   end Confidence;

   function Estimate_Benefit (Table : Candidate_Table; Id : Candidate_Id)
                              return Long_Float is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      return E.Confidence * 10.0;
   end Estimate_Benefit;

   function Estimate_Cost (Table : Candidate_Table; Id : Candidate_Id)
                           return Long_Float is
   begin
      return 1.0;
   end Estimate_Cost;

   function Is_Ready (Table : Candidate_Table; Id : Candidate_Id;
                      Now : Long_Float) return Boolean is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      if E.Status /= Open then return False; end if;
      if Now < E.Cooldown_Until then return False; end if;
      if E.Sample_Count < Min_Samples then return False; end if;
      if E.Confidence < Confidence_Threshold then return False; end if;
      return True;
   end Is_Ready;

   function Rank_Candidates (Table : Candidate_Table;
                             Out_Ids   : out Candidate_Id;
                             Max_Out   : Natural) return Natural is
      Count : Natural := 0;
   begin
      for I in Candidate_Id'Range loop
         if Count >= Max_Out then exit; end if;
         if Is_Ready (Table, I, 0.0) then
            Out_Ids (Count) := I;
            Count := Count + 1;
         end if;
      end loop;
      return Count;
   end Rank_Candidates;

   procedure Mark_Rejected (Table     : in out Candidate_Table;
                            Id        : Candidate_Id;
                            Reason    : Rejection_Reason) is
      E : Candidate_Entry renames Table.Entries (Id);
   begin
      E.Status := Rejected;
      E.Cooldown_Until := 0.0;
   end Mark_Rejected;

   function Rejection_Reason_Of (Table : Candidate_Table; Id : Candidate_Id)
                                 return Rejection_Reason is
   begin
      return Unstable_Types;
   end Rejection_Reason_Of;

   function Cooldown_Remaining (Table : Candidate_Table; Id : Candidate_Id;
                                Now : Long_Float) return Long_Float is
   begin
      if Table.Entries (Id).Cooldown_Until > Now then
         return Table.Entries (Id).Cooldown_Until - Now;
      end if;
      return 0.0;
   end Cooldown_Remaining;

   function Candidate_Count (Table : Candidate_Table) return Natural is
   begin
      return Natural (Table.Next_Id - Candidate_Id'First);
   end Candidate_Count;

end Lang.VM.Candidate_Discovery;
