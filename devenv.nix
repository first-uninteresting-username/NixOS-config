# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{
  config,
  lib,
  pkgs,
  ...
}: let
  # Lint checks formatting with the flake's Alejandra, so take it from flake.lock, not devenv.lock.
  flakeLock = lib.importJSON ./flake.lock;
  flakeNixpkgs = builtins.fetchTree flakeLock.nodes.${flakeLock.nodes.root.inputs.nixpkgs}.locked;
  inherit (import flakeNixpkgs {inherit (pkgs.stdenv.hostPlatform) system;}) alejandra;

  git = lib.getExe config.git-hooks.gitPackage;
  preCommitHook = pkgs.writeShellScript "pre-commit" ''
    exec ${lib.getExe config.git-hooks.package} run \
      --config ${config.git-hooks.configFile} --hook-stage pre-commit
  '';
in {
  languages.nix.enable = true;

  packages = [
    alejandra
    pkgs.nixd
    pkgs.yamllint
  ];

  # Trust me, you don't want to run the checks, eval is enough for basic dev
  scripts.flake-check.exec = ''
    nix flake check --no-build
  '';

  files.".vscode/settings.json" = {
    copyMode = "copy";
    json = {
      editor.defaultFormatter = "esbenp.prettier-vscode";
      editor.formatOnSave = true;
      "[nix]" = {
        editor.defaultFormatter = "jnoortheen.nix-ide";
      };
      nix.enableLanguageServer = true;
      nix.serverPath = "nixd";
      nix.formatterPath = "alejandra";
    };
  };

  files.".gram/settings.jsonc" = {
    copyMode = "copy";
    json = {
      languages.Nix = {
        language_servers = [
          "nixd"
          "!nil"
          "..."
        ];
        formatter = {
          external = {
            command = "alejandra";
            arguments = [
              "--quiet"
              "--"
            ];
          };
        };
      };
    };
  };

  git-hooks.hooks = {
    alejandra = {
      enable = true;
      package = alejandra;
      excludes = [
        "^modules/_template/"
        "^hosts/_template[.]nix$"
        "^lib/modules/tests/discovery/modules/_ignored/"
      ];
    };
  };

  # All worktrees share one hooks directory, but devenv installs a hook that points at the config
  # of the worktree that ran it last, so removing that worktree breaks every commit. Install a
  # store script instead: it needs no worktree files, and the root protects it from collection.
  tasks."devenv:git-hooks:install".exec = lib.mkForce ''
    if ! hooks="$(${git} rev-parse --path-format=absolute --git-common-dir 2>/dev/null)/hooks"; then
      echo 1>&2 "WARNING: .git not found; skipping hook installation."
      exit 0
    fi
    if [ "$(readlink "$hooks/pre-commit")" != "${preCommitHook}" ]; then
      mkdir -p "$hooks"
      rm -f "$hooks/pre-commit"
      nix-store --realise ${preCommitHook} --add-root "$hooks/pre-commit" >/dev/null
    fi
  '';

  devcontainer = {
    enable = true;
    settings.customizations.vscode.extensions = [
      "jnoortheen.nix-ide"
      "esbenp.prettier-vscode"
      "wakatime.vscode-wakatime"
    ];
  };
}
