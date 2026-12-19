# Minisforum MS-01 (Intel 12th/13th gen, X710 + i226) running HA k3s + a Rook OSD.
{ ... }:
{
  imports = [
    ../../lib/disk.nix
    ../../lib/ms01-network.nix
    ../../lib/k3s.nix
  ];

  boot.kernelModules = [ "kvm-intel" ];

  # No NVMe autonomous power states (APST). mcnug-2's 990 PRO (the OSD disk)
  # hung on Dec 10 2026 with clean SMART and only came back after a cold power
  # cycle, the known 990 PRO power-state hang. Takes effect on the next boot.
  boot.kernelParams = [ "nvme_core.default_ps_max_latency_us=0" ];

  # comin switches all three nodes within a minute of each other; restarting k3s
  # on more than one etcd member at once loses quorum. k3s changes are rolled
  # out by hand, one node at a time: `just restart-k3s`.
  systemd.services.k3s.restartIfChanged = false;
  hardware.cpu.intel.updateMicrocode = true;
}
