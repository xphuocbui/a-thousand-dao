#!/usr/bin/env python3
"""Content-addressed GdUnit4 pass cache (`tools/qa/test_cache.py`).

Strictly opt-in via `--cache` on `tools/run-tests-balanced.py` so CI and full
gates never silently skip suites. Uses Python stdlib only.

Cache key per test unit = SHA-256 of:
  - suite file contents
  - forward dependency graph (.gd / .tscn) from `tools/qa/gd_index.py`
  - literal `res://<relpath>` file dependencies from the suite and ALL `.gd`
    forward dependencies (both `"..."` and `'...'`, skipping comment-only lines)
  - lazy `src/**/*.gd` tree digest for directory-scanning suites only
    (suite or test-side forward `.gd` dep references `DirAccess.open` /
    `DirAccess.get_files_at` / `DirAccess.get_directories_at`, excluding
    `tests/framework/dao_test_suite.gd`, OR suite/any forward `.gd` dep
    contains a `"res://src..."` directory literal)
  - unconditional workspace-assets digest (computed once per `TestPassCache`):
      - all recursive `assets/data/**/*.{json,bin}`
      - all recursive `assets/map/**/*.bin`
      - all recursive `assets/l10n/**/*.{po,mo}`
      - `project.godot`, `bin/**/*.gdextension`
      - `addons/gdUnit4/**/*.{gd,cfg,tscn}`
      - non-`.gd` fixture files under `tests/**/*.{json,txt,tres,cfg}`
      - metadata-only `(relpath, size)` asset manifest over `assets/**/*.{png,webp,ogg,wav,mp3,gdshader}`
      - relevant runtime env vars (`TTD_*`, `FIGHT_*`, `WORLD_CORE_*`, `WORLD_SIM_*`, `GDUNIT_*`)
  - native binaries (`bin/windows/*.dll`, `bin/linux/*.so`) mtime_ns + size + sha256
  - Godot executable version string
  - relevant runner flags
"""

from __future__ import annotations

import dataclasses
import hashlib
import importlib.util
import json
import os
import re
import subprocess
import sys
import time
import uuid
from pathlib import Path
from typing import Any, Callable, Iterable, Mapping, Optional

CACHE_SCHEMA_VERSION = 6
CACHE_REL_PATH = "reports/.test-cache/pass_cache.json"

_DIR_ACCESS_SCAN_RE = re.compile(r"\bDirAccess\.(?:open|get_files_at|get_directories_at)\b")
_RES_SRC_DIR_RE = re.compile(r'["\']res://src(?:/[A-Za-z0-9_.\-]+)*/?["\']')
_RES_LITERAL_RE = re.compile(r'"res://([^"\r\n]+)"|\'res://([^\'\r\n]+)\'')
_FILE_EXT_LITERAL_RE = re.compile(r'\.[A-Za-z0-9_]+["\']$')
_CACHEABLE_MULTI_FAILURE_EXIT_CODES: frozenset[int] = frozenset({0, 100, 101})
_EXCLUDED_DIR_ACCESS_HELPERS: frozenset[str] = frozenset(
    {
        "tests/framework/dao_test_suite.gd",
    }
)

_WORKSPACE_DIR_EXTS: tuple[tuple[str, frozenset[str]], ...] = (
    ("assets/data", frozenset({".json", ".bin"})),
    ("assets/map", frozenset({".bin"})),
    ("assets/l10n", frozenset({".po", ".mo"})),
    ("bin", frozenset({".gdextension"})),
    ("addons/gdUnit4", frozenset({".gd", ".cfg", ".tscn"})),
    ("tests", frozenset({".json", ".txt", ".tres", ".cfg"})),
)
_WORKSPACE_SINGLE_FILES: tuple[str, ...] = ("project.godot",)
_ASSET_MANIFEST_ROOT = "assets"
_ASSET_MANIFEST_EXTS: frozenset[str] = frozenset(
    {".png", ".webp", ".ogg", ".wav", ".mp3", ".gdshader"}
)
_RELEVANT_ENV_PREFIXES: tuple[str, ...] = (
    "TTD_",
    "FIGHT_",
    "WORLD_CORE_",
    "WORLD_SIM_",
    "GDUNIT_",
)
_NATIVE_DIRS_AND_EXTS: tuple[tuple[str, str], ...] = (
    ("bin/windows", ".dll"),
    ("bin/linux", ".so"),
)


