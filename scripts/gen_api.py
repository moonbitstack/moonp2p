"""Generate docs/api.html and docs/assets/stats.js from the package interfaces.

Inputs: every public package's `pkg.generated.mbti` plus the `///` doc comments in its
`.mbt` source. The generator fails if any `pub fn`, type, error or trait in an `.mbti`
is missing from the rendered page. Output is deterministic so CI can re-run it and
check `git diff --exit-code`.

Usage: python3 scripts/gen_api.py
"""

from __future__ import annotations

import html
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
REPO = "https://github.com/moonbitstack/moonp2p"

# Display order: root first, then packages as listed in moon.mod consumers' imports.
PACKAGES = [
    ("moonp2p", "", "src/pkg.generated.mbti", "src",
     "Pure pub using facade re-exporting every moonp2p subpackage."),
    ("moonp2p/id", "id", "src/id/pkg.generated.mbti", "src/id",
     "Multi-key identity (Ed25519/Secp256k1/ECDSA-P256/RSA), PeerId, CIDv1, Multiaddr, SignedEnvelope and PeerRecord."),
    ("moonp2p/mux", "mux", "src/mux/pkg.generated.mbti", "src/mux",
     "multistream-select 1.0 (V1Lazy), 3-message Noise XX, libp2p-tls SignedKey, stateful YamuxConn and StreamMuxer."),
    ("moonp2p/swarm", "swarm", "src/swarm/pkg.generated.mbti", "src/swarm",
     "SwarmConfig/ConnLimits, NetworkBehaviour plugin host, Identify/Push, Ping, AutoNAT v1/v2 and CRDT address sync."),
    ("moonp2p/relay", "relay", "src/relay/pkg.generated.mbti", "src/relay",
     "Circuit Relay v2 hop/stop quotas and deterministic DCUtR hole-punch synchronization."),
    ("moonp2p/discover", "discover", "src/discover/pkg.generated.mbti", "src/discover",
     "LAN mDNS (_p2p._udp.local) TXT discovery and WAN Rendezvous (/rendezvous/1.0.0) TTL/cookie registry."),
    ("moonp2p/kad", "kad", "src/kad/pkg.generated.mbti", "src/kad",
     "256 LRS k-buckets, /ipfs/kad/1.0.0 protobuf wire messages, iterative alpha/disjoint queries and RecordValidator."),
    ("moonp2p/pubsub", "pubsub", "src/pubsub/pkg.generated.mbti", "src/pubsub",
     "GossipSub v1.1 P1-P7 anti-sybil scoring, heartbeat mesh healing and v1.2 IDONTWANT suppression."),
    ("moonp2p/rpc", "rpc", "src/rpc/pkg.generated.mbti", "src/rpc",
     "Bounded RequestResponse[Req, Resp] RPC and IPFS Bitswap 1.2.0 Want-Have/Want-Block engine."),
    ("moonp2p/net", "net", "src/net/pkg.generated.mbti", "src/net",
     "Multi-transport SwarmRunner bridging TCP/WS, QUIC v1/WebTransport and WebRTC-Direct."),
    ("moonp2p/laws", "laws", "src/laws/pkg.generated.mbti", "src/laws",
     "Nine provable Z3 SMT invariants verified by `moon prove src/laws`."),
]

