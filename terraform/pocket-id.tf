# pocket-id (kubernetes/apps/mcnug/pocket-id). The first admin and their passkey
# are made by hand at https://auth.<domain>/setup; users and group membership
# are managed in pocket-id's UI.

# Members become superusers in paperless from their second login on
# (PAPERLESS_SOCIAL_ACCOUNT_SYNC_SUPERUSER_GROUP).
resource "pocketid_group" "paperless_admins" {
  name          = "paperless_admins"
  friendly_name = "Paperless admins"

  depends_on = [cloudflare_dns_record.public_ingress]
}

resource "pocketid_client" "paperless" {
  name      = "Paperless"
  client_id = "paperless"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.paperless)
  client_secret = data.sops_file.paperless_oidc.data["stringData.OIDC_CLIENT_SECRET"]
  callback_urls = [
    "${local.paperless_url}/accounts/oidc/pocketid/login/callback/",
  ]
  launch_url   = local.paperless_url
  pkce_enabled = true

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Members get immich_role=admin in their tokens, which makes them immich admins
# (synced on every login); everyone else is a regular user.
resource "pocketid_group" "immich_admins" {
  name          = "immich_admins"
  friendly_name = "Immich admins"
  custom_claims = {
    immich_role = "admin"
  }

  depends_on = [cloudflare_dns_record.public_ingress]
}

resource "pocketid_client" "immich" {
  name      = "Immich"
  client_id = "immich"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.immich)
  client_secret = data.sops_file.immich_oidc.data["stringData.IMMICH_CONFIG_OAUTH_CLIENT_SECRET"]
  callback_urls = [
    "${local.immich_url}/auth/login",
    "${local.immich_url}/user-settings",
    "app.immich:///oauth-callback",
  ]
  launch_url   = local.immich_url
  pkce_enabled = true

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Members are Grafana admins (role_attribute_path in
# kubernetes/apps/mcnug/monitoring/grafana/grafana.yaml); everyone else who
# signs in is a viewer.
resource "pocketid_group" "grafana_admins" {
  name          = "grafana_admins"
  friendly_name = "Grafana admins"

  depends_on = [cloudflare_dns_record.public_ingress]
}

resource "pocketid_client" "grafana" {
  name      = "Grafana"
  client_id = "grafana"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.grafana)
  client_secret = data.sops_file.grafana_oidc.data["stringData.OIDC_CLIENT_SECRET"]
  callback_urls = [
    "${local.grafana_url}/login/generic_oauth",
  ]
  logout_callback_urls = [local.grafana_url]
  launch_url           = local.grafana_url
  pkce_enabled         = true

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Who may sign in to mail (kubernetes/apps/mcnug/mail): Stalwart accepts
# pocket-id tokens issued to the bulwark and stalwart clients, and only members
# get those. A first sign-in makes the account <username>@<domain>.
resource "pocketid_group" "mail_users" {
  name          = "mail_users"
  friendly_name = "Mail users"

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Bulwark webmail. Its callback has the UI language in the path.
resource "pocketid_client" "bulwark" {
  name      = "Mail"
  client_id = "bulwark"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.bulwark)
  client_secret = data.sops_file.bulwark_oidc.data["stringData.OAUTH_CLIENT_SECRET"]
  callback_urls = [
    "${local.webmail_url}/*/auth/callback",
  ]
  launch_url          = local.webmail_url
  pkce_enabled        = true
  allowed_user_groups = [pocketid_group.mail_users.id]

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Stalwart's web admin (tailnet only). Public, since it runs in the browser.
# Admin rights come from the account's role in Stalwart, not from pocket-id.
resource "pocketid_client" "stalwart" {
  name      = "Stalwart admin"
  client_id = "stalwart"
  callback_urls = [
    "${local.stalwart_url}/admin/oauth/callback",
  ]
  is_public           = true
  pkce_enabled        = true
  allowed_user_groups = [pocketid_group.mail_users.id]

  depends_on = [cloudflare_dns_record.public_ingress]
}
