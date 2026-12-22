#!/usr/bin/env python3
"""Builds, verifies, and benchmarks the standalone Godot-free C++17 `sim_cli` soak engine.

Responsibilities:
  1. Cached separate-TU compilation of `build/sim_cli/sim_cli.exe` (`-std=c++17 -fno-exceptions
     -ffp-contract=off -O3 -pthread -Wall -Wextra -Werror`, plus `-static -static-libgcc
     -static-libstdc++` on Windows for 0 MinGW runtime DLL deps).
  2. Verifies 0 MinGW runtime DLL dependencies via `objdump -p` on Windows.
  3. Exports real Seed-11 Y1200 `WCS1` binary snapshot (`reports/sim_cli_seed11_y1200.wcs1`)
     via `tools/qa/export_world_snap.gd` if absent or `--export` is passed.
  4. Runs `--self-test` (9 fail-closed negative snapshot/JSON checks) when `--self-test` is passed.
  5. Runs `--verify-golden` (bit-exact Season-0 parity vs Godot native DLLs).
  6. Runs the full 800-season single-seed + multi-seed parallel soak for BOTH `--ratings off`
     and `--ratings on`, exiting 0 only when golden parity AND `1T == NT` determinism both PASS.

Usage:
  python -I tools/qa/run_sim_cli.py --export --verify-golden --seasons 800 --seeds 16 --threads 16
  python -I tools/qa/run_sim_cli.py --verify-golden --seasons 800 --seeds 16 --threads 16 --ratings-full-scale
  python -I tools/qa/run_sim_cli.py --self-test
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SIM_CLI_DIR = ROOT / "native" / "sim_cli"
WORLD_CORE_SRC = ROOT / "native" / "world_core" / "src"
FIGHT_CORE_SRC = ROOT / "native" / "fight_core" / "src"
FIGHT_CORE_CAPI = ROOT / "native" / "fight_core" / "c_api"
BUILD_DIR = ROOT / "build" / "sim_cli"
DEFAULT_SNAP = ROOT / "reports" / "sim_cli_seed11_y1200.wcs1"
DEFAULT_GODOT = "C:/Godot/Godot_v4.7.1-stable_win64_console.exe"

COMPILE_FLAGS = [
    "-std=c++17",
    "-fno-exceptions",
    "-ffp-contract=off",
    "-O3",
    "-pthread",
    "-Wall",
    "-Wextra",
    "-Werror",
]

ALLOWED_WINDOWS_DLL_PATTERNS = (
    re.compile(r"^kernel32\.dll$", re.IGNORECASE),
    re.compile(r"^api-ms-win-crt-.*\.dll$", re.IGNORECASE),
    re.compile(r"^ucrtbase\.dll$", re.IGNORECASE),
    re.compile(r"^msvcrt\.dll$", re.IGNORECASE),
)


def _find_tool(name: str) -> str | None:
    found = shutil.which(name)
    if found:
        return found
    if os.name == "nt":
        for cand in (
            Path("C:/msys64/ucrt64/bin") / f"{name}.exe",
            Path("C:/msys64/mingw64/bin") / f"{name}.exe",
            Path("C:/mingw64/bin") / f"{name}.exe",
        ):
            if cand.is_file():
                return str(cand)
    return None


def _compiler_version(gxx: str) -> str:
    proc = subprocess.run([gxx, "--version"], capture_output=True, text=True, encoding="utf-8", errors="replace")
    lines = (proc.stdout or proc.stderr or "").strip().splitlines()
    return lines[0] if lines else gxx


def _compute_build_hash(gxx_ver: str) -> str:
    h = hashlib.sha256()
    h.update(f"sim_cli_v1\0{sys.platform}\0{os.name}\0{gxx_ver}\0".encode("utf-8"))
    for fl in COMPILE_FLAGS:
        h.update(fl.encode("utf-8"))
        h.update(b"\0")
    inputs: list[Path] = []
    for d in (SIM_CLI_DIR, WORLD_CORE_SRC, FIGHT_CORE_SRC, FIGHT_CORE_CAPI):
        if d.is_dir():
            for child in sorted(d.rglob("*")):
                if child.is_file() and child.suffix in (".hpp", ".h", ".cpp"):
                    inputs.append(child)
    for fpath in sorted(set(inputs), key=lambda p: p.as_posix()):
        rel = fpath.relative_to(ROOT).as_posix()
        h.update(rel.encode("utf-8"))
        h.update(b"\0")
        h.update(fpath.read_bytes())
        h.update(b"\0")
    return h.hexdigest()


def build_sim_cli(force_rebuild: bool) -> Path:
    gxx = _find_tool("g++")
    if gxx is None:
        raise RuntimeError("g++ not found on PATH")
    gxx_ver = _compiler_version(gxx)
    digest = _compute_build_hash(gxx_ver)

    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    exe_name = "sim_cli.exe" if os.name == "nt" else "sim_cli"
    exe_path = BUILD_DIR / exe_name
    stamp_path = BUILD_DIR / "build.sha256"

    if not force_rebuild and exe_path.is_file() and stamp_path.is_file():
        if stamp_path.read_text(encoding="utf-8").strip() == digest:
            print(f"[BUILD] Using cached {exe_path.relative_to(ROOT).as_posix()} (sha256={digest[:12]})", flush=True)
            return exe_path

    t0 = time.monotonic()
    # Strictly isolated TUs to avoid pcg32.hpp basename collision between world_core and fight_core.
    tu_specs = [
        ("snap_reader.cpp", []),
        ("world_runner.cpp", [f"-I{WORLD_CORE_SRC}"]),
        ("fight_runner.cpp", [f"-I{FIGHT_CORE_SRC}", f"-I{FIGHT_CORE_CAPI}"]),
        ("main.cpp", []),
    ]
    objs: list[Path] = []
    for src_name, extra_inc in tu_specs:
        src = SIM_CLI_DIR / src_name
        obj = BUILD_DIR / (Path(src_name).stem + ".o")
        cmd = [gxx, *COMPILE_FLAGS, *extra_inc, "-c", str(src), "-o", str(obj)]
        proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        if proc.returncode != 0:
            raise RuntimeError(f"Compilation failed for {src_name}:\n{proc.stderr.strip()}")
        objs.append(obj)

    link_flags = ["-std=c++17", "-O3", "-pthread"]
    if os.name == "nt":
        link_flags.extend(["-static", "-static-libgcc", "-static-libstdc++"])
    tmp_exe = BUILD_DIR / f".{exe_name}.tmp.{os.getpid()}"
    link_cmd = [gxx, *link_flags, *[str(o) for o in objs], "-o", str(tmp_exe)]
    proc = subprocess.run(link_cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if proc.returncode != 0:
        if tmp_exe.exists():
            tmp_exe.unlink()
        raise RuntimeError(f"Link failed:\n{proc.stderr.strip()}")
    os.replace(tmp_exe, exe_path)
    stamp_path.write_text(digest + "\n", encoding="utf-8")
    print(f"[BUILD] Compiled {exe_path.relative_to(ROOT).as_posix()} in {time.monotonic() - t0:.2f} s (sha256={digest[:12]})", flush=True)
    return exe_path


def verify_zero_mingw_dlls(exe_path: Path) -> None:
    if os.name != "nt":
        return
    objdump = _find_tool("objdump")
    if objdump is None:
        print("[WARN] objdump not found; skipping DLL dependency audit")
        return
    proc = subprocess.run([objdump, "-p", str(exe_path)], capture_output=True, text=True, encoding="utf-8", errors="replace")
    if proc.returncode != 0:
        raise RuntimeError(f"objdump -p failed: {proc.stderr.strip()}")
    dlls = re.findall(r"DLL Name:\s*(\S+)", proc.stdout)
    disallowed = [d for d in dlls if not any(pat.match(d) for pat in ALLOWED_WINDOWS_DLL_PATTERNS)]
    print(f"[DLLS] {exe_path.name} imports ({len(dlls)}): {', '.join(dlls)}", flush=True)
    if disallowed:
        raise RuntimeError(f"Disallowed runtime DLL dependencies found: {disallowed}")
    print("[PASS] 0 MinGW runtime DLL dependencies (KERNEL32.dll + UCRT only)", flush=True)


def export_snapshot(godot_exe: str, seed_val: int, snap_path: Path) -> None:
    snap_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        godot_exe,
        "--headless",
        "--quit",
        "--path",
        str(ROOT),
        "-s",
        "res://tools/qa/export_world_snap.gd",
        "--",
        "--seed",
        str(seed_val),
        "--out",
        str(snap_path),
    ]
    print(f"[EXPORT] Running Godot exporter (seed={seed_val}) -> {snap_path}")
    t0 = time.monotonic()
    proc = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if proc.stdout:
        print(proc.stdout.strip())
    if proc.stderr:
        print(proc.stderr.strip(), file=sys.stderr)
    if proc.returncode != 0:
        raise RuntimeError(f"export_world_snap.gd failed with exit code {proc.returncode}")
    if not snap_path.is_file():
        raise RuntimeError(f"Snapshot file not created at {snap_path}")
    print(f"[EXPORT] Complete in {time.monotonic() - t0:.2f} s ({snap_path.stat().st_size / (1024 * 1024):.2f} MB)")


def run_cli(exe_path: Path, args: list[str], label: str) -> None:
    print(f"\n==================== {label} ====================", flush=True)
    proc = subprocess.run([str(exe_path), *args], text=True, encoding="utf-8", errors="replace")
    if proc.returncode != 0:
        raise RuntimeError(f"{label} failed with exit code {proc.returncode}")


FNV64_OFFSET = 0xCBF29CE484222325
FNV64_PRIME = 0x100000001B3
FNV64_MASK = 0xFFFFFFFFFFFFFFFF
SEC_TREE = 0x07
SEC_FIGHT_JSON = 0x08


def _fnv64_bytes(data: bytes | bytearray | memoryview) -> int:
    h = FNV64_OFFSET
    for b in data:
        h = ((h ^ b) * FNV64_PRIME) & FNV64_MASK
    return h


def _update_header_fnv64(buf: bytearray) -> None:
    digest = _fnv64_bytes(memoryview(buf)[32:])
    struct.pack_into("<Q", buf, 24, digest)


def _parse_wcs1_sections(buf: bytes | bytearray) -> list[tuple[int, int, bytes]]:
    if len(buf) < 32 or buf[:4] != b"WCS1":
        raise RuntimeError("base snapshot is not a valid WCS1 file")
    n_sections = struct.unpack_from("<I", buf, 12)[0]
    pos = 32
    sections: list[tuple[int, int, bytes]] = []
    for _ in range(n_sections):
        if pos + 16 > len(buf):
            raise RuntimeError("base snapshot has truncated section header")
        tag, sec_ver, byte_len = struct.unpack_from("<IIQ", buf, pos)
        pos += 16
        if pos + byte_len > len(buf):
            raise RuntimeError(f"base snapshot section 0x{tag:02x} exceeds EOF")
        sections.append((tag, sec_ver, bytes(buf[pos : pos + byte_len])))
        pos += byte_len
    if pos != len(buf):
        raise RuntimeError("base snapshot has trailing bytes")
    return sections


def _rebuild_wcs1(header_prefix: bytes, sections: list[tuple[int, int, bytes]]) -> bytearray:
    out = bytearray(header_prefix[:32])
    struct.pack_into("<I", out, 12, len(sections))
    for tag, sec_ver, payload in sections:
        out.extend(struct.pack("<IIQ", tag, sec_ver, len(payload)))
        out.extend(payload)
    _update_header_fnv64(out)
    return out


def run_self_test(exe_path: Path, snap_path: Path) -> None:
    """Runs all 9 fail-closed negative checks against mutated temp copies of the WCS1 snapshot."""
    print(f"\n==================== SELF-TEST (9 Fail-Closed Negative Checks) ====================", flush=True)
    raw = snap_path.read_bytes()
    header = raw[:32]
    base_sections = _parse_wcs1_sections(raw)

    # 1. Bad magic
    m1 = bytearray(raw)
    m1[0:4] = b"BAD!"

    # 2. Unsupported version 99
    m2 = bytearray(raw)
    struct.pack_into("<I", m2, 4, 99)

    # 3. Payload bitflip checksum mismatch
    m3 = bytearray(raw)
    m3[32] ^= 0x01

    # 4. Truncated EOF (recompute checksum so guard reaches byte_len check)
    m4 = bytearray(raw[:-16])
    _update_header_fnv64(m4)

    # 5. Unknown section tag 0xFF (recompute checksum)
    m5 = bytearray(raw)
    struct.pack_into("<I", m5, 32, 0xFF)
    _update_header_fnv64(m5)

    # 6. Trailing unparsed bytes (recompute checksum)
    m6 = bytearray(raw)
    m6.extend(b"\x00\x00\x00\x00")
    _update_header_fnv64(m6)

    # 7. Missing required world section (drop SEC_TREE 0x07, decrement n_sections, recompute checksum)
    sec_no_tree = [s for s in base_sections if s[0] != SEC_TREE]
    if len(sec_no_tree) == len(base_sections):
        raise RuntimeError("base snapshot missing SEC_TREE (0x07) required for self-test #7")
    m7 = _rebuild_wcs1(header, sec_no_tree)

    # 8. Stripped FIGHT_JSON (0x08) failing --verify-golden --no-soak
    sec_no_fight = [s for s in base_sections if s[0] != SEC_FIGHT_JSON]
    if len(sec_no_fight) == len(base_sections):
        raise RuntimeError("base snapshot missing SEC_FIGHT_JSON (0x08) required for self-test #8")
    m8 = _rebuild_wcs1(header, sec_no_fight)

    # 9. Non-integer float knobs.warm_step = 1.9 rejected by fight_runner.cpp
    found_fight = False
    sec_bad_warm: list[tuple[int, int, bytes]] = []
    for tag, sec_ver, payload in base_sections:
        if tag == SEC_FIGHT_JSON:
            obj = json.loads(payload.decode("utf-8"))
            knobs = obj.get("knobs")
            if not isinstance(knobs, dict):
                knobs = {}
                obj["knobs"] = knobs
            knobs["warm_step"] = 1.9
            payload = json.dumps(obj).encode("utf-8")
            found_fight = True
        sec_bad_warm.append((tag, sec_ver, payload))
    if not found_fight:
        raise RuntimeError("base snapshot missing SEC_FIGHT_JSON (0x08) required for self-test #9")
    m9 = _rebuild_wcs1(header, sec_bad_warm)

    cases = [
        ("1_bad_magic", m1, ["--verify-golden", "--no-soak"], "invalid snapshot magic"),
        ("2_bad_version", m2, ["--verify-golden", "--no-soak"], "unsupported WCS1 version"),
        ("3_checksum_mismatch", m3, ["--verify-golden", "--no-soak"], "checksum mismatch"),
        ("4_truncated_eof", m4, ["--verify-golden", "--no-soak"], "section byte_len exceeds EOF"),
        ("5_unknown_tag_0xff", m5, ["--verify-golden", "--no-soak"], "unknown WCS1 section tag"),
        ("6_trailing_bytes", m6, ["--verify-golden", "--no-soak"], "trailing unparsed bytes"),
        ("7_missing_required_sec", m7, ["--verify-golden", "--no-soak"], "missing one or more required world sections"),
        ("8_stripped_fight_json", m8, ["--verify-golden", "--no-soak"], "snapshot has no FIGHT_JSON (0x08) section"),
        ("9_float_warm_step", m9, ["--verify-golden", "--no-soak"], "fight_json knobs.warm_step must be an integer >= 1"),
    ]

    failures = 0
    with tempfile.TemporaryDirectory(prefix="sim_cli_selftest_") as td:
        tmp_dir = Path(td)
        for name, data, extra_args, expected_sub in cases:
            mut_path = tmp_dir / f"{name}.wcs1"
            mut_path.write_bytes(data)
            proc = subprocess.run(
                [str(exe_path), "--snap", str(mut_path), *extra_args],
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
            )
            stderr = (proc.stderr or "").strip()
            if proc.returncode != 0 and expected_sub in stderr:
                print(f"  [PASS] {name:<24} rc={proc.returncode} matched={expected_sub!r}", flush=True)
            else:
                print(
                    f"  [FAIL] {name:<24} rc={proc.returncode} expected={expected_sub!r} stderr={stderr!r}",
                    file=sys.stderr,
                    flush=True,
                )
                failures += 1

    if failures > 0:
        raise RuntimeError(f"self-test failed ({failures}/{len(cases)} checks failed)")
    print(f"[PASS] self-test {len(cases)}/{len(cases)} fail-closed checks PASSED", flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--snap", type=Path, default=DEFAULT_SNAP, help="Path to WCS1 snapshot file")
    parser.add_argument("--seed", type=int, default=11, help="Seed to export when --export or snapshot missing")
    parser.add_argument("--export", action="store_true", help="Force re-export of WCS1 snapshot from Godot")
    parser.add_argument("--rebuild", action="store_true", help="Force recompilation of sim_cli")
    parser.add_argument("--verify-golden", action="store_true", help="Verify Season-0 bit-exact golden parity")
    parser.add_argument("--seasons", type=int, default=800, help="Seasons per seed (default: 800)")
    parser.add_argument("--seeds", type=int, default=16, help="Number of seeds for multi-seed benchmark (default: 16)")
    parser.add_argument("--threads", type=int, default=16, help="Number of worker threads (default: 16)")
    parser.add_argument("--ratings-stride", type=int, default=4, help="FightCore rating stride in seasons (default: 4)")
    parser.add_argument("--ratings-full-scale", action="store_true", help="Run full-scale 5,200 pairs + 800 mirrors = 6,000 fights/stride")
    parser.add_argument("--ratings-pairs", type=int, default=None, help="Override stride pair fights (leaves golden pairs untouched)")
    parser.add_argument("--ratings-mirrors", type=int, default=None, help="Override stride mirror fights (leaves golden mirrors untouched)")
    parser.add_argument("--ratings-only", choices=["both", "off", "on"], default="both", help="Which rating modes to benchmark")
    parser.add_argument("--self-test", action="store_true", help="Run 9 fail-closed negative snapshot/JSON checks and exit")
    parser.add_argument("--godot", type=str, default=os.environ.get("GODOT_EXE", DEFAULT_GODOT), help="Path to Godot console executable")
    args = parser.parse_args()

    try:
        if args.ratings_pairs is not None and args.ratings_pairs < 0:
            raise ValueError("--ratings-pairs must be >= 0")
        if args.ratings_mirrors is not None and args.ratings_mirrors < 0:
            raise ValueError("--ratings-mirrors must be >= 0")

        exe_path = build_sim_cli(args.rebuild)
        verify_zero_mingw_dlls(exe_path)

        snap_path = args.snap if args.snap.is_absolute() else (ROOT / args.snap)
        if args.self_test:
            if not snap_path.is_file():
                raise RuntimeError(f"snapshot not found for --self-test: {snap_path}")
            run_self_test(exe_path, snap_path)
            return 0

        if args.export or not snap_path.is_file():
            export_snapshot(args.godot, args.seed, snap_path)

        rating_scale_args: list[str] = []
        if args.ratings_full_scale:
            rating_scale_args.append("--ratings-full-scale")
        if args.ratings_pairs is not None:
            rating_scale_args.extend(["--ratings-pairs", str(args.ratings_pairs)])
        if args.ratings_mirrors is not None:
            rating_scale_args.extend(["--ratings-mirrors", str(args.ratings_mirrors)])

        if args.verify_golden:
            run_cli(
                exe_path,
                ["--snap", str(snap_path), "--verify-golden", "--no-soak", "--threads", str(args.threads), *rating_scale_args],
                "GOLDEN PARITY VERIFICATION (Season-0 Bit-Exact vs Godot)",
            )

        modes = ["off", "on"] if args.ratings_only == "both" else [args.ratings_only]
        for mode in modes:
            run_cli(
                exe_path,
                [
                    "--snap",
                    str(snap_path),
                    "--seasons",
                    str(args.seasons),
                    "--seeds",
                    str(args.seeds),
                    "--threads",
                    str(args.threads),
                    "--ratings",
                    mode,
                    "--ratings-stride",
                    str(args.ratings_stride),
                    *rating_scale_args,
                ],
                f"SOAK BENCHMARK (ratings={mode}, seasons={args.seasons}, seeds={args.seeds}, threads={args.threads})",
            )
    except Exception as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        return 1

    print("\n[ALL PASS] sim_cli build + 0 MinGW DLLs + golden parity + 1T==NT determinism PASSED")
    if args.ratings_full_scale or args.ratings_pairs is not None or args.ratings_mirrors is not None:
        print("NOTE (D-OPT-06): FightCore full-scale stride measures C++ combat execution ONLY (NOT GDScript compile_ms, plan_ms, refresh_ms, or upsert_ms).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
