# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "hocket";
  ids = ["hocket"];
  state = {
    # Settings, the stored server credentials, the cache, and logs.
    home.directories = [".config/Hocket"];
  };
  module = _: {
    home = {packages, ...}: {
      home.packages = [packages.default];
    };
  };
  # Upstream ships the desktop app for x86_64 only.
  packages = {
    lib,
    pkgs,
    system,
    ...
  }: let
    version = "0.1.1024";
  in
    lib.optionalAttrs (system == "x86_64-linux") {
      # Upstream publishes several releases a day, so this repackages the release .deb
      # instead of building the Rust core and Electron app from source.
      default = pkgs.stdenv.mkDerivation {
        pname = "hocket";
        inherit version;
        src = pkgs.fetchurl {
          url = "https://github.com/ingoau/hocket/releases/download/v${version}/Hocket-${version}-amd64.deb";
          hash = "sha256-XrZTydIa3GZrJ5JGKW9ZZFsswGBNXICCHY8JU0ug82g=";
        };
        nativeBuildInputs = [
          pkgs.autoPatchelfHook
          pkgs.dpkg
          pkgs.makeShellWrapper
          pkgs.wrapGAppsHook3
        ];
        buildInputs = [
          pkgs.alsa-lib
          pkgs.at-spi2-atk
          pkgs.cairo
          pkgs.cups
          pkgs.dbus
          pkgs.expat
          pkgs.glib
          pkgs.gtk3
          pkgs.libgbm
          pkgs.libx11
          pkgs.libxcb
          pkgs.libxcomposite
          pkgs.libxdamage
          pkgs.libxext
          pkgs.libxfixes
          pkgs.libxkbcommon
          pkgs.libxrandr
          pkgs.nspr
          pkgs.nss
          pkgs.pango
          pkgs.stdenv.cc.cc.lib
          pkgs.systemd
        ];
        # Electron loads these with dlopen.
        runtimeDependencies = [
          pkgs.libGL
          pkgs.libappindicator-gtk3
          pkgs.libnotify
          pkgs.libsecret
          (pkgs.lib.getLib pkgs.systemd)
        ];
        dontConfigure = true;
        dontBuild = true;
        dontWrapGApps = true;
        installPhase = ''
          runHook preInstall
          mkdir -p "$out/bin" "$out/lib"
          cp -r opt/Hocket "$out/lib/hocket"
          cp -r usr/share "$out/"
          rm -rf "$out/share/doc"
          substituteInPlace "$out/share/applications/hocket.desktop" \
            --replace-fail "Exec=/opt/Hocket/hocket" "Exec=hocket"
          runHook postInstall
        '';
        # wrapGAppsHook3 turns makeWrapper into the binary wrapper, which passes the
        # NIXOS_OZONE_WL expansion through literally; the shell wrapper expands it.
        postFixup = ''
          makeShellWrapper "$out/lib/hocket/hocket" "$out/bin/hocket" \
            "''${gappsWrapperArgs[@]}" \
            --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"
        '';
        passthru.updateScript = pkgs.nix-update-script {
          # Every upstream release is a pre-release, which nix-update skips unless the
          # version preference is unstable.
          extraArgs = ["--flake" "--use-github-releases" "--version=unstable"];
        };
        meta = {
          description = "Navidrome and YouTube Music client with multi-device playback";
          homepage = "https://github.com/ingoau/hocket";
          license = pkgs.lib.licenses.agpl3Only;
          sourceProvenance = [pkgs.lib.sourceTypes.binaryNativeCode];
          mainProgram = "hocket";
          platforms = ["x86_64-linux"];
        };
      };
    };
  docs = ''
    Installs Hocket, a Navidrome and YouTube Music client. The package wraps the upstream
    release `.deb`, which exists only for x86_64, so updates need no local compilation.
    Update it with `nix run .#update-packages -- hocket`. Settings and the stored server
    login persist in `~/.config/Hocket` when preservation is enabled.
  '';
}
