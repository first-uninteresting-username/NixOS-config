# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "agent-clis";
  # Applies to every host, so any module can declare a CLI whether or not agents are installed.
  ids = [];
  module = _: {
    home = {
      config,
      lib,
      ...
    }: let
      clis = config.programs.agentClis;
      skills = lib.mapAttrs (name: cli: import ./_skill.nix {inherit lib name cli;}) clis;
    in {
      options.programs.agentClis = lib.mkOption {
        default = {};
        description = ''
          Command-line tools that coding agents know about, keyed by command name. This is the
          CLI counterpart of `programs.mcp.servers`.
        '';
        type = lib.types.attrsOf (lib.types.submodule {
          options = {
            package = lib.mkOption {
              type = lib.types.nullOr lib.types.package;
              default = null;
              description = "Package to install, or null when the command is installed elsewhere.";
            };
            description = lib.mkOption {
              type = lib.types.str;
              description = ''
                What the CLI does, then when to use it. Agents see this text in every session,
                but fx shortens it to about 100 characters.
              '';
            };
            instructions = lib.mkOption {
              type = lib.types.lines;
              default = "";
              description = ''
                Markdown that agents load when they decide to use the CLI: defaults,
                authentication, examples, and pitfalls that `--help` does not explain.
              '';
            };
          };
        });
      };

      config = {
        home.packages =
          lib.filter (package: package != null)
          (lib.mapAttrsToList (_: cli: cli.package) clis);
        programs.claude-code = {inherit skills;};
        programs.opencode = {inherit skills;};
        # fx reads user skills only from this directory and its own mutable ~/.fx/skills.
        home.file =
          lib.mapAttrs' (name: text:
            lib.nameValuePair ".agents/skills/${name}/SKILL.md" {inherit text;})
          skills;
      };
    };
  };
  checks = {
    lib,
    pkgs,
    ...
  }: {
    default = import ./_checks/skill.nix {inherit lib pkgs;};
  };
  docs = ''
    Tells coding agents which command-line tools they can use, the way `programs.mcp.servers`
    tells them about MCP servers. Any module can declare a CLI in its `home` section:

    ```nix
    programs.agentClis.jless = {
      package = pkgs.jless;
      description = "Browse JSON files. Use when a JSON file is too large to read directly.";
      instructions = "Markdown with defaults, examples, and pitfalls.";
    };
    ```

    The attribute name is the command name. `package` installs the CLI; leave it out when the
    module installs the command itself. Each entry becomes a skill for Claude Code, OpenCode, and
    fx, which reads it from `~/.agents/skills`. Every session lists the command and its
    `description`, so the agent knows that the CLI exists and when to use it. fx shortens the
    `description` to about 100 characters, so start with what the CLI does. The agent loads
    `instructions` only when it needs the CLI, along with a reminder to read `--help` of the
    installed version, so `instructions` do not need to repeat the flags.

    Unlike MCP servers, CLIs cannot be made optional for a session.
    Never put secret values in `description` or `instructions`; they end up in the Nix store.
    Wrap the command to read its token from a file instead, as the `ntfy` module does.
  '';
}
