# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "agents";
  ids = ["agents"];
  docs = ''
    Installs Claude Desktop, Claude Code, OpenCode, and fx, and preserves their local
    configuration. The OpenCode command is `opencode2`.

    Claude Code, OpenCode, and fx started from a terminal outside a directory
    tree containing an `AGENTS.md` open in `~/Agents` instead, whatever other arguments are
    given, including prompts and subcommands. Pass `--here` to any of these commands to stay
    in the current directory, for example with a relative OpenCode directory argument. Claude
    Code's `-p`/`--print` also stays, as do `fx ask`, `fx pr`, and `fx issue`. The wrapper
    removes `--here` before starting the agent.
    All three agents load the MCP servers that other modules declare in `programs.mcp.servers`.
    A server declared with `enabled = false` is optional: no agent loads it unless the
    session names it with the wrapper-only `--mcp` flag, for example `claude --mcp rea`,
    `fx --mcp rea`, or `opencode2 --mcp rea,other run "…"`. The flag takes comma-separated
    names, can be repeated, and also accepts `--mcp=name`; `--mcp` alone lists the optional
    servers. `mcp-list` lists every MCP server declared in Nix: whether it loads by default or
    only with `--mcp`, which agents receive it, and its URL or command. Claude Code gets each
    named server through `--mcp-config=FILE`. OpenCode gets them through
    `OPENCODE_CONFIG_CONTENT`, so the session runs with `--standalone` and cannot be combined
    with `--server`. fx skips each optional server unless the wrapper sets its
    `FX_MCP_ENABLE_<NAME>` variable, which the server's entry in `~/.fx/mcp.json` references.
    CLIs that modules declare in `programs.agentClis` reach all three agents as skills; see
    the `agent-clis` module.
    In `~/Agents` and its subdirectories, the agents run tools without permission prompts:
    Claude Code starts in bypass permissions mode unless another permission mode is passed,
    OpenCode interactive and `run` sessions auto-approve permissions that are not explicitly
    denied, and fx starts in `full-access` mode unless `FX_PERMISSION_MODE` or a permission
    flag says otherwise. Other directories keep the default permission behavior.
    The OpenCode terminal interface runs with `--standalone`, so closing the terminal also
    stops its server and sessions. Pass `--server` to attach to a running server instead.
    Other subcommands and clients such as T3 Code keep using the shared background service.
    Claude Code does not load the Exa connector from claude.ai; the local Exa MCP server
    replaces it. It also does not download the skills enabled on the claude.ai account; declare
    skills in `programs.claude-code.skills` instead. Plugins from claude.ai still sync.
    The OpenCode wrapper exports `EXA_API_KEY` from `exaApiKeyPath` when the file is readable
    and the variable is unset, so the built-in `websearch` tool uses the Exa key.
    OpenCode and fx deny the claude.ai skills that earlier syncs may have left in
    `~/.claude/skills` and that only work in Claude apps (`built-in-browser`, `chrome-browser`,
    `computer-use`, `docs`, `import-memory`, `morning`); OpenCode also leaves them out of its
    system prompt.

    fx is Vercel Labs' coding agent. Home Manager links `~/.fx/mcp.json`, so `fx mcp add`
    refuses to edit it; declare servers in `programs.mcp.servers` instead. fx gets secret
    headers from `{file:}` references through environment variables that its wrapper reads
    from those files: a bearer `Authorization` header through `bearer_token_env`, and other
    headers through `''${VAR}` expansion. fx has no `headersHelper`. fx rejects servers that
    only speak MCP 2024-11-05, so it reaches those, currently `memory`, through a local
    `mcp-proxy` that reads the bearer token itself. ACP sessions read
    `mcp.json` without expansion, so they neither get these secrets nor skip optional servers.
    Activation merges managed keys into the mutable `~/.fx/settings.json`: automatic upgrades
    off, `/nix/store` as a skill symlink authority so Home Manager skills load, and the skill
    denials. The wrapper also exports `FX_AUTO_UPGRADE=0`. With secrets enabled, sops-nix
    decrypts `AI_GATEWAY_API_KEY` to `aiGatewayApiKeyPath`, and the wrapper exports it when
    the file is readable and the variable is unset, so fx uses the Vercel AI Gateway key.
    fx also loads the servers declared only for Claude Code, such as Exa. Its built-in
    `web_search` tool runs paid searches through AI Gateway, so a managed `web_search` deny
    rule leaves it out of requests and fx searches through the Exa MCP server instead. fx
    ignores permission rules in `full-access` mode, so sessions in `~/Agents` still offer the
    built-in search.

    OpenCode has a `local` primary agent for small local models. It denies every tool from
    the servers in `programs.mcp.servers`, Code Mode, and OpenCode's automation, media
    generation, and `opencode_*` tools, so requests carry only the core coding tools: file
    reading and editing, search, shell, web fetch and search, skills, questions, and
    subagents. `opencode_worktree_remove` stays, because it checks the `edit` permission.
    Switch to it with Tab and pick the model as usual. MCP servers added outside Nix are not
    denied.
  '';
  # Runs the Claude Code fallback in a pseudo-terminal and checks where each invocation starts.
  checks = {
    pkgs,
    lib,
    ...
  }: {
    claude-fallback = import ./_checks/fallback.nix {
      inherit pkgs;
      fallback = import ./_fallback.nix {
        inherit lib;
        stayFlags = ["-p" "--print"];
      };
    };
    mcp-flag = import ./_checks/mcp.nix {
      inherit pkgs;
      mcpArgs = import ./_mcp.nix {
        inherit lib;
        servers = ["ghidra" "rea"];
      };
    };
  };
  imperativeSteps = ''
    Open Claude Desktop and follow the sign-in prompts.

    Start Claude Code in a terminal and follow the sign-in prompts:

    ```bash
    claude
    ```

    With secrets enabled, create a Vercel AI Gateway API key and store it in sops:

    ```bash
    run0 sops-easy secrets/secrets.yaml
    run0 chown "$USER": secrets/secrets.yaml
    ```

    Add the key as `AI_GATEWAY_API_KEY`, merge the change to `main`, then rebuild. Without
    secrets, run `fx login` instead.

    Turn off OpenCode 2 session tabs by adding this key to the object in
    `~/.config/opencode/cli.json`:

    ```json
    "tabs": {
      "mode": "off"
    }
    ```
  '';
  state = {
    home = {
      directories = [
        ".config/opencode"
        ".fx"
        ".local/share/opencode"
        ".config/Claude"
        ".claude"
        "Agents"
      ];
      files = [
        ".claude.json"
      ];
    };
  };
  module = {
    exaApiKeyPath ? "/run/secrets/EXA_API_KEY",
    aiGatewayApiKeyPath ? "/run/secrets/AI_GATEWAY_API_KEY",
  }: {
    nixos = {
      lib,
      pkgs,
      secretsEnable,
      userName,
      ...
    }: {
      config = lib.mkMerge [
        {
          # User settings stay mutable, so these live in managed settings drop-ins.
          environment.etc."claude-code/managed-settings.d/50-deny-claude-ai-exa.json".source = (pkgs.formats.json {}).generate "deny-claude-ai-exa.json" {
            deniedMcpServers = [{serverName = "claude.ai Exa";}];
          };
          environment.etc."claude-code/managed-settings.d/50-disable-skill-sync.json".source = (pkgs.formats.json {}).generate "disable-skill-sync.json" {
            syncClaudeAiSkills = false;
          };
        }
        (lib.optionalAttrs secretsEnable {
          sops.secrets."AI_GATEWAY_API_KEY" = {
            path = aiGatewayApiKeyPath;
            owner = userName;
          };
        })
      ];
    };
    home = {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }: let
      llmAgents = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

      claudeFallback = import ./_fallback.nix {
        inherit lib;
        stayFlags = ["-p" "--print"];
      };

      opencodeFallback = import ./_fallback.nix {inherit lib;};

      inAgentsWorkspace = ''
        agentsBypassApplies=0
        case $PWD/ in
          "$HOME/Agents/"*) agentsBypassApplies=1 ;;
        esac
      '';

      # Claude Code ignores bypassPermissions in project settings, so the wrapper passes the
      # mode when the session runs in ~/Agents. Root flags are also accepted before subcommands.
      claudeBypass =
        inAgentsWorkspace
        + ''
          for agentsBypassArg in "$@"; do
            case $agentsBypassArg in
              --permission-mode|--permission-mode=*|--dangerously-skip-permissions)
                agentsBypassApplies=0
                ;;
            esac
          done
          if [ "$agentsBypassApplies" = 1 ]; then
            set -- --permission-mode bypassPermissions "$@"
          fi
        '';

      # The WakaTime Claude Code plugin runs its hooks with NODE_BIN when set; without it, each
      # hook falls back to `nix run nixpkgs#nodejs`. Bun runs them in place of Node.js.
      claudeHookRuntime = ''
        export NODE_BIN="''${NODE_BIN:-${lib.getExe pkgs.bun}}"
      '';

      # OpenCode 2 accepts --auto on the root command and on run. Placing it before another
      # subcommand breaks argument parsing, so other subcommands run unchanged.
      # The terminal interface also gets --standalone, so its server is a private child process
      # that exits with the terminal instead of the shared background service, which stays for
      # clients such as T3 Code that start it with `serve --service`.
      opencodeArgs =
        inAgentsWorkspace
        + ''
          agentsBypassCommand=
          agentsStandaloneApplies=1
          for agentsBypassArg in "$@"; do
            case $agentsBypassArg in
              --auto) agentsBypassApplies=0 ;;
              --standalone|--server|--server=*) agentsStandaloneApplies=0 ;;
              -*) ;;
              *)
                if [ -z "$agentsBypassCommand" ]; then
                  agentsBypassCommand=$agentsBypassArg
                fi
                ;;
            esac
          done
          case $agentsBypassCommand in
            run)
              if [ "$agentsBypassApplies" = 1 ]; then
                set -- "$@" --auto
              fi
              ;;
            upgrade|update|uninstall|acp|api|debug|auth|mcp|plugin|models|stats|mini) ;;
            session|service|reload|machine|pair|serve) ;;
            *)
              if [ "$agentsBypassApplies" = 1 ]; then
                set -- --auto "$@"
              fi
              if [ "$agentsStandaloneApplies" = 1 ]; then
                set -- --standalone "$@"
              fi
              ;;
          esac
        '';

      opencodeExaKey = ''
        if [ -z "''${EXA_API_KEY-}" ] && [ -r ${lib.escapeShellArg exaApiKeyPath} ]; then
          EXA_API_KEY=$(cat ${lib.escapeShellArg exaApiKeyPath})
          export EXA_API_KEY
        fi
      '';

      # OpenCode names MCP permission actions <server>_<tool>, with characters other than
      # letters, digits, `_` and `-` in the server name replaced by `_`.
      mcpActionPrefix = name:
        lib.concatStrings (map (c:
          if builtins.match "[A-Za-z0-9_-]" c != null
          then c
          else "_") (lib.stringToCharacters name));

      deny = action: {
        inherit action;
        resource = "*";
        effect = "deny";
      };

      # Shared MCP servers declared with `enabled = false` (or `disabled = true`) are optional:
      # neither agent loads them unless a session names them with the wrapper-only --mcp flag.
      optionalMcpServers =
        lib.filterAttrs (_: server: lib.hm.mcp.resolveEnabled server == false)
        config.programs.mcp.servers;
      defaultMcpServers = removeAttrs config.programs.mcp.servers (lib.attrNames optionalMcpServers);

      mcpArgs = import ./_mcp.nix {
        inherit lib;
        servers = lib.attrNames optionalMcpServers;
      };

      # The same transform Home Manager applies to shared servers for Claude Code.
      claudeMcpServer = name: server:
        lib.hm.mcp.transformMcpServer {
          inherit server;
          exclude = ["enabled"];
          extraTransforms = [
            lib.hm.mcp.addType
            (lib.hm.mcp.wrapEnvFilesCommand {inherit pkgs name;})
          ];
        };

      # Each named server is passed as its own `--mcp-config=FILE`. The `=` form matters:
      # `--mcp-config` takes several values, so `--mcp-config FILE` would swallow a prompt.
      claudeMcp = ''
        for agentsMcpName in $agentsMcpServers; do
          case $agentsMcpName in
            ${lib.concatStrings (lib.mapAttrsToList (name: server: ''
            ${lib.escapeShellArg name}) set -- --mcp-config=${(pkgs.formats.json {}).generate "claude-mcp-${name}.json" {
              mcpServers.${name} = claudeMcpServer name server;
            }} "$@" ;;
          '')
          optionalMcpServers)}
          esac
        done
      '';

      # OpenCode receives optional servers with `enabled = false` in its generated
      # configuration. --mcp re-enables the named ones through OPENCODE_CONFIG_CONTENT, which
      # only a private server started by this process reads, so the run uses --standalone.
      opencodeConfigFile =
        config.xdg.configFile."opencode/${
          if config.programs.opencode.mutableSettings
          then "home-manager.json"
          else "opencode.json"
        }".source;
      opencodeMcp = ''
        if [ -n "$agentsMcpServers" ]; then
          agentsMcpStandalone=0
          for agentsMcpArg in "$@"; do
            case $agentsMcpArg in
              --standalone) agentsMcpStandalone=1 ;;
              --server|--server=*)
                echo "--mcp needs a private OpenCode server and cannot be combined with --server" >&2
                exit 2
                ;;
            esac
          done
          if [ "$agentsMcpStandalone" = 0 ]; then
            set -- "$@" --standalone
          fi
          agentsMcpBase=''${OPENCODE_CONFIG_CONTENT-}
          [ -n "$agentsMcpBase" ] || agentsMcpBase='{}'
          # shellcheck disable=SC2086
          OPENCODE_CONFIG_CONTENT=$(${lib.getExe pkgs.jq} -c --argjson base "$agentsMcpBase" \
            '$base * {mcp: (.mcp | with_entries(select(.key | IN($ARGS.positional[])) | .value.enabled = true))}' \
            ${opencodeConfigFile} --args $agentsMcpServers)
          export OPENCODE_CONFIG_CONTENT
        fi
      '';

      # OpenCode also loads the claude.ai skills that Claude Code syncs into ~/.claude/skills.
      # These need Claude app tools or claude.ai connectors, so OpenCode denies them, which
      # also removes them from the skill list in its system prompt.
      claudeOnlySkills = [
        "built-in-browser"
        "chrome-browser"
        "computer-use"
        "docs"
        "import-memory"
        "morning"
      ];
      claudeOnlySkillDenies =
        map (resource: {
          action = "skill";
          inherit resource;
          effect = "deny";
        })
        claudeOnlySkills;

      # Servers declared only in `programs.claude-code.mcpServers`; fx receives them too.
      claudeOnlyServers =
        removeAttrs config.programs.claude-code.mcpServers
        (lib.attrNames config.programs.mcp.servers);

      withAgentsFallback = package: name: fallback: extraRun:
        pkgs.symlinkJoin {
          inherit (package) name;
          paths = [package];
          nativeBuildInputs = [pkgs.makeWrapper];
          postBuild = ''
            wrapProgram $out/bin/${name} \
              --run ${lib.escapeShellArg (fallback + extraRun)}
          '';
          # Keeps passthru attributes, such as OpenCode's jsonschema, visible to Home Manager.
          passthru = package.passthru or {};
          meta = package.meta or {};
        };

      agentsGuide = ''
        # Agents workspace

        This is a NixOS machine. The flake in `~/Agents/NixOS-config` declares its system and
        user configuration.

        - **Files:** keep work in `~/Agents`, with a subdirectory for each project. It persists
          across reboots.
        - **Missing tools:** run them with `nix run nixpkgs#<package>` or
          `nix shell nixpkgs#<package>`. Anything that should stay installed goes in the flake.
        - **Configuration:** a dotfile that links into `/nix/store` is generated, so change its
          source in the flake. Skills and MCP servers for agents belong there too. This file comes
          from `modules/agents/default.nix`.
        - **Root:** use `run0` instead of `sudo`.

        ## Before you read or change the flake

        The `NixOS-config` checkout is shared between sessions and often behind `main`. Fetch
        first, then follow the current rules, not the copy in the checkout:

        ```bash
        cd ~/Agents
        [ -d NixOS-config ] || gh repo clone NixOS-config
        git -C NixOS-config fetch origin main
        git -C NixOS-config show origin/main:AGENTS.md
        ```

        Make changes in a separate `git worktree` created from `origin/main`.
      '';
    in {
      imports = [
        (import ./_fx.nix {
          inherit config lib pkgs withAgentsFallback inAgentsWorkspace mcpArgs claudeOnlySkills;
          inherit aiGatewayApiKeyPath;
          package = llmAgents.fx;
          # fx also gets the servers declared only for Claude Code, such as Exa, which
          # replaces its built-in web search.
          servers = config.programs.mcp.servers // claudeOnlyServers;
        })
      ];

      home.file."Agents/AGENTS.md".text = agentsGuide;

      programs = {
        opencode = {
          package =
            withAgentsFallback llmAgents.opencode2 "opencode2" opencodeFallback
            (mcpArgs + opencodeArgs + opencodeMcp + opencodeExaKey);
          enable = true;
          enableMcpIntegration = true;
          settings.permissions = claudeOnlySkillDenies;
          settings.agents.local = {
            description = "Built-in tools only, without MCP tools or Code Mode, for local models";
            mode = "primary";
            # Agent permissions replace the top-level list, so the skill denials repeat here.
            permissions =
              claudeOnlySkillDenies
              ++ map (name: deny "${mcpActionPrefix name}_*")
              (lib.attrNames config.programs.mcp.servers)
              # Without Code Mode, OpenCode lists the tools it wrapped directly; these extra
              # OpenCode tools are denied too, so only the core coding tools remain.
              ++ map deny [
                "execute"
                "opencode_*"
                "automation_*"
                "generate_*"
              ];
          };
        };
        claude-code = {
          enable = true;
          package =
            withAgentsFallback llmAgents.claude-code "claude" claudeFallback
            (mcpArgs + claudeMcp + claudeBypass + claudeHookRuntime);
          # Home Manager's integration would also put optional servers into the generated
          # plugin, where `disabledMcpjsonServers` does not reach them, so only the default
          # servers are passed, with the same transform.
          mcpServers = lib.mapAttrs claudeMcpServer defaultMcpServers;
        };
      };

      home.packages = [
        (import ./_mcp-list.nix {
          inherit lib pkgs claudeOnlyServers;
          servers = config.programs.mcp.servers;
        })
        llmAgents.ccusage
        llmAgents.claude-desktop
      ];
    };
  };
}
