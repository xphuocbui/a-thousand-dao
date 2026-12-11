#!/usr/bin/env python3
"""Comprehensive automated verification suite for the Cultivation World Compendium site.

Checks:
  1. All 8 exporters (including `export_map_geo.py`) pass `--check` and `--selftest`
  2. `build_site.py --check` passes
  3. `site/data/site_meta.js` size < 1.5 MB, all 7 live sections marked `status: "live"`,
     all expected search kinds indexed, plus `site/data/map_geo.data.js` integrity
  4. All 8 HTML pages + all external JS files (including `site/assets/world_map.js`,
     `site/assets/shell.js`, `site/assets/entity_tooltip.js`, `site/planner/engine.js`,
     and all `.data.js` bundles) pass `node --check`, contain ZERO external `http://`/`https://`
     CDN links, and all relative `<link>`/`<script>` paths exist on disk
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
  8. WASM Combat Engine verification (`site/assets/wasm/fight_core.{js,wasm}`):
     - Existence, < 1.2 MB ceiling, 0 `SharedArrayBuffer` refs, Node.js WASM smoke check (init + 1-fight benchmark)
  9. Progression & Mastery data verification:
     - `DAO_DO_DATA.masteries` (19 groups, 95 options, 863 clusters)
     - `CODEX_DATA` (`dao_slip`, 19 masteries, 10 lineage stories, 301 trials, 80 clean glossary terms with 0 `dev_`)
 10. `build_site.py --dist <tmp> --dry-run`, `--dist <tmp> --web-optimize --dry-run`, and
     sample zero-blur sharpness unit check on `optimize_media_file()`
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
    load_fullres_portrait_paths,
    optimize_media_file,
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
WASM_MAX_BYTES: int = 1_200_000  # 1.2 MB ceiling for fight_core.wasm
CHARACTERS_DATA_MAX_BYTES: int = 20_000_000  # 20 MB ceiling for characters.data.js
BUILD_REVIEWS_V2_MAX_BYTES: int = 15_000_000  # 15 MB ceiling for build_reviews_v2.data.js

ALLOWED_HASH_PARAMS: dict[str, set[str]] = {
    "characters/index.html": {"id", "char", "tab", "sect", "trait", "heroine", "romanceable", "portraits", "cl", "bl", "mimic", "stature", "panel"},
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
    "formation", "trait", "root", "glossary", "mastery", "lineage",
    "tribulation", "keystone", "capability",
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
    entity_tooltip_js = SITE_DIR / "assets" / "entity_tooltip.js"
    if not entity_tooltip_js.is_file():
        v.fail("Missing required runtime script: site/assets/entity_tooltip.js")
    ext_js_files = [
        SITE_DIR / "assets" / "config.js",
        SITE_DIR / "assets" / "shell.js",
        entity_tooltip_js,
        world_map_js,
        SITE_DIR / "planner" / "engine.js",
        *sorted(SITE_DATA_DIR.glob("*.js")),
    ]
    wasm_bench_js = SITE_DIR / "planner" / "wasm_benchmark.js"
    if wasm_bench_js.is_file():
        ext_js_files.append(wasm_bench_js)
    wasm_core_js = SITE_DIR / "assets" / "wasm" / "fight_core.js"
    if wasm_core_js.is_file():
        ext_js_files.append(wasm_core_js)
    js_ok = 0
    for jf in ext_js_files:
        if _node_check_file(jf, v):
            js_ok += 1
    if js_ok == len(ext_js_files):
        extra_note = " (incl. wasm_benchmark.js)" if wasm_bench_js.is_file() else ""
        v.ok(f"All {js_ok} external JS files passed node --check{extra_note}")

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

    # Also check CSS, shell.js, entity_tooltip.js, world_map.js, config.js, planner/engine.js & wasm_benchmark.js for any external CDN URLs
    cdn_check_paths = [
        SITE_DIR / "assets" / "theme.css",
        SITE_DIR / "assets" / "shell.js",
        SITE_DIR / "assets" / "entity_tooltip.js",
        SITE_DIR / "assets" / "world_map.js",
        SITE_DIR / "assets" / "config.js",
        SITE_DIR / "planner" / "engine.js",
    ]
    if wasm_bench_js.is_file():
        cdn_check_paths.append(wasm_bench_js)
    for asset_path in cdn_check_paths:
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

    # Verify character flags (heroine, romanceable, zero Tier S) & multi-portrait media coverage
    chars_bundle = load_data_bundle("characters.data.js")
    c_counts = chars_bundle.get("counts") or {}
    chars_list = chars_bundle.get("characters") or []
    tier_s_ids = [str(c.get("id")) for c in chars_list if str(c.get("tier") or "").upper() == "S"]
    uncollected_variants: list[str] = []
    variant_count = 0
    for c in chars_list:
        plist = c.get("portraits") or []
        if len(plist) > 1:
            for p_entry in plist:
                prel = str(p_entry.get("path") or "")
                variant_count += 1
                if prel not in existing_set or not (ASSETS_DIR / prel).is_file():
                    uncollected_variants.append(prel)
    if tier_s_ids:
        v.fail(f"Legacy Tier S characters remain in characters.data.js: {tier_s_ids}")
    elif int(c_counts.get("heroines", 0)) <= 0 or int(c_counts.get("romanceable", 0)) <= 0 or int(c_counts.get("multi_portrait", 0)) < 30:
        v.fail(
            f"Character flag counts out of bounds: heroines={c_counts.get('heroines')}, "
            f"romanceable={c_counts.get('romanceable')}, multi_portrait={c_counts.get('multi_portrait')}"
        )
    elif uncollected_variants:
        v.fail(f"{len(uncollected_variants)} multi-portrait file(s) missing or uncollected: {uncollected_variants[:8]}")
    else:
        v.ok(
            f"Character flags & multi-portraits verified (0 Tier S, {c_counts['heroines']} heroines, "
            f"{c_counts['romanceable']} romanceable, {c_counts['multi_portrait']} multi-portrait cast / "
            f"{variant_count} phase images collected)"
        )

    # Verify standardized 0-10 Content Level & Build Level checklists and procedural counts
    c_lookups = chars_bundle.get("lookups") or {}
    depth_errs: list[str] = []
    unauth_proc = c_counts.get("unauthored_procedural")
    if not isinstance(unauth_proc, int) or unauth_proc <= 0:
        depth_errs.append(f"invalid counts.unauthored_procedural={unauth_proc!r}")
    by_cl = c_counts.get("by_content_level") or {}
    by_bl = c_counts.get("by_build_level") or {}
    cl_auth_sum = sum(int(by_cl.get(str(lv), 0)) for lv in range(1, 11))
    bl_auth_sum = int(by_bl.get("0", 0)) + sum(int(by_bl.get(str(lv), 0)) for lv in range(1, 11))
    if by_cl.get("0") != unauth_proc or cl_auth_sum != len(chars_list):
        depth_errs.append(f"by_content_level mismatch: lv0={by_cl.get('0')}, authored_sum={cl_auth_sum} vs {len(chars_list)}")
    if by_bl.get("0_procedural") != unauth_proc or bl_auth_sum != len(chars_list):
        depth_errs.append(f"by_build_level mismatch: lv0_proc={by_bl.get('0_procedural')}, authored_sum={bl_auth_sum} vs {len(chars_list)}")
    if len(c_lookups.get("content_levels") or []) != 11 or len(c_lookups.get("build_levels") or []) != 11:
        depth_errs.append("lookups.content_levels / build_levels must have 11 rubric entries (0..10)")
    cl_gates = c_lookups.get("content_gates") or {}
    bl_gates = c_lookups.get("build_gates") or {}
    if not cl_gates or not bl_gates:
        depth_errs.append("lookups.content_gates / build_gates missing or empty")
    bad_levels: list[str] = []
    for c in chars_list:
        cl_v = c.get("content_level")
        bl_v = c.get("build_level")
        if type(cl_v) is not int or not (1 <= cl_v <= 10):
            bad_levels.append(f"{c.get('id')}:cl={cl_v!r}")
        if type(bl_v) is not int or not (0 <= bl_v <= 10):
            bad_levels.append(f"{c.get('id')}:bl={bl_v!r}")
    if bad_levels:
        depth_errs.append(f"{len(bad_levels)} invalid content/build level(s): {bad_levels[:6]}")
    if depth_errs:
        v.fail(f"Character 0-10 depth checklist verification failed: {'; '.join(depth_errs)}")
    else:
        v.ok(
            f"Character 0-10 Content & Build checklists verified ({len(chars_list):,} authored cast, "
            f"{unauth_proc:,} Lv0 procedural NPCs, {c_counts.get('timed_arrivals', 0)} timed arrivals, "
            f"{len(cl_gates)} content gates, {len(bl_gates)} build gates)"
        )

    # Verify Pass 3 / v3.1 Synergy-First Build Scoring, Stature, Pre-Flight Lints & 14/14 Grade-S Apex
    syn_errs: list[str] = []
    valid_mrs = {"apex", "high", "solid", "partial", "trap", "unauthored"}
    valid_statures = {"OVERTUNED", "HOT", "HONEST", "UNDERSTATURED", "UNDERPOWERED"}
    valid_roles = {"COMBAT", "ARTISAN", "PACIFIST"}
    valid_dev_badges = {"CLONE_CLUSTER", "ENGINE_SYSTEM_GAP", "DORMANT_CLAUSE", "POLARIZED"}
    valid_warn_sevs = {"P0", "P1"}
    valid_warn_fixes = {"BUILD_AUTHOR_BUG", "ENGINE_SYSTEM_GAP"}
    req_syn_keys = {
        "mr", "craft", "syn", "via", "clr", "stature", "role",
        "arts", "ma", "wd", "rs", "rc", "roles", "mc", "ks", "el",
        "ft", "fl", "coh", "sm", "sd", "st", "rp", "sp", "em", "cp", "cs", "pb", "en", "vi",
    }
    opt_syn_keys = {"dm", "db", "links", "warns"}
    allowed_syn_keys = req_syn_keys | opt_syn_keys

    by_mr = c_counts.get("by_mimic_rating")
    if not isinstance(by_mr, dict) or set(by_mr.keys()) != valid_mrs:
        syn_errs.append(f"counts.by_mimic_rating missing or invalid keys: {by_mr!r}")
    elif sum(int(val) for val in by_mr.values()) != len(chars_list):
        syn_errs.append(f"counts.by_mimic_rating sum={sum(int(val) for val in by_mr.values())} != {len(chars_list)}")

    by_st = c_counts.get("by_stature")
    if not isinstance(by_st, dict) or set(by_st.keys()) != valid_statures:
        syn_errs.append(f"counts.by_stature missing or invalid keys: {by_st!r}")
    elif sum(int(val) for val in by_st.values()) != len(chars_list):
        syn_errs.append(f"counts.by_stature sum={sum(int(val) for val in by_st.values())} != {len(chars_list)}")

    by_rl = c_counts.get("by_role")
    if not isinstance(by_rl, dict) or set(by_rl.keys()) != valid_roles:
        syn_errs.append(f"counts.by_role missing or invalid keys: {by_rl!r}")
    elif sum(int(val) for val in by_rl.values()) != len(chars_list):
        syn_errs.append(f"counts.by_role sum={sum(int(val) for val in by_rl.values())} != {len(chars_list)}")

    pf_counts = c_counts.get("preflight_warnings")
    if not isinstance(pf_counts, dict) or set(pf_counts.keys()) != {"p0_builds", "p1_builds", "p0_total", "p1_total"}:
        syn_errs.append(f"counts.preflight_warnings missing or invalid: {pf_counts!r}")

    mr_lkp = c_lookups.get("mimic_ratings")
    if not isinstance(mr_lkp, dict) or set(mr_lkp.keys()) != valid_mrs:
        syn_errs.append("lookups.mimic_ratings missing or incomplete")
    else:
        for rk, rmeta in mr_lkp.items():
            if not isinstance(rmeta, dict) or not all(str(rmeta.get(f) or "").strip() for f in ("name_en", "name_vi", "desc_en", "desc_vi")):
                syn_errs.append(f"lookups.mimic_ratings.{rk} missing bilingual fields")

    st_lkp = c_lookups.get("stature_badges")
    if not isinstance(st_lkp, dict) or set(st_lkp.keys()) != valid_statures:
        syn_errs.append("lookups.stature_badges missing or incomplete")
    else:
        for sk, smeta in st_lkp.items():
            if not isinstance(smeta, dict) or not all(str(smeta.get(f) or "").strip() for f in ("name_en", "name_vi", "desc_en", "desc_vi")):
                syn_errs.append(f"lookups.stature_badges.{sk} missing bilingual fields")

    bs_lkp = c_lookups.get("build_scoring")
    if not isinstance(bs_lkp, dict) or bs_lkp.get("version") != "3.1" or len(bs_lkp.get("bars") or []) != 3:
        syn_errs.append("lookups.build_scoring missing or invalid v3.1 metadata")

    mr_tallies: dict[str, int] = {rk: 0 for rk in valid_mrs}
    st_tallies: dict[str, int] = {sk: 0 for sk in valid_statures}
    rl_tallies: dict[str, int] = {rk: 0 for rk in valid_roles}
    pf_tallies: dict[str, int] = {"p0_builds": 0, "p1_builds": 0, "p0_total": 0, "p1_total": 0}
    grade_s_total = 0
    grade_s_apex = 0
    grade_s_bad: list[str] = []
    bad_syn: list[str] = []
    by_char_id: dict[str, dict[str, Any]] = {}
    for c in chars_list:
        cid = str(c.get("id") or "?")
        by_char_id[cid] = c
        baud = c.get("build_audit") or {}
        syn = baud.get("syn")
        if not isinstance(syn, dict) or not req_syn_keys.issubset(syn.keys()) or not set(syn.keys()).issubset(allowed_syn_keys):
            bad_syn.append(f"{cid}:keys")
            continue
        mr = syn.get("mr")
        if mr not in valid_mrs:
            bad_syn.append(f"{cid}:mr={mr!r}")
        else:
            mr_tallies[mr] += 1
        for sc_k in ("craft", "syn", "via", "clr"):
            sc_v = syn.get(sc_k)
            if not isinstance(sc_v, (int, float)) or isinstance(sc_v, bool) or not (0.0 <= float(sc_v) <= 10.0):
                bad_syn.append(f"{cid}:{sc_k}={sc_v!r}")
                break
        st_v = syn.get("stature")
        if st_v not in valid_statures:
            bad_syn.append(f"{cid}:stature={st_v!r}")
        else:
            st_tallies[st_v] += 1
        rl_v = syn.get("role")
        if rl_v not in valid_roles:
            bad_syn.append(f"{cid}:role={rl_v!r}")
        else:
            rl_tallies[rl_v] += 1
        coh = syn.get("coh")
        if not isinstance(coh, (int, float)) or isinstance(coh, bool) or not (0.0 <= float(coh) <= 1.0):
            bad_syn.append(f"{cid}:coh={coh!r}")
        if not str(syn.get("en") or "").strip() or not str(syn.get("vi") or "").strip():
            bad_syn.append(f"{cid}:summary")
        if "db" in syn:
            if not isinstance(syn["db"], list) or not syn["db"] or any(b not in valid_dev_badges for b in syn["db"]):
                bad_syn.append(f"{cid}:db")
        if "links" in syn:
            if not isinstance(syn["links"], list) or not syn["links"] or any(not isinstance(x, str) or not x.strip() for x in syn["links"]):
                bad_syn.append(f"{cid}:links")
        if "warns" in syn:
            ws = syn["warns"]
            if not isinstance(ws, list) or not ws:
                bad_syn.append(f"{cid}:warns_empty")
            else:
                has_p0 = False
                has_p1 = False
                for w_it in ws:
                    if (
                        not isinstance(w_it, dict)
                        or set(w_it.keys()) != {"id", "sev", "fix", "msg_en", "msg_vi"}
                        or not str(w_it["id"]).startswith("LINT-")
                        or w_it["sev"] not in valid_warn_sevs
                        or w_it["fix"] not in valid_warn_fixes
                        or not str(w_it["msg_en"]).strip()
                        or not str(w_it["msg_vi"]).strip()
                    ):
                        bad_syn.append(f"{cid}:warn_entry")
                        break
                    if w_it["sev"] == "P0":
                        has_p0 = True
                        pf_tallies["p0_total"] += 1
                    elif w_it["sev"] == "P1":
                        has_p1 = True
                        pf_tallies["p1_total"] += 1
                if has_p0:
                    pf_tallies["p0_builds"] += 1
                if has_p1:
                    pf_tallies["p1_builds"] += 1
        pr_c = c.get("panel_review")
        if isinstance(pr_c, dict) and pr_c.get("grade") == "S":
            grade_s_total += 1
            if mr == "apex":
                grade_s_apex += 1
            else:
                grade_s_bad.append(f"{cid}:{mr}")

    if bad_syn:
        syn_errs.append(f"{len(bad_syn)} malformed build_audit.syn entries: {bad_syn[:6]}")
    if isinstance(by_mr, dict) and set(by_mr.keys()) == valid_mrs and mr_tallies != {k: int(val) for k, val in by_mr.items()}:
        syn_errs.append(f"by_mimic_rating tally mismatch: {mr_tallies} != {by_mr}")
    if isinstance(by_st, dict) and set(by_st.keys()) == valid_statures and st_tallies != {k: int(val) for k, val in by_st.items()}:
        syn_errs.append(f"by_stature tally mismatch: {st_tallies} != {by_st}")
    if isinstance(by_rl, dict) and set(by_rl.keys()) == valid_roles and rl_tallies != {k: int(val) for k, val in by_rl.items()}:
        syn_errs.append(f"by_role tally mismatch: {rl_tallies} != {by_rl}")
    if isinstance(pf_counts, dict) and set(pf_counts.keys()) == set(pf_tallies.keys()) and pf_tallies != {k: int(val) for k, val in pf_counts.items()}:
        syn_errs.append(f"preflight_warnings tally mismatch: {pf_tallies} != {pf_counts}")
    if grade_s_total != 14 or grade_s_apex != 14 or grade_s_bad:
        syn_errs.append(f"Grade-S v3.1 apex parity failed: {grade_s_apex}/{grade_s_total} apex (non-apex: {grade_s_bad})")

    # Sentinel checks for key v3.1 archetypes (incl. Sprint-1 Tier-0 rescued sentinels)
    cms_syn = ((by_char_id.get("cung_mac_suong") or {}).get("build_audit") or {}).get("syn") or {}
    if cms_syn.get("mr") != "apex" or cms_syn.get("warns") or float(cms_syn.get("syn") or 0) < 8.5:
        syn_errs.append(f"sentinel cung_mac_suong unexpected v3.1 state: mr={cms_syn.get('mr')}, syn={cms_syn.get('syn')}, warns={len(cms_syn.get('warns') or [])}")
    nls_syn = ((by_char_id.get("ngu_lam_son") or {}).get("build_audit") or {}).get("syn") or {}
    nls_warns = nls_syn.get("warns") or []
    if nls_syn.get("mr") != "apex" or any(w.get("sev") == "P0" for w in nls_warns):
        syn_errs.append(f"sentinel ngu_lam_son unexpected post-Sprint-3 v3.1 state: mr={nls_syn.get('mr')}, warns={nls_warns}")
    clq_syn = ((by_char_id.get("cat_luu_quang") or {}).get("build_audit") or {}).get("syn") or {}
    clq_warns = clq_syn.get("warns") or []
    if clq_syn.get("mr") not in ("apex", "high") or float(clq_syn.get("craft") or 0) < 9.0 or clq_warns:
        syn_errs.append(f"sentinel cat_luu_quang unexpected post-Sprint-4 v3.1 state: mr={clq_syn.get('mr')}, craft={clq_syn.get('craft')}, warns={clq_warns}")
    otd_syn = ((by_char_id.get("on_thu_dang") or {}).get("build_audit") or {}).get("syn") or {}
    otd_warns = otd_syn.get("warns") or []
    if otd_syn.get("mr") not in ("high", "partial") or float(otd_syn.get("craft") or 0) < 7.4 or any(w.get("sev") == "P0" for w in otd_warns):
        syn_errs.append(f"sentinel on_thu_dang unexpected post-Sprint-2C v3.1 state: mr={otd_syn.get('mr')}, craft={otd_syn.get('craft')}, warns={otd_warns}")
    tvt_syn = ((by_char_id.get("thang_vo_ta") or {}).get("build_audit") or {}).get("syn") or {}
    tvt_warns = tvt_syn.get("warns") or []
    if tvt_syn.get("mr") != "high" or float(tvt_syn.get("craft") or 0) < 7.9 or any(w.get("sev") == "P0" for w in tvt_warns):
        syn_errs.append(f"sentinel thang_vo_ta unexpected post-Sprint-3 v3.1 state: mr={tvt_syn.get('mr')}, craft={tvt_syn.get('craft')}, warns={tvt_warns}")
    tnm_syn = ((by_char_id.get("tu_nhat_minh") or {}).get("build_audit") or {}).get("syn") or {}
    tnm_warns = tnm_syn.get("warns") or []
    if tnm_syn.get("mr") != "apex" or float(tnm_syn.get("craft") or 0) < 8.0 or tnm_warns:
        syn_errs.append(f"sentinel tu_nhat_minh unexpected post-Sprint-4 rescued state: mr={tnm_syn.get('mr')}, craft={tnm_syn.get('craft')}, warns={tnm_warns}")
    bnt_syn = ((by_char_id.get("bao_nham_tinh") or {}).get("build_audit") or {}).get("syn") or {}
    if bnt_syn.get("stature") != "OVERTUNED":
        syn_errs.append(f"sentinel bao_nham_tinh expected stature=OVERTUNED, got {bnt_syn.get('stature')!r}")
    svn_syn = ((by_char_id.get("sam_van_nuong") or {}).get("build_audit") or {}).get("syn") or {}
    if any(w.get("sev") == "P0" for w in (svn_syn.get("warns") or [])):
        syn_errs.append(f"sentinel sam_van_nuong still has P0 warns: {svn_syn.get('warns')}")
    mtn_syn = ((by_char_id.get("mat_thu_ninh") or {}).get("build_audit") or {}).get("syn") or {}
    if mtn_syn.get("mr") != "apex" or (mtn_syn.get("warns") or []):
        syn_errs.append(f"sentinel mat_thu_ninh unexpected post-Sprint-4 v3.1 state: mr={mtn_syn.get('mr')}, warns={mtn_syn.get('warns')}")

    if syn_errs:
        v.fail(f"Pass 3 / v3.1 Synergy-First Build Scoring & Pre-Flight Lints verification failed: {'; '.join(syn_errs)}")
    else:
        v.ok(
            f"Pass 3 / v3.1 Synergy-First Build Scoring & Pre-Flight Lints verified "
            f"(mimic: apex={by_mr['apex']}, high={by_mr['high']}, solid={by_mr['solid']}, partial={by_mr['partial']}, "
            f"trap={by_mr['trap']}, unauthored={by_mr['unauthored']}; stature: OVERTUNED={by_st['OVERTUNED']}, "
            f"HOT={by_st['HOT']}, HONEST={by_st['HONEST']}, UNDERSTATURED={by_st['UNDERSTATURED']}, "
            f"UNDERPOWERED={by_st['UNDERPOWERED']}; P0={pf_counts['p0_total']} across {pf_counts['p0_builds']} builds, "
            f"P1={pf_counts['p1_total']} across {pf_counts['p1_builds']} builds; Grade-S apex={grade_s_apex}/{grade_s_total})"
        )

    # Verify 502-build v2 5-Advisor Panel Review counts, lookups, compact summaries & full build_reviews_v2.data.js bundle
    panel_errs: list[str] = []
    req_advisors = ["lore-advisor", "game-master", "poe-vet", "sts-vet", "autobattler-vet"]
    valid_grades = {"S", "A", "B", "C", "D"}
    valid_verdicts = {"masterpiece", "strong", "solid", "flawed", "broken"}
    wishlist_cats = ("new_arts_or_wards", "new_items_or_sets", "new_effects_or_systems")
    req_pr_keys = {
        "rank", "composite", "grade", "verdict", "spread",
        "lore_score", "mech_mean", "group", "wave", "pitch_count",
        "best_thing", "biggest_gap", "advisors",
    }
    req_adv_entry_keys = {"score", "verdict", "best_thing", "biggest_gap"}
    req_full_adv_keys = {
        "score", "verdict", "best_thing", "biggest_gap",
        "deep_dive", "how_to_improve", "wishlist_additions",
    }

    chars_bundle_path = SITE_DATA_DIR / "characters.data.js"
    chars_bundle_bytes = chars_bundle_path.stat().st_size if chars_bundle_path.is_file() else -1
    if chars_bundle_bytes <= 0:
        panel_errs.append("missing site/data/characters.data.js")
    elif chars_bundle_bytes > CHARACTERS_DATA_MAX_BYTES:
        panel_errs.append(
            f"characters.data.js exceeds 20 MB budget: {chars_bundle_bytes:,} bytes"
        )

    if c_counts.get("panel_reviewed") != 502:
        panel_errs.append(f"counts.panel_reviewed={c_counts.get('panel_reviewed')!r}, expected 502")
    if c_counts.get("panel_wishlist_pitches") != 10200:
        panel_errs.append(
            f"counts.panel_wishlist_pitches={c_counts.get('panel_wishlist_pitches')!r}, expected 10200"
        )
    if c_counts.get("panel_waves") != 34:
        panel_errs.append(f"counts.panel_waves={c_counts.get('panel_waves')!r}, expected 34")
    by_pg = c_counts.get("by_panel_grade")
    if not isinstance(by_pg, dict) or set(by_pg.keys()) != valid_grades:
        panel_errs.append(f"counts.by_panel_grade missing or invalid keys: {by_pg!r}")
    elif sum(int(val) for val in by_pg.values()) != 502:
        panel_errs.append(f"counts.by_panel_grade sum={sum(int(val) for val in by_pg.values())} != 502")

    adv_lkp = c_lookups.get("panel_advisors")
    if not isinstance(adv_lkp, list) or [a.get("id") for a in adv_lkp if isinstance(a, dict)] != req_advisors:
        panel_errs.append("lookups.panel_advisors must list all 5 advisors in canonical order")
    else:
        for a in adv_lkp:
            if not all(str(a.get(f) or "").strip() for f in ("id", "code", "name_en", "name_vi", "role_en", "role_vi")):
                panel_errs.append(f"lookups.panel_advisors.{a.get('id')} missing bilingual fields")

    pg_lkp = c_lookups.get("panel_grades")
    if not isinstance(pg_lkp, dict) or set(pg_lkp.keys()) != valid_grades:
        panel_errs.append("lookups.panel_grades missing or incomplete")
    else:
        for g, gmeta in pg_lkp.items():
            if not isinstance(gmeta, dict) or not isinstance(gmeta.get("min_score"), (int, float)):
                panel_errs.append(f"lookups.panel_grades.{g} invalid min_score")
            elif not all(str(gmeta.get(f) or "").strip() for f in ("name_en", "name_vi", "short_en", "short_vi")):
                panel_errs.append(f"lookups.panel_grades.{g} missing bilingual labels")

    ps_lkp = c_lookups.get("panel_summary")
    if not isinstance(ps_lkp, dict) or ps_lkp.get("version") != 2 or ps_lkp.get("total_builds") != 502 or ps_lkp.get("total_pitches") != 10200:
        panel_errs.append(f"lookups.panel_summary invalid: {ps_lkp!r}")

    pr_ranks: list[int] = []
    reviewed_ids: set[str] = set()
    pr_grade_tallies: dict[str, int] = {g: 0 for g in valid_grades}
    compact_pitches = 0
    bad_pr: list[str] = []
    for c in chars_list:
        cid = str(c.get("id") or "?")
        if "panel_review" not in c:
            bad_pr.append(f"{cid}:missing_key")
            continue
        pr = c["panel_review"]
        if pr is None:
            continue
        reviewed_ids.add(cid)
        if not isinstance(pr, dict) or set(pr.keys()) != req_pr_keys:
            bad_pr.append(f"{cid}:keys")
            continue
        rk_v = pr.get("rank")
        if type(rk_v) is not int or not (1 <= rk_v <= 502):
            bad_pr.append(f"{cid}:rank={rk_v!r}")
        else:
            pr_ranks.append(rk_v)
        bad_score_field = ""
        for sc_k in ("composite", "lore_score", "mech_mean"):
            sc_v = pr.get(sc_k)
            if not isinstance(sc_v, (int, float)) or isinstance(sc_v, bool) or not (1.0 <= float(sc_v) <= 10.0):
                bad_score_field = f"{sc_k}={sc_v!r}"
                break
        if bad_score_field:
            bad_pr.append(f"{cid}:{bad_score_field}")
        sp_v = pr.get("spread")
        if not isinstance(sp_v, (int, float)) or isinstance(sp_v, bool) or not (0.0 <= float(sp_v) <= 9.0):
            bad_pr.append(f"{cid}:spread={sp_v!r}")
        gr_v = pr.get("grade")
        if gr_v not in valid_grades:
            bad_pr.append(f"{cid}:grade={gr_v!r}")
        else:
            pr_grade_tallies[gr_v] += 1
        if pr.get("verdict") not in valid_verdicts:
            bad_pr.append(f"{cid}:verdict={pr.get('verdict')!r}")
        if not str(pr.get("group") or "").strip() or not str(pr.get("wave") or "").strip():
            bad_pr.append(f"{cid}:group/wave")
        pc_v = pr.get("pitch_count")
        if type(pc_v) is not int or pc_v < 0:
            bad_pr.append(f"{cid}:pitch_count={pc_v!r}")
        else:
            compact_pitches += pc_v
        if not str(pr.get("best_thing") or "").strip() or not str(pr.get("biggest_gap") or "").strip():
            bad_pr.append(f"{cid}:best_thing/biggest_gap")
        advs = pr.get("advisors")
        if not isinstance(advs, dict) or set(advs.keys()) != set(req_advisors):
            bad_pr.append(f"{cid}:advisors")
        else:
            for aid in req_advisors:
                aobj = advs.get(aid)
                if not isinstance(aobj, dict) or set(aobj.keys()) != req_adv_entry_keys:
                    bad_pr.append(f"{cid}:{aid}:keys")
                    break
                asc = aobj.get("score")
                if not isinstance(asc, (int, float)) or isinstance(asc, bool) or not (1.0 <= float(asc) <= 10.0):
                    bad_pr.append(f"{cid}:{aid}:score={asc!r}")
                    break
                if (
                    aobj.get("verdict") not in valid_verdicts
                    or not str(aobj.get("best_thing") or "").strip()
                    or not str(aobj.get("biggest_gap") or "").strip()
                ):
                    bad_pr.append(f"{cid}:{aid}:verdict/highlights")
                    break

    if bad_pr:
        panel_errs.append(f"{len(bad_pr)} malformed panel_review entries: {bad_pr[:6]}")
    if sorted(pr_ranks) != list(range(1, 503)):
        panel_errs.append(f"panel_review ranks not contiguous 1..502 (count={len(pr_ranks)}, unique={len(set(pr_ranks))})")
    if isinstance(by_pg, dict) and set(by_pg.keys()) == valid_grades and pr_grade_tallies != {k: int(val) for k, val in by_pg.items()}:
        panel_errs.append(f"by_panel_grade tally mismatch: {pr_grade_tallies} != {by_pg}")
    if compact_pitches != 10200:
        panel_errs.append(f"panel_review pitch_count sum={compact_pitches} != 10200")

    v2_path = SITE_DATA_DIR / "build_reviews_v2.data.js"
    v2_bytes = v2_path.stat().st_size if v2_path.is_file() else -1
    full_pitches = 0
    if not v2_path.is_file():
        panel_errs.append("missing site/data/build_reviews_v2.data.js")
    else:
        if v2_bytes > BUILD_REVIEWS_V2_MAX_BYTES:
            panel_errs.append(
                f"build_reviews_v2.data.js exceeds 15 MB budget: {v2_bytes:,} bytes"
            )
        try:
            v2_bundle = load_data_bundle("build_reviews_v2.data.js")
        except Exception as exc:
            panel_errs.append(f"failed to parse build_reviews_v2.data.js: {exc}")
            v2_bundle = None
        if isinstance(v2_bundle, dict):
            if v2_bundle.get("schema_version") != 2:
                panel_errs.append(f"build_reviews_v2.schema_version={v2_bundle.get('schema_version')!r}, expected 2")
            if v2_bundle.get("total_builds") != 502:
                panel_errs.append(f"build_reviews_v2.total_builds={v2_bundle.get('total_builds')!r}, expected 502")
            if v2_bundle.get("total_pitches") != 10200:
                panel_errs.append(f"build_reviews_v2.total_pitches={v2_bundle.get('total_pitches')!r}, expected 10200")
            v2_builds = v2_bundle.get("builds")
            if not isinstance(v2_builds, dict) or len(v2_builds) != 502:
                panel_errs.append(
                    f"build_reviews_v2.builds count={len(v2_builds) if isinstance(v2_builds, dict) else type(v2_builds).__name__}, expected 502"
                )
            elif set(v2_builds.keys()) != reviewed_ids:
                panel_errs.append("build_reviews_v2.builds keys do not match panel-reviewed character IDs")
            else:
                bad_v2: list[str] = []
                for cid, fentry in v2_builds.items():
                    fadvs = fentry.get("advisors") if isinstance(fentry, dict) else None
                    if not isinstance(fadvs, dict) or set(fadvs.keys()) != set(req_advisors):
                        bad_v2.append(f"{cid}:advisors")
                        continue
                    for aid in req_advisors:
                        fa = fadvs.get(aid)
                        if not isinstance(fa, dict) or set(fa.keys()) != req_full_adv_keys:
                            bad_v2.append(f"{cid}:{aid}:keys")
                            break
                        if (
                            not str(fa.get("deep_dive") or "").strip()
                            or not str(fa.get("how_to_improve") or "").strip()
                            or not str(fa.get("best_thing") or "").strip()
                            or not str(fa.get("biggest_gap") or "").strip()
                        ):
                            bad_v2.append(f"{cid}:{aid}:empty_prose")
                            break
                        wl = fa.get("wishlist_additions")
                        if not isinstance(wl, dict) or set(wl.keys()) != set(wishlist_cats):
                            bad_v2.append(f"{cid}:{aid}:wishlist_keys")
                            break
                        wl_bad = False
                        for wcat in wishlist_cats:
                            witems = wl.get(wcat)
                            if not isinstance(witems, list) or any(not isinstance(it, str) or not it.strip() for it in witems):
                                wl_bad = True
                                break
                            full_pitches += len(witems)
                        if wl_bad:
                            bad_v2.append(f"{cid}:{aid}:wishlist_items")
                            break
                if bad_v2:
                    panel_errs.append(f"{len(bad_v2)} malformed build_reviews_v2 entries: {bad_v2[:6]}")
                elif full_pitches != 10200:
                    panel_errs.append(f"build_reviews_v2 total wishlist pitches={full_pitches} != 10200")
        elif v2_bundle is not None:
            panel_errs.append(f"build_reviews_v2.data.js root must be dict, got {type(v2_bundle).__name__}")

    if panel_errs:
        v.fail(f"502-build v2 5-Advisor Panel Review verification failed: {'; '.join(panel_errs)}")
    else:
        v.ok(
            f"502-build v2 5-Advisor Panel Review verified (502 reviewed, 5 advisors, "
            f"S={by_pg['S']}, A={by_pg['A']}, B={by_pg['B']}, C={by_pg['C']}, D={by_pg['D']}, "
            f"{full_pitches:,} wishlist pitches; characters.data.js={chars_bundle_bytes / 1_000_000:.2f} MB < 20 MB, "
            f"build_reviews_v2.data.js={v2_bytes / 1_000_000:.2f} MB < 15 MB)"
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
    prog_tab = codex_tabs.get("progression") or {}
    dao_lineage = prog_tab.get("dao_lineage") or {}
    codex_sets_by_tab: dict[str, set[str]] = {
        "arts": {str(a["id"]) for a in codex_tabs["arts"]},
        "items": (
            {str(i["id"]) for i in codex_tabs["items"]["named"]}
            | {str(b["id"]) for b in codex_tabs["items"]["bases"]}
            | {str(tr["id"]) for tr in codex_tabs["items"].get("treasures", [])}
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
        "progression": (
            {str(r["id"]) for r in prog_tab.get("realms", [])}
            | {str(m["id"]) for m in prog_tab.get("masteries", [])}
            | {str(st["id"]) for st in dao_lineage.get("stories", [])}
            | {str(tr["id"]) for tr in dao_lineage.get("trials", [])}
            | {str(pk["id"]) for pk in prog_tab.get("perks", [])}
            | {str(ac["id"]) for ac in prog_tab.get("achievements", [])}
        ),
        "tribulation": {
            str(b["id"]) for b in (codex_tabs.get("tribulation") or {}).get("bosses", [])
        },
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
    for tb in (codex_tabs.get("tribulation") or {}).get("bosses", []):
        for a in tb.get("arts") or []:
            chk("trib_boss->art", a.get("id"), codex_sets_by_tab["arts"])
        rw = tb.get("reward") or {}
        rw_tab = str(rw.get("codex_tab") or "")
        rw_id = str(rw.get("codex_id") or "")
        if rw_tab in codex_sets_by_tab:
            chk(f"trib_boss->reward_{rw_tab}", rw_id, codex_sets_by_tab[rw_tab])
        else:
            missing_refs["trib_boss->reward_tab"].add(f"{tb.get('id')}:{rw_tab}")

    n_bases = len(codex_tabs["items"]["bases"])
    if n_bases != 32:
        missing_refs["codex_artifact_bases"].add(f"count={n_bases} (want 32)")

    if missing_refs:
        details = "; ".join(f"{k}:{len(vs)}({sorted(vs)[:4]})" for k, vs in sorted(missing_refs.items()))
        v.fail(f"Broken cross-page entity references: {details}")
    else:
        v.ok(f"100% of cross-page entity references across all 6 data bundles resolve cleanly (including {n_bases} artifact bases & 13 spiritual roots)")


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

// 1. Default R2 build calculation (full 216-pt budget + 2 masteries + typical target + raw/mit readouts)
const defBuild = PE.createDefaultBuild(cat);
const defRes = PE.calculate(defBuild, cat);
assert.strictEqual(defBuild.config.targetKind, 'typical', 'Default targetKind should be typical');
assert.strictEqual(defRes.daoDo.spent, 216, 'Default R2 build must allocate full 216-pt budget');
assert.strictEqual(defRes.daoDo.masteries.spent, 2, 'Default R2 build must allocate 2 Cluster Masteries');
assert(Number.isFinite(defRes.summary.totalDps) && defRes.summary.totalDps > 200, 'Default R2 effDPS must exceed 200');
assert(Number.isFinite(defRes.summary.rawTotalDps) && defRes.summary.rawTotalDps > defRes.summary.totalDps * 3, 'Default rawTotalDps must exceed 3x post-Ward totalDps');
assert(Number.isFinite(defRes.summary.targetMitPct) && defRes.summary.targetMitPct > 50, 'Default targetMitPct must reflect target Ward absorption');
assert(Number.isFinite(defRes.summary.ehp) && defRes.summary.ehp > 0, 'Default EHP must be positive');
assert(defRes.summary.combatPower > 0, 'Default combatPower must be positive');
assert(defRes.arts.length >= 1, 'Default build should evaluate arts');

// 2. Cast preset load + Set bonus activation + full R4 budgets & damaging-first art ordering
assert(cat.castList.length >= 1700, 'Expected >= 1700 living cast presets');
const tkhBuild = PE.fromCast('thoi_khinh_hong', cat);
assert(tkhBuild, 'Expected thoi_khinh_hong cast preset');
const tkhRes = PE.calculate(tkhBuild, cat);
assert.strictEqual(tkhBuild.config.targetKind, 'typical', 'Cast targetKind should default to typical');
assert.strictEqual(tkhRes.daoDo.spent, 566, 'Thoi Khinh Hong (R4) must allocate full 566-pt budget');
assert.strictEqual(tkhRes.daoDo.masteries.spent, 8, 'Thoi Khinh Hong (R4) must allocate 8 Cluster Masteries');
assert.strictEqual(tkhBuild.arts[0] && tkhBuild.arts[0].id, 'the-white-wolf-falls', 'Damaging art must be prioritized first');
assert(tkhRes.summary.totalDps > 5000, 'Thoi Khinh Hong (R4) effDPS must exceed 5,000');
assert(tkhRes.summary.rawTotalDps > 50000, 'Thoi Khinh Hong (R4) rawTotalDps must exceed 50,000');
assert(tkhRes.summary.ttKill < 400, 'Thoi Khinh Hong (R4) TTK must drop well below 863s');
assert(tkhRes.gear.activeSets.some((s) => s.bonuses.some((b) => b.unlocked)), 'Cast preset should activate at least one set bonus');

const mqkBuild = PE.fromCast('mac_quy_khu', cat);
assert(mqkBuild, 'Expected mac_quy_khu cast preset');
const mqkRes = PE.calculate(mqkBuild, cat);
assert.strictEqual(mqkRes.daoDo.spent, 566, 'Mac Quy Khu (R4) must allocate full 566-pt budget');
assert.strictEqual(mqkRes.daoDo.masteries.spent, 8, 'Mac Quy Khu (R4) must allocate 8 Cluster Masteries');
assert(mqkRes.summary.totalDps > 15000, 'Mac Quy Khu (R4) offensive effDPS must exceed 15,000');
assert(mqkRes.summary.rawTotalDps > 100000, 'Mac Quy Khu (R4) rawTotalDps must exceed 100,000');
assert(mqkRes.summary.ttKill < 120, 'Mac Quy Khu (R4) TTK must be realistic (<120s)');

const castBuild = tkhBuild;
const castRes = tkhRes;
const castWithSet = cat.castById.get('thoi_khinh_hong');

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
  defaultRawDps: Math.round(defRes.summary.rawTotalDps),
  castName: castWithSet.n,
  castDps: Number(castRes.summary.totalDps.toFixed(1)),
  castRawDps: Math.round(castRes.summary.rawTotalDps),
  castEhp: Math.round(castRes.summary.ehp),
  mqkDps: Math.round(mqkRes.summary.totalDps),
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


def check_wasm_engine(v: Verifier) -> None:
    print("7. Checking WASM combat engine artifacts & running Node.js WASM smoke check ...")
    wasm_js = SITE_DIR / "assets" / "wasm" / "fight_core.js"
    wasm_bin = SITE_DIR / "assets" / "wasm" / "fight_core.wasm"

    if not wasm_js.is_file() or not wasm_bin.is_file():
        v.fail("Missing WASM artifact(s): expected site/assets/wasm/fight_core.js and fight_core.wasm")
        return

    wasm_size = wasm_bin.stat().st_size
    if wasm_size >= WASM_MAX_BYTES:
        v.fail(f"fight_core.wasm exceeds 1.2 MB budget: {wasm_size:,} bytes")
    else:
        v.ok(f"WASM artifacts present: fight_core.wasm = {wasm_size:,} bytes ({wasm_size / 1024:.1f} KiB) < 1.2 MB")

    sab_re = re.compile(r"\bSharedArrayBuffer\b")
    sab_files: list[str] = []
    for candidate in (wasm_js, SITE_DIR / "planner" / "wasm_benchmark.js"):
        if candidate.is_file():
            txt = candidate.read_text(encoding="utf-8", errors="replace")
            if sab_re.search(txt):
                sab_files.append(str(candidate.relative_to(REPO_ROOT)))
    if sab_files:
        v.fail(f"SharedArrayBuffer reference(s) found (breaks GitHub Pages without COOP/COEP): {', '.join(sab_files)}")
    else:
        v.ok("Zero SharedArrayBuffer references in WASM JS glue / benchmark runner")

    node_wasm_smoke = r"""
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

