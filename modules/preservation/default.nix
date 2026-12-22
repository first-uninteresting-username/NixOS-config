# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "preservation";
  ids = ["preservation"];
  docs = ''
    Selected modules declare system and home state with their `state` field.
    With `preservationEnable` true, this module keeps that state under `/persist`:
    system paths at their absolute location and home paths under the user's home.
    A path below another kept directory gets no mount of its own.
    The host documentation's State page lists every declared path.
  '';
  state = {
    nixos = {
      directories = [
        "/var/lib/nixos"
        "/var/lib/systemd"
        "/var/log"
        "/var/lib/AccountsService"
      ];
      files = [
        "/etc/adjtime"
        {
          file = "/etc/ssh/ssh_host_ed25519_key";
          how = "symlink";
          configureParent = true;
        }
        {
          file = "/etc/ssh/ssh_host_ed25519_key.pub";
          how = "symlink";
          configureParent = true;
        }
        {
          file = "/etc/machine-id";
          inInitrd = true;
          how = "symlink";
          createLinkTarget = true;
          configureParent = true;
        }
      ];
    };
    home.directories = [
      ".cache/mesa_shader_cache"
      "persist"
      ".cache/fontconfig"
    ];
  };
  module = _: {
    nixos = {
      lib,
      config,
      userName,
      preservationEnable,
      state,
      inputs,
      ...
    }: let
      entries = scope: kind: lib.concatMap (declared: declared.${kind}) (builtins.attrValues state.${scope});
      pathOf = entry:
        if builtins.isString entry
        then entry
        else entry.directory or entry.file;
      # A path below a preserved directory is already kept, so it needs no mount of its own.
      # Entries with settings, such as a mode or a symlink, still apply.
      withoutNested = scope: let
        parents = map (entry: "${lib.removeSuffix "/" (pathOf entry)}/") (entries scope "directories");
        nested = path: lib.any (parent: lib.hasPrefix parent path && lib.removeSuffix "/" path + "/" != parent) parents;
      in
        lib.filter (entry: !(builtins.isString entry && nested entry));
      # A separate /var/lib filesystem already retains its contents.
      outsideVarLib = entry: !(config.fileSystems ? "/var/lib" && lib.hasPrefix "/var/lib" (pathOf entry));
    in {
      imports = [
        inputs.preservation.nixosModules.preservation
      ];

      config = lib.mkIf preservationEnable {
        # With the /etc overlay, a mount over a kept /etc directory hides the files that NixOS
        # generates there. Without it, activation writes them into the mounted directory.
        assertions = let
          generated =
            map (entry: "/etc/${entry.target}")
            (lib.filter (entry: entry.enable) (builtins.attrValues config.environment.etc));
          hiddenBy = directory: lib.filter (lib.hasPrefix "${lib.removeSuffix "/" directory}/") generated;
        in
          lib.optionals config.system.etc.overlay.enable (map (directory: {
            assertion = hiddenBy directory == [];
            message = "preservation: keeping ${directory} hides ${lib.concatStringsSep ", " (hiddenBy directory)}. Keep only the paths below it that hold state.";
          }) (lib.filter (lib.hasPrefix "/etc/") (map pathOf (entries "nixos" "directories"))));

        boot.tmp = {
          useTmpfs = true;
          cleanOnBoot = true;
        };

        systemd = {
          services.systemd-machine-id-commit = {
            unitConfig.ConditionPathIsMountPoint = ["" "/persist/etc/machine-id"];
            serviceConfig.ExecStart = ["" "systemd-machine-id-setup --commit --root /persist"];
          };
          tmpfiles.rules = [
            "d /persist/home/${userName} 0700 ${userName} users -"
          ];
        };

        preservation = {
          enable = true;
          preserveAt."/persist" = {
            commonMountOptions = ["x-gvfs-hide"];
            directories = lib.filter outsideVarLib (withoutNested "nixos" (entries "nixos" "directories"));
            files = lib.filter outsideVarLib (withoutNested "nixos" (entries "nixos" "files"));
            users.${userName} = {
              directories = withoutNested "home" (entries "home" "directories");
              files = withoutNested "home" (entries "home" "files");
            };
          };
        };

        fileSystems = {
          "/" = {
            neededForBoot = true;
          };
          "/nix" = {
            neededForBoot = true;
          };
          "/persist" = {
            neededForBoot = true;
          };
        };
      };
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
    lib.optionalAttrs (system == "x86_64-linux") (let
      fixture = import ./_checks/persistence.nix {inherit self inputs lib pkgs;};
    in {
      persistence = fixture.check;
      persistence-regression = import ../../lib/checks/expect-regression.nix {inherit pkgs;} {
        test = fixture.regression;
        marker = "persistence-user-state";
      };
    });
}
