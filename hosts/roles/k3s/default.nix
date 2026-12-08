# Minisforum MS-01 (Intel 12th/13th gen, X710 + i226) running HA k3s + a Rook OSD.
{ ... }:
{
  imports = [
    ./network.nix
    ./k3s.nix
  ];

  boot.kernelModules = [ "kvm-intel" ];
  hardware.cpu.intel.updateMicrocode = true;
}
