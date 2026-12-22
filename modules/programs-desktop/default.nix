# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "programs-desktop";
  ids = ["programs-desktop"];
  state = {
    home.directories = [
      ".config/gsconnect"
    ];
  };
  module = _: {
    nixos = {pkgs, ...}: {
      programs = {
        # GSConnect speaks the same protocol inside GNOME Shell. This option opens its ports;
        # running KDE Connect next to it makes both fight over port 1716.
        kdeconnect = {
          enable = true;
          package = pkgs.gnomeExtensions.gsconnect;
        };
      };
    };
    home = {pkgs, ...}: {
      home.packages = [
        pkgs.inkscape
      ];
    };
  };
}
