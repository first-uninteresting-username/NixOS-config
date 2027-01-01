# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# The documented setup on UEFI firmware in Setup Mode with a TPM: enroll the keys, boot Limine
# with Secure Boot enforcing, boot the EAC path once through CachyOS's signed systemd-boot and
# kernel, and fall back to Limine on the next reboot.
{
  self,
  pkgs,
  packages,
}:
pkgs.testers.runNixOSTest {
  name = "eac-boot";

  node = {
    specialArgs.userName = "user";
    # The node allows Epic's unfree service binary.
    pkgsReadOnly = false;
  };

  nodes.machine = {lib, ...}: {
    imports = [self.nixosModules.eac];

    nixpkgs.config.allowUnfreePredicate = pkg:
      lib.elem (lib.getName pkg) [
        "easyanticheat-eos"
        "epic-games-launcher"
        "epic-games-launcher-unwrapped"
        "steam-unwrapped"
      ];
    home-manager.users.user.home.stateVersion = "26.11";
    users.users.user = {
      isNormalUser = true;
      uid = 1000;
    };

    virtualisation = {
      useBootLoader = true;
      useEFIBoot = true;
      efi.keepVariables = true;
      tpm.enable = true;
      memorySize = 2048;
      diskSize = 4096;
    };

    boot.loader = {
      efi.canTouchEfiVariables = true;
      timeout = 0;
      limine = {
        enable = true;
        efiSupport = true;
        secureBoot = {
          enable = true;
          autoGenerateKeys = true;
          # The firmware stays in Setup Mode until eac-enroll-keys enrolls the keys.
          autoEnrollKeys.enable = false;
        };
      };
    };

    environment.systemPackages = [pkgs.efibootmgr pkgs.mokutil pkgs.sbctl];
  };

  testScript = ''
    def boot_eac():
        machine.succeed("eac-reboot --no-reboot")
        machine.reboot()
        machine.wait_for_unit("multi-user.target")

    machine.start(allow_reboot=True)
    machine.wait_for_unit("multi-user.target")

    with subtest("Limine boots in Setup Mode and the EAC path is installed"):
        assert "SecureBoot disabled" in machine.succeed("mokutil --sb-state")
        machine.succeed("test -L /run/current-system/eac")
        machine.succeed("ls /boot/EFI/nixos-eac/systemd-bootx64.efi /boot/EFI/nixos-eac/*-bzImage")
        entry = machine.succeed("cat /boot/loader/entries/nixos-eac-*.conf")
        assert "lockdown=integrity" in entry, entry
        assert "init=/nix/store/" in entry and "-eac-" in entry, entry
        listing = machine.succeed("efibootmgr")
        lines = listing.splitlines()

        def number(label):
            return next(line[4:8] for line in lines if f"* {label}" in line)

        order = next(line.split(": ")[1] for line in lines if line.startswith("BootOrder")).split(",")
        # Listed, so that firmware keeps it, but behind the normal entry.
        assert order.index(number("Limine")) < order.index(number("NixOS EAC")), listing
        machine.succeed("cmp /boot/EFI/nixos-eac/systemd-bootx64.efi ${packages.boot-files}/lib/systemd-bootx64.efi")

    with subtest("eac-enroll-keys enrolls the CachyOS EAC CA and signs Limine"):
        machine.succeed("eac-enroll-keys")
        machine.reboot()
        machine.wait_for_unit("multi-user.target")
        assert "SecureBoot enabled" in machine.succeed("mokutil --sb-state")
        assert "eac" not in machine.succeed("uname -r")
        # A second run in user mode must not append the CA again.
        assert "already enrolled" in machine.succeed("eac-enroll-keys")

    with subtest("The EAC path boots through the signed chain"):
        boot_eac()
        assert machine.succeed("uname -r").strip().endswith("-cachyos-eac")
        assert "[integrity]" in machine.succeed("cat /sys/kernel/security/lockdown")
        assert "bpf" in machine.succeed("cat /sys/kernel/security/lsm")
        assert machine.succeed("cat /sys/module/module/parameters/sig_enforce").strip() == "Y"
        assert machine.succeed("cat /proc/sys/kernel/kexec_load_disabled").strip() == "1"
        # Modules from the initrd and the system tree load under enforced signatures.
        machine.succeed("modprobe tun")
        status = machine.execute("eac-status")[1]
        print(status)
        for line in [
            "[ OK ] Secure Boot is enabled",
            "[ OK ] TPM 2.0 found",
            "[ OK ] CachyOS EAC CA is enrolled",
            "[ OK ] Lockdown is in integrity mode",
            "[ OK ] Module signatures are enforced",
            "[ OK ] kexec is disabled",
            "[ OK ] Boot was verified by CachyOS EAC CA",
        ]:
            assert line in status, line
        assert "[FAIL] Boot was" not in status, status

    with subtest("Epic's service runs through nix-ld and authorizes the user"):
        # systemd breaks a cycle by dropping an arbitrary job, so a cycle fails only sometimes.
        machine.fail("journalctl -b | grep -i 'easyanticheat.*ordering cycle'")
        machine.wait_for_unit("easyanticheat_eos-authorize.service")
        machine.succeed("test -e /var/lib/easyanticheat_eos/authorizedusers/1000")
        machine.succeed("systemctl is-active easyanticheat_eos.socket")
        machine.succeed("grep -q '@easyanticheat_eos' /proc/net/unix")

    with subtest("The Epic Games Launcher is on the EAC path and sees the service binary"):
        launcher = "/etc/profiles/per-user/user/bin/epic-games-launcher"
        machine.succeed(f"test -x {launcher}")
        # The launcher's runtime replaces /usr; a game's EAC setup must still find the service.
        # Start the real sandbox, with a probe in place of the graphical launcher.
        probe = "/usr/bin/test -x /usr/local/bin/easyanticheat_eos"
        machine.succeed(
            f"sed -E 's#^ */nix/store/[^ ]*-container-init .*#{probe}#' $(readlink -f {launcher}) > /tmp/probe",
            f"grep -qxF '{probe}' /tmp/probe",
            "su - user -c 'bash /tmp/probe' 2>&1",
        )

    with subtest("The next reboot returns to Limine"):
        machine.reboot()
        machine.wait_for_unit("multi-user.target")
        assert not machine.succeed("uname -r").strip().endswith("-cachyos-eac")
        machine.fail("systemctl cat easyanticheat_eos.socket")
        machine.fail("test -e /etc/profiles/per-user/user/bin/epic-games-launcher")
  '';
}
