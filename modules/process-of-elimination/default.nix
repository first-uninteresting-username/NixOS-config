# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "process-of-elimination";
  ids = ["process-of-elimination"];
  module = _: {
    home = {packages, ...}: {
      home.packages = [packages.default];
    };
  };
  packages = {pkgs, ...}: let
    version = "1.0.0";
  in {
    default = pkgs.buildGoModule {
      pname = "process-of-elimination";
      inherit version;
      src = pkgs.fetchFromGitHub {
        owner = "first-uninteresting-username";
        repo = "process-of-elimination-go";
        tag = "v${version}";
        hash = "sha256-sNR8+jogTzx3M/jdgkm3nYNt6ihDtcmiV8x1COlA/CY=";
      };
      # Only the standard library.
      vendorHash = null;
      env.CGO_ENABLED = 0;
      ldflags = ["-s" "-w" "-X main.version=${version}"];
      postInstall = ''
        mv "$out/bin/process-of-elimination-go" "$out/bin/poe"
      '';
      passthru.updateScript = pkgs.nix-update-script {extraArgs = ["--flake"];};
      meta = {
        description = "Interactively choose one item from a list by process of elimination";
        homepage = "https://github.com/first-uninteresting-username/process-of-elimination-go";
        license = pkgs.lib.licenses.gpl3Only;
        mainProgram = "poe";
      };
    };
  };
  docs = ''
    Installs `poe`, which helps you choose one item from a long list. It offers the items in
    random order and repeats with those you keep until one is left:

    ```bash
    poe -d 'pizza,ramen,"fish, chips"'
    poe -f list.csv
    ```

    Prompts go to stderr, so `choice=$(poe -f list.csv)` captures only the result. Update it
    with `nix run .#update-packages -- process-of-elimination`.
  '';
}
