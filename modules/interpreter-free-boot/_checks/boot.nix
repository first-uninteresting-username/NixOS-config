# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Boot a tmpfs root through nixos-init and verify users, /etc, and id allocations across reboots.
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
  };

  nodes.machine = {
    imports = [
      self.nixosModules.user
      self.nixosModules.home-manager
      self.nixosModules.preservation
      self.nixosModules.interpreter-free-boot
    ];

    # A system user without a fixed id exercises userborn's id allocation.
    users = {
      users.checks-dynamic = {
        isSystemUser = true;
        group = "checks-dynamic";
      };
      groups.checks-dynamic = {};
    };

    virtualisation = {
      diskImage = null;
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

    machine.reboot()
    machine.wait_for_unit("multi-user.target")

    with subtest("Id allocations survive a fresh root"):
        assert ids() == dynamic
        machine.succeed("systemctl is-active userborn.service")
        machine.succeed("test -s /var/lib/nixos/passwd")
  '';
}
