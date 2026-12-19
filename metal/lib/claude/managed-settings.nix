# Claude Code managed settings for the dev boxes: highest precedence, so every
# claude (and T3's) uses quokka (cliproxyapi on the tailnet) and the admin's
# preferences. Takes the sops placeholders for the quokka URL and token.
{ baseUrl, authToken }:
{
  env = {
    ANTHROPIC_BASE_URL = baseUrl;
    ANTHROPIC_AUTH_TOKEN = authToken;
    CLAUDE_CODE_SUPPRESS_SESSION_ATTRIBUTION = "1";
    CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS = "1";
  };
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
