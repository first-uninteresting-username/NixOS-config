"""Background chatter watcher: looks for too-fast repeats in normal typing.

It never blocks keys. It stores only per-key totals (presses, and how many repeats
came at each gap length), never the order or time of key presses.
"""
import argparse
import fcntl
import json
import os
import select
import signal
import struct
import subprocess
import sys
import time
from collections import deque
from datetime import date
from pathlib import Path

import evdev
from evdev import ecodes as E

UNIT = "key-chatter-watch"
STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "key-chatter-test"
LIMIT = 40        # ms from release to the next press of the same key
KEEP = 150        # ms, longest gap worth counting
WINDOW = 0.5      # s on each side of a press used to spot mashing
MASH = 16         # more presses than this inside the window is mashing, not typing
DRUM = 3          # more presses of one key than this inside the window is drumming, not typing
SAVE_EVERY = 300  # s
MIN_PRESSES, MIN_FAST, MIN_RATE = 200, 3, 0.005


def key_name(code):
    n = E.KEY.get(code) or E.BTN.get(code) or f"CODE_{code}"
    return (n if isinstance(n, str) else n[0]).removeprefix("KEY_")


class Watcher:
    def __init__(self, data=None):
        self.data = data or {"since": date.today().isoformat(), "mashed": 0, "keys": {}}
        self.up, self.presses, self.pending = {}, deque(), deque()

    def key(self, t, dev, code, value):
        self.settle(t)
        if value == 0:
            self.up[dev, code] = t
        elif value == 1:
            gap = (t - self.up[dev, code]) * 1000 if (dev, code) in self.up else None
            self.presses.append((t, key_name(code)))
            self.pending.append((t, key_name(code), gap))

    def settle(self, now):
        """Judge presses once everything within WINDOW after them is known."""
        while self.pending and now - self.pending[0][0] > WINDOW:
            t, name, gap = self.pending.popleft()
            while self.presses and self.presses[0][0] < t - WINDOW:
                self.presses.popleft()
            near = [n for p, n in self.presses if p <= t + WINDOW]
            if len(near) > MASH or near.count(name) > DRUM:
                self.data["mashed"] += 1
                continue
            k = self.data["keys"].setdefault(name, {"presses": 0, "gaps": {}})
            k["presses"] += 1
            if gap is not None and 0 <= gap < KEEP:
                ms = str(int(gap))
                k["gaps"][ms] = k["gaps"].get(ms, 0) + 1


def fast(k):
    return sum(n for ms, n in k["gaps"].items() if int(ms) < LIMIT)


def report(data):
    keys = data["keys"]
    total = sum(k["presses"] for k in keys.values())
    out = [f"Since {data['since']}: {total} typed presses on {len(keys)} keys ({data['mashed']} ignored as mashing or drumming)"]
    rows = sorted(((n, k["presses"], fast(k)) for n, k in keys.items() if fast(k)), key=lambda r: r[2] / r[1], reverse=True)
    bad = [r for r in rows if r[1] >= MIN_PRESSES and r[2] >= MIN_FAST and r[2] / r[1] >= MIN_RATE]
    out.append("Likely chattering: " + ", ".join(r[0] for r in bad) if bad else "No key looks faulty so far.")
    for n, p, f in rows:
        out.append(f"  {n}: {f} repeats under {LIMIT} ms in {p} presses ({100 * f / p:.2f}%)"
                   + ("" if p >= MIN_PRESSES else f", needs {MIN_PRESSES} presses to judge"))
    if total < 5000:
        out.append("Keep typing: a few thousand presses make this reliable.")
    return "\n".join(out)


def load(folder):
    try:
        return json.loads((folder / "watch.json").read_text())
    except FileNotFoundError:
        return None


