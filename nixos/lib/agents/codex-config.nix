# Codex system config (/etc/codex/config.toml): every codex (and T3's), in any
# CODEX_HOME, reads it under that home's own config.toml. `sqliteHome` is null
# or the shared directory for codex's databases (the thread index, so every
# account sees every thread). `quokka` is null, or the sops placeholders for
# the cliproxyapi URL (no /v1, no trailing slash) and token to send codex there
# instead of a login. Returns TOML.
{ sqliteHome, quokka }:
''
  ${if sqliteHome == null then "" else ''sqlite_home = "${sqliteHome}"''}
  ${
    if quokka == null then
      ""
    else
      ''
        model_provider = "quokka"

        [model_providers.quokka]
        name = "quokka"
        base_url = "${quokka.baseUrl}/v1"
        wire_api = "responses"
        experimental_bearer_token = "${quokka.authToken}"
      ''
  }''
