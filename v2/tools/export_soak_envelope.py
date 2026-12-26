#!/usr/bin/env python3
"""Extract the canonical 35-check soak envelope and baseline bounds for v2 parity gates.

Reads:
  - reports/rebench_w10_clean_800s.json
  - production/qa/evidence/grand-sim-v2/cycle15-reports/*.json

Writes:
  - v2/tests/sim-oracle-tests/fixtures/soak_envelope.json

Usage:
  python -I v2/tools/export_soak_envelope.py
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_REBENCH = REPO_ROOT / "reports" / "rebench_w10_clean_800s.json"
DEFAULT_CYCLE15_DIR = (
    REPO_ROOT / "production" / "qa" / "evidence" / "grand-sim-v2" / "cycle15-reports"
)
DEFAULT_OUT = (
    REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "fixtures" / "soak_envelope.json"
)

EXPECTED_PASS_CHECK_COUNT = 35

# Explicit semantic bounds derived from Blueprint §5.2 / §7 and check key names.
PASS_CHECK_NOTES: dict[str, dict[str, Any]] = {
    "pass_all_cast_pacing": {"metric": "cast_pacing", "rule": "all cast beats meet pacing bounds"},
    "pass_all_checkpoints_utf8_le_45mib": {"metric": "save_utf8_mib", "op": "<=", "bound": 45.0},
    "pass_all_phase2_gates": {"metric": "phase2_aggregate", "rule": "all phase2 sub-gates pass"},
    "pass_annual_series_gz_lt_25600": {"metric": "annual_series_gz_bytes", "op": "<", "bound": 25600},
    "pass_arc_timeout_lt_10pct": {"metric": "arc_timeout_pct", "op": "<", "bound": 10.0},
    "pass_band": {"metric": "census_realm_band", "rule": "realm population within configured target band"},
    "pass_distinct_kinds_ge_6": {"metric": "cast_100y_distinct_kinds_mean", "op": ">=", "bound": 6.0},
    "pass_dynamic_eras_cadence": {"metric": "dynamic_eras_cadence", "rule": "era transitions meet cadence target"},
    "pass_dynamic_eras_distinct_ge_3": {"metric": "dynamic_eras_distinct", "op": ">=", "bound": 3},
    "pass_dynamic_eras_ge_3": {"metric": "dynamic_eras_total", "op": ">=", "bound": 3},
    "pass_dynamic_eras_post_1350_ge_1": {"metric": "dynamic_eras_post_1350", "op": ">=", "bound": 1},
    "pass_entropy_ge_0_85": {"metric": "narrative_entropy", "op": ">=", "bound": 0.85},
    "pass_exact_dup_le_0_015": {"metric": "exact_dup_ratio", "op": "<=", "bound": 0.015},
    "pass_great_power_shifts_ge_2": {"metric": "great_power_shifts", "op": ">=", "bound": 2},
    "pass_great_sect_cap_le_9": {"metric": "great_sect_count", "op": "<=", "bound": 9},
    "pass_gzip_le_12mib": {"metric": "save_gzip_mib", "op": "<=", "bound": 12.0},
    "pass_ht_turnover_ge_2": {"metric": "hoa_than_turnover", "op": ">=", "bound": 2},
    "pass_load_le_2s": {"metric": "save_load_s", "op": "<=", "bound": 2.0},
    "pass_macro_floor": {"metric": "macro_headline_floor", "rule": "macro headlines meet minimum floor"},
    "pass_memories_ge_6": {"metric": "memories_count", "op": ">=", "bound": 6},
    "pass_per_50y_band_12_28": {"metric": "auto_pause_per_50y", "op": "in", "bound": [12, 28]},
    "pass_permanent_ruins_ge_2": {"metric": "permanent_ruins", "op": ">=", "bound": 2},
    "pass_pool_cover_ge_2s": {"metric": "pool_min_seasons_cover", "op": ">=", "bound": 2.0},
    "pass_prose_en": {"metric": "prose_qa_en", "rule": "English prose passes hygiene checks"},
    "pass_prose_vi": {"metric": "prose_qa_vi", "rule": "Vietnamese prose passes hygiene checks"},
    "pass_target_band": {"metric": "auto_pause_target_band", "rule": "auto-pause cadence in preset target band"},
    "pass_top10_stem_le_0_08": {"metric": "top10_stem_ratio", "op": "<=", "bound": 0.08},
    "pass_ttdb_stored_le_25mib": {"metric": "save_ttdb_stored_mib", "op": "<=", "bound": 25.0},
    "pass_utf8_le_25mib": {"metric": "save_utf8_mib", "op": "<=", "bound": 25.0},
    "pass_utf8_le_45mib": {"metric": "save_utf8_mib", "op": "<=", "bound": 45.0},
    "pass_war_decl_repeat_le_1": {"metric": "war_decl_repeat", "op": "<=", "bound": 1},
    "pass_war_ended_in_top50": {"metric": "war_ended_in_top50", "rule": "at least one ended war in top-50 headlines"},
    "pass_watched_cast_pacing": {"metric": "watched_cast_pacing", "rule": "watched cast beats meet pacing bounds"},
    "pass_zero_relationship_violations": {"metric": "relationship_violations", "op": "==", "bound": 0},
    "pass_zero_violations": {"metric": "semantic_ledger_violations", "op": "==", "bound": 0},
}


def find_pass_leaves(obj: Any, prefix: str = "") -> list[tuple[str, Any]]:
    """Recursively collect every (dotted_path, value) whose dict key starts with 'pass_'."""
    out: list[tuple[str, Any]] = []
    if isinstance(obj, dict):
        for k in sorted(obj.keys()):
            v = obj[k]
            path = f"{prefix}.{k}" if prefix else str(k)
            if isinstance(k, str) and k.startswith("pass_"):
                out.append((path, v))
            if isinstance(v, (dict, list)):
                out.extend(find_pass_leaves(v, path))
    elif isinstance(obj, list):
        for idx, item in enumerate(obj):
            out.extend(find_pass_leaves(item, f"{prefix}[{idx}]"))
    return out


def summarize_save_checkpoints(ckpts: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {}
    for ck_name in sorted(ckpts.keys()):
        ck = ckpts[ck_name]
        if not isinstance(ck, dict):
            continue
        out[ck_name] = {
            k: ck.get(k)
            for k in (
                "save_version",
                "gzip_bytes",
                "gzip_mib",
                "utf8_bytes",
                "utf8_mib",
                "ttdb_stored_bytes",
                "ttdb_stored_mib",
                "compression_ratio",
                "save_s",
                "load_s",
                "load_ms",
                "load_ok",
                "active_arcs_live",
                "active_arcs_loaded",
            )
            if k in ck
        }
    return out


def extract_envelope(rebench_path: Path, cycle15_dir: Path) -> dict[str, Any]:
    rebench = json.loads(rebench_path.read_text(encoding="utf-8"))
    rebench_leaves = find_pass_leaves(rebench)

    # Aggregate pass_* across rebench and all cycle15 JSON reports.
    by_key: dict[str, dict[str, Any]] = {}

    def ensure_key(key: str) -> dict[str, Any]:
        if key not in by_key:
            by_key[key] = {
                "key": key,
                "paths": [],
                "rebench_values": {},
                "spec": PASS_CHECK_NOTES.get(key, {}),
                "cycle15_true_count": 0,
                "cycle15_false_count": 0,
                "cycle15_null_count": 0,
                "cycle15_failing_reports": [],
            }
        return by_key[key]

    for dotted, val in rebench_leaves:
        key = dotted.split(".")[-1]
        entry = ensure_key(key)
        if dotted not in entry["paths"]:
            entry["paths"].append(dotted)
        entry["rebench_values"][dotted] = val

    cycle15_files = sorted(cycle15_dir.glob("*.json"))
    cycle15_reports_meta: list[dict[str, Any]] = []
    for path in cycle15_files:
        try:
            doc = json.loads(path.read_text(encoding="utf-8"))
        except Exception as exc:
            raise RuntimeError(f"Failed parsing {path}: {exc}") from exc
        if not isinstance(doc, dict):
            continue
        leaves = find_pass_leaves(doc)
        if not leaves:
            continue
        seen_keys_in_doc: dict[str, list[Any]] = {}
        for dotted, val in leaves:
            key = dotted.split(".")[-1]
            entry = ensure_key(key)
            if dotted not in entry["paths"]:
                entry["paths"].append(dotted)
            seen_keys_in_doc.setdefault(key, []).append(val)
        for key, vals in seen_keys_in_doc.items():
            entry = by_key[key]
            # Per-report rollup: False if any non-null instance is False; None if all None; else True.
            non_null = [v for v in vals if v is not None]
            if any(v is False for v in non_null):
                entry["cycle15_false_count"] += 1
                entry["cycle15_failing_reports"].append(path.name)
            elif non_null and all(v is True for v in non_null):
                entry["cycle15_true_count"] += 1
            else:
                entry["cycle15_null_count"] += 1

        perf = doc.get("performance", {}) if isinstance(doc.get("performance"), dict) else {}
        wt = perf.get("world_ticker_total_ms", {}) if isinstance(perf.get("world_ticker_total_ms"), dict) else {}
        cycle15_reports_meta.append(
            {
                "file": path.name,
                "preset": doc.get("preset"),
                "mode": doc.get("mode", doc.get("start_mode")),
                "seed": doc.get("seed"),
                "seasons": doc.get("seasons"),
                "ratings_on": doc.get("ratings_on"),
                "money_gap_max_abs": doc.get("money_gap_max_abs"),
                "world_ticker_mean_ms": wt.get("mean"),
                "world_ticker_p99_ms": wt.get("p99"),
                "wall_s": doc.get("wall_s"),
                "pass_key_count": len(seen_keys_in_doc),
            }
        )

    distinct_keys = sorted(by_key.keys())
    for k in distinct_keys:
        by_key[k]["paths"] = sorted(by_key[k]["paths"])
        by_key[k]["cycle15_failing_reports"] = sorted(by_key[k]["cycle15_failing_reports"])

    perf_r = rebench.get("performance", {}) if isinstance(rebench.get("performance"), dict) else {}
    wt_r = perf_r.get("world_ticker_total_ms", {}) if isinstance(perf_r.get("world_ticker_total_ms"), dict) else {}
    obs_r = perf_r.get("observer_step_wall_ms", {}) if isinstance(perf_r.get("observer_step_wall_ms"), dict) else {}

    # Compute numeric bounds observed across cycle15 passing runs.
    max_money_gap_observed = rebench.get("money_gap_max_abs", 0.0) or 0.0
    for m in cycle15_reports_meta:
        mg = m.get("money_gap_max_abs")
        if isinstance(mg, (int, float)):
            max_money_gap_observed = max(max_money_gap_observed, float(mg))

    census = rebench.get("census", {}) if isinstance(rebench.get("census"), dict) else {}
    arcs = rebench.get("arcs_concurrency", {}) if isinstance(rebench.get("arcs_concurrency"), dict) else {}
    ap = rebench.get("auto_pause_audit", {}) if isinstance(rebench.get("auto_pause_audit"), dict) else {}
    bio = (
        rebench.get("biography_relationship_integrity", {})
        if isinstance(rebench.get("biography_relationship_integrity"), dict)
        else {}
    )
    sem = rebench.get("semantic_ledger_audit", {}) if isinstance(rebench.get("semantic_ledger_audit"), dict) else {}
    g2 = rebench.get("grand_sim_v2_gates", {}) if isinstance(rebench.get("grand_sim_v2_gates"), dict) else {}

    payload: dict[str, Any] = {
        "schema_version": 1,
        "source_rebench": rebench_path.relative_to(REPO_ROOT).as_posix(),
        "source_cycle15_dir": cycle15_dir.relative_to(REPO_ROOT).as_posix(),
        "cycle15_soak_reports_scanned": len(cycle15_reports_meta),
        "distinct_pass_check_count": len(distinct_keys),
        "distinct_pass_checks": distinct_keys,
        "pass_checks": {k: by_key[k] for k in distinct_keys},
        "invariants": {
            "ratings_mode_required": "on",
            "money_gap_max_abs": 1e-5,
            "money_gap_observed_max_abs": max_money_gap_observed,
            "save_reload_continue_bit_identical": True,
            "reloaded_vs_reloaded_bit_identical": True,
            "relationship_violations_max": 0,
            "semantic_ledger_violations_max": 0,
        },
        "v2_split_budgets": {
            "soak_800s_ratings_off_s_max": 2.0,
            "soak_800s_compact_s_max": 5.0,
            "soak_800s_full_scale_s_target_range": [12.0, 15.0],
            "soak_800s_full_scale_ratings_stress_budget": 6000,
            "live_ratings_budget_reported_separately": 2400,
            "world_ticker_mean_ms_max": 10.0,
            "world_ticker_p99_ms_max": 20.0,
            "y200_save_ms_max": 100.0,
            "y200_load_ms_max": 100.0,
            "headless_rss_mib_max": 300.0,
            "desktop_tree_rss_mib_max": 1400.0,
            "fast_suite_nextest_s_max": 15.0,
        },
        "godot_baseline_rebench_w10_clean": {
            "git_head": rebench.get("git_head"),
            "git_short_commit": rebench.get("git_short_commit"),
            "godot_version": rebench.get("godot_version"),
            "backend": rebench.get("backend"),
            "build_kind": rebench.get("build_kind"),
            "mode": rebench.get("mode"),
            "preset": rebench.get("preset"),
            "seed": rebench.get("seed"),
            "start_year": rebench.get("start_year"),
            "end_year": rebench.get("end_year"),
            "seasons": rebench.get("seasons"),
            "ratings_on": rebench.get("ratings_on"),
            "ratings_bg": rebench.get("ratings_bg"),
            "sim_projection_hash": rebench.get("sim_projection_hash"),
            "w_npc_arcs_hash": rebench.get("w_npc_arcs_hash"),
            "money_gap_max_abs": rebench.get("money_gap_max_abs"),
            "wall_s": rebench.get("wall_s"),
            "wall_breakdown_s": rebench.get("wall_breakdown_s"),
            "world_ticker_total_ms": wt_r,
            "observer_step_wall_ms": obs_r,
            "census_bounds": {
                "living_min": census.get("living_min"),
                "living_max": census.get("living_max"),
                "nguyen_anh_min": census.get("nguyen_anh_min"),
                "nguyen_anh_max": census.get("nguyen_anh_max"),
                "hoa_than_min": census.get("hoa_than_min"),
                "hoa_than_max": census.get("hoa_than_max"),
                "money_gap_gt_1e5_seasons": census.get("money_gap_gt_1e5_seasons"),
                "pool_below_2s_count": census.get("pool_below_2s_count"),
                "pool_min_seasons_cover": census.get("pool_min_seasons_cover"),
            },
            "arcs_summary": {
                "bootstrap_active": arcs.get("bootstrap_active"),
                "active_at_end": arcs.get("active_at_end"),
                "arc_climax_total": arcs.get("arc_climax_total"),
                "arc_duels_total": arcs.get("arc_duels_total"),
                "agency_deaths_total": arcs.get("agency_deaths_total"),
                "below_60_seasons": arcs.get("below_60_seasons"),
            },
            "auto_pause_summary": {
                "preset": ap.get("preset"),
                "pauses_total": ap.get("pauses_total"),
                "pauses_per_50y": ap.get("pauses_per_50y"),
                "min_pauses_per_50y_window": ap.get("min_pauses_per_50y_window"),
                "max_pauses_per_50y_window": ap.get("max_pauses_per_50y_window"),
                "pass_per_50y_band_12_28": ap.get("pass_per_50y_band_12_28"),
                "pass_target_band": ap.get("pass_target_band"),
            },
            "biography_relationship_integrity": bio,
            "semantic_ledger_audit": {
                k: v for k, v in sem.items() if k != "samples"
            },
            "grand_sim_v2_gates_summary": {
                k: g2.get(k)
                for k in (
                    "ac_na_19",
                    "arc_climax_total",
                    "kd_checkpoints_in_band",
                    "kd_checkpoints_total",
                    "kd_seasonal_min",
                    "kd_seasonal_max",
                    "na_seasonal_min",
                    "na_seasonal_max",
                    "money_gap_gt_1e5_seasons",
                    "money_gap_max_abs",
                    "pass_pool_cover_ge_2s",
                    "phase1_gates",
                    "phase2_gates",
                )
                if k in g2
            },
            "save_checkpoints": summarize_save_checkpoints(
                rebench.get("save_checkpoints", {}) if isinstance(rebench.get("save_checkpoints"), dict) else {}
            ),
            "save_reload_continue_bit_identical": rebench.get("save_reload_continue_bit_identical"),
            "reloaded_vs_reloaded_bit_identical": rebench.get("reloaded_vs_reloaded_bit_identical"),
        },
        "cycle15_reports": cycle15_reports_meta,
    }

    if len(distinct_keys) != EXPECTED_PASS_CHECK_COUNT:
        raise AssertionError(
            f"Expected {EXPECTED_PASS_CHECK_COUNT} distinct pass_* keys, found {len(distinct_keys)}: {distinct_keys}"
        )
    return payload


def main() -> int:
    parser = argparse.ArgumentParser(description="Export 35-check soak envelope fixture.")
    parser.add_argument("--rebench", type=Path, default=DEFAULT_REBENCH)
    parser.add_argument("--cycle15-dir", type=Path, default=DEFAULT_CYCLE15_DIR)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args()

    payload = extract_envelope(args.rebench.resolve(), args.cycle15_dir.resolve())
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")

    failing_in_rebench = [
        k
        for k, entry in payload["pass_checks"].items()
        if any(v is False for v in entry["rebench_values"].values())
    ]
    print(f"Wrote {args.out}")
    print(f"  distinct_pass_checks: {payload['distinct_pass_check_count']}")
    print(f"  cycle15_soak_reports_scanned: {payload['cycle15_soak_reports_scanned']}")
    print(f"  money_gap_observed_max_abs: {payload['invariants']['money_gap_observed_max_abs']:.6e}")
    print(f"  rebench_false_checks ({len(failing_in_rebench)}): {failing_in_rebench}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
