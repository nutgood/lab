# opwan: public IPv4/IPv6 for k3s LoadBalancer services over a WireGuard tunnel to
# opwan's Montréal PoP, announced with BGP from BIRD. One key means one tunnel, so
# only one node imports this.
#
# Traffic in: opwan -> opwan0 -> cilium's bpf on opwan0 (it's in cilium's devices)
# -> backend pod. Replies leave from the public IP, and the `from <public prefix>
# lookup 51820` rules send them back down the tunnel instead of the home WAN.
#
# The public prefixes and our ASN are in nixos/secrets/opwan.yaml, not here:
#   networkd: drop-in for opwan0 with, per prefix, a [RoutingPolicyRule] (table
#             51820, priority 1000: after the local table, which cilium moves
#             to 100, and before tailscale's 52xx rules) and a blackhole
#             [Route], so traffic to an address no service holds is dropped
#             rather than routed back out.
#   bird:     `define OPWAN_AS = <our asn>;` plus the static protocols
#             opwan4_addrs / opwan6_addrs with one `route <prefix> blackhole;`
#             per announced prefix (BIRD has no kernel protocol, so these never
#             reach a routing table).
# The kubernetes side (the CiliumLoadBalancerIPPool) reads the same prefixes from
# cluster-settings.
{ config, ... }:
let
  table = 51820;
  secrets = config.sops.secrets;
in
{
  sops.secrets = {
    opwan_wg_key = {
      sopsFile = ../secrets/opwan.yaml;
      key = "wg_private_key";
      owner = "systemd-network";
      reloadUnits = [ "systemd-networkd.service" ];
    };
    opwan_networkd = {
      sopsFile = ../secrets/opwan.yaml;
      key = "networkd";
      owner = "systemd-network";
      # networkd also reads drop-ins from /run
      path = "/run/systemd/network/40-opwan0.network.d/prefixes.conf";
      reloadUnits = [ "systemd-networkd.service" ];
    };
    opwan_bird = {
      sopsFile = ../secrets/opwan.yaml;
      key = "bird";
      owner = "bird";
      reloadUnits = [ "bird.service" ];
    };
  };

  systemd.network = {
    netdevs."40-opwan0" = {
      netdevConfig = {
        Name = "opwan0";
        Kind = "wireguard";
        MTUBytes = "1420";
      };
      wireguardConfig = {
        PrivateKeyFile = secrets.opwan_wg_key.path;
        # AllowedIPs' default routes go here, never in main
        RouteTable = table;
      };
      wireguardPeers = [
        {
          PublicKey = "tSRlgUBMGghYH9vszkET+7DDS2JugRLslsh+KtrNJHY=";
          Endpoint = "yul.wg.opwan.io:51820";
          AllowedIPs = [
            "0.0.0.0/0"
            "::/0"
          ];
          PersistentKeepalive = 25;
        }
      ];
    };

    networks."40-opwan0" = {
      matchConfig.Name = "opwan0";
      addresses = [
        {
          Address = "169.254.64.5/32";
          Peer = "169.254.64.4/32";
        }
        # BGP over IPv6 runs on the link-local
        { Address = "fe80::2/64"; }
      ];
      networkConfig = {
        LinkLocalAddressing = "no";
        IPv6AcceptRA = false;
      };
      linkConfig.RequiredForOnline = "no";
    };
  };

  services.bird = {
    enable = true;
    config = ''
      router id 169.254.64.5;

      include "${secrets.opwan_bird.path}";

      protocol device {}

      protocol bgp opwan4 {
        local 169.254.64.5 as OPWAN_AS;
        neighbor 169.254.64.4 as 403104;
        ttl security yes;
        hold time 9;
        ipv4 {
          # cilium answers for the addresses and table ${toString table} has the
          # tunnel's default route, so nothing opwan sends is needed
          import none;
          export where proto = "opwan4_addrs";
        };
      }

      protocol bgp opwan6 {
        local fe80::2 as OPWAN_AS;
        neighbor fe80::1 as 403104;
        interface "opwan0";
        ttl security yes;
        hold time 9;
        ipv6 {
          import none;
          export where proto = "opwan6_addrs";
        };
      }
    '';
    # build-time check against a stand-in for the secret
    preCheckConfig = ''
      cat > opwan.conf <<'EOF'
      define OPWAN_AS = 4200000000;
      protocol static opwan4_addrs { ipv4; route 192.0.2.1/32 blackhole; }
      protocol static opwan6_addrs { ipv6; route 2001:db8::/48 blackhole; }
      EOF
      rm bird.conf
      sed "s|${secrets.opwan_bird.path}|$PWD/opwan.conf|" $out > bird.conf
    '';
  };
}
