separate (Lang.VM.Machine)
   procedure Mail_Push (P : Process_Access; E : Mail_Entry) is
      Cap : constant Natural := P.Mail.all'Length;
   begin
      if P.Mail_Count = Cap then
         declare
            Bigger : constant Mail_Array_Access := new Mail_Array (1 .. 2 * Cap);
         begin
            for I in 0 .. P.Mail_Count - 1 loop
               Bigger (I + 1) := Mail_At (P, I);
            end loop;
            Free_Mail (P.Mail);
            P.Mail := Bigger;
            P.Mail_Head := 0;
         end;
      end if;
      P.Mail (((P.Mail_Head + P.Mail_Count) mod P.Mail.all'Length) + 1) := E;
      P.Mail_Count := P.Mail_Count + 1;
   end Mail_Push;
