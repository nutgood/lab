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
      networkConfig.LinkLocalAddressing = "no";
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
