# Single NIC enslaved to br0 so the HAOS VM sits directly on the home LAN
# (mDNS/SSDP discovery needs L2). br0 keeps the NIC's MAC.
{ host, inventory, ... }:
let
  lan = inventory.network.lan;
in
{
  networking = {
    useNetworkd = true;
    useDHCP = false;
    nameservers = lan.nameservers;
    # Only filters the host itself; bridged VM traffic is not touched.
    firewall.enable = true;
  };

  systemd.network = {
    enable = true;

    netdevs."10-br0".netdevConfig = {
      Name = "br0";
      Kind = "bridge";
      MACAddress = host.mgmtMac;
    };

    networks."10-lan" = {
      matchConfig.PermanentMACAddress = host.mgmtMac;
      networkConfig.Bridge = "br0";
      linkConfig.RequiredForOnline = "enslaved";
    };

    networks."20-br0" = {
      matchConfig.Name = "br0";
      address = [ "${host.mgmtIp}/${toString lan.prefixLength}" ];
      routes = [ { Gateway = lan.gateway; } ];
      networkConfig.IPv6AcceptRA = true;
      linkConfig.RequiredForOnline = "routable";
    };
  };
}
