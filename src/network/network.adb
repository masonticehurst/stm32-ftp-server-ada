with Ada.Real_Time;                use Ada.Real_Time;
with Ada.Synchronous_Task_Control; use Ada.Synchronous_Task_Control;
with Interfaces;                   use Interfaces;
with System;

with Ethernet.MDIO;
with Ethernet.PHY_Management;
with Net.DHCP;             use Net.DHCP;
with Net.DNS;
with Net.Generic_Receiver;
with Net.Interfaces;
with Net.NTP;
with Net.Protos.Arp;
with Net.STM32_Interfaces; use Net.STM32_Interfaces;

with TCP;
with Clock;

package body Network is

   Board_MAC : constant Net.Ether_Addr := (0, 16#81#, 16#E1#, 5, 5, 1);

   --  The on-board LAN8742A PHY answers at MDIO address 0
   PHY_Address : constant Ethernet.MDIO.PHY_Index := 0;

   MAC  : aliased STM32_Ifnet;
   DHCP : Client;

   --  The time comes from the NTP server that the DHCP server names, or
   --  failing that, from the public pool
   NTP_Host    : constant String := "pool.ntp.org";
   Time_Lookup : aliased Net.DNS.Query;
   Time_Client : aliased Net.NTP.Client;

   type Time_Step is (Find_Server, Resolving, Syncing);

   Time_Server : Net.Ip_Addr := (others => 0);

   Step     : Time_Step := Find_Server;
   Retry_At : Time      := Time_First;
   Next_NTP : Time      := Time_First;

   --  Task that dispatches received frames (ARP, ICMP, UDP, TCP). It runs
   --  above the network task so replies are handled as soon as they arrive.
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

   protected body Shared is
      procedure Set (Value : Info) is
      begin
         Data := Value;
      end Set;

      function Get return Info is (Data);
   end Shared;

   task Manager with
      Storage_Size         => 16 * 1_024,
      Secondary_Stack_Size => 2 * 1_024,
      Priority             => System.Default_Priority + 1
   ;

   --  True when the PHY's ID register reads as neither all zeroes nor ones
   function PHY_Present return Boolean is
      Value : Unsigned_16;
      Ok    : Boolean;
   begin
      MAC.MDIO.Read_Register (PHY_Address, 2, Value, Ok);
      return Ok and then Value not in 0 | 16#FFFF#;
   end PHY_Present;

   function Link_Is_Up return Boolean is
      PHY : Ethernet.PHY_Management.PHY_Status;
      Ok  : Boolean;
   begin
      Ethernet.PHY_Management.Get_Status (MAC.MDIO, PHY_Address, PHY, Ok);
      return Ok and then PHY.Link_Up;
   end Link_Is_Up;

   ---------------
   -- Keep_Time --
   ---------------

   --  One step of finding an NTP server, then of keeping in step with it.
   --  Called by the network task while the board has an address.
   procedure Keep_Time is
      use type Net.Ip_Addr;
      No_Address : constant Net.Ip_Addr := (others => 0);
      Server     : Net.Ip_Addr;
      Error      : Net.Error_Code;
      Reference  : Net.NTP.NTP_Reference;
   begin
      case Step is
         when Find_Server =>
            if Ada.Real_Time.Clock < Retry_At then
               return;
            end if;

            Server := DHCP.Get_Config.Ntp;
            if Server /= No_Address then
               Time_Server := Server;
               Time_Client.Initialize (MAC'Access, Time_Server);
               Step := Syncing;
            else
               Time_Lookup.Resolve (MAC'Access, NTP_Host, Error);
               Step     := Resolving;
               Retry_At := Ada.Real_Time.Clock + Seconds (30);
            end if;

         when Resolving =>
            case Time_Lookup.Get_Status is
               when Net.DNS.NOERROR =>
                  Time_Server := Time_Lookup.Get_Ip;
                  Time_Client.Initialize (MAC'Access, Time_Server);
                  Step := Syncing;

               when Net.DNS.PENDING =>
                  if Ada.Real_Time.Clock > Retry_At then
                     Step := Find_Server;
                  end if;

               when others =>
                  Step     := Find_Server;
                  Retry_At := Ada.Real_Time.Clock + Seconds (30);
            end case;

         when Syncing =>
            if Ada.Real_Time.Clock >= Next_NTP then
               Time_Client.Process (Next_NTP);
            end if;

            Reference := Time_Client.Get_Reference;
            if Reference.Status in Net.NTP.SYNCED | Net.NTP.RESYNC then
               Clock.Set (Reference);
            end if;
      end case;
   end Keep_Time;

   task body Manager is
      State        : Info;
      Link, Leased : Boolean  := False;
      Next_Poll    : Time;
      Next_ARP     : Time;
      Ignore       : Time;
      Bus_Clock    : constant := 179_999_999;
   begin
      Suspend_Until_True (Started);
      MAC.Mac   := Board_MAC;
      State.MAC := Board_MAC;

      --  Taken from Network demos...
      --  The MAC reset in Configure never completes without the clock that
      --  the PHY supplies, so first make sure the PHY answers
      MAC.MDIO.Configure (STM32F42X_Pins, HCLK => Bus_Clock);
      if not PHY_Present then
         State.State := PHY_Not_Found;
         Shared.Set (State);
         while not PHY_Present loop
            delay until Ada.Real_Time.Clock + Seconds (1);
         end loop;
      end if;

      --  Taken from ada-enet demo code...
      MAC.Configure (STM32F42X_Pins, RMII => True, HCLK => Bus_Clock);
      LAN_Receiver.Start;
      TCP.Initialize (MAC'Access);
      DHCP.Initialize (MAC'Access);

      Next_Poll := Ada.Real_Time.Clock;
      Next_ARP  := Next_Poll;

      loop
         Link := Link_Is_Up;

         --  The DHCP retry timer keeps running while the cable is out, so a
         --  request goes out as soon as it is plugged in
         if Link then
            DHCP.Process (Ignore);
         end if;

         if Ada.Real_Time.Clock >= Next_ARP then
            Net.Protos.Arp.Timeout (MAC);
            Next_ARP := Next_ARP + Seconds (1);
         end if;

         Leased :=
           DHCP.Get_State in STATE_BOUND | STATE_RENEWING | STATE_REBINDING;

         if Leased then
            Keep_Time;
         end if;

         State :=
           (State =>
              (if not Link then Cable_Unplugged elsif Leased then Connected
               else Acquiring_Address),
            MAC     => MAC.Mac, IP => MAC.Ip, Netmask => MAC.Netmask,
            Gateway => MAC.Gateway);
         Shared.Set (State);

         Next_Poll := Next_Poll + Milliseconds (100);
         delay until Next_Poll;
      end loop;
   end Manager;

   procedure Initialize is
   begin
      Set_True (Started);
   end Initialize;

   function Current return Info is (Shared.Get);

end Network;
