with Ada.Unchecked_Conversion;
with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Strings.Fixed;
with Ada.Strings.Hash;
with Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Interfaces;
with Interfaces.C;
with System;
with System.Storage_Elements;
with Lang.VM.IR; use Lang.VM.IR;

package body Lang.VM.Jit is

   use type Interfaces.Integer_64;
   use type Interfaces.C.int;
   use type System.Address;
   use type Lang.VM.Code.Builtin_Id;
   use type Interfaces.Unsigned_64;

   JOp_Const     : constant Interfaces.Integer_64 := 0;
   JOp_Move      : constant Interfaces.Integer_64 := 1;
   JOp_Add_Int   : constant Interfaces.Integer_64 := 2;
   JOp_Sub_Int   : constant Interfaces.Integer_64 := 3;
   JOp_Mul_Int   : constant Interfaces.Integer_64 := 4;
   JOp_Icmp      : constant Interfaces.Integer_64 := 5;
   JOp_Br        : constant Interfaces.Integer_64 := 6;
   JOp_Jmp       : constant Interfaces.Integer_64 := 7;
   JOp_Ret       : constant Interfaces.Integer_64 := 9;
   JOp_Safepoint : constant Interfaces.Integer_64 := 10;
   JOp_Const_Bool  : constant Interfaces.Integer_64 := 11;
   JOp_Const_None  : constant Interfaces.Integer_64 := 12;
   JOp_Div_Int     : constant Interfaces.Integer_64 := 13;
   JOp_Mod_Int     : constant Interfaces.Integer_64 := 14;
   JOp_Const_Float : constant Interfaces.Integer_64 := 15;
   JOp_Add_Float   : constant Interfaces.Integer_64 := 16;
   JOp_Sub_Float   : constant Interfaces.Integer_64 := 17;
   JOp_Mul_Float   : constant Interfaces.Integer_64 := 18;
   JOp_Div_Float   : constant Interfaces.Integer_64 := 19;
   JOp_Call        : constant Interfaces.Integer_64 := 20;
   JOp_Func_Ref    : constant Interfaces.Integer_64 := 21;
   JOp_Object      : constant Interfaces.Integer_64 := 22;
   JOp_Deopt       : constant Interfaces.Integer_64 := 23;
   JOp_Self        : constant Interfaces.Integer_64 := 24;
   JOp_Len         : constant Interfaces.Integer_64 := 25;
   JOp_To_String   : constant Interfaces.Integer_64 := 26;

   Words_Per_Instr : constant := 10;

   Small_Min : constant Interfaces.Integer_64 := -(2 ** 60);
   Small_Max : constant Interfaces.Integer_64 := 2 ** 60 - 1;

   C_Returned : constant Interfaces.C.int := 0;
   JIT_Not_Run  : constant Interfaces.C.int := -1;
   JITSTORE_Compiled : constant Interfaces.C.int := 1;

   type Word_Array is array (Natural range <>) of aliased Interfaces.Integer_64;
   type Word_Access is access Word_Array;
   procedure Free_Words is new Ada.Unchecked_Deallocation (Word_Array, Word_Access);

   type Ctx_Array is array (0 .. 4) of aliased Interfaces.Integer_64;

   function Word_To_I64 is new Ada.Unchecked_Conversion
     (Interfaces.Unsigned_64, Interfaces.Integer_64);

   procedure C_Install (Make_Float  : System.Address;
                        Unbox_Float : System.Address);
   pragma Import (C, C_Install, "jitrt_install");

   procedure C_Install_Calls (Enter    : System.Address;
                              Leave    : System.Address;
                              Resume   : System.Address;
                              Func_Ref : System.Address);
   pragma Import (C, C_Install_Calls, "jitrt_install_calls");

   procedure C_Install_Objects (Step : System.Address);
   pragma Import (C, C_Install_Objects, "jitrt_install_objects");

   procedure C_Install_Float (Step : System.Address);
   pragma Import (C, C_Install_Float, "jitrt_install_float");

   function C_Count_Backedge (Slot : System.Address; Threshold : Interfaces.C.unsigned)
     return Interfaces.C.int;
   pragma Import (C, C_Count_Backedge, "jitstore_count_backedge");

   procedure C_Install_Builtin (Step : System.Address);
   pragma Import (C, C_Install_Builtin, "jitrt_install_builtin");

   procedure C_Install_Promote (Step : System.Address);
   pragma Import (C, C_Install_Promote, "jitrt_install_promote");

   function To_I64 is new Ada.Unchecked_Conversion (Long_Float, Interfaces.Integer_64);

   function C_Count_Cold (Slot : System.Address; Threshold : Interfaces.C.unsigned)
     return Interfaces.C.int;
   pragma Import (C, C_Count_Cold, "jitstore_count_cold");

   function C_Count_Call (Slot : System.Address; Start : Interfaces.Integer_64)
     return Interfaces.C.int;
   pragma Import (C, C_Count_Call, "jitstore_count_call");

   function C_State (Slot : System.Address) return Interfaces.C.int;
   pragma Import (C, C_State, "jitstore_state");

   function C_Run (Slot   : System.Address;
                   Worker : Interfaces.C.unsigned;
                   Regs   : System.Address;
                   Out_W  : System.Address;
                   Ctx    : System.Address) return Interfaces.C.int;
   pragma Import (C, C_Run, "jitstore_run");

   function C_Compile (Slot  : System.Address;
                       Words : System.Address;
                       Count : Interfaces.C.size_t) return Interfaces.C.int;
   pragma Import (C, C_Compile, "jitstore_compile");

   procedure C_Reject (Slot : System.Address);
   pragma Import (C, C_Reject, "jitstore_reject");

   function C_Promote (Slot : System.Address) return Interfaces.C.int;
   pragma Import (C, C_Promote, "jitstore_promote");

   procedure C_Reclaim;
   pragma Import (C, C_Reclaim, "jitstore_reclaim");

   procedure C_Set_Verify (On : Interfaces.C.int);
   pragma Import (C, C_Set_Verify, "jitstore_set_verify");

   function C_Report (Buf : System.Address; Cap : Interfaces.C.size_t) return Interfaces.C.size_t;
   pragma Import (C, C_Report, "jitstore_report");

   function To_Word is new Ada.Unchecked_Conversion
     (Interfaces.Unsigned_64, Lang.VM.Tagged_Word.Tagged_Word);

   function C_Alt_Compile (Backend : Interfaces.C.int;
                           Words   : System.Address;
                           Count   : Interfaces.C.size_t) return System.Address;
   pragma Import (C, C_Alt_Compile, "jitalt_compile");

   function C_Alt_Run (Backend : Interfaces.C.int;
                       Handle  : System.Address;
                       Regs    : System.Address;
                       Out_W   : System.Address;
                       Ctx     : System.Address) return Interfaces.C.int;
   pragma Import (C, C_Alt_Run, "jitalt_run");

   procedure C_Alt_Publish (Slot : System.Address; Handle : System.Address);
   pragma Import (C, C_Alt_Publish, "jitalt_publish");

   function C_Alt_Load (Slot : System.Address) return System.Address;
   pragma Import (C, C_Alt_Load, "jitalt_load");

   procedure C_Alt_Install_Float (Step : System.Address);
   pragma Import (C, C_Alt_Install_Float, "jitalt_install_float");

   procedure C_Alt_Install_Objects (Step : System.Address);
   pragma Import (C, C_Alt_Install_Objects, "jitalt_install_objects");

   procedure C_Alt_Install_Calls (Enter   : System.Address;
                                   Leave   : System.Address;
                                   Resume  : System.Address;
                                   Func_Ref : System.Address);
   pragma Import (C, C_Alt_Install_Calls, "jitalt_install_calls");

   procedure C_Alt_Set_Backend (Backend : Interfaces.C.int);
   pragma Import (C, C_Alt_Set_Backend, "jitalt_set_backend");

   function Count_Cold (Slot : Lang.VM.Code.Jit_Slot_Access; Threshold : Natural) return Boolean is
   begin
      return C_Count_Cold (Slot.Native, Interfaces.C.unsigned (Threshold)) /= 0;
    end Count_Cold;

   function Count_Call (Slot : Lang.VM.Code.Jit_Slot_Access; Start : Natural) return Boolean is
   begin
      return C_Count_Call (Slot.Native, Interfaces.Integer_64 (Start)) /= 0;
   end Count_Call;

   function Is_Compiled (Slot : Lang.VM.Code.Jit_Slot_Access) return Boolean is
   begin
      if Slot.Tier = 0 then
         return C_State (Slot.Native) = JITSTORE_Compiled;
      else
         return C_Alt_Load (Slot.Alt'Address) /= System.Null_Address;
      end if;
   end Is_Compiled;

   procedure Select_Tier (Slot : in out Lang.VM.Code.Jit_Slot_Access;
                          Call_Count : Natural;
                          Backedge_Count : Natural;
                          Inst_Count : Natural) is
   begin
      if Call_Count < 10 then
         Slot.Tier := 2;
      elsif Backedge_Count > 100 then
         Slot.Tier := 6;
      elsif Call_Count > 1000 and Inst_Count > 50 then
         Slot.Tier := 3;
      elsif Call_Count > 500 then
         Slot.Tier := 4;
      elsif Inst_Count > 100 then
         Slot.Tier := 1;
      else
         Slot.Tier := 0;
      end if;
   end Select_Tier;

   procedure Compile (Slot : Lang.VM.Code.Jit_Slot_Access; Code : Lang.VM.Code.Code_Access) is
      N  : constant Natural := Code.all'Length;
      W  : Word_Access := new Word_Array (0 .. N * Words_Per_Instr - 1);
      Ok : Boolean := N > 0;

      procedure Put (K      : Natural;
                     Op     : Interfaces.Integer_64;
                     Dst    : Interfaces.Integer_64 := 0;
                     Src1   : Interfaces.Integer_64 := 0;
                     Src2   : Interfaces.Integer_64 := 0;
                     Imm    : Interfaces.Integer_64 := 0;
                     Cmp    : Interfaces.Integer_64 := 0;
                     Target : Interfaces.Integer_64 := 0;
                     Has_F  : Interfaces.Integer_64 := 0;
                     Targ_F : Interfaces.Integer_64 := 0;
                     Sp     : Boolean := False) is
         B : constant Natural := K * Words_Per_Instr;
      begin
         W (B + 0) := Op;
         W (B + 1) := Dst;
         W (B + 2) := Src1;
         W (B + 3) := Src2;
         W (B + 4) := Imm;
         W (B + 5) := Cmp;
         W (B + 6) := Target;
         W (B + 7) := Has_F;
         W (B + 8) := Targ_F;
         W (B + 9) := (if Sp then 1 else 0);
      end Put;
   begin
      for K in 1 .. N loop
         declare
            Ins : Lang.VM.Code.Code_Instr renames Code.all (K);
            I   : constant Natural := K - 1;
            Sp  : constant Boolean := Ins.Safepoint;
         begin
            case Ins.Op is
               when Op_Const_Int =>
                  if Ins.Imm_Int < Small_Min or else Ins.Imm_Int > Small_Max then
                     Ok := False;
                  end if;
                  Put (I, JOp_Const, Dst => Interfaces.Integer_64 (Ins.Dest),
                       Imm => Ins.Imm_Int, Sp => Sp);

               when Op_Move =>
                  Put (I, JOp_Move, Dst => Interfaces.Integer_64 (Ins.Dest),
                       Src1 => Interfaces.Integer_64 (Ins.Src1), Sp => Sp);

               when Op_Add_Int | Op_Sub_Int | Op_Mul_Int =>
                  Put (I,
                       (if Ins.Op = Op_Add_Int then JOp_Add_Int
                        elsif Ins.Op = Op_Sub_Int then JOp_Sub_Int
                        else JOp_Mul_Int),
                       Dst  => Interfaces.Integer_64 (Ins.Dest),
                       Src1 => Interfaces.Integer_64 (Ins.Src1),
                       Src2 => Interfaces.Integer_64 (Ins.Src2),
                       Sp   => Sp);

               when Op_Icmp =>
                  Put (I, JOp_Icmp, Dst => Interfaces.Integer_64 (Ins.Dest),
                       Src1 => Interfaces.Integer_64 (Ins.Src1),
                       Src2 => Interfaces.Integer_64 (Ins.Src2),
                       Cmp  => Cmp_Op'Pos (Ins.Cmp), Sp => Sp);

               when Op_Br =>
                  Put (I, JOp_Br, Src1 => Interfaces.Integer_64 (Ins.Src1),
                       Target => Interfaces.Integer_64 (Ins.Target - 1),
                       Has_F  => 1,
                       Targ_F => Interfaces.Integer_64 (Ins.Target_F - 1), Sp => Sp);

               when Op_Jmp =>
                  Put (I, JOp_Jmp, Target => Interfaces.Integer_64 (Ins.Target - 1), Sp => Sp);

               when Op_Ret =>
                  Put (I, JOp_Ret,
                       Src1 => (if Ins.Has_Src1 then Interfaces.Integer_64 (Ins.Src1) else -1),
                       Sp => Sp);

               when Op_Safepoint =>
                  Put (I, JOp_Safepoint, Sp => Sp);

               when Op_Const_Bool =>
                  Put (I, JOp_Const_Bool, Dst => Interfaces.Integer_64 (Ins.Dest),
                       Imm => (if Ins.Imm_Bool then 1 else 0), Sp => Sp);

               when Op_Const_None =>
                  Put (I, JOp_Const_None, Dst => Interfaces.Integer_64 (Ins.Dest), Sp => Sp);

               when Op_Div_Int | Op_Mod_Int =>
                  Put (I, (if Ins.Op = Op_Div_Int then JOp_Div_Int else JOp_Mod_Int),
                       Dst  => Interfaces.Integer_64 (Ins.Dest),
                       Src1 => Interfaces.Integer_64 (Ins.Src1),
                       Src2 => Interfaces.Integer_64 (Ins.Src2),
                       Sp   => Sp);

               when Op_Const_Float =>
                  Put (I, JOp_Const_Float, Dst => Interfaces.Integer_64 (Ins.Dest),
                       Imm => To_I64 (Ins.Imm_Float), Sp => Sp);

               when Op_Add_Float | Op_Sub_Float | Op_Mul_Float | Op_Div_Float =>
                  Put (I,
                       (if Ins.Op = Op_Add_Float then JOp_Add_Float
                        elsif Ins.Op = Op_Sub_Float then JOp_Sub_Float
                        elsif Ins.Op = Op_Mul_Float then JOp_Mul_Float
                        else JOp_Div_Float),
                       Dst  => Interfaces.Integer_64 (Ins.Dest),
                       Src1 => Interfaces.Integer_64 (Ins.Src1),
                       Src2 => Interfaces.Integer_64 (Ins.Src2),
                       Sp   => Sp);

               when Op_Const_Str | Op_New | Op_FieldGet | Op_FieldSet | Op_RefNew
                  | Op_RefGet | Op_RefSet | Op_VTableNew | Op_DynNew | Op_Drop
                  | Op_Spawn | Op_Send =>
                  Put (I, JOp_Object, Sp => Sp);

               when Op_Self =>
                  if Slot.Tier /= 0 then
                     Put (I, JOp_Object, Sp => Sp);
                  else
                     Put (I, JOp_Self, Dst => Interfaces.Integer_64 (Ins.Dest), Sp => Sp);
                  end if;

               when Op_Receive | Op_FfiCall =>
                  Put (I, JOp_Deopt, Sp => Sp);

                when Op_Call | Op_Call_Indirect | Op_DynCall =>
                   if Ins.Op = Op_Call and then Ins.Builtin = Lang.VM.Code.Bi_Len
                     and then Ins.Args_Count >= 1 and then Slot.Tier = 0
                   then
                      Put (I, JOp_Len, Dst => Interfaces.Integer_64 (Ins.Dest),
                           Src2  => Interfaces.Integer_64 (Ins.Args_First), Cmp => 1,
                           Has_F => (if Ins.Has_Dest then 1 else 0), Sp => Sp);
                   elsif Ins.Op = Op_Call and then Ins.Builtin = Lang.VM.Code.Bi_Int_To_String
                     and then Ins.Args_Count >= 1 and then Slot.Tier = 0
                   then
                      Put (I, JOp_To_String, Dst => Interfaces.Integer_64 (Ins.Dest),
                           Src2  => Interfaces.Integer_64 (Ins.Args_First), Cmp => 1,
                           Has_F => (if Ins.Has_Dest then 1 else 0), Sp => Sp);
                  elsif Ins.Op = Op_Call and then Ins.Builtin /= Lang.VM.Code.Bi_None then
                     Put (I, JOp_Call, Imm => 1, Sp => Sp);
                  elsif Ins.Op = Op_Call then
                     Put (I, JOp_Call,
                          Dst   => Interfaces.Integer_64 (Ins.Dest),
                          Src1  => Interfaces.Integer_64 (Ins.Callee),
                          Src2  => Interfaces.Integer_64 (Ins.Args_First),
                          Cmp   => Interfaces.Integer_64 (Ins.Args_Count),
                          Has_F => (if Ins.Has_Dest then 1 else 0),
                          Imm   => 2,
                          Sp    => Sp);
                  else
                     Put (I, JOp_Call, Imm => 0, Sp => Sp);
                  end if;

               when Op_FuncRef =>
                  Put (I, JOp_Func_Ref, Dst => Interfaces.Integer_64 (Ins.Dest), Sp => Sp);

               when others =>
                  Ok := False;
            end case;
         end;
      end loop;

      if not Ok then
         Free_Words (W);
         if Slot.Tier = 0 then
            C_Reject (Slot.Native);
         end if;
         return;
      end if;

      if Slot.Tier /= 0 then
         C_Alt_Publish (Slot.Alt'Address,
                        C_Alt_Compile (Interfaces.C.int (Slot.Tier), W.all'Address,
                                       Interfaces.C.size_t (N)));
         Free_Words (W);
         return;
      end if;

      declare
         Status : constant Interfaces.C.int :=
           C_Compile (Slot.Native, W.all'Address, Interfaces.C.size_t (N));
         pragma Unreferenced (Status);
      begin
         Free_Words (W);
      end;
   end Compile;

   procedure Promote (Slot : Lang.VM.Code.Jit_Slot_Access) is
      Tier : Interfaces.C.int;
      pragma Unreferenced (Tier);
   begin
      if Slot.Tier /= 0 then
         return;
      end if;
      Tier := C_Promote (Slot.Native);
   end Promote;

   function Set_Tier (Slot : in out Lang.VM.Code.Jit_Slot_Access;
                      Name : String) return Boolean is
   begin
      if Name = "tiered" then
         Slot.Tier := 0;
      elsif Name = "template" then
         Slot.Tier := 1;
      elsif Name = "lazy" then
         Slot.Tier := 2;
      elsif Name = "method" then
         Slot.Tier := 3;
      elsif Name = "normal" then
         Slot.Tier := 4;
      elsif Name = "pre" then
         Slot.Tier := 5;
      elsif Name = "osr" then
         Slot.Tier := 6;
      else
         return False;
      end if;
      return True;
   end Set_Tier;

   function Is_Adaptive (Slot : Lang.VM.Code.Jit_Slot_Access) return Boolean is
   begin
      return Slot.Tier /= 0;
   end Is_Adaptive;

   function Tier_Name (Tier : Natural) return String is
   begin
      case Tier is
         when 0 => return "tiered";
         when 1 => return "template";
         when 2 => return "lazy";
         when 3 => return "method";
         when 4 => return "normal";
         when 5 => return "pre";
         when others => return "osr";
      end case;
   end Tier_Name;

   procedure Install_Runtime (Make_Float  : System.Address;
                              Unbox_Float : System.Address)
   is
   begin
      C_Install (Make_Float, Unbox_Float);
   end Install_Runtime;

   procedure Run_Frame (Slot       : Lang.VM.Code.Jit_Slot_Access;
                        Worker     : Natural;
                        Regs       : System.Address;
                        Env        : System.Address;
                        Self_Word  : Interfaces.Unsigned_64;
                        Start      : Natural;
                        Reductions : in out Natural;
                        Gc_Pending : Boolean;
                        Result     : out Lang.VM.Tagged_Word.Tagged_Word;
                        Resume_At  : out Natural;
                        Kind       : out Outcome)
   is
      Ctx   : aliased Ctx_Array :=
        (Interfaces.Integer_64 (Reductions), (if Gc_Pending then 1 else 0),
         Interfaces.Integer_64 (Start),
         Interfaces.Integer_64 (System.Storage_Elements.To_Integer (Env)),
         Word_To_I64 (Self_Word));
      Out_W : aliased Interfaces.Unsigned_64 := 0;
      RC    : Interfaces.C.int;
   begin
      if Slot.Tier /= 0 then
         RC := C_Alt_Run (Interfaces.C.int (Slot.Tier), C_Alt_Load (Slot.Alt'Address), Regs,
                          Out_W'Address, Ctx'Address);
         if RC /= C_Returned then
            RC := 1;
         end if;
      else
         RC := C_Run (Slot.Native, Interfaces.C.unsigned (Worker), Regs,
                     Out_W'Address, Ctx'Address);
      end if;
      if RC = JIT_Not_Run then
         raise Program_Error with "compiled function has no published code";
      end if;
      Reductions := Natural (Ctx (0));
      if RC = C_Returned then
         Kind := Jit_Returned;
         Result := To_Word (Out_W);
         Resume_At := 0;
      else
         Kind := Jit_Deopt;
         Result := Lang.VM.Tagged_Word.Make_None;
         if Out_W = Interfaces.Unsigned_64'Last then
            Resume_At := Resumed_In_Frame;
         else
            Resume_At := Natural (Out_W);
         end if;
      end if;
   end Run_Frame;

   procedure Install_Calls (Enter    : System.Address;
                            Leave    : System.Address;
                            Resume   : System.Address;
                            Func_Ref : System.Address)
   is
   begin
      C_Install_Calls (Enter, Leave, Resume, Func_Ref);
      C_Alt_Install_Calls (Enter, Leave, Resume, Func_Ref);
   end Install_Calls;

   procedure Install_Objects (Step : System.Address) is
   begin
      C_Install_Objects (Step);
      C_Alt_Install_Objects (Step);
   end Install_Objects;

   procedure Install_Float (Step : System.Address) is
   begin
      C_Install_Float (Step);
      C_Alt_Install_Float (Step);
   end Install_Float;

   function Count_Back_Edge (Slot      : Lang.VM.Code.Jit_Slot_Access;
                             Threshold : Natural) return Boolean is
   begin
      return C_Count_Backedge (Slot.Native, Interfaces.C.unsigned (Threshold)) /= 0;
   end Count_Back_Edge;

   procedure Install_Builtin (Step : System.Address) is
   begin
      C_Install_Builtin (Step);
   end Install_Builtin;

   procedure Install_Promote (Step : System.Address) is
   begin
      C_Install_Promote (Step);
   end Install_Promote;

   package Count_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type        => String,
      Element_Type    => Natural,
      Hash            => Ada.Strings.Hash,
      Equivalent_Keys => "=");

   protected Deopt_Counts is
      procedure Add (Key : String);
      function Snapshot return Count_Maps.Map;
   private
      Counts : Count_Maps.Map;
   end Deopt_Counts;

   protected body Deopt_Counts is
      procedure Add (Key : String) is
         C : constant Count_Maps.Cursor := Counts.Find (Key);
      begin
         if Count_Maps.Has_Element (C) then
            Counts.Replace_Element (C, Count_Maps.Element (C) + 1);
         else
            Counts.Insert (Key, 1);
         end if;
      end Add;

      function Snapshot return Count_Maps.Map is (Counts);
   end Deopt_Counts;

   procedure Count_Deopt (Func : Natural; Op_Name : String) is
   begin
      Deopt_Counts.Add (Ada.Strings.Fixed.Trim (Natural'Image (Func), Ada.Strings.Both)
                        & " " & Op_Name);
   end Count_Deopt;

   function Deopt_Report (Names : Name_List) return String is
      type Entry_Rec is record
         Count : Natural;
         Key   : Ada.Strings.Unbounded.Unbounded_String;
      end record;
      type Entry_Array is array (Positive range <>) of Entry_Rec;

      Snap   : constant Count_Maps.Map := Deopt_Counts.Snapshot;
      N      : constant Natural := Natural (Snap.Length);
      Items  : Entry_Array (1 .. N);
      I      : Natural := 0;
      Result : Ada.Strings.Unbounded.Unbounded_String;
      use Ada.Strings.Unbounded;
   begin
      if N = 0 then
         return "deopts: none";
      end if;

      for C in Snap.Iterate loop
         I := I + 1;
         Items (I) := (Count => Count_Maps.Element (C),
                       Key   => To_Unbounded_String (Count_Maps.Key (C)));
      end loop;

      Result := To_Unbounded_String ("deopts (most frequent first):");
      for Rank in 1 .. Natural'Min (10, N) loop
         declare
            Best : Positive := Rank;
         begin
            for J in Rank + 1 .. N loop
               if Items (J).Count > Items (Best).Count then
                  Best := J;
               end if;
            end loop;
            declare
               Tmp : constant Entry_Rec := Items (Rank);
            begin
               Items (Rank) := Items (Best);
               Items (Best) := Tmp;
            end;

            declare
               Key : constant String := To_String (Items (Rank).Key);
               Sp  : constant Natural := Ada.Strings.Fixed.Index (Key, " ");
               Idx : constant Natural := Natural'Value (Key (Key'First .. Sp - 1));
               Op  : constant String := Key (Sp + 1 .. Key'Last);
               Nm  : constant String :=
                 (if Idx in Names'Range then To_String (Names (Idx)) else "?");
            begin
               Append (Result, ASCII.LF & "  " &
                       Ada.Strings.Fixed.Trim (Natural'Image (Items (Rank).Count),
                                               Ada.Strings.Both)
                       & "  " & Nm & "  " & Op);
            end;
         end;
      end loop;
      return To_String (Result);
   end Deopt_Report;

   procedure Drain is
   begin
      C_Reclaim;
   end Drain;

   procedure Set_Verify (On : Boolean) is
   begin
      C_Set_Verify (if On then 1 else 0);
   end Set_Verify;

   function Report return String is
      Buf : Interfaces.C.char_array (0 .. 255);
      N   : Interfaces.C.size_t;
      pragma Unreferenced (N);
   begin
      N := C_Report (Buf'Address, Buf'Length);
      return Interfaces.C.To_Ada (Buf, Trim_Nul => True);
   end Report;

end Lang.VM.Jit;
