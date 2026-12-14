#!/usr/bin/env python3
"""Unified Phase L4 Launch Localization CI Gate (tools/l10n/run_l10n_ci.py).

Enforces every Launch predicate from design/gdd/localization.md (Rules 1-13, Formula F6,
AC-L10N-17) and docs/architecture/adr-0010-string-externalization.md:

  1. Tier-1 UI .po coverage & static string-externalization lint (tools/l10n/lint_strings.py):
     - C_ui("vi") == 1.0, C_ui("en") == 1.0
     - C_data("vi", "P0") == 1.0, C_data("en", "P0") == 1.0
     - 0 bare tr()/tr_n()/TranslationServer.translate() calls in src/ui/
     - 0 hardcoded 2-branch locale checks, 0 printf specifiers, 0 broken Wiki links
  2. Glossary SSOT, C1-C10 collision rules, & key immutability (tools/l10n/lint_glossary.py):
     - K_collision == 0 across glossary.json, ui_terms.json, .po catalogs, and all Tier-2 overlays
     - Exact key immutability of combat_effects.json (695) and ui_hud.json:effect_icons (168)
  3. world_history.json:text_en Tier-2 English realm cleanup (Author Ruling A4):
     - All 965 chronicle events carry non-empty text_vi & text_en
     - 0 unexplained bare Hán-Việt realm names in world_history.json:text_en
  4. Tier-2 P1 deep lore sidecar overlays (assets/data/l10n/{vi,en}/):
     - C_data("vi", "P1") == 1.0, C_data("en", "P1") == 1.0 across world_continent (regions,
       places, sects), world_place_lore, world_provinces, province_buildings, items_sets,
       and world_history (events, sects, fallen_sects, fixed-cast people, legendary_items,
       famous_sites), with schema_version >= 1 and 0 printf specifiers
  5. DataRegistry / data.bin zero-byte l10n exclusion invariant:
     - 0 l10n overlay files at top-level assets/data/*.json (data_bin_l10n_bytes == 0)
  6. export_presets.cfg [preset.1] "Windows Desktop" packaging filters (ADR-0010 Decision 2)
  7. Headless Godot font_check.gd typography & zero-tofu gate (Formula F6):
     - G_tofu == 0 (CJK + UI + .po + all P0/P1 overlays)
     - 146/146 Vietnamese letters across upright, italic, and heading faces
     - tnum_max_delta_px <= 0.05
     - 1.35 <= H_diacritic_ratio <= 1.55 with rendered_glyph_bbox_h <= effective_line_height
     - Bundled CJK subset <= 4.0 MiB, symbol subset < 50 KiB, resource_box_width_compact == 112

Usage:
  python -I tools/l10n/run_l10n_ci.py
  python -I tools/l10n/run_l10n_ci.py --json
  python -I tools/l10n/run_l10n_ci.py --skip-godot   # static Python checks only
"""

from __future__ import annotations

import argparse
import configparser
import json
import pathlib
import re
import subprocess
import sys
from typing import Any

SCRIPT_DIR = pathlib.Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[1]
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

import lint_glossary  # noqa: E402
import lint_strings  # noqa: E402

BARE_HV_REALM_RE = re.compile(
    r"\b("
    r"Luyện\s+Khí|Luyen\s+Khi|"
    r"Trúc\s+Cơ|Truc\s+Co|"
    r"Kết\s+Đan|Ket\s+Dan|"
    r"Kim\s+Đan|Kim\s+Dan|"
    r"Nguyên\s+Anh|Nguyen\s+Anh|"
    r"Hóa\s+Thần|Hoá\s+Thần|Hoa\s+Than"
    r")\b",
    re.IGNORECASE,
)

REQUIRED_INCLUDE_EXTS = ("*.json", "*.bin", "*.po", "*.mo", "*.otf", "*.ttf", "*.webp", "*.png")
REQUIRED_EXCLUDE_GLOBS = (
    "prototypes/*",
    "design/*",
    "production/*",
    "tools/*",
    "studio-tests/*",
    "tests/*",
    "reports/*",
    "docs/*",
    "addons/gdUnit4/*",
    "dist/*",
    "site/*",
)

