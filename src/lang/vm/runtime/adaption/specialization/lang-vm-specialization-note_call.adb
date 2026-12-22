separate (Lang.VM.Specialization)
procedure Note_Call (Prog      : in out Lang.VM.Code.Program;
                     Callee    : Natural;
                     Arity     : Natural;
                     Args      : Arg_Array;
                     Target    : out Natural;
                     Timed     : out Boolean) is
begin
   Target := Callee;
   Timed := False;

   if Callee < 1 or else Callee > Max_Tracked_Funcs
     or else Prog.Funcs = null or else Callee > Prog.Funcs.all'Length
     or else (Profiles (Callee).Closed and then Profiles (Callee).Spec_Index = 0)
   then
      return;
   end if;

   declare
      Pr : Profile renames Profiles (Callee);
   begin
      if Pr.Spec_Index /= 0 then
         
         declare
            Guard_Ok : Boolean := True;
         begin
            for A in 0 .. Arity - 1 loop
               if Classify (Args (A)) /= Pr.Arg_Kinds (A) then
                  Guard_Ok := False;
                  exit;
               end if;
            end loop;
            if Guard_Ok then
               Pr.Spec_Calls := Sat_Inc (Pr.Spec_Calls);
               if Pr.G_N < Benefit_Samples and then not Sample_Active
                 and then Pr.Spec_Calls mod Sample_Every = 0
               then
                  Target := Callee;
                  Timed := True;
                  Sample_Owner := Callee;
               else
                  Target := Pr.Spec_Index;
               end if;
            else
               Pr.Spec_Fail := Sat_Inc (Pr.Spec_Fail);
               Totals.Guard_Failures := Sat_Inc (Totals.Guard_Failures);
               if Pr.Spec_Calls + Pr.Spec_Fail >= Min_Samples
                 and then At_Least_Pct (Pr.Spec_Fail, Pr.Spec_Calls + Pr.Spec_Fail, Guard_Fail_Pct)
               then
                  Retire (Callee, Pr, Guard_Failures_Too_High);
               end if;
            end if;
         end;
         return;
      end if;

      Pr.Calls := Sat_Inc (Pr.Calls);
      if Pr.Calls = 1 then
         Pr.Arity := Arity;
      elsif Arity /= Pr.Arity then
         Pr.Mixed := True;
      end if;

      if not Pr.Mixed and then Arity = Pr.Arity then
         for A in 0 .. Arity - 1 loop
            declare
               K : constant Reg_Kind := Classify (Args (A));
            begin
               if Pr.Arg_Kinds (A) = Reg_Undef then
                  Pr.Arg_Kinds (A) := K;
               elsif Pr.Arg_Kinds (A) /= K then
                  Pr.Mixed := True;
                  exit;
               end if;
            end;
         end loop;
      end if;

      if not Pr.Mixed and then Arity = Pr.Arity then
         Pr.Stable_Calls := Sat_Inc (Pr.Stable_Calls);
      end if;

      if not Pr.Closed and then Pr.Calls >= Min_Samples then
         if Pr.Mixed or else not At_Least_Pct (Pr.Stable_Calls, Pr.Calls, Stability_Pct) then
            Reject (Pr, Unstable_Arguments);
         else
            declare
               T0 : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;
            begin
               Try_Install (Prog, Callee, Pr);
               Totals.Compile_Us := Totals.Compile_Us
                 + Natural (Long_Float'Floor
                     (Long_Float (Ada.Real_Time.To_Duration
                       (Ada.Real_Time."-" (Ada.Real_Time.Clock, T0))) * 1.0E6));
            end;
         end if;
      end if;
   end;
end Note_Call;
