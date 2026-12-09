# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "lint";
  ids = ["lint"];
  checks = {
    self,
    lib,
    pkgs,
    system,
    ...
  }: let
    # Templates are incomplete examples; discovery fixtures are deliberately excluded.
    excluded = [
      "modules/_template"
      "hosts/_template.nix"
      "lib/modules/tests/discovery/modules/_ignored"
    ];
    flags = flag: lib.escapeShellArgs (lib.concatMap (path: [flag path]) excluded);
  in
    # Linting is architecture-independent, so it runs once.
    lib.optionalAttrs (system == "x86_64-linux") {
      default =
        pkgs.runCommand "lint" {
          nativeBuildInputs = [pkgs.alejandra pkgs.deadnix pkgs.statix];
        } ''
          cd ${self}
          alejandra --check . ${flags "--exclude"}
          deadnix --fail --exclude ${lib.escapeShellArgs excluded} -- .
          statix check . ${flags "--ignore"}
          touch $out
        '';
    };
}