def _load_gd_index() -> Any:
    mod_name = "_gd_index_for_test_cache"
    existing = sys.modules.get(mod_name)
    if existing is not None:
        return existing
    gd_index_path = Path(__file__).resolve().with_name("gd_index.py")
    spec = importlib.util.spec_from_file_location(mod_name, gd_index_path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Could not load gd_index.py from {gd_index_path}")
    mod = importlib.util.module_from_spec(spec)
    sys.modules[mod_name] = mod
    spec.loader.exec_module(mod)
    return mod


def sha256_file(path: Path) -> Optional[str]:
    """Return hex SHA-256 of `path`, or None if unreadable."""
    h = hashlib.sha256()
    try:
        with path.open("rb") as fh:
            while True:
                chunk = fh.read(65536)
                if not chunk:
                    break
                h.update(chunk)
    except OSError:
        return None
    return h.hexdigest()


def probe_godot_version(
    godot_console: str,
    *,
    allow_spawn: bool = True,
    runner: Optional[Callable[[list[str]], str]] = None,
) -> str:
    """Return Godot executable version string (or metadata fallback when spawning is disabled)."""
    if runner is not None:
        try:
            out = runner([godot_console, "--version"]).strip()
            if out:
                return out
        except Exception:
            pass
        return f"{godot_console}:unknown"

    exe_path = Path(godot_console)
    meta_suffix = ""
    try:
        st = exe_path.stat()
        meta_suffix = f"|mtime={st.st_mtime_ns}|size={st.st_size}"
    except OSError:
        pass

    if not allow_spawn:
        return f"exe:{godot_console}{meta_suffix}"

    try:
        res = subprocess.run(
            [godot_console, "--version"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=5,
            check=False,
        )
        ver = (res.stdout or res.stderr or "").strip().splitlines()
        if res.returncode == 0 and ver:
            return ver[0].strip()
    except (OSError, subprocess.TimeoutExpired):
        pass
    return f"exe:{godot_console}{meta_suffix}"


def compute_native_fingerprint(root: Path) -> list[dict[str, Any]]:
    """Return sorted fingerprint entries (path, mtime_ns, size, sha256) for native DLL/SO binaries."""
    entries: list[dict[str, Any]] = []
    for rel_dir, ext in _NATIVE_DIRS_AND_EXTS:
        full_dir = root / rel_dir
        if not full_dir.is_dir():
            continue
        for child in sorted(full_dir.iterdir()):
            if not child.is_file() or child.suffix.lower() != ext:
                continue
            try:
                st = child.stat()
            except OSError:
                continue
            digest = sha256_file(child)
            if digest is None:
                continue
            entries.append(
                {
                    "path": child.relative_to(root).as_posix(),
                    "mtime_ns": st.st_mtime_ns,
                    "size": st.st_size,
                    "sha256": digest,
                }
            )
    entries.sort(key=lambda item: item["path"])
    return entries


def _collect_asset_manifest(root: Path) -> list[list[Any]]:
    """Collect sorted metadata-only `[relpath, size]` entries for `assets/**/*.{png,webp,ogg,wav,mp3,gdshader}`.

    Stat-only (uses `os.scandir` DirEntry metadata with zero file reads) so deleting,
    renaming, or resizing icons, portraits, audio, or shaders invalidates `--cache` cleanly.
    """
    assets_dir = root / _ASSET_MANIFEST_ROOT
    if not assets_dir.is_dir():
        return []
    entries: list[list[Any]] = []
    stack: list[tuple[str, str]] = [(str(assets_dir), _ASSET_MANIFEST_ROOT)]
    while stack:
        cur_dir, rel_dir = stack.pop()
        try:
            with os.scandir(cur_dir) as it:
                for entry in it:
                    try:
                        if entry.is_dir(follow_symlinks=False):
                            stack.append((entry.path, f"{rel_dir}/{entry.name}"))
                        elif entry.is_file(follow_symlinks=False):
                            name = entry.name
                            dot = name.rfind(".")
                            if dot != -1 and name[dot:].lower() in _ASSET_MANIFEST_EXTS:
                                entries.append(
                                    [f"{rel_dir}/{name}", entry.stat(follow_symlinks=False).st_size]
                                )
                    except OSError:
                        continue
        except OSError:
            continue
    entries.sort(key=lambda item: item[0])
    return entries


def compute_workspace_digest(
    root: Path,
    env: Optional[Mapping[str, str]] = None,
) -> str:
    """Compute one deterministic SHA-256 over shared workspace assets, asset manifest, plugin/config files, fixtures, and runtime env."""
    file_entries: list[list[Optional[str]]] = []
    seen: set[str] = set()

    def _add_file(path: Path) -> None:
        rel = path.relative_to(root).as_posix()
        if rel in seen:
            return
        seen.add(rel)
        file_entries.append([rel, sha256_file(path)])

    for rel_file in _WORKSPACE_SINGLE_FILES:
        full_file = root / rel_file
        if full_file.is_file():
            _add_file(full_file)

    for rel_dir, exts in _WORKSPACE_DIR_EXTS:
        full_dir = root / rel_dir
        if not full_dir.is_dir():
            continue
        for child in sorted(full_dir.rglob("*")):
            if child.is_file() and child.suffix.lower() in exts:
                _add_file(child)

    file_entries.sort(key=lambda item: item[0] or "")
    asset_manifest = _collect_asset_manifest(root)
    env_map = os.environ if env is None else env
    relevant_env = sorted(
        [k, str(v)]
        for k, v in env_map.items()
        if any(k.startswith(pfx) for pfx in _RELEVANT_ENV_PREFIXES)
    )
    payload = {"files": file_entries, "asset_manifest": asset_manifest, "env": relevant_env}
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(canonical).hexdigest()


def compute_src_tree_digest(root: Path) -> str:
    """Compute one deterministic SHA-256 over all recursive `src/**/*.gd` files."""
    src_dir = root / "src"
    file_entries: list[list[Optional[str]]] = []
    if src_dir.is_dir():
        for child in sorted(src_dir.rglob("*.gd")):
            if child.is_file():
                rel = child.relative_to(root).as_posix()
                file_entries.append([rel, sha256_file(child)])
    file_entries.sort(key=lambda item: item[0] or "")
    canonical = json.dumps({"src_gd": file_entries}, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(canonical).hexdigest()


def _detect_src_scan_markers(path: Path) -> tuple[bool, bool]:
    """Return `(has_dir_access_scan, has_res_src_dir_literal)` for a `.gd` file, skipping comment-only lines."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return False, False
    has_dir_access = False
    has_res_src_dir = False
    for raw_line in text.splitlines():
        if raw_line.lstrip().startswith("#"):
            continue
        if not has_dir_access and _DIR_ACCESS_SCAN_RE.search(raw_line):
            has_dir_access = True
        if not has_res_src_dir:
            for literal in _RES_SRC_DIR_RE.findall(raw_line):
                if not _FILE_EXT_LITERAL_RE.search(literal):
                    has_res_src_dir = True
                    break
        if has_dir_access and has_res_src_dir:
            break
    return has_dir_access, has_res_src_dir


def _extract_res_file_literals(path: Path, root_resolved: Path) -> list[str]:
    """Return sorted repo-relative paths for `res://...` literals resolving to regular files inside `root_resolved`."""
    try:
        text = path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return []
    found: set[str] = set()
    for raw_line in text.splitlines():
        if raw_line.lstrip().startswith("#"):
            continue
        for match in _RES_LITERAL_RE.finditer(raw_line):
            raw_rel = match.group(1) if match.group(1) is not None else match.group(2)
            if not raw_rel or raw_rel.startswith("/") or raw_rel.endswith("/") or "\x00" in raw_rel:
                continue
            try:
                candidate = (root_resolved / raw_rel).resolve()
                rel_norm = candidate.relative_to(root_resolved).as_posix()
                if candidate.is_file():
                    found.add(rel_norm)
            except (OSError, ValueError):
                continue
    return sorted(found)


def load_cache(cache_path: Path) -> dict[str, dict[str, Any]]:
    """Load persisted pass cache entries from disk; returns empty dict if absent or corrupt."""
    if not cache_path.is_file():
        return {}
    try:
        data = json.loads(cache_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError, ValueError):
        return {}
    if not isinstance(data, dict) or data.get("schema_version") != CACHE_SCHEMA_VERSION:
        return {}
    entries = data.get("entries")
    if not isinstance(entries, dict):
        return {}
    clean: dict[str, dict[str, Any]] = {}
    for k, v in entries.items():
        if isinstance(k, str) and isinstance(v, dict) and isinstance(v.get("hash"), str):
            clean[k] = v
    return clean


def save_cache_atomic(cache_path: Path, entries: dict[str, dict[str, Any]]) -> None:
    """Persist pass cache atomically via temp file + os.replace()."""
    cache_path.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "schema_version": CACHE_SCHEMA_VERSION,
        "entries": dict(sorted(entries.items())),
    }
    tmp_path = cache_path.with_name(f".{cache_path.name}.{os.getpid()}.{uuid.uuid4().hex[:8]}.tmp")
    tmp_path.write_text(
        json.dumps(payload, indent=2, sort_keys=True) + "\n",
        encoding="utf-8",
        newline="\n",
    )
    try:
        os.replace(tmp_path, cache_path)
    except Exception:
        if tmp_path.exists():
            try:
                tmp_path.unlink()
            except OSError:
                pass
        raise


def is_result_cacheable(
    *,
    cases: int,
    errors: int,
    failures: int,
    orphans: int,
    skipped: int,
    status: str,
    timed_out: bool = False,
    has_summary: bool = True,
    unexpected_skipped: Optional[int] = None,
) -> bool:
    """Return True strictly when a suite passed with 0 errors, 0 failures, 0 orphans, 0 unexpected skips."""
    skip_count = skipped if unexpected_skipped is None else unexpected_skipped
    return (
        not timed_out
        and has_summary
        and cases > 0
        and errors == 0
        and failures == 0
        and orphans == 0
        and skip_count == 0
        and status.startswith("PASSED")
    )


@dataclasses.dataclass
class PartitionResult:
    hits: list[Any]
    misses: list[Any]
    computed_hashes: dict[str, str]


class TestPassCache:
    """Computes content-addressed SHA-256 keys and manages `reports/.test-cache/pass_cache.json`."""

    def __init__(
        self,
        root: Path,
        *,
        godot_version: str,
        runner_flags: Optional[dict[str, Any]] = None,
        cache_path: Optional[Path] = None,
        use_gd_index_cache: bool = True,
        gd_index_module: Any = None,
        env: Optional[Mapping[str, str]] = None,
    ) -> None:
        self.root = root
        self._root_resolved = root.resolve()
        self.godot_version = godot_version
        self.runner_flags = dict(runner_flags or {})
        self.cache_path = cache_path if cache_path is not None else (root / CACHE_REL_PATH)
        self.entries: dict[str, dict[str, Any]] = load_cache(self.cache_path)

        self._gdi = gd_index_module if gd_index_module is not None else _load_gd_index()
        self._index, _ = self._gdi.load_or_build_index(root, use_cache=use_gd_index_cache)
        self._outgoing, _ = self._gdi.build_dependency_graph(self._index)
        self._native_fp = compute_native_fingerprint(root)
        self._workspace_digest = compute_workspace_digest(root, env=env)
        self._file_sha_cache: dict[str, Optional[str]] = {}
        self._file_scan_flags_cache: dict[str, tuple[bool, bool]] = {}
        self._literal_deps_cache: dict[str, list[str]] = {}
        self._fwd_deps_cache: dict[str, list[str]] = {}
        self._src_tree_digest: Optional[str] = None

    def _get_file_sha(self, rel_path: str) -> Optional[str]:
        if rel_path not in self._file_sha_cache:
            self._file_sha_cache[rel_path] = sha256_file(self.root / rel_path)
        return self._file_sha_cache[rel_path]

    def _get_file_scan_flags(self, rel_path: str) -> tuple[bool, bool]:
        if rel_path not in self._file_scan_flags_cache:
            self._file_scan_flags_cache[rel_path] = _detect_src_scan_markers(self.root / rel_path)
        return self._file_scan_flags_cache[rel_path]

    def _get_literal_file_deps(self, rel_path: str) -> list[str]:
        if rel_path not in self._literal_deps_cache:
            self._literal_deps_cache[rel_path] = _extract_res_file_literals(
                self.root / rel_path, self._root_resolved
            )
        return self._literal_deps_cache[rel_path]

    def _get_src_tree_digest(self) -> str:
        if self._src_tree_digest is None:
            self._src_tree_digest = compute_src_tree_digest(self.root)
        return self._src_tree_digest

    def _is_dir_scanning_suite(self, norm_suite: str, fwd_deps: list[str]) -> bool:
        """Return True when the suite or its forward `.gd` deps perform directory/src scanning."""
        suite_da, suite_src_dir = self._get_file_scan_flags(norm_suite)
        if suite_da or suite_src_dir:
            return True
        for dep_rel in fwd_deps:
            if not dep_rel.endswith(".gd"):
                continue
            dep_da, dep_src_dir = self._get_file_scan_flags(dep_rel)
            if dep_src_dir:
                return True
            if dep_da and not dep_rel.startswith("src/") and dep_rel not in _EXCLUDED_DIR_ACCESS_HELPERS:
                return True
        return False

    def _get_forward_deps(self, suite_rel: str) -> tuple[bool, list[str]]:
        indexed = suite_rel in self._index["gd_files"] or suite_rel in self._index["tscn_files"]
        if not indexed:
            return False, []
        if suite_rel not in self._fwd_deps_cache:
            nodes = self._gdi.traverse_graph(self._outgoing, [suite_rel], 0)
            self._fwd_deps_cache[suite_rel] = sorted(item["file"] for item in nodes)
        return True, self._fwd_deps_cache[suite_rel]

    def compute_unit_hash(self, unit_key: str, suite_rel: str, shard: Optional[str] = None) -> Optional[str]:
        """Compute deterministic SHA-256 cache key for a test unit, or None if inputs are missing."""
        norm_suite = suite_rel.replace("\\", "/")
        suite_sha = self._get_file_sha(norm_suite)
        if suite_sha is None:
            return None

        indexed, fwd_deps = self._get_forward_deps(norm_suite)
        dep_hashes: list[list[Optional[str]]] = []
        for dep_rel in fwd_deps:
            dep_hashes.append([dep_rel, self._get_file_sha(dep_rel)])

        literal_paths: set[str] = set(self._get_literal_file_deps(norm_suite))
        for dep_rel in fwd_deps:
            if dep_rel.endswith(".gd"):
                literal_paths.update(self._get_literal_file_deps(dep_rel))
        literal_file_deps: list[list[Optional[str]]] = [
            [lit_rel, self._get_file_sha(lit_rel)] for lit_rel in sorted(literal_paths)
        ]

        src_tree_digest: Optional[str] = (
            self._get_src_tree_digest()
            if self._is_dir_scanning_suite(norm_suite, fwd_deps)
            else None
        )

        payload = {
            "schema_version": CACHE_SCHEMA_VERSION,
            "unit_key": unit_key,
            "suite_path": norm_suite,
            "suite_sha256": suite_sha,
            "shard": shard,
            "indexed": indexed,
            "forward_deps": dep_hashes,
            "literal_file_deps": literal_file_deps,
            "src_tree_digest": src_tree_digest,
            "workspace_digest": self._workspace_digest,
            "native_binaries": self._native_fp,
            "godot_version": self.godot_version,
            "runner_flags": self.runner_flags,
        }
        canonical = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
        return hashlib.sha256(canonical).hexdigest()

    def partition_units(self, units: Iterable[Any]) -> PartitionResult:
        """Split test units into cache hits (skip) and misses (must run)."""
        hits: list[Any] = []
        misses: list[Any] = []
        computed: dict[str, str] = {}
        for u in units:
            digest = self.compute_unit_hash(u.key, u.path, shard=u.shard)
            if digest is not None:
                computed[u.key] = digest
                cached = self.entries.get(u.key)
                if cached is not None and cached.get("hash") == digest:
                    hits.append(u)
                    continue
            misses.append(u)
        return PartitionResult(hits=hits, misses=misses, computed_hashes=computed)

    def record_passes(
        self,
        computed_hashes: dict[str, str],
        results: Iterable[Any],
        *,
        exclude_keys: Optional[set[str]] = None,
    ) -> int:
        """Update cache entries for cleanly passing, cacheable suites and persist atomically."""
        excluded = exclude_keys or set()
        updated = 0
        now = round(time.time(), 2)
        for res in results:
            if res.timed_out:
                continue
            b = res.bucket
            if len(b.units) == 1:
                if not res.passed or res.returncode != 0:
                    continue
                u = b.units[0]
                if u.key in excluded:
                    continue
                digest = computed_hashes.get(u.key)
                if not digest:
                    continue
                sr = res.suite_results.get(u.path)
                status = sr.status if sr is not None else ("PASSED" if res.passed else "FAILED")
                elapsed = sr.elapsed_secs if (sr is not None and sr.elapsed_secs is not None) else res.wall_secs
                if is_result_cacheable(
                    cases=res.cases,
                    errors=res.errors,
                    failures=res.failures,
                    orphans=res.orphans,
                    skipped=res.skipped,
                    status=status,
                    timed_out=res.timed_out,
                    has_summary=res.has_summary,
                ):
                    self.entries[u.key] = {
                        "hash": digest,
                        "recorded_at": now,
                        "cases": res.cases,
                        "elapsed_secs": round(float(elapsed), 2),
                    }
                    updated += 1
            else:
                if not res.passed or res.returncode != 0:
                    if res.returncode not in _CACHEABLE_MULTI_FAILURE_EXIT_CODES:
                        continue
                    has_non_clean_unit = any(
                        (sr := res.suite_results.get(u.path)) is None
                        or not is_result_cacheable(
                            cases=sr.cases,
                            errors=sr.errors,
                            failures=sr.failures,
                            orphans=sr.orphans,
                            skipped=sr.skipped,
                            status=sr.status,
                            timed_out=False,
                            has_summary=True,
                        )
                        for u in b.units
                    )
                    if not has_non_clean_unit:
                        continue
                for u in b.units:
                    if u.key in excluded:
                        continue
                    digest = computed_hashes.get(u.key)
                    if not digest:
                        continue
                    sr = res.suite_results.get(u.path)
                    if sr is None:
                        continue
                    if is_result_cacheable(
                        cases=sr.cases,
                        errors=sr.errors,
                        failures=sr.failures,
                        orphans=sr.orphans,
                        skipped=sr.skipped,
                        status=sr.status,
                        timed_out=False,
                        has_summary=True,
                    ):
                        self.entries[u.key] = {
                            "hash": digest,
                            "recorded_at": now,
                            "cases": sr.cases,
                            "elapsed_secs": round(float(sr.elapsed_secs or 0.0), 2),
                        }
                        updated += 1
        if updated > 0:
            save_cache_atomic(self.cache_path, self.entries)
        return updated


def format_cache_summary(hits: int, misses: int) -> str:
    """Format the standard one-line cache hit/miss summary."""
    return f"Cache: {hits} hits skipped, {misses} misses run"
