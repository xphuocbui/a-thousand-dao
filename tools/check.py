#!/usr/bin/env python3
"""Every check that needs no Godot, side by side, in one command. Run it before a push.

The pre-push hook (tools/dev/install_git_hooks.py) and CI's Python job run this same list, so a push that passes
here does not fail there.

    python -I tools/check.py                     every gate, one PASS or FAIL line each
    python -I tools/check.py --list              what each gate covers
    python -I tools/check.py --only l10n,layers  some gates
    python -I tools/check.py --scripts           also load the changed .gd files in Godot (parse errors)
    python -I tools/check.py --json              one JSON object on stdout instead of lines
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
PARSE_CHECK = "res://.claude/scripts/godot-parse-check.gd"
CLASS_CACHE = ROOT / ".godot" / "global_script_class_cache.cfg"
MAX_PARALLEL = 8
TAIL_LINES = 25
PARSE_BATCH = 150  # scripts per Godot start; keeps the command line under Windows' 32,767-character limit

PASS, FAIL, SKIP = "PASS", "FAIL", "SKIP"

# A judge reads a finished gate's exit code and output and returns (status, note).
Judge = Callable[[int, str], "tuple[str, str]"]


class CannotRun(Exception):
    """A gate's tool is missing on this machine."""


@dataclasses.dataclass(frozen=True)
class Gate:
    name: str
    covers: str
    command: Callable[[], list[str]]
    judge: Optional[Judge] = None
    local_only: str = ""  # why CI cannot run it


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
        git = subprocess.run(["git", "--exec-path"], capture_output=True, text=True)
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


def judge_l10n(_code: int, output: str) -> tuple[str, str]:
    """export_presets.cfg is gitignored, so a fresh clone lacks it; every other violation counts."""
    start = output.find("{")
    if start < 0:
        return FAIL, "no JSON report"
    report = json.loads(output[start:])
    ignored = set() if (ROOT / "export_presets.cfg").exists() else {"EXPORT_PRESETS_MISSING"}
    bad = [v for v in report["violations"] if v.get("rule") not in ignored]
    if bad:
        first = bad[0]
        where = first.get("location") or f"{first.get('file', '?')}:{first.get('line', '?')}"
        return FAIL, f"{len(bad)} violation(s), first [{first.get('rule')}] {where.replace(ROOT.as_posix() + '/', '')}: {first.get('message')}"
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
    Gate("combat_library", "combat_library.json matches its exporter",
         python("tools/design/combat_sim/export_combat_library.py", "--check")),
    Gate("native_smoke", "both C++ cores compile and agree on 1 and 4 threads",
         python("tools/qa/native_smoke.py")),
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
         python("tools/qa/check_file_sizes.py", "--check")),
    Gate("cli_flags", "docs/cli-flags.md matches every custom CLI flag parsed in src/ and tools/",
         python("tools/qa/export_cli_flags.py", "--check")),
    Gate("exported_data", "clean exported JSONs match their exporters and drifted JSONs keep their content floors",
         python("tools/qa/check_exported_data.py", "--check")),
]


# --- running -------------------------------------------------------------------------------------------------------

def ensure_combat_library() -> None:
    """Builds the combat engine's Python library once, so parallel gates do not each compile it."""
    sys.path.insert(0, str(ROOT / "tools" / "design" / "combat_sim"))
    import _native_bridge as bridge

    path = bridge._lib_path()
    if bridge._needs_build(path):
        print("building the combat engine library (about 20 s, only after its C++ changed)", file=sys.stderr)
        bridge._autobuild(path)


