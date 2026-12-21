# Base for nix-darwin hosts (the Mac counterpart of ../common.nix). Nix itself
# comes from the official installer; nix-darwin then manages nix.conf and the
# daemon. comin pulls main and switches to darwinConfigurations.<hostname>.
{ ... }:
{
  imports = [
    ../comin.nix
    ./monitoring.nix
  ];

  # Each host decrypts with its own age key (nixos/secrets/hosts/<host>.yaml),
  # installed by hand at bootstrap (see the host's configuration.nix).
  sops = {
    age = {
      keyFile = "/var/lib/sops-nix/key.txt";
      sshKeyPaths = [ ];
      generateKey = false;
    };
    gnupg.sshKeyPaths = [ ];
  };

  nix = {
    settings = {
      experimental-features = [
        "nix-command"
        "flakes"
      ];
      trusted-users = [ "root" ];
    };
    # auto-optimise-store corrupts the store on macOS; optimise on a timer instead
    optimise.automatic = true;
    gc = {
      automatic = true;
      options = "--delete-older-than 14d";
    };
    channel.enable = false;
  };

  system.stateVersion = 6;
}
