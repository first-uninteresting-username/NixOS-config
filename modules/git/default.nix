# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "git";
  ids = ["git"];
  docs = ''
    Installs Git, the GitHub CLI `gh`, and Meld, which `git mergetool` opens. Pulls rebase, the
    first push of a branch sets its upstream, and Git reuses recorded conflict resolutions.

    With secrets enabled, commits carry the maintainer's identity and an SSH signature from
    `~/.ssh/id_ed25519`. `gh` reads its token from `githubTokenPath` on each run, and Git uses `gh`
    for GitHub credentials over HTTPS. `GH_TOKEN` or `GITHUB_TOKEN` in the environment takes
    precedence. Without secrets, commits use a local placeholder identity and are not signed; run
    `gh auth login` to sign in.
  '';
  imperativeSteps = {secretsEnable}:
    if !secretsEnable
    then null
    else ''
      Create a classic GitHub token at <https://github.com/settings/tokens/new> with the `repo`,
      `read:org`, `gist`, and `workflow` scopes. Store it, merge the change to `main`, then rebuild:

      ```bash
      set-secret github_pat
      ```

      GitHub marks commits as verified only when it knows the signing key. Add the host's public key
      at <https://github.com/settings/ssh/new> with the key type **Signing Key**:

      ```bash
      cat ~/.ssh/id_ed25519.pub
      ```
    '';
  state = {
    home.directories = [
      ".config/git"
      ".config/gh"
    ];
  };
  module = {
    secretsEnable,
    githubTokenPath ? "/run/secrets/github_pat",
  }: let
    # gh reads the token file itself, so services and desktop sessions that never start a
    # shell are authenticated too. An explicit GH_TOKEN or GITHUB_TOKEN still takes precedence.
    mkGh = pkgs:
      if !secretsEnable
      then pkgs.gh
      else
        pkgs.symlinkJoin {
          name = "gh-${pkgs.gh.version}";
          inherit (pkgs.gh) version meta;
          paths = [pkgs.gh];
          nativeBuildInputs = [pkgs.makeWrapper];
          postBuild = ''
            wrapProgram "$out/bin/gh" --run '
              if [ -z "''${GH_TOKEN-}''${GITHUB_TOKEN-}" ] && [ -r ${githubTokenPath} ]; then
                export GH_TOKEN="$(< ${githubTokenPath})"
              fi'
          '';
          passthru.tokenPath = githubTokenPath;
        };
  in {
    nixos = {
      pkgs,
      lib,
      userName,
      ...
    }:
      {
        programs.git.enable = lib.mkForce false;

        environment.systemPackages = [pkgs.git (mkGh pkgs)];
      }
      // lib.optionalAttrs secretsEnable {
        sops.secrets = {
          "github_pat" = {
            path = githubTokenPath;
            owner = userName;
          };
        };
      };
    home = {pkgs, ...}: {
      home.packages = with pkgs; [meld];
      programs = {
        git = {
          enable = true;
          signing = {
            format = "ssh";
            key = "~/.ssh/id_ed25519.pub";
            # Without secrets the host has no managed key to sign with.
            signByDefault = secretsEnable;
          };
          settings = {
            user = {
              name =
                if secretsEnable
                then "first-uninteresting-username"
                else "local";
              email =
                if secretsEnable
                then "janekmusin@proton.me"
                else "local@local.local";
            };
            push = {
              autoSetupRemote = true;
            };
            init.defaultBranch = "main";
            pull.rebase = true;
            rerere.enabled = true;
            merge.tool = "meld";
            mergetool.keepBackup = false;
            mergetool.trustExitCode = true;
          };
        };
        gh = {
          enable = true;
          package = mkGh pkgs;
          settings = {
            git_protocol = "https";
            prompt = "enabled";
          };
        };
      };
    };
  };
}
