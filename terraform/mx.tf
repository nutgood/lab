# The two public MX hosts (nixos/vps/<host>): opwan blocks port 25, so mail
# comes in on these and HAProxy forwards each connection over the tailnet to
# Stalwart (kubernetes/apps/mcnug/mail/stalwart/smtp-service.yaml). Nothing is
# queued here; while Stalwart is down senders get a temporary failure and
# retry. Terraform only creates the machines, with Debian and the admin SSH
# key; `LAB_TARGET=<ip> just install <host>` replaces it with NixOS, after which
# SSH is only reachable over the tailnet.
#
# The public addresses stay out of plain-text arguments (CI logs are public):
# they reach DNS only through sensitive().

locals {
  admin_ssh_key = trimspace(file("${path.module}/../nixos/keys/admin.pub"))
}

# --- peeper: Hetzner Cloud, cx23 (2 vCPU, 4 GB) -------------------------------
# The cheapest x86 type orderable in Europe with room for comin to build NixOS
# on the host (cpx11 is retired there, cpx02 has 1 GB).

resource "hcloud_ssh_key" "admin" {
  name       = "admin"
  public_key = local.admin_ssh_key
}

# Kept apart from the server so the address survives a rebuild.
resource "hcloud_primary_ip" "peeper_v4" {
  name        = "peeper-v4"
  type        = "ipv4"
  location    = "fsn1"
  auto_delete = false
}

resource "hcloud_firewall" "mx" {
  name = "mx"

  rule {
    description = "SMTP"
    direction   = "in"
    protocol    = "tcp"
    port        = "25"
    source_ips  = ["0.0.0.0/0", "::/0"]
  }
  rule {
    description = "tailscale direct connections"
    direction   = "in"
    protocol    = "udp"
    port        = "41641"
    source_ips  = ["0.0.0.0/0", "::/0"]
  }
  rule {
    description = "ICMP"
    direction   = "in"
    protocol    = "icmp"
    source_ips  = ["0.0.0.0/0", "::/0"]
  }
  # only while nixos-anywhere installs; NixOS itself serves SSH on the tailnet
  dynamic "rule" {
    for_each = local.mx_install_ssh ? [1] : []
    content {
      description = "SSH, install only"
      direction   = "in"
      protocol    = "tcp"
      port        = "22"
      source_ips  = ["0.0.0.0/0", "::/0"]
    }
  }
}

locals {
  # true while a host still needs `just install`; false closes public SSH
  mx_install_ssh = true
}

resource "hcloud_server" "peeper" {
  name         = "peeper"
  server_type  = "cx23"
  location     = "fsn1"
  image        = "debian-13"
  ssh_keys     = [hcloud_ssh_key.admin.id]
  firewall_ids = [hcloud_firewall.mx.id]

  public_net {
    ipv4_enabled = true
    ipv4         = hcloud_primary_ip.peeper_v4.id
    ipv6_enabled = true
  }

  lifecycle {
    # NixOS replaces the image; never rebuild over it
    ignore_changes  = [image, ssh_keys]
    prevent_destroy = true
  }
}

# --- bullfrog: OVH VPS-1, Beauharnois -----------------------------------------

data "ovh_me" "me" {}

# Ordered with Debian 13. The SSH key can only be set together with an
# image_id, which OVH lists per VPS (/vps/<name>/images/available), so it is
# added in a second apply once the VPS exists.
resource "ovh_vps" "bullfrog" {
  display_name   = "bullfrog"
  ovh_subsidiary = data.ovh_me.me.ovh_subsidiary
  plan = [
    {
      duration     = "P1M"
      plan_code    = "vps-2027-model1"
      pricing_mode = "default"
      configuration = [
        { label = "vps_datacenter", value = "BHS" },
        { label = "vps_os", value = "Debian 13" },
      ]
    }
  ]
  # the plan's mandatory add-ons: the OS, local storage (free) and the
  # cheapest automated backup (Standard)
  plan_option = [
    for code in ["option-linux", "option-storage-local-2027-model1", "option-auto-backup-2027-1-model1"] : {
      duration     = "P1M"
      plan_code    = code
      pricing_mode = "default"
      quantity     = 1
    }
  ]

  lifecycle {
    # deleting it terminates the subscription
    prevent_destroy = true
  }
}

data "ovh_vps" "bullfrog" {
  service_name = ovh_vps.bullfrog.name
}

locals {
  mx_ipv4 = {
    peeper   = hcloud_primary_ip.peeper_v4.ip_address
    bullfrog = one([for ip in data.ovh_vps.bullfrog.ips : ip if can(regex("^[0-9.]+$", ip))])
  }
}

# The public IPv4s, for `just install` (tofu output -json mx_ipv4).
output "mx_ipv4" {
  value     = local.mx_ipv4
  sensitive = true
}
