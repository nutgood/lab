# Headless AMD mini PC whose only job is the Home Assistant OS VM.
{ ... }:
{
  imports = [
    ./network.nix
    ./haos.nix
  ];

  boot.kernelModules = [ "kvm-amd" ];
  hardware.cpu.amd.updateMicrocode = true;
}
