with Lang.VM.Gc_Policy; use Lang.VM.Gc_Policy;
with Lang.VM.Machine; use Lang.VM.Machine;
with Lang.VM.Tagged_Word; use Lang.VM.Tagged_Word;
with Lang.VM.Allocator;

package body Lang.VM.Vertumnus.Transition_Manager is

   function Protocol_Name (P : Protocol_Class) return String is
   begin
      case P is
         when Proto_Incremental => return "incremental";
         when Proto_Handshake => return "handshake";
         when Proto_Safepoint => return "safepoint";
         when Proto_DrainThenSwitch => return "drain-then-switch";
      end case;
   end Protocol_Name;

   function Classify (From, To : Lang.VM.Gc_Policy.Params) return Protocol_Class is
   begin
      if From.Strategy /= To.Strategy then
         return Proto_Safepoint;
      end if;
      if From.Promotion /= To.Promotion then
         return Proto_Handshake;
      end if;
      return Proto_Incremental;
   end Classify;

   function All_Handshakes_Acknowledged (M : Lang.VM.Machine.Machine; Now : Natural) return Boolean is
   begin
      for P of M.Owned loop
         if P /= null and then P.Handshake_Deadline > 0 then
            if not P.Handshake_Acked and then Now >= P.Handshake_Deadline then
               return False;  
            end if;
         end if;
      end loop;
      return True;
   end All_Handshakes_Acknowledged;

    function Verify_Shadow_Barrier (M : Lang.VM.Machine.Machine) return Boolean is
    begin
       for P of M.Owned loop
          if P /= null and then P.Shadow_Barrier_Active then
             if P.Shadow_Barrier_Hits > 0 then
                declare
                   Old : constant Lang.VM.Machine.TW := P.Shadow_Barrier_Old;
                   Src : constant Natural := P.Shadow_Barrier_Slot;
                begin
                   if Src > 0 and then Src <= P.Obj_Cap and then Obj_At (P, Src).In_Use then
                      if Lang.VM.Tagged_Word.Is_Box (Old) then
                         declare
                            S : constant Natural := Lang.VM.Machine.Box_Slot (P, Old);
                         begin
                            if S > 0 and then Lang.VM.Machine.Box_At (P, S).In_Use then
                               if Lang.VM.Machine.Box_At (P, S).Gen + P.Young_K >= P.GC_Generation then
                                  if not Obj_At (P, Src).Remembered then
                                     return False;  
                                  end if;
                               end if;
                            end if;
                         end;
                       elsif Lang.VM.Tagged_Word.Is_Heap_Pointer (Old) then
                         declare
                            S : constant Natural := Lang.VM.Machine.Obj_Slot (P, Old);
                         begin
                            if S > 0 and then Lang.VM.Machine.Obj_At (P, S).In_Use then
                               if Lang.VM.Machine.Obj_At (P, S).Gen + P.Young_K >= P.GC_Generation then
                                  if not Obj_At (P, Src).Remembered then
                                     return False;  
                                  end if;
                               end if;
                            end if;
                         end;
                      end if;
                   end if;
                end;
             end if;
          end if;
       end loop;
       return True;
    end Verify_Shadow_Barrier;

   procedure Arm_Shadow_Barrier (M : in out Lang.VM.Machine.Machine;
                                  Slot, Field : Natural; Old_Value : Lang.VM.Machine.TW) is
   begin
      for P of M.Owned loop
         if P /= null then
            P.Shadow_Barrier_Active := True;
            P.Shadow_Barrier_Slot   := Slot;
            P.Shadow_Barrier_Field  := Field;
            P.Shadow_Barrier_Old    := Old_Value;
            P.Shadow_Barrier_Hits   := 0;
            P.Shadow_Barrier_Misses := 0;
         end if;
      end loop;
   end Arm_Shadow_Barrier;

   procedure Disarm_Shadow_Barrier (M : in out Lang.VM.Machine.Machine) is
   begin
      for P of M.Owned loop
         if P /= null then
            P.Shadow_Barrier_Active := False;
         end if;
      end loop;
   end Disarm_Shadow_Barrier;

   procedure Set_Handshake_Deadline (P : Lang.VM.Machine.Process_Access; Deadline : Natural) is
   begin
      P.Handshake_Deadline := Deadline;
      P.Handshake_Acked      := False;
   end Set_Handshake_Deadline;

   function Handshake_Timed_Out (P : Lang.VM.Machine.Process_Access; Now : Natural) return Boolean is
   begin
      return P.Handshake_Deadline > 0 and then not P.Handshake_Acked and then Now >= P.Handshake_Deadline;
   end Handshake_Timed_Out;

   procedure Handshake_Ack (P : Lang.VM.Machine.Process_Access) is
   begin
      P.Handshake_Acked := True;
   end Handshake_Ack;

   procedure Prepare_Transition (M : in out Lang.VM.Machine.Machine; Id : Policy.Id_Range;
                                 Protocol : out Protocol_Class) is
      Current : constant Lang.VM.Gc_Policy.Params := M.Shared.Policy.Current;
      Now     : constant Natural := Lang.VM.Machine.Now (M);
   begin
      Protocol := Classify (Current, Policy.Table (Id));

      if Protocol = Proto_Handshake and then not All_Handshakes_Acknowledged (M, Now) then
         Protocol := Proto_DrainThenSwitch;
      end if;

      if Protocol = Proto_Handshake or else Protocol = Proto_Safepoint then
         Arm_Shadow_Barrier (M, 0, 0, Lang.VM.Tagged_Word.Make_Small_Int (0));
      end if;

      if Protocol = Proto_Handshake then
         M.Transition_Protocol := Protocol_Class'Pos (Protocol);
         for P of M.Owned loop
            if P /= null then
               Set_Handshake_Deadline (P, Now + 10000);
            end if;
         end loop;
      elsif Protocol = Proto_DrainThenSwitch then
          M.Transition_Pending := True;
          M.Transition_Target  := Id;
          M.Transition_Protocol := Protocol_Class'Pos (Protocol);
       else
         M.Shared.Policy.Set (Policy.Table (Id));
      end if;
   end Prepare_Transition;

   procedure Complete_Transition (M : in out Lang.VM.Machine.Machine; Id : Policy.Id_Range;
                                  Protocol : out Protocol_Class) is
      Now     : constant Natural := Lang.VM.Machine.Now (M);
      Shadow_Ok : Boolean := True;
   begin
      Protocol := Protocol_Class'Val (M.Transition_Protocol);

      if M.Transition_Protocol = Protocol_Class'Pos (Proto_Handshake) then
         if not All_Handshakes_Acknowledged (M, Now) then
            Protocol := Proto_DrainThenSwitch;
         end if;
      end if;

      Shadow_Ok := True;
      if Protocol = Proto_Handshake or else Protocol = Proto_Safepoint then
         if not Verify_Shadow_Barrier (M) then
            Protocol := Proto_DrainThenSwitch;
            Shadow_Ok := False;
         end if;
      end if;

      if Shadow_Ok or else Protocol = Proto_DrainThenSwitch then
         M.Shared.Policy.Set (Policy.Table (Id));
      end if;

      M.Transition_Pending := False;
      M.Transition_Target  := 0;
      M.Transition_Protocol := Protocol_Class'Pos (Proto_Incremental);

      if Shadow_Ok then
         Disarm_Shadow_Barrier (M);
      end if;
   end Complete_Transition;

end Lang.VM.Vertumnus.Transition_Manager;
