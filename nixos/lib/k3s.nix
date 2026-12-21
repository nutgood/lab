# HA k3s (embedded etcd) on every host. Cilium replaces flannel/kube-proxy and is
# installed by k3s itself (it has to exist before anything else can schedule).
# Flux is bootstrapped the same way and takes over everything under ./kubernetes.
{
  config,
  lib,
  pkgs,
  host,
  inventory,
  ...
}:
let
  name = config.networking.hostName;
  isInit = name == inventory.k3s.initServer;
  initIp = inventory.hosts.${inventory.k3s.initServer}.clusterIp;

  flux = rec {
    # renovate: datasource=github-releases depName=fluxcd/flux2 extractVersion=^v(?<version>.+)$
    version = "2.10.2";
    install = pkgs.fetchurl {
      url = "https://github.com/fluxcd/flux2/releases/download/v${version}/install.yaml";
      hash = "sha256-QoqWjvayvLPCubmewDrdjPI4Q3TC3z/tsujDLjyPw3Q=";
    };
  };

  # gVisor for pods that run untrusted code (hector sandboxes), picked by
  # runtimeClassName: gvisor. k3s's generated containerd config imports this dir.
  runscConfig = pkgs.writeText "runsc.toml" ''
    [runsc_config]
      systemd-cgroup = "true"
  '';
  containerdGvisor = pkgs.writeText "gvisor.toml" ''
    [plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runsc]
      runtime_type = "io.containerd.runsc.v1"
    [plugins.'io.containerd.cri.v1.runtime'.containerd.runtimes.runsc.options]
      TypeUrl = "io.containerd.runsc.v1.options"
      ConfigPath = "${runscConfig}"
  '';
  # Raw block volumes are owned by the pod's runAsUser/runAsGroup instead of
  # root, so non-root pods (CDI importers, KubeVirt's virt-launcher) can open
  # their block-mode PVCs.
  containerdBlockDevices = pkgs.writeText "block-devices.toml" ''
    [plugins.'io.containerd.cri.v1.runtime']
      device_ownership_from_security_context = true
  '';
