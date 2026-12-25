separate (Lang.VM.Specialization)
procedure Try_Install (Prog : in out Lang.VM.Code.Program; Callee : Natural; Pr : in out Profile) is
   Src      : constant Func_Code := Prog.Funcs (Callee);
   Old      : constant Func_Array_Access := Prog.Funcs;
   Eligible : Natural := 0;
   Tid      : Lang.VM.Transformation.Transformation_Id;
   Txn      : Lang.VM.Transformation.Transaction_Id;
   Table    : Func_Array_Access;
begin
   The_Mutex.Acquire;

   if Pr.Arity = 0 or else Pr.Arity > Max_Arity then
      The_Mutex.Release;
      Reject (Pr, Arity_Out_Of_Range);
      return;
   end if;

   if Src.Code = null then
      The_Mutex.Release;
      Reject (Pr, No_Opportunity);
      return;
   end if;

   for I in Src.Code.all'Range loop
      if Is_Eligible (Src.Code.all (I)) then
         Eligible := Eligible + 1;
      end if;
   end loop;

   if Eligible = 0 then
      The_Mutex.Release;
      Reject (Pr, No_Opportunity);
      return;
   end if;

   if not Kernel_Eligible (Src.Code.all, Src.Frame_Size, Src.Limits) then
      The_Mutex.Release;
      Reject (Pr, Not_Kernel);
      return;
   end if;

   if Live_Versions >= Max_Specializations then
      The_Mutex.Release;
      Reject (Pr, Capacity);
      return;
   end if;

   Tid := Lang.VM.Transformation.Register_Transformation
     (Target_Function  => Callee,
      Target_Version   => 1,
      Category         => Lang.VM.Transformation.Runtime_Guarded,
      Expected_Benefit => Long_Float (Eligible),
      Resource_Cost    => Long_Float (Src.Code.all'Length));

   Pr.Guard := Lang.VM.Transformation.Add_Guard
     (Transform        => Tid,
      Condition        => Interfaces.Unsigned_64 (Pr.Arity),
      Invalidation_Tag => Interfaces.Unsigned_64 (Callee));

   Txn := Lang.VM.Transformation.Begin_Transaction (Tid);
   Lang.VM.Transformation.Record_Statepoint
     (Txn          => Txn,
      Pc           => 1,
      Frame_Depth  => 0,
      Local_Count  => 0,
      Stack_Count  => 0,
      Object_Count => 0);

   if not Lang.VM.Transformation.Commit_Transaction (Txn) then
      The_Mutex.Release;
      Reject (Pr, Legality);
      return;
   end if;

   declare
      Body_Copy : Code_Array := Src.Code.all;
   begin
      for I in Body_Copy'Range loop
         if Is_Eligible (Body_Copy (I)) then
            Body_Copy (I).Fast := True;
         end if;
      end loop;

      Table := new Func_Array (1 .. Old.all'Length + 1);
      Table (1 .. Old.all'Length) := Old.all;
      Table (Table'Last) :=
        (Code       => new Code_Array'(Body_Copy),
         Frame_Size => Src.Frame_Size,
         Owned_Mask => Src.Owned_Mask,
         Flags      => Src.Flags,
         Limits     => Src.Limits,
         Jit        => null);

      Kernel_Ready_At (Table'Last) := True;
      Kernel_Owner (Table'Last) := Callee;
   end;

   Prog.Funcs := Table;
   Pr.Spec_Index := Table'Last;
   Pr.Transform := Tid;
   Pr.Spec_Calls := 0;
   Pr.Spec_Fail := 0;
   Pr.Kernel_Runs := 0;
   Pr.Kernel_Deopts := 0;
   Pr.K_N := 0;
   Pr.K_Ns := 0;
   Pr.G_N := 0;
   Pr.G_Ns := 0;
   Pr.K_Min := Long_Long_Integer'Last;
   Pr.G_Min := Long_Long_Integer'Last;
   Live_Versions := Live_Versions + 1;
   Totals.Installed := Sat_Inc (Totals.Installed);
   The_Mutex.Release;
end Try_Install;
