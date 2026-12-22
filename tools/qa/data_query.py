#!/usr/bin/env python3
"""Fast, pure-stdlib CLI for querying large `assets/data/*.json` files and shard directories.

Avoids reading multi-megabyte JSON files into agent context. Supports both monolithic
JSON files today and future `_shard_manifest.json` shard directories per
`docs/data-sharding-plan.md` (`_meta.json` + ordered `shards[]` with `concat_list`,
`merge_dict`, and `scalar`/`meta` merge strategies).

Usage:
  python -I tools/qa/data_query.py list [--dir assets/data] [--filter <substr>] [--limit N] [--json]
  python -I tools/qa/data_query.py summary <target> [--json]
  python -I tools/qa/data_query.py keys <target> [--collection <path>] [--filter <substr>] [--limit N] [--offset N] [--json]
  python -I tools/qa/data_query.py get <target> <id> [<id2> ...] [--collection <path>] [--fields f1,f2,...] [--max-chars N] [--json]
  python -I tools/qa/data_query.py find <target> [--collection <path>] [--where field=val ...] [--contains field=substr ...] [--has field ...] [--text <substr>] [--fields f1,f2,...] [--full] [--max-chars N] [--count-only] [--limit N] [--json]
"""

from __future__ import annotations

import argparse
import difflib
import json
import os
from pathlib import Path
import re
import sys
import time
from typing import Any

MANIFEST_FILENAME = "_shard_manifest.json"
META_FILENAME = "_meta.json"
DATA_REL_DIR = "assets/data"
ID_FIELD_CANDIDATES: tuple[str, ...] = ("id", "key", "name", "slug", "code", "uid")
_WHERE_OP_RE = re.compile(r"^\s*([A-Za-z0-9_.\-]+)\s*(!=|>=|<=|=|>|<)\s*(.*)\s*$")
_CONTAINS_RE = re.compile(r"^\s*([A-Za-z0-9_.\-]+)\s*=\s*(.*)\s*$")
_DEFAULT_LIST_LIMIT = 40
_DEFAULT_KEYS_LIMIT = 50
_DEFAULT_GET_MAX_CHARS = 20000
_DEFAULT_FULL_MAX_CHARS = 20000
_COMPACT_MAX_LINE = 120
_MISSING = object()


class DataQueryError(Exception):
    """Structured user-facing error raised by data_query operations."""

    def __init__(self, message: str, *, suggestions: list[str] | None = None, details: dict[str, Any] | None = None) -> None:
        super().__init__(message)
        self.message = message
        self.suggestions = suggestions or []
        self.details = details or {}


def _reconfigure_stdio() -> None:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(encoding="utf-8", errors="replace")
            except (OSError, ValueError):
                pass


def default_repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def _rel_posix(path: Path, root: Path) -> str:
    try:
        return path.resolve().relative_to(root.resolve()).as_posix()
    except ValueError:
        return path.as_posix()


def _normalize_target_str(target: str) -> str:
    text = target.strip().replace("\\", "/")
    if text.startswith("res://"):
        text = text[len("res://") :]
    return text.rstrip("/")


def _collect_data_entries(root: Path, scan_dir: Path) -> list[dict[str, Any]]:
    """List JSON files and sharded data dirs under `scan_dir`, sorted by size descending."""
    if not scan_dir.exists():
        raise DataQueryError(f"Directory not found: {_rel_posix(scan_dir, root)}")

    entries: list[dict[str, Any]] = []
    for dirpath, dirnames, filenames in os.walk(scan_dir):
        current = Path(dirpath)
        dirnames.sort()
        filenames.sort()

        if MANIFEST_FILENAME in filenames:
            total_bytes, shard_count = _shard_dir_stats(current)
            entries.append(
                {
                    "path": _rel_posix(current, root),
                    "stem": current.name,
                    "type": "sharded",
                    "shard_count": shard_count,
                    "size_bytes": total_bytes,
                    "size_kb": round(total_bytes / 1024.0, 1),
                }
            )
            dirnames[:] = []
            continue

        for fname in filenames:
            if not fname.endswith(".json"):
                continue
            fpath = current / fname
            try:
                size_bytes = fpath.stat().st_size
            except OSError:
                continue
            entries.append(
                {
                    "path": _rel_posix(fpath, root),
                    "stem": fpath.stem,
                    "type": "file",
                    "shard_count": 0,
                    "size_bytes": size_bytes,
                    "size_kb": round(size_bytes / 1024.0, 1),
                }
            )

    entries.sort(key=lambda e: (-e["size_bytes"], e["path"]))
    return entries


def _shard_dir_stats(shard_dir: Path) -> tuple[int, int]:
    manifest_path = shard_dir / MANIFEST_FILENAME
    total_bytes = 0
    shard_count = 0
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        if not isinstance(manifest, dict) or not isinstance(manifest.get("shards"), list):
            raise ValueError("Invalid shard manifest")
        shards = manifest["shards"]
        total_bytes += manifest_path.stat().st_size
        shard_count = len(shards)
        meta_path = shard_dir / META_FILENAME
        if meta_path.is_file():
            total_bytes += meta_path.stat().st_size
        for rel in shards:
            sp = shard_dir / str(rel)
            if sp.is_file():
                total_bytes += sp.stat().st_size
    except (OSError, json.JSONDecodeError, TypeError, ValueError, AttributeError):
        total_bytes = 0
        shard_count = 0
        for p in shard_dir.iterdir():
            if p.is_file() and p.suffix == ".json":
                try:
                    total_bytes += p.stat().st_size
                except OSError:
                    pass
    return total_bytes, shard_count


def _suggest_targets(root: Path, query: str) -> list[str]:
    data_dir = root / DATA_REL_DIR
    if not data_dir.is_dir():
        return []
    candidates: list[str] = []
    try:
        entries = _collect_data_entries(root, data_dir)
    except DataQueryError:
        return []
    stem_map: dict[str, str] = {}
    for entry in entries:
        stem_map.setdefault(entry["stem"], entry["path"])
        candidates.append(entry["stem"])
    close = difflib.get_close_matches(Path(query).stem, list(stem_map.keys()), n=5, cutoff=0.45)
    return [stem_map[c] for c in close]


