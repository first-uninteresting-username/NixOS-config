# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "interpreter-free-boot";
  ids = ["interpreter-free-boot"];
  docs = ''
    Boots and activates the system without Bash or Perl activation scripts.
    The Rust `nixos-init` replaces the stage-2 activation script, an overlay mounts `/etc`,
    and userborn creates users and groups instead of `update-users-groups.pl`.
    Sops-nix decrypts secrets from systemd units instead of activation scripts.
    Custom `system.activationScripts` entries have no effect on hosts that select this module.
  '';
  state = {
    nixos.directories = ["/var/lib/userborn"];
  };
  module = _: {
    nixos = _: {
      system = {
        nixos-init.enable = true;
        etc.overlay.enable = true;
      };

      services.userborn = {
        enable = true;
        # Keep id allocations on persistent storage when / is a tmpfs.
        passwordFilesLocation = "/var/lib/nixos";
      };
    };
  };
  checks = {
    self,
    inputs,
    lib,
    pkgs,
    system,
    ...
  }:
    lib.optionalAttrs (system == "x86_64-linux") {
      boot = import ./_checks/boot.nix {inherit self inputs lib pkgs;};
    };
}
