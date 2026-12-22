#!/usr/bin/env python3
"""Builds and runs the two Godot-free C++ smoke programs that exercise the native cores.

  rating_batch   native/fight_core/tests/rating_batch_smoke.cpp   pairs, mirrors and panels, 1 thread against 4
  world_core     native/world_core/test_smoke.cpp                 the world solvers at production scale

    python -I tools/qa/native_smoke.py                     both, plain -O1 (what tools/check.py runs; caches binaries)
    python -I tools/qa/native_smoke.py --no-cache          always recompile from scratch
    python -I tools/qa/native_smoke.py --sanitize          both, with ASan + UBSan (Linux only; CI's sanitizer job)
    python -I tools/qa/native_smoke.py --only world_core
    python -I tools/qa/native_smoke.py --bench             standalone Godot-free C++17 5k-NPC x 800-season benchmark (-O3)

Exit codes: 0 every program passed, 1 one failed to compile or run, 2 it could not start (no g++, wrong platform).
"""
from __future__ import annotations

import argparse
import concurrent.futures
import glob
import hashlib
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
CACHE_DIR = ROOT / "reports" / "cache" / "native_smoke"
SUBPROCESS_TIMEOUT_S = 120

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
    """Each program's source, extra compiler flags, cache inputs, and arguments."""
    return {
        "rating_batch": {
            "source": FIGHT_CORE / "tests" / "rating_batch_smoke.cpp",
            "flags": ["-pthread", f"-I{FIGHT_CORE / 'src'}", f"-I{FIGHT_CORE / 'c_api'}"],
            "args": [str(work)],
            "hash_inputs": [
                FIGHT_CORE / "src",
                FIGHT_CORE / "c_api",
                FIGHT_CORE / "tests" / "rating_batch_smoke.cpp",
            ],
        },
        "world_core": {
            "source": WORLD_CORE / "test_smoke.cpp",
            "flags": ["-pthread", "-Wall", "-Wextra", "-Werror", f"-I{WORLD_CORE / 'src'}"],
            "args": [],
            "hash_inputs": [
                WORLD_CORE / "src",
                WORLD_CORE / "test_smoke.cpp",
            ],
        },
    }


def bench_program() -> dict:
    """Standalone Godot-free C++17 5,000-NPC x 800-season benchmark (-O3)."""
    return {
        "source": WORLD_CORE / "test_bench_standalone.cpp",
        "flags": ["-pthread", "-Wall", "-Wextra", "-Werror", f"-I{WORLD_CORE / 'src'}"],
        "base_flags": ["-std=c++17", "-fno-exceptions", "-ffp-contract=off", "-O3"],
        "args": [],
        "full_output": True,
        "hash_inputs": [
            WORLD_CORE / "src",
            WORLD_CORE / "test_bench_standalone.cpp",
        ],
    }


def compiler_version_string(gxx: str) -> str:
    """Return a stable compiler identity string for cache keying."""
    try:
        proc = subprocess.run(
            [gxx, "--version"],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=15,
        )
        text = (proc.stdout or proc.stderr or "").strip()
        return text.splitlines()[0] if text else gxx
    except (OSError, subprocess.TimeoutExpired):
        return gxx


def compute_cache_key(name: str, spec: dict, flags: list[str], compiler_ver: str) -> str:
    """Compute a SHA-256 hex digest over sources, headers, flags, and compiler version."""
    h = hashlib.sha256()
    h.update(f"v1\0{name}\0{sys.platform}\0{os.name}\0{compiler_ver}\0".encode("utf-8"))
    for flag in flags:
        h.update(flag.encode("utf-8"))
        h.update(b"\0")
    files: list[Path] = []
    for item in spec["hash_inputs"]:
        p = Path(item)
        if p.is_dir():
            for child in sorted(p.rglob("*")):
                if child.is_file():
                    files.append(child)
        elif p.is_file():
            files.append(p)
    for fpath in sorted(set(files), key=lambda x: x.as_posix()):
        rel = fpath.relative_to(ROOT).as_posix()
        h.update(rel.encode("utf-8"))
        h.update(b"\0")
        h.update(fpath.read_bytes())
        h.update(b"\0")
    return h.hexdigest()


def _prune_old_cache_entries(name: str, keep: Path) -> None:
    if not CACHE_DIR.is_dir():
        return
    prefix = f"{name}-"
    for entry in CACHE_DIR.iterdir():
        if entry == keep or not entry.name.startswith(prefix):
            continue
        try:
            entry.unlink()
        except OSError:
            pass


