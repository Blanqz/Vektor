
with Interfaces;

package Lang.VM.Scheduler is

   type Pick_Context is record
      Queued     : Positive;
      Randomized : Boolean;
      Draw       : Interfaces.Unsigned_64;
   end record;

   type Victim_Context is record
      Thread_Count : Positive;
      Worker       : Positive;
      Denials      : Natural;
      Randomized   : Boolean;
      Draw         : Interfaces.Unsigned_64;
   end record;

   type Executor is interface;

   function Pick (E : Executor; C : Pick_Context) return Positive is abstract;

   function Victim (E : Executor; C : Victim_Context) return Natural is abstract;

   function Steal_Amount (E : Executor; Runnable : Natural) return Natural is abstract;

   type Executor_Access is access constant Executor'Class;

   type Rotation_Type is new Executor with null record;
   overriding function Pick (E : Rotation_Type; C : Pick_Context) return Positive;
   overriding function Victim (E : Rotation_Type; C : Victim_Context) return Natural;
   overriding function Steal_Amount (E : Rotation_Type; Runnable : Natural) return Natural;

   type Reverse_Type is new Executor with null record;
   overriding function Pick (E : Reverse_Type; C : Pick_Context) return Positive;
   overriding function Victim (E : Reverse_Type; C : Victim_Context) return Natural;
   overriding function Steal_Amount (E : Reverse_Type; Runnable : Natural) return Natural;

   Rotation : aliased constant Rotation_Type := (null record);
   Reversed : aliased constant Reverse_Type  := (null record);

   function Named (Name : String) return Executor_Access;

   function Is_Named (Name : String) return Boolean;

end Lang.VM.Scheduler;
