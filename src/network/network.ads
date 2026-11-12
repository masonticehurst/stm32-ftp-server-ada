--  Ethernet bring-up for the STM32F746G-DISCO.
--
--  A background task watches the Ethernet PHY for a cable and, once the link
--  is up, runs the DHCP client until the board has an IP address. The rest of
--  the program only calls Start once and reads the result through Current.

with Net;

package Network is

   type Status is
     (Starting,            --  Start not called yet, or still initialising
      PHY_Not_Found,       --  The Ethernet PHY does not answer (hardware)
      Cable_Unplugged,     --  No link: cable missing or far end powered off
      Acquiring_Address,   --  Link is up, DHCP is negotiating an address
      Connected);          --  DHCP lease held, IP/Netmask/Gateway are valid

   type Info is record
      State   : Status         := Starting;
      MAC     : Net.Ether_Addr := (others => 0);
      IP      : Net.Ip_Addr    := (others => 0);
      Netmask : Net.Ip_Addr    := (others => 0);
      Gateway : Net.Ip_Addr    := (others => 0);
   end record;

   --  Initializes the network drivers
   procedure Initialize;

   --  Latest snapshot of the network state. Safe to call from any task.
   function Current return Info;

end Network;
