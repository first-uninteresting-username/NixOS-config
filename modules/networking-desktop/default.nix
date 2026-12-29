# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "networking-desktop";
  ids = ["networking-desktop"];
  imperativeSteps = {secretsEnable}:
    if !secretsEnable
    then null
    else ''
      Store the password that the declared Wi-Fi networks share, merge the change to `main`, then
      rebuild. Add other networks in the desktop's network settings:

      ```bash
      set-secret wifi_password
      ```
    '';
  state = {
    nixos.directories = [
      "/var/lib/bluetooth"
      # NixOS generates the rest of /etc/NetworkManager. A mount over it would hide those files.
      {
        directory = "/etc/NetworkManager/system-connections";
        mode = "0700";
      }
      "/var/lib/NetworkManager"
    ];
  };
  module = _: {
    nixos = {
      lib,
      config,
      pkgs,
      secretsEnable,
      ...
    }:
      {
        networking = {
          networkmanager.enable = true;

          useDHCP = false;
          # NetworkManager is the DHCP client. The hardware report enables dhcpcd for each network
          # card, which useDHCP does not override.
          dhcpcd.enable = false;

          nftables.enable = true;

          firewall = {
            enable = true;
            # libvirt accepts guest traffic in its own table, which does not override a drop
            # here. Without these ports, guests get no address and no DNS.
            interfaces.virbr0 = lib.mkIf config.virtualisation.libvirtd.enable {
              allowedTCPPorts = [53];
              allowedUDPPorts = [53 67];
            };
          };
        };

        virtualisation.containers.containersConf.settings.network.firewall_driver = "nftables";

        hardware.bluetooth = {
          enable = true;
          powerOnBoot = true;
        };
      }
      // lib.optionalAttrs secretsEnable {
        sops.secrets."wifi_password" = {};
        systemd.services.nm-wifi-secret = {
          description = "Write WiFi secret to NetworkManager keyfile";
          wantedBy = ["multi-user.target"];
          after =
            ["NetworkManager.service"]
            ++ lib.optional config.sops.useSystemdActivation "sops-install-secrets.service";
          requires =
            ["NetworkManager.service"]
            ++ lib.optional config.sops.useSystemdActivation "sops-install-secrets.service";
          path = [pkgs.networkmanager];
          # Sandboxed: talks to NetworkManager over D-Bus and writes only its keyfiles
          serviceConfig = {
            Type = "oneshot";
            PrivateDevices = true;
            ReadWritePaths = ["/etc/NetworkManager"];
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
          script = ''
              mkdir -p /etc/NetworkManager/system-connections

              WIFI_PSK=$(cat ${config.sops.secrets."wifi_password".path})

              cat > /etc/NetworkManager/system-connections/malti.nmconnection << EOF
            [connection]
            id=MALTI
            type=wifi

            [wifi]
            ssid=MALTI
            mode=infrastructure

            [wifi-security]
            auth-alg=open
            key-mgmt=wpa-psk
            psk=$WIFI_PSK

            [ipv4]
            method=auto

            [ipv6]
            method=auto
            EOF

              cat > /etc/NetworkManager/system-connections/malti_5g.nmconnection << EOF
            [connection]
            id=MALTI_5G
            type=wifi

            [wifi]
            ssid=MALTI_5G
            mode=infrastructure

            [wifi-security]
            auth-alg=open
            key-mgmt=wpa-psk
            psk=$WIFI_PSK

            [ipv4]
            method=auto

            [ipv6]
            method=auto
            EOF

              chmod 600 /etc/NetworkManager/system-connections/malti.nmconnection
              chmod 600 /etc/NetworkManager/system-connections/malti_5g.nmconnection
              nmcli connection reload
          '';
        };
      };
  };
  checks = {
    self,
    lib,
    pkgs,
    system,
    ...
  }:
    lib.optionalAttrs (system == "x86_64-linux") {
      nftables = import ./_checks/nftables.nix {inherit self pkgs;};
    };
  docs = ''
    Sets up NetworkManager, Bluetooth, and the firewall. The firewall uses nftables, and so do
    Podman, libvirt, and Tailscale. `nixos-firewall-tool` opens ports until the next reboot, for
    example `run0 nixos-firewall-tool open tcp 8080`.
  '';
}
