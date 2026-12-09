# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "chrony";
  ids = ["chrony"];
  # Drift, RTC trim and NTS cookies.
  state.nixos.directories = ["/var/lib/chrony"];
  module = {
    ntsServers ? [
      "time.cloudflare.com"
      "nts.netnod.se"
      "ptbtime1.ptb.de"
      "ptbtime2.ptb.de"
    ],
  }: {
    nixos = _: {
      # The chrony module turns systemd-timesyncd off.
      services.chrony = {
        enable = true;
        enableNTS = true;
        servers = ntsServers;
      };
    };
  };
  docs = ''
    Synchronizes the clock with chrony, authenticating every server in `ntsServers` with
    Network Time Security (NTS). NTS key exchange uses TCP port 4460 and needs a roughly
    correct clock to verify the servers' TLS certificates, which the hardware clock provides
    at boot.
  '';
}