def resolve_target(root: Path, target: str) -> dict[str, Any]:
    """Resolve a target path, bare filename, or bare stem to a JSON file or shard dir."""
    norm = _normalize_target_str(target)
    if not norm:
        raise DataQueryError("Target cannot be empty.")

    raw_path = Path(norm)
    candidates: list[Path] = []
    if raw_path.is_absolute():
        candidates.append(raw_path)
    else:
        candidates.append(root / norm)
        data_dir = root / DATA_REL_DIR
        candidates.append(data_dir / norm)
        if norm.endswith(".json"):
            stem = norm[: -len(".json")]
            candidates.append(data_dir / stem)
        else:
            candidates.append(data_dir / f"{norm}.json")
            candidates.append(data_dir / norm)

    seen: set[Path] = set()
    for cand in candidates:
        try:
            key = cand.resolve()
        except OSError:
            continue
        if key in seen:
            continue
        seen.add(key)

        if cand.is_dir() and (cand / MANIFEST_FILENAME).is_file():
            return {"path": cand, "rel_path": _rel_posix(cand, root), "sharded": True}
        if cand.is_file() and cand.suffix.lower() == ".json":
            if cand.name == MANIFEST_FILENAME and cand.parent.is_dir():
                return {"path": cand.parent, "rel_path": _rel_posix(cand.parent, root), "sharded": True}
            return {"path": cand, "rel_path": _rel_posix(cand, root), "sharded": False}

    raise DataQueryError(
        f"Data target not found: {target}",
        suggestions=_suggest_targets(root, norm),
    )


def _merge_strategy(merge_cfg: dict[str, Any], key: str) -> tuple[str, str | None]:
    spec = merge_cfg.get(key)
    if isinstance(spec, str):
        return spec, None
    if isinstance(spec, dict):
        strat = str(spec.get("strategy") or spec.get("type") or "")
        ukey = spec.get("unique_key")
        return strat, str(ukey) if ukey else None
    return "", None


