# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "GNOME";
  ids = ["GNOME" "terminal-emulator"];
  docs = ''
    Runs the GNOME desktop with GDM. The host also needs the `terminal-emulator` ID, and usually
    `wayland`, `theme`, and `home-manager`.

    Nix declares the settings, keybinds, and extensions through dconf. A declared setting changed
    in the GNOME settings returns to its declared value at the next activation; other settings
    keep the values chosen there. See the
    [keybinds](https://first-uninteresting-username.github.io/NixOS-config/keybinds/).

    The dock, tiling, clipboard history, blur, system monitor, and phone connection come from GNOME
    Shell extensions. Gradia takes screenshots on `screenshotBinding`, and its text recognition
    supports only English. Super + Space opens Hexecute, which starts programs from drawn gestures.
  '';
  state = {
    nixos.directories = [
      "/var/lib/gdm"
    ];
    home = {
      directories = [
        ".local/share/keyrings"
        ".local/share/nautilus"
        ".config/goa-1.0"
        ".cache/tracker3"
      ];
      files = [
        ".local/share/recently-used.xbel"
        ".config/hexecute/gestures.json"
      ];
    };
  };
  module = {
    screenshotBinding ? "<Shift>Print",
  }: {
    nixos = {
      config,
      lib,
      pkgs,
      ...
    }: {
      config = {
        programs = {
          ssh.startAgent = lib.mkForce false;
          dconf.enable = true;
          nautilus-open-any-terminal = {
            enable = true;
            terminal = "ghostty";
          };
        };

        services = {
          xserver = {
            enable = true;
            excludePackages = [pkgs.xterm];
          };
          desktopManager.gnome.enable = true;
          displayManager.gdm.enable = true;
          gnome = {
            sushi.enable = true;
            gnome-software.enable = false;
            gnome-initial-setup.enable = false;
            games.enable = false;
            core-developer-tools.enable = false;
          };
        };

        # The login screen and the desktop both use the theme that is built into GNOME Shell.
        nixpkgs.overlays = lib.mkIf (config.lib ? theme) [
          (_: prev: {
            gnome-shell = prev.gnome-shell.overrideAttrs (old: {
              patches = (old.patches or []) ++ [./_shell-theme/shell_remove_dark_mode.diff];
              postFixup =
                (old.postFixup or "")
                + ''
                  cp ${prev.callPackage ./_shell-theme {palette = config.lib.theme;}} \
                    $out/share/gnome-shell/gnome-shell-theme.gresource
                '';
            });
          })
        ];

        # The login screen reads its cursor and icons from a separate database.
        services.displayManager.generic.environment = lib.mkIf (config.lib ? theme) {
          XDG_DATA_DIRS = "${config.lib.theme.icons.package}/share:";
        };
        programs.dconf.profiles.gdm.databases = lib.mkIf (config.lib ? theme) [
          {
            lockAll = true;
            settings."org/gnome/desktop/interface" = {
              cursor-theme = config.lib.theme.cursor.name;
              cursor-size = lib.gvariant.mkInt32 config.lib.theme.cursor.size;
              icon-theme = config.lib.theme.icons.name;
            };
          }
        ];

        environment = {
          systemPackages = lib.optional (config.lib ? theme) config.lib.theme.cursor.package;
          gnome.excludePackages = with pkgs;
            [
              gnome-tour
              orca
              epiphany
              gnome-system-monitor
              gnome-tecla
              gnome-software
              gnome-console
              yelp
            ]
            ++ lib.optional (config.lib ? theme && config.lib.theme.image != null) gnome-backgrounds;
        };

        xdg.portal = {
          enable = true;
          extraPortals = [
            pkgs.xdg-desktop-portal-gnome
          ];
        };
      };
    };
    home = {
      config,
      pkgs,
      lib,
      packages,
      ...
    }: {
      home = {
        packages = with pkgs; [
          mission-center
          packages.gradia
          packages.hexecute-gnome
        ];

        # Hexecute throws errors without it
        activation.seedHexecuteGestures = lib.hm.dag.entryAfter ["writeBoundary"] ''
          gesturesFile="$HOME/.config/hexecute/gestures.json"; mkdir -p "$(dirname "$gesturesFile")"
          if [ ! -s "$gesturesFile" ]; then
            printf '[]\n' > "$gesturesFile"
          fi
        '';
      };

      programs = {
        gnome-shell = {
          enable = true;

          extensions = map (pkg: {package = pkg;}) (
            with pkgs.gnomeExtensions; [
              appindicator
              blur-my-shell
              clipboard-indicator
              just-perfection
              caffeine
              dash-to-dock
              gsconnect
              launch-new-instance
              logo-menu
              vitals
              hide-cursor
              tiling-shell
              packages.hackastats
            ]
          );
        };
      };

      dconf = {
        enable = true;
        settings = {
          "org/gnome/desktop/background" = lib.mkIf (config.lib ? theme && config.lib.theme.image != null) {
            picture-uri = "file://${config.lib.theme.image}";
            picture-uri-dark = "file://${config.lib.theme.image}";
            picture-options = "zoom";
          };
          "org/gnome/desktop/input-sources" = {
            current = 0;
            sources = [
              (lib.hm.gvariant.mkTuple [
                "xkb"
                "pl"
              ])
            ];
            xkb-options = ["caps:swapescape"];
          };
          "org/gnome/desktop/interface" = {
            clock-format = "24h";
            # The theme module follows the scheme instead.
            color-scheme = lib.mkDefault "prefer-dark";
            cursor-theme = "Bibata-Modern-Ice";
            enable-animations = true;
            enable-hot-corners = true;
            gtk-enable-primary-paste = false;
            gtk-key-theme = "Default";
            accent-color = "slate";
            show-battery-percentage = true;
          };
          "org/gnome/desktop/peripherals/keyboard" = {
            numlock-state = false;
          };
          "org/gnome/desktop/peripherals/mouse" = {
            natural-scroll = true;
            speed = 0.0;
          };
          "org/gnome/desktop/peripherals/touchpad" = {
            two-finger-scrolling-enabled = true;
            tap-to-click = true;
          };
          "org/gnome/desktop/privacy" = {
            report-technical-problems = true;
          };
          "org/gnome/desktop/wm/preferences" = {
            button-layout = "appmenu:minimize,maximize,close";
            resize-with-right-button = true;
            focus-mode = "click";
            auto-raise = false;
          };
          "org/gnome/desktop/wm/keybindings" = {
            switch-applications = ["<Super>Tab"];
            switch-applications-backward = ["<Shift><Super>Tab"];
            switch-windows = [];
            switch-windows-backward = [];
            switch-to-workspace-1 = ["<Super>1"];
            switch-to-workspace-2 = ["<Super>2"];
            switch-to-workspace-3 = ["<Super>3"];
            switch-to-workspace-4 = ["<Super>4"];
            move-to-workspace-1 = ["<Super><Shift>1"];
            move-to-workspace-2 = ["<Super><Shift>2"];
            move-to-workspace-3 = ["<Super><Shift>3"];
            move-to-workspace-4 = ["<Super><Shift>4"];
            show-desktop = ["<Super>d"];
            close = ["<Super>q"];
            switch-input-source = [];
            switch-input-source-backward = [];
            activate-window-menu = ["<Alt><Super>space"];
            minimize = ["<Super>g"];
            maximize = ["<Super>f"];
            move-to-workspace-left = [];
            move-to-workspace-right = [];
            move-to-monitor-left = [];
            move-to-monitor-right = [];
            move-to-monitor-up = [];
            move-to-monitor-down = [];
          };
          "org/gnome/login-screen" = {
            enable-fingerprint-authentication = true;
            enable-smartcard-authentication = false;
          };
          "org/gnome/mutter" = {
            edge-tiling = false;
            overlay-key = "Super_L";
            experimental-features = ["scale-monitor-framebuffer"];
          };
          "org/gnome/mutter/keybindings" = {
            toggle-tiled-left = [];
            toggle-tiled-right = [];
          };
          "org/gnome/mutter/wayland/keybindings" = {
            restore-shortcuts = [];
          };
          "org/gnome/nautilus/preferences" = {
            default-folder-viewer = "icon-view";
            migrated-gtk-settings = true;
            search-filter-time-type = "last_modified";
            show-create-link = true;
          };
          "org/gnome/shell" = {
            favorite-apps = [
              "firefox.desktop"
              "com.mitchellh.ghostty.desktop"
              "org.gnome.Nautilus.desktop"
              "app.liten.Gram.desktop"
            ];
          };
          "org/gnome/shell/extensions/Logo-menu" = {
            hide-forcequit = true;
            menu-button-icon-image = 23;
            menu-button-icon-size = 20;
            menu-button-system-monitor = lib.getExe pkgs.mission-center;
            menu-button-terminal = "${lib.getExe pkgs.ghostty} +new-window";
            show-activities-button = true;
            show-gamemode = true;
            show-lockscreen = true;
            show-power-option = false;
            show-power-options = true;
            symbolic-icon = true;
            use-custom-icon = false;
            hide-softwarecentre = false;
          };
          # Keep blur when power-profiles-daemon is in power-saver mode
          "org/gnome/shell/extensions/blur-my-shell" = {
            power-saver = false;
          };
          "org/gnome/shell/extensions/blur-my-shell/appfolder" = {
            brightness = 0.6;
            sigma = 30;
          };
          "org/gnome/shell/extensions/blur-my-shell/dash-to-dock" = {
            blur = true;
            brightness = 0.6;
            sigma = 30;
            static-blur = true;
            style-dash-to-dock = 0;
          };
          "org/gnome/shell/extensions/blur-my-shell/panel" = {
            brightness = 0.6;
            sigma = 30;
          };
          # Popup blur paints a square box behind rounded menus
          "org/gnome/shell/extensions/blur-my-shell/popup" = {
            blur = false;
          };
          "org/gnome/shell/extensions/blur-my-shell/window-list" = {
            brightness = 0.6;
            sigma = 30;
          };
          "org/gnome/shell/extensions/caffeine" = {
            indicator-position-max = 2;
          };
          "org/gnome/shell/extensions/clipboard-indicator" = {
            history-size = 200;
            toggle-menu = ["<Super>b"];
          };
          "org/gnome/shell/extensions/hackastats" = {
            position = 0;
          };
          "org/gnome/shell/extensions/vitals" = {
            position-in-panel = 0;
          };
          "org/gnome/shell/extensions/dash-to-dock" = {
            background-opacity = 0.8;
            click-action = "launch";
            custom-background-color = false;
            dash-max-icon-size = 48;
            dock-fixed = false;
            dock-position = "BOTTOM";
            height-fraction = 0.9;
            hot-keys = false;
            intellihide-mode = "ALL_WINDOWS";
            middle-click-action = "launch";
            preferred-monitor = -2;
            preferred-monitor-by-connector = "DP-2";
            scroll-action = "switch-workspace";
            shift-click-action = "minimize";
            shift-middle-click-action = "launch";
          };
          "org/gnome/shell/extensions/gsconnect" = {
            enabled = true;
            missing-openssl = false;
          };
          "org/gnome/shell/extensions/tilingshell" = {
            outer-gaps = lib.hm.gvariant.mkUint32 0;
          };
          "org/gnome/shell/weather" = {
            automatic-location = true;
            locations = [];
          };
          "org/gnome/shell/world-clocks" = {
            locations = [];
          };
          "org/gnome/system/location" = {
            enabled = true;
          };
          "org/gnome/tweaks" = {
            show-extensions-notice = false;
          };
          "org/gtk/gtk4/settings/file-chooser" = {
            show-hidden = true;
            sort-directories-first = true;
          };
          "org/gtk/settings/file-chooser" = {
            clock-format = "24h";
            date-format = "regular";
            location-mode = "path-bar";
            show-hidden = true;
            show-size-column = true;
            show-type-column = true;
            sort-column = "name";
            sort-directories-first = true;
            sort-order = "ascending";
            type-format = "category";
          };
          "org/gnome/shell/keybindings" = {
            screenshot = [];
            show-screenshot-ui = [];
            # Free <Super>1-4 for switch-to-workspace-N instead of launching dock apps
            switch-to-application-1 = [];
            switch-to-application-2 = [];
            switch-to-application-3 = [];
            switch-to-application-4 = [];
          };
          # Twice-yearly "donate to GNOME" notification
          "org/gnome/settings-daemon/plugins/housekeeping" = {
            donation-reminder-enabled = false;
          };
          "org/gnome/settings-daemon/plugins/media-keys" = {
            screensaver = ["<Super>p"];
          };
          "org/gnome/shell/extensions/just-perfection" = {
            support-notifier-type = 0;
          };
          "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/terminal" = {
            binding = "<Super>Return";
            command = "${lib.getExe pkgs.ghostty} +new-window";
            name = "Terminal";
          };
          "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/files" = {
            binding = "<Super>e";
            command = "xdg-open .";
            name = "File Manager";
          };
          "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/gradia" = {
            binding = screenshotBinding;
            command = "${lib.getExe packages.gradia} --screenshot=INTERACTIVE";
            name = "Screenshot";
          };
          "org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/hexecute" = {
            binding = "<Super>Space";
            command = "${packages.hexecute-gnome}/bin/hexecute";
            name = "Hexecute";
          };
          "org/gnome/settings-daemon/plugins/media-keys" = {
            custom-keybindings = [
              "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/terminal/"
              "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/files/"
              "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/gradia/"
              "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/hexecute/"
            ];
          };
        };
      };
    };
  };
  packages = {
    inputs,
    pkgs,
    system,
    ...
  }: {
    # Nixpkgs ships every Tesseract language (1 GiB), but its Gradia looks for them at a Flatpak path
    # and finds none. Ship English only and point Gradia at it.
    gradia = let
      tesseract = pkgs.tesseract.override {enableLanguages = ["eng"];};
      python3Packages = pkgs.python3Packages.overrideScope (_: previous: {
        # Its tests need other languages.
        pytesseract =
          (previous.pytesseract.override {inherit tesseract;}).overridePythonAttrs
          {doCheck = false;};
      });
    in
      (pkgs.gradia.override {inherit python3Packages tesseract;}).overrideAttrs (previous: {
        postPatch =
          previous.postPatch
          + ''
            substituteInPlace meson.build \
              --replace-fail /app/share/tessdata ${tesseract}/share/tessdata
          '';
      });
    hackastats = inputs.hackastats.packages.${system}.default;
    hexecute-gnome = inputs.hexecute-gnome.packages.${system}.default;
  };
}