def run_gate(gate: Gate, ci: bool) -> Result:
    started = time.monotonic()
    try:
        command = gate.command()
    except CannotRun as missing:
        return Result(gate.name, FAIL if ci else SKIP, 0.0, str(missing))
    env = {**os.environ, "FC_NO_AUTOBUILD": "1"}
    done = subprocess.run(command, cwd=ROOT, env=env, stdin=subprocess.DEVNULL,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    output = done.stdout.decode("utf-8", "replace").replace("\r\n", "\n")
    try:
        status, note = (gate.judge or judge_exit_code)(done.returncode, output)
    except (ValueError, KeyError, TypeError) as broken:
        status, note = FAIL, f"unreadable report: {broken}"
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    (LOG_DIR / f"{gate.name}.log").write_text(output, encoding="utf-8", newline="\n")
    return Result(gate.name, status, time.monotonic() - started, note, output)


def load_runner():
    """The GdUnit runner as a module: it knows where Godot is."""
    spec = importlib.util.spec_from_file_location("run_tests_balanced", RUNNER)
    module = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = module
    spec.loader.exec_module(module)
    return module


def git_lines(*args: str) -> list[str]:
    done = subprocess.run(["git", "-c", "core.quotepath=off", *args], cwd=ROOT, capture_output=True,
                          text=True, encoding="utf-8")
    if done.returncode != 0:
        raise SystemExit(f"check: git {' '.join(args)} failed: {done.stderr.strip()}")
    return [line for line in done.stdout.splitlines() if line]


def changed_files(since: str) -> list[str]:
    """Files that differ from `since` (default: the merge base with main), uncommitted and new ones included."""
    if not since:
        on_main = git_lines("rev-parse", "--abbrev-ref", "HEAD") == ["main"]
        since = git_lines("merge-base", "HEAD", "origin/main" if on_main else "main")[0]
    files = git_lines("diff", "--name-only", "--diff-filter=d", since)
    files += git_lines("ls-files", "--others", "--exclude-standard")
    return sorted(set(files))


def run_script_check(since: str, ci: bool) -> Result:
    """Loads every changed .gd file in Godot, the way the game loads it."""
    started = time.monotonic()
    scripts = [f for f in changed_files(since) if f.endswith(".gd") and not f.startswith(("addons/", "prototypes/"))]
    if not scripts:
        return Result("scripts", PASS, 0.0, "no .gd file changed")
    if not CLASS_CACHE.is_file():
        note = "this checkout was never imported: python -I tools/dev/setup_worktree.py"
        return Result("scripts", FAIL if ci else SKIP, 0.0, note)
    godot = load_runner().resolve_godot_console(None)
    known = CLASS_CACHE.read_text(encoding="utf-8")
    declared = [re.findall(r"^class_name\s+(\w+)", (ROOT / s).read_text(encoding="utf-8"), re.M) for s in scripts]
    new_classes = [name for names in declared for name in names if f'&"{name}"' not in known]
    if new_classes:
        # Godot resolves a class_name from a cache that only an import pass refreshes.
        subprocess.run([godot, "--headless", "--path", ".", "--import"], cwd=ROOT, stdin=subprocess.DEVNULL,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    output, code = "", 0
    for i in range(0, len(scripts), PARSE_BATCH):
        paths = [f"res://{s}" for s in scripts[i:i + PARSE_BATCH]]
        done = subprocess.run([godot, "--headless", "--path", ".", "-s", PARSE_CHECK, "--", *paths], cwd=ROOT,
                              stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        output += done.stdout.decode("utf-8", "replace").replace("\r\n", "\n")
        code = max(code, abs(done.returncode))
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    (LOG_DIR / "scripts.log").write_text(output, encoding="utf-8", newline="\n")
    failed = re.findall(r"^PARSE FAIL: (\S+)", output, re.M)
    loaded = len(re.findall(r"^ok: ", output, re.M))
    ok = code == 0 and loaded == len(scripts)
    note = f"{loaded} of {len(scripts)} changed scripts load" + (f"; not: {', '.join(failed)}" if failed else "")
    return Result("scripts", PASS if ok else FAIL, time.monotonic() - started, note, output)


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
        stream.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--list", action="store_true", help="name every gate and what it covers")
    parser.add_argument("--only", default="", metavar="A,B", help="run only these gates")
    parser.add_argument("--scripts", action="store_true", help="also load the changed .gd files in Godot")
    parser.add_argument("--since", default="", metavar="REF", help="what --scripts compares with (default: main)")
    parser.add_argument("--json", action="store_true", help="print one JSON object instead of lines")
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
    ensure_combat_library()
    results: list[Result] = []
    with concurrent.futures.ThreadPoolExecutor(MAX_PARALLEL) as pool:
        for done in concurrent.futures.as_completed([pool.submit(run_gate, gate, args.ci) for gate in gates]):
            results.append(done.result())
            if not args.json:
                print(line_for(results[-1]), flush=True)
    if args.scripts:
        results.append(run_script_check(args.since, args.ci))
        if not args.json:
            print(line_for(results[-1]), flush=True)

    seconds = time.monotonic() - started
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
