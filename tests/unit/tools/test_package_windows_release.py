#!/usr/bin/env python3
"""Unit tests for tools/release/package_windows_release.py (FP-25 / TR-06).

Run: ``python -I tests/unit/tools/test_package_windows_release.py -v``
"""

from __future__ import annotations

import json
import pathlib
import sys
import tempfile
import unittest
import zipfile

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
RELEASE_TOOLS = REPO_ROOT / "tools" / "release"
if str(RELEASE_TOOLS) not in sys.path:
    sys.path.insert(0, str(RELEASE_TOOLS))

import package_windows_release as pkg  # noqa: E402


class PackageWindowsReleaseTest(unittest.TestCase):
    def _make_fake_export(self, root: pathlib.Path) -> pathlib.Path:
        exp = root / "export"
        exp.mkdir(parents=True, exist_ok=True)
        (exp / "TenThousandDaos.exe").write_bytes(b"MZ" + b"\x00" * 62)
        (exp / "TenThousandDaos.console.exe").write_bytes(b"MZ_CONSOLE")
        (exp / "TenThousandDaos.pck").write_bytes(b"GDPC" + b"\x00" * 60)
        (exp / "fight_core.windows.template_release.x86_64.dll").write_bytes(b"DLL1")
        (exp / "world_core.windows.template_release.x86_64.dll").write_bytes(b"DLL2")
        (exp / "debug_symbols.pdb").write_bytes(b"PDB")
        return exp

    def test_detect_release_version(self) -> None:
        ver = pkg.detect_release_version("Windows Desktop")
        self.assertRegex(ver, r"^\d+\.\d+\.\d+$")

    def test_manifest_strips_console_exe_and_bundles_docs(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            exp = self._make_fake_export(pathlib.Path(td))
            entries, stripped, errors = pkg.collect_retail_manifest(exp, REPO_ROOT)
            self.assertEqual(errors, [])
            self.assertIn("TenThousandDaos.console.exe", stripped)
            self.assertIn("debug_symbols.pdb", stripped)
            rels = {e["arc_rel"] for e in entries}
            self.assertNotIn("TenThousandDaos.console.exe", rels)
            self.assertNotIn("debug_symbols.pdb", rels)
            self.assertIn("TenThousandDaos.exe", rels)
            self.assertIn("TenThousandDaos.pck", rels)
            self.assertIn("fight_core.windows.template_release.x86_64.dll", rels)
            self.assertIn("world_core.windows.template_release.x86_64.dll", rels)
            self.assertIn("THIRD_PARTY_LICENSES.txt", rels)
            self.assertIn("README.md", rels)

    def test_package_only_writes_clean_zip_and_sha256(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            exp = self._make_fake_export(root)
            out_dir = root / "out"
            rc = pkg.main(
                [
                    "--package-only",
                    "--skip-verify",
                    "--export-dir",
                    str(exp),
                    "--output-dir",
                    str(out_dir),
                    "--version",
                    "1.0.0",
                ]
            )
            self.assertEqual(rc, 0)
            zip_path = out_dir / "TenThousandDaos-1.0.0-windows-x86_64.zip"
            sha_path = out_dir / "TenThousandDaos-1.0.0-windows-x86_64.zip.sha256"
            self.assertTrue(zip_path.is_file())
            self.assertTrue(sha_path.is_file())
            with zipfile.ZipFile(zip_path, "r") as zf:
                names = set(zf.namelist())
            prefix = "TenThousandDaos-1.0.0-windows-x86_64/"
            self.assertIn(prefix + "TenThousandDaos.exe", names)
            self.assertIn(prefix + "TenThousandDaos.pck", names)
            self.assertIn(prefix + "THIRD_PARTY_LICENSES.txt", names)
            self.assertIn(prefix + "README.md", names)
            self.assertFalse(any("console.exe" in n for n in names), names)
            self.assertFalse(any(n.endswith(".pdb") for n in names), names)
            sha_line = sha_path.read_text(encoding="utf-8").strip()
            self.assertTrue(sha_line.endswith(zip_path.name))
            self.assertEqual(len(sha_line.split()[0]), 64)

    def test_dry_run_writes_nothing(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            exp = self._make_fake_export(root)
            out_dir = root / "out"
            rc = pkg.main(
                [
                    "--dry-run",
                    "--skip-verify",
                    "--export-dir",
                    str(exp),
                    "--output-dir",
                    str(out_dir),
                    "--version",
                    "1.0.0",
                ]
            )
            self.assertEqual(rc, 0)
            self.assertFalse(out_dir.exists())


if __name__ == "__main__":
    unittest.main()
