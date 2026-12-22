# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "encrypted-dns";
  ids = ["encrypted-dns"];
  module = {
    # `address#name` gives systemd-resolved the TLS server name to verify.
    dnsServers ? [
      "1.1.1.1#cloudflare-dns.com"
      "1.0.0.1#cloudflare-dns.com"
      "9.9.9.9#dns.quad9.net"
      "149.112.112.112#dns.quad9.net"
    ],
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
          # LLMNR sends names that DNS cannot resolve to the local network in plain text.
          LLMNR = false;
          # An empty value also removes the public fallback servers compiled into resolved.
          FallbackDNS = "";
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
    using `dnsServers` as the only upstream resolvers: Cloudflare, and Quad9 when Cloudflare stops
    answering. NetworkManager no longer passes DHCP resolvers on, so a network's own DNS server is
    never queried. LLMNR and resolved's built-in fallback servers are off, so no lookup leaves
    through another path.

    Tailscale registers MagicDNS on its own link with TLS and DNSSEC turned off, so tailnet
    names still resolve through `100.100.100.100` while every other query uses the encrypted
    upstreams.

    Strict DNS-over-TLS cannot pass a captive portal. Hosts with the `captive-browser` module open
    **Captive Portal Browser** instead. On other hosts, until the portal is accepted, point the
    Wi-Fi link at the network's resolver (replace `wlan0` and `192.168.1.1`):

    ```bash
    run0 resolvectl dns wlan0 192.168.1.1
    run0 resolvectl dnsovertls wlan0 no
    run0 resolvectl dnssec wlan0 no
    run0 resolvectl revert wlan0  # once the portal lets you through
    ```
  '';
}
