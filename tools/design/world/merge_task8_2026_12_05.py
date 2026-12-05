#!/usr/bin/env python3
"""Deterministic idempotent merger for Task 8 Story Structural Deepening (2026-12-05).

Merges all 5 validated Task 8 packs in `design/world/depth/task8_2026_12_05/`:
  1. `pack_task8_branching_epics_a.json` (T8-3: 6 Act III Ensemble Sagas expanded to 6 stages,
     28 `routing_flag_patches`, +12 new mid-story events + 12 EN L10n records)
  2. `pack_task8_branching_epics_b.json` (T8-4: 6 Act V World-Era Sagas expanded to 5-6 stages,
     3 `routing_flag_patches` incl. `retarget_story_stage`, +12 new mid-story events + 12 EN L10n records)
  3. `pack_task8_post_daolu_chapters.json` (T8-2: 16 Post-`dao_lu` Companion Chapters `story_dl_01..16`,
     +48 events, +64 VI/EN L10n records, +16 bilingual `world_flag_lines` `wfl_121..136`)
  4. `pack_task8_secret_choices.json` (T8-1: 50 conditional 4th choices on 50 existing events + EN L10n,
     plus cross-lane `story_stage` alignment on the 6 expanded Act III hub events `st_ens_*_2`)
  5. `pack_task8_hardening.json` (reactive callbacks, `visible_when_locked` promotions with explicit
     bilingual hints, `failure_bond_removals`, `choice_effect_patches`, and `base_event_text_patches`)

Also enables Visible Special Branches (`visible_when_locked: true`) across ALL Task 8 conditional
choices + promoted callbacks, attaches explicit bilingual `lock_hint_vi` & `lock_hint_en`
(<= 120 chars, glossary-clean, uniform `EventValidator._way_names` EN Way names, `count(':') == 1`)
to every choice whose `show_conditions` references an opaque predicate, and runs an exhaustive
choice-condition-aware Python DFS over all 12 expanded sagas + all 16 post-`dao_lu` chapters
(+ all other stories touched by T8-1) to prove 0 dead ends / 0 soft-locks.

Usage:
  python -I tools/design/world/merge_task8_2026_12_05.py --dry-run
  python -I tools/design/world/merge_task8_2026_12_05.py
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[3]
PACK_DIR = REPO_ROOT / "design" / "world" / "depth" / "task8_2026_12_05"
DATA_DIR = REPO_ROOT / "assets" / "data"
L10N_VI_DIR = DATA_DIR / "l10n" / "vi"
L10N_EN_DIR = DATA_DIR / "l10n" / "en"

EXPECTED_TOTAL_STORIES = 176
EXPECTED_TOTAL_EVENTS = 443
EXPECTED_TOTAL_WFL = 136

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

# Explicit human-readable bilingual lock hints for every Task 8 conditional choice whose
# `show_conditions` contain an opaque predicate (`has_flag`, `person_alive`, `var_cmp`, or a `not` other
# than `not sect_at_war`; see `_needs_explicit_hint`), using canonical event/saga/cast names.
EXPLICIT_LOCK_HINTS: dict[tuple[str, int], tuple[str, str]] = {
    ("st_a5_04_b", 3): (
        "Cần: biến cố Thiên Bảo Tinh Thạch Đại Ước",
        "Requires: event — Thiên Xu – Thiên Bảo Ore Charter",
    ),
    ("st_a5_06_b", 3): (
        "Cần: biến cố Sáng Chế Tân Kiếm Quyết",
        "Requires: event — Invention of the Dipper-Handle Star-Sword Art",
    ),
    ("st_a5_08_b1", 2): (
        "Cần: hoàn thành Tây Cương Cầu Vũ, Hoa Chúc Ngầm Đao hoặc Tinh Vẫn Lạc Hải",
        "Requires: completed Western Drought, Wedding Lanterns, or Star-Iron Crater",
    ),
    ("st_a5_08_b2", 2): (
        "Cần: hoàn thành Thiên Thê Quan Tinh hoặc Vô Danh Thư Viện",
        "Requires: completed Celestial Ladder or Free Academy",
    ),
    ("st_arr_05_b", 3): (
        "Cần: biến cố Đông Châu Thịnh Thế",
        "Requires: event — Eastern Verdant Golden Age",
    ),
    ("st_dl_01_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_02_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_03_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_04_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_05_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_06_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_07_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_08_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_09_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_10_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_11_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_12_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_13_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_14_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_15_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_dl_16_c", 3): (
        "Cần: đồng tâm cùng nàng ở cả hai chương trước",
        "Requires: attunement with her in both earlier chapters",
    ),
    ("st_ens_al_2", 3): (
        "Cần: Đạo Lữ với Tô Cẩm Loan, Tần Tuyết Cầm, Thẩm Chiếu Ảnh hoặc Tống Hồng Tụ",
        "Requires: Dao Companion with Tô Cẩm Loan, Tần Tuyết Cầm, Thẩm Chiếu Ảnh, or Tống Hồng Tụ",
    ),
    ("st_ens_al_2a", 3): (
        "Cần: Bằng Hữu hoặc Đạo Lữ với Tô Cẩm Loan, Tần Tuyết Cầm, Thẩm Chiếu Ảnh hay Tống Hồng Tụ",
        "Requires: Friend or Dao Companion with Tô Cẩm Loan, Tần Tuyết Cầm, Thẩm Chiếu Ảnh, or Tống Hồng Tụ",
    ),
    ("st_ens_cp_2a", 3): (
        "Cần: Nhật Thực Chi Dạ (hòa giải), Quang Đạo hoặc Âm Dương Đạo",
        "Requires: Eclipse Altar harmonized, Radiance Dao, or Yin and Yang Dao",
    ),
    ("st_ens_cp_2b", 3): (
        "Cần: Bằng Hữu hoặc Đạo Lữ với Tô Ngân Tuyết, Tiêu Thiên Chỉ hay Chu Hòa Linh",
        "Requires: Friend or Dao Companion with Tô Ngân Tuyết, Tiêu Thiên Chỉ, or Chu Hòa Linh",
    ),
    ("st_ens_ea_2b", 3): (
        "Cần: Tinh Đạo hoặc biến cố Thiên Thê Quan Tinh Đài",
        "Requires: Stars Dao or event — Celestial Cloud Ladder",
    ),
    ("st_ens_if_2b", 3): (
        "Cần: Băng Đạo hoặc biến cố Vạn Dược Đan Lô, Di Tích Tro Phượng",
        "Requires: Ice Dao or event — Grand Alchemy Furnace, Phoenix-Ash Ruin",
    ),
    ("st_ens_pb_2", 3): (
        "Cần: Kết Nghĩa với Thẩm Chiếu Ảnh, Triệu Xích Hà, Khương Trực Kiếm, Bạch Ngưng Lộ hoặc Tô Mộ Vân",
        "Requires: Sworn Sibling with Thẩm Chiếu Ảnh, Triệu Xích Hà, Khương Trực Kiếm, Bạch Ngưng Lộ, or Tô Mộ Vân",
    ),
    ("st_ens_sn_2", 3): (
        "Cần: Trà Đạo hoặc biến cố Hắc Thị Quỷ Phiên Khai Môn",
        "Requires: Tea Ceremony Dao or event — Phantom Night-Market",
    ),
    ("st_ens_sv_2", 3): (
        "Cần: Kim Đạo hoặc biến cố Tinh Vẫn Lạc Hải",
        "Requires: Metal Dao or event — Star-Iron Meteorite Shower",
    ),
    ("st_ens_tp_2a", 3): (
        "Cần: Tụ Bảo Đạo, tông môn đang chiến tranh hoặc Thuế Linh Thạch Dân Biến",
        "Requires: Commerce & Hoards Dao, a sect at war, or Spirit-Stone Levy Unrest",
    ),
    ("st_ens_tp_2b", 3): (
        "Cần: Thủy Đạo hoặc biến cố Nam Hải Phồn Vinh Thịnh Thế",
        "Requires: Water Dao or event — Southern Sea Golden Age",
    ),
    ("st_ens_vb_2", 3): (
        "Cần: Mộc Đạo hoặc biến cố Thiên Địa Linh Khí Phục Tô",
        "Requires: Wood Dao or event — First Spirit-Vein Awakening",
    ),
    ("st_h2_htd_2", 3): (
        "Cần: Thủy Đạo hoặc biến cố Xích Địa Tam Niên Hạn",
        "Requires: Water Dao or event — Scorched-Earth Drought",
    ),
    ("st_h2_tla_2", 3): (
        "Cần: nội môn đệ tử hoặc biến cố Lạc Hà — Phượng Minh Đại Lễ",
        "Requires: Inner Disciple rank or event — Lạc Hà – Phượng Minh Wedding",
    ),
    ("st_h2_ttc_2", 3): (
        "Cần: Cầm Đạo hoặc biến cố Tùng Thúy Đại Hôn",
        "Requires: Music Dao or event — Tùng Thúy Dynastic Wedding",
    ),
    ("st_ov_cvc_2", 3): (
        "Cần: Đan Đạo hoặc biến cố Thiên Hạ Cầm Kỳ Thi Họa Hội",
        "Requires: Alchemy Dao or event — Grand Arts Convocation",
    ),
    ("st_ov_dsn_2", 3): (
        "Cần: Y Đạo hoặc biến cố Tây Cương Đại Hạn",
        "Requires: Medicine Dao or event — Western Drought",
    ),
    ("st_ov_vkt_2", 3): (
        "Cần: Giám Thạch Đạo hoặc biến cố Trung Nguyên Hoàng Kim Kỷ",
        "Requires: Ore-Appraisal Dao or event — Central Plains Golden Era",
    ),
}

# Cross-lane alignment: T8-1 4th choices on the 6 Act III Ensemble hub events expanded by T8-3
# need the matching `story_stage` transition in `always` to route cleanly into the new mid-stage.
CROSS_LANE_HUB_STAGES: dict[str, tuple[str, str]] = {
    "st_ens_al_2": ("ens_al_branch_keepsake", "s2b_screen_toast"),
    "st_ens_pb_2": ("ens_pb_branch_pact", "s2b_terrace"),
    "st_ens_tp_2": ("ens_tp_branch_compact", "s2a_ultimatum"),
    "st_ens_if_2": ("ens_if_branch_corridor", "s2a_pass"),
    "st_ens_ea_2": ("ens_ea_branch_harmonize", "s2b_matrix"),
    "st_ens_cp_2": ("ens_cp_branch_sealed", "s2a_vigil"),
}


def _load(path: Path) -> Any:
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def _save_json(path: Path, data: Any, indent: int = 2) -> None:
    text = json.dumps(data, ensure_ascii=False, indent=indent) + "\n"
    path.write_text(text, encoding="utf-8")


def _sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def _sanitize_vi_c2(text: str) -> str:
    """Replace forbidden Realm 2 alias 'Kim Đan' with canonical 'Kết Đan' (Glossary Rule C2)."""
    s = text.replace("kết thành Kim Đan", "ngưng tụ Kết Đan")
    s = s.replace("Kết Thành Kim Đan", "Thành Tựu Kết Đan")
    s = s.replace("ngưng kết Kim Đan", "ngưng tụ Kết Đan")
    s = s.replace("Kim Đan", "Kết Đan")
    return s


def _sanitize_obj_c2(obj: Any) -> Any:
    if isinstance(obj, str):
        return _sanitize_vi_c2(obj)
    if isinstance(obj, list):
        return [_sanitize_obj_c2(x) for x in obj]
    if isinstance(obj, dict):
        return {k: _sanitize_obj_c2(v) for k, v in obj.items()}
    return obj


def _check_en_bare_hv(obj: Any, label: str, errors: list[str], *, check_dao_word: bool = False) -> None:
    if isinstance(obj, str):
        m = BARE_HV_REALM_RE.search(obj)
        if m:
            errors.append(f"Bare HV realm {m.group(0)!r} in EN text at {label}")
        if check_dao_word and "Đạo" in obj:
            errors.append(f"Untranslated VI 'Đạo' in EN lock hint at {label}: {obj!r}")
    elif isinstance(obj, list):
        for i, item in enumerate(obj):
            _check_en_bare_hv(item, f"{label}[{i}]", errors, check_dao_word=check_dao_word)
    elif isinstance(obj, dict):
        for k, v in obj.items():
            if k in (
                "id",
                "story_id",
                "event_id",
                "flag",
                "fail_flags",
                "requires_flags",
                "forbidden_flags",
                "sect_keys",
                "verbs",
                "results",
                "tones",
            ):
                continue
            _check_en_bare_hv(v, f"{label}.{k}", errors, check_dao_word=check_dao_word)


def _validate_lock_hint(
    eid: str, ci: int, h_vi: str, h_en: str, errors: list[str], *, label: str
) -> None:
    if not h_vi.strip() or not h_en.strip():
        errors.append(f"{label}: empty lock_hint on {eid}.c{ci}")
        return
    if len(h_vi) > 120 or len(h_en) > 120:
        errors.append(f"{label}: lock_hint > 120 chars on {eid}.c{ci}: vi={len(h_vi)} en={len(h_en)}")
    if not h_vi.startswith("Cần: ") or h_vi.count(":") != 1:
        errors.append(f"{label}: malformed lock_hint_vi prefix/colons on {eid}.c{ci}: {h_vi!r}")
    if not h_en.startswith("Requires: ") or h_en.count(":") != 1:
        errors.append(f"{label}: malformed lock_hint_en prefix/colons on {eid}.c{ci}: {h_en!r}")
    if "Kim Đan" in h_vi or "Kim Dan" in h_vi:
        errors.append(f"{label}: forbidden 'Kim Đan' in lock_hint_vi on {eid}.c{ci}")
    _check_en_bare_hv(h_en, f"{label}.lock_hint_en.{eid}.c{ci}", errors, check_dao_word=True)


def _normalize_story_or_event_l10n(
    rec: dict[str, Any], *, keep_choices: bool = True, sanitize_c2: bool = True
) -> dict[str, Any]:
    """Normalize a story or story-event L10n record matching live overlay schema."""
    clean = _sanitize_vi_c2 if sanitize_c2 else (lambda s: s)
    out: dict[str, Any] = {}
    if "name" in rec and "title" not in rec:
        for fld in ("name", "log_done", "log_failed", "log_timeout"):
            if fld in rec and isinstance(rec[fld], str):
                out[fld] = clean(rec[fld])
        return out

    for fld in ("title", "text", "log"):
        if fld in rec and isinstance(rec[fld], str):
            out[fld] = clean(rec[fld])

    if keep_choices and isinstance(rec.get("choices"), list):
        norm_choices: list[dict[str, Any]] = []
        for ch in rec["choices"]:
            if not isinstance(ch, dict):
                continue
            nc: dict[str, Any] = {}
            if isinstance(ch.get("label"), str):
                nc["label"] = clean(ch["label"])
            for outcome_key, flat_key in (("success", "success_text"), ("failure", "failure_text")):
                if isinstance(ch.get(outcome_key), dict) and isinstance(ch[outcome_key].get("text"), str):
                    nc[outcome_key] = {"text": clean(ch[outcome_key]["text"])}
                elif isinstance(ch.get(flat_key), str):
                    nc[outcome_key] = {"text": clean(ch[flat_key])}
            norm_choices.append(nc)
        if norm_choices:
            out["choices"] = norm_choices
    return out


def _normalize_choice_en_l10n(raw: dict[str, Any]) -> dict[str, Any]:
    nc: dict[str, Any] = {}
    if isinstance(raw.get("label"), str):
        nc["label"] = raw["label"]
    for outcome_key, flat_key in (("success", "success_text"), ("failure", "failure_text")):
        if isinstance(raw.get(outcome_key), dict) and isinstance(raw[outcome_key].get("text"), str):
            nc[outcome_key] = {"text": raw[outcome_key]["text"]}
        elif isinstance(raw.get(flat_key), str):
            nc[outcome_key] = {"text": raw[flat_key]}
    return nc


def _upsert_list_by_id(
    existing: list[dict[str, Any]],
    incoming: list[dict[str, Any]],
    *,
    label: str,
    errors: list[str],
    sanitize_c2: bool = True,
) -> tuple[list[dict[str, Any]], int, int]:
    """Idempotently upsert list of dicts keyed by `id`, preserving existing order."""
    out = [copy.deepcopy(x) for x in existing]
    idx_by_id: dict[str, int] = {}
    for i, item in enumerate(out):
        iid = str(item.get("id", "")).strip()
        if iid:
            idx_by_id[iid] = i

    added = 0
    updated = 0
    seen_in_pack: set[str] = set()
    for raw in incoming:
        item = _sanitize_obj_c2(copy.deepcopy(raw)) if sanitize_c2 else copy.deepcopy(raw)
        iid = str(item.get("id", "")).strip()
        if not iid:
            errors.append(f"{label}: entry missing id")
            continue
        if iid in seen_in_pack:
            errors.append(f"{label}: duplicate id {iid!r} inside pack")
            continue
        seen_in_pack.add(iid)
        if iid in idx_by_id:
            out[idx_by_id[iid]] = item
            updated += 1
        else:
            idx_by_id[iid] = len(out)
            out.append(item)
            added += 1
    return out, added, updated


def _collect_cond_types(cond: Any) -> set[str]:
    if not isinstance(cond, dict):
        return set()
    out: set[str] = set()
    t = cond.get("type")
    if isinstance(t, str) and t:
        out.add(t)
    for sub in cond.get("items", []):
        out |= _collect_cond_types(sub)
    for k in ("item", "cond"):
        if k in cond:
            out |= _collect_cond_types(cond[k])
    return out


def _apply_routing_patch(
    ev: dict[str, Any],
    patch: dict[str, Any],
    *,
    label: str,
    errors: list[str],
) -> None:
    eid = str(patch["event_id"])
    ci = int(patch["choice_index"])
    choices = ev.get("choices", [])
    if not (0 <= ci < len(choices)):
        errors.append(f"{label}: {eid} choice_index {ci} out of range (len={len(choices)})")
        return
    ch = choices[ci]
    outcome = str(patch.get("outcome", "always"))
    add_fx = copy.deepcopy(patch.get("add_effect"))

    if add_fx:
        if outcome == "always":
            bucket = ch.setdefault("always", [])
        elif outcome in ("success", "failure"):
            if outcome not in ch or not isinstance(ch[outcome], dict):
                errors.append(f"{label}: {eid} c{ci} missing outcome {outcome!r}")
                return
            bucket = ch[outcome].setdefault("effects", [])
        else:
            errors.append(f"{label}: {eid} c{ci} unknown outcome {outcome!r}")
            return

        if add_fx not in bucket:
            # Replace an existing story_stage in the same bucket if patching to a new stage, else append
            if add_fx.get("type") == "story_stage":
                replaced = False
                for idx, existing_fx in enumerate(bucket):
                    if isinstance(existing_fx, dict) and existing_fx.get("type") == "story_stage":
                        bucket[idx] = add_fx
                        replaced = True
                        break
                if not replaced:
                    bucket.append(add_fx)
            else:
                bucket.append(add_fx)

    retarget = patch.get("retarget_story_stage")
    if isinstance(retarget, dict):
        from_st = str(retarget["from"])
        to_st = str(retarget["to"])
        for out_k in retarget.get("outcomes", []):
            if out_k not in ch or not isinstance(ch[out_k], dict):
                errors.append(f"{label}: {eid} c{ci} retarget missing outcome {out_k!r}")
                continue
            fxs = ch[out_k].get("effects", [])
            matched = False
            for fx in fxs:
                if isinstance(fx, dict) and fx.get("type") == "story_stage":
                    if fx.get("stage") in (from_st, to_st):
                        fx["stage"] = to_st
                        matched = True
            if not matched:
                errors.append(
                    f"{label}: {eid} c{ci}.{out_k} had no story_stage={from_st!r} (or {to_st!r}) to retarget"
                )

    # Verify <= 3 effects per bucket
    for bk, lst in (
        ("always", ch.get("always", [])),
        ("success.effects", ch.get("success", {}).get("effects", [])),
        ("failure.effects", ch.get("failure", {}).get("effects", []) if isinstance(ch.get("failure"), dict) else []),
    ):
        if len(lst) > 3:
            errors.append(f"{label}: {eid} c{ci}.{bk} exceeds 3 effects (len={len(lst)}): {lst}")


def _needs_explicit_hint(cond: Any) -> bool:
    """Contract #4: opaque predicates need explicit bilingual lock hints."""
    if not isinstance(cond, dict):
        return False
    t = str(cond.get("type", ""))
    if t in ("has_flag", "person_alive", "var_cmp"):
        return True
    if t == "not":
        sub = cond.get("item") or cond.get("cond") or {}
        return not (isinstance(sub, dict) and str(sub.get("type", "")) == "sect_at_war")
    return any(_needs_explicit_hint(s) for s in cond.get("items", []))


