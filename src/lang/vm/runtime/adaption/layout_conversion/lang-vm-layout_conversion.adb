with Lang.VM.Transformation; use Lang.VM.Transformation;
with Lang.VM.Representation; use Lang.VM.Representation;
with Lang.VM.Logical_Identity; use Lang.VM.Logical_Identity;
with Lang.VM.Machine; use Lang.VM.Machine;
with Interfaces;
with Ada.Real_Time;

package body Lang.VM.Layout_Conversion is

   use Interfaces;

   function Now_Ns return Unsigned_64 is
   begin
      return 0;
   end Now_Ns;

   function Begin_Migration (P : Process_Access; Region_Slot : Natural;
                             Old_Layout, New_Layout : Natural)
                             return Natural is
      Id : Natural;
   begin
      if Migration_Top >= Max_Migrations then
         return 0;
      end if;
      Id := Next_Migration_Id;
      Next_Migration_Id := Next_Migration_Id + 1;
      Migration_Top := Migration_Top + 1;
      Migrations (Migration_Top) := (Id => Id, P => P,
         Region_Slot => Region_Slot, Old_Layout => Old_Layout,
         New_Layout => New_Layout, State => Mig_Preparing,
         Epoch => 0, Converted => 0, Total => 0,
         Start_Ns => Now_Ns, Convert_Ns => 0,
         Validate_Ok => False,
         Rollback_Reason => (others => ' '),
         Transaction_Id => 0);
      Stats.Total_Migrations := Stats.Total_Migrations + 1;
      return Id;
   end Begin_Migration;

   procedure Prepare_Migration (Txn_Id : Natural) is
      T : Migration_Txn;
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return;
      end if;
      T := Migrations (Txn_Id);
      if Migration_Eligible (T.P, T.Region_Slot, T.New_Layout)
         and then Verify_Epochs (T.P) then
         Migrations (Txn_Id).State := Mig_Quiesced;
      else
         Migrations (Txn_Id).State := Mig_Rolled_Back;
         Migrations (Txn_Id).Rollback_Reason := "migration not eligible or epochs invalid";
         Stats.Rolled_Back := Stats.Rolled_Back + 1;
      end if;
   end Prepare_Migration;

   procedure Quiesce_Migration (Txn_Id : Natural) is
      T : Migration_Txn;
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return;
      end if;
      T := Migrations (Txn_Id);
      declare
         New_Epoch : Natural := Begin_Epoch (T.New_Layout);
      begin
         Migrations (Txn_Id).Epoch := New_Epoch;
         Migrations (Txn_Id).State := Mig_Converting;
      end;
   end Quiesce_Migration;

   procedure Convert_Migration (Txn_Id : Natural) is
      T : Migration_Txn;
      T0 : Unsigned_64;
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return;
      end if;
      T := Migrations (Txn_Id);
      T0 := Now_Ns;
      declare
         Slot : Natural := T.Region_Slot;
      begin
         for I in 1 .. T.P.Obj_Cap loop
            if Obj_At (T.P, I).In_Use then
               Obj_At (T.P, I).Layout_Id := T.New_Layout;
               Obj_At (T.P, I).Epoch := T.Epoch;
               Migrations (Txn_Id).Converted := Migrations (Txn_Id).Converted + 1;
            end if;
         end loop;
         Migrations (Txn_Id).Total := Migrations (Txn_Id).Converted;
      end;
      Migrations (Txn_Id).Convert_Ns :=
        Migrations (Txn_Id).Convert_Ns + (Now_Ns - T0);
      Migrations (Txn_Id).State := Mig_Validating;
   end Convert_Migration;

   function Validate_Migration (Txn_Id : Natural) return Boolean is
      T : Migration_Txn;
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return False;
      end if;
      T := Migrations (Txn_Id);
      if not Verify (T.P) then
         Migrations (Txn_Id).State := Mig_Rolled_Back;
         Migrations (Txn_Id).Rollback_Reason := "identity verification failed";
         Stats.Rolled_Back := Stats.Rolled_Back + 1;
         Stats.Total_Validate_Fail := Stats.Total_Validate_Fail + 1;
         return False;
      end if;
      Migrations (Txn_Id).Validate_Ok := True;
      Migrations (Txn_Id).State := Mig_Publishing;
      return True;
   end Validate_Migration;

   procedure Publish_Migration (Txn_Id : Natural) is
      T : Migration_Txn;
      New_Desc : Layout_Descriptor;
      Found    : Boolean;
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return;
      end if;
      T := Migrations (Txn_Id);
      New_Desc := Layout_Of (T.New_Layout, Found);
      if Found then
         End_Epoch (T.New_Layout, T.Epoch, New_Desc);
         Note_Layout_Change (T.P, T.Region_Slot, T.Old_Layout, T.New_Layout, T.Epoch);
      end if;
      Migrations (Txn_Id).State := Mig_Retiring;
   end Publish_Migration;

   procedure Retire_Migration (Txn_Id : Natural) is
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return;
      end if;
      Migrations (Txn_Id).State := Mig_Complete;
      Stats.Successful := Stats.Successful + 1;
   end Retire_Migration;

   procedure Rollback_Migration (Txn_Id : Natural; Reason : String) is
   begin
      if Txn_Id < 1 or Txn_Id > Migration_Top then
         return;
      end if;
      Migrations (Txn_Id).State := Mig_Rolled_Back;
      Migrations (Txn_Id).Rollback_Reason :=
        Reason (1 .. Reason'Length);
      Stats.Rolled_Back := Stats.Rolled_Back + 1;
   end Rollback_Migration;

   function Migrate_Layout (P : Process_Access; Region_Slot : Natural;
                            Old_Layout, New_Layout : Natural)
                            return Boolean is
      Txn_Id : Natural;
   begin
      Txn_Id := Begin_Migration (P, Region_Slot, Old_Layout, New_Layout);
      if Txn_Id = 0 then
         return False;
      end if;
      Prepare_Migration (Txn_Id);
      if Migrations (Txn_Id).State = Mig_Rolled_Back then
         return False;
      end if;
      Quiesce_Migration (Txn_Id);
      Convert_Migration (Txn_Id);
      if not Validate_Migration (Txn_Id) then
         Rollback_Migration (Txn_Id, "validation failed");
         return False;
      end if;
      Publish_Migration (Txn_Id);
      Retire_Migration (Txn_Id);
      return True;
   end Migrate_Layout;

   function Migration_Eligible (P : Process_Access; Region_Slot : Natural;
                                Target_Layout : Natural)
                                return Boolean is
      Result : Compatibility_Result;
   begin
      Result := Check_Compatibility (0, Target_Layout, Region_Slot, P);
      return Result.Compatible;
   end Migration_Eligible;

   function Migration_State_Of (Txn_Id : Natural) return Migration_State is
   begin
      if Txn_Id >= 1 and Txn_Id <= Migration_Top then
         return Migrations (Txn_Id).State;
      end if;
      return Mig_Idle;
   end Migration_State_Of;

   function Get_Migration_Stats return Migration_Stats_Record is
   begin
      return Stats;
   end Get_Migration_Stats;

   function Report return String is
   begin
      return "layout_conversion: total=" & Natural'Image (Stats.Total_Migrations)
        & " success=" & Natural'Image (Stats.Successful)
        & " rolled_back=" & Natural'Image (Stats.Rolled_Back);
   end Report;

end Lang.VM.Layout_Conversion;
