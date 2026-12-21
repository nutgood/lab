# A public MX host (terraform/mx.tf): a small cloud VPS whose only job is to
# take SMTP connections on port 25 and hand each one, with PROXY protocol,
# over the tailnet to Stalwart (kubernetes/apps/mcnug/mail/stalwart/
# smtp-service.yaml). Nothing is queued here: while Stalwart is down a sender
# gets a temporary failure and retries.
#
# It sits on the internet, so it is locked down:
#   - inbound, the public interfaces take only tcp/25 and tailscale's udp
#     port; SSH answers on tailscale0 only, and the tailnet policy lets only
#     admins reach it (tag:mx)
#   - outbound is an allowlist: DNS, NTP, HTTPS/HTTP (nix cache, comin, the
#     tailscale control plane and DERP) and tailscale's UDP; never tcp/25 to
#     the internet, so a compromised host can't send spam
#   - its own sops file (secrets/mx.yaml) with a tag:mx auth key, never the
#     shared tag:nuggets one in common.yaml
#   - HAProxy runs sandboxed, with per-address connection and rate caps
#   - kernel, sysctl and user hardening below
{
  config,
  lib,
  modulesPath,
  host,
  ...
}:
let
  tailnetEnv = config.sops.templates."monitoring-tailnet.env".path;
