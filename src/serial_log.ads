package Serial_Log is
   Baud_Rate : constant := 57_600;

   procedure Initialize;
   procedure Put_Line (Line : String);
end Serial_Log;
