#!/usr/bin/env python3
"""Cross-platform build script compiling native/fight_core/src/ to WebAssembly.

Locates Emscripten (em++) from EMXX, PATH, EMSDK, %LOCALAPPDATA%/emsdk (Windows),
or ~/emsdk (macOS/Linux), and produces:
  - site/assets/wasm/fight_core.js
  - site/assets/wasm/fight_core.wasm

Stdlib only (safe under `python -I`). Zero pthreads / SharedArrayBuffer required.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO_ROOT = HERE.parent.parent.parent
SRC_CPP = HERE / "fight_wasm_api.cpp"
OUT_DIR = REPO_ROOT / "site" / "assets" / "wasm"
OUT_JS = OUT_DIR / "fight_core.js"
OUT_WASM = OUT_DIR / "fight_core.wasm"

EXPORTED_FUNCTIONS = [
    "_fc_wasm_version",
    "_fc_wasm_init",
    "_fc_wasm_last_error",
    "_fc_wasm_alloc",
    "_fc_wasm_free",
    "_fc_wasm_free_str",
    "_fc_wasm_benchmark_build",
    "_fc_wasm_rate_build",
    "_fc_wasm_run_fight",
    "_malloc",
    "_free",
]

EXPORTED_RUNTIME_METHODS = [
    "ccall",
    "cwrap",
    "UTF8ToString",
    "stringToUTF8",
    "lengthBytesUTF8",
]


def find_emxx():
    """Locate em++ executable and optional emsdk root directory."""
    env_emxx = os.environ.get("EMXX")
    if env_emxx and Path(env_emxx).is_file():
        p = Path(env_emxx).resolve()
        emsdk_root = p.parent.parent.parent if p.parent.name == "emscripten" else None
        return str(p), emsdk_root

    which = shutil.which("em++")
    if which:
        p = Path(which).resolve()
        emsdk_root = p.parent.parent.parent if p.parent.name == "emscripten" else None
        return str(p), emsdk_root

    candidates = []
    if os.environ.get("EMSDK"):
        candidates.append(Path(os.environ["EMSDK"]))
    if os.environ.get("LOCALAPPDATA"):
        candidates.append(Path(os.environ["LOCALAPPDATA"]) / "emsdk")
    candidates.append(Path.home() / "emsdk")
    candidates.append(Path("C:/emsdk"))

    exe_names = ("em++.exe", "em++.bat", "em++") if os.name == "nt" else ("em++",)
    for root in candidates:
        em_dir = root / "upstream" / "emscripten"
        for name in exe_names:
            cand = em_dir / name
            if cand.is_file():
                return str(cand), root

    return None, None


def build_env(emsdk_root):
    """Build subprocess environment with EMSDK paths if an emsdk root was detected."""
    env = os.environ.copy()
    if emsdk_root is None:
        return env

    em_dir = emsdk_root / "upstream" / "emscripten"
    extra_paths = [str(emsdk_root), str(em_dir)]

    node_root = emsdk_root / "node"
    if node_root.is_dir():
        for child in sorted(node_root.iterdir(), reverse=True):
            node_bin = child / ("node.exe" if os.name == "nt" else "bin/node")
            if node_bin.is_file():
                env.setdefault("EMSDK_NODE", str(node_bin))
                extra_paths.append(str(node_bin.parent))
                break

    py_root = emsdk_root / "python"
    if py_root.is_dir():
        for child in sorted(py_root.iterdir(), reverse=True):
            py_bin = child / ("python.exe" if os.name == "nt" else "bin/python3")
            if py_bin.is_file():
                env.setdefault("EMSDK_PYTHON", str(py_bin))
                break

    env.setdefault("EMSDK", str(emsdk_root))
    env["PATH"] = os.pathsep.join(extra_paths) + os.pathsep + env.get("PATH", "")
    return env


def main():
    ap = argparse.ArgumentParser(description="Build fight_core WebAssembly module.")
    ap.add_argument("--opt", default="-O3", help="Optimization flag (default: -O3)")
    ap.add_argument("--debug", action="store_true", help="Enable assertions and debug names")
    args = ap.parse_args()

    emxx, emsdk_root = find_emxx()
    if not emxx:
        print(
            "error: could not locate em++ (checked EMXX, PATH, EMSDK, %LOCALAPPDATA%/emsdk, ~/emsdk)",
            file=sys.stderr,
        )
        return 1

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    env = build_env(emsdk_root)

    cmd = [
        emxx,
        "-std=c++17",
        "-fno-exceptions",
        "-ffp-contract=off",
        "-Wall",
        "-Wextra",
        args.opt,
        f"-I{HERE.parent / 'src'}",
        f"-I{HERE.parent / 'c_api'}",
        str(SRC_CPP),
        "-o",
        str(OUT_JS),
        "-s", "MODULARIZE=1",
        "-s", "EXPORT_NAME=createFightCoreWasm",
        "-s", "ALLOW_MEMORY_GROWTH=1",
        "-s", "INITIAL_MEMORY=33554432",
        "-s", "STACK_SIZE=131072",
        "-s", "ENVIRONMENT=web,worker,node",
        "-s", "SINGLE_FILE=0",
        "-s", "FILESYSTEM=0",
        "-s", "NO_EXIT_RUNTIME=1",
        "-s", "EXPORTED_FUNCTIONS=" + json.dumps(EXPORTED_FUNCTIONS),
        "-s", "EXPORTED_RUNTIME_METHODS=" + json.dumps(EXPORTED_RUNTIME_METHODS),
    ]
    if args.debug:
        cmd.extend(["-s", "ASSERTIONS=1", "-g2"])
    else:
        cmd.extend(["-s", "ASSERTIONS=0"])

    print(f"Using em++: {emxx}")
    print(f"Compiling {SRC_CPP.relative_to(REPO_ROOT)} -> {OUT_JS.relative_to(REPO_ROOT)}")
    res = subprocess.run(cmd, env=env)
    if res.returncode != 0:
        return res.returncode

    js_sz = OUT_JS.stat().st_size if OUT_JS.is_file() else 0
    wasm_sz = OUT_WASM.stat().st_size if OUT_WASM.is_file() else 0
    print(f"Built {OUT_JS.relative_to(REPO_ROOT)} ({js_sz:,} bytes)")
    print(f"Built {OUT_WASM.relative_to(REPO_ROOT)} ({wasm_sz:,} bytes / {wasm_sz / 1024.0:.1f} KiB)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