MAX_CJK_FONT_BYTES = 4 * 1024 * 1024       # 4.0 MiB
MAX_SYMBOL_FONT_BYTES = 50 * 1024          # 50 KiB
MAX_TNUM_DELTA_PX = 0.05


def _detect_godot_console(repo_root: pathlib.Path, override: str | None) -> str:
    if override:
        return override
    # Parse engine.path from project.yaml without third-party YAML deps
    pyaml = repo_root / "project.yaml"
    if pyaml.exists():
        for line in pyaml.read_text(encoding="utf-8", errors="replace").splitlines():
            m = re.match(r'^\s*path\s*:\s*["\']?([^"\'\r\n#]+)["\']?', line)
            if m:
                candidate = m.group(1).strip()
                if pathlib.Path(candidate).exists():
                    return candidate
    for fallback in (
        r"C:\Godot\Godot_v4.7.1-stable_win64_console.exe",
        r"C:\Godot\Godot_v4.7.1-stable_win64.exe",
        "godot",
    ):
        if fallback == "godot" or pathlib.Path(fallback).exists():
            return fallback
    return "godot"


def _expected_p1_record_ids(data_dir: pathlib.Path) -> dict[str, set[str]]:
    """Computes required P1 Tier-2 deep lore record IDs from base assets/data/*.json."""
    expected: dict[str, set[str]] = {}

    def _load(name: str) -> dict[str, Any] | None:
        p = data_dir / f"{name}.json"
        if not p.exists():
            return None
        return json.loads(p.read_text(encoding="utf-8"))

    wc = _load("world_continent")
    if wc:
        ids: set[str] = set()
        for r in wc.get("regions", []):
            if isinstance(r, dict) and r.get("id") is not None:
                ids.add(f"region.{r['id']}")
        for p in wc.get("places", []):
            if isinstance(p, dict) and p.get("id") is not None:
                ids.add(f"place.{p['id']}")
        for s in list(wc.get("great_sects", [])) + list(wc.get("minor_sects", [])):
            if isinstance(s, dict) and s.get("key"):
                ids.add(f"sect.{s['key']}")
        expected["world_continent"] = ids

    wpl = _load("world_place_lore")
    if wpl and isinstance(wpl.get("places"), dict):
        expected["world_place_lore"] = {
            str(pid) for pid, rec in wpl["places"].items() if isinstance(rec, dict)
        }

    wp = _load("world_provinces")
    if wp:
        expected["world_provinces"] = {
            str(pr.get("key") or pr.get("id"))
            for pr in wp.get("provinces", [])
            if isinstance(pr, dict) and (pr.get("key") or pr.get("id") is not None)
        }

    pb = _load("province_buildings")
    if pb and isinstance(pb.get("kinds"), dict):
        expected["province_buildings"] = {
            str(k) for k, rec in pb["kinds"].items() if isinstance(rec, dict)
        }

    sets_doc = _load("items_sets")
    if sets_doc:
        expected["items_sets"] = {
            str(s["id"]) for s in sets_doc.get("sets", []) if isinstance(s, dict) and s.get("id")
        }

    wh = _load("world_history")
    if wh:
        ids = set()
        for ev in wh.get("events", []):
            if isinstance(ev, dict) and ev.get("id"):
                ids.add(str(ev["id"]))
        for s in wh.get("sects", []):
            if isinstance(s, dict) and s.get("key"):
                ids.add(f"sect.{s['key']}")
        for fs in wh.get("fallen_sects", []):
            if isinstance(fs, dict) and fs.get("key"):
                ids.add(f"fallen.{fs['key']}")
        for p in wh.get("people", []):
            if isinstance(p, dict) and p.get("key"):
                ids.add(f"person.{p['key']}")
        for it in wh.get("legendary_items", []):
            if isinstance(it, dict) and it.get("key"):
                ids.add(f"item.{it['key']}")
        for site in wh.get("famous_sites", []):
            if isinstance(site, dict) and site.get("name"):
                ids.add(f"site.{site['name']}")
        expected["world_history"] = ids

    return expected


