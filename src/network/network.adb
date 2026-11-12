with Ada.Real_Time;                use Ada.Real_Time;
with Ada.Synchronous_Task_Control; use Ada.Synchronous_Task_Control;
with Interfaces;                   use Interfaces;
with System;
with System.Storage_Elements;

with Ethernet.MDIO;
with Ethernet.PHY_Management;
with Net.DHCP;
with Net.Generic_Receiver;
with Net.Interfaces;
with Net.Protos.Arp;
with Net.STM32_Interfaces;
with Net.Utils;

with Serial_Log;

package body Network is

   use type Net.DHCP.State_Type;

   --  The on-board LAN8742A PHY answers at MDIO address 0
   PHY_Address : constant Ethernet.MDIO.PHY_Index := 0;

   --  The enet_stm32 driver only knows MDIO clock dividers for a bus clock
   --  below 180 MHz and raises Program_Error above that. This board runs at
   --  200 MHz, where the divider for the 150-180 MHz band (/102) is still the
   --  right one, so the driver is told the bus is just under 180 MHz.
   MDIO_Bus_Clock : constant := 179_999_999;

   Poll_Period : constant Time_Span := Milliseconds (100);
   ARP_Period  : constant Time_Span := Seconds (1);

   MAC  : aliased Net.STM32_Interfaces.STM32_Ifnet;
   DHCP : Net.DHCP.Client;

   --  Task that takes received frames from the driver and dispatches them
   --  (ARP, ICMP, UDP/DHCP). It runs above the network task and the main
   --  loop so replies are handled as soon as they arrive.
   package LAN_Receiver is new Net.Generic_Receiver
     (Ifnet    => Net.Interfaces.Ifnet_Type'Class (MAC),
      Priority => System.Default_Priority + 2);

   Started : Suspension_Object;

   protected Shared is
      procedure Set (Value : Info);
      function Get return Info;
   private
      Data : Info;
   end Shared;

   task Manager with
      Storage_Size         => 16 * 1_024,
      Secondary_Stack_Size => 2 * 1_024,
      Priority             => System.Default_Priority + 1
   ;

   ------------
   -- Shared --
   ------------

   protected body Shared is

      procedure Set (Value : Info) is
      begin
         Data := Value;
      end Set;

      function Get return Info is (Data);

   end Shared;

   -----------------
   -- PHY_Present --
   -----------------

   --  True when a PHY answers on the MDIO bus (its ID register is neither
   --  all zeroes nor all ones)
   function PHY_Present return Boolean is
      PHY_ID_1 : constant Ethernet.MDIO.Register_Index := 2;
      Value    : Unsigned_16;
      Ok       : Boolean;
   begin
      MAC.MDIO.Read_Register (PHY_Address, PHY_ID_1, Value, Ok);
      return Ok and then Value /= 0 and then Value /= 16#FFFF#;
   end PHY_Present;

   ----------------
   -- Link_Is_Up --
   ----------------

   function Link_Is_Up return Boolean is
      PHY : Ethernet.PHY_Management.PHY_Status;
      Ok  : Boolean;
   begin
      Ethernet.PHY_Management.Get_Status (MAC.MDIO, PHY_Address, PHY, Ok);
      return Ok and then PHY.Link_Up;
   end Link_Is_Up;

   -------------
   -- Manager --
   -------------

   task body Manager is
      State      : Info;
      Link       : Boolean;
      Was_Link   : Boolean := False;
      Was_Status : Status  := Starting;
      Ignore     : Time;
      Next_Poll  : Time;
      Next_ARP   : Time;

      procedure Publish (New_Status : Status) is
      begin
         State.State := New_Status;
         Shared.Set (State);
      end Publish;

   begin
      Suspend_Until_True (Started);

      MAC.Mac   := (16#00#, 16#81#, 16#E1#, 16#05#, 16#05#, 16#01#);
      State.MAC := MAC.Mac;
      Serial_Log.Put_Line ("ETH: MAC " & Net.Utils.To_String (MAC.Mac));

      --  Bring up the management bus first and make sure the PHY is there:
      --  the MAC reset in Configure below never completes without the 50 MHz
      --  reference clock that the PHY supplies.
      MAC.MDIO.Configure
        (Net.STM32_Interfaces.STM32F42X_Pins, HCLK => MDIO_Bus_Clock);

      while not PHY_Present loop
         if State.State /= PHY_Not_Found then
            Serial_Log.Put_Line ("ETH: PHY not responding");
            Publish (PHY_Not_Found);
         end if;
         delay until Clock + Seconds (1);
      end loop;

      MAC.Configure
        (Net.STM32_Interfaces.STM32F42X_Pins, RMII => True,
         HCLK                                      => MDIO_Bus_Clock);
      LAN_Receiver.Start;
      DHCP.Initialize (MAC'Access);
      Serial_Log.Put_Line ("ETH: driver ready");

      Next_Poll := Clock;
      Next_ARP  := Next_Poll;

      loop
         Link := Link_Is_Up;

         if Link /= Was_Link then
            Was_Link := Link;
            Serial_Log.Put_Line
              (if Link then "ETH: cable connected"
               else "ETH: cable unplugged");
         end if;

         --  The DHCP client only runs while there is a link. Its retry timer
         --  keeps expiring while the cable is out, so it sends a request as
         --  soon as the cable is plugged in.
         if Link then
            DHCP.Process (Ignore);
         end if;

         if Clock >= Next_ARP then
            Net.Protos.Arp.Timeout (MAC);
            Next_ARP := Next_ARP + ARP_Period;
         end if;

         State.IP      := MAC.Ip;
         State.Netmask := MAC.Netmask;
         State.Gateway := MAC.Gateway;

         if not Link then
            Publish (Cable_Unplugged);
         elsif DHCP.Get_State in Net.DHCP.STATE_BOUND |
               Net.DHCP.STATE_RENEWING | Net.DHCP.STATE_REBINDING
         then
            Publish (Connected);
         else
            Publish (Acquiring_Address);
         end if;

         if State.State /= Was_Status then
            Was_Status := State.State;
            if State.State = Connected then
               Serial_Log.Put_Line
                 ("ETH: IP " & Net.Utils.To_String (State.IP) & " mask " &
                  Net.Utils.To_String (State.Netmask) & " gateway " &
                  Net.Utils.To_String (State.Gateway));
            elsif State.State = Acquiring_Address then
               Serial_Log.Put_Line ("ETH: requesting address (DHCP)");
            end if;
         end if;

         Next_Poll := Next_Poll + Poll_Period;
         delay until Next_Poll;
      end loop;
   end Manager;

   -----------
   -- Start --
   -----------

   procedure Initialize is
   begin
      Set_True (Started);
   end Initialize;

   -------------
   -- Current --
   -------------

   function Current return Info is (Shared.Get);

end Network;
