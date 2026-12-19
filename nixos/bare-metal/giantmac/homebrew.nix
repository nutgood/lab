# What Nix can't or shouldn't provide on giantmac. Tailscale, NetBird and
# Battle.net ship as pkg installers with system extensions and update
# themselves, so they stay hand-installed, as do apps with no cask.
{ ... }:
{
  homebrew = {
    enable = true;
    onActivation = {
      autoUpdate = false;
      upgrade = false;
      # anything not listed here gets uninstalled (taps too)
      cleanup = "uninstall";
    };

    taps = [
      "acsandmann/tap"
      "futo-org/tap"
    ];

    brews = [
      "acsandmann/tap/rift"
      # not in nixpkgs, or broken on darwin
      "domain-check"
      "mole"
      "openvino"
      "ralph-orchestrator"
      "thefuck"
      # the iOS toolchain expects these from Homebrew
      "cocoapods"
      "libmicrohttpd"
      "watchman"
    ];

    casks = [
      "1password"
      "1password-cli"
      "alt-tab"
      "android-commandlinetools"
      "android-platform-tools"
      "azure-cli"
      "calibre"
      "claude"
      "cleanshot"
      "codex"
      "discord"
      "futo-org/tap/futo-backups"
      "gcloud-cli"
      "ghostty"
      "helium-browser"
      "libreoffice"
      "orbstack"
      "steam"
      "t3-code"
      "telegram"
      "vlc"
      "wispr-flow"
      "zed"
      "zulip"
    ];

    masApps = {
      GarageBand = 682658836;
      iMovie = 408981434;
      Keynote = 361285480;
      Numbers = 361304891;
      Pages = 361309726;
      Xcode = 497799835;
    };
  };
}
