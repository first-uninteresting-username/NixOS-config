# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Home Manager configuration for fx: the wrapped package, `~/.fx/mcp.json` built from the
# shared MCP servers, and an activation step that merges managed keys into the mutable
# `~/.fx/settings.json`.
{
  config,
  lib,
  pkgs,
  package,
  withAgentsFallback,
  inAgentsWorkspace,
  mcpArgs,
  claudeOnlySkills,
  aiGatewayApiKeyPath,
  # The MCP servers fx loads: the shared ones and those declared only for Claude Code.
  servers,
}: let
  envName = s:
    lib.toUpper (lib.concatStrings (map (c:
      if builtins.match "[A-Za-z0-9]" c != null
      then c
      else "_") (lib.stringToCharacters s)));

  # fx expands ${VAR} in a server's environment and header values, and skips a server whose
  # variable is unset. Optional servers reference this variable, which only --mcp sets.
  enableVar = name: "FX_MCP_ENABLE_${envName name}";

  isOptional = server: lib.hm.mcp.resolveEnabled server == false;

  # Header values that hold `{file:PATH}` become environment variables that the wrapper reads
  # from PATH. fx rejects a literal Authorization header, so a bearer token uses
  # `bearer_token_env`; other headers reference the variable with ${VAR}.
  headerSecret = serverName: header: value: let
    match = builtins.match "(.*)\\{file:([^}]+)}(.*)" value;
  in
    if match == null
    then null
    else {
      var = "FX_MCP_${envName serverName}_${envName header}";
      prefix = builtins.elemAt match 0;
      path = builtins.elemAt match 1;
      suffix = builtins.elemAt match 2;
    };

  headerSecrets = name: server:
    lib.filter (secret: secret != null)
    (lib.mapAttrsToList (headerSecret name) (server.headers or {}));

  isBearer = entry:
    entry.secret
    != null
    && lib.toLower entry.header == "authorization"
    && entry.secret.prefix == "Bearer "
    && entry.secret.suffix == "";

  # Servers that answer every handshake with MCP 2024-11-05, which fx rejects: it needs
  # 2025-03-26 or newer. fx reaches them through a local mcp-proxy, which speaks both.
  # mcp-memory-service hardcodes the old version in its HTTP mode as of 13.6.0.
  oldProtocolServers = ["memory"];

  # mcp-proxy sends API_ACCESS_TOKEN as the bearer token, so the token stays out of its arguments.
  protocolBridge = name: url: bearer:
    pkgs.writeShellScript "fx-mcp-${name}" ''
      ${lib.optionalString (bearer != null) ''
        API_ACCESS_TOKEN=$(cat ${lib.escapeShellArg bearer.secret.path}) || exit 1
        export API_ACCESS_TOKEN
      ''}
      exec ${lib.getExe pkgs.mcp-proxy} --transport streamablehttp --log-level ERROR \
        ${lib.escapeShellArg url}
    '';

  fxServer = name: server: let
    s = lib.hm.mcp.transformMcpServer {
      inherit server;
      exclude = ["enabled" "headersHelper"];
      extraTransforms = [(lib.hm.mcp.wrapEnvFilesCommand {inherit pkgs name;})];
    };
    gate = "\${${enableVar name}}";
    headerEntries = lib.mapAttrsToList (header: value: {
      inherit header value;
      secret = headerSecret name header value;
    }) (s.headers or {});
    bearer = lib.findFirst isBearer null headerEntries;
    headers = lib.listToAttrs (map ({
      header,
      value,
      secret,
    }:
      lib.nameValuePair header (
        if secret == null
        then value
        else "${secret.prefix}\${${secret.var}}${secret.suffix}"
      )) (lib.filter (entry: !isBearer entry) headerEntries));
    remote =
      {
        type = "http";
        inherit (s) url;
        headers = headers // lib.optionalAttrs (isOptional server) {"X-Fx-Optional-Server" = gate;};
      }
      // lib.optionalAttrs (bearer != null) {bearer_token_env = bearer.secret.var;};
    bridged = {
      type = "stdio";
      command = ["${protocolBridge name s.url bearer}"];
    };
    local =
      {
        type = "stdio";
        command = [s.command] ++ s.args or [];
        env = s.env or {} // lib.optionalAttrs (isOptional server) {FX_MCP_OPTIONAL = gate;};
      }
      // lib.optionalAttrs (s ? cwd) {inherit (s) cwd;};
  in
    lib.filterAttrs (_: value: value != {}) (
      if s ? url && lib.elem name oldProtocolServers
      then bridged
      else if s ? url
      then remote
      else local
    );

  secretExports =
    [
      {
        var = "AI_GATEWAY_API_KEY";
        path = aiGatewayApiKeyPath;
      }
    ]
    ++ lib.concatLists (lib.mapAttrsToList headerSecrets servers);

  # Exports each secret that is readable and not already set. fx updates itself unless told
  # not to, which would bypass the Nix package. Sessions in ~/Agents start in full access
  # unless FX_PERMISSION_MODE is set; a permission flag still overrides it.
  fxEnv =
    inAgentsWorkspace
    + ''
      export FX_AUTO_UPGRADE=0
      if [ "$agentsBypassApplies" = 1 ] && [ -z "''${FX_PERMISSION_MODE-}" ]; then
        export FX_PERMISSION_MODE=full-access
      fi
    ''
    + lib.concatMapStrings ({
      var,
      path,
      ...
    }: ''
      if [ -z "''${${var}-}" ] && [ -r ${lib.escapeShellArg path} ]; then
        ${var}=$(cat ${lib.escapeShellArg path})
        export ${var}
      fi
    '')
    secretExports;

  fxMcp = ''
    for agentsMcpName in $agentsMcpServers; do
      case $agentsMcpName in
        ${lib.concatStrings (lib.mapAttrsToList (name: _: ''
      ${lib.escapeShellArg name}) export ${enableVar name}=1 ;;
    '') (lib.filterAttrs (_: isOptional) servers))}
      esac
    done
  '';

  # `ask`, `pr`, and `issue` keep the current directory, like Claude Code's --print.
  fallback = import ./_fallback.nix {
    inherit lib;
    stayFlags = ["ask" "pr" "issue"];
  };

  managedSettings = {
    auto_upgrade = false;
    # Home Manager links skills into ~/.claude/skills and ~/.config/opencode/skills from the
    # Nix store, and fx only follows skill links into authorized directories.
    skill_symlink_authorities = ["/nix/store"];
    permission = {
      skill = lib.genAttrs claudeOnlySkills (_: "deny");
      # AI Gateway bills each built-in search; the Exa MCP server searches instead. A deny rule
      # leaves the tool out of requests, except in full-access mode.
      web_search."*" = "deny";
    };
  };
  managedSettingsFile = (pkgs.formats.json {}).generate "fx-settings.json" managedSettings;
