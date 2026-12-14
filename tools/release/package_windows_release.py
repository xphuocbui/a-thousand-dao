#!/usr/bin/env python3
"""Package a clean retail Windows release archive for Ten Thousand Daos (FP-25 / TR-06).

Stdlib-only (`python -I` safe). Workflow:
  1. Optionally runs headless Godot `--export-release "Windows Desktop"` into `--export-dir`
     (skipped with `--package-only` or `--dry-run`).
  2. Runs `tools/build/verify_export_pck.py` against `--export-dir` and `--bin-dir`
     (verifies zero forbidden dev leaks in `.pck`, DLL SHA-256 parity with `bin/windows/`,
     and PE x86_64 branding/version metadata on `TenThousandDaos.exe`).
  3. Builds a clean retail manifest that:
       - includes `TenThousandDaos.exe`, `TenThousandDaos.pck`, and runtime GDExtension DLLs
       - strips `TenThousandDaos.console.exe` (and any `*.console.exe` / `*.pdb` / `*.tmp`)
       - bundles `THIRD_PARTY_LICENSES.txt` and `README.md` (and `LICENSE` if present)
  4. Writes a clean top-level folder zip (`dist/release/TenThousandDaos-<ver>-windows-x86_64.zip`)
     plus a sibling `.sha256` checksum file via atomic `.tmp` rename.

Usage:
  python -I tools/release/package_windows_release.py --dry-run
  python -I tools/release/package_windows_release.py --package-only
  python -I tools/release/package_windows_release.py --godot C:/Godot/Godot_v4.7.1-stable_win64_console.exe
"""

from __future__ import annotations

import argparse
import configparser
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import zipfile
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]
VERIFY_SCRIPT = REPO_ROOT / "tools" / "build" / "verify_export_pck.py"
PRESET_LOCAL = REPO_ROOT / "export_presets.cfg"
PRESET_TEMPLATE = REPO_ROOT / "tools" / "build" / "export_presets.template.cfg"

STRIPPED_SUFFIXES: tuple[str, ...] = (".console.exe", ".pdb", ".tmp", ".bak", ".swap", ".log")
REQUIRED_DOC_FILES: tuple[str, ...] = ("THIRD_PARTY_LICENSES.txt", "README.md")
OPTIONAL_DOC_FILES: tuple[str, ...] = ("LICENSE",)


def _fmt_size(num_bytes: int) -> str:
    mib = num_bytes / (1024.0 * 1024.0)
    if mib >= 1024.0:
        return f"{mib / 1024.0:.2f} GiB ({mib:.2f} MiB, {num_bytes:,} B)"
    return f"{mib:.2f} MiB ({num_bytes:,} B)"


def _sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def detect_release_version(preset_name: str = "Windows Desktop") -> str:
    """Read application/product_version from export_presets.cfg (or template), normalized to X.Y.Z."""
    cfg_path = PRESET_LOCAL if PRESET_LOCAL.is_file() else PRESET_TEMPLATE
    if not cfg_path.is_file():
        return "0.9.0"
    cp = configparser.RawConfigParser(strict=False, interpolation=None)
    cp.optionxform = str
    cp.read(cfg_path, encoding="utf-8")
    target_sec: str | None = None
    for sec in cp.sections():
        if sec.startswith("preset.") and sec.count(".") == 1:
            raw_name = cp.get(sec, "name", fallback="").strip().strip('"')
            if raw_name == preset_name:
                target_sec = f"{sec}.options"
                break
    if target_sec and cp.has_section(target_sec):
        raw_ver = cp.get(target_sec, "application/product_version", fallback="").strip().strip('"')
        parts = [p for p in raw_ver.split(".") if p]
        if len(parts) >= 3:
            return ".".join(parts[:3])
        if raw_ver:
            return raw_ver
    return "0.9.0"


def find_godot_binary(explicit: pathlib.Path | None = None) -> pathlib.Path | None:
    """Locate the Godot console binary from CLI flag, GODOT_BIN env, standard C:/Godot, or PATH."""
    if explicit is not None:
        return explicit if explicit.is_file() else None
    env_bin = os.environ.get("GODOT_BIN", "").strip()
    if env_bin:
        p = pathlib.Path(env_bin)
        if p.is_file():
            return p
    default_candidates = [
        pathlib.Path("C:/Godot/Godot_v4.7.1-stable_win64_console.exe"),
        pathlib.Path("C:/Godot/Godot_v4.7.1-stable_win64.exe"),
    ]
    for cand in default_candidates:
        if cand.is_file():
            return cand
    godot_dir = pathlib.Path("C:/Godot")
    if godot_dir.is_dir():
        console_hits = sorted(godot_dir.glob("*console*.exe"), reverse=True)
        if console_hits:
            return console_hits[0]
    found = shutil.which("godot") or shutil.which("godot4")
    return pathlib.Path(found) if found else None


