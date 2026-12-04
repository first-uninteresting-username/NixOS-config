# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "bootloader";
  ids = ["bootloader"];
  # Limine's installer creates new Secure Boot keys whenever this directory is missing, so
  # losing it on reboot leaves the enrolled keys unable to sign the next Limine build.
  state.nixos.directories = ["/var/lib/sbctl"];
  module = _: {
    nixos = _: {
      stylix.targets.limine.enable = true;

      boot.loader = {
        efi = {
          canTouchEfiVariables = true;
          efiSysMountPoint = "/boot";
        };

        limine = {
          enable = true;
          efiSupport = true;
          biosSupport = false;
          maxGenerations = 10;

          # I don't use secure boot on my PCs anyway, but it is nice to have it I guess
          secureBoot = {
            enable = true;
            autoGenerateKeys = true;
            autoEnrollKeys = {
              enable = true;
              extraArgs = [
                "--firmware-builtin"
              ];
            };
          };
        };
      };
    };
  };
}
