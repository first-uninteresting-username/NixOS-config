# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
# Sourced by eac-status in place of its Arch check_boot_files: the eac module copies the
# kernels and systemd-boot to EFI/nixos-eac on the ESP.
check_nixos_boot_files() {
    local esp=/boot dir kernel loader found=0

    dir="$esp/EFI/nixos-eac"
    for kernel in "$dir"/*-bzImage; do
        [ -f "$kernel" ] || continue
        check_signature "$kernel"
        found=1
    done
    if [ "$found" -eq 0 ]; then
        fail "No EAC kernel in $dir, reinstall the boot loader with:"
        hint "run0 /run/current-system/bin/switch-to-configuration boot"
    fi

    loader=$(eac_boot_loader "$esp")
    if [ -z "$loader" ]; then
        fail "No systemd-boot found for the EAC boot entry"
    elif [ -f "$loader" ]; then
        check_signature "$loader"
    else
        fail "$loader is missing"
    fi
}
