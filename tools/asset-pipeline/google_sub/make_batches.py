"""Group remaining uninstalled prompts_1x1/ items into balanced 8-10 item worker batches.

Reads manifests under tools/asset-pipeline/google_sub/manifests/ and verifies each item's
prompts_1x1/<category>/<stem>.md exists and its target asset is NOT yet installed on disk.
Emits:
  - tools/asset-pipeline/google_sub/batches/<category>_bNN.json
  - tools/asset-pipeline/google_sub/batches/<category>_bNN.md
  - tools/asset-pipeline/google_sub/batches/index.json

Usage (repo root):
  python -I tools/asset-pipeline/google_sub/make_batches.py
  python -I tools/asset-pipeline/google_sub/make_batches.py --categories traits,sects --target-size 9
"""
from __future__ import annotations

import argparse
import json
import os
import re
import sys
from typing import Any

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
MANIFEST_DIR = os.path.join(HERE, "manifests")
PROMPTS_1X1_DIR = os.path.join(HERE, "prompts_1x1")
BATCHES_DIR = os.path.join(HERE, "batches")

CATEGORIES = ("traits", "sects", "ui", "effects", "techniques", "arts", "named_items")

# Hand-authored rework batches that live alongside missing-asset batches and must never be wiped
# or folded into batches/index.json's missing-asset totals.
PRESERVED_BATCH_PREFIXES = ("buffs_debuffs_",)

MANIFEST_FILE_FOR_CAT = {
    "traits": "traits_missing.json",
    "sects": "sects_missing.json",
    "ui": "ui_missing.json",
    "effects": "ui_missing.json",
    "techniques": "techniques_missing.json",
    "arts": "arts_missing.json",
    "named_items": "named_items_missing.json",
}


def load_json(path: str) -> Any:
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_json(path: str, data: Any) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")


def _extract_refs_and_image_name(md_path: str) -> tuple[str, list[str]]:
    text = open(md_path, encoding="utf-8").read()
    m_name = re.search(r"-\s*\*\*image_name\*\*:\s*`([^`]+)`", text)
    image_name = m_name.group(1).strip() if m_name else os.path.splitext(os.path.basename(md_path))[0]

    refs: list[str] = []
    in_refs = False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith("## "):
            in_refs = "reference" in s.lower()
            continue
        if in_refs and s.startswith("- "):
            m = re.search(r"`([^`]+)`", s)
            if m:
                refs.append(m.group(1).strip())
    return image_name, refs[:3]