def should_strip_export_file(path: pathlib.Path) -> bool:
    """True for non-retail artifacts (such as TenThousandDaos.console.exe or debug symbols)."""
    lower = path.name.lower()
    return any(lower.endswith(suf) for suf in STRIPPED_SUFFIXES)


def collect_retail_manifest(
    export_dir: pathlib.Path,
    repo_root: pathlib.Path = REPO_ROOT,
) -> tuple[list[dict[str, Any]], list[str], list[str]]:
    """Build the retail zip manifest from `export_dir` + root license/readme docs.

    Returns `(entries, stripped_names, errors)`:
      - `entries`: list of `{arc_rel, src, size, category}`
      - `stripped_names`: filenames intentionally excluded from `export_dir` (e.g. `.console.exe`)
      - `errors`: blocking problems preventing packaging
    """
    entries: list[dict[str, Any]] = []
    stripped: list[str] = []
    errors: list[str] = []

    if not export_dir.is_dir():
        errors.append(f"Export directory does not exist: {export_dir}")
        return entries, stripped, errors

    has_exe = False
    has_pck = False
    has_fight_dll = False
    has_world_dll = False

    for child in sorted(export_dir.iterdir(), key=lambda p: p.name.lower()):
        if not child.is_file():
            continue
        if should_strip_export_file(child):
            stripped.append(child.name)
            continue
        lname = child.name.lower()
        if lname.endswith(".exe"):
            has_exe = True
            cat = "executable"
        elif lname.endswith(".pck"):
            has_pck = True
            cat = "pck"
        elif lname.endswith(".dll"):
            if lname.startswith("fight_core"):
                has_fight_dll = True
            elif lname.startswith("world_core"):
                has_world_dll = True
            cat = "native_dll"
        else:
            cat = "export_extra"
        entries.append(
            {
                "arc_rel": child.name,
                "src": child.resolve(),
                "size": child.stat().st_size,
                "category": cat,
            }
        )

    if not has_exe:
        errors.append(f"Missing retail .exe in {export_dir}")
    if not has_pck:
        errors.append(f"Missing .pck in {export_dir}")
    if not has_fight_dll:
        errors.append(f"Missing fight_core*.dll in {export_dir}")
    if not has_world_dll:
        errors.append(f"Missing world_core*.dll in {export_dir}")

    for doc_name in REQUIRED_DOC_FILES:
        doc_path = repo_root / doc_name
        if not doc_path.is_file():
            errors.append(f"Missing required release doc: {doc_path}")
        else:
            entries.append(
                {
                    "arc_rel": doc_name,
                    "src": doc_path.resolve(),
                    "size": doc_path.stat().st_size,
                    "category": "legal_doc",
                }
            )

    for doc_name in OPTIONAL_DOC_FILES:
        doc_path = repo_root / doc_name
        if doc_path.is_file():
            entries.append(
                {
                    "arc_rel": doc_name,
                    "src": doc_path.resolve(),
                    "size": doc_path.stat().st_size,
                    "category": "legal_doc",
                }
            )

    return entries, stripped, errors


