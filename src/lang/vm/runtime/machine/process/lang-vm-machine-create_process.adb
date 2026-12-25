with Lang.VM.PCMM;
with Lang.VM.Region_Buffer;
with Lang.VM.Gc_Policy;
separate (Lang.VM.Machine)
   procedure Create_Process (M : in out Machine; CI : Natural; New_Pid : out Natural) is
      P      : constant Process_Access := new Process;
      Base   : Natural;
      Worker : Positive;
   begin
      P.Frames := new Frame_Array (1 .. 1);
      P.Stack := new Value_Array (1 .. 8);
      P.Mail := new Mail_Array (1 .. 1);
      if CI > 0 then
         P.Lim_Reductions := M.Prog.Funcs (CI).Limits.Max_Reductions;
         P.Lim_Memory := M.Prog.Funcs (CI).Limits.Max_Memory;
         P.Lim_Mailbox := M.Prog.Funcs (CI).Limits.Max_Mailbox;
         P.Lim_Deny := M.Prog.Funcs (CI).Limits.Deny;
         P.Reductions := Natural'Min (P.Reductions, P.Lim_Reductions);
      end if;
      Allocator.Init_Heap (M, P);
      Lang.VM.PCMM.Init_PCMM (P);
      P.Buffer_Top := 0;
      P.Next_Buffer_Id := 1;
      for C in 1 .. 4 loop
          P.Region_Buffers (C) := Lang.VM.Region_Buffer.Make_Buffer
            (Region_Id => Lang.VM.Gc_Policy.Region_Id(C), Owner => Worker,
             Class => Lang.VM.Gc_Policy.Region_Class'Val(C), Size_Class => 0);
      end loop;
      P.PCMM_Extent_Id := Lang.VM.PCMM.Reserve_Extent (P, 64 * 1024);
      P.PCMM_Reserved := 64 * 1024;
      P.PCMM_Committed := 0;
      P.PCMM_Live := 0;
      P.PCMM_Contract_Due := Ada.Real_Time.Time_First;
      if CI > 0 then
         Push_Frame (M, P, CI, M.Prog.Funcs (CI).Frame_Size, False, 0, Base);
      end if;
      M.Shared.Registry.Register (P, Positive (Natural'Max (1, M.Thread_Count)), New_Pid, Worker);
      if Worker = M.Worker_Id then
         Adopt_Local (M, P);
      else
         Post_Item (M.Shared, Worker, (Kind => Inbound_Adopt, Proc => P, Msg => null, Thief => 0, Pid => 0, Root => Lang.VM.Tagged_Word.Make_Small_Int (0)));
      end if;
   end Create_Process;