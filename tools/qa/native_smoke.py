#!/usr/bin/env python3
"""Builds and runs the two Godot-free C++ smoke programs that exercise the native cores.

  rating_batch   native/fight_core/tests/rating_batch_smoke.cpp   pairs, mirrors and panels, 1 thread against 4
  world_core     native/world_core/test_smoke.cpp                 the world solvers at production scale

    python -I tools/qa/native_smoke.py                     both, plain -O1 (what tools/check.py runs)
    python -I tools/qa/native_smoke.py --sanitize          both, with ASan + UBSan (Linux only; CI's sanitizer job)
    python -I tools/qa/native_smoke.py --only world_core

Exit codes: 0 every program passed, 1 one failed to compile or run, 2 it could not start (no g++, wrong platform).
"""
from __future__ import annotations

import argparse
import concurrent.futures
import glob
import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
COMBAT_SIM = ROOT / "tools" / "design" / "combat_sim"
FIGHT_CORE = ROOT / "native" / "fight_core"
WORLD_CORE = ROOT / "native" / "world_core"

COMMON_FLAGS = ["-std=c++17", "-fno-exceptions", "-ffp-contract=off", "-O1"]
SANITIZE_FLAGS = ["-g", "-fno-omit-frame-pointer", "-fsanitize=address,undefined", "-fno-sanitize-recover=all"]
SANITIZE_ENV = {
    "ASAN_OPTIONS": "detect_leaks=1:halt_on_error=1:abort_on_error=1",
    "UBSAN_OPTIONS": "print_stacktrace=1:halt_on_error=1",
}


def write_rating_batch_inputs(out_dir: Path) -> None:
    """Writes the constants and two fighters with Effects that rating_batch_smoke.cpp reads."""
    sys.path.insert(0, str(COMBAT_SIM))
    import _native_pack as native_pack
    import engine
    import parity_export

    (out_dir / "constants.json").write_text(json.dumps(native_pack.constants_to_dict(engine)), encoding="utf-8")
    for path in sorted(glob.glob(str(ROOT / "tests" / "parity" / "expected" / "*.json"))):
        doc = json.loads(Path(path).read_text(encoding="utf-8"))
        if "a" not in doc or "b" not in doc:
            continue
        side_a = parity_export.to_build(doc["a"], f"{path}.a")
        side_b = parity_export.to_build(doc["b"], f"{path}.b")
        if side_a.effects or side_b.effects:
            for name, side in (("prof_a", side_a), ("prof_b", side_b)):
                (out_dir / f"{name}.json").write_text(
                    json.dumps(native_pack.profile_to_dict(side, engine)), encoding="utf-8"
                )
            return
    raise SystemExit("native_smoke: no parity fixture with an Effect under tests/parity/expected/")


def programs(work: Path) -> dict[str, dict]:
    """Each program's source, extra compiler flags and arguments."""
    return {
        "rating_batch": {
            "source": FIGHT_CORE / "tests" / "rating_batch_smoke.cpp",
            "flags": ["-pthread", f"-I{FIGHT_CORE / 'src'}", f"-I{FIGHT_CORE / 'c_api'}"],
            "args": [str(work)],
        },
        "world_core": {
            "source": WORLD_CORE / "test_smoke.cpp",
            "flags": ["-pthread", "-Wall", "-Wextra", "-Werror", f"-I{WORLD_CORE / 'src'}"],
            "args": [],
        },
    }


def build_and_run(name: str, spec: dict, gxx: str, work: Path, sanitize: bool) -> tuple[bool, str]:
    """Compiles and runs one program; returns whether it passed and what to print."""
    exe = work / (name + (".exe" if os.name == "nt" else ""))
    flags = COMMON_FLAGS + (SANITIZE_FLAGS if sanitize else []) + spec["flags"]
    if os.name == "nt":
        flags.append("-static")  # otherwise the program needs the MinGW runtime DLLs on PATH
    started = time.monotonic()
    built = subprocess.run(
        [gxx, *flags, str(spec["source"]), "-o", str(exe)],
        capture_output=True, text=True, encoding="utf-8", errors="replace",
    )
    if built.returncode != 0:
        return False, f"{name}: does not compile\n{built.stderr.strip()}"
    env = {**os.environ, **SANITIZE_ENV} if sanitize else None
    ran = subprocess.run(
        [str(exe), *spec["args"]], capture_output=True, text=True, encoding="utf-8", errors="replace", env=env,
    )
    said = (ran.stdout + ran.stderr).strip()
    if ran.returncode != 0:
        return False, f"{name}: exit {ran.returncode}\n{said}"
    return True, f"{name}: {said.splitlines()[-1] if said else 'passed'} ({time.monotonic() - started:.1f} s)"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--sanitize", action="store_true", help="build with ASan + UBSan (Linux only)")
    parser.add_argument("--only", choices=["rating_batch", "world_core"], help="run one program")
    args = parser.parse_args()

    if args.sanitize and not sys.platform.startswith("linux"):
        print("native_smoke: --sanitize needs Linux (MinGW ships no ASan runtime)", file=sys.stderr)
        return 2
    sys.path.insert(0, str(COMBAT_SIM))
    from _native_bridge import _find_gxx

    gxx = _find_gxx()
    if gxx is None:
        print("native_smoke: g++ not found on PATH", file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix="native_smoke_") as tmp:
        work = Path(tmp)
        chosen = {name: spec for name, spec in programs(work).items() if args.only in (None, name)}
        if "rating_batch" in chosen:
            write_rating_batch_inputs(work)
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(chosen)) as pool:
            jobs = [pool.submit(build_and_run, name, spec, gxx, work, args.sanitize) for name, spec in chosen.items()]
            results = [job.result() for job in jobs]
    for passed, message in results:
        print(("PASS  " if passed else "FAIL  ") + message)
    return 0 if all(passed for passed, _ in results) else 1


if __name__ == "__main__":
    sys.exit(main())
