# Pull-mode GitOps: every host polls main and switches to its own
# nixosConfigurations.<hostname> from ./nixos. Pushing to main deploys.
{ ... }:
{
  services.comin = {
    enable = true;
    repositorySubdir = "nixos";
    remotes = [
      {
        name = "origin";
        url = "https://github.com/nutgood/lab.git";
        branches.main.name = "main";
      }
    ];
  };
}
