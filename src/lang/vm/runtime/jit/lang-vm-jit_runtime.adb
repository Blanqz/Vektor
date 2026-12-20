with Ada.Unchecked_Conversion;
with Interfaces;
with Interfaces.C;
with System.Storage_Elements;
with Lang.VM.Code;
with Lang.VM.Jit;
with Lang.VM.Tagged_Word;
with Lang.VM.Transformation; use Lang.VM.Transformation;

package body Lang.VM.Jit_Runtime is

   use type Interfaces.Integer_64;

   use type Interfaces.C.int;
   use type System.Storage_Elements.Integer_Address;

   type Env_Access is access all Env;
   type Machine_Access is access all Lang.VM.Machine.Machine;
   type U64_Access is access all Interfaces.Unsigned_64;

   function To_Env is new Ada.Unchecked_Conversion (System.Address, Env_Access);
   function To_Machine is new Ada.Unchecked_Conversion (System.Address, Machine_Access);
   function To_Slot_Access is new Ada.Unchecked_Conversion
     (System.Address, Lang.VM.Code.Jit_Slot_Access);
   function To_U64_Ptr is new Ada.Unchecked_Conversion (System.Address, U64_Access);
   function To_Word is new Ada.Unchecked_Conversion
     (Interfaces.Unsigned_64, Lang.VM.Tagged_Word.Tagged_Word);
   function From_Word is new Ada.Unchecked_Conversion
     (Lang.VM.Tagged_Word.Tagged_Word, Interfaces.Unsigned_64);
   type Addr_Access is access all System.Address;
   type I64_Access is access all Interfaces.Integer_64;
   function To_Addr_Ptr is new Ada.Unchecked_Conversion (System.Address, Addr_Access);
   function To_I64_Ptr is new Ada.Unchecked_Conversion (System.Address, I64_Access);
   function To_Double is new Ada.Unchecked_Conversion
     (Interfaces.Unsigned_64, Long_Float);
   function From_Double is new Ada.Unchecked_Conversion
     (Long_Float, Interfaces.Unsigned_64);

   function Make_Float_Callback (Env_Addr : System.Address;
                                 Bits     : Interfaces.Unsigned_64;
                                 Out_W    : System.Address) return Interfaces.C.int
     with Convention => C;

   function Make_Float_Callback (Env_Addr : System.Address;
                                 Bits     : Interfaces.Unsigned_64;
                                 Out_W    : System.Address) return Interfaces.C.int
   is
      E : constant Env_Access := To_Env (Env_Addr);
   begin
      To_U64_Ptr (Out_W).all :=
        From_Word (Lang.VM.Machine.Make_Float
                     (To_Machine (E.M).all, E.P, To_Double (Bits)));
      return 0;
   exception
      when others =>
         return 1;
   end Make_Float_Callback;

   function Unbox_Float_Callback (Env_Addr : System.Address;
                                  Word     : Interfaces.Unsigned_64;
                                  Bits     : System.Address) return Interfaces.C.int
     with Convention => C;

   function Unbox_Float_Callback (Env_Addr : System.Address;
                                  Word     : Interfaces.Unsigned_64;
                                  Bits     : System.Address) return Interfaces.C.int
   is
      E : constant Env_Access := To_Env (Env_Addr);
   begin
      To_U64_Ptr (Bits).all :=
        From_Double (Lang.VM.Machine.Unbox_Float (E.P, To_Word (Word)));
      return 0;
   exception
      when others =>
         return 1;
   end Unbox_Float_Callback;

   function Float_Step_Callback (Env_Addr : System.Address;
                                 Op       : Interfaces.Integer_64;
                                 A, B     : Interfaces.Unsigned_64;
                                 Out_W    : System.Address) return Interfaces.C.int
     with Convention => C;

   function Float_Step_Callback (Env_Addr : System.Address;
                                 Op       : Interfaces.Integer_64;
                                 A, B     : Interfaces.Unsigned_64;
                                 Out_W    : System.Address) return Interfaces.C.int
   is
      E : constant Env_Access := To_Env (Env_Addr);
   begin
      if Op = 4 then
         To_U64_Ptr (Out_W).all :=
           From_Word (Lang.VM.Machine.Make_Float (To_Machine (E.M).all, E.P, To_Double (A)));
         return 0;
      end if;
      declare
         X : constant Long_Float := Lang.VM.Machine.Unbox_Float (E.P, To_Word (A));
         Y : constant Long_Float := Lang.VM.Machine.Unbox_Float (E.P, To_Word (B));
         R : Long_Float;
      begin
         case Op is
            when 0      => R := X + Y;
            when 1      => R := X - Y;
            when 2      => R := X * Y;
            when 3      =>
               if Y = 0.0 then
                  return 1;
               end if;
               R := X / Y;
            when others => return 1;
         end case;
         To_U64_Ptr (Out_W).all :=
           From_Word (Lang.VM.Machine.Make_Float (To_Machine (E.M).all, E.P, R));
         return 0;
      end;
   exception
      when others =>
         return 1;
   end Float_Step_Callback;

   function Promote_Callback (Env_Addr : System.Address;
                              Owner    : System.Address) return Interfaces.C.int
     with Convention => C;

   function Promote_Callback (Env_Addr : System.Address;
                              Owner    : System.Address) return Interfaces.C.int
   is
      E    : constant Env_Access := To_Env (Env_Addr);
      Mach : constant Machine_Access := To_Machine (E.M);
      Slot : constant Lang.VM.Code.Jit_Slot_Access := To_Slot_Access (Owner);
   begin
      Mach.Shared.Gate.Promote (Slot);
      return 0;
   exception
      when others =>
         return 1;
   end Promote_Callback;

   function Builtin_Step_Callback (Env_Addr : System.Address;
                                   Op       : Interfaces.Integer_64;
                                   A        : Interfaces.Unsigned_64;
                                   Out_W    : System.Address) return Interfaces.C.int
     with Convention => C;

   function Builtin_Step_Callback (Env_Addr : System.Address;
                                   Op       : Interfaces.Integer_64;
                                   A        : Interfaces.Unsigned_64;
                                   Out_W    : System.Address) return Interfaces.C.int
   is
      E    : constant Env_Access := To_Env (Env_Addr);
      Mach : constant Machine_Access := To_Machine (E.M);
      W    : constant Lang.VM.Tagged_Word.Tagged_Word := To_Word (A);
   begin
      case Op is
         when 0 =>
            To_U64_Ptr (Out_W).all :=
              From_Word (Lang.VM.Tagged_Word.Make_Small_Int
                           (Lang.VM.Machine.Text_Length (E.P, W)));
         when 1 =>
            To_U64_Ptr (Out_W).all :=
              From_Word (Lang.VM.Machine.Int_To_Text (Mach.all, E.P, W));
         when others =>
            return 1;
      end case;
      return 0;
   exception
      when others =>
         return 1;
   end Builtin_Step_Callback;

   function Plus (A : System.Address; Bytes : Integer) return System.Address
   is (System.Storage_Elements.To_Address
         (System.Storage_Elements.To_Integer (A) + System.Storage_Elements.Integer_Address (Bytes)));

   procedure Refresh_Gc (Ctx : System.Address; P : Lang.VM.Machine.Process_Access) is
   begin
      To_I64_Ptr (Plus (Ctx, 8)).all := (if P.GC_Pending then 1 else 0);
   end Refresh_Gc;

   procedure Refresh_View (E : in out Env) is
      M : constant Machine_Access := To_Machine (E.M);
   begin
      E.View := (Frames     => E.P.Frames.all'Address,
                 Frames_Len => Interfaces.Integer_64 (E.P.Frames.all'Length),
                 Stack      => E.P.Stack.all'Address,
                 Stack_Len  => Interfaces.Integer_64 (E.P.Stack.all'Length),
                 Depth      => E.P.Depth'Address,
                 Sp         => E.P.Sp'Address,
                 Args       => M.Prog.Args.all'Address,
                 Calls      => M.Prog.Calls.all'Address,
                 Calls_Len  => Interfaces.Integer_64 (M.Prog.Calls.all'Length),
                 Zero       => From_Word (Lang.VM.Tagged_Word.Make_Small_Int (0)));
   end Refresh_View;

   function View_Stale (E : Env) return Boolean is
      use type System.Address;
      use type Interfaces.Integer_64;
      M : constant Machine_Access := To_Machine (E.M);
   begin
      return E.View.Frames /= E.P.Frames.all'Address
        or else E.View.Frames_Len /= Interfaces.Integer_64 (E.P.Frames.all'Length)
        or else E.View.Stack /= E.P.Stack.all'Address
        or else E.View.Stack_Len /= Interfaces.Integer_64 (E.P.Stack.all'Length)
        or else E.View.Args /= M.Prog.Args.all'Address
        or else E.View.Calls /= M.Prog.Calls.all'Address
        or else E.View.Calls_Len /= Interfaces.Integer_64 (M.Prog.Calls.all'Length);
   end View_Stale;

   function Make_Env (M : System.Address; P : Lang.VM.Machine.Process_Access) return Env is
      E : Env := (View => (others => <>), M => M, P => P);
   begin
      Refresh_View (E);
      return E;
   end Make_Env;

   function Enter_Callback (Env_Addr : System.Address;
                            Idx      : Interfaces.Integer_64;
                            Ctx      : System.Address;
                            Res      : System.Address) return Interfaces.C.int
     with Convention => C;

   function Enter_Callback (Env_Addr : System.Address;
                            Idx      : Interfaces.Integer_64;
                            Ctx      : System.Address;
                            Res      : System.Address) return Interfaces.C.int
    is
       E    : constant Env_Access := To_Env (Env_Addr);
       Ok   : Boolean;
       Slot : System.Address;
       Regs : System.Address;
       Found: Boolean;
       TId  : Transformation_Id;
       Cat  : Legality_Category;
    begin
       TId := Find_Transformation_For_Function (Natural (Idx), Found);
       if Found then
          Cat := Prove_Legality (TId);
          if Cat = Rejected then
             Refresh_View (E.all);
             return 1;
          end if;
          if Any_Guard_Invalid (TId) then
             Refresh_View (E.all);
             return 1;
          end if;
       end if;

       Lang.VM.Machine.Jit_Enter (To_Machine (E.M).all, E.P, Natural (Idx), Ok, Slot, Regs);
       if not Ok then
          Refresh_View (E.all);
          return 1;
       end if;
       To_Addr_Ptr (Res).all := Slot;
       To_Addr_Ptr (Plus (Res, 8)).all := Regs;
       Refresh_Gc (Ctx, E.P);
       Refresh_View (E.all);
       return 0;
    exception
       when others =>
          Refresh_View (E.all);
          return 1;
    end Enter_Callback;

   function Leave_Callback (Env_Addr : System.Address;
                            Ctx      : System.Address;
                            Value    : Interfaces.Unsigned_64) return System.Address
      with Convention => C;

   function Leave_Callback (Env_Addr : System.Address;
                            Ctx      : System.Address;
                            Value    : Interfaces.Unsigned_64) return System.Address
     is
       E    : constant Env_Access := To_Env (Env_Addr);
       Regs : System.Address;
    begin
       Lang.VM.Machine.Jit_Leave (E.P, To_Word (Value), Regs);
       Refresh_Gc (Ctx, E.P);
       Refresh_View (E.all);
       declare
          Txn      : constant Transaction_Id := Begin_Transaction (Transformation_Id'First);
          Local_Cnt: Natural := Natural (E.P.Sp - E.P.Frames (E.P.Depth).Base);
          Stack_Cnt: Natural := Natural (E.P.Sp);
       begin
          Record_Statepoint
            (Txn       => Txn,
             Pc        => Natural (E.P.Frames (E.P.Depth).Pc),
             Frame_Depth => E.P.Depth,
             Local_Count => Local_Cnt,
             Stack_Count => Stack_Cnt,
             Object_Count => 0,
             Pending_Exception => False,
             Reduction_Count => Natural (E.P.Reductions));
          Rollback_Transaction (Txn);
       end;

       return Regs;
    end Leave_Callback;

   procedure Resume_Callback (Env_Addr : System.Address; Pc : Interfaces.Integer_64)
     with Convention => C;

   procedure Resume_Callback (Env_Addr : System.Address; Pc : Interfaces.Integer_64) is
      E : constant Env_Access := To_Env (Env_Addr);
   begin
      Lang.VM.Machine.Jit_Resume (E.P, Natural (Pc));
   end Resume_Callback;

   function Func_Ref_Callback (Env_Addr : System.Address; Idx : Interfaces.Integer_64)
     return Interfaces.C.int
     with Convention => C;

   function Func_Ref_Callback (Env_Addr : System.Address; Idx : Interfaces.Integer_64)
     return Interfaces.C.int
   is
      E : constant Env_Access := To_Env (Env_Addr);
   begin
      if Lang.VM.Machine.Jit_Func_Ref (To_Machine (E.M).all, E.P, Natural (Idx)) then
         Refresh_View (E.all);
         return 0;
      end if;
      Refresh_View (E.all);
      return 1;
   exception
      when others =>
         Refresh_View (E.all);
         return 1;
   end Func_Ref_Callback;

   function Object_Step_Callback (Env_Addr : System.Address;
                                  Idx      : Interfaces.Integer_64;
                                  Ctx      : System.Address) return Interfaces.C.int
     with Convention => C;

   function Object_Step_Callback (Env_Addr : System.Address;
                                  Idx      : Interfaces.Integer_64;
                                  Ctx      : System.Address) return Interfaces.C.int
   is
      E  : constant Env_Access := To_Env (Env_Addr);
      Ok : Boolean;
   begin
      Ok := Lang.VM.Machine.Jit_Object_Step (To_Machine (E.M).all, E.P, Natural (Idx));
      Refresh_Gc (Ctx, E.P);
      if View_Stale (E.all) then
         Refresh_View (E.all);
      end if;
      return (if Ok then 0 else 1);
   exception
      when others =>
         Refresh_View (E.all);
         return 1;
   end Object_Step_Callback;

begin
   Lang.VM.Jit.Install_Runtime (Make_Float_Callback'Address,
                                Unbox_Float_Callback'Address);
   Lang.VM.Jit.Install_Calls (Enter_Callback'Address,
                              Leave_Callback'Address,
                              Resume_Callback'Address,
                              Func_Ref_Callback'Address);
   Lang.VM.Jit.Install_Objects (Object_Step_Callback'Address);
   Lang.VM.Jit.Install_Float (Float_Step_Callback'Address);
   Lang.VM.Jit.Install_Promote (Promote_Callback'Address);
   Lang.VM.Jit.Install_Builtin (Builtin_Step_Callback'Address);
end Lang.VM.Jit_Runtime;