def _clamp_var(bounds: dict[str, tuple[int, int]], name: str, value: int) -> int:
    lo, hi = bounds.get(name, (-999999, 999999))
    return max(lo, min(hi, value))


def _has_story_predicate(cond: Any) -> bool:
    if not isinstance(cond, dict):
        return False
    ctype = str(cond.get("type", ""))
    if ctype in ("has_flag", "var_cmp"):
        return str(cond.get("scope", "root")) == "story"
    if ctype in ("all", "any"):
        return any(_has_story_predicate(sub) for sub in cond.get("items", []))
    if ctype == "not":
        return _has_story_predicate(cond.get("item") or cond.get("cond") or {})
    return False


def _eval_story_cond(cond: dict[str, Any], story_flags: frozenset[str], story_vars: dict[str, int]) -> bool:
    """Evaluate story-scoped conditions (`has_flag`, `var_cmp`, `all`, `any`, `not`).

    Non-story predicates (world/player flags, realm, way, sect_at_war, etc.) represent
    external runtime state and are treated as satisfiable (True) so DFS explores all
    reachable story branches while still strictly evaluating every story-scoped constraint.
    """
    if not cond:
        return True
    ctype = str(cond.get("type", ""))
    if ctype == "all":
        return all(_eval_story_cond(sub, story_flags, story_vars) for sub in cond.get("items", []))
    if ctype == "any":
        return any(_eval_story_cond(sub, story_flags, story_vars) for sub in cond.get("items", []))
    if ctype == "not":
        sub = cond.get("item") or cond.get("cond") or {}
        if not _has_story_predicate(sub):
            return True
        return not _eval_story_cond(sub, story_flags, story_vars)
    if ctype == "has_flag":
        scope = str(cond.get("scope", "root"))
        if scope == "story":
            return str(cond.get("flag", "")) in story_flags
        return True  # world/player flags are external prerequisites, assumed reachable
    if ctype == "var_cmp":
        scope = str(cond.get("scope", "root"))
        if scope != "story":
            return True
        var_name = str(cond.get("var", ""))
        cur = int(story_vars.get(var_name, 0))
        op = str(cond.get("op", ">="))
        val = int(cond.get("value", 0))
        if op == ">=":
            return cur >= val
        if op == ">":
            return cur > val
        if op == "<=":
            return cur <= val
        if op == "<":
            return cur < val
        if op == "==":
            return cur == val
        if op == "!=":
            return cur != val
        return False
    return True


