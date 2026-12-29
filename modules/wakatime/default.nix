# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "wakatime";
  ids = ["IDE"];
  docs = ''
    Reports coding time to Hackatime for every editor selected with the `IDE` ID. It installs
    `wakatime-cli`; the Gram, Kate, and Claude Code plugins use the one on PATH. With secrets
    enabled, sops writes `~/.wakatime.cfg` with the Hackatime API URL and key.
    Run `canistopcoding` to print today's total.

    Human activity is logged everywhere, but AI coding heartbeats (parsed from Claude, Codex,
    Cursor, and similar transcripts) are reported only inside `~/Agents/Projects`; the
    `exclude_ai` rule drops them everywhere else. The overlay patches `exclude_ai` to also
    match the working directory of AI session heartbeats (such as `Claude <session>`), which
    have no file path, and exports the patched build as the `wakatime` package. `exclude_ai`
    needs wakatime-cli 2.27.1 or later, so evaluation fails if nixpkgs ships an older release.
  '';
  # Exported so CI builds the overlaid release (and runs its tests) whenever this module changes.
  imperativeSteps = {secretsEnable}:
    if !secretsEnable
    then null
    else ''
      Copy the API key from the settings at <https://hackatime.hackclub.com> and store it. Merge the
      change to `main`, then rebuild:

      ```bash
      set-secret wakatime_api_key
      ```
    '';
  packages = {pkgs, ...}: {default = import ./_package.nix pkgs;};
  checks = {
    pkgs,
    lib,
    packages,
    system,
    ...
  }:
    {
      # `exclude_ai` is silently ignored before 2.27.1.
      exclude-ai-support = pkgs.runCommand "wakatime-exclude-ai-support" {} ''
        export HOME=$TMPDIR
        version=$(${pkgs.lib.getExe packages.default} --version)
        version=''${version#v}
        echo "wakatime-cli $version"
        [ "$(printf '%s\n' 2.27.1 "$version" | sort -V | head -n1)" = 2.27.1 ]
        touch "$out"
      '';
    }
    # The VM check needs KVM, which CI only provides on x86_64-linux.
    // lib.optionalAttrs (system == "x86_64-linux") (let
      fixture = import ./_checks/exclude-ai.nix {
        inherit pkgs;
        package = packages.default;
      };
    in {
      exclude-ai-sessions = fixture.check;
      exclude-ai-sessions-regression = import ../../lib/checks/expect-regression.nix {inherit pkgs;} {
        test = fixture.regression;
        marker = "wakatime-exclude-ai-session";
      };
    });
  state = {
    home.directories = [".wakatime"];
  };
  module = {secretsEnable}: {
    nixos = {
      lib,
      config,
      userName,
      ...
    }: let
      home = config.users.users.${userName}.home;
    in
      {
        nixpkgs.overlays = [(_: prev: {wakatime-cli = import ./_package.nix prev;})];
      }
      // lib.optionalAttrs secretsEnable {
        sops = {
          secrets."wakatime_api_key" = {};
          templates.".wakatime.cfg" = {
            # wakatime-cli falls back to regexp2 for the lookahead.
            content = ''
              [settings]
              api_url = https://hackatime.hackclub.com/api/hackatime/v1
              api_key = ${config.sops.placeholder.wakatime_api_key}
              heartbeat_rate_limit_seconds = 1
              exclude_ai = ^(?!${lib.escapeRegex "${home}/Agents/Projects"}(/|$))
            '';
            path = "${home}/.wakatime.cfg";
            owner = userName;
            group = userName;
            mode = "0400";
          };
        };
      };
    home = {pkgs, ...}: {
      home = {
        packages = [pkgs.wakatime-cli];
        shellAliases.canistopcoding = "wakatime-cli --today";
      };
    };
  };
}
