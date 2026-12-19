"""Static checks for the moonp2p docs site.

Checks the rules that are easy to regress without a browser:
- five-piece coverage: index, guide, API and playground pages all exist;
- every page is English by default (`<html lang="en">`), has a data-URI favicon with
  `xmlns` in single quotes, and links back to the repository from header and footer;
- the scrollbar rules hold: no `scrollbar-width` / `scrollbar-color` anywhere, so
  Chromium keeps `scrollbarWidth === "auto"` and the overlay scrollbar shows up;
- no single-side border paired with border-radius in one rule;
- local assets referenced by the pages exist; the browser engine export is present;
- generated numbers live in docs/assets/stats.js and every data-stat key resolves;
- README carries the four entry points and the logo.

Usage: python3 scripts/check_site.py
"""

from __future__ import annotations

import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
PAGES = ["index.html", "guide.html", "api.html", "playground.html"]
REPO = "https://github.com/moonbitstack/moonp2p"
PAGE_LINKS = ["index.html", "guide.html", "api.html", "playground.html"]
ENGINE_EXPORTS = [
    "moonp2p_peer_from_seed",
    "moonp2p_parse_multiaddr",
    "moonp2p_decode_multiaddr",
    "moonp2p_kad_create",
    "moonp2p_kad_add",
    "moonp2p_kad_query",
    "moonp2p_gossip_create",
    "moonp2p_gossip_subscribe",
    "moonp2p_gossip_graft",
    "moonp2p_gossip_publish",
    "moonp2p_gossip_deliver",
]

errors: list[str] = []


def fail(msg: str):
    errors.append(msg)


def check_pages():
    for name in PAGES:
        path = DOCS / name
        if not path.exists():
            fail(f"missing page docs/{name}")
            continue
        text = path.read_text(encoding="utf-8")
        if '<html lang="en"' not in text:
            fail(f"{name}: <html> must default to lang=\"en\"")
        m = re.search(r'<link rel="icon" href="data:image/svg\+xml,([^"]+)">', text)
        if not m:
            fail(f"{name}: missing data-URI favicon")
        else:
            svg = unquote(m.group(1))
            if "xmlns='" not in svg:
                fail(f"{name}: favicon data URI needs xmlns in single quotes")
            if 'xmlns="' in svg:
                fail(f"{name}: favicon data URI must use single quotes")
        # header + footer repository entries
        if text.count(REPO) < 2:
            fail(f"{name}: expected GitHub entry in header and footer (found {text.count(REPO)} links)")
        for target in PAGE_LINKS:
            if target not in text:
                fail(f"{name}: missing link to {target}")
        if "assets/style.css" not in text or "assets/site.js" not in text:
            fail(f"{name}: missing shared style/script")
        if 'id="displayDialog"' not in text:
            fail(f"{name}: missing display properties dialog (theme / B&W / timezone controls)")
        if "data-i18n" not in text:
            fail(f"{name}: missing i18n hooks")
        if "viewport" not in text:
            fail(f"{name}: missing viewport meta")
        # local asset references exist
        for ref in re.findall(r'(?:href|src)="((?:assets|engine)/[^"#?]+)"', text):
            if ref.startswith("engine/") and not (DOCS / ref).exists():
                fail(f"{name}: references {ref} but docs/{ref} is not built")
                continue
            if not (DOCS / ref).exists():
                fail(f"{name}: references missing docs/{ref}")
        if re.search(r'<script[^>]+src="https?://', text):
            fail(f"{name}: external scripts are not allowed")
        for sheet in re.findall(r'<link[^>]+rel="stylesheet"[^>]+href="([^"]+)"', text):
            if sheet.startswith("http") and not sheet.startswith("https://fonts.googleapis.com/"):
                fail(f"{name}: stylesheet {sheet} must be local or Google Fonts")


