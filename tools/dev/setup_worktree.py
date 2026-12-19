#!/usr/bin/env python3
"""Set up a linked git worktree so Godot 4.7.1, GDExtensions, and tests work immediately.

Usage:
    python -I tools/dev/setup_worktree.py                # idempotent setup
    python -I tools/dev/setup_worktree.py --check        # verify state (exit 0 if ready)
    python -I tools/dev/setup_worktree.py --dry-run      # preview actions without writes
    python -I tools/dev/setup_worktree.py --clean        # safely unlink/remove setup files
    python -I tools/dev/setup_worktree.py --env          # print isolated env for --editor/--import
    python -I tools/dev/setup_worktree.py --json         # machine-readable JSON output

What this configures for a linked worktree:
1. Hardlinks (or copies across volumes) built native libraries under bin/ from the main
   checkout without touching tracked *.gdextension manifests.
2. Links .godot/imported to the main checkout via a Windows directory junction (mklink /J)
   or POSIX symlink (zero extra disk usage), preserves tracked
   .godot/global_script_class_cache.cfg, and copies small .godot/ metadata files.
3. Writes gitignored override.cfg to isolate user:// saves/logs under
   "Ten Thousand Daos/worktrees/<worktree-slug>".
4. Copies local untracked convenience files (export_presets.cfg, project.local.yaml)
   when missing, and reports (or installs with --install-hooks) git hooks status.

Refuses to overwrite the main checkout's own files unless --check, --env, or
--override-user-dir is explicitly specified.
"""
from __future__ import annotations

import argparse
import dataclasses
import json
import os
import re
import shutil
import stat
import subprocess
import sys
from pathlib import Path
from typing import Mapping

REPO_ROOT = Path(__file__).resolve().parents[2]
APP_USER_DIR_BASE = "Ten Thousand Daos"
NATIVE_BINARY_EXTS = frozenset({".dll", ".so", ".dylib"})
GODOT_METADATA_FILES = ("extension_list.cfg", "uid_cache.bin", ".gdignore")
CLASS_CACHE_REL = Path(".godot") / "global_script_class_cache.cfg"
IMPORTED_REL = Path(".godot") / "imported"
OVERRIDE_CFG_NAME = "override.cfg"
EXPORT_PRESETS_NAME = "export_presets.cfg"
EXPORT_PRESETS_TEMPLATE_REL = Path("tools") / "build" / "export_presets.template.cfg"
LOCAL_CONFIG_NAME = "project.local.yaml"

EXPECTED_NATIVE_BY_PLATFORM: dict[str, tuple[tuple[str, Path, str], ...]] = {
    "win32": (
        (
            "bin/fight_core.gdextension",
            Path("bin/windows/fight_core.windows.template_debug.x86_64.dll"),
            "bash native/fight_core/build.sh debug",
        ),
        (
            "bin/world_core.gdextension",
            Path("bin/windows/world_core.windows.template_debug.x86_64.dll"),
            "bash native/world_core/build.sh debug",
        ),
    ),
    "linux": (
        (
            "bin/fight_core.gdextension",
            Path("bin/linux/libfight_core.linux.template_debug.x86_64.so"),
            "bash native/fight_core/build.sh debug",
        ),
        (
            "bin/world_core.gdextension",
            Path("bin/linux/libworld_core.linux.template_debug.x86_64.so"),
            "bash native/world_core/build.sh debug",
        ),
    ),
}


@dataclasses.dataclass
class StepResult:
    """Outcome of one setup/check/clean item."""

    category: str
    path: str
    status: str  # ok, created, updated, removed, would_create, would_update, would_remove, missing, conflict, warning, skipped, error
    detail: str = ""

    def to_dict(self) -> dict[str, str]:
        return dataclasses.asdict(self)


def _norm_path(path: Path) -> str:
    return os.path.normcase(os.path.realpath(path))


def paths_equal(a: Path, b: Path) -> bool:
    """Case-aware path equality across Windows and POSIX."""
    return _norm_path(a) == _norm_path(b)


def worktree_slug(worktree_root: Path) -> str:
    """Derive a safe directory slug for this worktree."""
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "-", worktree_root.name).strip(".-")
    return cleaned or "worktree"


def expected_override_cfg(slug: str) -> str:
    """Return canonical override.cfg text isolating user:// for a worktree."""
    return (
        "[application]\n"
        "\n"
        "config/use_custom_user_dir=true\n"
        f'config/custom_user_dir_name="{APP_USER_DIR_BASE}/worktrees/{slug}"\n'
    )


