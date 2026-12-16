with Ada.Command_Line;
with Ada.Containers.Vectors;
with Ada.Exceptions;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Text_IO;

procedure Main is
   use Ada.Command_Line;
   use Ada.Text_IO;

   Max_Bound : constant Natural := 1_000_000;
   package Number_Lists is new Ada.Containers.Vectors
     (Index_Type => Natural, Element_Type => Natural);
   use type Number_Lists.Vector;

   function Image (N : Natural) return String is
     (Ada.Strings.Fixed.Trim (Natural'Image (N), Ada.Strings.Both));

   function Is_Armstrong (N : Natural) return Boolean is
      Remaining : Natural := N;
      Digits_Count : Positive := 1;
      Sum : Natural := 0;
   begin
      while Remaining >= 10 loop
         Remaining := Remaining / 10;
         Digits_Count := Digits_Count + 1;
      end loop;

      Remaining := N;
      loop
         Sum := Sum + (Remaining mod 10) ** Digits_Count;
         Remaining := Remaining / 10;
         exit when Remaining = 0;
      end loop;
      return Sum = N;
   end Is_Armstrong;

   function Search_Range (First, Last : Natural) return Number_Lists.Vector is
      Found : Number_Lists.Vector;
   begin
      for N in First .. Last loop
         if Is_Armstrong (N) then
            Found.Append (N);
         end if;
      end loop;
      return Found;
   end Search_Range;

   procedure Validate_Bound (Bound : Natural) is
   begin
      if Bound > Max_Bound then
         raise Constraint_Error with "Upper bound must be in 0..1000000";
      end if;
   end Validate_Bound;

   function Search_Sequential (Bound : Natural) return Number_Lists.Vector is
   begin
      Validate_Bound (Bound);
      return Search_Range (0, Bound);
   end Search_Sequential;

   function Search_Parallel
     (Bound : Natural; Requested : Positive) return Number_Lists.Vector
   is
   begin
      Validate_Bound (Bound);
      declare
         Count : constant Positive := Bound + 1;
         Workers : constant Positive := Positive'Min (Requested, Count);
         Base : constant Positive := Count / Workers;
         Extra : constant Natural := Count mod Workers;

         type Worker_Result is record
            Numbers : Number_Lists.Vector;
            Done : Boolean := False;
         end record;
         type Result_Array is array (Positive range <>) of Worker_Result;
         Parts : Result_Array (1 .. Workers);
         Combined : Number_Lists.Vector;
      begin
         -- The enclosing block waits for every task to terminate.
         declare
            task type Worker is
               entry Start (Id : Positive; First, Last : Natural);
            end Worker;

            task body Worker is
               My_Id : Positive;
               Lo, Hi : Natural;
               Local : Number_Lists.Vector;
            begin
               accept Start (Id : Positive; First, Last : Natural) do
                  My_Id := Id;
                  Lo := First;
                  Hi := Last;
               end Start;
               Local := Search_Range (Lo, Hi);
               -- Only this task writes to its own result slot.
               Parts (My_Id).Numbers := Local;
               Parts (My_Id).Done := True;
            end Worker;

            Pool : array (1 .. Workers) of Worker;
            Next_First : Natural := 0;
            Range_Size : Positive;
         begin
            for I in Pool'Range loop
               Range_Size := Base;
               if I <= Extra then
                  Range_Size := Range_Size + 1;
               end if;
               Pool (I).Start (I, Next_First, Next_First + Range_Size - 1);
               Next_First := Next_First + Range_Size;
            end loop;
         end;

         -- All tasks have terminated. Merge in range order.
         for Part of Parts loop
            if not Part.Done then
               raise Program_Error with "A worker task failed";
            end if;
            for N of Part.Numbers loop
               Combined.Append (N);
            end loop;
         end loop;
         return Combined;
      end;
   end Search_Parallel;

   procedure Check (Condition : Boolean; Name : String) is
   begin
      if not Condition then
         raise Program_Error with "FAIL: " & Name;
      end if;
      Put_Line ("PASS: " & Name);
   end Check;

   procedure Run_Tests is
      type Number_Array is array (Positive range <>) of Natural;
      Known : constant Number_Array :=
        (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 153, 370, 371, 407,
         1634, 8208, 9474, 54748, 92727, 93084, 548834);
      Expected : Number_Lists.Vector;
      Small : Number_Lists.Vector;
      Rejected : Boolean := False;
   begin
      Check (Is_Armstrong (153) and Is_Armstrong (370)
             and Is_Armstrong (371) and Is_Armstrong (407),
             "required Armstrong numbers");
      Check (not Is_Armstrong (10) and not Is_Armstrong (154)
             and not Is_Armstrong (1_000_000), "non-Armstrong numbers");
      Small.Append (0);
      Check (Search_Parallel (0, 8) = Small, "zero bound");
      for N in 1 .. 9 loop
         Small.Append (N);
      end loop;
      Check (Search_Parallel (152, 4) = Small, "bound before 153");
      Small.Append (153);
      Check (Search_Parallel (153, 4) = Small, "inclusive upper bound");
      Check (Search_Parallel (9, 20) = Search_Sequential (9),
             "more tasks requested than numbers");
      Check (Search_Parallel (407, 1) = Search_Sequential (407)
             and Search_Parallel (407, 4) = Search_Sequential (407)
             and Search_Parallel (407, 7) = Search_Sequential (407),
             "sequential and parallel results");
      for N of Known loop
         Expected.Append (N);
      end loop;
      Check (Search_Sequential (Max_Bound) = Expected
             and Search_Parallel (Max_Bound, 4) = Expected,
             "complete range up to 1000000");
      begin
         Validate_Bound (Max_Bound + 1);
      exception
         when Constraint_Error => Rejected := True;
      end;
      Check (Rejected, "bound above maximum rejected");
      Put_Line ("Tests passed: 9/9");
   end Run_Tests;

begin
   if Argument_Count = 1 and then Argument (1) = "--test" then
      Run_Tests;
   elsif Argument_Count = 2 then
      declare
         Bound : constant Natural := Natural'Value (Argument (1));
         Requested : constant Positive := Positive'Value (Argument (2));
         Found : constant Number_Lists.Vector := Search_Parallel (Bound, Requested);
      begin
         Put_Line ("Range: 0.." & Image (Bound));
         Put_Line ("Tasks requested: " & Image (Requested));
         Put_Line ("Tasks used: " & Image (Positive'Min (Requested, Bound + 1)));
         Put ("Armstrong numbers:");
         for N of Found loop
            Put (" " & Image (N));
         end loop;
         New_Line;
         Put_Line ("Count: " & Image (Natural (Found.Length)));
      end;
   else
      Put_Line (Standard_Error, "Usage: armstrong <upper bound 0..1000000> <positive task count>");
      Put_Line (Standard_Error, "       armstrong --test");
      Set_Exit_Status (Failure);
   end if;
exception
   when E : others =>
      Put_Line (Standard_Error, "Error: " & Ada.Exceptions.Exception_Message (E));
      Set_Exit_Status (Failure);
end Main;
