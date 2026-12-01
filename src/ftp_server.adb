with Ada.Real_Time; use Ada.Real_Time;
with STM32.Board;   use STM32.Board;
with STM32.Device;  use STM32.Device;
with STM32.GPIO;
with BMP_Fonts;     use BMP_Fonts;
with Cortex_M.Cache;
with FTP;
with GUI;           use GUI;
with HAL.Bitmap;
with Net.Utils;
with Network;
with Storage;

procedure ftp_server is

   use type Network.Status;

   --  Main loop period, renders at 10FPS
   Tick_Period : constant Time_Span := Milliseconds (100);
   Next_Tick   : Time               := Clock;

   --  'Image without the leading space Ada puts before non-negative values
   function Trim (S : String) return String is
     (if S'Length > 0 and then S (S'First) = ' ' then S (S'First + 1 .. S'Last)
      else S);

   function Img (N : Integer) return String is (Trim (Integer'Image (N)));
   function Img (X : Float) return String is (Trim (Float'Image (X)));

   --  Frames drawn so far, which moves the upload bar along
   Frame_Count : Natural := 0;

   --  SD card state and file transfer progress
   procedure Draw_FTP_Status is
      Done  : constant Natural := FTP.Bytes_Done;
      Total : constant Natural := FTP.Bytes_Total;

      --  Text, cut short with "..." if it is wider than the screen, as
      --  file names can be
      function Fitted (Text : String) return String is
      begin
         if GUI.Text_Width (Text) <= GUI.Line_Width then
            return Text;
         end if;
         for Last in reverse Text'First .. Text'Last - 1 loop
            if GUI.Text_Width (Text (Text'First .. Last) & "...") <=
              GUI.Line_Width
            then
               return Text (Text'First .. Last) & "...";
            end if;
         end loop;
         return "...";
      end Fitted;

      --  The bar fills the two lines below the transfer's text
      function Bar_Area return HAL.Bitmap.Rect is
        ((Position => (GUI.Margin, GUI.Cursor_Y + 3), Width => GUI.Line_Width,
          Height   => 2 * GUI.Line_Height - 8));
   begin
      if not FTP.Disk_Mounted then
         GUI.Put_Line ("SD card: not found", GUI.Red);
      end if;

--  Who is connected? Print their address and the user they are logged in with
      if FTP.Client_Connected then
         declare
            User : constant String := FTP.Client_User;
         begin
            GUI.Put_Line ("FTP client: " & FTP.Client_Address, GUI.Green);
            GUI.Put_Line
              (Fitted
                 (if User = "" then "Logging in..." else "User: " & User));
         end;
      else
         GUI.Put_Line ("FTP: waiting for a client", GUI.Gray);
      end if;

      case FTP.Transfer is
         when FTP.None =>
            null;

         when FTP.Upload =>
            GUI.Put_Line (Fitted ("Upload: " & FTP.File_Name), GUI.Cyan);
            GUI.Put_Line (Fitted (Img (Done) & " bytes received"), GUI.Cyan);

            --  Clients do not say how large an upload is so show activity without percentage
            GUI.Draw_Activity_Bar (Bar_Area, Step => Frame_Count * 20);
            GUI.New_Line;
            GUI.New_Line;

         when FTP.Download =>
            --  The percentage is written inside the bar
            GUI.Put_Line (Fitted ("Download: " & FTP.File_Name), GUI.Cyan);
            GUI.Put_Line
              (Fitted (Img (Done) & " of " & Img (Total) & " bytes"),
               GUI.Cyan);

            GUI.Draw_Progress_Bar
              (Bar_Area, Value => Long_Long_Integer (Done),
               Maximum         => Long_Long_Integer (Total));
            GUI.New_Line;
            GUI.New_Line;
      end case;
   end Draw_FTP_Status;

   -- Screen drawing procedure
   procedure Draw_Screen is
      Network_Status : constant Network.Info := Network.Current;
   begin
      GUI.Begin_Frame; -- Begin rendering
      GUI.Clear_Screen;
      GUI.Put_Line ("ENPM818M: FTP Server");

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
      end case;

      if Network_Status.State /= Network.Starting then
         GUI.Put_Line
           ("MAC: " & Net.Utils.To_String (Network_Status.MAC), GUI.Gray);
      end if;

      Draw_FTP_Status;

      GUI.End_Frame; -- End rendering
   end Draw_Screen;

begin
   -- Disable DCache due to weird display behavior with it enabled...
   Cortex_M.Cache.Disable_D_Cache;

   -- Initialize LEDs and turn them off
   Initialize_LEDs;
   All_LEDs_Off;

   -- Clear the screen before drawing (also initializes it if not already...)
   GUI.Clear_Screen;
   Set_Font (Font12x12);

   --  Initialize network stack
   Network.Initialize;

   --  Start the FTP server, with the microSD card for storage
   Storage.Initialize;
   FTP.Start;

   ---------------
   -- Main Loop --
   ---------------
   loop
      Next_Tick := Next_Tick + Tick_Period;

      -- Draw to LCD screen
      Draw_Screen;

      -- Increment frame counter for activity bar
      Frame_Count :=
        (if Frame_Count = Natural'Last then 0 else Frame_Count + 1);

      if Next_Tick < Clock then
         Next_Tick := Clock;
      end if;

      -- Wait until next tick
      delay until Next_Tick;
   end loop;

end ftp_server;
