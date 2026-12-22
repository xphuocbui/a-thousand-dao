#!/usr/bin/env python3
"""Unit tests for Claude + Antigravity studio hooks and dual-layer rule/doc invariants.

Covers:
  1. .claude/hooks/session-start.sh: shows latest tail entries when appended notes
     or same-day checkpoints are newer than the top CHECKPOINT block, catches
     double-open / unterminated blocks, warns on branch mismatch in tail mode,
     falls back read-only to the main checkout's active.md in linked worktrees,
     preserves up-to-date CHECKPOINT blocks, and degrades cleanly when absent.
  2. .claude/hooks/detect-gaps.sh: delegates src/ lookups to validate_code_map.lookup_dir
     (0 false warnings on the repo; catches unmapped dirs, 1-of-2 missing mapped GDDs,
     and empty design_docs with no design_exempt_reason).
  3. .claude/hooks/guard-exported-data.py & .claude/settings.json: blocks clean
     exported JSON hand-edits (including MSYS /c/..., mixed-case, and .. paths),
     warns on drifted/expensive JSONs, and silently allows non-exported files.
  4. .agents/hooks/guard_exported_data.py & .agents/hooks.json: Antigravity
     PreToolUse parity blocking clean exported JSONs (including MSYS /c/...,
     Windows mixed-case, and .. paths) and allowing drifted/non-exported files.
  5. Rule slimming/mirroring, Turn-0 GEMINI.md pointers, and coding-standards checks.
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
AG_GUARD_EXPORTED_HOOK = REPO_ROOT / ".agents" / "hooks" / "guard_exported_data.py"
SETTINGS_JSON = REPO_ROOT / ".claude" / "settings.json"
AG_HOOKS_JSON = REPO_ROOT / ".agents" / "hooks.json"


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


def _to_msys_path(path: Path) -> str:
    """Convert a Windows Path like C:\\Users\\foo to MSYS /c/Users/foo form."""
    posix = path.resolve().as_posix()
    if len(posix) >= 3 and posix[1] == ":" and posix[2] == "/":
        return f"/{posix[0].lower()}{posix[2:]}"
    return posix


def _strip_frontmatter(text: str) -> str:
    norm = text.replace("\r\n", "\n")
    m = re.match(r"---\n.*?\n---\n", norm, re.S)
    return norm[m.end() :] if m else norm


def _git(cwd: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", *args],
        cwd=str(cwd),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=20,
        check=True,
    )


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

    def test_same_day_appended_checkpoint_shows_tail_entries(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            content = "\n".join(
                [
                    "# Active Session State",
                    "<!-- CHECKPOINT -->",
                    "2026-12-19 (MORNING CHECKPOINT): morning task",
                    "<!-- /CHECKPOINT -->",
                    "",
                    "## 2026-12-19 Evening Checkpoint",
                    "- Finished evening milestone",
                    "- Next: ship P1 fixes",
                ]
            ) + "\n"
            self._make_minimal_project(root, content)
            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("Evening Checkpoint", proc.stdout)
            self.assertIn("ship P1 fixes", proc.stdout)
            self.assertNotIn("MORNING CHECKPOINT", proc.stdout)

    def test_double_open_unterminated_checkpoint_shows_latest_tail(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            content = "\n".join(
                [
                    "# Active Session State",
                    "<!-- CHECKPOINT -->",
                    "2026-12-01 (OLD CLOSED CHECKPOINT): obsolete task",
                    "<!-- /CHECKPOINT -->",
                    "",
                    "<!-- CHECKPOINT -->",
                    "2026-12-19 (UNTERMINATED NEW CHECKPOINT): critical active state",
                    "- Next: finish unterminated recovery",
                ]
            ) + "\n"
            self._make_minimal_project(root, content)
            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("not terminated", proc.stdout)
            self.assertIn("UNTERMINATED NEW CHECKPOINT", proc.stdout)
            self.assertIn("finish unterminated recovery", proc.stdout)

    def test_tail_mode_warns_on_branch_mismatch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self._make_minimal_project(root, None)
            _git(root, "init", "-b", "feature/current")
            _git(root, "config", "user.email", "test@example.com")
            _git(root, "config", "user.name", "Test")
            _git(root, "add", "project.yaml")
            _git(root, "commit", "-m", "init")

            content = "\n".join(
                [
                    "# Active Session State",
                    "<!-- CHECKPOINT -->",
                    "2026-12-01 (OLD): old work",
                    "**Branch:** `feature/current`",
                    "<!-- /CHECKPOINT -->",
                    "",
                    "## 2026-12-19 — Later work on another branch",
                    "**Branch:** `feature/other-branch`",
                    "- Updated unrelated feature",
                ]
            ) + "\n"
            self._make_minimal_project(root, content)

            proc = self._run_hook(root)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("from branch feature/other-branch; you are on feature/current", proc.stdout)
            self.assertIn("Updated unrelated feature", proc.stdout)

    def test_linked_worktree_reads_main_active_md_readonly(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            base = Path(tmp)
            main_repo = base / "main-repo"
            wt_repo = base / "linked-wt"
            main_repo.mkdir()
            self._make_minimal_project(main_repo, None)
            (main_repo / ".gitignore").write_text("production/session-state/active.md\n", encoding="utf-8")
            _git(main_repo, "init", "-b", "main")
            _git(main_repo, "config", "user.email", "test@example.com")
            _git(main_repo, "config", "user.name", "Test")
            _git(main_repo, "add", "project.yaml", ".gitignore")
            _git(main_repo, "commit", "-m", "init")
            _git(main_repo, "worktree", "add", "-b", "wt-branch", str(wt_repo))

            main_active_text = "\n".join(
                [
                    "# Active Session State",
                    "<!-- CHECKPOINT -->",
                    "2026-12-19 (MAIN CHECKPOINT): main checkout progress",
                    "**Branch:** `main`",
                    "<!-- /CHECKPOINT -->",
                ]
            ) + "\n"
            self._make_minimal_project(main_repo, main_active_text)
            main_active = main_repo / "production" / "session-state" / "active.md"
            wt_active = wt_repo / "production" / "session-state" / "active.md"
            self.assertFalse(wt_active.exists())

            proc = self._run_hook(wt_repo)
            self.assertEqual(proc.returncode, 0, proc.stderr)
            self.assertIn("ACTIVE SESSION STATE DETECTED", proc.stdout)
            self.assertIn("(read-only from main checkout)", proc.stdout)
            self.assertIn("MAIN CHECKPOINT", proc.stdout)
            self.assertIn("from branch main; you are on wt-branch", proc.stdout)
            # Must never copy to worktree or mutate main checkout's active.md
            self.assertFalse(wt_active.exists())
            self.assertEqual(main_active.read_text(encoding="utf-8"), main_active_text)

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
        self.assertNotIn("empty design_docs and no design_exempt_reason", proc.stdout)

    def test_code_map_covers_mapped_exempt_partial_missing_and_empty_unexempt(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "project.yaml").write_text(
                "engine:\n  name: Godot\nmodes:\n  workflow: standard\n",
                encoding="utf-8",
            )
            hooks_dir = root / ".claude" / "hooks"
            hooks_dir.mkdir(parents=True)
            shutil.copy2(REPO_ROOT / ".claude" / "hooks" / "yaml-helper.sh", hooks_dir / "yaml-helper.sh")

            (root / "design" / "gdd").mkdir(parents=True)
            (root / "design" / "gdd" / "game-concept.md").write_text("# Concept\n", encoding="utf-8")
            (root / "design" / "gdd" / "custom-mapped.md").write_text("# Mapped\n", encoding="utf-8")
            (root / "design" / "gdd" / "partial-present.md").write_text("# Present\n", encoding="utf-8")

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

            # 5) Mapped dir with 1 of 2 mapped design docs missing (must trigger via all())
            partial_dir = root / "src" / "gameplay" / "partial_docs"
            partial_dir.mkdir(parents=True)
            (partial_dir / "p.gd").write_text("extends RefCounted\n", encoding="utf-8")

            # 6) Mapped dir with empty design_docs and no design_exempt_reason
            empty_unexempt_dir = root / "src" / "gameplay" / "empty_unexempt"
            empty_unexempt_dir.mkdir(parents=True)
            (empty_unexempt_dir / "e.gd").write_text("extends RefCounted\n", encoding="utf-8")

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
                        "id": "empty_unexempt",
                        "name": "EmptyUnexempt",
                        "code_dirs": ["src/gameplay/empty_unexempt"],
                        "design_docs": [],
                        "test_dirs": [],
                        "key_entry_points": ["src/gameplay/empty_unexempt/e.gd"],
                        "summary": "Empty without exempt reason.",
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
                    {
                        "id": "partial_docs",
                        "name": "Partial",
                        "code_dirs": ["src/gameplay/partial_docs"],
                        "design_docs": [
                            "design/gdd/partial-present.md",
                            "design/gdd/partial-missing.md",
                        ],
                        "test_dirs": [],
                        "key_entry_points": ["src/gameplay/partial_docs/p.gd"],
                        "summary": "One of two docs missing.",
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
            self.assertIn("src/gameplay/partial_docs", proc.stdout)
            self.assertIn("design/gdd/partial-missing.md", proc.stdout)
            self.assertIn("src/gameplay/empty_unexempt", proc.stdout)
            self.assertIn("empty design_docs and no design_exempt_reason", proc.stdout)
            self.assertNotIn("missing mapped design doc(s): \n", proc.stdout)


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
        combat_abs = REPO_ROOT / "assets" / "data" / "combat_library.json"
        cases = [
            ("Edit", "assets/data/combat_library.json", REPO_ROOT),
            ("Write", str(combat_abs), REPO_ROOT),
            ("MultiEdit", "./assets/data/world_continent.json", REPO_ROOT),
            ("Edit", _to_msys_path(combat_abs), REPO_ROOT),
            ("Edit", "../../assets/data/combat_library.json", REPO_ROOT / "src" / "gameplay"),
        ]
        if os.name == "nt":
            cases.append(("Edit", "ASSETS/DATA/Combat_Library.JSON", REPO_ROOT))

        for tool_name, path_val, case_cwd in cases:
            with self.subTest(tool=tool_name, path=path_val, cwd=str(case_cwd)):
                proc = self._run_guard(
                    {
                        "tool_name": tool_name,
                        "tool_input": {"file_path": path_val},
                        "cwd": str(case_cwd),
                    },
                    cwd=case_cwd,
                )
                self.assertEqual(proc.returncode, 2, f"expected block (2), got {proc.returncode}: {proc.stdout}")
                self.assertIn("BLOCKED", proc.stderr)
                self.assertIn("--check", proc.stderr)
                if "world_continent" in path_val.lower():
                    self.assertIn("tools/design/map/export_continent.py", proc.stderr)
                else:
                    self.assertIn("tools/design/combat_sim/export_combat_library.py", proc.stderr)

    def test_drifted_exported_file_allows_with_warning(self) -> None:
        proc = self._run_guard(
            {
                "tool_name": "Edit",
                "tool_input": {"file_path": str(REPO_ROOT / "assets" / "data" / "dao_do_map.json")},
                "cwd": str(REPO_ROOT),
            }
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        data = json.loads(proc.stdout)
        hook_out = data["hookSpecificOutput"]
        self.assertEqual(hook_out["hookEventName"], "PreToolUse")
        self.assertIn("drifted", hook_out["additionalContext"])
        self.assertIn("NEVER blindly re-run", hook_out["additionalContext"])
        self.assertIn("tools/design/dao_do_rework/content/export_game.py", hook_out["additionalContext"])

    def test_ssot_retired_exporter_file_allows_without_block(self) -> None:
        dao_path = str(REPO_ROOT / "assets" / "data" / "dao.json")
        proc = self._run_guard(
            {
                "tool_name": "Edit",
                "tool_input": {"file_path": dao_path},
                "cwd": str(REPO_ROOT),
            }
        )
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertEqual(proc.stdout, "")
        self.assertEqual(proc.stderr, "")

        cli = subprocess.run(
            [
                sys.executable,
                "-I",
                str(REPO_ROOT / "tools" / "qa" / "check_exported_data.py"),
                "--guard-path",
                dao_path,
                "--json",
            ],
            cwd=str(REPO_ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
            check=False,
        )
        self.assertEqual(cli.returncode, 0, cli.stderr)
        guard_info = json.loads(cli.stdout)
        self.assertEqual(guard_info["status"], "ssot_retired_exporter")
        self.assertFalse(guard_info["blocked"])
        self.assertIn("canonical SSOT", guard_info["message"])
        self.assertIn("safe to edit directly", guard_info["message"])
        self.assertNotIn("WARNING", guard_info["message"])
        self.assertNotIn("BLOCKED", guard_info["message"])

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

    def test_settings_json_wires_guard_exported_data_directly(self) -> None:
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
        cmd = matching[0]["hooks"][0]["command"]
        self.assertNotIn("#> ; exit 0", cmd, "Python guard hook must not silently skip under PowerShell")


class TestAntigravityGuardExportedDataHook(unittest.TestCase):
    """Tests for .agents/hooks/guard_exported_data.py and .agents/hooks.json wiring."""

    def _run_ag_guard(
        self,
        payload: dict[str, object] | str,
        cwd: Path | None = None,
    ) -> subprocess.CompletedProcess[str]:
        raw = payload if isinstance(payload, str) else json.dumps(payload)
        # Antigravity invokes hooks with cwd = .agents/ (folder containing hooks.json).
        run_cwd = cwd if cwd is not None else (REPO_ROOT / ".agents")
        return subprocess.run(
            [sys.executable, "-I", str(AG_GUARD_EXPORTED_HOOK)],
            input=raw,
            cwd=str(run_cwd),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
            check=False,
        )

    def test_clean_exported_file_denied_across_path_forms(self) -> None:
        combat_abs = REPO_ROOT / "assets" / "data" / "combat_library.json"
        cases = [
            ("edit_file", "assets/data/combat_library.json", REPO_ROOT),
            ("write_file", str(combat_abs), REPO_ROOT),
            ("edit_file", _to_msys_path(combat_abs), REPO_ROOT),
            ("edit_file", "../../assets/data/combat_library.json", REPO_ROOT / "src" / "gameplay"),
        ]
        if os.name == "nt":
            cases.append(("edit_file", "ASSETS/DATA/Combat_Library.JSON", REPO_ROOT))
            cases.append(
                (
                    "write_file",
                    str(combat_abs).replace("combat_library.json", "Combat_Library.JSON"),
                    REPO_ROOT,
                )
            )

        for tool_name, path_val, agent_cwd in cases:
            with self.subTest(tool=tool_name, path=path_val, cwd=str(agent_cwd)):
                proc = self._run_ag_guard(
                    {
                        "hookEventName": "PreToolUse",
                        "cwd": str(agent_cwd),
                        "workspacePaths": [str(REPO_ROOT)],
                        "toolCall": {
                            "name": tool_name,
                            "args": {"Path": path_val},
                        },
                    }
                )
                self.assertEqual(proc.returncode, 0, proc.stderr)
                out = json.loads(proc.stdout)
                self.assertEqual(out["decision"], "deny", f"expected deny for {path_val}, got {out}")
                self.assertIn("tools/design/combat_sim/export_combat_library.py", out.get("reason", ""))

    def test_drifted_and_non_exported_files_allowed(self) -> None:
        proc_drifted = self._run_ag_guard(
            {
                "hookEventName": "PreToolUse",
                "cwd": str(REPO_ROOT),
                "toolCall": {
                    "name": "edit_file",
                    "args": {"Path": str(REPO_ROOT / "assets" / "data" / "dao_do_map.json")},
                },
            }
        )
        self.assertEqual(proc_drifted.returncode, 0, proc_drifted.stderr)
        out_drifted = json.loads(proc_drifted.stdout)
        self.assertEqual(out_drifted["decision"], "allow")
        self.assertIn("drifted", out_drifted.get("reason", ""))
        self.assertIn("tools/design/dao_do_rework/content/export_game.py", out_drifted.get("reason", ""))

        proc_ssot = self._run_ag_guard(
            {
                "hookEventName": "PreToolUse",
                "cwd": str(REPO_ROOT),
                "toolCall": {
                    "name": "edit_file",
                    "args": {"Path": str(REPO_ROOT / "assets" / "data" / "dao.json")},
                },
            }
        )
        self.assertEqual(proc_ssot.returncode, 0, proc_ssot.stderr)
        self.assertEqual(json.loads(proc_ssot.stdout), {"decision": "allow"})

        proc_plain = self._run_ag_guard(
            {
                "hookEventName": "PreToolUse",
                "cwd": str(REPO_ROOT),
                "toolCall": {
                    "name": "edit_file",
                    "args": {"Path": "src/gameplay/session/game_session.gd"},
                },
            }
        )
        self.assertEqual(proc_plain.returncode, 0, proc_plain.stderr)
        self.assertEqual(json.loads(proc_plain.stdout), {"decision": "allow"})

    def test_unrelated_tool_and_malformed_input_allow(self) -> None:
        proc_other = self._run_ag_guard(
            {
                "hookEventName": "PreToolUse",
                "cwd": str(REPO_ROOT),
                "toolCall": {
                    "name": "read_file",
                    "args": {"Path": "assets/data/combat_library.json"},
                },
            }
        )
        self.assertEqual(proc_other.returncode, 0)
        self.assertEqual(json.loads(proc_other.stdout), {"decision": "allow"})

        for raw in ("", "{not-json", "{}"):
            proc = self._run_ag_guard(raw)
            self.assertEqual(proc.returncode, 0)
            self.assertEqual(json.loads(proc.stdout)["decision"], "allow")

    def test_agents_hooks_json_wires_shell_and_exported_data_guards(self) -> None:
        hooks = json.loads(AG_HOOKS_JSON.read_text(encoding="utf-8"))
        all_pre = [
            group
            for spec in hooks.values()
            if isinstance(spec, dict)
            for group in spec.get("PreToolUse", [])
        ]
        shell_groups = [
            g
            for g in all_pre
            if g.get("matcher") == "run_command"
            and any("guard_shell.py" in h.get("command", "") for h in g.get("hooks", []))
        ]
        data_groups = [
            g
            for g in all_pre
            if set(str(g.get("matcher", "")).split("|")) >= {"edit_file", "write_file"}
            and any("guard_exported_data.py" in h.get("command", "") for h in g.get("hooks", []))
        ]
        self.assertEqual(len(shell_groups), 1)
        self.assertEqual(len(data_groups), 1)


class TestStudioLayerRuleAndDocInvariants(unittest.TestCase):
    """Verify mirrored rules, slim size caps, Turn-0 pointers, and coding-standards fixes."""

    def test_how_to_drive_rule_mirrored_slim_and_valid_frontmatter(self) -> None:
        claude_path = REPO_ROOT / ".claude" / "rules" / "how-to-drive-this-game.md"
        agents_path = REPO_ROOT / ".agents" / "rules" / "how-to-drive-this-game.md"
        claude_bytes = claude_path.read_bytes()
        agents_bytes = agents_path.read_bytes()
        self.assertLess(len(claude_bytes), 1600, f".claude rule too large: {len(claude_bytes)} bytes")
        self.assertLess(len(agents_bytes), 1600, f".agents rule too large: {len(agents_bytes)} bytes")

        claude_text = claude_bytes.decode("utf-8")
        agents_text = agents_bytes.decode("utf-8")
        self.assertIn("trigger: glob", agents_text)
        self.assertIn('globs: "**/*"', agents_text)
        body = _strip_frontmatter(claude_text)
        self.assertEqual(body, _strip_frontmatter(agents_text))
        self.assertIn("docs/how-to-drive.md", body)
        self.assertIn("tools/qa/gd_index.py", body)

    def test_on_demand_how_to_drive_doc_and_turn_zero_pointers(self) -> None:
        how_to_drive = (REPO_ROOT / "docs" / "how-to-drive.md").read_text(encoding="utf-8")
        self.assertIn("tools/qa/gd_index.py", how_to_drive)
        self.assertIn("tools/check.py", how_to_drive)
        self.assertIn("tools/qa/capture_screen.gd", how_to_drive)

        gemini_md = (REPO_ROOT / "GEMINI.md").read_text(encoding="utf-8")
        for expected in (
            "tools/check.py",
            "docs/code-map.md",
            "docs/how-to-drive.md",
            "tools/qa/gd_index.py",
            "tools/dev/setup_worktree.py",
        ):
            self.assertIn(expected, gemini_md, f"GEMINI.md missing Turn-0 pointer: {expected}")

        for rel in (
            "CLAUDE.md",
            "GEMINI.md",
            "src/CLAUDE.md",
            "src/AGENTS.md",
            "docs/how-to-drive.md",
            ".claude/rules/how-to-drive-this-game.md",
            ".agents/rules/how-to-drive-this-game.md",
        ):
            text = (REPO_ROOT / rel).read_text(encoding="utf-8")
            self.assertNotIn("171", text, f"rot-prone flag count '171' found in {rel}")
            self.assertNotIn("972", text, f"rot-prone screen count '972' found in {rel}")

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
