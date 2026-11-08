with Ada.Real_Time; use Ada.Real_Time;
with STM32.Board;   use STM32.Board;
with STM32.Device;  use STM32.Device;
with STM32.GPIO;
with BMP_Fonts;     use BMP_Fonts;
with GUI;           use GUI;
with DHT11;
use type DHT11.Reading_Status;

procedure assignment2 is

   -- Main loop period
   Tick_Period : constant Time_Span := Milliseconds (20);
   Next_Tick   : Time               := Clock;

   --  Temperature / humidity sensor (DHT11) fetch period
   Sample_Period : constant Time_Span :=
     Milliseconds (DHT11.Min_Sample_Period_Ms);
   Next_Sample : Time := Clock;

   --  Setup sensor object associated with pin PI0
   Sensor : DHT11.Sensor (Pin => PI0'Access);

   -- Default sensor values and status
   Temperature : Natural              := 0;
   Humidity    : Natural              := 0;
   Status      : DHT11.Reading_Status := DHT11.No_Response;

   -- Screen drawing procedure
   procedure Draw_Screen is
   begin
      GUI.Begin_Frame; -- Begin rendering
      GUI.Clear_Screen;
      GUI.Put_Line ("Assignment 2 - ENPM615");

      if Status = DHT11.Ok then
         GUI.Put_Line ("Temperature: " & Temperature'Image & " C");
         GUI.Put_Line ("Humidity: " & Humidity'Image & "%");
      else
         GUI.Put_Line ("Sensor error: " & Status'Image);
      end if;

      GUI.End_Frame; -- End rendering
   end Draw_Screen;

begin
   -- Initialize LEDs and turn them off
   Initialize_LEDs;
   All_LEDs_Off;

   -- Initialize on-board button
   Configure_User_Button_GPIO;

   -- Clear the screen before drawing (also initializes it if not already...)
   GUI.Clear_Screen;
   Set_Font (Font16x24);

   -- Initialize sensor object we assigned to PI0
   DHT11.Initialize (Sensor);

   ---------------
   -- Main Loop --
   ---------------
   loop
      Next_Tick := Next_Tick + Tick_Period;

      -- If the user button is pressed, turn on the LED, otherwise turn it off.
      if STM32.GPIO.Set (User_Button_Point) then
         STM32.Board.All_LEDs_On;
      else
         STM32.Board.All_LEDs_Off;
      end if;

      -- The DHT11 sensor can only perform a read every 1 second
      --  otherwise it will probably reutrn No_Response...
      if Clock >= Next_Sample then
         Next_Sample := Clock + Sample_Period;
         DHT11.Read (Sensor, Temperature, Humidity, Status);
      end if;

      -- Draw to LCD screen
      Draw_Screen;
      delay until Next_Tick;
   end loop;

end assignment2;
