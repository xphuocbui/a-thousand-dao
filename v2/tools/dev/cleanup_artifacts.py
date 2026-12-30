#!/usr/bin/env python3
"""Safe disk-usage report and post-usage cleanup utility for Ten Thousand Daos (v2).

Dry-run by default. Pass ``--apply`` to execute approved removals.
"""
from __future__ import annotations

import argparse, os, re, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

GIB = float(1024**3)
PROTECTED_BRANCHES = frozenset({"main", "main-rust", "master"})
PROTECTED_BRANCH_PREFIXES = ("feat/",)
PROTECTED_DIR_NAMES = frozenset({"my-game", "my-game-oracle"})
CANONICAL_SLOTS = frozenset(f"slot-{i}" for i in range(1, 9))
SLOT_NAME_RE = re.compile(r"^slot-[A-Za-z0-9_-]+$")
T3_WORKTREE_RE = re.compile(r"^t3-[A-Za-z0-9_-]+$")
HASHED_EXE_RE = re.compile(r"^(?P<stem>.+)-(?P<hash>[0-9a-f]{16})\.exe$", re.IGNORECASE)
HASHED_PDB_RE = re.compile(r"^(?P<stem>.+)[-_](?P<hash>[0-9a-f]{16})\.pdb$", re.IGNORECASE)


@dataclass(frozen=True)
class WorktreeInfo:
    path: Path
    head: str
    branch: str
    locked: bool = False
    prunable: bool = False


@dataclass(frozen=True)
class WorktreeDecision:
    info: WorktreeInfo
    action: str  # "remove", "prune", "protected", "skip"
    reason: str
    force: bool = False
    ahead: int | None = None
    dirty: bool = False


def dir_size_bytes(root: Path) -> int:
    """Return total byte size of ``root`` without following symlinks."""
    if not root.exists():
        return 0
    total, stack = 0, [str(root)]
    while stack:
        try:
            with os.scandir(stack.pop()) as it:
                for e in it:
                    try:
                        if e.is_symlink():
                            continue
                        if e.is_dir(follow_symlinks=False):
                            stack.append(e.path)
                        else:
                            total += e.stat(follow_symlinks=False).st_size
                    except OSError:
                        pass
        except OSError:
            pass
    return total


def dir_sizes_parallel(paths: Iterable[Path], max_workers: int = 8) -> dict[Path, int]:
    """Compute byte sizes for multiple directories concurrently."""
    items = [p for p in paths if p.exists()]
    if not items:
        return {}
    with ThreadPoolExecutor(max_workers=min(max_workers, len(items))) as pool:
        return dict(zip(items, pool.map(dir_size_bytes, items)))


def _git(cwd: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True, check=False)


def parse_worktrees(repo_root: Path) -> list[WorktreeInfo]:
    """Parse ``git worktree list --porcelain`` into structured records."""
    res = _git(repo_root, "worktree", "list", "--porcelain")
    if res.returncode != 0:
        return []
    records: list[WorktreeInfo] = []
    cur: dict[str, object] = {}
    for line in (r.strip() for r in res.stdout.splitlines() + [""]):
        if not line:
            if "path" in cur:
                records.append(WorktreeInfo(
                    Path(str(cur["path"])), str(cur.get("head", "")), str(cur.get("branch", "")),
                    bool(cur.get("locked")), bool(cur.get("prunable")),
                ))
                cur = {}
            continue
        key, _, val = line.partition(" ")
        if key == "worktree":
            cur["path"] = val
        elif key == "HEAD":
            cur["head"] = val
        elif key == "branch":
            cur["branch"] = val.removeprefix("refs/heads/")
        elif key in ("locked", "prunable"):
            cur[key] = True
    return records


def _norm(text: str) -> str:
    return text.replace("\\", "/").rstrip("/").lower()


def _matches_keep(wt: WorktreeInfo, keep_tokens: set[str]) -> bool:
    if not keep_tokens:
        return False
    cands = {_norm(wt.path.name), _norm(str(wt.path)), _norm(str(wt.path.resolve()))}
    return bool((cands | ({_norm(wt.branch)} if wt.branch else set())) & keep_tokens)


