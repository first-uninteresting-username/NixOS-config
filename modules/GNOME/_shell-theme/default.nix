# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# GNOME Shell's built-in theme in the host palette. The template and patches come from Stylix (MIT,
# see modules/theme/LICENSE-stylix). When a GNOME update breaks a patch, look there for a new one.
{
  gnome-shell,
  glib,
  runCommand,
  sass,
  writeText,
  palette,
}:
runCommand "gnome-shell-theme-${palette.slug}.gresource" {
  nativeBuildInputs = [glib.dev sass];
} ''
  unpackFile ${gnome-shell.src}
  cd gnome-shell-*
  chmod -R +w data
  patch -p1 < ${./shell_colors.diff}
  sassDirectory=data/theme/gnome-shell-sass
  rm $sassDirectory/{_colors.scss,_default-colors.scss,_palette.scss}
  cp ${writeText "colors.scss" (palette.render ./colors.scss.mustache)} $sassDirectory/_colors.scss
  sass data/theme/gnome-shell-light.scss > data/theme/gnome-shell-light.css
  cp data/theme/gnome-shell-{light,dark}.css
  glib-compile-resources --sourcedir=data/theme --target=$out data/gnome-shell-theme.gresource.xml
''
