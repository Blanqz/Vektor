separate (Lang.VM.Machine)
   function Mail_Take_At (P : Process_Access; Index : Natural) return Mail_Entry is
      Len   : constant Natural := P.Mail.all'Length;
      Found : constant Mail_Entry := Mail_At (P, Index);
   begin
      if Index = 0 then
         P.Mail (P.Mail_Head + 1) := (others => <>);
         P.Mail_Head := (P.Mail_Head + 1) mod Len;
         P.Mail_Count := P.Mail_Count - 1;
         if P.Mail_Count = 0 then
            P.Mail_Head := 0;
         end if;
         return Found;
      end if;
      for K in Index .. P.Mail_Count - 2 loop
         P.Mail (((P.Mail_Head + K) mod Len) + 1) := Mail_At (P, K + 1);
      end loop;
      if P.Mail_Count > 0 then
         P.Mail (((P.Mail_Head + P.Mail_Count - 1) mod Len) + 1) := (others => <>);
         P.Mail_Count := P.Mail_Count - 1;
      end if;
      if P.Mail_Count = 0 then
         P.Mail_Head := 0;
      end if;
      if P.Mail_Count > 0 and then Len > 8 and then P.Mail_Count * 4 <= Len then
         declare
            New_Cap : constant Natural := Natural'Max (8, 2 * P.Mail_Count);
            Smaller : constant Mail_Array_Access := new Mail_Array (1 .. New_Cap);
         begin
            for I in 0 .. P.Mail_Count - 1 loop
               Smaller (I + 1) := Mail_At (P, I);
            end loop;
            Free_Mail (P.Mail);
            P.Mail := Smaller;
            P.Mail_Head := 0;
         end;
      end if;
      return Found;
   end Mail_Take_At;