def run_verify_export(
    export_dir: pathlib.Path,
    bin_dir: pathlib.Path,
    expected_version: str,
    allow_unbranded: bool = False,
) -> tuple[bool, dict[str, Any] | None, str]:
    """Invoke tools/build/verify_export_pck.py in isolated Python mode and parse its JSON report."""
    if not VERIFY_SCRIPT.is_file():
        return False, None, f"Missing verify script: {VERIFY_SCRIPT}"
    cmd = [
        sys.executable,
        "-I",
        str(VERIFY_SCRIPT),
        "--export-dir",
        str(export_dir),
        "--bin-dir",
        str(bin_dir),
        "--expected-version",
        expected_version,
        "--json",
    ]
    if allow_unbranded:
        cmd.append("--allow-unbranded")
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    raw_stdout = (proc.stdout or "").strip()
    raw_stderr = (proc.stderr or "").strip()
    report: dict[str, Any] | None = None
    parse_error = ""

    if not raw_stdout:
        parse_error = (
            f"verify_export_pck.py produced empty stdout (exit code {proc.returncode}); "
            "expected JSON report object with ok=true."
        )
    else:
        try:
            parsed = json.loads(raw_stdout)
        except json.JSONDecodeError as exc:
            parse_error = f"verify_export_pck.py produced malformed JSON (exit code {proc.returncode}): {exc}"
        else:
            if not isinstance(parsed, dict):
                parse_error = (
                    f"verify_export_pck.py returned JSON {type(parsed).__name__} instead of object "
                    f"(exit code {proc.returncode})."
                )
            else:
                report = parsed

    ok = proc.returncode == 0 and report is not None and report.get("ok") is True
    if ok:
        return True, report, ""

    err_parts: list[str] = []
    if raw_stderr:
        err_parts.append(raw_stderr)
    if parse_error:
        err_parts.append(parse_error)
        if raw_stdout:
            err_parts.append(raw_stdout)
    elif report is not None and report.get("ok") is not True:
        err_parts.append(
            f"verify_export_pck.py report did not pass (exit code {proc.returncode}, ok={report.get('ok')!r})."
        )
    elif proc.returncode != 0:
        err_parts.append(f"verify_export_pck.py exited with non-zero code {proc.returncode}.")
    err_text = "\n".join(err_parts) if err_parts else raw_stdout
    return False, report, err_text


def run_godot_export(
    godot_bin: pathlib.Path,
    preset: str,
    export_dir: pathlib.Path,
    repo_root: pathlib.Path = REPO_ROOT,
) -> tuple[bool, str]:
    """Run headless Godot `--export-release` for the target Windows preset."""
    export_dir.mkdir(parents=True, exist_ok=True)
    out_exe = export_dir / "TenThousandDaos.exe"
    cmd = [
        str(godot_bin),
        "--headless",
        "--path",
        str(repo_root),
        "--export-release",
        preset,
        str(out_exe),
    ]
    proc = subprocess.run(cmd, capture_output=True, text=True, check=False)
    if proc.returncode != 0:
        msg = (proc.stderr or proc.stdout or f"Godot exited with code {proc.returncode}").strip()
        return False, msg
    return True, ""


