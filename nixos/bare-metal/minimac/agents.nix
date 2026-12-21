# Agent CLIs T3 drives, from nixos-unstable like toady's. Claude talks to
# cliproxyapi (quokka, a *.ts.net name; Tailscale.app's MagicDNS resolves it);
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
  # macOS location for Claude Code's managed (highest-precedence) files
  managedDir = "/Library/Application Support/ClaudeCode";
in
{
  environment.systemPackages = [
    unstable.claude-code
    unstable.codex
  ];

  sops.secrets = lib.genAttrs [ "claude_base_url" "claude_auth_token" "work_domain" ] (_: {
    sopsFile = ../../secrets/minimac.yaml;
  });

  sops.templates."claude-managed-settings.json" = {
    path = "${managedDir}/managed-settings.json";
    owner = "leca";
    mode = "0400";
    content = builtins.toJSON (
      import ../../lib/claude/managed-settings.nix {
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
    content = import ../../lib/codex/config.nix {
      baseUrl = config.sops.placeholder.claude_base_url;
      authToken = config.sops.placeholder.claude_auth_token;
    };
  };

  # lib/claude/CLAUDE.md is public; the work domain it names comes from sops
  sops.templates."claude-managed-CLAUDE.md" = {
    path = "${managedDir}/CLAUDE.md";
    owner = "leca";
    mode = "0400";
    content = builtins.replaceStrings [ "@@WORK_DOMAIN@@" ] [ config.sops.placeholder.work_domain ] (
      builtins.readFile ../../lib/claude/CLAUDE.md
    );
  };
}
