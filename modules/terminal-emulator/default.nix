# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "terminal-emulator";
  ids = ["terminal-emulator"];
  module = _: {
    home = {
      config,
      lib,
      pkgs,
      ...
    }: {
      programs.ghostty = lib.mkMerge [
        {enable = true;}
        (lib.mkIf (config.lib ? theme) (let
          inherit (config.lib.theme) hex css fonts;
        in {
          settings = {
            theme = "host-theme";
            font-family = [fonts.monospace.name fonts.emoji.name];
            font-size = fonts.sizes.terminal;
          };
          themes.host-theme = {
            background = hex.base00;
            foreground = hex.base05;
            cursor-color = hex.base05;
            selection-background = hex.base02;
            selection-foreground = hex.base05;
            palette = lib.imap0 (index: base: "${toString index}=${css."base0${base}"}") (
              lib.stringToCharacters "08BADEC538BADEC7"
            );
          };
        }))
      ];

      # Ghostty can report readiness before installing its SIGUSR2 handler, which systemd
      # rejects for Type=notify-reload, so the first D-Bus-activated window hangs.
      xdg.configFile."systemd/user/app-com.mitchellh.ghostty.service.d/notify.conf".text = ''
        [Service]
        Type=notify
        ExecReload=${pkgs.coreutils}/bin/kill -USR2 $MAINPID
      '';
    };
  };
}
