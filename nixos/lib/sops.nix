# Each host decrypts with its own age key (nixos/secrets/hosts/<host>.yaml), installed
# by nixos-anywhere. The SSH host keys are P-384, which age can't use.
{ ... }:
{
  sops = {
    defaultSopsFile = ../secrets/common.yaml;
    age = {
      keyFile = "/var/lib/sops-nix/key.txt";
      sshKeyPaths = [ ];
      generateKey = false;
    };
    gnupg.sshKeyPaths = [ ];
  };
}
