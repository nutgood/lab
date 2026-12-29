# OpenCode managed config: highest precedence, so every opencode (and T3's)
# uses oMLX (giantmac) and nothing else: nemochunk by default, and
# nemochunk-uncensored to pick. enabled_providers denies every other provider.
# opencode 2.x ignores per-model whitelists, so a user config must not define
# other omlx models of its own.
{ baseUrl, apiKey }:
let
  default = "nemochunk";
  models = [
    "nemochunk"
    "nemochunk-uncensored"
  ];
in
{
  "$schema" = "https://opencode.ai/config.json";
  enabled_providers = [ "omlx" ];
  model = "omlx/${default}";
  small_model = "omlx/${default}";
  provider.omlx = {
    npm = "@ai-sdk/openai-compatible";
    name = "oMLX";
    options = {
      baseURL = baseUrl;
      inherit apiKey;
    };
    models = builtins.listToAttrs (
      map (name: {
        inherit name;
        value = {
          inherit name;
          modalities = {
            input = [
              "text"
              "image"
            ];
            output = [ "text" ];
          };
          attachment = true;
          limit = {
            context = 1048576;
            output = 32768;
          };
        };
      }) models
    );
  };
}