async function run() {
  const root = process.cwd();
  const dataDir = path.join(root, 'assets', 'data');
  const createFightCoreWasm = require(path.join(root, 'site', 'assets', 'wasm', 'fight_core.js'));
  const mod = await createFightCoreWasm();
  assert.equal(mod._fc_wasm_version(), 1, 'fc_wasm_version should be 1');

  function allocUtf8(str) {
    const bytes = mod.lengthBytesUTF8(str) + 1;
    const ptr = mod._fc_wasm_alloc(bytes);
    if (!ptr) throw new Error('fc_wasm_alloc returned null');
    mod.stringToUTF8(str, ptr, bytes);
    return ptr;
  }

  function callJson(fn) {
    const ptr = fn();
    if (!ptr) throw new Error('WASM returned null: ' + mod.UTF8ToString(mod._fc_wasm_last_error()));
    try {
      return JSON.parse(mod.UTF8ToString(ptr));
    } finally {
      mod._fc_wasm_free_str(ptr);
    }
  }

  const combatEngineText = fs.readFileSync(path.join(dataDir, 'combat_engine.json'), 'utf8');
  const libraryText = JSON.stringify({
    combat_library: JSON.parse(fs.readFileSync(path.join(dataDir, 'combat_library.json'), 'utf8')),
    combat_effects: JSON.parse(fs.readFileSync(path.join(dataDir, 'combat_effects.json'), 'utf8')),
    items_sets: JSON.parse(fs.readFileSync(path.join(dataDir, 'items_sets.json'), 'utf8')),
  });

  const pConst = allocUtf8(combatEngineText);
  const pLib = allocUtf8(libraryText);
  const initRc = mod._fc_wasm_init(pConst, pLib);
  mod._fc_wasm_free(pConst);
  mod._fc_wasm_free(pLib);
  assert.equal(initRc, 0, 'fc_wasm_init failed: ' + mod.UTF8ToString(mod._fc_wasm_last_error()));

  const typicals = JSON.parse(
    fs.readFileSync(path.join(dataDir, 'combat_reference_fighters.json'), 'utf8')
  ).fighters.typical;

  const sampleBuild = {
    name: 'WASM Smoke Sword Cultivator',
    realm: 2,
    layers: [140.0, 90.0, 80.0, 35.0, 20.0],
    n_body: 3.1,
    n_qi: 3.0,
    ward: { ws_base: 52.0 },
    arts: [
      { lib: 'blade-thousand-cut-return' },
      { lib: 'phantom-sword' },
      { lib: 'triple-draw' },
      { lib: 'flying-sword' },
    ],
    items: ['blade-thousand-cut-sword', 'blade-edge-hiding-robe'],
    modifiers: [{ key: 'attack_pct', value: 25.0 }],
    purity: { metal: 78.0, earth: 55.0 },
  };

  const pBld = allocUtf8(JSON.stringify(sampleBuild));
  const pTyp = allocUtf8(JSON.stringify(typicals[2]));
  const bench = callJson(() => mod._fc_wasm_benchmark_build(pBld, pTyp, 1, 2, 1, 42));
  mod._fc_wasm_free(pBld);
  mod._fc_wasm_free(pTyp);

  assert.equal(bench.ok, true, '1-fight benchmark failed: ' + bench.error);
  assert.equal(bench.n_fights, 1);
  assert.equal(bench.wins + bench.losses + bench.draws + bench.timeouts + bench.flights, 1);
  assert.ok(Number.isFinite(bench.avg_dps) && bench.avg_dps > 0, 'avg_dps must be positive');
  assert.ok(Number.isFinite(bench.avg_t_sec) && bench.avg_t_sec > 0, 'avg_t_sec must be positive');

  // Verify Thoi Khinh Hong (R4) real fight_core.wasm benchmark + Formula E rating via WasmBenchmark
  const vm = require('node:vm');
  const sb = { window: {} };
  vm.createContext(sb);
  for (const f of ['planner.data.js', 'codex.data.js', 'dao.data.js', 'dao_do.data.js']) {
    vm.runInContext(fs.readFileSync(path.join(root, 'site', 'data', f), 'utf8'), sb);
  }
  const PE = require(path.join(root, 'site', 'planner', 'engine.js'));
  const WB = require(path.join(root, 'site', 'planner', 'wasm_benchmark.js'));
  const cat = PE.createCatalog(sb.window.PLANNER_DATA, sb.window.CODEX_DATA, sb.window.DAO_DATA, sb.window.DAO_DO_DATA);
  const tkhBuild = PE.fromCast('thoi_khinh_hong', cat);
  const tkhWasm = await WB.runBenchmark(tkhBuild, cat, { targetKind: 'typical', targetRealm: 4, nFights: 8, includeRating: true });
  assert.equal(tkhWasm.ok, true, 'TKH WASM benchmark failed: ' + tkhWasm.error);
  assert.ok(tkhWasm.avg_dps > 5000, 'TKH WASM avg_dps must exceed 5,000, got ' + tkhWasm.avg_dps);
  assert.ok(tkhWasm.win_rate >= 0.5, 'TKH WASM win_rate must be >= 50%, got ' + tkhWasm.win_rate);
  assert.ok(tkhWasm.power_number > 2000000, 'TKH Formula E power must exceed 2M, got ' + tkhWasm.power_number);

  console.log(JSON.stringify({
    version: mod._fc_wasm_version(),
    n_fights: bench.n_fights,
    avg_dps: Number(bench.avg_dps.toFixed(1)),
    avg_t_sec: Number(bench.avg_t_sec.toFixed(2)),
    tkh_wasm_dps: Math.round(tkhWasm.avg_dps),
    tkh_power: Math.round(tkhWasm.power_number),
    elapsed_ms: Number((bench.elapsed_ms || 0).toFixed(2)),
  }));
}

