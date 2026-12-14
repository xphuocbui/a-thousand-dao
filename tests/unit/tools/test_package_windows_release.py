#!/usr/bin/env python3
"""Unit tests for tools/release/package_windows_release.py (FP-25 / TR-06).

Run: ``python -I tests/unit/tools/test_package_windows_release.py -v``
"""

from __future__ import annotations

import contextlib
import io
import json
import pathlib
import subprocess
import sys
import tempfile
import unittest
from unittest import mock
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

    def test_run_verify_export_fails_closed_on_invalid_outputs(self) -> None:
        cases = [
            ("empty_stdout", 0, "", ""),
            ("whitespace_stdout", 0, "   \n\t  ", ""),
            ("malformed_json", 0, "not json", ""),
            ("json_list", 0, "[]", ""),
            ("json_null", 0, "null", ""),
            ("json_number", 0, "123", ""),
            ("missing_ok_key", 0, "{}", ""),
            ("ok_false", 0, '{"ok": false, "failures": [{"check": "pck", "message": "bad"}]}', ""),
            ("ok_truthy_non_bool", 0, '{"ok": 1}', ""),
            ("ok_string_true", 0, '{"ok": "true"}', ""),
            ("nonzero_exit_with_ok_true", 1, '{"ok": true}', "verifier crashed"),
            ("nonzero_exit_with_ok_false", 1, '{"ok": false}', ""),
        ]
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            exp = self._make_fake_export(root)
            bin_dir = root / "bin"
            for label, returncode, stdout, stderr in cases:
                with self.subTest(case=label):
                    fake_proc = subprocess.CompletedProcess(
                        args=["python", "-I", "verify_export_pck.py"],
                        returncode=returncode,
                        stdout=stdout,
                        stderr=stderr,
                    )
                    with mock.patch.object(pkg.subprocess, "run", return_value=fake_proc):
                        ok, report, err_text = pkg.run_verify_export(exp, bin_dir, expected_version="1.0.0")
                    self.assertFalse(ok, f"expected fail-closed for {label}")
                    self.assertTrue(err_text.strip(), f"expected non-empty error message for {label}")
                    if label in ("empty_stdout", "whitespace_stdout", "malformed_json", "json_list", "json_null", "json_number"):
                        self.assertIsNone(report)
                    else:
                        self.assertIsInstance(report, dict)

    def test_main_never_writes_zip_when_verify_fails_closed(self) -> None:
        bad_cases = [
            ("empty_stdout", 0, "", ""),
            ("malformed_json", 0, "not json", ""),
            ("json_list", 0, "[]", ""),
            ("missing_ok_key", 0, "{}", ""),
            ("ok_false", 0, '{"ok": false, "failures": [{"check": "dll_parity", "message": "mismatch"}]}', ""),
            ("nonzero_exit", 1, '{"ok": true}', "boom"),
        ]
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            exp = self._make_fake_export(root)
            bin_dir = root / "bin"
            out_dir = root / "out"
            for label, returncode, stdout, stderr in bad_cases:
                with self.subTest(case=label):
                    fake_proc = subprocess.CompletedProcess(
                        args=["python", "-I", "verify_export_pck.py"],
                        returncode=returncode,
                        stdout=stdout,
                        stderr=stderr,
                    )
                    err_buf = io.StringIO()
                    with (
                        mock.patch.object(pkg.subprocess, "run", return_value=fake_proc),
                        mock.patch.object(pkg, "write_retail_zip") as mock_write_zip,
                        contextlib.redirect_stderr(err_buf),
                    ):
                        rc = pkg.main(
                            [
                                "--package-only",
                                "--export-dir",
                                str(exp),
                                "--bin-dir",
                                str(bin_dir),
                                "--output-dir",
                                str(out_dir),
                                "--version",
                                "1.0.0",
                            ]
                        )
                    self.assertEqual(rc, 1, f"expected rc=1 for {label}: {err_buf.getvalue()}")
                    mock_write_zip.assert_not_called()
                    self.assertFalse(out_dir.exists(), f"output dir should not be created on failure ({label})")

    def test_main_succeeds_and_writes_zip_when_verify_returns_ok_true(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = pathlib.Path(td)
            exp = self._make_fake_export(root)
            bin_dir = root / "bin"
            out_dir = root / "out"
            fake_proc = subprocess.CompletedProcess(
                args=["python", "-I", "verify_export_pck.py"],
                returncode=0,
                stdout=json.dumps({"ok": True, "failures": []}),
                stderr="",
            )
            out_buf = io.StringIO()
            with (
                mock.patch.object(pkg.subprocess, "run", return_value=fake_proc),
                contextlib.redirect_stdout(out_buf),
            ):
                rc = pkg.main(
                    [
                        "--package-only",
                        "--export-dir",
                        str(exp),
                        "--bin-dir",
                        str(bin_dir),
                        "--output-dir",
                        str(out_dir),
                        "--version",
                        "1.0.0",
                    ]
                )
            self.assertEqual(rc, 0, out_buf.getvalue())
            self.assertTrue((out_dir / "TenThousandDaos-1.0.0-windows-x86_64.zip").is_file())
            self.assertTrue((out_dir / "TenThousandDaos-1.0.0-windows-x86_64.zip.sha256").is_file())


if __name__ == "__main__":
    unittest.main()
