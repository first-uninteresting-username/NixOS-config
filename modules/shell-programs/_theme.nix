# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Colors for the terminal programs. The mappings come from Stylix (MIT, see
# modules/theme/LICENSE-stylix).
{
  config,
  lib,
  pkgs,
  ...
}: let
  palette = config.lib.theme;
  inherit (palette) css;
  syntaxTheme = pkgs.writeText "host-theme.tmTheme" (palette.render ./_theme.tmTheme.mustache);
  named = {
    red = css.base08;
    orange = css.base09;
    yellow = css.base0A;
    green = css.base0B;
    cyan = css.base0C;
    blue = css.base0D;
    magenta = css.base0E;
    brown = css.base0F;
  };
in {
  programs = lib.mkIf (config.lib ? theme) {
    bat = {
      themes.host-theme.src = syntaxTheme;
      config.theme = "host-theme";
    };

    broot.settings = {
      # The default configuration imports skins, which would override this one.
      imports = [];
      skin = with css; {
        default = "${base05} ${base00}";
        tree = "${base02} ${base00}";
        parent = "${base04} ${base00}";
        file = "${base05} ${base00}";
        directory = "${base0D} ${base00}";
        exe = "${base0B} ${base00}";
        link = "${base0C} ${base00}";
        pruning = "${base04} ${base00} Italic";
        perm__ = "${base04} ${base00}";
        perm_r = "${base0C} ${base00}";
        perm_w = "${base09}";
        perm_x = "${base0B} ${base00}";
        owner = "${base07} ${base00}";
        group = "${base0E} ${base00}";
        count = "${base09} ${base00}";
        dates = "${base0C} ${base00}";
        sparse = "${base0A} ${base00}";
        content_extract = "${base0C} ${base00}";
        content_match = "${base0B} ${base00}";
        device_id_major = "${base07} ${base00}";
        device_id_sep = "${base04} ${base00}";
        device_id_minor = "${base07} ${base00}";

        git_branch = "${base0E} ${base00}";
        git_insertions = "${base0B} ${base00}";
        git_deletions = "${base08} ${base00}";
        git_status_current = "${base05} ${base00}";
        git_status_modified = "${base0A} ${base00}";
        git_status_new = "${base0C} ${base00} Bold";
        git_status_ignored = "${base04} ${base00}";
        git_status_conflicted = "${base08} ${base00}";
        git_status_other = "${base08} ${base00}";

        selected_line = "none ${base02}";
        char_match = "${base0B} ${base00} Bold";
        file_error = "${base08} ${base00}";

        flag_label = "${base05} ${base00}";
        flag_value = "${base0D} ${base00} Bold";

        input = "${base05} ${base00}";

        status_error = "${base04} ${base01}";
        status_job = "${base0A} ${base01}";
        status_normal = "${base04} ${base01}";
        status_italic = "${base0D} ${base01} Italic";
        status_bold = "${base0E} ${base01} Bold";
        status_code = "${base09} ${base01}";
        status_ellipsis = "${base05} ${base01}";

        purpose_normal = "${base05} ${base02}";
        purpose_italic = "${base0A} ${base02} Italic";
        purpose_bold = "${base0A} ${base02} Bold";
        purpose_ellipsis = "${base05} ${base02}";

        scrollbar_track = "${base04} ${base00}";
        scrollbar_thumb = "${base03} ${base00}";

        help_paragraph = "${base05} ${base00}";
        help_bold = "${base0E} ${base00} Bold";
        help_italic = "${base08} ${base00} Italic";
        help_code = "${base05} ${base04}";
        help_headers = "${base0E} ${base00}";
        help_table_border = "${base04} ${base00}";

        preview_title = "${base05} ${base00}";
        preview = "${base05} ${base01}";
        preview_separator = "${base0E} ${base00}";
        preview_line_number = "${base05} ${base01}";
        preview_match = "none ${base0B}";

        hex_null = "${base04} ${base00}";
        hex_ascii_graphic = "${base03} ${base00}";
        hex_ascii_whitespace = "${base0A} ${base00}";
        hex_ascii_other = "${base0A} ${base00}";
        hex_non_ascii = "${base08} ${base00}";

        staging_area_title = "${base05} ${base00}";
        mode_command_mark = "${base04} ${base08} Bold";

        good_to_bad_0 = base0B;
        good_to_bad_1 = base0B;
        good_to_bad_2 = base0C;
        good_to_bad_3 = base0D;
        good_to_bad_4 = base0A;
        good_to_bad_5 = base0A;
        good_to_bad_6 = base09;
        good_to_bad_7 = base0F;
        good_to_bad_8 = base08;
        good_to_bad_9 = base08;
      };
    };

    btop = {
      settings.color_theme = "host-theme";
      themes.host-theme = with css; ''
        theme[main_bg]="${base00}"
        theme[main_fg]="${base05}"
        theme[title]="${base05}"
        theme[hi_fg]="${base0D}"
        theme[selected_bg]="${base03}"
        theme[selected_fg]="${base0D}"
        theme[inactive_fg]="${base04}"
        theme[graph_text]="${base06}"
        theme[meter_bg]="${base03}"
        theme[proc_misc]="${base06}"
        theme[cpu_box]="${base0E}"
        theme[mem_box]="${base0B}"
        theme[net_box]="${base0C}"
        theme[proc_box]="${base0D}"
        theme[div_line]="${base01}"
        theme[temp_start]="${base0B}"
        theme[temp_mid]="${base0A}"
        theme[temp_end]="${base08}"
        theme[cpu_start]="${base0B}"
        theme[cpu_mid]="${base0A}"
        theme[cpu_end]="${base08}"
        theme[free_start]="${base0A}"
        theme[free_mid]="${base0B}"
        theme[free_end]="${base0B}"
        theme[cached_start]="${base0C}"
        theme[cached_mid]="${base0C}"
        theme[cached_end]="${base0A}"
        theme[available_start]="${base08}"
        theme[available_mid]="${base0A}"
        theme[available_end]="${base0B}"
        theme[used_start]="${base0A}"
        theme[used_mid]="${base09}"
        theme[used_end]="${base08}"
        theme[download_start]="${base0B}"
        theme[download_mid]="${base0A}"
        theme[download_end]="${base08}"
        theme[upload_start]="${base0B}"
        theme[upload_mid]="${base0A}"
        theme[upload_end]="${base08}"
        theme[process_start]="${base0B}"
        theme[process_mid]="${base0A}"
        theme[process_end]="${base08}"
      '';
    };

    fzf.colors = with css; {
      "bg" = base00;
      "bg+" = base01;
      "fg" = base04;
      "fg+" = base06;
      "header" = base0D;
      "hl" = base0D;
      "hl+" = base0D;
      "info" = base0A;
      "marker" = base0C;
      "pointer" = base0C;
      "prompt" = base0A;
      "spinner" = base0C;
    };

    starship.settings = {
      palette = "base16";
      palettes.base16 =
        named
        // {
          # Starship calls magenta purple.
          purple = named.magenta;
          black = css.base00;
          white = css.base05;
          bright-black = css.base03;
          bright-red = named.red;
          bright-green = named.green;
          bright-yellow = named.yellow;
          bright-blue = named.blue;
          bright-purple = named.magenta;
          bright-cyan = named.cyan;
          bright-white = css.base07;
        };
    };

    yazi.theme =
      with css;
      with named;
      let
        mkFg = fg: {inherit fg;};
        mkBg = bg: {inherit bg;};
        mkBoth = fg: bg: {inherit fg bg;};
        mkSame = c: (mkBoth c c);
      in {
        mgr = {
          # Reusing bat themes, since it's suggested in the styling guide
          # https://yazi-rs.github.io/docs/configuration/theme#mgr
          syntect_theme = "${syntaxTheme}";

          cwd = mkFg cyan;
          find_keyword =
            mkFg green
            // {
              bold = true;
            };
          find_position = mkFg magenta;
          marker_selected = mkSame yellow;
          marker_copied = mkSame green;
          marker_cut = mkSame red;
          border_style = mkFg base04;

          count_copied = mkBoth base00 green;
          count_cut = mkBoth base00 red;
          count_selected = mkBoth base00 yellow;
        };

        indicator = rec {
          current =
            mkBg base02
            // {
              bold = true;
            };
          preview = current;
        };

        tabs = {
          active =
            mkBoth base00 blue
            // {
              bold = true;
            };
          inactive = mkBoth blue base01;
        };

        mode = {
          normal_main =
            mkBoth base00 blue
            // {
              bold = true;
            };
          normal_alt = mkBoth blue base00;
          select_main =
            mkBoth base00 green
            // {
              bold = true;
            };
          select_alt = mkBoth green base00;
          unset_main =
            mkBoth base00 brown
            // {
              bold = true;
            };
          unset_alt = mkBoth brown base00;
        };

        status = {
          progress_label = mkBoth base05 base00;
          progress_normal = mkBoth base05 base00;
          progress_error = mkBoth red base00;
          perm_type = mkFg blue;
          perm_read = mkFg yellow;
          perm_write = mkFg red;
          perm_exec = mkFg green;
          perm_sep = mkFg cyan;
        };

        pick = {
          border = mkFg blue;
          active = mkFg magenta;
          inactive = mkFg base05;
        };

        input = {
          border = mkFg blue;
          title = mkFg base05;
          value = mkFg base05;
          selected = mkBg base03;
        };

        completion = {
          border = mkFg blue;
          active = mkBoth magenta base03;
          inactive = mkFg base05;
        };

        tasks = {
          border = mkFg blue;
          title = mkFg base05;
          hovered = mkBoth base05 base03;
        };

        which = {
          mask = mkBg base02;
          cand = mkFg cyan;
          rest = mkFg brown;
          desc = mkFg base05;
          separator_style = mkFg base04;
        };

        help = {
          on = mkFg magenta;
          run = mkFg cyan;
          desc = mkFg base05;
          hovered = mkBoth base05 base03;
          footer = mkFg base05;
        };

        # https://github.com/sxyazi/yazi/blob/main/yazi-config/preset/theme.toml
        filetype.rules = let
          mkRule = mime: fg: {inherit mime fg;};
        in [
          (mkRule "image/*" cyan)
          (mkRule "video/*" yellow)
          (mkRule "audio/*" yellow)

          (mkRule "application/zip" magenta)
          (mkRule "application/gzip" magenta)
          (mkRule "application/tar" magenta)
          (mkRule "application/bzip" magenta)
          (mkRule "application/bzip2" magenta)
          (mkRule "application/7z-compressed" magenta)
          (mkRule "application/rar" magenta)
          (mkRule "application/xz" magenta)

          (mkRule "application/doc" green)
          (mkRule "application/pdf" green)
          (mkRule "application/rtf" green)
          (mkRule "application/vnd.*" green)

          # Use url rule for folders as folder mime types do not get checked until they are hovered
          {
            url = "*/";
            fg = blue;
            bold = true;
          }
          (mkRule "*" base05)
        ];

        icon = let
          mkIcon = text: fg: {inherit text fg;};
        in {
          dirs = let
            mkDirIcon = name: text: fg:
              mkIcon text fg // {inherit name;};
          in [
            (mkDirIcon ".config" "" orange)
            (mkDirIcon ".git" "" cyan)
            (mkDirIcon ".github" "" blue)
            (mkDirIcon ".npm" "" blue)
            (mkDirIcon "Desktop" "" cyan)
            (mkDirIcon "Development" "" cyan)
            (mkDirIcon "Documents" "" cyan)
            (mkDirIcon "Downloads" "" cyan)
            (mkDirIcon "Library" "" cyan)
            (mkDirIcon "Movies" "" cyan)
            (mkDirIcon "Music" "" cyan)
            (mkDirIcon "Pictures" "" cyan)
            (mkDirIcon "Public" "" cyan)
            (mkDirIcon "Videos" "" cyan)
          ];

          conds = let
            mkCondsIcon = cond: text: fg:
              mkIcon text fg // {"if" = cond;};
          in [
            # Special files
            (mkCondsIcon "orphan" "" base05)
            (mkCondsIcon "link" "" base04)
            (mkCondsIcon "block" "" yellow)
            (mkCondsIcon "char" "" yellow)
            (mkCondsIcon "fifo" "" yellow)
            (mkCondsIcon "sock" "" yellow)
            (mkCondsIcon "sticky" "" yellow)
            (mkCondsIcon "dummy" "" red)

            # Fallback
            (mkCondsIcon "dir" "" blue)
            (mkCondsIcon "exec" "" green)
            (mkCondsIcon "!dir" "" base05)
          ];
        };
      };
  };
}
