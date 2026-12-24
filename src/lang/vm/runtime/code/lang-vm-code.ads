with Ada.Strings.Unbounded;
with System;
with Interfaces;
with Lang.VM.IR; use Lang.VM.IR;
with Lang.VM.Text;

package Lang.VM.Code is

   Compile_Error : exception;

   type Builtin_Id is (Bi_None, Bi_Puts, Bi_Concat, Bi_Len, Bi_Int_To_String,
      Bi_List_Append, Bi_List_Get, Bi_List_Len, Bi_List_Pop, Bi_List_Set,
      Bi_String_Get, Bi_String_Slice, Bi_Read_Line, Bi_Read_Int,
      Bi_Bit_And, Bi_Bit_Or, Bi_Bit_Xor, Bi_Bit_Not, Bi_Bit_Shl, Bi_Bit_Shr, Bi_Float_From_Int,
      Bi_Float_To_String, Bi_Err_Puts, Bi_Panic, Bi_Atomic_Load, Bi_Atomic_Store,
      Bi_Atomic_Add, Bi_Atomic_Cas, Bi_Value_Hash, Bi_Value_Same, Bi_Read_File, Bi_Text_Hash,
      Bi_String_Compare, Bi_String_From_Code, Bi_String_Upper, Bi_String_Lower,
      Bi_Float_Parse, Bi_Float_Sqrt, Bi_Float_Exp, Bi_Float_Ln, Bi_Float_Sin,
      Bi_Float_Cos, Bi_Float_Tan, Bi_Float_Atan, Bi_Float_Floor, Bi_Float_Ceil,
      Bi_Float_Round, Bi_Float_Trunc, Bi_Float_Pow, Bi_Float_Atan2, Bi_Float_To_Int,
      Bi_Clock_Mono_Ms, Bi_Clock_Sleep_Ms, Bi_Char_To_Text, Bi_Char_Code, Bi_Char_From_Code,
      Bi_Os_Write_File, Bi_Os_File_Exists, Bi_Os_List_Dir, Bi_Os_Get_Env, Bi_Os_Cwd,
      Bi_Os_Remove_File, Bi_Os_Make_Dir, Bi_Os_Append_File, Bi_Os_Copy_File,
      Bi_Os_Move_File, Bi_Os_File_Size, Bi_Os_Is_Dir,
      Bi_File_Read, Bi_File_Write, Bi_File_Append, Bi_File_Exists, Bi_File_Remove,
      Bi_File_Size, Bi_File_Copy, Bi_File_Move, Bi_File_Copy_Overwrite,
      Bi_String_Len, Bi_String_Starts_With, Bi_String_Ends_With, Bi_String_Contains,
      Bi_String_Index_Of, Bi_String_Last_Index_Of, Bi_String_Trim, Bi_String_Trim_Start,
      Bi_String_Trim_End, Bi_String_Split, Bi_String_Replace, Bi_String_Replace_First,
      Bi_Process_Spawn, Bi_Process_Send, Bi_Process_Try_Receive, Bi_Process_Receive, Bi_Process_Mail_Count,
      Bi_Net_Connect, Bi_Net_Send, Bi_Net_Recv, Bi_Net_Close, Bi_Net_Listen, Bi_Net_Accept);

   type Code_Instr is record
      Op           : Ir_Op := Op_Label;
      Has_Dest     : Boolean := False;
      Has_Src1     : Boolean := False;
      Has_Src2     : Boolean := False;
      Dest         : Natural := 0;
      Src1         : Natural := 0;
      Src2         : Natural := 0;
      Imm_Int      : Interfaces.Integer_64 := 0;
      Imm_Float    : Long_Float := 0.0;
      Imm_Bool     : Boolean := False;
      Cmp          : Cmp_Op := Cmp_Eq;
      Str          : Natural := 0;
      Target       : Natural := 0;
      Target_F     : Natural := 0;
      Callee       : Natural := 0;
      Builtin      : Builtin_Id := Bi_None;
      Args_First   : Natural := 0;
      Args_Count   : Natural := 0;
      Field_Index  : Natural := 0;
      Method_Index : Natural := 0;
      Recv_Timeout : Natural := 0;
      Has_Recv_Timeout : Boolean := False;
      Recv_Pattern : Natural := 0;
      Recv_Guard   : Natural := 0;
      Safepoint    : Boolean := False;
      Fast         : Boolean := False;
   end record;

   type Code_Array is array (Positive range <>) of Code_Instr;
   type Code_Access is access Code_Array;

   type Jit_Slot is record
      Native : System.Address := System.Null_Address;
      Alt    : System.Address := System.Null_Address;
      Tier   : Natural := 0;
    end record;
   type Jit_Slot_Access is access Jit_Slot;

   type Func_Code is record
      Code       : Code_Access := null;
      Frame_Size : Natural := 0;
      Owned_Mask : Interfaces.Unsigned_32 := 0;
      Flags      : Natural := 0;
      Limits     : Lang.VM.IR.Limit_Set := Lang.VM.IR.No_Limits;
      Jit        : Jit_Slot_Access := null;
   end record;

   type Func_Array is array (Positive range <>) of Func_Code;
   type Func_Array_Access is access Func_Array;

   type String_Array is array (Positive range <>) of Ada.Strings.Unbounded.Unbounded_String;
   type String_Array_Access is access String_Array;

   type Natural_Array is array (Positive range <>) of Natural;
   type Natural_Array_Access is access Natural_Array;

   type Call_Info is record
      Native     : System.Address := System.Null_Address;
      Frame_Size : Natural := 0;
      Owned_Mask : Interfaces.Unsigned_32 := 0;
   end record;
   pragma Convention (C, Call_Info);
   type Call_Info_Array is array (Natural range <>) of Call_Info;
   type Call_Info_Array_Access is access Call_Info_Array;

   type Handle_Array is array (Positive range <>) of Lang.VM.Text.Handle;
   type Handle_Array_Access is access Handle_Array;

   type Program is record
      Calls        : Call_Info_Array_Access := null;
      Funcs        : Func_Array_Access := null;
      Strings      : String_Array_Access := null;
      Name_Handles : Handle_Array_Access := null;
      Args         : Natural_Array_Access := null;
      Drops        : Natural_Array_Access := null;
   end record;

   function Compile (M : Ir_Module) return Program;

end Lang.VM.Code;
