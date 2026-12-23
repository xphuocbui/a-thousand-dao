#!/usr/bin/env python3
"""Oracle manifest verifier, canonical JSON normalizer, and domain-tolerance diff engine.

Exit codes (Blueprint §5.2):
  0  match (0 unexpected diffs)
  1  diff found (unexpected diffs outside signed oracle_deviations.json)
  2  stale oracle manifest hash / commit / DLL / assets/data / fixture drift (refuses to run)
  3  harness / CLI / input parse error

Usage:
    python -I v2/tools/oracle_diff.py --oracle-root ../my-game-oracle --self-baseline --json
    python -I v2/tools/oracle_diff.py --oracle-root ../my-game-oracle --compare a.json b.json --domain exact --json
"""
from __future__ import annotations

import argparse
import fnmatch
import hashlib
import json
import math
import re
import subprocess
import sys
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parents[1]
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_MANIFEST = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "oracle_manifest.json"
DEFAULT_DEVIATIONS = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "oracle_deviations.json"

DOMAIN_TOLERANCES: dict[str, dict[str, Any]] = {
    "exact": {"abs": 0.0, "rel": 0.0, "description": "Exact canonical equality (discrete/RNG/IDs)"},
    "combat_trace": {"abs": 1e-9, "rel": 1e-9, "description": "Combat exact trace float tolerance"},
    "pure_math": {"abs": 1e-6, "rel": 1e-6, "description": "Pure math formula tolerance"},
    "money_ledger": {"abs": 1e-5, "rel": 0.0, "description": "MoneyLedger conservation |gap| bound"},
    "soak": {"abs": 1e-5, "rel": 1e-6, "description": "800-season soak 35-check envelope"},
}

# Canonical 35-check soak envelope extracted from tools/qa/phase4_gate2_soak.gd.
SOAK_CHECK_BOUNDS: dict[str, dict[str, Any]] = {
    "pool_min_seasons_cover": {"op": ">=", "value": 2.0},
    "pool_below_2s_dips": {"op": "==", "value": 0},
    "money_gap_max_abs": {"op": "<", "value": 1e-5},
    "money_gap_gt_1e5_seasons": {"op": "==", "value": 0},
    "ht_turnover_events": {"op": ">=", "value": 2},
    "cast_100y_memories_p50": {"op": ">=", "value": 6.0},
    "cast_100y_memories_mean": {"op": ">=", "value": 6.0},
    "cast_100y_distinct_kinds_p50": {"op": ">=", "value": 6.0},
    "cast_100y_distinct_kinds_mean": {"op": ">=", "value": 6.0},
    "watched_cast_16_p50_yr_min": {"op": ">=", "value": 3.0},
    "watched_cast_16_p50_yr_max": {"op": "<=", "value": 6.0},
    "watched_cast_16_p95_yr_max": {"op": "<=", "value": 14.0},
    "all_cast_p50_yr_min": {"op": ">=", "value": 3.0},
    "all_cast_p50_yr_max": {"op": "<=", "value": 6.0},
    "all_cast_p95_yr_max": {"op": "<=", "value": 14.0},
    "arc_timeout_rate_pct": {"op": "<", "value": 10.0},
    "dynamic_eras_count": {"op": ">=", "value": 3},
    "dynamic_eras_distinct_archetypes": {"op": ">=", "value": 3},
    "dynamic_eras_post_1350": {"op": ">=", "value": 1},
    "dynamic_eras_short_lt_30y": {"op": "==", "value": 0},
    "dynamic_eras_over_75y": {"op": "==", "value": 0},
    "great_power_shifts": {"op": ">=", "value": 2},
    "great_sect_max_count": {"op": "<=", "value": 9},
    "permanent_ruins_count": {"op": ">=", "value": 2},
    "annual_series_gz_bytes": {"op": "<", "value": 25600},
    "checkpoint_max_utf8_mib": {"op": "<=", "value": 45.0},
    "y1400_gzip_mib": {"op": "<=", "value": 12.0},
    "y1400_ttdb_stored_mib": {"op": "<=", "value": 25.0},
    "y1400_load_s": {"op": "<=", "value": 2.0},
    "prose_entropy_min": {"op": ">=", "value": 0.85},
    "prose_top10_stem_share_max": {"op": "<=", "value": 0.08},
    "prose_exact_dup_share_max": {"op": "<=", "value": 0.015},
    "headlines_macro_count": {"op": ">=", "value": 8},
    "top50_max_war_decl_per_pair": {"op": "<=", "value": 1},
    "relationship_violations_total": {"op": "==", "value": 0},
}

