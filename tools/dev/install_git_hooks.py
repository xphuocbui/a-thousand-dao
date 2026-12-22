#!/usr/bin/env python3
"""Installs the pre-push hook: tools/check.py, then Git LFS's own upload step.

    python -I tools/dev/install_git_hooks.py            install, or update an older copy
    python -I tools/dev/install_git_hooks.py --status   say what is installed, change nothing
    python -I tools/dev/install_git_hooks.py --remove   back to Git LFS's own hook

Git keeps hooks in the shared .git folder, so this covers every worktree of the repository. A checkout whose branch
has no tools/check.py pushes as before. A pre-push hook this script does not know is left alone.

Exit codes: 0 done, 1 an unknown hook is in the way (or --status: not installed).
"""
from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCE = Path(__file__).resolve().parent / "pre-push"
OURS = "tools/dev/install_git_hooks.py"


STOCK_LFS_HOOK = (
    "#!/bin/sh\n"
    'command -v git-lfs >/dev/null 2>&1 || { printf >&2 "\\n%s\\n\\n" '
    '"This repository is configured for Git LFS but \'git-lfs\' was not found on your path. '
    "If you no longer wish to use Git LFS, remove this hook by deleting the 'pre-push' file in the hooks directory "
    '(set by \'core.hookspath\'; usually \'.git/hooks\')."; exit 2; }\n'
    'git lfs pre-push "$@"\n'
)


def hooks_dir(root: Path) -> Path:
    """Where git looks for hooks: core.hooksPath if set, else the shared .git/hooks."""
    found = subprocess.run(["git", "rev-parse", "--git-path", "hooks"], cwd=root, capture_output=True, text=True, check=True)
    return (root / found.stdout.strip()).resolve()


def read_hook(path: Path) -> str:
    return path.read_text(encoding="utf-8").replace("\r\n", "\n") if path.exists() else ""


def lfs_only(_hook: str = "") -> str:
    """Git LFS's canonical stock pre-push hook."""
    return STOCK_LFS_HOOK


def is_stock_lfs_hook(hook: str) -> bool:
    """Return True if `hook` is a stock Git LFS pre-push hook (both newer `printf >&2` and older `echo >&2` forms)."""
    lines = [line.strip() for line in hook.replace("\r\n", "\n").splitlines() if line.strip()]
    if len(lines) < 3 or lines[0] != "#!/bin/sh":
        return False
    body = [line for line in lines[1:] if not line.startswith("#")]
    if len(body) != 2:
        return False
    check_line, exec_line = body
    if exec_line != 'git lfs pre-push "$@"':
        return False
    if not check_line.startswith("command -v git-lfs >/dev/null 2>&1 || { "):
        return False
    if "printf >&2" not in check_line and "echo >&2" not in check_line:
        return False
    return "Git LFS" in check_line and check_line.endswith("exit 2; }")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--status", action="store_true")
    parser.add_argument("--remove", action="store_true")
    parser.add_argument("--root", type=Path, default=ROOT, help=argparse.SUPPRESS)
    args = parser.parse_args()

    target = hooks_dir(args.root) / "pre-push"
    wanted = read_hook(SOURCE)
    stock = lfs_only(wanted)
    current = read_hook(target)

    if args.status:
        state = "installed" if current == wanted else "an older copy" if OURS in current else "not installed"
        print(f"{target}: {state}")
        return 0 if current == wanted else 1
    if current and OURS not in current and not is_stock_lfs_hook(current):
        print(f"{target} holds a hook this script does not know. Add these lines to it by hand:\n\n{wanted}", file=sys.stderr)
        return 1
    new = stock if args.remove else wanted
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(new.encode("utf-8"))
    target.chmod(0o755)
    print(f"{target}: " + ("back to Git LFS's own hook" if args.remove else "runs tools/check.py before every push"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
