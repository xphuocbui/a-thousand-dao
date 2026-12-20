#!/usr/bin/env python3
"""Unit and live headless integration tests for tools/qa/capture.py and capture_screen.gd.

Run:
    python -I -m unittest discover -s tests/unit/tools -p test_capture_cli.py -v
"""

from __future__ import annotations

import importlib.util
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import unittest

REPO_ROOT = pathlib.Path(__file__).resolve().parents[3]
CAPTURE_PY = REPO_ROOT / "tools" / "qa" / "capture.py"
CAPTURE_GD = REPO_ROOT / "tools" / "qa" / "capture_screen.gd"
MAP_SCREEN_GD = REPO_ROOT / "src" / "ui" / "greybox" / "map_screen.gd"
RUN_LOG_PY = REPO_ROOT / "tools" / "qa" / "run_log.py"
BALANCED_RUNNER_PY = REPO_ROOT / "tools" / "run-tests-balanced.py"


def _load_mod(name: str, path: pathlib.Path):
    existing = sys.modules.get(name)
    if existing is not None:
        return existing
    spec = importlib.util.spec_from_file_location(name, path)
    assert spec is not None and spec.loader is not None
    mod = importlib.util.module_from_spec(spec)
    sys.modules[name] = mod
    spec.loader.exec_module(mod)
    return mod


cap = _load_mod("test_qa_capture_mod", CAPTURE_PY)
rl = _load_mod("test_qa_run_log_mod", RUN_LOG_PY)
runner = _load_mod("test_run_tests_balanced_mod", BALANCED_RUNNER_PY)


def _godot_available() -> bool:
    exe = cap.resolve_godot_console(None, repo_root=REPO_ROOT)
    return pathlib.Path(exe).is_file()


