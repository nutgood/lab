{
  lib,
  pkgs,
  modulesPath,
  ...
}:
{
  imports = [
    (modulesPath + "/installer/scan/not-detected.nix")
    ./sops.nix
    ./tailscale.nix
    ./comin.nix
    ./monitoring.nix
  ];

  boot.initrd.availableKernelModules = [
    "nvme"
    "xhci_pci"
    "thunderbolt"
    "usbhid"
    "usb_storage"
    "sd_mod"
  ];
  hardware.enableRedistributableFirmware = true;
  nixpkgs.hostPlatform = "x86_64-linux";

  boot.loader.systemd-boot = {
    enable = true;
    configurationLimit = 10;
  };
  boot.loader.efi.canTouchEfiVariables = true;

  time.timeZone = "UTC";
  i18n.defaultLocale = "en_US.UTF-8";

  services.openssh = {
    enable = true;
    settings = {
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      PermitRootLogin = "prohibit-password";
    };
    # Pre-generated P-384 host key (secrets/hosts/<host>.yaml), injected by nixos-anywhere.
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ecdsa_key";
        type = "ecdsa";
        bits = 384;
      }
    ];
  };
  users.users.root.openssh.authorizedKeys.keyFiles = [ ../keys/admin.pub ];

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [ "root" ];
      auto-optimise-store = true;
    };
    gc = {
      automatic = true;
      dates = "weekly";
      options = "--delete-older-than 14d";
    };
    channel.enable = false;
  };

  services.fstrim.enable = true;
  services.fwupd.enable = true;
  zramSwap.enable = lib.mkForce false;

  environment.systemPackages = with pkgs; [
    btop
    dig
    ethtool
    git
    htop
    iperf3
    jq
    nvme-cli
    pciutils
    smartmontools
    tcpdump
    usbutils
    vim
  ];

  system.stateVersion = "26.05";
}
