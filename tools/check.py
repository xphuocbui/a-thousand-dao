#!/usr/bin/env python3
"""Every check that needs no Godot, side by side, in one command. Run it before a push.

The pre-push hook (tools/dev/install_git_hooks.py) and CI's Python job run this same list, so a push that passes
here does not fail there.

    python -I tools/check.py                     every gate, one PASS or FAIL line each
    python -I tools/check.py --list              what each gate covers
    python -I tools/check.py --only l10n,layers  some gates
    python -I tools/check.py --scripts           also load changed .gd files + direct gd_index rdeps in Godot
    python -I tools/check.py --scripts --scripts-direct-only  load only changed .gd files without rdep expansion
    python -I tools/check.py --json              one JSON object on stdout instead of lines
    python -I tools/check.py --log PATH          also write a ttd.run_log.v1 JSONL run log
    python -I tools/check.py --ci                a gate that cannot start fails; full output of every gate

A failing gate prints the end of its output; all of it is in reports/check/<gate>.log.
"Changed" files are the ones that differ from the merge base with main, plus uncommitted and new files (--since REF
picks another base). GdUnit tests are a separate command: python -I tools/run-tests-balanced.py --changed main

Exit codes: 0 all gates passed, 1 a gate failed, 2 bad usage.
"""
from __future__ import annotations

import argparse
import concurrent.futures
import dataclasses
import glob
import importlib.util
import json
import os
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path
from typing import Callable, Optional

ROOT = Path(__file__).resolve().parents[1]
LOG_DIR = ROOT / "reports" / "check"
RUNNER = ROOT / "tools" / "run-tests-balanced.py"
SETUP_WORKTREE = ROOT / "tools" / "dev" / "setup_worktree.py"
RUN_LOG_TOOL = ROOT / "tools" / "qa" / "run_log.py"
GD_INDEX = ROOT / "tools" / "qa" / "gd_index.py"
PARSE_CHECK = "res://.claude/scripts/godot-parse-check.gd"
CLASS_CACHE = ROOT / ".godot" / "global_script_class_cache.cfg"
EXTENSION_LIST = ROOT / ".godot" / "extension_list.cfg"
IMPORTED_DIR = ROOT / ".godot" / "imported"
MAX_PARALLEL = 8
TAIL_LINES = 25
PARSE_BATCH = 150  # scripts per Godot start; keeps the command line under Windows' 32,767-character limit
MAX_RDEP_SCRIPTS = 120  # cap direct reverse-dependent scripts added by gd_index so universal utilities stay fast
GATE_TIMEOUT_S = 180
SCRIPTS_TIMEOUT_S = 300
GIT_TIMEOUT_S = 30
COMBAT_LIBRARY_GATES = frozenset({"combat_engine", "combat_parity"})

PASS, FAIL, SKIP = "PASS", "FAIL", "SKIP"

# A judge reads a finished gate's exit code and output and returns (status, note).
Judge = Callable[[int, str], "tuple[str, str]"]


class CannotRun(Exception):
    """A gate's tool is missing on this machine."""


class GitError(RuntimeError):
    """A git command failed while resolving changed files."""


@dataclasses.dataclass(frozen=True)
class Gate:
    name: str
    covers: str
    command: Callable[[], list[str]]
    judge: Optional[Judge] = None
    local_only: str = ""  # why CI cannot run it
    ci_command: Optional[Callable[[], list[str]]] = None  # extra command run after `command` in --ci mode


@dataclasses.dataclass
class Result:
    name: str
    status: str
    seconds: float
    note: str = ""
    output: str = ""


# --- tools ---------------------------------------------------------------------------------------------------------

def python(*args: str) -> Callable[[], list[str]]:
    return lambda: [sys.executable, "-I", "-X", "utf8", *args]


def bash_path() -> str:
    """Git's own bash: on Windows a bare `bash` can be WSL's, which sees other paths."""
    if os.name == "nt":
        try:
            git = subprocess.run(
                ["git", "--exec-path"], capture_output=True, text=True, timeout=GIT_TIMEOUT_S
            )
        except (OSError, subprocess.TimeoutExpired):
            git = None
        if git is not None:
            for parent in Path(git.stdout.strip() or ".").parents:
                candidate = parent / "bin" / "bash.exe"
                if candidate.is_file():
                    return str(candidate)
    found = shutil.which("bash")
    if not found:
        raise CannotRun("bash not found")
    return found