def _has_nonempty_text(value: Any) -> bool:
    """Return True if *value* recursively contains at least one non-empty, non-whitespace string."""
    if isinstance(value, str):
        return bool(value.strip())
    if isinstance(value, dict):
        return any(_has_nonempty_text(v) for v in value.values())
    if isinstance(value, list):
        return any(_has_nonempty_text(item) for item in value)
    return False


def check_p1_overlays(data_dir: pathlib.Path) -> dict[str, Any]:
    expected = _expected_p1_record_ids(data_dir)
    violations: list[dict[str, Any]] = []
    total_req = sum(len(ids) for ids in expected.values())
    covered = {"vi": 0, "en": 0}
    l10n_root = data_dir / "l10n"

    for loc_code in ("vi", "en"):
        loc_dir = l10n_root / loc_code
        for domain, req_ids in sorted(expected.items()):
            fpath = loc_dir / f"{domain}.json"
            if not fpath.exists():
                violations.append({
                    "rule": "P1_OVERLAY_MISSING",
                    "location": fpath.as_posix(),
                    "message": f"Missing P1 Tier-2 overlay for locale={loc_code!r} domain={domain!r}.",
                })
                continue
            try:
                doc = json.loads(fpath.read_text(encoding="utf-8"))
            except Exception as exc:
                violations.append({
                    "rule": "P1_OVERLAY_JSON_ERROR",
                    "location": fpath.as_posix(),
                    "message": f"Failed to parse P1 overlay JSON: {exc}",
                })
                continue
            sv = doc.get("schema_version") if isinstance(doc, dict) else None
            if not isinstance(sv, int) or isinstance(sv, bool) or sv < 1:
                violations.append({
                    "rule": "P1_OVERLAY_SCHEMA",
                    "location": fpath.as_posix(),
                    "message": "P1 overlay must declare integer schema_version >= 1.",
                })
                continue
            if doc.get("locale") != loc_code or doc.get("domain") != domain:
                violations.append({
                    "rule": "P1_OVERLAY_META",
                    "location": fpath.as_posix(),
                    "message": f"Overlay locale/domain mismatch (locale={doc.get('locale')!r}, domain={doc.get('domain')!r}).",
                })
            records = doc.get("records")
            if not isinstance(records, dict):
                violations.append({
                    "rule": "P1_OVERLAY_RECORDS",
                    "location": fpath.as_posix(),
                    "message": "P1 overlay missing 'records' dictionary.",
                })
                continue
            printf_v: list[dict[str, Any]] = []
            lint_strings._walk_overlay_printf(doc, fpath.as_posix(), printf_v)
            for pv in printf_v:
                violations.append({"rule": pv["rule"], "location": pv["file"], "message": pv["message"]})

            missing: list[str] = []
            invalid_records: list[str] = []
            empty_records: list[str] = []
            valid_count = 0
            for rid in sorted(req_ids):
                if rid not in records:
                    missing.append(rid)
                    continue
                rec = records[rid]
                if not isinstance(rec, dict):
                    invalid_records.append(rid)
                    continue
                if not rec or not _has_nonempty_text(rec):
                    empty_records.append(rid)
                    continue
                valid_count += 1

            covered[loc_code] += valid_count
            for mid in missing[:20]:
                violations.append({
                    "rule": "P1_OVERLAY_MISSING_RECORD",
                    "location": fpath.as_posix(),
                    "message": f"Missing P1 record {mid!r} in {loc_code}/{domain}.json.",
                })
            if len(missing) > 20:
                violations.append({
                    "rule": "P1_OVERLAY_MISSING_RECORD",
                    "location": fpath.as_posix(),
                    "message": f"... and {len(missing) - 20} more missing records in {loc_code}/{domain}.json.",
                })
            for iid in invalid_records[:20]:
                violations.append({
                    "rule": "P1_OVERLAY_INVALID_RECORD",
                    "location": fpath.as_posix(),
                    "message": (
                        f"P1 record {iid!r} in {loc_code}/{domain}.json must be a JSON object "
                        f"(got {type(records[iid]).__name__})."
                    ),
                })
            if len(invalid_records) > 20:
                violations.append({
                    "rule": "P1_OVERLAY_INVALID_RECORD",
                    "location": fpath.as_posix(),
                    "message": f"... and {len(invalid_records) - 20} more invalid records in {loc_code}/{domain}.json.",
                })
            for eid in empty_records[:20]:
                violations.append({
                    "rule": "P1_OVERLAY_EMPTY_RECORD",
                    "location": fpath.as_posix(),
                    "message": (
                        f"Empty or whitespace-only P1 record {eid!r} in {loc_code}/{domain}.json "
                        "(must contain at least one non-empty string)."
                    ),
                })
            if len(empty_records) > 20:
                violations.append({
                    "rule": "P1_OVERLAY_EMPTY_RECORD",
                    "location": fpath.as_posix(),
                    "message": f"... and {len(empty_records) - 20} more empty records in {loc_code}/{domain}.json.",
                })

    denom = max(1, total_req)
    return {
        "required_p1_records": total_req,
        "p1_domains": sorted(expected.keys()),
        "C_data_vi_p1": covered["vi"] / denom,
        "C_data_en_p1": covered["en"] / denom,
        "violations": violations,
    }


