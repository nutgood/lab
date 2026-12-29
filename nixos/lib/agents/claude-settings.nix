# Claude Code managed settings: every claude (and T3's), in any home, gets them,
# unless its org pushes remote settings, which replace this file (default.nix
# covers attribution for that case). `quokka` is null, or the sops placeholders for
# the cliproxyapi URL and token to send claude there instead of a login.
{ quokka }:
{
  env = {
    CLAUDE_CODE_SUPPRESS_SESSION_ATTRIBUTION = "1";
    CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1";
  }
  // (
    if quokka == null then
      { }
    else
      {
        ANTHROPIC_BASE_URL = quokka.baseUrl;
        ANTHROPIC_AUTH_TOKEN = quokka.authToken;
      }
  );
  model = "fable";
  attribution = {
    commit = "";
    pr = "";
  };
  teammateMode = "auto";
  remoteControlAtStartup = false;
  feedbackDrafts = "off";
  switchModelsOnFlag = true;
}
