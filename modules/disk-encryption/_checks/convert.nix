# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# One configuration boots from a plain Btrfs partition, converts it in place, and then boots
# from the encrypted partition after the passphrase, with the data intact.
{
  self,
  pkgs,
  encryptDisk,
  ...
}:
pkgs.testers.runNixOSTest {
  name = "disk-encryption-convert";

  nodes.machine = {lib, ...}: {
    imports = [self.nixosModules.disk-encryption];
    # The exported module embeds the default Home Manager user.
    home-manager.users.user.home.stateVersion = "26.11";
    users.users.user.isNormalUser = true;
    environment.systemPackages = [encryptDisk pkgs.btrfs-progs];

    boot.initrd = {
      availableKernelModules = ["btrfs"];
      supportedFilesystems = ["btrfs"];
      # The VM framework drops the LUKS devices of the real host; keep the module's own.
      luks.devices = lib.mkVMOverride {
        cryptroot = {
          device = "/dev/disk/by-partlabel/disk-main-root";
          allowDiscards = true;
          bypassWorkqueues = true;
          crypttabExtraOpts = ["nofail"];
        };
      };
    };

    virtualisation = {
      memorySize = 2048;
      # Root on tmpfs, as on the hosts. The framework's own root disk is also labeled nixos.
      diskImage = null;
      emptyDiskImages = [1024];
      fileSystems = {
        "/persist" = {
          device = "/dev/disk/by-label/nixos";
          fsType = "btrfs";
          neededForBoot = true;
        };
      };
    };
  };

  testScript = ''
    import os
    import subprocess

    # Partition the second disk before the first boot, because the initrd already mounts it.
    os.makedirs(machine.state_dir, exist_ok=True)
    raw = f"{machine.state_dir}/persist.raw"
    subprocess.run(["truncate", "-s", "1G", raw], check=True)
    subprocess.run(
        ["${pkgs.gptfdisk}/bin/sgdisk", "-n", "1:2048:0", "-c", "1:disk-main-root", raw], check=True
    )
    subprocess.run(["truncate", "-s", "1022M", f"{raw}.fs"], check=True)
    subprocess.run(["${pkgs.btrfs-progs}/bin/mkfs.btrfs", "-q", "-L", "nixos", f"{raw}.fs"], check=True)
    subprocess.run(
        ["dd", f"if={raw}.fs", f"of={raw}", "bs=1M", "seek=1", "conv=notrunc,sparse"], check=True
    )
    subprocess.run(
        ["${pkgs.qemu_test}/bin/qemu-img", "convert", "-f", "raw", "-O", "qcow2", raw,
         f"{machine.state_dir}/empty0.qcow2"],
        check=True,
    )

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")

    with subtest("The unencrypted disk still boots"):
        source = machine.succeed("findmnt -n -o SOURCE /persist").strip()
        assert source.startswith("/dev/vd"), source
        machine.succeed("dd if=/dev/urandom of=/persist/data bs=1M count=200 status=none")
        checksum = machine.succeed("sha256sum /persist/data").split()[0]

    with subtest("A mounted disk is refused"):
        machine.fail("encrypt-disk")

    with subtest("The conversion keeps the data and the size"):
        size = machine.succeed("btrfs filesystem show --raw /persist | grep -oP 'size \\K[0-9]+'")
        machine.succeed("umount /persist")
        print(machine.succeed("${pkgs.expect}/bin/expect ${./convert.exp} 2>&1"))
        machine.succeed("cryptsetup isLuks /dev/disk/by-partlabel/disk-main-root")

    machine.reboot()
    machine.wait_for_console_text("Please enter passphrase for disk")
    machine.send_console("hunter2-hunter2\n")
    machine.wait_for_unit("multi-user.target")

    with subtest("The encrypted disk boots after the passphrase"):
        assert machine.succeed("findmnt -n -o SOURCE /persist").strip() == "/dev/mapper/cryptroot"
        assert machine.succeed("sha256sum /persist/data").split()[0] == checksum
        grown = machine.succeed("btrfs filesystem show --raw /persist | grep -oP 'size \\K[0-9]+'")
        assert int(size) - int(grown) <= 32 * 1024 * 1024, (size, grown)

    with subtest("The login screen can read the cached passphrase"):
        # GDM's service shares root's user keyring in the same way.
        machine.succeed(
            "systemd-run --wait --pipe -p KeyringMode=shared sh -c "
            "'${pkgs.keyutils}/bin/keyctl pipe $(${pkgs.keyutils}/bin/keyctl search @u user cryptsetup)' | grep -qa hunter2-hunter2"
        )
  '';
}
