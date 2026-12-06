#!/usr/bin/env python3
r"""Deterministic, idempotent two-pass merger for Act X: Elixirs, Arrays & Heavenly Treasures.

Reads `design/world/depth/act10_craft_treasures/pack_act10_*.json`, validates all packs via
`check_act10_craft.py` (Pass 1), and idempotently merges ONLY into the 12 authorized files:
  - 4 base data files:
      `assets/data/{items_herbs,items_recipes,crafting_formations,items_treasures}.json`
  - 8 live Tier-2 VI/EN overlays:
      `assets/data/l10n/{vi,en}/{items_herbs,items_recipes,crafting_formations,items_treasures}.json`

NEVER touches `assets/data/l10n/zh_CN/`, `items_named.json`, `items_cong_phap.json`,
`combat_library.json`, `cast_ratings.json`, or any other file.

Preserves all existing top-level metadata, all existing mechanical fields (including the 5 basic
herbs and 4 calibrated breakthrough recipes), and all existing overlay `name` values verbatim.
Emits deterministic UTF-8 NFC JSON with LF (`\n`) line endings and guarantees `PASS2_BYTE_DIFFS: 0`.

Usage:
  python -I tools/design/world/merge_act10_craft.py --self-test
  python -I tools/design/world/merge_act10_craft.py --all --dry-run
  python -I tools/design/world/merge_act10_craft.py --all
  python -I tools/design/world/merge_act10_craft.py --all --require-polish
"""
from __future__ import annotations

import argparse
import copy
import json
from pathlib import Path
import shutil
import sys
import tempfile
import unicodedata
from typing import Any

SCRIPT_DIR = Path(__file__).resolve().parent
REPO_ROOT = SCRIPT_DIR.parents[2]
DEFAULT_DATA_DIR = REPO_ROOT / "assets" / "data"
DEFAULT_MAP_DIR = REPO_ROOT / "assets" / "map"
DEFAULT_STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act10_craft_treasures"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

for _p in (SCRIPT_DIR, L10N_TOOLS_DIR):
    if str(_p) not in sys.path:
        sys.path.insert(0, str(_p))

import check_act10_craft  # noqa: E402
import lint_glossary  # noqa: E402
import lint_strings  # noqa: E402

DOMAIN_ARRAY_KEY: dict[str, str] = {
    "items_herbs": "herbs",
    "items_recipes": "recipes",
    "crafting_formations": "formations",
    "items_treasures": "treasures",
}
EXPECTED_POST_COUNTS: dict[str, int] = {
    "items_herbs": 28,
    "items_recipes": 34,
    "crafting_formations": 12,
    "items_treasures": 14,
}
BREAKTHROUGH_IDS = ("truc_co_dan", "ngung_nguyen_dan", "hoa_anh_dan", "hoa_than_dan")
TARGET_LOCALES = ("vi", "en")


def _serialize_nfc_lf(doc: dict[str, Any]) -> str:
    return unicodedata.normalize("NFC", json.dumps(doc, ensure_ascii=False, indent=2) + "\n")


