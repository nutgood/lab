# Pull-mode GitOps: every host polls main and switches to its own
# nixosConfigurations.<hostname> from ./metal. Pushing to main deploys.
{ ... }:
{
  services.comin = {
    enable = true;
    repositorySubdir = "metal";
    remotes = [
      {
        name = "origin";
        url = "https://github.com/nutgood/lab.git";
        branches.main.name = "main";
      }
    ];
  };
}