def save(folder, data):
    folder.mkdir(parents=True, exist_ok=True)
    tmp = folder / "watch.json.tmp"
    with os.fdopen(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(data, f, indent=1, sort_keys=True)
    tmp.replace(folder / "watch.json")


def run(folder, only=None):
    w, devs, seen = Watcher(load(folder)), {}, set()
    stop = []
    dump = []
    for s in (signal.SIGTERM, signal.SIGINT):
        signal.signal(s, lambda *_: stop.append(1))
    signal.signal(signal.SIGUSR1, lambda *_: dump.append(1))
    wake_r, wake_w = os.pipe()
    os.set_blocking(wake_w, False)
    signal.set_wakeup_fd(wake_w)
    scanned = float("-inf")
    saved = time.monotonic()
    while not stop:
        now = time.monotonic()
        if now - scanned >= 5:
            scanned = now
            paths = set(evdev.list_devices())
            seen &= paths
            for p in paths - seen:
                seen.add(p)
                try:
                    d = evdev.InputDevice(p)
                    keys = d.capabilities().get(E.EV_KEY, [])
                    if E.KEY_A in keys and E.KEY_SPACE in keys and (only is None or d.name == only):
                        fcntl.ioctl(d.fd, 0x400445A0, struct.pack("i", time.CLOCK_MONOTONIC))  # EVIOCSCLOCKID
                        devs[d.fd] = d
                        print("watching", d.name, flush=True)
                    else:
                        d.close()
                except OSError:
                    seen.discard(p)
        for fd in select.select([wake_r, *devs], [], [], 5)[0]:
            if fd == wake_r:
                os.read(wake_r, 64)
                continue
            d = devs[fd]
            try:
                for ev in d.read():
                    if ev.type == E.EV_KEY:
                        w.key(ev.sec + ev.usec / 1e6, d.path, ev.code, ev.value)
                    elif ev.type == E.EV_SYN and ev.code == E.SYN_DROPPED:
                        w.up.clear()
            except BlockingIOError:
                pass
            except OSError:
                del devs[fd]
                seen.discard(d.path)
                d.close()
        now = time.monotonic()
        # Leave a margin so events still queued in the kernel are counted first.
        w.settle(now - 0.2)
        if dump or now - saved >= SAVE_EVERY:
            dump.clear()
            saved = now
            save(folder, w.data)
    w.settle(float("inf"))
    save(folder, w.data)


def running():
    return subprocess.run(["systemctl", "--user", "is-active", "-q", UNIT]).returncode == 0


def main():
    p = argparse.ArgumentParser(prog="key-chatter-watch", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("command", nargs="?", default="report", choices=["start", "stop", "report", "reset", "run"])
    p.add_argument("--dir", type=Path, default=STATE, help=argparse.SUPPRESS)
    p.add_argument("--only", help=argparse.SUPPRESS)
    a = p.parse_args()
    if a.command == "run":
        return run(a.dir, a.only)
    if a.command == "start":
        if running():
            print("Already running.")
            return 0
        # The NixOS module installs the unit; without it, run a temporary one.
        if subprocess.run(["systemctl", "--user", "cat", UNIT], capture_output=True).returncode == 0:
            subprocess.run(["systemctl", "--user", "start", UNIT], check=True)
            print("Watching your typing. It also starts at every login.")
            return 0
        r = subprocess.run(["systemd-run", "--user", "--quiet", "--collect", f"--unit={UNIT}", "-p", "Restart=on-failure",
                            os.path.realpath(sys.argv[0]), "run", "--dir", str(a.dir.absolute())])
        if r.returncode == 0:
            print("Watching your typing until you log out or reboot. Totals are kept, so just start it again.")
        return r.returncode
    if a.command == "stop":
        if running():
            subprocess.run(["systemctl", "--user", "stop", UNIT], check=True)
        print("Stopped.")
        return 0
    if a.command == "reset":
        if running():
            sys.exit("Stop it first: key-chatter-watch stop")
        (a.dir / "watch.json").unlink(missing_ok=True)
        print("Totals cleared.")
        return 0
    if running():
        subprocess.run(["systemctl", "--user", "kill", "--signal=USR1", UNIT], check=True)
        time.sleep(1)
    print("Running." if running() else "Not running.")
    data = load(a.dir)
    print(report(data) if data else "No data yet.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