# Populated from the final R1 mark by the authoring pass.
FAVICON_URI = "%3Csvg%20xmlns%3D%27http%3A%2F%2Fwww.w3.org%2F2000%2Fsvg%27%20viewBox%3D%270%200%2064%2064%27%3E%3Cstyle%3E.i%7Bfill%3A%231e2b58%7D.h%7Bfill%3A%23e1572f%7D.c%7Bfill%3A%2317595c%7D%40media%28prefers-color-scheme%3Adark%29%7B.i%7Bfill%3A%23f4f1e4%7D.c%7Bfill%3A%235fff8f%7D%7D%3C%2Fstyle%3E%3Cpath%20class%3D%27h%27%20d%3D%27M8%208H26.62V13.33H13.33V23.94H8Z%27%2F%3E%3Cpath%20class%3D%27i%27%20d%3D%27M37.31%2013.28A7.97%207.97%200%201%201%2053.25%2013.28A7.97%207.97%200%201%201%2037.31%2013.28Z%20M42.61%2013.28A2.67%202.67%200%201%200%2047.95%2013.28A2.67%202.67%200%201%200%2042.61%2013.28Z%27%20fill-rule%3D%27evenodd%27%2F%3E%3Cpath%20class%3D%27i%27%20d%3D%27M10.69%2034.65A7.97%207.97%200%201%201%2026.63%2034.65A7.97%207.97%200%201%201%2010.69%2034.65Z%20M15.99%2034.65A2.67%202.67%200%201%200%2021.33%2034.65A2.67%202.67%200%201%200%2015.99%2034.65Z%27%20fill-rule%3D%27evenodd%27%2F%3E%3Cpath%20class%3D%27i%27%20d%3D%27M34.69%2034.62A10.62%2010.62%200%200%201%2055.93%2034.62H50.62A5.31%205.31%200%200%200%2040%2034.62Z%27%20fill-rule%3D%27evenodd%27%2F%3E%3Cpath%20class%3D%27i%27%20d%3D%27M8.01%2055.94A10.62%2010.62%200%200%201%2029.25%2055.94H23.94A5.31%205.31%200%200%200%2013.32%2055.94Z%27%20fill-rule%3D%27evenodd%27%2F%3E%3Cpath%20class%3D%27c%27%20d%3D%27M50.61%2040H55.94V55.94H37.31V50.61H50.61Z%27%2F%3E%3C%2Fsvg%3E"
EGG_SVG = """<svg class="egg-mark" viewBox="0 0 64 64" aria-hidden="true" focusable="false"><path d="M4 4H31.94V24.75H4ZM8.8 8.8H27.14V19.95H8.8Z" fill="currentColor" fill-rule="evenodd"/><path d="M32 32H59.94V52.75H32ZM36.8 36.8H55.14V47.95H36.8Z" fill="currentColor" fill-rule="evenodd"/><path d="M46.38 4H59.94V17.5H55.14V8.8H46.38Z" fill="currentColor" fill-rule="evenodd"/><path d="M4 39.19H8.8V47.95H17.56V52.75H4Z" fill="currentColor" fill-rule="evenodd"/><rect x="12" y="27.19" width="11.94" height="4.75" fill="currentColor"/><rect x="40" y="55.19" width="11.94" height="4.75" fill="currentColor"/><rect x="36.82" y="4" width="4.75" height="4.75" fill="currentColor"/><rect x="55.19" y="22.4" width="4.75" height="4.75" fill="currentColor"/><rect x="4" y="29.6" width="4.75" height="4.75" fill="currentColor"/><rect x="22.38" y="48" width="4.75" height="4.75" fill="currentColor"/></svg>"""

SECTION_TITLES = {
    "Values": ("api.kindValue", "Values"),
    "Errors": ("api.kindError", "Errors"),
    "Types and methods": ("api.kindType", "Types & methods"),
    "Type aliases": ("api.kindAlias", "Type aliases"),
    "Traits": ("api.kindTrait", "Traits"),
}


def read_docs(source_path: Path) -> dict[str, str]:
    """Map declaration name -> first `///` doc paragraph found above it in the source file or dir."""
    docs: dict[str, str] = {}
    if not source_path.exists():
        return docs
    files = sorted(p for p in source_path.glob("*.mbt") if not p.name.endswith(("_test.mbt", "_wbtest.mbt"))) if source_path.is_dir() else [source_path]
    for f in files:
        pending: list[str] = []
        for raw in f.read_text(encoding="utf-8").splitlines():
            line = raw.strip()
            if line.startswith("///"):
                text = line[3:].strip()
                if text and text != "|" and not text.startswith("|"):
                    pending.append(text)
                continue
            if line.startswith("#"):
                continue
            m = re.match(r"pub(?:\([^)]*\))?\s+(?:fn|struct|enum|suberror|trait|typealias)\s+([A-Za-z0-9_]+(?:::[A-Za-z0-9_]+)?)", line)
            if m:
                if pending:
                    docs[m.group(1)] = " ".join(pending)
                pending = []
                continue
            if line == "" or line.startswith("//"):
                if line.startswith("//") and not line.startswith("///"):
                    pending = []
                continue
            pending = []
    return docs


