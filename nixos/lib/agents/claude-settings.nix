# Claude Code managed settings: highest precedence, so every claude (and
# T3's), in any home, gets them. `quokka` is null, or the sops placeholders for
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