def bash(*args: str) -> Callable[[], list[str]]:
    return lambda: [bash_path(), *args]


def node(*args: str) -> Callable[[], list[str]]:
    """Runs node; arguments with a * are expanded here, because cmd.exe does not."""
    def command() -> list[str]:
        exe = shutil.which("node")
        if not exe:
            raise CannotRun("node not found")
        expanded: list[str] = []
        for arg in args:
            expanded.extend(sorted(glob.glob(arg, root_dir=ROOT)) if "*" in arg else [arg])
        return [exe, *expanded]
    return command


# --- judges --------------------------------------------------------------------------------------------------------

def judge_exit_code(code: int, _output: str) -> tuple[str, str]:
    return (PASS, "") if code == 0 else (FAIL, f"exit {code}")


def judge_registry(code: int, output: str) -> tuple[str, str]:
    """registry.sh reports counts and never a verdict: any count but zero fails."""
    counts = dict(re.findall(r"^(duplicate|tr_unknown|path_missing|status|layout)\t(\S+)$", output, re.M))
    if code != 0 or len(counts) != 5:
        return FAIL, f"exit {code}, {len(counts)} of 5 counts reported"
    bad = [f"{name} {count}" for name, count in counts.items() if count != "0"]
    return (FAIL, ", ".join(bad)) if bad else (PASS, "")


def judge_native_smoke(code: int, output: str) -> tuple[str, str]:
    """native_smoke.py exits 2 when g++ is missing or platform lacks sanitizer: SKIP locally, FAIL in --ci."""
    if code == 0:
        return PASS, ""
    if code == 2:
        first_line = next((ln.strip() for ln in output.splitlines() if ln.strip()), "")
        return SKIP, first_line or "native_smoke could not start (exit 2)"
    return FAIL, f"exit {code}"


def _extract_json_report(output: str) -> Optional[dict]:
    """Safely extract the JSON object containing 'violations' from mixed stdout/stderr output."""
    decoder = json.JSONDecoder()
    pos = 0
    best: Optional[dict] = None
    while True:
        idx = output.find("{", pos)
        if idx < 0:
            break
        try:
            obj, end = decoder.raw_decode(output, idx)
        except json.JSONDecodeError:
            pos = idx + 1
            continue
        if isinstance(obj, dict) and isinstance(obj.get("violations"), list):
            best = obj
        pos = max(idx + 1, end)
    return best


def judge_l10n(code: int, output: str) -> tuple[str, str]:
    """export_presets.cfg is gitignored, so a fresh clone lacks it; every other violation counts."""
    report = _extract_json_report(output)
    if report is None:
        return FAIL, (f"exit {code}, no JSON report" if code != 0 else "no JSON report")
    violations = report["violations"]
    ignored = set() if (ROOT / "export_presets.cfg").exists() else {"EXPORT_PRESETS_MISSING"}
    bad = [v for v in violations if v.get("rule") not in ignored]
    if bad:
        first = bad[0]
        where = first.get("location") or f"{first.get('file', '?')}:{first.get('line', '?')}"
        return FAIL, f"{len(bad)} violation(s), first [{first.get('rule')}] {where.replace(ROOT.as_posix() + '/', '')}: {first.get('message')}"
    if code != 0 and not violations:
        return FAIL, f"exit {code}"
    return PASS, ""


# --- the list ------------------------------------------------------------------------------------------------------

