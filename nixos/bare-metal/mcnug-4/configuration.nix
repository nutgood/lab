# Headless AMD mini PC whose only job is the Home Assistant OS VM.
{ ... }:
{
  imports = [
    ../../lib/disk.nix
    ../../lib/lan-bridge.nix
    ../../lib/haos-vm.nix
  ];

  boot.kernelModules = [ "kvm-amd" ];
  hardware.cpu.amd.updateMicrocode = true;
}
