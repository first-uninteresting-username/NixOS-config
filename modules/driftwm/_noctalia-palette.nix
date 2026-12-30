# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Noctalia's colors. The mapping comes from Stylix (MIT, see modules/theme/LICENSE-stylix).
{
  colors,
  accent,
}:
with colors; {
  mPrimary = accent;
  mOnPrimary = base00;
  mSecondary = base0E;
  mOnSecondary = base00;
  mTertiary = base0C;
  mOnTertiary = base00;
  mError = base08;
  mOnError = base00;
  mSurface = base00;
  mOnSurface = base05;
  mHover = base0C;
  mOnHover = base00;
  mSurfaceVariant = base01;
  mOnSurfaceVariant = base04;
  mOutline = base03;
  mShadow = base00;

  terminal = {
    foreground = base05;
    background = base00;
    cursor = base05;
    cursorText = base00;
    selectionFg = base05;
    selectionBg = base02;
    normal = {
      black = base00;
      red = base08;
      green = base0B;
      yellow = base0A;
      blue = base0D;
      magenta = base0E;
      cyan = base0C;
      white = base05;
    };
    bright = {
      black = base03;
      red = base08;
      green = base0B;
      yellow = base0A;
      blue = base0D;
      magenta = base0E;
      cyan = base0C;
      white = base07;
    };
  };
}
