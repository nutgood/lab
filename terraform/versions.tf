terraform {
  required_version = ">= 1.10" # OpenTofu

  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.30"
    }
    sops = {
      source  = "carlpett/sops"
      version = "~> 1.4"
    }
    pocketid = {
      source  = "pocket-id/pocketid"
      version = "~> 3.1"
    }
    hcloud = {
      source  = "hetznercloud/hcloud"
      version = "~> 1.72"
    }
    ovh = {
      source  = "ovh/ovh"
      version = "~> 2.27"
    }
    tailscale = {
      source  = "tailscale/tailscale"
      version = "~> 0.30"
    }
  }
}