VOLATILE_KEYS = frozenset({
    "timestamp",
    "created_at",
    "updated_at",
    "generated_at",
    "saved_at",
    "wall_time_ms",
    "elapsed_ms",
    "duration_ms",
    "host_path",
    "abs_path",
    "oracle_root",
    "source_root",
})

_VEC2I_STR_RE = re.compile(r"^Vector2i\(\s*(-?\d+(?:\.0+)?)\s*,\s*(-?\d+(?:\.0+)?)\s*\)$")
_WIN_ABS_PATH_RE = re.compile(r"^[A-Za-z]:[/\\].+")
_POSIX_HOST_PATH_RE = re.compile(r"^/(?:Users|home|tmp|var|private|mnt|c|d)/.+")


class ManifestDriftError(RuntimeError):
    """Raised when oracle_manifest.json fails verification against disk/git."""


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest().upper()


def sha256_file(path: Path) -> str:
    return sha256_bytes(path.read_bytes())


def _normalize_host_path_str(
    val: str,
    oracle_root_norm: str | None,
    repo_root_norm: str | None,
) -> str:
    """Redact/relativize absolute host paths without mutating relative game paths."""
    if oracle_root_norm is not None:
        norm = val.replace("\\", "/")
        norm_low = norm.lower()
        or_low = oracle_root_norm.lower()
        if norm_low.startswith(or_low + "/"):
            return "<ORACLE_ROOT>/" + norm[len(oracle_root_norm) + 1 :]
        if norm_low == or_low:
            return "<ORACLE_ROOT>"
    if repo_root_norm is not None:
        norm = val.replace("\\", "/")
        norm_low = norm.lower()
        rr_low = repo_root_norm.lower()
        if norm_low.startswith(rr_low + "/"):
            return "<REPO_ROOT>/" + norm[len(repo_root_norm) + 1 :]
        if norm_low == rr_low:
            return "<REPO_ROOT>"
    if _WIN_ABS_PATH_RE.match(val) or _POSIX_HOST_PATH_RE.match(val):
        return "<HOST_PATH>/" + Path(val.replace("\\", "/")).name
    return val


def canonicalize_value(
    val: Any,
    oracle_root: Path | None = None,
    repo_root: Path | None = REPO_ROOT,
) -> Any:
    """Canonicalize JSON values for deterministic Godot-vs-Rust oracle comparison."""
    oracle_root_norm = str(oracle_root.resolve()).replace("\\", "/") if oracle_root is not None else None
    repo_root_norm = str(repo_root.resolve()).replace("\\", "/") if repo_root is not None else None

    def _canon(node: Any) -> Any:
        if isinstance(node, bool) or node is None or isinstance(node, int):
            return node
        if isinstance(node, float):
            if math.isfinite(node) and node.is_integer():
                return 0 if node == 0.0 else int(node)
            return 0.0 if node == 0.0 else node
        if isinstance(node, str):
            m = _VEC2I_STR_RE.match(node.strip())
            if m:
                return {
                    "__type__": "Vector2i",
                    "x": int(float(m.group(1))),
                    "y": int(float(m.group(2))),
                }
            return _normalize_host_path_str(node, oracle_root_norm, repo_root_norm)
        if isinstance(node, list):
            return [_canon(item) for item in node]
        if isinstance(node, dict):
            keys = set(node.keys())
            if keys == {"__type__", "x", "y"} and node.get("__type__") == "Vector2i":
                return {
                    "__type__": "Vector2i",
                    "x": int(_canon(node["x"])),
                    "y": int(_canon(node["y"])),
                }
            if keys == {"x", "y"} and all(
                isinstance(node[k], (int, float))
                and not isinstance(node[k], bool)
                and math.isfinite(float(node[k]))
                and float(node[k]).is_integer()
                for k in ("x", "y")
            ):
                return {
                    "__type__": "Vector2i",
                    "x": int(float(node["x"])),
                    "y": int(float(node["y"])),
                }
            out: dict[str, Any] = {}
            for k in sorted(node.keys(), key=str):
                ks = str(k)
                if ks in VOLATILE_KEYS:
                    continue
                out[ks] = _canon(node[k])
            return out
        return node

    return _canon(val)


