# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "agents";
  ids = ["agents"];
  docs = ''
    Installs Claude Desktop and Claude Code and preserves their local configuration.
    Claude Code and OpenCode started from a terminal outside a directory tree containing an
    `AGENTS.md` open in `~/Agents` instead, whatever other arguments are given, including
    prompts and subcommands. Pass `--here` to either command to stay in the current directory,
    for example with a relative OpenCode directory argument. Claude Code's `-p`/`--print` also
    stays. The wrapper removes `--here` before starting the agent.
    Both agents load the MCP servers that other modules declare in `programs.mcp.servers`.
    In `~/Agents` and its subdirectories, both agents run tools without permission prompts:
    Claude Code starts in bypass permissions mode unless another permission mode is passed,
    and OpenCode interactive and `run` sessions auto-approve permissions that are not
    explicitly denied. Other directories keep the default permission behavior.
    The OpenCode terminal interface runs with `--standalone`, so closing the terminal also
    stops its server and sessions. Pass `--server` to attach to a running server instead.
    Other subcommands and clients such as T3 Code keep using the shared background service.
    Claude Code does not load the Exa connector from claude.ai; the local Exa MCP server
    replaces it.
    The OpenCode wrapper exports `EXA_API_KEY` from `exaApiKeyPath` when the file is readable
    and the variable is unset, so the built-in `websearch` tool uses the Exa key.
    OpenCode denies the claude.ai skills that Claude Code syncs into `~/.claude/skills` and
    that only work in Claude apps (`built-in-browser`, `chrome-browser`, `computer-use`,
    `docs`, `import-memory`, `morning`), so they stay out of its system prompt.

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
  };
  imperativeSteps = ''
    Open Claude Desktop and follow the sign-in prompts.

    Start Claude Code in a terminal and follow the sign-in prompts:

    ```bash
    claude
    ```

    Turn off OpenCode 2 session tabs by adding this to `~/.config/opencode/cli.json`:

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
  module = {exaApiKeyPath ? "/run/secrets/EXA_API_KEY"}: {
    # User settings stay mutable, so the denial lives in a managed settings drop-in.
    nixos = {pkgs, ...}: {
      environment.etc."claude-code/managed-settings.d/50-deny-claude-ai-exa.json".source = (pkgs.formats.json {}).generate "deny-claude-ai-exa.json" {
        deniedMcpServers = [{serverName = "claude.ai Exa";}];
      };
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
      # hook falls back to `nix run nixpkgs#nodejs`.
      claudeNode = ''
        export NODE_BIN="''${NODE_BIN:-${lib.getExe pkgs.nodejs}}"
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

      # OpenCode also loads the claude.ai skills that Claude Code syncs into ~/.claude/skills.
      # These need Claude app tools or claude.ai connectors, so OpenCode denies them, which
      # also removes them from the skill list in its system prompt.
      claudeOnlySkillDenies =
        map (resource: {
          action = "skill";
          inherit resource;
          effect = "deny";
        }) [
          "built-in-browser"
          "chrome-browser"
          "computer-use"
          "docs"
          "import-memory"
          "morning"
        ];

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

        You are working on a NixOS system managed declaratively from a Nix flake.

        - Save files you are working on in this directory (`~/Agents`). It is your local workspace
          and persists across reboots.
        - Do not install software imperatively. System and user configuration changes belong in the
          NixOS configuration.
        - Create persistent skills in the NixOS configuration, not in `~/.claude` or
          `~/.config/opencode`, so they are managed declaratively.
        - When a command needs root privileges, use `run0` instead of `sudo`.
        - The NixOS configuration lives in `./NixOS-config`. If it is missing, clone it:

        ```bash
        gh repo clone NixOS-config
        ```

        Read `NixOS-config/AGENTS.md` before changing the configuration.
      '';
    in {
      home.file."Agents/AGENTS.md".text = agentsGuide;

      programs = {
        opencode = {
          package =
            withAgentsFallback llmAgents.opencode2 "opencode2" opencodeFallback
            (opencodeArgs + opencodeExaKey);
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
            (claudeBypass + claudeNode);
          enableMcpIntegration = true;
        };
      };

      home.packages = [
        llmAgents.ccusage
        llmAgents.claude-desktop
      ];
    };
  };
}
