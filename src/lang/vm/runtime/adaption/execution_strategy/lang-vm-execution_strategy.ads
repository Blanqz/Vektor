with Ada.Real_Time;
with Interfaces;
with Lang.VM.Transformation;
with Lang.VM.Code;

package Lang.VM.Execution_Strategy is

   pragma Assertion_Policy (Check);

   use Interfaces;
   use type Interfaces.Unsigned_64;

   subtype Nanoseconds is Unsigned_64;

   type Hot_Path_Kind is (HP_Branch, HP_Loop, HP_Call_Chain);

   type Hot_Path is record
      Kind       : Hot_Path_Kind;
      Func_Id    : Natural := 0;
      Block_Id   : Natural := 0;
      Call_Site  : Natural := 0;
      Target     : Natural := 0;
      Hit_Count  : Natural := 0;
      Last_Hit   : Natural := 0;
      Threshold  : Natural := 1000;
      Active     : Boolean := False;
      Backedges  : Natural := 0;
   end record;

   type Hot_Path_Table is array (Positive range <>) of Hot_Path;

   function Discover_Hot_Paths (Max_Paths : Positive := 16)
                                return Hot_Path_Table;

   procedure Record_Hit (Kind : Hot_Path_Kind; Func_Id : Natural;
                         Block_Id : Natural := 0; Call_Site : Natural := 0;
                         Target : Natural := 0);

   type Inline_Kind is (IK_None, IK_Guard_Int, IK_Guard_Type, IK_Always);

   type Inline_Site is record
      Func_Id     : Natural := 0;
      Call_Site   : Natural := 0;
      Callee      : Natural := 0;
      Kind        : Inline_Kind := IK_None;
      Guard_Tag   : Unsigned_64 := 0;
      Inlined     : Boolean := False;
      Deopt_Reconstructible : Boolean := False;
      Added_Bytes : Natural := 0;
   end record;

   type Call_Target_Spec is record
      Call_Site   : Natural := 0;
      Target      : Natural := 0;
      Hit_Count   : Natural := 0;
      Specialized : Boolean := False;
      Guard_Tag   : Unsigned_64 := 0;
   end record;

   function Candidate_Inlining (Func_Id : Natural; Call_Site : Natural)
                                return Inline_Kind;
   function Candidate_Call_Target (Call_Site : Natural) return Natural;
   procedure Register_Inlining (Site : Inline_Site);
   procedure Register_Call_Target (Spec : Call_Target_Spec);

   function Inlining_Accepted (Added_Bytes : Natural) return Boolean;
   procedure Apply_Inlining (Func_Id : Natural; Call_Site : Natural; Callee : Natural;
                             Added_Bytes : Natural);
   function Inlined_Site (Func_Id : Natural; Call_Site : Natural) return Boolean;
   function Inlining_Count return Natural;
   function Inlined_Code_Bytes return Natural;

   type Arch_Cost_Model is record
      Icache_Line_Bytes : Natural := 64;
      Branch_Mispredict_Cycles : Natural := 15;
      Icache_Miss_Cycles : Natural := 40;
      Code_Size_Per_Instr : Natural := 4;
   end record;

   type Layout_Decision is record
      Func_Id     : Natural := 0;
      Block_Order : Unsigned_64 := 0;
      Hot_Block   : Boolean := False;
      Cold_Block  : Boolean := False;
   end record;

   type Branch_Shape is record
      Func_Id    : Natural := 0;
      Block_Id   : Natural := 0;
      Taken_Pct  : Long_Float := 0.0;
      Likely     : Boolean := False;
   end record;

   type Layout_Decision_Array is array (Positive range <>) of Layout_Decision;

   procedure Set_Cost_Model (Model : Arch_Cost_Model);
   function Cost_Model return Arch_Cost_Model;
   procedure Record_Branch (Func_Id : Natural; Block_Id : Natural;
                            Taken : Boolean);
   function Layout_Decisions (Max_Funcs : Positive := 64)
                              return Layout_Decision_Array;

   type Loop_Transform_Kind is (LT_Unroll, LT_LICM, LT_Bounds_Elim,
                                LT_Vectorize, LT_Peel);

   type Loop_Legality is record
      Func_Id        : Natural := 0;
      Loop_Id        : Natural := 0;
      Kind           : Loop_Transform_Kind := LT_Unroll;
      Semantics_Preserved : Boolean := False;
      Overflow_Safe  : Boolean := False;
      Exceptions_Safe: Boolean := False;
      Memory_Order_Safe: Boolean := False;
      Legal          : Boolean := False;
   end record;

   function Check_Loop_Legality (Func_Id : Natural; Loop_Id : Natural;
                                 Kind : Loop_Transform_Kind)
                                 return Loop_Legality;
   procedure Apply_Loop_Transform (Legality : Loop_Legality);

   type Osr_State_Map is record
      Func_Id     : Natural := 0;
      Header_Pc   : Natural := 0;
      Local_Count : Natural := 0;
      Stack_Count : Natural := 0;
      Object_Count: Natural := 0;
      Valid       : Boolean := False;
   end record;

   type Osr_Entry is record
      Func_Id    : Natural := 0;
      Loop_Id    : Natural := 0;
      Entry_Pc   : Natural := 0;
      State_Map  : Osr_State_Map;
      Active     : Boolean := False;
      Hits       : Natural := 0;
   end record;

   procedure Register_Osr_Entry (Func_Id : Natural; Loop_Id : Natural;
                                 Entry_Pc : Natural; Map : Osr_State_Map);
   function Find_Osr_Entry (Func_Id : Natural; Loop_Id : Natural;
                            Found : out Boolean) return Osr_Entry;

   procedure Invalidate_Assumption (Tag : Unsigned_64);
   procedure Invalidate_Transform (Transform : Lang.VM.Transformation.Transformation_Id);

   type Policy_Source is (Static_Heuristic, Adaptive_Measurement, Hybrid);

   type Policy_Result is record
      Source      : Policy_Source := Static_Heuristic;
      Applied     : Boolean := False;
      Benefit_Ns  : Nanoseconds := 0;
      Cost_Ns     : Nanoseconds := 0;
      Reverted    : Boolean := False;
   end record;

   type Policy_Comparison is array (Policy_Source) of Policy_Result;

   procedure Record_Policy_Result (Source : Policy_Source; Applied : Boolean;
                                   Benefit_Ns : Nanoseconds; Cost_Ns : Nanoseconds);
   function Comparison return Policy_Comparison;
   function Best_Source return Policy_Source;

   type Size_Budget is record
      Max_Code_Bytes    : Natural := 16_000_000;
      Max_Icache_Bytes  : Natural := 32_768;
      Current_Code_Bytes: Natural := 0;
      Growth_Bytes      : Natural := 0;
   end record;

   procedure Set_Size_Budget (B : Size_Budget);
   function Size_Budget_Of return Size_Budget;
   function Code_Growth_Acceptable (Added_Bytes : Natural) return Boolean;
   procedure Record_Code_Growth (Bytes : Natural);

   procedure Enable;
   procedure Disable;
   function Enabled return Boolean;

   function Report return String;

end Lang.VM.Execution_Strategy;
