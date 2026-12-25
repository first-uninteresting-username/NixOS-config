# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# driftwm's dot grid in the Stylix colors.
{
  lib,
  pkgs,
  driftwm,
  colors,
}: let
  vec4 = name: let
    channel = part: "${colors."${name}-dec-${part}"}";
  in "vec4(${lib.concatMapStringsSep ", " channel ["r" "g" "b"]}, 1.0)";
in
  pkgs.runCommand "driftwm-dot-grid.glsl" {} ''
    cp ${driftwm.src}/extras/wallpapers/dot_grid.glsl $out
    chmod +w $out
    substituteInPlace $out \
      --replace-fail "BG_COLOR = vec4(0.0, 0.0, 0.0, 1.0)" "BG_COLOR = ${vec4 "base00"}" \
      --replace-fail "DOT_COLOR = vec4(1.0, 1.0, 1.0, 1.0)" "DOT_COLOR = ${vec4 "base03"}"
  ''
