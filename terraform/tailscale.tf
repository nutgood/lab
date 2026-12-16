# The whole tailnet policy. The template is public; identifying values come
# from secrets.sops.yaml (see local.policy_vars in sops.tf).
import {
  to = tailscale_acl.policy
  id = "acl"
}

resource "tailscale_acl" "policy" {
  acl = templatefile("${path.module}/tailscale/policy.hujson.tftpl", local.policy_vars)
}
