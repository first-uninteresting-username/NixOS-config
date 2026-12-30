# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Colors and fonts for KDE applications outside Plasma, such as Kate and KDE Connect. The color
# mapping comes from Stylix (MIT, see LICENSE-stylix).
{
  lib,
  pkgs,
  palette,
}: let
  schemeId = lib.concatStrings (builtins.filter builtins.isString (builtins.split "[^a-zA-Z]" palette.name));
  colors =
    lib.mapAttrs (_: {
      r,
      g,
      b,
    }: "${toString r},${toString g},${toString b}")
    palette.rgb;
  toINI = lib.generators.toINI {};

  effect = {
    ColorAmount = 0;
    ColorEffect = 0;
    ContrastAmount = "0.5";
    ContrastEffect = 1;
    IntensityAmount = 0;
    IntensityEffect = 0;
  };
  normal = {
    BackgroundNormal = colors.base00;
    BackgroundAlternate = colors.base01;
    DecorationFocus = colors.base0D;
    DecorationHover = colors.base0D;
    ForegroundNormal = colors.base05;
    ForegroundActive = colors.base05;
    ForegroundInactive = colors.base05;
    ForegroundLink = colors.base05;
    ForegroundVisited = colors.base05;
    ForegroundNegative = colors.base08;
    ForegroundNeutral = colors.base0D;
    ForegroundPositive = colors.base0B;
  };
  selection =
    normal
    // lib.genAttrs ["BackgroundNormal" "BackgroundAlternate"] (_: colors.base0D)
    // lib.genAttrs [
      "ForegroundNormal"
      "ForegroundActive"
      "ForegroundInactive"
      "ForegroundLink"
      "ForegroundVisited"
    ] (_: colors.base00);

  scheme = toINI ({
      General = {
        ColorScheme = schemeId;
        Name = palette.name;
      };
      "ColorEffects:Disabled" = effect;
      "ColorEffects:Inactive" = effect;
      "Colors:Selection" = selection;
      WM = {
        activeBackground = colors.base00;
        activeBlend = colors.base0A;
        activeForeground = colors.base05;
        inactiveBackground = colors.base00;
        inactiveBlend = colors.base03;
        inactiveForeground = colors.base05;
      };
    }
    // lib.genAttrs (map (set: "Colors:${set}") ["Window" "View" "Button" "Tooltip" "Complementary"])
    (_: normal));

  font = family: size: "${family.name},${toString size},-1,5,50,0,0,0,0,0";
  inherit (palette.fonts) sansSerif monospace sizes;
  # `[$i]` stops applications from overwriting the value.
  globals = toINI {
    General =
      {
        "font[$i]" = font sansSerif sizes.applications;
        "fixed[$i]" = font monospace sizes.terminal;
      }
      // lib.genAttrs (map (key: "${key}[$i]") [
        "desktopFont"
        "menuFont"
        "smallestReadableFont"
        "taskbarFont"
        "toolBarFont"
      ]) (_: font sansSerif sizes.desktop);
    UiSettings.ColorScheme = schemeId;
    WM."activeFont[$i]" = font sansSerif sizes.desktop;
  };
in {
  colorScheme = pkgs.writeTextDir "share/color-schemes/${schemeId}.colors" scheme;
  config = pkgs.writeTextDir "kdeglobals" globals;
}
