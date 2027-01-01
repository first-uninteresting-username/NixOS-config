# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "driftwm";
  ids = ["driftwm"];
  packages = {pkgs, ...}: {default = pkgs.callPackage ./_package.nix {};};
  state = {
    home.directories = [
      # Windows, views and bookmarks of the last session.
      ".local/state/driftwm"
      # Launcher usage and notification history. The tmpfiles rules below drop the rest.
      ".local/state/noctalia"
      # Paired phones.
      ".config/kdeconnect"
    ];
  };
  module = {
    screenshotBinding ? "<Shift>Print",
    # Bottom right of the 1504x1003 logical pixels of armin's screen
    pictureInPicturePosition ? [515 (-370)],
  }: {
    nixos = {
      lib,
      pkgs,
      packages,
      ...
    }: {
      services = {
        displayManager.sessionPackages = [packages.default];
        graphical-desktop.enable = true;
        gnome.gnome-keyring.enable = lib.mkDefault true;
      };
      security.polkit.enable = true;
      programs.xwayland.enable = true;

      environment.systemPackages = [
        packages.default
        pkgs.xwayland-satellite
      ];

      systemd = {
        packages = [packages.default];
        user.services.driftwm = {
          # A restart would close every app.
          restartIfChanged = false;
          # Keep the PATH that driftwm-session imports.
          enableDefaultPath = false;
        };
      };

      xdg.portal = {
        enable = true;
        # Joins the GNOME module, which sets this at the same priority.
        configPackages = lib.mkDefault [packages.default];
        extraPortals = [pkgs.xdg-desktop-portal-gtk];
        wlr = {
          enable = true;
          # Pick the screen or window to share in Noctalia.
          settings.screencast = {
            chooser_type = "dmenu";
            chooser_cmd = "${lib.getExe pkgs.noctalia} dmenu -p Share";
          };
        };
      };
    };
    home = {
      config,
      lib,
      pkgs,
      packages,
      inputs,
      ...
    }: let
      driftwm = packages.default;
      palette = config.lib.theme;
      colors = palette.css;
      # Schemes whose own blue is too muted for the focus ring and the bar.
      accents.gruvbox-dark = "#83a598";
      accent = accents.${palette.slug} or colors.base0D;
      hexecute = inputs.hexecute-gnome.packages.${pkgs.stdenv.hostPlatform.system}.default;
      kdeconnect = pkgs.kdePackages.kdeconnect-kde;

      settings = (pkgs.formats.toml {}).generate "driftwm-config.toml" (import ./_compositor.nix {
        inherit lib colors accent screenshotBinding pictureInPicturePosition;
        inherit (palette) cursor;
        background = import ./_dot-grid.nix {
          inherit lib pkgs driftwm;
          colors = palette.unit;
        };
        hexecute = "${hexecute}/bin/hexecute";
      });

      # GNOME starts graphical-session.target too, so tie these to the compositor instead.
      sessionService = {
        description,
        command,
        extra ? {},
      }: {
        Unit = {
          Description = description;
          PartOf = ["graphical-session.target"];
          After = ["driftwm.service"];
        };
        Service =
          {
            ExecStart = command;
            Restart = "on-failure";
          }
          // extra;
        Install.WantedBy = ["driftwm.service"];
      };
    in {
      programs.noctalia = {
        enable = true;
        customPalettes.host-theme.${palette.polarity} = import ./_noctalia-palette.nix {
          inherit colors accent;
        };
        settings = import ./_shell.nix {
          inherit pkgs;
          inherit (palette) polarity;
          font = palette.fonts.monospace.name;
          lockImage = palette.image;
        };
      };

      systemd.user = {
        services = {
          noctalia = sessionService {
            description = "Noctalia shell";
            command = lib.getExe config.programs.noctalia.package;
          };
          kdeconnect = sessionService {
            description = "KDE Connect";
            command = "${kdeconnect}/bin/kdeconnectd";
          };
        };
        # Nix owns the settings, and copied text should not outlive a boot.
        tmpfiles.rules = [
          "R! %S/noctalia/settings.toml"
          "R! %S/noctalia/clipboard"
        ];
      };

      # The package itself would also start in GNOME, where GSConnect uses the same port.
      xdg.desktopEntries.kdeconnect = {
        name = "KDE Connect";
        exec = "${kdeconnect}/bin/kdeconnect-app";
        icon = "${kdeconnect}/share/icons/hicolor/scalable/apps/kdeconnect.svg";
        categories = ["Network"];
        settings.NotShowIn = "GNOME;";
      };

      xdg.configFile."driftwm/config.toml".source = pkgs.runCommand "driftwm-config-checked.toml" {} ''
        export HOME=$TMPDIR XDG_RUNTIME_DIR=$TMPDIR
        ${lib.getExe driftwm} --check-config --config ${settings}
        cp ${settings} $out
      '';
    };
  };
  docs = ''
    Adds a [driftwm](https://github.com/malbiruk/driftwm) session to the login screen, next to the
    other desktops. driftwm puts windows on an endless canvas that you move with three fingers.
    [Noctalia](https://docs.noctalia.dev) draws the bar, dock, launcher, notifications and lock
    screen. The [keybinds](https://first-uninteresting-username.github.io/NixOS-config/keybinds/)
    follow the GNOME module where driftwm has an equivalent.

    Nix owns the settings of both programs, and the build checks both files. Changes in
    Noctalia's settings window last until the next boot. Launcher usage, notification history,
    canvas bookmarks and paired phones persist when preservation is enabled.

    `_plugins` holds three bar widgets: coding time from `~/.wakatime.cfg`, Claude usage from the
    Claude Code login, and the load average. The module packages driftwm itself, because nixpkgs
    has no package for it.

    The host arguments `screenshotBinding`, shared with the GNOME module, and
    `pictureInPicturePosition` adapt the session to a keyboard and a screen. The position is the
    middle of the video in logical pixels from the middle of the screen, with y up.

    KDE Connect runs only in this session. In GNOME, GSConnect uses the same port.
  '';
  imperativeSteps = ''
    Pair the phone in **KDE Connect** once. It does not share pairings with GSConnect.
  '';
}
