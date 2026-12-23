# Everything that names a domain, an address, a person or a credential comes
# from sops files, never from this directory in plain text. Decryption uses the
# admin age key locally and the terraform key (.sops.yaml) in CI. Values read
# here are sensitive, so plans print "(sensitive value)" for them.

# DOMAIN, TAILNET, PUBLIC_INGRESS_V4: the same values flux substitutes
data "sops_file" "cluster_settings" {
  source_file = "../kubernetes/clusters/mcnug/cluster-settings.sops.yaml"
}

# STATIC_API_KEY: pocket-id's admin API key
data "sops_file" "pocket_id_api_key" {
  source_file = "../kubernetes/apps/mcnug/pocket-id/pocket-id/api-key.sops.yaml"
}

# OIDC_CLIENT_SECRET: what paperless presents to pocket-id
data "sops_file" "paperless_oidc" {
  source_file = "../kubernetes/apps/mcnug/paperless/paperless/oidc.sops.yaml"
}

# IMMICH_CONFIG_OAUTH_CLIENT_SECRET: what immich presents to pocket-id
data "sops_file" "immich_oidc" {
  source_file = "../kubernetes/apps/mcnug/immich/immich/oidc.sops.yaml"
}

# IMMICH_CONFIG_OAUTH_CLIENT_SECRET: what every immich-pr instance presents
data "sops_file" "immich_pr_oidc" {
  source_file = "../kubernetes/apps/mcnug/immich-pr/instance/oidc.sops.yaml"
}

# OIDC_CLIENT_SECRET: what grafana presents to pocket-id
data "sops_file" "grafana_oidc" {
  source_file = "../kubernetes/apps/mcnug/monitoring/grafana/oidc.sops.yaml"
}

# OAUTH_CLIENT_SECRET: what bulwark presents to pocket-id
data "sops_file" "bulwark_oidc" {
  source_file = "../kubernetes/apps/mcnug/mail/bulwark/oidc.sops.yaml"
}

# client-secret: what the Sync API presents to pocket-id for Drive sign-in
data "sops_file" "drive_oidc" {
  source_file = "../kubernetes/apps/mcnug/sync/sync/drive-oidc.sops.yaml"
}

# client-secret: what the Sync API presents to pocket-id for its admin console
data "sops_file" "sync_admin_oidc" {
  source_file = "../kubernetes/apps/mcnug/sync/sync/admin-oidc.sops.yaml"
}

# admin_id, admin_username, admin_email, admin_first_name, admin_last_name:
# the pocket-id admin, managed by pocketid_user.admin
data "sops_file" "pocket_id_users" {
  source_file = "pocket-id-users.sops.yaml"
}

# Provider credentials (exported as env vars, see README.md) and policy_* values
data "sops_file" "terraform" {
  source_file = "secrets.sops.yaml"
}

locals {
  domain              = data.sops_file.cluster_settings.data["stringData.DOMAIN"]
  tailnet             = data.sops_file.cluster_settings.data["stringData.TAILNET"]
  public_ingress_ipv4 = data.sops_file.cluster_settings.data["stringData.PUBLIC_INGRESS_V4"]
  # the zone of local.domain; kept here rather than looked up, so CI logs never
  # print its ID
  cloudflare_zone_id = data.sops_file.terraform.data["cloudflare_zone_id"]

  pocket_id_url = "https://auth.${local.domain}"
  paperless_url = "https://paperless.${local.tailnet}"
  immich_url    = "https://immich.${local.tailnet}"
  # pocket-id callback pattern: any https://immich-pr-<n>.<tailnet>
  immich_pr_url = "https://immich-pr-*.${local.tailnet}"
  grafana_url   = "https://grafana.${local.tailnet}"
  webmail_url   = "https://webmail.${local.domain}"
  stalwart_url  = "https://stalwart.${local.tailnet}"
  drive_url     = "https://drive.${local.mail_domains.d2.name}"
  # the only host with Sync's admin console
  sync_admin_url = "https://sync-admin.${local.tailnet}"

  # policy_<name> in secrets.sops.yaml becomes ${<name>} in the policy template
  policy_vars = {
    for k, v in data.sops_file.terraform.data : trimprefix(k, "policy_") => v
    if startswith(k, "policy_")
  }
}
