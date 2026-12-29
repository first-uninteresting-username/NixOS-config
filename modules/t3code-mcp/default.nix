# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "t3code-mcp";
  ids = ["agents"];
  module = {
    t3codeMcpUrl ? "https://t3.iameasytoremember.com/mcp",
    t3codeMcpTokenPath ? "/run/secrets/T3_MCP_TOKEN",
  }: {
    nixos = {
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      config = lib.optionalAttrs secretsEnable {
        sops.secrets."T3_MCP_TOKEN" = {
          path = t3codeMcpTokenPath;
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
      mcpHeaders = pkgs.writeShellScript "t3code-mcp-headers" ''
        printf '{"Authorization":"Bearer %s"}' "$(cat ${lib.escapeShellArg t3codeMcpTokenPath})"
      '';
    in {
      # The token comes from sops, so the server is added only with secrets. OpenCode
      # substitutes the {file:} reference itself; Claude Code uses the headersHelper output.
      programs.mcp = lib.mkIf secretsEnable {
        enable = true;
        servers.t3 = {
          url = t3codeMcpUrl;
          headers.Authorization = "Bearer {file:${t3codeMcpTokenPath}}";
          headersHelper = "${mcpHeaders}";
        };
      };
    };
  };
  packages = {pkgs, ...}: {
    # Mints a new token over SSH to the T3 Code host and stores it in sops.
    token = pkgs.writeShellApplication {
      name = "t3code-mcp-token";
      runtimeInputs = with pkgs; [coreutils curl jq openssh openssl];
      text =
        ''
          origin=https://t3.iameasytoremember.com
          sshHost=130.61.117.91
          sshPort=6767
          label=nixos-config
        ''
        + builtins.readFile ./_token.sh;
    };
  };
  docs = ''
    The `agents` host ID enables this module. With secrets enabled, it adds the T3 Code
    server's MCP endpoint at `t3codeMcpUrl` to the shared `programs.mcp.servers` as `t3`, so
    Claude Code, OpenCode, and fx can read T3 Code projects and threads and start and message
    threads at full access.

    Agents authenticate with a bearer token that sops-nix decrypts from `T3_MCP_TOKEN` to
    `t3codeMcpTokenPath`: OpenCode through a `{file:}` reference, Claude Code through a
    `headersHelper`. The token stays out of the Nix store. T3 Code issues it to an OAuth client
    labeled `nixos-config` for 30 days with no refresh token; the `t3code` module on the server
    host sends an ntfy notification before and when it expires. Without secrets, the server is
    not configured.
  '';
  imperativeSteps = ''
    Every 30 days, when the expiry notification arrives, mint a new token from the repository
    root on a machine that can SSH to the T3 Code host and decrypt the secrets:

    ```bash
    nix run .#t3code-mcp-token
    ```

    It mints a two-minute pairing code on the host over SSH, approves a full-access client
    with it, and writes the token to `secrets/secrets.yaml` through `run0 sops-easy`. Merge
    the secret to `main` and rebuild the agent hosts.

    To revoke an old token, find its session ID on the T3 Code host and revoke it there:

    ```bash
    t3 auth session list --base-dir ~/.t3
    t3 auth session revoke --base-dir ~/.t3 <session-id>
    ```
  '';
}