in {
  home.packages = [
    (withAgentsFallback package "fx" fallback (mcpArgs + fxMcp + fxEnv))
  ];

  # fx reads a linked profile but never edits it, so `/mcp add` names the file instead.
  home.file.".fx/mcp.json".source = (pkgs.formats.json {}).generate "fx-mcp.json" {
    mcpServers = lib.mapAttrs fxServer servers;
  };

  # fx rewrites settings.json at runtime, so managed keys are merged instead of linked.
  home.activation.fxSettings = lib.hm.dag.entryAfter ["writeBoundary"] ''
    fxSettings=${lib.escapeShellArg "${config.home.homeDirectory}/.fx/settings.json"}
    fxCurrent='{}'
    if [ -s "$fxSettings" ]; then
      fxCurrent=$(cat "$fxSettings")
    fi
    if ! fxMerged=$(${lib.getExe pkgs.jq} --argjson current "$fxCurrent" '$current * .' \
      ${managedSettingsFile}); then
      warnEcho "Skipping managed fx settings: $fxSettings is not valid JSON"
    elif [ "$fxMerged" != "$fxCurrent" ]; then
      run mkdir -p "$(dirname "$fxSettings")"
      if [ -z "''${DRY_RUN:-}" ]; then
        (umask 077 && printf '%s\n' "$fxMerged" > "$fxSettings.tmp")
      fi
      run mv "$fxSettings.tmp" "$fxSettings"
    fi
  '';
}
