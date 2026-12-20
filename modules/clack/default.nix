# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "clack";
  ids = ["clack"];
  state = {
    # Sign-in, workspaces, UI state and the settings of its Slick and Taut plugins.
    home.directories = [".config/clack"];
  };
  module = _: {
    home = {packages, ...}: {
      home.packages = [packages.default];
    };
  };
  packages = {pkgs, ...}: let
    inherit (pkgs) lib;
    pname = "clack";
    version = "0.1.0-alpha.187";
    sources = lib.mapAttrs (_: source:
      pkgs.fetchurl {
        url = "https://github.com/some-du6e/clack/releases/download/v${version}/Clack-${version}-${source.arch}.AppImage";
        inherit (source) hash;
      }) {
      x86_64-linux = {
        arch = "x86_64";
        hash = "sha256-uT1nFwwRGSWaUh7xAhZ1sBfIbBn7HCKHsMe76uYJ168=";
      };
      aarch64-linux = {
        arch = "aarch64";
        hash = "sha256-oqI/JHiQtko9l5vXn9KWze4Mw0jgxKWHQW7VleFhHGE=";
      };
    };

    src = sources.${pkgs.stdenv.hostPlatform.system};
    contents = pkgs.appimageTools.extract {inherit pname version src;};

    updateScript = pkgs.writeShellApplication {
      name = "clack-update";
      runtimeInputs = [pkgs.nix-update];
      # Every upstream release is a pre-release, which nix-update skips unless the
      # version preference is unstable.
      text = ''
        nix-update --flake "$UPDATE_NIX_ATTR_PATH" --use-github-releases --version=unstable \
          --override-filename modules/clack/default.nix \
          --subpackage sources.x86_64-linux --subpackage sources.aarch64-linux
      '';
    };
  in {
    default = pkgs.appimageTools.wrapType2 {
      inherit pname version src;
      extraInstallCommands = ''
        install -Dm644 ${contents}/clack.desktop "$out/share/applications/clack.desktop"
        cp -r ${contents}/usr/share/icons "$out/share/icons"
      '';
      passthru = {
        inherit sources;
        updateScript = [(lib.getExe updateScript)];
      };
      meta = {
        description = "Native Slack client that runs Slick and Taut plugins";
        homepage = "https://github.com/some-du6e/clack";
        license = lib.licenses.mit;
        sourceProvenance = [lib.sourceTypes.binaryNativeCode];
        mainProgram = "clack";
        platforms = builtins.attrNames sources;
      };
    };
  };
  docs = ''
    Installs Clack, a native Slack client written in Go that runs Slick and Taut plugins, from
    the upstream AppImage for x86_64 and aarch64 Linux. It sits beside Slick: the `slick`
    module stays the default `slack://` handler, so links open in Slick. Update it with
    `nix run .#update-packages -- clack`. Sign-in, workspaces and plugin settings persist in
    `~/.config/clack` when preservation is enabled.
  '';
}
