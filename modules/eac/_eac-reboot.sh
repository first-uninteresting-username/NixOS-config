# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Boot the EAC path once. The reboot after it starts the normal boot entry again.

if [ "$(id -u)" -ne 0 ]; then
  echo "eac-reboot: run it as root, for example: run0 eac-reboot" >&2
  exit 1
fi

entry=$(efibootmgr | sed -nE "s/^Boot([0-9A-Fa-f]{4})\*? ${EAC_LABEL}(\s.*)?$/\1/p" | head -n1)
if [ -z "$entry" ]; then
  echo "eac-reboot: no firmware boot entry named '${EAC_LABEL}'." >&2
  echo "Reinstall the boot loader with: run0 /run/current-system/bin/switch-to-configuration boot" >&2
  exit 1
fi

efibootmgr --bootnext "$entry" >/dev/null
if [ "${1:-}" = "--no-reboot" ]; then
  echo "The next boot starts '${EAC_LABEL}' (Boot$entry)."
else
  systemctl reboot
fi
