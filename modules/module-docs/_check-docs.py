# SPDX-FileCopyrightText: 2026 first-uninteresting-username
#
# SPDX-License-Identifier: GPL-3.0-or-later
"""Check rendered host documentation and the links between the repository's Markdown files.

usage: check-docs HOSTS_JSON REPOSITORY REPOSITORY_SITE
HOSTS_JSON maps each host to its Markdown `source`, HTML `site`, and list of sops `secrets`.
"""

import json
import re
import sys
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote, urlsplit

# Generated when the documentation site builds, so the repository lacks it.
GENERATED = {"module-reference.md"}
UNPRIVILEGED_SOPS = re.compile(r"(?:^\s*|[|&;(`]\s*)sops-easy[ \t]+\S", re.MULTILINE)
FENCE = re.compile(r"^\s*```.*?^\s*```\s*$", re.MULTILINE | re.DOTALL)

errors = set()


class Page(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.links, self.ids, self.ordered_lists = [], set(), 0
        self.feed(path.read_text())

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        self.ordered_lists += tag == "ol"
        self.ids.update(attrs[key] for key in ("id", "name") if attrs.get(key))
        self.links.extend(attrs[key] for key in ("href", "src") if attrs.get(key))


def check_site(name, site):
    site = site.resolve()
    pages = {path.resolve(): Page(path) for path in site.rglob("*.html")}
    linked = set()
    for path, page in pages.items():
        for link in page.links:
            url = urlsplit(link)
            if url.scheme or url.netloc:
                continue
            target = (path.parent / unquote(url.path)).resolve() if url.path else path
            if target.is_dir():
                target /= "index.html"
            linked.add(target)
            where = f"{name}: {path.relative_to(site)}: broken link {link}"
            # A root-relative link works neither from disk nor below the prefix of GitHub Pages.
            if url.path.startswith("/") or not target.exists():
                errors.add(where)
            elif url.fragment and target in pages and unquote(url.fragment) not in pages[target].ids:
                errors.add(where)
    for path in pages.keys() - linked:
        errors.add(f"{name}: {path.relative_to(site)}: no page links here")
    return pages


def check_host(host, data):
    source, site = Path(data["source"]) / "docs", Path(data["site"])
    pages = check_site(host, site)

    steps = (source / "imperative-steps.md").read_text()
    for secret in data["secrets"]:
        names = {secret, secret.replace(host, "<host>")}
        if not any(re.search(rf"(?<![\w/]){re.escape(name)}(?![\w/])", steps) for name in names):
            errors.add(f"{host}: no imperative step mentions the secret {secret}")

    for path in sorted((source / "modules").glob("*.md")):
        text = path.read_text()
        module = path.stem
        if UNPRIVILEGED_SOPS.search(text):
            errors.add(f"{module}: sops-easy needs root; use set-secret or run0 sops-easy")
        # A list that a code block splits renders as several lists that each start at 1.
        expected = len(re.findall(r"^\s*1\. ", FENCE.sub("", text), re.MULTILINE))
        actual = pages[(site / "modules" / f"{module}.html").resolve()].ordered_lists
        if actual != expected:
            errors.add(
                f"{module}: {expected} numbered lists render as {actual}; "
                "indent code blocks inside list items"
            )


def check_repository(root):
    files = [*root.glob("*.md"), *root.glob("docs/**/*.md"), root / "lib/modules/README.md"]
    for path in files:
        text = FENCE.sub("", path.read_text())
        links = re.findall(r"\]\(<?([^)\s>]+)", text) + re.findall(r"^\[[^]]+\]:\s*(\S+)", text, re.MULTILINE)
        for link in links:
            url = urlsplit(link)
            if url.scheme or not url.path or Path(url.path).name in GENERATED:
                continue
            if not (path.parent / unquote(url.path)).exists():
                errors.add(f"{path.relative_to(root)}: broken link {link}")


for name, host_data in json.loads(Path(sys.argv[1]).read_text()).items():
    check_host(name, host_data)
check_repository(Path(sys.argv[2]))
check_site("published site", Path(sys.argv[3]))
for error in sorted(errors):
    print(f"error: {error}", file=sys.stderr)
sys.exit(bool(errors))
