# Home Assistant OS as a libvirt VM, bridged onto the LAN.
#
# The pinned image only seeds the disk on first boot; HAOS updates itself after
# that and the disk in /var/lib/haos is never replaced. Restore a backup through
# the onboarding UI.
#
# HAOS's static IP comes from a small FAT disk labelled CONFIG holding a
# NetworkManager profile; HAOS imports network/* from it on every boot.
#
# USB radios: add { vendor = "0x10c4"; product = "0xea60"; } entries to `usb`
# (from lsusb) and deploy; the VM picks them up on its next restart.
{
  lib,
  pkgs,
  host,
  inventory,
  ...
}:
let
  lan = inventory.network.lan;

  vm = {
    name = "haos";
    uuid = "6b1c2f0e-4a8d-4c3e-9f1a-2d7b5e8c0a14";
    vcpus = 4;
    memoryGiB = 8;
    diskSize = "64G";
    disk = "/var/lib/haos/haos.qcow2";
    configDisk = "/var/lib/haos/config.img";
    usb = [ ];
  };

  version = "18.4";
  image = pkgs.fetchurl {
    url = "https://github.com/home-assistant/operating-system/releases/download/${version}/haos_ova-${version}.qcow2.xz";
    hash = "sha256-dW7EhbGxUwmcpT6Ipe69Y6gB1Wt5Gv5cbWPvlKNdwC0=";
  };

  ovmf = pkgs.OVMF.fd;

  nmProfile = pkgs.writeText "lab-lan.nmconnection" ''
    [connection]
    id=lab-lan
    uuid=3f0b8a3e-6c1d-4e52-9a77-0d1e5b2c9f41
    type=802-3-ethernet
    autoconnect-priority=100

    [ethernet]
    mac-address=${host.haosMac}

    [ipv4]
    method=manual
    address1=${host.haosIp}/${toString lan.prefixLength},${lan.gateway}
    dns=${lib.concatStringsSep ";" lan.nameservers};

    [ipv6]
    method=auto
    addr-gen-mode=stable-privacy
  '';

  configImg =
    pkgs.runCommand "haos-config.img"
      {
        nativeBuildInputs = [
          pkgs.dosfstools
          pkgs.mtools
        ];
      }
      ''
        truncate -s 8M $out
        mkfs.vfat -n CONFIG $out
        mmd -i $out ::/network
        mcopy -i $out ${nmProfile} ::/network/lab-lan
      '';

  usbXml = lib.concatMapStrings (d: ''
    <hostdev mode='subsystem' type='usb' managed='yes'>
      <source><vendor id='${d.vendor}'/><product id='${d.product}'/></source>
    </hostdev>
  '') vm.usb;

  domain = pkgs.writeText "haos.xml" ''
    <domain type='kvm'>
      <name>${vm.name}</name>
      <uuid>${vm.uuid}</uuid>
      <memory unit='GiB'>${toString vm.memoryGiB}</memory>
      <vcpu>${toString vm.vcpus}</vcpu>
      <cpu mode='host-passthrough'/>
      <os>
        <type arch='x86_64' machine='q35'>hvm</type>
        <loader readonly='yes' type='pflash'>${ovmf}/FV/OVMF_CODE.fd</loader>
        <nvram template='${ovmf}/FV/OVMF_VARS.fd'>/var/lib/libvirt/qemu/nvram/${vm.name}_VARS.fd</nvram>
        <boot dev='hd'/>
      </os>
      <features><acpi/><apic/></features>
      <clock offset='utc'/>
      <on_poweroff>destroy</on_poweroff>
      <on_reboot>restart</on_reboot>
      <on_crash>restart</on_crash>
      <devices>
        <emulator>/run/libvirt/nix-emulators/qemu-system-x86_64</emulator>
        <disk type='file' device='disk'>
          <driver name='qemu' type='qcow2' discard='unmap'/>
          <source file='${vm.disk}'/>
          <target dev='vda' bus='virtio'/>
        </disk>
        <disk type='file' device='disk'>
          <driver name='qemu' type='raw'/>
          <source file='${vm.configDisk}'/>
          <target dev='sda' bus='usb'/>
          <readonly/>
        </disk>
        <interface type='bridge'>
          <mac address='${host.haosMac}'/>
          <source bridge='br0'/>
          <model type='virtio'/>
        </interface>
        <controller type='usb' model='qemu-xhci'/>
        <channel type='unix'>
          <target type='virtio' name='org.qemu.guest_agent.0'/>
        </channel>
        <serial type='pty'/>
        <console type='pty'/>
        <rng model='virtio'><backend model='random'>/dev/urandom</backend></rng>
        <memballoon model='virtio'/>
        ${usbXml}
      </devices>
    </domain>
  '';
in
{
  virtualisation.libvirtd = {
    enable = true;
    # Our unit starts the VM; on host shutdown libvirt-guests ACPI-stops it.
    onBoot = "ignore";
    onShutdown = "shutdown";
    shutdownTimeout = 180;
  };

  systemd.services.haos-vm = {
    description = "Home Assistant OS VM";
    after = [ "libvirtd.service" ];
    requires = [ "libvirtd.service" ];
    wantedBy = [ "multi-user.target" ];
    path = [
      pkgs.libvirt
      pkgs.qemu_kvm
      pkgs.xz
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = ''
      # qemu runs unprivileged: the dir must be traversable, libvirt chowns the files
      install -d -m 755 ${dirOf vm.disk}
      if [ ! -e ${vm.disk} ]; then
        xz -dc ${image} > ${vm.disk}.tmp
        qemu-img resize ${vm.disk}.tmp ${vm.diskSize}
        mv ${vm.disk}.tmp ${vm.disk}
      fi
      install -m 644 ${configImg} ${vm.configDisk}
      # redefining a running domain only takes effect on its next restart
      virsh define ${domain}
      virsh domstate ${vm.name} | grep -q running || virsh start ${vm.name}
    '';
  };
}
