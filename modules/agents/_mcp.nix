# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Removes the wrapper-only --mcp flag and collects the optional MCP servers it names into
# `agentsMcpServers`, separated by spaces. Accepted forms are `--mcp a,b`, `--mcp=a,b`, and
# repeated flags. A flag that takes several separate words would swallow a following prompt.
# `--mcp` without a value, or followed by another flag, lists the optional servers and exits.
# Unknown names fail before the agent starts.
{
  lib,
  servers,
}: let
  known = lib.concatStringsSep " " servers;
  listing =
    if servers == []
    then "No optional MCP servers are declared."
    else "Optional MCP servers: ${lib.concatStringsSep ", " servers}";
in ''
  agentsMcpServers=
  agentsMcpAdd() {
    agentsMcpRest=$1,
    while [ -n "$agentsMcpRest" ]; do
      agentsMcpName=''${agentsMcpRest%%,*}
      agentsMcpRest=''${agentsMcpRest#*,}
      [ -n "$agentsMcpName" ] || continue
      case " ${known} " in
        *" $agentsMcpName "*) ;;
        *)
          echo "--mcp: unknown MCP server '$agentsMcpName'. ${listing}" >&2
          exit 2
          ;;
      esac
      case " $agentsMcpServers " in
        *" $agentsMcpName "*) ;;
        *) agentsMcpServers="''${agentsMcpServers:+$agentsMcpServers }$agentsMcpName" ;;
      esac
    done
  }
  agentsMcpCount=$#
  while [ "$agentsMcpCount" -gt 0 ]; do
    agentsMcpArg=$1
    shift
    agentsMcpCount=$((agentsMcpCount - 1))
    case $agentsMcpArg in
      --mcp)
        if [ "$agentsMcpCount" -eq 0 ]; then
          echo ${lib.escapeShellArg listing}
          exit 0
        fi
        case $1 in
          -*)
            echo ${lib.escapeShellArg listing}
            exit 0
            ;;
        esac
        agentsMcpAdd "$1"
        shift
        agentsMcpCount=$((agentsMcpCount - 1))
        ;;
      --mcp=*) agentsMcpAdd "''${agentsMcpArg#--mcp=}" ;;
      *) set -- "$@" "$agentsMcpArg" ;;
    esac
  done
''
