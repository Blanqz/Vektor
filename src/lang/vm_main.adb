with Ada.Text_IO; use Ada.Text_IO;
with Ada.Command_Line;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Interfaces; use Interfaces;
with Ada.Strings.Fixed; use Ada.Strings.Fixed;
with Lang.VM.IR; use Lang.VM.IR;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Text;
with Lang.VM.Allocator;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;
with Lang.VM.Scheduler;

procedure VM_Main is
   F : File_Type;
   Text : Unbounded_String := To_Unbounded_String ("");
   Project_Path : Unbounded_String := To_Unbounded_String ("");
   Input_Path : Unbounded_String := To_Unbounded_String ("");
   Gc_Stress : Natural := 0;
   Verify : Boolean := False;
   Thread_Count : Natural := 1;
   Serial_Workers : Boolean := False;
   Stats : Boolean := False;
   Gc_Report : Boolean := False;
   Mark_Workers : Positive := 1;
   Mark_Min_Live : Natural := 16384;
   Jit_Stats : Boolean := False;
   Jit_Deopts : Boolean := False;
   Seed : Natural := 0;
   Sched_Name : Unbounded_String := To_Unbounded_String ("rotation");
   Initial_Memory : Natural := 2;
   Max_Memory : Natural := 0;
   Jit_Threshold : Natural := 2;
   Profile : Unbounded_String := To_Unbounded_String ("");
   Source_Roots : Unbounded_String := To_Unbounded_String ("");

   procedure Read_Project (Path : String) is
      PF : File_Type;
   begin
      Open (PF, In_File, Path);
      while not End_Of_File (PF) loop
         declare
            --  Whole lines, as for the IR (phase 7.3).
            L : constant String := Ada.Strings.Fixed.Trim (Get_Line (PF), Ada.Strings.Both);
            Eq : Natural := 0;
         begin
            if L'Length > 0 and then L (L'First) /= '#' then
               for K in L'Range loop
                  if L (K) = '=' or else L (K) = ':' then
                     Eq := K; exit;
                  end if;
               end loop;
               if Eq > 0 then
                  declare
                     Key : constant String := Ada.Strings.Fixed.Trim (L (L'First .. Eq - 1), Ada.Strings.Both);
                     Val : constant String := Ada.Strings.Fixed.Trim (L (Eq + 1 .. L'Last), Ada.Strings.Both);
                  begin
                     if Key = "profile" then
                        Profile := To_Unbounded_String (Val);
                     elsif Key = "source_root" or Key = "source_roots" or Key = "source" then
                        if Length (Source_Roots) > 0 then
                           Source_Roots := Source_Roots & To_Unbounded_String (",");
                        end if;
                        Source_Roots := Source_Roots & To_Unbounded_String (Val);
                     end if;
                  end;
               end if;
            end if;
         end;
      end loop;
      Close (PF);
   end Read_Project;

   I : Integer := 1;
begin
   while I <= Ada.Command_Line.Argument_Count loop
      declare
         Arg : constant String := Ada.Command_Line.Argument (I);
      begin
         if Arg = "--gc-stress" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--project <file.vktproj>] [--gc-stress N] [--verify] <file.ir>");
               return;
            end if;
            Gc_Stress := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--verify" then
            Verify := True;
            I := I + 1;
         elsif Arg = "--threads" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--project <file.vktproj>] [--gc-stress N] [--verify] [--threads N] <file.ir>");
               return;
            end if;
            Thread_Count := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--mark-min-live" then
            Mark_Min_Live := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--mark-workers" then
            Mark_Workers := Positive'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--gc-stats" then
            Gc_Report := True;
            I := I + 1;
         elsif Arg = "--jit-stats" then
            Jit_Stats := True;
            I := I + 1;
         elsif Arg = "--jit-deopts" then
            Jit_Deopts := True;
            I := I + 1;
         elsif Arg = "--stats" then
            Stats := True;
            I := I + 1;
         elsif Arg = "--serial-workers" then
            Serial_Workers := True;
            I := I + 1;
         elsif Arg = "--sched" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--sched rotation|reverse] <file.ir>");
               return;
            end if;
            Sched_Name := To_Unbounded_String (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--seed" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--seed N] [--threads N] <file.ir>");
               return;
            end if;
            Seed := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--initial-memory" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--initial-memory N] <file.ir>");
               return;
            end if;
            Initial_Memory := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--max-memory" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--max-memory N] <file.ir>");
               return;
            end if;
            Max_Memory := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--jit-threshold" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--jit-threshold N] <file.ir>");
               return;
            end if;
            Jit_Threshold := Natural'Value (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         elsif Arg = "--no-jit" then
            Jit_Threshold := 0;
            I := I + 1;
         elsif Arg = "--project" then
            if I = Ada.Command_Line.Argument_Count then
               Put_Line ("usage: vm [--project <file.vktproj>] <file.ir>");
               return;
            end if;
            Project_Path := To_Unbounded_String (Ada.Command_Line.Argument (I + 1));
            I := I + 2;
         else
            if Length (Input_Path) > 0 then
               Put_Line ("usage: vm [--project <file.vktproj>] <file.ir>");
               return;
            end if;
            Input_Path := To_Unbounded_String (Arg);
            I := I + 1;
         end if;
      end;
   end loop;

   if Length (Input_Path) = 0 then
      Put_Line ("usage: vm [--project <file.vktproj>] <file.ir>");
      return;
   end if;

   if Length (Project_Path) > 0 then
      Read_Project (To_String (Project_Path));
   end if;

   Open (F, In_File, To_String (Input_Path));
   while not End_Of_File (F) loop
      --  Read whole lines, however long. A fixed buffer used to split a long
      --  line and parse its tail as a new instruction (phase 7.3).
      Text := Text & To_Unbounded_String (Get_Line (F)) & To_Unbounded_String ((1 => ASCII.LF));
   end loop;
   Close (F);
   declare
      M : Ir_Module := Parse (To_String (Text));
      Mach : Machine;
      R : TW;
      P : Process_Access;
   begin
      Mach.GC_Stress_Interval := Gc_Stress;
      Mach.Verify_Roots := Verify;
      Mach.Initial_Memory := Initial_Memory;
      Mach.Max_Memory := Max_Memory;
      Mach.Jit_Threshold := Jit_Threshold;
      Mach.Serialize := Serial_Workers;
      Mach.Seed := Seed;
      if not Lang.VM.Scheduler.Is_Named (To_String (Sched_Name)) then
         Put_Line (Standard_Error, "unknown scheduler: " & To_String (Sched_Name));
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         return;
      end if;
      Mach.Executor := Lang.VM.Scheduler.Named (To_String (Sched_Name));
      Mach.Gc_Report := Gc_Report;
      Mach.Mark_Workers := Mark_Workers;
      Mach.Mark_Min_Live := Mark_Min_Live;
      Mach.Jit_Stats := Jit_Stats;
      Mach.Jit_Deopts := Jit_Deopts;
      Mach.Modu := M;
      Run (Mach, "main", Thread_Count);
      if Mach.Shared.Registry.Violations > 0 then
         --  A limit ended a process (phase 8): reported already; the run is a failure.
         Ada.Command_Line.Set_Exit_Status (Ada.Command_Line.Failure);
         return;
      end if;
      R := Last_Result (Mach);
      if Stats then
         Put_Line (Standard_Error, "stats: processes=" & Natural'Image (Mach.Shared.Registry.Count)
                   & " migrations=" & Natural'Image (Mach.Shared.Registry.Migrations));
      end if;
      P := Mach.Shared.Registry.Lookup (1);
      if R = Make_None then
         Put_Line ("result: none");
      elsif R = Make_Unit then
         Put_Line ("result: unit");
      elsif (Is_Box (R) and P /= null) and then Is_Int_Box (P, R) then
         Put_Line ("result: " & Integer_64'Image (Unbox_Int (P, R)));
      elsif Is_Box (R) and P /= null then
         Put_Line ("result: " & Long_Float'Image (Unbox_Float (P, R)));
      elsif Is_Heap_Pointer (R) and P /= null then
         declare
            S : constant Natural := Str_Slot (P, R);
         begin
            if S > 0 then
               Put_Line ("result: " & Lang.VM.Text.Value (Lang.VM.Allocator.Text_Of (P, S)));
            else
               Put_Line ("result: " & Integer'Image (Integer (Unbox_Small_Int (R))));
            end if;
         end;
      elsif Is_Immediate (R) then
         if Unbox_Bool (R) then
            Put_Line ("result: true");
         else
            Put_Line ("result: false");
         end if;
      else
         Put_Line ("result: " & Integer'Image (Integer (Unbox_Small_Int (R))));
      end if;
   end;
end VM_Main;
