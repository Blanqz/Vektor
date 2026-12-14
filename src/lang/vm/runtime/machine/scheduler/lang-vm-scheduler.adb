package body Lang.VM.Scheduler is

   use type Interfaces.Unsigned_64;

   function Pick (E : Rotation_Type; C : Pick_Context) return Positive is
      pragma Unreferenced (E);
   begin
      if not C.Randomized then
         return 1;
      end if;
      return Positive (Natural (C.Draw mod Interfaces.Unsigned_64 (C.Queued)) + 1);
   end Pick;

   function Victim (E : Rotation_Type; C : Victim_Context) return Natural is
      pragma Unreferenced (E);
   begin
      if not C.Randomized then
         return C.Denials;
      end if;
      return Natural (C.Draw mod Interfaces.Unsigned_64 (C.Thread_Count - 1));
   end Victim;

   function Steal_Amount (E : Rotation_Type; Runnable : Natural) return Natural is
      pragma Unreferenced (E);
   begin
      if Runnable >= 2 then
         return Runnable / 2;
      end if;
      return 0;
   end Steal_Amount;

   function Pick (E : Reverse_Type; C : Pick_Context) return Positive is
      pragma Unreferenced (E);
   begin
      return C.Queued;
   end Pick;

   function Victim (E : Reverse_Type; C : Victim_Context) return Natural is
      pragma Unreferenced (E);
   begin
      return C.Thread_Count - 2;
   end Victim;

   function Steal_Amount (E : Reverse_Type; Runnable : Natural) return Natural is
      pragma Unreferenced (E);
   begin
      return Runnable;
   end Steal_Amount;

   function Named (Name : String) return Executor_Access is
   begin
      if Name = "rotation" then
         return Rotation'Access;
      elsif Name = "reverse" then
         return Reversed'Access;
      else
         return null;
      end if;
   end Named;

   function Is_Named (Name : String) return Boolean is
   begin
      return Name = "rotation" or else Name = "reverse";
   end Is_Named;

end Lang.VM.Scheduler;
