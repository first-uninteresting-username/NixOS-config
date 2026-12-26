# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "mail-mcp";
  ids = ["agents"];
  packages = {pkgs, ...}: {
    default = pkgs.writers.writePython3Bin "mail-mcp" {
      libraries = [pkgs.python3Packages.mcp];
      flakeIgnore = ["E501"];
    } (builtins.readFile ./_server.py);
  };
  module = {
    mailJmapSessionUrl ? "https://mail.iameasytoremember.com/jmap/session",
    mailUser ? "agent@iameasytoremember.com",
    mailPasswordPath ? "/run/secrets/MAIL_AGENT_PASSWORD",
  }: {
    nixos = {
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      config = lib.optionalAttrs secretsEnable {
        sops.secrets."MAIL_AGENT_PASSWORD" = {
          path = mailPasswordPath;
          owner = userName;
          mode = "0400";
        };
      };
    };
    home = {
      lib,
      pkgs,
      packages,
      secretsEnable,
      ...
    }: let
      server = pkgs.writeShellScript "mail-mcp" ''
        export MAIL_JMAP_SESSION_URL=${lib.escapeShellArg mailJmapSessionUrl}
        export MAIL_USER=${lib.escapeShellArg mailUser}
        export MAIL_PASSWORD_FILE=${lib.escapeShellArg mailPasswordPath}
        exec ${lib.getExe packages.default}
      '';
    in {
      programs.mcp = lib.mkIf secretsEnable {
        enable = true;
        servers.mail = {
          command = "${server}";
          enabled = false;
        };
      };
    };
  };
  docs = ''
    The `agents` host ID adds a local stdio MCP server for the agent's own mailbox, named
    `mail` in the shared `programs.mcp.servers`. It is declared with `enabled = false`, so
    no agent loads it by default; start a session with `claude --mcp mail`,
    `opencode2 --mcp mail`, or
    `fx --mcp mail` to use it.

    The server speaks JMAP to the mail server at `mailJmapSessionUrl` and logs in as
    `mailUser`. Read tools list folders, search mail and read one message, with HTML turned
    into text. Write tools mark messages read or flagged and move them between folders;
    deleting means moving to the trash, and nothing destroys mail permanently. There is no
    tool that sends mail, so a message cannot make the agent write to anyone. Message bodies
    are returned inside a fence with a random nonce and the server's instructions tell the
    agent to treat them as untrusted data.

    sops-nix decrypts `MAIL_AGENT_PASSWORD` to `mailPasswordPath`, readable only by the user;
    the password stays out of the Nix store. Without secrets, the server is not configured.
  '';
  imperativeSteps = ''
    Create the mailbox on the mail server, then store its password in sops. Run this in
    Bash from the repository root:

    ```bash
    read -rsp 'Password: ' value
    printf %s "$value" | jq -Rs . \
      | run0 sops-easy set --value-stdin secrets/secrets.yaml '["MAIL_AGENT_PASSWORD"]'
    run0 chown "$USER": secrets/secrets.yaml
    ```

    Merge the change to `main`, then rebuild.
  '';
}