def check_scrollbars():
    for path in list(DOCS.glob("*.html")) + list((DOCS / "assets").glob("*")):
        if path.suffix not in (".html", ".css", ".js", ".svg"):
            continue
        text = path.read_text(encoding="utf-8")
        for prop in ("scrollbar-width", "scrollbar-color"):
            if prop in text:
                fail(f"{path.name}: uses `{prop}`, which disables ::-webkit-scrollbar in Chromium")
        if "html::-webkit-scrollbar" not in text and path.suffix == ".css":
            fail(f"{path.name}: missing overlay scrollbar base rule")
    css = (DOCS / "assets" / "style.css").read_text(encoding="utf-8")
    for block in re.findall(r"\{([^{}]*)\}", css):
        radius = re.search(r"border-radius\s*:\s*([^;]+)", block)
        if radius and re.search(r"border-(left|top)\s*:", block):
            value = radius.group(1).strip()
            if value not in ("0", "0px", "none"):
                fail("style.css: single-side border (left/top) paired with border-radius")


def check_assets():
    logo = DOCS / "assets" / "logo.svg"
    if not logo.exists():
        fail("missing docs/assets/logo.svg")
    else:
        text = logo.read_text(encoding="utf-8")
        if "xmlns=" not in text or 'viewBox="0 0 64 64"' not in text:
            fail("logo.svg: needs xmlns and 64x64 viewBox")
        if "<rect" in text:
            fail("logo.svg: the mark must not sit in a rectangular container")
    engine = DOCS / "engine" / "moonp2p.js"
    if not engine.exists():
        fail("missing docs/engine/moonp2p.js — build it with `moon build --release --target js src/examples/browser` and copy browser.js")
    else:
        text = engine.read_text(encoding="utf-8", errors="replace")
        if len(text) < 100_000:
            fail("docs/engine/moonp2p.js looks truncated")
        for name in ENGINE_EXPORTS:
            if name not in text:
                fail(f"docs/engine/moonp2p.js: missing export {name}")
    stats = DOCS / "assets" / "stats.js"
    if not stats.exists():
        fail("missing docs/assets/stats.js (run scripts/gen_api.py)")
        return
    keys = set(re.findall(r'"(\w+)"\s*:', stats.read_text(encoding="utf-8")))
    used = set()
    for name in PAGES:
        p = DOCS / name
        if p.exists():
            used |= set(re.findall(r'data-stat="(\w+)"', p.read_text(encoding="utf-8")))
    for k in sorted(used - keys):
        fail(f"data-stat=\"{k}\" has no value in docs/assets/stats.js")
    for k in ("packages", "items", "protocols", "laws"):
        if k not in keys:
            fail(f"stats.js missing key {k}")


def check_readme():
    path = ROOT / "README.md"
    if not path.exists():
        fail("missing README.md")
        return
    text = path.read_text(encoding="utf-8")
    for needle, label in [
        ("https://moonbitstack.github.io/moonp2p/", "home link"),
        ("https://moonbitstack.github.io/moonp2p/guide.html", "guide link"),
        ("https://moonbitstack.github.io/moonp2p/api.html", "API link"),
        ("https://mooncakes.io/docs/moonbitstack/moonp2p", "mooncakes link"),
        ("docs/assets/logo.svg", "logo"),
    ]:
        if needle not in text:
            fail(f"README.md: missing {label} ({needle})")


def check_api():
    path = DOCS / "api.html"
    if not path.exists():
        return
    text = path.read_text(encoding="utf-8")
    for pkg in ["root", "id", "mux", "swarm", "kad", "pubsub", "laws"]:
        if f'id="pkg-{pkg}"' not in text:
            fail(f"api.html: missing package section pkg-{pkg}")
    if text.count('class="api-item"') < 50:
        fail("api.html: too few items rendered")


def main():
    check_pages()
    check_scrollbars()
    check_assets()
    check_readme()
    check_api()
    if errors:
        for e in errors:
            print("check_site:", e)
        print(f"check_site: {len(errors)} problem(s)")
        return 1
    print("check_site: 4 pages, assets, engine, scrollbar rules and README OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
