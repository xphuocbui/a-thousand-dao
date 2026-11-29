"""Merge and audit creative visual briefs for missing arts and named_items.

Validates coverage, composition/pose diversity caps, zero stat/visual/digit leaks,
near-duplicate openings/4-grams, and (with --check-prompts) regenerated 1x1 prompts
and worker batches.

Usage (worktree root):
  python -I tools/asset-pipeline/google_sub/audit_creative_briefs.py
  python -I tools/asset-pipeline/google_sub/audit_creative_briefs.py --merge-scratch <scratch_dir>
  python -I tools/asset-pipeline/google_sub/audit_creative_briefs.py --check-prompts
"""
from __future__ import annotations

import argparse
import collections
import glob
import json
import os
from pathlib import Path
import re
import sys
from typing import Any

HERE = Path(__file__).resolve().parent
MANIFEST_DIR = HERE / "manifests"
CREATIVE_DIR = HERE / "creative_briefs"
PROMPTS_1X1_DIR = HERE / "prompts_1x1"
BATCHES_DIR = HERE / "batches"

ARTS_COMPOSITION_TYPES = {
    "vertical_plunge",
    "vertical_ascent",
    "horizontal_sweep",
    "radial_burst",
    "overhead_spiral",
    "converging_pincer",
    "grounded_low_angle",
    "close_up_gesture",
    "still_emblem",
    "curving_s_arc",
    "diagonal_up_right",
    "diagonal_up_left",
}

NAMED_POSE_TYPES = {
    "upright_vertical",
    "horizontal_profile",
    "gentle_tilt_right",
    "gentle_tilt_left",
    "front_emblematic",
    "top_down_lay",
    "foreshortened_dramatic",
    "paired_or_draped",
}

STAT_LEAK_RE = re.compile(
    r"\b(?:cooldown|debuffs?|buffs?|stacks?|pulses?|evade|damage|dampen(?:_taken)?|"
    r"pct|hp|seconds|triggers?|counts\s+as|outside\s+budget|art_fired|hit_landed|"
    r"modifiers?|percent|free_hit|clock)\b",
    re.I,
)

BANNED_STYLE_RE = re.compile(
    r"\b(?:diagonally|diagonal\s+crop|bottom-left|lower-left|bottom\s+left|lower\s+left|"
    r"three-quarter\s+view|three\s+quarter\s+view|pointing\s+down|point-down|point\s+down|"
    r"runes?|sigils?|glyphs?|calligraphy|watermarks?|cel-?shad(?:ed|ing)|anime|"
    r"line-?art|outlines?|borders?|frames?|text|letters?|numbers?)\b",
    re.I,
)

GENERIC_FILLER_RE = re.compile(
    r"(?:refined\s+(?:low|middle|high|peak|sacred|mortal)-grade\s+spirit\s+artifact|"
    r"refined\s+spirit\s+artifact|diagonal\s+crop|in\s+clean\s+three-quarter\s+view)",
    re.I,
)


def _words(s: str) -> list[str]:
    return re.findall(r"[a-z]+", s.lower())


def _four_grams(s: str) -> set[tuple[str, ...]]:
    w = _words(s)
    if len(w) < 4:
        return set()
    return {tuple(w[i : i + 4]) for i in range(len(w) - 3)}


def _load_manifest_items(fname: str) -> list[dict[str, Any]]:
    data = json.loads((MANIFEST_DIR / fname).read_text(encoding="utf-8"))
    return [item for batch in data.get("batches", []) for item in batch.get("items", [])]