class CaptureCliUnitTest(unittest.TestCase):
    def test_normalize_resolution_shorthands(self) -> None:
        self.assertEqual(cap.normalize_resolution("720"), "1280x720")
        self.assertEqual(cap.normalize_resolution("720p"), "1280x720")
        self.assertEqual(cap.normalize_resolution("1080"), "1920x1080")
        self.assertEqual(cap.normalize_resolution("1080P"), "1920x1080")
        self.assertEqual(cap.normalize_resolution("1440p"), "2560x1440")
        self.assertEqual(cap.normalize_resolution("1280x720"), "1280x720")

    def test_resolve_godot_console_delegates_to_balanced_runner(self) -> None:
        self.assertEqual(
            cap.resolve_godot_console(None, repo_root=REPO_ROOT),
            runner.resolve_godot_console(None),
        )
        self.assertEqual(
            cap.resolve_godot_console("C:/Custom/godot.exe", repo_root=REPO_ROOT),
            runner.resolve_godot_console("C:/Custom/godot.exe"),
        )

    def test_build_godot_command_live_windowed(self) -> None:
        cmd = cap.build_godot_command(
            "C:/Godot/godot.exe",
            repo_root=REPO_ROOT,
            targets="map,character,sect",
            res="720p",
            locale="vi",
            out="production/qa/evidence/my-shot",
            seed=19,
            wait_frames=6,
            lens="economy_trade",
            observer=True,
            animate=True,
            fail_on_audit=True,
            log_path="reports/runs/test.jsonl",
        )
        self.assertEqual(cmd[0], "C:/Godot/godot.exe")
        self.assertNotIn("--headless", cmd)
        self.assertIn("--windowed", cmd)
        res_idx = cmd.index("--resolution")
        self.assertEqual(cmd[res_idx + 1], "1280x720")
        path_idx = cmd.index("--path")
        self.assertEqual(pathlib.Path(cmd[path_idx + 1]).resolve(), REPO_ROOT.resolve())
        sep_idx = cmd.index("--")
        script_args = cmd[sep_idx + 1 :]
        self.assertIn("--targets=map,character,sect", script_args)
        self.assertIn("--res=1280x720", script_args)
        self.assertIn("--locale=vi", script_args)
        self.assertIn("--out=production/qa/evidence/my-shot", script_args)
        self.assertIn("--seed=19", script_args)
        self.assertIn("--wait-frames=6", script_args)
        self.assertIn("--lens=economy_trade", script_args)
        self.assertIn("--observer", script_args)
        self.assertIn("--animate", script_args)
        self.assertIn("--audit-layout", script_args)
        self.assertIn("--fail-on-audit", script_args)
        self.assertIn("--log=reports/runs/test.jsonl", script_args)

    def test_build_godot_command_auto_headless_for_dry_run_and_list_targets(self) -> None:
        dry_cmd = cap.build_godot_command(
            "godot",
            repo_root=REPO_ROOT,
            targets="map",
            dry_run=True,
            audit_layout=False,
        )
        self.assertIn("--headless", dry_cmd)
        self.assertNotIn("--windowed", dry_cmd)
        self.assertIn("--dry-run", dry_cmd)
        self.assertIn("--no-audit", dry_cmd)
        self.assertNotIn("--audit-layout", dry_cmd)

        list_cmd = cap.build_godot_command(
            "godot",
            repo_root=REPO_ROOT,
            list_targets=True,
        )
        self.assertIn("--headless", list_cmd)
        self.assertNotIn("--windowed", list_cmd)
        self.assertEqual(list_cmd[-2:], ["--", "--list-targets"])

    def test_build_godot_command_stay_open(self) -> None:
        cmd = cap.build_godot_command(
            "godot",
            repo_root=REPO_ROOT,
            stay_open=True,
            dry_run=True,
            res="1280x720",
        )
        self.assertIn("--headless", cmd)
        self.assertIn("--stay-open", cmd)
        self.assertIn("--dry-run", cmd)

    def test_summarize_capture_log_aggregates_audit_totals(self) -> None:
        with tempfile.TemporaryDirectory(prefix="capture_cli_sum_") as td:
            log_file = pathlib.Path(td) / "capture.jsonl"
            with rl.RunLogger("capture_screen", log_file) as log:
                log.shot(
                    "map",
                    "out/01_map.png",
                    width=1280,
                    height=720,
                    fps=60.0,
                    frame_time_ms=16.6,
                    status="pass",
                    details={
                        "audit": {
                            "clipped_labels": {"count": 0, "samples": []},
                            "offscreen_controls": {"count": 0, "samples": []},
                            "untranslated_keys": {"count": 0, "samples": []},
                            "overlapping_buttons": {"count": 0, "samples": []},
                            "blank_frame": False,
                            "finding_count": 0,
                        }
                    },
                )
                log.shot(
                    "character",
                    "out/02_character.png",
                    width=1280,
                    height=720,
                    fps=58.0,
                    frame_time_ms=17.2,
                    status="pass",
                    details={
                        "audit": {
                            "clipped_labels": {"count": 2, "samples": []},
                            "offscreen_controls": {"count": 1, "samples": []},
                            "untranslated_keys": {"count": 1, "samples": ["MISSING:foo"]},
                            "overlapping_buttons": {"count": 0, "samples": []},
                            "blank_frame": True,
                            "finding_count": 5,
                        }
                    },
                )
                log.finish("pass", exit_code=0, details={"audit_summary": "out/audit-summary.json"})

            summary = cap.summarize_capture_log(log_file, exit_code=0, repo_root=REPO_ROOT)
            self.assertTrue(summary["ok"])
            self.assertTrue(summary["log_valid"])
            self.assertEqual(len(summary["shots"]), 2)
            self.assertEqual(summary["artifacts"], ["out/01_map.png", "out/02_character.png"])
            self.assertEqual(summary["audit_summary"], "out/audit-summary.json")
            self.assertEqual(
                summary["audit_totals"],
                {
                    "shots_audited": 2,
                    "clipped_labels": 2,
                    "offscreen_controls": 1,
                    "untranslated_keys": 1,
                    "overlapping_buttons": 0,
                    "blank_frames": 1,
                    "finding_count": 5,
                },
            )

    def test_world_cache_uses_content_hashing_not_mtime(self) -> None:
        for path in (CAPTURE_GD, MAP_SCREEN_GD):
            src = path.read_text(encoding="utf-8")
            self.assertNotIn(
                "get_modified_time",
                src,
                f"{path.name} must use content hashing instead of FileAccess.get_modified_time",
            )
            self.assertIn("HashingContext.HASH_SHA256", src, f"{path.name} missing SHA-256 HashingContext")
            self.assertIn("FileAccess.get_sha256", src, f"{path.name} missing FileAccess.get_sha256")
            self.assertIn("files.sort()", src, f"{path.name} must sort data filenames before hashing")


