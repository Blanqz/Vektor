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

   The_Mutex : Profile_Mutex;

   protected body Profile_Mutex is
      entry Acquire when not Held is
      begin
         Held := True;
      end Acquire;

      procedure Release is
      begin
         Held := False;
      end Release;
   end Profile_Mutex;

   Slice_Serial : Natural := 0;
   Kernel_Calls : Natural := 0;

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
      The_Mutex.Acquire;
      Totals.Rejected := Sat_Inc (Totals.Rejected);
      The_Mutex.Release;
   end Reject;

   procedure Kernel_Remove (Index : Natural) is
   begin
      The_Mutex.Acquire;
      if Index in Kernel_Ready_At'Range then
         Kernel_Ready_At (Index) := False;
         Kernel_Owner (Index) := 0;
      end if;
      The_Mutex.Release;
   end Kernel_Remove;

   procedure Retire (Callee : Natural; Pr : in out Profile; Why : Reason_Kind) is
   begin
      Lang.VM.Transformation.Deactivate_Transformation (Pr.Transform);
      Kernel_Remove (Pr.Spec_Index);
      Pr.Spec_Index := 0;
      Pr.Closed := True;
      Pr.Reason := Why;
      The_Mutex.Acquire;
      Live_Versions := Live_Versions - 1;
      Totals.Retired := Sat_Inc (Totals.Retired);
      The_Mutex.Release;
   end Retire;

   procedure Try_Install (Prog : in out Lang.VM.Code.Program; Callee : Natural; Pr : in out Profile) is separate;

   function Ns (Span : Ada.Real_Time.Time_Span) return Long_Long_Integer is
   begin
      return Long_Long_Integer (Long_Float (Ada.Real_Time.To_Duration (Span)) * 1.0E9);
   end Ns;

   procedure Check_Benefit (Callee : Natural) is
      Pr : Profile renames Profiles (Callee);
   begin
      The_Mutex.Acquire;
      if Pr.Spec_Index /= 0 and then Pr.K_N >= Benefit_Samples and then Pr.G_N >= Benefit_Samples
        and then Pr.K_Min >= Pr.G_Min
      then
         The_Mutex.Release;
         Retire (Callee, Pr, Negative_Benefit);
      else
         The_Mutex.Release;
      end if;
   end Check_Benefit;

   procedure Record_Sample (Owner : Natural; Kernel : Boolean; Elapsed : Long_Long_Integer) is
   begin
      if Owner < 1 or else Owner > Max_Tracked_Funcs then
         return;
      end if;
      The_Mutex.Acquire;
      if Kernel then
         Profiles (Owner).K_N := Sat_Inc (Profiles (Owner).K_N);
         Profiles (Owner).K_Ns := Profiles (Owner).K_Ns + Elapsed;
         Profiles (Owner).K_Min := Long_Long_Integer'Min (Profiles (Owner).K_Min, Elapsed);
      else
         Profiles (Owner).G_N := Sat_Inc (Profiles (Owner).G_N);
         Profiles (Owner).G_Ns := Profiles (Owner).G_Ns + Elapsed;
         Profiles (Owner).G_Min := Long_Long_Integer'Min (Profiles (Owner).G_Min, Elapsed);
      end if;
      The_Mutex.Release;
      Check_Benefit (Owner);
   end Record_Sample;

   procedure Note_Slice is
   begin
      The_Mutex.Acquire;
      Slice_Serial := Sat_Inc (Slice_Serial);
      The_Mutex.Release;
   end Note_Slice;

   procedure Start_Sample (P : Lang.VM.Machine.Process_Access; Depth : Natural) is
   begin
      P.Spec_Sample_Active := True;
      P.Spec_Sample_Depth := Depth;
      The_Mutex.Acquire;
      P.Spec_Sample_Slice := Slice_Serial;
      The_Mutex.Release;
      P.Spec_Sample_Start := Ada.Real_Time.Clock;
   end Start_Sample;

   procedure Note_Return (P : Lang.VM.Machine.Process_Access; Depth : Natural) is
      local_slice : Natural;
   begin
      if P.Spec_Sample_Active and then Depth = P.Spec_Sample_Depth then
         P.Spec_Sample_Active := False;
         The_Mutex.Acquire;
         local_slice := Slice_Serial;
         The_Mutex.Release;
         if P.Spec_Sample_Slice = local_slice then
            Record_Sample (P.Spec_Sample_Owner, Kernel => False,
                           Elapsed => Ns (Ada.Real_Time."-" (Ada.Real_Time.Clock, P.Spec_Sample_Start)));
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

   function Kernel_Index_Of (Callee : Natural) return Natural is
   begin
      if Callee >= 1 and then Callee <= Max_Tracked_Funcs then
         The_Mutex.Acquire;
         declare
            Idx : constant Natural := Profiles (Callee).Spec_Index;
         begin
            The_Mutex.Release;
            return Idx;
         end;
      end if;
      return 0;
   end Kernel_Index_Of;
   pragma Inline (Kernel_Index_Of);

   function Reg_Kind_Of (R : Natural; Kinds : Reg_State_Array) return Reg_Kind is
   begin
      if R >= Max_Kernel_Regs then
         return Reg_Undef;
      end if;
      return Kinds (R);
   end Reg_Kind_Of;
   pragma Inline (Reg_Kind_Of);

   function Reg_Value_Of (R : Natural; Vals : Val_State_Array) return Word is
   begin
      if R >= Max_Kernel_Regs then
         return Make_Small_Int (0);
      end if;
      return Vals (R);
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
                          Cause       : out Deopt_Cause;
                          Out_Reg_Kind: out Reg_State_Array;
                          Out_Reg_Value: out Val_State_Array)
   is separate;
   pragma Inline (Run_Kernel);

   procedure Note_Kernel (Index : Natural; Cause : Deopt_Cause) is separate;
   pragma Inline (Note_Kernel);

   function Statistics return Stats is
      S : Stats := Totals;
   begin
      The_Mutex.Acquire;
      S.Hits := 0;
      for I in Profiles'Range loop
         S.Hits := S.Hits + Profiles (I).Spec_Calls;
      end loop;
      The_Mutex.Release;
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
