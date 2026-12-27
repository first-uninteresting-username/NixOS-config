# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{
  name = "armin";
  role = "nixos";
  system = "x86_64-linux";
  ids = ["automatic-timezone" "captive-browser" "chrony" "encrypted-dns" "GNOME" "IDE" "agents" "reverse-engineering" "audio" "bootloader" "bootvine" "browser" "btrfs-scrub" "desktop-password" "disk-encryption" "driftwm" "fwupd" "gaming" "git" "home-manager" "hex" "hocket" "host-armin" "hostname" "ide-proper" "input" "interpreter-free-boot" "languages" "llama-cpp" "locale" "lookout" "moonlight" "networking-desktop" "nix" "ntfy" "power" "preservation" "printing" "process-of-elimination" "programs-desktop" "orchard-cli" "forgejo-cli" "remmina" "scrobbler" "secrets" "shell" "fish" "hack" "r-sent" "slick" "smart" "ssh" "stremio" "stylix" "sudo" "syncthing" "tailnet" "terminal-emulator" "tty" "update" "user" "virtualization-desktop" "wayland" "xdg"];
  args = {
    userName = "nixi";
    captivePortalInterface = "wlp1s0";
    userEnable = true;
    secretsEnable = true;
    preservationEnable = true;
    theme = {
      enable = true;
      base16Scheme = "gruvbox-dark";
      image = {
        enable = true;
        width = "2256";
        height = "1504";
        path = ../modules/stylix/_wallpapers/black-hole.svg.nix;
      };
    };
  };
}