def classify_worktree(
    wt: WorktreeInfo, repo_root: Path, base_ref: str, keep_tokens: set[str], force_aborted: bool
) -> WorktreeDecision:
    """Classify one git worktree with strict safety guards."""
    if wt.path.resolve() == repo_root.resolve():
        return WorktreeDecision(wt, "protected", "primary checkout")
    if wt.path.name.lower() in PROTECTED_DIR_NAMES:
        return WorktreeDecision(wt, "protected", "protected directory")
    if wt.branch in PROTECTED_BRANCHES or any(wt.branch.startswith(p) for p in PROTECTED_BRANCH_PREFIXES):
        return WorktreeDecision(wt, "protected", f"protected branch ({wt.branch})")
    if _matches_keep(wt, keep_tokens):
        return WorktreeDecision(wt, "protected", "listed in --keep-worktrees")
    if not T3_WORKTREE_RE.match(wt.path.name):
        return WorktreeDecision(wt, "protected", "non-t3 worktree")
    if wt.locked:
        return WorktreeDecision(wt, "protected", "worktree is locked")
    if wt.prunable or not wt.path.exists():
        return WorktreeDecision(wt, "prune", "missing directory (prunable)")
    if not wt.head:
        return WorktreeDecision(wt, "skip", "missing HEAD sha")

    ahead_res = _git(repo_root, "rev-list", "--count", f"{base_ref}..{wt.head}")
    if ahead_res.returncode != 0 or not ahead_res.stdout.strip().isdigit():
        return WorktreeDecision(wt, "skip", f"cannot compute commits ahead of {base_ref}")
    ahead = int(ahead_res.stdout.strip())
    status_res = _git(wt.path, "status", "--porcelain")
    dirty = status_res.returncode != 0 or bool(status_res.stdout.strip())

    if ahead > 0:
        return WorktreeDecision(wt, "skip", f"unmerged ({ahead} commits ahead)", False, ahead, dirty)
    if dirty:
        if force_aborted:
            return WorktreeDecision(wt, "remove", "aborted dirty (--force-aborted, ahead=0)", True, 0, True)
        return WorktreeDecision(wt, "skip", "dirty (ahead=0; pass --force-aborted)", False, 0, True)
    return WorktreeDecision(wt, "remove", "merged/aborted clean (ahead=0)", False, 0, False)


def validate_slot_path(targets_dir: Path, slot_path: Path) -> bool:
    """Return True iff ``slot_path`` is an allow-listed ``v2/.targets/slot-*`` dir."""
    return (bool(SLOT_NAME_RE.match(slot_path.name)) and targets_dir.exists() and slot_path.exists()
            and not slot_path.is_symlink() and slot_path.is_dir()
            and slot_path.resolve().parent == targets_dir.resolve())


def slot_latest_mtime(slot_path: Path) -> float:
    """Estimate last activity timestamp of a slot from Cargo lock/info files."""
    mtimes = [slot_path.stat().st_mtime]
    for rel in ("debug/.cargo-lock", "debug/.cargo-build-lock", "release/.cargo-lock", ".rustc_info.json"):
        p = slot_path / rel
        if p.exists():
            try:
                mtimes.append(p.stat().st_mtime)
            except OSError:
                pass
    return max(mtimes)


def select_slots(
    targets_dir: Path, spec: str | None, slot_age_hours: float, now: float | None = None
) -> tuple[list[Path], list[str]]:
    """Resolve ``--clean-slots <csv|all|dead>`` to allow-listed slot paths + errors."""
    if not spec or not targets_dir.exists():
        return [], []
    cutoff = (time.time() if now is None else now) - slot_age_hours * 3600.0
    existing = sorted(p for p in targets_dir.iterdir() if validate_slot_path(targets_dir, p))
    mode = spec.strip().lower()
    if mode == "all":
        return existing, []
    if mode == "dead":
        return [p for p in existing if p.name not in CANONICAL_SLOTS or slot_latest_mtime(p) < cutoff], []
    selected, errors = [], []
    for name in (r.strip() for r in spec.split(",") if r.strip()):
        if not SLOT_NAME_RE.match(name) or "/" in name or "\\" in name or ".." in name:
            errors.append(f"refused non-slot target: {name!r}")
        elif validate_slot_path(targets_dir, targets_dir / name):
            selected.append(targets_dir / name)
        else:
            errors.append(f"slot not found or invalid: {name!r}")
    return selected, errors