def check_world_history_text_en(data_dir: pathlib.Path) -> dict[str, Any]:
    wh_path = data_dir / "world_history.json"
    violations: list[dict[str, Any]] = []
    if not wh_path.exists():
        return {
            "events_checked": 0,
            "bare_hv_realm_hits": -1,
            "violations": [{"rule": "WORLD_HISTORY_MISSING", "location": wh_path.as_posix(), "message": "Missing world_history.json"}],
        }
    wh = json.loads(wh_path.read_text(encoding="utf-8"))
    events = wh.get("events", [])
    bare_hits = 0
    for ev in events:
        eid = str(ev.get("id", "?"))
        t_vi = str(ev.get("text_vi", "")).strip()
        t_en = str(ev.get("text_en", "")).strip()
        if not t_vi:
            violations.append({
                "rule": "WORLD_HISTORY_EMPTY_VI",
                "location": f"{wh_path.as_posix()}:{eid}",
                "message": f"Chronicle event {eid!r} has empty text_vi.",
            })
        if not t_en:
            violations.append({
                "rule": "WORLD_HISTORY_EMPTY_EN",
                "location": f"{wh_path.as_posix()}:{eid}",
                "message": f"Chronicle event {eid!r} has empty text_en.",
            })
        m = BARE_HV_REALM_RE.search(t_en)
        if m:
            bare_hits += 1
            violations.append({
                "rule": "WORLD_HISTORY_BARE_HV_REALM",
                "location": f"{wh_path.as_posix()}:{eid}",
                "message": f"Bare Hán-Việt realm {m.group(0)!r} in world_history.json:text_en (use canonical Tier-2 English realm name).",
            })
    return {
        "events_checked": len(events),
        "bare_hv_realm_hits": bare_hits,
        "violations": violations,
    }


