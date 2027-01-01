# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# ~/.config/noctalia/config.toml.
{
  pkgs,
  font,
  lockImage,
  polarity,
}: let
  author = "first-uninteresting-username";
  opacity = 0.85;
in {
  theme = {
    source = "custom";
    custom_palette = "host-theme";
    mode = polarity;
  };
  shell = {
    font_family = font;
    setup_wizard_enabled = false;
    polkit_agent = true;
    # Apps outlive a restart of the shell.
    launch_apps_as_systemd_services = true;
    clipboard_history_max_entries = 200;
    panel.transparency_mode = "soft";
    session.actions = [
      {action = "lock";}
      {
        action = "logout";
        # Noctalia would end the login session under driftwm instead of asking it to quit.
        command = "driftwm msg action quit";
      }
      {action = "lock_and_suspend";}
      {action = "reboot";}
      {action = "shutdown";}
    ];
  };

  # driftwm draws the canvas. A wallpaper would cover it.
  wallpaper.enabled = false;
  lockscreen = {
    wallpaper = "${lockImage}";
    fingerprint = true;
  };

  idle = {
    behavior_order = ["lock" "screen-off" "suspend"];
    behavior = {
      lock = {
        enabled = true;
        timeout = 300;
        action = "lock";
      };
      screen-off = {
        enabled = true;
        timeout = 330;
        action = "screen_off";
      };
      suspend = {
        enabled = true;
        timeout = 900;
        action = "lock_and_suspend";
      };
    };
  };

  location.auto_locate = true;
  weather = {
    enabled = true;
    unit = "metric";
  };

  notification = {
    position = "top_center";
    background_opacity = opacity;
  };
  osd = {
    position = "bottom_center";
    background_opacity = opacity;
  };

  dock = {
    enabled = true;
    position = "bottom";
    icon_size = 48;
    auto_hide = true;
    reserve_space = false;
    background_opacity = opacity;
    pinned = [
      "firefox"
      "com.mitchellh.ghostty"
      "org.gnome.Nautilus"
      "app.liten.Gram"
    ];
  };

  bar.main = {
    position = "top";
    margin_ends = 0;
    margin_edge = 0;
    radius = 0;
    # The bar touches the windows below it, so a shadow would darken their top edge.
    shadow = false;
    background_opacity = opacity;
    start = ["launcher" "workspaces" "memory" "load" "download" "hackastats"];
    widget_spacing = 12;
    center = ["clock"];
    end = ["tray" "clipboard" "claude-pace" "caffeine" "group:system"];
    capsule_group = [
      {
        # Shows the battery and reveals the rest on hover.
        id = "system";
        members = ["battery" "network" "bluetooth" "volume" "control-center"];
        accordion = true;
        accordion_direction = "start";
      }
    ];
  };

  widget = {
    launcher.custom_image = "${pkgs.nixos-icons}/share/icons/hicolor/scalable/apps/nix-snowflake.svg";
    memory = {
      type = "sysmon";
      stat = "ram_used";
      visualization = "none";
    };
    load.type = "${author}/load-average:bar";
    download = {
      type = "sysmon";
      stat = "net_rx";
      visualization = "none";
    };
    hackastats.type = "${author}/hackastats:bar";
    clock.format = "{:%b %-d %H:%M}";
    claude-pace.type = "${author}/claude-pace:bar";
    network.show_label = false;
    bluetooth.show_label = false;
    volume.show_label = false;
  };

  plugins = {
    enabled = map (name: "${author}/${name}") ["claude-pace" "hackastats" "load-average"];
    auto_update = "none";
    # Replaces the default list, so Noctalia downloads no plugins.
    source = [
      {
        name = "nixos-config";
        kind = "path";
        location = "${./_plugins}";
        enabled = true;
      }
    ];
  };
}