def find_stale_test_bins(
    target_dirs: Iterable[Path], prune_hours: float, now: float | None = None
) -> list[Path]:
    """Find hashed test ``.exe``/``.pdb``/``.d`` artifacts older than ``prune_hours``."""
    cutoff = (time.time() if now is None else now) - prune_hours * 3600.0
    seen: set[Path] = set()
    for tdir in target_dirs:
        if not tdir.exists() or not tdir.is_dir():
            continue
        deps_dirs = [p for p in (*tdir.glob("*/deps"), *tdir.glob("*/*/deps")) if p.is_dir() and not p.is_symlink()]
        for deps in deps_dirs:
            with os.scandir(deps) as it:
                entries = {e.name.lower(): e for e in it if e.is_file(follow_symlinks=False)}
            dll_stems = {e.name[:-4].lower() for e in entries.values() if e.name.lower().endswith(".dll")}
            for entry in entries.values():
                try:
                    if entry.stat(follow_symlinks=False).st_mtime >= cutoff:
                        continue
                except OSError:
                    continue
                m = HASHED_EXE_RE.match(entry.name)
                if m and not m.group("stem").lower().startswith("build_script_"):
                    stem, h = m.group("stem"), m.group("hash")
                    under = stem.replace("-", "_")
                    for fn in (entry.name, f"{stem}-{h}.d", f"{stem}-{h}.pdb", f"{under}-{h}.pdb", f"{under}_{h}.pdb"):
                        if fn.lower() in entries:
                            seen.add(Path(entries[fn.lower()].path))
                mp = HASHED_PDB_RE.match(entry.name)
                if mp and not mp.group("stem").lower().startswith("build_script_"):
                    base = entry.name[:-4].lower()
                    if base not in dll_stems and base.replace("_", "-") not in dll_stems:
                        seen.add(Path(entry.path))
    return sorted(seen)


def find_swarm_worktrees(swarm_root: Path) -> list[Path]:
    """Locate ``.t3`` Antigravity swarm worktree directories safely without deep walks."""
    if not swarm_root.exists():
        return []
    return sorted(
        p for wt in swarm_root.glob("*/antigravity-acp/worktrees") if wt.is_dir()
        for p in wt.iterdir() if p.is_dir()
    )


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="Report and clean Ten Thousand Daos v2 build/worktree artifacts.")
    mode = p.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="Report only; delete nothing (default).")
    mode.add_argument("--apply", action="store_true", help="Execute approved removals.")
    p.add_argument("--keep-worktrees", default="", help="CSV of worktree names/paths/branches to preserve.")
    p.add_argument("--clean-worktrees", action="store_true", help="Remove safe merged/aborted t3-* worktrees.")
    p.add_argument("--force-aborted", action="store_true", help="Allow removing dirty t3-* worktrees with ahead=0.")
    p.add_argument("--clean-slots", default=None, help="Clean allow-listed v2/.targets/slot-* dirs: <csv|all|dead>.")
    p.add_argument("--slot-age-hours", type=float, default=24.0, help="Idle age threshold for --clean-slots dead.")
    p.add_argument("--prune-test-bins", action="store_true", help="Prune stale hashed .exe/.pdb/.d test binaries.")
    p.add_argument("--prune-hours", type=float, default=24.0, help="Age threshold in hours for --prune-test-bins.")
    p.add_argument("--base-ref", default="main-rust", help="Base ref for ahead count (default: main-rust).")
    p.add_argument("--repo-root", type=Path, default=None, help="Override repository root path.")
    p.add_argument("--t3-worktrees-dir", type=Path, default=None, help="Override ~/.t3/worktrees/<repo> directory.")
    p.add_argument("--swarm-worktrees-root", type=Path, default=None, help="Override ~/.t3 Antigravity providers root.")
    return p


def _fmt_gb(num_bytes: int) -> str:
    return f"{num_bytes / GIB:.2f} GB"


