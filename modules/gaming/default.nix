# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "gaming";
  ids = ["gaming"];
  docs = ''
    Installs Steam, Lutris, Heroic, Prism Launcher, Luanti, and ProtonPlus, which manages Proton
    versions. Their settings and libraries persist when preservation is enabled.

    Steam runs with [nix-crab](https://github.com/ItszFinn/nix-crab): the slsteam-moon fork of
    SLSsteam, and LuaTools in the Lumen user service `nix-crab-lumen`. Lumen talks to Steam through
    its remote debugging endpoint, which the module turns on. The CloudRedirect hook is disabled
    system-wide, because it does not support the 64-bit Steam client yet. `nix-crab-status` shows
    what is active.

    The `slsteam-moon` package exports the hook that the Steam wrapper loads.
  '';
  state = {
    home.directories = [
      ".config/lutris"
      ".local/share/lutris"
      ".cache/lutris"
      ".local/share/PrismLauncher"
      ".config/PrismLauncher"
      ".config/heroic"
      ".local/share/heroic"
      ".local/share/keyrings"
      ".cache/ProtonPlus"
      ".luanti"
      ".local/share/Steam"
      ".config/SLSsteam"
      ".config/CloudRedirect"
      ".local/share/Lumen"
    ];
  };
  module = _: {
    # Nix-crab has separate system and home modules. When changing either section, read both in the
    # pinned input.
    nixos = {inputs, ...}: {
      imports = [
        inputs.nix-crab.nixosModules.default
      ];

      programs.nix-crab = {
        slssteam.enable = true;
        slssteam-moon.enable = true;
        # Broken: Steam's client is 64-bit now, but cloudredirect-moon only ships
        # a 32-bit cloud_redirect.so, so the preload is ignored with "wrong ELF
        # class" in every 64-bit process. Re-enable once a 64-bit hook exists; it arrives by
        # updating nix-crab, whose cloudredirect-moon input supplies the hook.
        cloudredirect.enable = false;
        cloudredirect.moon.enable = true;
      };
    };
    home = {
      lib,
      inputs,
      pkgs,
      ...
    }: {
      imports = [
        inputs.nix-crab.homeModules.default
      ];

      home.packages = with pkgs; [
        heroic
        protonplus
        luanti
      ];

      home.activation.steamCefAndStplugin = lib.hm.dag.entryAfter ["writeBoundary"] ''
        mkdir -p "$HOME/.local/share/Steam/config/stplug-in"
        touch "$HOME/.local/share/Steam/.cef-enable-remote-debugging"
      '';

      systemd.user.services.nix-crab-lumen.Service = {
        Environment = "PATH=${lib.makeBinPath [pkgs.unzip]}:/run/current-system/sw/bin:/usr/bin:/bin";
        Restart = lib.mkForce "always";
        RestartSec = 5;
      };

      programs = {
        nix-crab = {
          luatools = {
            enable = true;
            lumenService = true;
          };
          cloudredirect.moon.enable = true;
        };
        lutris = {
          enable = true;
        };
        prismlauncher = {
          enable = true;
        };
      };
    };
  };
  packages = {
    inputs,
    lib,
    pkgs,
    system,
    ...
  }: let
    name = "slsteam-moon";

    profile =
      (inputs.nixpkgs.lib.nixosSystem {
        inherit system;
        modules = [
          inputs.nix-crab.nixosModules.default
          {
            nixpkgs.config.allowUnfree = true;
            programs.nix-crab.slssteam-moon.enable = true;
            system.stateVersion = "26.11";
          }
        ];
      }).config.programs.steam.package.drvAttrs.profile or "";

    ldAudit = let
      lines = lib.filter (line: lib.hasPrefix "LD_AUDIT=" line) (lib.splitString "\n" profile);
    in
      lib.concatMap (line: lib.splitString ":" (lib.removePrefix "LD_AUDIT=" line)) lines;

    # nix-crab stages the hook in an "SLSsteam-audit" derivation, so match the
    # loaded object rather than a store path name.
    artefacts = lib.filter (lib.hasSuffix "/SLSsteam.so") ldAudit;
  in
    lib.optionalAttrs (system == "x86_64-linux") {
      slsteam-moon =
        if artefacts == []
        then throw "no SLSsteam.so in the Steam wrapper's LD_AUDIT, so ${name} cannot be reached"
        else
          pkgs.runCommand name {} ''
            mkdir -p "$out"
            cp ${lib.concatStringsSep " " artefacts} "$out/"
          '';
    };
}
