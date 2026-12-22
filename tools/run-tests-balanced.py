#!/usr/bin/env python3
"""Boot-aware LPT load-balanced GdUnit4 test runner.

Accepts any mix of test files, directories, or --all, reads historical timings
from reports/test-times.tsv, and bin-packs tests into balanced parallel Godot
worker buckets to minimize wall-clock time while amortizing Godot boot overhead.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import importlib.util
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import uuid
from pathlib import Path
from typing import Any, Iterable, Optional

DEFAULT_JOBS = 8
MAX_JOBS = 8
MAX_HIGH_JOBS = 64
EXIT_FLAKY_RETRY = 3
DEFAULT_TIMEOUT = 600
DEFAULT_BOOT_SECS = 3.5
DEFAULT_UNKNOWN_BODY = 12.0
DEFAULT_UNKNOWN_INTEGRATION_BODY = 45.0
DEFAULT_MAX_UNKNOWN_PER_BUCKET = 1
DEFAULT_MAX_UNKNOWN_UNIT_PER_BUCKET = 4
DEFAULT_MAX_PER_BUCKET = 24
DEFAULT_SCAN_DIRS = ("tests/unit", "tests/integration", "tests/parity")
TIER_SCAN_DIRS: dict[str, tuple[str, ...]] = {
    "all": DEFAULT_SCAN_DIRS,
    "unit": ("tests/unit",),
    "integration": ("tests/integration",),
    "parity": ("tests/parity",),
    "fast": ("tests/unit", "tests/parity"),
}
FAST_LOGIC_MANIFEST_REL_PATH = "tests/fast_logic_manifest.txt"
FAST_TIER_MAX_SECS = 10.0
TIMES_REL_PATH = "reports/test-times.tsv"
LAST_FAILURES_REL_PATH = "reports/.last-failures.txt"
DEFAULT_WIN_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"
MIN_BODY_SECS = 0.15
BOOT_PENALTY_FACTOR = 0.45

CHANGED_HUB_BASENAMES: frozenset[str] = frozenset(
    {
        "game_data.gd",
        "world_db.gd",
        "game_session.gd",
        "test_fixtures.gd",
        "dao_test_suite.gd",
        "data_registry.gd",
    }
)
DEFAULT_CHANGED_HUB_FANOUT = 40
DEFAULT_CHANGED_GLOBAL_HUB_FANOUT = 100

_ACTIVE_PROCS_LOCK = threading.Lock()
_ACTIVE_PROCS: set[subprocess.Popen] = set()

SHARD_RE = re.compile(r"^##\s*test-shards:\s*(\d+)", re.MULTILINE)
ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[a-zA-Z]")
RUN_SUITE_RE = re.compile(r"Run Test Suite:\s*(res://\S+)")
SUITE_STATS_RE = re.compile(
    r"Statistics:\s*(\d+)\s+test cases\s*\|\s*(\d+)\s+errors\s*\|\s*(\d+)\s+failures\s*\|"
    r"\s*(\d+)\s+flaky\s*\|\s*(\d+)\s+skipped\s*\|\s*(\d+)\s+orphans\s*\|\s*"
    r"([A-Z]+(?:\s*\([^)]*\))?)\s*(.*)"
)
OVERALL_SUMMARY_RE = re.compile(
    r"Overall Summary:\s*(\d+)\s+test cases\s*\|\s*(\d+)\s+errors\s*\|\s*(\d+)\s+failures\s*\|"
    r"\s*(\d+)\s+flaky\s*\|\s*(\d+)\s+skipped\s*\|\s*(\d+)\s+orphans"
)
ELAPSED_TOKEN_RE = re.compile(r"(\d+)\s*(h|min|ms|s)\b")
MSYS_DRIVE_RE = re.compile(r"^/([a-zA-Z])/(.*)$")
NOISE_LINE_RE = re.compile(r"remote port number must be|Remote Debugger: Unable to connect")
FAILURE_DETAIL_RE = re.compile(
    r"\bFAILED\b|SCRIPT ERROR|Parse Error|Abnormal exit|\bERROR:|USER ERROR:|"
    r"Expecting:|expected|at '.*\.gd:|Script errors were detected|"
    r"WARNING:|orphan|Detected \d+ orphan"
)


@dataclasses.dataclass(frozen=True)
class TestUnit:
    key: str
    path: str
    shard: Optional[str]
    recorded_secs: Optional[float]
    body_secs: float
    is_known: bool


@dataclasses.dataclass
class Bucket:
    index: int
    units: list[TestUnit]
    est_secs: float
    pinned: bool = False
    shard: Optional[str] = None


@dataclasses.dataclass(frozen=True)
class SuiteResult:
    path: str
    cases: int
    errors: int
    failures: int
    flaky: int
    skipped: int
    orphans: int
    status: str
    elapsed_secs: Optional[float]


@dataclasses.dataclass
class BucketResult:
    bucket: Bucket
    returncode: int
    timed_out: bool
    wall_secs: float
    cases: int
    errors: int
    failures: int
    flaky: int
    skipped: int
    orphans: int
    has_summary: bool
    no_tests_found: bool
    summary_line: str
    suite_results: dict[str, SuiteResult]
    failure_lines: list[str]
    log_path: str
    passed: bool


def strip_ansi(text: str) -> str:
    return ANSI_RE.sub("", text)


def normalize_godot_path(raw: str, is_windows: Optional[bool] = None) -> str:
    if is_windows is None:
        is_windows = os.name == "nt"
    if is_windows:
        m = MSYS_DRIVE_RE.match(raw)
        if m:
            return f"{m.group(1).upper()}:/{m.group(2)}"
    return raw


def resolve_godot_console(cli_override: Optional[str]) -> str:
    if cli_override:
        return normalize_godot_path(cli_override)
    env_val = os.environ.get("GODOT_CONSOLE", "").strip()
    if env_val:
        return normalize_godot_path(env_val)
    if os.name == "nt":
        return DEFAULT_WIN_GODOT
    return "godot"


def normalize_rel_path(raw: str, root: Path) -> str:
    s = raw.strip().replace("\\", "/")
    if s.startswith("res://"):
        s = s[len("res://") :]
    while s.startswith("./"):
        s = s[2:]
    s = s.rstrip("/")
    p = Path(s)
    if p.is_absolute():
        try:
            s = p.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            pass
    return s


def load_test_times(times_path: Path) -> dict[str, float]:
    times: dict[str, float] = {}
    if not times_path.is_file():
        return times
    for line in times_path.read_text(encoding="utf-8", errors="replace").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        parts = stripped.split("\t")
        if len(parts) < 2:
            continue
        key = parts[0].strip().replace("\\", "/")
        try:
            val = float(parts[1].strip())
        except ValueError:
            continue
        if val >= 0.0:
            times[key] = val
    return times


def prune_stale_entries(
    ordered: list[tuple[str, str]],
    root: Optional[Path] = None,
    prune_missing: bool = False,
) -> tuple[list[tuple[str, str]], list[str]]:
    sharded_bases = {k.split("@", 1)[0] for k, _ in ordered if "@" in k}
    kept: list[tuple[str, str]] = []
    pruned: list[str] = []
    shard_counts: dict[str, int] = {}
    for k, v in ordered:
        if "@" not in k and k in sharded_bases:
            pruned.append(k)
            continue
        if prune_missing and root is not None:
            if "@" in k:
                base, spec = k.split("@", 1)
                full = root / base
                if not full.is_file():
                    pruned.append(k)
                    continue
                if base not in shard_counts:
                    shard_counts[base] = detect_shards(full)
                expected_n = shard_counts[base]
                valid_spec = False
                if "/" in spec:
                    parts = spec.split("/", 1)
                    if parts[0].isdigit() and parts[1].isdigit():
                        idx_v, total_v = int(parts[0]), int(parts[1])
                        valid_spec = (total_v == expected_n and expected_n > 1 and 0 <= idx_v < total_v)
                if not valid_spec:
                    pruned.append(k)
                    continue
            else:
                full = root / k
                if not full.is_file():
                    pruned.append(k)
                    continue
                if k not in shard_counts:
                    shard_counts[k] = detect_shards(full)
                if shard_counts[k] > 1:
                    pruned.append(k)
                    continue
        kept.append((k, v))
    return kept, pruned


def save_test_times_atomic(
    times_path: Path,
    updates: dict[str, float | int],
    prune_superseded: bool = True,
    root: Optional[Path] = None,
    prune_missing: bool = False,
) -> list[str]:
    if not updates and not prune_missing:
        return []
    times_path.parent.mkdir(parents=True, exist_ok=True)
    ordered: list[tuple[str, str]] = []
    seen: dict[str, int] = {}
    if times_path.is_file():
        for line in times_path.read_text(encoding="utf-8", errors="replace").splitlines():
            parts = line.rstrip("\r\n").split("\t")
            if len(parts) >= 2:
                k = parts[0]
                v = parts[1]
                if k in seen:
                    ordered[seen[k]] = (k, v)
                else:
                    seen[k] = len(ordered)
                    ordered.append((k, v))
    for k, secs in updates.items():
        val_str = f"{max(0.01, float(secs)):.2f}"
        if k in seen:
            ordered[seen[k]] = (k, val_str)
        else:
            seen[k] = len(ordered)
            ordered.append((k, val_str))
    pruned: list[str] = []
    if prune_superseded or prune_missing:
        ordered, pruned = prune_stale_entries(ordered, root=root, prune_missing=prune_missing)
    if not updates and not pruned:
        return []
    tmp_name = f".{times_path.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp"
    tmp_path = times_path.parent / tmp_name
    content = "".join(f"{k}\t{v}\n" for k, v in ordered)
    tmp_path.write_text(content, encoding="utf-8", newline="\n")
    try:
        os.replace(tmp_path, times_path)
    except Exception:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass
        raise
    return pruned


def detect_shards(file_path: Path) -> int:
    try:
        text = file_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return 1
    m = SHARD_RE.search(text)
    if not m:
        return 1
    n = int(m.group(1))
    return n if n > 1 else 1


def discover_test_files(
    root: Path,
    targets: list[str],
    run_all: bool,
    scan_dirs: Iterable[str] = DEFAULT_SCAN_DIRS,
) -> list[str]:
    discovered: list[str] = []
    seen: set[str] = set()

    def add_path(rel: str) -> None:
        if rel not in seen:
            seen.add(rel)
            discovered.append(rel)

    if run_all:
        for base in scan_dirs:
            base_dir = root / base
            if base_dir.is_dir():
                for f in sorted(base_dir.rglob("*_test.gd")):
                    if f.is_file():
                        add_path(f.relative_to(root).as_posix())

    for raw in targets:
        rel = normalize_rel_path(raw, root)
        if not rel:
            raise FileNotFoundError(f"Empty test path argument: {raw!r}")
        full = root / rel
        if not full.exists():
            raise FileNotFoundError(f"Test path not found: {raw} (resolved to {full})")
        if full.is_dir():
            for f in sorted(full.rglob("*_test.gd")):
                if f.is_file():
                    add_path(f.relative_to(root).as_posix())
        elif full.is_file():
            add_path(full.relative_to(root).as_posix())
        else:
            raise FileNotFoundError(f"Unsupported test path: {raw}")

    return discovered


def is_integration_path(rel: str) -> bool:
    norm = rel.replace("\\", "/")
    return norm.startswith("tests/integration/") or "/tests/integration/" in norm


def default_unknown_body_for(
    rel: str,
    unknown_body: float = DEFAULT_UNKNOWN_BODY,
    unknown_integration_body: float = DEFAULT_UNKNOWN_INTEGRATION_BODY,
) -> float:
    if is_integration_path(rel):
        return unknown_integration_body
    return unknown_body


def effective_recorded_secs(rel: str, times: dict[str, float]) -> Optional[float]:
    if rel in times:
        return times[rel]
    prefix = f"{rel}@"
    shard_vals = [v for k, v in times.items() if k.startswith(prefix)]
    if shard_vals:
        return sum(shard_vals)
    return None


def resolve_domain_targets(
    root: Path,
    domain_csv: str,
    tier: Optional[str] = None,
) -> list[str]:
    targets: list[str] = []
    seen: set[str] = set()
    domains = [d.strip().strip("/\\") for d in domain_csv.split(",") if d.strip()]
    if not domains:
        raise FileNotFoundError(f"Empty --domain specification: {domain_csv!r}")
    for d in domains:
        matched: list[str] = []
        if d == "parity":
            if tier in (None, "all", "parity", "fast") and (root / "tests/parity").is_dir():
                matched.append("tests/parity")
        else:
            if tier in (None, "all", "unit", "fast") and (root / "tests/unit" / d).is_dir():
                matched.append(f"tests/unit/{d}")
            if tier in (None, "all", "integration") and (root / "tests/integration" / d).is_dir():
                matched.append(f"tests/integration/{d}")
        if not matched:
            raise FileNotFoundError(
                f"Unknown test domain {d!r}: no matching directory under tests/unit/{d} or tests/integration/{d}"
            )
        for m in matched:
            if m not in seen:
                seen.add(m)
                targets.append(m)
    return targets


def filter_fast_tier(
    files: list[str],
    times: dict[str, float],
    max_secs: float = FAST_TIER_MAX_SECS,
) -> list[str]:
    out: list[str] = []
    for rel in files:
        norm = rel.replace("\\", "/")
        rec = effective_recorded_secs(norm, times)
        if rec is not None:
            if rec <= max_secs:
                out.append(rel)
        elif norm.startswith("tests/unit/"):
            out.append(rel)
    return out


def filter_by_max_secs(
    files: list[str],
    times: dict[str, float],
    max_secs: float,
    keep_unrecorded_unit: bool = True,
) -> list[str]:
    out: list[str] = []
    for rel in files:
        norm = rel.replace("\\", "/")
        rec = effective_recorded_secs(norm, times)
        if rec is not None:
            if rec <= max_secs:
                out.append(rel)
        elif keep_unrecorded_unit and norm.startswith("tests/unit/"):
            out.append(rel)
    return out


def _load_qa_module(name: str) -> Any:
    """Load a sibling module from `tools/qa/<name>.py` safely even under `python -I`."""
    mod_name = f"_rtb_qa_{name}"
    existing = sys.modules.get(mod_name)
    if existing is not None:
        return existing
    mod_path = Path(__file__).resolve().parent / "qa" / f"{name}.py"
    spec = importlib.util.spec_from_file_location(mod_name, mod_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Could not load {mod_path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


def load_manifest_files(root: Path, manifest_path: Path) -> list[str]:
    """Load test suite paths from a curated manifest file, ignoring blank lines and `#` comments."""
    if not manifest_path.is_file():
        raise FileNotFoundError(f"Test manifest not found: {manifest_path}")
    loaded: list[str] = []
    seen: set[str] = set()
    for line in manifest_path.read_text(encoding="utf-8", errors="replace").splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        rel = normalize_rel_path(stripped, root)
        if not rel or rel in seen:
            continue
        if (root / rel).is_file():
            seen.add(rel)
            loaded.append(rel)
        else:
            print(f"[WARN] manifest entry missing and skipped: {rel}", file=sys.stderr)
    return loaded


def get_git_changed_files(root: Path, ref: str = "") -> list[str]:
    changed: list[str] = []
    seen: set[str] = set()

    def _add(raw: str) -> None:
        p = raw.strip().strip('"').replace("\\", "/")
        if p and p not in seen:
            seen.add(p)
            changed.append(p)

    if ref:
        res = subprocess.run(
            ["git", "diff", "--name-only", ref],
            cwd=str(root),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if res.returncode != 0:
            raise RuntimeError(f"git diff --name-only {ref} failed: {res.stderr.strip()}")
        for line in res.stdout.splitlines():
            _add(line)
        return changed

    for cmd in (["git", "diff", "--name-only"], ["git", "diff", "--cached", "--name-only"]):
        res = subprocess.run(
            cmd,
            cwd=str(root),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        if res.returncode == 0:
            for line in res.stdout.splitlines():
                _add(line)

    res_status = subprocess.run(
        ["git", "status", "--porcelain", "-uall"],
        cwd=str(root),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if res_status.returncode == 0:
        for line in res_status.stdout.splitlines():
            if len(line) < 4:
                continue
            path_part = line[3:].strip()
            if " -> " in path_part:
                path_part = path_part.split(" -> ", 1)[1].strip()
            _add(path_part)
    return changed


# Explicit dependency manifest for `--changed` so non-src runtime/framework/native/data
# edits never silently map to 0 GdUnit4 suites.
CHANGED_FRAMEWORK_SMOKE_TARGETS: tuple[str, ...] = (
    "tests/unit/core/game_data_test.gd",
    "tests/unit/core/rng_utils_test.gd",
    "tests/unit/session/game_session_flow_test.gd",
    "tests/unit/ui/ui_hud_readouts_test.gd",
)

CHANGED_NATIVE_TARGETS: dict[str, tuple[str, ...]] = {
    "native/fight_core/": (
        "tests/unit/combat",
        "tests/parity",
        "tests/unit/ranking",
        "tests/unit/build/dao_do_allocator_native_parity_test.gd",
    ),
    "native/world_core/": (
        "tests/unit/world",
        "tests/integration/world",
        "tests/parity",
    ),
}

CHANGED_DATA_FILE_TARGETS: dict[str, tuple[str, ...]] = {
    "ui_hud.json": ("tests/unit/ui", "tests/integration/ui"),
    "ui_windows.json": ("tests/unit/ui", "tests/integration/ui"),
    "ui_symbols.json": ("tests/unit/ui",),
    "ui_terms.json": ("tests/unit/ui", "tests/unit/l10n"),
    "combat_effects.json": ("tests/unit/combat", "tests/parity"),
    "combat_engine.json": ("tests/unit/combat", "tests/parity"),
    "combat_library.json": ("tests/unit/combat", "tests/unit/build", "tests/parity"),
    "combat_rankings.json": ("tests/unit/ranking",),
    "combat_rating_workers.json": ("tests/unit/ranking",),
    "combat_reference_fighters.json": ("tests/unit/combat", "tests/unit/ranking"),
    "combat_rules.json": ("tests/unit/combat",),
    "vfx_recipes.json": (
        "tests/unit/ui/ui_non_combat_vfx_test.gd",
        "tests/unit/ui/ui_map_atmosphere_vfx_test.gd",
        "tests/unit/ui/ui_dao_do_poe_vfx_test.gd",
        "tests/unit/ui/ui_fight_hud_telegraphs_test.gd",
    ),
    "sfx_recipes.json": (
        "tests/unit/ui/ui_audio_controller_test.gd",
        "tests/unit/ui/ui_audio_music_and_foley_test.gd",
    ),
    "audio_config.json": (
        "tests/unit/ui/ui_audio_controller_test.gd",
        "tests/unit/ui/ui_audio_music_and_foley_test.gd",
        "tests/integration/ui/ui_audio_dropin_and_settings_test.gd",
    ),
    "world_history.json": ("tests/unit/world", "tests/integration/world"),
    "cast_ratings.json": ("tests/unit/ranking", "tests/unit/world/cast_builds_test.gd"),
    "cast_life_events.json": ("tests/unit/world/cast_life_engine_test.gd", "tests/integration/world"),
    "talismans.json": (
        "tests/unit/crafting",
        "tests/integration/crafting",
        "tests/unit/ui/ui_talisman_screen_test.gd",
        "tests/unit/ui/ui_talisman_touchpoints_test.gd",
    ),
    "crafting_talismans.json": (
        "tests/unit/crafting",
        "tests/integration/crafting",
        "tests/unit/ui/ui_talisman_screen_test.gd",
        "tests/unit/ui/ui_talisman_touchpoints_test.gd",
    ),
    "great_projects.json": (
        "tests/unit/world/great_projects_perks_and_bounds_test.gd",
        "tests/unit/world/great_projects_schema_and_save_test.gd",
        "tests/unit/world/great_projects_sim_and_economy_test.gd",
        "tests/unit/world/gp_patronage_cumulative_test.gd",
        "tests/unit/ui/great_projects_query_and_l10n_test.gd",
        "tests/integration/ui/ui_great_projects_map_test.gd",
        "tests/integration/ui/ui_great_projects_windows_test.gd",
    ),
    "economy.json": ("tests/unit/economy", "tests/integration/economy"),
    "cave_abode.json": ("tests/unit/world", "tests/unit/ui/ui_abode_screen_test.gd"),
    "dao.json": ("tests/unit/dao", "tests/integration/dao"),
    "l10n_config.json": ("tests/unit/l10n", "tests/integration/l10n"),
    "glossary.json": ("tests/unit/l10n", "tests/unit/codex"),
    "provinces.json": ("tests/unit/world",),
    "province_buildings.json": ("tests/unit/world", "tests/unit/economy"),
    "traits.json": ("tests/unit/character",),
    "travel_rules.json": ("tests/unit/world",),
    "tile_biome_art.json": (
        "tests/unit/ui/ui_map_alive_test.gd",
        "tests/unit/ui/ui_map_atmosphere_vfx_test.gd",
    ),
}

CHANGED_DATA_PREFIX_TARGETS: tuple[tuple[str, tuple[str, ...]], ...] = (
    ("combat_", ("tests/unit/combat", "tests/parity")),
    ("crafting_", ("tests/unit/crafting", "tests/integration/crafting")),
    ("creatures_", ("tests/unit/beasts", "tests/integration/beasts")),
    ("character_", ("tests/unit/character",)),
    ("cultivation_", ("tests/unit/cultivation", "tests/integration/cultivation")),
    ("dao_do_", ("tests/unit/dao_do", "tests/integration/dao_do")),
    ("events_", ("tests/unit/events", "tests/integration/events")),
    ("items_", ("tests/unit/items", "tests/unit/economy")),
    ("map_", ("tests/unit/world",)),
    ("meta_", ("tests/unit/meta", "tests/integration/meta", "tests/unit/codex", "tests/integration/codex")),
    ("npc_", ("tests/unit/interaction", "tests/unit/relationships", "tests/integration/interaction")),
    ("quest_", ("tests/unit/quests", "tests/integration/quests")),
    ("sects_", ("tests/unit/sects", "tests/integration/sects")),
    ("session_", ("tests/unit/session", "tests/integration/session")),
    ("tribulation_", ("tests/unit/tribulation", "tests/integration/tribulation")),
    ("ui_", ("tests/unit/ui", "tests/integration/ui")),
    ("world_", ("tests/unit/world", "tests/integration/world")),
)

RUNTIME_OR_DATA_PREFIXES: tuple[str, ...] = (
    "src/",
    "native/",
    "assets/data/",
    "assets/l10n/",
    "tests/framework/",
)


def is_runtime_or_data_path(rel: str) -> bool:
    """Return True when ``rel`` is a runtime code, native extension, data, or test-framework path."""
    if not rel:
        return False
    return rel == "project.godot" or any(rel.startswith(pfx) for pfx in RUNTIME_OR_DATA_PREFIXES)


def _match_stem_tests(stem: str, indexed_tests: list[str]) -> list[str]:
    """Match test files sharing `stem` (exact `<stem>_test.gd`, `test_<stem>.gd`, or prefix for stems >=6 chars)."""
    exact_a = f"{stem}_test.gd"
    exact_b = f"test_{stem}.gd"
    prefix_a = f"{stem}_" if len(stem) >= 6 else None
    hits: list[str] = []
    for rel in indexed_tests:
        name = rel.rsplit("/", 1)[-1]
        if name == exact_a or name == exact_b or (prefix_a is not None and name.startswith(prefix_a)):
            hits.append(rel)
    return hits


def _is_changed_hub(rel: str, incoming: dict[str, dict[str, list[str]]], hub_fanout: int) -> bool:
    return rel.rsplit("/", 1)[-1] in CHANGED_HUB_BASENAMES or len(incoming.get(rel, ())) >= hub_fanout


def map_changed_files_to_tests(
    root: Path,
    changed_paths: Iterable[str],
    *,
    changed_full: bool = False,
    hub_fanout: int = DEFAULT_CHANGED_HUB_FANOUT,
    global_hub_fanout: int = DEFAULT_CHANGED_GLOBAL_HUB_FANOUT,
    info: Optional[dict[str, Any]] = None,
    gd_index_module: Any = None,
    use_gd_index_cache: bool = True,
) -> list[str]:
    matched: list[str] = []
    seen: set[str] = set()
    changed_hubs: list[dict[str, Any]] = []
    seen_changed_hubs: set[str] = set()
    cut_hubs: set[str] = set()
    used_gd_index = False

    def _add_file(rel: str) -> None:
        if rel not in seen:
            seen.add(rel)
            matched.append(rel)

    def _add_dir(rel_dir: str) -> None:
        full_dir = root / rel_dir
        if full_dir.is_dir():
            for f in sorted(full_dir.rglob("*_test.gd")):
                if f.is_file():
                    _add_file(f.relative_to(root).as_posix())

    def _add_target(rel_target: str) -> None:
        full = root / rel_target
        if full.is_file() and rel_target.endswith("_test.gd"):
            _add_file(rel_target)
        elif full.is_dir():
            _add_dir(rel_target)

    def _add_domain_fallback(rel: str) -> None:
        parts = rel.split("/")
        if len(parts) >= 3 and parts[0] == "src" and parts[1] == "gameplay":
            domain = parts[2]
            _add_dir(f"tests/unit/{domain}")
            _add_dir(f"tests/integration/{domain}")
            if len(parts) >= 4 and domain == "combat" and parts[3] == "ranking":
                _add_dir("tests/unit/ranking")
                _add_dir("tests/integration/ranking")
        elif len(parts) >= 2 and parts[0] == "src":
            top = parts[1]
            _add_dir(f"tests/unit/{top}")
            _add_dir(f"tests/integration/{top}")
            if top == "ui" and len(parts) >= 3 and parts[2] == "l10n":
                _add_dir("tests/unit/l10n")
                _add_dir("tests/integration/l10n")

    normalized_paths = [normalize_rel_path(raw, root) for raw in changed_paths]
    normalized_paths = [p for p in normalized_paths if p]
    has_src_gd = any(p.startswith("src/") and p.endswith(".gd") for p in normalized_paths)

    gdi_mod: Any = None
    gd_files: dict[str, Any] = {}
    incoming: dict[str, dict[str, list[str]]] = {}
    indexed_tests: list[str] = []
    if has_src_gd and ((root / "src").is_dir() or gd_index_module is not None):
        try:
            gdi_mod = gd_index_module if gd_index_module is not None else _load_qa_module("gd_index")
            gd_index, _ = gdi_mod.load_or_build_index(root, use_cache=use_gd_index_cache)
            gd_files = gd_index.get("gd_files", {})
            _, incoming = gdi_mod.build_dependency_graph(gd_index)
            indexed_tests = sorted(
                p for p in gd_files if p.startswith("tests/") and p.endswith("_test.gd")
            )
            used_gd_index = True
        except Exception:
            gdi_mod = None
            used_gd_index = False

    for rel in normalized_paths:
        if rel.startswith("tests/") and rel.endswith("_test.gd"):
            _add_target(rel)
            continue
        if rel.startswith("tests/framework/"):
            if rel.rsplit("/", 1)[-1] in CHANGED_HUB_BASENAMES and rel not in seen_changed_hubs:
                seen_changed_hubs.add(rel)
                changed_hubs.append(
                    {"file": rel, "fanout": len(incoming.get(rel, ())), "kind": "global"}
                )
            for target in CHANGED_FRAMEWORK_SMOKE_TARGETS:
                _add_target(target)
            continue
        native_hit = False
        for pfx, targets in CHANGED_NATIVE_TARGETS.items():
            if rel.startswith(pfx):
                for target in targets:
                    _add_target(target)
                native_hit = True
                break
        if native_hit:
            continue
        if rel.startswith("assets/l10n/") or rel.startswith("assets/data/l10n/"):
            _add_dir("tests/unit/l10n")
            _add_dir("tests/integration/l10n")
            continue
        if rel.startswith("assets/data/") and rel.endswith(".json"):
            fname = rel.rsplit("/", 1)[-1]
            exact_targets = CHANGED_DATA_FILE_TARGETS.get(fname)
            if exact_targets is not None:
                for target in exact_targets:
                    _add_target(target)
            else:
                for pfx, targets in CHANGED_DATA_PREFIX_TARGETS:
                    if fname.startswith(pfx):
                        for target in targets:
                            _add_target(target)
                        break
            continue
        if rel.startswith("src/") and rel.endswith(".gd"):
            if used_gd_index and rel in gd_files:
                fanout = len(incoming.get(rel, ()))
                basename = rel.rsplit("/", 1)[-1]
                stem = Path(rel).stem
                is_named_hub = basename in CHANGED_HUB_BASENAMES
                is_global_hub = is_named_hub or fanout >= global_hub_fanout
                is_domain_hub = (not is_global_hub) and fanout >= hub_fanout

                if changed_full:
                    if (is_global_hub or is_domain_hub) and rel not in seen_changed_hubs:
                        seen_changed_hubs.add(rel)
                        changed_hubs.append(
                            {
                                "file": rel,
                                "fanout": fanout,
                                "kind": "global" if is_global_hub else "domain",
                            }
                        )
                    before_count = len(matched)
                    for item in gdi_mod.traverse_graph(incoming, [rel], 0):
                        p = item["file"]
                        if p.startswith("tests/") and p.endswith("_test.gd"):
                            _add_target(p)
                    for t in _match_stem_tests(stem, indexed_tests):
                        _add_target(t)
                    if len(matched) == before_count:
                        _add_domain_fallback(rel)
                    continue

                if is_global_hub:
                    if rel not in seen_changed_hubs:
                        seen_changed_hubs.add(rel)
                        changed_hubs.append({"file": rel, "fanout": fanout, "kind": "global"})
                    stem_hits = _match_stem_tests(stem, indexed_tests)
                    if stem_hits:
                        for t in stem_hits:
                            _add_target(t)
                    else:
                        for target in CHANGED_FRAMEWORK_SMOKE_TARGETS:
                            _add_target(target)
                    continue

                if is_domain_hub:
                    if rel not in seen_changed_hubs:
                        seen_changed_hubs.add(rel)
                        changed_hubs.append({"file": rel, "fanout": fanout, "kind": "domain"})
                    for d1 in sorted(incoming.get(rel, ())):
                        if d1.startswith("tests/") and d1.endswith("_test.gd"):
                            _add_target(d1)
                    for t in _match_stem_tests(stem, indexed_tests):
                        _add_target(t)
                    continue

                before_count = len(matched)
                for d1 in sorted(incoming.get(rel, ())):
                    if d1.startswith("tests/") and d1.endswith("_test.gd"):
                        _add_target(d1)
                        continue
                    if _is_changed_hub(d1, incoming, hub_fanout):
                        cut_hubs.add(d1)
                        continue
                    for d2 in sorted(incoming.get(d1, ())):
                        if d2.startswith("tests/") and d2.endswith("_test.gd"):
                            _add_target(d2)
                for t in _match_stem_tests(stem, indexed_tests):
                    _add_target(t)
                if len(matched) == before_count:
                    _add_domain_fallback(rel)
                continue

            _add_domain_fallback(rel)
            continue
        _add_domain_fallback(rel)

    if info is not None:
        info["changed_hubs"] = changed_hubs
        info["cut_hubs"] = sorted(cut_hubs)
        info["used_gd_index"] = used_gd_index
        info["changed_full"] = changed_full
    return matched


def is_clean_suite_pass(sr: Optional[SuiteResult]) -> bool:
    """Return True strictly when a SuiteResult passed with 0 errors, 0 failures, and 0 orphans."""
    return (
        sr is not None
        and sr.errors == 0
        and sr.failures == 0
        and sr.orphans == 0
        and sr.status.startswith("PASSED")
    )


def extract_failing_suite_paths(results: list[BucketResult]) -> list[str]:
    failing: list[str] = []
    seen: set[str] = set()

    def _add(p: str) -> None:
        if p and p not in seen:
            seen.add(p)
            failing.append(p)

    for res in results:
        if res.passed and res.orphans == 0 and not res.timed_out and res.returncode == 0:
            continue
        b = res.bucket
        if len(b.units) == 1:
            _add(b.units[0].path)
            continue
        unit_paths = {u.path for u in b.units}
        bucket_fails: list[str] = []
        for u in b.units:
            if not is_clean_suite_pass(res.suite_results.get(u.path)):
                bucket_fails.append(u.path)
        for p, sr in res.suite_results.items():
            if p not in unit_paths and not is_clean_suite_pass(sr):
                bucket_fails.append(p)
        if bucket_fails:
            for p in bucket_fails:
                _add(p)
        else:
            for u in b.units:
                _add(u.path)
    return failing


def load_last_failures(path: Path, root: Path) -> list[str]:
    if not path.is_file():
        return []
    loaded: list[str] = []
    seen: set[str] = set()
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        rel = normalize_rel_path(line, root)
        if not rel or rel in seen:
            continue
        if (root / rel).is_file():
            seen.add(rel)
            loaded.append(rel)
    return loaded


def save_last_failures(path: Path, failing_paths: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = path.parent / f".{path.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp"
    content = "".join(f"{p}\n" for p in failing_paths)
    tmp_path.write_text(content, encoding="utf-8", newline="\n")
    try:
        os.replace(tmp_path, path)
    except Exception:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass
        raise


def update_last_failures(
    path: Path,
    root: Path,
    results: list[BucketResult],
    overall_ok: bool,
    is_full_run: bool,
) -> list[str]:
    failing = extract_failing_suite_paths(results)
    if failing:
        save_last_failures(path, failing)
        return failing
    if overall_ok:
        if is_full_run:
            if path.exists():
                try:
                    path.unlink()
                except OSError:
                    pass
            return []
        if path.is_file():
            passed_paths = {u.path for r in results if r.passed for u in r.bucket.units}
            remaining = [p for p in load_last_failures(path, root) if p not in passed_paths]
            if remaining:
                save_last_failures(path, remaining)
            else:
                try:
                    path.unlink()
                except OSError:
                    pass
            return remaining
    return []


def build_units(
    root: Path,
    files: list[str],
    times: dict[str, float],
    honor_shards: bool = True,
    boot_secs: float = DEFAULT_BOOT_SECS,
    unknown_body: float = DEFAULT_UNKNOWN_BODY,
    unknown_integration_body: float = DEFAULT_UNKNOWN_INTEGRATION_BODY,
) -> list[TestUnit]:
    units: list[TestUnit] = []
    for rel in files:
        default_body = default_unknown_body_for(rel, unknown_body, unknown_integration_body)
        n_shards = detect_shards(root / rel) if honor_shards else 1
        if n_shards > 1:
            base_rec = times.get(rel)
            for i in range(n_shards):
                shard_spec = f"{i}/{n_shards}"
                key = f"{rel}@{shard_spec}"
                rec = times.get(key)
                if rec is not None:
                    body = max(MIN_BODY_SECS, rec - boot_secs)
                    is_known = True
                elif base_rec is not None:
                    body = max(MIN_BODY_SECS, (base_rec - boot_secs) / n_shards)
                    is_known = True
                else:
                    body = default_body
                    is_known = False
                units.append(
                    TestUnit(
                        key=key,
                        path=rel,
                        shard=shard_spec,
                        recorded_secs=rec,
                        body_secs=body,
                        is_known=is_known,
                    )
                )
        else:
            rec = times.get(rel)
            if rec is not None:
                body = max(MIN_BODY_SECS, rec - boot_secs)
                is_known = True
            else:
                body = default_body
                is_known = False
            units.append(
                TestUnit(
                    key=rel,
                    path=rel,
                    shard=None,
                    recorded_secs=rec,
                    body_secs=body,
                    is_known=is_known,
                )
            )
    return units


def simulate_makespan(buckets: list[Bucket], jobs: int) -> tuple[float, float]:
    if not buckets:
        return (0.0, 0.0)
    n_workers = max(1, min(jobs, len(buckets)))
    workers = [0.0] * n_workers
    for b in sorted(buckets, key=lambda x: x.est_secs, reverse=True):
        idx = min(range(n_workers), key=workers.__getitem__)
        workers[idx] += b.est_secs
    return (max(workers), min(workers))


def _can_place_unknown(
    u: TestUnit,
    unknown_int_count: int,
    unknown_unit_count: int,
    max_unknown_int: int,
    max_unknown_unit: int,
) -> bool:
    if u.is_known:
        return True
    unknown_total = unknown_int_count + unknown_unit_count
    if is_integration_path(u.path):
        if max_unknown_int > 0 and (unknown_int_count >= max_unknown_int or unknown_total >= max_unknown_int):
            return False
        return True
    if max_unknown_int > 0 and unknown_int_count > 0 and unknown_total >= max_unknown_int:
        return False
    if max_unknown_unit > 0 and unknown_unit_count >= max_unknown_unit:
        return False
    return True


def _pack_into_m(
    items: list[TestUnit],
    m: int,
    max_per_bucket: int,
    boot_secs: float,
    max_unknown_per_bucket: int = DEFAULT_MAX_UNKNOWN_PER_BUCKET,
    max_unknown_unit_per_bucket: Optional[int] = None,
) -> list[Bucket]:
    max_unknown_int = max_unknown_per_bucket
    max_unknown_unit = max_unknown_per_bucket if max_unknown_unit_per_bucket is None else max_unknown_unit_per_bucket
    slots: list[list[TestUnit]] = [[] for _ in range(m)]
    loads: list[float] = [boot_secs] * m
    unknowns_int: list[int] = [0] * m
    unknowns_unit: list[int] = [0] * m
    for u in items:
        best_idx = -1
        best_key: Optional[tuple[float, int, int]] = None
        for i in range(len(slots)):
            if len(slots[i]) >= max_per_bucket:
                continue
            if not _can_place_unknown(u, unknowns_int[i], unknowns_unit[i], max_unknown_int, max_unknown_unit):
                continue
            cand_key = (loads[i], len(slots[i]), i)
            if best_key is None or cand_key < best_key:
                best_key = cand_key
                best_idx = i
        if best_idx < 0:
            # Defensively open a new slot when capacity or unknown-per-bucket cap requires it.
            best_idx = len(slots)
            slots.append([])
            loads.append(boot_secs)
            unknowns_int.append(0)
            unknowns_unit.append(0)
        slots[best_idx].append(u)
        loads[best_idx] += u.body_secs
        if not u.is_known:
            if is_integration_path(u.path):
                unknowns_int[best_idx] += 1
            else:
                unknowns_unit[best_idx] += 1
    result: list[Bucket] = []
    for slot, load in zip(slots, loads):
        if slot:
            result.append(Bucket(index=0, units=slot, est_secs=load, pinned=False, shard=None))
    return result


def _pack_with_cap(
    items: list[TestUnit],
    cap: float,
    max_per_bucket: int,
    boot_secs: float,
    max_unknown_per_bucket: int = DEFAULT_MAX_UNKNOWN_PER_BUCKET,
    max_unknown_unit_per_bucket: Optional[int] = None,
) -> list[Bucket]:
    max_unknown_int = max_unknown_per_bucket
    max_unknown_unit = max_unknown_per_bucket if max_unknown_unit_per_bucket is None else max_unknown_unit_per_bucket
    buckets: list[Bucket] = []
    unknowns_int: list[int] = []
    unknowns_unit: list[int] = []
    for u in items:
        is_int = is_integration_path(u.path)
        unit_total = boot_secs + u.body_secs
        if unit_total >= cap:
            buckets.append(Bucket(index=0, units=[u], est_secs=unit_total, pinned=False, shard=None))
            unknowns_int.append(1 if (not u.is_known and is_int) else 0)
            unknowns_unit.append(1 if (not u.is_known and not is_int) else 0)
            continue
        best_idx = -1
        for i, b in enumerate(buckets):
            if len(b.units) >= max_per_bucket:
                continue
            if not _can_place_unknown(u, unknowns_int[i], unknowns_unit[i], max_unknown_int, max_unknown_unit):
                continue
            if b.est_secs + u.body_secs <= cap:
                if best_idx < 0 or (b.est_secs, len(b.units)) < (buckets[best_idx].est_secs, len(buckets[best_idx].units)):
                    best_idx = i
        if best_idx >= 0:
            buckets[best_idx].units.append(u)
            buckets[best_idx].est_secs += u.body_secs
            if not u.is_known:
                if is_int:
                    unknowns_int[best_idx] += 1
                else:
                    unknowns_unit[best_idx] += 1
        else:
            buckets.append(Bucket(index=0, units=[u], est_secs=unit_total, pinned=False, shard=None))
            unknowns_int.append(1 if (not u.is_known and is_int) else 0)
            unknowns_unit.append(1 if (not u.is_known and not is_int) else 0)
    return buckets


def _finalize_buckets(buckets: list[Bucket]) -> list[Bucket]:
    buckets.sort(key=lambda b: (-b.est_secs, b.units[0].key))
    for idx, b in enumerate(buckets, start=1):
        b.index = idx
    return buckets


def extract_failing_units(results: list[BucketResult]) -> list[TestUnit]:
    """Extract unique non-clean TestUnit entries (failed, orphan, crashed, or unrun), preserving shard specs."""
    failing: list[TestUnit] = []
    seen: set[str] = set()

    def _add(u: TestUnit) -> None:
        if u.key not in seen:
            seen.add(u.key)
            failing.append(u)

    for res in results:
        if res.passed and res.orphans == 0 and not res.timed_out and res.returncode == 0:
            continue
        b = res.bucket
        if len(b.units) == 1:
            _add(b.units[0])
            continue
        bucket_added = [u for u in b.units if not is_clean_suite_pass(res.suite_results.get(u.path))]
        if bucket_added:
            for u in bucket_added:
                _add(u)
        else:
            # Bucket failed (e.g. shutdown crash, bucket-level orphan total, or timeout)
            # even though every suite reported a clean PASSED line: retry all units in bucket.
            for u in b.units:
                _add(u)
    return failing


def merge_retry_results(
    pass1_results: list[BucketResult],
    retry_results: list[BucketResult],
    retried_keys: set[str],
    boot_secs: float = DEFAULT_BOOT_SECS,
) -> list[BucketResult]:
    """Merge retry results while retaining clean non-retried siblings from failed Pass 1 buckets."""
    merged: list[BucketResult] = []
    for res in pass1_results:
        if res.passed and res.orphans == 0 and not res.timed_out and res.returncode == 0:
            merged.append(res)
            continue
        kept_units = [
            u
            for u in res.bucket.units
            if u.key not in retried_keys and is_clean_suite_pass(res.suite_results.get(u.path))
        ]
        if not kept_units:
            continue
        kept_suite_results = {u.path: res.suite_results[u.path] for u in kept_units}
        all_have_elapsed = all(sr.elapsed_secs is not None for sr in kept_suite_results.values())
        kept_elapsed = sum((sr.elapsed_secs or 0.0) for sr in kept_suite_results.values())
        kept_wall = round(boot_secs + kept_elapsed, 2) if all_have_elapsed else res.wall_secs
        merged.append(
            BucketResult(
                bucket=Bucket(
                    index=res.bucket.index,
                    units=kept_units,
                    est_secs=res.bucket.est_secs,
                    pinned=res.bucket.pinned,
                    shard=res.bucket.shard,
                ),
                returncode=0,
                timed_out=False,
                wall_secs=kept_wall,
                cases=sum(sr.cases for sr in kept_suite_results.values()),
                errors=0,
                failures=0,
                flaky=sum(sr.flaky for sr in kept_suite_results.values()),
                skipped=sum(sr.skipped for sr in kept_suite_results.values()),
                orphans=0,
                has_summary=all_have_elapsed,
                no_tests_found=False,
                summary_line="",
                suite_results=kept_suite_results,
                failure_lines=[],
                log_path=res.log_path,
                passed=True,
            )
        )
    merged.extend(retry_results)
    return merged


def clamp_jobs(requested: int, max_jobs: Optional[int] = None) -> int:
    """Clamp requested concurrent worker count into [1, max_jobs].

    When `max_jobs` is None, reads the live `MAX_JOBS` module global (rather than
    freezing the default at function definition time).
    """
    cap = MAX_JOBS if max_jobs is None else max(1, max_jobs)
    return max(1, min(requested, cap))


def plan_buckets(
    units: list[TestUnit],
    jobs: int = DEFAULT_JOBS,
    boot_secs: float = DEFAULT_BOOT_SECS,
    max_per_bucket: int = DEFAULT_MAX_PER_BUCKET,
    isolate: bool = False,
    timeout_secs: int = DEFAULT_TIMEOUT,
    max_unknown_per_bucket: Optional[int] = None,
    max_unknown_unit_per_bucket: Optional[int] = None,
    max_jobs: Optional[int] = None,
) -> list[Bucket]:
    if not units:
        return []
    jobs = clamp_jobs(jobs, max_jobs=max_jobs)
    max_per_bucket = max(1, max_per_bucket)

    if isolate:
        iso = [
            Bucket(index=0, units=[u], est_secs=boot_secs + u.body_secs, pinned=True, shard=u.shard)
            for u in units
        ]
        return _finalize_buckets(iso)

    known_count = sum(1 for u in units if u.is_known)
    if max_unknown_per_bucket is not None:
        int_unknown_cap = max_unknown_per_bucket
        unit_unknown_cap = (
            max_unknown_per_bucket if max_unknown_unit_per_bucket is None else max_unknown_unit_per_bucket
        )
    else:
        int_unknown_cap = DEFAULT_MAX_UNKNOWN_PER_BUCKET
        if max_unknown_unit_per_bucket is not None:
            unit_unknown_cap = max_unknown_unit_per_bucket
        elif known_count == 0:
            # Cold cache (e.g. fresh CI with no test-times.tsv): pack unknown unit tests up to
            # max_per_bucket into wave-aligned buckets instead of degenerating to single-file boots.
            unit_unknown_cap = max_per_bucket
        else:
            unit_unknown_cap = DEFAULT_MAX_UNKNOWN_UNIT_PER_BUCKET

    sharded = [u for u in units if u.shard is not None]
    packable = [u for u in units if u.shard is None]

    pinned: list[Bucket] = [
        Bucket(index=0, units=[u], est_secs=boot_secs + u.body_secs, pinned=True, shard=u.shard)
        for u in sharded
    ]
    if not packable:
        return _finalize_buckets(pinned)

    k_max = max(1, min(jobs, len(units)))
    total_body = sum(u.body_secs for u in units)
    max_unit_total = max(boot_secs + u.body_secs for u in units)
    ideal_avg = (total_body + k_max * boot_secs) / k_max
    target_makespan = max(max_unit_total, ideal_avg)

    # Pin single packable units that already dominate a worker slot (strictly heavier
    # than the ideal equal-split average and meaningfully above boot overhead).
    remaining: list[TestUnit] = []
    for u in packable:
        unit_total = boot_secs + u.body_secs
        if unit_total >= target_makespan and unit_total > ideal_avg and u.body_secs > boot_secs:
            pinned.append(
                Bucket(index=0, units=[u], est_secs=unit_total, pinned=True, shard=None)
            )
        else:
            remaining.append(u)

    if not remaining:
        return _finalize_buckets(pinned)

    remaining.sort(key=lambda u: (-u.body_secs, u.key))
    unknown_int_rem = sum(1 for u in remaining if not u.is_known and is_integration_path(u.path))
    unknown_unit_rem = sum(1 for u in remaining if not u.is_known and not is_integration_path(u.path))
    min_int_unknown_buckets = (
        math.ceil(unknown_int_rem / int_unknown_cap)
        if (int_unknown_cap > 0 and unknown_int_rem > 0)
        else 0
    )
    min_unit_unknown_buckets = (
        math.ceil(unknown_unit_rem / unit_unknown_cap)
        if (unit_unknown_cap > 0 and unknown_unit_rem > 0)
        else 0
    )
    min_unknown_buckets = min_int_unknown_buckets + min_unit_unknown_buckets
    min_needed = max(math.ceil(len(remaining) / max_per_bucket), min_unknown_buckets)
    avail_slots = jobs - len(pinned)
    safe_multi_cap = max(30.0, timeout_secs * 0.75)

    best_r1_all: list[Bucket] = []
    best_r1_ms: float = float("inf")
    if avail_slots >= min_needed:
        # Regime 1: Single-wave execution (total buckets <= jobs).
        # Evaluate bucket counts m in [min_needed .. min(avail_slots, len(remaining))],
        # penalizing extra boots so tiny files stay packed rather than wasting Godot boots.
        max_m = min(avail_slots, len(remaining))
        boot_penalty = BOOT_PENALTY_FACTOR * boot_secs
        best_tuple: Optional[tuple[float, float, int]] = None
        for m in range(min_needed, max_m + 1):
            cand_pack = _pack_into_m(
                remaining,
                m,
                max_per_bucket,
                boot_secs,
                max_unknown_per_bucket=int_unknown_cap,
                max_unknown_unit_per_bucket=unit_unknown_cap,
            )
            # Reject single-wave plans that create a multi-file bucket near timeout.
            if any(len(b.units) > 1 and b.est_secs > safe_multi_cap for b in cand_pack):
                continue
            cand_all = pinned + cand_pack
            ms, _ = simulate_makespan(cand_all, jobs)
            score = ms + boot_penalty * len(cand_pack)
            key = (round(score, 6), round(ms, 6), len(cand_all))
            if best_tuple is None or key < best_tuple:
                best_tuple = key
                best_r1_all = cand_all
                best_r1_ms = ms
        # When short pinned buckets (e.g. sharded parity tests at jobs>=24) trap heavy
        # remaining work inside avail_slots < jobs, compare against Regime 2 multi-wave
        # scheduling below instead of leaving freed workers idle.
        if best_r1_all and (not pinned or best_r1_ms <= target_makespan + boot_secs):
            return _finalize_buckets(best_r1_all)

    # Regime 2: Multi-wave execution (more buckets than worker slots).
    # Keep multi-file buckets compact (below max_cap) so heavy suites start first as
    # dedicated runs, no multi-file bucket approaches the per-bucket timeout, and small
    # suites amortize boot overhead without creating harmonic tail stragglers.
    if jobs == 1:
        max_cap = safe_multi_cap
    else:
        max_cap = min(timeout_secs * 0.5, max(90.0, target_makespan * 0.25))

    cap_candidates: list[float] = [
        c for c in (15.0, 20.0, 30.0, 40.0, 50.0, 60.0, 75.0, 90.0, 120.0, 150.0, 180.0)
        if c <= max_cap
    ]
    cap_candidates.append(max_cap)
    for div in (4.0, 6.0, 8.0, 12.0):
        c = target_makespan / div
        if boot_secs + MIN_BODY_SECS < c <= max_cap:
            cap_candidates.append(c)

    candidate_plans: list[list[Bucket]] = []
    seen_caps: set[float] = set()
    for cap in cap_candidates:
        r = round(cap, 2)
        if r in seen_caps:
            continue
        seen_caps.add(r)
        candidate_plans.append(
            _pack_with_cap(
                remaining,
                cap,
                max_per_bucket,
                boot_secs,
                max_unknown_per_bucket=int_unknown_cap,
                max_unknown_unit_per_bucket=unit_unknown_cap,
            )
        )

    # Also evaluate wave-aligned _pack_into_m(k * jobs, ...) (and k * jobs - len(pinned))
    # candidates so multi-wave schedules avoid harmonic tail stragglers and minimize Godot boots.
    wave_multi_cap = min(safe_multi_cap, max(max_cap, timeout_secs * 0.5))
    k_min_rem = max(1, math.ceil(min_needed / jobs))
    k_max_waves = min(math.ceil(len(remaining) / jobs) + 1, k_min_rem + 12)
    seen_ms: set[int] = set()
    for k in range(1, k_max_waves + 1):
        base_m = k * jobs
        if pinned and k <= k_min_rem + 2:
            m_candidates: Iterable[int] = range(max(min_needed, base_m - len(pinned)), min(len(remaining), base_m) + 1)
        else:
            m_candidates = (base_m, base_m - len(pinned))
        for m in m_candidates:
            if m < min_needed or m > len(remaining) or m in seen_ms:
                continue
            seen_ms.add(m)
            cand_pack = _pack_into_m(
                remaining,
                m,
                max_per_bucket,
                boot_secs,
                max_unknown_per_bucket=int_unknown_cap,
                max_unknown_unit_per_bucket=unit_unknown_cap,
            )
            if any(len(b.units) > 1 and b.est_secs > wave_multi_cap for b in cand_pack):
                continue
            candidate_plans.append(cand_pack)

    best_r2_key: Optional[tuple[float, float, int]] = None
    best_r2_all: list[Bucket] = []
    best_r2_ms: float = float("inf")
    for cand_pack in candidate_plans:
        cand_all = pinned + cand_pack
        ms, _ = simulate_makespan(cand_all, jobs)
        total_cpu = sum(b.est_secs for b in cand_all)
        score = ms + 0.005 * total_cpu
        key = (round(score, 6), round(ms, 6), len(cand_all))
        if best_r2_key is None or key < best_r2_key:
            best_r2_key = key
            best_r2_all = cand_all
            best_r2_ms = ms

    if best_r1_all and (not best_r2_all or best_r2_ms >= best_r1_ms - boot_secs):
        return _finalize_buckets(best_r1_all)
    return _finalize_buckets(best_r2_all)


def parse_elapsed_secs(text: str) -> Optional[float]:
    matches = ELAPSED_TOKEN_RE.findall(text)
    if not matches:
        return None
    total = 0.0
    for num_str, unit in matches:
        n = int(num_str)
        if unit == "h":
            total += n * 3600.0
        elif unit == "min":
            total += n * 60.0
        elif unit == "s":
            total += float(n)
        elif unit == "ms":
            total += n / 1000.0
    return total


def parse_gdunit_output(
    raw_output: str,
    bucket: Bucket,
    returncode: int,
    timed_out: bool,
    wall_secs: float,
    log_path: str,
) -> BucketResult:
    clean = strip_ansi(raw_output)
    lines = clean.splitlines()

    suite_results: dict[str, SuiteResult] = {}
    current_suite: Optional[str] = None
    summary_match: Optional[re.Match[str]] = None
    summary_line = ""
    no_tests_found = False

    for line in lines:
        if "No test cases found" in line:
            no_tests_found = True

        m_suite = RUN_SUITE_RE.search(line)
        if m_suite:
            s = m_suite.group(1)
            if s.startswith("res://"):
                s = s[len("res://") :]
            current_suite = s.replace("\\", "/")
            continue

        m_stats = SUITE_STATS_RE.search(line)
        if m_stats and current_suite is not None:
            suite_results[current_suite] = SuiteResult(
                path=current_suite,
                cases=int(m_stats.group(1)),
                errors=int(m_stats.group(2)),
                failures=int(m_stats.group(3)),
                flaky=int(m_stats.group(4)),
                skipped=int(m_stats.group(5)),
                orphans=int(m_stats.group(6)),
                status=m_stats.group(7).strip(),
                elapsed_secs=parse_elapsed_secs(m_stats.group(8)),
            )
            continue

        m_sum = OVERALL_SUMMARY_RE.search(line)
        if m_sum:
            summary_match = m_sum
            summary_line = line.strip()

    has_summary = summary_match is not None
    if summary_match:
        cases = int(summary_match.group(1))
        errors = int(summary_match.group(2))
        failures = int(summary_match.group(3))
        flaky = int(summary_match.group(4))
        skipped = int(summary_match.group(5))
        orphans = int(summary_match.group(6))
    else:
        cases = sum(sr.cases for sr in suite_results.values())
        errors = sum(sr.errors for sr in suite_results.values())
        failures = sum(sr.failures for sr in suite_results.values())
        flaky = sum(sr.flaky for sr in suite_results.values())
        skipped = sum(sr.skipped for sr in suite_results.values())
        orphans = sum(sr.orphans for sr in suite_results.values())

    if timed_out:
        passed = False
    elif no_tests_found and returncode == 0 and not has_summary:
        passed = True
    else:
        passed = returncode == 0 and has_summary and errors == 0 and failures == 0 and orphans == 0

    failure_lines: list[str] = []
    if not passed:
        for line in lines:
            if NOISE_LINE_RE.search(line):
                continue
            if FAILURE_DETAIL_RE.search(line):
                failure_lines.append(line.rstrip())
                if len(failure_lines) >= 30:
                    break
        if not failure_lines:
            tail = [ln.rstrip() for ln in lines if ln.strip() and not NOISE_LINE_RE.search(ln)]
            failure_lines = tail[-15:]

    return BucketResult(
        bucket=bucket,
        returncode=returncode,
        timed_out=timed_out,
        wall_secs=wall_secs,
        cases=cases,
        errors=errors,
        failures=failures,
        flaky=flaky,
        skipped=skipped,
        orphans=orphans,
        has_summary=has_summary,
        no_tests_found=no_tests_found,
        summary_line=summary_line,
        suite_results=suite_results,
        failure_lines=failure_lines,
        log_path=log_path,
        passed=passed,
    )


def format_bucket_files(bucket: Bucket, max_names: int = 3) -> str:
    keys = [u.key for u in bucket.units]
    if len(keys) <= max_names:
        return ", ".join(keys)
    shown = ", ".join(keys[:max_names])
    return f"{shown} (+{len(keys) - max_names} more)"


def print_plan(
    units: list[TestUnit],
    buckets: list[Bucket],
    jobs: int,
    boot_secs: float,
    max_per_bucket: int,
    isolate: bool,
) -> None:
    eff_jobs = max(1, min(jobs, len(buckets)))
    packed_ms, packed_min = simulate_makespan(buckets, eff_jobs)
    iso_buckets = [
        Bucket(index=i + 1, units=[u], est_secs=boot_secs + u.body_secs, pinned=True, shard=u.shard)
        for i, u in enumerate(units)
    ]
    iso_ms, _ = simulate_makespan(iso_buckets, max(1, min(jobs, len(iso_buckets))))
    packed_cpu = sum(b.est_secs for b in buckets)
    iso_cpu = sum(b.est_secs for b in iso_buckets)
    serial_single_proc = boot_secs + sum(u.body_secs for u in units)
    known_count = sum(1 for u in units if u.is_known)
    unknown_count = len(units) - known_count

    mode = "isolate (1 unit/process)" if isolate else f"balanced (max {max_per_bucket}/bucket)"
    print(f"== Plan: {len(units)} units -> {len(buckets)} buckets | jobs={eff_jobs} | {mode} ==")
    print(
        f"   timings: {known_count} known, {unknown_count} unrecorded | "
        f"boot={boot_secs:.1f}s | est makespan={packed_ms:.1f}s (min worker {packed_min:.1f}s)"
    )
    print(
        f"   vs 1-per-file: est makespan={iso_ms:.1f}s (wall saved {iso_ms - packed_ms:+.1f}s, "
        f"boot CPU saved {iso_cpu - packed_cpu:+.1f}s, {len(units) - len(buckets)} fewer Godot boots)"
    )
    print(
        f"   vs serial (1 proc): {serial_single_proc:.1f}s "
        f"(est speedup {serial_single_proc / packed_ms:.2f}x)"
        if packed_ms > 0
        else "   vs serial: 0.0s"
    )
    for b in buckets:
        tag = "[shard]" if b.shard else ("[pinned]" if b.pinned else "        ")
        count_lbl = f"{len(b.units):2d} file " if len(b.units) == 1 else f"{len(b.units):2d} files"
        print(f"  B{b.index:02d}  est {b.est_secs:6.1f}s  ({count_lbl})  {tag}  {format_bucket_files(b, max_names=2)}")
        if len(buckets) <= 20 and len(b.units) > 2:
            for u in b.units:
                known_mark = "" if u.is_known else " [new]"
                print(f"        - {u.key} (body {u.body_secs:.1f}s{known_mark})")


def build_godot_command(
    godot_console: str,
    bucket: Bucket,
    report_dir_arg: str,
    include_debug_flag: bool = True,
) -> list[str]:
    cmd = [
        godot_console,
        "--headless",
        "--path",
        ".",
        "-s",
    ]
    if include_debug_flag:
        cmd.extend(["-d", "--remote-debug", "tcp://127.0.0.1:0"])
    cmd.append("res://addons/gdUnit4/bin/GdUnitCmdTool.gd")
    for u in bucket.units:
        cmd.extend(["-a", f"res://{u.path}"])
    cmd.extend(["-rd", report_dir_arg, "--ignoreHeadlessMode"])
    return cmd


def _register_proc(proc: subprocess.Popen) -> None:
    with _ACTIVE_PROCS_LOCK:
        _ACTIVE_PROCS.add(proc)


def _unregister_proc(proc: subprocess.Popen) -> None:
    with _ACTIVE_PROCS_LOCK:
        _ACTIVE_PROCS.discard(proc)


def kill_active_procs() -> int:
    """Kill all tracked active child processes (e.g. on SIGINT / KeyboardInterrupt)."""
    with _ACTIVE_PROCS_LOCK:
        procs = list(_ACTIVE_PROCS)
    killed = 0
    for proc in procs:
        if proc.poll() is None:
            try:
                proc.kill()
                killed += 1
            except OSError:
                pass
    for proc in procs:
        try:
            proc.wait(timeout=5)
        except Exception:
            pass
    with _ACTIVE_PROCS_LOCK:
        for proc in procs:
            _ACTIVE_PROCS.discard(proc)
    return killed


def resolve_report_paths(
    root: Path,
    report_dir: Optional[str],
    run_id: str,
) -> tuple[Path, str, Optional[Path], bool]:
    """Return (log_dir, report_base_arg, cleanup_report_dir, retain_outputs)."""
    if report_dir:
        raw_p = Path(report_dir)
        target_dir = raw_p if raw_p.is_absolute() else (root / raw_p)
        log_dir = target_dir / "logs"
        target_dir.mkdir(parents=True, exist_ok=True)
        log_dir.mkdir(parents=True, exist_ok=True)
        try:
            rel_posix = target_dir.resolve().relative_to(root.resolve()).as_posix()
            report_base_arg = rel_posix
        except ValueError:
            posix = target_dir.resolve().as_posix()
            if posix.startswith("/"):
                report_base_arg = os.path.relpath(target_dir.resolve(), root.resolve()).replace("\\", "/")
            else:
                report_base_arg = posix
        return log_dir, report_base_arg, None, True

    tmp_dir = Path(tempfile.mkdtemp(prefix="gdunit_bal_"))
    tmp_posix = tmp_dir.as_posix()
    repo_report_dir: Optional[Path] = None
    if tmp_posix.startswith("/"):
        # GdUnitFileAccess.make_qualified_path rewrites leading '/' into 'res:/', so on
        # POSIX pass a unique relative path under gitignored reports/ and remove on exit.
        report_base_arg = f"reports/.bal_{run_id}"
        repo_report_dir = root / report_base_arg
    else:
        report_base_arg = f"{tmp_posix}/rd"
    return tmp_dir, report_base_arg, repo_report_dir, False


def collect_timing_updates(results: list[BucketResult], boot_secs: float) -> dict[str, float]:
    """Collect measured suite timings strictly from passing buckets/suites."""
    updates: dict[str, float] = {}
    for res in results:
        if res.timed_out:
            continue
        b = res.bucket
        if len(b.units) == 1:
            if res.passed and res.has_summary:
                updates[b.units[0].key] = round(max(0.01, res.wall_secs), 2)
        else:
            for u in b.units:
                sr = res.suite_results.get(u.path)
                if (
                    sr is not None
                    and sr.elapsed_secs is not None
                    and sr.errors == 0
                    and sr.failures == 0
                    and sr.orphans == 0
                    and sr.status.startswith("PASSED")
                ):
                    updates[u.key] = round(max(0.01, boot_secs + sr.elapsed_secs), 2)
    return updates


def format_final_summary(
    units: list[TestUnit],
    buckets: list[Bucket],
    results: list[BucketResult],
    eff_jobs: int,
    wall_total: float,
    overall_ok: bool,
    all_skipped: bool,
    flaky_retry_count: int = 0,
) -> str:
    total_cases = sum(r.cases for r in results)
    total_errors = sum(r.errors for r in results)
    total_failures = sum(r.failures for r in results)
    total_orphans = sum(r.orphans for r in results)
    bucket_sum = sum(r.wall_secs for r in results)
    speedup = (bucket_sum / wall_total) if wall_total > 0 else 1.0
    slowest = max(results, key=lambda r: r.wall_secs) if results else None
    failed_buckets = [r for r in results if not r.passed]

    status_word = "PASS" if overall_ok else "FAIL"
    slowest_desc = (
        f"B{slowest.bucket.index:02d} {slowest.wall_secs:.1f}s ({format_bucket_files(slowest.bucket, max_names=1)})"
        if slowest
        else "n/a"
    )
    extra = ""
    if all_skipped:
        extra = " | ERROR: 0 test cases executed across all buckets"
    elif failed_buckets:
        orphan_part = f", {total_orphans} orphans" if total_orphans > 0 else ""
        flaky_part = f", {flaky_retry_count} flaky" if flaky_retry_count > 0 else ""
        extra = (
            f" | {len(failed_buckets)}/{len(buckets)} buckets failed "
            f"({total_errors} err, {total_failures} fail{orphan_part}{flaky_part})"
        )
    elif flaky_retry_count > 0:
        orphan_part = f", {total_orphans} orphans" if total_orphans > 0 else ""
        extra = f" | {flaky_retry_count} flaky (failed pass 1, passed debug retry{orphan_part})"
    elif total_orphans > 0:
        extra = f" | {total_orphans} orphans"
    return (
        f"== {status_word}: {total_cases} cases across {len(units)} units in {len(buckets)} buckets "
        f"(jobs={eff_jobs}) | wall {wall_total:.1f}s | serial-sum {bucket_sum:.1f}s | "
        f"speedup {speedup:.2f}x | slowest {slowest_desc}{extra} =="
    )


def run_bucket(
    bucket: Bucket,
    root: Path,
    godot_console: str,
    log_dir: Path,
    report_base_arg: str,
    timeout_secs: int,
    include_debug_flag: bool = True,
) -> BucketResult:
    log_path = log_dir / f"bucket_{bucket.index:02d}.log"
    report_dir_arg = f"{report_base_arg}/b{bucket.index:02d}"
    cmd = build_godot_command(
        godot_console,
        bucket,
        report_dir_arg,
        include_debug_flag=include_debug_flag,
    )

    env = os.environ.copy()
    if bucket.shard is not None:
        env["TEST_SHARD"] = bucket.shard
    else:
        env.pop("TEST_SHARD", None)

    t0 = time.monotonic()
    timed_out = False
    returncode = 0
    with log_path.open("wb") as log_fh:
        proc = subprocess.Popen(
            cmd,
            cwd=str(root),
            env=env,
            stdout=log_fh,
            stderr=subprocess.STDOUT,
        )
        _register_proc(proc)
        try:
            returncode = proc.wait(timeout=timeout_secs)
        except subprocess.TimeoutExpired:
            timed_out = True
            returncode = 124
            proc.kill()
            try:
                proc.wait(timeout=10)
            except subprocess.TimeoutExpired:
                pass
        finally:
            _unregister_proc(proc)
    wall_secs = time.monotonic() - t0
    raw_output = log_path.read_text(encoding="utf-8", errors="replace")
    return parse_gdunit_output(
        raw_output=raw_output,
        bucket=bucket,
        returncode=returncode,
        timed_out=timed_out,
        wall_secs=wall_secs,
        log_path=str(log_path),
    )


def run_import_step(root: Path, godot_console: str, timeout_secs: int) -> int:
    print("== running godot --headless --path . --import ==", flush=True)
    t0 = time.monotonic()
    proc = subprocess.Popen(
        [godot_console, "--headless", "--path", ".", "--import"],
        cwd=str(root),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.STDOUT,
    )
    _register_proc(proc)
    try:
        rc = proc.wait(timeout=min(timeout_secs, 300))
    except subprocess.TimeoutExpired:
        proc.kill()
        try:
            proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            pass
        rc = 124
    finally:
        _unregister_proc(proc)
    print(f"   import finished in {time.monotonic() - t0:.1f}s (exit {rc})", flush=True)
    return rc


def run_selftest() -> int:
    failures: list[str] = []

    def check(cond: bool, msg: str) -> None:
        if not cond:
            failures.append(msg)

    # 1. Discovery, path normalization, deduplication, and shard expansion
    with tempfile.TemporaryDirectory(prefix="gdunit_bal_selftest_") as td:
        root = Path(td)
        (root / "tests/unit/a").mkdir(parents=True)
        (root / "tests/unit/b").mkdir(parents=True)
        (root / "tests/parity").mkdir(parents=True)
        (root / "tests/unit/a/alpha_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        (root / "tests/unit/a/helper.gd").write_text("extends RefCounted\n", encoding="utf-8")
        (root / "tests/unit/b/beta_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        (root / "tests/parity/shard_test.gd").write_text(
            "extends GdUnitTestSuite\n## test-shards: 3\n", encoding="utf-8"
        )

        # Normalize res://, backslashes, duplicates
        files = discover_test_files(
            root,
            ["res://tests/unit/a/", r"tests\unit\a\alpha_test.gd", "tests/parity/shard_test.gd"],
            run_all=False,
        )
        check(
            files == ["tests/unit/a/alpha_test.gd", "tests/parity/shard_test.gd"],
            f"discovery/dedup failed: {files}",
        )

        all_files = discover_test_files(root, [], run_all=True)
        check(
            all_files
            == [
                "tests/unit/a/alpha_test.gd",
                "tests/unit/b/beta_test.gd",
                "tests/parity/shard_test.gd",
            ],
            f"--all discovery failed: {all_files}",
        )

        # Shard expansion ON vs OFF
        times_map = {
            "tests/unit/a/alpha_test.gd": 5.0,
            "tests/parity/shard_test.gd@0/3": 30.0,
            "tests/parity/shard_test.gd@1/3": 25.0,
            "tests/parity/shard_test.gd@2/3": 20.0,
        }
        units_sharded = build_units(root, all_files, times_map, honor_shards=True, boot_secs=3.5, unknown_body=15.0)
        check(len(units_sharded) == 5, f"expected 5 units with shards, got {len(units_sharded)}")
        beta_u = [u for u in units_sharded if u.path.endswith("beta_test.gd")][0]
        check(not beta_u.is_known and beta_u.body_secs == 15.0, f"unknown file handling failed: {beta_u}")

        units_noshard = build_units(root, all_files, times_map, honor_shards=False)
        check(len(units_noshard) == 3, f"expected 3 units with --no-shards, got {len(units_noshard)}")

        # Sharded units must stay dedicated (never merged with other files)
        plan_sharded = plan_buckets(units_sharded, jobs=4, boot_secs=3.5)
        for b in plan_sharded:
            if any(u.shard is not None for u in b.units):
                check(len(b.units) == 1 and b.shard is not None, f"sharded unit merged: {b}")

        # Atomic save/load round-trip
        tsv = root / "reports/test-times.tsv"
        save_test_times_atomic(tsv, {"tests/unit/a/alpha_test.gd": 7, "tests/unit/b/beta_test.gd": 12})
        save_test_times_atomic(tsv, {"tests/unit/a/alpha_test.gd": 9})
        reloaded = load_test_times(tsv)
        check(
            reloaded == {"tests/unit/a/alpha_test.gd": 9.0, "tests/unit/b/beta_test.gd": 12.0},
            f"atomic save/reload failed: {reloaded}",
        )

    # 2. Boot-overhead amortization: 3 tiny files should stay in 1 bucket (not waste 3 boots)
    tiny_units = [
        TestUnit(f"t{i}.gd", f"t{i}.gd", None, 4.0, 0.5, True)
        for i in range(3)
    ]
    tiny_buckets = plan_buckets(tiny_units, jobs=4, boot_secs=3.5)
    check(len(tiny_buckets) == 1, f"expected 1 bucket for 3 tiny files, got {len(tiny_buckets)}")

    # 3. Medium files: 20 x 4.0s-body files at jobs=8 should spread cleanly across buckets
    med_units = [
        TestUnit(f"m{i:02d}.gd", f"m{i:02d}.gd", None, 7.5, 4.0, True)
        for i in range(20)
    ]
    med_buckets = plan_buckets(med_units, jobs=8, boot_secs=3.5)
    check(6 <= len(med_buckets) <= 8, f"expected 6..8 buckets for 20x4s files, got {len(med_buckets)}")
    med_ms, _ = simulate_makespan(med_buckets, 8)
    check(med_ms <= 16.0, f"expected <=16s makespan for 20x4s @8 jobs, got {med_ms}")

    # 4. Heavy outlier + small files: outlier pinned, small files packed without wasting boots
    skewed = [TestUnit("heavy.gd", "heavy.gd", None, 103.5, 100.0, True)] + [
        TestUnit(f"small{i}.gd", f"small{i}.gd", None, 5.5, 2.0, True) for i in range(5)
    ]
    skew_buckets = plan_buckets(skewed, jobs=4, boot_secs=3.5)
    check(len(skew_buckets) == 2, f"expected 2 buckets for 1 heavy + 5 tiny, got {len(skew_buckets)}")
    check(skew_buckets[0].units[0].key == "heavy.gd", "heaviest bucket must launch first (LPT)")

    # 5. Isolate mode: 1 unit per bucket, LPT ordered
    iso_buckets = plan_buckets(skewed, jobs=4, boot_secs=3.5, isolate=True)
    check(len(iso_buckets) == 6, f"isolate expected 6 buckets, got {len(iso_buckets)}")
    check(iso_buckets[0].units[0].key == "heavy.gd", "isolate must still be LPT-ordered")

    # 6. Multi-wave packing (max_per_bucket respected, beats 1-per-file makespan)
    many_units = [TestUnit(f"big{i}.gd", f"big{i}.gd", None, 80.0 - i * 5, 76.5 - i * 5, True) for i in range(10)] + [
        TestUnit(f"fast{i:03d}.gd", f"fast{i:03d}.gd", None, 5.0, 1.5, True) for i in range(100)
    ]
    many_buckets = plan_buckets(many_units, jobs=6, boot_secs=3.5, max_per_bucket=12, timeout_secs=600)
    check(all(len(b.units) <= 12 for b in many_buckets), "max_per_bucket=12 violated")
    check(
        all(len(b.units) == 1 or b.est_secs <= 450.0 for b in many_buckets),
        "multi-file bucket approached timeout cap",
    )
    many_ms, _ = simulate_makespan(many_buckets, 6)
    iso_many_ms, _ = simulate_makespan(plan_buckets(many_units, jobs=6, boot_secs=3.5, isolate=True), 6)
    check(many_ms < iso_many_ms, f"packed ({many_ms:.1f}s) should beat 1-per-file ({iso_many_ms:.1f}s)")

    # 7. Unknown file starts early relative to fast known files
    mix = [
        TestUnit("fast.gd", "fast.gd", None, 4.0, 0.5, True),
        TestUnit("unknown.gd", "unknown.gd", None, None, 15.0, False),
    ]
    mix_buckets = plan_buckets(mix, jobs=2, boot_secs=3.5, isolate=True)
    check(mix_buckets[0].units[0].key == "unknown.gd", "unknown file should start before fast known file")

    # 8. Elapsed time parsing
    check(abs((parse_elapsed_secs("456ms") or 0) - 0.456) < 1e-6, "ms parse failed")
    check(abs((parse_elapsed_secs("12s 345ms") or 0) - 12.345) < 1e-6, "s ms parse failed")
    check(abs((parse_elapsed_secs("2min 3s 4ms") or 0) - 123.004) < 1e-6, "min s ms parse failed")
    check(abs((parse_elapsed_secs("1h 1min 1s 500ms") or 0) - 3661.5) < 1e-6, "h min s ms parse failed")

    # 9. GdUnit4 log parsing: passing multi-suite, failing suite, orphans exit 101, no tests found
    sample_pass = (
        "\x1b[36mRun Test Suite: res://tests/unit/a/alpha_test.gd\x1b[0m\n"
        "Statistics: 4 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 1s 250ms\n"
        "Run Test Suite: res://tests/unit/b/beta_test.gd\n"
        "Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 500ms\n"
        "\x1b[34mOverall Summary:\x1b[0m 7 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans |\n"
    )
    b_dummy = Bucket(1, [TestUnit("tests/unit/a/alpha_test.gd", "tests/unit/a/alpha_test.gd", None, 5.0, 1.5, True)], 5.0)
    res_pass = parse_gdunit_output(sample_pass, b_dummy, 0, False, 5.2, "dummy.log")
    check(res_pass.passed and res_pass.cases == 7, f"pass parse failed: {res_pass}")
    check(
        "tests/unit/a/alpha_test.gd" in res_pass.suite_results
        and abs((res_pass.suite_results["tests/unit/a/alpha_test.gd"].elapsed_secs or 0) - 1.25) < 1e-6,
        f"per-suite timing parse failed: {res_pass.suite_results}",
    )

    sample_fail = (
        "ERROR: remote port number must be between 1 and 65535\n"
        "Run Test Suite: res://tests/unit/a/alpha_test.gd\n"
        "    res://tests/unit/a/alpha_test.gd > test_math FAILED 12ms\n"
        "    Expecting: '4' but was '5'\n"
        "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 20ms\n"
        "Overall Summary: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans |\n"
    )
    res_fail = parse_gdunit_output(sample_fail, b_dummy, 100, False, 4.1, "dummy.log")
    check(not res_fail.passed and res_fail.failures == 1, f"fail parse failed: {res_fail}")
    check(
        any("test_math FAILED" in ln for ln in res_fail.failure_lines)
        and not any("remote port number" in ln for ln in res_fail.failure_lines),
        f"failure detail filtering failed: {res_fail.failure_lines}",
    )

    res_orphan = parse_gdunit_output(sample_pass, b_dummy, 101, False, 5.0, "dummy.log")
    check(not res_orphan.passed, "non-zero exit code (101 orphans) must fail bucket")

    res_notests = parse_gdunit_output("No test cases found, abort test run!\nExit code: 0\n", b_dummy, 0, False, 3.0, "dummy.log")
    check(res_notests.no_tests_found and res_notests.passed and res_notests.cases == 0, f"no-tests parse failed: {res_notests}")

    # 10. MSYS path normalization
    check(
        normalize_godot_path("/c/Godot/Godot_v4.7.1-stable_win64_console.exe", is_windows=True)
        == "C:/Godot/Godot_v4.7.1-stable_win64_console.exe",
        "MSYS drive path conversion failed",
    )

    # 11. Unrecorded integration files get higher default body and cap at max_unknown_per_bucket=1
    with tempfile.TemporaryDirectory(prefix="gdunit_bal_int_") as td2:
        root2 = Path(td2)
        (root2 / "tests/unit/u").mkdir(parents=True)
        (root2 / "tests/integration/i").mkdir(parents=True)
        (root2 / "tests/unit/u/u_new_test.gd").write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        for idx_i in range(3):
            (root2 / f"tests/integration/i/int_{idx_i}_test.gd").write_text(
                "extends GdUnitTestSuite\n", encoding="utf-8"
            )
        int_files = discover_test_files(root2, [], run_all=True)
        int_units = build_units(root2, int_files, {}, honor_shards=True, boot_secs=3.5)
        u_unit = [u for u in int_units if u.path.startswith("tests/unit/")][0]
        i_units = [u for u in int_units if u.path.startswith("tests/integration/")]
        check(
            u_unit.body_secs == DEFAULT_UNKNOWN_BODY,
            f"unrecorded unit body expected {DEFAULT_UNKNOWN_BODY}, got {u_unit.body_secs}",
        )
        check(
            all(u.body_secs == DEFAULT_UNKNOWN_INTEGRATION_BODY for u in i_units),
            f"unrecorded integration body expected {DEFAULT_UNKNOWN_INTEGRATION_BODY}, got {[u.body_secs for u in i_units]}",
        )
        # Regime 1 (jobs=4): 3 unknown integration + 1 unknown unit -> at most 1 unknown per bucket
        b_r1 = plan_buckets(int_units, jobs=4, boot_secs=3.5, max_unknown_per_bucket=1)
        check(
            all(sum(1 for u in b.units if not u.is_known) <= 1 for b in b_r1),
            f"Regime 1 co-packed >1 unrecorded unit in one bucket: {b_r1}",
        )
        # Regime 2 (jobs=2, multi-wave with known fast units): still at most 1 unknown per bucket
        known_fast = [
            TestUnit(f"tests/unit/u/k{k}.gd", f"tests/unit/u/k{k}.gd", None, 5.0, 1.5, True)
            for k in range(10)
        ]
        b_r2 = plan_buckets(i_units + known_fast, jobs=2, boot_secs=3.5, max_unknown_per_bucket=1)
        check(
            all(sum(1 for u in b.units if not u.is_known) <= 1 for b in b_r2),
            f"Regime 2 co-packed >1 unrecorded unit in one bucket: {b_r2}",
        )

        # 12. Auto-prune superseded unsharded entries + --prune-stale missing/mismatched shards
        (root2 / "tests/parity").mkdir(parents=True)
        (root2 / "tests/parity/sharded_test.gd").write_text(
            "extends GdUnitTestSuite\n## test-shards: 2\n", encoding="utf-8"
        )
        tsv2 = root2 / "reports/test-times.tsv"
        save_test_times_atomic(
            tsv2,
            {
                "tests/parity/sharded_test.gd": 100,
                "tests/unit/u/u_new_test.gd": 10,
                "tests/unit/u/deleted_test.gd": 15,
            },
            prune_superseded=False,
        )
        pruned_auto = save_test_times_atomic(
            tsv2,
            {
                "tests/parity/sharded_test.gd@0/2": 45,
                "tests/parity/sharded_test.gd@1/2": 40,
            },
            prune_superseded=True,
        )
        check(
            pruned_auto == ["tests/parity/sharded_test.gd"],
            f"auto-prune superseded failed: {pruned_auto}",
        )
        after_auto = load_test_times(tsv2)
        check(
            "tests/parity/sharded_test.gd" not in after_auto
            and "tests/parity/sharded_test.gd@0/2" in after_auto
            and "tests/unit/u/deleted_test.gd" in after_auto,
            f"unexpected keys after auto-prune: {after_auto}",
        )
        pruned_stale = save_test_times_atomic(tsv2, {}, prune_superseded=True, root=root2, prune_missing=True)
        check(
            "tests/unit/u/deleted_test.gd" in pruned_stale,
            f"prune_missing failed to remove deleted file: {pruned_stale}",
        )
        after_stale = load_test_times(tsv2)
        check(
            "tests/unit/u/deleted_test.gd" not in after_stale
            and "tests/unit/u/u_new_test.gd" in after_stale
            and "tests/parity/sharded_test.gd@0/2" in after_stale,
            f"unexpected keys after --prune-stale: {after_stale}",
        )

    # 13. Hard concurrency cap (MAX_JOBS = 8)
    check(DEFAULT_JOBS == 8, f"expected DEFAULT_JOBS == 8, got {DEFAULT_JOBS}")
    check(MAX_JOBS == 8, f"expected MAX_JOBS == 8, got {MAX_JOBS}")
    check(clamp_jobs(10) == 8, f"expected clamp_jobs(10) == 8, got {clamp_jobs(10)}")
    check(clamp_jobs(0) == 1, f"expected clamp_jobs(0) == 1, got {clamp_jobs(0)}")
    clamped_buckets = plan_buckets(med_units, jobs=16, boot_secs=3.5)
    check(
        1 <= len(clamped_buckets) <= MAX_JOBS,
        f"expected plan_buckets(jobs=16) to clamp to <= {MAX_JOBS} buckets, got {len(clamped_buckets)}",
    )

    # 14. Float timings, MIN_BODY_SECS=0.15, and failed-run timing protection
    check(abs(MIN_BODY_SECS - 0.15) < 1e-9, f"expected MIN_BODY_SECS == 0.15, got {MIN_BODY_SECS}")
    check(DEFAULT_MAX_PER_BUCKET == 24, f"expected DEFAULT_MAX_PER_BUCKET == 24, got {DEFAULT_MAX_PER_BUCKET}")
    with tempfile.TemporaryDirectory(prefix="gdunit_bal_float_") as td3:
        root3 = Path(td3)
        tsv3 = root3 / "reports/test-times.tsv"
        save_test_times_atomic(tsv3, {"tests/unit/a/fast_test.gd": 3.75, "tests/unit/a/tiny_test.gd": 0.25})
        raw_tsv3 = tsv3.read_text(encoding="utf-8")
        check("3.75\n" in raw_tsv3 and "0.25\n" in raw_tsv3, f"expected %.2f float timings, got:\n{raw_tsv3}")
        loaded3 = load_test_times(tsv3)
        check(
            abs(loaded3["tests/unit/a/fast_test.gd"] - 3.75) < 1e-6
            and abs(loaded3["tests/unit/a/tiny_test.gd"] - 0.25) < 1e-6,
            f"float reload failed: {loaded3}",
        )
        u_a = TestUnit("tests/unit/a/a_test.gd", "tests/unit/a/a_test.gd", None, 10.0, 6.5, True)
        u_b = TestUnit("tests/unit/a/b_test.gd", "tests/unit/a/b_test.gd", None, 10.0, 6.5, True)
        b_fail_single = Bucket(1, [u_a], 10.0)
        res_fail_single = parse_gdunit_output(sample_fail, b_fail_single, 100, False, 1.2, "f.log")
        b_multi = Bucket(2, [u_a, u_b], 16.5)
        multi_log = (
            "Run Test Suite: res://tests/unit/a/a_test.gd\n"
            "Statistics: 3 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 0 orphans | PASSED 1s 500ms\n"
            "Run Test Suite: res://tests/unit/a/b_test.gd\n"
            "Statistics: 2 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans | FAILED 200ms\n"
            "Overall Summary: 5 test cases | 0 errors | 1 failures | 0 flaky | 0 skipped | 0 orphans |\n"
        )
        res_multi = parse_gdunit_output(multi_log, b_multi, 100, False, 5.2, "m.log")
        upd = collect_timing_updates([res_fail_single, res_multi], boot_secs=3.5)
        check(
            "tests/unit/a/a_test.gd" in upd
            and abs(upd["tests/unit/a/a_test.gd"] - 5.0) < 1e-6
            and "tests/unit/a/b_test.gd" not in upd,
            f"failed-run timing protection failed: {upd}",
        )

    # 15. Orphan defensive gate (even when returncode == 0) + WARNING/orphan detail extraction + summary
    orphan_only_log = (
        "Run Test Suite: res://tests/unit/a/alpha_test.gd\n"
        "WARNING:\n"
        " Detected 2 orphan nodes during test setup! Check before_test() and after_test()!\n"
        "    res://tests/unit/a/alpha_test.gd > test_leak_node\n"
        "Statistics: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans | PASSED 40ms\n"
        "Overall Summary: 1 test cases | 0 errors | 0 failures | 0 flaky | 0 skipped | 2 orphans |\n"
    )
    res_orphan_rc0 = parse_gdunit_output(orphan_only_log, b_dummy, 0, False, 4.0, "o.log")
    check(not res_orphan_rc0.passed and res_orphan_rc0.orphans == 2, f"orphan defensive gate failed: {res_orphan_rc0}")
    check(
        any("Detected 2 orphan" in ln for ln in res_orphan_rc0.failure_lines)
        and any("WARNING:" in ln for ln in res_orphan_rc0.failure_lines),
        f"orphan detail extraction failed: {res_orphan_rc0.failure_lines}",
    )
    summary_with_orphans = format_final_summary(
        [b_dummy.units[0]], [b_dummy], [res_orphan_rc0], 1, 4.0, False, False
    )
    check("2 orphans" in summary_with_orphans, f"summary missing orphan count: {summary_with_orphans}")

    # 16. Tier-split unknown cap (4 unit / 1 integration) + cold-cache packing fallback
    cold_units = [
        TestUnit(f"tests/unit/u/u{i:03d}_test.gd", f"tests/unit/u/u{i:03d}_test.gd", None, None, DEFAULT_UNKNOWN_BODY, False)
        for i in range(80)
    ]
    cold_buckets = plan_buckets(cold_units, jobs=4, boot_secs=3.5)
    check(len(cold_buckets) <= 12, f"cold-cache fallback degenerated to {len(cold_buckets)} buckets for 80 unit tests")
    check(all(len(b.units) <= DEFAULT_MAX_PER_BUCKET for b in cold_buckets), "cold-cache exceeded max_per_bucket")

    # 17. Dev-loop helpers: --tier fast, --domain, --max-secs, --changed, --failed-only, --report-dir
    with tempfile.TemporaryDirectory(prefix="gdunit_bal_devloop_") as td4:
        root4 = Path(td4)
        for d in ("tests/unit/combat", "tests/unit/ui", "tests/integration/combat", "tests/parity"):
            (root4 / d).mkdir(parents=True)
        for rel_f in (
            "tests/unit/combat/fast_test.gd",
            "tests/unit/combat/slow_test.gd",
            "tests/unit/combat/new_test.gd",
            "tests/unit/ui/panel_test.gd",
            "tests/integration/combat/soak_test.gd",
            "tests/parity/fast_parity_test.gd",
            "tests/parity/slow_parity_test.gd",
        ):
            (root4 / rel_f).write_text("extends GdUnitTestSuite\n", encoding="utf-8")
        tmap4 = {
            "tests/unit/combat/fast_test.gd": 4.5,
            "tests/unit/combat/slow_test.gd": 25.0,
            "tests/unit/ui/panel_test.gd": 6.0,
            "tests/integration/combat/soak_test.gd": 90.0,
            "tests/parity/fast_parity_test.gd": 8.0,
            "tests/parity/slow_parity_test.gd": 40.0,
        }
        dom_targets = resolve_domain_targets(root4, "combat,ui")
        check(
            dom_targets == ["tests/unit/combat", "tests/integration/combat", "tests/unit/ui"],
            f"domain resolution failed: {dom_targets}",
        )
        fast_candidates = discover_test_files(root4, [], run_all=True, scan_dirs=TIER_SCAN_DIRS["fast"])
        fast_filtered = filter_fast_tier(fast_candidates, tmap4)
        check(
            "tests/unit/combat/fast_test.gd" in fast_filtered
            and "tests/unit/combat/new_test.gd" in fast_filtered
            and "tests/parity/fast_parity_test.gd" in fast_filtered
            and "tests/unit/combat/slow_test.gd" not in fast_filtered
            and "tests/parity/slow_parity_test.gd" not in fast_filtered,
            f"--tier fast filtering failed: {fast_filtered}",
        )
        mapped = map_changed_files_to_tests(root4, ["src/gameplay/combat/engine.gd", "src/ui/hud.gd"])
        check(
            "tests/unit/combat/fast_test.gd" in mapped and "tests/unit/ui/panel_test.gd" in mapped,
            f"--changed mapping failed: {mapped}",
        )
        lf_path = root4 / LAST_FAILURES_REL_PATH
        save_last_failures(lf_path, ["tests/unit/combat/fast_test.gd"])
        check(
            load_last_failures(lf_path, root4) == ["tests/unit/combat/fast_test.gd"],
            "last-failures roundtrip failed",
        )
        log_d, rep_arg, cleanup_d, retain = resolve_report_paths(root4, "reports/ci", "test1")
        check(
            log_d == root4 / "reports/ci/logs" and rep_arg == "reports/ci" and cleanup_d is None and retain,
            f"resolve_report_paths failed: {(log_d, rep_arg, cleanup_d, retain)}",
        )

    if failures:
        print(f"SELFTEST FAILED ({len(failures)} failures):")
        for f in failures:
            print(f"  - {f}")
        return 1
    print("SELFTEST PASSED (all checks ok)")
    return 0


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Boot-aware LPT load-balanced GdUnit4 test runner.",
        formatter_class=argparse.ArgumentDefaultsHelpFormatter,
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Test files or directories (relative or res:// prefixed).",
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Discover all *_test.gd under tests/unit, tests/integration, and tests/parity.",
    )
    parser.add_argument(
        "--tier",
        choices=("all", "unit", "integration", "parity", "fast", "fast-logic"),
        default=None,
        help="Select test tier: all, unit, integration, parity, fast (unit+parity <=10s or unrecorded unit), or fast-logic (curated tests/fast_logic_manifest.txt).",
    )
    parser.add_argument(
        "--domain",
        default=None,
        help="Comma-separated domain names (e.g. combat,ui) resolved under tests/unit/<d>, tests/integration/<d> (or tests/parity).",
    )
    parser.add_argument(
        "--max-secs",
        type=float,
        default=None,
        help="Filter discovered files to suites with recorded time <= N seconds.",
    )
    parser.add_argument(
        "--changed",
        nargs="?",
        const="",
        default=None,
        metavar="REF",
        help="Run tests matching changed files (git diff --name-only [REF], plus git status -uall when no REF given; hybrid gd_index depth=1 + hub-cut depth=2).",
    )
    parser.add_argument(
        "--changed-full",
        action="store_true",
        help="Disable hub-cutting in --changed and expand transitive reverse-dependents through hub files.",
    )
    parser.add_argument(
        "--failed-only",
        action="store_true",
        help="Re-run only suites recorded as failing in reports/.last-failures.txt by the previous run.",
    )
    parser.add_argument(
        "-j",
        "--jobs",
        type=int,
        default=DEFAULT_JOBS,
        help="Maximum concurrent Godot worker processes (default max: 8; pass --allow-high-jobs to opt into up to 64).",
    )
    parser.add_argument(
        "--allow-high-jobs",
        action="store_true",
        help="Allow --jobs above MAX_JOBS (8) up to 64 for explicit benchmarking.",
    )
    parser.add_argument(
        "--cache",
        action="store_true",
        help=(
            "Opt-in content-addressed pass cache (reports/.test-cache/pass_cache.json); "
            "skips cleanly passing unchanged suites. Note: computed runtime asset paths "
            "(e.g. material_%%s.png) are not hashed by --cache; run uncached after deleting/renaming art or audio assets."
        ),
    )
    parser.add_argument(
        "--no-debug-flag",
        action="store_true",
        help="Omit '-d --remote-debug tcp://127.0.0.1:0' for faster runs; automatically re-run any failing/orphan suite WITH debug flags.",
    )
    parser.add_argument(
        "--isolate",
        action="store_true",
        help="Disable multi-file packing (1 unit per Godot process, LPT-ordered).",
    )
    parser.add_argument(
        "--no-shards",
        action="store_true",
        help="Ignore '## test-shards: N' annotations.",
    )
    parser.add_argument(
        "--import",
        dest="run_import",
        action="store_true",
        help="Run 'godot --headless --path . --import' before tests (auto-enabled if .godot/ is missing).",
    )
    parser.add_argument(
        "--timeout",
        type=int,
        default=DEFAULT_TIMEOUT,
        help="Per-bucket timeout in seconds.",
    )
    parser.add_argument(
        "--godot",
        default=None,
        help="Path to Godot console executable (overrides GODOT_CONSOLE env).",
    )
    parser.add_argument(
        "--plan",
        "--dry-run",
        dest="dry_run",
        action="store_true",
        help="Print balanced worker bucket plan and exit 0 without running Godot.",
    )
    parser.add_argument(
        "--record-times",
        action="store_true",
        help="Atomically update reports/test-times.tsv with measured passing suite timings (auto-prunes superseded unsharded keys).",
    )
    parser.add_argument(
        "--prune-stale",
        action="store_true",
        help="Prune stale entries (missing files, outdated shard counts, and unsharded keys superseded by @i/N shards) from reports/test-times.tsv.",
    )
    parser.add_argument(
        "--max-per-bucket",
        type=int,
        default=DEFAULT_MAX_PER_BUCKET,
        help="Maximum test files packed into a single bucket.",
    )
    parser.add_argument(
        "--max-unknown-per-bucket",
        type=int,
        default=None,
        help="Override maximum unrecorded test files per bucket across all tiers (<=0 disables cap; default: 1 integration, 4 unit).",
    )
    parser.add_argument(
        "--max-unknown-unit-per-bucket",
        type=int,
        default=None,
        help="Maximum unrecorded non-integration test files per bucket (default: 4; auto-relaxed on cold cache).",
    )
    parser.add_argument(
        "--boot-secs",
        type=float,
        default=DEFAULT_BOOT_SECS,
        help="Estimated Godot process boot overhead in seconds.",
    )
    parser.add_argument(
        "--unknown-secs",
        type=float,
        default=DEFAULT_UNKNOWN_BODY,
        help="Conservative body time estimate (s) for non-integration files missing from reports/test-times.tsv.",
    )
    parser.add_argument(
        "--unknown-integration-secs",
        type=float,
        default=DEFAULT_UNKNOWN_INTEGRATION_BODY,
        help="Conservative body time estimate (s) for tests/integration/ files missing from reports/test-times.tsv.",
    )
    parser.add_argument(
        "--report-dir",
        default=None,
        help="Directory to write retained GdUnit4 reports (<dir>/bNN) and bucket logs (<dir>/logs/bucket_NN.log).",
    )
    parser.add_argument(
        "--keep-logs",
        action="store_true",
        help="Retain temporary bucket logs and GdUnit4 report directories after exit.",
    )
    parser.add_argument(
        "--selftest",
        action="store_true",
        help="Run built-in pure-Python unit tests and exit.",
    )
    return parser.parse_args(argv)


def main(argv: Optional[list[str]] = None, root: Optional[Path] = None) -> int:
    args = parse_args(sys.argv[1:] if argv is None else argv)

    if args.selftest:
        return run_selftest()

    root = Path(__file__).resolve().parent.parent if root is None else root
    times_path = root / TIMES_REL_PATH
    last_failures_path = root / LAST_FAILURES_REL_PATH

    has_selector = bool(
        args.all
        or args.paths
        or args.tier is not None
        or args.domain is not None
        or args.changed is not None
        or args.failed_only
    )

    if args.prune_stale and not has_selector:
        pruned = save_test_times_atomic(times_path, {}, prune_superseded=True, root=root, prune_missing=True)
        print(f"Pruned {len(pruned)} stale timing entry(s) from {TIMES_REL_PATH}.")
        for k in pruned:
            print(f"  - {k}")
        return 0

    if not has_selector:
        print(
            "Error: specify one or more test paths, --all, --tier, --domain, --changed, --failed-only, --prune-stale, or --selftest.",
            file=sys.stderr,
        )
        return 2

    times = load_test_times(times_path)

    other_selectors = bool(
        args.all or args.paths or args.tier is not None or args.domain is not None or args.changed is not None
    )
    files: list[str] = []
    seen_files: set[str] = set()

    def _extend_files(more: Iterable[str]) -> None:
        for rel in more:
            if rel not in seen_files:
                seen_files.add(rel)
                files.append(rel)

    try:
        if args.all:
            _extend_files(discover_test_files(root, [], run_all=True))
        if args.tier == "fast-logic" and not args.all:
            manifest_files = load_manifest_files(root, root / FAST_LOGIC_MANIFEST_REL_PATH)
            if args.domain is not None:
                domain_targets = resolve_domain_targets(root, args.domain, tier="fast")
                domain_set = set(discover_test_files(root, domain_targets, run_all=False))
                manifest_files = [f for f in manifest_files if f in domain_set]
            _extend_files(manifest_files)
        elif args.domain is not None:
            domain_targets = resolve_domain_targets(root, args.domain, tier=args.tier)
            _extend_files(discover_test_files(root, domain_targets, run_all=False))
        elif args.tier is not None and not args.all:
            _extend_files(discover_test_files(root, [], run_all=True, scan_dirs=TIER_SCAN_DIRS[args.tier]))
        if args.paths:
            _extend_files(discover_test_files(root, args.paths, run_all=False))
        if args.changed is not None:
            changed_paths = get_git_changed_files(root, args.changed)
            changed_info: dict[str, Any] = {}
            changed_mapped = map_changed_files_to_tests(
                root,
                changed_paths,
                changed_full=args.changed_full,
                info=changed_info,
            )
            _extend_files(changed_mapped)
            changed_hubs = changed_info.get("changed_hubs", [])
            cut_hubs = changed_info.get("cut_hubs", [])
            if changed_hubs:
                hub_desc = ", ".join(f"{h['file']} ({h['fanout']} rdeps)" for h in changed_hubs[:5])
                if len(changed_hubs) > 5:
                    hub_desc += f", +{len(changed_hubs) - 5} more"
                mode_note = (
                    "expanding full transitive closure (--changed-full)"
                    if args.changed_full
                    else "hub-cut active; pass --changed-full for full transitive closure"
                )
                print(
                    f"[NOTE] --changed: hub file(s) changed: {hub_desc} ({mode_note})",
                    file=sys.stderr,
                )
            if cut_hubs:
                sample = ", ".join(cut_hubs[:5])
                if len(cut_hubs) > 5:
                    sample += f", +{len(cut_hubs) - 5} more"
                print(
                    f"[NOTE] --changed: stopped depth=2 expansion at {len(cut_hubs)} hub file(s): {sample} "
                    f"(pass --changed-full for full transitive closure)",
                    file=sys.stderr,
                )
            if not changed_mapped:
                unmapped_runtime = [
                    rel
                    for raw in changed_paths
                    if (rel := normalize_rel_path(raw, root)) and is_runtime_or_data_path(rel)
                ]
                if unmapped_runtime:
                    sample = ", ".join(unmapped_runtime[:5])
                    if len(unmapped_runtime) > 5:
                        sample += f", +{len(unmapped_runtime) - 5} more"
                    print(
                        f"[WARN] --changed: runtime/data changes mapped to 0 GdUnit4 suites ({sample})",
                        file=sys.stderr,
                    )
    except (FileNotFoundError, RuntimeError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 2

    if args.failed_only:
        prev_failed = load_last_failures(last_failures_path, root)
        if not prev_failed:
            print(f"No recorded failures in {LAST_FAILURES_REL_PATH}; nothing to run.")
            return 0
        if other_selectors:
            prev_set = set(prev_failed)
            files = [f for f in files if f in prev_set]
        else:
            files = prev_failed

    if args.tier == "fast":
        files = filter_fast_tier(files, times, max_secs=FAST_TIER_MAX_SECS)
    if args.max_secs is not None:
        files = filter_by_max_secs(files, times, max_secs=args.max_secs)

    if not files:
        if args.changed is not None or args.failed_only:
            print("No matching *_test.gd files selected; nothing to run.")
            return 0
        print("Error: no *_test.gd files matched the given targets.", file=sys.stderr)
        return 2

    units = build_units(
        root=root,
        files=files,
        times=times,
        honor_shards=not args.no_shards,
        boot_secs=args.boot_secs,
        unknown_body=args.unknown_secs,
        unknown_integration_body=args.unknown_integration_secs,
    )

    is_full_run = bool(
        (
            args.all
            or (args.tier == "all" and args.domain is None)
            or (args.failed_only and not other_selectors)
        )
        and args.max_secs is None
    )

    godot_console = resolve_godot_console(args.godot)
    test_cache_mod: Any = None
    pass_cache: Any = None
    cache_partition: Any = None
    if args.cache:
        test_cache_mod = _load_qa_module("test_cache")
        godot_version = test_cache_mod.probe_godot_version(
            godot_console,
            allow_spawn=not args.dry_run,
        )
        runner_flags = {
            "no_shards": bool(args.no_shards),
            "no_debug_flag": bool(args.no_debug_flag),
        }
        pass_cache = test_cache_mod.TestPassCache(
            root,
            godot_version=godot_version,
            runner_flags=runner_flags,
        )
        cache_partition = pass_cache.partition_units(units)
        print(
            test_cache_mod.format_cache_summary(
                len(cache_partition.hits),
                len(cache_partition.misses),
            ),
            flush=True,
        )
        if not cache_partition.misses:
            if not args.dry_run:
                hit_results = (
                    [
                        BucketResult(
                            bucket=Bucket(index=0, units=list(cache_partition.hits), est_secs=0.0),
                            returncode=0,
                            timed_out=False,
                            wall_secs=0.0,
                            cases=0,
                            errors=0,
                            failures=0,
                            flaky=0,
                            skipped=0,
                            orphans=0,
                            has_summary=False,
                            no_tests_found=False,
                            summary_line="",
                            suite_results={},
                            failure_lines=[],
                            log_path="",
                            passed=True,
                        )
                    ]
                    if cache_partition.hits
                    else []
                )
                update_last_failures(
                    last_failures_path,
                    root,
                    hit_results,
                    overall_ok=True,
                    is_full_run=is_full_run,
                )
            return 0
        units = cache_partition.misses

    eff_max_jobs = MAX_HIGH_JOBS if args.allow_high_jobs else MAX_JOBS
    if args.jobs > eff_max_jobs:
        print(f"Notice: clamping --jobs {args.jobs} to maximum {eff_max_jobs}.", file=sys.stderr)
    requested_jobs = clamp_jobs(args.jobs, max_jobs=eff_max_jobs)
    eff_jobs = max(1, min(requested_jobs, len(units)))
    buckets = plan_buckets(
        units=units,
        jobs=eff_jobs,
        boot_secs=args.boot_secs,
        max_per_bucket=args.max_per_bucket,
        isolate=args.isolate,
        timeout_secs=args.timeout,
        max_unknown_per_bucket=args.max_unknown_per_bucket,
        max_unknown_unit_per_bucket=args.max_unknown_unit_per_bucket,
        max_jobs=eff_max_jobs,
    )
    eff_jobs = max(1, min(eff_jobs, len(buckets)))

    if args.dry_run:
        print_plan(units, buckets, eff_jobs, args.boot_secs, args.max_per_bucket, args.isolate)
        return 0

    if args.run_import or not (root / ".godot").is_dir():
        try:
            rc = run_import_step(root, godot_console, args.timeout)
        except KeyboardInterrupt:
            kill_active_procs()
            return 130
        if rc != 0:
            print(f"Error: godot --import failed with exit code {rc}", file=sys.stderr)
            return rc

    run_id = f"{os.getpid()}_{uuid.uuid4().hex[:8]}"
    log_dir, report_base_arg, repo_report_dir, retain_report_dir = resolve_report_paths(
        root, args.report_dir, run_id
    )

    est_ms, _ = simulate_makespan(buckets, eff_jobs)
    mode_lbl = "isolate" if args.isolate else f"balanced(max={args.max_per_bucket})"
    dbg_lbl = ", no-debug-flag" if args.no_debug_flag else ""
    print(
        f"== Running {len(units)} units in {len(buckets)} buckets "
        f"(jobs={eff_jobs}, {mode_lbl}{dbg_lbl}, est {est_ms:.1f}s) ==",
        flush=True,
    )

    def _submit_bucket(executor: concurrent.futures.ThreadPoolExecutor, bucket: Bucket, debug_flag: bool) -> concurrent.futures.Future:
        if debug_flag:
            # Preserve 6-arg call shape for compatibility with existing mocks.
            return executor.submit(
                run_bucket,
                bucket,
                root,
                godot_console,
                log_dir,
                report_base_arg,
                args.timeout,
            )
        return executor.submit(
            run_bucket,
            bucket,
            root,
            godot_console,
            log_dir,
            report_base_arg,
            args.timeout,
            include_debug_flag=False,
        )

    def _report_result(res: BucketResult, prefix: str = "") -> None:
        b = res.bucket
        n_files = len(b.units)
        file_lbl = "1 file" if n_files == 1 else f"{n_files} files"
        if res.no_tests_found and res.passed and not res.has_summary:
            print(
                f"{prefix}skip    B{b.index:02d}  ({file_lbl}, 0 cases, {res.wall_secs:5.1f}s est {b.est_secs:5.1f}s)  "
                f"[{format_bucket_files(b)}] (no gdUnit tests)",
                flush=True,
            )
        elif res.passed and res.orphans == 0:
            print(
                f"{prefix}ok      B{b.index:02d}  ({file_lbl}, {res.cases} cases, {res.wall_secs:5.1f}s est {b.est_secs:5.1f}s)  "
                f"[{format_bucket_files(b)}]",
                flush=True,
            )
        else:
            reason_parts: list[str] = []
            if res.timed_out:
                reason_parts.append(f"TIMEOUT>{args.timeout}s")
            else:
                reason_parts.append(f"exit={res.returncode}")
            if res.has_summary:
                reason_parts.append(f"{res.errors} err | {res.failures} fail")
                if res.orphans > 0:
                    reason_parts.append(f"{res.orphans} orphans")
            else:
                reason_parts.append("no summary")
            reason = ", ".join(reason_parts)
            print(
                f"{prefix}FAILED  B{b.index:02d}  ({file_lbl}, {res.cases} cases, {res.wall_secs:5.1f}s est {b.est_secs:5.1f}s, {reason})  "
                f"[{format_bucket_files(b)}]",
                flush=True,
            )
            for fl in res.failure_lines:
                print(f"        {fl}", flush=True)
            if n_files > 1:
                failing_paths = [
                    p
                    for p, sr in res.suite_results.items()
                    if sr.errors > 0 or sr.failures > 0 or sr.orphans > 0 or not sr.status.startswith("PASSED")
                ]
                repro_paths = failing_paths if failing_paths else [u.path for u in b.units]
                print(
                    f"        hint: re-run isolated with: python -I tools/run-tests-balanced.py "
                    f"--isolate {' '.join(repro_paths)}",
                    flush=True,
                )

    t_start = time.monotonic()
    results: list[BucketResult] = []
    retry_results: list[BucketResult] = []
    flaky_retry_results: list[BucketResult] = []
    retried_keys: set[str] = set()
    interrupted = False
    pool = concurrent.futures.ThreadPoolExecutor(max_workers=eff_jobs)
    try:
        futures = [_submit_bucket(pool, bucket, not args.no_debug_flag) for bucket in buckets]
        for fut in concurrent.futures.as_completed(futures):
            res = fut.result()
            results.append(res)
            _report_result(res)

        if args.no_debug_flag:
            failed_pass1 = [
                r
                for r in results
                if not r.passed or r.orphans > 0 or r.timed_out or r.returncode != 0
            ]
            if failed_pass1:
                retry_units = extract_failing_units(failed_pass1)
                retried_keys = {u.key for u in retry_units}
                start_idx = max((b.index for b in buckets), default=0) + 1
                retry_buckets = [
                    Bucket(
                        index=start_idx + offset,
                        units=[u],
                        est_secs=args.boot_secs + u.body_secs,
                        pinned=True,
                        shard=u.shard,
                    )
                    for offset, u in enumerate(retry_units)
                ]
                print(
                    f"== Re-running {len(retry_units)} failing suite(s) WITH -d --remote-debug tcp://127.0.0.1:0 for full traces ==",
                    flush=True,
                )
                retry_futures = [_submit_bucket(pool, rb, True) for rb in retry_buckets]
                for fut in concurrent.futures.as_completed(retry_futures):
                    rres = fut.result()
                    retry_results.append(rres)
                    _report_result(rres, prefix="retry ")
                    if rres.passed and rres.orphans == 0 and not rres.timed_out and rres.returncode == 0:
                        flaky_retry_results.append(rres)
                        print(
                            f"   [FLAKY] {format_bucket_files(rres.bucket)} failed without -d but passed on debug retry "
                            f"(treating run as FLAKY failure, exit {EXIT_FLAKY_RETRY})",
                            file=sys.stderr,
                            flush=True,
                        )
    except KeyboardInterrupt:
        interrupted = True
        print("\nInterrupted (SIGINT) — terminating active Godot workers...", file=sys.stderr, flush=True)
        pool.shutdown(wait=False, cancel_futures=True)
        kill_active_procs()
    finally:
        kill_active_procs()
        pool.shutdown(wait=True, cancel_futures=True)
        if retain_report_dir:
            print(f"   reports kept at: {report_base_arg} (logs at: {log_dir})", flush=True)
        elif args.keep_logs:
            print(f"   logs kept at: {log_dir}", flush=True)
            if repo_report_dir is not None and repo_report_dir.exists():
                print(f"   reports kept at: {repo_report_dir}", flush=True)
        else:
            shutil.rmtree(log_dir, ignore_errors=True)
            if repo_report_dir is not None and repo_report_dir.exists():
                shutil.rmtree(repo_report_dir, ignore_errors=True)

    if interrupted:
        return 130

    wall_total = time.monotonic() - t_start
    if retry_results:
        final_results = merge_retry_results(results, retry_results, retried_keys, boot_secs=args.boot_secs)
    else:
        final_results = results
    total_cases = sum(r.cases for r in final_results)
    failed_buckets = [
        r
        for r in final_results
        if not r.passed or r.orphans > 0 or r.timed_out or r.returncode != 0
    ]

    all_skipped = (
        len(final_results) > 0
        and total_cases == 0
        and all(r.no_tests_found for r in final_results)
    )
    all_ran = (
        len(results) == len(buckets)
        and (not retried_keys or len(retry_results) == len(retried_keys))
    )
    has_flaky_retry = len(flaky_retry_results) > 0
    overall_ok = (
        len(failed_buckets) == 0
        and not has_flaky_retry
        and all_ran
        and not all_skipped
    )

    recorded_failures = update_last_failures(
        last_failures_path,
        root,
        final_results,
        overall_ok=overall_ok,
        is_full_run=is_full_run,
    )
    if recorded_failures and not overall_ok:
        print(
            f"   saved {len(recorded_failures)} failing suite(s) to {LAST_FAILURES_REL_PATH} "
            f"(re-run with --failed-only)",
            flush=True,
        )

    if pass_cache is not None and cache_partition is not None:
        cached_count = pass_cache.record_passes(
            cache_partition.computed_hashes,
            results,
            exclude_keys=retried_keys,
        )
        if cached_count > 0:
            print(
                f"   cached {cached_count} passing suite(s) to {test_cache_mod.CACHE_REL_PATH}",
                flush=True,
            )

    if args.record_times or args.prune_stale:
        updates = collect_timing_updates(final_results, args.boot_secs) if args.record_times else {}
        if updates or args.prune_stale:
            pruned = save_test_times_atomic(
                times_path,
                updates,
                prune_superseded=True,
                root=root,
                prune_missing=args.prune_stale,
            )
            if updates:
                print(f"   recorded {len(updates)} suite timing(s) to {TIMES_REL_PATH}", flush=True)
            if pruned:
                print(f"   pruned {len(pruned)} stale timing entry(s) from {TIMES_REL_PATH}", flush=True)

    summary_buckets = [r.bucket for r in final_results]
    print(
        format_final_summary(
            units,
            summary_buckets,
            final_results,
            eff_jobs,
            wall_total,
            overall_ok,
            all_skipped,
            flaky_retry_count=len(flaky_retry_results),
        ),
        flush=True,
    )
    if overall_ok:
        return 0
    if len(failed_buckets) == 0 and has_flaky_retry and all_ran and not all_skipped:
        return EXIT_FLAKY_RETRY
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