def load_deviations(path: Path) -> list[dict[str, Any]]:
    """Load and validate signed oracle_deviations.json ledger."""
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("schema_version") != 1:
        raise ValueError(f"Invalid deviations ledger schema in {path}")
    entries = data.get("deviations")
    if not isinstance(entries, list):
        raise ValueError(f"deviations must be a list in {path}")
    for idx, entry in enumerate(entries):
        if not isinstance(entry, dict):
            raise ValueError(f"deviations[{idx}] must be an object")
        for req in ("id", "domain", "path", "signed_by", "reason"):
            if not str(entry.get(req, "")).strip():
                raise ValueError(f"deviations[{idx}] missing required non-empty field {req!r}")
    return entries


def find_deviation(
    deviations: list[dict[str, Any]],
    domain: str,
    json_path: str,
) -> dict[str, Any] | None:
    """Return matching signed deviation entry if domain and path pattern match."""
    for entry in deviations:
        if entry["domain"] in ("*", domain) and fnmatch.fnmatch(json_path, entry["path"]):
            return entry
    return None


def _within_tolerance(expected: float, actual: float, domain: str) -> bool:
    if math.isnan(expected) or math.isnan(actual):
        return math.isnan(expected) and math.isnan(actual)
    if math.isinf(expected) or math.isinf(actual):
        return expected == actual
    tol = DOMAIN_TOLERANCES[domain]
    diff = abs(expected - actual)
    if diff <= tol["abs"]:
        return True
    scale = max(abs(expected), abs(actual), 1.0)
    return diff <= tol["rel"] * scale


