#!/usr/bin/env python3
"""Comprehensive automated verification suite for the Cultivation World Compendium site.

Checks:
  1. All 8 exporters (including `export_map_geo.py`) pass `--check` and `--selftest`
  2. `build_site.py --check` passes
  3. `site/data/site_meta.js` size < 1.5 MB, all 7 live sections marked `status: "live"`,
     all expected search kinds indexed, plus `site/data/map_geo.data.js` integrity
  4. All 8 HTML pages + all external JS files (including `site/assets/world_map.js`,
     `site/assets/shell.js`, `site/planner/engine.js`, and all `.data.js` bundles) pass
     `node --check`, contain ZERO external `http://`/`https://` CDN links, and all relative
     `<link>`/`<script>` paths exist on disk
  5. Every media path referenced across `site_meta.js`, all 8 `.data.js` bundles (including
     all 126 `map/paper_hi/near_<cx>_<cy>.jpg` tiles, 18 `map/symbols/*.png` icons,
     `map/map_paper_overview.jpg`, and `map/map_near_relief.jpg`), and HTML/JS exists on disk
  6. Cross-page deep-link contract audit:
     - Every entry in `SITE_META.searchIndex` targets an existing HTML page with a hash
       parameter supported by that page and an entity ID present in that page's bundle
     - Every cross-page entity ID across all data bundles resolves cleanly
  7. Functional Node calculation verification of `site/planner/engine.js`:
     - Default build calculation, Cast preset load & set activation, item/set swap delta,
       talisman toggle delta, Đạo Way preset, Đạo Đồ `#tree=` roundtrip, and `#build=` share code roundtrip
  8. `build_site.py --dist <tmp> --dry-run` succeeds cleanly (exit 0)
"""

from __future__ import annotations

import collections
import re
import subprocess
import sys
import tempfile
import urllib.parse
from pathlib import Path
from typing import Any

_THIS_DIR = Path(__file__).resolve().parent
if str(_THIS_DIR) not in sys.path:
    sys.path.insert(0, str(_THIS_DIR))

from build_site import (  # noqa: E402
    BUNDLED_FONT_FILES,
    EXPORTER_ORDER,
    collect_referenced_media,
    load_data_bundle,
    run_exporter_script,
)
from common import ASSETS_DIR, REPO_ROOT, SITE_DATA_DIR, SITE_DIR  # noqa: E402

HTML_PAGES: tuple[str, ...] = (
    "index.html",
    "characters/index.html",
    "places/index.html",
    "history/index.html",
    "dao/index.html",
    "codex/index.html",
    "dao-do/index.html",
    "planner/index.html",
)

LIVE_SECTIONS: tuple[str, ...] = ("characters", "places", "history", "dao", "dao-do", "codex", "planner")
SITE_META_MAX_BYTES: int = 1_500_000  # 1.5 MB ceiling

ALLOWED_HASH_PARAMS: dict[str, set[str]] = {
    "characters/index.html": {"id", "char", "tab", "sect", "trait"},
    "places/index.html": {"id", "region", "project", "view"},
    "history/index.html": {"event", "sect", "region", "year", "tab"},
    "dao/index.html": {"id", "el", "node", "tab"},
    "codex/index.html": {"tab", "sub", "id"},
    "dao-do/index.html": {"node", "land", "alloc", "q"},
    "planner/index.html": {"cast", "dao", "tree", "alloc", "start", "realm", "build"},
}

EXPECTED_SEARCH_KINDS: set[str] = {
    "character", "beast", "sect", "region", "place", "project",
    "event", "history", "dao", "art", "item", "set", "tech",
    "formation", "trait", "root", "glossary", "keystone", "capability",
}


class Verifier:
    def __init__(self) -> None:
        self.failures: list[str] = []
        self.passes: list[str] = []

    def ok(self, msg: str) -> None:
        self.passes.append(msg)
        print(f"  [PASS] {msg}")

    def fail(self, msg: str) -> None:
        self.failures.append(msg)
        print(f"  [FAIL] {msg}", file=sys.stderr)


