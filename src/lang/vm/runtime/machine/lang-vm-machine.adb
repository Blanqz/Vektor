with Ada.Exceptions;
with Ada.Text_IO; use Ada.Text_IO;
with Ada.Text_IO;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Characters.Handling;
with Ada.Real_Time;
with Ada.Numerics.Long_Elementary_Functions;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Ada.Unchecked_Deallocation;
with Ada.Unchecked_Conversion;
with Lang.VM.Allocator; use Lang.VM.Allocator;
with Lang.VM.Jit_Runtime;
with Lang.VM.Jit;
with Lang.VM.Specialization;
use type Lang.VM.Specialization.Kernel_Status;
use type Lang.VM.Jit.Outcome;
with Lang.VM.Meta_Profiling;
with Lang.VM.Execution_Strategy;
with System.Storage_Elements;
with Interfaces;            use Interfaces;
with Lang.VM.IR;            use Lang.VM.IR;
with Lang.VM.Code;
with Lang.VM.Tagged_Word;
with Lang.VM.Box_Header; use Lang.VM.Box_Header;
with Lang.VM.Platform;
with System;
with Interfaces.C;
with Interfaces.C.Strings;

with Ada.Streams;
with Ada.Streams.Stream_IO;
with Ada.Directories;
with Ada.Environment_Variables;
with GNAT.Sockets;
with Ada.Long_Float_Text_IO;