GATES: list[Gate] = [
    Gate("registry", "duplicate names, unknown requirement IDs and dead paths in the three registries",
         bash(".agents/scripts/registry.sh", "validate"), judge_registry),
    Gate("layers", ".claude/ and .agents/ carry the same rules, skills and agents",
         python("tools/studio/update_studio.py", "check"),
         local_only="it compares with the two template remotes, which a CI clone lacks"),
    Gate("combat_engine", "fight engine mechanics, one test per acceptance criterion",
         python("tools/design/combat_sim/test_engine.py")),
    Gate("combat_parity", "recorded fights still come out the same",
         python("tools/design/combat_sim/parity_export.py", "--check", "--quick")),
    Gate("native_smoke", "both C++ cores compile and agree on 1 and 4 threads",
         python("tools/qa/native_smoke.py"), judge_native_smoke),
    Gate("wasm_parity", "the compendium's WebAssembly fight engine matches",
         node("native/fight_core/wasm/verify_wasm.cjs")),
    Gate("test_runner", "run-tests-balanced.py's own self-test",
         python("tools/run-tests-balanced.py", "--selftest")),
    Gate("python_tools", "unit tests for the Python tools, and test-suite hygiene",
         python("-m", "unittest", "discover", "-s", "tests/unit/tools", "-p", "test_*.py")),
    Gate("site_js", "unit tests for the compendium's JavaScript",
         node("--test", "--experimental-test-coverage", "tests/unit/site/*.test.cjs")),
    Gate("event_hooks", "every event hook in data has code, and the other way round",
         python("tools/qa/check_event_hooks.py")),
    Gate("world_flags", "every world flag that is read is also written",
         python("tools/qa/check_world_flags.py")),
    Gate("l10n", "English and Vietnamese text is complete and consistent",
         python("tools/l10n/run_l10n_ci.py", "--skip-godot", "--json"), judge_l10n),
    Gate("builds_lint", "compiled builds name real arts, items and Effects",
         python("tools/design/world/lint_compiled_builds.py", "--check", "--fail-on-p0")),
    Gate("code_map", "docs/code-map.json maps every src/ folder, GDD and test dir, and matches code-map.md",
         python("tools/qa/validate_code_map.py", "--check")),
    Gate("file_sizes", "no new oversized src/*.gd files and no grandfathered monolith grew",
         python("tools/qa/check_file_sizes.py", "--check"),
         ci_command=python("tools/qa/check_file_sizes.py", "--check-monotonic")),
    Gate("cli_flags", "docs/cli-flags.md matches every custom CLI flag parsed in src/ and tools/",
         python("tools/qa/export_cli_flags.py", "--check")),
    Gate("exported_data", "clean exported JSONs match their exporters and drifted JSONs keep their content floors",
         python("tools/qa/check_exported_data.py", "--check")),
    Gate("data_refs", "unique IDs and cross-file ID references across assets/data/*.json",
         python("tools/qa/check_data_refs.py", "--check")),
]


# --- running -------------------------------------------------------------------------------------------------------

def ensure_combat_library(gates: Optional[list[Gate]] = None) -> Optional[str]:
    """Builds the combat engine's Python library once when a selected gate needs it.

    Respects FC_NO_AUTOBUILD=1 and returns an error string (instead of raising) if the build fails,
    so callers (including --json) can report the failure cleanly without a traceback.
    """
    if gates is not None and not any(g.name in COMBAT_LIBRARY_GATES for g in gates):
        return None
    if os.environ.get("FC_NO_AUTOBUILD") == "1":
        return None
    combat_sim_dir = str(ROOT / "tools" / "design" / "combat_sim")
    if combat_sim_dir not in sys.path:
        sys.path.insert(0, combat_sim_dir)
    try:
        import _native_bridge as bridge

        path = bridge._lib_path()
        if bridge._needs_build(path):
            print("building the combat engine library (about 20 s, only after its C++ changed)", file=sys.stderr)
            bridge._autobuild(path)
    except (RuntimeError, subprocess.CalledProcessError, OSError, ImportError) as exc:
        return str(exc) or exc.__class__.__name__
    return None


def _decode_partial(data: Optional[bytes | str]) -> str:
    if data is None:
        return ""
    if isinstance(data, bytes):
        return data.decode("utf-8", "replace").replace("\r\n", "\n")
    return data.replace("\r\n", "\n")


