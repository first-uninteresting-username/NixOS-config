# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "freehand";
  ids = ["freehand"];
  state = {
    # Sign-ins, settings, sessions, transcripts and snapshots ($FREEHAND_HOME).
    home.directories = [".freehand"];
  };
  module = _: {
    home = {packages, ...}: {
      home.packages = [packages.default];
    };
  };
  packages = {pkgs, ...}: let
    inherit (pkgs) lib python3Packages;

    # Freehand requires anthropic <2: the 2.x SDK changes API-key authentication.
    anthropic = python3Packages.anthropic.overridePythonAttrs (_: rec {
      version = "1.17.0";
      src = pkgs.fetchPypi {
        pname = "anthropic";
        inherit version;
        hash = "sha256-3Pd6dN3omp/RJAX8p5iwEnJaEH98lIhFQjSnTidcIWM=";
      };
      doCheck = false;
    });
  in {
    default = python3Packages.buildPythonApplication rec {
      pname = "freehand";
      version = "0.1.5";
      pyproject = true;

      src = pkgs.fetchFromGitHub {
        owner = "microsoft";
        repo = "FreeHand";
        tag = "v${version}";
        hash = "sha256-dmyw5A4gMvWS39Z15o/U+H92z6XePCk11onMnrd+0hg=";
      };

      build-system = [python3Packages.setuptools];
      dependencies = [
        anthropic
        python3Packages.prompt-toolkit
        python3Packages.rich
      ];

      # The agent's bash tool and the checkpoint snapshots call these from PATH.
      makeWrapperArgs = [
        "--suffix"
        "PATH"
        ":"
        (lib.makeBinPath [pkgs.bash pkgs.git])
      ];

      pythonImportsCheck = ["freehand"];

      passthru.updateScript = pkgs.nix-update-script {extraArgs = ["--flake"];};

      meta = {
        description = "Agent harness that gives the model one bash tool and its own context";
        homepage = "https://microsoft.github.io/FreeHand/";
        changelog = "https://github.com/microsoft/FreeHand/blob/v${version}/CHANGELOG.md";
        license = lib.licenses.mit;
        mainProgram = "freehand";
        platforms = lib.platforms.linux;
      };
    };
  };
  docs = ''
    Installs the Freehand CLI and its web interface (`freehand web`), built from the tagged
    upstream source. Freehand pins the Anthropic SDK below 2.x, so the package carries its own
    1.x build of it. `freehand update` upgrades only uv installations; update this package with
    `nix run .#update-packages -- freehand`. Freehand has no sandbox: the model's commands run
    with the user's permissions. Sign-ins, sessions and snapshots in `~/.freehand` persist
    when preservation is enabled.
  '';
  imperativeSteps = ''
    Run `freehand login` to continue with a ChatGPT plan, or `freehand login openai` or
    `freehand login anthropic` for an API key.
  '';
}
