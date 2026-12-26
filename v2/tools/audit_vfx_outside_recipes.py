#!/usr/bin/env python3
"""Audit VFX code in frozen Godot fight_vfx_layer.gd that sits outside assets/data/vfx_recipes.json.

Reads from the frozen oracle worktree (default: ../my-game-oracle):
  - assets/data/vfx_recipes.json
  - src/ui/fight/fight_vfx_layer.gd
  - src/ui/fight/shaders/*.gdshader

Writes:
  - v2/tests/sim-oracle-tests/fixtures/vfx_census.json

Usage:
  python -I v2/tools/audit_vfx_outside_recipes.py
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_ORACLE = REPO_ROOT.parent / "my-game-oracle"
DEFAULT_OUT = (
    REPO_ROOT / "v2" / "tests" / "sim-oracle-tests" / "fixtures" / "vfx_census.json"
)

FUNC_DEF_RE = re.compile(r"^(?:static\s+)?func\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(")
CONST_DEF_RE = re.compile(r"^const\s+([A-Za-z_][A-Za-z0-9_]*)\b")
RES_SHADER_RE = re.compile(r"res://[^\s\"']+\.gdshader")
RES_VFX_PATH_RE = re.compile(r"res://assets/vfx/[^\s\"']+")
RES_ANY_ASSET_RE = re.compile(r"res://assets/[^\s\"']+")
COLOR_CTOR_RE = re.compile(r"\bColor\s*\(")
MATCH_CASE_STR_RE = re.compile(r'^\s+"([a-z0-9_:-]+)"(?:\s*,\s*"([a-z0-9_:-]+)")*\s*:')
HARDCODED_ART_CALL_RE = re.compile(r'\b(?:art_id|recipe_id)\s*(?:==|!=)\s*"([^"]+)"')
HARDCODED_BOSS_CALL_RE = re.compile(r'\bboss_id\s*(?:==|!=)\s*"([^"]+)"')
HARDCODED_WARD_CALL_RE = re.compile(r'\bward_id\s*(?:==|!=)\s*"([^"]+)"')

RECIPE_INTERPRETER_FUNCS = frozenset(
    {
        "configure",
        "recipe_for",
        "_execute_recipe",
        "_execute_non_attack_recipe",
        "_apply_beat_visual",
        "_apply_prop_visual",
        "_eval_bolt_path",
        "_step_pending_impacts",
        "_resolve_recipe_colors",
        "_normalize_recipe",
        "_recipe_color",
        "_recipe_float",
        "_recipe_str",
        "_pick_recipe",
    }
)


def classify_function(name: str, body: str) -> str:
    """Bucket a fight_vfx_layer.gd function into recipe-interpreter vs outside-recipe categories."""
    if name in RECIPE_INTERPRETER_FUNCS or (
        "recipe" in name and not name.startswith("_spawn_archetype")
    ):
        return "recipe_driven_interpreter"
    if "archetype" in name:
        return "archetype_choreography"
    if "signature" in name:
        return "bespoke_signature_art"
    if "rig" in name or "temple_bell" in name or "cleanse_" in name or "curse_" in name:
        return "bespoke_rig_assembly"
    if "tribulation" in name or "boss_" in name:
        return "tribulation_boss_special"
    if (
        "ward" in name
        or "companion" in name
        or "stance" in name
        or "status_" in name
        or "buff_" in name
        or "charge_" in name
        or "persistent_" in name
    ):
        return "companion_ward_status_stance"
    if (
        name.startswith("_spawn_")
        or name.startswith("resolve_")
        or "flipbook" in name
        or "ribbon" in name
        or "beam" in name
        or "bolt" in name
        or "cutin" in name
        or "mist" in name
        or "dao_casting" in name
    ):
        return "shader_primitive_spawners"
    if (
        name.startswith("play_")
        or name.startswith("set_")
        or name.startswith("clear")
        or name.startswith("preload_")
        or name.startswith("_step_")
        or name.startswith("_process")
        or name in ("_init", "_exit_tree", "_ready", "sync_battle_momentum", "sync_hp_ratios")
    ):
        return "combat_juice_and_lifecycle"
    if "color" in name or "colour" in name or "tint" in name or "palette" in name:
        return "color_and_accessibility_helpers"
    if "recipe" in body and len(body.splitlines()) <= 40:
        return "recipe_helpers"
    return "helpers_and_other"


def collect_json_strings(obj: Any, out: set[str]) -> None:
    if isinstance(obj, str):
        if obj.startswith("res://assets/"):
            out.add(obj)
    elif isinstance(obj, dict):
        for v in obj.values():
            collect_json_strings(v, out)
    elif isinstance(obj, list):
        for v in obj:
            collect_json_strings(v, out)


def analyze(oracle_root: Path) -> dict[str, Any]:
    recipes_path = oracle_root / "assets" / "data" / "vfx_recipes.json"
    layer_path = oracle_root / "src" / "ui" / "fight" / "fight_vfx_layer.gd"
    shaders_dir = oracle_root / "src" / "ui" / "fight" / "shaders"

    recipes = json.loads(recipes_path.read_text(encoding="utf-8"))
    layer_text = layer_path.read_text(encoding="utf-8")
    lines = layer_text.splitlines()

    # 1. Summarize vfx_recipes.json
    recipe_assets: set[str] = set()
    collect_json_strings(recipes, recipe_assets)
    recipe_vfx_assets = {p for p in recipe_assets if p.startswith("res://assets/vfx/")}

    archetype_names = sorted(
        a["id"] if isinstance(a, dict) and "id" in a else str(a)
        for a in recipes.get("archetypes", [])
    )
    art_ids = set(recipes.get("arts", {}).keys())
    ward_ids = set(recipes.get("wards", {}).keys())
    talisman_ids = set(recipes.get("talismans", {}).keys())
    boss_ids = set(recipes.get("tribulation_bosses", {}).keys())
    special_ids = set(recipes.get("special", {}).keys())

    # 2. Parse fight_vfx_layer.gd top-level declarations and functions
    code_lines = 0
    comment_lines = 0
    blank_lines = 0
    consts: list[str] = []
    shader_consts: list[str] = []
    prop_tex_consts: list[str] = []
    for raw in lines:
        st = raw.strip()
        if not st:
            blank_lines += 1
        elif st.startswith("#"):
            comment_lines += 1
        else:
            code_lines += 1
        cm = CONST_DEF_RE.match(raw)
        if cm:
            cname = cm.group(1)
            consts.append(cname)
            if cname.startswith("SHADER_"):
                shader_consts.append(cname)
            elif cname.startswith("PROP_TEX_"):
                prop_tex_consts.append(cname)

    funcs: list[dict[str, Any]] = []
    cur_name: str | None = None
    cur_start = 0
    for idx, raw in enumerate(lines, 1):
        fm = FUNC_DEF_RE.match(raw)
        if fm:
            if cur_name is not None:
                body = "\n".join(lines[cur_start - 1 : idx - 1])
                funcs.append(
                    {
                        "name": cur_name,
                        "start_line": cur_start,
                        "end_line": idx - 1,
                        "loc": idx - cur_start,
                        "category": classify_function(cur_name, body),
                    }
                )
            cur_name = fm.group(1)
            cur_start = idx
    if cur_name is not None:
        body = "\n".join(lines[cur_start - 1 :])
        funcs.append(
            {
                "name": cur_name,
                "start_line": cur_start,
                "end_line": len(lines),
                "loc": len(lines) - cur_start + 1,
                "category": classify_function(cur_name, body),
            }
        )

    cat_loc: Counter[str] = Counter()
    cat_count: Counter[str] = Counter()
    for fn in funcs:
        cat_loc[fn["category"]] += fn["loc"]
        cat_count[fn["category"]] += 1

    total_func_loc = sum(fn["loc"] for fn in funcs)
    recipe_loc = cat_loc["recipe_driven_interpreter"] + cat_loc["recipe_helpers"]
    outside_recipe_func_loc = total_func_loc - recipe_loc
    preamble_loc = len(lines) - total_func_loc

    # 3. Inspect shader coverage
    layer_shaders = sorted(set(RES_SHADER_RE.findall(layer_text)))
    disk_shaders = sorted(
        f"res://src/ui/fight/shaders/{p.name}"
        for p in shaders_dir.glob("*.gdshader")
    ) if shaders_dir.is_dir() else []
    shaders_only_on_disk = sorted(set(disk_shaders) - set(layer_shaders))

    # 4. Inspect asset references inside fight_vfx_layer.gd vs vfx_recipes.json
    layer_vfx_assets = set(RES_VFX_PATH_RE.findall(layer_text))
    layer_only_vfx_assets = sorted(layer_vfx_assets - recipe_vfx_assets)
    recipe_only_vfx_assets = sorted(recipe_vfx_assets - layer_vfx_assets)
    shared_vfx_assets = sorted(layer_vfx_assets & recipe_vfx_assets)

    # 5. Inspect hardcoded IDs / string dispatch outside recipes
    hardcoded_art_eq = sorted(set(HARDCODED_ART_CALL_RE.findall(layer_text)))
    hardcoded_boss_eq = sorted(set(HARDCODED_BOSS_CALL_RE.findall(layer_text)))
    hardcoded_ward_eq = sorted(set(HARDCODED_WARD_CALL_RE.findall(layer_text)))

    # Also detect string literals inside bespoke functions that match known recipe IDs.
    def quoted_ids_in_func(target_name: str) -> list[str]:
        found_fn = next((f for f in funcs if f["name"] == target_name), None)
        if not found_fn:
            return []
        seg = "\n".join(lines[found_fn["start_line"] - 1 : found_fn["end_line"]])
        return sorted(set(re.findall(r'"([a-z][a-z0-9_]{2,})"', seg)))

    sig_strings = quoted_ids_in_func("_spawn_signature_attack_choreography")
    sig_art_matches = sorted(set(sig_strings) & art_ids)
    arch_strings = quoted_ids_in_func("_spawn_archetype_choreography")
    arch_matches = sorted(set(arch_strings) & set(archetype_names))

    # Extract parametric signature choreography keys (path_style / volley_pattern / head_style / etc.).
    sig_fn = next((f for f in funcs if f["name"] == "_spawn_signature_attack_choreography"), None)
    sig_param_keys: list[str] = []
    if sig_fn:
        sig_seg = "\n".join(lines[sig_fn["start_line"] - 1 : sig_fn["end_line"]])
        sig_param_keys = sorted(set(re.findall(r'sig\.get\("([^"]+)"', sig_seg)))

    # Count match-arm string labels inside archetype choreography and rig builders
    match_arm_counts: dict[str, int] = {}
    for target in (
        "_spawn_archetype_choreography",
        "_spawn_signature_attack_choreography",
        "_spawn_support_rig_assembly",
        "_spawn_curse_rig_by_key",
        "_spawn_cleanse_rig_by_key",
        "_execute_non_attack_recipe",
        "_execute_recipe",
        "_apply_prop_visual",
        "_apply_beat_visual",
    ):
        found_fn = next((f for f in funcs if f["name"] == target), None)
        if not found_fn:
            continue
        seg_lines = lines[found_fn["start_line"] - 1 : found_fn["end_line"]]
        arms = sum(1 for ln in seg_lines if MATCH_CASE_STR_RE.match(ln))
        match_arm_counts[target] = arms

    # Also check how many Color(...) literals sit outside recipe interpreter
    recipe_line_set: set[int] = set()
    for fn in funcs:
        if fn["category"] in ("recipe_driven_interpreter", "recipe_helpers"):
            recipe_line_set.update(range(fn["start_line"], fn["end_line"] + 1))
    color_total = 0
    color_outside_recipe = 0
    for idx, raw in enumerate(lines, 1):
        c = len(COLOR_CTOR_RE.findall(raw))
        color_total += c
        if idx not in recipe_line_set:
            color_outside_recipe += c

    categories_summary: dict[str, dict[str, Any]] = {}
    for cat in sorted(cat_loc.keys(), key=lambda c: -cat_loc[c]):
        categories_summary[cat] = {
            "func_count": cat_count[cat],
            "loc": cat_loc[cat],
            "pct_of_func_loc": round(100.0 * cat_loc[cat] / max(1, total_func_loc), 2),
        }

    top_outside = sorted(
        (fn for fn in funcs if fn["category"] not in ("recipe_driven_interpreter", "recipe_helpers")),
        key=lambda f: -f["loc"],
    )[:25]

    return {
        "schema_version": 1,
        "oracle_root": oracle_root.name,
        "vfx_recipes_summary": {
            "path": "assets/data/vfx_recipes.json",
            "bytes": recipes_path.stat().st_size,
            "schema_version": recipes.get("schema_version"),
            "archetypes_count": len(archetype_names),
            "arts_count": len(art_ids),
            "wards_count": len(ward_ids),
            "talismans_count": len(talisman_ids),
            "tribulation_bosses_count": len(boss_ids),
            "special_count": len(special_ids),
            "referenced_vfx_asset_paths": len(recipe_vfx_assets),
        },
        "fight_vfx_layer_summary": {
            "path": "src/ui/fight/fight_vfx_layer.gd",
            "bytes": layer_path.stat().st_size,
            "total_lines": len(lines),
            "code_lines": code_lines,
            "comment_lines": comment_lines,
            "blank_lines": blank_lines,
            "preamble_loc": preamble_loc,
            "func_count": len(funcs),
            "total_func_loc": total_func_loc,
            "const_count": len(consts),
            "shader_const_count": len(shader_consts),
            "prop_tex_const_count": len(prop_tex_consts),
            "recipe_interpreter_loc": recipe_loc,
            "recipe_interpreter_pct_of_func_loc": round(
                100.0 * recipe_loc / max(1, total_func_loc), 2
            ),
            "outside_recipe_func_loc": outside_recipe_func_loc,
            "outside_recipe_pct_of_func_loc": round(
                100.0 * outside_recipe_func_loc / max(1, total_func_loc), 2
            ),
            "color_ctors_total": color_total,
            "color_ctors_outside_recipe_funcs": color_outside_recipe,
        },
        "categories": categories_summary,
        "shaders": {
            "referenced_in_fight_vfx_layer": layer_shaders,
            "referenced_count": len(layer_shaders),
            "disk_fight_shaders_count": len(disk_shaders),
            "disk_shaders_not_in_fight_vfx_layer": shaders_only_on_disk,
        },
        "vfx_asset_paths_gap": {
            "in_fight_vfx_layer_only_count": len(layer_only_vfx_assets),
            "in_vfx_recipes_only_count": len(recipe_only_vfx_assets),
            "in_both_count": len(shared_vfx_assets),
            "in_fight_vfx_layer_only_sample": layer_only_vfx_assets[:40],
        },
        "hardcoded_outside_recipes": {
            "art_id_comparisons": hardcoded_art_eq,
            "boss_id_comparisons": hardcoded_boss_eq,
            "ward_id_comparisons": hardcoded_ward_eq,
            "signature_choreography_art_id_matches": sig_art_matches,
            "signature_choreography_art_id_match_count": len(sig_art_matches),
            "signature_choreography_param_keys": sig_param_keys,
            "archetype_choreography_archetype_matches": arch_matches,
            "archetype_choreography_archetype_match_count": len(arch_matches),
            "match_arm_counts_by_func": match_arm_counts,
        },
        "top_25_non_recipe_functions": top_outside,
        "migration_takeaway": (
            f"vfx_recipes.json holds the {len(archetype_names)}-archetype metadata table "
            f"({len(art_ids):,} arts, {len(ward_ids):,} wards, {len(talisman_ids):,} talismans, "
            f"{len(boss_ids):,} tribulation bosses), while "
            f"{round(100.0 * outside_recipe_func_loc / max(1, total_func_loc), 1)}% of fight_vfx_layer.gd "
            f"function LOC sits outside the thin recipe interpreter: parametric archetype choreography "
            f"({cat_loc.get('archetype_choreography', 0):,} LOC), parametric signature attack choreography "
            f"({cat_loc.get('bespoke_signature_art', 0):,} LOC driven by {'/'.join(sig_param_keys[:4]) or 'sig params'}), "
            f"bespoke rig assemblies (support/curse/cleanse/temple bell), shader primitive builders, "
            f"status/ward/companion visuals, {color_outside_recipe:,} Color() literals, and "
            f"{len(layer_only_vfx_assets):,} layer-only assets/vfx paths. Wave 3 P4a must port these "
            f"choreography/rig builders into the {len(archetype_names)}-archetype + 1 beat-interpreter TS/WebGL layer."
        ),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit VFX code outside vfx_recipes.json.")
    parser.add_argument("--oracle-root", type=Path, default=DEFAULT_ORACLE)
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args()

    report = analyze(args.oracle_root.resolve())
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")

    s = report["fight_vfx_layer_summary"]
    g = report["vfx_asset_paths_gap"]
    h = report["hardcoded_outside_recipes"]
    print(f"Wrote {args.out}")
    print(f"  fight_vfx_layer.gd: {s['total_lines']} lines, {s['func_count']} funcs, {s['total_func_loc']} func LOC")
    print(
        f"  recipe_interpreter_loc: {s['recipe_interpreter_loc']} ({s['recipe_interpreter_pct_of_func_loc']}%)"
    )
    print(
        f"  outside_recipe_func_loc: {s['outside_recipe_func_loc']} ({s['outside_recipe_pct_of_func_loc']}%)"
    )
    print(
        f"  shaders: {report['shaders']['referenced_count']} in layer / {report['shaders']['disk_fight_shaders_count']} on disk"
    )
    print(
        f"  assets/vfx paths: {g['in_fight_vfx_layer_only_count']} layer-only, "
        f"{g['in_vfx_recipes_only_count']} json-only, {g['in_both_count']} shared"
    )
    print(
        f"  signature art_id matches: {h['signature_choreography_art_id_match_count']}, "
        f"archetype matches: {h['archetype_choreography_archetype_match_count']}"
    )
    print(f"  Color() ctors: {s['color_ctors_outside_recipe_funcs']} outside / {s['color_ctors_total']} total")
    return 0


if __name__ == "__main__":
    sys.exit(main())