def _balanced_chunks(items: list[dict[str, Any]], target_size: int = 9, min_size: int = 8, max_size: int = 10) -> list[list[dict[str, Any]]]:
    n = len(items)
    if n == 0:
        return []
    if n <= max_size:
        return [items]

    # Pick batch count closest to target_size where every batch falls in [min_size, max_size] if possible
    best_k = max(1, round(n / target_size))
    valid_ks: list[int] = []
    for k in range(max(1, n // max_size), (n // min_size) + 2):
        if k <= 0:
            continue
        lo = n // k
        hi = lo + (1 if n % k else 0)
        if min_size <= lo and hi <= max_size:
            valid_ks.append(k)
    if valid_ks:
        best_k = min(valid_ks, key=lambda k: (abs((n / k) - target_size), k))

    base = n // best_k
    rem = n % best_k
    out: list[list[dict[str, Any]]] = []
    idx = 0
    for i in range(best_k):
        sz = base + (1 if i < rem else 0)
        out.append(items[idx : idx + sz])
        idx += sz
    return out


def _stem_for_item(category: str, item: dict[str, Any]) -> str:
    if category == "effects":
        key = str(item.get("key", ""))
        return key[len("effect_"):] if key.startswith("effect_") else key
    return str(item.get("id", item.get("key", "")))


def _collect_pending_items(category: str) -> list[dict[str, Any]]:
    mf = os.path.join(MANIFEST_DIR, MANIFEST_FILE_FOR_CAT[category])
    if not os.path.exists(mf):
        return []
    data = load_json(mf)
    pending: list[dict[str, Any]] = []
    seen: set[str] = set()

    for b in data.get("batches", []):
        sub = b.get("sub_category", b.get("category", category))
        if category in ("ui", "effects") and sub != category:
            continue
        for it in b.get("items", []):
            target = str(it.get("target", "")).replace("\\", "/")
            if target and os.path.exists(os.path.join(ROOT, target)):
                continue
            stem = _stem_for_item(category, it)
            if not stem or stem in seen:
                continue
            md_abs = os.path.normpath(os.path.join(PROMPTS_1X1_DIR, category, f"{stem}.md"))
            if not os.path.exists(md_abs):
                continue
            seen.add(stem)
            image_name, style_refs = _extract_refs_and_image_name(md_abs)
            entry: dict[str, Any] = {
                "id": str(it.get("id", stem)),
                "stem": stem,
                "image_name": image_name,
                "name": str(it.get("name", stem)),
                "prompt_file": f"tools/asset-pipeline/google_sub/prompts_1x1/{category}/{stem}.md",
                "prompt_file_abs": md_abs,
                "target": target,
                "style_refs": style_refs,
            }
            if category == "traits":
                entry["group"] = str(it.get("group", ""))
                entry["polarity"] = str(it.get("polarity", ""))
            elif category == "sects":
                entry["kind"] = str(it.get("kind", ""))
                entry["sect_name"] = str(it.get("sect_name", ""))
                entry["source_painting"] = str(it.get("painting", "")).replace("\\", "/")
            elif category == "arts":
                entry["hue_key"] = str(it.get("hue_key", ""))
                entry["target_256"] = str(it.get("target_256", "")).replace("\\", "/")
            elif category == "techniques":
                entry["element_group"] = str(b.get("element_group", ""))
                entry["tech_kind"] = str(it.get("tech_kind", ""))
                tier = int(it.get("tier", 0))
                entry["tier"] = tier
                entry["tier_name"] = str(it.get("tier_name", ""))
                entry["rarity"] = int(it.get("rarity", max(1, min(6, tier + 2))))
                entry["rarity_name"] = str(it.get("rarity_name", ""))
            elif category == "named_items":
                entry["family"] = str(it.get("family", ""))
                entry["base"] = str(it.get("base", ""))
                grade = int(it.get("grade", 0))
                entry["grade"] = grade
                entry["grade_name"] = str(it.get("grade_name", ""))
                entry["rarity"] = int(it.get("rarity", max(1, min(6, grade + 1))))
                entry["rarity_name"] = str(it.get("rarity_name", ""))
                entry["unique"] = bool(it.get("unique", False))
            elif category == "effects":
                entry["key"] = str(it.get("key", ""))
                entry["hue_key"] = str(it.get("hue_key", ""))
            pending.append(entry)
    return pending


def _render_batch_md(batch_doc: dict[str, Any]) -> str:
    bid = batch_doc["batch_id"]
    cat = batch_doc["category"]
    items = batch_doc["items"]
    has_refs = any(it.get("style_refs") for it in items)
    mode_line = (
        "- **Mode**: Generate **1-by-1 full-res (1024x1024)** per item using its brief file below (`ImagePaths` capped at <= 3 style_refs)."
        if has_refs else
        "- **Mode**: Generate **1-by-1 full-res (1024x1024)** per item using its brief file below — **pure text-to-image (0 reference images; do NOT pass `ImagePaths`)**."
    )
    lines = [
        f"# Worker Batch · `{bid}` ({cat} · {len(items)} items)",
        "",
        f"- **Batch JSON**: `tools/asset-pipeline/google_sub/batches/{bid}.json`",
        f"- **Category**: `{cat}` ({batch_doc['batch_index']}/{batch_doc['batch_total']})",
        mode_line,
        "- **Quota policy (strict 1 call per item)**: Make **at most ONE `generate_image` call per item** — **ZERO self-retries or aesthetic regenerations** (any rare visual defect is caught during QC sheet review instead). Stop immediately on multi-minute HTTP 429.",
        f"- **Install command**: `python -I tools/asset-pipeline/google_sub/slice_install.py --batch-map <output_map.json> --category {cat}`",
    ]
    if cat in ("named_items", "techniques"):
        lines.append(
            "- **Rarity visual power hierarchy**: Strictly follow each brief's **Rarity & Visual Power** rank "
            "(R2 `Hạ` modest/restrained with faint energy only -> R3 `Trung` clean sect craft -> "
            "R4 `Thượng` masterwork gold/jade filigree & strong surging energy -> "
            "R5 `Cực` supreme apex cresting & overwhelming blazing vortex) so rarer items look unmistakably "
            "more powerful than lower rarities. Keep art borderless (`NO rarity borders`)."
        )
    if cat in ("traits", "ui"):
        lines.append(
            "- **Zero corner retries**: Outer corner pixels outside the circular medallion rim are cropped and circularly masked automatically (both near-black and near-white corners) — **NEVER spend retries fixing outer corner color**."
        )
    lines.extend([
        "",
        "## Items",
    ])
    for idx, it in enumerate(items, start=1):
        extra = ""
        if cat == "traits":
            extra = f" [{it.get('group', '')}/{it.get('polarity', '')}]"
        elif cat == "sects":
            extra = f" [{it.get('kind', '')} · {it.get('sect_name', '')}] (painting: `{it.get('source_painting', '')}`)"
        elif cat == "effects":
            extra = f" [{it.get('key', '')}]"
        elif cat == "techniques":
            rar = it.get("rarity", "")
            rname = it.get("rarity_name", "")
            tname = it.get("tier_name", "")
            if rar and rname:
                extra = f" [R{rar}/6 {rname} · {tname}]"
        elif cat == "named_items":
            rar = it.get("rarity", "")
            rname = it.get("rarity_name", "")
            gr = it.get("grade", "")
            if rar and rname:
                extra = f" [R{rar}/6 {rname} · grade {gr}]"
        lines.append(
            f"{idx}. **`{it['id']}`** (`{it['image_name']}` — {it['name']}){extra}\n"
            f"   - Brief: `{it['prompt_file_abs']}`\n"
            f"   - Target: `{it['target']}`"
        )
    lines.append("")
    return "\n".join(lines)


def _clean_stale_category_batches(category: str, kept_files: set[str]) -> None:
    if not os.path.isdir(BATCHES_DIR):
        return
    prefix = f"{category}_b"
    for fname in os.listdir(BATCHES_DIR):
        if any(fname.startswith(p) for p in PRESERVED_BATCH_PREFIXES):
            continue
        if fname.startswith(prefix) and (fname.endswith(".json") or fname.endswith(".md")):
            if fname not in kept_files:
                os.remove(os.path.join(BATCHES_DIR, fname))


def generate_batches(
    categories: list[str] | None = None,
    target_size: int = 9,
    min_size: int = 8,
    max_size: int = 10,
    verbose_categories: tuple[str, ...] = ("traits", "sects"),
) -> dict[str, Any]:
    os.makedirs(BATCHES_DIR, exist_ok=True)
    cats = list(categories) if categories else list(CATEGORIES)

    index_path = os.path.join(BATCHES_DIR, "index.json")
    index_data: dict[str, Any] = load_json(index_path) if os.path.exists(index_path) else {"categories": {}}
    cat_index: dict[str, Any] = index_data.setdefault("categories", {})

    for cat in cats:
        pending = _collect_pending_items(cat)
        chunks = _balanced_chunks(pending, target_size=target_size, min_size=min_size, max_size=max_size)
        kept: set[str] = set()
        batch_summaries: list[dict[str, Any]] = []

        for bi, grp in enumerate(chunks, start=1):
            bid = f"{cat}_b{bi:02d}"
            json_name = f"{bid}.json"
            md_name = f"{bid}.md"
            kept.add(json_name)
            kept.add(md_name)

            doc = {
                "schema_version": 1,
                "batch_id": bid,
                "category": cat,
                "batch_index": bi,
                "batch_total": len(chunks),
                "count": len(grp),
                "ids": [it["id"] for it in grp],
                "items": grp,
            }
            write_json(os.path.join(BATCHES_DIR, json_name), doc)
            with open(os.path.join(BATCHES_DIR, md_name), "w", encoding="utf-8") as f:
                f.write(_render_batch_md(doc))

            batch_summaries.append({
                "batch_id": bid,
                "json": f"tools/asset-pipeline/google_sub/batches/{json_name}",
                "md": f"tools/asset-pipeline/google_sub/batches/{md_name}",
                "count": len(grp),
                "ids": doc["ids"],
            })

        _clean_stale_category_batches(cat, kept)
        cat_index[cat] = {
            "remaining_items": len(pending),
            "batch_count": len(chunks),
            "batches": batch_summaries,
        }

    index_data["total_remaining_items"] = sum(v.get("remaining_items", 0) for v in cat_index.values())
    index_data["total_batches"] = sum(v.get("batch_count", 0) for v in cat_index.values())
    write_json(index_path, index_data)

    print("=== Generated 1x1 Worker Batches (batches/) ===")
    for cat in cats:
        info = cat_index[cat]
        print(f"  {cat:12s}: {info['remaining_items']:4d} items -> {info['batch_count']:2d} batches")
        if cat in verbose_categories:
            for bs in info["batches"]:
                print(f"    - {bs['json']} ({bs['count']}): {', '.join(bs['ids'])}")
    print(
        f"  TOTAL       : {index_data['total_remaining_items']:4d} items -> "
        f"{index_data['total_batches']:3d} batches (index: tools/asset-pipeline/google_sub/batches/index.json)"
    )
    return index_data


def main() -> int:
    ap = argparse.ArgumentParser(description="Group remaining prompts_1x1/ files into 8-10 item worker batches.")
    ap.add_argument("--categories", help="Comma-separated subset of categories (default: all).")
    ap.add_argument("--target-size", type=int, default=9, help="Target items per batch (default: 9).")
    ap.add_argument("--min-size", type=int, default=8, help="Min items per batch when total >= max (default: 8).")
    ap.add_argument("--max-size", type=int, default=10, help="Max items per batch (default: 10).")
    ap.add_argument("--verbose-all", action="store_true", help="Print every batch file and id list for all categories.")
    args = ap.parse_args()

    cats = [c.strip() for c in args.categories.split(",") if c.strip()] if args.categories else None
    verbose_cats = tuple(cats or CATEGORIES) if args.verbose_all else ("traits", "sects")
    generate_batches(
        categories=cats,
        target_size=args.target_size,
        min_size=args.min_size,
        max_size=args.max_size,
        verbose_categories=verbose_cats,
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
