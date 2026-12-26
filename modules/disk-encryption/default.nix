# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}: [
  (mkModule {
    name = "disk-encryption";
    ids = ["disk-encryption"];
    module = _: {
      nixos = {
        lib,
        packages,
        ...
      }: {
        environment.systemPackages = [packages.default];

        # The same generation boots before and after conversion. `nofail` lets boot continue when
        # the partition is not LUKS yet, and the label then names the plain Btrfs filesystem.
        # Once converted, only the unlocked mapping carries the label.
        boot.initrd.luks.devices.cryptroot = {
          device = "/dev/disk/by-partlabel/disk-main-root";
          allowDiscards = true;
          bypassWorkqueues = true;
          crypttabExtraOpts = ["nofail"];
        };

        fileSystems = lib.genAttrs ["/nix" "/persist"] (_: {
          device = lib.mkForce "/dev/disk/by-label/nixos";
          # Wait for the passphrase however long it takes.
          options = ["x-systemd.device-timeout=infinity"];
        });
      };
    };
    packages = {
      lib,
      pkgs,
      ...
    }: {
      default = pkgs.writeShellApplication {
        name = "encrypt-disk";
        runtimeInputs = [pkgs.btrfs-progs pkgs.coreutils pkgs.cryptsetup pkgs.gnugrep pkgs.util-linux];
        text = builtins.readFile ./_encrypt-disk.sh;
        meta = {
          description = "Encrypt an existing Btrfs partition in place with LUKS2";
          platforms = lib.platforms.linux;
        };
      };
    };
    checks = {
      self,
      lib,
      pkgs,
      packages,
      system,
      ...
    }:
      lib.optionalAttrs (system == "x86_64-linux") {
        convert = import ./_checks/convert.nix {
          inherit self pkgs;
          encryptDisk = packages.default;
        };
      };
    docs = ''
      Unlocks the main disk with one passphrase at boot. The configuration boots both before and
      after the disk is encrypted, so selecting this module is safe at any time; the disk stays
      unencrypted until you run `encrypt-disk` from an installation ISO.

      The passphrase unlocks LUKS2 on the partition `disk-main-root`. The boot partition stays
      unencrypted. Add the `disk-unlock-login` ID after the conversion to skip the login screen.
    '';
    imperativeSteps = ''
      A fresh install formats the disk encrypted, because the host's disko layout declares LUKS.
      Write the passphrase to a file on the source machine and pass
      it to nixos-anywhere with `--disk-encryption-keys /tmp/disk.key <file>`. Installing erases
      the disk.

      An existing installation keeps its data with a one-time conversion instead. Back up first: an in-place conversion
      rewrites every block, and a failing disk or a damaged filesystem can lose data.

      1. Rebuild with this module selected and reboot once.
      2. If Secure Boot is on, turn it off in the firmware settings, because the ISO is not signed.
          Boot an installation ISO, connect the charger and the network, and run:

          ```bash
          sudo nix run github:first-uninteresting-username/NixOS-config#disk-encryption
          ```

      3. Type `ENCRYPT` to confirm, then enter the passphrase. Use your login
          password, so that the keyring opens with it too.
      4. Reboot into the installed system and enter the passphrase. Turn Secure Boot on again if
          you turned it off.

      The conversion survives an interruption: run the same command again to resume it.
      Save a header backup outside this disk afterwards; a damaged header makes the data
      unrecoverable:

      ```bash
      run0 cryptsetup luksHeaderBackup /dev/disk/by-partlabel/disk-main-root \
        --header-backup-file /path/on/another/disk/header.img
      ```
    '';
  })
  (mkModule {
    name = "disk-unlock-login";
    ids = ["disk-unlock-login"];
    module = _: {
      nixos = {
        config,
        userName,
        ...
      }: {
        # GDM's autologin PAM stack reads the passphrase that systemd-cryptsetup cached in the
        # kernel keyring and opens the GNOME keyring with it.
        services.displayManager.autoLogin = {
          enable = true;
          user = userName;
        };
        assertions = [
          {
            assertion = config.boot.initrd.luks.devices ? cryptroot;
            message = "disk-unlock-login signs in without a password, so it needs disk-encryption";
          }
        ];
      };
    };
    docs = ''
      Signs in to GNOME right after the disk passphrase, so a boot asks for one password. The
      lock screen still asks for the login password. When the passphrase equals the login
      password, it also opens the GNOME keyring.

      Select this only after `encrypt-disk` has finished. On an unencrypted disk it would sign
      in without asking for any password.
    '';
  })
]
