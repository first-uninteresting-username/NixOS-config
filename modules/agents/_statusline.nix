# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{pkgs}:
pkgs.writeShellApplication {
  name = "claude-statusline";
  runtimeInputs = [
    pkgs.coreutils
    pkgs.gawk
    pkgs.git
    pkgs.gnugrep
    pkgs.jq
  ];
  text = builtins.readFile ./_statusline.sh;
}
