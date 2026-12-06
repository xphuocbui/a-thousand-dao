#!/usr/bin/env python3
r"""Deterministic, idempotent two-pass L10n-only merger for Act IX Provenance Lore.

Reads `design/world/depth/act9_provenance_lore/pack_act9_*.json` in sorted filename order,
validates all packs via `check_act9_lore.py` (Pass 1), and idempotently merges `"lore"`
ONLY into the 6 Tier-2 L10n overlay files (Pass 2):
  - `assets/data/l10n/{vi,en}/items_named.json`
  - `assets/data/l10n/{vi,en}/items_cong_phap.json`
  - `assets/data/l10n/{vi,en}/combat_library.json`

NEVER touches base `assets/data/{items_named,items_cong_phap,combat_library}.json`,
`assets/data/l10n/zh_CN/`, `cast_ratings.json`, or any other file — guaranteeing
bit-identical `RatingService.cast_asset_digest()` and `data_bin_l10n_bytes == 0`.

Preserves every existing `"name"` and `items_cong_phap` `tier.*` record verbatim, emits
sorted deterministic UTF-8 NFC JSON with `newline="\n"`, and runs post-merge parity &
glossary assertions before writing any file to disk.

Usage:
  python -I tools/design/world/merge_act9_lore.py --self-test
  python -I tools/design/world/merge_act9_lore.py --all --dry-run
  python -I tools/design/world/merge_act9_lore.py --all
  python -I tools/design/world/merge_act9_lore.py <pack.json ...> --allow-partial --dry-run
"""
from __future__ import annotations

import argparse
import copy
import hashlib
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
DEFAULT_STAGING_DIR = REPO_ROOT / "design" / "world" / "depth" / "act9_provenance_lore"
L10N_TOOLS_DIR = REPO_ROOT / "tools" / "l10n"

for _p in (SCRIPT_DIR, L10N_TOOLS_DIR):
    if str(_p) not in sys.path:
        sys.path.insert(0, str(_p))

import check_act9_lore  # noqa: E402
import lint_glossary  # noqa: E402
import lint_strings  # noqa: E402

TARGET_DOMAINS = ("items_named", "items_cong_phap", "combat_library")
TARGET_LOCALES = ("vi", "en")
CONG_PHAP_TIER_IDS = ("tier.hoang", "tier.huyen", "tier.dia", "tier.thien")


