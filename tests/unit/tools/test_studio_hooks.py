#!/usr/bin/env python3
"""Unit tests for Claude studio hooks and dual-layer rule/doc invariants.

Covers:
  1. .claude/hooks/session-start.sh: shows latest tail entries when appended notes
     are newer than the top CHECKPOINT block or when no CHECKPOINT exists, preserves
     up-to-date CHECKPOINT blocks, and degrades cleanly when active.md is missing.
  2. .claude/hooks/detect-gaps.sh: resolves src/ directories via docs/code-map.json
     (0 false warnings on the repo; catches genuinely unmapped dirs and missing docs).
  3. .claude/hooks/guard-exported-data.py & .claude/settings.json: blocks clean
     exported JSON hand-edits (exit 2), warns on drifted/expensive JSONs (exit 0 +
     PreToolUse additionalContext JSON), and silently allows non-exported files.
  4. Rule mirroring & coding-standards sanity checks across .claude/ and .agents/.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[3]
SESSION_START_HOOK = REPO_ROOT / ".claude" / "hooks" / "session-start.sh"
DETECT_GAPS_HOOK = REPO_ROOT / ".claude" / "hooks" / "detect-gaps.sh"
GUARD_EXPORTED_HOOK = REPO_ROOT / ".claude" / "hooks" / "guard-exported-data.py"
SETTINGS_JSON = REPO_ROOT / ".claude" / "settings.json"


def _find_git_bash() -> str:
    """Locate Git Bash on Windows (avoiding WSL system32/bash.exe) or bash on POSIX."""
    if os.name == "nt":
        try:
            git = subprocess.run(
                ["git", "--exec-path"],
                capture_output=True,
                text=True,
                check=False,
                timeout=10,
            )
            for parent in Path(git.stdout.strip() or ".").parents:
                cand = parent / "bin" / "bash.exe"
                if cand.is_file():
                    return str(cand)
        except OSError:
            pass
        for fallback in (
            Path(r"C:\Program Files\Git\bin\bash.exe"),
            Path(r"C:\Program Files\Git\usr\bin\bash.exe"),
        ):
            if fallback.is_file():
                return str(fallback)
    found = shutil.which("bash")
    if not found:
        raise unittest.SkipTest("bash interpreter not found")
    return found


def _strip_frontmatter(text: str) -> str:
    norm = text.replace("\r\n", "\n")
    m = re.match(r"---\n.*?\n---\n", norm, re.S)
    return norm[m.end() :] if m else norm


class TestSessionStartHook(unittest.TestCase):
    """Tests for .claude/hooks/session-start.sh checkpoint/tail extraction."""

    def _run_hook(self, cwd: Path, extra_env: dict[str, str] | None = None) -> subprocess.CompletedProcess[str]:
        bash = _find_git_bash()
        env = os.environ.copy()
        env["CLAUDE_PROJECT_DIR"] = str(cwd)
        env.pop("SESSION_STATE_FILE", None)
        if extra_env:
            env.update(extra_env)
        return subprocess.run(
            [bash, str(SESSION_START_HOOK)],
            cwd=str(cwd),
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=20,
            check=False,
        )

    def _make_minimal_project(self, root: Path, active_md: str | None) -> None:
        (root / "project.yaml").write_text("engine:\n  name: Godot\nmodes:\n  workflow: standard\n", encoding="utf-8")
        if active_md is not None:
            state_dir = root / "production" / "session-state"
            state_dir.mkdir(parents=True, exist_ok=True)
            (state_dir / "active.md").write_text(active_md, encoding="utf-8")

    def test_stale_top_checkpoint_shows_latest_tail_entries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            content = "\n".join(
                [
                    "# Active Session State",
                    "<!-- CHECKPOINT -->",
                    "2026-11-29 (STALE OLD CHECKPOINT): old task alpha",
                    "<!-- /CHECKPOINT -->",
                    "",
                    "## Notes",
                    "### 2026-12-05 — Middle entry",
                    "- Some older note",
                    "",
                    "## 2026-12-19 — Latest work",
                    "- Completed item Z",
                    "- Next: verify hook tail preview",
                ]
            ) + "\n"
            self._make_minimal_project(root, content)
            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("2026-12-19", proc.stdout)
            self.assertIn("verify hook tail preview", proc.stdout)
            self.assertNotIn("STALE OLD CHECKPOINT", proc.stdout)
            self.assertNotIn("2026-11-29", proc.stdout)

    def test_current_checkpoint_is_preserved_when_notes_are_older(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            content = "\n".join(
                [
                    "# Active Session State",
                    "<!-- CHECKPOINT -->",
                    "2026-12-19 (FRESH CHECKPOINT): continue current sprint",
                    "<!-- /CHECKPOINT -->",
                    "",
                    "## Notes",
                    "_Narrative through 2026-12-18 rotated to session-logs._",
                ]
            ) + "\n"
            self._make_minimal_project(root, content)
            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("Checkpoint:", proc.stdout)
            self.assertIn("FRESH CHECKPOINT", proc.stdout)
            self.assertNotIn("top CHECKPOINT block is older", proc.stdout)

    def test_no_checkpoint_block_reads_tail_not_head(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            lines = [f"- 2026-11-{day:02d} old line {day}" for day in range(1, 31)]
            lines += [f"- 2026-12-{day:02d} recent line {day}" for day in range(1, 20)]
            self._make_minimal_project(root, "\n".join(lines) + "\n")
            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("2026-12-19 recent line 19", proc.stdout)
            self.assertNotIn("2026-11-01 old line 1", proc.stdout)

    def test_missing_active_md_degrades_cleanly(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._make_minimal_project(root, None)
            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertNotIn("ACTIVE SESSION STATE DETECTED", proc.stdout)


class TestDetectGapsHook(unittest.TestCase):
    """Tests for .claude/hooks/detect-gaps.sh Check 4 with docs/code-map.json."""

    def _run_hook(self, cwd: Path) -> subprocess.CompletedProcess[str]:
        bash = _find_git_bash()
        env = os.environ.copy()
        env["CLAUDE_PROJECT_DIR"] = str(cwd)
        return subprocess.run(
            [bash, str(DETECT_GAPS_HOOK)],
            cwd=str(cwd),
            env=env,
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=20,
            check=False,
        )

    def test_live_repo_emits_zero_false_code_doc_gaps(self) -> None:
        proc = self._run_hook(REPO_ROOT)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertNotIn("has no design doc", proc.stdout)
        self.assertNotIn("is not mapped in docs/code-map.json", proc.stdout)
        self.assertNotIn("missing mapped design doc", proc.stdout)

    def test_code_map_covers_mapped_and_exempt_and_catches_unmapped(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            # Minimal studio config so detect-gaps resolves CODE_ROOT=src and DOC_CHECKS=true
            (root / "project.yaml").write_text(
                "engine:\n  name: Godot\nmodes:\n  workflow: standard\n",
                encoding="utf-8",
            )
            hooks_dir = root / ".claude" / "hooks"
            hooks_dir.mkdir(parents=True)
            shutil.copy2(REPO_ROOT / ".claude" / "hooks" / "yaml-helper.sh", hooks_dir / "yaml-helper.sh")

            # Existing design doc (intentionally named differently from the folder name)
            (root / "design" / "gdd").mkdir(parents=True)
            (root / "design" / "gdd" / "game-concept.md").write_text("# Concept\n", encoding="utf-8")
            (root / "design" / "gdd" / "custom-mapped.md").write_text("# Mapped\n", encoding="utf-8")

            # 1) Mapped documented gameplay dir (6 files)
            mapped_dir = root / "src" / "gameplay" / "mapped_sys"
            mapped_dir.mkdir(parents=True)
            for i in range(6):
                (mapped_dir / f"f{i}.gd").write_text("extends RefCounted\n", encoding="utf-8")

            # 2) Mapped exempt dir
            exempt_dir = root / "src" / "app"
            exempt_dir.mkdir(parents=True)
            (exempt_dir / "bootstrap.gd").write_text("extends Node\n", encoding="utf-8")

            # 3) Genuinely unmapped gameplay dir (6 files)
            unmapped_gp = root / "src" / "gameplay" / "unmapped_feature"
            unmapped_gp.mkdir(parents=True)
            for i in range(6):
                (unmapped_gp / f"u{i}.gd").write_text("extends RefCounted\n", encoding="utf-8")

            # 4) Genuinely unmapped non-gameplay src/ dir with a .gd file
            unmapped_other = root / "src" / "experimental_mod"
            unmapped_other.mkdir(parents=True)
            (unmapped_other / "exp.gd").write_text("extends RefCounted\n", encoding="utf-8")

            # 5) Mapped dir whose design doc is missing on disk
            broken_dir = root / "src" / "gameplay" / "broken_doc"
            broken_dir.mkdir(parents=True)
            (broken_dir / "b.gd").write_text("extends RefCounted\n", encoding="utf-8")

            (root / "docs").mkdir(parents=True)
            code_map = {
                "schema_version": 1,
                "systems": [
                    {
                        "id": "app",
                        "name": "App",
                        "code_dirs": ["src/app"],
                        "design_docs": [],
                        "design_exempt_reason": "Bootstrap dispatcher.",
                        "test_dirs": [],
                        "key_entry_points": ["src/app/bootstrap.gd"],
                        "summary": "Bootstrap.",
                    },
                    {
                        "id": "broken_doc",
                        "name": "Broken",
                        "code_dirs": ["src/gameplay/broken_doc"],
                        "design_docs": ["design/gdd/does-not-exist.md"],
                        "test_dirs": [],
                        "key_entry_points": ["src/gameplay/broken_doc/b.gd"],
                        "summary": "Missing doc.",
                    },
                    {
                        "id": "mapped_sys",
                        "name": "Mapped",
                        "code_dirs": ["src/gameplay/mapped_sys"],
                        "design_docs": ["design/gdd/custom-mapped.md"],
                        "test_dirs": [],
                        "key_entry_points": ["src/gameplay/mapped_sys/f0.gd"],
                        "summary": "Mapped.",
                    },
                ],
            }
            (root / "docs" / "code-map.json").write_text(json.dumps(code_map), encoding="utf-8")

            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertNotIn("src/gameplay/mapped_sys", proc.stdout)
            self.assertNotIn("src/app", proc.stdout)
            self.assertIn("src/gameplay/unmapped_feature", proc.stdout)
            self.assertIn("src/experimental_mod", proc.stdout)
            self.assertIn("src/gameplay/broken_doc", proc.stdout)


class TestGuardExportedDataHook(unittest.TestCase):
    """Tests for .claude/hooks/guard-exported-data.py and .claude/settings.json wiring."""

    def _run_guard(
        self,
        payload: dict[str, object] | str,
        cwd: Path = REPO_ROOT,
    ) -> subprocess.CompletedProcess[str]:
        raw = payload if isinstance(payload, str) else json.dumps(payload)
        env = os.environ.copy()
        env["CLAUDE_PROJECT_DIR"] = str(cwd)
        return subprocess.run(
            [sys.executable, "-I", str(GUARD_EXPORTED_HOOK)],
            input=raw,
            cwd=str(cwd),
            env=env,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
            check=False,
        )

    def test_clean_exported_file_is_blocked_with_exporter_and_check_cmd(self) -> None:
        for tool_name, path_val in (
            ("Edit", "assets/data/combat_library.json"),
            ("Write", str(REPO_ROOT / "assets" / "data" / "combat_library.json")),
            ("MultiEdit", "./assets/data/world_continent.json"),
        ):
            with self.subTest(tool=tool_name, path=path_val):
                proc = self._run_guard(
                    {
                        "tool_name": tool_name,
                        "tool_input": {"file_path": path_val},
                        "cwd": str(REPO_ROOT),
                    }
                )
                self.assertEqual(proc.returncode, 2, f"expected block (2), got {proc.returncode}: {proc.stdout}")
                self.assertIn("BLOCKED", proc.stderr)
                self.assertIn("--check", proc.stderr)
                if "combat_library" in path_val:
                    self.assertIn("tools/design/combat_sim/export_combat_library.py", proc.stderr)
                else:
                    self.assertIn("tools/design/map/export_continent.py", proc.stderr)

    def test_drifted_exported_file_allows_with_warning(self) -> None:
        proc = self._run_guard(
            {
                "tool_name": "Edit",
                "tool_input": {"file_path": str(REPO_ROOT / "assets" / "data" / "dao.json")},
                "cwd": str(REPO_ROOT),
            }
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        data = json.loads(proc.stdout)
        hook_out = data["hookSpecificOutput"]
        self.assertEqual(hook_out["hookEventName"], "PreToolUse")
        self.assertIn("drifted", hook_out["additionalContext"])
        self.assertIn("NEVER blindly re-run", hook_out["additionalContext"])
        self.assertIn("tools/design/dao/export_dao.py", hook_out["additionalContext"])

    def test_expensive_exported_file_allows_with_warning(self) -> None:
        proc = self._run_guard(
            {
                "tool_name": "Edit",
                "tool_input": {"file_path": "assets/data/combat_rankings.json"},
                "cwd": str(REPO_ROOT),
            }
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        data = json.loads(proc.stdout)
        self.assertEqual(data["hookSpecificOutput"]["hookEventName"], "PreToolUse")
        self.assertIn("expensive", data["hookSpecificOutput"]["additionalContext"])

    def test_non_exported_file_allows_silently(self) -> None:
        for path_val in (
            "src/gameplay/session/game_session.gd",
            "assets/data/non_exported_example.json",
        ):
            with self.subTest(path=path_val):
                proc = self._run_guard(
                    {
                        "tool_name": "Edit",
                        "tool_input": {"file_path": path_val},
                        "cwd": str(REPO_ROOT),
                    }
                )
                self.assertEqual(proc.returncode, 0)
                self.assertEqual(proc.stdout, "")
                self.assertEqual(proc.stderr, "")

    def test_malformed_or_empty_stdin_fails_open(self) -> None:
        for raw in ("", "{not-json", "{}"):
            proc = self._run_guard(raw)
            self.assertEqual(proc.returncode, 0)

    def test_settings_json_wires_guard_exported_data_for_edit_write_multiedit(self) -> None:
        settings = json.loads(SETTINGS_JSON.read_text(encoding="utf-8"))
        pre = settings["hooks"]["PreToolUse"]
        matching = [
            entry
            for entry in pre
            if any("guard-exported-data.py" in h.get("command", "") for h in entry.get("hooks", []))
        ]
        self.assertEqual(len(matching), 1, "expected exactly one PreToolUse entry wiring guard-exported-data.py")
        matcher_tokens = set(matching[0]["matcher"].split("|"))
        self.assertTrue({"Edit", "Write", "MultiEdit"}.issubset(matcher_tokens))


class TestStudioLayerRuleAndDocInvariants(unittest.TestCase):
    """Verify mirrored rules and coding-standards fixes across .claude/ and .agents/."""

    def test_how_to_drive_rule_mirrored_with_valid_frontmatter(self) -> None:
        claude_text = (REPO_ROOT / ".claude" / "rules" / "how-to-drive-this-game.md").read_text(encoding="utf-8")
        agents_text = (REPO_ROOT / ".agents" / "rules" / "how-to-drive-this-game.md").read_text(encoding="utf-8")
        self.assertIn("trigger: glob", agents_text)
        self.assertIn('globs: "**/*"', agents_text)
        self.assertEqual(_strip_frontmatter(claude_text), _strip_frontmatter(agents_text))

    def test_subagent_routing_rule_mirrored_and_provider_scoped(self) -> None:
        claude_text = (REPO_ROOT / ".claude" / "rules" / "subagent-routing.md").read_text(encoding="utf-8")
        agents_text = (REPO_ROOT / ".agents" / "rules" / "subagent-routing.md").read_text(encoding="utf-8")
        body = _strip_frontmatter(claude_text)
        self.assertEqual(body, _strip_frontmatter(agents_text))
        self.assertIn("claude-opus-5-5", body)
        self.assertIn("gemini-4-neon", body)
        self.assertIn("gemini-4-hydrogen", body)

    def test_coding_standards_uses_balanced_runner_not_raw_gdunit(self) -> None:
        for rel in (".claude/docs/coding-standards.md", ".agents/docs/coding-standards.md"):
            text = (REPO_ROOT / rel).read_text(encoding="utf-8")
            self.assertIn("python -I tools/run-tests-balanced.py", text)
            self.assertNotIn("--remote-debug tcp://127.0.0.1:0 res://addons/gdUnit4/bin/GdUnitCmdTool.gd", text)


if __name__ == "__main__":
    unittest.main()
