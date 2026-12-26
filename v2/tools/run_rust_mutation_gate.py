#!/usr/bin/env python3
"""Wave 5 Lane 5C — Blueprint §5.3 Gate 4 Real 5-Mutant Rust/TS Mutation Gate.

Creates a clean detached scratch git worktree from `HEAD` (default:
`../my-game-rust-mutant-gate`), NEVER mutating the active repo checkout or
`../my-game-oracle`, verifies unmutated baseline tests pass first, injects
5 real independent Rust/TS mutants one-by-one (asserting non-empty `git diff`
and resetting with `git checkout -- <file>` between each), runs the real
`cargo nextest` / unit test commands, and removes the scratch worktree in
`finally:` via `git worktree remove --force`.

Mutants:
  RM1  MoneyLedger conservation bypass (`sim-state/src/ledger/mod.rs`)
       -> `sim-session::adversarial_fuzz` must turn RED (test failure, not compile error)
  RM2  Auction post-clamp reserve re-check skip — Bug #5 (`sim-world/src/auctions/clearing_settle.rs`)
       -> `sim-world::world_econ_auction_gp` must turn RED
  RM3  Sworn-sibling lethal guard flip — Bug #8 (`sim-story/src/agency/arcs.rs`)
       -> `sim-story::story_engine_events` must turn RED
  RM4  EscRouter branch priority flip (`v2/apps/web/src/ui/shell/esc_router.ts`)
       -> `web test:unit` (all 40,960 truth-table rows) must turn RED
  RM5  TTD2 SHA-256 verification bypass (`v2/crates/sim-session/src/save.rs`)
       -> `sim-oracle-tests::spike_s4` must turn RED

Usage:
    python -I v2/tools/run_rust_mutation_gate.py
    python -I v2/tools/run_rust_mutation_gate.py --out report.json
"""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
from pathlib import Path
from typing import Any, Callable

TOOLS_DIR = Path(__file__).resolve().parent
V2_ROOT = TOOLS_DIR.parent
REPO_ROOT = V2_ROOT.parent
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_WORKTREE = REPO_ROOT.parent / "my-game-rust-mutant-gate"
DEFAULT_TARGET_DIR = (
    Path(os.environ["CARGO_TARGET_DIR"])
    if os.environ.get("CARGO_TARGET_DIR")
    else (V2_ROOT / ".targets" / "slot-mutant")
)
DEFAULT_BUILD_JOBS = 2
CMD_TIMEOUT_S = 600
RUST_COMPILE_ERROR_RE = re.compile(
    r"(?m)(?:^error\[E\d+\]|^error:\s+(?:could not compile|aborting due to|failed to compile|"
    r"no test target named|no bin target named)|linking with )"
)


def _read_exact(path: Path) -> str:
    with path.open("r", encoding="utf-8", newline="") as fh:
        return fh.read()


