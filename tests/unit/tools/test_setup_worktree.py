#!/usr/bin/env python3
"""Unit tests for tools/dev/setup_worktree.py.

Run: ``python -I -m unittest discover -s tests/unit/tools -p test_setup_worktree.py -v``
"""
from __future__ import annotations

import contextlib
import importlib.util
import io
import json
import os
import pathlib
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]


def _load_module():
    spec = importlib.util.spec_from_file_location(
        "setup_worktree", REPO_ROOT / "tools" / "dev" / "setup_worktree.py"
    )
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[spec.name] = mod
    spec.loader.exec_module(mod)
    return mod


sw = _load_module()


def _run_cli(argv: list[str]) -> tuple[int, str, str]:
    stdout_buf = io.StringIO()
    stderr_buf = io.StringIO()
    with contextlib.redirect_stdout(stdout_buf), contextlib.redirect_stderr(stderr_buf):
        code = sw.main(argv)
    return code, stdout_buf.getvalue(), stderr_buf.getvalue()


class SetupWorktreeTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory(prefix="wt_setup_test_")
        self.base = pathlib.Path(self._tmp.name)
        self.main_repo = self.base / "main-repo"
        self.worktree = self.base / "wt-feature-alpha"
        self._populate_main(self.main_repo)
        self._populate_worktree(self.worktree)

    def tearDown(self) -> None:
        # Ensure any junction in the temp worktree is safely unlinked before TemporaryDirectory cleanup.
        imported = self.worktree / ".godot" / "imported"
        if sw.is_junction_or_symlink(imported):
            sw.remove_dir_link_safely(imported)
        self._tmp.cleanup()

    def _populate_main(self, root: pathlib.Path) -> None:
        (root / "bin" / "windows").mkdir(parents=True)
        (root / "bin" / "linux").mkdir(parents=True)
        (root / "bin" / "fight_core.gdextension").write_text("[configuration]\nentry_symbol=\"fc\"\n", encoding="utf-8")
        (root / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll").write_bytes(b"FAKE_WIN_DLL_1")
        (root / "bin" / "windows" / "world_core.windows.template_debug.x86_64.dll").write_bytes(b"FAKE_WIN_DLL_2")
        (root / "bin" / "linux" / "libfight_core.linux.template_debug.x86_64.so").write_bytes(b"FAKE_LINUX_SO")
        (root / "bin" / "windows" / "libfight_core.a").write_bytes(b"STATIC_ARCHIVE_IGNORED")

        (root / ".godot" / "imported").mkdir(parents=True)
        (root / ".godot" / "imported" / "sentinel.ctex").write_bytes(b"PRECIOUS_IMPORT_DATA")
        (root / ".godot" / "global_script_class_cache.cfg").write_text("list=[main_cache]\n", encoding="utf-8")
        (root / ".godot" / "extension_list.cfg").write_text("res://bin/fight_core.gdextension\n", encoding="utf-8")
        (root / ".godot" / "uid_cache.bin").write_bytes(b"\x01\x02UIDCACHE")
        (root / ".godot" / ".gdignore").write_text("\n", encoding="utf-8")

        (root / "export_presets.cfg").write_text("[preset.0]\nname=\"Main\"\n", encoding="utf-8")
        (root / "project.local.yaml").write_text("modes:\n  review_mode: full\n", encoding="utf-8")

    def _populate_worktree(self, root: pathlib.Path) -> None:
        (root / "bin").mkdir(parents=True)
        (root / "bin" / "fight_core.gdextension").write_text("[configuration]\nentry_symbol=\"wt_fc\"\n", encoding="utf-8")
        (root / ".godot").mkdir(parents=True)
        (root / ".godot" / "global_script_class_cache.cfg").write_text("list=[worktree_branch_cache]\n", encoding="utf-8")
        (root / "tools" / "build").mkdir(parents=True)
        (root / "tools" / "build" / "export_presets.template.cfg").write_text(
            "[preset.0]\nname=\"Template\"\n", encoding="utf-8"
        )

    def test_dry_run_makes_no_changes_and_check_fails_before_setup(self) -> None:
        code_check, out_check, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_check, 1)
        payload = json.loads(out_check)
        self.assertFalse(payload["ok"])
        missing_paths = {r["path"] for r in payload["results"] if r["status"] == "missing"}
        self.assertIn(".godot/imported", missing_paths)
        self.assertIn("override.cfg", missing_paths)

        code_dry, out_dry, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--dry-run", "--json"]
        )
        self.assertEqual(code_dry, 0)
        dry_payload = json.loads(out_dry)
        self.assertTrue(dry_payload["ok"])
        self.assertFalse((self.worktree / "override.cfg").exists())
        self.assertFalse(sw.path_exists_or_link(self.worktree / ".godot" / "imported"))
        self.assertFalse((self.worktree / "bin" / "windows").exists())
        self.assertFalse((self.worktree / "export_presets.cfg").exists())

    def test_setup_is_idempotent_and_preserves_tracked_files(self) -> None:
        code1, out1, err1 = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--json"]
        )
        self.assertEqual(code1, 0, msg=err1)
        p1 = json.loads(out1)
        self.assertTrue(p1["ok"])

        # Tracked files MUST NOT be overwritten or turned into links.
        class_cache = self.worktree / ".godot" / "global_script_class_cache.cfg"
        self.assertFalse(sw.is_junction_or_symlink(class_cache))
        self.assertEqual(class_cache.read_text(encoding="utf-8"), "list=[worktree_branch_cache]\n")
        self.assertEqual(
            (self.worktree / "bin" / "fight_core.gdextension").read_text(encoding="utf-8"),
            "[configuration]\nentry_symbol=\"wt_fc\"\n",
        )

        # .godot/imported must be a junction/symlink pointing to main's imported dir.
        wt_imported = self.worktree / ".godot" / "imported"
        self.assertTrue(sw.is_junction_or_symlink(wt_imported))
        self.assertTrue(sw.link_points_to(wt_imported, self.main_repo / ".godot" / "imported"))
        self.assertEqual((wt_imported / "sentinel.ctex").read_bytes(), b"PRECIOUS_IMPORT_DATA")

        # Small metadata files are independent copies, not links.
        ext_list = self.worktree / ".godot" / "extension_list.cfg"
        self.assertTrue(ext_list.is_file())
        self.assertFalse(sw.is_junction_or_symlink(ext_list))
        self.assertEqual(ext_list.read_text(encoding="utf-8"), "res://bin/fight_core.gdextension\n")
        self.assertEqual((self.worktree / ".godot" / "uid_cache.bin").read_bytes(), b"\x01\x02UIDCACHE")

        # Native shared libraries are synced; static .a archives are skipped.
        wt_dll = self.worktree / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        self.assertTrue(wt_dll.is_file())
        self.assertEqual(wt_dll.read_bytes(), b"FAKE_WIN_DLL_1")
        self.assertTrue(os.path.samefile(wt_dll, self.main_repo / "bin" / "windows" / wt_dll.name))
        self.assertFalse((self.worktree / "bin" / "windows" / "libfight_core.a").exists())

        # override.cfg matches exact Godot custom user dir format.
        expected_override = (
            "[application]\n"
            "\n"
            "config/use_custom_user_dir=true\n"
            'config/custom_user_dir_name="Ten Thousand Daos/worktrees/wt-feature-alpha"\n'
        )
        self.assertEqual((self.worktree / "override.cfg").read_text(encoding="utf-8"), expected_override)

        # Convenience files copied.
        self.assertEqual((self.worktree / "export_presets.cfg").read_text(encoding="utf-8"), "[preset.0]\nname=\"Main\"\n")
        self.assertTrue((self.worktree / "project.local.yaml").is_file())

        # Second run is completely idempotent (every synced item reports ok).
        code2, out2, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--json"]
        )
        self.assertEqual(code2, 0)
        p2 = json.loads(out2)
        self.assertTrue(p2["ok"])
        mutated = [r for r in p2["results"] if r["status"] in {"created", "updated"}]
        self.assertEqual(mutated, [])

        # --check passes with exit 0.
        code_chk, out_chk, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_chk, 0)
        self.assertTrue(json.loads(out_chk)["ok"])

    def test_clean_removes_links_without_touching_main_imported_contents(self) -> None:
        code_setup, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_setup, 0)

        code_clean, out_clean, err_clean = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--clean", "--json"]
        )
        self.assertEqual(code_clean, 0, msg=err_clean)
        self.assertTrue(json.loads(out_clean)["ok"])

        # Junction/symlink, override.cfg, copied metadata, and linked binaries are gone.
        self.assertFalse(sw.path_exists_or_link(self.worktree / ".godot" / "imported"))
        self.assertFalse((self.worktree / "override.cfg").exists())
        self.assertFalse((self.worktree / ".godot" / "extension_list.cfg").exists())
        self.assertFalse((self.worktree / ".godot" / "uid_cache.bin").exists())
        self.assertFalse((self.worktree / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll").exists())
        self.assertFalse((self.worktree / "bin" / "linux" / "libfight_core.linux.template_debug.x86_64.so").exists())

        # CRITICAL: main's .godot/imported contents and main's DLLs MUST survive intact!
        self.assertEqual(
            (self.main_repo / ".godot" / "imported" / "sentinel.ctex").read_bytes(),
            b"PRECIOUS_IMPORT_DATA",
        )
        self.assertEqual(
            (self.main_repo / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll").read_bytes(),
            b"FAKE_WIN_DLL_1",
        )

        # Tracked worktree files MUST still exist intact!
        self.assertEqual(
            (self.worktree / ".godot" / "global_script_class_cache.cfg").read_text(encoding="utf-8"),
            "list=[worktree_branch_cache]\n",
        )
        self.assertEqual(
            (self.worktree / "bin" / "fight_core.gdextension").read_text(encoding="utf-8"),
            "[configuration]\nentry_symbol=\"wt_fc\"\n",
        )

    def test_clean_never_deletes_real_imported_directory(self) -> None:
        real_dir = self.worktree / ".godot" / "imported"
        real_dir.mkdir(parents=True)
        local_file = real_dir / "local_only.ctex"
        local_file.write_bytes(b"LOCAL_DATA")

        code, out, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--clean", "--json"]
        )
        self.assertEqual(code, 0)
        self.assertTrue(local_file.exists())
        self.assertEqual(local_file.read_bytes(), b"LOCAL_DATA")
        statuses = {r["path"]: r["status"] for r in json.loads(out)["results"]}
        self.assertEqual(statuses[".godot/imported"], "skipped")

    def test_refuses_to_overwrite_main_checkout_unless_check_or_override_user_dir(self) -> None:
        code_refuse, _, err = _run_cli(
            ["--root", str(self.main_repo), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_refuse, 2)
        self.assertIn("Refusing to modify main checkout", err)

        code_check, out_check, _ = _run_cli(
            ["--root", str(self.main_repo), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_check, 0)
        self.assertTrue(json.loads(out_check)["is_main"])

        code_override, _, _ = _run_cli(
            ["--root", str(self.main_repo), "--main-repo", str(self.main_repo), "--override-user-dir"]
        )
        self.assertEqual(code_override, 0)
        self.assertTrue((self.main_repo / "override.cfg").is_file())
        # Main's .godot/imported remains a real directory, not a link.
        self.assertFalse(sw.is_junction_or_symlink(self.main_repo / ".godot" / "imported"))

    def test_force_overwrites_drifted_override_cfg_and_preserves_class_cache(self) -> None:
        (self.worktree / "override.cfg").write_text("[application]\nconfig/use_custom_user_dir=false\n", encoding="utf-8")

        code_conflict, out_conflict, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--json"]
        )
        self.assertEqual(code_conflict, 1)
        by_path = {r["path"]: r["status"] for r in json.loads(out_conflict)["results"]}
        self.assertEqual(by_path["override.cfg"], "conflict")

        code_force, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--force"]
        )
        self.assertEqual(code_force, 0)
        self.assertIn('config/custom_user_dir_name="Ten Thousand Daos/worktrees/wt-feature-alpha"', (self.worktree / "override.cfg").read_text(encoding="utf-8"))
        self.assertEqual(
            (self.worktree / ".godot" / "global_script_class_cache.cfg").read_text(encoding="utf-8"),
            "list=[worktree_branch_cache]\n",
        )

    def test_export_presets_falls_back_to_template_and_no_local_config(self) -> None:
        (self.main_repo / "export_presets.cfg").unlink()
        code, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--no-local-config"]
        )
        self.assertEqual(code, 0)
        self.assertEqual(
            (self.worktree / "export_presets.cfg").read_text(encoding="utf-8"),
            "[preset.0]\nname=\"Template\"\n",
        )
        self.assertFalse((self.worktree / "project.local.yaml").exists())

    def test_env_output_and_helper(self) -> None:
        win_env = sw.isolated_editor_env(
            self.worktree, base_env={"APPDATA": r"C:\Users\dev\AppData\Roaming"}, platform="win32"
        )
        self.assertIn("APPDATA", win_env)
        self.assertIn("wt-feature-alpha", win_env["APPDATA"])

        linux_env = sw.isolated_editor_env(
            self.worktree, base_env={"XDG_DATA_HOME": "/home/dev/.local/share"}, platform="linux"
        )
        self.assertEqual(set(linux_env.keys()), {"XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"})
        self.assertIn("wt-feature-alpha", linux_env["XDG_DATA_HOME"])

        code, out, _ = _run_cli(["--root", str(self.worktree), "--env", "--json"])
        self.assertEqual(code, 0)
        data = json.loads(out)
        self.assertEqual(data["slug"], "wt-feature-alpha")
        self.assertTrue(len(data["env"]) >= 1)

    def test_newer_local_binary_preserved_unless_force(self) -> None:
        code_setup, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_setup, 0)

        main_dll = self.main_repo / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        wt_dll = self.worktree / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        wt_dll.unlink()
        wt_dll.write_bytes(b"LOCAL_REBUILD_DLL")
        newer_mtime = main_dll.stat().st_mtime + 10.0
        os.utime(wt_dll, (newer_mtime, newer_mtime))

        code_check, out_check, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_check, 0)
        self.assertTrue(json.loads(out_check)["ok"])

        code_rerun, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_rerun, 0)
        self.assertEqual(wt_dll.read_bytes(), b"LOCAL_REBUILD_DLL")

        code_force, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--force"]
        )
        self.assertEqual(code_force, 0)
        self.assertEqual(wt_dll.read_bytes(), b"FAKE_WIN_DLL_1")


if __name__ == "__main__":
    unittest.main()
