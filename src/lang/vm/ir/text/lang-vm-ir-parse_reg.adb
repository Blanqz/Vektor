separate (Lang.VM.IR)
   function Parse_Reg (S : String) return Natural is
      T      : constant String := Trim (S);
      Digits_From : Natural;
   begin
      if T'Length > 2 and then T (T'First .. T'First + 1) = "%r" then
         Digits_From := T'First + 2;
      elsif T'Length > 1 and then T (T'First) = 'r' then
         Digits_From := T'First + 1;
      else
         raise Parse_Error with "invalid register name: '" & T & "'";
      end if;

      begin
         return Natural'Value (T (Digits_From .. T'Last));
      exception
         when Constraint_Error =>
            raise Parse_Error with "invalid register number: '" & T & "'";
      end;
   end Parse_Reg;
