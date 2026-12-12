#!/usr/bin/env python3
"""Verify exported Godot Windows release folder (`.pck`, `.exe` PE metadata, sibling GDExtension DLLs).

Stdlib-only (`python -I` safe). Checks:
  1. Godot PCK v2/v3/v4 binary table:
     - Zero `build/*` or `assets/icons/dao_do/_src/*` (or other dev-only directory) leaks
     - Non-zero `.oggvorbisstr` audio streams and `.ctex` compressed textures packed
     - Total `.pck` file size, entry count, and extension breakdown
  2. Sibling GDExtension DLLs (`fight_core` and `world_core`):
     - Present in export directory and exact byte-size + SHA-256 match against `bin/windows/`
  3. Windows PE `.exe` header & version metadata:
     - Valid PE32+ (`x86_64`) header
     - Version resource contains expected product name (`"Ten Thousand Daos"`) and version (`"0.9.0"`)

Usage:
  python -I tools/build/verify_export_pck.py
  python -I tools/build/verify_export_pck.py --export-dir build/windows --bin-dir bin/windows
  python -I tools/build/verify_export_pck.py --json
"""

from __future__ import annotations

import argparse
import collections
import hashlib
import json
import pathlib
import struct
import sys
from typing import Any

REPO_ROOT = pathlib.Path(__file__).resolve().parents[2]

FORBIDDEN_PCK_PREFIXES: tuple[str, ...] = (
    "build/",
    "assets/icons/dao_do/_src/",
    "prototypes/",
    "design/",
    "production/",
    "tools/",
    "studio-tests/",
    "tests/",
    "reports/",
    "docs/",
    "addons/gdUnit4/",
    "dist/",
    "site/",
    "native/",
    ".agents/",
    ".claude/",
)

PACK_DIR_ENCRYPTED = 1 << 0
PACK_REL_FILEBASE = 1 << 1


