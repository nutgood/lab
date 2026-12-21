# Node metrics from the Macs to VictoriaMetrics (kubernetes/apps/mcnug/monitoring),
# like the NixOS hosts outside the cluster (../monitoring.nix): node_exporter
# and vmagent, pushing to https://vmetrics.<tailnet>.ts.net. The tailnet name
# is read from Tailscale.app when vmagent starts, so it needs no secret
# (giantmac has no sops key). Both run as launchd agents of the primary user,
# in the login session Tailscale.app runs in: no metrics while logged out.
{
  config,
  pkgs,
  ...
}:
let
  user = config.system.primaryUser;
  home = config.users.users.${user}.home;
  # 9100 is often taken by a Homebrew node_exporter
  nodeExporterAddr = "127.0.0.1:19100";

  scrapeConfig = (pkgs.formats.yaml { }).generate "vmagent-scrape.yaml" {
    scrape_configs = [
      {
        job_name = "node-exporter";
        scrape_interval = "30s";
        static_configs = [
          {
            targets = [ nodeExporterAddr ];
            labels.instance = config.networking.hostName;
          }
        ];
      }
    ];
  };

  vmagent = pkgs.writeShellScript "lab-vmagent" ''
    set -eu
    suffix=$(/Applications/Tailscale.app/Contents/MacOS/Tailscale status --json \
      | ${pkgs.jq}/bin/jq -r '.MagicDNSSuffix // empty')
    if [ -z "$suffix" ]; then
      echo "tailscale isn't up yet" >&2
      exit 1
    fi
    exec ${pkgs.vmagent}/bin/vmagent \
      -httpListenAddr=127.0.0.1:8429 \
      -promscrape.config=${scrapeConfig} \
      -remoteWrite.url="https://vmetrics.$suffix/api/v1/write" \
      -remoteWrite.tmpDataPath="${home}/Library/Caches/lab-vmagent"
  '';
in
{
  launchd.user.agents = {
    node-exporter.serviceConfig = {
      ProgramArguments = [
        "${pkgs.prometheus-node-exporter}/bin/node_exporter"
        "--web.listen-address=${nodeExporterAddr}"
        # APFS system volumes (they share the data volume's container),
        # simulator runtimes, mounted installer images, OrbStack/CoreDevice
        "--collector.filesystem.mount-points-exclude=^/(dev|Volumes/Recovery|System/Volumes/(Hardware|iSCPreboot|Preboot|Recovery|Update|VM|xarts)|private/var/run/.+|Library/Developer/.+|Users/[^/]+/(OrbStack|Library/Developer)(/.*)?)($|/)"
        "--collector.filesystem.fs-types-exclude=^(autofs|devfs|devicefs|hfs|nfs|nullfs)$"
      ];
      KeepAlive = true;
      RunAtLoad = true;
      ProcessType = "Background";
      StandardErrorPath = "${home}/Library/Logs/lab-node-exporter.log";
    };
    vmagent.serviceConfig = {
      ProgramArguments = [ "${vmagent}" ];
      KeepAlive = true;
      RunAtLoad = true;
      # retried every 30s until Tailscale.app is up
      ThrottleInterval = 30;
      ProcessType = "Background";
      StandardErrorPath = "${home}/Library/Logs/lab-vmagent.log";
    };
  };

  # A switch (comin) can load changed agents into the login session without
  # starting them (seen on minimac: runs = 0). kickstart is a no-op for a
  # running agent.
  system.activationScripts.postActivation.text = ''
    uid=$(id -u ${user} 2>/dev/null || true)
    if [ -n "$uid" ] && launchctl print "gui/$uid" >/dev/null 2>&1; then
      for agent in node-exporter vmagent; do
        launchctl kickstart "gui/$uid/org.nixos.$agent" 2>/dev/null || true
      done
    fi
  '';
}
