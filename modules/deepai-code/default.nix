# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "deepai-code";
  ids = ["deepai-code"];
  state = {
    # Window state and settings, then the bundled local server's data.
    home.directories = [".config/deepai-code-v2" ".deepai-code"];
  };
  module = _: {
    home = {packages, ...}: {
      home.packages = [packages.default];
    };
  };
  packages = {pkgs, ...}: let
    inherit (pkgs) lib;
    pname = "deepai-code";
    version = "0.3.57";
    sources = lib.mapAttrs (_: source:
      pkgs.fetchurl {
        url = "https://downloads.deepai.org/deepai-code/releases/DeepAI-Code-${version}-${source.arch}.AppImage";
        inherit (source) hash;
      }) {
      x86_64-linux = {
        arch = "x86_64";
        hash = "sha256-zBSvmtPqkQeoz+3lwyBWBCpwjf4uZzc2gXw//Ero4BE=";
      };
      aarch64-linux = {
        arch = "arm64";
        hash = "sha256-tbWafbcf9RzmQL7pP6r1kuGhug7ePwlRvU0f7pUuyjw=";
      };
    };

    # The flake's package set rejects unfree packages; allow only this one.
    unfreePkgs = import pkgs.path {
      inherit (pkgs.stdenv.hostPlatform) system;
      config.allowUnfreePredicate = package: lib.getName package == pname;
    };

    src = sources.${pkgs.stdenv.hostPlatform.system};
    contents = unfreePkgs.appimageTools.extractType2 {inherit pname version src;};

    # DeepAI publishes no release list, only electron-updater's latest-linux.yml manifest.
    updateScript = pkgs.writeShellApplication {
      name = "deepai-code-update";
      runtimeInputs = [pkgs.curl pkgs.nix-update pkgs.yq-go];
      text = ''
        version=$(curl -fsSL \
          https://downloads.deepai.org/deepai-code/releases/latest-linux.yml | yq .version)
        nix-update --flake "$UPDATE_NIX_ATTR_PATH" --version "$version" \
          --override-filename modules/deepai-code/default.nix \
          --subpackage sources.x86_64-linux --subpackage sources.aarch64-linux
      '';
    };
  in {
    default = unfreePkgs.appimageTools.wrapType2 {
      inherit pname version src;
      extraInstallCommands = ''
        install -Dm644 ${contents}/deepai-code.desktop \
          "$out/share/applications/deepai-code.desktop"
        substituteInPlace "$out/share/applications/deepai-code.desktop" \
          --replace-fail 'Exec=AppRun' 'Exec=deepai-code'
        cp -r ${contents}/usr/share/icons "$out/share/icons"
      '';
      passthru = {
        inherit sources;
        updateScript = [(lib.getExe updateScript)];
      };
      meta = {
        description = "DeepAI's desktop app for coding agents";
        homepage = "https://deepai.org/chat/ai-code";
        license = lib.licenses.unfree;
        sourceProvenance = [lib.sourceTypes.binaryNativeCode];
        mainProgram = "deepai-code";
        platforms = builtins.attrNames sources;
      };
    };
  };
  docs = ''
    Installs the DeepAI Code desktop app from DeepAI's prebuilt AppImage for x86_64 and
    aarch64 Linux. It is proprietary; the package alone is allowed as unfree. The app's own
    updater does not work from the Nix store, so updates come from the pinned version.
    `nix run .#update-packages -- deepai-code` reads DeepAI's `latest-linux.yml` manifest and
    bumps the version and both hashes. Settings in `~/.config/deepai-code-v2` and the local
    server's data in `~/.deepai-code` persist when preservation is enabled.
  '';
  imperativeSteps = ''
    Open DeepAI Code and sign in with a DeepAI account. Connect other providers, such as a
    Claude or ChatGPT plan, under **Settings → Providers**.
  '';
}
