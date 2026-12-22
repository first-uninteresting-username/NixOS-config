# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "bootvine";
  ids = ["bootvine"];
  module = _: {
    nixos = _: {
      services.bootvine.enable = true;
    };
  };
  docs = ''
    Shows boot and shutdown as a live tree of systemd jobs, including what each one waits for.
    It draws on virtual terminal 12, asks for the disk passphrase there, and leaves once the
    login screen starts.
  '';
}