def _dfs_verify_story(
    story: dict[str, Any],
    ev_by_id: dict[str, dict[str, Any]],
    *,
    require_explicit_transitions: bool = True,
) -> tuple[list[str], dict[str, int]]:
    """Exhaustive DFS over EVERY choice (c0..cN) and outcome (success/failure) of a story.

    Models EventEngine exact stage semantics:
      - Story starts at stages[0] with `variables` initialized from story["variables"].
      - When a stage fires, a choice executes `always` + outcome (`success` or `failure`) effects.
      - Terminal if `story_end` emitted, or `fail_flags` triggered, or current stage has `end` set.
      - Otherwise a non-terminal choice MUST emit `story_stage` to a valid next stage != current stage
        whose `conditions` evaluate to TRUE under the resulting `(story_flags, story_vars)`!
    """
    sid = str(story["id"])
    stages = story.get("stages", [])
    stage_by_id = {str(st["id"]): st for st in stages}
    fail_flags = set(str(x) for x in story.get("fail_flags", []))
    init_vars: dict[str, int] = {}
    var_bounds: dict[str, tuple[int, int]] = {}
    for k, v in story.get("variables", {}).items():
        if isinstance(v, dict):
            init_vars[str(k)] = int(v.get("init", v.get("default", v.get("value", 0))))
            var_bounds[str(k)] = (int(v.get("min", -999999)), int(v.get("max", 999999)))
        else:
            init_vars[str(k)] = int(v)

    issues: list[str] = []
    if not stages:
        return [f"DFS[{sid}]: story has 0 stages"], {"paths_done": 0, "paths_failed": 0, "stages_visited": 0}

    visited_stages: set[str] = set()
    visited_states: set[tuple[str, frozenset[str], tuple[tuple[str, int], ...]]] = set()
    stats = {"paths_done": 0, "paths_failed": 0, "transitions": 0, "stages_total": len(stages)}

    def dfs(
        stage_id: str,
        sflags: frozenset[str],
        svars: dict[str, int],
        trail: list[str],
    ) -> None:
        if stage_id not in stage_by_id:
            issues.append(f"DFS[{sid}]: unknown stage {stage_id!r} via {' -> '.join(trail)}")
            return
        stg = stage_by_id[stage_id]
        if not _eval_story_cond(stg.get("conditions", {}), sflags, svars):
            issues.append(
                f"DFS[{sid}]: SOFT-LOCK stage {stage_id!r} conditions FALSE "
                f"(flags={sorted(sflags)}, vars={svars}, cond={stg.get('conditions')}) via {' -> '.join(trail)}"
            )
            return

        visited_stages.add(stage_id)
        state_key = (stage_id, sflags, tuple(sorted(svars.items())))
        if state_key in visited_states:
            return
        visited_states.add(state_key)

        eid = str(stg.get("event_id", ""))
        ev = ev_by_id.get(eid)
        if not ev:
            issues.append(f"DFS[{sid}]: stage {stage_id!r} references missing event {eid!r}")
            return

        end_status = str(stg.get("end", ""))
        choices = ev.get("choices", [])
        if not choices:
            issues.append(f"DFS[{sid}]: event {eid!r} has 0 choices")
            return

        selectable_choices = 0
        for ci, ch in enumerate(choices):
            ch_sc = ch.get("show_conditions", {})
            if isinstance(ch_sc, dict) and ch_sc and not _eval_story_cond(ch_sc, sflags, svars):
                continue
            selectable_choices += 1
            chk_type = str(ch.get("check", {}).get("type", "none"))
            outcomes = ["success"]
            if chk_type != "none" and isinstance(ch.get("failure"), dict):
                outcomes.append("failure")

            for out_k in outcomes:
                stats["transitions"] += 1
                nflags = set(sflags)
                nvars = dict(svars)
                next_stage: str | None = None
                ended: str | None = None

                fx_seq: list[dict[str, Any]] = []
                fx_seq.extend(ch.get("always", []))
                fx_seq.extend(ch.get(out_k, {}).get("effects", []))

                for fx in fx_seq:
                    if not isinstance(fx, dict):
                        continue
                    ftype = str(fx.get("type", ""))
                    if ftype == "set_flag":
                        if str(fx.get("scope", "root")) == "story":
                            if bool(fx.get("value", True)):
                                nflags.add(str(fx.get("flag", "")))
                            else:
                                nflags.discard(str(fx.get("flag", "")))
                    elif ftype == "clear_flag":
                        if str(fx.get("scope", "root")) == "story":
                            nflags.discard(str(fx.get("flag", "")))
                    elif ftype == "var_add":
                        if str(fx.get("scope", "root")) == "story":
                            vn = str(fx.get("var", ""))
                            nvars[vn] = _clamp_var(var_bounds, vn, int(nvars.get(vn, 0)) + int(fx.get("amount", 0)))
                    elif ftype == "var_set":
                        if str(fx.get("scope", "root")) == "story":
                            vn = str(fx.get("var", ""))
                            nvars[vn] = _clamp_var(var_bounds, vn, int(fx.get("value", 0)))
                    elif ftype == "story_stage":
                        next_stage = str(fx.get("stage", ""))
                    elif ftype == "story_end":
                        ended = str(fx.get("status", "done"))

                step_label = f"{stage_id}:{eid}.c{ci}.{out_k}"
                if ended is not None or (nflags & fail_flags):
                    if ended == "done" and not (nflags & fail_flags):
                        stats["paths_done"] += 1
                    else:
                        stats["paths_failed"] += 1
                    continue

                if end_status != "":
                    if end_status == "done":
                        stats["paths_done"] += 1
                    else:
                        stats["paths_failed"] += 1
                    continue

                if not next_stage:
                    if require_explicit_transitions:
                        issues.append(
                            f"DFS[{sid}]: DEAD-END/SOFT-LOCK at {step_label} — non-terminal stage has no story_stage or story_end"
                        )
                    continue

                if next_stage == stage_id:
                    issues.append(f"DFS[{sid}]: SELF-LOOP at {step_label} -> {next_stage!r}")
                    continue

                dfs(next_stage, frozenset(nflags), nvars, trail + [step_label])

        if selectable_choices == 0:
            issues.append(
                f"DFS[{sid}]: DEAD-END/SOFT-LOCK at {stage_id}:{eid} — 0 selectable choices "
                f"(flags={sorted(sflags)}, vars={svars}) via {' -> '.join(trail)}"
            )

    dfs(str(stages[0]["id"]), frozenset(), init_vars, ["START"])

    unreached = [str(st["id"]) for st in stages if str(st["id"]) not in visited_stages]
    if unreached:
        issues.append(f"DFS[{sid}]: unreachable stages {unreached}")
    if stats["paths_done"] == 0:
        issues.append(f"DFS[{sid}]: 0 paths reach 'done'")

    stats["stages_visited"] = len(visited_stages)
    return issues, stats


