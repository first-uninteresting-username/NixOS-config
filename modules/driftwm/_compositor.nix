# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# ~/.config/driftwm/config.toml. Everything left out keeps driftwm's default.
{
  lib,
  colors,
  cursor,
  accent,
  background,
  hexecute,
  screenshotBinding,
  pictureInPicturePosition,
}: let
  inherit (lib) concatMapAttrs genAttrs listToAttrs nameValuePair;

  # Each direction on its arrow key and its Vim key.
  directions = {
    left = ["left" "h"];
    down = ["down" "j"];
    up = ["up" "k"];
    right = ["right" "l"];
  };
  directional = modifiers: action:
    concatMapAttrs
    (direction: keys: genAttrs (map (key: "${modifiers}+${key}") keys) (_: "${action} ${direction}"))
    directions;
  numbered = modifiers: action:
    listToAttrs (map (n: nameValuePair "${modifiers}+${n}" "${action} ${n}") ["1" "2" "3" "4"]);

  # GNOME writes "<Shift>Print" where driftwm writes "shift+Print".
  screenshotKey =
    lib.replaceStrings
    ["<Shift>" "<Control>" "<Ctrl>" "<Alt>" "<Super>"]
    ["shift+" "ctrl+" "ctrl+" "alt+" "mod+"]
    screenshotBinding;
in {
  input = {
    keyboard = {
      layout = "pl";
      options = "caps:swapescape";
      num_lock = false;
    };
    mouse = {
      accel_profile = "adaptive";
      natural_scroll = true;
    };
  };

  cursor = {
    theme = cursor.name;
    inherit (cursor) size;
  };

  decorations = {
    bg_color = colors.base01;
    fg_color = colors.base05;
    corner_radius = 16;
    border_width = 2;
    border_color = colors.base02;
    border_color_focused = accent;
  };

  background = {
    type = "shader";
    path = "${background}";
    cache_shader = true;
  };

  keybindings =
    directional "mod" "focus-nearest"
    // directional "mod+shift" "move-to-snap"
    // directional "mod+ctrl" "resize-to-snap"
    // directional "mod+ctrl+shift" "pan-viewport"
    // numbered "mod" "go-to-bookmark"
    // numbered "mod+shift" "move-to-bookmark"
    // numbered "mod+ctrl" "set-bookmark"
    // {
      # Programs
      "mod+return" = "exec ghostty +new-window";
      "mod+e" = "exec xdg-open .";
      "mod+space" = "spawn noctalia msg panel-toggle launcher";
      "mod+shift+space" = "exec ${hexecute}";
      "mod+b" = "spawn noctalia msg panel-toggle clipboard";
      "mod+s" = "spawn noctalia msg panel-toggle control-center";
      "mod+escape" = "spawn noctalia msg panel-toggle session";
      "mod+p" = "spawn noctalia msg session lock";
      ${screenshotKey} = "spawn noctalia msg screenshot-region --annotate";
      "Print" = "none";
      "ctrl+Print" = "none";

      # Windows
      "mod+f" = "maximize-window-snapped";
      "mod+shift+f" = "toggle-fullscreen";
      "mod+g" = "suspend-window";
      "mod+shift+g" = "fill-window";
      "mod+tab" = "cycle-windows forward";
      "mod+shift+tab" = "cycle-windows backward";
      "alt+tab" = "none";
      "alt+shift+tab" = "none";
      "mod+alt+up" = "none";
      "mod+alt+down" = "none";
      "mod+alt+left" = "none";
      "mod+alt+right" = "none";

      # View. Mod alone runs when it is tapped.
      "mod" = "zoom-to-fit";
      "mod+d" = "home-toggle";

      # Through Noctalia, which shows its popup
      "XF86AudioRaiseVolume" = "spawn-locked noctalia msg volume-up";
      "XF86AudioLowerVolume" = "spawn-locked noctalia msg volume-down";
      "XF86AudioMute" = "spawn-locked noctalia msg volume-mute";
      "XF86MonBrightnessUp" = "spawn-locked noctalia msg brightness-up";
      "XF86MonBrightnessDown" = "spawn-locked noctalia msg brightness-down";
      "XF86AudioPlay" = "spawn-locked noctalia msg media toggle";
      "XF86AudioPause" = "spawn-locked noctalia msg media toggle";
      "XF86AudioNext" = "spawn-locked noctalia msg media next";
      "XF86AudioPrev" = "spawn-locked noctalia msg media previous";
      "XF86AudioStop" = "spawn-locked noctalia msg media stop";
    };

  # GNOME moves and resizes with Super, so Alt takes over moving the view.
  mouse.on-window = {
    "mod+left" = "move-window";
    "mod+shift+left" = "move-snapped-windows";
    "mod+right" = "resize-window-snapped";
    "mod+shift+right" = "resize-window";
    "alt+left" = "pan-viewport";
    "alt+shift+left" = "none";
    "alt+right" = "none";
    "alt+shift+right" = "none";
  };

  outputs = let
    hot_corners.top_left = "zoom-to-fit";
  in [
    {
      name = "eDP-1";
      scale = 1.5;
      inherit hot_corners;
    }
    {
      name = "*";
      inherit hot_corners;
    }
  ];

  window_rules = [
    {
      title = "Picture-in-Picture";
      pinned_to_screen = true;
      position = pictureInPicturePosition;
      size = [450 254];
      preserve_aspect_ratio = true;
    }
    {
      # A transparent overlay that asks for 1920x1080 on every screen
      app_id = "hexecute";
      fullscreen = true;
      decoration = "none";
      restore_windows = false;
    }
  ];
}