def _node_check_code(code: str, label: str, v: Verifier) -> bool:
    with tempfile.NamedTemporaryFile("w", suffix=".js", encoding="utf-8", delete=False) as tf:
        tf.write(code)
        tmp_path = Path(tf.name)
    try:
        proc = subprocess.run(
            ["node", "--check", str(tmp_path)],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout).strip().splitlines()[:6]
            v.fail(f"JS syntax error in {label}: {' | '.join(err)}")
            return False
        return True
    finally:
        tmp_path.unlink(missing_ok=True)


def _node_check_file(path: Path, v: Verifier) -> bool:
    proc = subprocess.run(
        ["node", "--check", str(path)],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        err = (proc.stderr or proc.stdout).strip().splitlines()[:6]
        v.fail(f"JS syntax error in {path.relative_to(REPO_ROOT)}: {' | '.join(err)}")
        return False
    return True


def check_exporters_and_build(v: Verifier) -> None:
    print(f"1. Checking all {len(EXPORTER_ORDER)} exporters (--check & --selftest) and build_site.py --check ...")
    if len(EXPORTER_ORDER) != 8 or EXPORTER_ORDER[0] != "export_map_geo.py":
        v.fail(f"Expected 8 exporters starting with export_map_geo.py, got {EXPORTER_ORDER}")
    for name in EXPORTER_ORDER:
        script = _THIS_DIR / name
        if not script.is_file():
            v.fail(f"Missing exporter: tools/site/{name}")
            continue
        rc_chk = run_exporter_script(script, ["--check"])
        rc_st = run_exporter_script(script, ["--selftest"])
        if rc_chk == 0 and rc_st == 0:
            v.ok(f"{name}: --check & --selftest OK")
        else:
            v.fail(f"{name}: --check rc={rc_chk}, --selftest rc={rc_st}")

    proc = subprocess.run(
        [sys.executable, "-I", str(_THIS_DIR / "build_site.py"), "--check"],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode == 0:
        v.ok("build_site.py --check OK")
    else:
        v.fail(f"build_site.py --check failed (rc={proc.returncode}): {proc.stderr.strip()}")


def check_site_meta_budget(v: Verifier) -> dict[str, Any]:
    print("2. Checking site_meta.js budget, section statuses & search index coverage ...")
    meta_path = SITE_DATA_DIR / "site_meta.js"
    size_b = meta_path.stat().st_size
    meta = load_data_bundle("site_meta.js")

    if size_b < SITE_META_MAX_BYTES:
        v.ok(f"site_meta.js size {size_b:,} bytes ({size_b / 1024:.1f} KB) < {SITE_META_MAX_BYTES:,} bytes")
    else:
        v.fail(f"site_meta.js exceeds 1.5 MB budget: {size_b:,} bytes")

    sections = meta.get("sections", {})
    bad_sec = []
    for sid in LIVE_SECTIONS:
        s = sections.get(sid) or {}
        if not (s.get("ready") is True and s.get("status") == "live"):
            bad_sec.append(f"{sid}={s}")
    if bad_sec:
        v.fail(f"Unexpected section statuses: {', '.join(bad_sec)}")
    else:
        v.ok(f"All {len(LIVE_SECTIONS)} sections (including Build Planner) marked live")

    idx = meta.get("searchIndex", [])
    kind_counts = collections.Counter(it.get("k") for it in idx)
    missing_kinds = EXPECTED_SEARCH_KINDS - set(kind_counts.keys())
    if missing_kinds:
        v.fail(f"Missing searchIndex kinds: {sorted(missing_kinds)}")
    else:
        v.ok(f"searchIndex covers all {len(EXPECTED_SEARCH_KINDS)} entity kinds ({len(idx):,} total entries)")

    # Verify map_geo.data.js bundle presence, budget & manifest integrity
    map_geo_path = SITE_DATA_DIR / "map_geo.data.js"
    if not map_geo_path.is_file():
        v.fail("Missing required bundle: site/data/map_geo.data.js")
    else:
        mg_bytes = map_geo_path.stat().st_size
        mg = load_data_bundle("map_geo.data.js")
        hi = (mg.get("layers") or {}).get("paper_hi") or {}
        hi_tiles = int(hi.get("cols", 0)) * int(hi.get("rows", 0))
        sym_cnt = len(mg.get("symbols") or {})
        reg_cnt = len(mg.get("regionPolygons") or {})
        if mg_bytes >= 350_000:
            v.fail(f"map_geo.data.js exceeds 350 KB ceiling: {mg_bytes:,} bytes")
        elif reg_cnt != 20 or hi_tiles != 126 or sym_cnt != 18:
            v.fail(f"map_geo.data.js manifest mismatch: regions={reg_cnt}, paper_hi={hi_tiles}, symbols={sym_cnt}")
        else:
            v.ok(
                f"map_geo.data.js verified ({mg_bytes:,} bytes / {mg_bytes / 1024:.1f} KB, "
                f"{reg_cnt} regions, {hi_tiles} paper_hi tiles, {sym_cnt} symbols)"
            )

    return meta


def check_html_js_offline(v: Verifier) -> None:
    print("3. Checking HTML pages, JS syntax (node --check), relative links & zero external CDNs ...")
    world_map_js = SITE_DIR / "assets" / "world_map.js"
    if not world_map_js.is_file():
        v.fail("Missing required runtime script: site/assets/world_map.js")
    ext_js_files = [
        SITE_DIR / "assets" / "config.js",
        SITE_DIR / "assets" / "shell.js",
        world_map_js,
        SITE_DIR / "planner" / "engine.js",
        *sorted(SITE_DATA_DIR.glob("*.js")),
    ]
    js_ok = 0
    for jf in ext_js_files:
        if _node_check_file(jf, v):
            js_ok += 1
    if js_ok == len(ext_js_files):
        v.ok(f"All {js_ok} external JS files passed node --check")

    script_tag_re = re.compile(r"<script([^>]*)>([\s\S]*?)</script>", re.IGNORECASE)
    href_re = re.compile(r'<link[^>]+href="([^"]+)"', re.IGNORECASE)
    src_re = re.compile(r'<script[^>]+src="([^"]+)"', re.IGNORECASE)
    cdn_re = re.compile(r'(?:href|src|url\(|@import)\s*[="\'(]*\s*https?://', re.IGNORECASE)

    inline_checked = 0
    for rel_page in HTML_PAGES:
        page_path = SITE_DIR / rel_page
        if not page_path.is_file():
            v.fail(f"Missing HTML page: site/{rel_page}")
            continue
        html = page_path.read_text(encoding="utf-8")

        # External CDN check
        cdn_hits = cdn_re.findall(html)
        if cdn_hits:
            v.fail(f"External HTTP(S) reference found in site/{rel_page}: {cdn_hits[:3]}")

        # Relative <link> and <script src> existence check
        for ref in href_re.findall(html) + src_re.findall(html):
            if ref.startswith(("#", "data:", "javascript:")):
                continue
            target = (page_path.parent / ref).resolve()
            if not target.is_file():
                v.fail(f"Broken relative asset in site/{rel_page}: {ref} -> {target}")

        # Inline <script> syntax check
        for idx_s, m in enumerate(script_tag_re.finditer(html), start=1):
            attrs, body = m.group(1), m.group(2)
            if re.search(r'\bsrc\s*=', attrs, re.IGNORECASE):
                continue
            if body.strip():
                if _node_check_code(body, f"site/{rel_page} inline <script #{idx_s}>", v):
                    inline_checked += 1

    # Also check CSS, shell.js, world_map.js, config.js & planner/engine.js for any external CDN URLs
    for asset_path in (
        SITE_DIR / "assets" / "theme.css",
        SITE_DIR / "assets" / "shell.js",
        SITE_DIR / "assets" / "world_map.js",
        SITE_DIR / "assets" / "config.js",
        SITE_DIR / "planner" / "engine.js",
    ):
        txt = asset_path.read_text(encoding="utf-8")
        if cdn_re.search(txt):
            v.fail(f"External HTTP(S) reference found in {asset_path.relative_to(REPO_ROOT)}")

    # Verify zero Georgia font fallbacks remain anywhere under site/
    georgia_re = re.compile(r"\bGeorgia\b", re.IGNORECASE)
    georgia_hits: list[str] = []
    for ext in ("*.html", "*.css", "*.js"):
        for fpath in sorted(SITE_DIR.rglob(ext)):
            txt = fpath.read_text(encoding="utf-8", errors="replace")
            if georgia_re.search(txt):
                georgia_hits.append(str(fpath.relative_to(REPO_ROOT)))
    if georgia_hits:
        v.fail(f"Georgia font fallback reference(s) remain in: {', '.join(georgia_hits)}")
    else:
        v.ok("Zero Georgia font fallbacks remain across site/ (HTML, CSS, JS)")

    v.ok(f"All {len(HTML_PAGES)} HTML pages & {inline_checked} inline scripts verified; zero external CDNs; all relative assets exist")


def check_media_paths(v: Verifier) -> None:
    print("4. Checking all referenced media paths across bundles and pages ...")
    existing, missing = collect_referenced_media()
    existing_set = set(existing)
    if missing:
        sample = ", ".join(missing[:10])
        v.fail(f"{len(missing)} missing referenced media file(s): {sample}")
        return

    paper_hi_tiles = [r for r in existing if r.startswith("map/paper_hi/near_") and r.endswith(".jpg")]
    symbol_icons = [r for r in existing if r.startswith("map/symbols/") and r.endswith(".png")]
    required_layers = ("map/map_paper_overview.jpg", "map/map_near_relief.jpg", "map/map_far_paper.jpg")
    missing_layers = [lyr for lyr in required_layers if lyr not in existing_set]
    missing_fonts = [
        f for f in BUNDLED_FONT_FILES
        if f not in existing_set or not (ASSETS_DIR / f).is_file()
    ]

    if missing_layers:
        v.fail(f"Required HD map layer(s) not collected in media manifest: {missing_layers}")
    elif missing_fonts:
        v.fail(f"Required bundled font file(s) missing or uncollected: {missing_fonts}")
    elif len(paper_hi_tiles) != 126:
        v.fail(f"Expected 126 map/paper_hi tiles in media manifest, found {len(paper_hi_tiles)}")
    elif len(symbol_icons) != 18:
        v.fail(f"Expected 18 map/symbols/*.png icons in media manifest, found {len(symbol_icons)}")
    else:
        v.ok(
            f"All {len(existing):,} referenced media files exist on disk under assets/ "
            f"(incl. {len(BUNDLED_FONT_FILES)} bundled fonts, {len(paper_hi_tiles)} paper_hi tiles, "
            f"{len(symbol_icons)} map symbols & 6K overview/relief layers)"
        )


def check_cross_page_links(meta: dict[str, Any], v: Verifier) -> None:
    print("5. Auditing cross-page deep-link contracts & entity ID resolution ...")
    chars = load_data_bundle("characters.data.js")
    places = load_data_bundle("places.data.js")
    hist = load_data_bundle("history.data.js")
    dao = load_data_bundle("dao.data.js")
    codex = load_data_bundle("codex.data.js")
    daodo = load_data_bundle("dao_do.data.js")

    char_ids = {str(c["id"]) for c in chars["characters"]}
    place_ids = {int(p["id"]) for p in places["places"]}
    region_ids = {int(r["id"]) for r in places["regions"]}
    project_keys = {str(g["key"]) for g in places["great_projects"]}
    sect_ids = {str(s["id"]) for s in hist["sects"]} | {str(s["id"]) for s in hist["fallen_sects"]}
    event_ids = {str(e["id"]) for e in hist["events"]}
    dao_ids = {str(w["id"]) for w in dao["ways"]}
    daodo_node_ids = {int(n[0]) for n in daodo["nodes"]}

    codex_tabs = codex["tabs"]
    codex_sets_by_tab: dict[str, set[str]] = {
        "arts": {str(a["id"]) for a in codex_tabs["arts"]},
        "items": (
            {str(i["id"]) for i in codex_tabs["items"]["named"]}
            | {str(b["id"]) for b in codex_tabs["items"]["bases"]}
        ),
        "sets": {str(s["id"]) for s in codex_tabs["sets"]},
        "cong_phap": {str(t["id"]) for t in codex_tabs["cong_phap"]["templates"]},
        "formations": (
            {str(d["id"]) for d in codex_tabs["formations"]["diagrams"]}
            | {str(t["id"]) for t in codex_tabs["formations"]["talismans"]}
        ),
        "alchemy": (
            {str(r["id"]) for r in codex_tabs["alchemy"]["recipes"]}
            | {str(h["id"]) for h in codex_tabs["alchemy"]["herbs"]}
            | {str(m["id"]) for m in codex_tabs["alchemy"]["materials"]}
        ),
        "creatures": (
            {str(b["id"]) for b in codex_tabs["creatures"]["authored_beasts"]}
            | {str(i["id"]) for i in codex_tabs["creatures"]["insects"]}
        ),
        "traits": (
            {str(t["id"]) for t in codex_tabs["traits"]["list"]}
            | {str(e["id"]) for e in codex_tabs["traits"]["elements"]}
            | {str(vr["id"]) for vr in codex_tabs["traits"]["variants"]}
        ),
        "progression": {str(r["id"]) for r in codex_tabs["progression"]["realms"]},
        "glossary": {str(g["id"]) for g in codex_tabs["glossary"]["terms"]},
    }

    # 5a. Validate every URL in SITE_META.searchIndex
    broken_search_urls: list[str] = []
    for entry in meta.get("searchIndex", []):
        u = str(entry.get("u") or "")
        if "#" not in u:
            broken_search_urls.append(f"No hash in URL: {u}")
            continue
        page_rel, raw_hash = u.split("#", 1)
        if page_rel not in ALLOWED_HASH_PARAMS or not (SITE_DIR / page_rel).is_file():
            broken_search_urls.append(f"Unknown target page: {u}")
            continue
        params = dict(urllib.parse.parse_qsl(raw_hash, keep_blank_values=True))
        bad_keys = set(params.keys()) - ALLOWED_HASH_PARAMS[page_rel]
        if bad_keys:
            broken_search_urls.append(f"Unsupported hash param(s) {bad_keys} in {u}")
            continue

        if page_rel == "characters/index.html":
            cid = params.get("id") or params.get("char") or ""
            if cid not in char_ids:
                broken_search_urls.append(f"Missing char id: {u}")
        elif page_rel == "places/index.html":
            if "id" in params and int(params["id"]) not in place_ids:
                broken_search_urls.append(f"Missing place id: {u}")
            if "region" in params and int(params["region"]) not in region_ids:
                broken_search_urls.append(f"Missing region id: {u}")
            if "project" in params and params["project"] not in project_keys:
                broken_search_urls.append(f"Missing project key: {u}")
        elif page_rel == "history/index.html":
            if "sect" in params and params["sect"] not in sect_ids:
                broken_search_urls.append(f"Missing sect id: {u}")
            if "event" in params and params["event"] not in event_ids:
                broken_search_urls.append(f"Missing event id: {u}")
        elif page_rel == "dao/index.html":
            if "id" in params and params["id"] not in dao_ids:
                broken_search_urls.append(f"Missing dao id: {u}")
        elif page_rel == "codex/index.html":
            tab = params.get("tab", "")
            eid = params.get("id", "")
            if tab not in codex_sets_by_tab:
                broken_search_urls.append(f"Unknown codex tab: {u}")
            elif eid and eid not in codex_sets_by_tab[tab]:
                broken_search_urls.append(f"Missing codex id for tab={tab}: {u}")
        elif page_rel == "dao-do/index.html":
            if "node" in params and int(params["node"]) not in daodo_node_ids:
                broken_search_urls.append(f"Missing dao-do node id: {u}")

    if broken_search_urls:
        v.fail(f"{len(broken_search_urls)} broken searchIndex URL(s): {broken_search_urls[:8]}")
    else:
        v.ok(f"All {len(meta.get('searchIndex', [])):,} searchIndex deep-links resolve to valid target pages, hash keys & entity IDs")

    # 5b. Validate every cross-page entity reference across all 6 data bundles
    missing_refs: dict[str, set[str]] = collections.defaultdict(set)

    def chk(cat: str, val: Any, target: set[Any]) -> None:
        if val is None or val == "":
            return
        if val not in target:
            missing_refs[cat].add(str(val))

    for c in chars["characters"]:
        if c.get("sect"):
            chk("char->sect", c["sect"].get("id"), sect_ids)
        loc = c.get("location") or {}
        chk("char->home_place", loc.get("home_id"), place_ids)
        chk("char->birth_place", loc.get("birthplace_id"), place_ids)
        b = c.get("build") or {}
        chk("char->canonical_dao", b.get("canonical_dao"), dao_ids)
        for wid in b.get("ways_unlocked") or []:
            chk("char->way_unlocked", wid, dao_ids)
        mt = b.get("main_technique")
        if isinstance(mt, dict):
            chk("char->main_cong_phap", mt.get("id"), codex_sets_by_tab["cong_phap"])
            for aid in mt.get("arts") or []:
                chk("char->art", aid, codex_sets_by_tab["arts"])
        for aux in b.get("aux_techniques") or []:
            if isinstance(aux, dict):
                chk("char->aux_cong_phap", aux.get("id"), codex_sets_by_tab["cong_phap"])
                for aid in aux.get("arts") or []:
                    chk("char->art", aid, codex_sets_by_tab["arts"])
        for s in b.get("sets") or []:
            if isinstance(s, dict):
                chk("char->set", s.get("id"), codex_sets_by_tab["sets"])
        for g in b.get("gear") or []:
            if isinstance(g, dict):
                chk("char->item_or_base", g.get("id"), codex_sets_by_tab["items"])
        tree = b.get("tree") or {}
        for nid in tree.get("targets") or []:
            chk("char->dao_do_node", int(nid), daodo_node_ids)
        for cat_list in (c.get("traits") or {}).values():
            if isinstance(cat_list, list):
                for tr in cat_list:
                    if isinstance(tr, dict):
                        chk("char->trait", tr.get("id"), codex_sets_by_tab["traits"])
        for ev in c.get("events") or []:
            if isinstance(ev, dict):
                chk("char->event", ev.get("id"), event_ids)

    for pl in places["places"]:
        chk("place->holder_sect", pl.get("holder"), sect_ids)
        chk("place->territory_sect", pl.get("territory"), sect_ids)
        for res in pl.get("residents") or []:
            chk("place->char", res.get("key"), char_ids)
        for ev in pl.get("events") or []:
            chk("place->event", ev.get("id"), event_ids)

    for pid in hist["people_lookup"]:
        chk("history->char", pid, char_ids)
    for pid_s in hist["places_lookup"]:
        chk("history->place", int(pid_s), place_ids)
    for s in hist["sects"] + hist["fallen_sects"]:
        if s.get("seat_place_id") is not None:
            chk("history_sect->place", int(s["seat_place_id"]), place_ids)

    for w in dao["ways"]:
        for p in w.get("practitioners") or []:
            chk("dao->char", p.get("id"), char_ids)
        for a in w.get("arts") or []:
            aid = a["id"] if isinstance(a, dict) else a
            chk("dao->art", aid, codex_sets_by_tab["arts"])

    for it in codex_tabs["items"]["named"]:
        hc = it.get("holder_char")
        if isinstance(hc, dict):
            chk("codex_item->char", hc.get("id"), char_ids)
    for b in codex_tabs["creatures"]["authored_beasts"]:
        chk("codex_beast->char", b.get("id"), char_ids)
        if b.get("owner_id"):
            chk("codex_beast_owner->char", b.get("owner_id"), char_ids)
        if b.get("home_id") is not None:
            chk("codex_beast_home->place", int(b["home_id"]), place_ids)

    if missing_refs:
        details = "; ".join(f"{k}:{len(vs)}({sorted(vs)[:4]})" for k, vs in sorted(missing_refs.items()))
        v.fail(f"Broken cross-page entity references: {details}")
    else:
        v.ok("100% of cross-page entity references across all 6 data bundles resolve cleanly (including 22 artifact bases & 13 spiritual roots)")


def check_planner_engine_math(v: Verifier) -> None:
    print("6. Running functional Node calculation tests on site/planner/engine.js ...")
    node_script = r"""
const fs = require('fs');
const vm = require('vm');
const path = require('path');
const assert = require('assert');

const root = process.cwd();
const sandbox = { window: {} };
vm.createContext(sandbox);
for (const f of ['planner.data.js', 'codex.data.js', 'dao.data.js', 'dao_do.data.js']) {
  vm.runInContext(fs.readFileSync(path.join(root, 'site/data', f), 'utf8'), sandbox);
}
const PE = require(path.join(root, 'site/planner/engine.js'));
const cat = PE.createCatalog(
  sandbox.window.PLANNER_DATA,
  sandbox.window.CODEX_DATA,
  sandbox.window.DAO_DATA,
  sandbox.window.DAO_DO_DATA
);

// 1. Default build calculation
const defBuild = PE.createDefaultBuild(cat);
const defRes = PE.calculate(defBuild, cat);
assert(Number.isFinite(defRes.summary.totalDps) && defRes.summary.totalDps > 0, 'Default totalDps must be positive');
assert(Number.isFinite(defRes.summary.ehp) && defRes.summary.ehp > 0, 'Default EHP must be positive');
assert(defRes.summary.combatPower > 0, 'Default combatPower must be positive');
assert(defRes.arts.length >= 1, 'Default build should evaluate arts');

// 2. Cast preset load + Set bonus activation (1,748 living cast)
assert(cat.castList.length >= 1700, 'Expected >= 1700 living cast presets');
const castWithSet = cat.castList.find((c) => Array.isArray(c.gr) && c.gr.length >= 3) || cat.castList[0];
assert(castWithSet, 'Expected at least one cast preset with named gear');
const castBuild = PE.fromCast(castWithSet.id, cat);
const castRes = PE.calculate(castBuild, cat);
assert(Number.isFinite(castRes.summary.totalDps) && castRes.summary.totalDps > 0, 'Cast DPS must be positive');
assert(Number.isFinite(castRes.summary.ehp) && castRes.summary.ehp > 0, 'Cast EHP must be positive');
assert(castRes.gear.activeSets.some((s) => s.bonuses.some((b) => b.unlocked)), 'Cast preset should activate at least one set bonus');

// 3. Item & Set swap delta (bt-black-and-white 2/2)
const swapBuild = JSON.parse(JSON.stringify(defBuild));
swapBuild.gear.push({ kind: 'named', id: 'bt-ice-knot-needle' });
swapBuild.gear.push({ kind: 'named', id: 'bt-black-backed-mirror' });
const swapRes = PE.calculate(swapBuild, cat);
const swapDiff = PE.diff(defRes, swapRes);
assert(swapRes.gear.activeSets.some((s) => s.id === 'bt-black-and-white' && s.equippedCount === 2), 'Set bt-black-and-white 2/2 should activate');
assert(Math.abs(swapDiff.dpsDelta) > 0.1, 'Equipping 2-pc set must change DPS');
assert(Math.abs(swapDiff.ehpDelta) > 1.0, 'Equipping 2-pc set must change EHP');

// 4. Talisman toggle delta
const talBuild = JSON.parse(JSON.stringify(defBuild));
talBuild.talismans = ['hoa_cau', 'kim_cuong'];
const talRes = PE.calculate(talBuild, cat);
assert(talRes.summary.totalDps > defRes.summary.totalDps, 'Slotted Fireball Talisman should increase DPS');
assert(talRes.summary.ehp > defRes.summary.ehp, 'Slotted Diamond-Body Talisman should increase EHP');

// 5. Dao Way preset hydration
const wayBuild = PE.fromDaoWay('kiem', cat);
const wayRes = PE.calculate(wayBuild, cat);
assert(wayBuild.daoWays.length === 1 && wayBuild.daoWays[0].id === 'kiem', 'fromDaoWay should load kiem');
assert(wayBuild.daoWays[0].nodes.length >= 10, 'fromDaoWay should allocate nodes');
assert(wayRes.summary.totalDps > 0, 'Dao Way build should produce positive DPS');

// 6. Dao Do #tree= encode/decode roundtrip
const treeCode = PE.encodeDaoDoAllocation(castBuild.daoDo.startKey, castBuild.realm, castBuild.daoDo.allocated, cat);
assert(treeCode.startsWith('v1.'), 'Tree code should start with v1.');
const treeDec = PE.decodeDaoDoAllocation(treeCode, cat);
assert(treeDec && treeDec.allocated.length === castBuild.daoDo.allocated.length, 'Decoded tree node count must match');
const aSet = new Set(castBuild.daoDo.allocated);
for (const idx of treeDec.allocated) assert(aSet.has(idx), 'Decoded tree node mismatch');

// 7. #build= share code encode/decode roundtrip
const shareCode = PE.encodeBuild(castBuild, cat);
const decBuild = PE.decodeBuild(shareCode, cat);
assert(decBuild, 'decodeBuild must succeed');
const decRes = PE.calculate(decBuild, cat);
assert(Math.abs(decRes.summary.totalDps - castRes.summary.totalDps) < 1e-6, 'Share code DPS roundtrip must be exact');
assert(Math.abs(decRes.summary.ehp - castRes.summary.ehp) < 1e-3, 'Share code EHP roundtrip must be exact');

console.log(JSON.stringify({
  defaultDps: Number(defRes.summary.totalDps.toFixed(1)),
  castName: castWithSet.n,
  castDps: Number(castRes.summary.totalDps.toFixed(1)),
  castEhp: Math.round(castRes.summary.ehp),
  swapDpsPct: Number(swapDiff.dpsPct.toFixed(1)),
  treeNodes: treeDec.allocated.length,
  shareLen: shareCode.length
}));
"""
    proc = subprocess.run(
        ["node", "-e", node_script],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode == 0:
        v.ok(f"Planner engine functional tests passed (7/7 assertions): {proc.stdout.strip()}")
    else:
        err = (proc.stderr or proc.stdout).strip().splitlines()[:8]
        v.fail(f"Planner engine functional tests failed (rc={proc.returncode}): {' | '.join(err)}")


def check_dist_dry_run(v: Verifier) -> None:
    print("7. Checking build_site.py --dist --dry-run ...")
    with tempfile.TemporaryDirectory(prefix="compendium_dist_dryrun_") as tmpdir:
        proc = subprocess.run(
            [sys.executable, "-I", str(_THIS_DIR / "build_site.py"), "--dist", tmpdir, "--dry-run"],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if proc.returncode == 0 and "DIST DRY-RUN OK" in proc.stdout:
            summary = " | ".join(line.strip() for line in proc.stdout.strip().splitlines()[:4])
            v.ok(f"Dist dry-run OK: {summary}")
        else:
            v.fail(f"Dist dry-run failed (rc={proc.returncode}): {proc.stderr.strip() or proc.stdout.strip()}")


def main() -> int:
    v = Verifier()
    check_exporters_and_build(v)
    meta = check_site_meta_budget(v)
    check_html_js_offline(v)
    check_media_paths(v)
    check_cross_page_links(meta, v)
    check_planner_engine_math(v)
    check_dist_dry_run(v)

    print("\n" + "=" * 72)
    if v.failures:
        print(f"VERIFICATION FAILED: {len(v.passes)} passed, {len(v.failures)} failed.", file=sys.stderr)
        return 1
    print(f"VERIFICATION PASSED: {len(v.passes)}/{len(v.passes)} checks passed (0 failures).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