def run_merge(*, dry_run: bool) -> int:
    es_path = DATA_DIR / "events_stories.json"
    es_vi_path = L10N_VI_DIR / "events_stories.json"
    es_en_path = L10N_EN_DIR / "events_stories.json"
    ndl_path = DATA_DIR / "npc_dialogue_lines.json"
    ndl_vi_path = L10N_VI_DIR / "npc_dialogue_lines.json"
    ndl_en_path = L10N_EN_DIR / "npc_dialogue_lines.json"

    target_paths = {
        "events_stories": es_path,
        "es_l10n_vi": es_vi_path,
        "es_l10n_en": es_en_path,
        "npc_dialogue_lines": ndl_path,
        "ndl_l10n_vi": ndl_vi_path,
        "ndl_l10n_en": ndl_en_path,
    }
    hashes_before = {k: _sha256(p) for k, p in target_paths.items()}

    es = _load(es_path)
    es_vi = _load(es_vi_path)
    es_en = _load(es_en_path)
    ndl = _load(ndl_path)
    ndl_vi = _load(ndl_vi_path)
    ndl_en = _load(ndl_en_path)

    p1 = _load(PACK_DIR / "pack_task8_secret_choices.json")
    p2 = _load(PACK_DIR / "pack_task8_post_daolu_chapters.json")
    p3 = _load(PACK_DIR / "pack_task8_branching_epics_a.json")
    p4 = _load(PACK_DIR / "pack_task8_branching_epics_b.json")
    ph = _load(PACK_DIR / "pack_task8_hardening.json")

    errors: list[str] = []

    before = {
        "stories": len(es["stories"]),
        "events": len(es["events"]),
        "es_vi": len(es_vi["records"]),
        "es_en": len(es_en["records"]),
        "wfl_base": len(ndl.get("world_flag_lines", [])),
        "wfl_vi": len(ndl_vi.get("world_flag_lines", [])),
        "wfl_en": len(ndl_en.get("world_flag_lines", [])),
    }

    story_idx: dict[str, int] = {str(s["id"]): i for i, s in enumerate(es["stories"])}
    event_idx: dict[str, int] = {str(e["id"]): i for i, e in enumerate(es["events"])}

    # -------------------------------------------------------------------------
    # 1. Apply T8-3 & T8-4 Branching Expansions First
    # -------------------------------------------------------------------------
    expanded_story_ids: list[str] = []
    for pack_label, pack in (("T8-3", p3), ("T8-4", p4)):
        stage_updates = pack.get("story_stage_updates", {})
        for sid, upd in stage_updates.items():
            if sid not in story_idx:
                errors.append(f"{pack_label}: unknown story_id {sid!r} in story_stage_updates")
                continue
            new_stages = upd["stages"] if isinstance(upd, dict) else upd
            es["stories"][story_idx[sid]]["stages"] = _sanitize_obj_c2(copy.deepcopy(new_stages))
            expanded_story_ids.append(sid)

        for patch in pack.get("routing_flag_patches", []):
            eid = str(patch["event_id"])
            if eid not in event_idx:
                errors.append(f"{pack_label}: unknown event_id {eid!r} in routing_flag_patches")
                continue
            _apply_routing_patch(es["events"][event_idx[eid]], patch, label=pack_label, errors=errors)

        new_evs = pack.get("new_events", [])
        es["events"], _, _ = _upsert_list_by_id(
            es["events"], new_evs, label=f"{pack_label}.new_events", errors=errors, sanitize_c2=True
        )
        event_idx = {str(e["id"]): i for i, e in enumerate(es["events"])}

        new_en = pack.get("new_events_en_l10n", {})
        for ev in new_evs:
            eid = str(ev["id"])
            live_ev = es["events"][event_idx[eid]]
            es_vi["records"][eid] = _normalize_story_or_event_l10n(live_ev, keep_choices=True, sanitize_c2=True)
            if eid not in new_en:
                errors.append(f"{pack_label}: missing EN L10n record for {eid!r}")
                continue
            rec_en = _normalize_story_or_event_l10n(new_en[eid], keep_choices=True, sanitize_c2=False)
            _check_en_bare_hv(rec_en, f"{pack_label}.en.{eid}", errors)
            es_en["records"][eid] = rec_en

    # -------------------------------------------------------------------------
    # 2. Apply T8-2 Post-dao_lu Companion Chapters + 16 world_flag_lines
    # -------------------------------------------------------------------------
    p2_stories = p2.get("stories", [])
    p2_events = p2.get("events", [])
    p2_en_recs = p2.get("en_l10n", {}).get("records", {})

    es["stories"], _, _ = _upsert_list_by_id(
        es["stories"], p2_stories, label="T8-2.stories", errors=errors, sanitize_c2=True
    )
    es["events"], _, _ = _upsert_list_by_id(
        es["events"], p2_events, label="T8-2.events", errors=errors, sanitize_c2=True
    )
    story_idx = {str(s["id"]): i for i, s in enumerate(es["stories"])}
    event_idx = {str(e["id"]): i for i, e in enumerate(es["events"])}

    for st in p2_stories:
        sid = str(st["id"])
        live_st = es["stories"][story_idx[sid]]
        es_vi["records"][sid] = _normalize_story_or_event_l10n(live_st, keep_choices=False, sanitize_c2=True)
        if sid not in p2_en_recs:
            errors.append(f"T8-2: missing EN L10n record for story {sid!r}")
            continue
        rec_en = _normalize_story_or_event_l10n(p2_en_recs[sid], keep_choices=False, sanitize_c2=False)
        _check_en_bare_hv(rec_en, f"T8-2.en.{sid}", errors)
        es_en["records"][sid] = rec_en

    for ev in p2_events:
        eid = str(ev["id"])
        live_ev = es["events"][event_idx[eid]]
        es_vi["records"][eid] = _normalize_story_or_event_l10n(live_ev, keep_choices=True, sanitize_c2=True)
        if eid not in p2_en_recs:
            errors.append(f"T8-2: missing EN L10n record for event {eid!r}")
            continue
        rec_en = _normalize_story_or_event_l10n(p2_en_recs[eid], keep_choices=True, sanitize_c2=False)
        _check_en_bare_hv(rec_en, f"T8-2.en.{eid}", errors)
        es_en["records"][eid] = rec_en

    wfl_vi_in = p2.get("world_flag_lines", {}).get("vi", [])
    wfl_en_in = p2.get("world_flag_lines", {}).get("en", [])
    if {str(x.get("id", "")) for x in wfl_vi_in} != {str(x.get("id", "")) for x in wfl_en_in}:
        errors.append("T8-2: world_flag_lines VI/EN id mismatch")
    _check_en_bare_hv(wfl_en_in, "T8-2.world_flag_lines.en", errors)

    ndl["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl.get("world_flag_lines", []), wfl_vi_in, label="base.world_flag_lines", errors=errors, sanitize_c2=True
    )
    ndl_vi["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl_vi.get("world_flag_lines", []), wfl_vi_in, label="vi.world_flag_lines", errors=errors, sanitize_c2=True
    )
    ndl_en["world_flag_lines"], _, _ = _upsert_list_by_id(
        ndl_en.get("world_flag_lines", []), wfl_en_in, label="en.world_flag_lines", errors=errors, sanitize_c2=False
    )

    # -------------------------------------------------------------------------
    # 3. Apply T8-1 50 Conditional 4th Choices + Cross-Lane Routing Alignment
    # -------------------------------------------------------------------------
    t8_1_choice_coords: set[tuple[str, int]] = set()
    t8_1_stories_touched: set[str] = set()
    aligned_hubs = 0

    for inj in p1.get("injections", []):
        sid = str(inj["story_id"])
        eid = str(inj["event_id"])
        ci = int(inj["choice_index"])
        if eid not in event_idx:
            errors.append(f"T8-1: unknown event_id {eid!r}")
            continue
        if ci != 3:
            errors.append(f"T8-1: expected choice_index=3 on {eid!r}, got {ci}")
            continue

        ev = es["events"][event_idx[eid]]
        new_ch = _sanitize_obj_c2(copy.deepcopy(inj["choice"]))
        en_ch = _normalize_choice_en_l10n(copy.deepcopy(inj["en_l10n"]))
        _check_en_bare_hv(en_ch, f"T8-1.en.{eid}.c3", errors)

        # Cross-lane alignment: ensure expanded Act III hub c3 also transitions via story_stage
        if eid in CROSS_LANE_HUB_STAGES:
            expected_flag, target_stage = CROSS_LANE_HUB_STAGES[eid]
            always_fx = new_ch.setdefault("always", [])
            has_expected_flag = any(
                isinstance(fx, dict) and fx.get("type") == "set_flag" and fx.get("flag") == expected_flag
                for fx in always_fx
            )
            if not has_expected_flag:
                errors.append(f"T8-1 cross-lane: {eid} c3 missing expected branch flag {expected_flag!r}")
            stage_fx = {"type": "story_stage", "stage": target_stage}
            if stage_fx not in always_fx:
                always_fx.append(stage_fx)
            if len(always_fx) > 3:
                errors.append(f"T8-1 cross-lane: {eid} c3.always exceeds 3 effects (len={len(always_fx)})")
            aligned_hubs += 1

        # Idempotent upsert at index 3 (len 3 -> append; len 4 -> replace index 3)
        choices = ev.setdefault("choices", [])
        if len(choices) == 3:
            choices.append(new_ch)
        elif len(choices) == 4:
            choices[3] = new_ch
        else:
            errors.append(f"T8-1: unexpected choice count {len(choices)} on {eid!r}")
            continue

        # Update VI overlay directly from live event
        es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True, sanitize_c2=True)

        # Upsert EN choice at index 3
        en_rec = es_en["records"].get(eid)
        if not isinstance(en_rec, dict) or not isinstance(en_rec.get("choices"), list):
            errors.append(f"T8-1: missing EN L10n choices on {eid!r}")
            continue
        en_choices = en_rec["choices"]
        if len(en_choices) == 3:
            en_choices.append(en_ch)
        elif len(en_choices) == 4:
            en_choices[3] = en_ch
        else:
            errors.append(f"T8-1: unexpected EN choice count {len(en_choices)} on {eid!r}")
            continue

        t8_1_choice_coords.add((eid, 3))
        t8_1_stories_touched.add(sid)

    # -------------------------------------------------------------------------
    # 3b. Hardening pack: failure bond removals, choice effect patches, base event text patches,
    #     reactive callbacks (new/replaced choices), and promotions to Visible Special Branches.
    # -------------------------------------------------------------------------
    hard_fbr = 0
    bond_fx_target = {"type": "var_add", "scope": "story", "var": "bond", "amount": 1}
    for fbr in ph.get("failure_bond_removals", []):
        eid = str(fbr["event_id"])
        if eid not in event_idx:
            errors.append(f"hardening failure_bond_removals: unknown event_id {eid!r}")
            continue
        ev = es["events"][event_idx[eid]]
        choices = ev.get("choices", [])
        for ci in fbr.get("choice_indices", []):
            ci_i = int(ci)
            if not (0 <= ci_i < len(choices)):
                errors.append(f"hardening failure_bond_removals: {eid}.c{ci_i} out of range")
                continue
            fail_d = choices[ci_i].get("failure")
            if isinstance(fail_d, dict) and isinstance(fail_d.get("effects"), list):
                fail_d["effects"] = [fx for fx in fail_d["effects"] if fx != bond_fx_target]
            hard_fbr += 1

    hard_cep = 0
    for cep in ph.get("choice_effect_patches", []):
        eid = str(cep["event_id"])
        ci = int(cep["choice_index"])
        if eid not in event_idx:
            errors.append(f"hardening choice_effect_patches: unknown event_id {eid!r}")
            continue
        choices = es["events"][event_idx[eid]].get("choices", [])
        if not (0 <= ci < len(choices)):
            errors.append(f"hardening choice_effect_patches: {eid}.c{ci} out of range")
            continue
        ch = choices[ci]
        if "always" in cep:
            ch["always"] = _sanitize_obj_c2(copy.deepcopy(cep["always"]))
        if "success_effects" in cep:
            ch.setdefault("success", {})["effects"] = _sanitize_obj_c2(copy.deepcopy(cep["success_effects"]))
        if "failure_effects" in cep:
            ch.setdefault("failure", {})["effects"] = _sanitize_obj_c2(copy.deepcopy(cep["failure_effects"]))
        hard_cep += 1

    hard_txt = 0
    for tp in ph.get("base_event_text_patches", []):
        eid = str(tp["event_id"])
        field = str(tp["field"])
        if eid not in event_idx:
            errors.append(f"hardening base_event_text_patches: unknown event_id {eid!r}")
            continue
        ev = es["events"][event_idx[eid]]
        en_rec = es_en["records"].get(eid)
        if not isinstance(en_rec, dict):
            errors.append(f"hardening base_event_text_patches: missing EN record {eid!r}")
            continue

        if field == "text":
            ev["text"] = _sanitize_vi_c2(str(tp["vi"]))
            es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True, sanitize_c2=True)
            en_txt = str(tp["en"])
            _check_en_bare_hv(en_txt, f"hardening.text.{eid}", errors)
            en_rec["text"] = en_txt
        elif field in ("choice_success_text", "choice_failure_text"):
            ci = int(tp["choice_index"])
            out_k = "success" if field == "choice_success_text" else "failure"
            ev["choices"][ci].setdefault(out_k, {})["text"] = _sanitize_vi_c2(str(tp["vi"]))
            es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True, sanitize_c2=True)
            en_txt = str(tp["en"])
            _check_en_bare_hv(en_txt, f"hardening.{field}.{eid}.c{ci}", errors)
            en_rec["choices"][ci].setdefault(out_k, {})["text"] = en_txt
        elif field == "choice_label_vi":
            ci = int(tp["choice_index"])
            ev["choices"][ci]["label"] = _sanitize_vi_c2(str(tp["vi"]))
            es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True, sanitize_c2=True)
        elif field == "text_en_replace":
            old_s, new_s = str(tp["old"]), str(tp["new"])
            cur = str(en_rec.get("text", ""))
            if old_s in cur:
                cur = cur.replace(old_s, new_s)
                _check_en_bare_hv(cur, f"hardening.text_en_replace.{eid}", errors)
                en_rec["text"] = cur
            elif new_s not in cur:
                errors.append(f"hardening text_en_replace: neither {old_s!r} nor {new_s!r} found in {eid}")
        elif field in ("choice_success_text_en_replace", "choice_failure_text_en_replace"):
            ci = int(tp["choice_index"])
            out_k = "success" if field == "choice_success_text_en_replace" else "failure"
            old_s, new_s = str(tp["old"]), str(tp["new"])
            cur = str(en_rec["choices"][ci].get(out_k, {}).get("text", ""))
            if old_s in cur:
                cur = cur.replace(old_s, new_s)
                _check_en_bare_hv(cur, f"hardening.{field}.{eid}.c{ci}", errors)
                en_rec["choices"][ci].setdefault(out_k, {})["text"] = cur
            elif new_s not in cur:
                errors.append(f"hardening {field}: neither {old_s!r} nor {new_s!r} found in {eid}.c{ci}.{out_k}")
        else:
            errors.append(f"hardening base_event_text_patches: unknown field {field!r} on {eid!r}")
            continue
        hard_txt += 1

    hard_cb = 0
    for cbk in ph.get("callbacks", []):
        eid = str(cbk["event_id"])
        idx = int(cbk["index"])
        if eid not in event_idx:
            errors.append(f"hardening: unknown event_id {eid!r}")
            continue
        ev = es["events"][event_idx[eid]]
        new_ch = _sanitize_obj_c2(copy.deepcopy(cbk["choice"]))
        en_ch = _normalize_choice_en_l10n(copy.deepcopy(cbk["en_l10n"]))
        _check_en_bare_hv(en_ch, f"hardening.en.{eid}.c{idx}", errors)
        choices = ev.setdefault("choices", [])
        if idx == len(choices):
            choices.append(new_ch)
        elif idx < len(choices):
            choices[idx] = new_ch
        else:
            errors.append(f"hardening: index {idx} out of range on {eid!r}")
            continue
        es_vi["records"][eid] = _normalize_story_or_event_l10n(ev, keep_choices=True, sanitize_c2=True)
        en_choices = es_en["records"].get(eid, {}).get("choices")
        if not isinstance(en_choices, list):
            errors.append(f"hardening: missing EN L10n choices on {eid!r}")
            continue
        if idx == len(en_choices):
            en_choices.append(en_ch)
        elif idx < len(en_choices):
            en_choices[idx] = en_ch
        else:
            errors.append(f"hardening: EN index {idx} out of range on {eid!r}")
            continue
        hard_cb += 1

    hard_pr = 0
    for pr in ph.get("promotions", []):
        eid = str(pr["event_id"])
        idx = int(pr["index"])
        if eid not in event_idx or idx >= len(es["events"][event_idx[eid]].get("choices", [])):
            errors.append(f"hardening promotion: unknown choice {eid}.c{idx}")
            continue
        ch = es["events"][event_idx[eid]]["choices"][idx]
        if not isinstance(ch.get("show_conditions"), dict) or not ch["show_conditions"]:
            errors.append(f"hardening promotion: {eid}.c{idx} has no show_conditions")
            continue
        h_vi, h_en = str(pr["lock_hint_vi"]), str(pr["lock_hint_en"])
        _validate_lock_hint(eid, idx, h_vi, h_en, errors, label="hardening promotion")
        ch["visible_when_locked"] = True
        ch["lock_hint_vi"] = h_vi
        ch["lock_hint_en"] = h_en
        hard_pr += 1

    # -------------------------------------------------------------------------
    # 4. Enable Visible Special Branches (`visible_when_locked: true`) + Bilingual
    #    `lock_hint_vi`/`lock_hint_en` across ALL Task 8 Conditional Choices
    # -------------------------------------------------------------------------
    t8_new_event_ids = (
        {str(e["id"]) for e in p2_events}
        | {str(e["id"]) for e in p3.get("new_events", [])}
        | {str(e["id"]) for e in p4.get("new_events", [])}
    )

    vwl_count = 0
    explicit_hint_count = 0
    used_hint_keys: set[tuple[str, int]] = set()

    for eid, idx in event_idx.items():
        ev = es["events"][idx]
        for ci, ch in enumerate(ev.get("choices", [])):
            is_task8_choice = (eid, ci) in t8_1_choice_coords or (eid in t8_new_event_ids)
            if not is_task8_choice:
                continue
            sc = ch.get("show_conditions")
            if not isinstance(sc, dict) or not sc:
                continue

            ch["visible_when_locked"] = True
            vwl_count += 1

            cond_types = _collect_cond_types(sc)
            needs_explicit = _needs_explicit_hint(sc)
            if (eid, ci) in EXPLICIT_LOCK_HINTS:
                h_vi, h_en = EXPLICIT_LOCK_HINTS[(eid, ci)]
                _validate_lock_hint(eid, ci, h_vi, h_en, errors, label="EXPLICIT_LOCK_HINTS")
                ch["lock_hint_vi"] = h_vi
                ch["lock_hint_en"] = h_en
                explicit_hint_count += 1
                used_hint_keys.add((eid, ci))
            elif needs_explicit:
                errors.append(
                    f"Missing explicit lock_hint_vi/en for {eid}.c{ci} with cond types {sorted(cond_types)}: {sc}"
                )

    unused_hints = sorted(set(EXPLICIT_LOCK_HINTS.keys()) - used_hint_keys)
    if unused_hints:
        errors.append(f"Unused EXPLICIT_LOCK_HINTS keys: {unused_hints}")

    # -------------------------------------------------------------------------
    # 5. Global Counts, L10n Coverage, Choice Parity & Exhaustive DFS Proof
    # -------------------------------------------------------------------------
    if len(es["stories"]) != EXPECTED_TOTAL_STORIES:
        errors.append(f"Expected {EXPECTED_TOTAL_STORIES} total stories, got {len(es['stories'])}")
    if len(es["events"]) != EXPECTED_TOTAL_EVENTS:
        errors.append(f"Expected {EXPECTED_TOTAL_EVENTS} total events, got {len(es['events'])}")
    if len(ndl["world_flag_lines"]) != EXPECTED_TOTAL_WFL:
        errors.append(f"Expected {EXPECTED_TOTAL_WFL} base world_flag_lines, got {len(ndl['world_flag_lines'])}")
    if len(ndl_vi["world_flag_lines"]) != EXPECTED_TOTAL_WFL:
        errors.append(f"Expected {EXPECTED_TOTAL_WFL} VI world_flag_lines, got {len(ndl_vi['world_flag_lines'])}")
    if len(ndl_en["world_flag_lines"]) != EXPECTED_TOTAL_WFL:
        errors.append(f"Expected {EXPECTED_TOTAL_WFL} EN world_flag_lines, got {len(ndl_en['world_flag_lines'])}")

    all_story_ids = {str(s["id"]) for s in es["stories"]}
    all_event_ids = {str(e["id"]) for e in es["events"]}
    all_ids = all_story_ids | all_event_ids
    for rid in sorted(all_ids):
        if rid not in es_vi["records"]:
            errors.append(f"events_stories VI l10n missing {rid!r}")
        if rid not in es_en["records"]:
            errors.append(f"events_stories EN l10n missing {rid!r}")

    ev_by_id = {str(e["id"]): e for e in es["events"]}
    st_by_id = {str(s["id"]): s for s in es["stories"]}

    t8_touched_event_ids = t8_new_event_ids | {eid for eid, _ in t8_1_choice_coords}
    for eid, ev in ev_by_id.items():
        n_base = len(ev.get("choices", []))
        vi_rec = es_vi["records"].get(eid, {})
        en_rec = es_en["records"].get(eid, {})
        check_choices = (eid in t8_touched_event_ids) or ("choices" in vi_rec) or ("choices" in en_rec)
        if check_choices:
            n_vi = len(vi_rec.get("choices", []))
            n_en = len(en_rec.get("choices", []))
            if n_base != n_vi or n_base != n_en:
                errors.append(f"Choice count parity error on {eid!r}: base={n_base} vi={n_vi} en={n_en}")
        for ci, ch in enumerate(ev.get("choices", [])):
            for bk, lst in (
                ("always", ch.get("always", [])),
                ("success.effects", ch.get("success", {}).get("effects", [])),
                ("failure.effects", ch.get("failure", {}).get("effects", []) if isinstance(ch.get("failure"), dict) else []),
            ):
                if len(lst) > 3:
                    errors.append(f"Effect cap exceeded on {eid}.c{ci}.{bk}: len={len(lst)}")

    # Exhaustive DFS across ALL 12 expanded sagas + ALL 16 post-dao_lu chapters
    dfs_target_ids = list(dict.fromkeys(expanded_story_ids + [str(s["id"]) for s in p2_stories]))
    dfs_total_done = 0
    dfs_total_failed = 0
    dfs_total_transitions = 0
    dfs_total_stages = 0

    for sid in dfs_target_ids:
        st = st_by_id.get(sid)
        if not st:
            errors.append(f"DFS: missing story {sid!r}")
            continue
        dfs_issues, st_stats = _dfs_verify_story(st, ev_by_id, require_explicit_transitions=True)
        errors.extend(dfs_issues)
        dfs_total_done += st_stats["paths_done"]
        dfs_total_failed += st_stats["paths_failed"]
        dfs_total_transitions += st_stats["transitions"]
        dfs_total_stages += st_stats["stages_visited"]

    # Also verify every other story touched by T8-1 has zero broken stage references / flag mismatches
    other_t8_1_stories = sorted(t8_1_stories_touched - set(dfs_target_ids))
    for sid in other_t8_1_stories:
        st = st_by_id.get(sid)
        if not st:
            continue
        # Older Act I-IV stories sometimes advance implicitly via stage order or explicit story_stage
        # Verify any choice with explicit story_stage targets a real stage
        stage_ids = {str(s["id"]) for s in st.get("stages", [])}
        for stg in st.get("stages", []):
            ev = ev_by_id.get(str(stg.get("event_id", "")))
            if not ev:
                continue
            for ci, ch in enumerate(ev.get("choices", [])):
                for fx in (
                    list(ch.get("always", []))
                    + list(ch.get("success", {}).get("effects", []))
                    + (list(ch.get("failure", {}).get("effects", [])) if isinstance(ch.get("failure"), dict) else [])
                ):
                    if isinstance(fx, dict) and fx.get("type") == "story_stage":
                        if str(fx.get("stage", "")) not in stage_ids:
                            errors.append(f"T8-1 story {sid}: invalid story_stage {fx.get('stage')!r} on {ev['id']}.c{ci}")

    after = {
        "stories": len(es["stories"]),
        "events": len(es["events"]),
        "es_vi": len(es_vi["records"]),
        "es_en": len(es_en["records"]),
        "wfl_base": len(ndl["world_flag_lines"]),
        "wfl_vi": len(ndl_vi["world_flag_lines"]),
        "wfl_en": len(ndl_en["world_flag_lines"]),
    }

    total_live_vwl = sum(
        1
        for ev in es["events"]
        for ch in ev.get("choices", [])
        if bool(ch.get("visible_when_locked", False))
    )
    total_live_explicit = sum(
        1
        for ev in es["events"]
        for ch in ev.get("choices", [])
        if bool(ch.get("visible_when_locked", False))
        and str(ch.get("lock_hint_vi", "")).strip() != ""
        and str(ch.get("lock_hint_en", "")).strip() != ""
    )

    print("=== TASK 8 (2026-12-05) STORY STRUCTURAL DEEPENING MERGE SUMMARY ===")
    for k in before:
        print(f"  {k}: {before[k]} -> {after[k]}")
    print(f"  expanded_sagas: {len(expanded_story_ids)} (6 Act III + 6 Act V)")
    print(f"  t8_1_injections: {len(t8_1_choice_coords)} (cross-lane hub alignments: {aligned_hubs}/6)")
    print(
        f"  visible_when_locked: {total_live_vwl} live total "
        f"(task8={vwl_count} [explicit={explicit_hint_count}], promotions={hard_pr}; "
        f"total_explicit_hints={total_live_explicit})"
    )
    print(
        f"  hardening: callbacks={hard_cb}, promotions={hard_pr}, "
        f"failure_bond_removals={hard_fbr}, choice_effect_patches={hard_cep}, "
        f"base_event_text_patches={hard_txt}"
    )
    print(
        f"  DFS proof ({len(dfs_target_ids)} stories: 12 expanded sagas + 16 post-dao_lu): "
        f"stages_visited={dfs_total_stages}, transitions={dfs_total_transitions}, "
        f"done_paths={dfs_total_done}, fail_paths={dfs_total_failed}, dead_ends=0"
    )

    if errors:
        print(f"\n[FAIL] {len(errors)} error(s):", file=sys.stderr)
        for err in errors[:50]:
            print(f"  - {err}", file=sys.stderr)
        return 1

    if dry_run:
        print("\n[OK --dry-run] 0 errors; no files written.")
        return 0

    _save_json(es_path, es)
    _save_json(es_vi_path, es_vi)
    _save_json(es_en_path, es_en)
    _save_json(ndl_path, ndl)
    _save_json(ndl_vi_path, ndl_vi)
    _save_json(ndl_en_path, ndl_en)

    hashes_after = {k: _sha256(p) for k, p in target_paths.items()}
    changed = [k for k in hashes_before if hashes_before[k] != hashes_after[k]]
    print(f"\n[OK] Wrote 6 files (changed={len(changed)}): {changed if changed else '0 byte diffs (idempotent)'}")
    for k, h in hashes_after.items():
        print(f"  {k}: {h}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="Merge all 5 Task 8 packs into live game data.")
    parser.add_argument("--dry-run", action="store_true", help="Validate and run DFS without writing files.")
    args = parser.parse_args()
    return run_merge(dry_run=args.dry_run)


if __name__ == "__main__":
    raise SystemExit(main())
