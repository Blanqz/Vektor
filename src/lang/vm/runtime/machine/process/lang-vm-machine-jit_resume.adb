separate (Lang.VM.Machine)
procedure Jit_Resume (P : Process_Access; Pc0 : Natural) is
begin
   P.Frames (P.Depth).Pc := Pc0 + 1;
end Jit_Resume;
