# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "key-chatter";
  ids = ["key-chatter"];
  state.home.directories = [".local/state/key-chatter-test"];
  packages = {pkgs, ...}: {
    default = pkgs.writers.writePython3Bin "key-chatter-watch" {
      libraries = [pkgs.python3Packages.evdev];
      flakeIgnore = ["E501" "W503"];
    } (builtins.readFile ./_watch.py);
  };
  module = _: {
    home = {
      lib,
      packages,
      ...
    }: {
      home.packages = [packages.default];
      systemd.user.services.key-chatter-watch = {
        Unit.Description = "Count key presses that repeat too fast";
        Service = {
          ExecStart = "${lib.getExe packages.default} run";
          Restart = "on-failure";
          RestartSec = 10;
          NoNewPrivileges = true;
          # It reads every key press, so it gets no sockets at all.
          RestrictAddressFamilies = "none";
        };
        Install.WantedBy = ["default.target"];
      };
    };
  };
  checks = {pkgs, ...}: {
    typing =
      pkgs.runCommand "key-chatter-typing" {
        nativeBuildInputs = [(pkgs.python3.withPackages (python: [python.evdev]))];
      } ''
        cp ${./_watch.py} watch.py
        cp ${./_checks/typing.py} typing_check.py
        python3 typing_check.py
        touch $out
      '';
  };
  docs = ''
    Watches normal typing for key switches that press twice. A user service starts at login and
    reads every keyboard through the `input` group, which the `user` module grants. It does not
    block or change keys.

    Run `key-chatter-watch` for a report. It names a key after at least 200 presses when 3 or
    more, and at least 0.5%, repeat within 40 ms of the release. Mashing many keys and drumming
    on one key are ignored, so chatter on keys such as Backspace can go unnoticed.
    `key-chatter-watch stop` stops it until the next login, and `reset` clears the totals.

    The service sees everything typed, passwords included, but stores only totals for each key
    in `~/.local/state/key-chatter-test/watch.json`: presses, and how many repeats came at each
    gap length. It never stores the order or time of presses, and it cannot open sockets.

    Remove the `key-chatter` host ID once the keyboard is diagnosed.
  '';
}
