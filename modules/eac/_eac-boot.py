# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
"""Install the EAC boot path on the EFI system partition.

The firmware starts CachyOS's signed systemd-boot from its own boot entry. systemd-boot
starts CachyOS's signed kernel with the initrd and init of a generation's `eac` system.
Nothing here is signed locally: sbctl must never touch these files.
"""

import argparse
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

PROFILES = Path("/nix/var/nix/profiles")
ENTRY_PREFIX = "nixos-eac-"


def warn(message: str) -> None:
    print(f"eac-boot: warning: {message}", file=sys.stderr)


def generations(limit: int) -> list[tuple[int, Path]]:
    """The default generation first, then the newest older ones that have an eac system."""
    gens = {}
    for link in PROFILES.glob("system-*-link"):
        match = re.fullmatch(r"system-(\d+)-link", link.name)
        if match and (link / "eac").exists():
            gens[int(match.group(1))] = link
    default = re.fullmatch(r"system-(\d+)-link", os.readlink(PROFILES / "system"))
    order = sorted(gens, reverse=True)
    if default and int(default.group(1)) in gens:
        order.remove(int(default.group(1)))
        order.insert(0, int(default.group(1)))
    return [(gen, gens[gen]) for gen in order[:limit]]


def store_name(path: Path) -> str:
    """A file name unique to a store path, e.g. <hash>-linux-cachyos-eac-7.3.7-bzImage."""
    resolved = path.resolve()
    return f"{resolved.parent.name}-{resolved.name}"


def copy_if_changed(source: Path, target: Path) -> None:
    if target.exists() and target.stat().st_size == source.stat().st_size:
        with open(source, "rb") as a, open(target, "rb") as b:
            if a.read() == b.read():
                return
    temporary = target.with_name(target.name + ".tmp")
    shutil.copyfile(source, temporary)
    os.replace(temporary, target)


def write_if_changed(target: Path, text: str) -> None:
    if target.exists() and target.read_text() == text:
        return
    temporary = target.with_name(target.name + ".tmp")
    temporary.write_text(text)
    os.replace(temporary, target)


def efibootmgr_listing(efibootmgr: str) -> str:
    return subprocess.run([efibootmgr], check=True, capture_output=True, text=True).stdout


def entry_number(listing: str, label: str) -> str | None:
    match = re.search(rf"^Boot([0-9A-Fa-f]{{4}})\*? {re.escape(label)}(\t|\s|$)", listing, re.M)
    return match.group(1) if match else None


def firmware_entry(esp: Path, directory: str, label: str, efibootmgr: str) -> None:
    """Create the firmware boot entry and append it to BootOrder when it is missing there.

    Some firmware, OVMF among it, deletes entries that BootOrder does not list. Appending
    keeps the normal boot entry first, so the EAC path only starts through BootNext.
    """
    try:
        listing = efibootmgr_listing(efibootmgr)
    except (OSError, subprocess.CalledProcessError) as error:
        warn(f"cannot read the firmware boot entries ({error}); create '{label}' later")
        return
    number = entry_number(listing, label)
    if number is None:
        source = subprocess.run(
            ["findmnt", "--noheadings", "--output", "SOURCE", "--target", str(esp)],
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()
        name = Path(os.path.realpath(source)).name
        disk = subprocess.run(
            ["lsblk", "--noheadings", "--nodeps", "--output", "PKNAME", f"/dev/{name}"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout.strip()
        partition = Path(f"/sys/class/block/{name}/partition").read_text().strip()
        loader = f"\\EFI\\{directory}\\systemd-bootx64.efi"
        subprocess.run(
            [
                efibootmgr,
                "--create-only",
                "--disk",
                f"/dev/{disk}",
                "--part",
                partition,
                "--label",
                label,
                "--loader",
                loader,
            ],
            check=True,
            stdout=subprocess.DEVNULL,
        )
        print(f"eac-boot: created the firmware boot entry '{label}'")
        listing = efibootmgr_listing(efibootmgr)
        number = entry_number(listing, label)
        if number is None:
            warn(f"the firmware did not keep the boot entry '{label}'")
            return

    match = re.search(r"^BootOrder: ([0-9A-Fa-f,]*)$", listing, re.M)
    order = [n for n in (match.group(1).split(",") if match else []) if n]
    if number.upper() in (n.upper() for n in order):
        return
    order.append(number)
    subprocess.run(
        [efibootmgr, "--bootorder", ",".join(order)], check=True, stdout=subprocess.DEVNULL
    )


def install(args: argparse.Namespace) -> None:
    esp = Path(args.esp)
    target = esp / "EFI" / args.directory
    entries = esp / "loader" / "entries"
    target.mkdir(parents=True, exist_ok=True)
    entries.mkdir(parents=True, exist_ok=True)

    gens = generations(args.generations)
    if not gens:
        warn("no generation has an eac system; nothing to install")
        return

    wanted_files = {"systemd-bootx64.efi"}
    wanted_entries = set()
    try:
        copy_if_changed(Path(args.systemd_boot), target / "systemd-bootx64.efi")
        for gen, link in gens:
            eac = link / "eac"
            kernel, initrd = eac / "kernel", eac / "initrd"
            kernel_name, initrd_name = store_name(kernel), store_name(initrd)
            copy_if_changed(kernel, target / kernel_name)
            copy_if_changed(initrd, target / initrd_name)
            wanted_files |= {kernel_name, initrd_name}

            params = (eac / "kernel-params").read_text().strip()
            label = (eac / "nixos-version").read_text().strip()
            entry = f"{ENTRY_PREFIX}{gen}.conf"
            write_if_changed(
                entries / entry,
                f"title {args.label}\n"
                f"version Generation {gen} {label}\n"
                f"sort-key nixos-eac\n"
                f"linux /EFI/{args.directory}/{kernel_name}\n"
                f"initrd /EFI/{args.directory}/{initrd_name}\n"
                f"options init={eac.resolve()}/init {params}\n",
            )
            wanted_entries.add(entry)
    except OSError as error:
        # A full ESP keeps the entries that are already there working.
        warn(f"installing to {target} failed ({error}); the previous EAC entries stay")
        for leftover in target.glob("*.tmp"):
            leftover.unlink()
        return

    # timeout 0 skips the menu; hold Space while systemd-boot starts to choose an older entry.
    write_if_changed(
        esp / "loader" / "loader.conf",
        f"default {ENTRY_PREFIX}{gens[0][0]}.conf\n"
        "timeout 0\n"
        "editor no\n"
        "auto-entries no\n"
        "auto-firmware no\n",
    )

    for path in target.iterdir():
        if path.name not in wanted_files:
            path.unlink()
    for path in entries.glob(f"{ENTRY_PREFIX}*.conf"):
        if path.name not in wanted_entries:
            path.unlink()
    os.sync()

    try:
        firmware_entry(esp, args.directory, args.label, args.efibootmgr)
    except (OSError, subprocess.CalledProcessError) as error:
        warn(f"creating the firmware boot entry '{args.label}' failed ({error})")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--esp", required=True)
    parser.add_argument("--directory", required=True)
    parser.add_argument("--label", required=True)
    parser.add_argument("--generations", type=int, required=True)
    parser.add_argument("--systemd-boot", required=True)
    parser.add_argument("--efibootmgr", required=True)
    install(parser.parse_args())


if __name__ == "__main__":
    main()