def check_data_bin_exclusion(data_dir: pathlib.Path) -> dict[str, Any]:
    """Asserts zero Tier-2 l10n overlay files sit at top-level assets/data/*.json (DataRegistry flat scan)."""
    violations: list[dict[str, Any]] = []
    top_jsons = sorted(p for p in data_dir.glob("*.json") if p.is_file())
    leaked_bytes = 0
    for p in top_jsons:
        try:
            doc = json.loads(p.read_text(encoding="utf-8"))
        except Exception:
            continue
        if isinstance(doc, dict) and {"locale", "domain", "records"}.issubset(doc.keys()):
            leaked_bytes += p.stat().st_size
            violations.append({
                "rule": "DATA_BIN_L10N_BLEED",
                "location": p.as_posix(),
                "message": f"Tier-2 l10n overlay found at top-level assets/data/{p.name}; overlays must live under assets/data/l10n/<locale>/.",
            })
    l10n_files = sorted((data_dir / "l10n").rglob("*.json")) if (data_dir / "l10n").exists() else []
    l10n_total_bytes = sum(p.stat().st_size for p in l10n_files)
    return {
        "top_level_data_files": len(top_jsons),
        "l10n_overlay_files": len(l10n_files),
        "l10n_overlay_total_bytes": l10n_total_bytes,
        "data_bin_l10n_bytes": leaked_bytes,
        "violations": violations,
    }


def check_export_presets(repo_root: pathlib.Path) -> dict[str, Any]:
    cfg_path = repo_root / "export_presets.cfg"
    violations: list[dict[str, Any]] = []
    if not cfg_path.exists():
        return {"ok": False, "violations": [{"rule": "EXPORT_PRESETS_MISSING", "location": cfg_path.as_posix(), "message": "Missing export_presets.cfg"}]}
    cp = configparser.RawConfigParser()
    cp.read(cfg_path, encoding="utf-8")
    if "preset.1" not in cp:
        violations.append({"rule": "EXPORT_PRESET1_MISSING", "location": cfg_path.as_posix(), "message": "Missing [preset.1] section in export_presets.cfg"})
        return {"ok": False, "violations": violations}
    p1 = cp["preset.1"]
    inc_raw = p1.get("include_filter", "").strip().strip('"')
    exc_raw = p1.get("exclude_filter", "").strip().strip('"')
    inc_tokens = {t.strip() for t in inc_raw.split(",") if t.strip()}
    exc_tokens = {t.strip() for t in exc_raw.split(",") if t.strip()}
    for ext in REQUIRED_INCLUDE_EXTS:
        if ext not in inc_tokens:
            violations.append({
                "rule": "EXPORT_INCLUDE_FILTER",
                "location": cfg_path.as_posix(),
                "message": f"[preset.1] include_filter missing required pattern {ext!r}.",
            })
    for glob_pat in REQUIRED_EXCLUDE_GLOBS:
        if glob_pat not in exc_tokens:
            violations.append({
                "rule": "EXPORT_EXCLUDE_FILTER",
                "location": cfg_path.as_posix(),
                "message": f"[preset.1] exclude_filter missing required pattern {glob_pat!r}.",
            })
    return {
        "ok": len(violations) == 0,
        "include_filter": inc_raw,
        "exclude_filter": exc_raw,
        "violations": violations,
    }


