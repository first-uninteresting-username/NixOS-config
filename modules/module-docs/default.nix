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
  in {
    inherit reference;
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
          python3 ${./_check-docs.py} ${pkgs.writeText "hosts.json" (builtins.toJSON hosts)} ${self}
          touch "$out"
        '';
    };
}
