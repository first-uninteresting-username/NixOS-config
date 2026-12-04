# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Enroll the CachyOS EAC CA in db next to sbctl's own keys and Microsoft's, then reinstall the
# boot loader so that Limine is signed with the enrolled key. Runs once; a second run is a no-op.

if [ "$(id -u)" -ne 0 ]; then
  echo "eac-enroll-keys: run it as root, for example: run0 eac-enroll-keys" >&2
  exit 1
fi

keys=/var/lib/sbctl/keys
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

status=$(sbctl status --json)
setup_mode=$(jq -r '.setup_mode' <<<"$status")
secure_boot=$(jq -r '.secure_boot' <<<"$status")

if [ "$setup_mode" != true ]; then
  # In user mode, db only changes when sbctl's KEK is enrolled. sbctl does not deduplicate
  # certificates and firmware space is limited, so check db first.
  sbctl --disable-landlock --quiet export-enrolled-keys --dir "$tmp/enrolled" >/dev/null
  for der in "$tmp"/enrolled/DB/*.der; do
    if [ -f "$der" ] && cmp -s "$der" "$EAC_CA_DER"; then
      echo "The CachyOS EAC CA is already enrolled."
      exit 0
    fi
  done
fi

if [ ! -d "$keys" ]; then
  sbctl create-keys
fi
install -Dm644 "$EAC_CA_DER" "$keys/custom/db/cachyos-eac-ca.der"

if [ "$setup_mode" = true ]; then
  # Without --firmware-builtin: on Gigabyte and ASUS boards it enrolls duplicate entries that
  # make the firmware refuse every image once Secure Boot is on.
  sbctl enroll-keys --microsoft --custom
elif sbctl enroll-keys --append --partial db --custom --ignore-immutable; then
  :
else
  echo "eac-enroll-keys: the firmware rejected the change, so sbctl's KEK is not enrolled." >&2
  echo "Clear the Secure Boot keys in the firmware settings (Setup Mode) and run this again." >&2
  exit 1
fi

echo "Signing Limine with the enrolled keys..."
/run/current-system/bin/switch-to-configuration boot

if [ "$secure_boot" != true ]; then
  echo "Done. Enable Secure Boot in the firmware settings, then run: run0 eac-reboot"
else
  echo "Done. Boot the EAC path with: run0 eac-reboot"
fi
