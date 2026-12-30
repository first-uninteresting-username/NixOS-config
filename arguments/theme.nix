# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{lib, ...}: {
  theme = {
    description = "Settings for theme.";
    default = {};
    type = lib.types.submodule (_: {
      options = {
        enable = lib.mkEnableOption "the shared colors, fonts, cursor, icons, and wallpaper";
        image = {
          enable = lib.mkEnableOption "wallpaper generation";
          width = lib.mkOption {
            type = lib.types.str;
            default = "1920";
            example = "3840";
            description = "Width of main monitor";
          };
          height = lib.mkOption {
            type = lib.types.str;
            default = "1080";
            example = "2160";
            description = "Height of main monitor";
          };
          path = lib.mkOption {
            type = lib.types.nullOr lib.types.path;
            default = null;
            example = lib.literalExpression "./my-wallpaper.svg";
            description = ''
              SVG file to use as wallpaper, or a `.nix` file holding a function from the
              palette (`config.lib.theme.hex`) to SVG text, so the wallpaper follows the base16
              scheme. When null the default theme-coloured SVG is generated.
            '';
          };
        };

        base16Scheme = lib.mkOption {
          type = lib.types.str;
          default = "grayscale-dark";
          example = "gruvbox-dark";
          description = "Name of a base16 scheme in tinted-theming/schemes, without `.yaml`";
        };
      };
    });
  };
}
