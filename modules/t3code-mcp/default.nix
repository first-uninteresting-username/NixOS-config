# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "t3code-mcp";
  ids = ["agents"];
  module = {t3codeMcpUrl ? "https://t3.iameasytoremember.com/mcp"}: {
    home = _: {
      # The server signs clients in with OAuth, so the config holds no secret.
      programs.mcp = {
        enable = true;
        servers.t3.url = t3codeMcpUrl;
      };
    };
  };
  docs = ''
    The `agents` host ID enables this module. It adds the T3 Code server's MCP endpoint at
    `t3codeMcpUrl` to the shared `programs.mcp.servers` as `t3`, so Claude Code and OpenCode
    can read T3 Code projects and threads and, with enough access, start and message threads.

    T3 Code signs MCP clients in with OAuth. Each sign-in lasts 30 days and T3 Code issues no
    refresh token, so the agent asks for approval again after that; the `t3code` module on the
    server host sends an ntfy notification before and when a sign-in expires. Sign-ins appear,
    and can be revoked, under **Settings → Sharing & access** or with `t3 auth session list`
    on the server host.
  '';
  imperativeSteps = ''
    In Claude Code, open `/mcp`, select `t3`, and authenticate; in OpenCode, run
    `opencode2 mcp auth t3`. Approve the sign-in page in a browser that is signed in to T3
    Code, or enter a pairing code from `t3 auth pairing create --base-dir ~/.t3` on the server
    host, and choose the access level. Repeat when the expiry notification arrives.
  '';
}
