# Claude Code, Codex and OpenCode for leca on the T3 hosts (NixOS and
# nix-darwin), set up
# from this repo:
#   - instructions.md is CLAUDE.md (managed) and AGENTS.md for every home
#   - claude-settings.nix, codex-config.nix and opencode-config.nix are the
#     system-wide settings; opencode only ever uses nemochunk on oMLX (giantmac)
#   - each subscription in `accounts` gets its own home, ~/.claude-<account>
#     and ~/.codex-<account>, which a T3 provider instance points at. Only the
#     login lives there: sessions, memory, plans, skills and history are links
#     into ~/.claude-shared and ~/.codex-shared, so any account can pick up
#     another's session.
# Log each home in once: `CLAUDE_CONFIG_DIR=~/.claude-work claude` then /login,
# `CODEX_HOME=~/.codex-work codex login --device-auth`.
{
  config,
  lib,
  pkgs,
  nixpkgs-unstable,
  ...
}:
let
  cfg = config.lab.agents;
  inherit (pkgs.stdenv.hostPlatform) isDarwin system;
  user = "leca";
  home = config.users.users.${user}.home;
  unstable = import nixpkgs-unstable {
    inherit system;
    config.allowUnfreePredicate = p: lib.getName p == "claude-code";
  };
  # Claude Code's managed (highest-precedence) files
  claudeManaged = if isDarwin then "/Library/Application Support/ClaudeCode" else "/etc/claude-code";
  # OpenCode's managed (highest-precedence) config directory
  opencodeManaged = if isDarwin then "/Library/Application Support/opencode" else "/etc/opencode";
  ph = config.sops.placeholder;
  quokka =
    if cfg.quokka then
      {
        baseUrl = ph.claude_base_url;
        authToken = ph.claude_auth_token;
      }
    else
      null;
  shared = cfg.accounts != [ ];

  # what every account home links to in the shared store
  claudeShared = {
    dirs = [
      "projects" # sessions and auto-memory
      "file-history"
      "plans"
      "tasks"
      "teams" # agent teams
      "todos"
      "session-env"
      "skills"
      "agents"
      "commands"
      "plugins"
    ];
    files = [ "history.jsonl" ];
  };
  codexShared = {
    dirs = [
      "sessions"
      "archived_sessions"
      "memories"
      "skills"
    ];
    files = [
      "history.jsonl"
      "session_index.jsonl"
    ];
  };

  linkHome =
    tool: spec: account:
    let
      dir = "${home}/.${tool}-${account}";
      store = "${home}/.${tool}-shared";
    in
    ''
      _agents_dir ${dir}
    ''
    + lib.concatMapStrings (d: ''
      _agents_dir ${store}/${d}
      _agents_link ${dir}/${d} ${store}/${d}
    '') spec.dirs
    + lib.concatMapStrings (f: ''
      _agents_file ${store}/${f}
      _agents_link ${dir}/${f} ${store}/${f}
    '') spec.files
    + lib.optionalString (tool == "codex") ''
      _agents_link ${dir}/AGENTS.md /etc/codex/AGENTS.md
    '';

  # An org that pushes its own remote settings replaces the managed file
  # entirely (no merge), so the no-attribution settings also go in each home's
  # user settings, merged into whatever claude keeps there.
  claudeUserSettings =
    let
      managed = import ./claude-settings.nix { quokka = null; };
    in
    pkgs.writeText "claude-user-settings.json" (
      builtins.toJSON {
        inherit (managed) attribution;
        env = { inherit (managed.env) CLAUDE_CODE_SUPPRESS_SESSION_ATTRIBUTION; };
      }
    );

  # Idempotent, and never replaces a real file or directory with a link.
  homesScript = ''
    _agents_group=$(id -gn ${user})
    _agents_dir() {
      [ -d "$1" ] || install -d -m 0700 -o ${user} -g "$_agents_group" "$1"
    }
    _agents_file() {
      [ -e "$1" ] || { touch "$1" && chown ${user}:"$_agents_group" "$1" && chmod 0600 "$1"; }
    }
    _agents_link() {
      if [ -L "$1" ] || [ ! -e "$1" ]; then
        ln -sfn "$2" "$1" && chown -h ${user}:"$_agents_group" "$1"
      else
        echo "agents: $1 is not a link, leaving it (move it into $2 to share it)" >&2
      fi
    }
    _agents_claude_settings() {
      [ -s "$1" ] || { echo '{}' >"$1" && chown ${user}:"$_agents_group" "$1" && chmod 0600 "$1"; }
      if _agents_json=$(${lib.getExe pkgs.jq} -s '.[0] * .[1]' "$1" ${claudeUserSettings}); then
        [ "$_agents_json" = "$(cat "$1")" ] || printf '%s\n' "$_agents_json" >"$1"
      else
        echo "agents: $1 is not valid JSON, leaving it" >&2
      fi
    }
    _agents_dir ${home}/.claude-shared
    _agents_dir ${home}/.codex-shared
  ''
  + lib.concatMapStrings (
    a:
    linkHome "claude" claudeShared a
    + ''
      _agents_claude_settings ${home}/.claude-${a}/settings.json
    ''
    + linkHome "codex" codexShared a
  ) cfg.accounts;
