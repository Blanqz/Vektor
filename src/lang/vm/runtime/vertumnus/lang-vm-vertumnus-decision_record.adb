with Ada.Text_IO;

package body Lang.VM.Vertumnus.Decision_Record is

   use Ada.Text_IO;

   File    : File_Type;
   Is_Open : Boolean := False;
   Written : Natural := 0;

   procedure Put_Int (N : Long_Long_Integer) is
      Buf : String (1 .. 24);
      Pos : Natural := Buf'Last + 1;
      V   : Long_Long_Integer := N;
   begin
      if V = 0 then
         Put (File, "0");
         return;
      end if;
      if V < 0 then
         Put (File, "-");
      end if;
      while V /= 0 loop
         Pos := Pos - 1;
         Buf (Pos) := Character'Val (Character'Pos ('0') + Integer (abs (V mod 10)));
         V := V / 10;
      end loop;
      Put (File, Buf (Pos .. Buf'Last));
   end Put_Int;

   procedure Put_Fixed (X : Long_Float; Decimals : Positive) is
      Scale : constant Long_Long_Integer := 10 ** Decimals;
      Mag   : constant Long_Long_Integer :=
        Long_Long_Integer (Long_Float'Rounding (abs X * Long_Float (Scale)));
      Ip    : constant Long_Long_Integer := Mag / Scale;
      Fp    : Long_Long_Integer := Mag mod Scale;
      Frac  : String (1 .. Decimals);
   begin
      if X < 0.0 and then Mag /= 0 then
         Put (File, "-");
      end if;
      Put_Int (Ip);
      Put (File, ".");
      for I in reverse 1 .. Decimals loop
         Frac (I) := Character'Val (Character'Pos ('0') + Integer (Fp mod 10));
         Fp := Fp / 10;
      end loop;
      Put (File, Frac);
   end Put_Fixed;   procedure Name (N : String) is
   begin
      Put (File, ",""");
      Put (File, N);
      Put (File, """:");
   end Name;

   procedure Field_Int (N : String; V : Long_Long_Integer) is
   begin
      Name (N);
      Put_Int (V);
   end Field_Int;

   procedure Field_Fixed (N : String; V : Long_Float) is
   begin
      Name (N);
      Put_Fixed (V, 6);
   end Field_Fixed;

   procedure Field_Str (N : String; V : String) is
   begin
      Name (N);
      Put (File, """");
      Put (File, V);
      Put (File, """");
   end Field_Str;

   procedure Field_Bool (N : String; V : Boolean) is
   begin
      Name (N);
      Put (File, (if V then "true" else "false"));
   end Field_Bool;

   function Kind_Text (K : Kind_Kind) return String is
   begin
      case K is
         when Dec_Noop => return "noop";
         when Dec_Transition => return "transition";
         when Dec_Retain => return "retain";
         when Dec_Reverse => return "reverse";
         when Dec_Retire => return "retire";
         when Dec_Critical => return "critical";
         when Dec_Operator => return "operator";
      end case;
   end Kind_Text;

   procedure Set_Path (Path : String) is
   begin
      if Is_Open then
         Close (File);
         Is_Open := False;
      end if;
      Create (File, Out_File, Path);
      Is_Open := True;
   exception
      when others =>
         Is_Open := False;
   end Set_Path;

   procedure Flush_All is
   begin
      if Is_Open then
         Flush (File);
      end if;
   end Flush_All;

   function Count return Natural is (Written);

   function Fixed (X : Long_Float; Decimals : Positive) return String is
      Scale : constant Long_Long_Integer := 10 ** Decimals;
      Mag   : constant Long_Long_Integer :=
        Long_Long_Integer (Long_Float'Rounding (abs X * Long_Float (Scale)));
      Ip    : constant String := Long_Long_Integer'Image (Mag / Scale);
      Fp    : Long_Long_Integer := Mag mod Scale;
      Frac  : String (1 .. Decimals);
   begin
      for I in reverse 1 .. Decimals loop
         Frac (I) := Character'Val (Character'Pos ('0') + Integer (Fp mod 10));
         Fp := Fp / 10;
      end loop;
      return (if X < 0.0 and then Mag /= 0 then "-" else "")
        & Ip (Ip'First + 1 .. Ip'Last) & "." & Frac;
   end Fixed;

   procedure Write_Window
     (Window : Natural;
      Epoch  : Natural;
      Active : Natural;
      S      : Observation.Summary;
      Phase  : Boolean)
   is
      T : constant Observation.Terms := S.J_Terms;
   begin
      if not Is_Open then
         return;
      end if;
      Put (File, "{""schema_version"":1,""kind"":""window""");
      Field_Int ("window", Long_Long_Integer (Window));
      Field_Int ("epoch", Long_Long_Integer (Epoch));
      Field_Int ("active", Long_Long_Integer (Active));
      Field_Int ("passes", Long_Long_Integer (S.Passes));
      Field_Int ("majors", Long_Long_Integer (S.Majors));
      Field_Int ("wall_ns", Long_Long_Integer (S.Wall_Ns));
      Field_Fixed ("alloc_rate", S.Alloc_Rate);
      Field_Fixed ("alloc_per_pass", S.Alloc_Per_Pass);
      Field_Fixed ("survival", S.Survival);
      Field_Fixed ("promotion_rate", S.Promotion_Rate);
      Field_Fixed ("ref_density", S.Ref_Density);
      Field_Fixed ("fragmentation", S.Fragmentation);
      Field_Fixed ("mutator_util", S.Mutator_Util);
      Field_Fixed ("pause_max_ms", S.Pause_Max_Ms);
      Field_Fixed ("pause_mean_ms", S.Pause_Mean_Ms);
      Field_Fixed ("mark_mean_ms", S.Mark_Mean_Ms);
      Field_Fixed ("memory_pressure", S.Memory_Pressure);
      Field_Fixed ("reclaim_eff", S.Reclaim_Eff);
      Field_Fixed ("floating_ratio", S.Floating_Ratio);
      Field_Int ("violations", Long_Long_Integer (S.Violations));
      Field_Bool ("transition_window", S.Transition_Window);
      Field_Bool ("phase_changed", Phase);
      Field_Fixed ("t_app", T.T_App);
      Field_Fixed ("t_gc", T.T_GC);
      Field_Fixed ("l_pause_ms", T.L_Pause_Ms);
      Field_Fixed ("m_over", T.M_Over);
      Field_Fixed ("f_frag", T.F_Frag);
      Put (File, "}");
      New_Line (File);
   end Write_Window;

   procedure Write
     (Kind      : Kind_Kind;
      Window    : Natural;
      Epoch     : Natural;
      Profile   : String;
      Active    : Natural;
      Candidate : Natural;
      Trigger   : String;
      Protocol  : String;
      J_Mean    : Long_Float;
      J_Se      : Long_Float;
      Predicted : Long_Float;
      Outcome   : String;
      Rationale : String)
   is
   begin
      Written := Written + 1;
      if not Is_Open then
         return;
      end if;
      Put (File, "{""schema_version"":1");
      Field_Int ("record_id", Long_Long_Integer (Written));
      Field_Str ("kind", Kind_Text (Kind));
      Field_Int ("window", Long_Long_Integer (Window));
      Field_Int ("epoch", Long_Long_Integer (Epoch));
      Field_Str ("profile", Profile);
      Field_Int ("active", Long_Long_Integer (Active));
      Field_Int ("candidate", Long_Long_Integer (Candidate));
      Field_Str ("trigger", Trigger);
      Field_Str ("protocol", Protocol);
      Field_Fixed ("j_mean", J_Mean);
      Field_Fixed ("j_se", J_Se);
      Field_Fixed ("predicted_j", Predicted);
      Field_Str ("outcome", Outcome);
      Field_Str ("rationale", Rationale);
      Put (File, "}");
      New_Line (File);
      if Kind /= Dec_Noop then
         Flush (File);
      end if;
   end Write;

end Lang.VM.Vertumnus.Decision_Record;
