# Cloudflare, Tailscale and the R2 backend take their credentials from the
# environment, loaded from secrets.sops.yaml with `sops exec-env` (README.md):
#   CLOUDFLARE_API_TOKEN, TAILSCALE_OAUTH_CLIENT_ID / _SECRET (scope
#   policy_file), AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY (R2), HCLOUD_TOKEN
#   (Hetzner Cloud project, read & write), OVH_ENDPOINT / OVH_APPLICATION_KEY /
#   OVH_APPLICATION_SECRET / OVH_CONSUMER_KEY (ovh-ca; GET/POST/PUT/DELETE on
#   /vps/*, /order/*, /me/*, /ip/*)
provider "sops" {}

provider "cloudflare" {}

provider "tailscale" {}

provider "hcloud" {}

provider "ovh" {}

provider "pocketid" {
  base_url  = local.pocket_id_url
  api_token = data.sops_file.pocket_id_api_key.data["stringData.STATIC_API_KEY"]
}