def build_and_run(
    name: str,
    spec: dict,
    gxx: str,
    compiler_ver: str,
    work: Path,
    sanitize: bool,
    no_cache: bool,
) -> tuple[bool, str]:
    """Compiles (or reuses cached binary) and runs one program; returns (passed, message)."""
    suffix = ".exe" if os.name == "nt" else ""
    base_flags = spec.get("base_flags", COMMON_FLAGS)
    flags = list(base_flags) + (SANITIZE_FLAGS if sanitize else []) + spec["flags"]
    if os.name == "nt":
        flags.append("-static")  # otherwise the program needs the MinGW runtime DLLs on PATH

    started = time.monotonic()
    use_cache = not sanitize and not no_cache
    cached_hit = False

    if use_cache:
        digest = compute_cache_key(name, spec, flags, compiler_ver)
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        exe = CACHE_DIR / f"{name}-{digest[:16]}{suffix}"
        if exe.is_file():
            cached_hit = True
        else:
            tmp_exe = CACHE_DIR / f".{name}-{digest[:16]}.tmp.{os.getpid()}{suffix}"
            try:
                built = subprocess.run(
                    [gxx, *flags, str(spec["source"]), "-o", str(tmp_exe)],
                    capture_output=True,
                    text=True,
                    encoding="utf-8",
                    errors="replace",
                    timeout=SUBPROCESS_TIMEOUT_S,
                )
            except subprocess.TimeoutExpired:
                if tmp_exe.exists():
                    try:
                        tmp_exe.unlink()
                    except OSError:
                        pass
                return False, f"{name}: compilation timed out after {SUBPROCESS_TIMEOUT_S} s"
            if built.returncode != 0:
                if tmp_exe.exists():
                    try:
                        tmp_exe.unlink()
                    except OSError:
                        pass
                return False, f"{name}: does not compile\n{built.stderr.strip()}"
            try:
                os.replace(tmp_exe, exe)
            except PermissionError:
                # Another concurrent invocation already populated the exact same hashed binary.
                if tmp_exe.exists():
                    try:
                        tmp_exe.unlink()
                    except OSError:
                        pass
                if not exe.is_file():
                    return False, f"{name}: failed to install cached binary at {exe}"
            _prune_old_cache_entries(name, exe)
    else:
        exe = work / (name + suffix)
        try:
            built = subprocess.run(
                [gxx, *flags, str(spec["source"]), "-o", str(exe)],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=SUBPROCESS_TIMEOUT_S,
            )
        except subprocess.TimeoutExpired:
            return False, f"{name}: compilation timed out after {SUBPROCESS_TIMEOUT_S} s"
        if built.returncode != 0:
            return False, f"{name}: does not compile\n{built.stderr.strip()}"

    env = {**os.environ, **SANITIZE_ENV} if sanitize else None
    try:
        ran = subprocess.run(
            [str(exe), *spec["args"]],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            env=env,
            timeout=SUBPROCESS_TIMEOUT_S,
        )
    except subprocess.TimeoutExpired:
        return False, f"{name}: run timed out after {SUBPROCESS_TIMEOUT_S} s"
    said = (ran.stdout + ran.stderr).strip()
    if ran.returncode != 0:
        return False, f"{name}: exit {ran.returncode}\n{said}"
    cache_tag = ", cached" if cached_hit else ""
    if spec.get("full_output"):
        header = f"{name}: passed ({time.monotonic() - started:.1f} s{cache_tag})"
        return True, f"{header}\n{said}" if said else header
    return True, f"{name}: {said.splitlines()[-1] if said else 'passed'} ({time.monotonic() - started:.1f} s{cache_tag})"


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--sanitize", action="store_true", help="build with ASan + UBSan (Linux only)")
    parser.add_argument("--no-cache", action="store_true", help="always recompile instead of reusing cached binaries")
    parser.add_argument("--only", choices=["rating_batch", "world_core"], help="run one program")
    parser.add_argument("--bench", action="store_true", help="compile (-O3) and run test_bench_standalone.cpp")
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
    compiler_ver = compiler_version_string(gxx)

    with tempfile.TemporaryDirectory(prefix="native_smoke_") as tmp:
        work = Path(tmp)
        if args.bench:
            chosen = {"world_core_bench": bench_program()}
        else:
            chosen = {name: spec for name, spec in programs(work).items() if args.only in (None, name)}
        if "rating_batch" in chosen:
            write_rating_batch_inputs(work)
        with concurrent.futures.ThreadPoolExecutor(max_workers=len(chosen)) as pool:
            jobs = [
                pool.submit(build_and_run, name, spec, gxx, compiler_ver, work, args.sanitize, args.no_cache)
                for name, spec in chosen.items()
            ]
            results = [job.result() for job in jobs]
    for passed, message in results:
        print(("PASS  " if passed else "FAIL  ") + message)
    return 0 if all(passed for passed, _ in results) else 1


if __name__ == "__main__":
    sys.exit(main())
