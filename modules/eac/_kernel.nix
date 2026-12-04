# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# CachyOS's signed EAC kernel, repackaged for boot.kernelPackages.
#
# The vmlinuz carries CachyOS's Authenticode signature, and every module carries an appended
# signature from a key built into this exact vmlinuz. Both stay byte for byte as shipped, so
# the derivation has no fixup phase.
{
  lib,
  stdenvNoCC,
  kmod,
  zstd,
  # The kernel's package and the headers package that ships its build config.
  src,
  headers,
  version,
  # The release in /lib/modules, e.g. "7.3.7-3-cachyos-eac".
  modDirVersion,
  # The build config, vendored so that evaluation needs no import from derivation.
  # The build fails when it no longer matches the headers package.
  configfile,
  updateScript,
  # NixOS's boot.kernelPackages always passes these through kernel.override.
  kernelPatches ? [],
  randstructSeed ? "",
  features ? {},
}:
assert lib.assertMsg (kernelPatches == []) "eac: boot.kernelPatches cannot apply to CachyOS's signed kernel.";
assert lib.assertMsg (randstructSeed == "") "eac: boot.kernel.randstructSeed cannot apply to CachyOS's signed kernel."; let
  # The same interface as nixpkgs' kernel.config.
  config = let
    values = lib.listToAttrs (lib.concatMap (line: let
      match = builtins.match "(CONFIG_[^=]+)=(.*)" line;
    in
      lib.optional (match != null) {
        name = builtins.elemAt match 0;
        value = lib.removePrefix "\"" (lib.removeSuffix "\"" (builtins.elemAt match 1));
      }) (lib.splitString "\n" (builtins.readFile configfile)));
  in
    rec {
      isSet = attr: values ? "CONFIG_${attr}";
      getValue = attr: values."CONFIG_${attr}" or null;
      isYes = attr: getValue attr == "y";
      isNo = attr: getValue attr == "n";
      isModule = attr: getValue attr == "m";
      isEnabled = attr: isModule attr || isYes attr;
      isDisabled = attr: !(isSet attr) || isNo attr;
    }
    // values;
in
  stdenvNoCC.mkDerivation {
    pname = "linux-cachyos-eac";
    inherit version;

    dontUnpack = true;
    nativeBuildInputs = [kmod zstd];

    installPhase = ''
      runHook preInstall

      tree=usr/lib/modules/${modDirVersion}
      tar --zstd -xf ${headers} $tree/build/.config
      if ! cmp -s <(grep '^CONFIG_' $tree/build/.config) ${configfile}; then
        echo "modules/eac/_sources/kernel-config does not match the headers package." >&2
        echo "Run: nix run .#update-packages -- eac-kernel" >&2
        exit 1
      fi

      mkdir -p $out/lib/modules
      tar --zstd -xf ${src} -C $out/lib/modules --strip-components=3 $tree
      mv $out/lib/modules/${modDirVersion}/vmlinuz $out/bzImage
      rm -f $out/lib/modules/${modDirVersion}/pkgbase
      chmod -R u+w $out/lib/modules
      # Arch runs depmod at install time; it only writes index files.
      depmod -b $out ${modDirVersion}

      # nixpkgs' module aggregation expects these certificate files. CachyOS's module key is
      # built into the vmlinuz, so they stay empty.
      cd $out/lib/modules/${modDirVersion}
      touch modules.cer
      comm -13 <(LC_ALL=C sort modules.order) \
        <(find . -name '*.ko*' -printf '%P\n' | sed -E 's/\.zst$//' | LC_ALL=C sort) \
        | sed 's/$/.cer/' | xargs -r touch

      runHook postInstall
    '';

    dontFixup = true;

    passthru = {
      inherit modDirVersion config configfile updateScript;
      # NixOS reads these to check what the kernel supports; CachyOS's build fixes them.
      features =
        {
          ia32Emulation = config.isYes "IA32_EMULATION";
          efiBootStub = config.isYes "EFI_STUB";
        }
        // features;
      baseVersion = lib.versions.pad 3 version;
      kernelOlder = lib.versionOlder version;
      kernelAtLeast = lib.versionAtLeast version;
      isZen = false;
      isHardened = false;
      isLibre = false;
      target = "bzImage";
      buildDTBs = false;
      dev = throw "eac: CachyOS's signed kernel has no headers for building modules.";
    };

    meta = {
      description = "CachyOS's Secure Boot signed kernel for Easy Anti-Cheat Linux v2";
      homepage = "https://wiki.cachyos.org/configuration/easy_anti_cheat/";
      license = lib.licenses.gpl2Only;
      platforms = ["x86_64-linux"];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
    };
  }
