# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# The `mcp-list` command: prints every MCP server the agents get from Nix, whether it loads by
# default or only with --mcp, which agents receive it, and its URL or command.
{
  lib,
  pkgs,
  # The shared `programs.mcp.servers`, which Claude Code, OpenCode, and fx all receive.
  servers,
  # Servers declared only in `programs.claude-code.mcpServers`, which fx also receives.
  claudeOnlyServers,
}: let
  # Home Manager sets the fields a server leaves out to null.
  target = server:
    if server.url or null != null
    then server.url
    else
      lib.concatStringsSep " "
      ([(baseNameOf server.command)] ++ lib.optionals (server.args or null != null) server.args);

  row = agents: name: server: [
    name
    (
      if lib.hm.mcp.resolveEnabled server == false
      then "optional"
      else "default"
    )
    agents
    (target server)
  ];

  rows =
    lib.mapAttrsToList (row "claude, opencode, fx") servers
    ++ lib.mapAttrsToList (row "claude, fx") claudeOnlyServers;

  header = ["NAME" "LOAD" "AGENTS" "TARGET"];
  sorted = lib.sort (a: b: lib.head a < lib.head b) rows;
  widths =
    lib.genList (
      column: lib.foldl' lib.max 0 (map (r: lib.stringLength (lib.elemAt r column)) ([header] ++ rows))
    )
    3;
  pad = width: cell: cell + lib.concatStrings (lib.replicate (width - lib.stringLength cell) " ");
  formatRow = r:
    lib.concatStrings (lib.imap0 (column: width: pad width (lib.elemAt r column) + "  ") widths)
    + lib.last r;
  table = lib.concatMapStringsSep "\n" formatRow ([header] ++ sorted);

  text =
    if rows == []
    then "No MCP servers are declared.\n"
    else ''
      ${table}

      Start a session with an optional server through `--mcp <name>`, for example
      `claude --mcp <name>`.
    '';
in
  pkgs.writeShellScriptBin "mcp-list" ''
    exec ${lib.getExe' pkgs.coreutils "cat"} ${pkgs.writeText "mcp-list.txt" text}
  ''
