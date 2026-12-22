# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Agents silently ignore a skill whose front matter does not parse, so a description with YAML
# syntax and line breaks must survive rendering.
{
  lib,
  pkgs,
}: let
  skill = pkgs.writeText "SKILL.md" (import ../_skill.nix {
    inherit lib;
    name = "demo";
    cli = {
      description = ''
        Query "things": use when asked # for
          a thing's state.
      '';
      instructions = ''
        ## Pitfalls

        - First line.
      '';
    };
  });
in
  pkgs.runCommand "agent-clis-skill" {nativeBuildInputs = [pkgs.yq-go];} ''
    expect() {
      if [ "$1" != "$2" ]; then
        echo "got '$1', expected '$2'" >&2
        exit 1
      fi
    }
    expect "$(yq --front-matter=extract .name ${skill})" demo
    expect "$(yq --front-matter=extract .description ${skill})" \
      "\`demo\` CLI: Query \"things\": use when asked # for a thing's state."
    grep -Fx '## Pitfalls' ${skill}
    grep -Fx -- '- First line.' ${skill}
    touch "$out"
  ''
