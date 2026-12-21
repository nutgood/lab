# The MX hosts. mx1 is opwan: the Stalwart SMTP LoadBalancer on an opwan IP
# (kubernetes/apps/mcnug/mail/stalwart/smtp-public.yaml). mx2 is peeper below
# (nixos/vps/peeper): HAProxy forwards each connection over the tailnet to
# Stalwart (kubernetes/apps/mcnug/mail/stalwart/smtp-service.yaml), so mail
# still gets in while mcnug-1, which holds the opwan tunnel, is down. Nothing is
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
  mx_install_ssh = false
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

# --- DNS -------------------------------------------------------------------------

locals {
  mx_ipv4 = {
    mx1 = data.sops_file.cluster_settings.data["stringData.MX_INGRESS_V4"]
    mx2 = sensitive(hcloud_primary_ip.peeper_v4.ip_address)
  }
}

# not proxied: Cloudflare's proxy doesn't carry SMTP
resource "cloudflare_dns_record" "mx_host" {
  for_each = local.mx_ipv4

  zone_id = local.cloudflare_zone_id
  name    = "${each.key}.${local.domain}"
  type    = "A"
  content = each.value
  ttl     = 300
  proxied = false
  comment = "mx (nutgood/lab)"
}

# Every mail domain: MX to mx1/mx2 of the primary domain, SPF, DMARC and the
# SMTP2GO records. Stalwart sends through SMTP2GO (kubernetes/apps/mcnug/mail/
# stalwart/plan.ndjson), whose return path em<id>.<domain> carries its SPF and
# whose s<id>._domainkey key signs as the domain, so DMARC aligns on both
# (relaxed for SPF, the return path being a subdomain). The root SPF allows no
# one: no legitimate mail uses the bare domain as its envelope sender.
locals {
  mail_domains = {
    primary = { name = local.domain, zone_id = local.cloudflare_zone_id }
    d2      = { name = data.sops_file.cluster_settings.data["stringData.MAIL_DOMAIN_2"], zone_id = data.sops_file.terraform.data["cloudflare_zone_id_2"] }
    d3      = { name = data.sops_file.cluster_settings.data["stringData.MAIL_DOMAIN_3"], zone_id = data.sops_file.terraform.data["cloudflare_zone_id_3"] }
  }
  # SMTP2GO account number in its selectors; secret like any account ID
  smtp2go_id = data.sops_file.terraform.data["smtp2go_selector_id"]

  mail_mx = merge([
    for d, v in local.mail_domains : {
      for mx in keys(local.mx_ipv4) : "${d}/${mx}" => { domain = v, mx = mx }
    }
  ]...)
  smtp2go_cnames = merge([
    for d, v in local.mail_domains : {
      "${d}/dkim"  = { domain = v, name = "s${local.smtp2go_id}._domainkey.${v.name}", target = "dkim.smtp2go.net" }
      "${d}/rpath" = { domain = v, name = "em${local.smtp2go_id}.${v.name}", target = "return.smtp2go.net" }
    }
  ]...)
}

# equal priority: senders spread over both and fall back to the other
resource "cloudflare_dns_record" "mx" {
  for_each = local.mail_mx

  zone_id  = each.value.domain.zone_id
  name     = each.value.domain.name
  type     = "MX"
  content  = "${each.value.mx}.${local.domain}"
  priority = 10
  ttl      = 300
  comment  = "mx (nutgood/lab)"
}

resource "cloudflare_dns_record" "spf" {
  for_each = local.mail_domains

  zone_id = each.value.zone_id
  name    = each.value.name
  type    = "TXT"
  content = "\"v=spf1 -all\""
  ttl     = 300
  comment = "spf (nutgood/lab)"
}

resource "cloudflare_dns_record" "dmarc" {
  for_each = local.mail_domains

  zone_id = each.value.zone_id
  name    = "_dmarc.${each.value.name}"
  type    = "TXT"
  content = "\"v=DMARC1; p=reject; adkim=r; aspf=r\""
  ttl     = 300
  comment = "dmarc (nutgood/lab)"
}

resource "cloudflare_dns_record" "smtp2go" {
  for_each = local.smtp2go_cnames

  zone_id = each.value.domain.zone_id
  name    = each.value.name
  type    = "CNAME"
  content = each.value.target
  ttl     = 300
  proxied = false
  comment = "smtp2go (nutgood/lab)"
}

moved {
  from = cloudflare_dns_record.mx["mx1"]
  to   = cloudflare_dns_record.mx["primary/mx1"]
}
moved {
  from = cloudflare_dns_record.mx["mx2"]
  to   = cloudflare_dns_record.mx["primary/mx2"]
}
moved {
  from = cloudflare_dns_record.spf
  to   = cloudflare_dns_record.spf["primary"]
}
moved {
  from = cloudflare_dns_record.dmarc
  to   = cloudflare_dns_record.dmarc["primary"]
}

# peeper's public IPv4, for `LAB_TARGET=... just install peeper`
output "peeper_ipv4" {
  value     = hcloud_primary_ip.peeper_v4.ip_address
  sensitive = true
}
