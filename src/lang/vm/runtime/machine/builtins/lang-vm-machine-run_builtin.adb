separate (Lang.VM.Machine)
   procedure Run_Builtin (M    : in out Machine;
                          P    : Process_Access;
                          Base : Natural;
                          Ins  : VC.Code_Instr) is
      function Arg (I : Positive) return TW is
      begin
         return P.Stack (Base + M.Prog.Args (Ins.Args_First + I - 1));
      end Arg;

      procedure Set_Dest (W : TW) is
      begin
         P.Stack (Base + Ins.Dest) := W;
      end Set_Dest;
   begin
      case Ins.Builtin is
         when VC.Bi_Puts =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Concat =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Len =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Int_To_String =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_List_Append =>
            Run_Builtin_Lists (M, P, Base, Ins);
         when VC.Bi_List_Pop =>
            Run_Builtin_Lists (M, P, Base, Ins);
         when VC.Bi_List_Set =>
            Run_Builtin_Lists (M, P, Base, Ins);
         when VC.Bi_List_Get =>
            Run_Builtin_Lists (M, P, Base, Ins);
         when VC.Bi_List_Len =>
            Run_Builtin_Lists (M, P, Base, Ins);
         when VC.Bi_String_Get =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Slice =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Read_Line =>
            Run_Builtin_Console (M, P, Base, Ins);
         when VC.Bi_Read_Int =>
            Run_Builtin_Console (M, P, Base, Ins);
         when VC.Bi_Bit_And =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Bit_Or =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Bit_Xor =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Bit_Not =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Bit_Shl =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Float_From_Int =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Read_File =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Err_Puts =>
            Run_Builtin_Console (M, P, Base, Ins);
         when VC.Bi_Panic =>
            Run_Builtin_Console (M, P, Base, Ins);
         when VC.Bi_Atomic_Load | VC.Bi_Atomic_Store | VC.Bi_Atomic_Add | VC.Bi_Atomic_Cas =>
            Run_Builtin_Atomic (M, P, Base, Ins);
         when VC.Bi_Value_Hash | VC.Bi_Value_Same =>
            Run_Builtin_Value (M, P, Base, Ins);
         when VC.Bi_Float_To_String =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Bit_Shr =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Text_Hash =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Compare =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_From_Code =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Upper | VC.Bi_String_Lower =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Float_Parse =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Float_Sqrt | VC.Bi_Float_Exp | VC.Bi_Float_Ln | VC.Bi_Float_Sin |
              VC.Bi_Float_Cos | VC.Bi_Float_Tan | VC.Bi_Float_Atan | VC.Bi_Float_Floor |
              VC.Bi_Float_Ceil | VC.Bi_Float_Round | VC.Bi_Float_Trunc =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Float_Pow | VC.Bi_Float_Atan2 =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Float_To_Int =>
            Run_Builtin_Math (M, P, Base, Ins);
         when VC.Bi_Clock_Mono_Ms =>
            Run_Builtin_Console (M, P, Base, Ins);
         when VC.Bi_Clock_Sleep_Ms =>
            Run_Builtin_Console (M, P, Base, Ins);
         when VC.Bi_Char_To_Text =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Char_Code | VC.Bi_Char_From_Code =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_Os_Write_File =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_File_Exists =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_List_Dir =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_Get_Env =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_Cwd =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_Remove_File =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_Make_Dir =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Process_Spawn =>
            Run_Builtin_Processes (M, P, Base, Ins);
         when VC.Bi_Process_Send =>
            Run_Builtin_Processes (M, P, Base, Ins);
         when VC.Bi_Process_Receive =>
            Run_Builtin_Processes (M, P, Base, Ins);
         when VC.Bi_Process_Try_Receive =>
            Run_Builtin_Processes (M, P, Base, Ins);
         when VC.Bi_Process_Mail_Count =>
            Run_Builtin_Processes (M, P, Base, Ins);
         when VC.Bi_Net_Connect =>
            Run_Builtin_Net (M, P, Base, Ins);
         when VC.Bi_Net_Send =>
            Run_Builtin_Net (M, P, Base, Ins);
         when VC.Bi_Net_Recv =>
            Run_Builtin_Net (M, P, Base, Ins);
         when VC.Bi_Net_Close =>
            Run_Builtin_Net (M, P, Base, Ins);
         when VC.Bi_Net_Listen =>
            Run_Builtin_Net (M, P, Base, Ins);
         when VC.Bi_Net_Accept =>
            Run_Builtin_Net (M, P, Base, Ins);
         when VC.Bi_Os_Append_File =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_Copy_File =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_Move_File =>
            Run_Builtin_Files (M, P, Base, Ins);
         when VC.Bi_Os_File_Size =>
            Run_Builtin_Files (M, P, Base, Ins);
          when VC.Bi_Os_Is_Dir =>
             Run_Builtin_Files (M, P, Base, Ins);
          when VC.Bi_File_Read | VC.Bi_File_Write | VC.Bi_File_Append |
               VC.Bi_File_Exists | VC.Bi_File_Remove | VC.Bi_File_Size |
               VC.Bi_File_Copy | VC.Bi_File_Move | VC.Bi_File_Copy_Overwrite =>
             Run_Builtin_Files (M, P, Base, Ins);
          when VC.Bi_String_Starts_With =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Ends_With =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Contains =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Index_Of =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Last_Index_Of =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Trim =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Trim_Start =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Trim_End =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Split =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Replace =>
            Run_Builtin_Text (M, P, Base, Ins);
         when VC.Bi_String_Replace_First =>
            Run_Builtin_Text (M, P, Base, Ins);
         when others => null;
       end case;
   end Run_Builtin;