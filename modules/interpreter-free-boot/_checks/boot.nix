# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Boot a tmpfs root through nixos-init and verify users, /etc, live switching, id allocations, and
# state kept below /etc across reboots.
{
  self,
  pkgs,
  ...
}:
pkgs.testers.runNixOSTest {
  name = "interpreter-free-boot";
  node.specialArgs = {
    userName = "testuser";
    userEnable = true;
    userPassword = "public-test-password";
    preservationEnable = true;
    secretsEnable = false;
    hostName = "machine";
  };

  nodes.machine = {
    imports = [
      self.nixosModules.user
      self.nixosModules.home-manager
      self.nixosModules.preservation
      self.nixosModules.interpreter-free-boot
      # Both generate files in /etc directories that also hold state.
      self.nixosModules.networking-desktop
      self.nixosModules.ssh
    ];

    # A system user without a fixed id exercises userborn's id allocation.
    users = {
      users.checks-dynamic = {
        isSystemUser = true;
        group = "checks-dynamic";
      };
      groups.checks-dynamic = {};
    };

    # Mimic kernels built with CONFIG_OVERLAY_FS_INDEX=y, such as CachyOS. The last occurrence of a
    # module parameter on the kernel command line wins, so the module's own setting still applies.
    boot.kernelParams = pkgs.lib.mkBefore ["overlay.index=1"];
    system.switch.enable = true;
    # /etc is remounted only when it changes, so the live switch targets a generation with one more
    # file in /etc.
    specialisation.etc-changed.configuration.environment.etc."checks-switch".text = "switched";

    virtualisation = {
      diskImage = null;
      # A store on a block device supports file handles, so overlayfs keeps index on as it does on
      # real hosts. A store shared from the host makes overlayfs drop index silently.
      useNixStoreImage = true;
      memorySize = 1024;
      emptyDiskImages = [
        {
          size = 128;
          driveConfig.deviceExtraOpts.serial = "ifb-persist";
        }
      ];
      fileSystems = {
        "/nix" = {
          device = "tmpfs";
          fsType = "tmpfs";
          neededForBoot = true;
        };
        "/persist" = {
          device = "/dev/disk/by-id/virtio-ifb-persist";
          fsType = "ext4";
          autoFormat = true;
          neededForBoot = true;
        };
      };
    };
  };

  testScript = ''
    def ids():
        return machine.succeed("id -u checks-dynamic; id -g checks-dynamic").split()

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")

    with subtest("Stage 2 runs a native init and an /etc overlay"):
        assert machine.succeed("head -c 4 /run/booted-system/init | od -An -c").split() == ["177", "E", "L", "F"]
        assert machine.succeed("findmnt -n -o FSTYPE /etc").strip() == "overlay"
        assert machine.succeed("findmnt -n -o FSTYPE /").strip() == "tmpfs"

    with subtest("Userborn creates the declared users"):
        machine.succeed("systemctl is-active userborn.service")
        assert machine.succeed("id -u testuser").strip() == "1000"
        assert machine.succeed("getent shadow testuser | cut -d: -f2").startswith("$")
        machine.succeed("su - testuser -c true")
        dynamic = ids()

    with subtest("A live switch remounts /etc without losing it"):
        # Units that need a writable store fail with the store image, so check /etc and not the
        # exit status.
        _, output = machine.execute(
            "/run/current-system/specialisation/etc-changed/bin/switch-to-configuration test 2>&1"
        )
        print(output)
        assert "remounting /etc" in output
        assert "Activation script snippet 'etc' failed" not in output
        assert machine.succeed("findmnt -n -o FSTYPE /etc").strip() == "overlay"
        assert machine.succeed("cat /etc/checks-switch").strip() == "switched"
        machine.succeed("getent passwd testuser")

    connection = "/etc/NetworkManager/system-connections/checks"
    machine.succeed(f"install -m 600 /dev/null {connection}")

    machine.reboot()
    machine.wait_for_unit("multi-user.target")

    with subtest("State below /etc survives without hiding generated files"):
        machine.succeed(f"test -e {connection}")
        machine.succeed("grep -q '^plugins=keyfile' /etc/NetworkManager/NetworkManager.conf")
        machine.succeed("test -s /etc/ssh/ssh_config")

    with subtest("Id allocations survive a fresh root"):
        assert ids() == dynamic
        machine.succeed("systemctl is-active userborn.service")
        machine.succeed("test -s /var/lib/nixos/passwd")
  '';
}
