# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "update";
  ids = ["update"];
  module = _: {
    nixos = {
      pkgs,
      lib,
      hostName,
      packages,
      ...
    }: let
      flakeRef = "github:first-uninteresting-username/NixOS-config/main#${hostName}";
    in {
      programs.nh = {
        enable = true;
        clean = {
          dates = "weekly";
          enable = true;
          extraArgs = "--keep-since 7d --keep 10";
        };
        flake = flakeRef;
      };

      # angrr expires old auto GC roots (build results, direnv shells) before nh collects
      # garbage; nh keeps owning profile generations.
      services.angrr = {
        enable = true;
        settings.temporary-root-policies = {
          direnv = {
            path-regex = "/\\.direnv/";
            period = "7d";
          };
          result = {
            path-regex = "/result[^/]*$";
            period = "7d";
          };
        };
      };

      environment = {
        systemPackages = [
          packages.rebuild
          packages.rebuild-switch
          packages.rebuild-nisha
        ];
        variables = {
          NH_OS_FLAKE = flakeRef;
        };
      };

      nix = {
        optimise = {
          automatic = true;
          dates = "weekly";
        };
      };

      systemd = {
        # The upstream nix-gc.service hook does not apply because nh replaces nix.gc.
        services.angrr = {
          wantedBy = ["nh-clean.service"];
          before = ["nh-clean.service"];
        };

        timers.nh-clean = lib.mkForce {
          wantedBy = ["timers.target"];
          timerConfig = {
            OnBootSec = "30min";
            RandomizedDelaySec = "30min";
            OnCalendar = "weekly";
            Persistent = false;
          };
        };

        # This will cause issues in the future
        services.nixos-upgrade = {
          description = "NixOS upgrade";
          requires = ["network-online.target"];
          after = ["network-online.target"];
          # Nix runs git to fetch git+https inputs such as firefox-addons.
          path = [pkgs.git];

          serviceConfig = {
            Type = "oneshot";
            ExecStart = pkgs.writeShellScript "upgrade" ''
              set -e
              ${lib.getExe pkgs.nixos-rebuild} boot \
                --flake ${lib.escapeShellArg flakeRef} \
                --refresh \
                -L
            '';
          };
        };

        timers.nixos-upgrade = {
          description = "Run upgrade on boot and weekly";
          wantedBy = ["timers.target"];
          timerConfig = {
            OnBootSec = "30min";
            RandomizedDelaySec = "30min";
            OnCalendar = "weekly";
            Persistent = false;
          };
        };
      };
    };
  };
  packages = {pkgs, ...}: {
    rebuild = pkgs.writeShellApplication {
      name = "rebuild";
      runtimeInputs = with pkgs; [
        nh
      ];
      text = ''
        nh os boot --refresh github:first-uninteresting-username/NixOS-config/main#"$HOSTNAME"
      '';
    };
    rebuild-switch = pkgs.writeShellApplication {
      name = "rebuild-switch";
      runtimeInputs = with pkgs; [
        nh
      ];
      text = ''
        nh os switch --refresh github:first-uninteresting-username/NixOS-config/main#"$HOSTNAME"
      '';
    };
    # Deploys main through the flake's deploy-rs app, so the node settings live only in deploy/.
    rebuild-nisha = pkgs.writeShellApplication {
      name = "rebuild-nisha";
      text = ''
        nix run --refresh github:first-uninteresting-username/NixOS-config/main#rebuild-nisha -- "$@"
      '';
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
      default = (import ./_checks/default.nix {inherit self inputs lib pkgs;}).check;
    };
}
