# One btrfs across both 2TB NVMes: data "single" (4TB, no redundancy), metadata
# raid1. disko formats disks in name order, so "data" only gets a bare
# partition and the filesystem is created from "os" with both devices.
{ host, ... }:
let
  opts = [
    "compress=zstd:1"
    "noatime"
  ];
in
{
  disko.devices.disk = {
    data = {
      type = "disk";
      device = host.dataDisk;
      content = {
        type = "gpt";
        partitions.btrfs.size = "100%";
      };
    };

    os = {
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
          btrfs = {
            size = "100%";
            content = {
              type = "btrfs";
              extraArgs = [
                "-f"
                "-d"
                "single"
                "-m"
                "raid1"
                "/dev/disk/by-partlabel/disk-data-btrfs"
              ];
              subvolumes = {
                "@root" = {
                  mountpoint = "/";
                  mountOptions = opts;
                };
                "@nix" = {
                  mountpoint = "/nix";
                  mountOptions = opts;
                };
                "@home" = {
                  mountpoint = "/home";
                  mountOptions = opts;
                };
                "@log" = {
                  mountpoint = "/var/log";
                  mountOptions = opts;
                };
              };
            };
          };
        };
      };
    };
  };
}
