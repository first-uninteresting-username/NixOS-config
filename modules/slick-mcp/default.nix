# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "slick-mcp";
  ids = ["slick" "agents"];
  module = {
    slickMcpUrl ? "http://127.0.0.1:38465/mcp",
    slickMcpTokenPath ? "/run/secrets/SLICK_MCP_TOKEN",
  }: {
    nixos = {
      hostName,
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      # Slick generates the connection token per install, so each host stores its own copy.
      config = lib.optionalAttrs secretsEnable {
        sops.secrets."slick/mcp_token/${hostName}" = {
          path = slickMcpTokenPath;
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
      # Prints the bearer header at connect time so the token stays out of the store.
      mcpHeaders = pkgs.writeShellScript "slick-mcp-headers" ''
        printf '{"Authorization":"Bearer %s"}' "$(cat ${lib.escapeShellArg slickMcpTokenPath})"
      '';
    in {
      # Slick rejects unauthenticated clients, so the server is added only with secrets.
      programs.mcp = lib.mkIf secretsEnable {
        enable = true;
        servers.slick = {
          url = slickMcpUrl;
          headers.Authorization = "Bearer {file:${slickMcpTokenPath}}";
          headersHelper = "${mcpHeaders}";
          enabled = false;
        };
      };
    };
  };
  docs = ''
    The `agents` and `slick` host IDs enable this module. With secrets enabled, it adds the
    desktop-only Slick MCP server at `slickMcpUrl` to the shared `programs.mcp.servers` as an
    optional server named `slick`, so Claude Code, OpenCode, and fx can read and act in Slack.
    The server is declared with `enabled = false`, so no agent loads it by default; start a
    session with `claude --mcp slick`, `fx --mcp slick`, or `opencode --mcp slick`. Slick must
    be running with the Slick MCP plugin enabled in its preferences; the plugin serves only
    IPv4 loopback and stops when disabled.

    Slick generates a connection token for each install and keeps it in its private secret
    store. sops-nix decrypts the copy under `slick/mcp_token/<host>` to `slickMcpTokenPath`,
    and MCP clients send it as a bearer token: OpenCode and fx through the `{file:}`
    reference, Claude Code through a `headersHelper`. The token stays out of the Nix store.
    Without secrets, the server is not configured. `slickMcpUrl` must match the plugin's
    local server port, which defaults to 38465.
  '';
  imperativeSteps = ''
    With secrets enabled, enable the Slick MCP plugin, open the Slick MCP tab in Slick's
    preferences, copy the token from **Copy JSON configuration**, and store it in sops under
    this host's key:

    ```bash
    sops-easy secrets/secrets.yaml
    ```

    Add `slick/mcp_token/<host>` with the token as its value, then rebuild. Repeat for every
    host that runs Slick, because each install generates its own token.
  '';
}