def check_font_gate(repo_root: pathlib.Path, data_dir: pathlib.Path, godot_bin: str) -> dict[str, Any]:
    l10n_cfg = json.loads((data_dir / "l10n_config.json").read_text(encoding="utf-8"))
    typo = l10n_cfg.get("typography", {})
    min_ratio = float(typo.get("min_diacritic_line_height_ratio", 1.35))
    max_ratio = float(typo.get("max_diacritic_line_height_ratio", 1.55))

    cmd = [godot_bin, "--headless", "--path", str(repo_root), "-s", "res://tools/asset-pipeline/ui/font_check.gd"]
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=90)
    violations: list[dict[str, Any]] = []
    if proc.returncode != 0:
        violations.append({
            "rule": "FONT_CHECK_EXEC",
            "location": "tools/asset-pipeline/ui/font_check.gd",
            "message": f"font_check.gd exited with code {proc.returncode}: {(proc.stderr or proc.stdout).strip()[:300]}",
        })
        return {"ok": False, "g_tofu": -1, "violations": violations}

    obs: dict[str, Any] | None = None
    for line in proc.stdout.splitlines():
        if line.startswith("JSON_OBSERVATIONS:"):
            obs = json.loads(line.split("JSON_OBSERVATIONS:", 1)[1].strip())
            break
    if obs is None:
        violations.append({
            "rule": "FONT_CHECK_PARSE",
            "location": "tools/asset-pipeline/ui/font_check.gd",
            "message": "font_check.gd output missing JSON_OBSERVATIONS line.",
        })
        return {"ok": False, "g_tofu": -1, "violations": violations}

    if obs.get("theme_errors"):
        violations.append({
            "rule": "FONT_THEME_ERRORS",
            "location": "src/ui/theme/rosewood_theme.gd",
            "message": f"RosewoodTheme build errors: {obs['theme_errors']}",
        })
    if int(obs.get("resource_box_width_compact", 0)) != 112:
        violations.append({
            "rule": "COMPACT_BOX_WIDTH",
            "location": "assets/data/ui_hud.json",
            "message": f"Expected resource_box_width_compact == 112 (got {obs.get('resource_box_width_compact')}).",
        })
    cjk_b = int(obs.get("cjk_bytes", -1))
    if cjk_b <= 0 or cjk_b > MAX_CJK_FONT_BYTES:
        violations.append({
            "rule": "CJK_FONT_BUDGET",
            "location": "assets/fonts/cjk/",
            "message": f"CJK subset font size {cjk_b} bytes outside (0, {MAX_CJK_FONT_BYTES}].",
        })
    sym_b = int(obs.get("symbol_bytes", -1))
    if sym_b <= 0 or sym_b >= MAX_SYMBOL_FONT_BYTES:
        violations.append({
            "rule": "SYMBOL_FONT_BUDGET",
            "location": "assets/fonts/symbols/",
            "message": f"Symbol subset font size {sym_b} bytes outside (0, {MAX_SYMBOL_FONT_BYTES}).",
        })
    for face, miss in obs.get("missing_vi", {}).items():
        if miss:
            violations.append({
                "rule": "VI_LETTERS_MISSING",
                "location": f"font:{face}",
                "message": f"Face {face} missing Vietnamese letters: {miss}",
            })
    g_tofu = int(obs.get("g_tofu", -1))
    if g_tofu != 0:
        violations.append({
            "rule": "G_TOFU",
            "location": "tools/asset-pipeline/ui/font_check.gd",
            "message": f"G_tofu = {g_tofu} (cjk={obs.get('missing_cjk')}, ui={obs.get('missing_ui')}, l10n={obs.get('missing_l10n')})",
        })
    tnum_delta = float(obs.get("tnum_max_delta_px", 999.0))
    if tnum_delta > MAX_TNUM_DELTA_PX:
        violations.append({
            "rule": "TNUM_WIDTH",
            "location": "tools/asset-pipeline/ui/font_check.gd",
            "message": f"Tabular figure max width delta {tnum_delta:.4f} px > {MAX_TNUM_DELTA_PX} px.",
        })

    min_obs_ratio = 999.0
    max_obs_ratio = 0.0
    bbox_clips = 0
    for row in obs.get("diacritic_rows", []):
        ratio = float(row.get("h_diacritic_ratio", 0.0))
        eff_h = float(row.get("effective_line_height", 0.0))
        bbox_h = float(row.get("rendered_glyph_bbox_h", 0.0))
        min_obs_ratio = min(min_obs_ratio, ratio)
        max_obs_ratio = max(max_obs_ratio, ratio)
        if bbox_h > eff_h:
            bbox_clips += 1
            violations.append({
                "rule": "DIACRITIC_BBOX_CLIP",
                "location": f"font:{row.get('face')}@{row.get('px')}px",
                "message": f"rendered_glyph_bbox_h ({bbox_h}) > effective_line_height ({eff_h}).",
            })
        if ratio < min_ratio or ratio > max_ratio:
            violations.append({
                "rule": "H_DIACRITIC_RATIO",
                "location": f"font:{row.get('face')}@{row.get('px')}px",
                "message": f"H_diacritic_ratio ({ratio:.4f}) outside [{min_ratio:.2f}, {max_ratio:.2f}].",
            })

    return {
        "ok": len(violations) == 0,
        "g_tofu": g_tofu,
        "vi_letters_checked": int(obs.get("vi_letters_checked", 0)),
        "cjk_bytes": cjk_b,
        "symbol_bytes": sym_b,
        "tnum_max_delta_px": tnum_delta,
        "h_diacritic_ratio_min": min_obs_ratio,
        "h_diacritic_ratio_max": max_obs_ratio,
        "bbox_clips": bbox_clips,
        "violations": violations,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run unified Phase L4 Launch Localization CI Gate.")
    parser.add_argument("--repo-root", type=pathlib.Path, default=REPO_ROOT)
    parser.add_argument("--godot", type=str, default=None, help="Path to Godot console executable")
    parser.add_argument("--skip-godot", action="store_true", help="Skip headless Godot font_check.gd step")
    parser.add_argument("--json", action="store_true", help="Emit full JSON report")
    args = parser.parse_args(argv)

    repo_root = args.repo_root.resolve()
    src_dir = repo_root / "src"
    ui_dir = repo_root / "src" / "ui"
    po_dir = repo_root / "assets" / "l10n" / "ui"
    data_dir = repo_root / "assets" / "data"

    l10n_cfg = json.loads((data_dir / "l10n_config.json").read_text(encoding="utf-8"))
    ci_cfg = l10n_cfg.get("ci_gates", {})
    min_ui = float(ci_cfg.get("min_ui_coverage_alpha", 1.0))
    min_p0 = float(ci_cfg.get("min_data_p0_coverage_alpha", 1.0))
    min_p1 = float(ci_cfg.get("min_data_p1_coverage_launch", 1.0))

    # 1. Tier-1 UI + P0 overlays + static GDScript scan
    str_rep = lint_strings.run_repo_lint(repo_root, src_dir, ui_dir, po_dir, data_dir)

    # 2. Glossary SSOT + C1-C10 + key immutability
    gloss_viols = lint_glossary.lint_repo(data_dir, po_dir)

    # 3. world_history.json:text_en bare Hán-Việt realm cleanup
    wh_rep = check_world_history_text_en(data_dir)

    # 4. P1 Tier-2 deep lore overlays
    p1_rep = check_p1_overlays(data_dir)

    # 5. data.bin zero-byte l10n exclusion
    dbin_rep = check_data_bin_exclusion(data_dir)

    # 6. export_presets.cfg [preset.1] filters
    exp_rep = check_export_presets(repo_root)

    # 7. Headless font_check.gd typography & zero-tofu gate
    if args.skip_godot:
        font_rep = {"ok": True, "skipped": True, "g_tofu": 0, "violations": []}
    else:
        godot_bin = _detect_godot_console(repo_root, args.godot)
        font_rep = check_font_gate(repo_root, data_dir, godot_bin)

    all_violations: list[dict[str, Any]] = []
    for v in str_rep["violations"]:
        all_violations.append({"gate": "lint_strings", **v})
    for v in gloss_viols:
        all_violations.append({"gate": "lint_glossary", "rule": v.rule, "location": v.location, "message": v.message})
    for v in wh_rep["violations"]:
        all_violations.append({"gate": "world_history", **v})
    for v in p1_rep["violations"]:
        all_violations.append({"gate": "p1_overlays", **v})
    for v in dbin_rep["violations"]:
        all_violations.append({"gate": "data_bin", **v})
    for v in exp_rep["violations"]:
        all_violations.append({"gate": "export_presets", **v})
    for v in font_rep["violations"]:
        all_violations.append({"gate": "font_check", **v})

    # Explicit threshold predicate assertions
    if str_rep["C_ui_vi"] < min_ui or str_rep["C_ui_en"] < min_ui:
        all_violations.append({"gate": "threshold", "rule": "C_UI", "location": "assets/l10n/ui/", "message": f"C_ui below {min_ui}"})
    if str_rep["C_data_vi_p0"] < min_p0 or str_rep["C_data_en_p0"] < min_p0:
        all_violations.append({"gate": "threshold", "rule": "C_DATA_P0", "location": "assets/data/l10n/", "message": f"C_data(P0) below {min_p0}"})
    if p1_rep["C_data_vi_p1"] < min_p1 or p1_rep["C_data_en_p1"] < min_p1:
        all_violations.append({"gate": "threshold", "rule": "C_DATA_P1", "location": "assets/data/l10n/", "message": f"C_data(P1) below {min_p1}"})

    ok = len(all_violations) == 0
    summary = {
        "ok": ok,
        "C_ui_vi": str_rep["C_ui_vi"],
        "C_ui_en": str_rep["C_ui_en"],
        "C_data_vi_p0": str_rep["C_data_vi_p0"],
        "C_data_en_p0": str_rep["C_data_en_p0"],
        "C_data_vi_p1": p1_rep["C_data_vi_p1"],
        "C_data_en_p1": p1_rep["C_data_en_p1"],
        "required_ui_keys": str_rep["required_ui_keys"],
        "required_p0_records": str_rep["required_p0_records"],
        "required_p1_records": p1_rep["required_p1_records"],
        "p1_domains": p1_rep["p1_domains"],
        "K_collision": len(gloss_viols),
        "world_history_events": wh_rep["events_checked"],
        "world_history_bare_hv_realms": wh_rep["bare_hv_realm_hits"],
        "data_bin_l10n_bytes": dbin_rep["data_bin_l10n_bytes"],
        "l10n_overlay_files": dbin_rep["l10n_overlay_files"],
        "l10n_overlay_total_bytes": dbin_rep["l10n_overlay_total_bytes"],
        "export_preset1_ok": exp_rep["ok"],
        "font_gate": font_rep,
        "violation_count": len(all_violations),
        "violations": all_violations,
    }

    if args.json:
        print(json.dumps(summary, ensure_ascii=False, indent=2))
    else:
        for v in all_violations:
            loc = v.get("location") or f"{v.get('file', '')}:{v.get('line', '')}"
            print(f"FAIL [{v['gate']}:{v.get('rule', '?')}] {loc}: {v.get('message', '')}", file=sys.stderr)
        status = "PASS" if ok else "FAIL"
        font_str = (
            "skipped"
            if font_rep.get("skipped")
            else f"G_tofu={font_rep.get('g_tofu')} H_ratio=[{font_rep.get('h_diacritic_ratio_min', 0):.4f},{font_rep.get('h_diacritic_ratio_max', 0):.4f}] bbox_clips={font_rep.get('bbox_clips', 0)}"
        )
        print(
            f"L10N LAUNCH CI GATE {status}: "
            f"C_ui(vi/en)={summary['C_ui_vi']:.4f}/{summary['C_ui_en']:.4f} ({summary['required_ui_keys']} keys) | "
            f"C_data_P0(vi/en)={summary['C_data_vi_p0']:.4f}/{summary['C_data_en_p0']:.4f} ({summary['required_p0_records']} recs) | "
            f"C_data_P1(vi/en)={summary['C_data_vi_p1']:.4f}/{summary['C_data_en_p1']:.4f} ({summary['required_p1_records']} recs) | "
            f"K_collision={summary['K_collision']} | "
            f"world_history_bare_hv={summary['world_history_bare_hv_realms']}/{summary['world_history_events']} | "
            f"data_bin_l10n_bytes={summary['data_bin_l10n_bytes']} | "
            f"preset1_ok={summary['export_preset1_ok']} | "
            f"{font_str} | violations={summary['violation_count']}"
        )

    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
