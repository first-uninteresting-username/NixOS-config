# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
"""Update the eac module's pins in place.

Bumps the CachyOS packages to the versions in CachyOS's generic x86_64 repository, regenerates
the vendored kernel config, follows CachyOS's eac-status, and refreshes the hash of Epic's
service binary, which Epic republishes at a fixed URL.
"""

import base64
import json
import re
import subprocess
import sys
import tempfile
import urllib.request
from email.utils import parsedate_to_datetime
from pathlib import Path

MODULE = Path("modules/eac")
NIX_FILE = MODULE / "default.nix"
CONFIG = MODULE / "_sources" / "kernel-config"
REPO = "https://mirror.cachyos.org/repo/x86_64/cachyos"
PACKAGES = [
    "linux-cachyos-eac",
    "linux-cachyos-eac-headers",
    "systemd-boot-cachyos-signed",
    "cachyos-eac-signing-key",
]
EOS_URL = "https://modules-cdn.eac-prod.on.epicgames.com/service/linux_x64/easyanticheat_eos_setup"
STATUS_PATH = "usr/bin/eac-status"


def sri(hex_digest: str) -> str:
    return "sha256-" + base64.b64encode(bytes.fromhex(hex_digest)).decode()


def urlopen(url: str, method: str = "GET"):
    # The CachyOS mirror refuses urllib's default User-Agent.
    request = urllib.request.Request(url, method=method, headers={"User-Agent": "eac-update"})
    return urllib.request.urlopen(request)


def download(url: str, target: Path) -> None:
    with urlopen(url) as response, open(target, "wb") as out:
        while chunk := response.read(1 << 20):
            out.write(chunk)


def repo_packages(work: Path) -> dict[str, tuple[str, str]]:
    """File name and SHA-256 of each package, from the repository database."""
    download(f"{REPO}/cachyos.db", work / "cachyos.db")
    names = "|".join(re.escape(name) for name in PACKAGES)
    subprocess.run(
        ["tar", "-xf", "cachyos.db", "--wildcards", "*/desc"], cwd=work, check=True
    )
    found = {}
    for desc in work.glob("*/desc"):
        fields = dict(re.findall(r"%([A-Z0-9]+)%\n([^\n]*)", desc.read_text()))
        if re.fullmatch(names, fields.get("NAME", "")):
            found[fields["NAME"]] = (fields["FILENAME"], fields["SHA256SUM"])
    missing = set(PACKAGES) - set(found)
    if missing:
        sys.exit(f"update: {', '.join(sorted(missing))} not in {REPO}")
    return found


def replace_pin(text: str, name: str, file: str, hash_: str) -> str:
    pattern = re.compile(
        # The version follows the name, so linux-cachyos-eac does not match its -headers.
        rf'file = "{re.escape(name)}-\d[^"/]*\.pkg\.tar\.zst";(\s*)hash = "[^"]*";'
    )
    text, count = pattern.subn(rf'file = "{file}";\g<1>hash = "{hash_}";', text)
    if count != 1:
        sys.exit(f"update: no unique pin for {name} in {NIX_FILE}")
    return text


def update_kernel() -> None:
    text = NIX_FILE.read_text()
    with tempfile.TemporaryDirectory() as directory:
        work = Path(directory)
        packages = repo_packages(work)
        for name in PACKAGES:
            file, digest = packages[name]
            text = replace_pin(text, name, file, sri(digest))

        headers, digest = packages["linux-cachyos-eac-headers"]
        download(f"{REPO}/{headers}", work / headers)
        actual = subprocess.run(
            ["sha256sum", headers], cwd=work, check=True, capture_output=True, text=True
        ).stdout.split()[0]
        if actual != digest:
            sys.exit(f"update: {headers} does not match the repository's checksum")
        subprocess.run(
            ["tar", "--zstd", "-xf", headers, "--wildcards", "usr/lib/modules/*/build/.config"],
            cwd=work,
            check=True,
        )
        config = next(work.glob("usr/lib/modules/*/build/.config")).read_text()
        CONFIG.write_text(
            "".join(line + "\n" for line in config.splitlines() if line.startswith("CONFIG_"))
        )

    text = update_status(text)
    NIX_FILE.write_text(text)
    update_eos()


def update_status(text: str) -> str:
    """Follow CachyOS's eac-status to the newest commit that changed it."""
    api = f"https://api.github.com/repos/CachyOS/CachyOS-Settings/commits?path={STATUS_PATH}&per_page=1"
    with urlopen(api) as response:
        commit = json.load(response)[0]
    rev, date = commit["sha"], commit["commit"]["committer"]["date"][:10]
    if f'rev = "{rev}";' in text:
        return text
    prefetch = subprocess.run(
        [
            "nix", "store", "prefetch-file", "--json",
            f"https://raw.githubusercontent.com/CachyOS/CachyOS-Settings/{rev}/{STATUS_PATH}",
        ],
        check=True, capture_output=True, text=True,
    )
    hash_ = json.loads(prefetch.stdout)["hash"]
    pattern = re.compile(
        r'(rev = ")[0-9a-f]{40}(";.*?pname = "eac-status";\s*version = ")[^"]*(".*?hash = ")[^"]*(")',
        re.S,
    )
    text, count = pattern.subn(rf"\g<1>{rev}\g<2>0-unstable-{date}\g<3>{hash_}\g<4>", text)
    if count != 1:
        sys.exit(f"update: no unique eac-status pin in {NIX_FILE}")
    return text


def update_eos() -> None:
    text = NIX_FILE.read_text()
    prefetch = subprocess.run(
        ["nix", "store", "prefetch-file", "--json", EOS_URL],
        check=True, capture_output=True, text=True,
    )
    hash_ = json.loads(prefetch.stdout)["hash"]
    with urlopen(EOS_URL, "HEAD") as response:
        date = parsedate_to_datetime(response.headers["Last-Modified"]).date().isoformat()
    pattern = re.compile(
        r'(pname = "easyanticheat-eos";\s*version = ")[^"]*(".*?hash = ")[^"]*(")', re.S
    )
    text, count = pattern.subn(rf"\g<1>0-unstable-{date}\g<2>{hash_}\g<3>", text)
    if count != 1:
        sys.exit(f"update: no unique easyanticheat-eos pin in {NIX_FILE}")
    NIX_FILE.write_text(text)


if __name__ == "__main__":
    update_kernel()
