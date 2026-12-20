with Ada.Text_IO;
with Ada.Strings.Fixed;
with Lang.VM.Vertumnus.Policy;

package body Lang.VM.Vertumnus.Qualification is

   type Gate_State is (Unknown, Passed, Failed);
   type Table_Type is array (Policy.Id_Range, 1 .. Gate_Count) of Gate_State;

   Table  : Table_Type := (others => (others => Unknown));
   Is_Loaded : Boolean := False;
   Read_Count : Natural := 0;

   function Load (Path : String) return Boolean is
      use Ada.Text_IO;
      F : File_Type;
   begin
      Table := (others => (others => Unknown));
      Read_Count := 0;
      begin
         Open (F, In_File, Path);
      exception
         when others =>
            Is_Loaded := False;
            return False;
      end;
      while not End_Of_File (F) loop
         declare
            Line : constant String := Ada.Strings.Fixed.Trim (Get_Line (F), Ada.Strings.Both);
            Start : Natural := Line'First;
            Id_Start, Id_End, Gate_Start, Result_Start : Natural;
         begin
            if Line'Length > 0 and then Line (Line'First) /= '#' then
               if Line'Length > 7 and then Line (Line'First .. Line'First + 6) = "policy " then
                  Id_Start := Line'First + 7;
                  Id_End := Id_Start;
                  while Id_End <= Line'Last and then Line (Id_End) /= ' ' loop
                     Id_End := Id_End + 1;
                  end loop;
                  Gate_Start := Id_End + 1;
                  Result_Start := Gate_Start;
                  while Result_Start <= Line'Last and then Line (Result_Start) /= ' ' loop
                     Result_Start := Result_Start + 1;
                  end loop;
                  Result_Start := Result_Start + 1;
                  declare
                     Id_Text : constant String := Line (Id_Start .. Id_End - 1);
                     Gate_Text : constant String := Line (Gate_Start .. Result_Start - 2);
                     Ok : constant Boolean := Gate_Text'Length = 3 and then Gate_Text (Gate_Text'First .. Gate_Text'First + 1) = "Q-";
                  begin
                     if Ok and then Result_Start + 3 <= Line'Last + 1 then
                        declare
                           Id : Natural;
                           Gate : Natural;
                           Verdict : constant String :=
                             Line (Result_Start .. Natural'Min (Line'Last, Result_Start + 3));
                        begin
                           Id := Natural'Value (Id_Text);
                           Gate := Natural'Value (Gate_Text (Gate_Text'First + 2 .. Gate_Text'Last));
                           if Id <= Policy.Size - 1 and then Gate in 1 .. Gate_Count then
                              if Verdict = "pass" or else (Verdict'Length >= 4 and then Verdict (Verdict'First .. Verdict'First + 3) = "pass") then
                                 Table (Id, Gate) := Passed;
                              elsif Verdict'Length >= 4 and then Verdict (Verdict'First .. Verdict'First + 3) = "fail" then
                                 Table (Id, Gate) := Failed;
                              end if;
                              Read_Count := Read_Count + 1;
                           end if;
                        end;
                     end if;
                  exception
                     when Constraint_Error => null;   --  malformed lines are ignored, so the gate stays unknown
                  end;
               end if;
            end if;
            Start := Start + 0;
         end;
      end loop;
      Close (F);
      Is_Loaded := True;
      return True;
   end Load;

   function Loaded return Boolean is (Is_Loaded);

   function Records return Natural is (Read_Count);

   function Gate_Passed (Id : Natural; Gate : Positive) return Boolean is
     (Id <= Policy.Size - 1 and then Gate <= Gate_Count and then Table (Id, Gate) = Passed);

   function Admitted (Id : Natural) return Boolean is
   begin
      if Id = 0 then
         return True;
      end if;
      if Id > Policy.Size - 1 then
         return False;
      end if;
      for G in 1 .. Gate_Count loop
         if Table (Id, G) /= Passed then
            return False;
         end if;
      end loop;
      return True;
   end Admitted;

end Lang.VM.Vertumnus.Qualification;
