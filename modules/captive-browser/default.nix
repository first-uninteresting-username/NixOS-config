# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "captive-browser";
  ids = ["captive-browser"];
  module = {
    # The Wi-Fi interface whose network shows the login page.
    captivePortalInterface,
  }: {
    nixos = _: {
      programs.captive-browser = {
        enable = true;
        interface = captivePortalInterface;
      };
    };
  };
  docs = ''
    Adds **Captive Portal Browser** for logging in to hotel, train, and airport Wi-Fi. It opens a
    separate private Chromium window that uses the DNS server of the network on
    `captivePortalInterface`. The rest of the system keeps its encrypted DNS, which such networks
    block until you log in.
  '';
}
