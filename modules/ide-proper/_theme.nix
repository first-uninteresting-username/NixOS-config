# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Gram in the host palette. Gram reads Zed themes, so the template comes from tinted-zed.
{inputs}: {
  config,
  lib,
  ...
}: let
  inherit (config.lib.theme) css fonts render;
  name = "Base16 ${config.lib.theme.name}";
  # Gram sizes fonts in pixels.
  pixels = points: points * 4.0 / 3.0;
in
  lib.mkIf (config.lib ? theme) {
    xdg.configFile."gram/themes/host-theme.json".text = render "${inputs.tinted-zed}/templates/base16.mustache";

    programs.gram.settings = {
      theme = name;
      buffer_font_family = fonts.monospace.name;
      buffer_font_size = pixels fonts.sizes.terminal;
      ui_font_family = fonts.sansSerif.name;
      ui_font_size = pixels fonts.sizes.applications;
      # The template draws wrap guides at 5% opacity, which is invisible on its background.
      theme_overrides.${name} = {
        "editor.wrap_guide" = css.base03;
        "editor.active_wrap_guide" = css.base03;
      };
    };
  }
