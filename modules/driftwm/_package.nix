# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Follows nix/package.nix in the driftwm repository.
{
  lib,
  fetchFromGitHub,
  libdisplay-info,
  libdrm,
  libgbm,
  libglvnd,
  libinput,
  libx11,
  libxcb,
  libxcursor,
  libxi,
  libxkbcommon,
  libxrandr,
  nix-update-script,
  pkg-config,
  rustPlatform,
  seatd,
  systemd,
  wayland,
  wayland-protocols,
}: let
  runtimeLibs = [
    libdisplay-info
    libdrm
    libgbm
    libglvnd
    libinput
    libx11
    libxcb
    libxcursor
    libxi
    libxkbcommon
    libxrandr
    seatd
    systemd
    wayland
  ];
in
  rustPlatform.buildRustPackage (finalAttrs: {
    pname = "driftwm";
    version = "0.24.0";

    src = fetchFromGitHub {
      owner = "malbiruk";
      repo = "driftwm";
      tag = "v${finalAttrs.version}";
      hash = "sha256-l5Qjo+p0AviavO0ISHJht6UL/4cxwrrbfr8Y1c0VA48=";
    };
    cargoHash = "sha256-W6Y8bVab96eTOaqLHBOCZbvuPQmQBDQqZDgscuEGI0w=";

    nativeBuildInputs = [pkg-config];
    buildInputs = [wayland-protocols] ++ runtimeLibs;

    # Upstream's CI runs the suite, which needs a GPU for its pixel tests.
    doCheck = false;

    postInstall = ''
      install -Dm755 resources/driftwm-session $out/bin/driftwm-session
      install -Dm644 resources/driftwm.desktop $out/share/wayland-sessions/driftwm.desktop
      install -Dm644 resources/driftwm-portals.conf $out/share/xdg-desktop-portal/driftwm-portals.conf
      install -Dm644 resources/driftwm.service $out/lib/systemd/user/driftwm.service
      install -Dm644 resources/driftwm-shutdown.target $out/lib/systemd/user/driftwm-shutdown.target

      substituteInPlace $out/share/wayland-sessions/driftwm.desktop \
        --replace-fail "Exec=driftwm-session" "Exec=$out/bin/driftwm-session"
      substituteInPlace $out/lib/systemd/user/driftwm.service \
        --replace-fail "ExecStart=driftwm" "ExecStart=$out/bin/driftwm"
    '';

    # The binary loads several of these with dlopen.
    postFixup = ''
      patchelf --add-rpath "${lib.makeLibraryPath runtimeLibs}" $out/bin/driftwm
    '';

    passthru = {
      providedSessions = ["driftwm"];
      updateScript = nix-update-script {extraArgs = ["--flake"];};
    };

    meta = {
      description = "Trackpad-first infinite canvas Wayland compositor";
      homepage = "https://github.com/malbiruk/driftwm";
      license = lib.licenses.gpl3Plus;
      mainProgram = "driftwm";
      platforms = ["x86_64-linux" "aarch64-linux"];
    };
  })
