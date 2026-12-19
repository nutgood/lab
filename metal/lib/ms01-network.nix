{
  lib,
  host,
  inventory,
  ...
}:
let
  net = inventory.network;
in
{
  networking = {
    useNetworkd = true;
    useDHCP = false;
    nameservers = net.nameservers;
    # LAN-only hosts; cilium owns packet filtering for workloads.
    firewall.enable = false;
  };

  systemd.network = {
    enable = true;
    wait-online.anyInterface = true;

    netdevs."10-bond0" = {
      netdevConfig = {
        Name = "bond0";
        Kind = "bond";
        MACAddress = host.bondMac;
      };
      bondConfig = {
        Mode = "802.3ad";
        TransmitHashPolicy = "layer2+3";
        MIIMonitorSec = "100ms";
        LACPTransmitRate = "fast";
      };
    };

    # Both X710 SFP+ ports
    networks."10-bond0-ports" = {
      matchConfig.Driver = "i40e";
      networkConfig.Bond = "bond0";
    };

    networks."20-bond0" = {
      matchConfig.Name = "bond0";
      address = [ "${host.clusterIp}/${toString net.cluster.prefixLength}" ];
      routes = [ { Gateway = net.cluster.gateway; } ];
      networkConfig.LinkLocalAddressing = "no";
      linkConfig.RequiredForOnline = "routable";
    };

    networks."30-mgmt" = {
      matchConfig.PermanentMACAddress = host.mgmtMac;
      address = [ "${host.mgmtIp}/${toString net.mgmt.prefixLength}" ];
      networkConfig = {
        LinkLocalAddressing = "no";
        VLAN = [ "lan0" ];
      };
      linkConfig.RequiredForOnline = "no";
    };

    # The home LAN arrives tagged on the mgmt port. lan0 carries no address of
    # its own: it is only the macvlan parent for pods that need to sit on the
    # LAN (mDNS/AirPrint), attached through Multus.
    netdevs."40-lan0" = {
      netdevConfig = {
        Name = "lan0";
        Kind = "vlan";
      };
      vlanConfig.Id = net.lan.vlan;
    };

    networks."40-lan0" = {
      matchConfig.Name = "lan0";
      networkConfig = {
        LinkLocalAddressing = "no";
        IPv6AcceptRA = false;
      };
      linkConfig.RequiredForOnline = "no";
    };
  };

  # k8s-friendly sysctls
  boot.kernel.sysctl = {
    "fs.inotify.max_user_instances" = 8192;
    "fs.inotify.max_user_watches" = 524288;
    "net.ipv4.ip_forward" = 1;
  };
}
