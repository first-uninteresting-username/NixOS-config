# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
{mkModule, ...}:
mkModule {
  name = "eac";
  ids = ["eac"];
  state = {
    nixos.directories = ["/var/lib/easyanticheat_eos"];
    # The launcher's login, settings, and library. Games install to ~/Games.
    home.directories = [".local/share/com.epicgames.eglv2"];
  };

  packages = {
    lib,
    pkgs,
    system,
    ...
  }: let
    # Pins from CachyOS's generic x86_64 repository. `_update.py` bumps them. The CDN holds
    # only the current versions and answers a removed file with 404, so fetchurl falls through
    # to the archive, which keeps old ones. The CDN must come first: the archive can answer any
    # file with an HTML page and status 200, which fetchurl accepts without trying the next URL.
    # mirror.cachyos.org does the same for removed files.
    cachyos = lib.mapAttrs (_: pin:
      pkgs.fetchurl {
        urls = [
          "https://cdn77.cachyos.org/repo/x86_64/cachyos/${pin.file}"
          "https://archive.cachyos.org/archive/cachyos/${pin.file}"
        ];
        inherit (pin) hash;
      }) {
      kernel = {
        file = "linux-cachyos-eac-7.3.9-1-x86_64.pkg.tar.zst";
        hash = "sha256-JaghjkGuXOTRzRzD6GvsHj2mEIbxEf8udTNBuUBxjHs=";
      };
      headers = {
        file = "linux-cachyos-eac-headers-7.3.9-1-x86_64.pkg.tar.zst";
        hash = "sha256-Ox0HmJlqeC9ym6cBy+F0kgIYy1oE5ZSG8ouDdy/Uvow=";
      };
      systemdBoot = {
        file = "systemd-boot-cachyos-signed-263_1-1-x86_64.pkg.tar.zst";
        hash = "sha256-KBh93vyXQdOQ/HLkceLXDz0mv6l9pv5kT6Kzr1iNZLE=";
      };
      signingKey = {
        file = "cachyos-eac-signing-key-1-2-any.pkg.tar.zst";
        hash = "sha256-qnr47+0KwggYoPxCMiFQckI3arqzJJusQVJN3ztLxI0=";
      };
    };
    kernelRelease = lib.head (builtins.match "linux-cachyos-eac-(.*)-x86_64\\.pkg\\.tar\\.zst" cachyos.kernel.name);
    updateScript = [
      (lib.getExe (pkgs.writeShellApplication {
        name = "eac-update";
        runtimeInputs = [pkgs.coreutils pkgs.gnutar pkgs.python3 pkgs.zstd];
        text = ''exec python3 ${./_update.py} "$@"'';
      }))
    ];

    kernel = pkgs.callPackage ./_kernel.nix {
      src = cachyos.kernel;
      inherit (cachyos) headers;
      version = lib.head (lib.splitString "-" kernelRelease);
      modDirVersion = "${kernelRelease}-cachyos-eac";
      configfile = ./_sources/kernel-config;
      inherit updateScript;
      # Otherwise callPackage passes nixpkgs' own pkgs.kernelPatches set.
      kernelPatches = [];
    };

    # CachyOS's systemd-boot and the CA that signed it and the kernel, as shipped.
    bootFiles = pkgs.runCommand "cachyos-eac-boot-files" {nativeBuildInputs = [pkgs.zstd];} ''
      tar --zstd -xf ${cachyos.systemdBoot} usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed
      tar --zstd -xf ${cachyos.signingKey} usr/share/cachyos-eac
      install -Dm444 usr/lib/systemd/boot/efi/systemd-bootx64.efi.signed \
        $out/lib/systemd-bootx64.efi
      install -Dm444 -t $out/share/cachyos-eac usr/share/cachyos-eac/*
    '';

    # CachyOS's checker, with its boot file check pointed at this module's ESP layout.
    status = let
      rev = "a34509d12702545b5b4c9422f7da108f4173fa83";
    in
      pkgs.stdenvNoCC.mkDerivation {
        pname = "eac-status";
        version = "0-unstable-2026-12-02";
        src = pkgs.fetchurl {
          url = "https://raw.githubusercontent.com/CachyOS/CachyOS-Settings/${rev}/usr/bin/eac-status";
          hash = "sha256-Le1O7uu0VkMkOzCEA3BjjPuG+LAoNa8uHxaYX5R/B+M=";
        };
        dontUnpack = true;
        nativeBuildInputs = [pkgs.makeWrapper];
        installPhase = ''
          install -Dm755 $src $out/bin/eac-status
          substituteInPlace $out/bin/eac-status \
            --replace-fail /usr/share/cachyos-eac/cachyos-eac-ca.crt \
              ${bootFiles}/share/cachyos-eac/cachyos-eac-ca.crt \
            --replace-fail EFI/cachyos-eac/ EFI/nixos-eac/ \
            --replace-fail 'sudo eac-setup boot' 'run0 eac-reboot' \
            --replace-fail $'\ncheck_boot_files\n' $'\nsource ${./_eac-status-nixos.sh}\ncheck_nixos_boot_files\n'
          patchShebangs $out/bin/eac-status
          wrapProgram $out/bin/eac-status --prefix PATH : ${lib.makeBinPath [
            pkgs.coreutils
            pkgs.diffutils
            pkgs.gawk
            pkgs.gnugrep
            pkgs.gnused
            pkgs.gzip
            pkgs.libiconv
            pkgs.openssl
            pkgs.sbctl
            pkgs.sbsigntool
            pkgs.systemd
            pkgs.tpm2-tools
          ]}
        '';
        meta = {
          description = "Check the running system against Easy Anti-Cheat Linux v2's requirements";
          homepage = "https://github.com/CachyOS/CachyOS-Settings";
          license = lib.licenses.gpl3Only;
          mainProgram = "eac-status";
        };
      };

    tools = pkgs.stdenvNoCC.mkDerivation {
      pname = "eac-tools";
      version = "1";
      dontUnpack = true;
      nativeBuildInputs = [pkgs.makeWrapper];
      installPhase = ''
        mkdir -p $out/libexec
        { echo '#!${lib.getExe pkgs.python3}'; cat ${./_eac-boot.py}; } > $out/libexec/eac-boot
        chmod +x $out/libexec/eac-boot
        wrapProgram $out/libexec/eac-boot \
          --prefix PATH : ${lib.makeBinPath [pkgs.util-linux]}

        mkdir -p $out/bin
        script() {
          { echo '#!${pkgs.runtimeShell}'; echo 'set -euo pipefail'; cat "$2"; } > $out/bin/$1
          chmod +x $out/bin/$1
        }
        script eac-reboot ${./_eac-reboot.sh}
        script eac-enroll-keys ${./_eac-enroll-keys.sh}
        wrapProgram $out/bin/eac-reboot \
          --prefix PATH : ${lib.makeBinPath [pkgs.efibootmgr pkgs.gnused pkgs.systemd]} \
          --set-default EAC_LABEL "NixOS EAC"
        wrapProgram $out/bin/eac-enroll-keys \
          --prefix PATH : ${lib.makeBinPath [pkgs.coreutils pkgs.diffutils pkgs.jq pkgs.sbctl]} \
          --set EAC_CA_DER ${bootFiles}/share/cachyos-eac/cachyos-eac-ca.der
      '';
    };
  in
    lib.optionalAttrs (system == "x86_64-linux") {
      default = tools;
      boot-files = bootFiles;
      inherit kernel status;
    };

  checks = {
    self,
    lib,
    pkgs,
    system,
    packages,
    ...
  }:
    lib.optionalAttrs (system == "x86_64-linux") {
      boot = import ./_checks/boot.nix {inherit self pkgs packages;};
    };

  module = _: {
    nixos = {
      config,
      extendModules,
      lib,
      packages,
      pkgs,
      userName,
      ...
    }: let
      directory = "nixos-eac";
      label = "NixOS EAC";
      isEac = lib.elem "eac" config.system.nixos.tags;

      # Epic's service binary is also its own installer. NixOS runs only the service half,
      # through nix-ld, so that the service can replace its copy in /usr/local/bin when a game
      # ships a newer one. Epic republishes this URL in place.
      easyanticheatEos = pkgs.stdenvNoCC.mkDerivation {
        pname = "easyanticheat-eos";
        version = "0-unstable-2026-12-02";
        src = pkgs.fetchurl {
          url = "https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup";
          hash = "sha256-98oWSxibiBl+2KcEG65UMQ9R2FntJoU8g3A+G+jUWAw=";
        };
        dontUnpack = true;
        installPhase = "install -Dm555 $src $out/bin/easyanticheat_eos";
        dontFixup = true;
        meta = {
          description = "Easy Anti-Cheat Linux v2 service";
          homepage = "https://easy.ac";
          license = lib.licenses.unfree;
          platforms = ["x86_64-linux"];
          sourceProvenance = [lib.sourceTypes.binaryNativeCode];
        };
      };

      # Modules that the normal kernel loads but CachyOS's does not ship (out-of-tree or not
      # configured) stay unloaded on the EAC path instead of failing systemd-modules-load.
      modulesLoad =
        pkgs.runCommand "eac-modules-load.conf" {
          nativeBuildInputs = [pkgs.kmod];
          modules = config.environment.etc."modules-load.d/nixos.conf".source;
        } ''
          while read -r module; do
            case "$module" in
              "" | "#"*) echo "$module" ;;
              *)
                if modinfo -b ${packages.kernel} -k ${packages.kernel.modDirVersion} "$module" >/dev/null 2>&1; then
                  echo "$module"
                else
                  echo "eac: CachyOS's kernel has no module $module; the EAC path does not load it" >&2
                fi
                ;;
            esac
          done < "$modules" > $out
        '';

      # The EAC path: this configuration on CachyOS's signed kernel with the options that Easy
      # Anti-Cheat Linux v2 requires. Unlike a specialisation, Limine's menu does not list it:
      # starting it from Limine would skip the signed boot chain.
      eacSystem =
        (extendModules {
          modules = [
            {
              system.nixos.tags = ["eac"];
              environment.etc."modules-load.d/nixos.conf" = lib.mkForce {source = modulesLoad;};
            }
          ];
        }).config.system.build.toplevel;
    in {
      config = lib.mkMerge [
        {
          environment.systemPackages = [packages.default packages.status];
        }

        (lib.mkIf (!isEac) {
          system.systemBuilderCommands = "ln -s ${eacSystem} $out/eac";
          boot.loader.limine.extraInstallCommands = ''
            ${packages.default}/libexec/eac-boot \
              --esp ${lib.escapeShellArg config.boot.loader.efi.efiSysMountPoint} \
              --directory ${directory} \
              --label ${lib.escapeShellArg label} \
              --generations 1 \
              --systemd-boot ${packages.boot-files}/lib/systemd-bootx64.efi \
              --efibootmgr ${lib.getExe pkgs.efibootmgr} \
              || echo "eac: installing the EAC boot path failed; the normal boot is unaffected" >&2
          '';
        })

        (lib.mkIf isEac {
          boot = {
            kernelPackages = lib.mkForce (pkgs.linuxPackagesFor packages.kernel);
            # Locally built modules are unsigned, and the kernel refuses them.
            extraModulePackages = lib.mkForce [];
            # The machine's hardware list names modules for many kernels; CachyOS has built
            # some of them in or not at all.
            initrd.allowMissingModules = true;
            kernelParams = [
              "lockdown=integrity"
              "iommu.passthrough=0"
              "intel_iommu=on"
              "module.sig_enforce=1"
              "sysctl.kernel.kexec_load_disabled=1"
            ];
          };
          security.lsm = lib.mkForce ["landlock" "lockdown" "yama" "integrity" "bpf"];

          # Epic's native launcher, which installs and starts Fortnite. Its runtime has its
          # own /usr, so the read-only bind shows a game's EAC setup the installed service
          # binary; an install through pkexec cannot work inside that sandbox. That /usr is
          # read-only, so bwrap needs the mount point to exist in it. Steam's buildRuntimeEnv
          # sets extraBuildCommands itself and only passes extraBuildCommandsMulti through.
          users.users.${userName}.packages = [
            ((pkgs.epic-games-launcher.override {
                steam =
                  pkgs.steam
                  // {
                    buildRuntimeEnv = args:
                      pkgs.steam.buildRuntimeEnv (args
                        // {
                          extraBuildCommandsMulti = ''
                            mkdir -p $out/usr/local/bin
                          '';
                        });
                  };
              }).overrideAttrs (old: {
                extraBwrapArgs = (old.extraBwrapArgs or []) ++ ["--ro-bind-try /usr/local/bin /usr/local/bin"];
              }))
          ];

          # Epic's units, as its installer writes them, but starting the binary from a
          # writable copy: the service replaces that copy when a game ships a newer one.
          programs.nix-ld.enable = true;
          systemd = {
            tmpfiles.rules = [
              "d /usr/local/bin 0755 root root -"
              "C /usr/local/bin/easyanticheat_eos 0755 root root - ${easyanticheatEos}/bin/easyanticheat_eos"
            ];
            sockets.easyanticheat_eos = {
              description = "Easy Anti-Cheat (Epic Online Services) - starts the anti-cheat service when a protected game launches";
              documentation = ["https://easy.ac"];
              wantedBy = ["sockets.target"];
              socketConfig.ListenSequentialPacket = "@easyanticheat_eos";
            };
            targets.sockets.upholds = ["easyanticheat_eos.socket"];
            services = let
              environment = {
                NIX_LD = "${pkgs.glibc}/lib/ld-linux-x86-64.so.2";
                NIX_LD_LIBRARY_PATH = lib.makeLibraryPath [pkgs.systemd pkgs.stdenv.cc.cc.lib];
              };
            in {
              easyanticheat_eos = {
                description = "Easy Anti-Cheat (Epic Online Services)";
                documentation = ["https://easy.ac"];
                requires = ["easyanticheat_eos.socket"];
                startLimitIntervalSec = 10;
                startLimitBurst = 20;
                environment = environment // {EAC_MODE_SERVICE = "1";};
                serviceConfig = {
                  ExecStart = "/usr/local/bin/easyanticheat_eos";
                  Type = "notify";
                  NotifyAccess = "main";
                  NonBlocking = true;
                  TimeoutStartSec = 10;
                };
              };
              # The service only talks to users listed in /var/lib/easyanticheat_eos.
              easyanticheat_eos-authorize = {
                description = "Authorize ${userName} for Easy Anti-Cheat";
                wantedBy = ["multi-user.target"];
                after = ["systemd-tmpfiles-setup.service"];
                # Not before the socket: basic.target waits for sockets, and this unit for
                # basic.target, so systemd would drop a job to break the cycle.
                before = ["easyanticheat_eos.service"];
                inherit environment;
                serviceConfig = {
                  Type = "oneshot";
                  RemainAfterExit = true;
                  ExecStart = "/usr/local/bin/easyanticheat_eos authorizeuser --uid=${toString config.users.users.${userName}.uid}";
                };
              };
            };
          };
        })
      ];
    };
  };

  docs = ''
    Adds a boot path that meets Easy Anti-Cheat Linux v2's requirements, for games such as
    Fortnite, next to the normal Limine boot. The firmware starts CachyOS's signed
    systemd-boot from its own boot entry ("NixOS EAC"), which starts CachyOS's signed
    `linux-cachyos-eac` kernel with this generation's initrd and userspace. Epic lists
    CachyOS's EAC CA as a well-known key. Nothing in that chain is signed locally.

    Each generation's `eac` system (linked from its toplevel) runs the same configuration
    with these changes: CachyOS's kernel without locally built modules, lockdown in
    integrity mode, the IOMMU on without passthrough, enforced module signatures, kexec
    disabled, the BPF LSM, and Epic's Easy Anti-Cheat service. Modules that CachyOS's kernel
    does not ship stay unloaded there.

    After each boot loader install, `eac-boot` copies the kernel, initrd, and systemd-boot to
    `EFI/nixos-eac` on the ESP and writes a `loader/entries/nixos-eac-*.conf` entry. It does so
    only for the default generation, because the ESP also holds Limine's ten. The firmware entry
    is appended to BootOrder behind the normal entry, because some firmware deletes entries that
    BootOrder does not list; `eac-reboot` starts it once through BootNext.

    With the theme module, a generated wallpaper swaps its red, orange, and yellow for blue
    and cyan on the EAC path, which shows at a glance which path is running.

    Epic's native Epic Games Launcher is only installed on the EAC path. Its login and
    settings persist; games install to ~/Games.

    Commands, run as root: `eac-enroll-keys` enrolls the CachyOS EAC CA, `eac-reboot`
    boots the EAC path once, and `eac-status` (CachyOS's checker) checks the result. Do not
    run `nixos-rebuild switch` while on the EAC path: it activates the normal kernel's
    modules. Use `nixos-rebuild boot`.
  '';

  imperativeSteps = ''
    1. In the firmware settings, enable the TPM (AMD CPU fTPM, Intel PTT) and the IOMMU,
       clear the Secure Boot keys to enter Setup Mode, and keep Secure Boot disabled.
    2. Boot normally and run `run0 eac-enroll-keys`. It enrolls sbctl's keys with
       Microsoft's and the CachyOS EAC CA, then signs Limine. Use it instead of the
       `sbctl enroll-keys` command in the bootloader steps, which leaves out the CachyOS CA.
    3. Enable Secure Boot in the firmware settings and boot normally.
    4. Run `run0 eac-reboot`. On the EAC path, run `run0 eac-status`; every check except the
       AMD GPU IOMMU warning should pass.
    5. Start Fortnite from the Epic Games Launcher.
  '';
}
