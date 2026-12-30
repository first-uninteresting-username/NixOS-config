# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "theme";
  ids = ["theme"];
  packages = {pkgs, ...}: {
    bibata-cursors = pkgs.callPackage ./_bibata-cursors.nix {};
  };
  checks = {
    pkgs,
    packages,
    ...
  }: {
    # GNOME Shell 51 falls back to Adwaita for any cursor name missing from cursors_scalable/.
    bibata-cursors =
      pkgs.runCommand "theme-bibata-cursors-check" {
        nativeBuildInputs = [pkgs.python3];
      } ''
        python3 ${./_check-scalable-cursors.py} \
          ${packages.bibata-cursors}/share/icons/Bibata-Modern-Ice
        touch $out
      '';
  };
  docs = ''
    Provides one theme for the whole host: a [base16](https://github.com/tinted-theming/home)
    palette, the wallpaper, fonts, cursor, and icons. Set `theme.base16Scheme` in the host file to
    the name of any file in
    [tinted-theming/schemes](https://github.com/tinted-theming/schemes/tree/spec-0.11/base16),
    without `.yaml`. Light schemes also switch applications to light mode.

    `theme.image` sets the wallpaper size. `theme.image.path` takes an SVG file, or a `.nix` file
    with a function from the theme colors to SVG text, so that the wallpaper follows the scheme.
    Without a path, the module draws a NixOS logo in the theme colors.

    Modules read the theme from `config.lib.theme`, in NixOS and Home Manager alike. The value is
    absent when `theme.enable` is off:

    | Attribute | Content |
    | --- | --- |
    | `hex.base00` | `282828` |
    | `css.base00` | `#282828` |
    | `rgb.base00.r` | `40` |
    | `unit.base00.r` | `0.156863` |
    | `polarity` | `dark` or `light` |
    | `render <file>` | Text of a tinted-theming template with the palette filled in |
    | `image` | Wallpaper, or `null` |
    | `fonts`, `cursor`, `icons` | Names, packages, and sizes |

    This module themes GTK, Qt, KDE applications, and X resources. Every other application gets
    its theme in the module that installs it.
  '';
  module = _: {
    nixos = {
      lib,
      pkgs,
      config,
      theme,
      inputs,
      packages,
      ...
    }: {
      config = lib.mkIf theme.enable {
        lib.theme = import ./_theme.nix {inherit config lib pkgs inputs theme packages;};
        # Home Manager writes the GTK settings to dconf.
        programs.dconf.enable = true;
      };
    };
    home = {
      lib,
      theme,
      inputs,
      config,
      pkgs,
      packages,
      osConfig ? null,
      ...
    }: let
      palette = config.lib.theme;
      inherit (palette) css fonts;
      kde = import ./_kde.nix {inherit lib pkgs palette;};
      families = ["monospace" "serif" "sansSerif" "emoji"];
      applicationFont = family: "${family.name} ${toString fonts.sizes.applications}";
      qtct = {
        Appearance = {
          custom_palette = true;
          icon_theme = palette.icons.name;
          standard_dialogs = "default";
          style = "breeze";
        };
        Fonts = {
          fixed = ''"${fonts.monospace.name},${toString fonts.sizes.applications}"'';
          general = ''"${fonts.sansSerif.name},${toString fonts.sizes.applications}"'';
        };
      };
    in {
      config = lib.mkIf theme.enable {
        # The NixOS value knows the boot path, which selects the wallpaper colors.
        lib.theme =
          if osConfig != null
          then osConfig.lib.theme
          else import ./_theme.nix {inherit config lib pkgs inputs theme packages;};

        home = {
          packages = map (family: fonts.${family}.package) families ++ [kde.colorScheme];
          pointerCursor = {
            enable = true;
            inherit (palette.cursor) name package size;
            gtk.enable = true;
            x11.enable = true;
          };
        };

        fonts.fontconfig.defaultFonts = lib.genAttrs families (family: [fonts.${family}.name]);

        gtk = {
          enable = true;
          font = {
            inherit (fonts.sansSerif) name package;
            size = fonts.sizes.applications;
          };
          iconTheme = {inherit (palette.icons) name package;};
        };

        qt = {
          enable = true;
          platformTheme.name = "qtct";
          style.name = "breeze";
          qt5ctSettings = qtct;
          qt6ctSettings = qtct;
        };

        dconf.settings."org/gnome/desktop/interface" = {
          color-scheme =
            if palette.polarity == "dark"
            then "prefer-dark"
            else "default";
          document-font-name = "${fonts.serif.name} ${toString (fonts.sizes.applications - 1)}";
          monospace-font-name = applicationFont fonts.monospace;
        };

        xdg.systemDirs.config = ["${kde.config}"];

        xresources.properties =
          {
            "*.faceName" = fonts.monospace.name;
            "*.faceSize" = toString fonts.sizes.terminal;
            "*.renderFont" = true;
            "*foreground" = css.base05;
            "*background" = css.base00;
            "*cursorColor" = css.base05;
          }
          // lib.listToAttrs (lib.imap0 (index: base:
              lib.nameValuePair "*color${toString index}" css."base0${base}")
            (lib.stringToCharacters "08BADEC528BADEC79F1246"));
      };
    };
  };
}