def compare_values(
    expected: Any,
    actual: Any,
    domain: str,
    deviations: list[dict[str, Any]],
    path: str = "$",
    oracle_root: Path | None = None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Recursively diff two canonicalized values returning (unexpected_diffs, excused_diffs)."""
    exp = canonicalize_value(expected, oracle_root)
    act = canonicalize_value(actual, oracle_root)
    unexpected: list[dict[str, Any]] = []
    excused: list[dict[str, Any]] = []

    def _record(p: str, kind: str, e_val: Any, a_val: Any) -> None:
        item = {"path": p, "kind": kind, "expected": e_val, "actual": a_val, "domain": domain}
        dev = find_deviation(deviations, domain, p)
        if dev is not None:
            item["deviation_id"] = dev["id"]
            item["signed_by"] = dev["signed_by"]
            excused.append(item)
        else:
            unexpected.append(item)

    def _walk(p: str, e: Any, a: Any) -> None:
        if isinstance(e, bool) or isinstance(a, bool):
            if type(e) is not type(a) or e != a:
                _record(p, "value_mismatch", e, a)
            return
        if isinstance(e, (int, float)) and isinstance(a, (int, float)):
            if not _within_tolerance(float(e), float(a), domain):
                _record(p, "numeric_mismatch", e, a)
            return
        if type(e) is not type(a):
            _record(p, "type_mismatch", e, a)
            return
        if isinstance(e, dict):
            ek = set(e.keys())
            ak = set(a.keys())
            for k in sorted(ek - ak):
                _record(f"{p}.{k}", "missing_key", e[k], None)
            for k in sorted(ak - ek):
                _record(f"{p}.{k}", "extra_key", None, a[k])
            for k in sorted(ek & ak):
                _walk(f"{p}.{k}", e[k], a[k])
            return
        if isinstance(e, list):
            if len(e) != len(a):
                _record(f"{p}.length", "length_mismatch", len(e), len(a))
            for idx in range(min(len(e), len(a))):
                _walk(f"{p}[{idx}]", e[idx], a[idx])
            return
        if e != a:
            _record(p, "value_mismatch", e, a)

    _walk(path, exp, act)
    return unexpected, excused


def evaluate_soak_bounds(
    metrics: dict[str, Any],
    deviations: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Validate observed soak metrics against the canonical 35-check SOAK_CHECK_BOUNDS."""
    unexpected: list[dict[str, Any]] = []
    excused: list[dict[str, Any]] = []
    for key in sorted(SOAK_CHECK_BOUNDS.keys()):
        if key not in metrics:
            continue
        spec = SOAK_CHECK_BOUNDS[key]
        val = metrics[key]
        target = spec["value"]
        op = spec["op"]
        ok = (
            (op == ">=" and val >= target)
            or (op == "<=" and val <= target)
            or (op == "<" and val < target)
            or (op == ">" and val > target)
            or (op == "==" and val == target)
        )
        if not ok:
            item = {
                "path": f"$.{key}",
                "kind": "soak_bound_violation",
                "expected": f"{op} {target}",
                "actual": val,
                "domain": "soak",
            }
            dev = find_deviation(deviations, "soak", item["path"])
            if dev is not None:
                item["deviation_id"] = dev["id"]
                item["signed_by"] = dev["signed_by"]
                excused.append(item)
            else:
                unexpected.append(item)
    return unexpected, excused


def _load_exporter_modules() -> tuple[Any, Any]:
    if str(TOOLS_DIR) not in sys.path:
        sys.path.insert(0, str(TOOLS_DIR))
    import export_data_summary  # type: ignore[import-not-found]
    import export_inventories  # type: ignore[import-not-found]

    return export_data_summary, export_inventories


def verify_manifest(oracle_root: Path, manifest_path: Path) -> dict[str, Any]:
    """Verify commit, fight_core_py.dll, assets/data aggregate hash, and all fixture SHA-256s."""
    if not manifest_path.is_file():
        raise ManifestDriftError(f"Missing oracle manifest: {manifest_path}")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    if manifest.get("schema_version") != 1:
        raise ManifestDriftError(f"Unsupported manifest schema_version: {manifest.get('schema_version')!r}")

    # 1. Verify git commit and clean working tree (no tracked or untracked modifications)
    proc = subprocess.run(
        ["git", "-C", str(oracle_root), "rev-parse", "HEAD"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if proc.returncode != 0:
        raise ManifestDriftError(f"git rev-parse HEAD failed for {oracle_root}: {proc.stderr.strip()}")
    actual_commit = proc.stdout.strip()
    if actual_commit != manifest["commit"]:
        raise ManifestDriftError(
            f"Oracle commit drift: expected {manifest['commit']}, got {actual_commit}"
        )
    status_proc = subprocess.run(
        ["git", "-C", str(oracle_root), "status", "--porcelain"],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if status_proc.returncode != 0:
        raise ManifestDriftError(
            f"git status --porcelain failed for {oracle_root}: {status_proc.stderr.strip()}"
        )
    if status_proc.stdout.strip():
        preview = "; ".join(line.strip() for line in status_proc.stdout.splitlines()[:5])
        raise ManifestDriftError(
            f"Oracle worktree is dirty (tracked or untracked changes in {oracle_root}): {preview}"
        )

    # 2. Verify fight_core_py.dll SHA-256
    dll_path = oracle_root / manifest["fight_core_py_dll_path"]
    if not dll_path.is_file():
        raise ManifestDriftError(f"Missing DLL: {dll_path}")
    actual_dll = sha256_file(dll_path)
    if actual_dll != str(manifest["fight_core_py_dll_sha256"]).upper():
        raise ManifestDriftError(
            f"fight_core_py.dll SHA-256 drift: expected {manifest['fight_core_py_dll_sha256']}, got {actual_dll}"
        )

    # 3. Verify aggregate assets/data SHA-256 & strict duplicate-key parse across all JSONs
    export_ds, _ = _load_exporter_modules()
    live_summary = export_ds.build_data_summary(oracle_root)
    if live_summary["total_files"] != manifest["assets_data_file_count"]:
        raise ManifestDriftError(
            f"assets/data file count drift: expected {manifest['assets_data_file_count']}, got {live_summary['total_files']}"
        )
    if live_summary["assets_data_sha256"] != str(manifest["assets_data_sha256"]).upper():
        raise ManifestDriftError(
            f"assets/data aggregate SHA-256 drift: expected {manifest['assets_data_sha256']}, got {live_summary['assets_data_sha256']}"
        )

    # 4. Verify every pinned fixture exists and matches SHA-256 & byte size
    for rel, info in sorted(manifest.get("fixtures", {}).items()):
        fp = REPO_ROOT / rel
        if not fp.is_file():
            raise ManifestDriftError(f"Missing pinned fixture: {rel}")
        actual_sha = sha256_file(fp)
        actual_size = fp.stat().st_size
        if actual_sha != str(info["sha256"]).upper():
            raise ManifestDriftError(f"Fixture SHA-256 drift for {rel}: expected {info['sha256']}, got {actual_sha}")
        if actual_size != int(info["size_bytes"]):
            raise ManifestDriftError(f"Fixture size drift for {rel}: expected {info['size_bytes']}, got {actual_size}")

    return {"manifest": manifest, "live_data_summary": live_summary}


def run_self_baseline(
    oracle_root: Path,
    manifest: dict[str, Any],
    live_summary: dict[str, Any],
    deviations: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[dict[str, Any]], dict[str, Any]]:
    """Recompute all fixtures live from oracle_root and diff against stored baselines."""
    _, export_inv = _load_exporter_modules()

    checks = [
        ("data_summary", REPO_ROOT / "v2/tests/sim-oracle-tests/fixtures/data_summary.json", live_summary),
        ("actions_inventory", REPO_ROOT / "v2/tests/sim-oracle-tests/fixtures/actions_inventory.json", export_inv.build_actions_inventory(oracle_root)),
        ("query_map", REPO_ROOT / "v2/tests/sim-oracle-tests/fixtures/query_map.json", export_inv.build_query_map(oracle_root)),
        ("esc_router_truth", REPO_ROOT / "v2/tests/sim-oracle-tests/fixtures/esc_router_truth.json", export_inv.build_esc_router_truth(oracle_root)),
        ("ui_contract", REPO_ROOT / "v2/tests/sim-oracle-tests/fixtures/ui_contract.json", export_inv.build_ui_contract(oracle_root)),
        ("coverage_summary", REPO_ROOT / "v2/parity/coverage_summary.json", export_inv.build_coverage_summary(oracle_root)),
    ]

    all_unexpected: list[dict[str, Any]] = []
    all_excused: list[dict[str, Any]] = []
    checked_fixtures: dict[str, dict[str, Any]] = {}

    # Also verify manifest w_meta matches live data_summary w_meta
    u_meta, e_meta = compare_values(
        manifest["w_meta"], live_summary["w_meta"], "exact", deviations, "$.manifest.w_meta", oracle_root
    )
    all_unexpected.extend(u_meta)
    all_excused.extend(e_meta)

    for label, path, live_payload in checks:
        stored = json.loads(path.read_text(encoding="utf-8"))
        u_diffs, e_diffs = compare_values(
            stored, live_payload, "exact", deviations, f"$.{label}", oracle_root
        )
        all_unexpected.extend(u_diffs)
        all_excused.extend(e_diffs)
        checked_fixtures[label] = {
            "unexpected_diffs": len(u_diffs),
            "excused_diffs": len(e_diffs),
        }

    return all_unexpected, all_excused, checked_fixtures


def _emit(payload: dict[str, Any], as_json: bool) -> None:
    if as_json:
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return
    status = "OK" if payload.get("ok") else "FAIL"
    print(f"[{status}] mode={payload.get('mode')} unexpected_diffs={payload.get('unexpected_diffs', 0)} excused={payload.get('excused_diffs', 0)}")
    if payload.get("error"):
        print(f"  error: {payload['error']}", file=sys.stderr)
    for diff in payload.get("diffs", [])[:20]:
        print(f"  diff {diff['path']} ({diff['kind']}): expected={diff['expected']!r} actual={diff['actual']!r}")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify oracle manifest and diff JSON outputs.")
    parser.add_argument("--oracle-root", type=Path, default=DEFAULT_ORACLE_ROOT)
    parser.add_argument("--manifest", type=Path, default=DEFAULT_MANIFEST)
    parser.add_argument("--deviations", type=Path, default=DEFAULT_DEVIATIONS)
    parser.add_argument("--self-baseline", action="store_true")
    parser.add_argument("--compare", nargs=2, metavar=("EXPECTED", "ACTUAL"))
    parser.add_argument("--domain", choices=sorted(DOMAIN_TOLERANCES.keys()), default="exact")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args(argv)

    mode = "self-baseline" if args.self_baseline else ("compare" if args.compare else "verify-only")
    oracle_root = args.oracle_root.resolve()

    try:
        verified = verify_manifest(oracle_root, args.manifest.resolve())
        deviations = load_deviations(args.deviations.resolve())
    except ManifestDriftError as exc:
        _emit({"ok": False, "mode": mode, "manifest_verified": False, "exit_code": 2, "error": str(exc)}, args.json)
        return 2
    except Exception as exc:  # noqa: BLE001
        _emit({"ok": False, "mode": mode, "manifest_verified": False, "exit_code": 3, "error": str(exc)}, args.json)
        return 3

    manifest = verified["manifest"]
    live_summary = verified["live_data_summary"]

    try:
        if args.self_baseline:
            unexpected, excused, checked = run_self_baseline(oracle_root, manifest, live_summary, deviations)
            ok = len(unexpected) == 0
            pinned_fixtures = sorted(manifest.get("fixtures", {}).keys())
            payload = {
                "ok": ok,
                "mode": mode,
                "manifest_verified": True,
                "manifest_fixtures_verified": len(pinned_fixtures),
                "manifest_fixtures_sha_verified": pinned_fixtures,
                "tag": manifest["tag"],
                "commit": manifest["commit"],
                "assets_data_file_count": live_summary["total_files"],
                "assets_data_sha256": live_summary["assets_data_sha256"],
                "soak_checks_defined": len(SOAK_CHECK_BOUNDS),
                "fixtures_checked": checked,
                "unexpected_diffs": len(unexpected),
                "excused_diffs": len(excused),
                "diffs": unexpected,
                "excused": excused,
            }
            _emit(payload, args.json)
            return 0 if ok else 1

        if args.compare:
            exp_doc = json.loads(Path(args.compare[0]).read_text(encoding="utf-8"))
            act_doc = json.loads(Path(args.compare[1]).read_text(encoding="utf-8"))
            if args.domain == "soak" and isinstance(act_doc, dict) and isinstance(exp_doc, dict) and exp_doc.get("_mode") == "bounds":
                unexpected, excused = evaluate_soak_bounds(act_doc, deviations)
            else:
                unexpected, excused = compare_values(exp_doc, act_doc, args.domain, deviations, "$", oracle_root)
            ok = len(unexpected) == 0
            payload = {
                "ok": ok,
                "mode": mode,
                "domain": args.domain,
                "manifest_verified": True,
                "unexpected_diffs": len(unexpected),
                "excused_diffs": len(excused),
                "diffs": unexpected,
                "excused": excused,
            }
            _emit(payload, args.json)
            return 0 if ok else 1

        pinned_fixtures = sorted(manifest.get("fixtures", {}).keys())
        payload = {
            "ok": True,
            "mode": mode,
            "manifest_verified": True,
            "manifest_fixtures_verified": len(pinned_fixtures),
            "manifest_fixtures_sha_verified": pinned_fixtures,
            "tag": manifest["tag"],
            "commit": manifest["commit"],
            "assets_data_file_count": live_summary["total_files"],
            "assets_data_sha256": live_summary["assets_data_sha256"],
            "soak_checks_defined": len(SOAK_CHECK_BOUNDS),
            "unexpected_diffs": 0,
            "excused_diffs": 0,
        }
        _emit(payload, args.json)
        return 0
    except Exception as exc:  # noqa: BLE001
        _emit({"ok": False, "mode": mode, "manifest_verified": True, "exit_code": 3, "error": str(exc)}, args.json)
        return 3


if __name__ == "__main__":
    raise SystemExit(main())