def isolated_user_data_dir(
    worktree_root: Path,
    slug: str | None = None,
    base_env: Mapping[str, str] | None = None,
    platform: str | None = None,
) -> Path:
    """Return the host directory that Godot's user:// resolves to under override.cfg."""
    env = os.environ if base_env is None else base_env
    plat = sys.platform if platform is None else platform
    wt_slug = worktree_slug(worktree_root) if slug is None else slug
    if plat == "win32":
        appdata = env.get("APPDATA") or str(Path.home() / "AppData" / "Roaming")
        return Path(appdata) / APP_USER_DIR_BASE / "worktrees" / wt_slug
    if plat == "darwin":
        return Path.home() / "Library" / "Application Support" / APP_USER_DIR_BASE / "worktrees" / wt_slug
    xdg_data = env.get("XDG_DATA_HOME") or str(Path.home() / ".local" / "share")
    return Path(xdg_data) / APP_USER_DIR_BASE / "worktrees" / wt_slug


def isolated_editor_env(
    worktree_root: Path,
    slug: str | None = None,
    base_env: Mapping[str, str] | None = None,
    platform: str | None = None,
) -> dict[str, str]:
    """Return environment variables that isolate Godot --editor / --import runs.

    Godot's --editor and --import modes ignore override.cfg, so callers launching
    headless imports or editor instances in a worktree should apply these env vars.
    """
    env = os.environ if base_env is None else base_env
    plat = sys.platform if platform is None else platform
    wt_slug = worktree_slug(worktree_root) if slug is None else slug
    if plat == "win32":
        appdata = env.get("APPDATA") or str(Path.home() / "AppData" / "Roaming")
        root = Path(appdata) / APP_USER_DIR_BASE / "worktrees" / wt_slug / "editor_appdata"
        return {"APPDATA": str(root)}
    xdg_data = env.get("XDG_DATA_HOME") or str(Path.home() / ".local" / "share")
    root = Path(xdg_data) / APP_USER_DIR_BASE / "worktrees" / wt_slug / "editor_xdg"
    return {
        "XDG_DATA_HOME": str(root / "data"),
        "XDG_CONFIG_HOME": str(root / "config"),
        "XDG_CACHE_HOME": str(root / "cache"),
    }


def is_junction_or_symlink(path: Path) -> bool:
    """Return True if path is a symlink or a Windows NTFS junction/reparse point."""
    if os.path.islink(path):
        return True
    isjunction = getattr(os.path, "isjunction", None)
    if isjunction is not None:
        try:
            if isjunction(path):
                return True
        except OSError:
            pass
    if sys.platform == "win32":
        try:
            st = os.lstat(path)
            reparse = getattr(stat, "FILE_ATTRIBUTE_REPARSE_POINT", 0x400)
            return bool(getattr(st, "st_file_attributes", 0) & reparse)
        except OSError:
            return False
    return False


def path_exists_or_link(path: Path) -> bool:
    """Return True if path exists, including broken symlinks/junctions."""
    return path.exists() or is_junction_or_symlink(path)


def link_points_to(link_path: Path, expected_target: Path) -> bool:
    """Return True if link_path is a junction/symlink resolving to expected_target."""
    if not is_junction_or_symlink(link_path):
        return False
    if not link_path.exists():
        return False
    return _norm_path(link_path) == _norm_path(expected_target)


