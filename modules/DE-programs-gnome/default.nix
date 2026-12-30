# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "DE-programs-gnome";
  ids = ["GNOME"];
  module = _: {
    home = {
      config,
      lib,
      pkgs,
      ...
    }: {
      # GNOME Text Editor. The template comes from Stylix (MIT, see
      # modules/theme/LICENSE-stylix).
      xdg.dataFile."gtksourceview-5/styles/host-theme.xml" = lib.mkIf (config.lib ? theme) {
        text = config.lib.theme.render ./_gtksourceview.xml.mustache;
      };
      dconf.settings = lib.mkIf (config.lib ? theme) {
        "org/gnome/TextEditor".style-scheme = "host-theme";
      };

      # GNOME hosts share the complete utility set; Impression needs x86-only syslinux.
      home.packages =
        (with pkgs; [
          nautilus
          papers
          file-roller
          kooha
          mission-center
          gnome-text-editor
          loupe
          pinta
          gnome-calculator
          gnome-characters
          baobab
          gnome-music
          fractal
          gnome-calendar
          gnome-chess
          gnuchess
          rnote
          gnome-clocks
        ])
        ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [pkgs.impression];
    };
  };
}