def _apply_removals(
    repo_root: Path, v2_targets: Path, do_wt: bool, removable_wt: list[WorktreeDecision],
    slots: list[Path], stale_bins: list[Path],
) -> int:
    rc = 0
    if do_wt:
        for d in removable_wt:
            res = _git(repo_root, "worktree", "remove", *(["--force"] if d.force else []), str(d.info.path))
            if res.returncode != 0:
                print(f"  [ERROR] git worktree remove {d.info.path}: {res.stderr.strip()}", file=sys.stderr)
                rc = 1
        _git(repo_root, "worktree", "prune")
    for s in slots:
        if validate_slot_path(v2_targets, s):
            try:
                shutil.rmtree(s)
            except OSError as exc:
                print(f"  [WARN] skipped busy slot {s.name}: {exc}", file=sys.stderr)
    for b in stale_bins:
        try:
            b.unlink(missing_ok=True)
        except OSError as exc:
            print(f"  [WARN] skipped busy test binary {b.name}: {exc}", file=sys.stderr)
    return rc


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    apply = bool(args.apply)
    repo_root = (args.repo_root or Path(__file__).resolve().parents[3]).resolve()
    v2_target, v2_targets = repo_root / "v2" / "target", repo_root / "v2" / ".targets"
    t3_wt_dir = args.t3_worktrees_dir or (Path.home() / ".t3" / "worktrees" / repo_root.name)
    swarm_root = args.swarm_worktrees_root or (Path.home() / ".t3" / "userdata" / "providers" / "antigravity")

    usage = shutil.disk_usage(repo_root)
    slot_dirs = sorted(p for p in v2_targets.iterdir() if p.is_dir()) if v2_targets.exists() else []
    t3_wt_entries = sorted(p for p in t3_wt_dir.iterdir() if p.is_dir()) if t3_wt_dir.exists() else []
    swarm_entries = find_swarm_worktrees(swarm_root)
    sizes = dir_sizes_parallel([v2_target, *slot_dirs, *t3_wt_entries, *swarm_entries])

    print(f"=== Disk Hygiene Report ({'APPLY' if apply else 'DRY-RUN'}) ===")
    print(f"Drive ({repo_root.drive or repo_root}): free {_fmt_gb(usage.free)} / total {_fmt_gb(usage.total)}")
    print(f"v2/target: {_fmt_gb(sizes.get(v2_target, 0))}")
    print(f"v2/.targets/* ({len(slot_dirs)} dirs, total {_fmt_gb(sum(sizes.get(p, 0) for p in slot_dirs))}):")
    for s in slot_dirs:
        print(f"  - {s.name:<14} {_fmt_gb(sizes.get(s, 0)):>9}  [{'canonical' if s.name in CANONICAL_SLOTS else 'ad-hoc'}]")
    print(f"T3 worktrees ({t3_wt_dir}): {len(t3_wt_entries)} dirs, {_fmt_gb(sum(sizes.get(p, 0) for p in t3_wt_entries))}")
    print(f".t3 swarm worktrees: {len(swarm_entries)} dirs, {_fmt_gb(sum(sizes.get(p, 0) for p in swarm_entries))}")

    do_wt = args.clean_worktrees or bool(args.keep_worktrees) or args.force_aborted or not (args.clean_slots or args.prune_test_bins)
    keep = {_norm(t.strip()) for t in args.keep_worktrees.split(",") if t.strip()}
    decisions = [classify_worktree(wt, repo_root, args.base_ref, keep, args.force_aborted) for wt in parse_worktrees(repo_root)]
    removable_wt = [d for d in decisions if d.action == "remove"]
    prunable_wt = [d for d in decisions if d.action == "prune"]
    print(f"\nWorktrees: {len(decisions)} total | {len(removable_wt)} removable | {len(prunable_wt)} prunable")
    for d in (x for x in decisions if x.action != "protected"):
        print(f"  [{d.action.upper():6}] {d.info.path.name} ({d.info.branch or 'detached'}) - {d.reason}")

    slots, slot_errors = select_slots(v2_targets, args.clean_slots, args.slot_age_hours)
    for err in slot_errors:
        print(f"  [REFUSED] {err}", file=sys.stderr)
    if slots:
        print(f"\nSlots scheduled ({len(slots)}, {_fmt_gb(sum(sizes.get(p, 0) for p in slots))}):")
        for s in slots:
            print(f"  [REMOVE] {s.name} ({_fmt_gb(sizes.get(s, 0))})")

    active_targets = [p for p in [v2_target, *slot_dirs] if p not in set(slots)]
    stale_bins = find_stale_test_bins(active_targets, args.prune_hours) if args.prune_test_bins else []
    if args.prune_test_bins:
        print(f"\nStale test binaries (>{args.prune_hours:g}h): {len(stale_bins)} files ({_fmt_gb(sum(p.stat().st_size for p in stale_bins if p.exists()))})")

    if not apply:
        print("\n[DRY-RUN] No files or worktrees were removed. Re-run with --apply to execute.")
        return 1 if slot_errors else 0
    return max(1 if slot_errors else 0, _apply_removals(repo_root, v2_targets, do_wt, removable_wt, slots, stale_bins))


if __name__ == "__main__":
    raise SystemExit(main())