def create_dir_link(src: Path, dst: Path) -> str:
    """Link dst -> src as a Windows directory junction (mklink /J) or POSIX symlink."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    if sys.platform == "win32":
        proc = subprocess.run(
            ["cmd", "/c", "mklink", "/J", str(dst), str(src)],
            capture_output=True,
            text=True,
            check=False,
        )
        if proc.returncode != 0:
            msg = (proc.stderr or proc.stdout or "").strip()
            raise RuntimeError(f"mklink /J failed ({proc.returncode}): {msg}")
        return "junction"
    os.symlink(src, dst, target_is_directory=True)
    return "symlink"


def remove_dir_link_safely(link_path: Path) -> None:
    """Remove a directory junction or symlink WITHOUT touching target contents.

    Never uses shutil.rmtree. Raises RuntimeError if link_path is not a link/junction.
    """
    if not is_junction_or_symlink(link_path):
        raise RuntimeError(f"Refusing to remove non-link path: {link_path}")
    if sys.platform == "win32":
        # On Windows, os.rmdir removes directory junctions and directory symlinks
        # without traversing into the target directory.
        try:
            os.rmdir(link_path)
            return
        except OSError:
            os.unlink(link_path)
            return
    os.unlink(link_path)


def _run_git(root: Path, *args: str) -> str | None:
    try:
        proc = subprocess.run(
            ["git", *args],
            cwd=root,
            capture_output=True,
            text=True,
            check=False,
        )
    except OSError:
        return None
    if proc.returncode != 0:
        return None
    return proc.stdout.strip()


def discover_worktree_info(worktree_root: Path, explicit_main: Path | None = None) -> tuple[Path | None, bool, str]:
    """Return (main_repo_root, is_main_checkout, source_note)."""
    wt = worktree_root.resolve()
    if explicit_main is not None:
        main = explicit_main.resolve()
        return main, paths_equal(wt, main), "explicit --main-repo"

    porcelain = _run_git(wt, "worktree", "list", "--porcelain")
    if porcelain:
        for line in porcelain.splitlines():
            if line.startswith("worktree "):
                main_candidate = Path(line[len("worktree ") :].strip()).resolve()
                return main_candidate, paths_equal(wt, main_candidate), "git worktree list"

    common_raw = _run_git(wt, "rev-parse", "--git-common-dir")
    git_dir_raw = _run_git(wt, "rev-parse", "--git-dir")
    if common_raw:
        common_path = Path(common_raw)
        if not common_path.is_absolute():
            common_path = (wt / common_path).resolve()
        else:
            common_path = common_path.resolve()
        main_candidate = common_path.parent if common_path.name == ".git" else common_path
        is_main = paths_equal(wt, main_candidate)
        if git_dir_raw:
            git_dir_path = Path(git_dir_raw)
            if not git_dir_path.is_absolute():
                git_dir_path = (wt / git_dir_path).resolve()
            else:
                git_dir_path = git_dir_path.resolve()
            if paths_equal(git_dir_path, common_path):
                is_main = True
        return main_candidate, is_main, "git rev-parse --git-common-dir"

    return None, False, "git unavailable"


def _binary_sync_state(src: Path, dst: Path) -> str:
    """Classify worktree native binary relative to main checkout.

    Returns one of: 'missing', 'hardlinked', 'up-to-date', 'newer_local', 'outdated'.
    """
    if not dst.exists() or dst.is_dir():
        return "missing"
    try:
        if os.path.samefile(src, dst):
            return "hardlinked"
    except OSError:
        pass
    try:
        s_st = src.stat()
        d_st = dst.stat()
    except OSError:
        return "outdated"
    if s_st.st_size == d_st.st_size and abs(s_st.st_mtime - d_st.st_mtime) < 1e-3:
        return "up-to-date"
    if d_st.st_mtime > s_st.st_mtime + 1e-3:
        return "newer_local"
    return "outdated"


def _hardlink_or_copy(src: Path, dst: Path) -> str:
    """Hardlink src -> dst on the same volume, falling back to shutil.copy2."""
    dst.parent.mkdir(parents=True, exist_ok=True)
    try:
        os.link(src, dst)
        return "hardlink"
    except OSError:
        shutil.copy2(src, dst)
        return "copy"


def _iter_main_native_binaries(main_root: Path) -> list[Path]:
    """Return sorted relative paths of native shared libs under main_root/bin/."""
    bin_dir = main_root / "bin"
    if not bin_dir.is_dir():
        return []
    found: list[Path] = []
    for path in sorted(bin_dir.rglob("*")):
        if not path.is_file():
            continue
        if path.suffix.lower() not in NATIVE_BINARY_EXTS:
            continue
        if path.name.endswith(".gdextension") or path.name.endswith(".gdextension.uid"):
            continue
        found.append(path.relative_to(main_root))
    return found


def _sync_native_binaries(
    worktree_root: Path,
    main_root: Path,
    *,
    check: bool,
    dry_run: bool,
    force: bool,
) -> list[StepResult]:
    results: list[StepResult] = []
    binaries = _iter_main_native_binaries(main_root)

    if not binaries:
        results.append(
            StepResult(
                category="native_bin",
                path="bin/",
                status="warning",
                detail=f"No built native binaries (.dll/.so/.dylib) found under {main_root / 'bin'}",
            )
        )

    for rel in binaries:
        src = main_root / rel
        dst = worktree_root / rel
        rel_str = rel.as_posix()
        state = _binary_sync_state(src, dst)
        if not force and state in {"hardlinked", "up-to-date", "newer_local"}:
            detail_map = {
                "hardlinked": "hardlinked",
                "up-to-date": "up-to-date copy",
                "newer_local": "newer local build in worktree (kept; pass --force to replace)",
            }
            results.append(
                StepResult(
                    category="native_bin",
                    path=rel_str,
                    status="ok",
                    detail=detail_map[state],
                )
            )
            continue

        if check:
            status = "missing" if state == "missing" else "outdated"
            results.append(
                StepResult(
                    category="native_bin",
                    path=rel_str,
                    status=status,
                    detail=f"Needs link/copy from {src}",
                )
            )
            continue

        if dry_run:
            results.append(
                StepResult(
                    category="native_bin",
                    path=rel_str,
                    status="would_update" if dst.exists() else "would_create",
                    detail=f"Would hardlink/copy from {src}",
                )
            )
            continue

        existed = dst.exists() or is_junction_or_symlink(dst)
        if existed:
            dst.unlink()
        method = _hardlink_or_copy(src, dst)
        results.append(
            StepResult(
                category="native_bin",
                path=rel_str,
                status="updated" if existed else "created",
                detail=f"{method} from main",
            )
        )

    # Report missing expected GDExtension runtime libraries for the active platform.
    platform_key = "linux" if sys.platform.startswith("linux") else sys.platform
    for ext_manifest, expected_rel, build_hint in EXPECTED_NATIVE_BY_PLATFORM.get(platform_key, ()):
        if not (worktree_root / ext_manifest).exists():
            continue
        if not (main_root / expected_rel).exists() and not (worktree_root / expected_rel).exists():
            results.append(
                StepResult(
                    category="native_bin",
                    path=expected_rel.as_posix(),
                    status="warning",
                    detail=f"Missing in main checkout; build with `{build_hint}`",
                )
            )

    return results


def _sync_godot_cache(
    worktree_root: Path,
    main_root: Path,
    *,
    check: bool,
    dry_run: bool,
    force: bool,
) -> list[StepResult]:
    results: list[StepResult] = []

    # 1. Verify tracked global_script_class_cache.cfg is preserved (never overwritten/linked).
    class_cache = worktree_root / CLASS_CACHE_REL
    if is_junction_or_symlink(class_cache):
        results.append(
            StepResult(
                category="godot_cache",
                path=CLASS_CACHE_REL.as_posix(),
                status="conflict",
                detail="Tracked global_script_class_cache.cfg must be a regular file, not a link",
            )
        )
    elif class_cache.exists():
        results.append(
            StepResult(
                category="godot_cache",
                path=CLASS_CACHE_REL.as_posix(),
                status="ok",
                detail="preserved tracked class cache",
            )
        )
    else:
        results.append(
            StepResult(
                category="godot_cache",
                path=CLASS_CACHE_REL.as_posix(),
                status="warning",
                detail="Not present in worktree (tracked file; check git status)",
            )
        )

    # 2. Link .godot/imported -> main/.godot/imported via junction (Windows) or symlink (POSIX).
    main_imported = main_root / IMPORTED_REL
    wt_imported = worktree_root / IMPORTED_REL
    imported_str = IMPORTED_REL.as_posix()

    if not main_imported.is_dir():
        results.append(
            StepResult(
                category="godot_cache",
                path=imported_str,
                status="missing" if check else "warning",
                detail=f"Main checkout lacks {main_imported}; run Godot --import in main first",
            )
        )
    elif link_points_to(wt_imported, main_imported) and not force:
        results.append(
            StepResult(
                category="godot_cache",
                path=imported_str,
                status="ok",
                detail=f"linked -> {main_imported}",
            )
        )
    elif is_junction_or_symlink(wt_imported):
        # Link exists but points elsewhere (or --force requested).
        if check:
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="conflict",
                    detail=f"Link does not point to {main_imported}",
                )
            )
        elif dry_run:
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="would_update",
                    detail=f"Would relink -> {main_imported}",
                )
            )
        else:
            remove_dir_link_safely(wt_imported)
            kind = create_dir_link(main_imported, wt_imported)
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="updated",
                    detail=f"{kind} -> {main_imported}",
                )
            )
    elif wt_imported.exists():
        # Real directory or file (not a link). Never rmtree a non-empty real directory!
        is_empty_dir = wt_imported.is_dir() and not any(wt_imported.iterdir())
        if is_empty_dir and not check:
            if dry_run:
                results.append(
                    StepResult(
                        category="godot_cache",
                        path=imported_str,
                        status="would_update",
                        detail=f"Would replace empty dir with link -> {main_imported}",
                    )
                )
            else:
                os.rmdir(wt_imported)
                kind = create_dir_link(main_imported, wt_imported)
                results.append(
                    StepResult(
                        category="godot_cache",
                        path=imported_str,
                        status="updated",
                        detail=f"replaced empty dir with {kind} -> {main_imported}",
                    )
                )
        else:
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="conflict",
                    detail="Real (non-link) .godot/imported directory exists; refusing to delete it automatically",
                )
            )
    else:
        if check:
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="missing",
                    detail=f"Not linked to {main_imported}",
                )
            )
        elif dry_run:
            kind = "junction" if sys.platform == "win32" else "symlink"
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="would_create",
                    detail=f"Would create {kind} -> {main_imported}",
                )
            )
        else:
            kind = create_dir_link(main_imported, wt_imported)
            results.append(
                StepResult(
                    category="godot_cache",
                    path=imported_str,
                    status="created",
                    detail=f"{kind} -> {main_imported}",
                )
            )

    # 3. Copy small metadata files (.godot/extension_list.cfg, uid_cache.bin, .gdignore).
    for name in GODOT_METADATA_FILES:
        rel = Path(".godot") / name
        src = main_root / rel
        dst = worktree_root / rel
        rel_str = rel.as_posix()
        if not src.is_file():
            results.append(
                StepResult(
                    category="godot_meta",
                    path=rel_str,
                    status="skipped",
                    detail="not present in main checkout",
                )
            )
            continue
        if dst.is_file() and not is_junction_or_symlink(dst) and not force:
            results.append(
                StepResult(
                    category="godot_meta",
                    path=rel_str,
                    status="ok",
                    detail="present (local copy)",
                )
            )
            continue
        if check:
            status = "missing" if not dst.exists() else "conflict"
            results.append(
                StepResult(
                    category="godot_meta",
                    path=rel_str,
                    status=status,
                    detail=f"Needs copy from {src}",
                )
            )
            continue
        if dry_run:
            results.append(
                StepResult(
                    category="godot_meta",
                    path=rel_str,
                    status="would_update" if path_exists_or_link(dst) else "would_create",
                    detail=f"Would copy from {src}",
                )
            )
            continue
        existed = path_exists_or_link(dst)
        if is_junction_or_symlink(dst):
            dst.unlink()
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        results.append(
            StepResult(
                category="godot_meta",
                path=rel_str,
                status="updated" if existed else "created",
                detail="copied from main",
            )
        )

    return results


def _sync_override_cfg(
    worktree_root: Path,
    *,
    check: bool,
    dry_run: bool,
    force: bool,
) -> StepResult:
    slug = worktree_slug(worktree_root)
    wanted = expected_override_cfg(slug)
    dst = worktree_root / OVERRIDE_CFG_NAME

    if dst.exists():
        current = dst.read_text(encoding="utf-8").replace("\r\n", "\n")
        if current == wanted:
            return StepResult(
                category="user_dir",
                path=OVERRIDE_CFG_NAME,
                status="ok",
                detail=f'isolated to "{APP_USER_DIR_BASE}/worktrees/{slug}"',
            )
        if check:
            return StepResult(
                category="user_dir",
                path=OVERRIDE_CFG_NAME,
                status="conflict",
                detail="override.cfg content differs from expected worktree isolation config",
            )
        if not force:
            return StepResult(
                category="user_dir",
                path=OVERRIDE_CFG_NAME,
                status="conflict",
                detail="override.cfg exists with custom content (pass --force to overwrite)",
            )
        if dry_run:
            return StepResult(
                category="user_dir",
                path=OVERRIDE_CFG_NAME,
                status="would_update",
                detail=f'Would overwrite override.cfg for slug "{slug}"',
            )
        dst.write_bytes(wanted.encode("utf-8"))
        return StepResult(
            category="user_dir",
            path=OVERRIDE_CFG_NAME,
            status="updated",
            detail=f'isolated to "{APP_USER_DIR_BASE}/worktrees/{slug}"',
        )

    if check:
        return StepResult(
            category="user_dir",
            path=OVERRIDE_CFG_NAME,
            status="missing",
            detail="Missing override.cfg (Godot would write to shared user://)",
        )
    if dry_run:
        return StepResult(
            category="user_dir",
            path=OVERRIDE_CFG_NAME,
            status="would_create",
            detail=f'Would write override.cfg isolating user:// to "{APP_USER_DIR_BASE}/worktrees/{slug}"',
        )
    dst.write_bytes(wanted.encode("utf-8"))
    return StepResult(
        category="user_dir",
        path=OVERRIDE_CFG_NAME,
        status="created",
        detail=f'isolated to "{APP_USER_DIR_BASE}/worktrees/{slug}"',
    )


def _sync_local_convenience_files(
    worktree_root: Path,
    main_root: Path,
    *,
    check: bool,
    dry_run: bool,
    force: bool,
    copy_local_config: bool,
) -> list[StepResult]:
    results: list[StepResult] = []

    # 1. export_presets.cfg (prefer main's copy, else template).
    ep_dst = worktree_root / EXPORT_PRESETS_NAME
    ep_sources = [
        (main_root / EXPORT_PRESETS_NAME, "main export_presets.cfg"),
        (worktree_root / EXPORT_PRESETS_TEMPLATE_REL, "template"),
        (main_root / EXPORT_PRESETS_TEMPLATE_REL, "main template"),
    ]
    ep_src = next(((p, label) for p, label in ep_sources if p.is_file()), None)

    if ep_dst.is_file() and not force:
        results.append(
            StepResult(
                category="local_files",
                path=EXPORT_PRESETS_NAME,
                status="ok",
                detail="present",
            )
        )
    elif ep_src is None:
        results.append(
            StepResult(
                category="local_files",
                path=EXPORT_PRESETS_NAME,
                status="warning",
                detail="Neither export_presets.cfg nor template found",
            )
        )
    elif check:
        results.append(
            StepResult(
                category="local_files",
                path=EXPORT_PRESETS_NAME,
                status="missing",
                detail=f"Missing (can copy from {ep_src[1]})",
            )
        )
    elif dry_run:
        results.append(
            StepResult(
                category="local_files",
                path=EXPORT_PRESETS_NAME,
                status="would_update" if ep_dst.exists() else "would_create",
                detail=f"Would copy from {ep_src[1]}",
            )
        )
    else:
        existed = ep_dst.exists()
        shutil.copy2(ep_src[0], ep_dst)
        results.append(
            StepResult(
                category="local_files",
                path=EXPORT_PRESETS_NAME,
                status="updated" if existed else "created",
                detail=f"copied from {ep_src[1]}",
            )
        )

    # 2. project.local.yaml (optional, skipped if --no-local-config or absent in main).
    lc_src = main_root / LOCAL_CONFIG_NAME
    lc_dst = worktree_root / LOCAL_CONFIG_NAME
    if not copy_local_config:
        results.append(
            StepResult(
                category="local_files",
                path=LOCAL_CONFIG_NAME,
                status="skipped",
                detail="disabled via --no-local-config",
            )
        )
    elif lc_dst.is_file() and not force:
        results.append(
            StepResult(
                category="local_files",
                path=LOCAL_CONFIG_NAME,
                status="ok",
                detail="present",
            )
        )
    elif not lc_src.is_file():
        results.append(
            StepResult(
                category="local_files",
                path=LOCAL_CONFIG_NAME,
                status="skipped",
                detail="not present in main checkout",
            )
        )
    elif check:
        results.append(
            StepResult(
                category="local_files",
                path=LOCAL_CONFIG_NAME,
                status="warning",
                detail="Present in main checkout but not copied to worktree",
            )
        )
    elif dry_run:
        results.append(
            StepResult(
                category="local_files",
                path=LOCAL_CONFIG_NAME,
                status="would_update" if lc_dst.exists() else "would_create",
                detail=f"Would copy from {lc_src}",
            )
        )
    else:
        existed = lc_dst.exists()
        shutil.copy2(lc_src, lc_dst)
        results.append(
            StepResult(
                category="local_files",
                path=LOCAL_CONFIG_NAME,
                status="updated" if existed else "created",
                detail="copied from main",
            )
        )

    return results


def _check_or_install_hooks(
    worktree_root: Path,
    *,
    install_hooks: bool,
    dry_run: bool,
) -> StepResult:
    script = worktree_root / "tools" / "dev" / "install_git_hooks.py"
    if not script.is_file():
        return StepResult(
            category="git_hooks",
            path="tools/dev/install_git_hooks.py",
            status="skipped",
            detail="hook installer script not present",
        )
    if _run_git(worktree_root, "rev-parse", "--git-path", "hooks") is None:
        return StepResult(
            category="git_hooks",
            path="git/hooks/pre-push",
            status="skipped",
            detail="not inside a git repository",
        )

    if install_hooks:
        if dry_run:
            return StepResult(
                category="git_hooks",
                path="git/hooks/pre-push",
                status="would_update",
                detail="Would run tools/dev/install_git_hooks.py",
            )
        proc = subprocess.run(
            [sys.executable, "-I", str(script), "--root", str(worktree_root)],
            cwd=worktree_root,
            capture_output=True,
            text=True,
            check=False,
        )
        output = (proc.stdout or proc.stderr or "").strip()
        return StepResult(
            category="git_hooks",
            path="git/hooks/pre-push",
            status="ok" if proc.returncode == 0 else "warning",
            detail=output or f"exit {proc.returncode}",
        )

    proc = subprocess.run(
        [sys.executable, "-I", str(script), "--status", "--root", str(worktree_root)],
        cwd=worktree_root,
        capture_output=True,
        text=True,
        check=False,
    )
    output = (proc.stdout or proc.stderr or "").strip()
    return StepResult(
        category="git_hooks",
        path="git/hooks/pre-push",
        status="ok" if proc.returncode == 0 else "warning",
        detail=output or ("installed" if proc.returncode == 0 else "not installed (run --install-hooks)"),
    )


def _clean_worktree(
    worktree_root: Path,
    *,
    dry_run: bool,
    only_override: bool,
) -> list[StepResult]:
    results: list[StepResult] = []

    # 1. override.cfg
    override_path = worktree_root / OVERRIDE_CFG_NAME
    if override_path.exists() or is_junction_or_symlink(override_path):
        if dry_run:
            results.append(StepResult("user_dir", OVERRIDE_CFG_NAME, "would_remove", "Would remove override.cfg"))
        else:
            override_path.unlink()
            results.append(StepResult("user_dir", OVERRIDE_CFG_NAME, "removed", "removed override.cfg"))
    else:
        results.append(StepResult("user_dir", OVERRIDE_CFG_NAME, "ok", "already absent"))

    if only_override:
        return results

    # 2. .godot/imported (ONLY if junction or symlink; NEVER touch a real directory or main's files!)
    wt_imported = worktree_root / IMPORTED_REL
    imported_str = IMPORTED_REL.as_posix()
    if is_junction_or_symlink(wt_imported):
        if dry_run:
            results.append(
                StepResult("godot_cache", imported_str, "would_remove", "Would safely unlink junction/symlink")
            )
        else:
            remove_dir_link_safely(wt_imported)
            results.append(
                StepResult("godot_cache", imported_str, "removed", "unlinked junction/symlink (main untouched)")
            )
    elif wt_imported.exists():
        results.append(
            StepResult(
                "godot_cache",
                imported_str,
                "skipped",
                "Real directory (not a link); leaving untouched to prevent data loss",
            )
        )
    else:
        results.append(StepResult("godot_cache", imported_str, "ok", "already absent"))

    # 3. Untracked copied .godot metadata files (NEVER touch global_script_class_cache.cfg).
    for name in GODOT_METADATA_FILES:
        rel = Path(".godot") / name
        target = worktree_root / rel
        if target.exists() or is_junction_or_symlink(target):
            if dry_run:
                results.append(StepResult("godot_meta", rel.as_posix(), "would_remove", "Would remove copied metadata"))
            else:
                target.unlink()
                results.append(StepResult("godot_meta", rel.as_posix(), "removed", "removed copied metadata"))

    # 4. Copied/linked native binaries under bin/ (NEVER touch .gdextension files).
    bin_dir = worktree_root / "bin"
    if bin_dir.is_dir():
        for path in sorted(bin_dir.rglob("*")):
            if not path.is_file() and not is_junction_or_symlink(path):
                continue
            if path.suffix.lower() not in NATIVE_BINARY_EXTS:
                continue
            rel_str = path.relative_to(worktree_root).as_posix()
            if dry_run:
                results.append(StepResult("native_bin", rel_str, "would_remove", "Would remove native binary"))
            else:
                path.unlink()
                results.append(StepResult("native_bin", rel_str, "removed", "removed native binary"))

    return results


def _has_failures(results: list[StepResult], *, check: bool) -> bool:
    bad_statuses = {"error", "conflict"}
    if check:
        bad_statuses |= {"missing", "outdated"}
    return any(r.status in bad_statuses for r in results)


def _print_human_report(
    *,
    mode: str,
    worktree_root: Path,
    main_root: Path | None,
    is_main: bool,
    results: list[StepResult],
) -> None:
    slug = worktree_slug(worktree_root)
    print(f"Worktree: {worktree_root} (slug: {slug}, mode: {mode})")
    if main_root is not None:
        role = "main checkout" if is_main else f"linked to main {main_root}"
        print(f"Checkout: {role}")
    print(f"user:// : {isolated_user_data_dir(worktree_root, slug=slug)}")
    for r in results:
        tag = r.status.upper().ljust(12)
        suffix = f" — {r.detail}" if r.detail else ""
        print(f"  [{tag}] {r.path}{suffix}")


def run(args: argparse.Namespace) -> int:
    worktree_root = args.root.resolve()
    slug = worktree_slug(worktree_root)

    if args.env:
        env_vars = isolated_editor_env(worktree_root, slug=slug)
        if args.json:
            payload = {
                "worktree": str(worktree_root),
                "slug": slug,
                "user_data_dir": str(isolated_user_data_dir(worktree_root, slug=slug)),
                "env": env_vars,
            }
            print(json.dumps(payload, indent=2))
        else:
            for key, val in env_vars.items():
                print(f"{key}={val}")
        return 0

    main_root, is_main, discovery_note = discover_worktree_info(worktree_root, args.main_repo)

    # Refuse to overwrite the main checkout's own files unless --check or --override-user-dir.
    if is_main and not args.check and not args.override_user_dir:
        msg = (
            f"Refusing to modify main checkout ({worktree_root}; discovered via {discovery_note}). "
            "Use --check to inspect, --env for isolated editor vars, or --override-user-dir to manage only override.cfg."
        )
        if args.json:
            print(
                json.dumps(
                    {
                        "ok": False,
                        "is_main": True,
                        "worktree": str(worktree_root),
                        "main_repo": str(main_root) if main_root else None,
                        "error": msg,
                        "results": [],
                    },
                    indent=2,
                )
            )
        else:
            print(f"ERROR: {msg}", file=sys.stderr)
        return 2

    if not args.clean and not is_main and (main_root is None or not main_root.is_dir()):
        msg = (
            f"Could not locate main repository checkout (source: {discovery_note}). "
            "Pass --main-repo PATH explicitly."
        )
        if args.json:
            print(
                json.dumps(
                    {
                        "ok": False,
                        "is_main": False,
                        "worktree": str(worktree_root),
                        "main_repo": str(main_root) if main_root else None,
                        "error": msg,
                        "results": [],
                    },
                    indent=2,
                )
            )
        else:
            print(f"ERROR: {msg}", file=sys.stderr)
        return 2

    results: list[StepResult] = []
    if args.clean:
        mode = "clean-dry-run" if args.dry_run else "clean"
        results = _clean_worktree(
            worktree_root,
            dry_run=args.dry_run,
            only_override=is_main and args.override_user_dir,
        )
    elif is_main and args.override_user_dir:
        mode = "override-user-dir-dry-run" if args.dry_run else "override-user-dir"
        results.append(
            _sync_override_cfg(
                worktree_root,
                check=False,
                dry_run=args.dry_run,
                force=args.force,
            )
        )
    elif is_main and args.check:
        mode = "check-main"
        class_cache = worktree_root / CLASS_CACHE_REL
        results.append(
            StepResult(
                "godot_cache",
                CLASS_CACHE_REL.as_posix(),
                "ok" if class_cache.is_file() and not is_junction_or_symlink(class_cache) else "warning",
                "present" if class_cache.is_file() else "missing",
            )
        )
        imported = worktree_root / IMPORTED_REL
        results.append(
            StepResult(
                "godot_cache",
                IMPORTED_REL.as_posix(),
                "ok" if imported.is_dir() else "missing",
                "present in main checkout" if imported.is_dir() else "run Godot --import",
            )
        )
        results.append(_check_or_install_hooks(worktree_root, install_hooks=False, dry_run=True))
    else:
        assert main_root is not None
        mode = "check" if args.check else ("dry-run" if args.dry_run else "setup")
        results.extend(
            _sync_native_binaries(
                worktree_root,
                main_root,
                check=args.check,
                dry_run=args.dry_run,
                force=args.force,
            )
        )
        results.extend(
            _sync_godot_cache(
                worktree_root,
                main_root,
                check=args.check,
                dry_run=args.dry_run,
                force=args.force,
            )
        )
        results.append(
            _sync_override_cfg(
                worktree_root,
                check=args.check,
                dry_run=args.dry_run,
                force=args.force,
            )
        )
        results.extend(
            _sync_local_convenience_files(
                worktree_root,
                main_root,
                check=args.check,
                dry_run=args.dry_run,
                force=args.force,
                copy_local_config=not args.no_local_config,
            )
        )
        results.append(
            _check_or_install_hooks(
                worktree_root,
                install_hooks=args.install_hooks and not args.check,
                dry_run=args.dry_run,
            )
        )

    failed = _has_failures(results, check=args.check)
    if args.json:
        payload = {
            "ok": not failed,
            "mode": mode,
            "is_main": is_main,
            "worktree": str(worktree_root),
            "main_repo": str(main_root) if main_root else None,
            "slug": slug,
            "user_data_dir": str(isolated_user_data_dir(worktree_root, slug=slug)),
            "editor_env": isolated_editor_env(worktree_root, slug=slug),
            "results": [r.to_dict() for r in results],
        }
        print(json.dumps(payload, indent=2))
    else:
        _print_human_report(
            mode=mode,
            worktree_root=worktree_root,
            main_root=main_root,
            is_main=is_main,
            results=results,
        )

    return 1 if failed else 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=__doc__,
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--check", action="store_true", help="Inspect setup without modifying any files.")
    parser.add_argument("--dry-run", action="store_true", help="Preview planned actions without writing.")
    parser.add_argument("--main-repo", type=Path, default=None, help="Explicit path to the main repository checkout.")
    parser.add_argument("--clean", action="store_true", help="Safely remove worktree links, override.cfg, and linked binaries.")
    parser.add_argument("--force", action="store_true", help="Overwrite/relink existing setup files.")
    parser.add_argument("--json", action="store_true", help="Output machine-readable JSON.")
    parser.add_argument(
        "--override-user-dir",
        action="store_true",
        help="Allow writing/cleaning override.cfg even when invoked in the main checkout.",
    )
    parser.add_argument(
        "--env",
        action="store_true",
        help="Print isolated APPDATA/XDG_* environment variables for Godot --editor/--import runs.",
    )
    parser.add_argument(
        "--no-local-config",
        action="store_true",
        help="Do not copy project.local.yaml from the main checkout.",
    )
    parser.add_argument(
        "--install-hooks",
        action="store_true",
        help="Install or update the repo pre-push hook via tools/dev/install_git_hooks.py.",
    )
    parser.add_argument("--root", type=Path, default=REPO_ROOT, help=argparse.SUPPRESS)
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    return run(args)


if __name__ == "__main__":
    sys.exit(main())