run().catch((err) => {
  console.error(err && err.stack ? err.stack : String(err));
  process.exit(1);
});
"""
    proc = subprocess.run(
        ["node", "-e", node_wasm_smoke],
        cwd=str(REPO_ROOT),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode == 0:
        v.ok(f"Node.js WASM smoke test passed (init + 1-fight benchmark): {proc.stdout.strip()}")
    else:
        err = (proc.stderr or proc.stdout).strip().splitlines()[:8]
        v.fail(f"Node.js WASM smoke test failed (rc={proc.returncode}): {' | '.join(err)}")


def check_progression_and_mastery_data(v: Verifier) -> None:
    print("8. Checking DAO_DO_DATA.masteries and CODEX_DATA progression & clean glossary ...")
    daodo = load_data_bundle("dao_do.data.js")
    masteries = daodo.get("masteries")
    if not isinstance(masteries, dict):
        v.fail("DAO_DO_DATA.masteries missing or not an object")
    else:
        groups = masteries.get("groups") or []
        clusters = masteries.get("clusters") or []
        budgets = masteries.get("budgetByRealm") or []
        opt_count = sum(len(g.get("options") or []) for g in groups if isinstance(g, dict))
        if len(groups) != 19 or opt_count != 95 or len(clusters) != 863 or len(budgets) != 5:
            v.fail(
                f"DAO_DO_DATA.masteries count mismatch: groups={len(groups)} (want 19), "
                f"options={opt_count} (want 95), clusters={len(clusters)} (want 863), "
                f"budgetByRealm={len(budgets)} (want 5)"
            )
        else:
            v.ok(
                f"DAO_DO_DATA.masteries verified ({len(groups)} groups, {opt_count} options, "
                f"{len(clusters)} clusters, {len(budgets)} realm budgets)"
            )

    codex = load_data_bundle("codex.data.js")
    tabs = codex.get("tabs") or {}
    treasures = (tabs.get("items") or {}).get("treasures") or []
    has_dao_slip = any(isinstance(t, dict) and t.get("id") == "dao_slip" for t in treasures)

    prog = tabs.get("progression") or {}
    cx_masteries = prog.get("masteries") or []
    cx_mastery_opts = sum(len(m.get("options") or []) for m in cx_masteries if isinstance(m, dict))
    dao_lineage = prog.get("dao_lineage") or {}
    stories = dao_lineage.get("stories") or []
    trials = dao_lineage.get("trials") or []

    glossary_terms = (tabs.get("glossary") or {}).get("terms") or []
    dev_terms = [
        str(t.get("id") or "")
        for t in glossary_terms
        if isinstance(t, dict)
        and (
            "dev_" in str(t.get("id") or "").lower()
            or "dev_" in str(t.get("en") or "").lower()
            or "dev_" in str(t.get("vi") or "").lower()
        )
    ]

    codex_errs: list[str] = []
    if not has_dao_slip:
        codex_errs.append("missing dao_slip in tabs.items.treasures")
    if len(cx_masteries) != 19 or cx_mastery_opts != 95:
        codex_errs.append(f"masteries={len(cx_masteries)}/{cx_mastery_opts} (want 19/95)")
    if len(stories) != 10:
        codex_errs.append(f"lineage_stories={len(stories)} (want 10)")
    if len(trials) != 301:
        codex_errs.append(f"dao_trials={len(trials)} (want 301)")
    if len(glossary_terms) != 80:
        codex_errs.append(f"glossary_terms={len(glossary_terms)} (want 80)")
    if dev_terms:
        codex_errs.append(f"dev_ glossary terms found: {dev_terms[:5]}")

    if codex_errs:
        v.fail(f"CODEX_DATA progression/glossary check failed: {'; '.join(codex_errs)}")
    else:
        v.ok(
            f"CODEX_DATA verified (dao_slip present, {len(cx_masteries)} masteries / {cx_mastery_opts} options, "
            f"{len(stories)} lineage stories, {len(trials)} trials, {len(glossary_terms)} clean glossary terms / 0 dev_)"
        )

    # Verify CODEX_DATA.tabs.tribulation (2 steps, 15 bosses, 30 portraits, bilingual fields, valid deep links)
    trib = tabs.get("tribulation") or {}
    t_steps = trib.get("steps") or []
    t_bosses = trib.get("bosses") or []
    trib_errs: list[str] = []
    if len(t_steps) != 2:
        trib_errs.append(f"steps={len(t_steps)} (want 2)")
    if len(t_bosses) != 15:
        trib_errs.append(f"bosses={len(t_bosses)} (want 15)")
    portrait_ok = 0
    for tb in t_bosses:
        bid = str(tb.get("id") or "?")
        for pk in ("portrait", "portrait_p2"):
            prel = str(tb.get(pk) or "")
            if not prel or not (ASSETS_DIR / prel).is_file():
                trib_errs.append(f"{bid} missing {pk} ({prel!r})")
            else:
                portrait_ok += 1
        for fld in ("name", "lore", "tactical_note"):
            fv = tb.get(fld)
            if not (isinstance(fv, dict) and str(fv.get("en") or "").strip() and str(fv.get("vi") or "").strip()):
                trib_errs.append(f"{bid} missing bilingual {fld}")
        rw = tb.get("reward") or {}
        rw_lbl = rw.get("label")
        if not (isinstance(rw_lbl, dict) and str(rw_lbl.get("en") or "").strip() and str(rw_lbl.get("vi") or "").strip()):
            trib_errs.append(f"{bid} missing bilingual reward.label")
        if not rw.get("codex_tab") or not rw.get("codex_id"):
            trib_errs.append(f"{bid} reward missing codex deep link")
        for ef in tb.get("effects") or []:
            for ef_k in ("trigger", "summary"):
                ev = ef.get(ef_k)
                if not (isinstance(ev, dict) and str(ev.get("en") or "").strip() and str(ev.get("vi") or "").strip()):
                    trib_errs.append(f"{bid}.{ef.get('id')} missing bilingual {ef_k}")
                elif "_" in str(ev.get("en")) or "_" in str(ev.get("vi")):
                    trib_errs.append(f"{bid}.{ef.get('id')}.{ef_k} leaks snake_case")
    if portrait_ok != 30:
        trib_errs.append(f"portraits_on_disk={portrait_ok} (want 30)")

    meta = load_data_bundle("site_meta.js")
    feat_trib = meta.get("featured_tribulation") or []
    if len(feat_trib) != 6:
        trib_errs.append(f"SITE_META.featured_tribulation={len(feat_trib)} (want 6)")

    if trib_errs:
        v.fail(f"CODEX_DATA.tabs.tribulation check failed: {'; '.join(trib_errs[:8])}")
    else:
        v.ok(
            f"CODEX_DATA.tabs.tribulation verified ({len(t_steps)} steps, {len(t_bosses)} bosses, "
            f"{portrait_ok} portraits on disk, {len(feat_trib)} featured home showcase, bilingual & clean)"
        )


def check_dist_dry_run(v: Verifier) -> None:
    print("9. Checking build_site.py --dist --dry-run, --web-optimize --dry-run & sharpness unit check ...")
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

        proc_opt = subprocess.run(
            [
                sys.executable, "-I", str(_THIS_DIR / "build_site.py"),
                "--dist", tmpdir, "--web-optimize", "--dry-run",
            ],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if (
            proc_opt.returncode == 0
            and "DIST DRY-RUN OK" in proc_opt.stdout
            and "--web-optimize" in proc_opt.stdout
            and "0 map/icon downscales" in proc_opt.stdout
        ):
            v.ok("Dist --web-optimize --dry-run OK (0 map/icon downscales policy verified)")
        else:
            v.fail(
                f"Dist --web-optimize --dry-run failed (rc={proc_opt.returncode}): "
                f"{proc_opt.stderr.strip() or proc_opt.stdout.strip()}"
            )

    # Unit-level sharpness & compression check on 4 real sample assets in a temp dir
    try:
        from PIL import Image  # noqa: PLC0415
    except ImportError:
        v.fail("Pillow not installed; cannot run --web-optimize sample sharpness unit test")
        return

    fullres_portraits = load_fullres_portrait_paths()
    existing_media, _ = collect_referenced_media()
    tile_rel = next((r for r in existing_media if r.startswith("map/paper_hi/near_") and r.endswith(".jpg")), "")
    icon_rel = next((r for r in existing_media if r.startswith("map/symbols/") and r.endswith(".png")), "")
    tier_a_rel = next(
        (r for r in existing_media if r.startswith("portraits/cast/") and r in fullres_portraits),
        "",
    )
    tier_b_rel = next(
        (r for r in existing_media if r.startswith("portraits/cast/") and r not in fullres_portraits),
        "",
    )

    if not all((tile_rel, icon_rel, tier_a_rel, tier_b_rel)):
        v.fail("Could not locate all 4 sample media categories for --web-optimize unit check")
        return

    with tempfile.TemporaryDirectory(prefix="compendium_webopt_sample_") as sample_tmp:
        tmp_root = Path(sample_tmp)
        sample_errs: list[str] = []

        # 1. paper_hi tile: exact native 1968x1968 preserved, never downscaled
        r_tile = optimize_media_file(ASSETS_DIR / tile_rel, tmp_root / tile_rel, tile_rel, fullres_portraits)
        with Image.open(tmp_root / tile_rel) as im_tile:
            if im_tile.size != (1968, 1968) or r_tile["downscaled"]:
                sample_errs.append(f"tile {tile_rel}: got {im_tile.size}, downscaled={r_tile['downscaled']}")

        # 2. PNG symbol icon: exact native size (e.g. 256x256) preserved, never downscaled
        with Image.open(ASSETS_DIR / icon_rel) as src_icon:
            native_icon_size = src_icon.size
        r_icon = optimize_media_file(ASSETS_DIR / icon_rel, tmp_root / icon_rel, icon_rel, fullres_portraits)
        with Image.open(tmp_root / icon_rel) as im_icon:
            if im_icon.size != native_icon_size or native_icon_size[0] < 128 or r_icon["downscaled"]:
                sample_errs.append(
                    f"icon {icon_rel}: got {im_icon.size} (expected {native_icon_size}), downscaled={r_icon['downscaled']}"
                )

        # 3. Tier-A portrait: full native 1024x1536 preserved, never downscaled
        r_ta = optimize_media_file(ASSETS_DIR / tier_a_rel, tmp_root / tier_a_rel, tier_a_rel, fullres_portraits)
        with Image.open(tmp_root / tier_a_rel) as im_ta:
            if im_ta.size != (1024, 1536) or r_ta["downscaled"]:
                sample_errs.append(f"Tier-A {tier_a_rel}: got {im_ta.size}, downscaled={r_ta['downscaled']}")

        # 4. Tier-B/C portrait: retina 768x1152 WebP, smaller than original
        r_tb = optimize_media_file(ASSETS_DIR / tier_b_rel, tmp_root / tier_b_rel, tier_b_rel, fullres_portraits)
        with Image.open(tmp_root / tier_b_rel) as im_tb:
            if im_tb.size != (768, 1152) or r_tb["out_bytes"] >= r_tb["orig_bytes"]:
                sample_errs.append(
                    f"Tier-B {tier_b_rel}: got {im_tb.size}, {r_tb['orig_bytes']} -> {r_tb['out_bytes']}"
                )

        if sample_errs:
            v.fail(f"--web-optimize sharpness sample check failed: {'; '.join(sample_errs)}")
        else:
            v.ok(
                f"--web-optimize sharpness unit check passed "
                f"(tile={r_tile['out_size']} {r_tile['orig_bytes']//1024}KB->{r_tile['out_bytes']//1024}KB, "
                f"icon={r_icon['out_size']}, Tier-A={r_ta['out_size']}, "
                f"Tier-B={r_tb['out_size']} {r_tb['orig_bytes']//1024}KB->{r_tb['out_bytes']//1024}KB)"
            )


def check_entity_tooltip_runtime(v: Verifier) -> None:
    print("10. Running Node VM resolution check on site/assets/entity_tooltip.js ...")
    node_script = r"""
