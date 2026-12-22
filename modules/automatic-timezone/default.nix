# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "automatic-timezone";
  ids = ["automatic-timezone"];
  module = {
    fallbackTimeZone ? "Europe/Warsaw",
  }: {
    nixos = _: {
      services.automatic-timezoned.enable = true;

      # The root file system starts empty, and a missing link means UTC. This creates the link
      # only when it is missing, so a detected time zone stays until the next boot.
      systemd.tmpfiles.rules = ["L /etc/localtime - - - - /etc/zoneinfo/${fallbackTimeZone}"];
    };
  };
  docs = ''
    Sets the time zone from the current location. GeoClue finds the location, mostly by sending
    the identifiers of nearby Wi-Fi access points to its location service. Each boot starts in
    `fallbackTimeZone` until a location is known, so without a network the clock shows that zone.
  '';
}