def _load_json(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def _serialize_nfc_lf(doc: dict[str, Any]) -> str:
    return unicodedata.normalize("NFC", json.dumps(doc, ensure_ascii=False, indent=2) + "\n")


def _sha256_text(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _order_record_fields(rec: dict[str, Any]) -> dict[str, Any]:
    """Deterministic key ordering: 'name', 'lore', then any other preserved keys sorted."""
    ordered: dict[str, Any] = {}
    if "name" in rec:
        ordered["name"] = rec["name"]
    if "lore" in rec:
        ordered["lore"] = rec["lore"]
    for k in sorted(rec.keys()):
        if k not in ordered:
            ordered[k] = rec[k]
    return ordered


def _overlay_path(l10n_dir: Path, locale: str, domain: str) -> Path:
    return l10n_dir / locale / f"{domain}.json"


def _collect_pack_entries(pack_paths: list[Path]) -> dict[str, dict[str, tuple[str, str]]]:
    """Reads validated staging packs into {domain: {id: (lore_vi, lore_en)}}."""
    by_domain: dict[str, dict[str, tuple[str, str]]] = {d: {} for d in TARGET_DOMAINS}
    for ppath in sorted(pack_paths, key=lambda p: p.name):
        doc = _load_json(ppath)
        dom = str(doc["domain"])
        for entry in doc["entries"]:
            eid = str(entry["id"])
            l_vi = unicodedata.normalize("NFC", str(entry["lore_vi"]))
            l_en = unicodedata.normalize("NFC", str(entry["lore_en"]))
            if eid in by_domain[dom]:
                raise ValueError(f"Duplicate entry ({dom}, {eid}) encountered during Pass 2 collection.")
            by_domain[dom][eid] = (l_vi, l_en)
    return by_domain


def merge_lore(
    pack_paths: list[Path],
    *,
    data_dir: Path = DEFAULT_DATA_DIR,
    l10n_dir: Path | None = None,
    index_path: Path | None = None,
    require_full_coverage: bool = True,
    dry_run: bool = False,
) -> dict[str, Any]:
    """Executes deterministic two-pass validation + L10n-only merge."""
    resolved_l10n = (l10n_dir or (data_dir / "l10n")).resolve()
    ref = check_act9_lore.LiveLoreRef(data_dir)
    idx_map = check_act9_lore.load_provenance_index(index_path) if (index_path and index_path.exists()) else {}

    # --- Pass 1: Strict Validation Gate -----------------------------------------------------------
    val_report = check_act9_lore.validate_packs(
        pack_paths,
        ref,
        idx_map,
        require_coverage=require_full_coverage,
        wave_filter=None,
    )
    if not val_report["ok"]:
        return {
            "ok": False,
            "stage": "pass1_validation",
            "validation": val_report,
            "files_written": [],
            "errors": [f"[{i['rule']}] {i['location']}: {i['message']}" for i in val_report["issues"] if i["severity"] == "ERROR"],
        }

    # --- Pass 2: In-Memory Deterministic Merge ----------------------------------------------------
    incoming = _collect_pack_entries(pack_paths)
    parity_errors: list[str] = []
    planned_writes: dict[Path, str] = {}
    orig_bytes: dict[Path, bytes] = {}
    domain_stats: dict[str, dict[str, Any]] = {}

    for dom in TARGET_DOMAINS:
        vi_path = _overlay_path(resolved_l10n, "vi", dom)
        en_path = _overlay_path(resolved_l10n, "en", dom)
        for p in (vi_path, en_path):
            if not p.exists():
                parity_errors.append(f"Missing live Tier-2 overlay: {p.as_posix()}")
        if parity_errors:
            continue

        orig_bytes[vi_path] = vi_path.read_bytes()
        orig_bytes[en_path] = en_path.read_bytes()
        vi_doc_orig = json.loads(orig_bytes[vi_path].decode("utf-8"))
        en_doc_orig = json.loads(orig_bytes[en_path].decode("utf-8"))

        vi_doc = copy.deepcopy(vi_doc_orig)
        en_doc = copy.deepcopy(en_doc_orig)
        vi_recs: dict[str, Any] = vi_doc.get("records", {})
        en_recs: dict[str, Any] = en_doc.get("records", {})

        orig_vi_names = {k: v.get("name") for k, v in vi_recs.items() if isinstance(v, dict)}
        orig_en_names = {k: v.get("name") for k, v in en_recs.items() if isinstance(v, dict)}
        orig_tier_vi = {tid: copy.deepcopy(vi_recs.get(tid)) for tid in CONG_PHAP_TIER_IDS if dom == "items_cong_phap"}
        orig_tier_en = {tid: copy.deepcopy(en_recs.get(tid)) for tid in CONG_PHAP_TIER_IDS if dom == "items_cong_phap"}

        added_vi = updated_vi = unchanged_vi = 0
        added_en = updated_en = unchanged_en = 0

        for eid, (lore_vi, lore_en) in sorted(incoming[dom].items()):
            if eid not in vi_recs or not isinstance(vi_recs[eid], dict):
                parity_errors.append(f"VI overlay {dom}.json missing existing base record {eid!r}.")
                continue
            if eid not in en_recs or not isinstance(en_recs[eid], dict):
                parity_errors.append(f"EN overlay {dom}.json missing existing base record {eid!r}.")
                continue

            prev_vi = vi_recs[eid].get("lore")
            if prev_vi is None:
                added_vi += 1
            elif prev_vi == lore_vi:
                unchanged_vi += 1
            else:
                updated_vi += 1
            vi_recs[eid]["lore"] = lore_vi

            prev_en = en_recs[eid].get("lore")
            if prev_en is None:
                added_en += 1
            elif prev_en == lore_en:
                unchanged_en += 1
            else:
                updated_en += 1
            en_recs[eid]["lore"] = lore_en

        # Sort records deterministically & normalize per-record field order
        vi_doc["records"] = {k: _order_record_fields(vi_recs[k]) if isinstance(vi_recs[k], dict) else vi_recs[k] for k in sorted(vi_recs.keys())}
        en_doc["records"] = {k: _order_record_fields(en_recs[k]) if isinstance(en_recs[k], dict) else en_recs[k] for k in sorted(en_recs.keys())}

        # --- Post-Merge Parity & Integrity Assertions ---------------------------------------------
        if set(vi_doc["records"].keys()) != set(en_doc["records"].keys()):
            parity_errors.append(f"{dom}: VI/EN record key sets diverged after merge.")

        for k, orig_nm in orig_vi_names.items():
            if vi_doc["records"].get(k, {}).get("name") != orig_nm:
                parity_errors.append(f"{dom} (vi): existing 'name' mutated for {k!r}.")
        for k, orig_nm in orig_en_names.items():
            if en_doc["records"].get(k, {}).get("name") != orig_nm:
                parity_errors.append(f"{dom} (en): existing 'name' mutated for {k!r}.")

        if dom == "items_cong_phap":
            for tid in CONG_PHAP_TIER_IDS:
                if vi_doc["records"].get(tid) != orig_tier_vi.get(tid):
                    parity_errors.append(f"items_cong_phap (vi): tier record {tid!r} was modified.")
                if en_doc["records"].get(tid) != orig_tier_en.get(tid):
                    parity_errors.append(f"items_cong_phap (en): tier record {tid!r} was modified.")

        expected_check_ids = sorted(ref.domain_ids[dom]) if require_full_coverage else sorted(incoming[dom].keys())
        for eid in expected_check_ids:
            lv = vi_doc["records"].get(eid, {}).get("lore", "")
            le = en_doc["records"].get(eid, {}).get("lore", "")
            if not isinstance(lv, str) or not lv.strip():
                parity_errors.append(f"{dom} (vi): missing/empty post-merge 'lore' for {eid!r}.")
            if not isinstance(le, str) or not le.strip():
                parity_errors.append(f"{dom} (en): missing/empty post-merge 'lore' for {eid!r}.")
            if lv and le and lv == le:
                parity_errors.append(f"{dom}: post-merge VI == EN lore for {eid!r}.")
            if lv and unicodedata.normalize("NFC", lv) != lv:
                parity_errors.append(f"{dom} (vi): post-merge non-NFC lore for {eid!r}.")
            if le and unicodedata.normalize("NFC", le) != le:
                parity_errors.append(f"{dom} (en): post-merge non-NFC lore for {eid!r}.")
            if lv:
                for gv in lint_glossary.check_text_rules(lv, f"vi/{dom}:{eid}.lore", ref.exemptions, key=f"{eid}.lore", check_c6_c8=True):
                    parity_errors.append(f"Post-merge glossary {gv.rule} on vi/{dom}:{eid}: {gv.message}")
            if le:
                for gv in lint_glossary.check_text_rules(le, f"en/{dom}:{eid}.lore", ref.exemptions, key=f"{eid}.lore", check_c6_c8=True):
                    parity_errors.append(f"Post-merge glossary {gv.rule} on en/{dom}:{eid}: {gv.message}")

        # Verify zero printf specifiers across entire resulting overlay docs
        for loc_code, doc_out, p_out in (("vi", vi_doc, vi_path), ("en", en_doc, en_path)):
            pv: list[dict[str, Any]] = []
            lint_strings._walk_overlay_printf(doc_out, p_out.as_posix(), pv)
            for v in pv:
                parity_errors.append(f"Post-merge printf violation in {loc_code}/{dom}.json: {v['message']}")

        vi_text = _serialize_nfc_lf(vi_doc)
        en_text = _serialize_nfc_lf(en_doc)
        vi_bytes = vi_text.encode("utf-8")
        en_bytes = en_text.encode("utf-8")
        planned_writes[vi_path] = vi_text
        planned_writes[en_path] = en_text

        domain_stats[dom] = {
            "incoming_entries": len(incoming[dom]),
            "total_records": len(vi_doc["records"]),
            "vi": {"added": added_vi, "updated": updated_vi, "unchanged": unchanged_vi, "changed_file": vi_bytes != orig_bytes[vi_path], "bytes": len(vi_bytes)},
            "en": {"added": added_en, "updated": updated_en, "unchanged": unchanged_en, "changed_file": en_bytes != orig_bytes[en_path], "bytes": len(en_bytes)},
        }

    if parity_errors:
        return {
            "ok": False,
            "stage": "pass2_parity",
            "validation": val_report,
            "domain_stats": domain_stats,
            "files_written": [],
            "errors": parity_errors,
        }

    files_written: list[str] = []
    files_unchanged: list[str] = []
    for p, text in sorted(planned_writes.items(), key=lambda kv: kv[0].as_posix()):
        if text.encode("utf-8") == orig_bytes[p]:
            files_unchanged.append(p.as_posix())
            continue
        if not dry_run:
            p.write_text(text, encoding="utf-8", newline="\n")
        files_written.append(p.as_posix())

    return {
        "ok": True,
        "stage": "dry_run" if dry_run else "merged",
        "dry_run": dry_run,
        "entries_merged": sum(len(v) for v in incoming.values()),
        "domain_stats": domain_stats,
        "files_written": files_written,
        "files_unchanged": files_unchanged,
        "errors": [],
    }


# --- Self-Test Suite ------------------------------------------------------------------------------


def _synth_unique_entry(eid: str, angle: str, idx: int) -> dict[str, str]:
    """Generates a deterministic, unique-vocab synthetic entry guaranteed to pass all validator checks."""
    # Vary both frame clauses and 6 distinct per-entry tokens so all 1,569 synthetic entries stay
    # well below opener (< 5 per 150) and Jaccard (< 0.60 within, < 0.65 cross) limits.
    a = chr(ord("a") + (idx % 26))
    b = chr(ord("a") + ((idx // 26) % 26))
    c = chr(ord("a") + ((idx // 676) % 26))
    t1 = f"moc{a}{b}{c}"
    t2 = f"khac{c}{a}{b}"
    t3 = f"ben{b}{c}{a}"
    t4 = f"son{a}{c}{b}"
    t5 = f"thon{b}{a}{c}"
    e1 = f"keln{a}{b}{c}"
    e2 = f"morn{c}{a}{b}"
    e3 = f"vale{b}{c}{a}"
    e4 = f"dorn{a}{c}{b}"
    e5 = f"fen{b}{a}{c}"

    vi_starts = [
        f"Thợ {t1}", f"Chưởng khố {t1}", f"Phường {t1}", f"Lão {t1}", f"Tiệm {t1}",
        f"Sư huynh {t1}", f"Người chèo {t1}", f"Học trò {t1}", f"Phu mỏ {t1}", f"Bà muối {t1}",
    ]
    vi_mids = [
        f"tại {t2} rạch dấu {t3}", f"bên {t2} chêm sáp {t3}", f"dưới {t2} hơ khói {t3}",
        f"góc {t2} đổi gạo {t3}", f"trên {t2} gọt tua {t3}", f"trong {t2} khâu gấu {t3}",
        f"ngoài {t2} khắc vạch {t3}",
    ]
    vi_ends = [
        f"dọc mép {t4} mùa lũ {t5} đợt {idx + 1}.",
        f"quanh vành {t4} năm hạn {t5} kỳ {idx + 1}.",
        f"cạnh sống {t4} đêm sương {t5} vụ {idx + 1}.",
        f"sau cửa {t4} gió bấc {t5} lượt {idx + 1}.",
        f"trước thềm {t4} tháng chạp {t5} phần {idx + 1}.",
    ]
    en_starts = [
        f"Smith {e1}", f"Keeper {e1}", f"Guild {e1}", f"Elder {e1}", f"Stall {e1}",
        f"Novice {e1}", f"Ferryman {e1}", f"Clerk {e1}", f"Miner {e1}", f"Peddler {e1}",
    ]
    en_mids = [
        f"near {e2} notched {e3}", f"above {e2} waxed {e3}", f"below {e2} smoked {e3}",
        f"around {e2} traded {e3}", f"beside {e2} trimmed {e3}", f"inside {e2} stitched {e3}",
        f"beyond {e2} scratched {e3}",
    ]
    en_ends = [
        f"along {e4} after flood {e5} lot {idx + 1}.",
        f"across {e4} during drought {e5} run {idx + 1}.",
        f"against {e4} before frost {e5} set {idx + 1}.",
        f"behind {e4} under gales {e5} turn {idx + 1}.",
        f"beneath {e4} past winter {e5} mark {idx + 1}.",
    ]
    s_i = idx % len(vi_starts)
    m_i = (idx // 3 + idx) % len(vi_mids)
    e_i = (idx // 7 + idx * 2) % len(vi_ends)
    return {
        "id": eid,
        "angle": angle,
        "lore_vi": f"{vi_starts[s_i]} {vi_mids[m_i]} {vi_ends[e_i]}",
        "lore_en": f"{en_starts[s_i]} {en_mids[m_i]} {en_ends[e_i]}",
    }


def run_self_test(data_dir: Path = DEFAULT_DATA_DIR) -> int:
    ref = check_act9_lore.LiveLoreRef(data_dir)
    assert ref.total_ids() == 1569, f"Expected 1,569 live IDs, got {ref.total_ids()}"

    with tempfile.TemporaryDirectory(prefix="act9_merge_selftest_") as td:
        tdir = Path(td)
        tmp_l10n = tdir / "l10n"
        tmp_staging = tdir / "staging"
        tmp_staging.mkdir(parents=True, exist_ok=True)

        # Copy ONLY the 6 target live overlays into temp dir
        for loc in TARGET_LOCALES:
            (tmp_l10n / loc).mkdir(parents=True, exist_ok=True)
            for dom in TARGET_DOMAINS:
                src_f = data_dir / "l10n" / loc / f"{dom}.json"
                shutil.copy2(src_f, tmp_l10n / loc / f"{dom}.json")

        # Build full 1,569-entry clean synthetic packs across all 5 authors
        named_ids = sorted(ref.domain_ids["items_named"])
        cp_ids = sorted(ref.domain_ids["items_cong_phap"])
        art_ids = sorted(ref.domain_ids["combat_library"])

        pack_specs = [
            ("pack_act9_gear1_b1", "@a9-gear-1", "items_named", "b1", named_ids[:333]),
            ("pack_act9_gear2_b1", "@a9-gear-2", "items_named", "b1", named_ids[333:]),
            ("pack_act9_tech_b1", "@a9-tech", "items_cong_phap", "b1", cp_ids),
            ("pack_act9_arts1_b1", "@a9-arts-1", "combat_library", "b1", art_ids[:317]),
            ("pack_act9_arts2_b1", "@a9-arts-2", "combat_library", "b1", art_ids[317:]),
        ]
        pack_paths: list[Path] = []
        g_idx = 0
        for pid, owner, dom, wave, id_list in pack_specs:
            entries = []
            for eid in id_list:
                entries.append(_synth_unique_entry(eid, check_act9_lore.VALID_ANGLES[g_idx % 7], g_idx))
                g_idx += 1
            p = tmp_staging / f"{pid}.json"
            doc = {
                "schema_version": 1,
                "pack_id": pid,
                "owner": owner,
                "domain": dom,
                "wave": wave,
                "entries": entries,
            }
            p.write_text(_serialize_nfc_lf(doc), encoding="utf-8", newline="\n")
            pack_paths.append(p)

        # Snapshot original hashes before dry-run
        orig_hashes = {
            (loc, dom): _sha256_text(_overlay_path(tmp_l10n, loc, dom).read_text(encoding="utf-8"))
            for loc in TARGET_LOCALES
            for dom in TARGET_DOMAINS
        }

        # 1. Dry-run must pass and leave all 6 files untouched on disk
        rep_dry = merge_lore(pack_paths, data_dir=data_dir, l10n_dir=tmp_l10n, require_full_coverage=True, dry_run=True)
        assert rep_dry["ok"], f"Dry-run failed: {rep_dry['errors'][:5]}"
        assert rep_dry["entries_merged"] == 1569
        assert len(rep_dry["files_written"]) == 6
        for loc in TARGET_LOCALES:
            for dom in TARGET_DOMAINS:
                cur_h = _sha256_text(_overlay_path(tmp_l10n, loc, dom).read_text(encoding="utf-8"))
                assert cur_h == orig_hashes[(loc, dom)], f"Dry-run modified {loc}/{dom}.json!"

        # 2. Live merge into temp dir
        rep_live = merge_lore(pack_paths, data_dir=data_dir, l10n_dir=tmp_l10n, require_full_coverage=True, dry_run=False)
        assert rep_live["ok"], f"Live merge failed: {rep_live['errors'][:5]}"
        assert len(rep_live["files_written"]) == 6

        post_hashes: dict[tuple[str, str], str] = {}
        for loc in TARGET_LOCALES:
            for dom in TARGET_DOMAINS:
                fp = _overlay_path(tmp_l10n, loc, dom)
                raw_bytes = fp.read_bytes()
                assert b"\r" not in raw_bytes, f"CRLF found in {fp}"
                raw_txt = raw_bytes.decode("utf-8")
                assert unicodedata.normalize("NFC", raw_txt) == raw_txt, f"Non-NFC output in {fp}"
                doc = json.loads(raw_txt)
                assert list(doc["records"].keys()) == sorted(doc["records"].keys()), f"Unsorted records in {fp}"
                if dom == "items_cong_phap":
                    for tid in CONG_PHAP_TIER_IDS:
                        assert tid in doc["records"] and "lore" not in doc["records"][tid], f"Tier {tid} corrupted!"
                post_hashes[(loc, dom)] = _sha256_text(raw_txt)

        # 3. Idempotency check: second run writes 0 files and keeps bit-identical SHA-256
        rep_idem = merge_lore(pack_paths, data_dir=data_dir, l10n_dir=tmp_l10n, require_full_coverage=True, dry_run=False)
        assert rep_idem["ok"], f"Idempotent re-run failed: {rep_idem['errors'][:5]}"
        assert rep_idem["files_written"] == [], f"Expected 0 writes on second run, got {rep_idem['files_written']}"
        assert len(rep_idem["files_unchanged"]) == 6
        for loc in TARGET_LOCALES:
            for dom in TARGET_DOMAINS:
                assert _sha256_text(_overlay_path(tmp_l10n, loc, dom).read_text(encoding="utf-8")) == post_hashes[(loc, dom)]

        # 3b. CRLF normalization check: byte comparison must detect CRLF overlay and rewrite it to LF
        crlf_target = _overlay_path(tmp_l10n, "en", "items_named")
        crlf_bytes = crlf_target.read_bytes().replace(b"\n", b"\r\n")
        crlf_target.write_bytes(crlf_bytes)
        rep_crlf = merge_lore(pack_paths, data_dir=data_dir, l10n_dir=tmp_l10n, require_full_coverage=True, dry_run=False)
        assert rep_crlf["ok"], f"CRLF re-run failed: {rep_crlf['errors'][:5]}"
        assert crlf_target.as_posix() in rep_crlf["files_written"], "CRLF overlay must be rewritten to LF!"
        assert b"\r" not in crlf_target.read_bytes(), "CRLF bytes persisted after rewrite!"

        # 4. Negative Pass-1 abort check: corrupt one entry -> zero mutations on disk
        bad_doc = _load_json(pack_paths[0])
        bad_doc["entries"][0]["lore_en"] = "Forged with modern acid pressure calibration +15% cooldown."
        pack_paths[0].write_text(_serialize_nfc_lf(bad_doc), encoding="utf-8", newline="\n")
        rep_bad = merge_lore(pack_paths, data_dir=data_dir, l10n_dir=tmp_l10n, require_full_coverage=True, dry_run=False)
        assert not rep_bad["ok"] and rep_bad["stage"] == "pass1_validation"
        assert rep_bad["files_written"] == []
        for loc in TARGET_LOCALES:
            for dom in TARGET_DOMAINS:
                assert _sha256_text(_overlay_path(tmp_l10n, loc, dom).read_text(encoding="utf-8")) == post_hashes[(loc, dom)]

    print("PASS: merge_act9_lore.py --self-test (1,569-entry dry-run, live temp merge, NFC/LF/sorted/tier-preservation, bit-identical idempotency, and Pass-1 abort verified).")
    return 0


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Deterministic L10n-only merger for Act IX provenance lore.")
    parser.add_argument("packs", nargs="*", type=Path, help="Explicit pack JSON file(s) to merge.")
    parser.add_argument("--all", action="store_true", help="Discover all pack_act9_*.json in staging dir and require full 1,569 coverage.")
    parser.add_argument("--allow-partial", action="store_true", help="Allow partial subset merge (e.g. pilot test) without full 1,569 coverage.")
    parser.add_argument("--dry-run", action="store_true", help="Validate and compute merge diff without writing any files.")
    parser.add_argument("--staging-dir", type=Path, default=DEFAULT_STAGING_DIR)
    parser.add_argument("--data-dir", type=Path, default=DEFAULT_DATA_DIR)
    parser.add_argument("--index", type=Path, default=None, help="Optional PROVENANCE_INDEX.json path.")
    parser.add_argument("--json", action="store_true", help="Emit JSON report.")
    parser.add_argument("--self-test", action="store_true", help="Run built-in isolated self-test suite.")
    args = parser.parse_args(argv)

    if args.self_test:
        return run_self_test(args.data_dir.resolve())

    data_dir = args.data_dir.resolve()
    staging_dir = args.staging_dir.resolve()
    index_path = (args.index or (staging_dir / "PROVENANCE_INDEX.json")).resolve()

    if args.all:
        pack_paths = check_act9_lore.discover_packs(staging_dir)
    elif args.packs:
        pack_paths = [p.resolve() for p in args.packs]
    else:
        parser.error("Provide pack path(s), --all, or --self-test.")

    require_full = bool(args.all) and not bool(args.allow_partial)
    report = merge_lore(
        pack_paths,
        data_dir=data_dir,
        index_path=index_path,
        require_full_coverage=require_full,
        dry_run=bool(args.dry_run),
    )

    if args.json:
        print(json.dumps(report, ensure_ascii=False, indent=2))
    else:
        for err in report["errors"][:30]:
            print(f"ERROR: {err}", file=sys.stderr)
        if len(report["errors"]) > 30:
            print(f"... and {len(report['errors']) - 30} more errors.", file=sys.stderr)
        if report["ok"]:
            mode = "DRY-RUN" if args.dry_run else "MERGED"
            print(
                f"ACT9 LORE MERGE {mode} PASS: entries={report['entries_merged']} "
                f"written={len(report['files_written'])} unchanged={len(report['files_unchanged'])}"
            )
            for dom, st in report["domain_stats"].items():
                print(
                    f"  {dom}: incoming={st['incoming_entries']} total_records={st['total_records']} "
                    f"vi(+{st['vi']['added']}/~{st['vi']['updated']}/={st['vi']['unchanged']}) "
                    f"en(+{st['en']['added']}/~{st['en']['updated']}/={st['en']['unchanged']})"
                )
        else:
            print(f"ACT9 LORE MERGE FAIL at {report['stage']} (errors={len(report['errors'])}).", file=sys.stderr)

    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