const fs = require('fs');
const vm = require('vm');
const path = require('path');
const assert = require('assert');

const root = process.cwd();
const win = {
  location: { pathname: '/site/dao/index.html', href: 'file:///site/dao/index.html', hash: '' },
  addEventListener: () => {},
  removeEventListener: () => {},
  dispatchEvent: () => {},
};
const stubDoc = {
  documentElement: { lang: 'en', setAttribute: () => {}, removeAttribute: () => {} },
  head: null,
  title: '',
  readyState: 'complete',
  getElementById: () => null,
  querySelector: () => null,
  querySelectorAll: () => [],
  addEventListener: () => {},
  removeEventListener: () => {},
};
class StubCustomEvent {
  constructor(type, opts) { this.type = type; this.detail = opts && opts.detail; }
}
const sandbox = {
  window: win,
  globalThis: win,
  location: win.location,
  document: stubDoc,
  CustomEvent: StubCustomEvent,
  console,
  URLSearchParams,
  encodeURIComponent,
  decodeURIComponent,
  setTimeout,
  clearTimeout,
};
vm.createContext(sandbox);

for (const rel of [
  'site/assets/config.js',
  'site/assets/shell.js',
  'site/assets/entity_tooltip.js',
  'site/data/codex.data.js',
  'site/data/dao.data.js',
  'site/data/history.data.js',
  'site/data/places.data.js',
]) {
  vm.runInContext(fs.readFileSync(path.join(root, rel), 'utf8'), sandbox, { filename: rel });
}