def parse_mbti(path: Path) -> list[dict]:
    """Parse a pkg.generated.mbti into ordered sections of items."""
    sections: list[dict] = []
    current = None
    lines = path.read_text(encoding="utf-8").splitlines()
    i = 0
    while i < len(lines):
        raw = lines[i]
        line = raw.strip()
        m = re.match(r"^//\s+(Values|Errors|Types and methods|Type aliases|Traits)\s*$", line)
        if m:
            current = {"title": m.group(1), "items": []}
            sections.append(current)
            i += 1
            continue
        if current is None or not line or line.startswith("//") or line.startswith("import {") or line == "}":
            i += 1
            continue
        if line.startswith("#") or line.startswith("pub"):
            attrs = []
            while i < len(lines) and lines[i].strip().startswith("#"):
                attrs.append(lines[i].strip())
                i += 1
            if i >= len(lines):
                break
            head = lines[i].strip()
            if re.match(r"pub(?:\([^)]*\))?\s+(?:struct|enum|suberror|trait)\s+[A-Za-z0-9_]+", head):
                name = re.match(r"pub(?:\([^)]*\))?\s+(?:struct|enum|suberror|trait)\s+([A-Za-z0-9_]+)", head).group(1)
                block = [head]
                i += 1
                while i < len(lines) and lines[i].strip() != "}":
                    if lines[i].strip():
                        block.append(lines[i].strip())
                    i += 1
                if i < len(lines):
                    block.append("}")
                    i += 1
                kind = "trait" if " trait " in head else ("error" if " suberror " in head else "type")
                item = {"name": name, "kind": kind, "attrs": attrs, "lines": block}
                if kind == "type" and " enum " in head:
                    item["variants"] = [b for b in block[1:-1] if b]
                if kind == "error":
                    item["variants"] = [b for b in block[1:-1] if b]
                current["items"].append(item)
                continue
            if head.startswith("pub fn "):
                mfn = re.match(r"pub fn ([A-Za-z0-9_]+(?:::[A-Za-z0-9_]+)?)", head)
                name = mfn.group(1) if mfn else head
                kind = "method" if "::" in name else "value"
                current["items"].append({"name": name, "kind": kind, "attrs": attrs, "lines": [head]})
                i += 1
                continue
            if head.startswith("pub typealias "):
                mta = re.match(r"pub typealias ([A-Za-z0-9_]+)", head)
                name = mta.group(1) if mta else head
                current["items"].append({"name": name, "kind": "alias", "attrs": attrs, "lines": [head]})
                i += 1
                continue
        i += 1
    return sections


def slug(text: str) -> str:
    s = re.sub(r"[^A-Za-z0-9]+", "-", text).strip("-").lower()
    return s or "item"


def sig_html(lines: list[str]) -> str:
    """Escape a signature and colour keywords / declared names."""
    text = "\n".join(lines)
    esc = html.escape(text, quote=False)
    esc = re.sub(r"\b(pub(?:\([^)]*\))?|fn|struct|enum|suberror|trait|typealias|raise|mut|priv|const)\b", r'<span class="kw">\1</span>', esc)
    esc = re.sub(r'(<span class="kw">fn</span> )([A-Za-z0-9_]+(?:::[A-Za-z0-9_]+)?)', r'\1<span class="fn">\2</span>', esc)
    esc = re.sub(r"(:\s*)([A-Z][A-Za-z0-9_]*|[A-Za-z0-9_.]+(?:\.[A-Za-z0-9_]+)?)(?=[,\n)])", r'\1<span class="ty">\2</span>', esc)
    return esc


