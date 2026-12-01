# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
#
# Runs the status line on sample session data: the context segment must follow Claude Code's
# field names and stay hidden before the first API response, when used_percentage is null.
{
  pkgs,
  statusline,
}:
pkgs.runCommand "agents-claude-statusline" {nativeBuildInputs = [pkgs.git];} ''
  export HOME=$TMPDIR/home
  repo=$TMPDIR/repo
  mkdir -p "$HOME" "$repo"
  git -C "$repo" init -q -b main
  touch "$repo/untracked"
  strip() { sed 's/\x1b\[[0-9;]*m//g'; }

  line=$(${statusline}/bin/claude-statusline <<JSON | strip
  {"workspace": {"current_dir": "$repo"},
   "context_window": {"used_percentage": 42.7, "total_input_tokens": 84000,
                      "context_window_size": 1000000}}
  JSON
  )
  echo "with usage: $line"
  [ "$line" = "repo on  main [?] ████░░░░░░ 42% 84k/1M" ]

  line=$(${statusline}/bin/claude-statusline <<JSON | strip
  {"cwd": "$TMPDIR", "context_window": {"used_percentage": null}}
  JSON
  )
  echo "before first response: $line"
  case $line in *%*) exit 1 ;; esac

  touch $out
''
