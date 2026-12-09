# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "freehand";
  ids = ["freehand"];
  state = {
    # Sign-ins, settings, sessions, transcripts and snapshots ($FREEHAND_HOME).
    home.directories = [".freehand"];
  };
  module = {aiGatewayApiKeyPath ? "/run/secrets/AI_GATEWAY_API_KEY"}: {
    home = {
      config,
      lib,
      pkgs,
      packages,
      ...
    }: let
      jq = lib.getExe pkgs.jq;

      # Freehand gets the servers the agent modules declare: the shared ones in
      # `programs.mcp.servers` and those only Claude Code has. Shared servers declared with
      # `enabled = false` stay optional, as for the other agents: only a session started with
      # the wrapper-only --mcp flag gets them.
      shared = config.programs.mcp.servers;
      sources = shared // removeAttrs config.programs.claude-code.mcpServers (lib.attrNames shared);
      isOptional = name: shared ? ${name} && lib.hm.mcp.resolveEnabled shared.${name} == false;
      var = index: suffix: "FREEHAND_MCP_${toString index}_${suffix}";

      # `{file:PATH}` in a header or environment value becomes `''${VAR}`, which Freehand reads
      # from the environment at each call; the wrapper exports VAR from PATH.
      fileRef = value: let
        match = builtins.match "(.*)\\{file:([^}]*)}(.*)" value;
      in
        if match == null
        then null
        else {
          before = builtins.elemAt match 0;
          path = builtins.elemAt match 1;
          after = builtins.elemAt match 2;
        };
      secretValues = index: kind: values:
        lib.imap0 (i: key: let
          ref = fileRef values.${key};
          name = var index "${kind}_${toString i}";
        in {
          inherit key;
          value =
            if ref == null
            then values.${key}
            else "${ref.before}\${${name}}${ref.after}";
          export = lib.optionalString (ref != null) ''
            if [ -r ${lib.escapeShellArg ref.path} ]; then
              ${name}=$(cat ${lib.escapeShellArg ref.path})
              export ${name}
            fi
          '';
        }) (lib.attrNames values);

      servers =
        lib.imap0 (index: name: let
          server = sources.${name};
          helper = server.headersHelper or null;
          headers = secretValues index "HEADER" (server.headers or {});
          env = secretValues index "ENV" (server.env or {});
          toAttrs = entries: lib.listToAttrs (map (e: lib.nameValuePair e.key e.value) entries);
        in {
          inherit name helper index;
          optional = isOptional name;
          spec =
            if (server.url or null) != null
            then
              {inherit (server) url;}
              // lib.optionalAttrs (helper == null && headers != []) {headers = toAttrs headers;}
            else
              {
                inherit (server) command;
                args = server.args or [];
                # A long-lived process keeps its state, such as Playwright's browser, between calls.
                persistent = true;
              }
              // lib.optionalAttrs (env != []) {env = toAttrs env;};
          exports = lib.concatMapStrings (e: e.export) (
            (lib.optionals (helper == null) headers) ++ env
          );
        })
        (lib.attrNames sources);
      defaults = lib.filter (s: !s.optional) servers;
      optionals = lib.filter (s: s.optional) servers;

      mcpArgs = import ../agents/_mcp.nix {
        inherit lib;
        servers = map (s: s.name) optionals;
      };

      # Exports a server's secrets and puts its spec into the JSON object held by `target`. A
      # Claude Code headersHelper prints a JSON object of headers: each value is exported as its
      # own variable, and the spec names the variables, so no secret is written to a file.
      addServer = target: s:
        ''
          ${s.exports}
          ${target}=$(printf '%s' "''$${target}" | ${jq} -c --arg name ${lib.escapeShellArg s.name} \
            --argjson spec ${lib.escapeShellArg (builtins.toJSON s.spec)} '.[$name] = $spec')
        ''
        + lib.optionalString (s.helper != null) ''
          if freehandHeaders=$(${s.helper} 2>/dev/null) &&
            freehandHeaders=$(printf '%s' "$freehandHeaders" | ${jq} -ce 'objects | with_entries(.value |= tostring)'); then
            eval "$(printf '%s' "$freehandHeaders" | ${jq} -r --arg prefix ${var s.index "HEADER_"} \
                'to_entries | to_entries[] | "export \($prefix)\(.key)=\(.value.value | @sh)"')"
            ${target}=$(printf '%s' "''$${target}" | ${jq} -c --arg name ${lib.escapeShellArg s.name} \
              --arg prefix ${var s.index "HEADER_"} --argjson headers "$freehandHeaders" \
              '.[$name].headers = ($headers | to_entries | to_entries
                | map({key: .value.key, value: "''${\($prefix)\(.key)}"}) | from_entries)')
          fi
        '';

      setup = ''
        freehandManaged='{}'
        ${lib.concatMapStrings (addServer "freehandManaged") defaults}

        # Merge the default servers into config.json, replacing the ones the last run added
        # and keeping servers and settings added in Freehand itself. Only a changed file is
        # written, through a rename, so a concurrent reader never sees half of it.
        freehandHome=''${FREEHAND_HOME:-$HOME/.freehand}
        freehandConfig=$freehandHome/config.json
        freehandNames=$freehandHome/.nix-mcp-servers.json
        mkdir -p "$freehandHome"
        freehandOld='{}'
        [ -s "$freehandConfig" ] && freehandOld=$(cat "$freehandConfig")
        freehandPrevious='[]'
        [ -s "$freehandNames" ] && freehandPrevious=$(cat "$freehandNames")
        if freehandNew=$(printf '%s' "$freehandOld" | ${jq} --argjson managed "$freehandManaged" \
          --argjson previous "$freehandPrevious" \
          '.mcp_servers = ((.mcp_servers // {} | with_entries(select(.key | IN($previous[]) | not))) + $managed)' \
          2>/dev/null); then
          if [ "$freehandNew" != "$(printf '%s' "$freehandOld" | ${jq} . 2>/dev/null)" ]; then
            printf '%s\n' "$freehandNew" >"$freehandConfig.nix-tmp" && mv "$freehandConfig.nix-tmp" "$freehandConfig"
          fi
          printf '%s' "$freehandManaged" | ${jq} -c keys >"$freehandNames"
        fi

        # Optional servers named with --mcp exist only in this process and its children, such
        # as the model's commands and persistent server daemons, through FREEHAND_NIX_MCP_SERVERS.
        # A nested `freehand` adds to the inherited set instead of replacing it.
        freehandOptional=''${FREEHAND_NIX_MCP_SERVERS:-'{}'}
        for agentsMcpName in $agentsMcpServers; do
          case $agentsMcpName in
            ${lib.concatMapStrings (s: ''
            ${lib.escapeShellArg s.name})
              ${addServer "freehandOptional" s}
              ;;
          '')
          optionals}
          esac
        done
        if [ "$freehandOptional" != '{}' ]; then
          FREEHAND_NIX_MCP_SERVERS=$freehandOptional
          export FREEHAND_NIX_MCP_SERVERS
        fi
      '';

      freehand = pkgs.writeShellScript "freehand" ''
        ${mcpArgs + setup}
        exec ${lib.getExe packages.default} "$@"
      '';

      # Kimi K3.1 Pro through Vercel AI Gateway's OpenAI-compatible Chat Completions API, with
      # the gateway key the agents module decrypts. Later flags win, so `--model` still works.
      freehandKimi = pkgs.writeShellScript "freehand-kimi" ''
        if [ -z "''${AI_GATEWAY_API_KEY:-}" ] && [ -r ${lib.escapeShellArg aiGatewayApiKeyPath} ]; then
          AI_GATEWAY_API_KEY=$(cat ${lib.escapeShellArg aiGatewayApiKeyPath})
          export AI_GATEWAY_API_KEY
        fi
        exec ${freehand} --provider openai-chat --api-base https://ai-gateway.vercel.sh/v1 \
          --api-key-env AI_GATEWAY_API_KEY --model moonshotai/kimi-k3.1-pro "$@"
      '';
    in {
      home.packages = [
        (pkgs.symlinkJoin {
          name = "freehand-${packages.default.version}";
          paths = [packages.default];
          inherit (packages.default) meta;
          postBuild = ''
            rm "$out/bin/freehand"
            cp ${freehand} "$out/bin/freehand"
            cp ${freehandKimi} "$out/bin/freehand-kimi"
          '';
        })
      ];
    };
  };
  packages = {pkgs, ...}: let
    inherit (pkgs) lib python3Packages;

    # Freehand requires anthropic <2: the 2.x SDK changes API-key authentication.
    anthropic = python3Packages.anthropic.overridePythonAttrs (_: rec {
      version = "1.17.0";
      src = pkgs.fetchPypi {
        pname = "anthropic";
        inherit version;
        hash = "sha256-3Pd6dN3omp/RJAX8p5iwEnJaEH98lIhFQjSnTidcIWM=";
      };
      doCheck = false;
    });
  in {
    default = python3Packages.buildPythonApplication rec {
      pname = "freehand";
      version = "0.1.5";
      pyproject = true;

      src = pkgs.fetchFromGitHub {
        owner = "microsoft";
        repo = "FreeHand";
        tag = "v${version}";
        hash = "sha256-dmyw5A4gMvWS39Z15o/U+H92z6XePCk11onMnrd+0hg=";
      };

      build-system = [python3Packages.setuptools];
      dependencies = [
        anthropic
        python3Packages.prompt-toolkit
        python3Packages.rich
      ];

      # The agent's bash tool and the checkpoint snapshots call these from PATH.
      # Persistent MCP servers run as `python -m freehand mcp _daemon`, so the interpreter
      # needs the package and its dependencies on PYTHONPATH.
      makeWrapperArgs = [
        "--suffix"
        "PATH"
        ":"
        (lib.makeBinPath [pkgs.bash pkgs.git])
        "--prefix"
        "PYTHONPATH"
        ":"
        "${placeholder "out"}/${python3Packages.python.sitePackages}:${
          python3Packages.makePythonPath dependencies
        }"
      ];

      # Adds the servers in FREEHAND_NIX_MCP_SERVERS, which the home wrapper sets for a session
      # started with --mcp, to those in config.json. Servers in config.json take precedence.
      postPatch = ''
        cat >>src/freehand/mcp.py <<'EOF'


        _config_servers = servers


        def servers(settings: dict[str, Any]) -> dict[str, dict[str, Any]]:
            found = _config_servers(settings)
            try:
                extra = json.loads(os.environ.get("FREEHAND_NIX_MCP_SERVERS") or "{}")
            except ValueError:
                return found
            if not isinstance(extra, dict):
                return found
            return {**found, **{k: v for k, v in _config_servers({"mcp_servers": extra}).items()
                                if k not in found}}
        EOF
      '';

      pythonImportsCheck = ["freehand"];

      passthru.updateScript = pkgs.nix-update-script {extraArgs = ["--flake"];};

      meta = {
        description = "Agent harness that gives the model one bash tool and its own context";
        homepage = "https://microsoft.github.io/FreeHand/";
        changelog = "https://github.com/microsoft/FreeHand/blob/v${version}/CHANGELOG.md";
        license = lib.licenses.mit;
        mainProgram = "freehand";
        platforms = lib.platforms.linux;
      };
    };
  };
  docs = ''
    Installs the Freehand CLI and its web interface (`freehand web`), built from the tagged
    upstream source. Freehand pins the Anthropic SDK below 2.x, so the package carries its own
    1.x build of it. `freehand update` upgrades only uv installations; update this package with
    `nix run .#update-packages -- freehand`. Freehand has no sandbox: the model's commands run
    with the user's permissions. Sign-ins, sessions and snapshots in `~/.freehand` persist
    when preservation is enabled.

    Freehand gets the MCP servers that other modules declare for the agents: the default
    servers in `programs.mcp.servers` plus servers only Claude Code has. The installed
    `freehand` command merges them into `mcp_servers` in `~/.freehand/config.json` on each run,
    keeping settings and servers added in Freehand. Optional servers (`enabled = false`) never
    go into that file: as with Claude Code and OpenCode, a session gets them only when started
    with the wrapper-only `--mcp` flag, for example `freehand --mcp rea` or
    `freehand --mcp=rea,vikunja web`. They then exist only for that process and its children,
    through `FREEHAND_NIX_MCP_SERVERS`, which a small patch to Freehand reads. `--mcp` alone
    lists them. Secret headers and environment values are exported as `FREEHAND_MCP_*`
    variables, which the configuration names instead of the values; an optional server's
    secrets are exported only when it is named. Command servers run persistently, so
    Playwright keeps its browser between calls.

    `freehand-kimi` starts Freehand on Kimi K3.1 Pro (`moonshotai/kimi-k3.1-pro`) through
    Vercel AI Gateway's OpenAI-compatible API. It takes the same arguments as `freehand`,
    including `--mcp` and `web`, and reads the gateway key from `AI_GATEWAY_API_KEY` or the
    file the agents module decrypts it to (`aiGatewayApiKeyPath`).
  '';
  imperativeSteps = ''
    Run `freehand login` to continue with a ChatGPT plan, or `freehand login openai` or
    `freehand login anthropic` for an API key.
  '';
}
