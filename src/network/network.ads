with Net;

package Network is

   type Status is
     (Starting,           --  Still starting network task
      PHY_Not_Found,      --  The Ethernet hardware is not answering
      Cable_Unplugged,    --  No link / cable missing
      Acquiring_Address,  --  Link is up, waiting for DHCP
      Connected);         --  Link up and has an IP addr

   type Info is record
      State                : Status         := Starting;
      MAC                  : Net.Ether_Addr := (others => 0);
      IP, Netmask, Gateway : Net.Ip_Addr    := (others => 0);
   end record;

   --  Starts the network task
   procedure Initialize;

   --  Latest snapshot of the network state
   function Current return Info;

end Network;
