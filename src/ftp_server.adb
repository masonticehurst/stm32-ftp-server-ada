with Ada.Real_Time; use Ada.Real_Time;
with STM32.Board;   use STM32.Board;
with STM32.Device;  use STM32.Device;
with STM32.GPIO;
with BMP_Fonts;     use BMP_Fonts;
with GUI;           use GUI;
with Net.Utils;
with Network;
with Serial_Log;

procedure ftp_server is

   use type Network.Status;

   -- Main loop period
   Tick_Period : constant Time_Span := Milliseconds (20);
   Next_Tick   : Time               := Clock;

   --  'Image without the leading space Ada puts before non-negative values
   function Trim (S : String) return String is
     (if S'Length > 0 and then S (S'First) = ' ' then S (S'First + 1 .. S'Last)
      else S);

   function Img (N : Integer) return String is (Trim (Integer'Image (N)));
   function Img (X : Float) return String is (Trim (Float'Image (X)));

   -- Screen drawing procedure
   procedure Draw_Screen is
      Network_Status : constant Network.Info := Network.Current;
   begin
      GUI.Begin_Frame; -- Begin rendering
      GUI.Clear_Screen;
      GUI.Put_Line ("ENPM818M: FTP Server");
      GUI.New_Line;

      case Network_Status.State is
         when Network.Starting =>
            GUI.Put_Line ("Ethernet: starting...");

         when Network.PHY_Not_Found =>
            GUI.Put_Line ("Ethernet: PHY not found", GUI.Red);

         when Network.Cable_Unplugged =>
            GUI.Put_Line ("Ethernet: no cable", GUI.Orange);

         when Network.Acquiring_Address =>
            GUI.Put_Line ("Ethernet: cable connected");
            GUI.Put_Line ("Requesting IP (DHCP)...", GUI.Yellow);

         when Network.Connected =>
            GUI.Put_Line ("Ethernet: connected", GUI.Green);
            GUI.Put_Line
              ("IP:      " & Net.Utils.To_String (Network_Status.IP));
            GUI.Put_Line
              ("Netmask: " & Net.Utils.To_String (Network_Status.Netmask));
            GUI.Put_Line
              ("Gateway: " & Net.Utils.To_String (Network_Status.Gateway));
      end case;

      if Network_Status.State /= Network.Starting then
         GUI.Put_Line
           ("MAC: " & Net.Utils.To_String (Network_Status.MAC), GUI.Gray);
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

   --  Serial over ST-LINK virtual COM port
   Serial_Log.Initialize;

   --  Initialize network stack
   Network.Initialize;

   ---------------
   -- Main Loop --
   ---------------
   loop
      Next_Tick := Next_Tick + Tick_Period;

      -- Draw to LCD screen
      Draw_Screen;
      delay until Next_Tick;
   end loop;

end ftp_server;
