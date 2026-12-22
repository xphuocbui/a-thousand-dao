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
from unittest import mock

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
        self.fake_appdata = self.base / "appdata"
        self.fake_localappdata = self.base / "localappdata"
        self.fake_home = self.base / "home"
        self.fake_xdg = self.base / "xdg_data"
        self._env_patch = mock.patch.dict(
            os.environ,
            {
                "APPDATA": str(self.fake_appdata),
                "LOCALAPPDATA": str(self.fake_localappdata),
                "HOME": str(self.fake_home),
                "XDG_DATA_HOME": str(self.fake_xdg),
            },
        )
        self._env_patch.start()
        self.main_repo = self.base / "main-repo"
        self.worktree = self.base / "wt-feature-alpha"
        self._populate_main(self.main_repo)
        self._populate_worktree(self.worktree)

    def tearDown(self) -> None:
        # Ensure any junction in the temp worktree is safely unlinked before TemporaryDirectory cleanup.
        imported = self.worktree / ".godot" / "imported"
        if sw.is_junction_or_symlink(imported):
            sw.remove_dir_link_safely(imported)
        self._env_patch.stop()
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

        # Native shared libraries are copied independently (NEVER hardlinked); static .a archives are skipped.
        wt_dll = self.worktree / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        main_dll = self.main_repo / "bin" / "windows" / wt_dll.name
        self.assertTrue(wt_dll.is_file())
        self.assertEqual(wt_dll.read_bytes(), b"FAKE_WIN_DLL_1")
        self.assertFalse(os.path.samefile(wt_dll, main_dll))
        self.assertFalse((self.worktree / "bin" / "windows" / "libfight_core.a").exists())

        # override.cfg matches exact Godot custom user dir format with collision-resistant slug.
        expected_slug = sw.worktree_slug(self.worktree)
        self.assertRegex(expected_slug, r"^wt-feature-alpha-[0-9a-f]{6}$")
        expected_override = (
            "[application]\n"
            "\n"
            "config/use_custom_user_dir=true\n"
            f'config/custom_user_dir_name="Ten Thousand Daos/worktrees/{expected_slug}"\n'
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
        expected_slug = sw.worktree_slug(self.worktree)
        self.assertIn(
            f'config/custom_user_dir_name="Ten Thousand Daos/worktrees/{expected_slug}"',
            (self.worktree / "override.cfg").read_text(encoding="utf-8"),
        )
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
        expected_slug = sw.worktree_slug(self.worktree)
        win_env = sw.isolated_editor_env(
            self.worktree,
            base_env={
                "APPDATA": r"C:\Users\dev\AppData\Roaming",
                "LOCALAPPDATA": r"C:\Users\dev\AppData\Local",
            },
            platform="win32",
        )
        self.assertEqual(set(win_env.keys()), {"APPDATA", "LOCALAPPDATA"})
        self.assertIn(expected_slug, win_env["APPDATA"])
        self.assertIn(expected_slug, win_env["LOCALAPPDATA"])

        linux_env = sw.isolated_editor_env(
            self.worktree, base_env={"XDG_DATA_HOME": "/home/dev/.local/share"}, platform="linux"
        )
        self.assertEqual(set(linux_env.keys()), {"HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"})
        self.assertIn(expected_slug, linux_env["XDG_DATA_HOME"])
        self.assertIn(expected_slug, linux_env["HOME"])

        mac_env = sw.isolated_editor_env(
            self.worktree, base_env={"HOME": "/Users/dev"}, platform="darwin"
        )
        self.assertEqual(set(mac_env.keys()), {"HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME"})
        self.assertIn(expected_slug, mac_env["HOME"])

        code, out, _ = _run_cli(["--root", str(self.worktree), "--env", "--json"])
        self.assertEqual(code, 0)
        data = json.loads(out)
        self.assertEqual(data["slug"], expected_slug)
        self.assertTrue(len(data["env"]) >= 2)

        code_sh_json, out_sh_json, _ = _run_cli(["--root", str(self.worktree), "--env", "--shell=json"])
        self.assertEqual(code_sh_json, 0)
        self.assertEqual(json.loads(out_sh_json)["slug"], expected_slug)

        code_ps, out_ps, _ = _run_cli(["--root", str(self.worktree), "--env", "--shell=powershell"])
        self.assertEqual(code_ps, 0)
        self.assertIn("$env:", out_ps)
        for line in out_ps.strip().splitlines():
            self.assertRegex(line, r"^\$env:[A-Z_]+ = '.*'$")

        code_bash, out_bash, _ = _run_cli(["--root", str(self.worktree), "--env", "--shell=bash"])
        self.assertEqual(code_bash, 0)
        for line in out_bash.strip().splitlines():
            self.assertRegex(line, r"^export [A-Z_]+='.*'$")

    def test_modifying_worktree_dll_never_mutates_main_and_legacy_hardlink_is_replaced(self) -> None:
        code_setup, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_setup, 0)

        main_dll = self.main_repo / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        wt_dll = self.worktree / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        self.assertFalse(os.path.samefile(wt_dll, main_dll))

        # Mutate the worktree DLL in-place and prove main's DLL is untouched.
        wt_dll.write_bytes(b"MUTATED_IN_WORKTREE")
        self.assertEqual(main_dll.read_bytes(), b"FAKE_WIN_DLL_1")

        # Simulate an older hardlinked worktree DLL: --check must flag conflict, setup replaces safely.
        wt_dll.unlink()
        os.link(main_dll, wt_dll)
        self.assertTrue(os.path.samefile(wt_dll, main_dll))

        code_chk, out_chk, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_chk, 1)
        by_path = {r["path"]: r["status"] for r in json.loads(out_chk)["results"]}
        self.assertEqual(by_path["bin/windows/fight_core.windows.template_debug.x86_64.dll"], "conflict")

        code_fix, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_fix, 0)
        self.assertFalse(os.path.samefile(wt_dll, main_dll))
        self.assertEqual(main_dll.read_bytes(), b"FAKE_WIN_DLL_1")
        self.assertEqual(wt_dll.read_bytes(), b"FAKE_WIN_DLL_1")

    def test_worktree_slug_disambiguates_identical_basenames(self) -> None:
        wt_a = self.base / "parent-a" / "same-name"
        wt_b = self.base / "parent-b" / "same-name"
        wt_a.mkdir(parents=True)
        wt_b.mkdir(parents=True)
        slug_a = sw.worktree_slug(wt_a)
        slug_b = sw.worktree_slug(wt_b)
        self.assertRegex(slug_a, r"^same-name-[0-9a-f]{6}$")
        self.assertRegex(slug_b, r"^same-name-[0-9a-f]{6}$")
        self.assertNotEqual(slug_a, slug_b)
        self.assertEqual(slug_a, sw.worktree_slug(wt_a))

    def test_clean_preserves_newer_local_binary_unless_force(self) -> None:
        code_setup, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_setup, 0)

        main_dll = self.main_repo / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        wt_dll = self.worktree / "bin" / "windows" / "fight_core.windows.template_debug.x86_64.dll"
        other_wt_dll = self.worktree / "bin" / "windows" / "world_core.windows.template_debug.x86_64.dll"

        wt_dll.write_bytes(b"LOCAL_REBUILD_DLL")
        newer_mtime = main_dll.stat().st_mtime + 10.0
        os.utime(wt_dll, (newer_mtime, newer_mtime))

        code_clean, out_clean, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--clean", "--json"]
        )
        self.assertEqual(code_clean, 0)
        by_path = {r["path"]: r["status"] for r in json.loads(out_clean)["results"]}
        self.assertEqual(by_path["bin/windows/fight_core.windows.template_debug.x86_64.dll"], "skipped")
        self.assertEqual(by_path["bin/windows/world_core.windows.template_debug.x86_64.dll"], "removed")
        self.assertTrue(wt_dll.is_file())
        self.assertEqual(wt_dll.read_bytes(), b"LOCAL_REBUILD_DLL")
        self.assertFalse(other_wt_dll.exists())

        code_force_clean, out_force, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--clean", "--force", "--json"]
        )
        self.assertEqual(code_force_clean, 0)
        by_path_force = {r["path"]: r["status"] for r in json.loads(out_force)["results"]}
        self.assertEqual(by_path_force["bin/windows/fight_core.windows.template_debug.x86_64.dll"], "removed")
        self.assertFalse(wt_dll.exists())

    def test_extension_list_missing_and_metadata_freshness(self) -> None:
        # Remove main's extension_list.cfg before setup: --check MUST fail (not silently skip).
        main_ext = self.main_repo / ".godot" / "extension_list.cfg"
        saved_ext = main_ext.read_text(encoding="utf-8")
        main_ext.unlink()

        code_setup, out_setup, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--json"]
        )
        self.assertEqual(code_setup, 0)
        setup_by_path = {r["path"]: r["status"] for r in json.loads(out_setup)["results"]}
        self.assertEqual(setup_by_path[".godot/extension_list.cfg"], "warning")

        code_chk, out_chk, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_chk, 1)
        chk_by_path = {r["path"]: r["status"] for r in json.loads(out_chk)["results"]}
        self.assertEqual(chk_by_path[".godot/extension_list.cfg"], "missing")

        # Restore main's extension_list.cfg, setup cleanly, then make main's uid_cache.bin newer -> stale detected.
        main_ext.write_text(saved_ext, encoding="utf-8")
        self.assertEqual(
            _run_cli(["--root", str(self.worktree), "--main-repo", str(self.main_repo)])[0], 0
        )
        main_uid = self.main_repo / ".godot" / "uid_cache.bin"
        wt_uid = self.worktree / ".godot" / "uid_cache.bin"
        main_uid.write_bytes(b"\x01\x02UIDCACHE_V2")
        newer = wt_uid.stat().st_mtime + 10.0
        os.utime(main_uid, (newer, newer))

        code_stale, out_stale, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo), "--check", "--json"]
        )
        self.assertEqual(code_stale, 1)
        stale_by_path = {r["path"]: r["status"] for r in json.loads(out_stale)["results"]}
        self.assertEqual(stale_by_path[".godot/uid_cache.bin"], "outdated")

        code_refresh, _, _ = _run_cli(
            ["--root", str(self.worktree), "--main-repo", str(self.main_repo)]
        )
        self.assertEqual(code_refresh, 0)
        self.assertEqual(wt_uid.read_bytes(), b"\x01\x02UIDCACHE_V2")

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

    def _populate_main_userdata(self) -> pathlib.Path:
        main_ud = self.base / "main_userdata"
        (main_ud / "saves").mkdir(parents=True)
        (main_ud / "world_cache_42.json").write_text('{"seed": 42, "v": 1}\n', encoding="utf-8")
        (main_ud / "world_cache_99.json").write_text('{"seed": 99, "v": 1}\n', encoding="utf-8")
        (main_ud / "saves" / "slot1.json").write_text('{"player": "secret_save"}\n', encoding="utf-8")
        (main_ud / "saves" / "world_cache_nested.json").write_text('{"nested": true}\n', encoding="utf-8")
        (main_ud / "settings.cfg").write_text("[audio]\nvolume=0.8\n", encoding="utf-8")
        (main_ud / "screenshot_01.png").write_bytes(b"\x89PNGFAKE")
        return main_ud

    def test_world_cache_seeded_independently_and_never_copies_saves_or_screenshots(self) -> None:
        main_ud = self._populate_main_userdata()
        wt_ud = sw.isolated_user_data_dir(self.worktree)

        code, out, err = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(main_ud),
                "--json",
            ]
        )
        self.assertEqual(code, 0, msg=err)
        payload = json.loads(out)
        self.assertTrue(payload["ok"])

        # Top-level world_cache_*.json files are copied independently into worktree user://.
        wt_c42 = wt_ud / "world_cache_42.json"
        wt_c99 = wt_ud / "world_cache_99.json"
        main_c42 = main_ud / "world_cache_42.json"
        self.assertTrue(wt_c42.is_file())
        self.assertTrue(wt_c99.is_file())
        self.assertFalse(sw.is_junction_or_symlink(wt_c42))
        self.assertFalse(os.path.samefile(wt_c42, main_c42))
        self.assertEqual(wt_c42.read_text(encoding="utf-8"), '{"seed": 42, "v": 1}\n')

        # Non-cache files (saves, settings, screenshots, nested caches) MUST NEVER be copied.
        self.assertFalse((wt_ud / "saves").exists())
        self.assertFalse((wt_ud / "saves" / "slot1.json").exists())
        self.assertFalse((wt_ud / "saves" / "world_cache_nested.json").exists())
        self.assertFalse((wt_ud / "settings.cfg").exists())
        self.assertFalse((wt_ud / "screenshot_01.png").exists())

        # Re-running is idempotent when size+mtime match.
        code_idem, out_idem, _ = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(main_ud),
                "--json",
            ]
        )
        self.assertEqual(code_idem, 0)
        wc_results = [r for r in json.loads(out_idem)["results"] if r["category"] == "world_cache"]
        self.assertEqual({r["status"] for r in wc_results}, {"ok"})

        # Modifying the worktree's copy NEVER mutates main's user:// file.
        wt_c42.write_text('{"seed": 42, "v": "worktree_edit"}\n', encoding="utf-8")
        newer_mtime = main_c42.stat().st_mtime + 10.0
        os.utime(wt_c42, (newer_mtime, newer_mtime))
        self.assertEqual(main_c42.read_text(encoding="utf-8"), '{"seed": 42, "v": 1}\n')

        # Re-running without --force preserves the newer local cache; --force overwrites it.
        self.assertEqual(
            _run_cli(
                [
                    "--root",
                    str(self.worktree),
                    "--main-repo",
                    str(self.main_repo),
                    "--main-userdata-dir",
                    str(main_ud),
                ]
            )[0],
            0,
        )
        self.assertEqual(wt_c42.read_text(encoding="utf-8"), '{"seed": 42, "v": "worktree_edit"}\n')

        self.assertEqual(
            _run_cli(
                [
                    "--root",
                    str(self.worktree),
                    "--main-repo",
                    str(self.main_repo),
                    "--main-userdata-dir",
                    str(main_ud),
                    "--force",
                ]
            )[0],
            0,
        )
        self.assertEqual(wt_c42.read_text(encoding="utf-8"), '{"seed": 42, "v": 1}\n')

        # --clean MUST leave main's user:// 100% untouched.
        code_clean, _, _ = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(main_ud),
                "--clean",
            ]
        )
        self.assertEqual(code_clean, 0)
        self.assertEqual(main_c42.read_text(encoding="utf-8"), '{"seed": 42, "v": 1}\n')
        self.assertEqual((main_ud / "saves" / "slot1.json").read_text(encoding="utf-8"), '{"player": "secret_save"}\n')
        self.assertEqual((main_ud / "screenshot_01.png").read_bytes(), b"\x89PNGFAKE")

    def test_no_world_cache_skips_seeding_cleanly(self) -> None:
        main_ud = self._populate_main_userdata()
        wt_ud = sw.isolated_user_data_dir(self.worktree)

        code, out, err = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(main_ud),
                "--no-world-cache",
                "--json",
            ]
        )
        self.assertEqual(code, 0, msg=err)
        payload = json.loads(out)
        self.assertTrue(payload["ok"])
        wc_results = [r for r in payload["results"] if r["category"] == "world_cache"]
        self.assertEqual(len(wc_results), 1)
        self.assertEqual(wc_results[0]["status"], "skipped")
        self.assertFalse(wt_ud.exists())

    def test_world_cache_check_mode_is_informational_and_platform_paths(self) -> None:
        # 1. Verify default main_user_data_dir paths on all 3 platforms.
        win_main = sw.main_user_data_dir(base_env={"APPDATA": r"C:\Users\dev\AppData\Roaming"}, platform="win32")
        self.assertEqual(win_main.parts[-3:], ("Godot", "app_userdata", "Ten Thousand Daos"))
        linux_main = sw.main_user_data_dir(base_env={"XDG_DATA_HOME": "/home/dev/.local/share"}, platform="linux")
        self.assertEqual(linux_main.parts[-3:], ("godot", "app_userdata", "Ten Thousand Daos"))
        mac_main = sw.main_user_data_dir(base_env={"HOME": "/Users/dev"}, platform="darwin")
        self.assertEqual(
            mac_main.parts[-5:],
            ("Library", "Application Support", "Godot", "app_userdata", "Ten Thousand Daos"),
        )

        # 2. First set up worktree with no world caches in main: --check MUST pass with world_cache ok.
        empty_ud = self.base / "empty_main_userdata"
        empty_ud.mkdir()
        self.assertEqual(
            _run_cli(
                [
                    "--root",
                    str(self.worktree),
                    "--main-repo",
                    str(self.main_repo),
                    "--main-userdata-dir",
                    str(empty_ud),
                ]
            )[0],
            0,
        )
        code_empty, out_empty, _ = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(empty_ud),
                "--check",
                "--json",
            ]
        )
        self.assertEqual(code_empty, 0)
        wc_empty = [r for r in json.loads(out_empty)["results"] if r["category"] == "world_cache"]
        self.assertEqual(wc_empty[0]["status"], "ok")

        # 3. Now point --check at a main userdata dir that HAS unseeded caches: informational warning, still exit 0!
        main_ud = self._populate_main_userdata()
        code_warn, out_warn, _ = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(main_ud),
                "--check",
                "--json",
            ]
        )
        self.assertEqual(code_warn, 0)
        p_warn = json.loads(out_warn)
        self.assertTrue(p_warn["ok"])
        wc_warn = [r for r in p_warn["results"] if r["category"] == "world_cache"]
        self.assertEqual(len(wc_warn), 2)
        self.assertEqual({r["status"] for r in wc_warn}, {"warning"})

    def test_max_world_caches_seeds_newest_first(self) -> None:
        main_ud = self.base / "many_caches_userdata"
        main_ud.mkdir()
        base_mtime = 1_700_000_000.0
        for idx in range(6):
            f = main_ud / f"world_cache_{idx}.json"
            f.write_text(f'{{"idx": {idx}}}\n', encoding="utf-8")
            os.utime(f, (base_mtime + idx * 100.0, base_mtime + idx * 100.0))

        wt_ud = sw.isolated_user_data_dir(self.worktree)
        code, out, _ = _run_cli(
            [
                "--root",
                str(self.worktree),
                "--main-repo",
                str(self.main_repo),
                "--main-userdata-dir",
                str(main_ud),
                "--max-world-caches",
                "2",
                "--json",
            ]
        )
        self.assertEqual(code, 0)
        seeded = sorted(p.name for p in wt_ud.glob("world_cache_*.json"))
        self.assertEqual(seeded, ["world_cache_4.json", "world_cache_5.json"])
        skipped = [r for r in json.loads(out)["results"] if r["category"] == "world_cache" and r["status"] == "skipped"]
        self.assertEqual(len(skipped), 1)
        self.assertIn("4 older cache(s)", skipped[0]["detail"])


if __name__ == "__main__":
    unittest.main()
