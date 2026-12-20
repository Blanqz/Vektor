with Lang.VM.Vertumnus.Observation;

package Lang.VM.Vertumnus.Decision_Record is

   type Kind_Kind is (Dec_Noop, Dec_Transition, Dec_Retain, Dec_Reverse,
                      Dec_Retire, Dec_Critical, Dec_Operator);

   procedure Set_Path (Path : String);

   function Fixed (X : Long_Float; Decimals : Positive) return String;

   procedure Write
     (Kind      : Kind_Kind;
      Window    : Natural;
      Epoch     : Natural;
      Profile   : String;
      Active    : Natural;
      Candidate : Natural;
      Trigger   : String;
      Protocol  : String;
      J_Mean    : Long_Float;
      J_Se      : Long_Float;
      Predicted : Long_Float;
      Outcome   : String;
      Rationale : String);

   procedure Write_Window
     (Window : Natural;
      Epoch  : Natural;
      Active : Natural;
      S      : Observation.Summary;
      Phase  : Boolean);

   procedure Flush_All;

   function Count return Natural;

end Lang.VM.Vertumnus.Decision_Record;
