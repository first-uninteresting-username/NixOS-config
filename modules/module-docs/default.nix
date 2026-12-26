# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "module-docs";
  ids = ["module-docs"];
  packages = {
    self,
    lib,
    pkgs,
    ...
  }: let
    reference = import ../../lib/modules/argument-reference.nix {
      inherit lib pkgs;
      commonArgs = self.lib.modules.commonArgs;
    };
    # The published site shows the theme of one desktop, because every host may set its own.
    themeHost = self.nixosConfigurations.victim.config;
  in {
    inherit reference;
    site = import ../../lib/modules/site.nix {
      inherit lib pkgs;
      name = "nixos-config";
      title = "NixOS Config";
      repository = "https://github.com/first-uninteresting-username/NixOS-config";
      directoryUrls = true;
      stylix = {
        inherit (themeHost.lib.stylix) colors;
        inherit (themeHost.stylix) polarity fonts;
      };
      docs = pkgs.runCommand "nixos-config-docs" {} ''
        mkdir "$out"
        cp ${../../docs}/*.md "$out/"
        cp ${reference} "$out/module-reference.md"
      '';
      nav = let
        page = id: title: {inherit id title;};
      in [
        {
          title = null;
          pages = [(page "index" "Home")];
        }
        {
          title = "Hosts";
          pages = [
            (page "host-creation-guide" "Create a host")
            (page "install-guide" "Install a host")
            (page "usage" "Rebuild and deploy")
            (page "secrets" "Secrets")
            (page "host-names" "Host names")
            (page "keybinds" "Keybinds")
          ];
        }
        {
          title = "Modules";
          pages = [
            (page "modules" "Write a module")
            (page "module-reference" "Common arguments")
            (page "package-updates" "Update packages")
            (page "checks" "Checks and CI")
            (page "versions" "Configuration versions")
          ];
        }
      ];
    };
    update = pkgs.writeShellApplication {
      name = "update-module-docs";
      runtimeInputs = [pkgs.coreutils];
      text = ''
        cp ${reference} docs/module-reference.md
      '';
    };
  };
  # Renders every host's module pages with local packages, so one system covers all hosts.
  checks = {
    self,
    lib,
    pkgs,
    system,
    packages,
    ...
  }:
    lib.optionalAttrs (system == "x86_64-linux") {
      default = let
        hosts =
          lib.mapAttrs (name: host: let
            documentation = import ../../lib/modules/documentation.nix {
              inherit lib pkgs name;
              inherit (host.documentation) pages;
              commonArgs = self.lib.modules.commonArgs;
              state = {
                nixos = {};
                home = {};
              };
            };
          in {
            source = "${documentation.source}";
            site = "${documentation.site}/share/doc/${name}";
            secrets = lib.unique (lib.mapAttrsToList (_: secret: secret.key) (host.config.sops.secrets or {}));
          })
          self.nixosConfigurations;
      in
        pkgs.runCommand "module-docs-check" {nativeBuildInputs = [pkgs.python3];} ''
          python3 ${./_check-docs.py} ${pkgs.writeText "hosts.json" (builtins.toJSON hosts)} ${self} ${packages.site}
          touch "$out"
        '';
    };
}
