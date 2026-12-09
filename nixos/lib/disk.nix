# ext4 OS on host.osDisk. On the mcnug nodes the 2TB NVMe (host.cephDisk) is left raw for a Rook OSD.
{ host, ... }:
{
  disko.devices.disk.os = {
    type = "disk";
    device = host.osDisk;
    content = {
      type = "gpt";
      partitions = {
        ESP = {
          size = "1G";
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
            mountOptions = [ "noatime" ];
          };
        };
      };
    };
  };
}
