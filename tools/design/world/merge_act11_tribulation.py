#!/usr/bin/env python3
r"""Deterministic, idempotent two-pass merger for Act XI: Heavenly Tribulation (Thiên Kiếp).

Optionally splices calibrated combat builds from `calibrated_builds_15.json` into the two
disjoint Wave 2 staging packs (`--sync-builds`), validates both packs strictly via
`check_act11_tribulation.py` (Pass 1), and idempotently merges ONLY into the 6 authorized files:
  - 2 base data files:
      `assets/data/tribulation_rules.json`
      `assets/data/tribulation_bosses.json`
  - 4 live Tier-2 VI/EN L10n sidecar overlays:
      `assets/data/l10n/vi/tribulation_rules.json`
      `assets/data/l10n/en/tribulation_rules.json`
      `assets/data/l10n/vi/tribulation_bosses.json`
      `assets/data/l10n/en/tribulation_bosses.json`

NEVER touches `assets/data/l10n/zh_CN/`, `site/data/*`, `cultivation_realms.json`,
`cast_ratings.json`, or any other file.
Emits deterministic UTF-8 NFC JSON with LF (`\n`) line endings and verifies `PASS2_BYTE_DIFFS: 0`.

Usage:
  python -I tools/design/world/merge_act11_tribulation.py --self-test
  python -I tools/design/world/merge_act11_tribulation.py --sync-builds [--check | --write]
  python -I tools/design/world/merge_act11_tribulation.py --check
  python -I tools/design/world/merge_act11_tribulation.py --write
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
DEFAULT_STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act11_thien_kiep"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

for _p in (SCRIPT_DIR, L10N_TOOLS_DIR):
    if str(_p) not in sys.path:
        sys.path.insert(0, str(_p))

import check_act11_tribulation as checker  # noqa: E402
import lint_glossary  # noqa: E402
import lint_strings  # noqa: E402

PACK_FILENAMES = (
    "pack_step1_na_bosses.json",
    "pack_step2_ht_bosses.json",
)
CALIBRATED_BUILDS_FILENAME = "calibrated_builds_15.json"

BUILD_SPLICE_KEYS = (
    "weight",
    "main_kind",
    "boss_pool_mult",
    "off_estimate",
    "ehp_estimate",
    "off_shares",
    "resist",
    "build",
)
STEP_SPLICE_KEYS = (
    "pool_ramp",
    "bm_max",
    "baseline_ref",
    "targets",
)
REWARD_OPTIONAL_ORDER = ("quality", "age", "grade", "tier", "element", "way_id")


def _nfc(text: str) -> str:
    return unicodedata.normalize("NFC", text)


def _serialize_nfc_lf(doc: dict[str, Any]) -> str:
    return _nfc(json.dumps(doc, ensure_ascii=False, indent=2) + "\n")


def _extract_calibrated_maps(cal_doc: dict[str, Any]) -> tuple[dict[str, dict[str, Any]], dict[str, dict[str, Any]]]:
    """Supports flat `{boss_id: {...}}` or nested `{"bosses": {...}, "steps"?: {...}}` shapes."""
    steps_map: dict[str, dict[str, Any]] = {}
    bosses_map: dict[str, dict[str, Any]] = {}

    if isinstance(cal_doc.get("steps"), dict):
        for sid, sdata in cal_doc["steps"].items():
            if isinstance(sdata, dict):
                steps_map[str(sid)] = sdata

    raw_bosses = cal_doc.get("bosses")
    if isinstance(raw_bosses, dict):
        for bid, bdata in raw_bosses.items():
            if isinstance(bdata, dict):
                bosses_map[str(bid)] = bdata
    elif isinstance(raw_bosses, list):
        for item in raw_bosses:
            if isinstance(item, dict) and item.get("id"):
                bosses_map[str(item["id"])] = item
    else:
        for k, v in cal_doc.items():
            if isinstance(v, dict) and str(k).startswith("tk_"):
                bosses_map[str(k)] = v

    return bosses_map, steps_map


def sync_calibrated_builds(
    staging_dir: Path,
    calibrated_path: Path,
    *,
    write: bool = False,
) -> dict[str, Any]:
    """Splices calibrated mechanical combat fields from `calibrated_builds_15.json` into both packs."""
    if not calibrated_path.exists():
        raise FileNotFoundError(f"Calibrated builds file not found: {calibrated_path}")
    cal_doc = json.loads(calibrated_path.read_text(encoding="utf-8"))
    bosses_map, steps_map = _extract_calibrated_maps(cal_doc)

    updated_bosses: list[str] = []
    missing_bosses: list[str] = []
    updated_steps: list[str] = []
    pack_diffs: dict[str, bool] = {}

    for fname in PACK_FILENAMES:
        p = staging_dir / fname
        if not p.exists():
            raise FileNotFoundError(f"Staging pack not found: {p}")
        orig_text = p.read_text(encoding="utf-8")
        doc = json.loads(orig_text)

        step = doc.get("step", {})
        sid = str(step.get("id", ""))
        if sid in steps_map:
            s_cal = steps_map[sid]
            for sk in STEP_SPLICE_KEYS:
                if sk in s_cal:
                    step[sk] = copy.deepcopy(s_cal[sk])
            updated_steps.append(sid)

        for boss in doc.get("bosses", []):
            bid = str(boss.get("id", ""))
            if bid not in bosses_map:
                missing_bosses.append(bid)
                continue
            b_cal = bosses_map[bid]
            for bk in BUILD_SPLICE_KEYS:
                if bk in b_cal:
                    boss[bk] = copy.deepcopy(b_cal[bk])
            boss.pop("equiv_realm", None)
            if isinstance(boss.get("build"), dict):
                for fk in checker.FORBIDDEN_BUILD_KEYS:
                    boss["build"].pop(fk, None)
            updated_bosses.append(bid)

        new_text = _serialize_nfc_lf(doc)
        changed = new_text != orig_text
        pack_diffs[fname] = changed
        if write and changed:
            p.write_text(new_text, encoding="utf-8", newline="\n")

    return {
        "ok": len(missing_bosses) == 0,
        "write": write,
        "updated_steps": updated_steps,
        "updated_bosses": updated_bosses,
        "missing_bosses": missing_bosses,
        "pack_diffs": pack_diffs,
    }


def _build_base_step(step: dict[str, Any]) -> dict[str, Any]:
    """Constructs a clean base tribulation_rules.json step row (no _vi/_en keys, no bilingual mashups)."""
    out: dict[str, Any] = {
        "id": str(step["id"]),
        "from_realm": str(step["from_realm"]),
        "to_realm": str(step["to_realm"]),
        "name": _nfc(str(step["name_en"])),
        "lore": _nfc(str(step["lore_en"])),
        "wave_count": int(step["wave_count"]),
        "pool_ramp": step["pool_ramp"],
    }
    for opt_k in ("bm_max", "rest_pulses", "pool_target"):
        if opt_k in step:
            out[opt_k] = copy.deepcopy(step[opt_k])
    out["baseline_ref"] = {
        "off": step["baseline_ref"]["off"],
        "ehp": step["baseline_ref"]["ehp"],
    }
    out["tempered_buff_w"] = step["tempered_buff_w"]
    out["targets"] = copy.deepcopy(step["targets"])
    tb = step["tempered_buff"]
    out["tempered_buff"] = {
        "source": str(tb["source"]),
        "label": _nfc(str(tb["label_en"])),
        "mods": [
            {"stat": str(m["stat"]), "value": m["value"]}
            for m in tb["mods"]
        ],
    }
    return out


def _build_base_boss(boss: dict[str, Any]) -> dict[str, Any]:
    """Constructs a clean base tribulation_bosses.json record.

    Follows the Act X base-JSON convention (`name` = canonical Hán-Việt `name_vi` so headless
    TerminalViews & `tribulation_ui_test.gd:478` stay green, while `lore`, `tactical_note`, and
    `reward.label` carry clean English fallback text with zero `_vi`/`_en` staging keys and zero
    parenthetical bilingual mashups). Full VI & EN strings live in `assets/data/l10n/{vi,en}/`.
    """
    rew = boss["reward"]
    base_rew: dict[str, Any] = {
        "kind": str(rew["kind"]),
        "template": str(rew["template"]),
        "qty": int(rew["qty"]),
        "rarity": int(rew["rarity"]),
    }
    for opt_k in REWARD_OPTIONAL_ORDER:
        if opt_k in rew:
            base_rew[opt_k] = copy.deepcopy(rew[opt_k])
    base_rew["label"] = _nfc(str(rew["label_en"]))

    build_copy = copy.deepcopy(boss["build"])
    for fk in checker.FORBIDDEN_BUILD_KEYS:
        build_copy.pop(fk, None)

    return {
        "id": str(boss["id"]),
        "name": _nfc(str(boss["name_vi"])),
        "lore": _nfc(str(boss["lore_en"])),
        "tactical_note": _nfc(str(boss["tactical_note_en"])),
        "provisional": False,
        "steps": [str(s) for s in boss["steps"]],
        "weight": boss["weight"],
        "main_kind": str(boss["main_kind"]),
        "boss_pool_mult": boss["boss_pool_mult"],
        "off_estimate": boss["off_estimate"],
        "ehp_estimate": boss["ehp_estimate"],
        "off_shares": {
            "body": boss["off_shares"]["body"],
            "qi": boss["off_shares"]["qi"],
            "soul": boss["off_shares"]["soul"],
        },
        "resist": copy.deepcopy(boss["resist"]),
        "build": build_copy,
        "reward": base_rew,
    }


def _synthesize_outputs(
    pack_docs: list[dict[str, Any]],
    existing_rules: dict[str, Any],
    data_dir: Path,
) -> dict[Path, str]:
    """Pure function producing the exact serialized text for all 6 authorized output files."""
    # Order deterministically: pack_step1_na_bosses then pack_step2_ht_bosses
    by_pid = {str(d["pack_id"]): d for d in pack_docs}
    ordered_docs = [by_pid[pid] for pid in ("pack_step1_na_bosses", "pack_step2_ht_bosses")]

    # 1. Base tribulation_rules.json (preserve all backward-compatible top-level keys)
    rules_out = copy.deepcopy(existing_rules)
    rules_out["schema_version"] = int(existing_rules.get("schema_version", 1))
    rules_out["_doc"] = (
        "Heavenly Tribulation (Thiên Kiếp) rules, per-step tuning knobs, and tempered buffs "
        "(Act XI: Core Formation -> Nascent Soul & Nascent Soul -> Deity Transformation). "
        "Design: design/gdd/thien-kiep.md."
    )
    rules_out["tribulation_steps"] = [_build_base_step(d["step"]) for d in ordered_docs]

    # 2. Base tribulation_bosses.json (15 hand-crafted bosses, provisional: false, zero equiv_realm)
    all_base_bosses: list[dict[str, Any]] = []
    for d in ordered_docs:
        for b in d["bosses"]:
            all_base_bosses.append(_build_base_boss(b))
    bosses_out = {
        "schema_version": 1,
        "_doc": (
            "Act XI Heavenly Tribulation (Thiên Kiếp) hand-crafted boss pool "
            "(6 Core Formation -> Nascent Soul + 9 Nascent Soul -> Deity Transformation). "
            "Design: design/gdd/thien-kiep.md. No record carries equiv_realm."
        ),
        "bosses": all_base_bosses,
    }

    # 3-6. Tier-2 VI/EN L10n sidecar overlays (ENGINE_SPEC.md §2.1 & PACK_SCHEMA.md §5)
    rules_l10n: dict[str, dict[str, Any]] = {}
    bosses_l10n: dict[str, dict[str, Any]] = {}
    for loc in ("vi", "en"):
        r_recs: dict[str, dict[str, str]] = {}
        b_recs: dict[str, dict[str, str]] = {}
        for d in ordered_docs:
            st = d["step"]
            sid = str(st["id"])
            r_recs[sid] = {
                "name": _nfc(str(st[f"name_{loc}"])),
                "lore": _nfc(str(st[f"lore_{loc}"])),
                "tempered_buff_label": _nfc(str(st["tempered_buff"][f"label_{loc}"])),
            }
            for b in d["bosses"]:
                bid = str(b["id"])
                b_recs[bid] = {
                    "name": _nfc(str(b[f"name_{loc}"])),
                    "lore": _nfc(str(b[f"lore_{loc}"])),
                    "tactical_note": _nfc(str(b[f"tactical_note_{loc}"])),
                    "reward_label": _nfc(str(b["reward"][f"label_{loc}"])),
                }
        rules_l10n[loc] = {
            "schema_version": 1,
            "locale": loc,
            "domain": "tribulation_rules",
            "records": r_recs,
        }
        bosses_l10n[loc] = {
            "schema_version": 1,
            "locale": loc,
            "domain": "tribulation_bosses",
            "records": b_recs,
        }

    return {
        data_dir / "tribulation_rules.json": _serialize_nfc_lf(rules_out),
        data_dir / "tribulation_bosses.json": _serialize_nfc_lf(bosses_out),
        data_dir / "l10n" / "vi" / "tribulation_rules.json": _serialize_nfc_lf(rules_l10n["vi"]),
        data_dir / "l10n" / "en" / "tribulation_rules.json": _serialize_nfc_lf(rules_l10n["en"]),
        data_dir / "l10n" / "vi" / "tribulation_bosses.json": _serialize_nfc_lf(bosses_l10n["vi"]),
        data_dir / "l10n" / "en" / "tribulation_bosses.json": _serialize_nfc_lf(bosses_l10n["en"]),
    }


def _lint_generated_overlays(outputs: dict[Path, str], ref: checker.LiveTribulationRef) -> list[dict[str, Any]]:
    """Verifies zero printf specifiers and zero Glossary C1-C10 collisions on all 4 L10n overlays."""
    violations: list[dict[str, Any]] = []
    for path, content in outputs.items():
        if "l10n" not in path.parts:
            continue
        doc = json.loads(content)
        printf_v: list[dict[str, Any]] = []
        lint_strings._walk_overlay_printf(doc, path.as_posix(), printf_v)
        violations.extend(printf_v)
        for rec_id, rec in doc.get("records", {}).items():
            if not isinstance(rec, dict):
                continue
            for field, val in rec.items():
                if isinstance(val, str):
                    for gv in lint_glossary.check_text_rules(
                        val, f"{path.as_posix()}:{rec_id}.{field}", ref.exemptions, check_c6_c8=True
                    ):
                        violations.append({"rule": gv.rule, "location": gv.location, "message": gv.message})
    return violations


def merge_act11(
    staging_dir: Path = DEFAULT_STAGING_DIR,
    data_dir: Path = DEFAULT_DATA_DIR,
    *,
    write: bool = False,
) -> dict[str, Any]:
    """Pass 1 strict validation + Pass 2 deterministic 6-file merge & idempotency verification."""
    pack_paths = [staging_dir / fname for fname in PACK_FILENAMES]
    ref = checker.LiveTribulationRef(data_dir)

    # Pass 1: Strict validation gate
    val_rep = checker.validate_packs(pack_paths, ref, require_all_packs=True)
    if not val_rep["ok"]:
        return {
            "ok": False,
            "stage": "validation",
            "write": write,
            "validation": val_rep,
            "overlay_violations": [],
            "pass2_byte_diffs": -1,
            "files": [],
        }

    pack_docs = [json.loads(p.read_text(encoding="utf-8")) for p in pack_paths]
    existing_rules = json.loads((data_dir / "tribulation_rules.json").read_text(encoding="utf-8"))

    # Safety whitelist (never touch zh_CN or site/data)
    allowed_paths = {
        (data_dir / "tribulation_rules.json").resolve(),
        (data_dir / "tribulation_bosses.json").resolve(),
        (data_dir / "l10n" / "vi" / "tribulation_rules.json").resolve(),
        (data_dir / "l10n" / "en" / "tribulation_rules.json").resolve(),
        (data_dir / "l10n" / "vi" / "tribulation_bosses.json").resolve(),
        (data_dir / "l10n" / "en" / "tribulation_bosses.json").resolve(),
    }

    outputs_pass1 = _synthesize_outputs(pack_docs, existing_rules, data_dir)
    assert {p.resolve() for p in outputs_pass1.keys()} == allowed_paths, "Output path whitelist mismatch!"

    overlay_viols = _lint_generated_overlays(outputs_pass1, ref)
    if overlay_viols:
        return {
            "ok": False,
            "stage": "overlay_lint",
            "write": write,
            "validation": val_rep,
            "overlay_violations": overlay_viols,
            "pass2_byte_diffs": -1,
            "files": [],
        }

    # Verify Pass 2 idempotency in memory (re-running synthesis on Pass 1's rules must be byte-identical)
    rules_after_pass1 = json.loads(outputs_pass1[data_dir / "tribulation_rules.json"])
    outputs_pass2 = _synthesize_outputs(pack_docs, rules_after_pass1, data_dir)
    pass2_diffs = sum(
        1 for p, txt in outputs_pass1.items() if outputs_pass2[p].encode("utf-8") != txt.encode("utf-8")
    )

    file_summaries: list[dict[str, Any]] = []
    for path, content in outputs_pass1.items():
        existed = path.exists()
        old_bytes = path.read_bytes() if existed else b""
        new_bytes = content.encode("utf-8")
        changed = (not existed) or (old_bytes != new_bytes)
        if write and changed:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8", newline="\n")
        file_summaries.append(
            {
                "path": path.as_posix(),
                "bytes": len(new_bytes),
                "existed": existed,
                "changed": changed,
                "written": bool(write and changed),
            }
        )

    return {
        "ok": pass2_diffs == 0,
        "stage": "complete",
        "write": write,
        "validation": {
            "ok": val_rep["ok"],
            "errors": val_rep["errors"],
            "warnings": val_rep["warnings"],
            "packs": val_rep["packs"],
        },
        "overlay_violations": [],
        "pass2_byte_diffs": pass2_diffs,
        "files": file_summaries,
    }


def run_self_test(data_dir: Path = DEFAULT_DATA_DIR) -> int:
    ref = checker.LiveTribulationRef(data_dir)
    with tempfile.TemporaryDirectory(prefix="act11_merge_selftest_") as td:
        troot = Path(td)
        t_staging = troot / "staging"
        t_data = troot / "data"
        t_staging.mkdir(parents=True)
        # Copy live data dir (lightweight copy of json + l10n/{vi,en})
        shutil.copytree(
            data_dir,
            t_data,
            ignore=shutil.ignore_patterns("zh_CN", "*.bin"),
        )
        # Clear any already-merged tribulation overlays in the temp copy so Pass-1/dry-run test works post-merge
        for _loc in ("vi", "en"):
            for _dom in ("tribulation_rules.json", "tribulation_bosses.json"):
                _old = t_data / "l10n" / _loc / _dom
                if _old.exists():
                    _old.unlink()
        # Create a sentinel zh_CN folder to verify merger NEVER touches it
        zh_sentinel = t_data / "l10n" / "zh_CN" / "sentinel.json"
        zh_sentinel.parent.mkdir(parents=True, exist_ok=True)
        zh_sentinel.write_text('{"sentinel": true}\n', encoding="utf-8", newline="\n")

        # Build clean synthetic packs
        checker.build_clean_synthetic_packs(t_staging, ref)

        # 1. Test --sync-builds splicing
        p1 = json.loads((t_staging / PACK_FILENAMES[0]).read_text(encoding="utf-8"))
        p2 = json.loads((t_staging / PACK_FILENAMES[1]).read_text(encoding="utf-8"))
        cal_payload: dict[str, Any] = {"steps": {}, "bosses": {}}
        for doc in (p1, p2):
            for b in doc["bosses"]:
                b_cal = {k: copy.deepcopy(b[k]) for k in BUILD_SPLICE_KEYS}
                b_cal["weight"] = 1.0
                cal_payload["bosses"][b["id"]] = b_cal
        cal_payload["bosses"][p1["bosses"][0]["id"]]["boss_pool_mult"] = 1.20
        cal_path = t_staging / CALIBRATED_BUILDS_FILENAME
        cal_path.write_text(_serialize_nfc_lf(cal_payload), encoding="utf-8", newline="\n")

        sync_dry = sync_calibrated_builds(t_staging, cal_path, write=False)
        assert sync_dry["ok"] and len(sync_dry["updated_bosses"]) == 15, f"sync dry failed: {sync_dry}"
        # Confirm dry-run did NOT mutate pack_step1
        assert json.loads((t_staging / PACK_FILENAMES[0]).read_text(encoding="utf-8"))["bosses"][0]["boss_pool_mult"] == 1.15

        sync_wr = sync_calibrated_builds(t_staging, cal_path, write=True)
        assert sync_wr["ok"] and sync_wr["pack_diffs"][PACK_FILENAMES[0]] is True
        assert json.loads((t_staging / PACK_FILENAMES[0]).read_text(encoding="utf-8"))["bosses"][0]["boss_pool_mult"] == 1.20

        # 2. Test --check dry-run (0 disk writes)
        check_rep = merge_act11(t_staging, t_data, write=False)
        assert check_rep["ok"] and check_rep["pass2_byte_diffs"] == 0, f"check failed: {check_rep}"
        assert not (t_data / "l10n" / "en" / "tribulation_bosses.json").exists(), "dry-run must not write files!"

        # 3. Test --write Pass 1
        wr1 = merge_act11(t_staging, t_data, write=True)
        assert wr1["ok"] and wr1["pass2_byte_diffs"] == 0, f"write pass1 failed: {wr1}"
        assert len(wr1["files"]) == 6
        assert all(f["written"] for f in wr1["files"])

        # 4. Verify live base & L10n outputs
        rules_doc = json.loads((t_data / "tribulation_rules.json").read_text(encoding="utf-8"))
        bosses_doc = json.loads((t_data / "tribulation_bosses.json").read_text(encoding="utf-8"))
        assert len(rules_doc["tribulation_steps"]) == 2
        assert [s["id"] for s in rules_doc["tribulation_steps"]] == [
            "ket_dan_to_nguyen_anh",
            "nguyen_anh_to_hoa_than",
        ]
        assert len(bosses_doc["bosses"]) == 15
        for b in bosses_doc["bosses"]:
            assert b["provisional"] is False
            assert "equiv_realm" not in b
            assert not any(k.endswith("_vi") or k.endswith("_en") for k in b.keys())
        # Verify canonical VI name preserved on base boss (protects tribulation_ui_test.gd:478)
        klt = next(b for b in bosses_doc["bosses"] if b["id"] == "tk_kim_loi_ton")
        assert "Kim Lôi Tôn" in klt["name"]
        # Verify overlays exist with exact record counts
        for loc in ("vi", "en"):
            r_ov = json.loads((t_data / "l10n" / loc / "tribulation_rules.json").read_text(encoding="utf-8"))
            b_ov = json.loads((t_data / "l10n" / loc / "tribulation_bosses.json").read_text(encoding="utf-8"))
            assert r_ov["schema_version"] == 1 and r_ov["locale"] == loc and r_ov["domain"] == "tribulation_rules"
            assert set(r_ov["records"].keys()) == {"ket_dan_to_nguyen_anh", "nguyen_anh_to_hoa_than"}
            assert b_ov["schema_version"] == 1 and b_ov["locale"] == loc and b_ov["domain"] == "tribulation_bosses"
            assert len(b_ov["records"]) == 15

        # 5. Test --write Pass 2 (idempotency: 0 files changed, PASS2_BYTE_DIFFS: 0)
        wr2 = merge_act11(t_staging, t_data, write=True)
        assert wr2["ok"] and wr2["pass2_byte_diffs"] == 0
        assert all(not f["changed"] and not f["written"] for f in wr2["files"]), f"Pass 2 mutated files: {wr2['files']}"

        # 6. Verify zh_CN untouched
        assert zh_sentinel.read_text(encoding="utf-8") == '{"sentinel": true}\n'
        assert list((t_data / "l10n" / "zh_CN").glob("*.json")) == [zh_sentinel]

    print("SELF-TEST PASS: --sync-builds + --check + --write Pass 1/2 (PASS2_BYTE_DIFFS: 0, 6 files, zh_CN untouched) verified.")
    return 0


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="Merge Act XI Heavenly Tribulation staging packs into live assets.")
    ap.add_argument("--staging-dir", type=Path, default=DEFAULT_STAGING_DIR)
    ap.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR)
    ap.add_argument("--calibrated", type=Path, default=None, help="Path to calibrated_builds_15.json")
    ap.add_argument("--sync-builds", action="store_true", help="Splice calibrated_builds_15.json into staging packs.")
    ap.add_argument("--check", action="store_true", help="Dry-run validate & verify idempotency without writing.")
    ap.add_argument("--write", action="store_true", help="Write changes to disk (staging packs for --sync-builds, or 6 live files for merge).")
    ap.add_argument("--json", action="store_true", help="Emit machine-readable JSON report.")
    ap.add_argument("--self-test", action="store_true", help="Run built-in end-to-end self-test in temp dir.")
    args = ap.parse_args(argv)

    if args.self_test:
        return run_self_test(args.data_dir)

    if args.check and args.write:
        print("ERROR: Specify either --check (dry-run) or --write, not both.", file=sys.stderr)
        return 2

    do_write = bool(args.write) and not bool(args.check)

    if args.sync_builds:
        cal_path = args.calibrated or (args.staging_dir / CALIBRATED_BUILDS_FILENAME)
        sync_rep = sync_calibrated_builds(args.staging_dir, cal_path, write=do_write)
        if args.json:
            print(json.dumps(sync_rep, ensure_ascii=False, indent=2))
        else:
            mode = "WRITE" if do_write else "CHECK"
            print(
                f"Act XI Build Sync [{mode}]: {'PASS' if sync_rep['ok'] else 'FAIL'} | "
                f"steps={len(sync_rep['updated_steps'])} bosses={len(sync_rep['updated_bosses'])} "
                f"missing={sync_rep['missing_bosses']} diffs={sync_rep['pack_diffs']}"
            )
        return 0 if sync_rep["ok"] else 1

    rep = merge_act11(args.staging_dir, args.data_dir, write=do_write)
    if args.json:
        print(json.dumps(rep, ensure_ascii=False, indent=2))
    else:
        mode = "WRITE" if do_write else "CHECK"
        status = "PASS" if rep["ok"] else "FAIL"
        print(
            f"Act XI Tribulation Merger [{mode}]: {status} (stage={rep['stage']}, "
            f"PASS2_BYTE_DIFFS: {rep['pass2_byte_diffs']})"
        )
        for f in rep["files"]:
            print(f"  - {f['path']} ({f['bytes']} B, changed={f['changed']}, written={f['written']})")
        if not rep["ok"] and rep["stage"] == "validation":
            for iss in rep["validation"]["issues"]:
                print(f"  [{iss['severity']}:{iss['rule']}] {iss['location']}: {iss['message']}")
        for ov in rep["overlay_violations"]:
            print(f"  [OVERLAY:{ov.get('rule')}] {ov.get('location')}: {ov.get('message')}")
    return 0 if rep["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