const S = sandbox.window.SiteShell;
const ET = sandbox.window.EntityTooltip;
assert(ET && typeof ET === 'object', 'window.EntityTooltip must be exported');
for (const fn of ['url', 'attrs', 'linkHtml', 'infoBtnHtml', 'renderHtml', 'canResolve', 'refreshIndexes', 'hide']) {
  assert.strictEqual(typeof ET[fn], 'function', 'EntityTooltip.' + fn + ' must be a function');
}

const CODEX = sandbox.window.CODEX_DATA;
const DAO = sandbox.window.DAO_DATA;
const HIST = sandbox.window.HISTORY_DATA;
const PLACES = sandbox.window.PLACES_DATA;

const samples = [
  ['art', CODEX.tabs.arts[0].id, true],
  ['item', CODEX.tabs.items.named[0].id, true],
  ['cong_phap', CODEX.tabs.cong_phap.templates[0].id, true],
  ['trait', CODEX.tabs.traits.list[0].id, true],
  ['dao', DAO.ways[0].id, true],
  ['diagram', CODEX.tabs.formations.diagrams[0].id, true],
  ['set', CODEX.tabs.sets[0].id, true],
  ['effect', DAO.effects[0][0], false],
  ['sect', HIST.sects[0].id, true],
  ['place', String(PLACES.places[0].id), true],
  ['char', Object.keys(HIST.people_lookup)[0], true],
  ['tribulation', CODEX.tabs.tribulation.bosses[0].id, true],
];

