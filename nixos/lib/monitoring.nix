# Every host's journal goes to VictoriaLogs, and the node metrics of hosts
# outside the cluster go to VictoriaMetrics (kubernetes/apps/mcnug/monitoring).
#   - k3s nodes: node-exporter runs in the cluster. Journals go to VLSingle's
#     fixed ClusterIP (monitoring/victoria-metrics/journald-service.yaml),
#     which cilium's socket LB serves to host processes.
#   - everything else: node_exporter + vmagent, and both push over the tailnet
#     to the vmetrics and vlogs tailscale ingresses (tag:nuggets -> tag:k8s).
#     The tailnet name is a secret (common.yaml), so the URLs take it from the
#     environment.
{
  config,
  lib,
  ...
}:
let
  inCluster = config.services.k3s.enable;
  tailnetEnv = config.sops.templates."monitoring-tailnet.env".path;
in
{
  config = lib.mkMerge [
    {
      services.journald.upload = {
        enable = true;
        settings.Upload.URL =
          if inCluster then
            "http://10.43.9.28:9428/insert/journald"
          else
            # placeholder: the --url in ExecStart below wins
            "https://vlogs.$TAILNET:443/insert/journald";
      };
    }

    (lib.mkIf (!inCluster) {
      sops.secrets.tailnet = { };
      sops.templates."monitoring-tailnet.env".content = ''
        TAILNET=${config.sops.placeholder.tailnet}
      '';
      # vmetrics/vlogs.<tailnet> are *.ts.net names
      lab.tailscale.acceptDns = true;

      systemd.services.systemd-journal-upload = {
        after = [ "tailscaled.service" ];
        serviceConfig = {
          EnvironmentFile = tailnetEnv;
          # the explicit :443 matters: without a port, journal-upload appends
          # its default :19532 after the path
          ExecStart = [
            ""
            "${config.systemd.package}/lib/systemd/systemd-journal-upload --save-state --url=https://vlogs.\${TAILNET}:443/insert/journald"
          ];
        };
      };
      services.journald.upload.settings.Upload = {
        # no client certificate (both must be "-"); the server is the
        # tailscale ingress (Let's Encrypt) and the tailnet already
        # authenticates this host
        ServerKeyFile = "-";
        ServerCertificateFile = "-";
        TrustedCertificateFile = "/etc/ssl/certs/ca-certificates.crt";
      };

      services.prometheus.exporters.node = {
        enable = true;
        listenAddress = "127.0.0.1";
        enabledCollectors = [ "systemd" ];
        disabledCollectors = [
          "arp"
          "bcache"
          "fibrechannel"
          "infiniband"
          "ipvs"
          "nfsd"
          "powersupplyclass"
          "selinux"
          "tapestats"
          "watchdog"
          "xfs"
          "zfs"
        ];
        extraFlags = [
          "--collector.filesystem.mount-points-exclude=^/(dev|proc|sys|nix/store|run/(credentials|user)/.+)($|/)"
          "--collector.netdev.device-exclude=^(veth.*|vnet.*)$"
        ];
      };

      services.vmagent = {
        enable = true;
        # %{TAILNET}: vmagent expands environment variables in its flags
        remoteWrite.url = "https://vmetrics.%{TAILNET}/api/v1/write";
        prometheusConfig.scrape_configs = [
          {
            job_name = "node-exporter";
            scrape_interval = "30s";
            static_configs = [
              {
                targets = [ "127.0.0.1:${toString config.services.prometheus.exporters.node.port}" ];
                # same instance label as the cluster's node-exporter: the host name
                labels.instance = config.networking.hostName;
              }
            ];
          }
        ];
      };
      systemd.services.vmagent = {
        after = [ "tailscaled.service" ];
        serviceConfig.EnvironmentFile = tailnetEnv;
      };
    })
  ];
}
