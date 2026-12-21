# Public services behind Gateway public (kubernetes/apps/mcnug/gateway) on the
# opwan address, proxied by Cloudflare. The zone's SSL mode (Full) has
# Cloudflare reach envoy over HTTPS; envoy's own Let's Encrypt certificates
# come from HTTP-01, which passes through the proxy on port 80.
locals {
  public_hosts = toset(["auth", "mail", "webmail"])
}

resource "cloudflare_dns_record" "public_ingress" {
  for_each = local.public_hosts

  zone_id = local.cloudflare_zone_id
  name    = "${each.key}.${local.domain}"
  type    = "A"
  content = local.public_ingress_ipv4
  ttl     = 1
  proxied = true
  comment = "envoy gateway on opwan (nutgood/lab)"
}
