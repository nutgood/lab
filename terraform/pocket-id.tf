# pocket-id (kubernetes/apps/mcnug/pocket-id). The first admin and their passkey
# are made by hand at https://auth.<domain>/setup. The admin's account and
# groups are managed here (pocketid_user.admin, identity from sops); other
# users and their groups are managed in pocket-id's UI.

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

# Every immich-pr instance (kubernetes/apps/mcnug/immich-pr) at
# https://immich-pr-<n>.<tailnet>, so adding a PR instance needs no change here.
resource "pocketid_client" "immich_pr" {
  name      = "Immich PRs"
  client_id = "immich-pr"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.immich_pr)
  client_secret = data.sops_file.immich_pr_oidc.data["stringData.IMMICH_CONFIG_OAUTH_CLIENT_SECRET"]
  callback_urls = [
    "${local.immich_pr_url}/auth/login",
    "${local.immich_pr_url}/user-settings",
    "app.immich:///oauth-callback",
  ]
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

# Stalwart's own web apps: the admin (/admin, tailnet only) and the account
# manager (/account: app passwords, API keys), on the tailnet and at
# mail.<domain>. Public, since they run in the browser. Admin rights come from
# the account's role in Stalwart, not from pocket-id.
resource "pocketid_client" "stalwart" {
  name      = "Stalwart"
  client_id = "stalwart"
  callback_urls = [
    "${local.stalwart_url}/admin/oauth/callback",
    "${local.stalwart_url}/account/oauth/callback",
    "https://mail.${local.domain}/account/oauth/callback",
  ]
  is_public           = true
  pkce_enabled        = true
  allowed_user_groups = [pocketid_group.mail_users.id]

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Stalwart's web apps send their own origin as the RFC 8707 resource, and
# pocket-id only accepts a resource that is one of its APIs. Tokens for them
# carry that origin as audience: mail.<domain> is Stalwart's own resource
# identifier, and the tailnet origin is in the OIDC directory's
# acceptedAudiences (kubernetes/apps/mcnug/mail/stalwart/plan.ndjson). The
# apps only ask for openid, profile and email, so the APIs have no permissions.
resource "pocketid_api" "stalwart" {
  for_each = {
    tailnet = local.stalwart_url
    public  = "https://mail.${local.domain}"
  }

  name     = "Stalwart (${each.key})"
  resource = each.value

  depends_on = [cloudflare_dns_record.public_ingress]
}

resource "pocketid_api_client_access" "stalwart" {
  for_each = pocketid_api.stalwart

  api_id    = each.value.id
  client_id = pocketid_client.stalwart.id
  # access to the API itself; there are no permissions to delegate
  user_delegated_permissions = []
}

# Who may use Drive (kubernetes/apps/mcnug/sync). It's public and members get an
# account at their first sign-in, so add someone here (or in pocket-id's UI) to
# onboard them.
resource "pocketid_group" "drive_users" {
  name          = "drive_users"
  friendly_name = "Drive users"

  depends_on = [cloudflare_dns_record.public_ingress]
}

resource "pocketid_client" "drive" {
  name      = "Drive"
  client_id = "drive"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.drive)
  client_secret = data.sops_file.drive_oidc.data["stringData.client-secret"]
  callback_urls = [
    "${local.drive_url}/drive/oidc/callback",
  ]
  launch_url          = local.drive_url
  pkce_enabled        = true
  allowed_user_groups = [pocketid_group.drive_users.id]

  depends_on = [cloudflare_dns_record.public_ingress]
}

# Operators of Sync's admin console, which is on the tailnet only. The console
# also checks for this group in the ID token itself.
resource "pocketid_group" "sync_admins" {
  name          = "sync_admins"
  friendly_name = "Sync admins"

  depends_on = [cloudflare_dns_record.public_ingress]
}

resource "pocketid_client" "sync_admin" {
  name      = "Sync admin"
  client_id = "sync-admin"
  # only read when the client is created; to rotate, change it in the sops file
  # and replace the resource (terraform apply -replace=pocketid_client.sync_admin)
  client_secret = data.sops_file.sync_admin_oidc.data["stringData.client-secret"]
  callback_urls = [
    "${local.sync_admin_url}/admin/oidc/callback",
  ]
  launch_url          = "${local.sync_admin_url}/admin/"
  pkce_enabled        = true
  allowed_user_groups = [pocketid_group.sync_admins.id]

  depends_on = [cloudflare_dns_record.public_ingress]
}

# The admin's account, adopted from the one made at /setup. Everything that
# names them comes from pocket-id-users.sops.yaml. Groups listed here are the
# whole set: one added in the UI is removed on the next apply.
# The import id can't be sensitive; it's pocket-id's random internal UUID for
# the account, which names no one outside pocket-id.
import {
  to = pocketid_user.admin
  id = nonsensitive(data.sops_file.pocket_id_users.data["admin_id"])
}

resource "pocketid_user" "admin" {
  username   = data.sops_file.pocket_id_users.data["admin_username"]
  email      = data.sops_file.pocket_id_users.data["admin_email"]
  first_name = data.sops_file.pocket_id_users.data["admin_first_name"]
  last_name  = data.sops_file.pocket_id_users.data["admin_last_name"]
  # set, not computed, so plans show it as sensitive instead of in clear
  display_name = "${data.sops_file.pocket_id_users.data["admin_first_name"]} ${data.sops_file.pocket_id_users.data["admin_last_name"]}"
  locale       = "en"
  is_admin     = true
  # the provider defaults it to false; the address is verified in pocket-id
  email_verified = true
  groups = [
    pocketid_group.paperless_admins.id,
    pocketid_group.grafana_admins.id,
    pocketid_group.mail_users.id,
    pocketid_group.drive_users.id,
    pocketid_group.sync_admins.id,
  ]
}