def merge_scratch(scratch_dir: Path) -> None:
    """Merge authoring_out chunk files into creative_briefs JSON stores."""
    out_dir = scratch_dir / "authoring_out"
    CREATIVE_DIR.mkdir(parents=True, exist_ok=True)

    arts_merged: dict[str, dict[str, str]] = {}
    for p in sorted(out_dir.glob("arts_chunk_*.json")):
        chunk = json.loads(p.read_text(encoding="utf-8"))
        arts_merged.update(chunk)
    if arts_merged:
        target = CREATIVE_DIR / "arts_creative.json"
        target.write_text(json.dumps(arts_merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Merged {len(arts_merged)} arts briefs -> {target}")

    named_merged: dict[str, dict[str, str]] = {}
    for p in sorted(out_dir.glob("named_chunk_*.json")):
        chunk = json.loads(p.read_text(encoding="utf-8"))
        named_merged.update(chunk)
    if named_merged:
        target = CREATIVE_DIR / "named_items_creative.json"
        target.write_text(json.dumps(named_merged, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        print(f"Merged {len(named_merged)} named_items briefs -> {target}")


def audit_arts(briefs: dict[str, dict[str, str]], missing_items: list[dict[str, Any]]) -> list[str]:
    """Validate arts creative briefs coverage, enum distribution, leaks, and duplicates."""
    errs: list[str] = []
    missing_ids = [x["id"] for x in missing_items]
    by_id = {x["id"]: x for x in missing_items}

    absent = [iid for iid in missing_ids if iid not in briefs]
    if absent:
        errs.append(f"[arts] missing {len(absent)} IDs in arts_creative.json: {absent[:8]}")

    comp_counts: collections.Counter[str] = collections.Counter()
    hue_counts: dict[str, collections.Counter[str]] = collections.defaultdict(collections.Counter)
    open5: dict[tuple[str, ...], str] = {}
    all_fg: list[tuple[str, set[tuple[str, ...]]]] = []

    for iid in missing_ids:
        rec = briefs.get(iid)
        if not isinstance(rec, dict):
            continue
        for f in ("composition_type", "framing", "mood_lighting", "subject"):
            v = rec.get(f)
            if not isinstance(v, str) or not v.strip():
                errs.append(f"[arts:{iid}] missing/empty {f}")

        ct = str(rec.get("composition_type", ""))
        if ct not in ARTS_COMPOSITION_TYPES:
            errs.append(f"[arts:{iid}] invalid composition_type={ct!r}")
        else:
            comp_counts[ct] += 1
            hue_counts[str(by_id[iid].get("hue_key", ""))][ct] += 1

        subj = str(rec.get("subject", "")).strip()
        text = " ".join(str(rec.get(k, "")) for k in ("framing", "mood_lighting", "subject"))
        if re.search(r"\d", text):
            errs.append(f"[arts:{iid}] contains digit in creative fields")
        if m := STAT_LEAK_RE.search(text):
            errs.append(f"[arts:{iid}] mechanical leak {m.group(0)!r}")
        if m := BANNED_STYLE_RE.search(text):
            errs.append(f"[arts:{iid}] banned word {m.group(0)!r}")
        if m := GENERIC_FILLER_RE.search(text):
            errs.append(f"[arts:{iid}] generic filler {m.group(0)!r}")

        w = _words(subj)
        if len(w) >= 5:
            k5 = tuple(w[:5])
            if k5 in open5:
                errs.append(f"[arts:{iid}] duplicate 5-word opening {k5} with {open5[k5]}")
            else:
                open5[k5] = iid
        fg = _four_grams(subj)
        for prev_id, prev_fg in all_fg:
            u = len(fg | prev_fg)
            if u and (len(fg & prev_fg) / u) > 0.35:
                errs.append(f"[arts:{iid}] 4-gram Jaccard > 0.35 with {prev_id}")
        all_fg.append((iid, fg))

    n = len(missing_ids)
    if n:
        for ct, c in comp_counts.items():
            if c / n > 0.16:
                errs.append(f"[arts] composition_type {ct}={c}/{n} ({c/n:.1%}) exceeds 16% cap")
        if comp_counts["diagonal_up_right"] > 12:
            errs.append(f"[arts] diagonal_up_right={comp_counts['diagonal_up_right']} exceeds 12")
        if comp_counts["diagonal_up_left"] > 12:
            errs.append(f"[arts] diagonal_up_left={comp_counts['diagonal_up_left']} exceeds 12")
        for hk, cnts in hue_counts.items():
            hn = sum(cnts.values())
            if hn >= 15:
                if len(cnts) < 7:
                    errs.append(f"[arts:{hk}] only {len(cnts)} composition_types (need >=7)")
                for ct, c in cnts.items():
                    if c / hn > 0.22:
                        errs.append(f"[arts:{hk}] {ct}={c}/{hn} ({c/hn:.1%}) exceeds 22% hue cap")
    return errs


def audit_named_items(briefs: dict[str, dict[str, str]], missing_items: list[dict[str, Any]]) -> list[str]:
    """Validate named_items creative briefs coverage, pose diversity, leaks, and duplicates."""
    errs: list[str] = []
    missing_ids = [x["id"] for x in missing_items]
    by_id = {x["id"]: x for x in missing_items}

    absent = [iid for iid in missing_ids if iid not in briefs]
    if absent:
        errs.append(f"[named_items] missing {len(absent)} IDs in named_items_creative.json: {absent[:8]}")

    pose_counts: collections.Counter[str] = collections.Counter()
    base_counts: dict[str, collections.Counter[str]] = collections.defaultdict(collections.Counter)
    open5: dict[tuple[str, ...], str] = {}
    by_base_fg: dict[str, list[tuple[str, set[tuple[str, ...]]]]] = collections.defaultdict(list)

    for iid in missing_ids:
        rec = briefs.get(iid)
        if not isinstance(rec, dict):
            continue
        for f in ("pose_type", "pose_and_angle", "lighting", "subject"):
            v = rec.get(f)
            if not isinstance(v, str) or not v.strip():
                errs.append(f"[named_items:{iid}] missing/empty {f}")

        pt = str(rec.get("pose_type", ""))
        base = str(by_id[iid].get("base", ""))
        if pt not in NAMED_POSE_TYPES:
            errs.append(f"[named_items:{iid}] invalid pose_type={pt!r}")
        else:
            pose_counts[pt] += 1
            base_counts[base][pt] += 1

        subj = str(rec.get("subject", "")).strip()
        text = " ".join(str(rec.get(k, "")) for k in ("pose_and_angle", "lighting", "subject"))
        if re.search(r"\d", text):
            errs.append(f"[named_items:{iid}] contains digit in creative fields")
        if m := STAT_LEAK_RE.search(text):
            errs.append(f"[named_items:{iid}] mechanical leak {m.group(0)!r}")
        if m := BANNED_STYLE_RE.search(text):
            errs.append(f"[named_items:{iid}] banned word {m.group(0)!r}")
        if m := GENERIC_FILLER_RE.search(text):
            errs.append(f"[named_items:{iid}] generic filler {m.group(0)!r}")

        w = _words(subj)
        if len(w) >= 5:
            k5 = tuple(w[:5])
            if k5 in open5:
                errs.append(f"[named_items:{iid}] duplicate 5-word opening {k5} with {open5[k5]}")
            else:
                open5[k5] = iid
        fg = _four_grams(subj)
        for prev_id, prev_fg in by_base_fg[base]:
            u = len(fg | prev_fg)
            if u and (len(fg & prev_fg) / u) > 0.35:
                errs.append(f"[named_items:{iid}] 4-gram Jaccard > 0.35 with {prev_id} (base={base})")
        by_base_fg[base].append((iid, fg))

    n = len(missing_ids)
    if n:
        for pt, c in pose_counts.items():
            if c / n > 0.20:
                errs.append(f"[named_items] pose_type {pt}={c}/{n} ({c/n:.1%}) exceeds 20% cap")
        for base, cnts in base_counts.items():
            bn = sum(cnts.values())
            if bn >= 12:
                if len(cnts) < 5:
                    errs.append(f"[named_items:{base}] only {len(cnts)} pose_types (need >=5)")
                for pt, c in cnts.items():
                    if c / bn > 0.25:
                        errs.append(f"[named_items:{base}] {pt}={c}/{bn} ({c/bn:.1%}) exceeds 25% base cap")
    return errs


def audit_prompts_and_batches(
    arts_items: list[dict[str, Any]],
    named_items: list[dict[str, Any]],
) -> list[str]:
    """Verify regenerated prompts_1x1/*.md and batches/index.json."""
    errs: list[str] = []
    for cat, items in (("arts", arts_items), ("named_items", named_items)):
        for it in items:
            iid = str(it["id"])
            md_path = PROMPTS_1X1_DIR / cat / f"{iid}.md"
            if not md_path.exists():
                errs.append(f"[prompts:{cat}] missing {md_path}")
                continue
            txt = md_path.read_text(encoding="utf-8")
            if "## Prompt" not in txt:
                errs.append(f"[prompts:{cat}/{iid}] missing ## Prompt header")
                continue
            body = txt.split("## Prompt", 1)[1]
            wc = len(body.split())
            if not (95 <= wc <= 240):
                errs.append(f"[prompts:{cat}/{iid}] prompt word count {wc} outside 95..240")
            low = body.lower()
            if "diagonal crop" in low:
                errs.append(f"[prompts:{cat}/{iid}] contains banned 'diagonal crop'")
            if "in clean three-quarter view" in low:
                errs.append(f"[prompts:{cat}/{iid}] contains banned 'in clean three-quarter view'")

    idx = json.loads((BATCHES_DIR / "index.json").read_text(encoding="utf-8"))
    for cat in ("arts", "named_items"):
        for b in idx["categories"][cat]["batches"]:
            if b.get("style_refs"):
                errs.append(f"[index:{cat}] {b['batch_id']} has non-empty style_refs")
            bp = Path(b["json"])
            if not bp.is_absolute():
                bp = HERE.parents[2] / bp
            if not bp.exists():
                errs.append(f"[index:{cat}] missing batch json {bp}")
                continue
            bdata = json.loads(bp.read_text(encoding="utf-8"))
            if bdata.get("style_refs") or any(it.get("style_refs") for it in bdata.get("items", [])):
                errs.append(f"[batch:{bp.name}] has non-empty style_refs")
    return errs


def main() -> int:
    """CLI entrypoint for merging and validating creative briefs."""
    ap = argparse.ArgumentParser(description="Audit bespoke creative briefs for arts and named_items.")
    ap.add_argument("--merge-scratch", type=Path, help="Merge authoring_out/*.json from scratch dir first.")
    ap.add_argument("--check-prompts", action="store_true", help="Also verify prompts_1x1/ and batches/index.json.")
    args = ap.parse_args()

    if args.merge_scratch:
        merge_scratch(args.merge_scratch)

    arts_missing = _load_manifest_items("arts_missing.json")
    named_missing = _load_manifest_items("named_items_missing.json")

    arts_briefs = json.loads((CREATIVE_DIR / "arts_creative.json").read_text(encoding="utf-8"))
    named_briefs = json.loads((CREATIVE_DIR / "named_items_creative.json").read_text(encoding="utf-8"))

    errs = audit_arts(arts_briefs, arts_missing) + audit_named_items(named_briefs, named_missing)
    if args.check_prompts:
        errs.extend(audit_prompts_and_batches(arts_missing, named_missing))

    if errs:
        print(f"AUDIT FAILED: {len(errs)} violation(s)")
        for e in errs[:60]:
            print(" -", e)
        return 1

    print(
        f"AUDIT PASSED: 0 violations (arts={len(arts_missing)}/{len(arts_briefs)}, "
        f"named_items={len(named_missing)}/{len(named_briefs)}"
        + (", prompts_checked=True" if args.check_prompts else "")
        + ")"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