def run_gate(gate: Gate, ci: bool) -> Result:
    started = time.monotonic()
    try:
        commands = [gate.command()]
        if ci and gate.ci_command is not None:
            commands.append(gate.ci_command())
    except CannotRun as missing:
        return Result(gate.name, FAIL if ci else SKIP, 0.0, str(missing))
    env = {**os.environ, "FC_NO_AUTOBUILD": "1"}
    outputs: list[str] = []
    final_status = PASS
    notes: list[str] = []
    for command in commands:
        remaining = max(1.0, GATE_TIMEOUT_S - (time.monotonic() - started))
        try:
            done = subprocess.run(
                command,
                cwd=ROOT,
                env=env,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=remaining,
            )
        except subprocess.TimeoutExpired as exc:
            outputs.append(_decode_partial(exc.stdout))
            combined = "\n".join(o.rstrip("\n") for o in outputs if o) + ("\n" if any(outputs) else "") if len(outputs) > 1 else outputs[0]
            LOG_DIR.mkdir(parents=True, exist_ok=True)
            (LOG_DIR / f"{gate.name}.log").write_text(combined, encoding="utf-8", newline="\n")
            return Result(gate.name, FAIL, time.monotonic() - started, f"timed out after {GATE_TIMEOUT_S} s", combined)
        except OSError as exc:
            return Result(gate.name, FAIL if ci else SKIP, time.monotonic() - started, f"could not launch tool: {exc}")
        out = _decode_partial(done.stdout)
        outputs.append(out)
        try:
            status, note = (gate.judge or judge_exit_code)(done.returncode, out)
        except (ValueError, KeyError, TypeError) as broken:
            status, note = FAIL, f"unreadable report: {broken}"
        if status == SKIP and ci:
            status = FAIL
        if status == FAIL:
            final_status = FAIL
        elif status == SKIP and final_status == PASS:
            final_status = SKIP
        if note:
            notes.append(note)
    output = (
        outputs[0]
        if len(outputs) == 1
        else "\n".join(o.rstrip("\n") for o in outputs if o) + ("\n" if any(outputs) else "")
    )
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    (LOG_DIR / f"{gate.name}.log").write_text(output, encoding="utf-8", newline="\n")
    return Result(gate.name, final_status, time.monotonic() - started, "; ".join(notes), output)


def _load_module(name: str, path: Path):
    spec = importlib.util.spec_from_file_location(name, path)
    if spec is None or spec.loader is None:
        raise CannotRun(f"cannot load helper module: {path}")
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def load_runner():
    """The GdUnit runner as a module: it knows where Godot is."""
    return _load_module("run_tests_balanced", RUNNER)


def load_setup_worktree():
    """Worktree helper module for junction detection and isolated editor env."""
    return _load_module("setup_worktree_helper", SETUP_WORKTREE)


def load_run_log():
    """Structured JSONL run_log helper (ttd.run_log.v1)."""
    return _load_module("qa_run_log_helper", RUN_LOG_TOOL)


def load_gd_index():
    """Static GDScript symbol & dependency index helper (tools/qa/gd_index.py)."""
    return _load_module("qa_gd_index_helper", GD_INDEX)


