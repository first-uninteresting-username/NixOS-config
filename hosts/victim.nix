# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{
  name = "victim";
  role = "nixos";
  system = "x86_64-linux";
  ids = ["chrony" "encrypted-dns" "GNOME" "IDE" "agents" "reverse-engineering" "audio" "bootloader" "bootvine" "browser" "btrfs-scrub" "desktop-password" "disk-encryption" "driftwm" "eac" "fwupd" "gaming" "git" "home-manager" "hex" "hocket" "host-victim" "hostname" "ide-proper" "input" "interpreter-free-boot" "key-chatter" "languages" "llama-cpp" "locale" "lookout" "moonlight" "networking-desktop" "nix" "ntfy" "power" "preservation" "printing" "process-of-elimination" "programs-desktop" "orchard-cli" "forgejo-cli" "remmina" "router" "scrobbler" "secrets" "shell" "fish" "hack" "r-sent" "slick" "smart" "solaar" "ssh" "stremio" "theme" "sudo" "syncthing" "tailnet" "terminal-emulator" "tty" "update" "user" "virtualization-desktop" "wayland" "windows-vm" "xdg"];
  args = {
    userName = "nixi";
    userEnable = true;
    secretsEnable = true;
    preservationEnable = true;
    screenshotBinding = "<Shift>Page_Up";
    pictureInPicturePosition = [1043 (-588)];
    theme = {
      enable = true;
      base16Scheme = "gruvbox-dark";
      image = {
        enable = true;
        width = "2560";
        height = "1440";
        path = ../modules/theme/_wallpapers/black-hole.svg.nix;
      };
    };
  };
}
