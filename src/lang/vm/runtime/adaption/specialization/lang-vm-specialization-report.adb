separate (Lang.VM.Specialization)
function Report return String is
   Text : Ada.Strings.Unbounded.Unbounded_String;

   function State_Of (Pr : Profile) return String is
   begin
      if Pr.Spec_Index /= 0 then
         return "installed";
      elsif Pr.Closed then
         return "closed";
      else
         return "observing";
      end if;
   end State_Of;
begin
   The_Mutex.Acquire;
   for I in Profiles'Range loop
      if Profiles (I).Calls > 0 or else Profiles (I).Spec_Index /= 0 then
         Ada.Strings.Unbounded.Append
           (Text,
            "specialize: func=" & Img (I)
            & " state=" & State_Of (Profiles (I))
            & " arity=" & Img (Profiles (I).Arity)
            & " observed=" & Img (Profiles (I).Calls)
             & " stable=" & Img (Profiles (I).Stable_Calls)
            & " spec=" & Img (Profiles (I).Spec_Index)
            & " spec_calls=" & Img (Profiles (I).Spec_Calls)
            & " guard_failures=" & Img (Profiles (I).Spec_Fail)
            & " kernel_runs=" & Img (Profiles (I).Kernel_Runs)
            & " kernel_deopts=" & Img (Profiles (I).Kernel_Deopts)
            & " timed_kernel=" & Img (Profiles (I).K_N)
            & " kernel_ns=" & Img (Mean_Ns (Profiles (I).K_Ns, Profiles (I).K_N))
            & " timed_generic=" & Img (Profiles (I).G_N)
            & " generic_ns=" & Img (Mean_Ns (Profiles (I).G_Ns, Profiles (I).G_N))
            & " best_kernel_ns=" & Img (Natural (Long_Long_Integer'Min (Profiles (I).K_Min, 2**31 - 1)))
            & " best_generic_ns=" & Img (Natural (Long_Long_Integer'Min (Profiles (I).G_Min, 2**31 - 1)))
            & " reason=" & Reason_Kind'Image (Profiles (I).Reason)
            & ASCII.LF);
      end if;
   end loop;

   declare
      H : Natural := 0;
   begin
      for I in Profiles'Range loop
         H := H + Profiles (I).Spec_Calls;
      end loop;
      Ada.Strings.Unbounded.Append
        (Text,
         "specialize: totals installed=" & Img (Totals.Installed)
         & " rejected=" & Img (Totals.Rejected)
         & " retired=" & Img (Totals.Retired)
         & " hits=" & Img (H)
         & " guard_failures=" & Img (Totals.Guard_Failures)
         & " kernel_runs=" & Img (Totals.Kernel_Runs)
         & " kernel_deopts=" & Img (Totals.Kernel_Deopts)
         & " kernel_yields=" & Img (Totals.Kernel_Yields)
         & " compile_us=" & Img (Totals.Compile_Us)
         & ASCII.LF);
   end;
   The_Mutex.Release;

   return Ada.Strings.Unbounded.To_String (Text);
end Report;