def write_retail_zip(
    entries: list[dict[str, Any]],
    zip_path: pathlib.Path,
    root_folder: str,
    compress_pck: bool = False,
) -> tuple[int, str]:
    """Atomically write the retail zip archive and return `(zip_bytes, sha256_hex)`."""
    zip_path.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = zip_path.with_suffix(zip_path.suffix + ".tmp")
    if tmp_path.exists():
        tmp_path.unlink()
    try:
        with zipfile.ZipFile(tmp_path, mode="w", allowZip64=True) as zf:
            for item in entries:
                src: pathlib.Path = item["src"]
                arcname = f"{root_folder}/{item['arc_rel']}"
                is_pck = item["category"] == "pck"
                comp_type = (
                    zipfile.ZIP_DEFLATED
                    if (not is_pck or compress_pck)
                    else zipfile.ZIP_STORED
                )
                zf.write(src, arcname=arcname, compress_type=comp_type)
        os.replace(tmp_path, zip_path)
    except Exception:
        if tmp_path.exists():
            tmp_path.unlink()
        raise

    zip_bytes = zip_path.stat().st_size
    sha_hex = _sha256_file(zip_path)
    sha_path = zip_path.with_name(zip_path.name + ".sha256")
    sha_path.write_text(f"{sha_hex}  {zip_path.name}\n", encoding="utf-8")
    return zip_bytes, sha_hex


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Export, verify, strip console wrapper, bundle licenses, and zip retail Windows build."
    )
    parser.add_argument("--godot", type=pathlib.Path, default=None, help="Explicit Godot console binary path")
    parser.add_argument("--preset", type=str, default="Windows Desktop", help="Godot export preset name")
    parser.add_argument("--export-dir", type=pathlib.Path, default=REPO_ROOT / "build" / "windows")
    parser.add_argument("--bin-dir", type=pathlib.Path, default=REPO_ROOT / "bin" / "windows")
    parser.add_argument("--output-dir", type=pathlib.Path, default=REPO_ROOT / "dist" / "release")
    parser.add_argument("--version", type=str, default=None, help="Override release version tag (default from export preset)")
    parser.add_argument("--package-only", action="store_true", help="Skip Godot --export-release and package existing export-dir")
    parser.add_argument("--dry-run", action="store_true", help="Verify and print retail manifest without exporting or writing zip")
    parser.add_argument("--skip-verify", action="store_true", help="Skip verify_export_pck.py (only for unit tests)")
    parser.add_argument("--allow-unbranded", action="store_true", help="Forward --allow-unbranded to verify_export_pck.py")
    parser.add_argument("--compress-pck", action="store_true", help="Deflate the .pck inside the zip (slower; default stores pre-compressed .pck)")
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON summary")
    args = parser.parse_args(argv)

    export_dir = args.export_dir.resolve()
    bin_dir = args.bin_dir.resolve()
    output_dir = args.output_dir.resolve()
    version = args.version or detect_release_version(args.preset)
    archive_stem = f"TenThousandDaos-{version}-windows-x86_64"
    zip_path = output_dir / f"{archive_stem}.zip"

    exported = False
    if not args.package_only and not args.dry_run:
        godot_bin = find_godot_binary(args.godot)
        if godot_bin is None:
            print("ERROR: Could not locate Godot binary (pass --godot or set GODOT_BIN, or use --package-only).", file=sys.stderr)
            return 2
        if not PRESET_LOCAL.is_file():
            print(
                f"ERROR: Missing {PRESET_LOCAL}. Copy {PRESET_TEMPLATE} to export_presets.cfg before exporting.",
                file=sys.stderr,
            )
            return 2
        ok_exp, exp_err = run_godot_export(godot_bin, args.preset, export_dir)
        if not ok_exp:
            print(f"ERROR: Godot export failed: {exp_err}", file=sys.stderr)
            return 1
        exported = True

    verify_report: dict[str, Any] | None = None
    if not args.skip_verify:
        ok_ver, verify_report, ver_err = run_verify_export(
            export_dir, bin_dir, expected_version=version, allow_unbranded=args.allow_unbranded
        )
        if not ok_ver:
            print(f"ERROR: verify_export_pck.py failed:\n{ver_err}", file=sys.stderr)
            if verify_report and verify_report.get("failures"):
                for fail in verify_report["failures"]:
                    print(f"  FAIL [{fail.get('check')}]: {fail.get('message')}", file=sys.stderr)
            return 1

    entries, stripped, manifest_errors = collect_retail_manifest(export_dir, REPO_ROOT)
    if manifest_errors:
        for err in manifest_errors:
            print(f"ERROR: {err}", file=sys.stderr)
        return 1

    total_unpacked = sum(int(e["size"]) for e in entries)
    zip_bytes: int | None = None
    zip_sha256: str | None = None

    if not args.dry_run:
        zip_bytes, zip_sha256 = write_retail_zip(
            entries, zip_path, root_folder=archive_stem, compress_pck=args.compress_pck
        )

    summary = {
        "ok": True,
        "dry_run": bool(args.dry_run),
        "package_only": bool(args.package_only),
        "exported": exported,
        "verified": not args.skip_verify,
        "version": version,
        "export_dir": export_dir.as_posix(),
        "archive_path": zip_path.as_posix(),
        "archive_bytes": zip_bytes,
        "archive_sha256": zip_sha256,
        "unpacked_bytes": total_unpacked,
        "stripped_files": stripped,
        "included_files": [
            {"arc_rel": e["arc_rel"], "size": e["size"], "category": e["category"]}
            for e in entries
        ],
    }

    if args.json:
        print(json.dumps(summary, ensure_ascii=False, indent=2))
    else:
        mode = "DRY-RUN" if args.dry_run else ("PACKAGE-ONLY" if args.package_only else "EXPORT+PACKAGE")
        print(f"WINDOWS RELEASE PACKAGE [{mode}] PASS — v{version}")
        print(f"  Target archive : {zip_path}")
        print(f"  Unpacked total : {_fmt_size(total_unpacked)} across {len(entries)} file(s)")
        print(f"  Stripped       : {', '.join(stripped) if stripped else '(none)'}")
        for e in entries:
            print(f"    + [{e['category']:<10}] {e['arc_rel']:<48} {_fmt_size(e['size'])}")
        if zip_bytes is not None and zip_sha256 is not None:
            print(f"  Archive written: {_fmt_size(zip_bytes)} | sha256={zip_sha256[:16]}...")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