@unittest.skipUnless(_godot_available(), "Godot 4.7.1 console executable not found")
class CaptureCliLiveHeadlessTest(unittest.TestCase):
    @unittest.skipUnless(
        os.environ.get("TTD_RUN_LIVE_GODOT_TESTS") == "1",
        "set TTD_RUN_LIVE_GODOT_TESTS=1 to run live Godot integration tests",
    )
    def test_live_list_targets_cli_json(self) -> None:
        proc = subprocess.run(
            [sys.executable, "-I", str(CAPTURE_PY), "--list-targets", "--json"],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            timeout=60.0,
        )
        self.assertEqual(proc.returncode, 0, f"stderr={proc.stderr}\nstdout={proc.stdout}")
        data = json.loads(proc.stdout)
        self.assertTrue(data["ok"])
        self.assertIn("map", data["targets"])
        self.assertIn("character", data["targets"])
        self.assertIn("sect", data["targets"])
        self.assertIn("god_mode", data["targets"])
        self.assertEqual(data["aliases"].get("world_legends"), "legends")
        self.assertIn("economy_trade", data["lenses"])

    @unittest.skipUnless(
        os.environ.get("TTD_RUN_LIVE_GODOT_TESTS") == "1",
        "set TTD_RUN_LIVE_GODOT_TESTS=1 to run live Godot integration tests",
    )
    def test_live_dry_run_cli_json_and_valid_run_log(self) -> None:
        with tempfile.TemporaryDirectory(prefix="capture_cli_dry_") as td:
            log_file = pathlib.Path(td) / "capture-dry.jsonl"
            proc = subprocess.run(
                [
                    sys.executable,
                    "-I",
                    str(CAPTURE_PY),
                    "--dry-run",
                    "--targets",
                    "map,character,sect",
                    "--res",
                    "1280x720",
                    "--locale",
                    "en",
                    "--log",
                    str(log_file),
                    "--json",
                ],
                cwd=str(REPO_ROOT),
                capture_output=True,
                text=True,
                encoding="utf-8",
                timeout=60.0,
            )
            self.assertEqual(proc.returncode, 0, f"stderr={proc.stderr}\nstdout={proc.stdout}")
            data = json.loads(proc.stdout)
            self.assertTrue(data["ok"])
            self.assertTrue(data["log_valid"])
            self.assertEqual([s["target"] for s in data["shots"]], ["map", "character", "sect"])
            self.assertTrue(all(s["path"].endswith(".png") for s in data["shots"]))
            self.assertEqual(data["artifacts"], [])
            self.assertIn("audit_totals", data)
            self.assertTrue(log_file.is_file())

            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])

    @unittest.skipUnless(
        os.environ.get("TTD_RUN_LIVE_GODOT_TESTS") == "1",
        "set TTD_RUN_LIVE_GODOT_TESTS=1 to run live Godot integration tests",
    )
    def test_live_stay_open_dry_run_ndjson_roundtrip(self) -> None:
        with tempfile.TemporaryDirectory(prefix="capture_stay_open_") as td:
            log_file = pathlib.Path(td) / "stay-open.jsonl"
            with cap.CaptureClient(
                repo_root=REPO_ROOT,
                dry_run=True,
                res="1280x720",
                locale="en",
                seed=7,
                log_path=log_file,
                boot_timeout=60.0,
                command_timeout=30.0,
            ) as client:
                self.assertEqual(client.ready_info.get("type"), "ready")
                self.assertEqual(client.ready_info.get("protocol_version"), 1)
                self.assertEqual(client.ready_info.get("seed"), 7)
                self.assertEqual(client.ready_info.get("locale"), "en")
                self.assertFalse(client.ready_info.get("observer"))
                self.assertTrue(client.ready_info.get("dry_run"))

                lt = client.list_targets()
                self.assertTrue(lt["ok"])
                self.assertIn("character", lt["targets"])
                self.assertIn("economy_trade", lt["lenses"])

                opened = client.open_target("character:combat")
                self.assertTrue(opened["ok"])
                self.assertEqual(opened["key"], "character")
                self.assertEqual(opened["sub"], "combat")

                bad_target = client.open_target("not_a_real_target")
                self.assertFalse(bad_target["ok"])
                self.assertIn("unknown target", bad_target["error"])

                loc_res = client.set_locale("vi")
                self.assertTrue(loc_res["ok"])
                self.assertEqual(loc_res["locale"], "vi")

                lens_res = client.set_lens("economy_trade")
                self.assertTrue(lens_res["ok"])
                self.assertEqual(lens_res["lens"], "economy_trade")

                adv_res = client.advance_seasons(2)
                self.assertTrue(adv_res["ok"])
                self.assertEqual(adv_res["count"], 2)
                self.assertEqual(adv_res["season_offset"], 2)

                audit_res = client.audit_layout()
                self.assertTrue(audit_res["ok"])
                self.assertEqual(audit_res["target"], "character:combat")
                audit = audit_res["audit"]
                for key in (
                    "clipped_labels",
                    "offscreen_controls",
                    "untranslated_keys",
                    "overlapping_buttons",
                    "blank_frame",
                    "finding_count",
                ):
                    self.assertIn(key, audit)
                self.assertEqual(audit["finding_count"], 0)
                self.assertFalse(audit["blank_frame"])

                shot_res = client.screenshot(path=pathlib.Path(td) / "shot.png")
                self.assertTrue(shot_res["ok"])
                self.assertEqual(shot_res["width"], 1280)
                self.assertEqual(shot_res["height"], 720)
                self.assertIn("audit", shot_res)

                unk = client.send("bogus_cmd_xyz")
                self.assertFalse(unk["ok"])
                self.assertIn("unknown_command:", unk["error"])

                bye = client.quit()
                self.assertEqual(bye.get("type"), "bye")

            val = rl.validate_log_file(log_file)
            self.assertTrue(val["ok"], val["errors"])


if __name__ == "__main__":
    unittest.main()