def _order_overlay_record(rec: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {}
    for k in ("name", "desc", "lore"):
        if k in rec:
            out[k] = rec[k]
    for k in sorted(rec.keys()):
        if k not in out:
            out[k] = rec[k]
    return out


def _build_base_record(domain: str, entry: dict[str, Any]) -> dict[str, Any]:
    """Constructs a deterministic base JSON record matching the live domain schema."""
    eid = str(entry["id"])
    name_vi = unicodedata.normalize("NFC", str(entry["name_vi"]))
    desc_en = unicodedata.normalize("NFC", str(entry["desc_en"]))
    d = copy.deepcopy(entry["data"])

    if domain == "items_herbs":
        return {
            "id": eid,
            "name": name_vi,
            "element": d["element"],
            "elements": d["elements"],
            "mature_years": d["mature_years"],
            "base_value": d["base_value"],
            "seed_price": d["seed_price"],
            "rarity": d["rarity"],
            "desc": desc_en,
            "temp_ideal": d["temp_ideal"],
            "temp_tol": d["temp_tol"],
            "rain_ideal": d["rain_ideal"],
            "rain_tol": d["rain_tol"],
        }
    if domain == "items_recipes":
        return {
            "id": eid,
            "name": name_vi,
            "ingredients": d["ingredients"],
            "difficulty": d["difficulty"],
            "min_level": d["min_level"],
            "yield": d["yield"],
            "xp": d["xp"],
            "toxicity": d["toxicity"],
            "price": d["price"],
            "effect": d["effect"],
            "desc": desc_en,
        }
    if domain == "crafting_formations":
        return {
            "id": eid,
            "name": name_vi,
            "stat": d["stat"],
            "per_level": d["per_level"],
            "applies": d["applies"],
            "max_level": d["max_level"],
            "cost_lt": d["cost_lt"],
            "cost_growth": d["cost_growth"],
            "materials_per_level": d["materials_per_level"],
            "material_rarity": d["material_rarity"],
            "upkeep_lt_per_level": d["upkeep_lt_per_level"],
            "desc": desc_en,
        }
    if domain == "items_treasures":
        return {
            "id": eid,
            "name": name_vi,
            "base_value": d["base_value"],
            "rarity": d["rarity"],
            "effect": d["effect"],
            "desc": desc_en,
        }
    raise ValueError(f"Unsupported domain: {domain}")


def merge_act10(
    pack_paths: list[Path],
    *,
    data_dir: Path = DEFAULT_DATA_DIR,
    map_dir: Path = DEFAULT_MAP_DIR,
    require_all_packs: bool = True,
    require_polish: bool = False,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Executes Pass 1 strict validation and Pass 2 deterministic 12-file merge."""
    ref = check_act10_craft.LiveCraftRef(data_dir, map_dir)

    # --- Pass 1: Strict Validation Gate -----------------------------------------------------------
    val_report = check_act10_craft.validate_packs(
        pack_paths,
        ref,
        require_all_packs=require_all_packs,
        require_polish=require_polish,
    )
    if not val_report["ok"]:
        return {
            "ok": False,
            "stage": "pass1_validation",
            "validation": val_report,
            "files_written": [],
            "byte_diffs": 0,
            "errors": [
                f"[{i['rule']}] {i['location']}: {i['message']}"
                for i in val_report["issues"]
                if i["severity"] == "ERROR"
            ],
        }

    # --- Load Validated Packs by Domain -----------------------------------------------------------
    packs_by_domain: dict[str, dict[str, Any]] = {}
    for ppath in sorted(pack_paths, key=lambda p: p.name):
        doc = json.loads(ppath.read_text(encoding="utf-8"))
        packs_by_domain[str(doc["domain"])] = doc

    # --- Pass 2: In-Memory Deterministic Merge ----------------------------------------------------
    parity_errors: list[str] = []
    planned_writes: dict[Path, bytes] = {}
    orig_bytes: dict[Path, bytes] = {}
    domain_stats: dict[str, dict[str, Any]] = {}

    for dom in check_act10_craft.VALID_DOMAINS:
        if dom not in packs_by_domain:
            continue
        pdoc = packs_by_domain[dom]
        arr_key = DOMAIN_ARRAY_KEY[dom]
        base_path = data_dir / f"{dom}.json"
        vi_path = data_dir / "l10n" / "vi" / f"{dom}.json"
        en_path = data_dir / "l10n" / "en" / f"{dom}.json"

        for p in (base_path, vi_path, en_path):
            if not p.exists():
                parity_errors.append(f"Missing target live file: {p.as_posix()}")
        if parity_errors:
            continue

        orig_bytes[base_path] = base_path.read_bytes()
        orig_bytes[vi_path] = vi_path.read_bytes()
        orig_bytes[en_path] = en_path.read_bytes()

        base_orig = json.loads(orig_bytes[base_path].decode("utf-8"))
        vi_orig = json.loads(orig_bytes[vi_path].decode("utf-8"))
        en_orig = json.loads(orig_bytes[en_path].decode("utf-8"))

        base_doc = copy.deepcopy(base_orig)
        vi_doc = copy.deepcopy(vi_orig)
        en_doc = copy.deepcopy(en_orig)

        locked_order = list(check_act10_craft.LOCKED_NEW_ROSTER[dom].keys())
        locked_set = set(locked_order)

        # Preserve original pre-Act-X items in exact original order
        existing_items: list[dict[str, Any]] = [
            copy.deepcopy(x) for x in base_orig.get(arr_key, []) if isinstance(x, dict) and str(x.get("id", "")) not in locked_set
        ]
        existing_ids = [str(x["id"]) for x in existing_items]

        # Snapshot calibrated breakthrough mechanics before polish
        orig_bt_mech: dict[str, dict[str, Any]] = {}
        if dom == "items_recipes":
            for x in existing_items:
                if x["id"] in BREAKTHROUGH_IDS:
                    snap = copy.deepcopy(x)
                    snap.pop("desc", None)
                    orig_bt_mech[x["id"]] = snap

        vi_recs: dict[str, Any] = vi_doc.get("records", {})
        en_recs: dict[str, Any] = en_doc.get("records", {})
        orig_vi_names = {k: v.get("name") for k, v in vi_recs.items() if k in existing_ids and isinstance(v, dict)}
        orig_en_names = {k: v.get("name") for k, v in en_recs.items() if k in existing_ids and isinstance(v, dict)}

        # Apply existing_polish (zero mechanical mutations; existing names verbatim)
        polish_by_id: dict[str, dict[str, Any]] = {}
        for pe in pdoc.get("existing_polish", []) or []:
            polish_by_id[str(pe["id"])] = pe

        polished_count = 0
        for item in existing_items:
            eid = str(item["id"])
            pe = polish_by_id.get(eid)
            if pe is None:
                continue
            polished_count += 1
            if "desc_en" in pe and isinstance(pe["desc_en"], str):
                item["desc"] = unicodedata.normalize("NFC", pe["desc_en"])
            if eid not in vi_recs or not isinstance(vi_recs[eid], dict):
                parity_errors.append(f"VI overlay {dom}.json missing existing base record {eid!r}.")
                continue
            if eid not in en_recs or not isinstance(en_recs[eid], dict):
                parity_errors.append(f"EN overlay {dom}.json missing existing base record {eid!r}.")
                continue
            if "desc_vi" in pe:
                vi_recs[eid]["desc"] = unicodedata.normalize("NFC", str(pe["desc_vi"]))
            if "desc_en" in pe:
                en_recs[eid]["desc"] = unicodedata.normalize("NFC", str(pe["desc_en"]))
            vi_recs[eid]["lore"] = unicodedata.normalize("NFC", str(pe["lore_vi"]))
            en_recs[eid]["lore"] = unicodedata.normalize("NFC", str(pe["lore_en"]))

        # Index new entries and append in canonical locked roster order
        new_by_id: dict[str, dict[str, Any]] = {str(e["id"]): e for e in pdoc["entries"]}
        new_base_items: list[dict[str, Any]] = []
        for eid in locked_order:
            e = new_by_id[eid]
            new_base_items.append(_build_base_record(dom, e))
            vi_recs[eid] = {
                "name": unicodedata.normalize("NFC", str(e["name_vi"])),
                "desc": unicodedata.normalize("NFC", str(e["desc_vi"])),
                "lore": unicodedata.normalize("NFC", str(e["lore_vi"])),
            }
            en_recs[eid] = {
                "name": unicodedata.normalize("NFC", str(e["name_en"])),
                "desc": unicodedata.normalize("NFC", str(e["desc_en"])),
                "lore": unicodedata.normalize("NFC", str(e["lore_en"])),
            }

        merged_items = existing_items + new_base_items
        base_doc[arr_key] = merged_items

        # Deterministic overlay record ordering: existing_ids + locked_order + any preserved extra sorted
        ordered_ids = existing_ids + locked_order
        extra_vi = sorted(k for k in vi_recs.keys() if k not in set(ordered_ids))
        extra_en = sorted(k for k in en_recs.keys() if k not in set(ordered_ids))
        vi_doc["records"] = {k: _order_overlay_record(vi_recs[k]) for k in (ordered_ids + extra_vi) if k in vi_recs}
        en_doc["records"] = {k: _order_overlay_record(en_recs[k]) for k in (ordered_ids + extra_en) if k in en_recs}

        # --- Post-Merge Assertions ----------------------------------------------------------------
        if len(merged_items) != EXPECTED_POST_COUNTS[dom]:
            parity_errors.append(f"{dom}: expected {EXPECTED_POST_COUNTS[dom]} records post-merge, got {len(merged_items)}.")

        if set(vi_doc["records"].keys()) != set(en_doc["records"].keys()):
            parity_errors.append(f"{dom}: VI/EN overlay record keys diverged post-merge.")
        if set(vi_doc["records"].keys()) != {str(x["id"]) for x in merged_items}:
            parity_errors.append(f"{dom}: overlay keys do not match base JSON IDs 1:1.")

        for k, nm in orig_vi_names.items():
            if vi_doc["records"].get(k, {}).get("name") != nm:
                parity_errors.append(f"{dom} (vi): existing 'name' mutated for {k!r}.")
        for k, nm in orig_en_names.items():
            if en_doc["records"].get(k, {}).get("name") != nm:
                parity_errors.append(f"{dom} (en): existing 'name' mutated for {k!r}.")

        if dom == "items_recipes":
            for x in merged_items:
                if x["id"] in orig_bt_mech:
                    snap = copy.deepcopy(x)
                    snap.pop("desc", None)
                    if snap != orig_bt_mech[x["id"]]:
                        parity_errors.append(f"items_recipes: breakthrough recipe {x['id']!r} mechanics were mutated.")

        # Glossary C1-C10 (`check_c6_c8=True`) & printf check on all merged overlay entries
        check_ids = locked_order + list(polish_by_id.keys())
        for eid in check_ids:
            for loc_code, rec_map in (("vi", vi_doc["records"]), ("en", en_doc["records"])):
                rec = rec_map.get(eid, {})
                for fk in ("name", "desc", "lore"):
                    val = rec.get(fk)
                    if isinstance(val, str) and val:
                        if unicodedata.normalize("NFC", val) != val:
                            parity_errors.append(f"{dom} ({loc_code}): non-NFC {fk} on {eid!r}.")
                        for gv in lint_glossary.check_text_rules(val, f"{loc_code}/{dom}:{eid}.{fk}", ref.exemptions, key=f"{eid}.{fk}", check_c6_c8=True):
                            parity_errors.append(f"Post-merge glossary {gv.rule} on {loc_code}/{dom}:{eid}.{fk}: {gv.message}")

        for loc_code, doc_out, p_out in (("vi", vi_doc, vi_path), ("en", en_doc, en_path)):
            pv: list[dict[str, Any]] = []
            lint_strings._walk_overlay_printf(doc_out, p_out.as_posix(), pv)
            for v in pv:
                parity_errors.append(f"Post-merge printf violation in {loc_code}/{dom}.json: {v['message']}")

        base_bytes = _serialize_nfc_lf(base_doc).encode("utf-8")
        vi_bytes = _serialize_nfc_lf(vi_doc).encode("utf-8")
        en_bytes = _serialize_nfc_lf(en_doc).encode("utf-8")
        for lbl, b in ((base_path.name, base_bytes), (vi_path.name, vi_bytes), (en_path.name, en_bytes)):
            if b"\r" in b:
                parity_errors.append(f"CR byte found in serialized {lbl}.")

        planned_writes[base_path] = base_bytes
        planned_writes[vi_path] = vi_bytes
        planned_writes[en_path] = en_bytes

        domain_stats[dom] = {
            "existing_preserved": len(existing_ids),
            "existing_polished": polished_count,
            "new_added": len(new_base_items),
            "total_records": len(merged_items),
            "base_changed": base_bytes != orig_bytes[base_path],
            "vi_changed": vi_bytes != orig_bytes[vi_path],
            "en_changed": en_bytes != orig_bytes[en_path],
        }

    if parity_errors:
        return {
            "ok": False,
            "stage": "pass2_parity",
            "validation": val_report,
            "domain_stats": domain_stats,
            "files_written": [],
            "byte_diffs": 0,
            "errors": parity_errors,
        }

    files_written: list[str] = []
    files_unchanged: list[str] = []
    byte_diffs = 0
    for p, raw_b in sorted(planned_writes.items(), key=lambda kv: kv[0].as_posix()):
        if raw_b == orig_bytes[p]:
            files_unchanged.append(p.as_posix())
            continue
        byte_diffs += 1
        if not dry_run:
            p.write_bytes(raw_b)
        files_written.append(p.as_posix())

    return {
        "ok": True,
        "stage": "dry_run" if dry_run else "merged",
        "dry_run": dry_run,
        "domain_stats": domain_stats,
        "files_written": files_written,
        "files_unchanged": files_unchanged,
        "byte_diffs": byte_diffs,
        "errors": [],
    }


# --- Self-Test Suite (Two-Pass Idempotency: PASS2_BYTE_DIFFS == 0) --------------------------------


def run_self_test(data_dir: Path = DEFAULT_DATA_DIR, map_dir: Path = DEFAULT_MAP_DIR) -> int:
    with tempfile.TemporaryDirectory(prefix="act10_merge_selftest_") as td:
        tdir = Path(td)
        tmp_data = tdir / "data"
        tmp_staging = tdir / "staging"
        tmp_data.mkdir(parents=True, exist_ok=True)
        tmp_staging.mkdir(parents=True, exist_ok=True)

        # Copy required read-only reference files + ONLY the 12 target files (+ a canary zh_CN file)
        for ref_name in (
            "world_continent.json", "world_map.json", "map_resources.json", "items_rarity.json",
            "glossary.json", "crafting_diagrams.json", "crafting_talismans.json",
            "items_named.json", "items_cong_phap.json", "combat_library.json",
            "items_materials.json", "items_artifacts.json",
        ):
            src = data_dir / ref_name
            if src.exists():
                shutil.copy2(src, tmp_data / ref_name)

        for dom in check_act10_craft.VALID_DOMAINS:
            shutil.copy2(data_dir / f"{dom}.json", tmp_data / f"{dom}.json")
            for loc in TARGET_LOCALES:
                (tmp_data / "l10n" / loc).mkdir(parents=True, exist_ok=True)
                shutil.copy2(data_dir / "l10n" / loc / f"{dom}.json", tmp_data / "l10n" / loc / f"{dom}.json")

        # Canary zh_CN file to prove merger NEVER touches zh_CN/
        zh_dir = tmp_data / "l10n" / "zh_CN"
        zh_dir.mkdir(parents=True, exist_ok=True)
        zh_canary = zh_dir / "items_herbs.json"
        zh_canary.write_bytes(b'{"canary": true}\n')
        zh_orig = zh_canary.read_bytes()

        ref = check_act10_craft.LiveCraftRef(tmp_data, map_dir)
        pack_paths = check_act10_craft.build_clean_synthetic_packs(tmp_staging, ref)

        # Pass 1 Merge
        res1 = merge_act10(pack_paths, data_dir=tmp_data, map_dir=map_dir, require_all_packs=True, require_polish=True, dry_run=False)
        if not res1["ok"]:
            print("SELF-TEST FAIL (Pass 1):", json.dumps(res1, ensure_ascii=False, indent=2))
            return 1
        assert len(res1["files_written"]) == 12, f"Expected 12 files written in Pass 1, got {len(res1['files_written'])}"
        assert zh_canary.read_bytes() == zh_orig, "zh_CN canary was modified!"

        # Verify raw LF bytes & exact post-merge counts
        for dom, exp_cnt in EXPECTED_POST_COUNTS.items():
            b_raw = (tmp_data / f"{dom}.json").read_bytes()
            assert b"\r" not in b_raw, f"CRLF found in {dom}.json"
            b_doc = json.loads(b_raw.decode("utf-8"))
            assert len(b_doc[DOMAIN_ARRAY_KEY[dom]]) == exp_cnt, f"{dom} count mismatch"
            for loc in TARGET_LOCALES:
                o_raw = (tmp_data / "l10n" / loc / f"{dom}.json").read_bytes()
                assert b"\r" not in o_raw, f"CRLF found in {loc}/{dom}.json"
                o_doc = json.loads(o_raw.decode("utf-8"))
                assert len(o_doc["records"]) == exp_cnt, f"{loc}/{dom} count mismatch"

        # Pass 2 Idempotency Merge — MUST produce PASS2_BYTE_DIFFS: 0
        res2 = merge_act10(pack_paths, data_dir=tmp_data, map_dir=map_dir, require_all_packs=True, require_polish=True, dry_run=False)
        if not res2["ok"]:
            print("SELF-TEST FAIL (Pass 2):", json.dumps(res2, ensure_ascii=False, indent=2))
            return 1
        assert res2["byte_diffs"] == 0, f"Expected PASS2_BYTE_DIFFS == 0, got {res2['byte_diffs']}"
        assert len(res2["files_written"]) == 0, f"Expected 0 files written on Pass 2, got {res2['files_written']}"
        assert zh_canary.read_bytes() == zh_orig, "zh_CN canary was modified on Pass 2!"

    print("SELF-TEST PASS: 12-file Pass 1 merged (28/34/12/14 = 88 records), zh_CN untouched, PASS2_BYTE_DIFFS: 0.")
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Two-pass idempotent merger for Act X craft & treasures packs.")
    ap.add_argument("packs", nargs="*", help="Explicit staging pack JSON path(s).")
    ap.add_argument("--all", action="store_true", help="Merge all 4 pack_act10_*.json files in staging dir.")
    ap.add_argument("--allow-partial", action="store_true", help="Allow merging a subset of the 4 packs.")
    ap.add_argument("--require-polish", action="store_true", help="Require complete 29-entry existing_polish.")
    ap.add_argument("--dry-run", action="store_true", help="Validate and simulate merge without writing disk.")
    ap.add_argument("--staging-dir", type=Path, default=DEFAULT_STAGING_DIR)
    ap.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR)
    ap.add_argument("--map-dir", type=Path, default=DEFAULT_MAP_DIR)
    ap.add_argument("--json", action="store_true", help="Emit machine-readable JSON report.")
    ap.add_argument("--self-test", action="store_true", help="Run built-in two-pass idempotency self-test.")
    args = ap.parse_args(argv)

    if args.self_test:
        return run_self_test(args.data_dir, args.map_dir)

    pack_paths = sorted(args.staging_dir.glob("pack_act10_*.json")) if args.all else [Path(p) for p in args.packs]
    res = merge_act10(
        pack_paths,
        data_dir=args.data_dir,
        map_dir=args.map_dir,
        require_all_packs=not args.allow_partial,
        require_polish=args.require_polish,
        dry_run=args.dry_run,
    )
    if args.json:
        print(json.dumps(res, ensure_ascii=False, indent=2))
    else:
        status = "PASS" if res["ok"] else "FAIL"
        print(f"Act X Merger ({res['stage']}): {status} | files_written={len(res['files_written'])} | PASS_BYTE_DIFFS={res['byte_diffs']}")
        for dom, st in res.get("domain_stats", {}).items():
            print(f"  - {dom}: {st['existing_preserved']} existing ({st['existing_polished']} polished) + {st['new_added']} new = {st['total_records']} total")
        for err in res.get("errors", []):
            print(f"  ERROR: {err}")
    return 0 if res["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
