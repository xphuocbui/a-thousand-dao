#!/usr/bin/env python3
"""Export a strict, deterministic summary of all assets/data/**/*.json files.

Walks every JSON file under <oracle_root>/assets/data/ (active top-level,
l10n/, and archive/), enforces a strict duplicate-key JSON parser, records
per-file SHA-256 hashes, record counts, sorted registry ID sets (compactly
bounded for large registries), and exact w_meta version anchors.

Usage:
    python -I v2/tools/export_data_summary.py --oracle-root ../my-game-oracle
    python -I v2/tools/export_data_summary.py --oracle-root ../my-game-oracle --out path.json
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_OUT = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "fixtures" / "data_summary.json"

ASSETS_DATA_HASH_ALGO = "sha256 over sorted '<rel_posix> <UPPER_FILE_SHA256>\\n' UTF-8 lines"
INLINE_ID_CAP = 1500
META_SKIP_KEYS = frozenset({"_doc", "_meta", "_comment", "schema_version"})
W_META_SPECS: dict[str, tuple[str, ...]] = {
    "world_continent.json": ("map_version", "schema_version"),
    "provinces.json": ("provinces_version", "schema_version"),
    "world_history.json": ("world_data_version", "data_version", "schema_version"),
}


class DuplicateKeyError(ValueError):
    """Raised when a JSON object contains duplicate keys."""


def sha256_bytes(data: bytes) -> str:
    """Return uppercase hex SHA-256 digest of raw bytes."""
    return hashlib.sha256(data).hexdigest().upper()


def sha256_strings(items: list[str]) -> str:
    """Return uppercase hex SHA-256 digest over newline-joined UTF-8 strings."""
    payload = "\n".join(items).encode("utf-8")
    return sha256_bytes(payload)


def load_json_strict(path: Path, rel_label: str) -> Any:
    """Parse JSON file failing immediately on any duplicate key at any depth."""

    def _reject_duplicates(pairs: list[tuple[str, Any]]) -> dict[str, Any]:
        obj: dict[str, Any] = {}
        for key, value in pairs:
            if key in obj:
                raise DuplicateKeyError(f"Duplicate JSON key {key!r} in {rel_label}")
            obj[key] = value
        return obj

    raw_text = path.read_bytes().decode("utf-8")
    return json.loads(raw_text, object_pairs_hook=_reject_duplicates)


def classify_category(rel_posix: str) -> str:
    """Classify assets/data relative POSIX path into active, l10n, or archive."""
    if "/" not in rel_posix:
        return "active"
    return rel_posix.split("/", 1)[0]


def aggregate_assets_data_sha256(file_hashes: list[tuple[str, str]]) -> str:
    """Compute canonical aggregate SHA-256 across sorted (rel_posix, UPPER_SHA256) pairs."""
    lines = [f"{rel} {digest}\n" for rel, digest in sorted(file_hashes, key=lambda pair: pair[0])]
    return sha256_bytes("".join(lines).encode("utf-8"))


def _compact_id_set(ids: list[str], inline_cap: int = INLINE_ID_CAP) -> dict[str, Any]:
    sorted_ids = sorted(ids)
    unique_ids = sorted(set(sorted_ids))
    entry: dict[str, Any] = {
        "count": len(sorted_ids),
        "unique_count": len(unique_ids),
        "ids_sha256": sha256_strings(sorted_ids),
    }
    if unique_ids:
        entry["min_id"] = unique_ids[0]
        entry["max_id"] = unique_ids[-1]
    if len(unique_ids) != len(sorted_ids):
        entry["has_duplicate_ids"] = True
    if len(sorted_ids) <= inline_cap:
        entry["ids"] = sorted_ids
    else:
        entry["omitted_inline"] = True
    return entry


def _extract_registries(doc: Any, category: str) -> dict[str, dict[str, Any]]:
    """Extract sorted ID sets for registry collections in active/archive JSON files."""
    if category == "l10n":
        return {}
    registries: dict[str, dict[str, Any]] = {}
    if isinstance(doc, list):
        if doc and all(isinstance(row, dict) and "id" in row for row in doc):
            ids = [str(row["id"]) for row in doc]
            registries["$root"] = {"kind": "list_of_id_dicts", **_compact_id_set(ids)}
        return registries
    if not isinstance(doc, dict):
        return registries

    for key in sorted(doc.keys()):
        if key in META_SKIP_KEYS:
            continue
        val = doc[key]
        if isinstance(val, list) and val and isinstance(val[0], dict) and "id" in val[0]:
            if all(isinstance(row, dict) and "id" in row for row in val):
                ids = [str(row["id"]) for row in val]
                registries[key] = {"kind": "list_of_id_dicts", **_compact_id_set(ids)}
        elif isinstance(val, dict) and val:
            if all(isinstance(sub, dict) for sub in val.values()):
                ids = [str(k) for k in val.keys()]
                registries[key] = {"kind": "dict_of_dicts", **_compact_id_set(ids)}
    return registries


def _extract_version_fields(doc: Any) -> dict[str, Any]:
    if not isinstance(doc, dict):
        return {}
    out: dict[str, Any] = {}
    for key in sorted(doc.keys()):
        val = doc[key]
        if (key.endswith("_version") or key.endswith("_sha256")) and isinstance(
            val, (str, int, float, bool)
        ):
            out[key] = val
    return out


def build_data_summary(oracle_root: Path) -> dict[str, Any]:
    """Scan all assets/data/**/*.json under oracle_root and build data_summary payload."""
    data_dir = oracle_root / "assets" / "data"
    if not data_dir.is_dir():
        raise FileNotFoundError(f"Missing assets/data directory: {data_dir}")

    json_paths = sorted(
        (p for p in data_dir.rglob("*.json") if p.is_file()),
        key=lambda p: p.relative_to(data_dir).as_posix(),
    )

    files_out: list[dict[str, Any]] = []
    file_hashes: list[tuple[str, str]] = []
    by_category: dict[str, int] = {}
    w_meta: dict[str, dict[str, Any]] = {}
    total_bytes = 0

    for path in json_paths:
        rel = path.relative_to(data_dir).as_posix()
        raw_bytes = path.read_bytes()
        digest = sha256_bytes(raw_bytes)
        file_hashes.append((rel, digest))
        total_bytes += len(raw_bytes)

        doc = load_json_strict(path, rel)
        category = classify_category(rel)
        by_category[category] = by_category.get(category, 0) + 1

        if isinstance(doc, dict):
            root_type = "dict"
            top_keys = sorted(str(k) for k in doc.keys())
            record_count = len(doc)
        elif isinstance(doc, list):
            root_type = "list"
            top_keys = []
            record_count = len(doc)
        else:
            root_type = type(doc).__name__
            top_keys = []
            record_count = 1

        entry: dict[str, Any] = {
            "path": rel,
            "category": category,
            "size_bytes": len(raw_bytes),
            "sha256": digest,
            "root_type": root_type,
            "record_count": record_count,
            "top_level_keys": top_keys,
        }
        if category == "l10n" and isinstance(doc, dict):
            entry["keys_sha256"] = sha256_strings(top_keys)
        version_fields = _extract_version_fields(doc)
        if version_fields:
            entry["version_fields"] = version_fields
        registries = _extract_registries(doc, category)
        if registries:
            entry["registries"] = registries

        if rel in W_META_SPECS:
            if not isinstance(doc, dict):
                raise ValueError(f"Expected JSON object for w_meta anchor {rel}")
            anchor: dict[str, Any] = {}
            for field in W_META_SPECS[rel]:
                if field not in doc:
                    raise KeyError(f"Missing w_meta field {field!r} in {rel}")
                anchor[field] = doc[field]
            w_meta[rel] = anchor

        files_out.append(entry)

    missing_anchors = sorted(set(W_META_SPECS.keys()) - set(w_meta.keys()))
    if missing_anchors:
        raise FileNotFoundError(f"Missing w_meta anchor file(s): {', '.join(missing_anchors)}")

    agg_sha = aggregate_assets_data_sha256(file_hashes)
    return {
        "schema_version": 1,
        "source": "assets/data/**/*.json",
        "assets_data_sha256_algorithm": ASSETS_DATA_HASH_ALGO,
        "assets_data_sha256": agg_sha,
        "total_files": len(files_out),
        "total_bytes": total_bytes,
        "by_category": dict(sorted(by_category.items())),
        "duplicate_key_errors": 0,
        "inline_id_cap": INLINE_ID_CAP,
        "w_meta": dict(sorted(w_meta.items())),
        "files": files_out,
    }


def write_json_lf(path: Path, payload: Any) -> None:
    """Write deterministic UTF-8 LF JSON file."""
    path.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2, ensure_ascii=False) + "\n"
    path.write_text(text, encoding="utf-8", newline="\n")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Export strict assets/data JSON summary.")
    parser.add_argument(
        "--oracle-root",
        type=Path,
        default=DEFAULT_ORACLE_ROOT,
        help="Path to pinned read-only my-game-oracle worktree.",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=DEFAULT_OUT,
        help="Output JSON path (default: v2/tests/sim-oracle-tests/fixtures/data_summary.json).",
    )
    args = parser.parse_args(argv)

    oracle_root = args.oracle_root.resolve()
    summary = build_data_summary(oracle_root)
    write_json_lf(args.out.resolve(), summary)
    cats = ", ".join(f"{k}={v}" for k, v in summary["by_category"].items())
    out_bytes = args.out.resolve().stat().st_size
    print(
        f"Wrote {args.out}: files={summary['total_files']} ({cats}), "
        f"dup_errors=0, agg_sha256={summary['assets_data_sha256']}, size={out_bytes}B"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
