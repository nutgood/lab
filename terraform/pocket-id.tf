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
