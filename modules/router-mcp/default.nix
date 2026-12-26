# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "router-mcp";
  ids = ["agents" "router"];
  packages = {pkgs, ...}: {
    default = pkgs.writers.writePython3Bin "router-mcp" {
      libraries = [pkgs.python3Packages.mcp];
      flakeIgnore = ["E501"];
    } (builtins.readFile ./_server.py);
  };
  module = {
    routerUrl ? "http://192.168.0.1",
    routerUser ? "admin",
    routerLan ? "192.168.0.0/24",
    routerPasswordPath ? "/run/secrets/ROUTER_ADMIN_PASSWORD",
  }: {
    nixos = {
      lib,
      secretsEnable,
      userName,
      ...
    }: {
      config = lib.optionalAttrs secretsEnable {
        sops.secrets."ROUTER_ADMIN_PASSWORD" = {
          path = routerPasswordPath;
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
      server = pkgs.writeShellScript "router-mcp" ''
        export ROUTER_URL=${lib.escapeShellArg routerUrl}
        export ROUTER_USER=${lib.escapeShellArg routerUser}
        export ROUTER_LAN=${lib.escapeShellArg routerLan}
        export ROUTER_PASSWORD_FILE=${lib.escapeShellArg routerPasswordPath}
        exec ${lib.getExe packages.default}
      '';
    in {
      programs.mcp = lib.mkIf secretsEnable {
        enable = true;
        servers.router = {
          command = "${server}";
          enabled = false;
        };
      };
    };
  };
  docs = ''
    Hosts with both the `agents` and `router` host IDs get a local stdio MCP server for the
    home router's web interface, named `router` in the shared `programs.mcp.servers`. It
    opens no network port: the agent starts it, and it talks only to `routerUrl` on the LAN.
    It is declared with `enabled = false`, so no agent loads it by default; start a
    session with `claude --mcp router`, `opencode2 --mcp router`, or `fx --mcp router` to use it.

    Read tools report the router's status, LAN devices, Wi-Fi networks and clients, port
    forwards, and whether its admin interface is reachable from the internet. The only write
    tools add and delete port forwards. Every write asks the user to confirm through MCP
    elicitation, which the model cannot answer itself, and is refused when the client does
    not support elicitation. Rules it creates are named `mcp-…`, and only those can be
    deleted. Targets must be device addresses in `routerLan`, never the router, and ports the
    router itself serves are refused. There is no general settings tool, so WAN, DNS, remote
    admin access, Wi-Fi passwords, TR-069, DMZ and the admin account stay out of reach.

    Each call logs in, does one task and logs out, because the router allows one admin
    session at a time. A rejected login is not retried for two minutes, to stay clear of the
    router's lockout. sops-nix decrypts `ROUTER_ADMIN_PASSWORD` to `routerPasswordPath`,
    readable only by the user; the password stays out of the Nix store and tool output.
    Select the `router` ID only on hosts that stay on the home network, so the password is
    never sent to another network's gateway at the same address.
  '';
  imperativeSteps = ''
    With secrets enabled, store the router's admin password in sops. Run this in Bash from
    the repository root:

    ```bash
    read -rsp 'Password: ' value
    printf %s "$value" | jq -Rs . \
      | run0 sops-easy set --value-stdin secrets/secrets.yaml '["ROUTER_ADMIN_PASSWORD"]'
    run0 chown "$USER": secrets/secrets.yaml
    ```

    Merge the change to `main`, then rebuild.
  '';
}
