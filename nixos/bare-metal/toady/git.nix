# leca's git, gh and GitHub SSH, matching the admin's workstation but with
# toady's own keys and gh token (revocable on their own). Identity and
# credentials are in secrets/toady.yaml; the files are user-scoped so root's
# git (comin, nix fetches) is untouched.
{ config, pkgs, ... }:
let
  user = "leca";
  home = config.users.users.${user}.home;
  secret = {
    sopsFile = ../../secrets/toady.yaml;
    owner = user;
  };
  inherit (config.sops) placeholder secrets templates;

  gitconfig = pkgs.writeText "gitconfig" ''
    [include]
    	path = ${templates."git-identity".path}
    [user]
    	signingkey = ${secrets.github_signing_key.path}
    [gpg]
    	format = ssh
    [commit]
    	gpgsign = true
    [url "git@github.com:"]
    	insteadOf = https://github.com/
    [url "git@github.com:nutgood/"]
    	insteadOf = me:
    [column]
    	ui = auto
    [branch]
    	sort = -committerdate
    [push]
    	autoSetupRemote = true
    	default = current
  '';
  gitignore = pkgs.writeText "gitignore" ''
    .aider*
    **/CLAUDE.local.md
    **/.claude/settings.local.json
  '';
in
{
  sops.secrets = {
    git_name = secret;
    git_email = secret;
    github_push_key = secret;
    github_signing_key = secret;
    gh_token = secret;
  };

  sops.templates."git-identity" = {
    owner = user;
    content = ''
      [user]
      	name = ${placeholder.git_name}
      	email = ${placeholder.git_email}
    '';
  };

  sops.templates."gh-hosts.yml" = {
    owner = user;
    mode = "0400";
    content = ''
      github.com:
          git_protocol: ssh
          users:
              nutgood:
                  oauth_token: ${placeholder.gh_token}
          user: nutgood
          oauth_token: ${placeholder.gh_token}
    '';
  };

  programs.ssh.extraConfig = ''
    Match host github.com localuser ${user}
      IdentityFile ${secrets.github_push_key.path}
      IdentitiesOnly yes
  '';

  systemd.tmpfiles.rules = [
    "d ${home}/.config 0755 ${user} users -"
    "d ${home}/.config/git 0755 ${user} users -"
    "d ${home}/.config/gh 0700 ${user} users -"
    "L+ ${home}/.config/git/config - - - - ${gitconfig}"
    "L+ ${home}/.config/git/ignore - - - - ${gitignore}"
    "L+ ${home}/.config/gh/hosts.yml - - - - ${templates."gh-hosts.yml".path}"
  ];
}