def _sha256_file(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            chunk = f.read(1024 * 1024)
            if not chunk:
                break
            h.update(chunk)
    return h.hexdigest()


def _fmt_size(num_bytes: int) -> str:
    mib = num_bytes / (1024.0 * 1024.0)
    if mib >= 1024.0:
        return f"{mib / 1024.0:.2f} GiB ({mib:.2f} MiB, {num_bytes:,} B)"
    return f"{mib:.2f} MiB ({num_bytes:,} B)"


def _norm_pck_path(raw: str) -> str:
    s = raw.replace("\\", "/")
    if s.startswith("res://"):
        s = s[6:]
    while s.startswith("/"):
        s = s[1:]
    return s


def parse_pck(pck_path: pathlib.Path) -> dict[str, Any]:
    """Parse Godot PCK v2/v3/v4 header and file directory table."""
    total_bytes = pck_path.stat().st_size
    with pck_path.open("rb") as f:
        magic = f.read(4)
        if magic != b"GDPC":
            raise ValueError(f"Invalid PCK magic {magic!r} (expected b'GDPC')")
        pack_ver, ver_maj, ver_min, ver_pat = struct.unpack("<4I", f.read(16))
        if pack_ver < 2:
            raise ValueError(f"Unsupported PCK format version {pack_ver} (expected >= 2)")
        flags, = struct.unpack("<I", f.read(4))
        if flags & PACK_DIR_ENCRYPTED:
            raise ValueError("PCK directory is encrypted; cannot inspect entries without key")
        file_base, = struct.unpack("<Q", f.read(8))
        dir_base: int | None = None
        if pack_ver >= 3:
            dir_base, = struct.unpack("<Q", f.read(8))
            f.seek(dir_base)
        else:
            # PCK v2 stores 16 reserved uint32s (64 bytes) before file_count
            f.seek(64, 1)

        file_count, = struct.unpack("<I", f.read(4))
        entries: list[dict[str, Any]] = []
        for _ in range(file_count):
            plen_raw = f.read(4)
            if len(plen_raw) < 4:
                raise ValueError("Unexpected EOF reading PCK entry path length")
            plen, = struct.unpack("<I", plen_raw)
            path_bytes = f.read(plen)
            if len(path_bytes) < plen:
                raise ValueError("Unexpected EOF reading PCK entry path")
            path_str = _norm_pck_path(path_bytes.rstrip(b"\x00").decode("utf-8", errors="replace"))
            ofs, size = struct.unpack("<QQ", f.read(16))
            md5_hex = f.read(16).hex()
            eflags, = struct.unpack("<I", f.read(4))
            entries.append(
                {
                    "path": path_str,
                    "offset": ofs,
                    "size": size,
                    "md5": md5_hex,
                    "flags": eflags,
                }
            )

    return {
        "path": pck_path.as_posix(),
        "total_bytes": total_bytes,
        "pack_version": pack_ver,
        "godot_version": f"{ver_maj}.{ver_min}.{ver_pat}",
        "flags": flags,
        "file_base": file_base,
        "dir_base": dir_base,
        "file_count": file_count,
        "entries": entries,
    }


def inspect_pck(pck_path: pathlib.Path) -> tuple[dict[str, Any], list[dict[str, str]]]:
    failures: list[dict[str, str]] = []
    if not pck_path.is_file():
        failures.append({"check": "pck_exists", "message": f"Missing PCK file: {pck_path}"})
        return {"exists": False, "path": pck_path.as_posix()}, failures

    try:
        parsed = parse_pck(pck_path)
    except Exception as exc:
        failures.append({"check": "pck_parse", "message": f"Failed to parse {pck_path}: {exc}"})
        return {"exists": True, "path": pck_path.as_posix(), "error": str(exc)}, failures

    entries = parsed["entries"]
    ext_counts: collections.Counter[str] = collections.Counter()
    ext_bytes: collections.Counter[str] = collections.Counter()
    forbidden_hits: dict[str, list[str]] = collections.defaultdict(list)
    forbidden_bytes: collections.Counter[str] = collections.Counter()
    packed_payload_bytes = 0

    for ent in entries:
        epath: str = ent["path"]
        esize: int = ent["size"]
        packed_payload_bytes += esize
        ext = pathlib.PurePosixPath(epath).suffix.lower() or "(no_ext)"
        ext_counts[ext] += 1
        ext_bytes[ext] += esize
        for pref in FORBIDDEN_PCK_PREFIXES:
            if epath.startswith(pref):
                forbidden_hits[pref].append(epath)
                forbidden_bytes[pref] += esize
                break

    for pref, hits in sorted(forbidden_hits.items()):
        sample = ", ".join(hits[:5])
        extra = f" (+{len(hits) - 5} more)" if len(hits) > 5 else ""
        failures.append(
            {
                "check": "pck_forbidden_files",
                "message": (
                    f"PCK contains {len(hits)} forbidden '{pref}*' file(s) "
                    f"({_fmt_size(forbidden_bytes[pref])}): {sample}{extra}"
                ),
            }
        )

    ogg_count = ext_counts.get(".oggvorbisstr", 0)
    ctex_count = ext_counts.get(".ctex", 0)
    if ogg_count <= 0:
        failures.append(
            {
                "check": "pck_audio_packed",
                "message": "PCK contains 0 .oggvorbisstr imported audio files (expected > 0).",
            }
        )
    if ctex_count <= 0:
        failures.append(
            {
                "check": "pck_textures_packed",
                "message": "PCK contains 0 .ctex imported texture files (expected > 0).",
            }
        )

    top_exts = [
        {"ext": ext, "count": ext_counts[ext], "bytes": ext_bytes[ext]}
        for ext, _ in ext_bytes.most_common(12)
    ]
    report = {
        "exists": True,
        "path": parsed["path"],
        "total_bytes": parsed["total_bytes"],
        "total_human": _fmt_size(parsed["total_bytes"]),
        "packed_payload_bytes": packed_payload_bytes,
        "pack_version": parsed["pack_version"],
        "godot_version": parsed["godot_version"],
        "file_count": parsed["file_count"],
        "oggvorbisstr_count": ogg_count,
        "oggvorbisstr_bytes": ext_bytes.get(".oggvorbisstr", 0),
        "ctex_count": ctex_count,
        "ctex_bytes": ext_bytes.get(".ctex", 0),
        "forbidden_summary": {
            pref: {"count": len(hits), "bytes": forbidden_bytes[pref], "sample": hits[:5]}
            for pref, hits in sorted(forbidden_hits.items())
        },
        "top_extensions_by_size": top_exts,
    }
    return report, failures


def inspect_dlls(export_dir: pathlib.Path, bin_dir: pathlib.Path) -> tuple[dict[str, Any], list[dict[str, str]]]:
    failures: list[dict[str, str]] = []
    dll_reports: list[dict[str, Any]] = []

    for core_name in ("fight_core", "world_core"):
        found = sorted(export_dir.glob(f"{core_name}*.dll"))
        if not found:
            failures.append(
                {
                    "check": "dll_missing",
                    "message": f"No {core_name}*.dll found in {export_dir}",
                }
            )
            continue
        for exp_dll in found:
            ref_dll = bin_dir / exp_dll.name
            exp_size = exp_dll.stat().st_size
            exp_sha = _sha256_file(exp_dll)
            entry: dict[str, Any] = {
                "core": core_name,
                "name": exp_dll.name,
                "export_bytes": exp_size,
                "export_sha256": exp_sha,
            }
            if not ref_dll.is_file():
                entry["bin_exists"] = False
                entry["match"] = False
                failures.append(
                    {
                        "check": "dll_ref_missing",
                        "message": f"Reference DLL missing in {bin_dir}: {ref_dll.name}",
                    }
                )
            else:
                ref_size = ref_dll.stat().st_size
                ref_sha = _sha256_file(ref_dll)
                size_ok = exp_size == ref_size
                sha_ok = exp_sha == ref_sha
                entry.update(
                    {
                        "bin_exists": True,
                        "bin_bytes": ref_size,
                        "bin_sha256": ref_sha,
                        "size_match": size_ok,
                        "sha256_match": sha_ok,
                        "match": size_ok and sha_ok,
                    }
                )
                if not (size_ok and sha_ok):
                    failures.append(
                        {
                            "check": "dll_parity",
                            "message": (
                                f"{exp_dll.name} out of sync with {ref_dll}: "
                                f"export={exp_size:,} B ({exp_sha[:12]}...) vs "
                                f"bin={ref_size:,} B ({ref_sha[:12]}...)"
                            ),
                        }
                    )
            dll_reports.append(entry)

    return {"dlls": dll_reports}, failures


def _contains_pe_string(blob: bytes, needle: str) -> bool:
    return (needle.encode("utf-16-le") in blob) or (needle.encode("utf-8") in blob)


def inspect_exe_pe(
    exe_path: pathlib.Path,
    expected_product: str,
    expected_version: str,
    allow_unbranded: bool = False,
) -> tuple[dict[str, Any], list[dict[str, str]]]:
    failures: list[dict[str, str]] = []
    if not exe_path.is_file():
        failures.append({"check": "exe_exists", "message": f"Missing EXE file: {exe_path}"})
        return {"exists": False, "path": exe_path.as_posix()}, failures

    data = exe_path.read_bytes()
    report: dict[str, Any] = {
        "exists": True,
        "path": exe_path.as_posix(),
        "size_bytes": len(data),
        "size_human": _fmt_size(len(data)),
    }

    if len(data) < 0x40 or data[:2] != b"MZ":
        failures.append({"check": "pe_header", "message": f"{exe_path.name} missing MZ DOS header"})
        return report, failures

    e_lfanew, = struct.unpack("<I", data[0x3C:0x40])
    if e_lfanew + 24 > len(data) or data[e_lfanew : e_lfanew + 4] != b"PE\x00\x00":
        failures.append({"check": "pe_header", "message": f"{exe_path.name} missing PE\\0\\0 signature"})
        return report, failures

    machine, num_sections, _ts, _sym, _nsym, opt_hdr_size, _chars = struct.unpack(
        "<HHIIIHH", data[e_lfanew + 4 : e_lfanew + 24]
    )
    report["pe_machine"] = f"0x{machine:04x}"
    report["pe_sections"] = num_sections
    if machine != 0x8664:
        failures.append(
            {
                "check": "pe_arch",
                "message": f"{exe_path.name} PE machine is 0x{machine:04x} (expected 0x8664 x86_64)",
            }
        )

    sec_table_ofs = e_lfanew + 24 + opt_hdr_size
    rsrc_blob = b""
    section_names: list[str] = []
    for i in range(num_sections):
        sofs = sec_table_ofs + i * 40
        if sofs + 40 > len(data):
            break
        sname = data[sofs : sofs + 8].rstrip(b"\x00").decode("ascii", errors="replace")
        raw_size, raw_ptr = struct.unpack("<II", data[sofs + 16 : sofs + 24])
        section_names.append(sname)
        if sname == ".rsrc" and raw_ptr + raw_size <= len(data):
            rsrc_blob = data[raw_ptr : raw_ptr + raw_size]

    report["has_rsrc"] = bool(rsrc_blob)
    scan_blob = rsrc_blob if rsrc_blob else data

    has_product = _contains_pe_string(scan_blob, expected_product)
    has_version = _contains_pe_string(scan_blob, expected_version)
    has_godot_default = _contains_pe_string(scan_blob, "Godot Engine")

    report["has_expected_product"] = has_product
    report["has_expected_version"] = has_version
    report["has_godot_default_branding"] = has_godot_default

    if not has_product:
        msg = (
            f"{exe_path.name} PE version metadata missing product string {expected_product!r} "
            f"(rcedit branding not applied? godot_default={has_godot_default})"
        )
        if allow_unbranded:
            report.setdefault("warnings", []).append(msg)
        else:
            failures.append({"check": "pe_branding_product", "message": msg})

    if not has_version:
        msg = (
            f"{exe_path.name} PE version metadata missing version string {expected_version!r} "
            f"(rcedit branding not applied?)"
        )
        if allow_unbranded:
            report.setdefault("warnings", []).append(msg)
        else:
            failures.append({"check": "pe_branding_version", "message": msg})

    return report, failures


def _resolve_default_pck(export_dir: pathlib.Path) -> pathlib.Path:
    preferred = export_dir / "TenThousandDaos.pck"
    if preferred.is_file():
        return preferred
    pcks = sorted(export_dir.glob("*.pck"))
    return pcks[0] if pcks else preferred


def _resolve_default_exe(export_dir: pathlib.Path) -> pathlib.Path:
    preferred = export_dir / "TenThousandDaos.exe"
    if preferred.is_file():
        return preferred
    exes = [p for p in sorted(export_dir.glob("*.exe")) if not p.name.endswith(".console.exe")]
    return exes[0] if exes else preferred


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Verify exported Godot Windows .pck, .exe PE branding, and DLL parity.")
    parser.add_argument("--export-dir", type=pathlib.Path, default=REPO_ROOT / "build" / "windows")
    parser.add_argument("--bin-dir", type=pathlib.Path, default=REPO_ROOT / "bin" / "windows")
    parser.add_argument("--pck", type=pathlib.Path, default=None, help="Explicit .pck path (default: <export-dir>/TenThousandDaos.pck)")
    parser.add_argument("--exe", type=pathlib.Path, default=None, help="Explicit .exe path (default: <export-dir>/TenThousandDaos.exe)")
    parser.add_argument("--expected-product", type=str, default="Ten Thousand Daos")
    parser.add_argument("--expected-version", type=str, default="1.0.0")
    parser.add_argument("--allow-unbranded", action="store_true", help="Downgrade missing rcedit PE branding strings to warnings")
    parser.add_argument("--json", action="store_true", help="Emit machine-readable JSON report")
    args = parser.parse_args(argv)

    export_dir = args.export_dir.resolve()
    bin_dir = args.bin_dir.resolve()
    pck_path = args.pck.resolve() if args.pck else _resolve_default_pck(export_dir)
    exe_path = args.exe.resolve() if args.exe else _resolve_default_exe(export_dir)

    pck_rep, pck_fails = inspect_pck(pck_path)
    dll_rep, dll_fails = inspect_dlls(export_dir, bin_dir)
    exe_rep, exe_fails = inspect_exe_pe(
        exe_path,
        expected_product=args.expected_product,
        expected_version=args.expected_version,
        allow_unbranded=args.allow_unbranded,
    )

    all_failures = pck_fails + dll_fails + exe_fails
    ok = len(all_failures) == 0
    summary = {
        "ok": ok,
        "export_dir": export_dir.as_posix(),
        "bin_dir": bin_dir.as_posix(),
        "pck": pck_rep,
        "dlls": dll_rep["dlls"],
        "exe": exe_rep,
        "failure_count": len(all_failures),
        "failures": all_failures,
    }

    if args.json:
        print(json.dumps(summary, ensure_ascii=False, indent=2))
    else:
        status = "PASS" if ok else "FAIL"
        print(f"EXPORT VERIFY {status}: {export_dir}")
        if pck_rep.get("exists") and "total_human" in pck_rep:
            print(
                f"  PCK: {pck_rep['total_human']} | format v{pck_rep['pack_version']} "
                f"(Godot {pck_rep['godot_version']}) | {pck_rep['file_count']:,} entries | "
                f".ctex={pck_rep['ctex_count']:,} ({_fmt_size(pck_rep['ctex_bytes'])}) | "
                f".oggvorbisstr={pck_rep['oggvorbisstr_count']:,} ({_fmt_size(pck_rep['oggvorbisstr_bytes'])})"
            )
        for d in dll_rep["dlls"]:
            tag = "OK" if d.get("match") else "MISMATCH"
            print(
                f"  DLL [{tag}]: {d['name']} export={d['export_bytes']:,} B "
                f"sha256={d['export_sha256'][:12]}..."
            )
        if exe_rep.get("exists"):
            print(
                f"  EXE: {pathlib.Path(exe_rep['path']).name} ({exe_rep['size_human']}) | "
                f"PE={exe_rep.get('pe_machine', '?')} | rsrc={exe_rep.get('has_rsrc')} | "
                f"product={exe_rep.get('has_expected_product')} | version={exe_rep.get('has_expected_version')}"
            )
        for fail in all_failures:
            print(f"  FAIL [{fail['check']}]: {fail['message']}", file=sys.stderr)

    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
