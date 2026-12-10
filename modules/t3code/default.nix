# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "t3code";
  ids = ["agents" "t3code"];
  state = {
    # Projects, threads, auth sessions, and settings.
    home.directories = [".t3"];
  };
  module = _: {
    nixos = {userName, ...}: {
      # Starts the user's T3 Code service at boot instead of at first login.
      users.users.${userName}.linger = true;
    };
    home = {
      config,
      inputs,
      lib,
      pkgs,
      ...
    }: let
      # The upstream wrapper puts its own Codex, Claude Code, Cursor, Grok, and OpenCode first
      # in PATH. Drop them so T3 Code drives the agents the user already has installed.
      t3code = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system}.t3code.override {
        providerPackages = [
          # T3 Code runs `opencode`, but the agents module installs OpenCode 2 as `opencode2`.
          (pkgs.writeShellScriptBin "opencode" ''exec opencode2 "$@"'')
        ];
      };

      # T3 Code rewrites settings.json at runtime, so the fx instance is merged in before the
      # server starts instead of linking the file.
      enableFx = pkgs.writeShellScript "t3code-enable-fx" ''
        set -eu
        settings="$HOME/.t3/userdata/settings.json"
        mkdir -p "$(dirname "$settings")"
        [ -s "$settings" ] || echo '{}' > "$settings"
        if ! ${lib.getExe pkgs.jq} empty "$settings" 2>/dev/null; then
          echo "Skipping fx provider: $settings is not valid JSON" >&2
          exit 0
        fi
        tmp="$(mktemp "$settings.XXXXXX")"
        ${lib.getExe pkgs.jq} '.providerInstances.fx += {driver: "fx", enabled: true}' \
          "$settings" > "$tmp"
        mv "$tmp" "$settings"
      '';

      # Serves the server's MCP endpoint on stdio, so agents reach it over SSH instead of
      # OAuth, whose sign-ins expire after 30 days. Each run gets its own bearer session.
      # Sessions minted here carry no runtime-mode claim, so T3 Code caps the threads they
      # start below full access.
      mcpStdio = pkgs.writeShellApplication {
        name = "t3-mcp-stdio";
        runtimeInputs = [t3code pkgs.jq pkgs.mcp-proxy];
        text = ''
          session=$(t3 auth session issue --base-dir "$HOME/.t3" --subject mcp-client \
            --scope orchestration:read --scope orchestration:operate \
            --label mcp-stdio --ttl 24h --json)
          id=$(jq -r .sessionId <<<"$session")
          token=$(jq -r .token <<<"$session")
          trap 't3 auth session revoke --base-dir "$HOME/.t3" "$id" >/dev/null 2>&1 || true' EXIT
          trap 'exit 0' HUP INT TERM
          mcp-proxy --log-level WARNING --transport streamablehttp \
            -H Authorization "Bearer $token" http://127.0.0.1:3773/mcp
        '';
      };
    in {
      # The `t3` CLI mints pairing tokens for the running server.
      home.packages = [t3code mcpStdio];

      systemd.user.services.t3code = {
        Unit.Description = "T3 Code server";
        Service = {
          # Agent sessions need the user's agent CLIs, git, and other tools.
          Environment = [
            "PATH=${config.home.profileDirectory}/bin:/run/wrappers/bin:/run/current-system/sw/bin"
          ];
          ExecStartPre = "${enableFx}";
          # Without --base-dir, t3 keeps separate data per git worktree it runs in.
          ExecStart = lib.concatStringsSep " " [
            (lib.getExe t3code)
            "serve --host 127.0.0.1 --port 3773 --base-dir %h/.t3 %h/Agents"
          ];
          Restart = "on-failure";
        };
        Install.WantedBy = ["default.target"];
      };
    };
  };
  docs = ''
    Runs the T3 Code server, a web GUI for coding agents, as a user service on
    `127.0.0.1:3773`. The `agents` and `t3code` IDs together enable it; the server drives the
    agent CLIs that the `agents` module installs, not copies bundled with T3 Code; `opencode`
    runs the installed `opencode2`. The service enables T3 Code's built-in fx provider before
    each start by merging `providerInstances.fx` into `~/.t3/userdata/settings.json`, so
    turning fx off in the UI lasts only until the next restart. User lingering starts the service at boot.
    Data in `~/.t3` persists when preservation is enabled.

    `t3-mcp-stdio` serves the server's MCP endpoint on stdio for agents that connect over SSH.
    Each run issues its own `mcp-client` bearer session, labeled `mcp-stdio`, valid for 24 hours
    and revoked when the run exits. T3 Code caps threads that such a session starts below full
    access; only an OAuth sign-in can grant full access.
  '';
  imperativeSteps = ''
    Forward the server port over SSH, then mint a one-time pairing link on the host:

    ```bash
    ssh -L 3773:localhost:3773 <host>
    t3 pair --base-dir ~/.t3
    ```

    Open the printed `http://127.0.0.1:3773/pair#token=...` link in a local browser.
  '';
}
