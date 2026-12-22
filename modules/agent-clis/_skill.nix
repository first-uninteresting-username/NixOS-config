# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Renders one `programs.agentClis` entry as the text of a SKILL.md file.
{
  lib,
  name,
  cli,
}: let
  # Agents expect a one-line description, and fx shortens it to about 100 characters, so the
  # purpose comes right after the command name. A JSON string is also a valid YAML scalar, so
  # quotes and colons need no further escaping.
  oneLine = text:
    lib.concatStringsSep " " (lib.filter (word: word != "")
      (lib.splitString " " (lib.replaceStrings ["\n"] [" "] text)));
  description = oneLine "`${name}` CLI: ${cli.description}";
in ''
  ---
  name: ${name}
  description: ${builtins.toJSON description}
  ---

  # `${name}` command-line tool

  `${name}` is installed on this machine; run it with the shell tool. Before using a subcommand
  for the first time in a session, read `${name} --help` and the subcommand's own help instead of
  guessing flags.

  ${cli.instructions}''
