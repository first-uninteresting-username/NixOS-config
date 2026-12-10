# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Checks how the wrapper-only --mcp flag is parsed and removed from the arguments.
{
  pkgs,
  mcpArgs,
}: let
  wrapper = pkgs.writeShellScript "agents-mcp-probe" ''
    ${mcpArgs}
    echo "[$agentsMcpServers] $*"
  '';
in
  pkgs.runCommand "agents-mcp-flag" {} ''
    expect() {
      want=$1
      shift
      got=$(${wrapper} "$@" 2>&1) || true
      if [ "$got" != "$want" ]; then
        echo "--mcp $*: got '$got', expected '$want'" >&2
        exit 1
      fi
    }
    expect "[] fix the bug" fix the bug
    expect "[rea] fix the bug" --mcp rea fix the bug
    expect "[rea ghidra] fix" --mcp rea,ghidra fix
    expect "[rea ghidra] fix" --mcp=rea --mcp ghidra fix
    expect "[rea] --model opus hi" --model opus --mcp rea,rea hi
    expect "[rea] -p hi" --mcp=rea, -p hi
    expect "--mcp: unknown MCP server 'nope'. Optional MCP servers: ghidra, rea" --mcp nope hi
    expect "Optional MCP servers: ghidra, rea" --mcp
    expect "Optional MCP servers: ghidra, rea" --mcp --model opus
    touch $out
  ''
