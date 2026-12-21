# Agent CLIs T3 drives. They move fast, so they come from nixos-unstable.
# Claude talks to cliproxyapi (quokka, on the tailnet) instead of logging in;
# codex uses quokka too (/etc/codex/config.toml).
{
  config,
  lib,
  pkgs,
  nixpkgs-unstable,
  ...
}:
let
  unstable = import nixpkgs-unstable {
    inherit (pkgs.stdenv.hostPlatform) system;
    config.allowUnfreePredicate = p: lib.getName p == "claude-code";
  };
in
{
  environment.systemPackages = [
    unstable.claude-code
    unstable.codex
  ];

  sops.secrets = lib.genAttrs [ "claude_base_url" "claude_auth_token" "work_domain" ] (_: {
    sopsFile = ../../secrets + "/${config.networking.hostName}.yaml";
  });

  # Managed settings and CLAUDE.md: highest precedence, so every claude (and
  # T3's) uses quokka and the admin's global instructions and preferences. The
  # workstation's machine-specific bits (app hooks, statusline, tui) stay there.
  sops.templates."claude-managed-settings.json" = {
    path = "/etc/claude-code/managed-settings.json";
    owner = "leca";
    mode = "0400";
    content = builtins.toJSON (
      import ../claude/managed-settings.nix {
        baseUrl = config.sops.placeholder.claude_base_url;
        authToken = config.sops.placeholder.claude_auth_token;
      }
    );
  };

  # Codex system config: every codex (and T3's) uses quokka, no login
  sops.templates."codex-config.toml" = {
    path = "/etc/codex/config.toml";
    owner = "leca";
    mode = "0400";
    content = import ../codex/config.nix {
      baseUrl = config.sops.placeholder.claude_base_url;
      authToken = config.sops.placeholder.claude_auth_token;
    };
  };

  # lib/claude/CLAUDE.md is public; the work domain it names comes from sops
  sops.templates."claude-managed-CLAUDE.md" = {
    path = "/etc/claude-code/CLAUDE.md";
    owner = "leca";
    mode = "0400";
    content = builtins.replaceStrings [ "@@WORK_DOMAIN@@" ] [ config.sops.placeholder.work_domain ] (
      builtins.readFile ../claude/CLAUDE.md
    );
  };

  # quokka is a *.ts.net name
  lab.tailscale.acceptDns = true;
}
