# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "secrets";
  ids = ["secrets"];
  docs = ''
    Sops-nix decrypts the host's encrypted secrets with an age identity supplied during installation.
    Set `secretsEnable = true` to enable decryption and credential consumers.
    With it disabled, selected modules retain their ordinary functionality without managed credentials.
    The `sops-easy` command edits encrypted files with the installed identity. Only root can read
    that identity, so run it as `run0 sops-easy`.
    `set-secret NAME` prompts for one value and stores it, and `set-secret --file PATH NAME` stores
    a file such as a private key. Run either inside a checkout of the repository.
    Keep secret values and private keys out of the repository and generated documentation.
  '';
  imperativeSteps = {
    role,
    secretsEnable,
    preservationEnable,
  }:
    if role != "nixos" || !secretsEnable
    then null
    else let
      keyDirectory = "${
        if preservationEnable
        then "/persist"
        else ""
      }/var/lib/sops-nix";
    in ''
      Before installing, seed the host's existing age identity at `${keyDirectory}/keys.txt`
      on the target. The configuration does not generate this identity.

      For an installation using nixos-anywhere's `--extra-files ./tmp`, put the key at
      `./tmp${keyDirectory}/keys.txt` on the source machine. Set the staged directory to
      mode `0700` and the key to mode `0600`; nixos-anywhere makes root the owner on the target.
      Transfer the key securely and keep it outside Git.
    '';
  state = {
    # The identity and its state exist only while decryption is enabled.
    nixos = {
      lib,
      secretsEnable,
    }: {
      directories = lib.optional secretsEnable "/var/lib/sops-nix";
    };
    home = {
      lib,
      secretsEnable,
    }: {
      directories = lib.optional secretsEnable ".config/sops/age";
    };
  };
  module = _: {
    nixos = {
      pkgs,
      lib,
      preservationEnable,
      secretsEnable,
      inputs,
      self,
      packages,
      ...
    }: let
      preservationDir =
        if preservationEnable
        then "/persist"
        else "";
    in {
      imports = [
        inputs.sops-nix.nixosModules.sops
      ];

      config = lib.mkIf secretsEnable {
        environment.systemPackages = with pkgs; [
          sops
          age
          packages.sops-easy
          packages.set-secret
        ];

        sops = {
          defaultSopsFile = "${self}/secrets/secrets.yaml";

          age = {
            keyFile = "${preservationDir}/var/lib/sops-nix/keys.txt";
            generateKey = false;
            sshKeyPaths = [];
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
    packages,
    ...
  }: {
    set-secret = import ./_checks/set-secret.nix {
      inherit pkgs;
      setSecret = packages.set-secret;
    };
    toggle = import ./_checks/toggle.nix {inherit self inputs lib pkgs system;};
  };
  packages = {
    lib,
    pkgs,
    ...
  }: let
    sops-easy = pkgs.writeShellApplication {
      name = "sops-easy";
      runtimeInputs = with pkgs; [
        sops
      ];
      text = ''
        set -euo pipefail

        if [ -f /persist/var/lib/sops-nix/keys.txt ]; then
          KEY=/persist/var/lib/sops-nix/keys.txt
        else
          KEY=/var/lib/sops-nix/keys.txt
        fi

        export SOPS_AGE_KEY_FILE=$KEY
        export SOPS_AGE_KEY

        sops "$@"
      '';
    };
  in {
    inherit sops-easy;
    # Stores one value in sops; module instructions use it for every credential.
    set-secret = pkgs.writeShellApplication {
      name = "set-secret";
      runtimeInputs = with pkgs; [coreutils git jq];
      text = "sopsEasy=${lib.getExe sops-easy}\n" + builtins.readFile ./_set-secret.sh;
    };
  };
}
