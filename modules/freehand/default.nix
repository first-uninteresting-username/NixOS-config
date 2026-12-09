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
  module = _: {
    home = {
      config,
      lib,
      pkgs,
      packages,
      ...
    }: let
      jq = lib.getExe pkgs.jq;

      # Freehand reads MCP servers only from its own config.json. It gets every server the agent
      # modules declare: the shared ones in `programs.mcp.servers`, optional ones included, and
      # those only Claude Code has. A session sees only their names, so optional servers cost
      # no context here.
      sources =
        config.programs.mcp.servers
        // removeAttrs config.programs.claude-code.mcpServers
        (lib.attrNames config.programs.mcp.servers);
      names = lib.attrNames sources;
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
        names;

      managed = (pkgs.formats.json {}).generate "freehand-mcp-servers.json" (
        lib.listToAttrs (map (s: lib.nameValuePair s.name s.spec) servers)
      );

      # A Claude Code headersHelper prints a JSON object of headers. Each value is exported as
      # its own variable, and config.json names the variables, so no secret is written to it.
      helperHeaders = s: ''
        if freehandHeaders=$(${s.helper} 2>/dev/null) &&
          freehandHeaders=$(printf '%s' "$freehandHeaders" | ${jq} -ce 'objects | with_entries(.value |= tostring)'); then
          eval "$(printf '%s' "$freehandHeaders" | ${jq} -r --arg prefix ${var s.index "HEADER_"} \
              'to_entries | to_entries[] | "export \($prefix)\(.key)=\(.value.value | @sh)"')"
          freehandManaged=$(printf '%s' "$freehandManaged" | ${jq} -c --arg name ${lib.escapeShellArg s.name} \
            --arg prefix ${var s.index "HEADER_"} --argjson headers "$freehandHeaders" \
            '.[$name].headers = ($headers | to_entries | to_entries
              | map({key: .value.key, value: "''${\($prefix)\(.key)}"}) | from_entries)')
        fi
      '';

      setup = ''
        freehandManaged=$(cat ${managed})
        ${lib.concatMapStrings (s: s.exports) servers}
        ${lib.concatMapStrings helperHeaders (lib.filter (s: s.helper != null) servers)}

        # Merge the declared servers into config.json, replacing the ones the last run added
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
      '';
    in {
      home.packages = [
        (pkgs.symlinkJoin {
          name = "freehand-${packages.default.version}";
          paths = [packages.default];
          inherit (packages.default) meta;
          postBuild = ''
            rm "$out/bin/freehand"
            cp ${pkgs.writeShellScript "freehand" ''
              ${setup}
              exec ${lib.getExe packages.default} "$@"
            ''} "$out/bin/freehand"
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

    Freehand gets the MCP servers that other modules declare for the agents: everything in
    `programs.mcp.servers`, optional servers included, plus servers only Claude Code has. A
    session is told only their names and reaches them with `freehand mcp`. The installed
    `freehand` command merges them into `mcp_servers` in `~/.freehand/config.json` on each run,
    keeping settings and servers added in Freehand. Secret headers and environment values are
    exported as `FREEHAND_MCP_*` variables, which the file names instead of the values.
    Command servers run persistently, so Playwright keeps its browser between calls.
  '';
  imperativeSteps = ''
    Run `freehand login` to continue with a ChatGPT plan, or `freehand login openai` or
    `freehand login anthropic` for an API key.
  '';
}