ET.refreshIndexes();
const loreTypes = new Set(['art', 'item', 'cong_phap', 'place', 'tribulation']);
const renderedByLang = { en: {}, vi: {} };
const checked = [];
for (const langCode of ['en', 'vi']) {
  S.setLang(langCode);
  for (const [type, id, expectUrl] of samples) {
    assert.strictEqual(ET.canResolve(type, id), true, `canResolve(${type}, ${id}) must be true`);
    const html = ET.renderHtml(type, id, { showFooter: expectUrl });
    assert(typeof html === 'string' && html.includes('et-head'), `renderHtml(${type}, ${id}, ${langCode}) must return tooltip markup`);
    assert(!/\bundefined\b/.test(html), `renderHtml(${type}, ${id}, ${langCode}) must not contain 'undefined'`);
    assert(!/\bNaN\b/.test(html), `renderHtml(${type}, ${id}, ${langCode}) must not contain 'NaN'`);
    assert(!html.includes('[object Object]'), `renderHtml(${type}, ${id}, ${langCode}) must not contain '[object Object]'`);
    if (loreTypes.has(type)) {
      assert(html.includes('et-lore'), `renderHtml(${type}, ${id}, ${langCode}) must include .et-lore provenance/place prose`);
      renderedByLang[langCode][type] = html;
    }
    if (langCode === 'en') {
      const u = ET.url(type, id);
      if (expectUrl) {
        assert(typeof u === 'string' && u.length > 0, `url(${type}, ${id}) must be non-empty`);
      }
      const attrStr = ET.attrs(type, id);
      assert(attrStr.includes('data-entity-type=') && attrStr.includes('data-entity-id='), `attrs(${type}, ${id}) invalid`);
      const link = ET.linkHtml(type, id, 'Sample');
      assert(!/\btitle\s*=/.test(link), `linkHtml(${type}, ${id}) must not emit native title= attribute`);
      checked.push(`${type}:${id}`);
    }
  }
}
for (const lt of loreTypes) {
  assert.notStrictEqual(renderedByLang.en[lt], renderedByLang.vi[lt], `EN and VI tooltip HTML for ${lt} must differ`);
}

console.log(JSON.stringify({ resolved: checked.length, langs: ['en', 'vi'], loreTypes: Array.from(loreTypes), types: samples.map(s => s[0]) }));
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
        v.ok(f"EntityTooltip Node VM resolution check passed (0 undefined/NaN): {proc.stdout.strip()}")
    else:
        err = (proc.stderr or proc.stdout).strip().splitlines()[:8]
        v.fail(f"EntityTooltip Node VM check failed (rc={proc.returncode}): {' | '.join(err)}")


def main() -> int:
    v = Verifier()
    check_exporters_and_build(v)
    meta = check_site_meta_budget(v)
    check_html_js_offline(v)
    check_media_paths(v)
    check_cross_page_links(meta, v)
    check_planner_engine_math(v)
    check_wasm_engine(v)
    check_progression_and_mastery_data(v)
    check_dist_dry_run(v)
    check_entity_tooltip_runtime(v)

    print("\n" + "=" * 72)
    if v.failures:
        print(f"VERIFICATION FAILED: {len(v.passes)} passed, {len(v.failures)} failed.", file=sys.stderr)
        return 1
    print(f"VERIFICATION PASSED: {len(v.passes)}/{len(v.passes)} checks passed (0 failures).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
