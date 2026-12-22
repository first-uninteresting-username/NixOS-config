# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Tailnet names resolve through MagicDNS while resolved enforces DNS-over-TLS and DNSSEC.
{
  self,
  pkgs,
  ...
}: let
  common = {
    # The exported modules embed the default Home Manager user.
    home-manager.users.user.home.stateVersion = "26.11";
    users.users.user.isNormalUser = true;
    environment.systemPackages = [pkgs.jq];
  };
in
  pkgs.testers.runNixOSTest {
    name = "encrypted-dns-magic-dns";

    node.specialArgs.secretsEnable = false;

    nodes = {
      server = {lib, ...}: {
        imports = [self.nixosModules.headscale common];
        virtualisation.memorySize = 2048;
        services.headscale = {
          address = "0.0.0.0";
          settings = {
            server_url = lib.mkForce "http://server:8080";
            # The sandbox has no internet, and Headscale exits if it cannot fetch Tailscale's DERP map.
            derp.urls = lib.mkForce [];
          };
        };
        networking.firewall.allowedTCPPorts = [8080];
      };
      client = {
        imports = [self.nixosModules.encrypted-dns common];
        services.tailscale = {
          enable = true;
          extraUpFlags = ["--login-server=http://server:8080"];
          authKeyFile = "/etc/tailnet-preauth-key";
        };
        # The key arrives during the test, so autoconnect is started by hand.
        systemd.services.tailscaled-autoconnect.wantedBy = pkgs.lib.mkForce [];
      };
    };

    testScript = ''
      start_all()
      server.wait_until_succeeds("tailscale status --json | jq -e '.BackendState == \"Running\"'", timeout=120)
      user = server.succeed("headscale users list -o json | jq -r '.[] | select(.name == \"nixi\") | .id'").strip()
      key = server.succeed(f"headscale preauthkeys create --user {user} --expiration 1h -o json | jq -r .key").strip()

      client.wait_for_unit("systemd-resolved.service")
      client.succeed("grep -q '^nameserver 127.0.0.53' /etc/resolv.conf")
      status = client.succeed("resolvectl status --no-pager")
      assert "+DNSOverTLS" in status and "DNSSEC=yes" in status, status
      assert "+LLMNR" not in status and "Fallback DNS" not in status, status

      client.wait_for_unit("tailscaled.service")
      client.succeed(f"install -m 600 /dev/stdin /etc/tailnet-preauth-key <<< '{key}'")
      client.systemctl("start tailscaled-autoconnect.service")
      client.wait_until_succeeds("tailscale status --json | jq -e '.BackendState == \"Running\"'", timeout=120)

      server_ip = server.succeed("tailscale ip -4").strip()
      client.wait_until_succeeds(
        f"getent hosts server.tail.iameasytoremember.com | grep -F {server_ip}", timeout=60
      )
    '';
  }