def _write_exact(path: Path, text: str) -> None:
    with path.open("w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def _replace_once(text: str, old: str, new: str, label: str) -> str:
    nl = "\r\n" if "\r\n" in text else "\n"
    old_n = old.replace("\n", nl)
    new_n = new.replace("\n", nl)
    count = text.count(old_n)
    if count != 1:
        raise RuntimeError(f"{label}: expected exactly 1 match for anchor, found {count}")
    return text.replace(old_n, new_n, 1)


def _git(cwd: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(cwd), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )


def _create_scratch_worktree(wt_path: Path, ref: str, oracle_root: Path) -> str:
    if wt_path.resolve() == oracle_root.resolve():
        raise RuntimeError(f"Refusing to use frozen oracle worktree: {wt_path}")
    if wt_path.resolve() == REPO_ROOT.resolve():
        raise RuntimeError(f"Refusing to use active repo checkout as scratch worktree: {wt_path}")
    if wt_path.exists():
        raise RuntimeError(
            f"Scratch worktree path already exists: {wt_path}. Remove it manually first."
        )
    rev = _git(REPO_ROOT, "rev-parse", ref)
    if rev.returncode != 0:
        raise RuntimeError(f"git rev-parse {ref} failed: {rev.stderr.strip()}")
    commit_sha = rev.stdout.strip()
    add = _git(REPO_ROOT, "worktree", "add", "--detach", str(wt_path), commit_sha)
    if add.returncode != 0:
        raise RuntimeError(f"git worktree add failed: {add.stderr.strip() or add.stdout.strip()}")
    return commit_sha


def _remove_scratch_worktree(wt_path: Path) -> None:
    if not wt_path.exists():
        return
    rm = _git(REPO_ROOT, "worktree", "remove", "--force", str(wt_path))
    if rm.returncode != 0:
        raise RuntimeError(
            f"git worktree remove --force {wt_path} failed: {rm.stderr.strip() or rm.stdout.strip()}"
        )
    if wt_path.exists():
        raise RuntimeError(f"Scratch worktree still exists after removal: {wt_path}")


def _reset_file(wt_path: Path, rel_path: str) -> None:
    proc = _git(wt_path, "checkout", "--", rel_path)
    if proc.returncode != 0:
        raise RuntimeError(f"git checkout -- {rel_path} failed: {proc.stderr.strip()}")
    diff = _git(wt_path, "diff", "--", rel_path)
    if diff.stdout.strip():
        raise RuntimeError(f"File still dirty after reset: {rel_path}")


def _apply_rm1_ledger_mint(wt_path: Path) -> str:
    fp = wt_path / "v2" / "crates" / "sim-state" / "src" / "ledger" / "mod.rs"
    txt = _read_exact(fp)
    mut = _replace_once(
        txt,
        "        self.set_balance(from, new_from);\n        self.set_balance(to, new_to);",
        "        self.set_balance(from, new_from);\n        self.set_balance(to, new_to + 10.0);",
        "RM1_ledger_conservation_bypass",
    )
    _write_exact(fp, mut)
    return "Injected silent +10.0 LT unbooked mint in MoneyLedger::transfer() (ledger/mod.rs)"


def _apply_rm2_auction_reserve(wt_path: Path) -> str:
    fp = wt_path / "v2" / "crates" / "sim-world" / "src" / "auctions" / "clearing_settle.rs"
    txt = _read_exact(fp)
    mut = _replace_once(
        txt,
        "    if winner_id.is_empty() || hammer <= 0 || hammer < reserve {",
        "    if winner_id.is_empty() || hammer <= 0 {",
        "RM2_auction_reserve_recheck_skip",
    )
    _write_exact(fp, mut)
    return "Skipped post-clamp reserve floor re-check (hammer < reserve) in settle_lot() (Bug #5)"


def _apply_rm3_sworn_sibling_guard(wt_path: Path) -> str:
    fp = wt_path / "v2" / "crates" / "sim-story" / "src" / "agency" / "arcs.rs"
    txt = _read_exact(fp)
    mut = _replace_once(
        txt,
        "    let wants_lethal = if req.is_nonlethal_spar || loser_is_player || sworn_protected {",
        "    let wants_lethal = if req.is_nonlethal_spar || loser_is_player || !sworn_protected {",
        "RM3_sworn_sibling_lethal_guard_flip",
    )
    _write_exact(fp, mut)
    return "Flipped sworn_protected -> !sworn_protected lethal guard in resolve_arc_duel() (Bug #8)"


def _apply_rm4_esc_router_flip(wt_path: Path) -> str:
    fp = wt_path / "v2" / "apps" / "web" / "src" / "ui" / "shell" / "esc_router.ts"
    txt = _read_exact(fp)
    nl = "\r\n" if "\r\n" in txt else "\n"
    modal_block = (
        f"  if (input.modal_open) {{{nl}"
        f'    return "modal";{nl}'
        f"  }}{nl}"
    )
    focus_line = f'  const focus = input.focus ?? "";{nl}'
    tooltip_block = (
        f"  if (input.tooltip_first) {{{nl}"
        f'    if (focus === "tooltip") {{{nl}'
        f'      return "tooltip";{nl}'
        f"    }}{nl}"
        f"    if (input.text_input_active) {{{nl}"
        f'      return "text_blur";{nl}'
        f"    }}{nl}"
        f"    if (input.tooltip_open) {{{nl}"
        f'      return "tooltip";{nl}'
        f"    }}{nl}"
        f"    if (input.confirm_armed) {{{nl}"
        f'      return "confirm";{nl}'
        f"    }}{nl}"
        f"    if (input.result_card_open) {{{nl}"
        f'      return "result_card";{nl}'
        f"    }}{nl}"
        f'    return "exit";{nl}'
        f"  }}{nl}"
    )
    target = modal_block + focus_line + tooltip_block
    if txt.count(target) != 1:
        raise RuntimeError(
            f"RM4_esc_router_branch_flip: expected 1 modal_open/tooltip_first block, found {txt.count(target)}"
        )
    replacement = focus_line + tooltip_block + modal_block
    _write_exact(fp, txt.replace(target, replacement, 1))
    return "Swapped modal_open branch below tooltip_first priority branch in routeEsc() (esc_router.ts)"


def _apply_rm5_ttd2_sha256_bypass(wt_path: Path) -> str:
    fp = wt_path / "v2" / "crates" / "sim-session" / "src" / "save.rs"
    txt = _read_exact(fp)
    mut = _replace_once(
        txt,
        "    if actual_hash.as_slice() != expected_hash {",
        "    if false && actual_hash.as_slice() != expected_hash {",
        "RM5_ttd2_sha256_bypass",
    )
    _write_exact(fp, mut)
    return "Disabled SHA-256 checksum comparison in decompress_and_verify_ttd2() (save.rs)"


def _build_mutants() -> list[dict[str, Any]]:
    return [
        {
            "id": "RM1_ledger_conservation_bypass",
            "file": "v2/crates/sim-state/src/ledger/mod.rs",
            "apply": _apply_rm1_ledger_mint,
            "runner": "cargo_nextest",
            "cmd": [
                "cargo",
                "nextest",
                "run",
                "-p",
                "sim-session",
                "--test",
                "adversarial_fuzz",
                "conservation_fuzz_200_random_multi_season_chains",
            ],
            "expect_failure_substrs": ("gap=",),
        },
        {
            "id": "RM2_auction_reserve_recheck_skip",
            "file": "v2/crates/sim-world/src/auctions/clearing_settle.rs",
            "apply": _apply_rm2_auction_reserve,
            "runner": "cargo_nextest",
            "cmd": [
                "cargo",
                "nextest",
                "run",
                "-p",
                "sim-world",
                "--test",
                "world_econ_auction_gp",
                "mutation_bug_5_rechecks_reserve_floor_at_settle_after_sect_clamp",
            ],
            "expect_failure_substrs": ("unsold",),
        },
        {
            "id": "RM3_sworn_sibling_lethal_guard_flip",
            "file": "v2/crates/sim-story/src/agency/arcs.rs",
            "apply": _apply_rm3_sworn_sibling_guard,
            "runner": "cargo_nextest",
            "cmd": [
                "cargo",
                "nextest",
                "run",
                "-p",
                "sim-story",
                "--test",
                "story_engine_events",
                "sworn_siblings_never_kill_each_other_in_arc_duels",
            ],
            "expect_failure_substrs": ("sworn sibling killed",),
        },
        {
            "id": "RM4_esc_router_branch_flip",
            "file": "v2/apps/web/src/ui/shell/esc_router.ts",
            "apply": _apply_rm4_esc_router_flip,
            "runner": "web_test_unit",
            "cmd": ["node", "scripts/test-shell-units.mjs"],
            "expect_failure_substrs": ("EscRouter mismatch",),
        },
        {
            "id": "RM5_ttd2_sha256_bypass",
            "file": "v2/crates/sim-session/src/save.rs",
            "apply": _apply_rm5_ttd2_sha256_bypass,
            "runner": "cargo_nextest",
            "cmd": [
                "cargo",
                "nextest",
                "run",
                "-p",
                "sim-oracle-tests",
                "--test",
                "spike_s4",
                "ttd2_rejects_truncated_and_corrupted_archives",
            ],
            "expect_failure_substrs": (
                "unexpected error: SaveCorrupt",
                "bit-flipped body must fail checksum",
            ),
        },
    ]


def _is_compile_error(runner: str, combined: str) -> bool:
    if runner == "cargo_nextest":
        return RUST_COMPILE_ERROR_RE.search(combined) is not None
    if runner == "web_test_unit":
        return "SyntaxError:" in combined or "ERR_MODULE_NOT_FOUND" in combined
    return False


def _extract_failure_line(output: str, preferred_substrs: tuple[str, ...]) -> str:
    lines = [line.strip() for line in output.splitlines() if line.strip()]
    for preferred in preferred_substrs:
        for line in lines:
            if preferred in line:
                return line[:240]
    for marker in ("FAIL", "AssertionError", "panicked at", "thread '", "error[", "error:"):
        for line in lines:
            if marker in line:
                return line[:240]
    return lines[-1][:240] if lines else ""


def _run_test_cmd(
    wt_path: Path,
    runner: str,
    cmd: list[str],
    env: dict[str, str],
) -> tuple[subprocess.CompletedProcess[str], str]:
    cwd = (wt_path / "v2") if runner == "cargo_nextest" else (wt_path / "v2" / "apps" / "web")
    proc = subprocess.run(
        cmd,
        cwd=cwd,
        env=env,
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=CMD_TIMEOUT_S,
        check=False,
    )
    return proc, f"{proc.stdout}\n{proc.stderr}"


def _run_mutant(
    wt_path: Path,
    spec: dict[str, Any],
    env: dict[str, str],
    baseline_cache: dict[tuple[str, tuple[str, ...]], bool],
    verify_baseline: bool,
) -> dict[str, Any]:
    rel_file = str(spec["file"])
    apply_fn: Callable[[Path], str] = spec["apply"]
    runner = str(spec["runner"])
    cmd = list(spec["cmd"])
    expected_substrs: tuple[str, ...] = tuple(spec["expect_failure_substrs"])
    expected_label = " | ".join(expected_substrs)
    t0 = time.monotonic()

    if verify_baseline:
        cache_key = (runner, tuple(cmd))
        if cache_key not in baseline_cache:
            print(
                f"[mutant-gate] verifying unmutated baseline for {spec['id']} ({' '.join(cmd)})...",
                file=sys.stderr,
                flush=True,
            )
            base_proc, base_combined = _run_test_cmd(wt_path, runner, cmd, env)
            baseline_cache[cache_key] = base_proc.returncode == 0
            if base_proc.returncode != 0:
                base_evidence = _extract_failure_line(base_combined, expected_substrs)
                print(
                    f"[mutant-gate] {spec['id']}: BASELINE FAILED (rc={base_proc.returncode}) — {base_evidence}",
                    file=sys.stderr,
                    flush=True,
                )
                return {
                    "id": spec["id"],
                    "file": rel_file,
                    "description": "unmutated baseline test failed before mutation",
                    "command": " ".join(cmd),
                    "diffBytes": 0,
                    "exitCode": base_proc.returncode,
                    "compileError": _is_compile_error(runner, base_combined),
                    "baselineFailed": True,
                    "expectedFailureMatched": False,
                    "expectedFailureSubstr": expected_label,
                    "caught": False,
                    "evidenceLine": base_evidence,
                    "elapsedSeconds": round(time.monotonic() - t0, 2),
                }
        elif not baseline_cache[cache_key]:
            return {
                "id": spec["id"],
                "file": rel_file,
                "description": "unmutated baseline test failed before mutation",
                "command": " ".join(cmd),
                "diffBytes": 0,
                "exitCode": -1,
                "compileError": False,
                "baselineFailed": True,
                "expectedFailureMatched": False,
                "expectedFailureSubstr": expected_label,
                "caught": False,
                "evidenceLine": "baseline command already failed",
                "elapsedSeconds": round(time.monotonic() - t0, 2),
            }

    description = ""
    diff_bytes = 0
    try:
        description = apply_fn(wt_path)
        diff_proc = _git(wt_path, "diff", "--", rel_file)
        diff_text = diff_proc.stdout
        if not diff_text.strip():
            raise RuntimeError(f"{spec['id']}: git diff was empty after applying mutation to {rel_file}")
        diff_bytes = len(diff_text.encode("utf-8"))

        print(f"[mutant-gate] running {spec['id']} ({' '.join(cmd)})...", file=sys.stderr, flush=True)
        proc, combined = _run_test_cmd(wt_path, runner, cmd, env)
        is_compile_error = _is_compile_error(runner, combined)
        has_expected = any(sub in combined for sub in expected_substrs)
        test_turned_red = proc.returncode != 0 and not is_compile_error
        caught = test_turned_red and has_expected
        failure_evidence = _extract_failure_line(combined, expected_substrs)
        if test_turned_red and not has_expected:
            tail = [ln.strip() for ln in combined.splitlines() if ln.strip()][-12:]
            print(f"[mutant-gate] {spec['id']} raw failure tail: {tail}", file=sys.stderr, flush=True)
        print(
            f"[mutant-gate] {spec['id']}: {'CAUGHT' if caught else 'MISSED'} "
            f"(rc={proc.returncode}, compile_err={is_compile_error}, expected_match={has_expected}, "
            f"{time.monotonic() - t0:.1f}s) — {failure_evidence}",
            file=sys.stderr,
            flush=True,
        )
        return {
            "id": spec["id"],
            "file": rel_file,
            "description": description,
            "command": " ".join(cmd),
            "diffBytes": diff_bytes,
            "exitCode": proc.returncode,
            "compileError": is_compile_error,
            "baselineFailed": False,
            "expectedFailureMatched": has_expected,
            "expectedFailureSubstr": expected_label,
            "caught": caught,
            "evidenceLine": failure_evidence,
            "elapsedSeconds": round(time.monotonic() - t0, 2),
        }
    finally:
        _reset_file(wt_path, rel_file)


def main() -> int:
    parser = argparse.ArgumentParser(description="Run 5-mutant Rust/TS scratch-worktree mutation gate.")
    parser.add_argument("--ref", default="HEAD", help="Git ref to detach scratch worktree from (default: HEAD).")
    parser.add_argument("--worktree", type=Path, default=DEFAULT_WORKTREE, help="Scratch worktree path.")
    parser.add_argument("--target-dir", type=Path, default=DEFAULT_TARGET_DIR, help="CARGO_TARGET_DIR path.")
    parser.add_argument("--jobs", type=int, default=DEFAULT_BUILD_JOBS, help="CARGO_BUILD_JOBS cap.")
    parser.add_argument("--only", default="", help="Optional comma-separated mutant IDs to run.")
    parser.add_argument("--skip-baseline", action="store_true", help="Skip unmutated baseline green checks.")
    parser.add_argument("--out", type=Path, default=None, help="Optional path to write JSON report.")
    args = parser.parse_args()

    wt_path: Path = args.worktree
    target_dir: Path = args.target_dir
    target_dir.mkdir(parents=True, exist_ok=True)

    env = os.environ.copy()
    env["CARGO_TARGET_DIR"] = str(target_dir)
    env["CARGO_BUILD_JOBS"] = str(max(1, args.jobs))
    env["NEXTEST_NO_FAIL_FAST"] = "1"

    t_start = time.monotonic()
    all_mutants = _build_mutants()
    if args.only.strip():
        wanted = {m.strip() for m in args.only.split(",") if m.strip()}
        mutants = [m for m in all_mutants if m["id"] in wanted]
        if not mutants:
            raise SystemExit(f"No mutants matched --only={args.only}")
    else:
        mutants = all_mutants
    results: list[dict[str, Any]] = []
    baseline_cache: dict[tuple[str, tuple[str, ...]], bool] = {}
    commit_sha = ""
    created_worktree = False
    worktree_removed = False
    error_msg: str | None = None

    try:
        commit_sha = _create_scratch_worktree(wt_path, args.ref, DEFAULT_ORACLE_ROOT)
        created_worktree = True
        print(
            f"[mutant-gate] created detached scratch worktree {wt_path} at {commit_sha[:9]} "
            f"(CARGO_TARGET_DIR={target_dir}, CARGO_BUILD_JOBS={env['CARGO_BUILD_JOBS']})",
            file=sys.stderr,
            flush=True,
        )
        for spec in mutants:
            results.append(_run_mutant(wt_path, spec, env, baseline_cache, not args.skip_baseline))
    except Exception as exc:  # noqa: BLE001
        error_msg = str(exc)
        print(f"[mutant-gate] ERROR: {error_msg}", file=sys.stderr, flush=True)
    finally:
        if created_worktree:
            _remove_scratch_worktree(wt_path)
            worktree_removed = not wt_path.exists()

    wt_list_proc = _git(REPO_ROOT, "worktree", "list")
    caught_count = sum(1 for r in results if r.get("caught") is True)
    total_count = len(mutants)
    any_baseline_failed = any(r.get("baselineFailed") is True for r in results)
    ok = (
        error_msg is None
        and created_worktree
        and worktree_removed
        and not any_baseline_failed
        and caught_count == total_count
    )

    report: dict[str, Any] = {
        "ok": ok,
        "baseRef": args.ref,
        "baseCommit": commit_sha,
        "scratchWorktree": str(wt_path),
        "scratchWorktreeRemoved": worktree_removed,
        "cargoTargetDir": str(target_dir),
        "cargoBuildJobs": int(max(1, args.jobs)),
        "baselineFailed": any_baseline_failed,
        "caught": caught_count,
        "total": total_count,
        "elapsedSeconds": round(time.monotonic() - t_start, 2),
        "mutants": results,
        "worktreesAfter": [line for line in wt_list_proc.stdout.splitlines() if line.strip()],
    }
    if error_msg is not None:
        report["error"] = error_msg

    rendered = json.dumps(report, indent=2) + "\n"
    if args.out is not None:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(rendered, encoding="utf-8", newline="\n")

    sys.stdout.write(rendered)
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())
