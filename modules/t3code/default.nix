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
  module = {
    t3codeNtfyUrl ? "https://ntfy.iameasytoremember.com",
    t3codeNtfyTopic ? "agents",
    t3codeNtfyTokenPath ? "/run/secrets/t3code-ntfy-token",
    t3codeMcpWarnDays ? 3,
  }: {
    nixos = {
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      # Starts the user's T3 Code service at boot instead of at first login.
      users.users.${userName}.linger = true;

      sops.secrets = lib.optionalAttrs secretsEnable {
        "t3code-ntfy-token" = {
          key = "NTFY_TOKEN";
          path = t3codeNtfyTokenPath;
          owner = userName;
        };
      };
    };
    home = {
      config,
      inputs,
      lib,
      pkgs,
      secretsEnable,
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

      mcpExpiry = pkgs.writeShellApplication {
        name = "t3code-mcp-expiry";
        runtimeInputs = [t3code pkgs.coreutils pkgs.curl pkgs.jq];
        text =
          ''
            ntfyUrl=${lib.escapeShellArg t3codeNtfyUrl}
            ntfyTopic=${lib.escapeShellArg t3codeNtfyTopic}
            ntfyTokenPath=${lib.escapeShellArg t3codeNtfyTokenPath}
            warnDays=${toString t3codeMcpWarnDays}
          ''
          + builtins.readFile ./_mcp-expiry.sh;
      };
    in {
      # The `t3` CLI mints pairing tokens for the running server.
      home.packages = [t3code];

      # Outside agents sign in with OAuth for 30 days and get no refresh token.
      systemd.user.services.t3code-mcp-expiry = lib.mkIf secretsEnable {
        Unit = {
          Description = "Notify about expiring T3 Code MCP sign-ins";
          After = ["t3code.service"];
        };
        Service = {
          Type = "oneshot";
          ExecStart = lib.getExe mcpExpiry;
        };
      };
      systemd.user.timers.t3code-mcp-expiry = lib.mkIf secretsEnable {
        Unit.Description = "Check T3 Code MCP sign-ins";
        Timer = {
          OnCalendar = "*-*-* 00/6:00:00";
          Persistent = true;
        };
        Install.WantedBy = ["timers.target"];
      };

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

    Outside agents, such as the `t3` MCP server from the `t3code-mcp` module, sign in with
    OAuth for 30 days and get no refresh token. With secrets enabled, the
    `t3code-mcp-expiry` user timer checks those sign-ins every six hours and publishes to
    `t3codeNtfyTopic` on `t3codeNtfyUrl` once a sign-in is within `t3codeMcpWarnDays` days of
    expiry and again when it expires. A sign-in replaced by a newer one from the same client,
    or revoked early, stays quiet. sops-nix decrypts the `NTFY_TOKEN` secret to
    `t3codeNtfyTokenPath` for it.
  '';
  imperativeSteps = ''
    Forward the server port over SSH, then mint a one-time pairing link in that SSH session.
    Hosts with the `ssh-server` module listen on port 6767:

    ```bash
    ssh -p 6767 -L 3773:localhost:3773 <host>
    t3 pair --base-dir ~/.t3
    ```

    Open the printed `http://127.0.0.1:3773/pair#token=...` link in a local browser.

    The sign-in expiry notifications need the ntfy access token. If sops does not hold it yet,
    create one on the ntfy server and store it with `set-secret NTFY_TOKEN`.
  '';
}
