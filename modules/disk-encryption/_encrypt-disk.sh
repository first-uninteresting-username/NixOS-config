# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Encrypt an unmounted Btrfs partition in place. LUKS2 needs room for its header, so the
# filesystem shrinks first and grows back to the end of the partition afterwards. cryptsetup
# records its progress in the header, so a second run resumes an interrupted conversion.

device=${1:-/dev/disk/by-partlabel/disk-main-root}
# cryptsetup reserves twice the 16 MiB header. The extra space keeps the filesystem clear of it.
reserve=32M
shrink=64M

die() {
  echo "encrypt-disk: $*" >&2
  exit 1
}

[ "$(id -u)" -eq 0 ] || die "run it as root"
[ -b "$device" ] || die "$device is not a block device"
device=$(readlink -f "$device")
[ -z "$(lsblk -nro MOUNTPOINTS "$device" | tr -d '[:space:]')" ] ||
  die "$device is mounted; boot an installation ISO and run it there"

mountpoint=$(mktemp -d)
mapping=encrypt-disk-$$
cleanup() {
  if mountpoint -q "$mountpoint"; then umount "$mountpoint"; fi
  if [ -e "/dev/mapper/$mapping" ]; then cryptsetup close "$mapping"; fi
  rmdir "$mountpoint"
}
trap cleanup EXIT

if cryptsetup isLuks "$device"; then
  if cryptsetup luksDump "$device" | grep -q online-reencrypt; then
    echo "Resuming the interrupted conversion of $device."
    cryptsetup reencrypt --resume-only "$device"
  else
    echo "$device is already encrypted."
  fi
else
  [ "$(blkid -p -s TYPE -o value "$device")" = btrfs ] || die "$device holds no Btrfs filesystem"
  echo "This encrypts $device in place:"
  lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL,MODEL "$device"
  echo "Back up your data first, and keep the computer on power until it finishes."
  read -r -p "Type ENCRYPT to continue: " answer
  [ "$answer" = ENCRYPT ] || die "nothing was changed"

  echo "Checking the filesystem..."
  btrfs check --readonly "$device" || die "the filesystem has errors; nothing was changed"
  mount -t btrfs "$device" "$mountpoint"
  btrfs filesystem resize "-$shrink" "$mountpoint"
  umount "$mountpoint"

  # Batch mode skips a second confirmation, which warns about a temporary header file.
  cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size "$reserve" \
    --batch-mode --verify-passphrase "$device"
fi

echo "Enter the passphrase once more to grow the filesystem to the full partition."
cryptsetup open "$device" "$mapping"
mount -t btrfs "/dev/mapper/$mapping" "$mountpoint"
btrfs filesystem resize max "$mountpoint"
echo "Done. $device is encrypted."