in
{
  options.lab.agents = {
    accounts = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "personal"
        "work"
      ];
      description = "Subscriptions, each with its own claude and codex home sharing one store.";
    };
    quokka = lib.mkEnableOption "sending claude and codex through cliproxyapi (quokka) instead of logins";
    installCli = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install claude-code, codex and opencode from nixos-unstable.";
    };
    omlxUrl = lib.mkOption {
      type = lib.types.str;
      # giantmac over the tailnet (MagicDNS); the grant is in terraform/tailscale
      default = "http://giantmac:8000/v1";
      description = "oMLX's OpenAI-compatible endpoint, for opencode.";
    };
  };

  config = {
    environment.systemPackages = lib.optionals cfg.installCli [
      unstable.claude-code
      unstable.codex
      unstable.opencode
    ];

    sops.secrets =
      lib.genAttrs
        (
          [
            "work_domain"
            "omlx_api_key"
          ]
          ++ lib.optionals cfg.quokka [
            "claude_base_url"
            "claude_auth_token"
          ]
        )
        (_: {
          sopsFile = ../../secrets + "/${config.networking.hostName}.yaml";
        });

    # instructions.md is public; the work domain it names comes from sops
    sops.templates =
      let
        instructions = builtins.replaceStrings [ "@@WORK_DOMAIN@@" ] [ ph.work_domain ] (
          builtins.readFile ./instructions.md
        );
        forLeca = path: content: {
          inherit path content;
          owner = user;
          mode = "0400";
        };
      in
      {
        "claude-managed-settings.json" = forLeca "${claudeManaged}/managed-settings.json" (
          builtins.toJSON (import ./claude-settings.nix { inherit quokka; })
        );
        "claude-managed-CLAUDE.md" = forLeca "${claudeManaged}/CLAUDE.md" instructions;
        "codex-config.toml" = forLeca "/etc/codex/config.toml" (
          import ./codex-config.nix {
            inherit quokka;
            sqliteHome = if shared then "${home}/.codex-shared" else null;
          }
        );
        "codex-AGENTS.md" = forLeca "/etc/codex/AGENTS.md" instructions;
        "opencode.json" = forLeca "${opencodeManaged}/opencode.json" (
          builtins.toJSON (
            import ./opencode-config.nix {
              baseUrl = cfg.omlxUrl;
              apiKey = ph.omlx_api_key;
            }
          )
        );
      };

    system.activationScripts = lib.mkIf shared (
      if isDarwin then
        { postActivation.text = lib.mkAfter homesScript; }
      else
        {
          agentHomes = {
            text = homesScript;
            deps = [ "users" ];
          };
        }
    );
  };
}