def _git_run(*args: str) -> subprocess.CompletedProcess:
    try:
        return subprocess.run(
            ["git", "-c", "core.quotepath=off", *args],
            cwd=ROOT,
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=GIT_TIMEOUT_S,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise GitError(f"git {' '.join(args)} failed: {exc}") from exc


def git_lines(*args: str) -> list[str]:
    done = _git_run(*args)
    if done.returncode != 0:
        raise GitError(f"git {' '.join(args)} failed: {done.stderr.strip()}")
    return [line for line in done.stdout.splitlines() if line]


def _resolve_base_ref() -> str:
    """Resolve a sensible diff base ref even in detached HEAD or shallow CI checkouts."""
    head_branch = _git_run("rev-parse", "--abbrev-ref", "HEAD")
    branch_name = head_branch.stdout.strip() if head_branch.returncode == 0 else "HEAD"
    candidates = ("origin/main", "HEAD~1") if branch_name in ("main", "HEAD", "") else ("main", "origin/main", "HEAD~1")
    for ref in candidates:
        verify = _git_run("rev-parse", "--verify", ref)
        if verify.returncode != 0:
            continue
        mb = _git_run("merge-base", "HEAD", ref)
        if mb.returncode == 0 and mb.stdout.strip():
            return mb.stdout.strip().splitlines()[0]
    raise GitError(
        "cannot determine diff base (no main, origin/main, or HEAD~1 ref available in this clone); pass --since REF"
    )


def changed_files(since: str) -> list[str]:
    """Files that differ from `since` (default: the merge base with main), uncommitted and new ones included."""
    if not since:
        since = _resolve_base_ref()
    files = git_lines("diff", "--name-only", "--diff-filter=d", since)
    files += git_lines("ls-files", "--others", "--exclude-standard")
    return sorted(set(files))


def parse_class_cache(text: str) -> dict[str, str]:
    """Parse .godot/global_script_class_cache.cfg into {class_name: res://path}."""
    mapping: dict[str, str] = {}
    for block in re.findall(r"\{[^{}]*\}", text):
        cls_m = re.search(r'"class"\s*:\s*&"([^"]+)"', block)
        path_m = re.search(r'"path"\s*:\s*"([^"]+)"', block)
        if cls_m and path_m:
            mapping[cls_m.group(1)] = path_m.group(1)
    return mapping


def needs_class_cache_refresh(scripts: list[str], root: Path, class_cache_text: str) -> list[str]:
    """Return class names that are newly declared, moved/renamed, or removed in `scripts` vs `class_cache_text`."""
    cached = parse_class_cache(class_cache_text)
    stale: list[str] = []
    seen: set[str] = set()
    for rel in scripts:
        res_path = f"res://{rel}"
        src_text = (root / rel).read_text(encoding="utf-8", errors="replace")
        declared = re.findall(r"^class_name\s+(\w+)", src_text, re.M)
        declared_set = set(declared)
        for name in declared:
            if name not in cached or cached[name] != res_path:
                if name not in seen:
                    seen.add(name)
                    stale.append(name)
        for cls_name, cls_path in cached.items():
            if cls_path == res_path and cls_name not in declared_set:
                if cls_name not in seen:
                    seen.add(cls_name)
                    stale.append(cls_name)
    return stale


def _rdep_reason_rank(reasons: list[str]) -> int:
    """Rank reverse-dependency edge reasons by coupling directness (lower = more direct)."""
    best = 3
    for reason in reasons:
        if reason == "extends" or reason.startswith("extends:"):
            return 0
        if reason == "preload":
            best = min(best, 1)
        elif reason.startswith("class_ref:"):
            best = min(best, 2)
    return best


def expand_script_rdeps(
    changed_scripts: list[str],
    root: Path,
    *,
    max_extra: int = MAX_RDEP_SCRIPTS,
) -> tuple[list[str], int, Optional[str]]:
    """Expand changed src/**/*.gd files with direct (depth=1) src/ and tools/ reverse-dependents.

    Returns ``(rdep_scripts, truncated_count, warning_note)``. Degrades gracefully if gd_index.py
    is unavailable or fails.
    """
    src_seeds = [s for s in changed_scripts if s.startswith("src/") and s.endswith(".gd")]
    if not src_seeds:
        return [], 0, None
    try:
        gd_index = load_gd_index()
        index, _meta = gd_index.load_or_build_index(root, use_cache=True)
        affected = gd_index.query_affected(root, index, files=src_seeds, depth=1)
    except Exception as exc:
        return [], 0, f"rdep expansion skipped: {exc}"
    if not isinstance(affected, dict) or not affected.get("ok", True):
        err = affected.get("error", "unknown error") if isinstance(affected, dict) else "invalid result"
        return [], 0, f"rdep expansion skipped: {err}"

    changed_set = set(changed_scripts)
    ranked: dict[str, tuple[int, int, int, int, str]] = {}
    for bucket in (affected.get("affected_src", []), affected.get("affected_tools", [])):
        for item in bucket:
            if not isinstance(item, dict):
                continue
            rel = item.get("file", "")
            depth = int(item.get("depth", 0))
            if depth < 1 or not rel or rel in changed_set:
                continue
            if not rel.endswith(".gd") or rel.startswith(("addons/", "prototypes/")):
                continue
            if not (root / rel).is_file():
                continue
            reasons = list(item.get("reasons") or [])
            key = (
                depth,
                _rdep_reason_rank(reasons),
                0 if rel.startswith("src/") else 1,
                -len(reasons),
                rel,
            )
            prev = ranked.get(rel)
            if prev is None or key < prev:
                ranked[rel] = key

    ordered = [rel for rel, _ in sorted(ranked.items(), key=lambda kv: kv[1])]
    if max_extra > 0 and len(ordered) > max_extra:
        return ordered[:max_extra], len(ordered) - max_extra, None
    return ordered, 0, None


def run_script_check(since: str, ci: bool, *, direct_only: bool = False) -> Result:
    """Loads every changed .gd file (plus direct gd_index reverse-dependents) in Godot."""
    started = time.monotonic()
    try:
        changed_gd = [f for f in changed_files(since) if f.endswith(".gd") and not f.startswith(("addons/", "prototypes/"))]
    except GitError as exc:
        return Result("scripts", FAIL, time.monotonic() - started, str(exc))
    if not changed_gd:
        return Result("scripts", PASS, 0.0, "no .gd file changed")
    if not EXTENSION_LIST.is_file():
        note = "this checkout is not set up (.godot/extension_list.cfg missing): python -I tools/dev/setup_worktree.py"
        return Result("scripts", FAIL if ci else SKIP, 0.0, note)
    if not CLASS_CACHE.is_file():
        note = "missing .godot/global_script_class_cache.cfg: python -I tools/dev/setup_worktree.py"
        return Result("scripts", FAIL if ci else SKIP, 0.0, note)
    try:
        godot = load_runner().resolve_godot_console(None)
    except (CannotRun, OSError, RuntimeError) as exc:
        return Result("scripts", FAIL if ci else SKIP, time.monotonic() - started, f"Godot console unavailable: {exc}")
    if not (Path(godot).is_file() or shutil.which(godot)):
        note = f"Godot console not found: {godot}"
        return Result("scripts", FAIL if ci else SKIP, time.monotonic() - started, note)

    rdep_scripts: list[str] = []
    rdep_truncated = 0
    rdep_warning: Optional[str] = None
    if not direct_only:
        rdep_scripts, rdep_truncated, rdep_warning = expand_script_rdeps(changed_gd, ROOT)
    scripts = [*changed_gd, *rdep_scripts]

    known = CLASS_CACHE.read_text(encoding="utf-8", errors="replace")
    stale_classes = needs_class_cache_refresh(changed_gd, ROOT, known)
    import_log = ""
    if stale_classes:
        # Godot resolves a class_name from a cache that only an import pass refreshes.
        # If .godot/imported is a worktree junction/symlink, isolate APPDATA/LOCALAPPDATA/XDG_* first!
        import_env: Optional[dict[str, str]] = None
        try:
            sw = load_setup_worktree()
            if sw.is_junction_or_symlink(IMPORTED_DIR):
                iso = sw.isolated_editor_env(ROOT)
                for dir_val in iso.values():
                    Path(dir_val).mkdir(parents=True, exist_ok=True)
                import_env = {**os.environ, **iso}
        except (CannotRun, OSError, RuntimeError) as exc:
            return Result(
                "scripts",
                FAIL,
                time.monotonic() - started,
                f"refusing unisolated Godot --import: {exc}",
            )
        try:
            imp = subprocess.run(
                [godot, "--headless", "--path", ".", "--import", "--quit"],
                cwd=ROOT,
                env=import_env,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=SCRIPTS_TIMEOUT_S,
            )
        except subprocess.TimeoutExpired as exc:
            import_log = _decode_partial(exc.stdout)
            LOG_DIR.mkdir(parents=True, exist_ok=True)
            (LOG_DIR / "scripts.log").write_text(import_log, encoding="utf-8", newline="\n")
            return Result(
                "scripts",
                FAIL,
                time.monotonic() - started,
                f"Godot --import timed out after {SCRIPTS_TIMEOUT_S} s",
                import_log,
            )
        except (FileNotFoundError, OSError) as exc:
            return Result("scripts", FAIL if ci else SKIP, time.monotonic() - started, f"Godot console unavailable: {exc}")
        import_log = _decode_partial(imp.stdout)
        if imp.returncode != 0:
            LOG_DIR.mkdir(parents=True, exist_ok=True)
            (LOG_DIR / "scripts.log").write_text(import_log, encoding="utf-8", newline="\n")
            return Result(
                "scripts",
                FAIL,
                time.monotonic() - started,
                f"Godot --import failed (exit {imp.returncode}) while refreshing class_name cache ({', '.join(stale_classes[:4])})",
                import_log,
            )

    output, code = "", 0
    for i in range(0, len(scripts), PARSE_BATCH):
        paths = [f"res://{s}" for s in scripts[i:i + PARSE_BATCH]]
        try:
            done = subprocess.run(
                [godot, "--headless", "--path", ".", "-s", PARSE_CHECK, "--", *paths],
                cwd=ROOT,
                stdin=subprocess.DEVNULL,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                timeout=SCRIPTS_TIMEOUT_S,
            )
        except subprocess.TimeoutExpired as exc:
            output += _decode_partial(exc.stdout)
            LOG_DIR.mkdir(parents=True, exist_ok=True)
            (LOG_DIR / "scripts.log").write_text((import_log + output), encoding="utf-8", newline="\n")
            return Result(
                "scripts",
                FAIL,
                time.monotonic() - started,
                f"timed out after {SCRIPTS_TIMEOUT_S} s",
                import_log + output,
            )
        except (FileNotFoundError, OSError) as exc:
            return Result("scripts", FAIL if ci else SKIP, time.monotonic() - started, f"Godot console unavailable: {exc}")
        output += _decode_partial(done.stdout)
        code = max(code, abs(done.returncode))
    full_log = (import_log + "\n" + output) if import_log else output
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    (LOG_DIR / "scripts.log").write_text(full_log, encoding="utf-8", newline="\n")
    failed = re.findall(r"^PARSE FAIL: (\S+)", output, re.M)
    loaded = len(re.findall(r"^ok: ", output, re.M))
    ok = code == 0 and loaded == len(scripts)
    cap_suffix = f" (capped from {len(rdep_scripts) + rdep_truncated})" if rdep_truncated > 0 else ""
    if direct_only:
        note = f"{loaded} of {len(changed_gd)} changed scripts load (direct-only)"
    elif rdep_warning is not None:
        note = f"{loaded} of {len(changed_gd)} changed scripts load ({rdep_warning})"
    elif ok:
        note = f"{len(changed_gd)} changed + {len(rdep_scripts)} rdep scripts load{cap_suffix}"
    else:
        note = f"{loaded} of {len(scripts)} ({len(changed_gd)} changed + {len(rdep_scripts)} rdep) scripts load{cap_suffix}"
    if failed:
        note += f"; not: {', '.join(failed)}"
    return Result("scripts", PASS if ok else FAIL, time.monotonic() - started, note, full_log)


def write_run_log(
    log_path: str,
    results: list[Result],
    *,
    seconds: float,
    ci: bool,
    wanted: list[str],
    scripts: bool,
) -> None:
    """Write a ttd.run_log.v1 JSONL summary for this check run."""
    run_log_mod = load_run_log()
    status_map = {PASS: "pass", FAIL: "fail", SKIP: "skip"}
    logger = run_log_mod.RunLogger(
        tool="check",
        log_path=Path(log_path),
        metadata={"ci": ci, "only": wanted, "scripts": scripts, "gate_count": len(results)},
    )
    logger.start()
    for r in results:
        step_details: dict[str, object] = {}
        if r.note:
            step_details["note"] = r.note
        if r.output:
            step_details["path"] = f"reports/check/{r.name}.log"
        logger.step(
            r.name,
            status=status_map.get(r.status, "fail"),
            duration_ms=int(round(r.seconds * 1000)),
            details=step_details,
        )
        if r.status == FAIL:
            logger.error(f"{r.name}: {r.note or 'failed'}", details={"gate": r.name})
    passed = sum(1 for r in results if r.status == PASS)
    failed = sum(1 for r in results if r.status == FAIL)
    skipped = sum(1 for r in results if r.status == SKIP)
    logger.metric("gates_passed", passed)
    logger.metric("gates_failed", failed)
    logger.metric("gates_skipped", skipped)
    logger.metric("duration_s", round(seconds, 2), unit="s")
    logger.finish(status="pass" if failed == 0 else "fail", exit_code=1 if failed else 0)


# --- reporting -----------------------------------------------------------------------------------------------------

def line_for(result: Result) -> str:
    return f"{result.status}  {result.name:<15}{result.seconds:5.1f} s" + (f"  {result.note}" if result.note else "")


def report_failure(result: Result) -> None:
    tail = result.output.strip().splitlines()[-TAIL_LINES:]
    print(f"\n--- {result.name}" + (f" (all of it: reports/check/{result.name}.log)" if tail else ""))
    for line in tail:
        print(f"    {line[:300]}")


def main() -> int:
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--list", action="store_true", help="name every gate and what it covers")
    parser.add_argument("--only", default="", metavar="A,B", help="run only these gates")
    parser.add_argument("--scripts", action="store_true", help="also load changed .gd files + direct gd_index rdeps in Godot")
    parser.add_argument(
        "--scripts-direct-only",
        action="store_true",
        help="with --scripts, load only changed .gd files without gd_index reverse-dependents",
    )
    parser.add_argument("--since", default="", metavar="REF", help="what --scripts compares with (default: main)")
    parser.add_argument("--json", action="store_true", help="print one JSON object instead of lines")
    parser.add_argument("--log", default="", metavar="PATH", help="also write a ttd.run_log.v1 JSONL summary")
    parser.add_argument("--ci", action="store_true", help="a gate that cannot start fails; print every gate's output")
    args = parser.parse_args()

    if args.list:
        for gate in GATES:
            print(f"{gate.name:<15}{gate.covers}" + (f" (not in CI: {gate.local_only})" if gate.local_only else ""))
        return 0

    wanted = [name.strip() for name in args.only.split(",") if name.strip()]
    unknown = sorted(set(wanted) - {gate.name for gate in GATES})
    if unknown:
        print(f"check: no gate named {', '.join(unknown)}; see --list", file=sys.stderr)
        return 2
    gates = [g for g in GATES if (not wanted or g.name in wanted) and not (args.ci and g.local_only)]

    started = time.monotonic()
    results: list[Result] = []
    combat_build_err = ensure_combat_library(gates)
    runnable_gates: list[Gate] = []
    for gate in gates:
        if combat_build_err and gate.name in COMBAT_LIBRARY_GATES:
            LOG_DIR.mkdir(parents=True, exist_ok=True)
            (LOG_DIR / f"{gate.name}.log").write_text(combat_build_err + "\n", encoding="utf-8", newline="\n")
            res = Result(gate.name, FAIL, 0.0, f"combat library build failed: {combat_build_err}", combat_build_err)
            results.append(res)
            if not args.json:
                print(line_for(res), flush=True)
        else:
            runnable_gates.append(gate)

    if runnable_gates:
        with concurrent.futures.ThreadPoolExecutor(MAX_PARALLEL) as pool:
            for done in concurrent.futures.as_completed([pool.submit(run_gate, gate, args.ci) for gate in runnable_gates]):
                results.append(done.result())
                if not args.json:
                    print(line_for(results[-1]), flush=True)
    if args.scripts:
        results.append(run_script_check(args.since, args.ci, direct_only=args.scripts_direct_only))
        if not args.json:
            print(line_for(results[-1]), flush=True)

    seconds = time.monotonic() - started
    if args.log:
        write_run_log(args.log, results, seconds=seconds, ci=args.ci, wanted=wanted, scripts=args.scripts)
    failed = [r for r in results if r.status == FAIL]
    skipped = [r for r in results if r.status == SKIP]
    if args.json:
        print(json.dumps({
            "ok": not failed,
            "seconds": round(seconds, 1),
            "gates": [{
                "name": r.name, "status": r.status, "seconds": round(r.seconds, 1), "note": r.note,
                "log": f"reports/check/{r.name}.log" if r.output else "",
                "tail": r.output.strip().splitlines()[-TAIL_LINES:] if r.status == FAIL else [],
            } for r in results],
        }, ensure_ascii=False, indent=1))
        return 1 if failed else 0

    if args.ci:
        for result in results:
            print(f"::group::{result.name}\n{result.output.strip()}\n::endgroup::")
    for result in failed:
        report_failure(result)
    passed = len(results) - len(failed) - len(skipped)
    print(f"\ncheck: {passed} passed, {len(failed)} failed, {len(skipped)} skipped in {seconds:.1f} s")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