def build():
    packages = []
    total_items = 0
    protocols = 0
    laws = 0
    for label, pkg_id, mbti_rel, src_rel, blurb in PACKAGES:
        sections = parse_mbti(ROOT / mbti_rel)
        docs = read_docs(ROOT / src_rel)
        count = 0
        for sec in sections:
            for item in sec["items"]:
                item["desc"] = docs.get(item["name"], "")
                count += 1
                if item["name"].startswith("law_"):
                    laws += 1
                if item["name"] == "Protocol":
                    protocols = len(item.get("variants", []))
        total_items += count
        packages.append({"label": label, "id": pkg_id or "root", "blurb": blurb, "sections": sections, "count": count})

    # Completeness guard: every public declaration in every .mbti must be rendered.
    rendered = set()
    for pkg in packages:
        for sec in pkg["sections"]:
            for item in sec["items"]:
                rendered.add((pkg["id"], item["name"]))
    for label, pkg_id, mbti_rel, src_rel, blurb in PACKAGES:
        text = (ROOT / mbti_rel).read_text(encoding="utf-8")
        pid = pkg_id or "root"
        for m in re.finditer(r"pub fn ([A-Za-z0-9_]+(?:::[A-Za-z0-9_]+)?)", text):
            if (pid, m.group(1)) not in rendered:
                sys.exit(f"gen_api: missing fn {m.group(1)} in package {label}")
        for m in re.finditer(r"pub(?:\([^)]*\))?\s+(?:struct|enum|suberror|trait)\s+([A-Za-z0-9_]+)", text):
            if (pid, m.group(1)) not in rendered:
                sys.exit(f"gen_api: missing type {m.group(1)} in package {label}")
    if protocols == 0:
        sys.exit("gen_api: Protocol enum not found")

    logo_svg = (DOCS / "assets" / "logo.svg").read_text(encoding="utf-8")
    logo_paths = "".join(re.findall(r'<path class="[a-z]+" d="[^"]+"(?: fill-rule="evenodd")?\s*/>', logo_svg))
    logo = f'<svg class="logo-svg" viewBox="0 0 64 64" width="24" height="24" aria-hidden="true" focusable="false">{logo_paths}</svg>'

    jump = "\n".join(
        f'      <a href="#pkg-{p["id"]}">{html.escape(p["label"])} <span>{p["count"]}</span></a>' for p in packages
    )
    body_parts = []
    for p in packages:
        sec_html = []
        for sec in p["sections"]:
            key, fallback = SECTION_TITLES[sec["title"]]
            if not sec["items"]:
                continue
            sec_html.append(f'        <div class="api-group-label" data-i18n="{key}">{fallback}</div>')
            for item in sec["items"]:
                iid = f'{p["id"]}-{slug(item["name"])}'
                sig = sig_html(item["lines"])
                desc = f'<div class="api-desc">{html.escape(item["desc"])}</div>' if item["desc"] else ""
                label_map = {"value": "fn", "method": "method", "error": "error", "type": "type", "trait": "trait", "alias": "alias"}
                data_name = html.escape(item["name"] + " " + " ".join(item["lines"]), quote=True)
                sec_html.append(
                    f'        <div class="api-item" id="{iid}" data-name="{data_name}">\n'
                    f'          <pre class="api-sig"><code>{sig}</code></pre>\n'
                    f'          <span class="api-name">{label_map.get(item["kind"], item["kind"])} · {html.escape(item["name"])}</span>\n'
                    f'{desc}\n'
                    f'        </div>'
                )
        body_parts.append(f'''  <section class="api-pkg" id="pkg-{p["id"]}" aria-labelledby="pk-{p["id"]}">
    <div class="window">
      <div class="win-bar">
        <span class="win-title">
          <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><rect x="1" y="1" width="10" height="8" fill="none" stroke="currentColor" stroke-width="1.2"/><path d="M4 11 H8 M6 9 V11" stroke="currentColor" stroke-width="1.2"/></svg>
          PACKAGE {html.escape(p["label"])}
        </span>
        <span class="win-ctrl" aria-hidden="true"><i>_</i><i>□</i><i>×</i></span>
      </div>
      <div class="win-body">
        <div class="api-pkg-head"><h2 id="pk-{p["id"]}">{html.escape(p["label"])}</h2><span>{p["count"]} items</span></div>
        <p class="api-desc" style="margin-bottom:6px">{html.escape(p["blurb"])}</p>
{chr(10).join(sec_html)}
      </div>
    </div>
  </section>''')
    api_body = f'''<section class="page-head">
  <span class="kicker"><b data-i18n="api.kicker">API reference</b> / <span data-i18n="api.kickerB">generated</span></span>
  <h1 data-i18n-html="api.title">Every public item, <em>one index card.</em></h1>
  <p data-i18n="api.lede">This page is generated by <code>scripts/gen_api.py</code> from each package's <code>pkg.generated.mbti</code> and the doc comments in its source. CI re-runs the generator and requires a byte-identical file.</p>
</section>
<section class="window" aria-label="API index">
  <div class="win-bar">
    <span class="win-title">
      <svg width="12" height="12" viewBox="0 0 12 12" aria-hidden="true"><rect x="1" y="1" width="10" height="8" fill="none" stroke="currentColor" stroke-width="1.2"/><path d="M4 11 H8 M6 9 V11" stroke="currentColor" stroke-width="1.2"/></svg>
      API_REF.HTML — {total_items} PUBLIC ITEMS ACROSS {len(packages)} PACKAGES
    </span>
    <span class="win-ctrl" aria-hidden="true"><i>_</i><i>□</i><i>×</i></span>
  </div>
  <div class="win-body" style="padding:6px 20px 18px">
    <div class="api-tools">
      <label for="apiFilter" data-i18n="api.filter">Filter</label>
      <input class="field" id="apiFilter" type="search" spellcheck="false" autocomplete="off" data-i18n-ph="api.filterPh" placeholder="Filter by name or signature…">
      <span class="api-count"><span id="apiCount">{total_items} / {total_items}</span> <span data-i18n="api.note">items</span></span>
    </div>
    <nav class="api-jump" aria-label="Packages">
{jump}
    </nav>
    <p class="api-empty" id="apiEmpty" data-i18n="api.empty">No items match.</p>
  </div>
</section>
{chr(10).join(body_parts)}
<p style="margin:18px 0 0"><a class="win-btn mini" href="#content" data-i18n="api.top">Back to top</a></p>
'''

    def link(key, href, label):
        cls = ' class="active" aria-current="page"' if key == "api" else ""
        return f'<a{cls} href="{href}">{label}</a>'

    html_page = f'''<!doctype html>
<html lang="en" data-theme="light">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>moonp2p — API reference</title>
<meta name="description" content="Complete API reference for moonp2p: every public type, error, trait, function and method generated from the package interfaces.">
<meta name="color-scheme" content="light dark">
<link rel="icon" href="data:image/svg+xml,{FAVICON_URI}">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Pixelify+Sans:wght@400;500;600;700&family=Silkscreen:wght@400;700&family=IBM+Plex+Mono:wght@400;500;600&display=swap" rel="stylesheet">
<link rel="stylesheet" href="assets/style.css">
<script src="assets/stats.js"></script>
<script src="assets/site.js"></script>
</head>
<body>
<header class="topbar">
  <div class="topbar-in">
    <a class="brand" href="index.html" aria-label="moonp2p home">
      {logo}
      <span>moonp2p<small data-i18n="brand.sub">Network neighborhood</small></span>
    </a>
    <nav class="nav" aria-label="Primary">
      {link("index", "index.html", '<span data-i18n="nav.overview">Overview</span>')}
      {link("guide", "guide.html", '<span data-i18n="nav.guide">Guide</span>')}
      {link("api", "api.html", '<span data-i18n="nav.api">API</span>')}
      {link("playground", "playground.html", '<span data-i18n="nav.playground">Playground</span>')}
      <a href="{REPO}" target="_blank" rel="noopener"><span data-i18n="nav.github">GitHub</span></a>
    </nav>
    <div class="top-ctrls">
      <button class="win-btn mini" id="displayBtn" type="button" aria-haspopup="dialog" aria-controls="displayDialog"><span data-i18n="ctrl.display">Display</span> · <span id="displayReadout">AUTO</span></button>
      <button class="win-btn mini" id="monoBtn" type="button" aria-pressed="false" title="Black &amp; white mode"><span data-i18n="ctrl.bw">B&amp;W</span></button>
      <button class="win-btn mini" id="langBtn" type="button" aria-label="Language">中文</button>
    </div>
  </div>
</header>
<main class="wrap" id="content">
{api_body}
</main>
<footer class="taskbar">
  <div class="taskbar-in">
    <a class="start-btn" href="index.html">{logo}<span>moonp2p</span></a>
    <span class="slug" aria-hidden="true"></span>
    <a class="task-btn" href="index.html">MOONP2P.EXE</a>
    <a class="task-btn" href="guide.html">GUIDE</a>
    <a class="task-btn active" href="api.html">API</a>
    <a class="task-btn" href="playground.html">PLAYGROUND</a>
    <a class="task-btn" href="{REPO}" target="_blank" rel="noopener">GitHub</a>
    <span class="tray"><i aria-hidden="true"></i><span data-i18n="tray.link">LINK</span><span class="tray-clock">--:--</span><span class="egg-slot" title="Glyph Two — easter egg">{EGG_SVG}</span></span>
    <div class="foot-note"><span data-i18n="foot.note">moonp2p · Apache-2.0 · moonbitstack/moonp2p</span></div>
  </div>
</footer>
<div class="dialog" id="displayDialog" role="dialog" aria-modal="true" aria-labelledby="dispTitle">
  <div class="window dialog-win">
    <div class="win-bar">
      <span class="win-title" id="dispTitle"><span data-i18n="disp.title">Display properties</span></span>
      <button class="win-btn mini" type="button" data-close-dialog aria-label="Close">×</button>
    </div>
    <div class="dialog-body">
      <div class="dialog-group">
        <h3 data-i18n="disp.appearance">Appearance</h3>
        <label class="radio-row"><input type="radio" name="themeMode" value="system" checked><span data-i18n="disp.system">Follow system</span><small data-i18n="disp.systemHint">Dark when the OS is dark</small></label>
        <label class="radio-row"><input type="radio" name="themeMode" value="light"><span data-i18n="disp.light">Daylight (light)</span><small data-i18n="disp.lightHint">Beige panels · teal desk</small></label>
        <label class="radio-row"><input type="radio" name="themeMode" value="dark"><span data-i18n="disp.dark">CRT (dark)</span><small data-i18n="disp.darkHint">Night room · phosphor terminal</small></label>
        <label class="radio-row"><input type="radio" name="themeMode" value="scheduled"><span data-i18n="disp.scheduled">Scheduled · 07:00–19:00</span><small data-i18n="disp.scheduledHint">Day/night by the time zone below</small></label>
      </div>
      <div class="dialog-group">
        <label class="check-row"><input type="checkbox" id="dispMono"><span data-i18n="disp.mono">Black &amp; white (1-bit)</span><small data-i18n="disp.monoHint">Monochrome palette</small></label>
        <label class="form-col" for="dispTz"><span data-i18n="disp.tz">IANA time zone</span>
          <input class="field" id="dispTz" name="tz" type="text" autocomplete="off" spellcheck="false" placeholder="Asia/Shanghai">
        </label>
        <p class="hint" data-i18n="disp.tzHint">The scheduled mode and the taskbar clock use this zone. Defaults to the browser's zone.</p>
      </div>
      <div class="dialog-foot"><span class="status" id="dispStatus"></span><button class="win-btn" type="button" data-close-dialog data-i18n="disp.close">Close</button></div>
    </div>
  </div>
</div>
</body>
</html>
'''
    (DOCS / "api.html").write_text(html_page, encoding="utf-8", newline="\n")
    stats = f'window.MOONP2P_STATS = {{ "packages": {len(packages)}, "items": {total_items}, "protocols": {protocols}, "laws": {laws} }};\n'
    (DOCS / "assets" / "stats.js").write_text(stats, encoding="utf-8", newline="\n")
    print(f"gen_api: {len(packages)} packages, {total_items} public items, {protocols} protocols, {laws} laws")


if __name__ == "__main__":
    build()
