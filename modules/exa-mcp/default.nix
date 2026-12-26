# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "exa-mcp";
  ids = ["agents"];
  module = {
    exaMcpUrl ? "https://mcp.exa.ai/mcp",
    exaMcpTools ? [
      "web_search_exa"
      "web_fetch_exa"
      "web_search_advanced_exa"
      "agent_run"
    ],
    exaApiKeyPath ? "/run/secrets/EXA_API_KEY",
  }: {
    nixos = {
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      config = lib.optionalAttrs secretsEnable {
        sops.secrets."EXA_API_KEY" = {
          path = exaApiKeyPath;
          owner = userName;
        };
      };
    };
    home = {
      lib,
      pkgs,
      secretsEnable,
      ...
    }: let
      # Prints the API key header at connect time so the key stays out of the store.
      mcpHeaders = pkgs.writeShellScript "exa-mcp-headers" ''
        printf '{"x-api-key":"%s"}' "$(cat ${lib.escapeShellArg exaApiKeyPath})"
      '';
    in {
      # Claude Code and fx get the Exa MCP server. Without secrets, it runs keyless with Exa's
      # free rate limits; with secrets, Claude Code sends the headersHelper output, and the fx
      # wrapper reads the {file:} reference into an environment variable.
      programs.claude-code.mcpServers.exa =
        {
          url = "${exaMcpUrl}?tools=${lib.concatStringsSep "," exaMcpTools}";
        }
        // lib.optionalAttrs secretsEnable {
          headers.x-api-key = "{file:${exaApiKeyPath}}";
          headersHelper = "${mcpHeaders}";
        };

      # OpenCode uses its built-in websearch tool with the Exa backend instead of the MCP
      # server. The agents module's OpenCode wrapper exports EXA_API_KEY from the secret.
      programs.opencode.settings.websearch.provider = "exa";
    };
  };
  docs = ''
    The `agents` host ID enables this module. It adds Exa's hosted search MCP server at
    `exaMcpUrl` to Claude Code, alongside its built-in web search, and to fx, whose paid
    built-in web search the agents module denies.
    `exaMcpTools` lists the enabled Exa tools. An explicit list replaces Exa's defaults.

    OpenCode does not load the MCP server. Its built-in `websearch` tool uses the Exa backend
    instead, which adds one tool rather than several to every request.

    With secrets enabled, sops-nix decrypts `EXA_API_KEY` to `exaApiKeyPath`. Claude Code sends
    it in the `x-api-key` header through a `headersHelper`, the fx wrapper reads it from the
    header's `{file:}` reference, and the agents module's OpenCode wrapper exports it as
    `EXA_API_KEY`. The key stays out of the Nix store. Without secrets,
    both run keyless with Exa's free rate limits, and `agent_run` is unavailable.
  '';
  imperativeSteps = ''
    With secrets enabled, create an API key at <https://dashboard.exa.ai/api-keys> and store it
    in sops:

    ```bash
    run0 sops-easy secrets/secrets.yaml
    run0 chown "$USER": secrets/secrets.yaml
    ```

    Add the key as `EXA_API_KEY`, merge the change to `main`, then rebuild.
  '';
}