def _load_sharded_dir(shard_dir: Path) -> tuple[Any, dict[str, Any]]:
    manifest_path = shard_dir / MANIFEST_FILENAME
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise DataQueryError(f"Failed to read manifest {manifest_path}: {exc}") from exc

    if not isinstance(manifest, dict):
        raise DataQueryError(f"Invalid shard manifest (expected object): {manifest_path}")

    shards = manifest.get("shards")
    if not isinstance(shards, list):
        raise DataQueryError(f"Invalid shard manifest (missing 'shards' list): {manifest_path}")

    merge_cfg = manifest.get("merge", {})
    if not isinstance(merge_cfg, dict):
        raise DataQueryError(f"Invalid shard manifest ('merge' must be an object): {manifest_path}")

    unique_keys_map = manifest.get("unique_keys", {})
    if not isinstance(unique_keys_map, dict):
        unique_keys_map = {}

    merged: dict[str, Any] = {}
    meta_keys: set[str] = set()
    total_bytes = manifest_path.stat().st_size

    meta_path = shard_dir / META_FILENAME
    if meta_path.is_file():
        total_bytes += meta_path.stat().st_size
        try:
            meta_doc = json.loads(meta_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise DataQueryError(f"Failed to read {META_FILENAME} in {shard_dir}: {exc}") from exc
        if not isinstance(meta_doc, dict):
            raise DataQueryError(f"Invalid {META_FILENAME} (expected object): {meta_path}")
        for k, v in meta_doc.items():
            merged[k] = v
            meta_keys.add(k)

    seen_list_keys: dict[str, set[str]] = {}

    for rel_shard in shards:
        shard_path = shard_dir / str(rel_shard)
        if not shard_path.is_file():
            raise DataQueryError(f"Shard file listed in manifest not found: {shard_path}")
        total_bytes += shard_path.stat().st_size
        try:
            shard_doc = json.loads(shard_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise DataQueryError(f"Failed to parse shard {shard_path}: {exc}") from exc
        if not isinstance(shard_doc, dict):
            raise DataQueryError(f"Invalid shard (expected JSON object): {shard_path}")

        for k, v in shard_doc.items():
            strategy, ukey = _merge_strategy(merge_cfg, k)
            if not ukey and k in unique_keys_map:
                ukey = str(unique_keys_map[k])

            if k in meta_keys or strategy in ("scalar", "meta"):
                if k in merged:
                    raise DataQueryError(f"Duplicate scalar/meta key '{k}' in shard {rel_shard}")
                merged[k] = v
                continue

            if strategy == "concat_list":
                if not isinstance(v, list):
                    raise DataQueryError(f"Shard {rel_shard} key '{k}' expected list for concat_list")
                target_list = merged.setdefault(k, [])
                if not isinstance(target_list, list):
                    raise DataQueryError(f"Key '{k}' type conflict during concat_list in {rel_shard}")
                if ukey:
                    seen = seen_list_keys.setdefault(k, set())
                    for item in v:
                        if isinstance(item, dict) and ukey in item:
                            item_key = str(item[ukey])
                            if item_key in seen:
                                raise DataQueryError(
                                    f"Duplicate '{ukey}={item_key}' in list '{k}' across shard {rel_shard}"
                                )
                            seen.add(item_key)
                target_list.extend(v)
                continue

            if strategy == "merge_dict":
                if not isinstance(v, dict):
                    raise DataQueryError(f"Shard {rel_shard} key '{k}' expected object for merge_dict")
                target_dict = merged.setdefault(k, {})
                if not isinstance(target_dict, dict):
                    raise DataQueryError(f"Key '{k}' type conflict during merge_dict in {rel_shard}")
                for dk, dv in v.items():
                    if dk in target_dict:
                        raise DataQueryError(
                            f"Duplicate dict key '{dk}' in '{k}' across shard {rel_shard}"
                        )
                    target_dict[dk] = dv
                continue

            if k not in merged:
                merged[k] = v
            elif isinstance(merged[k], list) and isinstance(v, list):
                merged[k].extend(v)
            elif isinstance(merged[k], dict) and isinstance(v, dict):
                for dk, dv in v.items():
                    if dk in merged[k]:
                        raise DataQueryError(f"Duplicate dict key '{dk}' in '{k}' across shard {rel_shard}")
                    merged[k][dk] = dv
            else:
                raise DataQueryError(f"Duplicate key '{k}' across shard {rel_shard}")

    meta = {
        "sharded": True,
        "shard_count": len(shards),
        "size_bytes": total_bytes,
    }
    return merged, meta


def load_data_source(source: dict[str, Any]) -> tuple[Any, dict[str, Any]]:
    t0 = time.perf_counter()
    path: Path = source["path"]
    if source["sharded"]:
        data, extra = _load_sharded_dir(path)
    else:
        try:
            size_bytes = path.stat().st_size
            data = json.loads(path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError) as exc:
            raise DataQueryError(f"Failed to load {source['rel_path']}: {exc}") from exc
        extra = {"sharded": False, "shard_count": 0, "size_bytes": size_bytes}

    elapsed_ms = round((time.perf_counter() - t0) * 1000.0, 2)
    extra["path"] = source["rel_path"]
    extra["size_kb"] = round(extra["size_bytes"] / 1024.0, 1)
    extra["load_ms"] = elapsed_ms
    return data, extra


def _detect_id_field(items: list[Any]) -> str | None:
    dicts = [x for x in items[:50] if isinstance(x, dict)]
    if not dicts:
        return None
    threshold = max(1, int(len(dicts) * 0.8 + 0.9999))
    for cand in ID_FIELD_CANDIDATES:
        present = sum(1 for d in dicts if cand in d and isinstance(d[cand], (str, int)) and not isinstance(d[cand], bool) and str(d[cand]) != "")
        if present >= threshold:
            return cand
    return None


def _sample_keys(dicts: list[dict[str, Any]], max_sample: int = 10) -> list[str]:
    keys: list[str] = []
    seen: set[str] = set()
    for d in dicts[:max_sample]:
        for k in d.keys():
            if k not in seen:
                seen.add(k)
                keys.append(str(k))
    return keys


def _describe_value(key: str, value: Any) -> dict[str, Any]:
    if isinstance(value, list):
        dict_items = [x for x in value[:20] if isinstance(x, dict)]
        is_record_list = bool(value) and len(dict_items) == len(value[:20])
        info: dict[str, Any] = {
            "name": key,
            "kind": "list",
            "count": len(value),
            "label": f"list[{len(value)}]",
            "is_collection": is_record_list,
        }
        if is_record_list:
            info["id_field"] = _detect_id_field(value)
            info["sample_keys"] = _sample_keys(dict_items)
        elif value:
            info["element_type"] = type(value[0]).__name__
        return info

    if isinstance(value, dict):
        vals = list(value.values())[:20]
        dict_vals = [x for x in vals if isinstance(x, dict)]
        is_record_dict = bool(vals) and len(dict_vals) == len(vals)
        info = {
            "name": key,
            "kind": "dict",
            "count": len(value),
            "label": f"dict[{len(value)}]",
            "is_collection": is_record_dict or (len(value) >= 1 and not all(isinstance(v, (int, float, str, bool, type(None))) for v in vals)),
        }
        if is_record_dict:
            info["id_field"] = "(dict_key)"
            info["sample_keys"] = _sample_keys(dict_vals)
        else:
            info["sample_keys"] = [str(k) for k in list(value.keys())[:20]]
        return info

    return {
        "name": key,
        "kind": "scalar",
        "count": None,
        "label": type(value).__name__,
        "value": value,
        "is_collection": False,
    }


def _get_nested(obj: Any, dotted_path: str) -> tuple[bool, Any]:
    parts = dotted_path.split(".")
    cur = obj
    for part in parts:
        if isinstance(cur, dict):
            if part not in cur:
                return False, _MISSING
            cur = cur[part]
        elif isinstance(cur, list):
            if part.isdigit():
                idx = int(part)
                if 0 <= idx < len(cur):
                    cur = cur[idx]
                    continue
            return False, _MISSING
        else:
            return False, _MISSING
    return True, cur


def _available_collections(data: Any) -> list[dict[str, Any]]:
    if isinstance(data, list):
        return [_describe_value("$root", data)]
    if not isinstance(data, dict):
        return []
    cols: list[dict[str, Any]] = []
    for k, v in data.items():
        if isinstance(v, (list, dict)):
            desc = _describe_value(str(k), v)
            if desc["kind"] == "list" and desc["count"] > 0 and desc.get("is_collection"):
                cols.append(desc)
            elif desc["kind"] == "dict" and desc["count"] > 0 and desc.get("is_collection"):
                cols.append(desc)
    return cols


def _resolve_collection(data: Any, collection_path: str | None) -> tuple[str, Any, dict[str, Any]]:
    if collection_path:
        if collection_path == "$root":
            return "$root", data, _describe_value("$root", data)
        found, val = _get_nested(data, collection_path)
        if not found:
            avail = [c["name"] for c in _available_collections(data)]
            hint = f" Available: {', '.join(avail)}" if avail else ""
            raise DataQueryError(
                f"Collection '{collection_path}' not found.{hint}",
                suggestions=difflib.get_close_matches(collection_path, avail, n=5, cutoff=0.3),
            )
        if not isinstance(val, (list, dict)):
            raise DataQueryError(f"Path '{collection_path}' is a scalar ({type(val).__name__}), not a collection.")
        return collection_path, val, _describe_value(collection_path, val)

    if isinstance(data, list):
        return "$root", data, _describe_value("$root", data)
    if not isinstance(data, dict):
        raise DataQueryError(f"Top-level JSON value is {type(data).__name__}, not a list or dict.")

    cols = _available_collections(data)
    if len(cols) == 1:
        name = cols[0]["name"]
        return name, data[name], cols[0]
    if len(cols) == 0:
        return "$root", data, _describe_value("$root", data)

    listing = ", ".join(f"{c['name']} ({c['label']})" for c in cols)
    raise DataQueryError(
        f"Multiple collections found; specify --collection <name>. Collections: {listing}",
        suggestions=[c["name"] for c in cols],
    )


def _record_id(record: Any, id_field: str | None, fallback_key: str | None = None) -> str:
    if fallback_key is not None:
        return fallback_key
    if isinstance(record, dict):
        if id_field and id_field in record and record[id_field] is not None:
            return str(record[id_field])
        for cand in ID_FIELD_CANDIDATES:
            if cand in record and record[cand] is not None:
                return str(record[cand])
    return ""


def _parse_fields(fields_arg: str | None) -> list[str]:
    if not fields_arg:
        return []
    return [f.strip() for f in fields_arg.split(",") if f.strip()]


def _project_record(record: Any, fields: list[str], *, dict_key: str | None = None) -> Any:
    if not fields:
        return record
    if not isinstance(record, dict):
        return record
    out: dict[str, Any] = {}
    for field in fields:
        if field == "_key" and dict_key is not None:
            out["_key"] = dict_key
            continue
        found, val = _get_nested(record, field)
        if found:
            out[field] = val
    return out


def _coerce_literal(raw: str) -> Any:
    low = raw.lower()
    if low == "true":
        return True
    if low == "false":
        return False
    if low in ("null", "none"):
        return None
    try:
        if "." in raw or "e" in low:
            return float(raw)
        return int(raw)
    except ValueError:
        return raw


def _values_equal(lhs: Any, rhs_raw: str) -> bool:
    rhs = _coerce_literal(rhs_raw)
    if isinstance(lhs, bool):
        return isinstance(rhs, bool) and lhs is rhs
    if isinstance(rhs, bool):
        return False
    if lhs is None:
        return rhs is None
    if rhs is None:
        return False
    if isinstance(lhs, (int, float)) and isinstance(rhs, (int, float)):
        return float(lhs) == float(rhs)
    return str(lhs).lower() == rhs_raw.lower()


def _compare_numeric_or_str(lhs: Any, op: str, rhs_raw: str) -> bool:
    if op == "=":
        if isinstance(lhs, list):
            return any(_values_equal(el, rhs_raw) for el in lhs)
        return _values_equal(lhs, rhs_raw)
    if op == "!=":
        if isinstance(lhs, list):
            return all(not _values_equal(el, rhs_raw) for el in lhs)
        return not _values_equal(lhs, rhs_raw)

    if lhs is None or isinstance(lhs, (bool, list, dict)):
        return False
    rhs = _coerce_literal(rhs_raw)
    if isinstance(rhs, bool) or rhs is None:
        return False
    if isinstance(lhs, (int, float)) and isinstance(rhs, (int, float)):
        lv, rv = float(lhs), float(rhs)
    else:
        lv, rv = str(lhs).lower(), rhs_raw.lower()

    if op == ">":
        return lv > rv
    if op == ">=":
        return lv >= rv
    if op == "<":
        return lv < rv
    if op == "<=":
        return lv <= rv
    return False


def _parse_where_clauses(clauses: list[str] | None) -> list[tuple[str, str, str]]:
    parsed: list[tuple[str, str, str]] = []
    for raw in clauses or []:
        m = _WHERE_OP_RE.match(raw)
        if not m:
            raise DataQueryError(f"Invalid --where expression '{raw}'. Expected field<op>value (ops: =, !=, >=, <=, >, <).")
        parsed.append((m.group(1), m.group(2), m.group(3)))
    return parsed


def _parse_contains_clauses(clauses: list[str] | None) -> list[tuple[str, str]]:
    parsed: list[tuple[str, str]] = []
    for raw in clauses or []:
        m = _CONTAINS_RE.match(raw)
        if not m:
            raise DataQueryError(f"Invalid --contains expression '{raw}'. Expected field=substr.")
        parsed.append((m.group(1), m.group(2).lower()))
    return parsed


def _field_contains(val: Any, needle_low: str) -> bool:
    if val is None:
        return False
    if isinstance(val, str):
        return needle_low in val.lower()
    if isinstance(val, list):
        return any(_field_contains(el, needle_low) for el in val)
    return needle_low in json.dumps(val, ensure_ascii=False).lower()


def _truncate_text(text: str, max_chars: int) -> tuple[str, bool, int]:
    original = len(text)
    if max_chars > 0 and original > max_chars:
        return text[:max_chars], True, original
    return text, False, original


def _compact_preview(value: Any, limit: int = 80) -> str:
    if isinstance(value, (dict, list)):
        text = json.dumps(value, ensure_ascii=False, separators=(",", ":"))
    else:
        text = str(value)
    text = text.replace("\n", " ").replace("\r", " ")
    if len(text) > limit:
        return text[: limit - 3] + "..."
    return text


def _is_scalar(value: Any) -> bool:
    return value is None or isinstance(value, (bool, int, float, str))


def _is_leaf_collection(value: Any) -> bool:
    if isinstance(value, list):
        return all(_is_scalar(x) for x in value)
    if isinstance(value, dict):
        return all(_is_scalar(v) for v in value.values())
    return False


def _format_compact_leaf(value: Any, level: int = 0, max_line: int = _COMPACT_MAX_LINE) -> str:
    """Compact-leaf JSON renderer matching tools/qa/format_json.py style."""
    if _is_scalar(value):
        return json.dumps(value, ensure_ascii=False)
    if isinstance(value, list):
        if not value:
            return "[]"
        if all(_is_scalar(x) or _is_leaf_collection(x) for x in value):
            compact = json.dumps(value, ensure_ascii=False, separators=(", ", ": "))
            if len(compact) <= max_line:
                return compact
        pad, close = "  " * (level + 1), "  " * level
        return "[\n" + ",\n".join(f"{pad}{_format_compact_leaf(x, level + 1, max_line)}" for x in value) + "\n" + close + "]"
    if isinstance(value, dict):
        if not value:
            return "{}"
        if all(_is_scalar(v) or _is_leaf_collection(v) for v in value.values()):
            compact = json.dumps(value, ensure_ascii=False, separators=(", ", ": "))
            if len(compact) <= max_line:
                return compact
        pad, close = "  " * (level + 1), "  " * level
        items = [
            f"{pad}{json.dumps(str(k), ensure_ascii=False)}: {_format_compact_leaf(v, level + 1, max_line)}"
            for k, v in value.items()
        ]
        return "{\n" + ",\n".join(items) + "\n" + close + "}"
    return json.dumps(value, ensure_ascii=False)


def _build_record_summary_line(
    col_name: str,
    rec_id: str,
    record: Any,
    matched_fields: list[str],
    id_field: str | None,
    *,
    show_col: bool,
) -> str:
    prefix = f"[{col_name}] {rec_id}" if show_col else (rec_id or "<no-id>")
    parts: list[str] = [prefix]
    if isinstance(record, dict):
        shown: set[str] = {id_field} if id_field else set()
        for f in matched_fields:
            if f == "_key":
                continue
            found, val = _get_nested(record, f)
            if found:
                parts.append(f"{f}={_compact_preview(val, 40)}")
                shown.add(f.split(".", 1)[0])
        # Add 1-2 short descriptive preview fields if line is still sparse
        extra_budget = 2
        for k, v in record.items():
            if extra_budget <= 0:
                break
            if k in shown or k.startswith("_"):
                continue
            if isinstance(v, (str, int, float, bool)) and v != "":
                parts.append(f"{k}={_compact_preview(v, 36)}")
                extra_budget -= 1
    else:
        parts.append(_compact_preview(record, 70))
    return " | ".join(parts)


# ---------------------------------------------------------------------------
# Subcommand handlers
# ---------------------------------------------------------------------------


def cmd_list(
    root: Path,
    dir_arg: str,
    *,
    filter_substr: str | None = None,
    limit: int = _DEFAULT_LIST_LIMIT,
) -> dict[str, Any]:
    target_dir = Path(dir_arg) if Path(dir_arg).is_absolute() else (root / dir_arg)
    entries = _collect_data_entries(root, target_dir)
    if filter_substr:
        needle = filter_substr.lower()
        entries = [e for e in entries if needle in e["path"].lower()]
    total_count = len(entries)
    total_bytes = sum(e["size_bytes"] for e in entries)
    sliced = entries[:limit] if limit > 0 else entries
    return {
        "ok": True,
        "command": "list",
        "dir": _rel_posix(target_dir, root),
        "count": total_count,
        "returned": len(sliced),
        "limit": limit,
        "filter": filter_substr,
        "total_kb": round(total_bytes / 1024.0, 1),
        "entries": sliced,
    }


def _format_list(res: dict[str, Any]) -> str:
    lines = [f"{res['dir']} ({res['count']} entries, {res['total_kb']:.1f} KB total):"]
    for e in res["entries"]:
        kind = f"sharded({e['shard_count']})" if e["type"] == "sharded" else "file"
        lines.append(f"  {e['size_kb']:>9.1f} KB  {kind:<12}  {e['path']}")
    if res["returned"] < res["count"]:
        lines.append(
            f"showing {res['returned']} of {res['count']} files (pass --limit 0 for all or --filter <substr>)"
        )
    return "\n".join(lines)


def cmd_summary(root: Path, target: str) -> dict[str, Any]:
    source = resolve_target(root, target)
    data, meta = load_data_source(source)
    fields: list[dict[str, Any]] = []
    if isinstance(data, dict):
        for k, v in data.items():
            fields.append(_describe_value(str(k), v))
        top_type = f"dict[{len(data)}]"
    elif isinstance(data, list):
        fields.append(_describe_value("$root", data))
        top_type = f"list[{len(data)}]"
    else:
        fields.append(_describe_value("$root", data))
        top_type = type(data).__name__

    return {
        "ok": True,
        "command": "summary",
        "target": target,
        "meta": meta,
        "top_type": top_type,
        "fields": fields,
    }


def _format_summary(res: dict[str, Any]) -> str:
    m = res["meta"]
    kind = f"sharded({m['shard_count']} shards)" if m["sharded"] else "file"
    lines = [
        f"{m['path']} [{kind}, {m['size_kb']:.1f} KB, loaded in {m['load_ms']:.1f} ms] — {res['top_type']}"
    ]
    for f in res["fields"]:
        if f["kind"] == "scalar":
            lines.append(f"  {f['name']}: {f['label']} = {_compact_preview(f['value'], 60)}")
        else:
            extras: list[str] = []
            if f.get("id_field"):
                extras.append(f"id={f['id_field']}")
            sk = f.get("sample_keys") or []
            if sk:
                shown = ", ".join(sk[:12])
                if len(sk) > 12:
                    shown += f", ... (+{len(sk) - 12})"
                extras.append(f"keys: {shown}")
            elif f.get("element_type"):
                extras.append(f"of {f['element_type']}")
            suffix = f"  ({'; '.join(extras)})" if extras else ""
            lines.append(f"  {f['name']}: {f['label']}{suffix}")
    return "\n".join(lines)


def cmd_keys(
    root: Path,
    target: str,
    *,
    collection: str | None,
    filter_substr: str | None,
    limit: int,
    offset: int,
) -> dict[str, Any]:
    source = resolve_target(root, target)
    data, meta = load_data_source(source)
    col_name, col_val, col_info = _resolve_collection(data, collection)

    id_field = col_info.get("id_field") if col_info.get("kind") == "list" else None
    all_keys: list[str] = []
    if isinstance(col_val, dict):
        all_keys = [str(k) for k in col_val.keys()]
    elif isinstance(col_val, list):
        for idx, item in enumerate(col_val):
            kid = _record_id(item, id_field) if isinstance(item, dict) else ""
            all_keys.append(kid if kid else str(idx))

    if filter_substr:
        needle = filter_substr.lower()
        all_keys = [k for k in all_keys if needle in k.lower()]

    total = len(all_keys)
    start = max(0, offset)
    if limit > 0:
        sliced = all_keys[start : start + limit]
    else:
        sliced = all_keys[start:]

    return {
        "ok": True,
        "command": "keys",
        "meta": meta,
        "collection": col_name,
        "collection_type": col_info["label"],
        "id_field": col_info.get("id_field"),
        "filter": filter_substr,
        "total": total,
        "offset": start,
        "limit": limit,
        "returned": len(sliced),
        "keys": sliced,
    }


def _format_keys(res: dict[str, Any]) -> str:
    m = res["meta"]
    lines = [f"{m['path']} -> {res['collection']} ({res['collection_type']}, {m['load_ms']:.1f} ms):"]
    for k in res["keys"]:
        lines.append(f"  {k}")
    if res["returned"] == 0:
        lines.append(f"showing 0 of {res['total']} keys")
    elif res["offset"] > 0:
        end = res["offset"] + res["returned"]
        lines.append(f"showing {res['offset'] + 1}-{end} of {res['total']} keys")
    else:
        lines.append(f"showing {res['returned']} of {res['total']} keys")
    return "\n".join(lines)


def _lookup_in_collection(
    col_name: str, col_val: Any, col_info: dict[str, Any], target_ids: list[str]
) -> tuple[dict[str, tuple[str, Any]], list[str]]:
    found: dict[str, tuple[str, Any]] = {}
    id_field = col_info.get("id_field") if col_info.get("kind") == "list" else None
    all_ids: list[str] = []

    if isinstance(col_val, dict):
        all_ids = [str(k) for k in col_val.keys()]
        str_map: dict[str, Any] = {str(k): v for k, v in col_val.items()}
        for tid in target_ids:
            if tid in col_val:
                found[tid] = (col_name, col_val[tid])
            elif tid in str_map:
                found[tid] = (col_name, str_map[tid])
    elif isinstance(col_val, list):
        lookup_fields: list[str] = []
        if id_field and id_field != "(dict_key)":
            lookup_fields.append(id_field)
        for cand in ("id", "key", "name"):
            if cand not in lookup_fields:
                lookup_fields.append(cand)

        needed = set(target_ids)
        for idx, item in enumerate(col_val):
            if not isinstance(item, dict):
                continue
            primary = _record_id(item, id_field)
            all_ids.append(primary if primary else str(idx))
            for lf in lookup_fields:
                if lf in item and item[lf] is not None:
                    sv = str(item[lf])
                    if sv in needed and sv not in found:
                        found[sv] = (col_name, item)
    return found, all_ids


def cmd_get(
    root: Path,
    target: str,
    ids: list[str],
    *,
    collection: str | None,
    fields_arg: str | None,
    max_chars: int | None = None,
) -> dict[str, Any]:
    source = resolve_target(root, target)
    data, meta = load_data_source(source)
    fields = _parse_fields(fields_arg)

    targets_to_search: list[tuple[str, Any, dict[str, Any]]] = []
    if collection is not None or isinstance(data, list):
        targets_to_search.append(_resolve_collection(data, collection))
    else:
        cols = _available_collections(data)
        if not cols:
            targets_to_search.append(_resolve_collection(data, None))
        else:
            for c in cols:
                targets_to_search.append((c["name"], data[c["name"]], c))

    found_by_id: dict[str, list[tuple[str, Any]]] = {tid: [] for tid in ids}
    all_candidate_ids: list[str] = []
    col_is_dict: dict[str, bool] = {}
    for col_name, col_val, col_info in targets_to_search:
        col_is_dict[col_name] = isinstance(col_val, dict)
        col_hits, col_ids = _lookup_in_collection(col_name, col_val, col_info, ids)
        all_candidate_ids.extend(col_ids)
        for tid, hit in col_hits.items():
            found_by_id[tid].append(hit)

    records: list[dict[str, Any]] = []
    missing: list[str] = []
    suggestions: dict[str, list[str]] = {}
    multi_col = len(targets_to_search) > 1

    for tid in ids:
        hits = found_by_id[tid]
        if not hits:
            missing.append(tid)
            low = tid.lower()
            ci = [c for c in all_candidate_ids if c.lower() == low][:3]
            close = difflib.get_close_matches(tid, all_candidate_ids, n=5, cutoff=0.45)
            merged_sugg = list(dict.fromkeys(ci + close))[:5]
            if merged_sugg:
                suggestions[tid] = merged_sugg
            continue
        for col_name, rec in hits:
            projected = _project_record(
                rec,
                fields,
                dict_key=tid if col_is_dict.get(col_name, False) else None,
            )
            entry: dict[str, Any] = {"id": tid, "collection": col_name, "record": projected}
            records.append(entry)

    payload: dict[str, Any] = {
        "ok": len(missing) == 0,
        "command": "get",
        "meta": meta,
        "collection": targets_to_search[0][0] if not multi_col else "*all",
        "requested": ids,
        "count": len(records),
        "missing": missing,
        "suggestions": suggestions,
        "records": records,
    }

    effective_max = _DEFAULT_GET_MAX_CHARS if max_chars is None else max_chars
    if records and effective_max > 0:
        render_obj = records[0]["record"] if len(records) == 1 else (records if multi_col else [r["record"] for r in records])
        rendered = _format_compact_leaf(render_obj)
        preview, truncated, orig_len = _truncate_text(rendered, effective_max)
        if truncated:
            payload["truncated"] = True
            payload["original_chars"] = orig_len
            payload["max_chars"] = effective_max
            payload["preview"] = preview
            payload["records"] = []

    return payload


def _format_get(res: dict[str, Any]) -> str:
    lines: list[str] = []
    if res.get("truncated"):
        lines.append(res["preview"])
        lines.append(f"[truncated: original {res['original_chars']} chars > max_chars {res['max_chars']}]")
    elif res["count"] == 1 and not res["missing"]:
        rec = res["records"][0]
        if res["collection"] == "*all":
            lines.append(f"# {res['meta']['path']} -> {rec['collection']}:{rec['id']}")
        lines.append(_format_compact_leaf(rec["record"]))
    elif res["count"] > 0:
        multi = res["collection"] == "*all"
        out_obj = res["records"] if multi else [r["record"] for r in res["records"]]
        lines.append(_format_compact_leaf(out_obj))

    if res["missing"]:
        for tid in res["missing"]:
            msg = f"Not found: {tid}"
            sugg = res["suggestions"].get(tid)
            if sugg:
                msg += f" (closest: {', '.join(sugg)})"
            lines.append(msg)
    return "\n".join(lines)


def cmd_find(
    root: Path,
    target: str,
    *,
    collection: str | None,
    where_args: list[str] | None,
    contains_args: list[str] | None,
    has_args: list[str] | None,
    text_query: str | None,
    fields_arg: str | None,
    full: bool,
    max_chars: int | None,
    count_only: bool,
    limit: int,
) -> dict[str, Any]:
    source = resolve_target(root, target)
    data, meta = load_data_source(source)

    where_clauses = _parse_where_clauses(where_args)
    contains_clauses = _parse_contains_clauses(contains_args)
    has_fields = [f.strip() for f in (has_args or []) if f.strip()]
    text_low = text_query.lower() if text_query else None
    fields = _parse_fields(fields_arg)

    targets_to_search: list[tuple[str, Any, dict[str, Any]]] = []
    if collection is not None or isinstance(data, list):
        targets_to_search.append(_resolve_collection(data, collection))
    else:
        cols = _available_collections(data)
        if not cols:
            targets_to_search.append(_resolve_collection(data, None))
        else:
            for c in cols:
                targets_to_search.append((c["name"], data[c["name"]], c))

    matched_fields = list(
        dict.fromkeys(
            [w[0] for w in where_clauses] + [c[0] for c in contains_clauses] + has_fields
        )
    )

    total_matches = 0
    per_collection: dict[str, int] = {}
    matches: list[dict[str, Any]] = []
    multi_col = len(targets_to_search) > 1

    def _matches_record(rec: Any, dict_key: str | None) -> bool:
        for field, op, rhs in where_clauses:
            if field == "_key":
                val = dict_key if dict_key is not None else _MISSING
                if val is _MISSING or not _compare_numeric_or_str(val, op, rhs):
                    return False
            else:
                found, val = _get_nested(rec, field)
                if not found:
                    if op == "!=":
                        continue
                    return False
                if not _compare_numeric_or_str(val, op, rhs):
                    return False
        for field, needle in contains_clauses:
            if field == "_key":
                if dict_key is None or needle not in dict_key.lower():
                    return False
            else:
                found, val = _get_nested(rec, field)
                if not found or not _field_contains(val, needle):
                    return False
        for field in has_fields:
            if field == "_key":
                if dict_key is None:
                    return False
            else:
                found, val = _get_nested(rec, field)
                if not found or val is None:
                    return False
        if text_low is not None:
            hay = json.dumps(rec, ensure_ascii=False).lower()
            if dict_key is not None and text_low in dict_key.lower():
                pass
            elif text_low not in hay:
                return False
        return True

    for col_name, col_val, col_info in targets_to_search:
        col_count = 0
        id_field = col_info.get("id_field") if col_info.get("kind") == "list" else None
        if isinstance(col_val, dict):
            iterator = ((str(k), v, True) for k, v in col_val.items())
        elif isinstance(col_val, list):
            iterator = ((None, item, False) for item in col_val)
        else:
            continue

        for dk, rec, is_dict_col in iterator:
            if not _matches_record(rec, dk if is_dict_col else None):
                continue
            total_matches += 1
            col_count += 1
            if count_only:
                continue
            if limit > 0 and len(matches) >= limit:
                continue
            rec_id = _record_id(rec, id_field, fallback_key=dk)
            entry: dict[str, Any] = {
                "collection": col_name,
                "id": rec_id,
            }
            if fields:
                entry["record"] = _project_record(rec, fields, dict_key=dk if is_dict_col else None)
            elif full:
                entry["record"] = rec
            else:
                entry["summary"] = _build_record_summary_line(
                    col_name, rec_id, rec, matched_fields, id_field, show_col=multi_col
                )
            matches.append(entry)
        if col_count > 0 or not multi_col:
            per_collection[col_name] = col_count

    payload: dict[str, Any] = {
        "ok": True,
        "command": "find",
        "meta": meta,
        "collection": targets_to_search[0][0] if not multi_col else "*all",
        "count_only": count_only,
        "total": total_matches,
        "per_collection": per_collection,
        "limit": limit,
        "returned": 0 if count_only else len(matches),
        "matches": [] if count_only else matches,
    }

    if max_chars is None:
        effective_max = _DEFAULT_FULL_MAX_CHARS if (full and not fields) else 0
    else:
        effective_max = max_chars
    if not count_only and (full or fields) and effective_max > 0:
        render_items = [
            (
                {"collection": m["collection"], "id": m["id"], **m["record"]}
                if multi_col and isinstance(m["record"], dict)
                else m["record"]
            )
            for m in matches
        ]
        rendered = _format_compact_leaf(render_items)
        preview, truncated, orig_len = _truncate_text(rendered, effective_max)
        if truncated:
            payload["truncated"] = True
            payload["original_chars"] = orig_len
            payload["max_chars"] = effective_max
            payload["preview"] = preview
            payload["matches"] = []

    return payload


def _format_find(res: dict[str, Any], *, full: bool, has_fields: bool) -> str:
    m = res["meta"]
    if res["count_only"]:
        line = f"{res['total']} matches in {m['path']} -> {res['collection']} ({m['load_ms']:.1f} ms)"
        if res["collection"] == "*all" and res["per_collection"]:
            parts = ", ".join(f"{k}: {v}" for k, v in res["per_collection"].items())
            line += f" [{parts}]"
        return line

    lines: list[str] = []
    if res.get("truncated"):
        lines.append(res["preview"])
        lines.append(f"[truncated: original {res['original_chars']} chars > max_chars {res['max_chars']}]")
    elif full or has_fields:
        out_items = [
            ({"collection": x["collection"], "id": x["id"], **x["record"]} if res["collection"] == "*all" and isinstance(x["record"], dict) else x["record"])
            for x in res["matches"]
        ]
        lines.append(_format_compact_leaf(out_items))
    else:
        for hit in res["matches"]:
            lines.append(f"  {hit['summary']}")

    lines.append(f"showing {res['returned']} of {res['total']} matches ({m['load_ms']:.1f} ms)")
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# CLI wiring
# ---------------------------------------------------------------------------


def _add_shared_flags(parser: argparse.ArgumentParser, *, is_subparser: bool) -> None:
    if is_subparser:
        parser.add_argument("--root", default=argparse.SUPPRESS, help="Repository root override (default: repo root)")
        parser.add_argument("--json", action="store_true", default=argparse.SUPPRESS, help="Emit structured JSON output")
    else:
        parser.add_argument("--root", default=None, help="Repository root override (default: repo root)")
        parser.add_argument("--json", action="store_true", default=False, help="Emit structured JSON output")


def build_arg_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="data_query.py",
        description="Fast stdlib-only CLI for querying large assets/data JSON files and shard dirs.",
    )
    _add_shared_flags(parser, is_subparser=False)

    sub = parser.add_subparsers(dest="command", required=True)

    p_list = sub.add_parser("list", help="List JSON files and sharded data dirs sorted by size descending")
    p_list.add_argument("--dir", dest="dir_arg", default=DATA_REL_DIR, help=f"Directory to scan (default: {DATA_REL_DIR})")
    p_list.add_argument("--filter", dest="filter_substr", default=None, help="Case-insensitive substring filter on relative path")
    p_list.add_argument("--limit", type=int, default=_DEFAULT_LIST_LIMIT, help=f"Max entries to return (default: {_DEFAULT_LIST_LIMIT}; 0 = all)")
    _add_shared_flags(p_list, is_subparser=True)

    p_sum = sub.add_parser("summary", help="Show top-level keys, counts, ID fields, and sample record keys")
    p_sum.add_argument("target", help="Path, filename, or stem under assets/data")
    _add_shared_flags(p_sum, is_subparser=True)

    p_keys = sub.add_parser("keys", help="List record IDs or dict keys from a collection")
    p_keys.add_argument("target", help="Path, filename, or stem under assets/data")
    p_keys.add_argument("--collection", default=None, help="Dotted path to target collection")
    p_keys.add_argument("--filter", dest="filter_substr", default=None, help="Case-insensitive substring filter")
    p_keys.add_argument("--limit", type=int, default=_DEFAULT_KEYS_LIMIT, help=f"Max keys to return (default: {_DEFAULT_KEYS_LIMIT}; 0 = all)")
    p_keys.add_argument("--offset", type=int, default=0, help="Offset into key list (default: 0)")
    _add_shared_flags(p_keys, is_subparser=True)

    p_get = sub.add_parser("get", help="Fetch exact record(s) by ID or dict key")
    p_get.add_argument("target", help="Path, filename, or stem under assets/data")
    p_get.add_argument("ids", nargs="+", help="One or more record IDs / dict keys")
    p_get.add_argument("--collection", default=None, help="Dotted path to target collection")
    p_get.add_argument("--fields", default=None, help="Comma-separated field projection (dotted paths allowed)")
    p_get.add_argument("--max-chars", type=int, default=None, help=f"Optional char cap for output (default: {_DEFAULT_GET_MAX_CHARS}; 0 = unlimited)")
    _add_shared_flags(p_get, is_subparser=True)

    p_find = sub.add_parser("find", help="Filter records by field values, substrings, existence, or full text")
    p_find.add_argument("target", help="Path, filename, or stem under assets/data")
    p_find.add_argument("--collection", default=None, help="Dotted path to target collection")
    p_find.add_argument("--where", action="append", default=None, help="Filter expr: field<op>value (=,!=,>=,<=,>,<)")
    p_find.add_argument("--contains", action="append", default=None, help="Case-insensitive substring: field=substr")
    p_find.add_argument("--has", action="append", default=None, help="Require field exists and is non-null")
    p_find.add_argument("--text", default=None, help="Case-insensitive substring search across whole record")
    p_find.add_argument("--fields", default=None, help="Comma-separated field projection (dotted paths allowed)")
    p_find.add_argument("--full", action="store_true", help="Print full matching records as JSON")
    p_find.add_argument("--max-chars", type=int, default=None, help=f"Optional char cap (default: {_DEFAULT_FULL_MAX_CHARS} for --full, else unlimited; 0 = unlimited)")
    p_find.add_argument("--count-only", action="store_true", help="Only print total match count")
    p_find.add_argument("--limit", type=int, default=20, help="Max matches to return (default: 20; 0 = all)")
    _add_shared_flags(p_find, is_subparser=True)

    return parser


def _emit(payload: dict[str, Any], text: str, *, as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
    else:
        print(text)


def main(argv: list[str] | None = None) -> int:
    _reconfigure_stdio()
    parser = build_arg_parser()
    args = parser.parse_args(argv)

    root = Path(args.root).resolve() if getattr(args, "root", None) else default_repo_root()
    as_json = bool(getattr(args, "json", False))
    cmd = args.command

    try:
        if cmd == "list":
            res = cmd_list(root, args.dir_arg, filter_substr=args.filter_substr, limit=args.limit)
            _emit(res, _format_list(res), as_json=as_json)
            return 0
        if cmd == "summary":
            res = cmd_summary(root, args.target)
            _emit(res, _format_summary(res), as_json=as_json)
            return 0
        if cmd == "keys":
            res = cmd_keys(
                root,
                args.target,
                collection=args.collection,
                filter_substr=args.filter_substr,
                limit=args.limit,
                offset=args.offset,
            )
            _emit(res, _format_keys(res), as_json=as_json)
            return 0
        if cmd == "get":
            res = cmd_get(
                root,
                args.target,
                args.ids,
                collection=args.collection,
                fields_arg=args.fields,
                max_chars=args.max_chars,
            )
            _emit(res, _format_get(res), as_json=as_json)
            return 0 if res["ok"] else 1
        if cmd == "find":
            res = cmd_find(
                root,
                args.target,
                collection=args.collection,
                where_args=args.where,
                contains_args=args.contains,
                has_args=args.has,
                text_query=args.text,
                fields_arg=args.fields,
                full=bool(args.full),
                max_chars=args.max_chars,
                count_only=bool(args.count_only),
                limit=args.limit,
            )
            _emit(res, _format_find(res, full=bool(args.full), has_fields=bool(args.fields)), as_json=as_json)
            return 0
        parser.error(f"Unknown command: {cmd}")
        return 2
    except DataQueryError as exc:
        err_payload = {
            "ok": False,
            "command": cmd,
            "error": exc.message,
            "suggestions": exc.suggestions,
        }
        if as_json:
            print(json.dumps(err_payload, ensure_ascii=False, separators=(",", ":")))
        else:
            print(f"Error: {exc.message}", file=sys.stderr)
            if exc.suggestions:
                print(f"Suggestions: {', '.join(exc.suggestions)}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