in
{
  imports = [
    (modulesPath + "/profiles/qemu-guest.nix")
    (modulesPath + "/profiles/minimal.nix")
  ];

  # --- boot and disk ----------------------------------------------------------
  # Cloud VMs may boot BIOS (Hetzner) or UEFI: GRUB on a BIOS boot partition,
  # also installed as the removable EFI loader.
  boot.loader.systemd-boot.enable = lib.mkForce false;
  boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
  boot.loader.grub = {
    enable = true;
    efiSupport = true;
    efiInstallAsRemovable = true;
    configurationLimit = 5;
  };

  disko.devices.disk.os = {
    type = "disk";
    device = host.osDisk;
    content = {
      type = "gpt";
      partitions = {
        bios = {
          size = "1M";
          type = "EF02";
        };
        ESP = {
          size = "512M";
          type = "EF00";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        root = {
          size = "100%";
          content = {
            type = "filesystem";
            format = "ext4";
            mountpoint = "/";
            mountOptions = [
              "noatime"
              "nodev"
            ];
          };
        };
      };
    };
  };

  # 2 GB of RAM: comin evaluates and builds the system on the host itself
  zramSwap.enable = lib.mkOverride 40 true;
  services.fwupd.enable = lib.mkForce false;
  services.qemuGuest.enable = true;

  # --- network ----------------------------------------------------------------
  # DHCP for IPv4 on both providers; the address never appears in this repo.
  networking = {
    useNetworkd = true;
    useDHCP = false;
    nftables.enable = true;
    firewall = {
      enable = true;
      allowedTCPPorts = [ 25 ];
      # SSH on the tailnet only
      interfaces.tailscale0.allowedTCPPorts = [ 22 ];
      allowPing = true;
      logRefusedConnections = false;
      # tailscale's stateful filtering already happens in tailscaled; keep the
      # reverse path check loose so its asymmetric routes still work
      checkReversePath = "loose";
    };
  };
  # outbound allowlist, see the header; inet output hook, drop by default
  networking.nftables.tables.egress = {
    family = "inet";
    content = ''
      chain output {
        type filter hook output priority filter; policy drop;
        ct state { established, related } accept
        oifname "lo" accept
        oifname "tailscale0" accept
        meta l4proto { icmp, ipv6-icmp } accept
        udp dport { 53, 67, 123, 3478, 41641 } accept
        tcp dport { 53, 80, 443 } accept
        udp sport 41641 accept
      }
    '';
  };
  systemd.network = {
    enable = true;
    networks."10-wan" = {
      matchConfig.Name = "en* eth*";
      networkConfig = {
        DHCP = "ipv4";
        IPv6AcceptRA = false;
      };
      linkConfig.RequiredForOnline = "routable";
    };
  };
  services.resolved = {
    enable = true;
    # no multicast name resolution on a public interface
    settings.Resolve.LLMNR = false;
  };
  # nothing listens publicly but HAProxy and tailscaled: local exporters stay
  # on loopback, the firewall aside
  services.vmagent.extraArgs = [ "-httpListenAddr=127.0.0.1:8429" ];
  services.comin.exporter.listen_address = "127.0.0.1";

  # --- secrets and tailnet ----------------------------------------------------
  # own file: tailscale_authkey (tag:mx, pre-approved) and tailnet
  sops.defaultSopsFile = lib.mkForce ../secrets/mx.yaml;
  services.tailscale.openFirewall = true;
  services.openssh.openFirewall = false;

  # --- hardening ----------------------------------------------------------------
  users.mutableUsers = false;
  users.users.root.hashedPassword = "!";
  security.sudo.enable = false;
  nix.settings.allowed-users = [ "root" ];
  services.openssh.settings = {
    PermitRootLogin = lib.mkForce "prohibit-password";
    AllowTcpForwarding = false;
    AllowAgentForwarding = false;
    X11Forwarding = false;
    MaxAuthTries = 3;
    LoginGraceTime = 20;
  };

  boot.kernel.sysctl = {
    "kernel.kptr_restrict" = 2;
    "kernel.dmesg_restrict" = 1;
    "kernel.unprivileged_bpf_disabled" = 1;
    "net.core.bpf_jit_harden" = 2;
    "kernel.yama.ptrace_scope" = 2;
    "kernel.sysrq" = 0;
    "fs.protected_fifos" = 2;
    "fs.protected_regular" = 2;
    "fs.suid_dumpable" = 0;
    "net.ipv4.tcp_syncookies" = 1;
    "net.ipv4.tcp_rfc1337" = 1;
    "net.ipv4.conf.all.accept_redirects" = 0;
    "net.ipv4.conf.default.accept_redirects" = 0;
    "net.ipv4.conf.all.secure_redirects" = 0;
    "net.ipv4.conf.all.send_redirects" = 0;
    "net.ipv4.conf.default.send_redirects" = 0;
    "net.ipv4.conf.all.accept_source_route" = 0;
    "net.ipv6.conf.all.accept_redirects" = 0;
    "net.ipv6.conf.default.accept_redirects" = 0;
    "net.ipv6.conf.all.accept_source_route" = 0;
    "net.ipv4.icmp_echo_ignore_broadcasts" = 1;
    "net.ipv4.icmp_ignore_bogus_error_responses" = 1;
  };
  boot.blacklistedKernelModules = [
    "dccp"
    "sctp"
    "rds"
    "tipc"
    "firewire-core"
    "bluetooth"
    "cramfs"
    "freevxfs"
    "jffs2"
    "hfs"
    "hfsplus"
    "udf"
  ];
  boot.tmp.cleanOnBoot = true;
  systemd.coredump.settings.Coredump.Storage = "none";

  # --- SMTP forwarder -----------------------------------------------------------
  # stalwart-smtp.<tailnet> is the Stalwart SMTP tailscale service; HAProxy
  # expands "${TAILNET}" from the environment, and re-resolves it through
  # MagicDNS so a moved proxy doesn't need a restart.
  services.haproxy = {
    enable = true;
    config = ''
      global
        log stdout format raw local0 info
        maxconn 1000
        # no runtime API, no external checks
        nbthread 2

      resolvers magicdns
        nameserver ts 100.100.100.100:53
        hold valid 30s
        resolve_retries 3
        timeout resolve 1s
        timeout retry 1s

      defaults
        mode tcp
        log global
        option tcplog
        option dontlognull
        timeout connect 10s
        # RFC 5321 server timeouts are minutes long; 5m covers the DATA phase
        timeout client 5m
        timeout server 5m
        maxconn 1000

      frontend smtp
        bind :::25 v4v6
        maxconn 400
        # per source address: at most 10 open connections and 30 new ones a
        # minute; senders retry later
        stick-table type ipv6 size 200k expire 10m store conn_cur,conn_rate(60s)
        tcp-request connection track-sc0 src
        tcp-request connection reject if { sc0_conn_cur gt 10 }
        tcp-request connection reject if { sc0_conn_rate gt 30 }
        default_backend stalwart

      backend stalwart
        server stalwart "stalwart-smtp.''${TAILNET}:25" send-proxy-v2 resolvers magicdns init-addr last,libc,none
    '';
  };
  systemd.services.haproxy = {
    after = [ "tailscaled.service" ];
    wants = [ "tailscaled.service" ];
    serviceConfig = {
      EnvironmentFile = tailnetEnv;
      # on top of the module's own sandbox (User=haproxy, ProtectSystem, ...):
      # only what binding :25 and forwarding need
      CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
      PrivateTmp = true;
      PrivateDevices = true;
      ProtectKernelTunables = true;
      ProtectKernelModules = true;
      ProtectKernelLogs = true;
      ProtectControlGroups = true;
      ProtectClock = true;
      ProtectHostname = true;
      ProtectProc = "invisible";
      ProcSubset = "pid";
      RestrictAddressFamilies = [
        "AF_INET"
        "AF_INET6"
        "AF_UNIX"
      ];
      RestrictNamespaces = true;
      RestrictRealtime = true;
      RestrictSUIDSGID = true;
      LockPersonality = true;
      MemoryDenyWriteExecute = true;
      SystemCallArchitectures = "native";
      SystemCallFilter = lib.mkForce [
        "@system-service"
        "~@privileged"
      ];
      UMask = "0077";
    };
  };
}
