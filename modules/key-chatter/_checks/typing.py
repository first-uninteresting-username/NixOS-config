import random

from evdev import ecodes as E

import watch


def suspects(watcher):
    watcher.settle(float("inf"))
    return watch.report(watcher.data).splitlines()[1]


def tap(watcher, t, code, hold=0.05):
    watcher.key(t, "keyboard", code, 1)
    watcher.key(t + hold, "keyboard", code, 0)


# Normal typing with double letters, where only P sometimes presses twice.
random.seed(1)
typing, t, last = watch.Watcher(), 0.0, None
for _ in range(20000):
    code = random.choice([c for c in range(E.KEY_Q, E.KEY_P + 1) if c != last])
    last = code
    t += random.uniform(0.08, 0.16)
    tap(typing, t, code)
    if code == E.KEY_P and random.random() < 0.02:
        tap(typing, t + 0.08, code, 0.03)
        t += 0.06
    elif random.random() < 0.04:
        t += 0.13
        tap(typing, t, code)
assert suspects(typing) == "Likely chattering: P", suspects(typing)

# Drumming on one key and mashing many keys say nothing about a switch.
drumming, mashing = watch.Watcher(), watch.Watcher()
for i in range(2000):
    tap(drumming, i * 0.08, E.KEY_ENTER)
    tap(mashing, i * 0.02, E.KEY_Q + i % 3, 0.03)
for watcher in (drumming, mashing):
    assert suspects(watcher) == "No key looks faulty so far.", suspects(watcher)
    assert watcher.data["mashed"] > 1900, watcher.data["mashed"]
