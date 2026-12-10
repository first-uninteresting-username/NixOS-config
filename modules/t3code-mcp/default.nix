# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "t3code-mcp";
  ids = ["agents"];
  module = {
    t3codeSshHost ? "130.61.117.91",
    t3codeSshPort ? 6767,
  }: {
    home = {
      lib,
      pkgs,
      ...
    }: let
      # The host running the T3 Code server has `t3-mcp-stdio` itself; others reach it over SSH.
      mcpCommand = pkgs.writeShellApplication {
        name = "t3-mcp";
        runtimeInputs = [pkgs.openssh];
        text = ''
          if command -v t3-mcp-stdio >/dev/null; then
            exec t3-mcp-stdio
          fi
          exec ssh -T -o BatchMode=yes -o LogLevel=ERROR -p ${toString t3codeSshPort} \
            ${lib.escapeShellArg t3codeSshHost} t3-mcp-stdio
        '';
      };
    in {
      # Optional, so agents that T3 Code itself starts do not get a second route back into it.
      programs.mcp = {
        enable = true;
        servers.t3 = {
          command = lib.getExe mcpCommand;
          enabled = false;
        };
      };
    };
  };
  docs = ''
    The `agents` host ID enables this module. It adds the T3 Code server's MCP tools to the
    shared `programs.mcp.servers` as an optional server named `t3`, so an agent can read T3
    Code projects and threads and start and message threads. The server is declared with
    `enabled = false`; start a session with `claude --mcp t3` or `opencode --mcp t3` to use it.

    The server runs `t3-mcp-stdio` from the `t3code` module: directly on the host that runs
    T3 Code, and over SSH to `t3codeSshHost` on port `t3codeSshPort` elsewhere. The SSH key is
    the only credential, so nothing expires. Each connection gets its own T3 Code session,
    revoked when the agent exits; T3 Code caps the threads it starts below full access.
  '';
  imperativeSteps = ''
    On hosts other than the T3 Code host, SSH to `t3codeSshHost` must work without a prompt:
    the key is loaded and the host key is in `known_hosts`. Check with
    `ssh -p 6767 130.61.117.91 true`.
  '';
}
