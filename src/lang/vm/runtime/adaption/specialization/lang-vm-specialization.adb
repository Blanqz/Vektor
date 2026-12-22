with Ada.Real_Time;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Interfaces;
use Interfaces;
with Lang.VM.Allocator;
with Lang.VM.IR;
with Lang.VM.Machine;
with Lang.VM.Tagged_Word;  use Lang.VM.Tagged_Word;
with Lang.VM.Text;
with Lang.VM.Transformation;

package body Lang.VM.Specialization is

   use Lang.VM.Code;
   use type Lang.VM.IR.Ir_Op;
   use type Lang.VM.IR.Limit_Set;
   use type Interfaces.Integer_64;
   use type Interfaces.Unsigned_64;

   subtype Small_Value is Interfaces.Integer_64;
   Small_Min : constant Small_Value := -(2 ** 60);
   Small_Max : constant Small_Value := 2 ** 60 - 1;
   Mul_Safe  : constant Small_Value := 2 ** 30;

   type Reason_Kind is (None, No_Opportunity, Arity_Out_Of_Range, Unstable_Arguments,
                        Capacity, Legality, Guard_Failures_Too_High,
                        Assumptions_Too_High, Not_Kernel, Negative_Benefit);

   type Arg_Kind_Array is array (0 .. Max_Arity - 1) of Reg_Kind;

   type Profile is record
      Calls        : Natural := 0;   
      Stable_Calls : Natural := 0;   
      Arity        : Natural := 0;   
      Mixed        : Boolean := False;
      Spec_Index   : Natural := 0;   
      Spec_Calls   : Natural := 0;   
      Spec_Fail    : Natural := 0;   
      Kernel_Runs  : Natural := 0;   
      Kernel_Deopts : Natural := 0;  
      K_N          : Natural := 0;   
      K_Ns         : Long_Long_Integer := 0;
      G_N          : Natural := 0;   
      G_Ns         : Long_Long_Integer := 0;
      K_Min        : Long_Long_Integer := Long_Long_Integer'Last;
      G_Min        : Long_Long_Integer := Long_Long_Integer'Last;
      Transform    : Lang.VM.Transformation.Transformation_Id := 0;
      Guard        : Lang.VM.Transformation.Guard_Id := 0;
      Closed       : Boolean := False; 
      Reason       : Reason_Kind := None;
      Arg_Kinds    : Arg_Kind_Array := (others => Reg_Undef);
   end record;

   type Profile_Array is array (1 .. Max_Tracked_Funcs) of Profile;

   Profiles      : Profile_Array;
   Totals        : Stats;
   Live_Versions : Natural := 0;

   Kernel_Ready_At : array (1 .. Max_Tracked_Funcs + Max_Specializations) of Boolean :=
     (others => False);
   Kernel_Owner    : array (1 .. Max_Tracked_Funcs + Max_Specializations) of Natural :=
     (others => 0);

   Kind_Of : array (0 .. Max_Kernel_Regs - 1) of Reg_Kind := (others => Reg_Undef);
   Val_Of  : array (0 .. Max_Kernel_Regs - 1) of Word := (others => Make_Small_Int (0));

   Slice_Serial : Natural := 0;
   Kernel_Calls : Natural := 0;
   Sample_Active : Boolean := False;
   Sample_Depth  : Natural := 0;
   Sample_Slice  : Natural := 0;
   Sample_Owner  : Natural := 0;
   Sample_Start  : Ada.Real_Time.Time := Ada.Real_Time.Time_First;

   function Sat_Inc (N : Natural) return Natural is
   begin
      if N = Natural'Last then
         return N;
      end if;
      return N + 1;
   end Sat_Inc;
   pragma Inline (Sat_Inc);

   function Img (N : Natural) return String is
   begin
      return Ada.Strings.Fixed.Trim (Natural'Image (N), Ada.Strings.Both);
   end Img;

   function Is_Small (V : Small_Value) return Boolean is
   begin
      return V >= Small_Min and then V <= Small_Max;
   end Is_Small;

   function Classify (W : Word) return Reg_Kind is
   begin
      case Tag_Of (W) is
         when Tag_Int =>
            return Reg_Int;
         when Tag_Imm =>
            declare
               P : constant Interfaces.Unsigned_64 := Shift_Right (To_Raw (W), 3);
            begin
               if P = 0 or else P = 1 then
                  return Reg_Bool;
               else
                  return Reg_Imm;
               end if;
            end;
         when Tag_Heap =>
            return Reg_Heap;
         when others =>
            return Reg_Box;
      end case;
   end Classify;
   pragma Inline (Classify);

   function Is_Eligible (I : Code_Instr) return Boolean is
   begin
      return I.Op = Lang.VM.IR.Op_Add_Int or else I.Op = Lang.VM.IR.Op_Sub_Int
        or else I.Op = Lang.VM.IR.Op_Mul_Int or else I.Op = Lang.VM.IR.Op_Div_Int
        or else I.Op = Lang.VM.IR.Op_Mod_Int or else I.Op = Lang.VM.IR.Op_Icmp;
   end Is_Eligible;

   function Kernel_Eligible (Body_Copy : Code_Array; Frame_Size : Natural;
                             Limits : Lang.VM.IR.Limit_Set) return Boolean
   is separate;

   function At_Least_Pct (Part, Whole, Pct : Natural) return Boolean is
   begin
      return Long_Long_Integer (Part) * 100 >= Long_Long_Integer (Whole) * Long_Long_Integer (Pct);
   end At_Least_Pct;

   procedure Reject (Pr : in out Profile; Why : Reason_Kind) is
   begin
      Pr.Closed := True;
      Pr.Reason := Why;
      Totals.Rejected := Sat_Inc (Totals.Rejected);
   end Reject;

   procedure Kernel_Remove (Index : Natural) is
   begin
      if Index in Kernel_Ready_At'Range then
         Kernel_Ready_At (Index) := False;
         Kernel_Owner (Index) := 0;
      end if;
   end Kernel_Remove;

   procedure Retire (Callee : Natural; Pr : in out Profile; Why : Reason_Kind) is
   begin
      Lang.VM.Transformation.Deactivate_Transformation (Pr.Transform);
      Kernel_Remove (Pr.Spec_Index);
      Pr.Spec_Index := 0;
      Pr.Closed := True;
      Pr.Reason := Why;
      Live_Versions := Live_Versions - 1;
      Totals.Retired := Sat_Inc (Totals.Retired);
   end Retire;

   procedure Try_Install (Prog : in out Lang.VM.Code.Program; Callee : Natural; Pr : in out Profile) is separate;

   function Ns (Span : Ada.Real_Time.Time_Span) return Long_Long_Integer is
   begin
      return Long_Long_Integer (Long_Float (Ada.Real_Time.To_Duration (Span)) * 1.0E9);
   end Ns;

   procedure Check_Benefit (Callee : Natural) is
      Pr : Profile renames Profiles (Callee);
   begin
      if Pr.Spec_Index /= 0 and then Pr.K_N >= Benefit_Samples and then Pr.G_N >= Benefit_Samples
        and then Pr.K_Min >= Pr.G_Min
      then
         Retire (Callee, Pr, Negative_Benefit);
      end if;
   end Check_Benefit;

   procedure Record_Sample (Owner : Natural; Kernel : Boolean; Elapsed : Long_Long_Integer) is
   begin
      if Owner < 1 or else Owner > Max_Tracked_Funcs then
         return;
      end if;
      if Kernel then
         Profiles (Owner).K_N := Sat_Inc (Profiles (Owner).K_N);
         Profiles (Owner).K_Ns := Profiles (Owner).K_Ns + Elapsed;
         Profiles (Owner).K_Min := Long_Long_Integer'Min (Profiles (Owner).K_Min, Elapsed);
      else
         Profiles (Owner).G_N := Sat_Inc (Profiles (Owner).G_N);
         Profiles (Owner).G_Ns := Profiles (Owner).G_Ns + Elapsed;
         Profiles (Owner).G_Min := Long_Long_Integer'Min (Profiles (Owner).G_Min, Elapsed);
      end if;
      Check_Benefit (Owner);
   end Record_Sample;

   procedure Note_Slice is
   begin
      Slice_Serial := Sat_Inc (Slice_Serial);
   end Note_Slice;

   procedure Start_Sample (Depth : Natural) is
   begin
      Sample_Active := True;
      Sample_Depth := Depth;
      Sample_Slice := Slice_Serial;
      Sample_Start := Ada.Real_Time.Clock;
   end Start_Sample;

   procedure Note_Return (Depth : Natural) is
   begin
      if Sample_Active and then Depth = Sample_Depth then
         Sample_Active := False;
         if Sample_Slice = Slice_Serial then
            Record_Sample (Sample_Owner, Kernel => False,
                           Elapsed => Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, Sample_Start)));
         end if;
      end if;
   end Note_Return;

   procedure Note_Call (Prog      : in out Lang.VM.Code.Program;
                        Callee    : Natural;
                        Arity     : Natural;
                        Args      : Arg_Array;
                        Target    : out Natural;
                        Timed     : out Boolean) is separate;
   pragma Inline (Note_Call);

   function Observing (Prog : Lang.VM.Code.Program; Callee : Natural) return Boolean is
   begin
      return Enabled and then Callee >= 1 and then Callee <= Max_Tracked_Funcs
        and then Prog.Funcs /= null and then Callee <= Prog.Funcs.all'Length
        and then (Profiles (Callee).Spec_Index /= 0 or else not Profiles (Callee).Closed);
   end Observing;

   function Kernel_Ready (Index : Natural) return Boolean is
   begin
      return Index in Kernel_Ready_At'Range and then Kernel_Ready_At (Index);
   end Kernel_Ready;

   function Reg_Kind_Of (R : Natural) return Reg_Kind is
   begin
      if R >= Max_Kernel_Regs then
         return Reg_Undef;
      end if;
      return Kind_Of (R);
   end Reg_Kind_Of;
   pragma Inline (Reg_Kind_Of);

   function Reg_Value_Of (R : Natural) return Word is
   begin
      if R >= Max_Kernel_Regs then
         return Make_Small_Int (0);
      end if;
      return Val_Of (R);
   end Reg_Value_Of;
   pragma Inline (Reg_Value_Of);


   procedure Run_Kernel (Index       : Natural;
                          Frame_Size  : Natural;
                          Code        : Lang.VM.Code.Code_Access;
                          Args        : Arg_Array;
                          Arity       : Natural;
                          Reductions  : in out Natural;
                          M           : in out Lang.VM.Machine.Machine;
                          P           : Lang.VM.Machine.Process_Access;
                          Status      : out Kernel_Status;
                           Ret_Value   : out Word;
                          Ret_Is_Bool : out Boolean;
                          Resume_Pc   : out Natural;
                          Cause       : out Deopt_Cause)
   is separate;
   pragma Inline (Run_Kernel);

   procedure Note_Kernel (Index : Natural; Cause : Deopt_Cause) is separate;
   pragma Inline (Note_Kernel);

   function Statistics return Stats is
      S : Stats := Totals;
   begin
      S.Hits := 0;
      for I in Profiles'Range loop
         S.Hits := S.Hits + Profiles (I).Spec_Calls;
      end loop;
      return S;
   end Statistics;

   function Mean_Ns (Total : Long_Long_Integer; N : Natural) return Natural is
   begin
      if N = 0 then
         return 0;
      end if;
      return Natural (Total / Long_Long_Integer (N));
   end Mean_Ns;

   function Report return String is separate;

end Lang.VM.Specialization;
