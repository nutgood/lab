# OpenCode managed config: highest precedence, so every opencode (and T3's)
# uses nemochunk on oMLX (giantmac) and nothing else. enabled_providers denies
# every other provider. opencode 2.x ignores per-model whitelists, so a user
# config must not define other omlx models of its own.
{ baseUrl, apiKey }:
let
  model = "nemochunk";
in
{
  "$schema" = "https://opencode.ai/config.json";
  enabled_providers = [ "omlx" ];
  model = "omlx/${model}";
  small_model = "omlx/${model}";
  provider.omlx = {
    npm = "@ai-sdk/openai-compatible";
    name = "oMLX";
    options = {
      baseURL = baseUrl;
      inherit apiKey;
    };
    models.${model} = {
      name = model;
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
  };
}
