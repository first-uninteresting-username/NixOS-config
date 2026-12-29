# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "host-armin";
  ids = ["host-armin"];
  imperativeSteps = ''
    Enroll a fingerprint for the login screen, `sudo`, and the lock screen, then test it:

    ```bash
    fprintd-enroll
    fprintd-verify
    ```

    The password still works when no finger is recognized. Enrolled fingerprints persist across
    reboots.
  '';
  state = {
    nixos.directories = [
      "/var/lib/fprint"
    ];
  };
  module = _: {
    nixos = {
      pkgs,
      lib,
      inputs,
      ...
    }: {
      zramSwap = {
        enable = true;
        memoryPercent = 150;
      };

      environment.systemPackages = with pkgs; [
        framework-tool
        # libgit2-sys refuses to vendor libgit2, and nixpkgs omits the system library.
        (framework-tool-tui.overrideAttrs (previous: {
          nativeBuildInputs = (previous.nativeBuildInputs or []) ++ [pkg-config];
          buildInputs = (previous.buildInputs or []) ++ [libgit2];
        }))
      ];

      services = {
        scx-loader = {
          enable = true;
          config = {
            default_sched = "scx_lavd";
            scheds.scx_lavd.auto_mode = ["--autopower"];
          };
        };
        system76-scheduler.enable = true;
        fprintd.enable = true;
      };

      # PAM tries the fingerprint before the password, so keep the wait short.
      security.pam.services = let
        fprintdArgs = ["max-tries=1" "timeout=5"];
      in {
        sudo.rules.auth.fprintd.args = fprintdArgs;
        sudo-i.rules.auth.fprintd.args = fprintdArgs;
      };

      hardware = {
        firmware = [pkgs.linux-firmware];
        cpu.amd.updateMicrocode = true;
        facter = lib.optionalAttrs (builtins.pathExists ./_sources/facter.json) {
          reportPath = ./_sources/facter.json;
        };
        enableAllFirmware = lib.mkForce true;
      };

      boot = {
        supportedFilesystems = ["btrfs"];
        kernelParams = [
          "nohibernate"
          "amd_pstate=active"
        ];
        # This is the only kernel with 300hz timer, which should marginally improve battery life
        kernelPackages = inputs.chaotic.legacyPackages.${pkgs.stdenv.hostPlatform.system}.linuxPackages_cachyos-server;
      };

      systemd.services.set-default-power-profile = {
        description = "Set default power profile to power-saver";
        after = ["power-profiles-daemon.service"];
        requires = ["power-profiles-daemon.service"];
        wantedBy = ["multi-user.target"];
        serviceConfig = {
          RemainAfterExit = true;
          Type = "oneshot";
          ExecStart = "${pkgs.power-profiles-daemon}/bin/powerprofilesctl set power-saver";
          # Sandboxed: only talks to power-profiles-daemon over D-Bus
          PrivateDevices = true;
          CapabilityBoundingSet = "";
          NoNewPrivileges = true;
          PrivateNetwork = true;
          PrivateTmp = true;
          ProtectSystem = "strict";
          ProtectHome = true;
          ProtectKernelTunables = true;
          ProtectKernelModules = true;
          ProtectKernelLogs = true;
          ProtectControlGroups = true;
          ProtectClock = true;
          ProtectHostname = true;
          ProtectProc = "invisible";
          ProcSubset = "pid";
          RestrictAddressFamilies = "AF_UNIX";
          RestrictNamespaces = true;
          RestrictRealtime = true;
          RestrictSUIDSGID = true;
          LockPersonality = true;
          MemoryDenyWriteExecute = true;
          SystemCallArchitectures = "native";
          SystemCallFilter = ["@system-service" "~@privileged @resources"];
          UMask = "0077";
        };
      };

      system.stateVersion = "26.11";

      imports = [
        inputs.nixos-hardware.nixosModules.framework-13-7040-amd
        inputs.disko.nixosModules.disko
        ./_sources/disko.nix
      ];
    };
  };
}
