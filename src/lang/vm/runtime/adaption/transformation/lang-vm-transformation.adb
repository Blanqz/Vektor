with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Strings.Hash;
with Interfaces;

package body Lang.VM.Transformation is

   use Ada.Containers;
   use Interfaces;

   Max_Transformations : constant := 4096;
   Max_Transactions    : constant := 8192;

   type Transformation_Table is array (Transformation_Id) of Transformation_Descriptor;
   type Guard_Table is array (Guard_Id) of Guard_Record;
   type Assumption_Table is array (Assumption_Id) of Assumption_Record;
   type Dependency_Table is array (Dependency_Id) of Dependency_Record;
   type Transaction_Table is array (Transaction_Id) of Transformation_Transaction;
   type Statepoint_Table is array (Transaction_Id) of Deopt_Statepoint;
   type Local_Table is array (Local_Id) of State_Local;
   type Stack_Table is array (Stack_Id) of State_Stack_Slot;
   type Object_Table is array (Object_Id) of State_Object;

   Transformations : Transformation_Table :=
     (others => (Id => 0, Target_Function => 0, Target_Version => 0,
                 Category => Rejected, Guard_Count => 0,
                 Assumption_Count => 0, Dependency_Count => 0,
                 Expected_Benefit => 0.0, Resource_Cost => 0.0,
                 Recovery_Strategy => 0, Affected_Locals => 0,
                 Affected_Stack => 0, Active => False));
   Guards : Guard_Table :=
     (others => (Id => 0, Condition => 0, Invalidation_Tag => 0,
                 Status => Guard_Retired, Transform => 0));
   Assumptions : Assumption_Table :=
     (others => (Id => 0, Kind => 0, Value => 0, Valid => False));
   Dependencies : Dependency_Table :=
     (others => (Id => 0, Depends_On => 0, Kind => 0));
   Transactions : Transaction_Table :=
     (others => (Id => 0, Transform => 0, State => Discovering,
                 Statepoint => (Transform_Id => 0, Pc => 0, Frame_Depth => 0,
                                Local_Count => 0, Stack_Count => 0,
                                Object_Count => 0, Pending_Exception => False,
                                Reduction_Count => 0, Valid => False),
                 Guard_Snapshot => 0, Attempts => 0,
                 Last_Failure => 0, Valid => False));
   Statepoints : Statepoint_Table :=
     (others => (Transform_Id => 0, Pc => 0, Frame_Depth => 0,
                 Local_Count => 0, Stack_Count => 0,
                 Object_Count => 0, Pending_Exception => False,
                 Reduction_Count => 0, Valid => False));
   Locals : Local_Table :=
     (others => (Id => 0, Value => 0, Tag => 0));
   Stack_Slots : Stack_Table :=
     (others => (Id => 0, Value => 0, Tag => 0));
   Objects : Object_Table :=
     (others => (Id => 0, Handle => 0, Pinned => False));

   type Layout_Guard_Table is array (0 .. Max_Layout_Guards - 1)
     of Layout_Guard_Record;
   Layout_Guards : Layout_Guard_Table :=
     (others => (Id => 0, Kind => LG_Layout_Epoch, Layout_Id => 0,
                 Expected_Epoch => 0, Expected_Lid => 0,
                 Status => LG_Retired, Transform => 0));
   Next_Layout_Guard : Natural := 0;

   Next_Transform  : Transformation_Id := Transformation_Id'First;
   Next_Guard      : Guard_Id := Guard_Id'First;
   Next_Assumption : Assumption_Id := Assumption_Id'First;
   Next_Dependency : Dependency_Id := Dependency_Id'First;
   Next_Transaction: Transaction_Id := Transaction_Id'First;

         
   function Next_Transform_Id return Transformation_Id is
   begin
      declare
         Result : constant Transformation_Id := Next_Transform;
      begin
         Next_Transform := Transformation_Id'Succ (Next_Transform);
         return Result;
      end;
   end Next_Transform_Id;

   function Next_Guard_Id return Guard_Id is
   begin
      declare
         Result : constant Guard_Id := Next_Guard;
      begin
         Next_Guard := Guard_Id'Succ (Next_Guard);
         return Result;
      end;
   end Next_Guard_Id;

   function Next_Assumption_Id return Assumption_Id is
   begin
      declare
         Result : constant Assumption_Id := Next_Assumption;
      begin
         Next_Assumption := Assumption_Id'Succ (Next_Assumption);
         return Result;
      end;
   end Next_Assumption_Id;

   function Next_Dependency_Id return Dependency_Id is
   begin
      declare
         Result : constant Dependency_Id := Next_Dependency;
      begin
         Next_Dependency := Dependency_Id'Succ (Next_Dependency);
         return Result;
      end;
   end Next_Dependency_Id;

   function Next_Transaction_Id return Transaction_Id is
   begin
      declare
         Result : constant Transaction_Id := Next_Transaction;
      begin
         Next_Transaction := Transaction_Id'Succ (Next_Transaction);
         return Result;
      end;
   end Next_Transaction_Id;

   function Register_Transformation
     (Target_Function : Natural; Target_Version : Natural := 0;
      Category        : Legality_Category := Runtime_Guarded;
      Expected_Benefit: Long_Float := 0.0;
      Resource_Cost   : Long_Float := 0.0;
      Recovery_Strategy: Unsigned_64 := 0)
      return Transformation_Id is
      Id : constant Transformation_Id := Next_Transform_Id;
   begin
      Transformations (Id).Id             := Id;
      Transformations (Id).Target_Function:= Target_Function;
      Transformations (Id).Target_Version := Target_Version;
      Transformations (Id).Category       := Category;
      Transformations (Id).Guard_Count    := 0;
      Transformations (Id).Assumption_Count:= 0;
      Transformations (Id).Dependency_Count:= 0;
      Transformations (Id).Expected_Benefit := Expected_Benefit;
      Transformations (Id).Resource_Cost   := Resource_Cost;
      Transformations (Id).Recovery_Strategy := Recovery_Strategy;
      Transformations (Id).Affected_Locals := 0;
      Transformations (Id).Affected_Stack  := 0;
      Transformations (Id).Active          := True;
      return Id;
   end Register_Transformation;

         
   function Add_Guard
      (Transform : Transformation_Id; Condition : Unsigned_64;
       Invalidation_Tag : Unsigned_64 := 0) return Guard_Id is
      Id : constant Guard_Id := Next_Guard_Id;
   begin
      Guards (Id).Id             := Id;
      Guards (Id).Condition      := Condition;
      Guards (Id).Invalidation_Tag := Invalidation_Tag;
      Guards (Id).Status         := Guard_Active;
      Guards (Id).Transform      := Transform;

      Transformations (Transform).Guard_Count :=
        Transformations (Transform).Guard_Count + 1;
      return Id;
   end Add_Guard;

   function Add_Assumption
      (Transform : Transformation_Id; Kind : Unsigned_64; Value : Unsigned_64)
       return Assumption_Id is
      Id : constant Assumption_Id := Next_Assumption_Id;
   begin
      Assumptions (Id).Id     := Id;
      Assumptions (Id).Kind   := Kind;
      Assumptions (Id).Value  := Value;
      Assumptions (Id).Valid  := True;

      Transformations (Transform).Assumption_Count :=
        Transformations (Transform).Assumption_Count + 1;
      return Id;
   end Add_Assumption;

   function Add_Dependency
      (Transform : Transformation_Id; Depends_On : Transformation_Id;
       Kind : Unsigned_64 := 0) return Dependency_Id is
      Id : constant Dependency_Id := Next_Dependency_Id;
   begin
      Dependencies (Id).Id       := Id;
      Dependencies (Id).Depends_On := Depends_On;
      Dependencies (Id).Kind     := Kind;

      Transformations (Transform).Dependency_Count :=
        Transformations (Transform).Dependency_Count + 1;
      return Id;
   end Add_Dependency;

         
   function Prove_Legality (Transform : Transformation_Id)
      return Legality_Category is
      Desc : constant Transformation_Descriptor := Transformations (Transform);
      All_Proven : Boolean := True;
      Any_Guarded: Boolean := False;
   begin
      if not Desc.Active then
         return Rejected;
      end if;

      for I in Assumption_Id'Range loop
         if Assumptions (I).Valid and then
           Transformations (Transform).Assumption_Count > 0 then
            exit;
         end if;
      end loop;

      case Desc.Category is
         when Statically_Proven =>
            return Statically_Proven;
         when Runtime_Guarded =>
            if Desc.Guard_Count > 0 then
               Any_Guarded := True;
            end if;
            if Any_Guarded then
               return Runtime_Guarded;
            end if;
            return Restricted_By_Pinning;
         when Restricted_By_Pinning =>
            return Restricted_By_Pinning;
         when Rejected =>
            return Rejected;
      end case;
   end Prove_Legality;

   function Guard_Is_Valid (Guard : Guard_Id) return Boolean is
   begin
      return Guards (Guard).Status = Guard_Active;
   end Guard_Is_Valid;

   function Any_Guard_Invalid (Transform : Transformation_Id) return Boolean is
   begin
      for G in Guard_Id'Range loop
         if Guards (G).Transform = Transform and then
           Guards (G).Status /= Guard_Active then
            return True;
         end if;
      end loop;
      return False;
   end Any_Guard_Invalid;

   procedure Invalidate_Guard (Guard : Guard_Id) is
   begin
      Guards (Guard).Status := Guard_Invalid;
   end Invalidate_Guard;

   function Add_Layout_Guard
     (Transform : Transformation_Id; Kind : Layout_Guard_Kind;
      Layout_Id : Natural; Expected_Epoch : Natural := 0;
      Expected_Lid : Natural := 0) return Natural is
      Id : Natural;
   begin
      if Next_Layout_Guard >= Max_Layout_Guards then
         return 0;
      end if;
      Id := Next_Layout_Guard;
      Next_Layout_Guard := Next_Layout_Guard + 1;
      Layout_Guards (Id).Id := Id;
      Layout_Guards (Id).Kind := Kind;
      Layout_Guards (Id).Layout_Id := Layout_Id;
      Layout_Guards (Id).Expected_Epoch := Expected_Epoch;
      Layout_Guards (Id).Expected_Lid := Expected_Lid;
      Layout_Guards (Id).Status := LG_Active;
      Layout_Guards (Id).Transform := Transform;
      return Id;
   end Add_Layout_Guard;

   function Layout_Guard_Is_Valid (Guard_Id : Natural) return Boolean is
   begin
      if Guard_Id >= 0 and then Guard_Id < Next_Layout_Guard then
         return Layout_Guards (Guard_Id).Status = LG_Active;
      end if;
      return False;
   end Layout_Guard_Is_Valid;

   procedure Invalidate_Layout_Guard (Guard_Id : Natural) is
   begin
      if Guard_Id >= 0 and then Guard_Id < Next_Layout_Guard then
         Layout_Guards (Guard_Id).Status := LG_Invalid;
      end if;
   end Invalidate_Layout_Guard;

   function Any_Layout_Guard_Invalid (Transform : Transformation_Id)
      return Boolean is
   begin
      for G in 0 .. Next_Layout_Guard - 1 loop
         if Layout_Guards (G).Transform = Transform and then
           Layout_Guards (G).Status = LG_Invalid then
            return True;
         end if;
      end loop;
      return False;
   end Any_Layout_Guard_Invalid;

   procedure Invalidate_By_Tag (Tag : Unsigned_64) is
   begin
      for G in Guard_Id'Range loop
         if Guards (G).Invalidation_Tag = Tag and then
           Guards (G).Status = Guard_Active then
            Guards (G).Status := Guard_Invalid;
         end if;
      end loop;
   end Invalidate_By_Tag;

   procedure Invalidate_Transform_Guards (Transform : Transformation_Id) is
   begin
      for G in Guard_Id'Range loop
         if Guards (G).Transform = Transform then
            Guards (G).Status := Guard_Invalid;
         end if;
      end loop;
   end Invalidate_Transform_Guards;

         
   function Begin_Transaction (Transform : Transformation_Id)
      return Transaction_Id is
      Id : constant Transaction_Id := Next_Transaction_Id;
   begin
      Transactions (Id).Id             := Id;
      Transactions (Id).Transform      := Transform;
      Transactions (Id).State          := Discovering;
      Transactions (Id).Statepoint.Valid := False;
      Transactions (Id).Guard_Snapshot := 0;
      Transactions (Id).Attempts       := 0;
      Transactions (Id).Last_Failure   := 0;
      Transactions (Id).Valid          := True;
      return Id;
   end Begin_Transaction;

   function Commit_Transaction (Txn : Transaction_Id) return Boolean is
      T : Transformation_Transaction renames Transactions (Txn);
      D : Transformation_Descriptor renames Transformations (T.Transform);
   begin
      if not T.Valid then
         return False;
      end if;

      if T.State = Validating_Recovery or else T.State = Preparing then
         if Prove_Legality (T.Transform) /= Rejected then
            T.State := Committing;
            T.State := Publishing;
            T.State := Measuring;
            T.State := Retaining;
            T.Valid := True;
            D.Active := True;
            return True;
         else
            T.State := Failed;
            return False;
         end if;
      end if;

      T.State := Failed;
      return False;
   end Commit_Transaction;

   procedure Rollback_Transaction (Txn : Transaction_Id) is
      T : Transformation_Transaction renames Transactions (Txn);
   begin
      if not T.Valid then
         return;
      end if;
      T.State := Rolled_Back;
      T.Valid := False;
   end Rollback_Transaction;

         
   procedure Record_Statepoint
     (Txn       : Transaction_Id;
      Pc        : Natural;
      Frame_Depth: Natural;
      Local_Count: Natural;
      Stack_Count: Natural;
      Object_Count: Natural;
      Pending_Exception: Boolean := False;
      Reduction_Count: Natural := 0) is
   begin
      if not Transactions (Txn).Valid then
         return;
      end if;

      Statepoints (Txn).Transform_Id   := Transactions (Txn).Transform;
      Statepoints (Txn).Pc             := Pc;
      Statepoints (Txn).Frame_Depth    := Frame_Depth;
      Statepoints (Txn).Local_Count    := Local_Count;
      Statepoints (Txn).Stack_Count    := Stack_Count;
      Statepoints (Txn).Object_Count   := Object_Count;
      Statepoints (Txn).Pending_Exception := Pending_Exception;
      Statepoints (Txn).Reduction_Count := Reduction_Count;
      Statepoints (Txn).Valid          := True;

      Transactions (Txn).Statepoint := Statepoints (Txn);
      Transactions (Txn).State      := Validating_Recovery;
   end Record_Statepoint;

   function Reconstruct_State
     (Txn : Transaction_Id; Pc : Natural) return Boolean is
      S : Deopt_Statepoint renames Statepoints (Txn);
      T : Transformation_Transaction renames Transactions (Txn);
   begin
      if not T.Valid then
         return False;
      end if;
      if not S.Valid then
         return False;
      end if;
      if S.Pc /= Pc then
         return False;
      end if;
      if S.Transform_Id /= T.Transform then
         return False;
      end if;
      if S.Frame_Depth > 0 and then S.Local_Count = 0 then
         return False;
      end if;
      T.State := Preparing;
      return True;
   end Reconstruct_State;

   function Transaction_State_Of (Txn : Transaction_Id) return Transaction_State is
   begin
      return Transactions (Txn).State;
   end Transaction_State_Of;

   function Transformation_Category (Transform : Transformation_Id)
      return Legality_Category is
   begin
      return Transformations (Transform).Category;
   end Transformation_Category;

   function Guard_Count_Of (Transform : Transformation_Id) return Natural is
   begin
      return Transformations (Transform).Guard_Count;
   end Guard_Count_Of;

   function Get_Descriptor (Transform : Transformation_Id)
      return Transformation_Descriptor is
   begin
      return Transformations (Transform);
   end Get_Descriptor;

   procedure Deactivate_Transformation (Transform : Transformation_Id) is
   begin
      Transformations (Transform).Active := False;
      Invalidate_Transform_Guards (Transform);
   end Deactivate_Transformation;

   function Transformation_Count return Natural is
   begin
      return Natural (Next_Transform - Transformation_Id'First);
   end Transformation_Count;

   function Find_Transformation_For_Function
     (Func : Natural; Found : out Boolean) return Transformation_Id is
   begin
      Found := False;
      for T in Transformation_Id'Range loop
         if Transformations (T).Active and then
           Transformations (T).Target_Function = Func then
            Found := True;
            return T;
         end if;
      end loop;
      return Transformation_Id'First;
   end Find_Transformation_For_Function;

   function Transaction_Count return Natural is
   begin
      return Natural (Next_Transaction - Transaction_Id'First);
   end Transaction_Count;

end Lang.VM.Transformation;
