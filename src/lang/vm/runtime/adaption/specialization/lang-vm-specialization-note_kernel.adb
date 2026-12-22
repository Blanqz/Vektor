separate (Lang.VM.Specialization)
procedure Note_Kernel (Index : Natural; Cause : Deopt_Cause) is
   Owner : Natural;
begin
   if not Kernel_Ready (Index) then
      return;
   end if;
   Owner := Kernel_Owner (Index);
   if Owner = 0 or else Owner > Max_Tracked_Funcs then
      return;
   end if;

   declare
      Pr : Profile renames Profiles (Owner);
   begin
      Totals.Kernel_Runs := Sat_Inc (Totals.Kernel_Runs);
      Pr.Kernel_Runs := Sat_Inc (Pr.Kernel_Runs);
      if Cause = Cause_Budget or else Cause = Cause_Control then
         Totals.Kernel_Yields := Sat_Inc (Totals.Kernel_Yields);
      end if;
      if Cause = Cause_Type or else Cause = Cause_Range then
         Totals.Kernel_Deopts := Sat_Inc (Totals.Kernel_Deopts);
         Pr.Kernel_Deopts := Sat_Inc (Pr.Kernel_Deopts);
         if Pr.Spec_Index /= 0 and then Pr.Kernel_Runs >= Min_Samples
           and then At_Least_Pct (Pr.Kernel_Deopts, Pr.Kernel_Runs, Guard_Fail_Pct)
         then
            Retire (Owner, Pr, Assumptions_Too_High);
         end if;
      end if;
   end;
end Note_Kernel;