in
{
  sops.secrets = lib.genAttrs [ "k3s_token" "flux_age_key" ] (_: {
    sopsFile = ../secrets/k3s.yaml;
  });

  # Flux decryption key, rendered straight into k3s's auto-deploy dir.
  sops.templates."flux-sops-age.yaml" = {
    path = "/var/lib/rancher/k3s/server/manifests/flux-sops-age.yaml";
    content = builtins.toJSON {
      apiVersion = "v1";
      kind = "List";
      items = [
        {
          apiVersion = "v1";
          kind = "Namespace";
          metadata.name = "flux-system";
        }
        {
          apiVersion = "v1";
          kind = "Secret";
          metadata = {
            name = "sops-age";
            namespace = "flux-system";
          };
          stringData."age.agekey" = config.sops.placeholder.flux_age_key;
        }
      ];
    };
  };

  # Rook/ceph-csi expect these to already be loaded.
  boot.kernelModules = [
    "rbd"
    "ceph"
  ];
  environment.systemPackages = [ pkgs.lvm2 ];

  services.k3s = {
    enable = true;
    role = "server";
    clusterInit = isInit;
    serverAddr = lib.optionalString (!isInit) "https://${initIp}:6443";
    tokenFile = config.sops.secrets.k3s_token.path;
    nodeIP = host.clusterIp;
    disable = [
      "traefik"
      "servicelb"
      "local-storage"
      "metrics-server"
    ];
    extraFlags = [
      "--flannel-backend=none"
      "--disable-network-policy"
      "--disable-kube-proxy"
      "--cluster-cidr=${inventory.k3s.podCidr}"
      "--service-cidr=${inventory.k3s.serviceCidr}"
      "--tls-san=${host.clusterIp}"
      "--tls-san=${host.mgmtIp}"
      "--tls-san=${name}"
      "--etcd-expose-metrics"
      "--kube-controller-manager-arg=bind-address=0.0.0.0"
      "--kube-scheduler-arg=bind-address=0.0.0.0"
    ];
    gracefulNodeShutdown.enable = true;

    autoDeployCharts.cilium = {
      name = "cilium";
      repo = "https://helm.cilium.io";
      # renovate: datasource=helm depName=cilium registryUrl=https://helm.cilium.io
      version = "1.20.5";
      hash = "sha256-DHWS63UXns9G3T7CIUWRbwFkxEASFOoVr7WyMLHRGiE=";
      targetNamespace = "kube-system";
      # run the helm job on the host network; there is no CNI yet
      extraFieldDefinitions.spec.bootstrap = true;
      values = {
        # restart the agents when this config changes
        rollOutCiliumPods = true;
        # pod MTU fits the opwan tunnel (opwan0, 1420). cilium drops replies too
        # big for it without an ICMP, so public services would stall seconds
        # per connection. Its fib check also counts the 14-byte ethernet header
        # of bond0 against opwan0's L3 MTU (+4), so the ceiling is 1410, not
        # 1420. ceph is on the host network and keeps 1500.
        MTU = 1400;
        kubeProxyReplacement = true;
        # socket LB only in the host netns, or it bypasses the tailscale proxy pods
        socketLB.hostNamespaceOnly = true;
        # every node is a k3s server, so the apiserver is always local
        k8sServiceHost = "127.0.0.1";
        k8sServicePort = 6443;
        ipam.mode = "kubernetes";
        routingMode = "native";
        autoDirectNodeRoutes = true;
        ipv4NativeRoutingCIDR = inventory.k3s.podCidr;
        bpf.masquerade = true;
        # opwan0 (public IPs, on the node in lib/opwan.nix) so cilium answers
        # LoadBalancer traffic arriving through the tunnel
        devices = [
          "bond0"
          "opwan+"
        ];
        l2announcements.enabled = true;
        # leave other CNI configs alone: Multus (kubernetes/apps/mcnug/operators/
        # multus) chains in front of cilium for pods with a second interface
        cni.exclusive = false;
        externalIPs.enabled = true;
        operator.replicas = 2;
        hubble = {
          enabled = true;
          relay.enabled = true;
          ui.enabled = true;
        };
        # with flannel disabled k3s leaves containerd on its default
        # /opt/cni/bin + /etc/cni/net.d, which are also cilium's defaults
      };
    };

    manifests = {
      runtimeclass-gvisor.content = {
        apiVersion = "node.k8s.io/v1";
        kind = "RuntimeClass";
        metadata.name = "gvisor";
        handler = "runsc";
      };
      flux-install.source = flux.install;
      flux-sync.content = [
        {
          apiVersion = "source.toolkit.fluxcd.io/v1";
          kind = "GitRepository";
          metadata = {
            name = "lab";
            namespace = "flux-system";
          };
          spec = {
            interval = "5m";
            url = "https://github.com/nutgood/lab";
            ref.branch = "main";
          };
        }
        {
          apiVersion = "kustomize.toolkit.fluxcd.io/v1";
          kind = "Kustomization";
          metadata = {
            name = "cluster";
            namespace = "flux-system";
          };
          spec = {
            interval = "10m";
            path = "./kubernetes/clusters/mcnug";
            prune = true;
            sourceRef = {
              kind = "GitRepository";
              name = "lab";
            };
            decryption = {
              provider = "sops";
              secretRef.name = "sops-age";
            };
          };
        }
      ];
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/lib/rancher/k3s/agent/etc/containerd/config-v3.toml.d 0755 root root -"
    "L+ /var/lib/rancher/k3s/agent/etc/containerd/config-v3.toml.d/gvisor.toml - - - - ${containerdGvisor}"
    "L+ /var/lib/rancher/k3s/agent/etc/containerd/config-v3.toml.d/block-devices.toml - - - - ${containerdBlockDevices}"
  ];
  # containerd finds containerd-shim-runsc-v1 (and the shim finds runsc) on PATH
  systemd.services.k3s.path = [ pkgs.gvisor ];

  environment.variables.KUBECONFIG = "/etc/rancher/k3s/k3s.yaml";
}