package body Lang.VM.Machine is

   function Format_Decimal (V : Long_Float) return String is separate;

   use Lang.VM.Tagged_Word;

   Mono_Epoch : constant Ada.Real_Time.Time := Ada.Real_Time.Clock;

   function Index_Text (I : Integer_64) return String is
     (Ada.Strings.Fixed.Trim (Integer_64'Image (I), Ada.Strings.Left));

   procedure C_Exit (Code : Interfaces.C.int);
   pragma Import (C, C_Exit, "exit");

   function Utf8_Of (CP : Integer_64) return String is separate;

   use type VC.Builtin_Id;
   use VC;
   use System;
   use Interfaces.C;
   use Interfaces.C.Strings;

   Zero : constant TW := Make_Small_Int (0);


   protected body Registry_Type is

      procedure Register (P : Process_Access; Workers : Positive;
                          Pid : out Natural; Worker : out Positive) is
         Best : Positive := 1;
      begin
         for W in 2 .. Workers loop
            if Assigned (W) < Assigned (Best) then
               Best := W;
            end if;
         end loop;
         Procs.Append (P);
         Statuses.Append (P.Status);
         Pid := Natural (Procs.Length);
         P.Id := Pid;
         P.Assigned_Thread := Best;
         Assigned (Best) := Assigned (Best) + 1;
         Worker := Best;
      end Register;

      function Lookup (Pid : Natural) return Process_Access is
      begin
         if Pid >= 1 and then Pid <= Natural (Procs.Length) then
            return Procs (Pid);
         end if;
         return null;
      end Lookup;

      procedure Retire (Pid : Natural; Result : TW) is
         P : constant Process_Access := Procs (Pid);
      begin
         Assigned (P.Assigned_Thread) := Assigned (P.Assigned_Thread) - 1;
         if Pid = 1 then
            Main_Value := Result;
         end if;
         Procs.Replace_Element (Pid, null);
         Statuses.Replace_Element (Pid, Proc_Dead);
      end Retire;

      function Main_Result return TW is
      begin
         if Natural (Procs.Length) >= 1 and then Procs (1) /= null then
            return Procs (1).Result;
         end if;
         return Main_Value;
      end Main_Result;

      procedure Route (Pid : Natural; Proc : out Process_Access; Owner : out Natural) is
      begin
         Proc := null;
         Owner := 0;
         if Pid >= 1 and then Pid <= Natural (Procs.Length)
           and then Procs (Pid) /= null
         then
            Proc := Procs (Pid);
            Owner := Proc.Assigned_Thread;
         end if;
      end Route;

      function Owner_Of (Pid : Natural) return Natural is
      begin
         if Pid >= 1 and then Pid <= Natural (Procs.Length) then
            return Procs (Pid).Assigned_Thread;
         end if;
         return 0;
      end Owner_Of;

      procedure Reassign (Pid : Natural; Worker : Positive) is
         P : constant Process_Access := Procs (Pid);
      begin
         Assigned (P.Assigned_Thread) := Assigned (P.Assigned_Thread) - 1;
         P.Assigned_Thread := Worker;
         Assigned (Worker) := Assigned (Worker) + 1;
         Moves := Moves + 1;
      end Reassign;

      procedure Set_Status (Pid : Natural; Status : Process_Status) is
      begin
         if Pid >= 1 and then Pid <= Natural (Statuses.Length) then
            Statuses (Pid) := Status;
         end if;
      end Set_Status;

      function Status_Of (Pid : Natural) return Process_Status is
      begin
         if Pid >= 1 and then Pid <= Natural (Statuses.Length) then
            return Statuses (Pid);
         end if;
         return Proc_Dead;
      end Status_Of;

      function Migrations return Natural is
      begin
         return Moves;
      end Migrations;

      procedure Note_Violation is
      begin
         Violations_Count := Violations_Count + 1;
      end Note_Violation;

      function Violations return Natural is
      begin
         return Violations_Count;
      end Violations;

      function First return Process_Access is
      begin
         if Procs.Is_Empty then
            return null;
         end if;
         return Procs.First_Element;
      end First;

      function Count return Natural is
      begin
         return Natural (Procs.Length);
      end Count;

      procedure Net_Open (Sock : GNAT.Sockets.Socket_Type; Handle : out Natural) is
      begin
         Net_Socks.Append (new GNAT.Sockets.Socket_Type'(Sock));
         Net_Live.Append (True);
         Handle := Natural (Net_Socks.Length);
      end Net_Open;

      procedure Net_Get (Handle : Integer; Sock : out GNAT.Sockets.Socket_Type;
                         Usable : out Boolean) is
      begin
         if Handle >= 1 and then Handle <= Natural (Net_Socks.Length) then
            Sock := Net_Socks (Handle).all;
            Usable := Net_Live (Handle);
         else
            Usable := False;
         end if;
      end Net_Get;

      procedure Net_Retire (Handle : Integer) is
      begin
         if Handle >= 1 and then Handle <= Natural (Net_Live.Length) then
            Net_Live (Handle) := False;
         end if;
      end Net_Retire;

   end Registry_Type;

   protected body Sleeper_Type is

      procedure Signal is
      begin
         Signaled := True;
      end Signal;

      entry Wait when Signaled is
      begin
         Signaled := False;
      end Wait;

   end Sleeper_Type;

   protected body Dispatch_Type is

      procedure Start (Workers : Positive) is
      begin
         Total := Workers;
         Active := Workers;
         Exited := 0;
         Done := False;
         Clock_Now := 0;
         for I in Waiting'Range loop
            Waiting (I) := False;
            Deadlines (I) := Natural'Last;
         end loop;
      end Start;

      function Worker_Count return Natural is
      begin
         return Total;
      end Worker_Count;

      function Now return Natural is
      begin
         return Clock_Now;
      end Now;

      procedure Advance (Delta_Reductions : Natural; Wake : out Worker_Flags) is
      begin
         Wake := (others => False);
         Clock_Now := Clock_Now + Delta_Reductions;
         for W in 1 .. Total loop
            if Waiting (W) and then Deadlines (W) <= Clock_Now then
               Waiting (W) := False;
               Deadlines (W) := Natural'Last;
               Active := Active + 1;
               Wake (W) := True;
            end if;
         end loop;
      end Advance;

      procedure Post (Worker : Positive; Item : Inbound; Wake : out Worker_Flags) is
      begin
         Wake := (others => False);
         Inbox (Worker).Append (Item);
         if Waiting (Worker) then
            Waiting (Worker) := False;
            Deadlines (Worker) := Natural'Last;
            Active := Active + 1;
            Wake (Worker) := True;
         end if;
      end Post;

      procedure Take (Worker : Positive; Items : out Inbound_Vectors.Vector) is
      begin
         Items.Clear;
         Items.Move (Source => Inbox (Worker));
      end Take;

      procedure Go_Idle (Worker : Positive; Deadline : Natural;
                         Finished, Sleeping : out Boolean; Wake : out Worker_Flags) is
         Earliest  : Natural := Natural'Last;
         Woke_Self : Boolean := False;
      begin
         Finished := False;
         Sleeping := False;
         Wake := (others => False);
         if not Inbox (Worker).Is_Empty then
            return;
         end if;
         Waiting (Worker) := True;
         Deadlines (Worker) := Deadline;
         Active := Active - 1;
         Sleeping := True;
         if Active > 0 then
            return;
         end if;
         for W in 1 .. Total loop
            if Waiting (W) and then Deadlines (W) < Earliest then
               Earliest := Deadlines (W);
            end if;
         end loop;
         if Earliest = Natural'Last then
            Done := True;
            Finished := True;
            Sleeping := False;
            for W in 1 .. Total loop
               if Waiting (W) then
                  Wake (W) := True;
               end if;
            end loop;
            return;
         end if;
         if Earliest > Clock_Now then
            Clock_Now := Earliest;
         end if;
         for W in 1 .. Total loop
            if Waiting (W) and then Deadlines (W) <= Clock_Now then
               Waiting (W) := False;
               Deadlines (W) := Natural'Last;
               Active := Active + 1;
               if W = Worker then
                  Woke_Self := True;
               else
                  Wake (W) := True;
               end if;
            end if;
         end loop;
         if Woke_Self then
            Sleeping := False;
         end if;
      end Go_Idle;

      function Finished return Boolean is
      begin
         return Done;
      end Finished;

      procedure Exit_Worker is
      begin
         Exited := Exited + 1;
      end Exit_Worker;

      entry Join when Exited >= Total is
      begin
         null;
      end Join;

   end Dispatch_Type;

   protected body Jit_Gate_Type is

      procedure Compile (Slot : Lang.VM.Code.Jit_Slot_Access;
                         Code : Lang.VM.Code.Code_Access) is
      begin
         Lang.VM.Jit.Compile (Slot, Code);
      end Compile;

      procedure Promote (Slot : Lang.VM.Code.Jit_Slot_Access) is
      begin
         Lang.VM.Jit.Promote (Slot);
      end Promote;

   end Jit_Gate_Type;

   protected body Console_Type is

      procedure Put_Line (S : String) is
      begin
         Ada.Text_IO.Put_Line (S);
      end Put_Line;

      procedure Put_Error_Line (S : String) is
      begin
         Ada.Text_IO.Put_Line (Ada.Text_IO.Standard_Error, S);
      end Put_Error_Line;

      procedure Flush_All is
      begin
         Ada.Text_IO.Flush (Ada.Text_IO.Standard_Output);
         Ada.Text_IO.Flush (Ada.Text_IO.Standard_Error);
      end Flush_All;

      procedure Read_Line (Line : out Unbounded_String) is
      begin
         Line := To_Unbounded_String (Ada.Text_IO.Get_Line);
      end Read_Line;

   end Console_Type;

   protected body Interp_Lock_Type is

      entry Acquire when not Held is
      begin
         Held := True;
      end Acquire;

      procedure Release is
      begin
         Held := False;
      end Release;

   end Interp_Lock_Type;


   function Text_Length (P : Process_Access; W : TW) return Interfaces.Integer_64 is
      S : constant Natural := Str_Slot (P, W);
   begin
      return Interfaces.Integer_64 (if S > 0 then Lang.VM.Text.Length (Allocator.Text_Of (P, S)) else 0);
   end Text_Length;

   function Int_To_Text (M : in out Machine; P : Process_Access; W : TW) return TW is
      Img  : constant String :=
        (if W = Make_None then "none"
         else Ada.Strings.Fixed.Trim (Interfaces.Integer_64'Image (Unbox_Int (P, W)),
                                      Ada.Strings.Left));
      Slot : constant Natural := Allocator.Alloc_Str (M, P);
   begin
      Lang.VM.Text.Assign (Str_At (P, Slot).Chars, Img);
      Allocator.Promote_To_Large (P, Slot);
      return Str_Ptr (Slot);
   end Int_To_Text;

   function Str_Ptr (Slot : Natural) return TW is
     (Make_Heap_Ptr (Unsigned_64 (Slot) * 16));

   function Take_Fields (M : in out Machine; N : Natural) return Value_Array_Access is
   begin
      if N in 1 .. Field_Pool_Max and then M.Fields_Pool /= null
        and then M.Fields_Pool.Count (N) > 0
      then
         declare
            Top : constant Natural := M.Fields_Pool.Count (N);
            F   : constant Value_Array_Access := M.Fields_Pool.Items (N, Top);
         begin
            M.Fields_Pool.Items (N, Top) := null;
            M.Fields_Pool.Count (N) := Top - 1;
            return F;
         end;
      end if;
      return new Value_Array (1 .. N);
   end Take_Fields;

   procedure Recycle_Fields (M : in out Machine; A : in out Value_Array_Access) is
   begin
      if A = null then
         return;
      end if;
      declare
         N : constant Natural := A.all'Length;
      begin
         if N in 1 .. Field_Pool_Max then
            if M.Fields_Pool = null then
               M.Fields_Pool := new Field_Pool_Type;
            end if;
            if M.Fields_Pool.Count (N) < Field_Pool_Depth then
               M.Fields_Pool.Count (N) := M.Fields_Pool.Count (N) + 1;
               M.Fields_Pool.Items (N, M.Fields_Pool.Count (N)) := A;
               A := null;
               return;
            end if;
         end if;
      end;
      Free_Values (A);
   end Recycle_Fields;

   function Obj_Ptr (Slot : Natural) return TW is
     (Make_Heap_Ptr (Unsigned_64 (Slot) * 16 + 8));

   function Box_Ptr (Slot : Natural) return TW is
     (Make_Box_Ptr (Unsigned_64 (Slot) * 8));

   function Obj_At (P : Process_Access; I : Natural) return access Obj_Entry is separate;

   function VT_At (P : Process_Access; I : Natural) return access VTable_Entry is separate;

   function Box_At (P : Process_Access; I : Natural) return access Box_Entry is separate;

   function Str_At (P : Process_Access; I : Natural) return access Str_Entry is separate;

   function Str_Slot (P : Process_Access; W : TW) return Natural is separate;

   function Obj_Slot (P : Process_Access; W : TW) return Natural is separate;

   procedure Note_Field_Store (P : Process_Access; O : Natural; W : TW) is separate;

   function Box_Slot (P : Process_Access; W : TW) return Natural is separate;

   function Chars_Of (P : Process_Access; W : TW) return Unbounded_String is separate;

   procedure Verify_Roots (M : in out Machine) is separate;


   function Make_Float (M : in out Machine; P : Process_Access; Value : Long_Float) return TW is separate;

   function Unbox_Float (P : Process_Access; W : TW) return Long_Float is separate;



   function Make_Int (M : in out Machine; P : Process_Access; Value : Interfaces.Integer_64) return TW is separate;

   function Unbox_Int (P : Process_Access; W : TW) return Interfaces.Integer_64 is separate;

   function Is_Int_Box (P : Process_Access; W : TW) return Boolean is separate;

   function Is_Float_Box (P : Process_Access; W : TW) return Boolean is separate;

   function Is_Int_Like (P : Process_Access; W : TW) return Boolean is separate;

   function To_U64 is new Ada.Unchecked_Conversion (Interfaces.Integer_64, Interfaces.Unsigned_64);
   function To_I64 is new Ada.Unchecked_Conversion (Interfaces.Unsigned_64, Interfaces.Integer_64);

   function Checked_Add (A, B : Interfaces.Integer_64) return Interfaces.Integer_64 is separate;

   function Checked_Sub (A, B : Interfaces.Integer_64) return Interfaces.Integer_64 is separate;

   function Checked_Mul (A, B : Interfaces.Integer_64) return Interfaces.Integer_64 is separate;

   function Checked_Div (A, B : Interfaces.Integer_64) return Interfaces.Integer_64 is separate;

   function Checked_Rem (A, B : Interfaces.Integer_64) return Interfaces.Integer_64 is separate;

   function Deep_Copy (M : in out Machine; SrcP, DstP : Process_Access; W : TW) return TW is separate;

   procedure Mail_Push (P : Process_Access; E : Mail_Entry) is separate;
   function Mail_Take_At (P : Process_Access; Index : Natural) return Mail_Entry is separate;
   procedure Mail_Discard (P : Process_Access) is separate;


   procedure Push_Frame (M       : in out Machine;
                         P        : Process_Access;
                         Fn_Index : Natural;
                         Extent   : Natural;
                         Has_Ret  : Boolean;
                         Ret_Dest : Natural;
                         Base     : out Natural) is separate;

   procedure Jit_Enter (M    : in out Machine;
                        P    : Process_Access;
                        Idx  : Natural;
                        Ok   : out Boolean;
                        Slot : out System.Address;
                        Regs : out System.Address) is separate;
   procedure Jit_Leave (P : Process_Access; Value : TW; Regs : out System.Address) is separate;
   procedure Jit_Resume (P : Process_Access; Pc0 : Natural) is separate;
   function Jit_Func_Ref (M : in out Machine; P : Process_Access; Idx : Natural) return Boolean
     is separate;
   function Func_Index (M : Machine; Name : String) return Natural is separate;

   function Find_Process (M : Machine; Pid : Natural) return Process_Access is separate;
   function Mail_At (P : Process_Access; Index : Natural) return Mail_Entry is
   begin
      return P.Mail (((P.Mail_Head + Index) mod P.Mail.all'Length) + 1);
   end Mail_At;

   function Mail_Matches (E : Mail_Entry; Pattern : TW) return Boolean is
   begin
      if Is_Heap_Pointer (E.Root) or else Is_Box (E.Root) then
         return False;
      end if;
      return E.Root = Pattern;
   end Mail_Matches;

   procedure Signal_Workers (S : Shared_Access; Wake : Worker_Flags) is
   begin
      for W in Worker_Index loop
         if Wake (W) then
            S.Sleepers (W).Signal;
         end if;
      end loop;
   end Signal_Workers;

   procedure Post_Item (S : Shared_Access; Worker : Positive; Item : Inbound) is
      Wake : Worker_Flags;
   begin
      S.Dispatch.Post (Worker, Item, Wake);
      Signal_Workers (S, Wake);
   end Post_Item;

   procedure Advance_Clock (S : Shared_Access; Delta_Reductions : Natural) is
      Wake : Worker_Flags;
   begin
      S.Dispatch.Advance (Delta_Reductions, Wake);
      Signal_Workers (S, Wake);
   end Advance_Clock;

   procedure Set_Status (M : Machine; P : Process_Access; S : Process_Status) is
      Old : constant Process_Status := P.Status;
   begin
      P.Status := S;
      M.Shared.Registry.Set_Status (P.Id, S);
      if Old = Proc_Runnable and then S /= Proc_Runnable then
         M.Sched.Runnable := M.Sched.Runnable - 1;
      elsif Old /= Proc_Runnable and then S = Proc_Runnable then
         M.Sched.Runnable := M.Sched.Runnable + 1;
         if not P.Queued then
            M.Sched.Runq.Append (P);
            P.Queued := True;
         end if;
      end if;
   end Set_Status;

   procedure Drain_Inbox (M : in out Machine) is separate;
   function Send_Message (M : in out Machine; Src : Process_Access;
                          Target_Pid : Natural; Value : TW) return Boolean is separate;
   function Now (M : Machine) return Natural is separate;
   function Take_Message (M : in out Machine; P : Process_Access; Index : Natural) return TW is separate;
   procedure Give_Work (M : in out Machine; Thief : Natural) is separate;


   procedure Timer_Push (M : Machine; Pid, Deadline, Gen : Natural) is
      T : Timer_Vectors.Vector renames M.Sched.Timers;
      I : Positive;
   begin
      T.Append (Timer_Entry'(Deadline => Deadline, Pid => Pid, Gen => Gen));
      I := Positive (T.Length);
      while I > 1 loop
         declare
            Parent : constant Positive := I / 2;
            Tmp    : constant Timer_Entry := T (Parent);
         begin
            exit when T (Parent).Deadline <= T (I).Deadline;
            T (Parent) := T (I);
            T (I) := Tmp;
            I := Parent;
         end;
      end loop;
   end Timer_Push;

   procedure Timer_Pop (T : in out Timer_Vectors.Vector) is
      N : constant Natural := Natural (T.Length);
      I : Positive := 1;
   begin
      if N = 1 then
         T.Clear;
         return;
      end if;
      T (1) := T (N);
      T.Delete_Last;
      loop
         declare
            L        : constant Natural := 2 * I;
            R        : constant Natural := L + 1;
            Smallest : Positive := I;
            Count    : constant Natural := Natural (T.Length);
         begin
            if L <= Count and then T (L).Deadline < T (Smallest).Deadline then
               Smallest := L;
            end if;
            if R <= Count and then T (R).Deadline < T (Smallest).Deadline then
               Smallest := R;
            end if;
            exit when Smallest = I;
            declare
               Tmp : constant Timer_Entry := T (I);
            begin
               T (I) := T (Smallest);
               T (Smallest) := Tmp;
               I := Smallest;
            end;
         end;
      end loop;
   end Timer_Pop;

   function Timer_Valid (M : Machine; E : Timer_Entry) return Boolean is
      Owner : Natural;
      Proc  : Process_Access;
   begin
      M.Shared.Registry.Route (E.Pid, Proc, Owner);
      return Proc /= null and then Owner = M.Worker_Id
        and then Proc.Status = Proc_Blocked
        and then Proc.Blocked_Until = E.Deadline
        and then Proc.Timer_Gen = E.Gen;
   end Timer_Valid;

   function Timer_Earliest (M : Machine) return Natural is
      T : Timer_Vectors.Vector renames M.Sched.Timers;
   begin
      loop
         if T.Is_Empty then
            return Natural'Last;
         end if;
         if Timer_Valid (M, T (1)) then
            return T (1).Deadline;
         end if;
         Timer_Pop (T);
      end loop;
   end Timer_Earliest;

   procedure Timer_Expire (M : Machine) is
      T   : Timer_Vectors.Vector renames M.Sched.Timers;
      Now_T : constant Natural := Now (M);
   begin
      while not T.Is_Empty and then T (1).Deadline <= Now_T loop
         declare
            E    : constant Timer_Entry := T (1);
            Owner : Natural;
            Proc  : Process_Access;
         begin
            Timer_Pop (T);
            if Timer_Valid (M, E) then
               M.Shared.Registry.Route (E.Pid, Proc, Owner);
               Set_Status (M, Proc, Proc_Runnable);
               Proc.Recv_Timed_Out := True;
            end if;
         end;
      end loop;
   end Timer_Expire;

   procedure Adopt_Local (M : in out Machine; P : Process_Access) is
   begin
      if M.Sched = null then
         M.Sched := new Sched_State;
      end if;
      M.Owned.Append (P);
      if P.Status = Proc_Runnable then
         M.Sched.Runnable := M.Sched.Runnable + 1;
         if not P.Queued then
            M.Sched.Runq.Append (P);
            P.Queued := True;
         end if;
      elsif P.Status = Proc_Blocked and then P.Blocked_Until > 0
        and then P.Blocked_Until < Natural'Last
      then
         Timer_Push (M, P.Id, P.Blocked_Until, P.Timer_Gen);
      end if;
   end Adopt_Local;

   procedure Reclaim (M : in out Machine; P : Process_Access) is
      Result : constant TW := P.Result;
      Pid    : constant Natural := P.Id;
   begin
      for I in 1 .. Natural (M.Owned.Length) loop
         if M.Owned (I) = P then
            M.Owned.Delete (I);
            exit;
         end if;
      end loop;
      if P.Queued then
         declare
            C : Process_Lists.Cursor := M.Sched.Runq.First;
         begin
            while Process_Lists.Has_Element (C) loop
               if Process_Lists.Element (C) = P then
                  M.Sched.Runq.Delete (C);
                  exit;
               end if;
               C := Process_Lists.Next (C);
            end loop;
         end;
         P.Queued := False;
      end if;
      Mail_Discard (P);
      M.Shared.Registry.Retire (Pid, Result);
      Allocator.Destroy_Heap (P);
   end Reclaim;

   procedure Ensure_Compiled (M : in out Machine) is separate;

   procedure Create_Process (M : in out Machine; CI : Natural; New_Pid : out Natural) is separate;

   procedure Spawn_Process (M : in out Machine; Func_Name : String; New_Pid : out Natural) is separate;
   function Jit_Object_Step (M : in out Machine; P : Process_Access; Idx : Natural) return Boolean
     is separate;

   function Last_Result (M : Machine) return TW is separate;
   function Ffi_Address (Name : String) return System.Address is separate;

   procedure Run_Builtin_Text (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Lists (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Math (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Console (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Atomic (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Value (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Files (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Processes (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin_Net (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Builtin (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is separate;
   procedure Run_Slice (M : in out Machine; P : Process_Access);

   function Heap_Entries (P : Process_Access) return Natural is
   begin
      return P.Str_Cap + P.Obj_Cap + P.VT_Cap + P.Box_Cap;
   end Heap_Entries;

   function Interpreted_Only (P : Process_Access) return Boolean is
   begin
      return P.Lim_Memory /= Natural'Last or else P.Lim_Deny /= 0;
   end Interpreted_Only;

   function Deny_Bit (Op : Ir_Op) return Natural is
   begin
      case Op is
         when Op_Spawn    => return 1;
         when Op_Send     => return 2;
         when Op_Receive  => return 4;
         when Op_FfiCall  => return 8;
         when others      => return 0;
      end case;
   end Deny_Bit;

   function Is_Denied (Op : Ir_Op; Mask : Natural) return Boolean is
      Bit : constant Natural := Deny_Bit (Op);
   begin
      return Bit /= 0 and then (Mask / Bit) mod 2 = 1;
   end Is_Denied;

   function Deny_Name (Op : Ir_Op) return String is
   begin
      case Op is
         when Op_Spawn   => return "spawn";
         when Op_Send    => return "send";
         when Op_Receive => return "receive";
         when Op_FfiCall => return "ffi.call";
         when others     => return "operation";
      end case;
   end Deny_Name;

   procedure Violate (M : in out Machine; P : Process_Access; Detail : String) is
   begin
      P.Violated := True;
      P.Reductions := 0;
      Set_Status (M, P, Proc_Dead);
      M.Shared.Registry.Note_Violation;
      M.Shared.Console.Put_Line ("limit exceeded: process" & Natural'Image (P.Id) & ", " & Detail);
      M.Shared.Console.Flush_All;
   end Violate;

   procedure Back_Edge (M : in out Machine; Fn : VC.Func_Code) is
   begin
      if Fn.Jit /= null and then M.Jit_Threshold > 0
        and then Lang.VM.Jit.Count_Back_Edge (Fn.Jit, M.Jit_Threshold * 256)
      then
         M.Shared.Gate.Compile (Fn.Jit, Fn.Code);
      end if;
   end Back_Edge;
   pragma Inline (Back_Edge);

   procedure Run_Slice (M : in out Machine; P : Process_Access) is
      D    : Natural;
      Fr   : Frame;
      Fn   : VC.Func_Code;
      Base : Natural;
      S    : Value_Array_Access;
      Pc   : Natural;
      Just_Deopted : Boolean := False;
      Granted : Natural := 0;
      Kernel_Fast : Boolean := False;  
   begin
      M.Current := P;
      if Lang.VM.Specialization.Enabled then
         Lang.VM.Specialization.Note_Slice;
      end if;
      if Lang.VM.Meta_Profiling.Adaptation_Enabled then
         Lang.VM.Meta_Profiling.Record_Cost
           (Lang.VM.Meta_Profiling.Cost_Profiling, 0);
      end if;
      begin
         if M.Verify_Roots and then P.Assigned_Thread /= M.Worker_Id then
            M.Shared.Console.Put_Line ("verify: slice of a process owned by another worker"
                                       & Natural'Image (P.Id));
         end if;
         if P.Depth = 0 then
            Set_Status (M, P, Proc_Dead);
            return;
         end if;
            D    := P.Depth;
            Fr   := P.Frames (D);
            if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
               Fn   := M.Prog.Funcs (Fr.Func);
               P.Frames (D).Reg_Count := Fn.Frame_Size;
            else
              Set_Status (M, P, Proc_Dead);
              return;
           end if;
           Base := Fr.Base;
           S    := P.Stack;
           Pc   := Fr.Pc;

           if Base = 0 or else Base > P.Stack.all'Length
             or else Base + Fr.Reg_Count - 1 > P.Stack.all'Length then
              Set_Status (M, P, Proc_Dead);
              return;
           end if;

         Granted := P.Reductions;
         if P.Lim_Reductions = 0 and then P.Status = Proc_Runnable then
            Violate (M, P, "reductions");
         end if;

         while P.Status = Proc_Runnable and then P.Reductions > 0 and then P.Depth > 0 loop
            if P.Lim_Memory /= Natural'Last and then Heap_Entries (P) > P.Lim_Memory then
               P.Frames (P.Depth).Pc := Pc;
               Violate (M, P, "memory");
               exit;
            end if;
            P.Reductions := P.Reductions - 1;

             if Pc > Fn.Code.all'Length then
                if Lang.VM.Specialization.Enabled then
                   Lang.VM.Specialization.Note_Return (P, D);
                end if;
               P.Sp := Base;
               P.Depth := D - 1;
               if P.Depth = 0 then
                  Set_Status (M, P, Proc_Dead);
                 else
                    D := P.Depth;
                    Fr := P.Frames (D);
                    if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                       Fn := M.Prog.Funcs (Fr.Func);
                       P.Frames (D).Reg_Count := Fn.Frame_Size;
                       Base := Fr.Base;
                      S := P.Stack;
                      Pc := Fr.Pc;
                      Set_Frame_Dirty (P, D);
                   end if;
                end if;
            elsif M.Jit_Threshold > 0 and then Fn.Jit /= null and then Lang.VM.Jit.Is_Compiled (Fn.Jit)
              and then not Just_Deopted and then not Interpreted_Only (P)
            then
               P.Frames (P.Depth).Pc := Pc;
               P.Reductions := P.Reductions + 1;
               declare
                  Kind      : Lang.VM.Jit.Outcome;
                  Resume_At : Natural;
                  RetVal    : TW;
               begin
                  if Lang.VM.Jit.Count_Call (Fn.Jit, Pc - 1) then
                     M.Shared.Gate.Promote (Fn.Jit);
                  end if;
                  declare
                     Env : aliased Lang.VM.Jit_Runtime.Env :=
                       Lang.VM.Jit_Runtime.Make_Env (M'Address, P);
                  begin
                     Lang.VM.Jit.Run_Frame (Fn.Jit, M.Worker_Id - 1, S (Base)'Address,
                                            Env'Address,
                                            Lang.VM.Tagged_Word.To_Raw
                                              (Lang.VM.Tagged_Word.Make_Pid (Interfaces.Unsigned_64 (P.Id))),
                                            Pc - 1,
                                            P.Reductions, P.GC_Pending, RetVal, Resume_At, Kind);
                  end;
                  if Kind = Lang.VM.Jit.Jit_Returned then
                     P.Sp := Base;
                     P.Depth := D - 1;
                     if P.Depth = 0 then
                        P.Result := RetVal;
                        Set_Status (M, P, Proc_Dead);
                            elsif Fr.Has_Ret then
                               declare
                                  Ret_Slot : constant Natural := P.Frames (P.Depth).Base + Fr.Ret_Dest;
                                begin
                                   if Ret_Slot >= 1 and then Ret_Slot <= P.Stack.all'Length then
                                      P.Stack (Ret_Slot) := RetVal;
                                   end if;
                                end;
                         Set_Frame_Dirty (P, P.Depth);
                     end if;
                     if P.Depth > 0 then
                        D := P.Depth;
                        Fr := P.Frames (D);
                         if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                            Fn := M.Prog.Funcs (Fr.Func);
                            P.Frames (D).Reg_Count := Fn.Frame_Size;
                            Base := Fr.Base;
                            S := P.Stack;
                            Pc := Fr.Pc;
                         end if;
                      end if;
                    elsif Resume_At = Lang.VM.Jit.Resumed_In_Frame then
                       D := P.Depth;
                       Fr := P.Frames (D);
                       if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                          Fn := M.Prog.Funcs (Fr.Func);
                          P.Frames (D).Reg_Count := Fn.Frame_Size;
                          Base := Fr.Base;
                         Set_Frame_Dirty (P, D);
                      end if;
                  else
                     if M.Jit_Deopts and then Resume_At + 1 <= Fn.Code.all'Last then
                        Lang.VM.Jit.Count_Deopt (Fr.Func, Fn.Code.all (Resume_At + 1).Op'Image);
                     end if;
                     S := P.Stack;
                     Pc := Resume_At + 1;
                     P.Frames (P.Depth).Pc := Pc;
                     Just_Deopted := True;
                  end if;
               end;
            else
               if Pc = 1 and then Fn.Jit /= null and then M.Jit_Threshold > 0
                 and then Lang.VM.Jit.Count_Cold (Fn.Jit, M.Jit_Threshold)
               then
                  M.Shared.Gate.Compile (Fn.Jit, Fn.Code);
               end if;
               Just_Deopted := False;
               declare
                  Ins  : VC.Code_Instr renames Fn.Code.all (Pc);
                  Done : Boolean;
               begin
                  Pc := Pc + 1;

                  if P.Lim_Deny /= 0 and then Is_Denied (Ins.Op, P.Lim_Deny) then
                     Pc := Pc - 1;
                     P.Frames (P.Depth).Pc := Pc;
                     Violate (M, P, "denied operation " & Deny_Name (Ins.Op));
                     exit;
                  end if;

                  if Ins.Safepoint and then P.GC_Pending then
                     P.Frames (P.Depth).Pc := Pc - 1;
                     Maybe_GC_At_Safepoint (M, P);
                     S := P.Stack;
                  end if;

                  Done := False;
                  case Ins.Op is
                     when Op_Move =>
                        S (Base + Ins.Dest) := S (Base + Ins.Src1);
                        Done := True;
                        
                     when Op_Jmp =>
                        if Ins.Target >= Pc then
                           Pc := Ins.Target;
                           Done := True;
                        end if;

                     when Op_Br =>
                        declare
                           T : constant Natural :=
                             (if Lang.VM.Tagged_Word.Unbox_Bool (S (Base + Ins.Src1))
                              then Ins.Target else Ins.Target_F);
                        begin
                           if T >= Pc then
                              Pc := T;
                              Done := True;
                           end if;
                        end;

                     when Op_Const_None =>
                        S (Base + Ins.Dest) := Make_None;
                        Done := True;

                     when Op_Const_Bool =>
                        S (Base + Ins.Dest) := Make_Bool (Ins.Imm_Bool);
                        Done := True;

                       when Op_Const_Int =>
                            declare
                               Dest_Slot : constant Natural := Base + Ins.Dest;
                            begin
                               if Dest_Slot >= 1 and then Dest_Slot <= P.Stack.all'Length then
                                  S (Dest_Slot) := Make_Small_Int (Ins.Imm_Int);
                                  Done := True;
                               end if;
                            end;

                      when Op_Add_Int =>
                        if Is_Small_Int (S (Base + Ins.Src1)) and then Is_Small_Int (S (Base + Ins.Src2)) then
                           declare
                              R : constant Integer_64 :=
                                Unbox_Small_Int (S (Base + Ins.Src1)) + Unbox_Small_Int (S (Base + Ins.Src2));
                           begin
                              if R >= -2 ** 60 and then R <= 2 ** 60 - 1 then
                                 S (Base + Ins.Dest) := Make_Small_Int (R);
                                 Done := True;
                              end if;
                           end;
                        end if;

                     when Op_Sub_Int =>
                        if Is_Small_Int (S (Base + Ins.Src1)) and then Is_Small_Int (S (Base + Ins.Src2)) then
                           declare
                              R : constant Integer_64 :=
                                Unbox_Small_Int (S (Base + Ins.Src1)) - Unbox_Small_Int (S (Base + Ins.Src2));
                           begin
                              if R >= -2 ** 60 and then R <= 2 ** 60 - 1 then
                                 S (Base + Ins.Dest) := Make_Small_Int (R);
                                 Done := True;
                              end if;
                           end;
                        end if;

                     when Op_Mul_Int =>
                        if Is_Small_Int (S (Base + Ins.Src1)) and then Is_Small_Int (S (Base + Ins.Src2)) then
                           declare
                              A : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src1));
                              B : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src2));
                           begin
                              if abs A < 2 ** 31 and then abs B < 2 ** 31 then
                                 declare
                                    R : constant Integer_64 := A * B;
                                 begin
                                    if R >= -2 ** 60 and then R <= 2 ** 60 - 1 then
                                       S (Base + Ins.Dest) := Make_Small_Int (R);
                                       Done := True;
                                    end if;
                                 end;
                              end if;
                           end;
                        end if;

                     when Op_Div_Int =>
                        if Is_Small_Int (S (Base + Ins.Src1)) and then Is_Small_Int (S (Base + Ins.Src2)) then
                           declare
                              A : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src1));
                              B : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src2));
                           begin
                              if B /= 0 and then B /= -1 then
                                 S (Base + Ins.Dest) := Make_Small_Int (A / B);
                                 Done := True;
                              end if;
                           end;
                        end if;

                     when Op_Mod_Int =>
                        if Is_Small_Int (S (Base + Ins.Src1)) and then Is_Small_Int (S (Base + Ins.Src2)) then
                           declare
                              A : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src1));
                              B : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src2));
                           begin
                              if B /= 0 and then B /= -1 then
                                 S (Base + Ins.Dest) := Make_Small_Int (A rem B);
                                 Done := True;
                              end if;
                           end;
                        end if;

                     when Op_Icmp =>
                        if Is_Small_Int (S (Base + Ins.Src1)) and then Is_Small_Int (S (Base + Ins.Src2)) then
                           declare
                              A : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src1));
                              B : constant Integer_64 := Unbox_Small_Int (S (Base + Ins.Src2));
                              R : Boolean;
                           begin
                              case Ins.Cmp is
                                 when Cmp_Eq => R := A = B;
                                 when Cmp_Ne => R := A /= B;
                                 when Cmp_Lt => R := A < B;
                                 when Cmp_Le => R := A <= B;
                                 when Cmp_Gt => R := A > B;
                                 when Cmp_Ge => R := A >= B;
                              end case;
                              S (Base + Ins.Dest) := Make_Bool (R);
                              Done := True;
                           end;
                        end if;

                     when others =>
                        null;
                  end case;

                  if not Done then
                  if P.Depth > 0 then
                     P.Frames (P.Depth).Pc := Pc - 1;
                  end if;

                  case Ins.Op is
                     when Op_Const_Int =>
                        S (Base + Ins.Dest) := Make_Int (M, P, Ins.Imm_Int);

                     when Op_Const_None =>
                        S (Base + Ins.Dest) := Make_None;

                     when Op_Const_Bool =>
                        S (Base + Ins.Dest) := Make_Bool (Ins.Imm_Bool);

                     when Op_Const_Float =>
                        S (Base + Ins.Dest) := Make_Float (M, P, Ins.Imm_Float);

                     when Op_Const_Str =>
                        declare
                           Slot : constant Natural := Alloc_Str (M, P);
                        begin
                           Lang.VM.Text.Assign (Str_At (P, Slot).Chars, To_String (M.Prog.Strings (Ins.Str)));
                           Str_At (P, Slot).Pinned := True;
                           Promote_To_Large (P, Slot);
                           S (Base + Ins.Dest) := Str_Ptr (Slot);
                        end;

                     when Op_Move =>
                        S (Base + Ins.Dest) := S (Base + Ins.Src1);

                     when Op_FuncRef =>
                        declare
                           Slot   : constant Natural := Alloc_Obj (M, P);
                           Count  : constant Natural := 1 + Ins.Args_Count;
                           F      : Value_Array_Access := new Value_Array (1 .. Count);
                        begin
                           Obj_At (P, Slot).Type_Name := Lang.VM.Text.Closure_Name;
                           Obj_At (P, Slot).Count := Count;
                           F (1) := Make_Small_Int (Integer_64 (Ins.Callee));
                           for A in 1 .. Ins.Args_Count loop
                              F (A + 1) := P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
                           end loop;
                           Obj_At (P, Slot).Fields := F;
                           S (Base + Ins.Dest) := Obj_Ptr (Slot);
                        end;

                     when Op_Add_Int =>
                        if Ins.Fast and then Is_Small_Int (S (Base + Ins.Src1))
                          and then Is_Small_Int (S (Base + Ins.Src2))
                        then
                           S (Base + Ins.Dest) := Make_Int (M, P,
                             Checked_Add (Unbox_Small_Int (S (Base + Ins.Src1)),
                                          Unbox_Small_Int (S (Base + Ins.Src2))));
                        else
                           S (Base + Ins.Dest) := Make_Int (M, P,
                             Checked_Add (Unbox_Int (P, S (Base + Ins.Src1)),
                                          Unbox_Int (P, S (Base + Ins.Src2))));
                        end if;

                     when Op_Sub_Int =>
                        if Ins.Fast and then Is_Small_Int (S (Base + Ins.Src1))
                          and then Is_Small_Int (S (Base + Ins.Src2))
                        then
                           S (Base + Ins.Dest) := Make_Int (M, P,
                             Checked_Sub (Unbox_Small_Int (S (Base + Ins.Src1)),
                                          Unbox_Small_Int (S (Base + Ins.Src2))));
                        else
                           S (Base + Ins.Dest) := Make_Int (M, P,
                             Checked_Sub (Unbox_Int (P, S (Base + Ins.Src1)),
                                          Unbox_Int (P, S (Base + Ins.Src2))));
                        end if;

                     when Op_Mul_Int =>
                        if Ins.Fast and then Is_Small_Int (S (Base + Ins.Src1))
                          and then Is_Small_Int (S (Base + Ins.Src2))
                        then
                           S (Base + Ins.Dest) := Make_Int (M, P,
                             Checked_Mul (Unbox_Small_Int (S (Base + Ins.Src1)),
                                          Unbox_Small_Int (S (Base + Ins.Src2))));
                        else
                           S (Base + Ins.Dest) := Make_Int (M, P,
                             Checked_Mul (Unbox_Int (P, S (Base + Ins.Src1)),
                                          Unbox_Int (P, S (Base + Ins.Src2))));
                        end if;

                     when Op_Add_Float =>
                        S (Base + Ins.Dest) := Make_Float (M, P,
                          Unbox_Float (P, S (Base + Ins.Src1)) +
                          Unbox_Float (P, S (Base + Ins.Src2)));

                     when Op_Sub_Float =>
                        S (Base + Ins.Dest) := Make_Float (M, P,
                          Unbox_Float (P, S (Base + Ins.Src1)) -
                          Unbox_Float (P, S (Base + Ins.Src2)));

                     when Op_Mul_Float =>
                        S (Base + Ins.Dest) := Make_Float (M, P,
                          Unbox_Float (P, S (Base + Ins.Src1)) *
                          Unbox_Float (P, S (Base + Ins.Src2)));

                     when Op_Div_Float =>
                        declare
                           Dv : constant Long_Float := Unbox_Float (P, S (Base + Ins.Src2));
                        begin
                           if Dv = 0.0 then
                              raise Constraint_Error with "division by zero";
                           end if;
                           S (Base + Ins.Dest) := Make_Float (M, P,
                             Unbox_Float (P, S (Base + Ins.Src1)) / Dv);
                        end;

                     when Op_Div_Int =>
                        S (Base + Ins.Dest) := Make_Int (M, P,
                          Checked_Div (Unbox_Int (P, S (Base + Ins.Src1)),
                                       Unbox_Int (P, S (Base + Ins.Src2))));

                     when Op_Mod_Int =>
                        S (Base + Ins.Dest) := Make_Int (M, P,
                          Checked_Rem (Unbox_Int (P, S (Base + Ins.Src1)),
                                       Unbox_Int (P, S (Base + Ins.Src2))));

                     when Op_Icmp =>
                        declare
                           WA : constant TW := S (Base + Ins.Src1);
                           WB : constant TW := S (Base + Ins.Src2);
                           R  : Boolean := False;
                        begin
                           if Ins.Fast and then Is_Small_Int (WA) and then Is_Small_Int (WB) then
                              declare
                                 A : constant Integer_64 := Unbox_Small_Int (WA);
                                 B : constant Integer_64 := Unbox_Small_Int (WB);
                              begin
                                 case Ins.Cmp is
                                    when Cmp_Eq => R := A = B;
                                    when Cmp_Ne => R := A /= B;
                                    when Cmp_Lt => R := A < B;
                                    when Cmp_Le => R := A <= B;
                                    when Cmp_Gt => R := A > B;
                                    when Cmp_Ge => R := A >= B;
                                 end case;
                              end;
                           elsif Is_Int_Like (P, WA) and then Is_Int_Like (P, WB) then
                              declare
                                 A : constant Integer_64 := Unbox_Int (P, WA);
                                 B : constant Integer_64 := Unbox_Int (P, WB);
                              begin
                                 case Ins.Cmp is
                                    when Cmp_Eq => R := A = B;
                                    when Cmp_Ne => R := A /= B;
                                    when Cmp_Lt => R := A < B;
                                    when Cmp_Le => R := A <= B;
                                    when Cmp_Gt => R := A > B;
                                    when Cmp_Ge => R := A >= B;
                                 end case;
                              end;
                           elsif Is_Float_Box (P, WA) and then Is_Float_Box (P, WB) then
                              declare
                                 A : constant Long_Float := Unbox_Float (P, WA);
                                 B : constant Long_Float := Unbox_Float (P, WB);
                              begin
                                 case Ins.Cmp is
                                    when Cmp_Eq => R := A = B;
                                    when Cmp_Ne => R := A /= B;
                                    when Cmp_Lt => R := A < B;
                                    when Cmp_Le => R := A <= B;
                                    when Cmp_Gt => R := A > B;
                                    when Cmp_Ge => R := A >= B;
                                 end case;
                              end;
                           elsif Str_Slot (P, WA) > 0 and then Str_Slot (P, WB) > 0
                             and then (Ins.Cmp = Cmp_Eq or else Ins.Cmp = Cmp_Ne)
                           then
                              declare
                                 Same : constant Boolean :=
                                   Lang.VM.Text.Value (Text_Of (P, Str_Slot (P, WA)))
                                   = Lang.VM.Text.Value (Text_Of (P, Str_Slot (P, WB)));
                              begin
                                 R := (Same and then Ins.Cmp = Cmp_Eq)
                                   or else (not Same and then Ins.Cmp = Cmp_Ne);
                              end;
                           else
                              case Ins.Cmp is
                                 when Cmp_Eq => R := To_Raw (WA) = To_Raw (WB);
                                 when Cmp_Ne => R := To_Raw (WA) /= To_Raw (WB);
                                 when others => R := False;
                              end case;
                           end if;
                           S (Base + Ins.Dest) := Make_Bool (R);
                        end;

                      when Op_Br =>
                         if Lang.VM.Execution_Strategy.Enabled then
                            Lang.VM.Execution_Strategy.Record_Branch
                              (Fr.Func, Pc, Unbox_Bool (S (Base + Ins.Src1)));
                         end if;
                         if Unbox_Bool (S (Base + Ins.Src1)) then
                            if Ins.Target < Pc then
                               Back_Edge (M, Fn);
                            end if;
                            Pc := Ins.Target;
                         else
                            if Ins.Target_F < Pc then
                               Back_Edge (M, Fn);
                            end if;
                            Pc := Ins.Target_F;
                         end if;

                     when Op_Jmp =>
                        if Ins.Target < Pc then
                           Back_Edge (M, Fn);
                        end if;
                        Pc := Ins.Target;

                     when Op_Call =>
                        Kernel_Fast := False;
                        P.Frames (D).Pc := Pc;
                         if Ins.Builtin /= VC.Bi_None then
                            Run_Builtin (M, P, Base, Ins);
                            Set_Frame_Dirty (P, D);
                        else
                           declare
                              Callee    : Natural := Ins.Callee;
                              Extent    : Natural;
                              New_Base  : Natural;
                              Kernel_Done : Boolean := False;
                              Timed     : Boolean := False;
                           begin
                              if Lang.VM.Specialization.Enabled
                                and then Lang.VM.Specialization.Observing (M.Prog, Callee)
                              then
                                 declare
                                    SArgs : Lang.VM.Specialization.Arg_Array
                                       := (others => Make_Small_Int (0));
                                 begin
                                    for A in 1 .. Ins.Args_Count loop
                                       SArgs (A - 1) :=
                                         P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
                                    end loop;
                                    Lang.VM.Specialization.Note_Call
                                       (M.Prog, Callee, Ins.Args_Count, SArgs, Callee, Timed, P);
                                  end;
                                 end if;
                                  if Lang.VM.Meta_Profiling.Adaptation_Enabled then
                                     Lang.VM.Meta_Profiling.Record_Cost
                                       (Lang.VM.Meta_Profiling.Cost_Candidate_Analysis, 0);
                                  end if;
                                  if Lang.VM.Execution_Strategy.Enabled then
                                     Lang.VM.Execution_Strategy.Record_Hit
                                       (Lang.VM.Execution_Strategy.HP_Call_Chain,
                                        Fr.Func, 0, Ins.Callee, Ins.Callee);
                                     Lang.VM.Execution_Strategy.Apply_Inlining
                                       (Fr.Func, Pc, Ins.Callee, 0);
                                  end if;
                                if Callee >= 1 and then Callee <= M.Prog.Funcs.all'Length then
                                   Extent := Natural'Max (M.Prog.Funcs (Callee).Frame_Size, Ins.Args_Count);
                                else
                                   Extent := Ins.Args_Count;
                                end if;
                               P.Frames (D).Pc := Pc;
                                if Lang.VM.Specialization.Enabled and then P.Lim_Deny = 0
                                  then
                                   declare
                                      Kernel_Idx : constant Natural :=
                                         Lang.VM.Specialization.Kernel_Index_Of (Callee);
                                   begin
                                      if Kernel_Idx /= 0
                                        and then Lang.VM.Specialization.Kernel_Ready (Kernel_Idx)
                                      then
                                         declare
                                            Args   : Lang.VM.Specialization.Arg_Array
                                               := (others => Make_Small_Int (0));
                                             Status : Lang.VM.Specialization.Kernel_Status;
                                             Rv     : TW := Make_Small_Int (0);
                                             Rb     : Boolean := False;
                                             Resume : Natural := 0;
                                             Cause  : Lang.VM.Specialization.Deopt_Cause;
                                             SK_Kind  : Lang.VM.Specialization.Reg_State_Array;
                                             SK_Value : Lang.VM.Specialization.Val_State_Array;
                                          begin
                                             for A in 1 .. Ins.Args_Count loop
                                                Args (A - 1) :=
                                                  P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
                                             end loop;
                                             Lang.VM.Specialization.Run_Kernel
                                               (Kernel_Idx,
                                                (if Callee >= 1 and then Callee <= M.Prog.Funcs.all'Length 
                                                 then M.Prog.Funcs (Callee).Frame_Size else Ins.Args_Count),
                                                (if Callee >= 1 and then Callee <= M.Prog.Funcs.all'Length
                                                 then M.Prog.Funcs (Callee).Code else null),
                                                Args, Ins.Args_Count,
                                                P.Reductions, M, P, Status, Rv, Rb, Resume, Cause,
                                                SK_Kind, SK_Value);
                                             Lang.VM.Specialization.Note_Kernel (Kernel_Idx, Cause);
                                             S := P.Stack;
                                             if Status = Lang.VM.Specialization.Kernel_Returned then
                                                if Ins.Has_Dest then
                                                   S (Base + Ins.Dest) := Rv;
                                                end if;
                                                Kernel_Fast := True;
                                             else
                                                Push_Frame (M, P, Callee, Extent, Ins.Has_Dest, Ins.Dest, New_Base);
                                                for R in 0 .. Extent - 1 loop
                                                   case Lang.VM.Specialization.Reg_Kind_Of (R, SK_Kind) is
                                                      when Lang.VM.Specialization.Reg_Undef =>
                                                         null;
                                                      when Lang.VM.Specialization.Reg_Int =>
                                                         P.Stack (New_Base + R) := Make_Small_Int
                                                            (Unbox_Small_Int
                                                               (Lang.VM.Specialization.Reg_Value_Of (R, SK_Value)));
                                                      when Lang.VM.Specialization.Reg_Bool =>
                                                         P.Stack (New_Base + R) := Make_Bool
                                                            (Unbox_Bool
                                                               (Lang.VM.Specialization.Reg_Value_Of (R, SK_Value)));
                                                      when Lang.VM.Specialization.Reg_Imm
                                                         | Lang.VM.Specialization.Reg_Heap
                                                         | Lang.VM.Specialization.Reg_Box =>
                                                         P.Stack (New_Base + R) :=
                                                               Lang.VM.Specialization.Reg_Value_Of (R, SK_Value);
                                                   end case;
                                                end loop;
                                                P.Frames (P.Depth).Pc := Resume;
                                             end if;
                                             Kernel_Done := True;
                                          end;
                                      end if;
                                   end;
                               end if;
                              if not Kernel_Done then
                                 Push_Frame (M, P, Callee, Extent, Ins.Has_Dest, Ins.Dest, New_Base);
                                 for A in 1 .. Ins.Args_Count loop
                                    P.Stack (New_Base + A - 1) :=
                                      P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
                                 end loop;
                                  if Timed then
                                     Lang.VM.Specialization.Start_Sample (P, P.Depth);
                                  end if;
                              end if;
                           end;
                        end if;
                         if not Kernel_Fast then
                             D := P.Depth;
                             if D > 0 then
                                Fr := P.Frames (D);
                                if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                                   Fn := M.Prog.Funcs (Fr.Func);
                                   P.Frames (D).Reg_Count := Fn.Frame_Size;
                                   Base := Fr.Base;
                                   S := P.Stack;
                                   Pc := Fr.Pc;
                                end if;
                             end if;
                         end if;

                     when Op_Ret =>
                         if Lang.VM.Specialization.Enabled then
                            Lang.VM.Specialization.Note_Return (P, D);
                         end if;
                        declare
                           RetVal : constant TW :=
                             (if Ins.Has_Src1 then S (Base + Ins.Src1) else Zero);
                        begin
                           P.Sp := Base;
                           P.Depth := D - 1;
                           if P.Depth = 0 then
                              P.Result := RetVal;
                              Set_Status (M, P, Proc_Dead);
                           elsif Fr.Has_Ret then
                              P.Stack (P.Frames (P.Depth).Base + Fr.Ret_Dest) := RetVal;
                           end if;
                        end;
                          if P.Depth > 0 then
                             D := P.Depth;
                             Fr := P.Frames (D);
                             if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                                Fn := M.Prog.Funcs (Fr.Func);
                                Base := Fr.Base;
                                S := P.Stack;
                                Pc := Fr.Pc;
                                Set_Frame_Dirty (P, D);
                             end if;
                          end if;
                       when Op_Call_Indirect =>
                        P.Frames (D).Pc := Pc;
                        declare
                           W        : constant TW := S (Base + Ins.Src1);
                           O        : constant Natural := Obj_Slot (P, W);
                           Callee   : Natural := 0;
                           Captures : Natural := 0;
                           Extent   : Natural;
                           New_Base : Natural;
                        begin
                           if O > 0 and then Obj_At (P, O).Count >= 1
                             and then Is_Small_Int (Obj_At (P, O).Fields (1))
                           then
                              Callee := Natural (Unbox_Small_Int (Obj_At (P, O).Fields (1)));
                              Captures := Obj_At (P, O).Count - 1;
                           end if;
                           if Callee = 0 then
                              M.Shared.Console.Put_Line ("invalid closure O=" & Natural'Image (O) & " count=" & Natural'Image ((if O>0 then Obj_At (P, O).Count else 0)));
                              raise Constraint_Error with "invalid closure";
                           end if;
                           Extent := Natural'Max (M.Prog.Funcs (Callee).Frame_Size, Captures + Ins.Args_Count);
                           Push_Frame (M, P, Callee, Extent, Ins.Has_Dest, Ins.Dest, New_Base);
                           for C in 1 .. Captures loop
                              P.Stack (New_Base + C - 1) := Obj_At (P, O).Fields (C + 1);
                           end loop;
                           for A in 1 .. Ins.Args_Count loop
                              P.Stack (New_Base + Captures + A - 1) :=
                                P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
                           end loop;
                        end;
                          D := P.Depth;
                          if D > 0 then
                             Fr := P.Frames (D);
                             if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                                Fn := M.Prog.Funcs (Fr.Func);
                                P.Frames (D).Reg_Count := Fn.Frame_Size;
                                Base := Fr.Base;
                                S := P.Stack;
                                Pc := Fr.Pc;
                             end if;
                          end if;

                     when Op_Spawn =>
                        declare
                           NewPid : Natural;
                        begin
                           Create_Process (M, Ins.Callee, NewPid);
                           S (Base + Ins.Dest) := Make_Pid (Unsigned_64 (NewPid));
                        end;

                     when Op_Send =>
                        if Send_Message (M, P, Natural (Unbox_Pid (S (Base + Ins.Src1))),
                                         S (Base + Ins.Src2))
                        then
                           null;
                        end if;

                     when Op_Receive =>
                        declare
                           Found_Match : Boolean := False;
                           Hit         : Natural := 0;
                        begin
                           Drain_Inbox (M);
                           if P.Mail_Count > 0 and then (Ins.Recv_Pattern > 0 or Ins.Recv_Guard > 0) then
                              for I in 0 .. P.Mail_Count - 1 loop
                                 declare
                                    E : constant Mail_Entry := Mail_At (P, I);
                                    Pattern_Match : Boolean := True;
                                    Guard_Match   : Boolean := True;
                                 begin
                                    if Ins.Recv_Pattern > 0 then
                                       Pattern_Match := Mail_Matches (E, P.Stack (Base + Ins.Recv_Pattern));
                                    end if;
                                    if Ins.Recv_Guard > 0 then
                                       Guard_Match := Unbox_Bool (P.Stack (Base + Ins.Recv_Guard));
                                    end if;
                                    if Pattern_Match and then Guard_Match then
                                       Found_Match := True;
                                       Hit := I;
                                       exit;
                                    end if;
                                 end;
                              end loop;
                           elsif P.Mail_Count > 0 then
                              Found_Match := True;
                           end if;
                           if Found_Match then
                              S (Base + Ins.Dest) := Take_Message (M, P, Hit);
                              P.Blocked_Until := 0;
                              P.Recv_Timed_Out := False;
                           elsif Ins.Has_Recv_Timeout and then Ins.Recv_Timeout = 0 then
                              S (Base + Ins.Dest) := Make_None;
                              P.Blocked_Until := 0;
                              P.Recv_Timed_Out := False;
                           elsif not Ins.Has_Recv_Timeout then
                              if P.Blocked_Until = 0 then
                                 P.Blocked_Until := Natural'Last;
                              end if;
                              Pc := Pc - 1;
                              Set_Status (M, P, Proc_Blocked);
                           elsif P.Recv_Timed_Out then
                              S (Base + Ins.Dest) := Make_None;
                              P.Blocked_Until := 0;
                              P.Recv_Timed_Out := False;
                           elsif P.Blocked_Until = 0 then
                              P.Blocked_Until := Now (M) + Ins.Recv_Timeout;
                              P.Timer_Gen := P.Timer_Gen + 1;
                              Timer_Push (M, P.Id, P.Blocked_Until, P.Timer_Gen);
                              Pc := Pc - 1;
                              Set_Status (M, P, Proc_Blocked);
                           elsif Now (M) >= P.Blocked_Until then
                              S (Base + Ins.Dest) := Make_None;
                              P.Blocked_Until := 0;
                              P.Recv_Timed_Out := False;
                           else
                              Pc := Pc - 1;
                              Set_Status (M, P, Proc_Blocked);
                           end if;
                        end;

                     when Op_Self =>
                        S (Base + Ins.Dest) := Make_Pid (Unsigned_64 (P.Id));

                     when Op_New =>
                        declare
                           Slot : constant Natural := Alloc_Obj (M, P);
                           N    : constant Natural := Ins.Args_Count;
                           F    : constant Value_Array_Access := Take_Fields (M, N);
                        begin
                           for I in 1 .. N loop
                              F (I) := S (Base + M.Prog.Args (Ins.Args_First + I - 1));
                           end loop;
                           Obj_At (P, Slot).Fields := F;
                           Obj_At (P, Slot).Count := N;
                           Obj_At (P, Slot).Drop := M.Prog.Drops (Ins.Str);
                           Obj_At (P, Slot).Type_Name := M.Prog.Name_Handles (Ins.Str);
                           S (Base + Ins.Dest) := Obj_Ptr (Slot);
                        end;

                     when Op_FieldGet =>
                        declare
                           O : constant Natural := Obj_Slot (P, S (Base + Ins.Src1));
                        begin
                           if O > 0 and then Ins.Field_Index < Obj_At (P, O).Count then
                              S (Base + Ins.Dest) := Obj_At (P, O).Fields (Ins.Field_Index + 1);
                           end if;
                        end;

                     when Op_FieldSet =>
                        declare
                           O : constant Natural := Obj_Slot (P, S (Base + Ins.Src1));
                        begin
                           if O > 0 and then Ins.Field_Index < Obj_At (P, O).Count then
                              Obj_At (P, O).Fields (Ins.Field_Index + 1) := S (Base + Ins.Src2);
                              Note_Field_Store (P, O, S (Base + Ins.Src2));
                           end if;
                        end;

                     when Op_RefNew =>
                        declare
                           Slot : constant Natural := Alloc_Obj (M, P);
                           F    : constant Value_Array_Access := new Value_Array (1 .. 1);
                        begin
                           if Ins.Has_Src1 then
                              F (1) := S (Base + Ins.Src1);
                           else
                              F (1) := Zero;
                           end if;
                           Obj_At (P, Slot).Fields := F;
                           Obj_At (P, Slot).Count := 1;
                           S (Base + Ins.Dest) := Obj_Ptr (Slot);
                        end;

                     when Op_RefGet =>
                        declare
                           O : constant Natural := Obj_Slot (P, S (Base + Ins.Src1));
                        begin
                           if O > 0 and then Obj_At (P, O).Count >= 1 then
                              S (Base + Ins.Dest) := Obj_At (P, O).Fields (1);
                           end if;
                        end;

                     when Op_RefSet =>
                        declare
                           O : constant Natural := Obj_Slot (P, S (Base + Ins.Src1));
                        begin
                           if O > 0 and then Obj_At (P, O).Count >= 1 then
                              Obj_At (P, O).Fields (1) := S (Base + Ins.Src2);
                              Note_Field_Store (P, O, S (Base + Ins.Src2));
                           end if;
                        end;

                     when Op_DynNew =>
                        declare
                           Slot : constant Natural := Alloc_Obj (M, P);
                           F    : constant Value_Array_Access := new Value_Array (1 .. 2);
                        begin
                           F (1) := S (Base + Ins.Src1);
                           F (2) := S (Base + Ins.Src2);
                           Obj_At (P, Slot).Fields := F;
                           Obj_At (P, Slot).Count := 2;
                           S (Base + Ins.Dest) := Obj_Ptr (Slot);
                        end;

                     when Op_DynCall =>
                        declare
                           O     : constant Natural := Obj_Slot (P, S (Base + Ins.Src1));
                           Self  : TW := Zero;
                           VIdx  : Natural := 0;
                           Func  : Natural := 0;
                        begin
                           if O > 0 then
                              if Obj_At (P, O).Count >= 1 then
                                 Self := Obj_At (P, O).Fields (1);
                              end if;
                              if Obj_At (P, O).Count >= 2 then
                                 VIdx := Natural (Unbox_Small_Int (Obj_At (P, O).Fields (2)));
                              end if;
                           end if;

                           if VIdx in 1 .. P.VT_Cap and then VT_At (P, VIdx).In_Use
                             and then Ins.Method_Index < VT_At (P, VIdx).Methods.all'Length
                           then
                              Func := VT_At (P, VIdx).Methods (Ins.Method_Index + 1);
                           end if;

                           if Func in 1 .. M.Prog.Funcs.all'Length then
                              P.Frames (D).Pc := Pc;
                              declare
                                 Extent   : constant Natural :=
                                   Natural'Max (M.Prog.Funcs (Func).Frame_Size, Ins.Args_Count + 1);
                                 New_Base : Natural;
                              begin
                                 Push_Frame (M, P, Func, Extent, Ins.Has_Dest, Ins.Dest, New_Base);
                                 P.Stack (New_Base) := Self;
                                 for A in 1 .. Ins.Args_Count loop
                                    P.Stack (New_Base + A) :=
                                      P.Stack (Base + M.Prog.Args (Ins.Args_First + A - 1));
                                 end loop;
                              end;
                           end if;
                        end;
                          if P.Depth > D then
                             D := P.Depth;
                             Fr := P.Frames (D);
                             if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                                Fn := M.Prog.Funcs (Fr.Func);
                                P.Frames (D).Reg_Count := Fn.Frame_Size;
                                Base := Fr.Base;
                                S := P.Stack;
                                Pc := Fr.Pc;
                             end if;
                          end if;

                     when Op_Drop =>
                        declare
                           V  : TW := S (Base + Ins.Src1);
                           O0 : constant Natural := Obj_Slot (P, V);
                           O  : Natural := O0;
                           DropFn : Natural := 0;
                        begin
                           if O0 > 0 and then Obj_At (P, O0).Count = 2
                             and then Is_Small_Int (Obj_At (P, O0).Fields (2))
                           then
                              declare
                                 VIdx : constant Natural := Natural (Unbox_Small_Int (Obj_At (P, O0).Fields (2)));
                                 Data : constant TW := Obj_At (P, O0).Fields (1);
                              begin
                                 if VIdx >= 1 and then VIdx <= P.VT_Cap
                                   and then VT_At (P, VIdx).In_Use
                                 then
                                    O := Obj_Slot (P, Data);
                                    if O > 0 then
                                       V := Data;
                                    end if;
                                 end if;
                              end;
                           end if;
                           if O > 0 then
                              DropFn := Obj_At (P, O).Drop;
                              if DropFn = 0 then
                                 declare
                                    TypeName : constant String := Lang.VM.Text.Value (Obj_At (P, O).Type_Name);
                                    Cand1    : constant String := TypeName & ".drop";
                                 begin
                                    if M.Func_Names.Contains (Cand1) then
                                       DropFn := M.Func_Names.Element (Cand1);
                                    elsif M.Func_Names.Contains ("drop") then
                                       DropFn := M.Func_Names.Element ("drop");
                                    end if;
                                 end;
                              end if;
                           end if;
                           if DropFn in 1 .. M.Prog.Funcs.all'Length then
                              P.Frames (D).Pc := Pc;
                              declare
                                 Extent   : constant Natural :=
                                   Natural'Max (M.Prog.Funcs (DropFn).Frame_Size, 1);
                                 New_Base : Natural;
                              begin
                                 Push_Frame (M, P, DropFn, Extent, False, 0, New_Base);
                                 P.Stack (New_Base) := V;
                              end;
                                D := P.Depth;
                                if D > 0 then
                                   Fr := P.Frames (D);
                                   if Fr.Func >= 1 and then Fr.Func <= M.Prog.Funcs.all'Length then
                                      Fn := M.Prog.Funcs (Fr.Func);
                                      P.Frames (D).Reg_Count := Fn.Frame_Size;
                                      Base := Fr.Base;
                                      S := P.Stack;
                                      Pc := Fr.Pc;
                                   end if;
                                end if;
                           end if;
                        end;

                     when Op_FfiCall =>
                        declare
                           type A0 is access function return Integer_64;
                           pragma Convention (C, A0);
                           type A1 is access function (A : Integer_64) return Integer_64;
                           pragma Convention (C, A1);
                           type A2 is access function (A, B : Integer_64) return Integer_64;
                           pragma Convention (C, A2);
                           FuncName : constant String := To_String (M.Prog.Strings (Ins.Str));
                           Addr     : constant System.Address := Ffi_Address (FuncName);
                           NArgs    : constant Natural := Natural (Ins.Args_Count);
                           R        : Integer_64 := 0;

                           function Cvt0 is new Ada.Unchecked_Conversion (System.Address, A0);
                           function Cvt1 is new Ada.Unchecked_Conversion (System.Address, A1);
                           function Cvt2 is new Ada.Unchecked_Conversion (System.Address, A2);

                           function To_Int (W : TW) return Integer_64 is
                           begin
                              if Is_Small_Int (W) then
                                 return Unbox_Small_Int (W);
                              end if;
                              return 0;
                           end To_Int;
                        begin
                           if FuncName = "puts" or FuncName = "IO.puts" then
                              if Ins.Args_Count >= 1 then
                                 declare
                                    V : constant TW := P.Stack (Base + M.Prog.Args (Ins.Args_First));
                                 begin
                                    if Is_Heap_Pointer (V) then
                                       M.Shared.Console.Put_Line (To_String (Chars_Of (P, V)));
                                    else
                                       M.Shared.Console.Put_Line (Integer'Image (Integer (Unbox_Small_Int (V))));
                                    end if;
                                 end;
                              end if;
                              R := 0;
                           elsif FuncName = "strlen" or FuncName = "String.len" or FuncName = "len" then
                              if Ins.Args_Count >= 1 then
                                 declare
                                    Sl : constant Natural := Str_Slot (P, P.Stack (Base + M.Prog.Args (Ins.Args_First)));
                                 begin
                                    if Sl > 0 then
                                       R := Integer_64 (Lang.VM.Text.Length (Text_Of (P, Sl)));
                                    else
                                       R := 0;
                                    end if;
                                 end;
                              end if;
                           elsif FuncName = "sqrt" then
                              if Ins.Args_Count >= 1 then
                                 declare
                                    X : Integer_64 := Unbox_Small_Int (P.Stack (Base + M.Prog.Args (Ins.Args_First)));
                                    Rr : Integer_64 := X;
                                    Nr : Integer_64;
                                 begin
                                    if X <= 0 then
                                       R := 0;
                                    else
                                       loop
                                          Nr := (Rr + X / Rr) / 2;
                                          exit when Nr >= Rr;
                                          Rr := Nr;
                                       end loop;
                                       R := Rr;
                                    end if;
                                 end;
                              end if;
                           elsif FuncName = "getpid" then
                              R := Lang.VM.Platform.Current_Process_Id;
                           else
                              if Addr = System.Null_Address then
                                 M.Shared.Console.Put_Line ("ffi: symbol not found " & FuncName);
                              else
                                 case NArgs is
                                    when 0 =>
                                       R := Cvt0 (Addr).all;
                                    when 1 =>
                                       R := Cvt1 (Addr).all (To_Int (P.Stack (Base + M.Prog.Args (Ins.Args_First))));
                                    when 2 =>
                                       R := Cvt2 (Addr).all
                                         (To_Int (P.Stack (Base + M.Prog.Args (Ins.Args_First))),
                                          To_Int (P.Stack (Base + M.Prog.Args (Ins.Args_First + 1))));
                                    when others =>
                                       M.Shared.Console.Put_Line ("ffi: too many args");
                                 end case;
                              end if;
                           end if;
                           if Ins.Has_Dest then
                              S (Base + Ins.Dest) := Make_Int (M, P, R);
                           end if;
                        end;

                     when Op_Safepoint =>
                        P.Reductions := P.Reductions + 1;
                        Maybe_GC_At_Safepoint (M, P);

                     when Op_VTableNew =>
                        declare
                           Slot    : Natural := Alloc_VT (M, P);
                           Methods : constant VC.Natural_Array_Access :=
                             new VC.Natural_Array (1 .. Ins.Args_Count);
                        begin
                           for I in 1 .. Ins.Args_Count loop
                              Methods (I) := M.Prog.Args (Ins.Args_First + I - 1);
                           end loop;
                           VT_At (P, Slot).Methods := Methods;
                           S (Base + Ins.Dest) := Make_Small_Int (Integer_64 (Slot));
                        end;

                     when others =>
                        null;
                  end case;
                  if P.Depth > 0 then
                     P.Frames (P.Depth).Pc := Pc;
                     if Ins.Op /= Op_Br and then Ins.Op /= Op_Jmp
                       and then Ins.Op /= Op_FieldSet and then Ins.Op /= Op_RefSet
                       and then Ins.Op /= Op_Send then
                        Set_Frame_Dirty (P, D);
                     end if;
                  end if;
                  end if;
               end;
            end if;
         end loop;
         if P.Depth > 0 then
            P.Frames (P.Depth).Pc := Pc;
         end if;
      exception
         when E : others =>
            M.Shared.Console.Put_Line ("panic: " & Ada.Exceptions.Exception_Message (E));
            M.Shared.Console.Flush_All;
            C_Exit (1);
      end;

      if P.Status = Proc_Dead then
         Mail_Discard (P);
      end if;

      if M.Verify_Roots then
         Verify_Roots (M);
      end if;
      if P.Lim_Reductions /= Natural'Last then
         P.Lim_Reductions := P.Lim_Reductions - (Granted - P.Reductions);
      end if;
      M.Current := null;
      if P.Reductions = 0 then
         Advance_Clock (M.Shared, 2000 - P.Reductions);
         P.Reductions := Natural'Min (2000, P.Lim_Reductions);
      else
         Advance_Clock (M.Shared, 2000 - P.Reductions);
         P.Reductions := Natural'Min (P.Reductions, P.Lim_Reductions);
      end if;
   end Run_Slice;

   procedure Set_Frame_Dirty (P : Process_Access; Depth : Natural) is
   begin
      if Depth >= 1 and then Depth <= P.Depth then
         P.Frames (Depth).Dirty_Since_GC := True;
         if P.Min_Dirty_Depth = 0 or else Depth < P.Min_Dirty_Depth then
            P.Min_Dirty_Depth := Depth;
         end if;
      end if;
   end Set_Frame_Dirty;

   procedure Run (M : in out Machine; Entry_Name : String; Thread_Count : Natural := 1) is separate;


end Lang.VM.Machine;
