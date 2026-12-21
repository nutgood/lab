# Single source of truth for the physical hosts.
{
  network = {
    # 2x10G LACP bond: k3s, cilium native routing, ceph
    cluster = {
      prefixLength = 16;
      gateway = "10.5.0.1";
    };
    # 2.5G port: management / ssh / nixos-anywhere
    mgmt.prefixLength = 24;
    # home LAN (tadpole + Home Assistant); tagged on the k3s nodes' mgmt port
    lan = {
      vlan = 1;
      prefixLength = 24;
      gateway = "10.0.0.1";
      nameservers = [
        "10.0.0.1"
        "1.1.1.1"
      ];
    };
    nameservers = [
      "10.5.0.1"
      "1.1.1.1"
    ];
  };

  k3s = {
    # first server, runs --cluster-init
    initServer = "mcnug-1";
    podCidr = "10.42.0.0/16";
    serviceCidr = "10.43.0.0/16";
  };

  hosts = {
    mcnug-1 = {
      clusterIp = "10.5.0.11";
      mgmtIp = "10.90.0.11";
      mgmtMac = "58:47:ca:7d:9a:52";
      bondMac = "58:47:ca:7d:9a:50";
      osDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_1TB_S73VNU0X810771T";
      cephDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_2TB_S7L9NJ0Y320889W";
    };
    mcnug-2 = {
      clusterIp = "10.5.0.12";
      mgmtIp = "10.90.0.12";
      mgmtMac = "58:47:ca:7c:85:c3";
      bondMac = "58:47:ca:7c:85:c1";
      osDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_EVO_1TB_S7M3NL0X956632P";
      cephDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_2TB_S7L9NJ0Y103913A";
    };
    mcnug-3 = {
      clusterIp = "10.5.0.13";
      mgmtIp = "10.90.0.13";
      mgmtMac = "58:47:ca:7d:98:7a";
      bondMac = "58:47:ca:7d:98:78";
      osDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_EVO_Plus_1TB_S7U5NJ0XC03178R";
      cephDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_2TB_S7L9NJ0Y320869H";
    };
    # Ryzen 7 255 mini PC on the home LAN; static host + HAOS VM addresses.
    tadpole = {
      mgmtIp = "10.0.0.16";
      mgmtMac = "38:05:25:37:d1:60";
      haosIp = "10.0.0.94";
      haosMac = "52:54:00:4d:c4:04";
      # USB radios passed through to the HAOS VM (lsusb vendor:product)
      haosUsb = [
        {
          name = "Nabu Casa ZWA-2 (Z-Wave)";
          vendor = "0x303a";
          product = "0x4001";
        }
        {
          name = "Sonoff Zigbee 3.0 USB Dongle Plus";
          vendor = "0x10c4";
          product = "0xea60";
        }
      ];
      osDisk = "/dev/disk/by-id/nvme-CT1000P310SSD8_25184FF142BE";
    };
    # Ryzen 9 9950X desktop (ASRock B650M) on the home LAN: headless dev box for T3.
    # One btrfs (data single, metadata raid1) spans both 2TB NVMes.
    toady = {
      mgmtIp = "10.0.0.110";
      # Intel 82599 10G SFP+, second port
      mgmtMac = "98:b7:85:22:64:67";
      osDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_2TB_S7KHNJ0X724873T";
      dataDisk = "/dev/disk/by-id/nvme-Samsung_SSD_990_PRO_2TB_S7KHNU0Y836931D";
    };
    # NixOS desktop KubeVirt VM (kubernetes/apps/mcnug/vms/froggy) on the pod
    # network, so it has no LAN address: deploys and SSH go over the tailnet.
    # public MX hosts (terraform/mx.tf); public addresses stay out of the repo,
    # so they're reached over the tailnet (install: LAB_TARGET=<public ip>)
    bullfrog = {
      mgmtIp = "bullfrog";
      osDisk = "/dev/sda";
    };
    peeper = {
      mgmtIp = "peeper";
      osDisk = "/dev/sda";
    };
    froggy = {
      mgmtIp = "froggy";
      # the VM spec gives the root disk this serial
      osDisk = "/dev/disk/by-id/virtio-froggy-root";
    };
    # M4 Mac mini (16GB) on the home LAN, nix-darwin: leca's Mac and a T3 dev box.
    minimac = {
      mgmtIp = "10.0.0.59";
    };
    # M5 Ultra Mac Studio, nix-darwin: leca's workstation.
    giantmac = {
      mgmtIp = "10.0.0.48";
    };
  };
}
