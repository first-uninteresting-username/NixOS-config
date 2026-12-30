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
  docs = ''
    Limine starts the system. Its installer creates Secure Boot keys once, in the preserved
    `/var/lib/sbctl`, and signs Limine with them on every rebuild. Nothing enrolls the keys
    automatically, so Secure Boot stays off until you complete the imperative steps.

    The boot menu also offers Memtest86+, which tests the memory without starting NixOS.
  '';
  imperativeSteps = ''
    On hosts with the `eac` module, follow its steps instead, which also enroll the CachyOS CA.

    To turn on Secure Boot, first rebuild, reboot, and rebuild again: the second rebuild creates
    the keys in the preserved directory. Check that `/persist/var/lib/sbctl/keys` exists.
    Then clear the Secure Boot keys in the firmware settings (Setup Mode) and enroll:

    ```bash
    run0 sbctl enroll-keys --microsoft
    run0 sbctl verify
    ```

    Turn on Secure Boot in the firmware settings afterwards. Keep `--microsoft`, because
    graphics cards and other devices can carry firmware signed by Microsoft. Do not add
    `--firmware-builtin`: on some Gigabyte and ASUS boards it enrolls duplicate entries, and
    the firmware then refuses to boot with a Secure Boot violation.
  '';
  module = _: {
    nixos = {
      config,
      lib,
      pkgs,
      ...
    }: {
      environment.systemPackages = [pkgs.sbctl];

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

          style = lib.mkIf (config.lib ? theme) (let
            inherit (config.lib.theme) hex image;
            colors = names: lib.concatMapStringsSep ";" (base: hex."base0${base}") (lib.stringToCharacters names);
          in {
            backdrop = hex.base00;
            graphicalTerminal = {
              palette = colors "58BADEC0";
              brightPalette = colors "08BADEC5";
              background = hex.base00;
              foreground = hex.base05;
              brightBackground = hex.base05;
              brightForeground = hex.base0A;
            };
            wallpapers = lib.optional (image != null) image;
            wallpaperStyle = "stretched";
          });

          # The installer signs this copy together with Limine, so it also starts with Secure Boot.
          additionalFiles."efi/memtest86plus/memtest86plus.efi" = pkgs.memtest86plus.efi;
          extraEntries = ''
            /Memtest86+
              comment: Test the memory for errors
              protocol: efi_chainload
              path: boot():/efi/memtest86plus/memtest86plus.efi
          '';

          secureBoot = {
            enable = true;
            autoGenerateKeys = true;
          };
        };
      };
    };
  };
}
