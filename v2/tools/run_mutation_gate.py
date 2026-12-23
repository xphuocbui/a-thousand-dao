#!/usr/bin/env python3
"""Gate 0.5 12-Mutation Real Code/Data Sensitivity Harness.

Creates one isolated temporary scratch git worktree from `oracle-ref-v1`
(default: `../my-game-mutant-gate`), sets it up with `tools/dev/setup_worktree.py`
and copies `bin/windows/fight_core_py.dll`, injects 12 REAL code/data mutations
into `.gd` / `assets/data/*.json` files (resetting the scratch worktree between
mutants via `git checkout -- <file>`), re-runs the REAL Wave 0b exporters with
`TTD_DISABLE_DATA_CACHE=1` writing to temp files, and compares freshly-exported
outputs against the frozen baseline fixtures via `v2/tools/oracle_diff.py`.

Zero JSON self-diffs: never mutates baseline fixtures in memory.
Never touches `../my-game-oracle`.
Always cleans up `../my-game-mutant-gate` safely in a `finally:` block:
runs `setup_worktree.py --clean` first to detach the `.godot/imported` NTFS
junction without traversing into main's `.godot/imported`, then runs
`git worktree remove --force`.

Writes deterministic UTF-8 LF report to:
  v2/tests/sim-oracle-tests/mutation_gate_report.json

Usage:
    python -I v2/tools/run_mutation_gate.py --json
    python -I v2/tools/run_mutation_gate.py --only M01_data_registry_drop,M02_data_dup_key --json
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Any, Callable

TOOLS_DIR = Path(__file__).resolve().parent
REPO_ROOT = TOOLS_DIR.parents[1]
DEFAULT_ORACLE_ROOT = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_MUTANT_WORKTREE = REPO_ROOT.parent / "my-game-mutant-gate"
DEFAULT_ORACLE_REF = "oracle-ref-v1"
FIXTURES_DIR = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "fixtures"
DEFAULT_OUT = REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "mutation_gate_report.json"
ORACLE_DIFF = TOOLS_DIR / "oracle_diff.py"
EXPORT_DATA_SUMMARY = TOOLS_DIR / "export_data_summary.py"
EXPORT_PRIMITIVES = TOOLS_DIR / "export_primitives_oracle.gd"
EXPORT_COMBAT = TOOLS_DIR / "export_combat_oracle.gd"
EXPORT_STEP_REPLAY = TOOLS_DIR / "export_step_replay.gd"
EXPORT_ACTION_VECTORS = TOOLS_DIR / "export_action_vectors.gd"
FIGHT_CORE_PY_DLL_REL = Path("bin") / "windows" / "fight_core_py.dll"


def _find_godot_bin() -> str:
    env_bin = os.environ.get("GODOT", "").strip()
    if env_bin and Path(env_bin).is_file():
        return env_bin
    for candidate in (
        r"C:\Godot\Godot_v4.7.1-stable_win64_console.exe",
        r"C:\Godot\Godot_v4.7.1-stable_win64.exe",
    ):
        if Path(candidate).is_file():
            return candidate
    for name in ("godot", "godot4"):
        found = shutil.which(name)
        if found:
            return found
    raise FileNotFoundError("Could not locate Godot 4.7.1 executable (set GODOT env var).")


def _read_text_exact(path: Path) -> str:
    with path.open("r", encoding="utf-8", newline="") as fh:
        return fh.read()


def _write_text_exact(path: Path, text: str) -> None:
    with path.open("w", encoding="utf-8", newline="") as fh:
        fh.write(text)


def _replace_once(text: str, old: str, new: str, label: str) -> str:
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{label}: expected exactly 1 match for mutation anchor, found {count}")
    return text.replace(old, new, 1)


def _git_cmd(cwd: Path, *args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        ["git", "-C", str(cwd), *args],
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )


def _setup_scratch_worktree(wt_path: Path, ref: str, oracle_root: Path) -> None:
    if wt_path.resolve() == oracle_root.resolve():
        raise RuntimeError(f"Refusing to use frozen oracle worktree as scratch worktree: {wt_path}")
    if wt_path.exists():
        raise RuntimeError(
            f"Scratch worktree path already exists: {wt_path}. Remove it manually with `git worktree remove` first."
        )

    add_proc = _git_cmd(REPO_ROOT, "worktree", "add", "--detach", str(wt_path), ref)
    if add_proc.returncode != 0:
        raise RuntimeError(f"git worktree add failed: {add_proc.stderr.strip() or add_proc.stdout.strip()}")

    setup_script = wt_path / "tools" / "dev" / "setup_worktree.py"
    if not setup_script.is_file():
        raise RuntimeError(f"Missing setup_worktree.py inside {wt_path}")
    setup_proc = subprocess.run(
        [sys.executable, "-I", str(setup_script), "--no-world-cache", "--no-local-config"],
        cwd=wt_path,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if setup_proc.returncode != 0:
        raise RuntimeError(
            f"setup_worktree.py failed (rc={setup_proc.returncode}): "
            f"{setup_proc.stderr.strip() or setup_proc.stdout.strip()}"
        )

    src_dll = REPO_ROOT / FIGHT_CORE_PY_DLL_REL
    if not src_dll.is_file():
        src_dll = oracle_root / FIGHT_CORE_PY_DLL_REL
    if not src_dll.is_file():
        raise RuntimeError(f"Missing {FIGHT_CORE_PY_DLL_REL} in both main and oracle root")
    dst_dll = wt_path / FIGHT_CORE_PY_DLL_REL
    dst_dll.parent.mkdir(parents=True, exist_ok=True)
    if not dst_dll.is_file() or dst_dll.stat().st_size != src_dll.stat().st_size:
        shutil.copy2(src_dll, dst_dll)


def _teardown_scratch_worktree(wt_path: Path) -> None:
    if not wt_path.exists():
        return
    # Detach NTFS junction .godot/imported BEFORE git worktree remove so main/.godot/imported is untouched.
    setup_script = wt_path / "tools" / "dev" / "setup_worktree.py"
    if setup_script.is_file():
        clean_proc = subprocess.run(
            [sys.executable, "-I", str(setup_script), "--clean"],
            cwd=wt_path,
            capture_output=True,
            text=True,
            encoding="utf-8",
            check=False,
        )
        if clean_proc.returncode != 0:
            print(
                f"WARN: setup_worktree.py --clean returned {clean_proc.returncode}: {clean_proc.stderr.strip()}",
                file=sys.stderr,
            )
    else:
        imported = wt_path / ".godot" / "imported"
        if imported.exists() or os.path.islink(imported):
            try:
                os.rmdir(imported)
            except OSError as exc:
                print(f"WARN: could not unlink {imported}: {exc}", file=sys.stderr)

    # Also ensure copied fight_core_py.dll is removed cleanly (single file unlink) before worktree removal.
    dst_dll = wt_path / FIGHT_CORE_PY_DLL_REL
    if dst_dll.is_file():
        try:
            dst_dll.unlink()
        except OSError:
            pass

    rm_proc = _git_cmd(REPO_ROOT, "worktree", "remove", "--force", str(wt_path))
    if rm_proc.returncode != 0:
        raise RuntimeError(
            f"git worktree remove --force {wt_path} failed: {rm_proc.stderr.strip() or rm_proc.stdout.strip()}"
        )
    if wt_path.exists():
        raise RuntimeError(f"Scratch worktree still exists after git worktree remove: {wt_path}")


def _reset_worktree_file(wt_path: Path, rel_path: str) -> None:
    proc = _git_cmd(wt_path, "checkout", "--", rel_path)
    if proc.returncode != 0:
        raise RuntimeError(f"git checkout -- {rel_path} failed: {proc.stderr.strip()}")


# ---------------------------------------------------------------------------
# 12 real code/data mutators targeting files inside `../my-game-mutant-gate`
# ---------------------------------------------------------------------------

def _apply_m01_data_registry_drop(wt_path: Path) -> str:
    fp = wt_path / "assets" / "data" / "world_provinces.json"
    txt = _read_text_exact(fp)
    marker = '"provinces": ['
    m_idx = txt.find(marker)
    if m_idx < 0:
        raise RuntimeError("world_provinces.json missing '\"provinces\": ['")
    obj_start = txt.find("{", m_idx + len(marker))
    if obj_start < 0:
        raise RuntimeError("world_provinces.json missing first province object")
    depth = 0
    in_str = False
    esc = False
    obj_end = -1
    for i in range(obj_start, len(txt)):
        ch = txt[i]
        if esc:
            esc = False
            continue
        if in_str:
            if ch == "\\":
                esc = True
            elif ch == '"':
                in_str = False
            continue
        if ch == '"':
            in_str = True
        elif ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                obj_end = i
                break
    if obj_end < 0:
        raise RuntimeError("Could not find end of first province object in world_provinces.json")
    dropped = json.loads(txt[obj_start : obj_end + 1])
    cut_end = obj_end + 1
    while cut_end < len(txt) and txt[cut_end] in " \t\r\n,":
        if txt[cut_end] == ",":
            cut_end += 1
            while cut_end < len(txt) and txt[cut_end] in " \t\r\n":
                cut_end += 1
            break
        cut_end += 1
    mut = txt[:obj_start] + txt[cut_end:]
    parsed = json.loads(mut)
    if len(parsed["provinces"]) != 704:
        raise RuntimeError(f"Expected 704 provinces after drop, got {len(parsed['provinces'])}")
    _write_text_exact(fp, mut)
    return f"Dropped province id={dropped.get('id')} ({dropped.get('key')}) from assets/data/world_provinces.json (705 -> {len(parsed['provinces'])})"


def _apply_m02_data_dup_key(wt_path: Path) -> str:
    fp = wt_path / "assets" / "data" / "combat_effects.json"
    txt = _read_text_exact(fp)
    mut = _replace_once(
        txt,
        '  "schema_version": 1,',
        '  "schema_version": 1,\n  "schema_version": 1,',
        "M02_data_dup_key",
    )
    _write_text_exact(fp, mut)
    return "Injected duplicate top-level JSON key 'schema_version' into assets/data/combat_effects.json"


def _apply_m03_text_norm_vi_d(wt_path: Path) -> str:
    fp = wt_path / "src" / "core" / "text_norm.gd"
    txt = _read_text_exact(fp)
    mut = _replace_once(txt, '\t"đ": "d",', '\t"đ": "đ",', "M03_text_norm_vi_d")
    _write_text_exact(fp, mut)
    return 'Broke Vietnamese đ->d fold in src/core/text_norm.gd (_VI_FOLD_MAP["đ"] left as "đ")'


def _apply_m04_breakdown_math(wt_path: Path) -> str:
    fp = wt_path / "src" / "core" / "math" / "breakdown.gd"
    txt = _read_text_exact(fp)
    mut = _replace_once(
        txt,
        "\ttotal = _norm_zero(total + v)",
        "\ttotal = _norm_zero(total + v + 1.0)",
        "M04_breakdown_math",
    )
    _write_text_exact(fp, mut)
    return "Corrupted Breakdown.add() in src/core/math/breakdown.gd (+1.0 bias per additive step)"


def _apply_m05_combat_way_dmg_more_100x(wt_path: Path) -> str:
    fp = wt_path / "assets" / "data" / "combat_effects.json"
    txt = _read_text_exact(fp)
    anchor = (
        '"id": "eff:Endure and Strike Back",\n'
        '          "on": "hit_stopped",\n'
        '          "limit": {\n'
        '            "cooldown": 0.8\n'
        '          },\n'
        '          "do": [\n'
        '            {\n'
        '              "mod": {\n'
        '                "dmg_more": 0.03,'
    )
    replacement = anchor.replace('"dmg_more": 0.03,', '"dmg_more": 3.0,')
    # Preserve CRLF if present in file.
    if "\r\n" in txt:
        anchor_crlf = anchor.replace("\n", "\r\n")
        replacement_crlf = replacement.replace("\n", "\r\n")
        mut = _replace_once(txt, anchor_crlf, replacement_crlf, "M05_combat_way_dmg_more_100x")
    else:
        mut = _replace_once(txt, anchor, replacement, "M05_combat_way_dmg_more_100x")
    _write_text_exact(fp, mut)
    return 'Reverted Way effect "Endure and Strike Back" dmg_more 0.03 -> 3.0 (100x scale bug) in assets/data/combat_effects.json'


def _apply_m06_combat_not_run_executed(wt_path: Path) -> str:
    fp = wt_path / "assets" / "data" / "combat_effects.json"
    txt = _read_text_exact(fp)
    nl = "\r\n" if "\r\n" in txt else "\n"
    anchor = (
        f'    "A Word in Time": {{{nl}'
        f'      "rule": "Helping NPCs removes 3 heart demon.",{nl}'
        f'      "source": "The Way",{nl}'
        f'      "hosts": [{nl}'
        f'        "dao"{nl}'
        f'      ],{nl}'
        f'      "host_dao": [{nl}'
        f'        "su"{nl}'
        f'      ],{nl}'
        f'      "not_run": true,{nl}'
    )
    replacement = anchor.replace(f'      "not_run": true,{nl}', "")
    mut = _replace_once(txt, anchor, replacement, "M06_combat_not_run_executed")
    _write_text_exact(fp, mut)
    return 'Removed "not_run": true guard from "A Word in Time" in assets/data/combat_effects.json'


def _apply_m07_tribulation_p_keep(wt_path: Path) -> str:
    fp = wt_path / "src" / "gameplay" / "tribulation" / "tribulation_runner.gd"
    txt = _read_text_exact(fp)
    old = (
        "\tvar settled_keys: Dictionary = {}\n"
        '\tvar usages: Array = Array(tk_result.get("slotted_talisman_usages", [])).duplicate()\n'
        "\tusages.sort_custom(\n"
        "\t\tfunc(u1, u2):\n"
        '\t\t\tvar f1: bool = bool(u1.get("free_slot", false))\n'
        '\t\t\tvar f2: bool = bool(u2.get("free_slot", false))\n'
        "\t\t\tif f1 != f2:\n"
        "\t\t\t\treturn not f1 and f2\n"
        '\t\t\treturn int(u1.get("slot", 0)) < int(u2.get("slot", 0))'
    )
    new = (
        "\tvar settled_keys: Dictionary = {}\n"
        '\tvar usages: Array = Array(tk_result.get("slotted_talisman_usages", [])).duplicate()\n'
        "\tusages.sort_custom(\n"
        "\t\tfunc(u1, u2):\n"
        '\t\t\tvar f1: bool = bool(u1.get("free_slot", false))\n'
        '\t\t\tvar f2: bool = bool(u2.get("free_slot", false))\n'
        "\t\t\tif f1 != f2:\n"
        "\t\t\t\treturn f1 and not f2\n"
        '\t\t\treturn int(u1.get("slot", 0)) > int(u2.get("slot", 0))'
    )
    if "\r\n" in txt:
        mut = _replace_once(txt, old.replace("\n", "\r\n"), new.replace("\n", "\r\n"), "M07_tribulation_p_keep")
    else:
        mut = _replace_once(txt, old, new, "M07_tribulation_p_keep")
    _write_text_exact(fp, mut)
    return "Reversed settle_talismans p_keep draw order in src/gameplay/tribulation/tribulation_runner.gd"


def _apply_m08_world_ticker_step_order(wt_path: Path) -> str:
    fp = wt_path / "src" / "gameplay" / "world" / "world_ticker.gd"
    txt = _read_text_exact(fp)
    nl = "\r\n" if "\r\n" in txt else "\n"
    ties_block = (
        f"\t# --- S8b: NPC Relationships ---{nl}"
        f"\tnews.append_array(TieTick.run(_gd, _db, abs_season)){nl}"
        f'\tif do_trace: trace.append("S8b_ties"){nl}'
        f"\tif do_prof:{nl}"
        f'\t\tprof["S8b_ties"] = Time.get_ticks_usec() - t0{nl}'
        f"\t\tt0 = Time.get_ticks_usec(){nl}"
        f'\tif do_hook: active_hook.call("S8b_ties", _db, rng, hook_ctx){nl}{nl}'
    )
    if txt.count(ties_block) != 1:
        raise RuntimeError(f"M08_world_ticker_step_order: expected 1 S8b_ties block, found {txt.count(ties_block)}")
    agency_anchor = f"\t# --- S8.3: All-Agent NPC Agency, Travel & Co-Location Encounters (ADR-0017 Decision 5.1) ---{nl}"
    if txt.count(agency_anchor) != 1:
        raise RuntimeError(f"M08_world_ticker_step_order: expected 1 S8_3_agency anchor, found {txt.count(agency_anchor)}")
    mut = txt.replace(ties_block, "", 1)
    mut = mut.replace(agency_anchor, ties_block + agency_anchor, 1)
    _write_text_exact(fp, mut)
    return "Moved S8b_ties execution and hook ahead of S8_3_agency in src/gameplay/world/world_ticker.gd"


def _apply_m09_money_ledger_leak(wt_path: Path) -> str:
    fp = wt_path / "src" / "gameplay" / "economy" / "money_ledger.gd"
    txt = _read_text_exact(fp)
    mut = _replace_once(
        txt,
        "\tb.burned[cause] = float(b.burned.get(cause, 0.0)) + amount",
        "\tb.burned[cause] = float(b.burned.get(cause, 0.0)) + maxf(0.0, amount - 1.0)",
        "M09_money_ledger_leak",
    )
    _write_text_exact(fp, mut)
    return "Injected 1.0 LT bookkeeping leak in MoneyLedger.book_burned() in src/gameplay/economy/money_ledger.gd"


def _apply_m10_refinery_fuel_fee(wt_path: Path) -> str:
    fp = wt_path / "src" / "gameplay" / "crafting" / "refinery.gd"
    txt = _read_text_exact(fp)
    nl = "\r\n" if "\r\n" in txt else "\n"
    old = f"\tif not ef_fail.is_empty():{nl}\t\treturn ef_fail{nl}\tif _gd.artifact_base(base_id).is_empty():"
    new = f"\tif not ef_fail.is_empty():{nl}\t\treturn ef_fail{nl}\tif false and _gd.artifact_base(base_id).is_empty():"
    mut = _replace_once(txt, old, new, "M10_refinery_fuel_fee")
    _write_text_exact(fp, mut)
    return "Bypassed unknown_base pre-guard in Refinery.check() in src/gameplay/crafting/refinery.gd"


def _apply_m11_esc_router_precedence(wt_path: Path) -> str:
    fp = wt_path / "src" / "ui" / "hud" / "esc_router.gd"
    txt = _read_text_exact(fp)
    nl = "\r\n" if "\r\n" in txt else "\n"
    modal_block = (
        f'\tif bool(s.get("modal_open", false)):{nl}'
        f'\t\treturn "modal"{nl}'
    )
    tooltip_anchor = (
        f'\tif bool(s.get("tooltip_first", false)):{nl}'
        f'\t\tif str(s.get("focus", "")) == "tooltip":{nl}'
        f'\t\t\treturn "tooltip"{nl}'
        f'\t\tif bool(s.get("text_input_active", false)):{nl}'
        f'\t\t\treturn "text_blur"{nl}'
        f'\t\tif bool(s.get("tooltip_open", false)):{nl}'
        f'\t\t\treturn "tooltip"{nl}'
        f'\t\tif bool(s.get("confirm_armed", false)):{nl}'
        f'\t\t\treturn "confirm"{nl}'
        f'\t\tif bool(s.get("result_card_open", false)):{nl}'
        f'\t\t\treturn "result_card"{nl}'
        f'\t\treturn "exit"{nl}'
    )
    if txt.count(modal_block) != 1 or txt.count(tooltip_anchor) != 1:
        raise RuntimeError("M11_esc_router_precedence: could not uniquely match modal/tooltip blocks")
    mut = txt.replace(modal_block + tooltip_anchor, tooltip_anchor + modal_block, 1)
    _write_text_exact(fp, mut)
    return "Swapped modal_open below tooltip_first branch in src/ui/hud/esc_router.gd"


def _apply_m12_router_action_dropped(wt_path: Path) -> str:
    fp = wt_path / "src" / "ui" / "greybox" / "map_window_router.gd"
    txt = _read_text_exact(fp)
    mut = _replace_once(txt, '\t"meditate_heart_demon",', "", "M12_router_action_dropped")
    _write_text_exact(fp, mut)
    return 'Dropped "meditate_heart_demon" from _ACT_0 in src/ui/greybox/map_window_router.gd'


# ---------------------------------------------------------------------------
# Baseline slice builders (strictly read-only slices of frozen fixtures)
# ---------------------------------------------------------------------------

def _write_step_replay_slice(src_doc: dict[str, Any], out_path: Path, seed: int, seasons: int) -> None:
    run = next((r for r in src_doc["runs"] if int(r["seed"]) == seed), None)
    if run is None:
        raise RuntimeError(f"Seed {seed} missing from step_replay baseline/output")
    sliced_steps = [s for s in run["steps"] if int(s["seq"]) < seasons]
    payload = {
        "expected_step_order": src_doc["expected_step_order"],
        "steps": sliced_steps,
    }
    out_path.write_text(json.dumps(payload, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def _write_action_family_slice(src_doc: dict[str, Any], out_path: Path, family: str) -> None:
    vectors = [
        {k: v for k, v in row.items() if k != "vector_id"}
        for row in src_doc["vectors"]
        if row["family"] == family
    ]
    out_path.write_text(json.dumps({"vectors": vectors}, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")


def _run_oracle_diff_compare(
    oracle_root: Path,
    expected_path: Path,
    actual_path: Path,
    domain: str,
) -> tuple[int, dict[str, Any]]:
    proc = subprocess.run(
        [
            sys.executable,
            "-I",
            str(ORACLE_DIFF),
            "--oracle-root",
            str(oracle_root),
            "--compare",
            str(expected_path),
            str(actual_path),
            "--domain",
            domain,
            "--json",
        ],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    try:
        payload = json.loads(proc.stdout)
    except json.JSONDecodeError as exc:
        raise RuntimeError(
            f"oracle_diff.py produced non-JSON output (rc={proc.returncode}): {exc}\n"
            f"stdout={proc.stdout}\nstderr={proc.stderr}"
        ) from exc
    return proc.returncode, payload


def _base_env() -> dict[str, str]:
    env = os.environ.copy()
    env["TTD_DISABLE_DATA_CACHE"] = "1"
    return env


def _run_cmd(cmd: list[str], cwd: Path) -> subprocess.CompletedProcess[str]:
    return subprocess.run(
        cmd,
        cwd=cwd,
        env=_base_env(),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        check=False,
    )


def _format_cmd(cmd: list[str]) -> str:
    return " ".join(f'"{c}"' if " " in c else c for c in cmd)


def _esc_router_exporter_cmd(wt_path: Path, out_path: Path) -> list[str]:
    code = "\n".join([
        "import sys",
        "from collections import Counter",
        "from pathlib import Path",
        f"sys.path.insert(0, {str(TOOLS_DIR)!r})",
        "import export_inventories as e",
        f"wt = Path({str(wt_path)!r})",
        f"out = Path({str(out_path)!r})",
        "drift_msg = ''",
        "try:",
        "    e.build_esc_router_truth(wt)",
        "except ValueError as exc:",
        "    drift_msg = str(exc)",
        "esc_rel = 'src/ui/hud/esc_router.gd'",
        "esc_path = wt / esc_rel",
        "body = e._parse_esc_router_body(esc_path)",
        "raw = []",
        "for mask in range(1 << len(e.ESC_BOOL_KEYS)):",
        "    state = {k: bool((mask >> b) & 1) for b, k in enumerate(e.ESC_BOOL_KEYS)}",
        "    for focus in e.ESC_FOCUS_VALUES:",
        "        state['focus'] = focus",
        "        raw.append(e._exec_esc_block(body, 0, 1, state))",
        "outcomes = sorted(set(raw))",
        "idx = {n: i for i, n in enumerate(outcomes)}",
        "payload = {",
        "    'schema_version': 1,",
        "    'source_file': esc_rel,",
        "    'source_sha256': e.sha256_file(esc_path),",
        "    'encoding': 'rows[bool_mask * len(focus_values) + focus_index] -> index into outcomes; bit i of bool_mask is bool_keys[i]',",
        "    'bool_keys': e.ESC_BOOL_KEYS,",
        "    'focus_values': e.ESC_FOCUS_VALUES,",
        "    'outcomes': outcomes,",
        "    'row_count': len(raw),",
        "    'outcome_counts': dict(sorted(Counter(raw).items())),",
        "    'rows': [idx[n] for n in raw],",
        "}",
        "e.write_json_lf(out, payload, compact_keys={'rows'})",
        "if drift_msg:",
        "    print('UPSTREAM_DRIFT:', drift_msg, file=sys.stderr)",
        "    raise SystemExit(1)",
    ])
    return [sys.executable, "-I", "-c", code]


def _actions_inventory_exporter_cmd(wt_path: Path, out_path: Path) -> list[str]:
    code = (
        "import sys; from pathlib import Path; "
        f"sys.path.insert(0, {str(TOOLS_DIR)!r}); "
        "import export_inventories as e; "
        f"e.write_json_lf(Path({str(out_path)!r}), e.build_actions_inventory(Path({str(wt_path)!r})))"
    )
    return [sys.executable, "-I", "-c", code]


MutantSpec = dict[str, Any]


def _build_mutant_specs() -> list[MutantSpec]:
    return [
        {
            "id": "M01_data_registry_drop",
            "domain": "Data (registry drop)",
            "file": "assets/data/world_provinces.json",
            "apply": _apply_m01_data_registry_drop,
            "kind": "data_summary",
            "fixture": "data_summary.json",
            "diff_domain": "exact",
            "expect_exporter_fail": False,
        },
        {
            "id": "M02_data_dup_key",
            "domain": "Data (duplicate JSON key)",
            "file": "assets/data/combat_effects.json",
            "apply": _apply_m02_data_dup_key,
            "kind": "data_summary",
            "fixture": "data_summary.json",
            "diff_domain": "exact",
            "expect_exporter_fail": True,
            "expected_error_substr": "DuplicateKeyError",
        },
        {
            "id": "M03_text_norm_vi_d",
            "domain": "TextNorm (Vietnamese đ fold)",
            "file": "src/core/text_norm.gd",
            "apply": _apply_m03_text_norm_vi_d,
            "kind": "godot_primitives",
            "fixture": "primitives_vectors.json",
            "diff_domain": "exact",
            "expect_exporter_fail": False,
        },
        {
            "id": "M04_breakdown_math",
            "domain": "Breakdown math",
            "file": "src/core/math/breakdown.gd",
            "apply": _apply_m04_breakdown_math,
            "kind": "godot_primitives",
            "fixture": "primitives_vectors.json",
            "diff_domain": "pure_math",
            "expect_exporter_fail": False,
        },
        {
            "id": "M05_combat_way_dmg_more_100x",
            "domain": "Combat (Way dmg_more 100x)",
            "file": "assets/data/combat_effects.json",
            "apply": _apply_m05_combat_way_dmg_more_100x,
            "kind": "godot_combat",
            "fixture": "combat_vectors.json",
            "diff_domain": "combat_trace",
            "expect_exporter_fail": False,
        },
        {
            "id": "M06_combat_not_run_executed",
            "domain": "Combat (not_run skip guard)",
            "file": "assets/data/combat_effects.json",
            "apply": _apply_m06_combat_not_run_executed,
            "kind": "godot_combat",
            "fixture": "combat_vectors.json",
            "diff_domain": "combat_trace",
            "expect_exporter_fail": False,
            "note": (
                "Follow-up finding: mutating `if lib.get('not_run'):` in "
                "src/gameplay/combat/fight/build_file_compiler.gd:1013 returned diff_rc=0 because "
                "export_combat_oracle.gd:732 checks `str(um).contains('not run')` without matching "
                "the effect name (another message in bfc.unmodelled satisfies it vacuously). "
                "Removing `\"not_run\": true` from \"A Word in Time\" in assets/data/combat_effects.json "
                "IS caught directly by export_combat_oracle.gd -> oracle_diff.py."
            ),
        },
        {
            "id": "M07_tribulation_p_keep",
            "domain": "Tribulation (p_keep draw order)",
            "file": "src/gameplay/tribulation/tribulation_runner.gd",
            "apply": _apply_m07_tribulation_p_keep,
            "kind": "godot_combat",
            "fixture": "combat_vectors.json",
            "diff_domain": "combat_trace",
            "expect_exporter_fail": False,
        },
        {
            "id": "M08_world_ticker_step_order",
            "domain": "WorldTicker (S8b_ties vs S8_3_agency)",
            "file": "src/gameplay/world/world_ticker.gd",
            "apply": _apply_m08_world_ticker_step_order,
            "kind": "godot_step_replay",
            "fixture": "step_replay_deltas.json",
            "diff_domain": "exact",
            "expect_exporter_fail": False,
            "allow_exporter_nonzero_with_output": True,
        },
        {
            "id": "M09_money_ledger_leak",
            "domain": "MoneyLedger (1.0 LT burn leak)",
            "file": "src/gameplay/economy/money_ledger.gd",
            "apply": _apply_m09_money_ledger_leak,
            "kind": "godot_step_replay",
            "fixture": "step_replay_deltas.json",
            "diff_domain": "money_ledger",
            "expect_exporter_fail": False,
        },
        {
            "id": "M10_refinery_fuel_fee",
            "domain": "Refinery (check() guard)",
            "file": "src/gameplay/crafting/refinery.gd",
            "apply": _apply_m10_refinery_fuel_fee,
            "kind": "godot_action_vectors",
            "fixture": "action_vectors.json",
            "family": "crafting_refining_talismans",
            "diff_domain": "exact",
            "expect_exporter_fail": False,
            "note": (
                "Gap noted: action_vectors.json currently contains only refusal vectors "
                "(v020..v026 with '__bad_base__' / 'i_missing') for crafting_refining_talismans, "
                "so reverting commit 64b8fa496's _quote_gp_kiln() dan_lo fuel+fee affordability branch "
                "is not exercised by export_action_vectors.gd. This mutant injects a real bug in "
                "Refinery.check() (src/gameplay/crafting/refinery.gd) that IS exercised by "
                "export_action_vectors.gd -> oracle_diff.py."
            ),
        },
        {
            "id": "M11_esc_router_precedence",
            "domain": "EscRouter (modal vs tooltip)",
            "file": "src/ui/hud/esc_router.gd",
            "apply": _apply_m11_esc_router_precedence,
            "kind": "esc_router",
            "fixture": "esc_router_truth.json",
            "diff_domain": "exact",
            "expect_exporter_fail": False,
            "allow_exporter_nonzero_with_output": True,
        },
        {
            "id": "M12_router_action_dropped",
            "domain": "MapWindowRouter (_ACT_0 action drop)",
            "file": "src/ui/greybox/map_window_router.gd",
            "apply": _apply_m12_router_action_dropped,
            "kind": "actions_inventory",
            "fixture": "actions_inventory.json",
            "diff_domain": "exact",
            "expect_exporter_fail": False,
        },
    ]


def _exporter_command(spec: MutantSpec, godot_bin: str, wt_path: Path, out_path: Path) -> list[str]:
    kind = spec["kind"]
    if kind == "data_summary":
        return [
            sys.executable,
            "-I",
            str(EXPORT_DATA_SUMMARY),
            "--oracle-root",
            str(wt_path),
            "--out",
            str(out_path),
        ]
    if kind == "godot_primitives":
        return [
            godot_bin,
            "--headless",
            "--path",
            str(wt_path),
            "--script",
            str(EXPORT_PRIMITIVES),
            "--",
            "--out",
            str(out_path),
        ]
    if kind == "godot_combat":
        return [
            godot_bin,
            "--headless",
            "--path",
            str(wt_path),
            "--script",
            str(EXPORT_COMBAT),
            "--",
            "--out",
            str(out_path),
        ]
    if kind == "godot_step_replay":
        return [
            godot_bin,
            "--headless",
            "--path",
            str(wt_path),
            "--script",
            str(EXPORT_STEP_REPLAY),
            "--",
            "--out",
            str(out_path),
            "--seeds",
            "11",
            "--seasons",
            "2",
            "--skip-observer",
            "--skip-inertness",
        ]
    if kind == "godot_action_vectors":
        return [
            godot_bin,
            "--headless",
            "--path",
            str(wt_path),
            "--script",
            str(EXPORT_ACTION_VECTORS),
            "--",
            "--out",
            str(out_path),
            "--family",
            str(spec["family"]),
        ]
    if kind == "esc_router":
        return _esc_router_exporter_cmd(wt_path, out_path)
    if kind == "actions_inventory":
        return _actions_inventory_exporter_cmd(wt_path, out_path)
    raise ValueError(f"Unknown exporter kind: {kind!r}")


def _run_one_mutant(
    spec: MutantSpec,
    godot_bin: str,
    wt_path: Path,
    oracle_root: Path,
    tmp_dir: Path,
) -> dict[str, Any]:
    t0 = time.monotonic()
    rel_file = str(spec["file"])
    apply_fn: Callable[[Path], str] = spec["apply"]
    actual_out = tmp_dir / f"{spec['id']}.json"

    _reset_worktree_file(wt_path, rel_file)
    try:
        mutation_desc = apply_fn(wt_path)
        diff_proc = _git_cmd(wt_path, "diff", "--unified=1", "--", rel_file)
        diff_text = diff_proc.stdout
        if not diff_text.strip():
            raise RuntimeError(f"{spec['id']}: git diff was empty after applying mutation to {rel_file}")

        cmd = _exporter_command(spec, godot_bin, wt_path, actual_out)
        exp_proc = _run_cmd(cmd, REPO_ROOT)
        exp_rc = exp_proc.returncode
        exp_err_tail = (exp_proc.stderr or exp_proc.stdout or "").strip()[-600:]

        oracle_rc: int | None = None
        unexpected_diffs = 0
        first_diff_path = ""
        first_diff_reason = ""
        caught = False

        if spec.get("expect_exporter_fail"):
            err_substr = str(spec.get("expected_error_substr", ""))
            combined = (exp_proc.stderr or "") + "\n" + (exp_proc.stdout or "")
            caught = exp_rc != 0 and (err_substr == "" or err_substr in combined)
            first_diff_reason = f"exporter failed rc={exp_rc}: {exp_err_tail.splitlines()[-1] if exp_err_tail else ''}"
        elif (exp_rc == 0 or (spec.get("allow_exporter_nonzero_with_output") and actual_out.is_file())) and actual_out.is_file():
            fixture_path = FIXTURES_DIR / str(spec["fixture"])
            cmp_expected = fixture_path
            cmp_actual = actual_out

            if spec["kind"] == "godot_step_replay":
                base_doc = json.loads(fixture_path.read_text(encoding="utf-8"))
                act_doc = json.loads(actual_out.read_text(encoding="utf-8"))
                cmp_expected = tmp_dir / f"{spec['id']}_expected_slice.json"
                cmp_actual = tmp_dir / f"{spec['id']}_actual_slice.json"
                _write_step_replay_slice(base_doc, cmp_expected, seed=11, seasons=2)
                _write_step_replay_slice(act_doc, cmp_actual, seed=11, seasons=2)
            elif spec["kind"] == "godot_action_vectors":
                base_doc = json.loads(fixture_path.read_text(encoding="utf-8"))
                act_doc = json.loads(actual_out.read_text(encoding="utf-8"))
                cmp_expected = tmp_dir / f"{spec['id']}_expected_slice.json"
                cmp_actual = tmp_dir / f"{spec['id']}_actual_slice.json"
                _write_action_family_slice(base_doc, cmp_expected, str(spec["family"]))
                _write_action_family_slice(act_doc, cmp_actual, str(spec["family"]))

            oracle_rc, diff_payload = _run_oracle_diff_compare(
                oracle_root,
                cmp_expected,
                cmp_actual,
                str(spec["diff_domain"]),
            )
            unexpected_diffs = int(diff_payload.get("unexpected_diffs", 0))
            diffs = diff_payload.get("diffs", [])
            if diffs:
                first = diffs[0]
                first_diff_path = str(first.get("path", ""))
                first_diff_reason = (
                    f"{first_diff_path} ({first.get('kind')}): "
                    f"expected={first.get('expected')!r} actual={first.get('actual')!r}"
                )
            caught = oracle_rc == 1 and diff_payload.get("ok") is False and unexpected_diffs >= 1
        else:
            first_diff_reason = f"exporter failed unexpectedly (rc={exp_rc}, out_exists={actual_out.is_file()}): {exp_err_tail}"
            caught = False
    finally:
        _reset_worktree_file(wt_path, rel_file)

    elapsed_ms = int((time.monotonic() - t0) * 1000)
    entry: dict[str, Any] = {
        "id": spec["id"],
        "domain": spec["domain"],
        "mutated_file": rel_file,
        "mutation": mutation_desc,
        "diff_applied": diff_text.strip(),
        "exporter_command": _format_cmd(cmd),
        "exporter_exit_code": exp_rc,
        "oracle_diff_domain": spec["diff_domain"],
        "oracle_diff_exit_code": oracle_rc,
        "unexpected_diffs": unexpected_diffs,
        "first_diff_path": first_diff_path,
        "first_diff_reason": first_diff_reason,
        "caught": caught,
        "elapsed_ms": elapsed_ms,
    }
    if exp_rc != 0 and exp_err_tail:
        entry["exporter_error"] = exp_err_tail
    if spec.get("note"):
        entry["note"] = spec["note"]
    return entry


def run_suite(
    oracle_root: Path,
    wt_path: Path,
    oracle_ref: str,
    only_ids: set[str] | None = None,
) -> dict[str, Any]:
    t0 = time.monotonic()
    godot_bin = _find_godot_bin()
    specs = _build_mutant_specs()
    if only_ids is not None:
        specs = [s for s in specs if s["id"] in only_ids]
        if not specs:
            raise ValueError(f"No mutants matched --only={sorted(only_ids)}")

    # Ensure frozen oracle worktree is clean and verified BEFORE starting.
    verify_proc = subprocess.run(
        [
            sys.executable,
            "-I",
            str(ORACLE_DIFF),
            "--oracle-root",
            str(oracle_root),
            "--json",
        ],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        encoding="utf-8",
        check=False,
    )
    if verify_proc.returncode != 0:
        raise RuntimeError(
            f"Pre-flight oracle_diff.py manifest verification failed (rc={verify_proc.returncode}): "
            f"{verify_proc.stdout.strip() or verify_proc.stderr.strip()}"
        )

    results: list[dict[str, Any]] = []
    _setup_scratch_worktree(wt_path, oracle_ref, oracle_root)
    try:
        with tempfile.TemporaryDirectory(prefix="v2_real_mut_gate_") as tmp_str:
            tmp_dir = Path(tmp_str)
            for spec in specs:
                print(f"[mutation-gate] running {spec['id']} ({spec['file']})...", file=sys.stderr, flush=True)
                res = _run_one_mutant(spec, godot_bin, wt_path, oracle_root, tmp_dir)
                mark = "CAUGHT" if res["caught"] else "MISSED"
                print(
                    f"[mutation-gate]   -> {mark} exp_rc={res['exporter_exit_code']} "
                    f"diff_rc={res['oracle_diff_exit_code']} diffs={res['unexpected_diffs']} "
                    f"({res['elapsed_ms']}ms)",
                    file=sys.stderr,
                    flush=True,
                )
                results.append(res)
    finally:
        _teardown_scratch_worktree(wt_path)

    caught_count = sum(1 for r in results if r["caught"])
    total = len(results)
    ok = caught_count == total
    elapsed_ms = int((time.monotonic() - t0) * 1000)
    return {
        "schema_version": 1,
        "gate": "Gate 0.5 12-Mutation Real Code/Data Oracle Sensitivity Proof",
        "method": "real_scratch_worktree_code_data_injection_and_exporter_rerun",
        "oracle_ref": oracle_ref,
        "godot_bin": godot_bin,
        "ok": ok,
        "caught": caught_count,
        "total": total,
        "summary": f"{caught_count}/{total} caught",
        "elapsed_ms": elapsed_ms,
        "mutants": results,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Run Gate 0.5 real code/data 12-mutation oracle gate.")
    parser.add_argument("--oracle-root", type=Path, default=DEFAULT_ORACLE_ROOT)
    parser.add_argument("--worktree", type=Path, default=DEFAULT_MUTANT_WORKTREE)
    parser.add_argument("--oracle-ref", default=DEFAULT_ORACLE_REF)
    parser.add_argument("--only", default="", help="Comma-separated mutant IDs to run.")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    parser.add_argument("--json", action="store_true", dest="as_json")
    args = parser.parse_args(argv)

    only_ids = {x.strip() for x in args.only.split(",") if x.strip()} if args.only else None
    report = run_suite(
        args.oracle_root.resolve(),
        args.worktree.resolve(),
        args.oracle_ref,
        only_ids=only_ids,
    )
    if only_ids is None:
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")

    if args.as_json:
        print(json.dumps(report, indent=2, ensure_ascii=False))
    else:
        status = "PASS" if report["ok"] else "FAIL"
        print(f"[{status}] Gate 0.5 real mutation suite: {report['summary']} ({report['elapsed_ms']}ms)")
        for m in report["mutants"]:
            mark = "CAUGHT" if m["caught"] else "MISSED"
            print(
                f"  [{mark}] {m['id']} exp_rc={m['exporter_exit_code']} "
                f"diff_rc={m['oracle_diff_exit_code']} diffs={m['unexpected_diffs']}: {m['first_diff_reason']}"
            )
    return 0 if report["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
