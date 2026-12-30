# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "fish";
  ids = ["fish"];
  state = {
    home.directories = [
      ".local/share/fish"
      ".cache/fish"
    ];
  };
  module = _: {
    nixos = {
      pkgs,
      userName,
      ...
    }: {
      config = {
        users.users.${userName}.shell = pkgs.fish;
        programs.fish.enable = true;
      };
    };
    home = {
      config,
      lib,
      pkgs,
      inputs,
      ...
    }: {
      programs = {
        fish = {
          enable = true;
          functions = {
            copyfile = ''
              wl-copy < $argv[1]
            '';
            copypath = ''
              printf %s $PWD | wl-copy
            '';
            starship_transient_prompt_func = ''
              starship module character
            '';
          };
          interactiveShellInit = lib.mkMerge [
            ''
              set -g fish_greeting
            ''
            # Terminals without their own theme, such as the console and SSH clients, get the
            # palette through escape sequences. tmux and Zellij already pass it through.
            (lib.mkIf (config.lib ? theme) (let
              palette = config.lib.theme;
              script = pkgs.writeText "base16-${palette.slug}.fish" (
                palette.render "${inputs.base16-fish}/templates/default.mustache"
              );
            in ''
              source ${script}
              if test -z "$TMUX" && test -z "$ZELLIJ"
                base16-${palette.slug}
              end
            ''))
          ];
        };

        starship = {
          enableTransience = true;
          settings = {
            add_newline = false;
            character = {
              success_symbol = "[❯](bold green)";
              error_symbol = "[❯](bold red)";
            };
          };
        };
      };
    };
  };
}
