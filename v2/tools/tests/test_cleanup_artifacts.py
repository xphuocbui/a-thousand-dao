"""Unit tests for ``v2/tools/dev/cleanup_artifacts.py`` (isolated temp repos only)."""
from __future__ import annotations

import contextlib
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest

DEV_TOOLS_DIR = Path(__file__).resolve().parents[1] / "dev"
if str(DEV_TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(DEV_TOOLS_DIR))

import cleanup_artifacts as ca  # noqa: E402


def _git(cwd: Path, *args: str) -> str:
    res = subprocess.run(
        ["git", "-C", str(cwd), *args], capture_output=True, text=True, check=True
    )
    return res.stdout.strip()


def _init_temp_repo(root: Path) -> Path:
    repo = root / "my-game"
    repo.mkdir(parents=True)
    _git(repo, "init", "-b", "main-rust")
    _git(repo, "config", "user.email", "test@example.com")
    _git(repo, "config", "user.name", "Test User")
    (repo / "README.md").write_text("base\n", encoding="utf-8", newline="\n")
    _git(repo, "add", "README.md")
    _git(repo, "commit", "-m", "chore: init")
    return repo


class CleanupWorktreeTests(unittest.TestCase):
    def test_worktree_classification_and_apply_safety(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_clean_wt_") as tmp:
            tmp_path = Path(tmp)
            repo = _init_temp_repo(tmp_path)
            wt_base = tmp_path / "wt"
            wt_base.mkdir()

            wt_feat = wt_base / "t3-feat-protected"
            wt_oracle = wt_base / "my-game-oracle"
            wt_kept = wt_base / "t3-keep-me"
            wt_clean_zero = wt_base / "t3-aborted-clean"
            wt_dirty_zero = wt_base / "t3-aborted-dirty"
            wt_unmerged = wt_base / "t3-unmerged-work"
            wt_unmerged_dirty = wt_base / "t3-unmerged-dirty"

            _git(repo, "worktree", "add", "-b", "feat/living-fighters", str(wt_feat))
            _git(repo, "worktree", "add", "-b", "t3/oracle", str(wt_oracle))
            _git(repo, "worktree", "add", "-b", "t3/keep-branch", str(wt_kept))
            _git(repo, "worktree", "add", "-b", "t3/aborted-clean", str(wt_clean_zero))
            _git(repo, "worktree", "add", "-b", "t3/aborted-dirty", str(wt_dirty_zero))
            _git(repo, "worktree", "add", "-b", "t3/unmerged", str(wt_unmerged))
            _git(repo, "worktree", "add", "-b", "t3/unmerged-dirty", str(wt_unmerged_dirty))

            # Dirty zero-commit worktree
            (wt_dirty_zero / "scratch.txt").write_text("wip\n", encoding="utf-8")

            # Unmerged clean worktree (1 commit ahead)
            (wt_unmerged / "feature.txt").write_text("new\n", encoding="utf-8")
            _git(wt_unmerged, "add", "feature.txt")
            _git(wt_unmerged, "commit", "-m", "feat: unmerged")

            # Unmerged dirty worktree (1 commit ahead + dirty)
            (wt_unmerged_dirty / "feature2.txt").write_text("new2\n", encoding="utf-8")
            _git(wt_unmerged_dirty, "add", "feature2.txt")
            _git(wt_unmerged_dirty, "commit", "-m", "feat: unmerged 2")
            (wt_unmerged_dirty / "untracked.txt").write_text("dirty\n", encoding="utf-8")

            # 1) Dry-run removes nothing
            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = ca.main(
                    [
                        "--dry-run",
                        "--repo-root",
                        str(repo),
                        "--t3-worktrees-dir",
                        str(wt_base),
                        "--swarm-worktrees-root",
                        str(tmp_path / "no-swarm"),
                        "--keep-worktrees",
                        "t3-keep-me",
                    ]
                )
            self.assertEqual(rc, 0)
            self.assertIn("DRY-RUN", buf.getvalue())
            for p in (wt_feat, wt_oracle, wt_kept, wt_clean_zero, wt_dirty_zero, wt_unmerged, wt_unmerged_dirty):
                self.assertTrue(p.exists(), f"dry-run must not delete {p.name}")

            # 2) Apply without --force-aborted removes ONLY t3-aborted-clean
            with contextlib.redirect_stdout(io.StringIO()):
                rc = ca.main(
                    [
                        "--apply",
                        "--repo-root",
                        str(repo),
                        "--t3-worktrees-dir",
                        str(wt_base),
                        "--swarm-worktrees-root",
                        str(tmp_path / "no-swarm"),
                        "--keep-worktrees",
                        "t3-keep-me",
                    ]
                )
            self.assertEqual(rc, 0)
            self.assertFalse(wt_clean_zero.exists())
            for p in (wt_feat, wt_oracle, wt_kept, wt_dirty_zero, wt_unmerged, wt_unmerged_dirty):
                self.assertTrue(p.exists(), f"must preserve {p.name}")

            # 3) Apply WITH --force-aborted removes dirty ahead=0, STILL preserves unmerged+dirty
            with contextlib.redirect_stdout(io.StringIO()):
                rc = ca.main(
                    [
                        "--apply",
                        "--force-aborted",
                        "--repo-root",
                        str(repo),
                        "--t3-worktrees-dir",
                        str(wt_base),
                        "--swarm-worktrees-root",
                        str(tmp_path / "no-swarm"),
                        "--keep-worktrees",
                        "t3/keep-branch",
                    ]
                )
            self.assertEqual(rc, 0)
            self.assertFalse(wt_dirty_zero.exists())
            for p in (wt_feat, wt_oracle, wt_kept, wt_unmerged, wt_unmerged_dirty):
                self.assertTrue(p.exists(), f"--force-aborted must still preserve {p.name}")

    def test_missing_head_is_refused(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_clean_head_") as tmp:
            tmp_path = Path(tmp)
            repo = _init_temp_repo(tmp_path)
            wt_dir = tmp_path / "t3-empty-head"
            wt_dir.mkdir()
            info = ca.WorktreeInfo(path=wt_dir, head="", branch="t3/broken")
            dec = ca.classify_worktree(info, repo, "main-rust", set(), force_aborted=True)
            self.assertEqual(dec.action, "skip")
            self.assertIn("HEAD", dec.reason)


class CleanupSlotsAndBinsTests(unittest.TestCase):
    def test_select_and_clean_slots_allowlist_and_dead_mode(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_clean_slots_") as tmp:
            repo = Path(tmp) / "my-game"
            v2_crates = repo / "v2" / "crates"
            v2_target = repo / "v2" / "target"
            targets = repo / "v2" / ".targets"
            assets = repo / "assets"
            git_dir = repo / ".git"
            for d in (v2_crates, v2_target, targets, assets, git_dir):
                d.mkdir(parents=True)

            slot_active = targets / "slot-1"
            slot_stale = targets / "slot-2"
            slot_adhoc = targets / "slot-cl04"
            non_slot = targets / "not-a-slot"
            for d in (slot_active, slot_stale, slot_adhoc, non_slot):
                (d / "debug").mkdir(parents=True)

            now = time.time()
            old_ts = now - 48 * 3600
            lock_active = slot_active / "debug" / ".cargo-lock"
            lock_stale = slot_stale / "debug" / ".cargo-lock"
            lock_active.write_text("", encoding="utf-8")
            lock_stale.write_text("", encoding="utf-8")
            os.utime(lock_active, (now, now))
            os.utime(slot_stale, (old_ts, old_ts))
            os.utime(lock_stale, (old_ts, old_ts))

            # dead mode: selects stale canonical slot-2 + ad-hoc slot-cl04, NOT active slot-1 or non-slot
            dead, errs = ca.select_slots(targets, "dead", slot_age_hours=24.0, now=now)
            self.assertEqual(errs, [])
            self.assertEqual([p.name for p in dead], ["slot-2", "slot-cl04"])

            # traversal / non-slot names are refused
            bad_sel, bad_errs = ca.select_slots(targets, "../crates,../../.git,not-a-slot,slot-cl04", 24.0, now=now)
            self.assertEqual([p.name for p in bad_sel], ["slot-cl04"])
            self.assertEqual(len(bad_errs), 3)

            # --clean-slots all --apply removes ONLY allow-listed slot-* dirs
            with contextlib.redirect_stdout(io.StringIO()):
                rc = ca.main(
                    [
                        "--apply",
                        "--clean-slots",
                        "all",
                        "--repo-root",
                        str(repo),
                        "--t3-worktrees-dir",
                        str(Path(tmp) / "no-wt"),
                        "--swarm-worktrees-root",
                        str(Path(tmp) / "no-swarm"),
                    ]
                )
            self.assertEqual(rc, 0)
            self.assertFalse(slot_active.exists())
            self.assertFalse(slot_stale.exists())
            self.assertFalse(slot_adhoc.exists())
            for safe_dir in (v2_crates, v2_target, assets, git_dir, non_slot):
                self.assertTrue(safe_dir.exists(), f"must never delete {safe_dir}")

    def test_prune_test_bins_preserves_deps_and_fresh_bins(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_clean_bins_") as tmp:
            repo = Path(tmp) / "my-game"
            deps = repo / "v2" / "target" / "debug" / "deps"
            deps.mkdir(parents=True)

            now = time.time()
            old_ts = now - 72 * 3600

            stale_files = [
                deps / "sim-core-0123456789abcdef.exe",
                deps / "sim-core-0123456789abcdef.d",
                deps / "sim_core-0123456789abcdef.pdb",
                deps / "orphan_test_fedcba9876543210.pdb",
            ]
            keep_files = [
                deps / "fresh_test-aaaaaaaaaaaaaaaa.exe",
                deps / "fresh_test-aaaaaaaaaaaaaaaa.d",
                deps / "fresh_test-aaaaaaaaaaaaaaaa.pdb",
                deps / "libserde-1111222233334444.rlib",
                deps / "serde-1111222233334444.d",
                deps / "build_script_build-5555666677778888.exe",
                deps / "build_script_build-5555666677778888.pdb",
                deps / "proc_macro_dep-9999aaaabbbbcccc.dll",
                deps / "proc_macro_dep-9999aaaabbbbcccc.pdb",
            ]
            for f in stale_files:
                f.write_bytes(b"x" * 1024)
                os.utime(f, (old_ts, old_ts))
            for f in keep_files:
                f.write_bytes(b"y" * 1024)
                if not f.name.startswith("fresh_"):
                    os.utime(f, (old_ts, old_ts))

            found = ca.find_stale_test_bins([repo / "v2" / "target"], prune_hours=24.0, now=now)
            self.assertEqual(sorted(p.name for p in found), sorted(p.name for p in stale_files))

            with contextlib.redirect_stdout(io.StringIO()):
                rc = ca.main(
                    [
                        "--apply",
                        "--prune-test-bins",
                        "--prune-hours",
                        "24",
                        "--repo-root",
                        str(repo),
                        "--t3-worktrees-dir",
                        str(Path(tmp) / "no-wt"),
                        "--swarm-worktrees-root",
                        str(Path(tmp) / "no-swarm"),
                    ]
                )
            self.assertEqual(rc, 0)
            for f in stale_files:
                self.assertFalse(f.exists(), f"stale test binary should be pruned: {f.name}")
            for f in keep_files:
                self.assertTrue(f.exists(), f"dependency or fresh file must remain: {f.name}")

    def test_swarm_worktrees_report(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ttd_clean_swarm_") as tmp:
            tmp_path = Path(tmp)
            repo = _init_temp_repo(tmp_path)
            swarm_wt = tmp_path / "providers" / "profile1" / "antigravity-acp" / "worktrees" / "swarm-1"
            swarm_wt.mkdir(parents=True)
            (swarm_wt / "blob.bin").write_bytes(b"0" * 4096)

            found = ca.find_swarm_worktrees(tmp_path / "providers")
            self.assertEqual(found, [swarm_wt])

            buf = io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = ca.main(
                    [
                        "--dry-run",
                        "--repo-root",
                        str(repo),
                        "--t3-worktrees-dir",
                        str(tmp_path / "no-wt"),
                        "--swarm-worktrees-root",
                        str(tmp_path / "providers"),
                    ]
                )
            self.assertEqual(rc, 0)
            out = buf.getvalue()
            self.assertIn(".t3 swarm worktrees: 1 dirs", out)
            self.assertTrue(swarm_wt.exists())


if __name__ == "__main__":
    unittest.main()
