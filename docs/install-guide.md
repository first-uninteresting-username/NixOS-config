# Install a host

This guide installs a prepared host over SSH with
[nixos-anywhere](https://github.com/nix-community/nixos-anywhere). It partitions the target with
the host's disko configuration, which **erases the target disk**.

## Prerequisites

- A source machine with Nix and flakes that can build the host.
- A target machine that boots Linux and accepts SSH as root. The ISOs from this repository do:
  the root password is `nixos`.
- A host declaration merged to `main`; see [create a host](host-creation-guide.md).
- The host's age identity in `keys.txt`, when the host sets `secretsEnable = true`.
- A disk passphrase, when the host's disko configuration declares LUKS.

## Seed the age identity

Skip this step for hosts with secrets disabled. In an empty directory on the source machine,
stage the identity at the path where the host expects it:

```bash
# Without preservation, use ./tmp/var/lib/sops-nix instead.
keys=./tmp/persist/var/lib/sops-nix
mkdir -p "$keys"
cp /path/to/keys.txt "$keys/keys.txt"
chmod 700 "$keys"
chmod 600 "$keys/keys.txt"
```

nixos-anywhere copies these permissions and makes root the owner on the target. The staged
directory holds a private key: keep it outside any Git checkout and delete it afterwards.

## Write the disk passphrase

Skip this step for hosts without LUKS in their disko configuration. In the same directory, write
the passphrase to a file without a trailing newline. Run this in Bash:

```bash
(umask 077; IFS= read -rsp "Passphrase: " p; printf %s "$p" > disk.key)
```

disko reads the passphrase from `/tmp/disk.key` on the target while it formats the disk. Keep the
local file outside any Git checkout and delete it after the installation.

## Install

Replace `HOST` with the host name and `ADDRESS` with the target's IP address or DNS name:

```bash
nix run github:nix-community/nixos-anywhere -- \
  --flake "github:first-uninteresting-username/NixOS-config#HOST" \
  --disk-encryption-keys /tmp/disk.key ./disk.key \
  --extra-files ./tmp \
  --target-host "root@ADDRESS"
```

Without LUKS, omit `--disk-encryption-keys`. Without secrets, omit `--extra-files`.

## Finish

1. Log in and run `open-docs`. Complete the steps on its imperative-steps page.
2. Regenerate the hardware report if it came from another machine; see
   [host-specific configuration](host-creation-guide.md#add-host-specific-configuration).
