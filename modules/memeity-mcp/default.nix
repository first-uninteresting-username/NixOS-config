# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "memeity-mcp";
  ids = ["agents"];
  module = {
    memeityMcpUrl ? "https://memeity.iameasytoremember.com/mcp",
    memeityApiTokenPath ? "/run/secrets/MEMEITY_API_TOKEN",
  }: {
    nixos = {
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      config = lib.optionalAttrs secretsEnable {
        sops.secrets."MEMEITY_API_TOKEN" = {
          path = memeityApiTokenPath;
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
      mcpHeaders = pkgs.writeShellScript "memeity-mcp-headers" ''
        printf '{"Authorization":"Bearer %s"}' "$(cat ${lib.escapeShellArg memeityApiTokenPath})"
      '';
    in {
      # The server rejects unauthenticated clients, so it is added only with secrets. OpenCode
      # substitutes the {file:} reference itself; Claude Code uses the headersHelper output.
      programs.mcp = lib.mkIf secretsEnable {
        enable = true;
        servers.memeity = {
          url = memeityMcpUrl;
          headers.Authorization = "Bearer {file:${memeityApiTokenPath}}";
          headersHelper = "${mcpHeaders}";
          enabled = false;
        };
      };
    };
  };
  docs = ''
    The `agents` host ID enables this module. With secrets enabled, it adds the self-hosted
    [memeity-web](https://github.com/first-uninteresting-username/memeity-web) MCP server at
    `memeityMcpUrl` to the shared `programs.mcp.servers` as an optional server named
    `memeity`, so agents can search, edit, render and share memes. The server is declared with
    `enabled = false`, so no agent loads it by default; start a session with
    `claude --mcp memeity`, `opencode2 --mcp memeity`, or `fx --mcp memeity` to use it.

    sops-nix decrypts `MEMEITY_API_TOKEN` to `memeityApiTokenPath`, and MCP clients send it as
    a bearer token: OpenCode through a `{file:}` reference, Claude Code through a
    `headersHelper`. The token stays out of the Nix store. Without secrets, the server is not
    configured. The ingress must let `/mcp` through its own protection, because memeity checks
    the token itself.
  '';
  imperativeSteps = ''
    With secrets enabled, create a long-lived API token in memeity under Settings, or with
    `POST /api/v1/auth/tokens`, and store it in sops:

    ```bash
    run0 sops-easy secrets/secrets.yaml
    run0 chown "$USER": secrets/secrets.yaml
    ```

    Add the token as `MEMEITY_API_TOKEN`, merge the change to `main`, then rebuild.
  '';
}
