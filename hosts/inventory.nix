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
  };
}
