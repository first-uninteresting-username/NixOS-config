# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "encrypted-dns";
  ids = ["encrypted-dns"];
  module = {
    # `address#name` gives systemd-resolved the TLS server name to verify.
    dnsServers ? ["1.1.1.1#cloudflare-dns.com" "1.0.0.1#cloudflare-dns.com"],
  }: {
    nixos = {lib, ...}: {
      networking = {
        nameservers = dnsServers;
        # Keep NetworkManager from handing DHCP resolvers, which speak only plain DNS, to
        # systemd-resolved; the resolved module otherwise sets this to "systemd-resolved".
        networkmanager.dns = lib.mkForce "none";
      };

      services.resolved = {
        enable = true;
        settings.Resolve = {
          DNSOverTLS = true;
          DNSSEC = true;
          # Avahi answers mDNS on hosts that need it.
          MulticastDNS = false;
        };
      };
    };
  };
  checks = {
    self,
    lib,
    pkgs,
    system,
    ...
  }:
    lib.optionalAttrs (system == "x86_64-linux") {
      magic-dns = import ./_checks/magic-dns.nix {inherit self pkgs;};
    };
  docs = ''
    Resolves names through systemd-resolved with strict DNS-over-TLS and DNSSEC validation,
    using `dnsServers` as the only upstream resolvers. NetworkManager no longer passes DHCP
    resolvers on, so a network's own DNS server is never queried.

    Tailscale registers MagicDNS on its own link with TLS and DNSSEC turned off, so tailnet
    names still resolve through `100.100.100.100` while every other query uses the encrypted
    upstreams.

    Strict DNS-over-TLS cannot pass a captive portal. Until the portal is accepted, point the
    Wi-Fi link at the network's resolver (replace `wlan0` and `192.168.1.1`):

    ```bash
    sudo resolvectl dns wlan0 192.168.1.1
    sudo resolvectl dnsovertls wlan0 no
    sudo resolvectl dnssec wlan0 no
    sudo resolvectl revert wlan0  # once the portal lets you through
    ```
  '';
}
