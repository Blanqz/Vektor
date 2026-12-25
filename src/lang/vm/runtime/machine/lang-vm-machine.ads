with Lang.VM.Gc_Policy;
with Lang.VM.Region_Buffer;
with Ada.Unchecked_Deallocation;
with Ada.Containers.Vectors;
with Ada.Containers.Doubly_Linked_Lists;
with Ada.Real_Time;
with GNAT.Sockets;
with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Strings.Hash;
with System;
with Lang.VM.IR; use Lang.VM.IR;
with Lang.VM.Code;
with Lang.VM.Jit;
with Lang.VM.Tagged_Word;
with Lang.VM.Text;
with Lang.VM.Scheduler;
with Lang.VM.Box_Header; use Lang.VM.Box_Header;
with Ada.Strings.Unbounded; use Ada.Strings.Unbounded;
with Interfaces; use Interfaces;
use type Lang.VM.Tagged_Word.Tagged_Word;

package Lang.VM.Machine is

   package VC renames Lang.VM.Code;

   package Name_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type => String, Element_Type => Natural, Hash => Ada.Strings.Hash, Equivalent_Keys => "=");
   package Natural_Vectors is new Ada.Containers.Vectors (Positive, Natural);

   Max_Workers : constant := 64;

   Quiet_Collect_Allocs : constant Natural := 16;

   subtype Worker_Index is Positive range 1 .. Max_Workers;
   type Worker_Flags is array (Worker_Index) of Boolean;
   type Worker_Times is array (Worker_Index) of Natural;
   type Worker_Counts is array (Worker_Index) of Natural;

   subtype TW is Lang.VM.Tagged_Word.Tagged_Word;

   Heap_Exhausted : exception;

   Pool_Size        : constant := 4;   
   Object_Pool_Size : constant := 16;   
   VTable_Pool_Size : constant := 16;    
   Box_Pool_Size    : constant := 16;   

   
   Flag_No_Alias     : constant := 1;
   Flag_No_Null      : constant := 2;
   Flag_No_Overflow  : constant := 4;
   Flag_Exhaustive   : constant := 8;

   type Frame is record
      Func     : Natural := 0;
      Reg_Count : Natural := 0;
      Pc       : Natural := 1;
      Base     : Natural := 1;
      Ret_Dest : Natural := 0;
      Has_Ret  : Boolean := False;
      Owned_Mask : Interfaces.Unsigned_32 := 0;
      Dirty_Since_GC : Boolean := False;
      Held_Young_Last_GC : Boolean := False;
   end record;
   pragma Convention (C, Frame);

   type Frame_Array is array (Positive range <>) of Frame;
   type Frame_Array_Access is access Frame_Array;

   type Value_Array is array (Positive range <>) of TW;
   type Value_Array_Access is access Value_Array;

   type Process_Status is (Proc_Runnable, Proc_Blocked, Proc_Dead);

   type Str_Entry is record
      Chars  : Lang.VM.Text.Handle := Lang.VM.Text.Empty;
       In_Use : Boolean := False;
       Pinned : Boolean := False;
       Large  : Boolean := False;
       Buf_Id : Natural := 0;
       Gen    : Natural := 0;
       Fwd    : Natural := 0;
       Logical_Id : Natural := 0;
       Layout_Id  : Natural := 0;
       Epoch      : Natural := 0;
   end record;
   Str_Chunk_Size : constant := 2;
   type Str_Chunk is array (1 .. Str_Chunk_Size) of aliased Str_Entry;
   type Str_Chunk_Access is access Str_Chunk;
   package Str_Chunk_Vectors is new Ada.Containers.Vectors (Positive, Str_Chunk_Access);
   type Str_Chunk_Table is array (Positive range <>) of Str_Chunk_Access;
   type Str_Chunk_Table_Access is access Str_Chunk_Table;
   procedure Free_Str_Table is new Ada.Unchecked_Deallocation (Str_Chunk_Table, Str_Chunk_Table_Access);
   procedure Free_Str_Chunk is new Ada.Unchecked_Deallocation (Str_Chunk, Str_Chunk_Access);

   Large_Buffer_Threshold : constant := 256;

   type Large_Buffer is record
      Data   : Lang.VM.Text.Handle := Lang.VM.Text.Empty;
      RefCnt : Natural := 0;
      In_Use : Boolean := False;
   end record;
   type Large_Buffer_Array is array (1 .. 64) of Large_Buffer;
   type Large_Buffer_Array_Access is access Large_Buffer_Array;

   type Obj_Entry is record
      Type_Name : Lang.VM.Text.Handle := Lang.VM.Text.Empty;
      Drop      : Natural := 0;
      Count     : Natural := 0;
      Fields    : Value_Array_Access := null;
      In_Use    : Boolean := False;
      Pinned    : Boolean := False;
      Gen       : Natural := 0;
      Remembered : Boolean := False;
      Fwd       : Natural := 0;
      Logical_Id : Natural := 0;
      Layout_Id  : Natural := 0;
      Epoch      : Natural := 0;
   end record;
   Obj_Chunk_Size : constant := 64;
   type Obj_Chunk is array (1 .. Obj_Chunk_Size) of aliased Obj_Entry;
   type Obj_Chunk_Access is access Obj_Chunk;
   package Obj_Chunk_Vectors is new Ada.Containers.Vectors (Positive, Obj_Chunk_Access);
   type Obj_Chunk_Table is array (Positive range <>) of Obj_Chunk_Access;
   type Obj_Chunk_Table_Access is access Obj_Chunk_Table;
   procedure Free_Obj_Table is new Ada.Unchecked_Deallocation (Obj_Chunk_Table, Obj_Chunk_Table_Access);
   procedure Free_Obj_Chunk is new Ada.Unchecked_Deallocation (Obj_Chunk, Obj_Chunk_Access);

   type VTable_Entry is record
      Methods : VC.Natural_Array_Access := null;
      In_Use  : Boolean := False;
   end record;
   VT_Chunk_Size : constant := 2;
   type VT_Chunk is array (1 .. VT_Chunk_Size) of aliased VTable_Entry;
   type VT_Chunk_Access is access VT_Chunk;
   package VT_Chunk_Vectors is new Ada.Containers.Vectors (Positive, VT_Chunk_Access);
   type VT_Chunk_Table is array (Positive range <>) of VT_Chunk_Access;
   type VT_Chunk_Table_Access is access VT_Chunk_Table;
   procedure Free_VT_Table is new Ada.Unchecked_Deallocation (VT_Chunk_Table, VT_Chunk_Table_Access);
   procedure Free_VT_Chunk is new Ada.Unchecked_Deallocation (VT_Chunk, VT_Chunk_Access);

   type Box_Entry is record
      Header  : Lang.VM.Box_Header.Box_Header := Lang.VM.Box_Header.Make (Lang.VM.Box_Header.Kind_Int64);
      Value   : Interfaces.Unsigned_64 := 0;
      In_Use  : Boolean := False;
      Pinned  : Boolean := False;
      Gen     : Natural := 0;
      Fwd     : Natural := 0;
      Logical_Id : Natural := 0;
      Layout_Id  : Natural := 0;
      Epoch      : Natural := 0;
   end record;
   Box_Chunk_Size : constant := 2;
   type Box_Chunk is array (1 .. Box_Chunk_Size) of aliased Box_Entry;
   type Box_Chunk_Access is access Box_Chunk;
   package Box_Chunk_Vectors is new Ada.Containers.Vectors (Positive, Box_Chunk_Access);
   type Box_Chunk_Table is array (Positive range <>) of Box_Chunk_Access;
   type Box_Chunk_Table_Access is access Box_Chunk_Table;
   procedure Free_Box_Table is new Ada.Unchecked_Deallocation (Box_Chunk_Table, Box_Chunk_Table_Access);
   procedure Free_Box_Chunk is new Ada.Unchecked_Deallocation (Box_Chunk, Box_Chunk_Access);
   procedure Free_Large_Table is new Ada.Unchecked_Deallocation (Large_Buffer_Array, Large_Buffer_Array_Access);

   type Index_Array is array (Positive range <>) of Natural;
   type Index_Array_Access is access Index_Array;

   type Handle_Entry is record
      Target   : TW := Lang.VM.Tagged_Word.Make_Small_Int (0);
      Epoch    : Natural := 0;
      RefCount : Natural := 0;
      In_Use   : Boolean := False;
   end record;
   type Handle_Array is array (Positive range <>) of Handle_Entry;
   type Handle_Array_Access is access Handle_Array;

   type Process;
   type Process_Access is access all Process;

   Max_Native_Allocs : constant := 256;
   type Native_Buffer is array (Positive range <>) of aliased Interfaces.Unsigned_8;
   type Native_Buffer_Access is access all Native_Buffer;
   type Native_Allocation is record
      Addr  : Interfaces.Unsigned_64 := 0;
      Size  : Natural := 0;
      Buf   : Native_Buffer_Access := null;
      In_Use: Boolean := False;
   end record;
   type Native_Allocation_Array is array (1 .. Max_Native_Allocs) of Native_Allocation;
   type Native_Allocation_Access is access Native_Allocation_Array;

   type Mail_Entry is record
      Block : Process_Access := null;
      Root  : TW := Lang.VM.Tagged_Word.Make_Small_Int (0);
   end record;
   type Mail_Array is array (Positive range <>) of Mail_Entry;
   type Mail_Array_Access is access Mail_Array;
   procedure Free_Mail is new Ada.Unchecked_Deallocation (Mail_Array, Mail_Array_Access);

   type Process is record
      Id         : Natural := 0;
       String_Pool  : Str_Chunk_Table_Access := null;
       String_Chunks : Natural := 0;
       Str_Cap      : Natural := 0;
       Object_Pool  : Obj_Chunk_Table_Access := null;
       Object_Chunks : Natural := 0;
       Obj_Cap      : Natural := 0;
       VTable_Pool  : VT_Chunk_Table_Access := null;
       VTable_Chunks : Natural := 0;
       VT_Cap       : Natural := 0;
        Box_Pool     : Box_Chunk_Table_Access := null;
        Box_Chunks   : Natural := 0;
        Box_Cap      : Natural := 0;
        Str_Free     : Index_Array_Access := null;
        Str_Free_Top : Natural := 0;
        Obj_Free     : Index_Array_Access := null;
        Obj_Free_Top : Natural := 0;
        VT_Free      : Index_Array_Access := null;
        VT_Free_Top  : Natural := 0;
        Box_Free     : Index_Array_Access := null;
        Box_Free_Top : Natural := 0;
         Large_Buffers : Large_Buffer_Array_Access := null;
         Regions      : Lang.VM.Gc_Policy.Region_Array := (others => <>);
         Region_Next  : Lang.VM.Gc_Policy.Region_Id := 1;
         Status     : Process_Status := Proc_Runnable;
       GC_Pending : Boolean := False;
       GC_Generation : Natural := 0;
       Major_GC      : Boolean := False;
       Allocs_Since_GC : Natural := 0;
       Allocs_Since_Major : Natural := 0;
       Live_Hint     : Natural := 0;
       Live_After    : Natural := 0;
       Live_After_Major : Natural := 0;
       Minors_Since_Major : Natural := 0;
       Force_Major   : Boolean := False;
        Remembered_List : Index_Array_Access := null;
        Remembered_N    : Natural := 0;
        Handle_Table     : Handle_Array_Access := null;
        Handle_Cap       : Natural := 0;
        Handle_Top       : Natural := 0;
        Pinned_Str_Count : Natural := 0;
        Pinned_Obj_Count : Natural := 0;
        Pinned_Box_Count : Natural := 0;
        Pinned_Bytes     : Natural := 0;
       Result     : TW := Lang.VM.Tagged_Word.Make_Small_Int (0);
       Reductions : Natural := 2000;
       Frames     : Frame_Array_Access := null;
       Depth      : Natural := 0;
       Stack      : Value_Array_Access := null;
       Sp         : Natural := 1;
       Mail           : Mail_Array_Access := null;
       Mail_Head      : Natural := 0;
       Mail_Count     : Natural := 0;
       Blocked_Until  : Natural := 0;
       Recv_Timed_Out : Boolean := False;
       Lim_Reductions : Natural := Natural'Last;
       Lim_Memory     : Natural := Natural'Last;
       Lim_Mailbox    : Natural := Natural'Last;
       Lim_Deny       : Natural := 0;
       Violated       : Boolean := False;
       Assigned_Thread : Natural := 1;
        Deep_Copy_In_Progress : Boolean := False;
        Young_K        : Natural := 1;
        Last_K         : Natural := 1;
        Bytes_Since_GC : Natural := 0;
        Queued    : Boolean := False;
        Timer_Gen : Natural := 0;
          Concurrent_Marking : Boolean := False;
          Concurrent_Allocs_Since_Yield : Natural := 0;
          Concurrent_Mark_Stack : System.Address := System.Null_Address;
          Concurrent_Mgr      : System.Address := System.Null_Address;
         Concurrent_Markers  : System.Address := System.Null_Address;
           Concurrent_Workers  : Positive := 1;
           Native_Count    : Natural := 0;
           Native_Bytes    : Natural := 0;
           Native_Pool     : Native_Allocation_Access := null;
           Shadow_Barrier_Active : Boolean := False;
           Shadow_Barrier_Slot   : Natural := 0;
           Shadow_Barrier_Field  : Natural := 0;
           Shadow_Barrier_Old    : TW := Lang.VM.Tagged_Word.Make_Small_Int (0);
           Shadow_Barrier_Hits   : Natural := 0;
           Shadow_Barrier_Misses : Natural := 0;
           Handshake_Deadline : Natural := 0;
           Handshake_Acked    : Boolean := False;
         Min_Dirty_Depth    : Natural := 0;
         Spec_Sample_Active : Boolean := False;
         Spec_Sample_Depth  : Natural := 0;
         Spec_Sample_Slice  : Natural := 0;
         Spec_Sample_Owner  : Natural := 0;
          Spec_Sample_Start  : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
          Next_Logical_Id    : Natural := 1;

          Region_Buffers     : Lang.VM.Region_Buffer.Buffer_Table (1 .. 4) := (others => <>);
          Buffer_Top         : Natural := 0;
          Next_Buffer_Id     : Natural := 1;

          PCMM_Extent_Id     : Natural := 0;
          PCMM_Reserved      : Natural := 0;
          PCMM_Committed     : Natural := 0;
          PCMM_Live          : Natural := 0;
          PCMM_Contract_Due  : Ada.Real_Time.Time := Ada.Real_Time.Time_First;
       end record;

   package Process_Vectors is new Ada.Containers.Vectors (Positive, Process_Access);
   package Process_Lists is new Ada.Containers.Doubly_Linked_Lists (Process_Access);

   type Timer_Entry is record
      Deadline : Natural;
      Pid      : Natural;
      Gen      : Natural;
   end record;
   package Timer_Vectors is new Ada.Containers.Vectors (Positive, Timer_Entry);

   type Sched_State is record
      Runq     : Process_Lists.List;
      Runnable : Natural := 0;
      Timers   : Timer_Vectors.Vector;
   end record;
   type Sched_Access is access Sched_State;

   type Inbound_Kind is (Inbound_Adopt, Inbound_Deliver, Inbound_Steal, Inbound_Denied);
   type Inbound is record
      Kind : Inbound_Kind := Inbound_Adopt;
      Proc : Process_Access := null;
      Msg  : Process_Access := null;
      Thief : Natural := 0;
      Pid  : Natural := 0;
      Root : TW := Lang.VM.Tagged_Word.Make_Small_Int (0);
   end record;
   package Inbound_Vectors is new Ada.Containers.Vectors (Positive, Inbound);
   type Inbox_Array is array (Worker_Index) of Inbound_Vectors.Vector;

   type Socket_Access is access GNAT.Sockets.Socket_Type;
   package Socket_Vectors is new Ada.Containers.Vectors (Positive, Socket_Access);
   package Bool_Vectors is new Ada.Containers.Vectors (Positive, Boolean);
   package Status_Vectors is new Ada.Containers.Vectors (Positive, Process_Status);

   protected type Registry_Type is
      procedure Register (P : Process_Access; Workers : Positive;
                          Pid : out Natural; Worker : out Positive);
      function Lookup (Pid : Natural) return Process_Access;
      procedure Retire (Pid : Natural; Result : TW);
      function Main_Result return TW;
      procedure Route (Pid : Natural; Proc : out Process_Access; Owner : out Natural);
      function Owner_Of (Pid : Natural) return Natural;
      procedure Set_Status (Pid : Natural; Status : Process_Status);
      function Status_Of (Pid : Natural) return Process_Status;
      function Migrations return Natural;
      procedure Note_Violation;
      function Violations return Natural;
      procedure Reassign (Pid : Natural; Worker : Positive);
      function First return Process_Access;
      function Count return Natural;
      procedure Net_Open (Sock : GNAT.Sockets.Socket_Type; Handle : out Natural);
      procedure Net_Get (Handle : Integer; Sock : out GNAT.Sockets.Socket_Type;
                         Usable : out Boolean);
      procedure Net_Retire (Handle : Integer);
   private
      Procs     : Process_Vectors.Vector;
      Main_Value : TW := Lang.VM.Tagged_Word.Make_Small_Int (0);
      Moves     : Natural := 0;
      Violations_Count : Natural := 0;
      Assigned  : Worker_Counts := (others => 0);
      Statuses  : Status_Vectors.Vector;
      Net_Socks : Socket_Vectors.Vector;
      Net_Live  : Bool_Vectors.Vector;
   end Registry_Type;

   protected type Sleeper_Type is
      procedure Signal;
      entry Wait;
   private
      Signaled : Boolean := False;
   end Sleeper_Type;
   type Sleeper_Array is array (Worker_Index) of Sleeper_Type;

   protected type Dispatch_Type is
      procedure Start (Workers : Positive);
      function Worker_Count return Natural;
      function Now return Natural;
      procedure Advance (Delta_Reductions : Natural; Wake : out Worker_Flags);
      procedure Post (Worker : Positive; Item : Inbound; Wake : out Worker_Flags);
      procedure Take (Worker : Positive; Items : out Inbound_Vectors.Vector);
      procedure Go_Idle (Worker : Positive; Deadline : Natural;
                         Finished, Sleeping : out Boolean; Wake : out Worker_Flags);
      function Finished return Boolean;
      procedure Exit_Worker;
      entry Join;
   private
      Clock_Now : Natural := 0;
      Total     : Natural := 0;
      Active    : Natural := 0;
      Exited    : Natural := 0;
      Done      : Boolean := False;
      Waiting   : Worker_Flags := (others => False);
      Deadlines : Worker_Times := (others => Natural'Last);
      Inbox     : Inbox_Array;
   end Dispatch_Type;

   protected type Jit_Gate_Type is
      procedure Compile (Slot : Lang.VM.Code.Jit_Slot_Access;
                         Code : Lang.VM.Code.Code_Access);
      procedure Promote (Slot : Lang.VM.Code.Jit_Slot_Access);
   end Jit_Gate_Type;

   protected type Console_Type is
      procedure Put_Line (S : String);
      procedure Put_Error_Line (S : String);
      procedure Flush_All;
      procedure Read_Line (Line : out Unbounded_String);
   end Console_Type;

   protected type Interp_Lock_Type is
      entry Acquire;
      procedure Release;
   private
      Held : Boolean := False;
   end Interp_Lock_Type;

   type Bucket_Count_Array is array (0 .. 20) of Natural;
   type Bucket_Ns_Array is array (0 .. 20) of Interfaces.Unsigned_64;

   Pause_Sample_Count : constant := 4096;
   type Pause_Sample_Array is array (0 .. Pause_Sample_Count - 1) of Interfaces.Unsigned_64;

   type Gc_Stat is record
      Passes         : Natural := 0;
      Minor_Passes   : Natural := 0;
      Major_Passes   : Natural := 0;
      Heaps_Walked   : Natural := 0;
      Major_Heaps    : Natural := 0;
      Foreign_Walks : Natural := 0;    
      Freed_Minor    : Natural := 0;
      Freed_Major    : Natural := 0;
      Freed_Bytes    : Natural := 0;
      Alloc_Bytes    : Natural := 0;
      Promoted       : Natural := 0;
      Pause_Total_Ns : Interfaces.Unsigned_64 := 0;
      Pause_Major_Ns : Interfaces.Unsigned_64 := 0;
      Pause_Max_Ns   : Interfaces.Unsigned_64 := 0;
      Allocs_Total   : Natural := 0;
      Young_Seen     : Natural := 0;
      Young_Survived : Natural := 0;
      Mark_Total_Ns  : Interfaces.Unsigned_64 := 0;
      Objects_Scanned : Natural := 0;
      Refs_Scanned   : Natural := 0;
      Remembered_Scanned : Natural := 0;
       Violations     : Natural := 0;
       Bucket_Passes  : Bucket_Count_Array := (others => 0);
       Bucket_Ns      : Bucket_Ns_Array := (others => 0);
       Pause_Samples  : Pause_Sample_Array := (others => 0);
       Pause_Count    : Natural := 0;
       Compacted_Objects : Natural := 0;
       Compact_Pause_Ns  : Interfaces.Unsigned_64 := 0;
    end record;
   type Gc_Stat_Array is array (Worker_Index) of Gc_Stat;

   type Migr_Stat is record
      Count   : Natural := 0;
      Entries : Natural := 0;
   end record;
   type Migr_Stat_Array is array (Worker_Index) of Migr_Stat;

   type Shared_Object is limited record
      Registry  : Registry_Type;
      Policy    : Lang.VM.Gc_Policy.Store;
      Dispatch  : Dispatch_Type;
      Sleepers  : Sleeper_Array;
      Gate      : Jit_Gate_Type;
      Console   : Console_Type;
      Interp    : Interp_Lock_Type;
      Gc_Stats  : Gc_Stat_Array;
      Migr_Stats : Migr_Stat_Array;
   end record;
   type Shared_Access is access all Shared_Object;

   Field_Pool_Max   : constant := 4;
   Field_Pool_Depth : constant := 512;
   type Pool_Counts is array (1 .. Field_Pool_Max) of Natural;
   type Pool_Items is array (1 .. Field_Pool_Max, 1 .. Field_Pool_Depth) of Value_Array_Access;
   type Field_Pool_Type is record
      Count : Pool_Counts := (others => 0);
      Items : Pool_Items := (others => (others => null));
   end record;
   type Field_Pool_Access is access Field_Pool_Type;

   type Machine is record
      Fields_Pool : Field_Pool_Access := null;
       Modu      : Ir_Module;
       Prog      : Lang.VM.Code.Program;
       Compiled  : Boolean := False;
       Func_Names : Name_Maps.Map;
       Shared    : Shared_Access := null;
       Worker_Id : Natural := 1;
       Owned     : Process_Vectors.Vector;
       Sched     : Sched_Access := null;
       Inbox_Items : Inbound_Vectors.Vector;
       GC_Stress_Interval : Natural := 0;
       Verify_Roots : Boolean := False;
       Params    : Lang.VM.Gc_Policy.Params := Lang.VM.Gc_Policy.Baseline;
       Jit_Threshold : Natural := 2;
       Initial_Memory : Natural := 2;
       Max_Memory : Natural := 0;
       Thread_Count : Natural := 1;
       Serialize : Boolean := False;
       Steal_Out : Boolean := False;
       Denials   : Natural := 0;
       Thieves   : Natural_Vectors.Vector;
       Seed      : Natural := 0;
       Executor  : Lang.VM.Scheduler.Executor_Access := Lang.VM.Scheduler.Rotation'Access;
       Current   : Process_Access := null;
       Rng       : Interfaces.Unsigned_64 := 0;
       Gc        : Gc_Stat;
       Mark_Min_Live : Natural := 16384;
       Mark_Workers : Positive := 1;
       Gc_Report : Boolean := False;
       Migr      : Migr_Stat;
       Jit_Stats : Boolean := False;
        Jit_Deopts : Boolean := False;
         Vertumnus_Enabled : Boolean := False;
         Transition_Pending : Boolean := False;
         Transition_Target  : Natural := 0;
         Transition_Protocol : Natural := 0;  
     end record;

   function Func_Index (M : Machine; Name : String) return Natural;
   procedure Spawn_Process (M : in out Machine; Func_Name : String; New_Pid : out Natural);
   procedure Run (M : in out Machine; Entry_Name : String; Thread_Count : Natural := 1);
   procedure Verify_Roots (M : in out Machine);
   function Last_Result (M : Machine) return TW;

   procedure Adopt_Local (M : in out Machine; P : Process_Access);
   procedure Set_Frame_Dirty (P : Process_Access; Depth : Natural);
   procedure Timer_Push (M : Machine; Pid, Deadline, Gen : Natural);
   function Timer_Earliest (M : Machine) return Natural;
   procedure Timer_Expire (M : Machine);
   procedure Reclaim (M : in out Machine; P : Process_Access);

   procedure Violate (M : in out Machine; P : Process_Access; Detail : String);

   procedure Set_Status (M : Machine; P : Process_Access; S : Process_Status);
   function Send_Message (M : in out Machine; Src : Process_Access;
                          Target_Pid : Natural; Value : TW) return Boolean;
   procedure Drain_Inbox (M : in out Machine);
   function Now (M : Machine) return Natural;
   function Mail_At (P : Process_Access; Index : Natural) return Mail_Entry;
   function Mail_Matches (E : Mail_Entry; Pattern : TW) return Boolean;
   function Take_Message (M : in out Machine; P : Process_Access; Index : Natural) return TW;
   procedure Give_Work (M : in out Machine; Thief : Natural);



   function Str_Slot (P : Process_Access; W : TW) return Natural;
   function Chars_Of (P : Process_Access; W : TW) return Ada.Strings.Unbounded.Unbounded_String;

   function Make_Float (M : in out Machine; P : Process_Access; Value : Long_Float) return TW;
   function Unbox_Float (P : Process_Access; W : TW) return Long_Float;

   procedure Jit_Enter (M    : in out Machine;
                        P    : Process_Access;
                        Idx  : Natural;
                        Ok   : out Boolean;
                        Slot : out System.Address;
                        Regs : out System.Address);
   procedure Jit_Leave (P : Process_Access; Value : TW; Regs : out System.Address);
   procedure Jit_Resume (P : Process_Access; Pc0 : Natural);
   function Jit_Func_Ref (M : in out Machine; P : Process_Access; Idx : Natural) return Boolean;
   function Jit_Object_Step (M : in out Machine; P : Process_Access; Idx : Natural) return Boolean;

   function Make_Int (M : in out Machine; P : Process_Access; Value : Interfaces.Integer_64)
     return TW;
   pragma Inline (Make_Int);
   function Unbox_Int (P : Process_Access; W : TW) return Interfaces.Integer_64;
   function Is_Int_Box (P : Process_Access; W : TW) return Boolean;

   function Str_At (P : Process_Access; I : Natural) return access Str_Entry;
   function Obj_At (P : Process_Access; I : Natural) return access Obj_Entry;
   pragma Inline (Str_At, Obj_At);
   function VT_At (P : Process_Access; I : Natural) return access VTable_Entry;
   function Box_At (P : Process_Access; I : Natural) return access Box_Entry;

   procedure Free_Values is new Ada.Unchecked_Deallocation (Value_Array, Value_Array_Access);

   function Take_Fields (M : in out Machine; N : Natural) return Value_Array_Access;
   procedure Recycle_Fields (M : in out Machine; A : in out Value_Array_Access);
   procedure Free_Natural_Array is new Ada.Unchecked_Deallocation (VC.Natural_Array, VC.Natural_Array_Access);
   procedure Free_Frames is new Ada.Unchecked_Deallocation (Frame_Array, Frame_Array_Access);
   procedure Free_Index is new Ada.Unchecked_Deallocation (Index_Array, Index_Array_Access);
   procedure Free_Process is new Ada.Unchecked_Deallocation (Process, Process_Access);
   function Str_Ptr (Slot : Natural) return TW;

   function Text_Length (P : Process_Access; W : TW) return Interfaces.Integer_64;
   function Int_To_Text (M : in out Machine; P : Process_Access; W : TW) return TW;
   function Obj_Ptr (Slot : Natural) return TW;
   function Box_Ptr (Slot : Natural) return TW;
   function Obj_Slot (P : Process_Access; W : TW) return Natural;

   procedure Note_Field_Store (P : Process_Access; O : Natural; W : TW);
   function Box_Slot (P : Process_Access; W : TW) return Natural;

end Lang.VM.Machine;
