# Codex system config (/etc/codex/config.toml) for the dev boxes: every codex
# (and T3's) talks to quokka (cliproxyapi on the tailnet) instead of logging
# in. ~/.codex/config.toml still layers on top. Takes the sops placeholders for
# the quokka URL (no /v1, no trailing slash) and token; returns TOML.
{ baseUrl, authToken }:
''
  model_provider = "quokka"

  [model_providers.quokka]
  name = "quokka"
  base_url = "${baseUrl}/v1"
  wire_api = "responses"
  experimental_bearer_token = "${authToken}"
''
