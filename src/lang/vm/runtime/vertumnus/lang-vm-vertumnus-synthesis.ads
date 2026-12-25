with Lang.VM.Gc_Policy;
with Lang.VM.Vertumnus.Policy;

package Lang.VM.Vertumnus.Synthesis is

   type Features is record
      Survival        : Long_Float := 0.5;   
      Alloc_Rate      : Long_Float := 0.0;   
      Pause_Max_Ms    : Long_Float := 0.0;   
      Ref_Density     : Long_Float := 0.0;   
      Memory_Pressure : Long_Float := 0.0;   
      Fragmentation   : Long_Float := 0.0;   
      Mutator_Util    : Long_Float := 1.0;  
   end record;

   type Synth_Result is record
      Id       : Policy.Id_Range;
      Params   : Lang.VM.Gc_Policy.Params;
      Distance : Long_Float;   
      Novel    : Boolean;      
   end record;

   Synth_Distance_Threshold : constant Long_Float := 0.15;

   function Synthesize_From_Features (F : Features) return Lang.VM.Gc_Policy.Params;

   function Find_Nearest
     (Candidate : Lang.VM.Gc_Policy.Params; out Distance : Long_Float)
     return Policy.Id_Range;

   function Synthesize_Candidate (F : Features) return Synth_Result;

end Lang.VM.Vertumnus.Synthesis;
