#!/usr/bin/env python3
"""fight.py: runs a build file on the canonical combat engine.

EMITS OBSERVATIONS, NOT A VERDICT (CLAUDE.md, "Helpers in .claude/scripts/").
It prints what happened in the fights, which caps clipped and what it could not model. Whether that is
good enough is the skill's call.

The fight itself is tools/design/combat_sim/sim.py, the simulator the Combat GDDs cite (one model, not
two). This file only reads a build file, turns it into the simulator's Build and Art records, picks the
enemies and prints the results. It is not the game:
  - crit, evade and stack timers are rolled, so every matchup runs over seeds (default 20, fixed seeds,
    so a run is repeatable)
  - anything a build lists under "unmodelled" is not simulated and is printed back, and any field this
    file does not know stops the run, so a result never looks more complete than it is
  - the constants the simulator uses are checked against the GDD text (--selftest, and on every run)

Usage:
  python fight.py --selftest                 constants against the GDDs, then the simulator's own scenarios
  python fight.py BUILD.json                 the build against its "enemy" (default typical), same realm
  python fight.py BUILD.json --matrix        against typical and top_end, same realm and one and two realms up
  python fight.py BUILD.json --enemy top_end --gap 1 --timeline
  python fight.py BUILD.json --without "Ash Ledger"
                                             the same runs with one piece removed: an art id, a top-level key,
                                             or a dotted key such as keystones.k_burn
Exit codes: 0 ran; 1 a selftest case or a constant failed; 2 bad input.
"""
import argparse
import copy
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def find_root():
    d = HERE
    for _ in range(8):
        if os.path.exists(os.path.join(d, "tools", "design", "combat_sim", "sim.py")):
            return d
        d = os.path.dirname(d)
    return None


ROOT = find_root()
if ROOT is None:
    print("SIM_NOT_FOUND\ttools/design/combat_sim/sim.py was not found above this script")
    sys.exit(2)
sys.path.insert(0, os.path.join(ROOT, "tools", "design", "combat_sim"))
import sim  # noqa: E402
import engine  # noqa: E402  (the fights run here since 2026-11-11; sim.py keeps the #44 record)

REALMS = ["luyen_khi", "truc_co", "ket_dan", "nguyen_anh", "hoa_than"]

# ------------------------------------------------------------------ values the loader uses, each with its GDD text
# (file, anchor text, value). An anchor that is no longer in the file prints CONSTANT_DRIFT and makes every
# result NOT ASSESSED until this table is updated.
CONST = {
    "layer_caps": ("combat.md", "| cap_1 to cap_5 | float | 400 / 300 / 250 / 150 / 100 |", [400, 300, 250, 150, 100]),
    "l1_soft": ("combat.md", "| l1_soft_start, l1_soft_slope | float | 200, 0.5 |", (200, 0.5)),
    "crit_chance_cap": ("combat.md", "| crit_base, crit_chance_cap | float | 0, 0.5 |", 0.5),
    "crit_mult_cap": ("combat.md", "| crit_mult_base, crit_mult_cap | float | 1.5, 3.0 |", 3.0),
    "cooldown_min": ("combat.md", "| cooldown_min | float | 0.5 s |", 0.5),
    "slots_by_realm": ("combat.md", "| slots_by_realm | int | 3 / 4 / 5 / 6 / 7 |", [3, 4, 5, 6, 7]),
    "ward_slots_by_realm": ("combat-defence.md", "| ward_slots_by_realm | int | 1 / 1 / 2 / 3 / 4 |", [1, 1, 2, 3, 4]),
    "ward_slot_sense_step": ("combat-defence.md", "| ward_slot_sense_step | float | 1.75 (1.5–2.0) |", 1.75),
    "art_lint": ("combat.md", "| art_coef_per_cost, art_coef_per_cooldown | float | 24 (", (24, 0.25)),
    "cost_share": ("combat.md", "| cost_share | float | 0.02–0.125 (halved, #44 item B1) |", (0.02, 0.125)),
    "cooldown_range": ("combat.md", "| cooldown | float | 0.5–12 s", (0.5, 12)),
    "fatigue_start": ("combat.md", "| fatigue_start | float | 60 s |", 60.0),
    "fatigue_units": ("combat.md", "| fatigue_units | float | 0.5 (0.25–1.0) |", 0.5),
    "fatigue_pow": ("combat.md", "| fatigue_pow | float | 2 (2–3) |", 2.0),
    "health_units": ("combat.md", "| health_units | float | 48–104, default 64", 64),
    "qi_units": ("combat.md", "| qi_units | float | 18–36, default 26 |", 26),
    "regen_base": ("combat.md", "| regen_base | float | 0.035", 0.035),
    "regen_k": ("combat.md", "| regen_k | float | 0.08 |", 0.08),
    "suppression": ("combat.md", "| s_g | float | 0 / 0.10 / 0.25 / 0.50 / 0.75 |", [0, 0.10, 0.25, 0.50, 0.75]),
    "typical_M": ("combat.md", "| Core Formation | 447 | 5.48 |", [3.273, 4.19, 5.48, 7.37, 8.96]),
    "topend_M": ("combat.md", "| Deity Transformation | 1,172 | 8.96 | re-derive | 7.0 | 325 |", [103, 148, 210, 256, 325]),
    "common_ward": ("combat-defence.md", "the Common Ward is 342.5 points", 342.5),
    "drain_44": ("combat-defence.md", "×0.2 with #44 (the Common Ward 1.64 → 0.328)", 0.2),
    "typical_ws": ("combat-defence.md", "| Nascent Soul | 62.5 | 557 |", [30.8, 37.9, 47.9, 62.5, 84.1]),
    "typical_block": ("combat-defence.md", "| Core Formation | 16.4 / 10.9 |", [15.0, 15.7, 16.4, 17.7, 19.2]),
    "default_ward": ("combat-defence.md", "all 60 points (stops 37.5 %) at drain 0.40", (60, 0.40)),
    "block_unit": ("combat-defence.md", "0.0631 / 0.2031 / 0.6672 / 2.254 / 6.883", [0.0631, 0.2031, 0.6672, 2.254, 6.883]),
    "defence_layer_caps": ("combat-defence.md", "| cap_2 to cap_5 | float | 300 / 250 / 150 / 100 | data file (`defence_layer_caps`)", [300, 250, 150, 100]),
    "w_ref": ("combat-defence.md", "| w_ref | float | 2.587 |", 2.587),
    "layer_gear_scale": ("combat-defence.md", "| layer_gear_scale | float | 0.47 |", 0.47),
    "ward_gear_scale": ("combat-defence.md", "| ward_gear_scale | float | 0.30 |", 0.30),
    "heal_lint_ratio": ("combat-defence.md", "| heal_lint_ratio | float | 1.4", 1.4),
}
C = {k: v[2] for k, v in CONST.items()}

# The simulator's own knobs must hold the same values (it has no anchors of its own)
SIM_KNOBS = {"fatigue_start": C["fatigue_start"], "fatigue_units": C["fatigue_units"], "fatigue_pow": C["fatigue_pow"],
             "health_mult": C["health_units"] / 16, "regen_base": C["regen_base"], "regen_k": C["regen_k"],
             "drain_scale": C["drain_44"], "cost_scale": 0.5, "ward_mult": 1.25}


def check_constants():
    """Prints one CONSTANT_DRIFT line per anchor the GDDs no longer hold, and one SIM_DRIFT per knob."""
    ok = True
    texts = {}
    for key, (fname, anchor, _) in CONST.items():
        path = os.path.join(ROOT, "design", "gdd", fname)
        if fname not in texts:
            if not os.path.exists(path):
                print("CONSTANTS_NOT_CHECKED\t%s not found" % path)
                return False
            with open(path, encoding="utf-8") as f:
                texts[fname] = f.read()
        if anchor not in texts[fname]:
            print("CONSTANT_DRIFT\t%s\tanchor not in %s: %s" % (key, fname, anchor))
            ok = False
    for k, v in SIM_KNOBS.items():
        if abs(sim.K[k] - v) > 1e-9:
            print("SIM_DRIFT\t%s\tsim.py has %s, the GDDs say %s" % (k, sim.K[k], v))
            ok = False
    if list(sim.U) != [6.31, 15.85, 39.81, 100.0, 251.19] or [round(x, 4) for x in sim.BLOCK_UNIT] != C["block_unit"] \
            or list(sim.SUPP) != C["suppression"]:
        print("SIM_DRIFT\tU, BLOCK_UNIT or SUPP in sim.py differ from the GDDs")
        ok = False
    print("constants_verified\t%s" % ("all" if ok else "NO"))
    return ok


# ------------------------------------------------------------------ layer arithmetic (Combat Formulas B; Defence A0)
def offence_M(x, notes, who):
    """Combat Formulas B. x = [x1..x5] in points. Returns M and notes cap hits."""
    caps = C["layer_caps"]
    start, slope = C["l1_soft"]
    x = list(x) + [0] * (5 - len(x))
    x1 = max(-90.0, x[0])
    x1e = x1 if x1 <= start else start + slope * (x1 - start)
    if x1 > start:
        notes.append("soft_knee\t%s\tL1 %.1f counts as %.1f past +%d" % (who, x1, x1e, start))
    m = 1 + min(x1e, caps[0]) / 100
    if x1e > caps[0]:
        notes.append("cap_hit\t%s\tL1 %.1f over cap %d" % (who, x1e, caps[0]))
    for i in range(1, 5):
        if x[i] > caps[i]:
            notes.append("cap_hit\t%s\tL%d %.1f over cap %d" % (who, i + 1, x[i], caps[i]))
        m *= 1 + min(max(0.0, x[i]), caps[i]) / 100
    return m


def defence_layers(y, notes, who):
    """Combat Defence & Healing Formulas A0: four layers, the same caps as L2-L5."""
    caps = C["defence_layer_caps"]
    y = list(y) + [0] * (4 - len(y))
    m = 1.0
    for i in range(4):
        if y[i] > caps[i]:
            notes.append("cap_hit\t%s\tlayer %d %.1f over cap %d" % (who, i + 2, y[i], caps[i]))
        m *= 1 + min(max(0.0, y[i]), caps[i]) / 100
    return m


# ------------------------------------------------------------------ the build file
TOP_KEYS = {"name", "realm", "layers", "crit", "n_body", "n_qi", "art_speed_pct", "art_cost_pct",
            "art_cost_health_pct", "regen_bonus_pp", "health_regen_pp", "healing_pct", "evade_pct",
            "accuracy_pct", "gain_on_hit_pct", "leech_qi_pct", "leech_health_pct", "ward", "body", "cleanse",
            "keystones", "curses", "purity", "bonus_slots", "max_companions", "arts", "enemy", "enemy_overrides", "unmodelled",
            "_comment", "effects", "counters", "companions", "shields", "basic_speed_pct", "opening_haste_pct", "pill",
            "tech_layers", "tech_effects", "meters",
            "basic_coef_add", "timer_resist_pct", "ward_bill_pct", "refusals", "divine_sense", "soul_res_pct",
            "x_soul", "tam_ma", "resist", "boss", "tags", "states", "techniques", "items", "reserved",
            "stack_eff", "stack_dur", "wards", "pierce_pct", "stage_mult", "tree_effects", "tree_lines_on_sheet",
            "counts", "stack_alias", "no_ward", "diagram_always", "phu_bao", "life",
            "free_slots", "prep_choices", "alt_arts", "chosen_tag", "combat_belt", "side_trees",
            "art_guards", "plain_order",
            "_free_slots", "_free_slots_cd_rules", "_body_l3_floor", "_unscoped_to_scope", "_body_as_L3", "_carried_ground", "_sky_array", "_incomplete_sets",
            "_disable_full_set", "_weapon_count", "_sword_count", "_qi_max_bonus_pct", "_art_tag_grant"}
FREE_SLOT_KINDS = {"talisman", "artifact_active", "escape", "pill", "feint", "palm"}
WARD_KEYS = {"model", "payload", "drain_base", "ws_base", "we", "layers", "block", "shield_prep_pts"}
BODY_KEYS = {"block", "resistance", "shield", "layers"}
ART_KEYS = {"id", "c_art", "cost_share", "cooldown", "element", "kind", "buff", "debuff", "c_heal",
            "qi_restore", "cleanse", "x", "_comment", "tags", "guards", "statuses", "split", "soul_pct",
            "soul_part", "bypass", "pool", "convert", "hp_cost", "charges", "group", "steps", "empower",
            "escape", "movements", "movement_counter",
            "is_talisman", "talisman_tier", "talisman_stock", "talisman_ward_s", "talisman_ward_dur",
            "talisman_cleanse_share", "talisman_cleanse_curses", "talisman_template", "talisman_free_slot",
            "talisman_cost_cd_mult", "free_slot_kind",
            "extra_elements", "is_common_rolled", "has_user_guard", "adapted_copy"}
MAX_CTX_TAGS = 24
CLEANSE_KEYS = {"per_pulse", "fee_share", "share"}
KEYSTONES = {f for f in sim.Build.__dataclass_fields__ if f.startswith("k_")}
CURSES = {"withering": "curse_wither", "stagnation": "curse_stagnate"}
ELEMENTS = {"", "fire", "water", "earth", "metal", "wood", "thunder", "wind", "ice", "dark"}


class BadInput(Exception):
    pass


def check_keys(d, allowed, where):
    if not isinstance(d, dict):
        raise BadInput("%s must be an object" % where)
    extra = sorted(set(d) - allowed)
    if extra:
        raise BadInput("UNKNOWN_FIELD\t%s: %s. Allowed: %s. Put what the simulator cannot express in "
                       "\"unmodelled\"" % (where, ", ".join(extra), ", ".join(sorted(allowed))))


# ------------------------------------------------------------------ the art library and technique catalogue
# A build may name library pieces instead of copying them (2026-11-11):
#   "arts": [{"lib": "<art id>"}]      -> the art record from design/arts/family-*.json or part-*.json (every
#                                         authored art since 2026-11-14), its effects, counters, states
#   "techniques": ["<technique id>"]   -> the technique's passives from design/techniques/catalogue-*.json, as one
#                                         always-on Effect "tech:<id>" (so --without tech:<id> tests it)
#   "items": ["<item id>"]             -> a named item from design/items/catalogue-*.json (2026-11-12): its plain
#                                         modifiers as one always-on Effect "item:<id>"; its arts become library
#                                         arts (slot them with {"lib": "<art id>"}); its wards, reserve shares and
#                                         Effects are listed as unmodelled (write an Effect into "effects" to run it).
#                                         Item arts and the common arts of design/items/common-arts.json are also
#                                         library arts.
LIB_ART_KEYS = ART_KEYS - {"x", "_comment", "extra_elements", "is_common_rolled", "has_user_guard", "adapted_copy"}
# How a Character's modifier keys reach a fight: one copy in assets/data/combat_engine.json CHARACTER_MODS, shared
# with the Godot FighterCompiler (user decision 2026-11-14). Same tables as before, now read from the data:
#   PASSIVE_MOD: GDD passive key -> (engine mod key, factor to the engine's unit)
#   OUT_OF_FIGHT: character keys with no part in a fight (cultivation, luck, toxicity, slot count): skipped silently
#   CTX_MODS: mods read per art or hit (engine.art_ctx), so their scopes hold
#   STATIC: stats that change the build itself (pools, body shield, ward strength and efficiency, divine sense, stack
#           effect and duration); apply_static() folds them into the build file before loading
#   ELEMENT_EN / DTYPE_TAG: scope tags naming an element or a damage type
_CM = engine._C["CHARACTER_MODS"]
ELEMENT_EN = dict(_CM["scope_element"])
DTYPE_TAG = dict(_CM["scope_dtype"])
PASSIVE_MOD = {k: (v[0], v[1]) for k, v in _CM["passive"].items()}
OUT_OF_FIGHT = set(_CM["out_of_fight"])
CTX_MODS = set(_CM["ctx_mods"])
STATIC = set(_CM["static"])
EL_ID = ELEMENT_EN
_LIB = {}
_EFFLIB = {}
_SIDE_TREES = None


def side_trees_data():
    """assets/data/dao_do_side_trees.json (Đạo Đồ Side-Trees, m2-gd-007)."""
    global _SIDE_TREES
    if _SIDE_TREES is None:
        path = os.path.join(HERE, "..", "..", "..", "assets", "data", "dao_do_side_trees.json")
        _SIDE_TREES = json.load(open(path, encoding="utf-8")) if os.path.exists(path) else {}
    return _SIDE_TREES


def effects_library():
    """assets/data/combat_effects.json (was tools/design/combat_sim/effects_library.json until 2026-11-14, ADR-0001
    decision 3): engine forms of named Effects, by short name. Both engines read it."""
    if not _EFFLIB:
        path = os.path.join(HERE, "..", "..", "..", "assets", "data", "combat_effects.json")
        if os.path.exists(path):
            _EFFLIB.update(json.load(open(path, encoding="utf-8"))["effects"])
    return _EFFLIB


BASE_ELEMENTS = ("fire", "water", "earth", "metal", "wood")


def build_counts(d):
    """The compile-time counts a library Effect may multiply by (Đạo Đồ Effects, 2026-11-20): the build file's own
    "counts" (empty_extra_slots, carried_sword, root_elements: the game's FighterCompiler fills them) plus
    empty_art_slots (the realm's art slots less the arts) and art_elements (distinct base elements among the arts)."""
    out = dict(d.get("counts", {}) or {})
    arts = d.get("arts", [])
    r = realm_index(d.get("realm", 0))
    max_art_slots = max(1, C["slots_by_realm"][r] + int(d.get("bonus_slots", 0)))
    out.setdefault("empty_art_slots", max(0, max_art_slots - len(arts)))
    out.setdefault("art_elements", len({a.get("element", "") for a in arts if isinstance(a, dict)} & set(BASE_ELEMENTS)))
    out.setdefault("weapon_count", int(d.get("_weapon_count", 0)))
    out.setdefault("sword_count", int(out["carried_sword"]) if "carried_sword" in out else int(d.get("_sword_count", 0)))
    out.setdefault("incomplete_sets", min(3, max(0, int(d.get("_incomplete_sets", 0)))))
    return out


def _lib_count(spec, worn, counts=None):
    """The compile-time multiplier of a library Effect: worn items by first role, or by an art tag (less `minus`), or a
    build count ("of", see build_counts), capped at "cap" when given, with optional exact equality match."""
    items, bases = _LIB.get("items", {}), _LIB.get("bases", {})
    if "of" in spec:
        n = float((counts or {}).get(spec["of"], 0))
        res = min(n, spec["cap"]) if spec.get("cap") is not None else n
    else:
        if "role" in spec:
            n = sum(1 for iid in worn if (bases.get(items.get(iid, {}).get("base"), {}).get("roles") or [None])[0] == spec["role"])
        else:
            n = sum(1 for iid in worn if any(spec["art_tag"] in a.get("tags", []) for a in items.get(iid, {}).get("arts", [])))
        res = float(max(0, n - spec.get("minus", 0)))
    if spec.get("exact") is not None:
        return 1.0 if abs(res - float(spec["exact"])) < 1e-9 else 0.0
    return res


def add_library_effect(name, d, effects, counters, unmod, who, worn, counts=None, lines=True, states=None):
    """Add a named Effect's library form to a build being expanded. Returns False when the library has no entry.
    Besides records, counters, states, static and reserve, a Đạo Đồ entry (2026-11-20) may carry "lines" (its closing and other
    plain stat lines, folded like an item's modifiers; skipped when [lines] is False because the caller's sheet already
    holds them), "pool_more" (a multiplier on n_body / n_qi after every pct line), "stack_alias", "no_ward" and
    "only_tag" (only arts with the tag stay slotted); "pending" names what is not run yet."""
    lib = effects_library().get(name)
    if lib is None:
        return False
    if lib.get("not_run"):
        unmod.append("%s Effect %s: not run (%s)" % (who, name, lib["not_run"]))
        return True
    if lib.get("pending"):
        unmod.append("%s Effect %s: part not run yet (%s)" % (who, name, lib["pending"]))
    if lines and lib.get("lines"):
        apply_static(d, lib["lines"], "%s Effect %s" % (who, name), unmod)
        pe = passive_effect({"id": name}, unmod, lines=lib["lines"], what="Effect", prefix="lines")
        if pe:
            effects.append(pe)
    for key in ("pool_more", "stack_alias"):
        if lib.get(key):
            tbl = d.setdefault("_" + key, {})
            for k, v in lib[key].items():
                tbl[k] = tbl.get(k, 1.0) * v if key == "pool_more" else sorted(set(tbl.get(k, [])) | set(v))
    if lib.get("no_ward"):
        d["no_ward"] = True
    if lib.get("diagram_always"):
        d["diagram_always"] = True
    if lib.get("only_tag"):
        d.setdefault("_only_tag", []).append(lib["only_tag"])
    n = _lib_count(lib["count"], worn, counts) if lib.get("count") else 1
    have = {e.get("id") for e in effects}
    for r in lib.get("records", []):
        if r["id"] in have:
            continue
        r = copy.deepcopy(r)
        fixed = bool(r.pop("fixed", False))      # a closing: never multiplied by the count, kept at a count of 0
        if n != 1 and not fixed:
            for a in r.get("do", []):
                if "mod" in a:
                    a["mod"] = {k: (v * n if k in engine.MOD_KEYS and not isinstance(v, bool) else v)
                                for k, v in a["mod"].items()}
        if n > 0 or fixed:
            effects.append(r)
    have_c = {c.get("id") for c in counters}
    for c in lib.get("counters", []):
        if c["id"] not in have_c:
            have_c.add(c["id"])
            counters.append(copy.deepcopy(c))
    if states is not None:
        have_s = {s.get("id") for s in states}
        for st in lib.get("states", []):
            sid = st.get("id")
            if sid not in have_s:
                have_s.add(sid)
                states.append(copy.deepcopy(st))
    if lib.get("static"):
        apply_static(d, lib["static"], "%s Effect %s" % (who, name), unmod)
    if lib.get("reserve"):
        d["reserved"] = d.get("reserved", 0.0) + lib["reserve"]
    if isinstance(lib.get("free_slots"), dict):
        fs_acc = d.setdefault("_free_slots", {})
        cd_rules = d.setdefault("_free_slots_cd_rules", {})
        min_cd_rule = float(lib.get("free_slots_min_cd", 0.0) or 0.0)
        for fk, fv in lib["free_slots"].items():
            fks = str(fk)
            cnt_f = int(fv)
            fs_acc[fks] = int(fs_acc.get(fks, 0)) + cnt_f
            if cnt_f > 0:
                cd_rules.setdefault(fks, []).append({"count": cnt_f, "min_cd": min_cd_rule})
    if isinstance(lib.get("art_tag_grant"), list):
        atg = d.setdefault("_art_tag_grant", [])
        for raw_rule in lib["art_tag_grant"]:
            if isinstance(raw_rule, dict):
                atg.append(copy.deepcopy(raw_rule))
    if lib.get("body_as_L3"):
        d["_body_as_L3"] = True
    if float(lib.get("unscoped_to_scope", 0.0) or 0.0) > 0.0:
        d["_unscoped_to_scope"] = float(lib["unscoped_to_scope"])
    if lib.get("carried_ground"):
        d["_carried_ground"] = True
    if name == "The Sky Is Your Array":
        d["_sky_array"] = True
    if lib.get("disable_full_set"):
        d["_disable_full_set"] = True
    if name == "Playing Past the Break":   # Effects rule 12 / carried-meter (Stage 6 b01): neutral fallback if unseeded
        d.setdefault("meters", {}).setdefault("playing_past_the_break", {"start": 0.0, "p": 0.25})
    if lib.get("approx"):
        unmod.append("%s Effect %s: run from the library, approximately (%s)" % (who, name, lib["approx"]))
    return True


def stage_files(sub, pattern):
    """An owner's staged files (world-depth Stage 6: DEPTH_STAGE=<dir mirroring design/>, e.g.
    design/stage6-staging/<owner>), read on top of the committed ones by the job that owns them and by no other."""
    import glob as _g
    stage = os.environ.get("DEPTH_STAGE", "")
    return sorted(_g.glob(os.path.join(stage, sub, pattern))) if stage else []


def _library():
    if not _LIB:
        import glob as _g
        arts, techs = {}, {}
        for f in stage_files("arts", "part-sect-*.json"):   # staged first: a staged art wins its id (setdefault below)
            for a in json.load(open(f, encoding="utf-8")):
                arts[a["id"]] = a
        for f in sorted(_g.glob(os.path.join(ROOT, "design", "arts", "family-*.json"))):
            for a in json.load(open(f, encoding="utf-8")):
                arts.setdefault(a["id"], a)
        for f in sorted(_g.glob(os.path.join(ROOT, "design", "arts", "part-*.json"))):
            for a in json.load(open(f, encoding="utf-8")):
                # the common pool generated techniques roll (cong-phap rule 17) and, since 2026-11-14, the authored
                # part arts too (user decision: every authored art is in the game's library; no id collides)
                arts.setdefault(a["id"], a)
        for f in sorted(_g.glob(os.path.join(ROOT, "design", "techniques", "catalogue-*.json"))) +                 stage_files("techniques", "catalogue-sect-*.json"):   # staged last: a staged technique wins its id
            for t in json.load(open(f, encoding="utf-8")):
                techs[t["id"]] = t
        items = {}
        common = os.path.join(ROOT, "design", "items", "common-arts.json")
        if os.path.exists(common):
            for a in json.load(open(common, encoding="utf-8")):
                arts.setdefault(a["id"], a)
        for f in sorted(_g.glob(os.path.join(ROOT, "design", "items", "catalogue-*.json"))) +                 stage_files("items", "catalogue-sect-*.json"):
            for it in json.load(open(f, encoding="utf-8")):
                items[it["id"]] = it
                for a in it.get("arts", []):
                    arts.setdefault(a["id"], a)
        bpath = os.path.join(ROOT, "design", "items", "bases.json")
        _LIB["bases"] = {b["id"]: b for b in json.load(open(bpath, encoding="utf-8"))} if os.path.exists(bpath) else {}
        _LIB["arts"], _LIB["techs"], _LIB["items"] = arts, techs, items
    return _LIB["arts"], _LIB["techs"]


SETS = None   # assets/data/items_sets.json, loaded once; tests may set it


def item_sets():
    global SETS
    if SETS is None:
        p = os.path.join(ROOT, "assets", "data", "items_sets.json")
        SETS = json.load(open(p, encoding="utf-8")) if os.path.exists(p) else {"sets": []}
    return SETS


def add_sets(worn, d, effects, unmod, counters=None, states=None):
    """Item sets (Item Database rule 22, Formulas J): distinct worn pieces of each set; its modifiers from
    set_bonus_min_pieces, its Effect at the full set: its inline engine record, else the Effect of that name in
    assets/data/combat_effects.json (where the world-depth set Effects live, ADR-0009; 2026-11-26), else listed as
    unmodelled."""
    data = item_sets()
    need = int(data.get("constants", {}).get("set_bonus_min_pieces", 2))
    disable_full = bool(d.get("_disable_full_set", False))
    have = set(worn)
    inc_cnt = 0
    for s in data.get("sets", []):
        total_pieces = len(set(s["pieces"]))
        n = len(set(s["pieces"]) & have)
        if n <= 0:
            continue
        if n < total_pieces:
            inc_cnt += 1
        for b in s.get("bonuses", []):
            mod_need = int(b.get("pieces", need))
            if b.get("modifiers") and n >= mod_need:
                if not (disable_full and mod_need >= total_pieces):
                    apply_static(d, b["modifiers"], "set %s" % s["id"], unmod)
                    e = passive_effect(dict(id=s["id"]), unmod, lines=b["modifiers"], what="set", prefix="set")
                    if e:
                        effects.append(e)
            eff_need = int(b.get("pieces", total_pieces))
            if (b.get("effect") or b.get("record")) and n >= eff_need:
                if not (disable_full and eff_need >= total_pieces):
                    if b.get("record"):
                        rid = "set:%s:full" % s["id"] if eff_need == total_pieces else "set:%s:%d" % (s["id"], eff_need)
                        effects.append(dict(b["record"], id=rid))
                    elif counters is None or not add_library_effect(str(b["effect"]).split(" (")[0], d, effects, counters,
                                                                    unmod, "set %s" % s["id"], worn, states=states):
                        unmod.append("set %s full-set Effect %s: no engine record yet (not run)" % (s["id"], b["effect"]))
    d["_incomplete_sets"] = min(3, inc_cnt)


def passive_effect(t, unmod, lines=None, what="technique", prefix="tech"):
    """A technique's passives (or an item's modifiers) as one always-on Effect; lines the engine has no stat for go to
    unmod."""
    do = []
    for p in (t.get("passives", []) if lines is None else lines):
        key, val, scope = p["key"], p["value"], list(p.get("scope", []))
        if key in STATIC or key in OUT_OF_FIGHT:
            continue                      # folded into the build by apply_static(), or no part in a fight
        if key not in PASSIVE_MOD:
            unmod.append("%s %s passive %s %+g %s: no engine stat (not run)" % (what, t["id"], key, val, scope or ""))
            continue
        mk, f = PASSIVE_MOD[key]
        m = {mk: val * f}
        if scope:
            if mk not in CTX_MODS:
                unmod.append("%s %s passive %s scope %s: the engine reads %s without hit context, so it "
                             "applies to every art" % (what, t["id"], key, scope, mk))
            else:
                for tag in scope:
                    if tag in ELEMENT_EN:
                        m["element"] = ELEMENT_EN[tag]
                    elif tag in DTYPE_TAG:
                        m["dtype"] = DTYPE_TAG[tag]
                    elif tag in ("buff", "debuff") and mk == "stack_grant":
                        m["kind"] = tag
                    else:
                        m.setdefault("tags", []).append(tag)
        do.append({"mod": m})
    return {"id": "%s:%s" % (prefix, t["id"]), "on": "always", "do": do} if do else None


def apply_static(d, lines, who, unmod):
    """Fold pool, shield, ward, divine-sense and stack lines into the build file d (in place)."""
    r = realm_index(d.get("realm", 0))
    # increased % on the pools add up across every source (modifiers.md rule 6a), so they are summed and applied once
    # over the build's own pool: n = n_file x (1 + sum / 100), recomputed from the file's n each call
    pools = d.setdefault("_pool_pct", {"n_body": [d.get("n_body", 1.0883), 0.0], "n_qi": [d.get("n_qi", 1.053), 0.0]})
    bridged_oof = {"travel_speed_pct", "pill_effect_pct", "herb_growth_pct", "alchemy_success", "refining_success", "dan_doc_resist_pct"}
    for ln in lines:
        key, val, scope = ln["key"], ln["value"], list(ln.get("scope", []))
        if key in OUT_OF_FIGHT and key in bridged_oof:
            la = d.setdefault("_life_add", {})
            lk = "skill." + key
            la[lk] = float(la.get(lk, 0.0)) + float(val)
            continue
        if key not in STATIC:
            continue
        if key in ("khi_huyet_pct", "linh_luc_pct"):
            f = "n_body" if key == "khi_huyet_pct" else "n_qi"
            pools[f][1] += val
            d[f] = pools[f][0] * (1 + pools[f][1] / 100)
        elif key == "body_shield_pct":
            body = d.setdefault("body", {})
            body["shield"] = body.get("shield", 0.0) + val / 100
        elif key in ("defense_pct", "ward_efficiency_pct"):
            ward = d.setdefault("ward", {})
            if ward.get("model", "drain") != "drain":
                unmod.append("%s %s %+g: the build's ward is not a drain ward" % (who, key, val))
                continue
            ws = ward.get("ws_base", C["typical_ws"][r])
            ward.setdefault("we", ws)                     # keep efficiency where it was before raising strength
            if key == "defense_pct":
                ward["ws_base"] = ws + val
            else:
                ward["we"] = ward["we"] + val
        elif key == "than_thuc_pct":
            d["divine_sense"] = d.get("divine_sense", 1.0) * (1 + val / 100)
        else:                                             # stack_effect_pct, stack_duration_pct
            els = [EL_ID[t] for t in scope if t in EL_ID]
            kinds = [t for t in scope if t in ("buff", "debuff")]
            other = [t for t in scope if t not in EL_ID and t not in ("buff", "debuff")]
            if other:
                unmod.append("%s %s scope %s: only element and buff/debuff scopes are run; read as unscoped for %s"
                             % (who, key, scope, other))
            k = "%s|%s" % (els[0] if els else "*", kinds[0] if kinds else "*")
            table = d.setdefault("stack_eff" if key == "stack_effect_pct" else "stack_dur", {})
            table[k] = table.get(k, 0.0) + val


def root_gate(req, purity):
    """An art's root gate (2026-11-26): requires.root_has / root_lacks, an engine element or variant (light, ice,
    thunder...), read against the build's purity (owned elements and variants). Returns why it fails, or \"\"."""
    if not req:
        return ""
    has = {k for k, v in (purity or {}).items() if v > 0}
    for el in ([req["root_has"]] if isinstance(req.get("root_has"), str) else req.get("root_has", [])):
        if el not in has:
            return "needs a root with %s" % el
    for el in ([req["root_lacks"]] if isinstance(req.get("root_lacks"), str) else req.get("root_lacks", [])):
        if el in has:
            return "needs a root without %s" % el
    return ""


def _apply_art_tag_grants(d):
    """Apply collected `art_tag_grant` rules (e.g. Petrified Heartwood, Gale-Edge Sword Heart) to arts & alt_arts."""
    rules = d.pop("_art_tag_grant", None) or []
    if not rules:
        return
    elem_valid = ELEMENTS - {""}

    def _apply_list(art_list):
        if not isinstance(art_list, list):
            return
        for a in art_list:
            if not isinstance(a, dict):
                continue
            el = str(a.get("element", "") or "")
            tags = list(a.get("tags") or [])
            extra_els = list(a.get("extra_elements") or [])
            changed = False
            for rule in rules:
                if not isinstance(rule, dict):
                    continue
                if_tag = str(rule.get("if_tag", "") or "")
                if not if_tag:
                    continue
                if_el = str(ELEMENT_EN.get(if_tag, if_tag))
                if not (el == if_tag or el == if_el or if_tag in tags):
                    continue
                for t_v in (rule.get("add_tags") or ()):
                    ts = str(t_v)
                    if not ts or ts in tags:
                        continue
                    if len(tags) >= MAX_CTX_TAGS:
                        break
                    tags.append(ts)
                    changed = True
                also_el = str(rule.get("also_element", "") or "")
                if also_el and also_el not in elem_valid and also_el in ELEMENT_EN:
                    also_el = str(ELEMENT_EN[also_el])
                if also_el and also_el in elem_valid and also_el not in extra_els:
                    extra_els.append(also_el)
                    changed = True
            if changed:
                a["tags"] = tags
                if extra_els:
                    a["extra_elements"] = extra_els

    _apply_list(d.get("arts"))
    if isinstance(d.get("alt_arts"), list):
        _apply_list(d["alt_arts"])


def _resolve_side_tree_template(st_data, tkey, explicit_tid=""):
    """Mirror SideTree.resolve_tech_template_id / resolve_item_template_id (side_tree.gd:36-100)."""
    templates = st_data.get("templates") or {}
    if explicit_tid and explicit_tid in templates:
        return templates[explicit_tid]
    if tkey in templates:
        return templates[tkey]
    if tkey.startswith("template:"):
        return templates.get(tkey[9:])
    if tkey.startswith("tech:"):
        tid = tkey[5:]
        bindings = st_data.get("tech_bindings") or {}
        if tid in bindings and bindings[tid] in templates:
            return templates[bindings[tid]]
        tdef = (_LIB.get("techs") or {}).get(tid) or {}
        if str(tdef.get("side_tree_template", "")) in templates:
            return templates[str(tdef["side_tree_template"])]
        if str(tdef.get("tech_kind", "main")) == "body" and "tech_body" in templates:
            return templates["tech_body"]
        for el in (tdef.get("names") or tdef.get("elements") or ()):
            cand = "tech_" + str(el)
            if cand in templates:
                return templates[cand]
        return templates.get("tech_general")
    if tkey.startswith("item:"):
        iid = tkey[5:]
        ib = st_data.get("item_bindings") or {}
        if iid in ib and ib[iid] in templates:
            return templates[ib[iid]]
        idef = (_LIB.get("items") or {}).get(iid) or {}
        if str(idef.get("side_tree_template", "")) in templates:
            return templates[str(idef["side_tree_template"])]
        bmap = st_data.get("item_base_templates") or {}
        btmpl = str(bmap.get(str(idef.get("base", "")), ""))
        if btmpl in ("item_blade", "item_defence") and btmpl in templates:
            return templates[btmpl]
        fmap = st_data.get("item_family_templates") or {}
        fam = str(idef.get("family", ""))
        if fam and fam in fmap and fmap[fam] in templates:
            return templates[fmap[fam]]
        if btmpl and btmpl in templates:
            return templates[btmpl]
        return templates.get("item_vessel")
    return None


def _apply_side_trees(d, effects, unmod):
    """Fold optional `side_trees` ranked node modifiers into build `d` and inline `effects`.

    Accepts either:
      - dict `{tree_key: {template_id?, ranks: {node_id: rank}} | {node_id: rank}}`
      - list `[{id|key|template_id|template, ranks: {node_id: rank}}]`
    Mirrors `SideTree` (`side_tree.gd`) and Web Planner `engine.js`.
    """
    raw = d.pop("side_trees", None)
    if not raw:
        return
    st_data = side_trees_data()
    if not st_data or not st_data.get("templates"):
        return
    entries = []
    if isinstance(raw, dict):
        for tk, val in raw.items():
            if not isinstance(val, dict):
                raise BadInput("side_trees[%r] must be an object" % (tk,))
            if "ranks" in val and isinstance(val["ranks"], dict):
                entries.append((str(tk), str(val.get("template_id") or val.get("template") or ""), val["ranks"]))
            else:
                entries.append((str(tk), str(val.get("template_id") or val.get("template") or ""), val))
    elif isinstance(raw, list):
        for idx, val in enumerate(raw):
            if not isinstance(val, dict):
                raise BadInput("side_trees[%d] must be an object" % idx)
            tk = str(val.get("key") or val.get("id") or val.get("template_id") or val.get("template") or "")
            explicit = str(val.get("template_id") or val.get("template") or "")
            ranks = val.get("ranks") if isinstance(val.get("ranks"), dict) else {}
            entries.append((tk, explicit, ranks))
    else:
        raise BadInput("side_trees must be an object or array")
    for idx, (tk, explicit, ranks) in enumerate(entries):
        tmpl = _resolve_side_tree_template(st_data, tk, explicit)
        if not tmpl:
            raise BadInput("side_trees: unknown tree/template %r" % (explicit or tk,))
        nodes_by_id = {str(nd.get("id", "")): nd for nd in (tmpl.get("nodes") or []) if isinstance(nd, dict)}
        mod_lines = []
        for nid, raw_rk in ranks.items():
            snid = str(nid)
            if snid.startswith("__") or snid in ("template_id", "template", "ranks", "id", "key"):
                continue
            nd = nodes_by_id.get(snid)
            if not nd:
                raise BadInput("side_trees[%s]: unknown node %r in template %r" % (tk or tmpl.get("id"), snid, tmpl.get("id")))
            max_rk = int(nd.get("max_rank", 1) or 1)
            rk = max(0, min(max_rk, int(raw_rk or 0)))
            if rk <= 0:
                continue
            for m in (nd.get("mods") or ()):
                st_key = str(m.get("stat") or m.get("key") or "")
                val = float(m.get("value", 0.0) or 0.0) * rk
                if st_key and abs(val) > 1e-12:
                    mod_lines.append({"key": st_key, "value": val, "scope": list(m.get("scope") or ())})
        if mod_lines:
            label = tk or str(tmpl.get("id", "st%d" % idx))
            apply_static(d, mod_lines, "side_tree %s" % label, unmod)
            ef = passive_effect({"id": label}, unmod, lines=mod_lines, what="side_tree", prefix="side_tree")
            if ef:
                effects.append(ef)


def _apply_combat_belt(d, effects):
    """Compile optional `combat_belt` pill spec (dict or list of dicts) into inline Effects.

    Mirrors FighterCompiler._compile_single_belt_pill_entry() (fighter_compiler.gd:657-692):
      - Slot 0 uses `burn_pill: {belt_effect, value}` (C++ single-use `s.belt_pill_used`).
      - Slots >= 1 lower to native inline verbs (`heal`/`gain_qi`/`cleanse`/`shield`+`mod`) so
        multi-slot belts (`free_slots.pill > 0`) are never blocked by `s.belt_pill_used`.
      - Multi-slot belts gate every slot on `tag.belt_pill_cd == 0` and stamp a 3.0s `ground_tag`
        cooldown so stacked pills cannot burst-burn on the same pulse.
    """
    raw_belt = d.get("combat_belt")
    if not raw_belt:
        return
    entries = raw_belt if isinstance(raw_belt, list) else [raw_belt]
    life_m = d.get("life") if isinstance(d.get("life"), dict) else {}
    pill_pct = float(life_m.get("pill_effect_pct", 0.0) or 0.0)
    have_ids = {str(e.get("id", "")) for e in effects if isinstance(e, dict)}
    multi_slot = len(entries) > 1
    for idx, entry in enumerate(entries):
        if not isinstance(entry, dict):
            raise BadInput("combat_belt[%d] must be an object" % idx)
        spec = entry.get("combat_belt") if isinstance(entry.get("combat_belt"), dict) else entry
        rid = str(entry.get("recipe_id") or entry.get("id") or "")
        quality = int(entry.get("quality", 0) or 0)
        epct = float(entry.get("pill_effect_pct", pill_pct) or 0.0)
        try:
            compiled = engine.compile_combat_belt_pill(spec, quality=quality, pill_effect_pct=epct, recipe_id=rid)
        except engine.EngineError as exc:
            raise BadInput("combat_belt[%d]: %s" % (idx, exc))
        eff = copy.deepcopy(compiled["effect"])
        eff_kind = str(compiled.get("effect_kind", "")).strip().lower()
        eff_val = float(compiled.get("value", 0.0))
        conds = list(eff.get("if") or [])
        if multi_slot:
            conds.append({"read": "tag.belt_pill_cd", "op": "==", "value": 0})
        if idx > 0 and eff_kind == "soul_shield_pct":
            conds.append({"read": "own.body_shield_share", "op": "<=", "value": 0.05})
        eff["if"] = conds
        if idx == 0 and eff_kind != "soul_shield_pct":
            do_actions = list(eff.get("do") or [])
        else:
            if eff_kind == "heal_hp_pct":
                do_actions = [{"heal": {"share": eff_val}}]
            elif eff_kind == "gain_qi_pct":
                do_actions = [{"gain_qi": {"share": eff_val}}]
            elif eff_kind == "cleanse_debuffs":
                do_actions = [{"cleanse": {"n": eff_val}}, {"cleanse": {"curses": 1}}]
            elif eff_kind == "soul_shield_pct":
                do_actions = [
                    {"shield": {"body": eff_val}},
                    {
                        "mod": {
                            "for": 8.0,
                            "body_stops_soul": min(0.30, eff_val),
                            "soul_res": float(int(math.floor(eff_val * 100.0 + 0.5))),
                        }
                    },
                ]
            else:
                raise BadInput("combat_belt[%d]: unknown belt_effect %r" % (idx, eff_kind))
        if multi_slot:
            do_actions.append({"ground_tag": {"tag": "belt_pill_cd", "for": 3.0}})
        eff["do"] = do_actions
        if eff["id"] in have_ids:
            eff["id"] = "%s#%d" % (eff["id"], idx + 1)
        have_ids.add(eff["id"])
        effects.append(eff)


def _art_matches_free_slot_kind(a, kind):
    tags = a.get("tags", ()) or ()
    if kind == "talisman":
        return bool(a.get("is_talisman", False)) or ("talisman" in tags)
    if kind == "escape":
        if float(a.get("escape", 0.0) or 0.0) > 0.0:
            return True
    return kind in tags


def _apply_prep_choices(d, effects, lib_done):
    pc = d.get("prep_choices")
    if not isinstance(pc, dict) or not pc:
        return
    meta = engine._C.get("PREP_CHOICES", {})
    situation = str(pc.get("_situation", "foreseen"))
    life = dict(d.get("life") or {})

    def add_passive(eid, mod_d):
        effects.append({"id": eid, "on": "always", "do": [{"mod": mod_d}]})

    def effective_max_picks(spec, fallback):
        if not isinstance(spec, dict):
            return fallback
        et_eff = spec.get("easy_trial_effect") or ""
        et_max = int(spec.get("easy_trial_max_picks", 0) or 0)
        if et_eff and et_max > 0 and et_eff in lib_done:
            return et_max
        mbp = int(spec.get("max_bonus_picks", 0) or 0)
        return mbp if mbp > 0 else fallback

    def scale_mods(base, factor):
        return {mk: float(mv) * factor for mk, mv in base.items()}

    for src_id, val in pc.items():
        if src_id == "_situation" or val is None:
            continue
        spec = meta.get(src_id)
        has_spec = isinstance(spec, dict)
        if has_spec:
            sits = spec.get("allowed_situations") or spec.get("situations") or []
            if sits and situation not in sits:
                continue
        if isinstance(val, str):
            if not val:
                continue
            life["prep." + src_id] = 1.0
            life["prep." + src_id + "." + val] = 1.0
            life["prep." + src_id + ".first." + val] = 1.0
            if has_spec:
                opt_vals = spec.get("option_life_vals")
                if isinstance(opt_vals, dict) and val in opt_vals:
                    val_key = str(spec.get("life_val_key") or "val")
                    life["prep." + src_id + "." + val_key] = float(opt_vals[val])
                opt_mods = spec.get("option_mods")
                if isinstance(opt_mods, dict) and isinstance(opt_mods.get(val), dict) and opt_mods[val]:
                    add_passive("prep:" + src_id + ":" + val, dict(opt_mods[val]))
        elif isinstance(val, (list, tuple)):
            seen_opts = set()
            unique_opts = []
            for elem in val:
                if isinstance(elem, str) and elem and elem not in seen_opts:
                    seen_opts.add(elem)
                    unique_opts.append(elem)
                    life["prep." + src_id + "." + elem] = 1.0
            cnt = len(unique_opts)
            life["prep." + src_id + ".count"] = float(cnt)
            if cnt >= 1:
                life["prep." + src_id + ".first." + unique_opts[0]] = 1.0
            if cnt >= 2:
                life["prep." + src_id + ".second." + unique_opts[1]] = 1.0
            if has_spec:
                sets_val = str(spec.get("sets_life_value") or "")
                if sets_val == "flag_nonzero" and cnt > 0:
                    life["prep." + src_id] = 1.0
                elif sets_val == "clamped_count":
                    max_c = effective_max_picks(spec, cnt)
                    life["prep." + src_id] = float(max(0, min(cnt, max_c)))
                opt_mods = spec.get("option_mods")
                if isinstance(opt_mods, dict):
                    for es in unique_opts:
                        if isinstance(opt_mods.get(es), dict) and opt_mods[es]:
                            add_passive("prep:" + src_id + ":" + es, dict(opt_mods[es]))
                per_pick = spec.get("per_pick_mods")
                if isinstance(per_pick, dict) and per_pick and cnt > 0:
                    max_b = effective_max_picks(spec, cnt)
                    capped = max(0, min(cnt, max_b))
                    if capped > 0:
                        add_passive("prep:" + src_id, scale_mods(per_pick, float(capped)))
        elif isinstance(val, bool):
            life["prep." + src_id] = 1.0 if val else 0.0
        elif isinstance(val, (int, float)):
            nv = float(val)
            if has_spec:
                per_pick_n = spec.get("per_pick_mods")
                sets_val_n = str(spec.get("sets_life_value") or "")
                if (isinstance(per_pick_n, dict) and per_pick_n) or sets_val_n == "clamped_count":
                    max_t = effective_max_picks(spec, int(nv))
                    trials = max(0, min(int(nv), max_t))
                    nv = float(trials)
                    if trials > 0 and isinstance(per_pick_n, dict) and per_pick_n:
                        add_passive("prep:" + src_id, scale_mods(per_pick_n, nv))
                elif bool(spec.get("clamp_int_range", False)):
                    iv = int(nv)
                    if "min" in spec:
                        iv = max(iv, int(spec["min"]))
                    if "max" in spec:
                        iv = min(iv, int(spec["max"]))
                    nv = float(iv)
            life["prep." + src_id] = nv
    if life:
        d["life"] = life


def _apply_unscoped_to_scope(effects, chosen_tag, factor):
    scoping_keys = {"for", "dtype", "element", "tags", "kind", "status",
                    "art_id", "not_tags", "not_art_id", "is_crit", "source", "group"}
    for ef in effects:
        if not isinstance(ef, dict) or ef.get("on") != "always" or ef.get("if"):
            continue
        acts = list(ef.get("do", []))
        extra = []
        for act in acts:
            if not isinstance(act, dict) or "mod" not in act:
                continue
            md = act["mod"]
            if float(md.get("for", 0.0) or 0.0) != 0.0:
                continue
            if any(k in scoping_keys for k in md):
                continue
            moved = {}
            kept = {}
            for mk, mv in md.items():
                if mk in ("L1", "L2"):
                    moved[mk] = float(mv) * factor
                else:
                    kept[mk] = mv
            if moved:
                act["mod"] = kept
                moved["tags"] = [chosen_tag]
                extra.append({"mod": moved})
        if extra:
            acts.extend(extra)
            ef["do"] = acts


_ALLOWED_GUARD_OPS = {">=", ">", "<=", "<", "=="}
_MAX_USER_ART_GUARDS = 2


def _is_regular_plain_art_entry(ad):
    return (
        isinstance(ad, dict)
        and not bool(ad.get("is_talisman", False))
        and not bool(ad.get("talisman_free_slot", False))
        and not str(ad.get("free_slot_kind", "") or "")
    )


def _apply_art_guards_and_plain_order(d, who="character"):
    """Lower top-level art_guards & plain_order identically to FighterCompiler.apply_art_guards_and_plain_order_to_build."""
    raw_ag = d.pop("art_guards", None)
    raw_po = d.pop("plain_order", None)
    if raw_ag is not None and not isinstance(raw_ag, dict):
        raise BadInput("%s.art_guards must be a Dictionary" % who)
    if raw_po is not None and not isinstance(raw_po, list):
        raise BadInput("%s.plain_order must be an Array" % who)
    arts_arr = d.get("arts")
    if not isinstance(arts_arr, list) or not arts_arr:
        return
    if not raw_ag and not raw_po:
        return
    arts_arr = list(arts_arr)
    changed = False
    if raw_ag:
        counter_ids = {
            str(c.get("id", "")) for c in (d.get("counters") or [])
            if isinstance(c, dict) and str(c.get("id", ""))
        }
        dummy_b = type("_B", (), {"name": who})()
        for i, ad in enumerate(arts_arr):
            if not _is_regular_plain_art_entry(ad):
                continue
            aid = str(ad.get("id", "") or "").strip()
            if not aid or aid not in raw_ag:
                continue
            raw_spec = raw_ag[aid]
            if not isinstance(raw_spec, list) or not raw_spec or len(raw_spec) > _MAX_USER_ART_GUARDS:
                continue
            compiled_spec = []
            spec_ok = True
            for cond in raw_spec:
                if not isinstance(cond, dict):
                    spec_ok = False
                    break
                rk_raw = str(cond.get("read", "") or "").strip()
                op_s = str(cond.get("op", "") or "").strip()
                val_v = cond.get("value", None)
                if (
                    not rk_raw
                    or op_s not in _ALLOWED_GUARD_OPS
                    or not isinstance(val_v, (int, float))
                    or isinstance(val_v, bool)
                ):
                    spec_ok = False
                    break
                rk_norm = "time" if rk_raw == "fight.time" else rk_raw
                if rk_norm.startswith("own.counter.") and rk_norm[len("own.counter."):] not in counter_ids:
                    spec_ok = False
                    break
                if rk_norm.startswith("own.counter_hours.") and rk_norm[len("own.counter_hours."):] not in counter_ids:
                    spec_ok = False
                    break
                if rk_norm.startswith("own.counter_this_hour.") and rk_norm[len("own.counter_this_hour."):] not in counter_ids:
                    spec_ok = False
                    break
                if rk_norm != "time" and "." not in rk_norm:
                    spec_ok = False
                    break
                try:
                    engine._check_read(dummy_b, {"id": "art_guard"}, rk_norm)
                except engine.EngineError:
                    spec_ok = False
                    break
                compiled_spec.append({"read": rk_norm, "op": op_s, "value": float(val_v)})
            if not spec_ok or not compiled_spec:
                continue
            ad_copy = copy.deepcopy(ad)
            merged_guards = list(ad_copy.get("guards") or [])
            merged_guards.extend(compiled_spec)
            ad_copy["guards"] = merged_guards
            ad_copy["has_user_guard"] = True
            arts_arr[i] = ad_copy
            changed = True
    if raw_po:
        order_rank = {}
        next_rank = 0
        for raw_oid in raw_po:
            if raw_oid is None:
                continue
            oid = str(raw_oid).strip()
            if oid and oid not in order_rank:
                order_rank[oid] = next_rank
                next_rank += 1
        if order_rank:
            unlisted = 1000000000
            reg_slots = []
            reg_items = []
            matched_any = False
            for i, ad in enumerate(arts_arr):
                if not _is_regular_plain_art_entry(ad):
                    continue
                aid = str(ad.get("id", "") or "").strip()
                rk = order_rank.get(aid, unlisted)
                if rk < unlisted:
                    matched_any = True
                reg_slots.append(i)
                reg_items.append((rk, i, ad))
            if matched_any and len(reg_items) > 1:
                reg_items.sort(key=lambda x: (x[0], x[1]))
                for idx_r, slot_i in enumerate(reg_slots):
                    arts_arr[slot_i] = reg_items[idx_r][2]
                changed = True
    if changed:
        d["arts"] = arts_arr


def expand_library(d):
    """Resolve {"lib": id} arts and "techniques" ids into plain build fields. Unknown ids are BadInput."""
    has_track_c = bool(
        d.get("free_slots") or d.get("prep_choices") or d.get("alt_arts") or d.get("chosen_tag")
        or d.get("combat_belt") or d.get("side_trees")
        or ("art_guards" in d) or ("plain_order" in d)
    )
    if not any(isinstance(a, dict) and "lib" in a for a in d.get("arts", [])) and not d.get("techniques") \
            and not d.get("tech_effects") and not d.get("items") and not d.get("tree_effects") and not has_track_c:
        return d
    arts_lib, techs = _library()
    d = copy.deepcopy(d)
    effects, counters, states = list(d.get("effects", [])), list(d.get("counters", [])), list(d.get("states", []))
    have_c, have_s = {c.get("id") for c in counters}, {s.get("id") for s in states}

    def _expand_arts(raw_list, add_extras):
        res = []
        for a in raw_list:
            if isinstance(a, dict) and "lib" in a:
                src = arts_lib.get(a["lib"])
                if not src:
                    raise BadInput("arts: library art %r not found in design/arts/ (family-*.json or part-*.json), "
                                   "design/items/common-arts.json or an item's arts" % a["lib"])
                gate = root_gate(src.get("requires"), d.get("purity", {}))
                if gate:   # a root gate the owner fails: not slotted (2026-11-26; Bronze Answers, Dawn Call)
                    d.setdefault("unmodelled", []).append("art %s: %s (not slotted)" % (src["id"], gate))
                    continue
                x = {k: v for k, v in src.items() if k in LIB_ART_KEYS}
                x["id"] = src["id"]
                if src.get("movements") and not src.get("movement_counter") and src.get("counters"):
                    x["movement_counter"] = src["counters"][0]["id"]   # a piece counts on the art's first own counter
                x.update({k: v for k, v in a.items() if k != "lib"})
                res.append(x)
                if add_extras:
                    effects.extend(src.get("effects", []))
                    for c in src.get("counters", []):
                        if c.get("id") not in have_c:
                            have_c.add(c.get("id"))
                            counters.append(c)
                    for st in src.get("states", []):
                        if st.get("id") not in have_s:
                            have_s.add(st.get("id"))
                            states.append(st)
            else:
                res.append(a)
        return res

    d["arts"] = _expand_arts(d.get("arts", []), True)
    if d.get("alt_arts"):
        d["alt_arts"] = _expand_arts(d.get("alt_arts", []), False)
    if d.get("free_slots") is not None:
        if not isinstance(d["free_slots"], dict):
            raise BadInput("free_slots must be an object")
        fs_acc = d.setdefault("_free_slots", {})
        cd_rules = d.setdefault("_free_slots_cd_rules", {})
        for fk, fv in d["free_slots"].items():
            if fk not in FREE_SLOT_KINDS:
                raise BadInput("free_slots: unknown kind %r" % (fk,))
            if int(fv) > 0:
                fs_acc[fk] = int(fs_acc.get(fk, 0)) + int(fv)
                cd_rules.setdefault(fk, []).append({"count": int(fv), "min_cd": 0.0})
    unmod = list(d.get("unmodelled", []))
    worn = list(d.get("items", []) or [])
    lib_done = set()
    if not worn:
        eff_lib = effects_library()
        for ef_pre in list(d.get("tech_effects") or []) + list(d.get("tree_effects") or []):
            nm_pre = ef_pre if isinstance(ef_pre, str) else ef_pre.get("name", "")
            sh_pre = str(nm_pre).split(" (")[0]
            le_pre = eff_lib.get(sh_pre)
            if le_pre and not le_pre.get("not_run") and le_pre.get("body_as_L3"):
                lib_done.add("Flesh Beats Treasure")
                break
    tech_layers = d.get("tech_layers") or {}
    for tid in d.pop("techniques", []) or []:
        t = techs.get(tid)
        if not t:
            raise BadInput("techniques: %r not found in design/techniques/catalogue-*.json" % tid)
        apply_static(d, t.get("passives", []), "technique %s" % tid, unmod)
        e = passive_effect(t, unmod)
        if e:
            effects.append(e)
        cur_layer = int(tech_layers[tid]) if tid in tech_layers else int(t.get("layers", 15))
        for ef in t.get("effects", []):
            if isinstance(ef, dict) and cur_layer < int(ef.get("unlock_layer", 1)):
                continue
            name = ef if isinstance(ef, str) else ef.get("name", "")
            short = name.split(" (")[0]
            if not short or any(str(x.get("id", "")).startswith("eff:") and short.lower() in str(x.get("id")).lower()
                                for x in d.get("effects", [])):
                continue
            if short in lib_done:
                continue
            lib_done.add(short)
            if not add_library_effect(short, d, effects, counters, unmod, "technique %s" % tid, worn, states=states):
                unmod.append("technique %s Effect %s: not in assets/data/combat_effects.json (not run)" % (tid, name))
    for ef in d.pop("tech_effects", []) or []:
        name = ef if isinstance(ef, str) else ef.get("name", "")
        short = name.split(" (")[0]
        if not short or any(str(x.get("id", "")).startswith("eff:") and short.lower() in str(x.get("id")).lower()
                            for x in d.get("effects", [])):
            continue
        if short in lib_done:
            continue
        lib_done.add(short)
        if not add_library_effect(short, d, effects, counters, unmod, "technique", worn, states=states):
            unmod.append("technique Effect %s: not in assets/data/combat_effects.json (not run)" % name)
    items = _LIB.get("items", {})
    for iid in d.pop("items", []) or []:
        it = items.get(iid)
        if not it:
            raise BadInput("items: %r not found in design/items/catalogue-*.json" % iid)
        apply_static(d, it.get("modifiers", []), "item %s" % iid, unmod)
        e = passive_effect(it, unmod, lines=it.get("modifiers", []), what="item", prefix="item")
        if e:
            effects.append(e)
        armour = "body_gear" in (_LIB.get("bases", {}).get(it.get("base"), {}).get("roles") or [])[:1]
        for w in it.get("wards", []):   # a worn armour brings a ward slot for its own ward (Combat D&H rule 5, 2026-11-13)
            d.setdefault("wards", []).append(dict(w, source="item %s" % iid, own_slot=armour))
        for r in it.get("reserve_arts", []):
            d["reserved"] = d.get("reserved", 0.0) + r["reserve"]
            apply_static(d, r.get("grants", []), "item %s reserve %s" % (iid, r["id"]), unmod)
            e = passive_effect(dict(id="%s:%s" % (iid, r["id"])), unmod, lines=r.get("grants", []), what="reserve art",
                               prefix="reserve")
            if e:
                effects.append(e)
            if not r.get("grants"):
                unmod.append("item %s reserve art %s: reserves %d %% of linh luc; its rule (%s) is not run unless "
                             "written in \"effects\"" % (iid, r["name"], round(100 * r["reserve"]), r.get("rule", "")[:60]))
        for ef in it.get("effects", []):
            name = ef if isinstance(ef, str) else ef.get("name")
            short = name.split(" (")[0]
            if any(str(x.get("id", "")).startswith("eff:") and short.lower() in str(x.get("id")).lower()
                   for x in d.get("effects", [])):
                continue                          # the build file wrote its own form: it wins
            if short in lib_done:
                continue
            lib_done.add(short)
            if not add_library_effect(short, d, effects, counters, unmod, "item %s" % iid, worn, states=states):
                unmod.append("item %s Effect %s: not in assets/data/combat_effects.json; write it in \"effects\" (id "
                             "\"eff:<name>\") to run it" % (iid, name))
    # Sprint 3 (C4/C5/D5): Compute weapon/sword counts matching BuildFileCompiler.
    bases_tbl = _LIB.get("bases", {})
    wc, sc = 0, 0
    for iid in worn:
        it_c = items.get(iid) or {}
        if (bases_tbl.get(it_c.get("base"), {}).get("roles") or [None])[0] == "weapon":
            wc += 1
        if any("sword" in (a.get("tags") or []) for a in (it_c.get("arts") or [])):
            sc += 1
    d["_weapon_count"] = wc
    d["_sword_count"] = sc
    add_sets(worn, d, effects, unmod, counters, states=states)
    # the Đạo Đồ's held Effects by name (keystones and crown notables; ADR-0004 decision 3)
    tree = list(d.pop("tree_effects", []) or [])
    on_sheet = bool(d.pop("tree_lines_on_sheet", False))
    for ef in tree:
        short = str(ef).split(" (")[0]
        if short in lib_done:
            continue
        lib_done.add(short)
        if not add_library_effect(short, d, effects, counters, unmod, "Đạo Đồ", worn, build_counts(d), lines=not on_sheet, states=states):
            unmod.append("Đạo Đồ Effect %s: not in assets/data/combat_effects.json (not run)" % ef)
    if d.get("side_trees"):
        _apply_side_trees(d, effects, unmod)
    pm = d.pop("_pool_more", {})
    pool_pct_qi = 0.0
    if isinstance(d.get("_pool_pct"), dict) and isinstance(d["_pool_pct"].get("n_qi"), (list, tuple)) and len(d["_pool_pct"]["n_qi"]) >= 2:
        pool_pct_qi = float(d["_pool_pct"]["n_qi"][1])
    pool_more_qi = float(pm.get("n_qi", 1.0))
    d["_qi_max_bonus_pct"] = max(0.0, (1.0 + pool_pct_qi / 100.0) * pool_more_qi - 1.0)
    for f, mult in pm.items():
        d[f] = d.get(f, 1.0883 if f == "n_body" else 1.053) * mult
    if d.get("_stack_alias"):
        alias = d.setdefault("stack_alias", {})
        for k, v in d.pop("_stack_alias").items():
            alias[k] = sorted(set(alias.get(k, [])) | set(v))
    _apply_art_tag_grants(d)
    for tag in d.pop("_only_tag", []):
        kept = [a for a in d.get("arts", []) if tag in (a.get("tags", []) if isinstance(a, dict) else [])]
        if len(kept) < len(d.get("arts", [])):
            unmod.append("Đạo Đồ: only arts tagged %s may be slotted; %d left out" % (tag, len(d["arts"]) - len(kept)))
        d["arts"] = kept
    life_add = d.pop("_life_add", None)
    if isinstance(life_add, dict) and life_add:
        life_m = dict(d.get("life") or {})
        for lk, lv in life_add.items():
            if lk not in life_m:
                life_m[lk] = float(lv)
        d["life"] = life_m
    if d.get("combat_belt"):
        _apply_combat_belt(d, effects)
    if d.get("prep_choices"):
        _apply_prep_choices(d, effects, lib_done)
    uts = float(d.pop("_unscoped_to_scope", 0.0) or 0.0)
    chosen_tag = str(d.get("chosen_tag", "") or "")
    if uts > 0.0 and chosen_tag:
        _apply_unscoped_to_scope(effects, chosen_tag, uts)
    if d.pop("_body_as_L3", False) and not worn:
        r_idx = max(0, min(realm_index(d.get("realm", 0)), 4))
        pts_tbl = engine.K.get("body_as_l3_pts", (35.0, 50.0, 70.0, 95.0, 125.0))
        d["_body_l3_floor"] = float(pts_tbl[r_idx])
    d.pop("_carried_ground", None)
    if d.pop("_sky_array", False):
        life_m = dict(d.get("life") or {})
        life_m["carried_ground_share"] = 1.0
        d["life"] = life_m
    d["effects"], d["counters"], d["states"], d["unmodelled"] = effects, counters, states, unmod
    d.pop("_pool_pct", None)
    _apply_art_guards_and_plain_order(d, str(d.get("name", "character")))
    return d


def realm_index(v):
    if isinstance(v, int) and 0 <= v < 5:
        return v
    if v in REALMS:
        return REALMS.index(v)
    raise BadInput("realm must be one of %s" % ", ".join(REALMS))


def ward_fields(w, r, notes, who):
    """A ward spec to the simulator's ward_pts and drain (Combat Defence & Healing A0, A, C)."""
    model = w.get("model", "drain")
    if model == "off":
        return dict(ward_pts=0.0, drain=0.0)
    if model == "default":
        pts, drain44 = C["default_ward"]
        return dict(ward_pts=pts, drain=drain44 / C["drain_44"])
    if model != "drain":
        raise BadInput("ward.model must be drain, default or off (got %r); per-hit, reserved and cast wards "
                       "go in \"unmodelled\" with the closest drain ward" % model)
    ws_base = w.get("ws_base", C["typical_ws"][r])
    we = w.get("we", ws_base)
    m_w = defence_layers(w.get("layers", [40, 40, 20, 10]), notes, who + " ward")
    ws_mult = max(0.1, 1 + ws_base / 100) * m_w / C["w_ref"]
    drain_base = w.get("drain_base", 0.328)
    return dict(ward_pts=w.get("payload", C["common_ward"]) * ws_mult,
                drain=drain_base / C["drain_44"] / (ws_mult * (1 + we / 100)))


DTYPE_WORD = {"physical": "phys", "force": "force", "fire": "fire", "cold": "cold", "lightning": "lightning",
              "chaos": "chaos", "all": "all"}


def parse_ward(w):
    """A ward record in the GDD's words (Combat Defence & Healing Formulas H; item wards) to engine fields, unscaled.
    Returns (fields, [what is not run]). payload: "Fire 240 points", "all 100 points", "shield σ 0.135", "block 60";
    payment: "drain 0.176", "per hit 0.035", "reserved 0.49", "cast 0.036"; activation: "standing" or
    "cast, cooldown 4 s, up 3 s"."""
    import re as _re
    if "fields" in w and "payment" not in w:
        return (copy.deepcopy(w["fields"]) if isinstance(w.get("fields"), dict) else None), list(w.get("not_run", []))
    out, skip = {"id": w.get("id") or w.get("name", "ward"), "payload": {}}, []
    for part in _re.split(r"[;,]|\s\+\s| and ", str(w.get("payload", ""))):
        part = part.strip()
        if not part:
            continue
        m = _re.match(r"(?i)^(all|physical|force|fire|cold|lightning|chaos)\s+([\d.,]+)\s*points", part)
        if m:
            k = DTYPE_WORD[m.group(1).lower()]
            out["payload"][k] = out["payload"].get(k, 0.0) + float(m.group(2).replace(",", ""))
            continue
        m = _re.match(r"(?i)^shield\s*(?:σ|sigma)?\s*([\d.]+)", part)
        if m:
            out["shield"] = float(m.group(1))
            continue
        m = _re.match(r"(?i)^block\s+([\d.]+)", part)
        if m:
            out["block"] = float(m.group(1))
            continue
        m = _re.match(r"(?i)^evade\s*\+?\s*([\d.]+)\s*pp", part)
        if m:                                   # an evade payload: evade points while the ward is up (2026-11-13)
            out["evade"] = float(m.group(1))
            continue
        skip.append("payload %r" % part)
    m = _re.match(r"(?i)^\s*(drain|per hit|reserved|cast)\s+([\d.]+)", str(w.get("payment", "")))
    if not m:
        return None, ["payment %r" % w.get("payment")]
    model = m.group(1).lower().replace(" ", "_")
    out["model"] = model
    val = float(m.group(2))
    if model == "drain":
        out["drain_base"] = val
    elif model == "reserved":
        out["reserve"] = val
    else:
        out["cost"] = val
    act = str(w.get("activation", "standing"))
    if model == "cast" or "cast" in act.lower():
        cd = _re.search(r"cooldown\s+([\d.]+)", act)
        up = _re.search(r"up\s+([\d.]+)", act)
        out["model"] = "cast"
        out["cooldown"] = float(cd.group(1)) if cd else 5.0
        out["up"] = float(up.group(1)) if up else 3.0
    if not out["payload"] and not out.get("shield") and not out.get("block") and not out.get("evade"):
        return None, skip or ["no payload the engine runs"]
    return out, skip


def extra_wards(d, r, notes, who, ws_mult, we, ws_shield_mult=None):
    """The build's extra wards (its own "wards" and its items'), scaled by its ward strength and efficiency, in the
    free ward slots, then the free art slots [Combat Defence & Healing rule 5, Formulas D].
    Dual-payload wards scale resistance/block by ws_mult (W4_standing) and shield payload ONLY by ws_shield_mult (W4_shield)."""
    if ws_shield_mult is None:
        ws_shield_mult = ws_mult
    unmod = d.setdefault("unmodelled", [])
    main = 0 if d.get("ward", {}).get("model") == "off" else 1
    ds = d.get("divine_sense", 1.0)
    free_ward = C["ward_slots_by_realm"][r] + min(2, int(ds // C["ward_slot_sense_step"])) - main
    max_art_slots = max(1, C["slots_by_realm"][r] + int(d.get("bonus_slots", 0)))
    ord_arts = sum(1 for a in d.get("arts", [])
                   if not (isinstance(a, dict) and (a.get("talisman_free_slot") or a.get("free_slot_kind"))))
    free_art = max(0, max_art_slots - ord_arts)
    out, reserved = [], 0.0
    for w in d.get("wards", []):
        name = w.get("name", w.get("id", "ward"))
        src = w.get("source", "build")
        f, skip = parse_ward(w)
        for x in skip:
            unmod.append("%s ward %s: %s is not run" % (src, name, x))
        if f is None:
            continue
        if w.get("own_slot"):
            where = "its armour's own slot"
        elif free_ward > 0:
            free_ward -= 1
            where = "a ward slot"
        elif free_art > 0:
            free_art -= 1
            where = "an art slot"
        else:
            unmod.append("%s ward %s: no free ward or art slot, not slotted" % (src, name))
            continue
        eff = 1 + we / 100
        f["payload"] = {k: v * ws_mult for k, v in f["payload"].items()}
        if f.get("block"):
            f["block"] *= ws_mult
        if f.get("shield"):
            f["shield"] *= ws_shield_mult
        if "cost" in f:
            f["cost"] /= eff
        if f["model"] == "drain":
            f["drain"] = f.pop("drain_base") / C["drain_44"] / (ws_mult * eff)
        if f["model"] == "reserved":
            reserved += f.pop("reserve") / eff
        notes.append("ward\t%s\t%s (%s, %s) in %s" % (who, name, src, f["model"], where))
        out.append(f)
    return out, reserved


def to_build(d, r, notes, who):
    """A build-file object to sim.Build. Raises BadInput on anything it does not know."""
    check_keys(d, TOP_KEYS, who)
    if "art_guards" in d or "plain_order" in d:
        d = copy.deepcopy(d)
        _apply_art_guards_and_plain_order(d, who)
    for req in ("layers", "arts"):
        if req not in d:
            raise BadInput("%s: \"%s\" is required" % (who, req))
    kw = {"realm": r}
    body_l3_floor = float(d.get("_body_l3_floor", 0.0) or 0.0)
    layers_eff = list(d["layers"]) + [0] * max(0, 5 - len(d["layers"]))
    if body_l3_floor > 0.0 and float(layers_eff[2]) < body_l3_floor:
        layers_eff[2] = body_l3_floor
    kw["M"] = offence_M(layers_eff, notes, who)
    crit = d.get("crit", {"chance": 0.15, "mult": 1.7})
    check_keys(crit, {"chance", "mult"}, who + ".crit")
    ch, mu = crit.get("chance", 0.0), crit.get("mult", 1.5)
    if ch > C["crit_chance_cap"]:
        notes.append("cap_hit\t%s\tcrit chance %.2f over cap %.2f" % (who, ch, C["crit_chance_cap"]))
    if mu > C["crit_mult_cap"]:
        notes.append("cap_hit\t%s\tcrit multiplier %.2f over cap %.2f" % (who, mu, C["crit_mult_cap"]))
    kw["crit"], kw["crit_mult"] = min(ch, C["crit_chance_cap"]), min(mu, C["crit_mult_cap"])
    for key, field, scale in (("n_body", "n_body", 1), ("n_qi", "n_qi", 1), ("art_speed_pct", "art_speed_pct", 1),
                              ("regen_bonus_pp", "regen_bonus", 0.01), ("health_regen_pp", "hregen", 0.01),
                              ("healing_pct", "healing", 0.01), ("evade_pct", "evade", 0.01),
                              ("accuracy_pct", "acc", 0.01), ("gain_on_hit_pct", "gain_on_hit", 0.01),
                              ("leech_qi_pct", "leech_qi", 0.01), ("leech_health_pct", "leech_hp", 0.01)):
        if key in d:
            kw[field] = d[key] * scale
    if "art_cost_pct" in d:
        kw["cost_red"] = min(0.5, d["art_cost_pct"] / 100)
        if d["art_cost_pct"] > 50:
            notes.append("cap_hit\t%s\tart cost reduction %.0f %% over 50 %%" % (who, d["art_cost_pct"]))
    # art_cost_health_pct and pierce_pct as build fields run through the same mods as the catalogue keys: health
    # pays point for point (Combat Formulas E; 2026-11-13, was the pool-ratio hp_pay), pierce by Formulas H
    top_fx = [{"mod": {k: d[f]}} for f, k in (("art_cost_health_pct", "art_cost_hp"), ("pierce_pct", "pierce"))
              if d.get(f, 0)]
    ward = dict(d.get("ward", {}))
    check_keys(ward, WARD_KEYS, who + ".ward")
    _wl = list(ward.get("layers", [40, 40, 20, 10]))
    _wl = _wl + [0] * max(0, 4 - len(_wl))
    if body_l3_floor > 0.0 and float(_wl[1]) < body_l3_floor:
        _wl[1] = body_l3_floor
        ward["layers"] = _wl
    kw.update(ward_fields(ward, r, notes, who))
    kw["block"] = ward.get("block", C["typical_block"][r])
    _ws = ward.get("ws_base", C["typical_ws"][r])
    _ws_standing_mult = max(0.1, 1 + _ws / 100) * defence_layers(_wl, [], who) / C["w_ref"]
    _sprep = float(ward.get("shield_prep_pts", 0.0))
    if _sprep > 0.0:
        _wl_sh = list(_wl) + [0] * max(0, 4 - len(_wl))
        _wl_sh[2] = float(_wl_sh[2]) + _sprep
        _ws_shield_mult = max(0.1, 1 + _ws / 100) * defence_layers(_wl_sh, [], who + " shield") / C["w_ref"]
    else:
        _ws_shield_mult = _ws_standing_mult
    _xw, _xres = extra_wards(d, r, notes, who, _ws_standing_mult, ward.get("we", _ws), _ws_shield_mult)
    body = d.get("body", {})
    check_keys(body, BODY_KEYS, who + ".body")
    if body:
        _bl = list(body.get("layers", [0, 0, 0, 0]))
        _bl = _bl + [0] * max(0, 4 - len(_bl))
        if body_l3_floor > 0.0 and float(_bl[1]) < body_l3_floor:
            _bl[1] = body_l3_floor
        kw["bs_mult"] = defence_layers(_bl, notes, who + " body")
        kw["body_block"] = body.get("block", 0.0)
        kw["body_pts"] = body.get("resistance", 0.0)
        kw["body_shield"] = body.get("shield", 0.0)
    cl = d.get("cleanse", {})
    check_keys(cl, CLEANSE_KEYS, who + ".cleanse")
    kw["cleanse_pulse"] = int(cl.get("per_pulse", 0))
    kw["cleanse_cost"] = cl.get("fee_share", 0.0)
    kw["cleanse_share"] = cl.get("share", 0.0)
    ks = d.get("keystones", {})
    check_keys(ks, KEYSTONES, who + ".keystones")
    kw.update(ks)
    for c in d.get("curses", []):
        if c not in CURSES:
            raise BadInput("%s.curses: %r is not one of %s" % (who, c, ", ".join(CURSES)))
        kw[CURSES[c]] = True
    pur = d.get("purity", {})
    # light is a root, not a stack element: it is read by root gates (expand_library) and has no purity in the engine
    check_keys(pur, (ELEMENTS - {""}) | {"light"}, who + ".purity")
    kw["purity"] = {k: v for k, v in pur.items() if k != "light"}
    arts = []
    base_x = list(layers_eff) + [0] * 5
    lo, hi = C["cost_share"]
    cmin, cmax = C["cooldown_range"]
    per_cost, per_cd = C["art_lint"]

    def _compile_sim_arts(raw_list, label):
        out_sim = []
        for i, a in enumerate(raw_list):
            check_keys(a, ART_KEYS, "%s.%s[%d]" % (who, label, i))
            aid = a.get("id", "art%d" % (i + 1))
            is_tal = bool(a.get("is_talisman", False))
            c = a.get("c_art", 0.0)
            cost = 0.0 if is_tal else a.get("cost_share", 0.05)
            cd = a.get("cooldown", 3.0)
            eff_cost_lint = 0.05 if is_tal else cost
            lint = 1.0 * (1 + per_cost * eff_cost_lint) + per_cd * (cd - 1)
            if c > lint + 1e-9:
                notes.append("lint_over\t%s\t%s: c_art %.2f over the art lint %.2f" % (who, aid, c, lint))
            if a.get("c_heal", 0) > C["heal_lint_ratio"] * lint + 1e-9:
                notes.append("lint_over\t%s\t%s: c_heal %.2f over the heal lint %.2f" % (who, aid, a["c_heal"],
                                                                                        C["heal_lint_ratio"] * lint))
            if not is_tal and not lo <= cost <= hi:
                notes.append("range\t%s\t%s: cost_share %.3f outside %.3f-%.3f" % (who, aid, cost, lo, hi))
            if not cmin <= cd <= cmax:
                notes.append("range\t%s\t%s: cooldown %.2f outside %.1f-%.0f s" % (who, aid, cd, cmin, cmax))
            if cd / (1 + d.get("art_speed_pct", 0) / 100) < C["cooldown_min"]:
                notes.append("cap_hit\t%s\t%s: cooldown floored at %.1f s" % (who, aid, C["cooldown_min"]))
            el = a.get("element", "")
            if el not in ELEMENTS:
                raise BadInput("%s: element %r is not one of %s" % (aid, el, ", ".join(sorted(ELEMENTS - {""}))))
            kind = a.get("kind", "phys")
            if kind not in ("phys", "elem"):
                raise BadInput("%s: kind must be phys or elem" % aid)
            m_mult = 1.0
            if "x" in a:
                mx = [base_x[j] + (list(a["x"]) + [0] * 5)[j] for j in range(5)]
                m_mult = offence_M(mx, notes, who + " " + aid) / kw["M"]
            out_sim.append(sim.Art(aid, c, cost / sim.K["cost_scale"], cd, el, kind, tuple(a.get("buff", ())),
                                   tuple(a.get("debuff", ())), a.get("c_heal", 0.0), a.get("qi_restore", 0.0),
                                   int(a.get("cleanse", 0)), m_mult))
        return out_sim

    arts = _compile_sim_arts(d.get("arts", []), "arts")
    slots = max(1, C["slots_by_realm"][r] + int(d.get("bonus_slots", 0)))
    fs_budgets = dict(d.get("_free_slots") or {})
    fs_cd_rules = dict(d.get("_free_slots_cd_rules") or {})
    if isinstance(d.get("free_slots"), dict) and not d.get("_free_slots"):
        for fk, fv in d["free_slots"].items():
            if fk not in FREE_SLOT_KINDS:
                raise BadInput("%s.free_slots: unknown kind %r" % (who, fk))
            if int(fv) > 0:
                fs_budgets[fk] = int(fs_budgets.get(fk, 0)) + int(fv)
                fs_cd_rules.setdefault(fk, []).append({"count": int(fv), "min_cd": 0.0})
    used_fs = {}
    used_fs_cds = {}
    ord_arts = 0
    for a in d.get("arts", []):
        if isinstance(a, dict):
            if a.get("talisman_free_slot"):
                continue
            fsk = str(a.get("free_slot_kind", "") or "")
            if fsk:
                aid_c = a.get("id", "art")
                if fsk not in FREE_SLOT_KINDS:
                    raise BadInput("%s: art %s unknown free_slot_kind %r" % (who, aid_c, fsk))
                if not _art_matches_free_slot_kind(a, fsk):
                    raise BadInput("%s: art %s does not match free_slot_kind %r" % (who, aid_c, fsk))
                used_fs[fsk] = used_fs.get(fsk, 0) + 1
                if used_fs[fsk] > int(fs_budgets.get(fsk, 0)):
                    raise BadInput("%s: %d free_slot_kind=%s arts exceed budget %d"
                                   % (who, used_fs[fsk], fsk, int(fs_budgets.get(fsk, 0))))
                used_fs_cds.setdefault(fsk, []).append(float(a.get("cooldown", 3.0)))
                continue
        ord_arts += 1
    # FP-14 / Council P1 #5: enforce free_slots_min_cd (parity with build_file_compiler.gd:1425-1451)
    for fsk_cd, raw_cds in used_fs_cds.items():
        cds_arr = sorted(float(x) for x in raw_cds)
        rules_arr = list(fs_cd_rules.get(fsk_cd) or [])
        thresholds = []
        has_min_cd = False
        for rr in rules_arr:
            if isinstance(rr, dict):
                rcnt = int(rr.get("count", 0))
                rmin = float(rr.get("min_cd", 0.0) or 0.0)
                if rmin > 0.0:
                    has_min_cd = True
                thresholds.extend([rmin] * max(0, rcnt))
        if not has_min_cd or len(thresholds) < len(cds_arr):
            continue
        thresholds.sort()
        for art_cd, req_cd in zip(cds_arr, thresholds):
            if art_cd + 1e-6 < req_cd:
                raise BadInput(
                    "%s: free_slot_kind=%s art cooldown %.2f below free_slots_min_cd %.2f"
                    % (who, fsk_cd, art_cd, req_cd)
                )
    if ord_arts > slots:
        raise BadInput("%s: %d arts in %d slots (slots_by_realm + bonus_slots)" % (who, ord_arts, slots))
    kw["arts"] = arts
    old = sim.Build(d.get("name", who), **kw)
    try:
        eb = engine.from_sim(old)
    except engine.EngineError as e:
        raise BadInput("%s: %s" % (who, e))
    eb.layers = list(layers_eff[:5])

    def _populate_eng_art(ea, a):
        ea.tags = tuple(a.get("tags", ()))
        ea.guards = list(a.get("guards", []))
        ea.statuses = list(a.get("statuses", []))
        ea.split = list(a.get("split", []))
        ea.soul_pct = a.get("soul_pct", 0.0)
        ea.soul_part = a.get("soul_part", 0.0)
        ea.escape = a.get("escape", 0.0)   # an escape art: its e_art (Combat rule 10; world-depth Stage 5)
        ea.movements = list(a.get("movements", []))   # a piece's movements (2026-11-26)
        ea.movement_counter = a.get("movement_counter", "")
        ea.bypass = a.get("bypass", 0.0)
        ea.pool = a.get("pool", "qi")
        ea.convert = dict(a.get("convert", {}))
        ea.hp_cost = a.get("hp_cost", 0.0)
        ea.charges = int(a.get("charges", 1))
        ea.group = a.get("group", "")
        ea.steps = list(a.get("steps", []))
        ea.empower = list(a.get("empower", []))
        ea.is_talisman = bool(a.get("is_talisman", False))
        ea.talisman_tier = int(a.get("talisman_tier", -1))
        ea.talisman_stock = int(a.get("talisman_stock", -1))
        ea.talisman_ward_s = float(a.get("talisman_ward_s", 0.0))
        ea.talisman_ward_dur = float(a.get("talisman_ward_dur", 0.0))
        ea.talisman_cleanse_share = float(a.get("talisman_cleanse_share", 0.0))
        ea.talisman_cleanse_curses = int(a.get("talisman_cleanse_curses", 0))
        ea.talisman_template = str(a.get("talisman_template", ""))
        ea.talisman_free_slot = bool(a.get("talisman_free_slot", False))
        ea.talisman_cost_cd_mult = float(a.get("talisman_cost_cd_mult", 1.0))
        ea.free_slot_kind = str(a.get("free_slot_kind", "") or "")
        ea.is_common_rolled = bool(a.get("is_common_rolled", False))
        ea.has_user_guard = bool(a.get("has_user_guard", False))
        ea.adapted_copy = bool(a.get("adapted_copy", False))
        ea.extra_elements = tuple(str(e) for e in (a.get("extra_elements") or ()) if str(e))
        if ea.soul_pct:
            ea.c = 0.0

    for i, a in enumerate(d.get("arts", [])):
        _populate_eng_art(eb.arts[i], a)
    if d.get("alt_arts"):
        alt_raw = list(d.get("alt_arts", []))
        alt_ord = sum(1 for a in alt_raw
                      if not (isinstance(a, dict) and (a.get("talisman_free_slot") or a.get("free_slot_kind"))))
        if alt_ord > slots:
            raise BadInput("%s: %d alt_arts in %d slots (slots_by_realm + bonus_slots)" % (who, alt_ord, slots))
        alt_sim = _compile_sim_arts(alt_raw, "alt_arts")
        eb.alt_arts = [engine.Art(a.name, a.c, a.cost, a.cd, a.element, a.dtype, tuple(a.buff), tuple(a.debuff),
                                  a.heal, a.qi_restore, a.cleanse, a.m_mult) for a in alt_sim]
        for i, a in enumerate(alt_raw):
            _populate_eng_art(eb.alt_arts[i], a)
    eb.max_art_slots = slots
    eb.phu_bao = dict(d.get("phu_bao", {}))
    eb.effects = eb.effects + list(d.get("effects", [])) + (
        [{"id": "build-fields", "on": "always", "do": top_fx}] if top_fx else [])
    eb.counters = list(d.get("counters", []))
    eb.pill = dict(d.get("pill", {}))   # a prepared pill (world-depth Stage 5; smoke only)
    eb.tech_layers = dict(d.get("tech_layers", {}))   # technique id -> layer (own.tech_layer.<id>)
    eb.meters = {k: dict(v) for k, v in d.get("meters", {}).items()}   # kept counted chances (2026-11-26)
    eb.companions = list(d.get("companions", []))
    if d.get("max_companions") is not None:
        max_c = int(d["max_companions"])
        if len(eb.companions) > max_c:
            extra_comp = eb.companions[max_c] if 0 <= max_c < len(eb.companions) else eb.companions[-1]
            second_name = extra_comp.get("comp_name") or extra_comp.get("comp_id") or ("companion #%d" % (max_c + 1))
            raise BadInput("%s: %d companions exceed max_companions %d (rejected: %s)" % (
                who, len(eb.companions), max_c, second_name))
    eb.shields = [engine.Shield(**sh) for sh in d.get("shields", [])]
    for key, field in (("basic_speed_pct", "basic_speed_pct"), ("opening_haste_pct", "opening_haste_pct"),
                       ("basic_coef_add", "basic_coef_add"), ("timer_resist_pct", "timer_resist"),
                       ("ward_bill_pct", "ward_bill_pct"), ("refusals", "refusals"), ("divine_sense", "divine_sense"),
                       ("soul_res_pct", "soul_res"), ("x_soul", "x_soul"), ("tam_ma", "tam_ma"), ("boss", "boss"),
                       ("stage_mult", "stage_mult")):
        if key in d:
            setattr(eb, field, d[key])
    eb.resist = dict(d.get("resist", {}))
    eb.wards = _xw
    total_res = d.get("reserved", 0.0) + _xres
    eb.reserved = min(0.9, total_res)
    if total_res > 0.9:
        notes.append("cap_hit\t%s\treserved %.2f over reserve_cap 0.90" % (who, total_res))
    eb.stack_eff = dict(d.get("stack_eff", {}))
    eb.stack_dur = dict(d.get("stack_dur", {}))
    eb.stack_alias = {k: list(v) for k, v in (d.get("stack_alias", {}) or {}).items()}
    if d.get("no_ward"):
        # No Ward (Đạo Đồ keystone): no ward of any kind, the default ward and ward shields included (Combat Defence &
        # Healing rule 5: cannot_slot_wards, no_default_ward)
        eb.ward_pts, eb.drain, eb.wards, eb.shields = 0.0, 0.0, [], []
        eb.reserved = max(0.0, eb.reserved - _xres)
    if d.get("diagram_always"):
        eb.diagram_always = True
    bc_final = build_counts(d)
    wc_f = int(bc_final.get("weapon_count", 0))
    sc_f = int(bc_final.get("sword_count", 0))
    inc_f = min(3, max(0, int(bc_final.get("incomplete_sets", 0))))
    qmb_f = float(d.get("_qi_max_bonus_pct", 0.0) or 0.0)
    if wc_f:
        eb.weapon_count = wc_f
    if sc_f:
        eb.sword_count = sc_f
    if inc_f:
        eb.incomplete_sets = inc_f
    if qmb_f > 0.0:
        eb.qi_max_bonus_pct = qmb_f
    best_ve, best_pur = "", 0.0
    pur_map = d.get("purity") or {}
    for els in ("ice", "thunder", "wind", "light", "dark"):
        pv = float(pur_map.get(els, 0.0) or 0.0)
        if pv <= 0.0:
            continue
        has_art = False
        for ad in d.get("arts", []):
            if not isinstance(ad, dict) or ad.get("is_common_rolled"):
                continue
            if str(ad.get("element", "")) == els or els in (ad.get("extra_elements") or ()):
                has_art = True
                break
        if not has_art and pv > best_pur:
            best_pur = pv
            best_ve = els
    if best_ve:
        eb.untaught_variant_elem = best_ve
    eb.tags = tuple(d.get("tags", ()))
    eb.life = {str(k): float(v) for k, v in (d.get("life") or {}).items()}
    eb.states = list(d.get("states", []))
    try:
        engine.validate(eb)
    except engine.EngineError as e:
        raise BadInput("%s: %s" % (who, e))
    return eb


# ------------------------------------------------------------------ reference enemies
def enemy_file(kind, r):
    """Reference enemies as build files. Exact at Qi Refining; fitted elsewhere (Combat Formulas B marks the
    top-end columns re-derive)."""
    kit = [dict(id=a.name, c_art=a.c, cost_share=a.cost * sim.K["cost_scale"], cooldown=a.cd) for a in sim.kit()]
    if kind == "typical":  # L2-L5 typical (2.587); L1 carries the realm's anchor M
        return dict(name="typical", layers=[x1_for(C["typical_M"][r] / 2.587), 40, 40, 20, 10], n_body=1.0883,
                    n_qi=1.053, ward={"ws_base": C["typical_ws"][r]}, arts=kit)
    top_layers = [x1_for(C["topend_M"][r] / 70.0), 300, 250, 150, 100]  # L2-L5 at their caps (70)
    if kind == "top_end":
        return dict(name="top_end", layers=top_layers, crit={"chance": 0.5, "mult": 2.0}, n_body=1.6, n_qi=1.3,
                    ward={"ws_base": 163, "we": 156, "layers": [300, 235, 150, 100], "block": 17}, arts=kit)
    if kind == "top_end_the_tu":
        # The Qi Refining thể tu fixture (Combat Defence & Healing G) read as a typical-level thể tu at body layers
        # 2.587, so its base values are the fixture's / 2.587; at every body cap (70) it is x27.06 over the fixture.
        # Health regeneration 10.8 % of health_max a pulse after the layers (about even, Open Question 22).
        return dict(name="top_end_the_tu", layers=top_layers, crit={"chance": 0.5, "mult": 2.0}, n_body=1.2,
                    n_qi=1.0, ward={"model": "default", "block": 0},
                    body={"block": 88.3 / 2.587, "resistance": 36.1 / 2.587, "shield": 0.90,
                          "layers": [300, 250, 150, 100]},
                    health_regen_pp=10.8 / 70, arts=kit)
    raise BadInput("enemy must be typical, top_end or top_end_the_tu")


# Build-file layer budget (user decision 2026-11-13): the share of the gap between the typical and the top-end layers a
# designed build may claim, rising with realm. A build at the budget beats a typical same-realm enemy in about 10-20 s.
LAYER_BUDGET = [0.10, 0.10, 0.17, 0.23, 0.30]


def layer_budget(d, r):
    """Prints the build's claimed share of the typical-to-top-end layer gap, and OVER_BUDGET past the realm's budget.
    An observation, not a refusal: a guide may justify a claim above it."""
    lay = d.get("layers")
    if not lay:
        return None
    typ, top = enemy_file("typical", r)["layers"], enemy_file("top_end", r)["layers"]
    gap = sum(max(0.0, top[i] - typ[i]) for i in range(5))
    claim = sum(max(0.0, float(lay[i]) - typ[i]) for i in range(min(5, len(lay))))
    share = claim / gap if gap > 0 else 0.0
    tag = "OVER_BUDGET" if share > LAYER_BUDGET[r] + 1e-9 else "layer_budget"
    print("%s	layers claim %.0f %% of the typical-to-top-end gap; the %s budget is %.0f %% (FIGHT-INPUT.md)"
          % (tag, 100 * share, REALMS[r], 100 * LAYER_BUDGET[r]))
    return share


# The hand-set fields the budget also covers (user decision 2026-11-13): typical -> top-end reference, each from the
# GDD cap or the top-end enemy where one exists; art speed and accuracy have no cap and use a first guess. Sustain
# (regeneration, healing, leech) is left out on purpose: sustain is meant to have many sources.
FIELD_REFS = {
    "crit chance": (lambda d: d.get("crit", {}).get("chance", 0.15), 0.15, 0.5),
    "crit damage": (lambda d: d.get("crit", {}).get("mult", 1.7), 1.7, 3.0),
    "art speed %": (lambda d: d.get("art_speed_pct", 0.0), 0.0, 100.0),
    "art cost %": (lambda d: d.get("art_cost_pct", 0.0), 0.0, 50.0),
    "evade pp": (lambda d: d.get("evade_pct", 0.0), 0.0, 40.0),
    "accuracy pp": (lambda d: d.get("accuracy_pct", 0.0), 0.0, 40.0),
}
# Not budgeted: the pools (n_body, n_qi), because the loader folds item and technique pool modifiers into them, so they
# hold pieces, not only hand-set claims.


def field_budget(d, r):
    """Prints FIELD_OVER for each hand-set field claiming more of its typical-to-top-end gap than the realm's budget.
    Returns {field: share}. An observation, not a refusal."""
    out = {}
    for name, (get, typ, top) in FIELD_REFS.items():
        share = max(0.0, (float(get(d)) - typ) / (top - typ))
        out[name] = share
        if share > LAYER_BUDGET[r] + 1e-9:
            print("FIELD_OVER	%s claims %.0f %% of its gap (%g, typical %g, top-end %g); the %s budget is %.0f %%"
                  % (name, 100 * share, float(get(d)), typ, top, REALMS[r], 100 * LAYER_BUDGET[r]))
    return out


def x1_for(L1):
    """The x1 that gives layer L1, through the soft knee (Combat Formulas B)."""
    start, slope = C["l1_soft"]
    x1e = 100 * (L1 - 1)
    return x1e if x1e <= start else start + (x1e - start) / slope


def merge(a, b):
    out = copy.deepcopy(a)
    for k, v in b.items():
        if isinstance(v, dict) and isinstance(out.get(k), dict):
            out[k] = merge(out[k], v)
        else:
            out[k] = copy.deepcopy(v)
    return out


# ------------------------------------------------------------------ running
def run(build, enemy, seeds):
    res = [engine.fight(build, enemy, seed=s) for s in range(seeds)]
    n = len(res)
    t = sum(x["t"] for x in res) / n
    win = sum(x["win"] == "A" for x in res)
    loss = sum(x["win"] == "B" for x in res)
    other = n - win - loss

    def dry(side):
        v = [x[side].dry_at for x in res if x[side].dry_at is not None]
        return ("%.1f" % (sum(v) / len(v))) if len(v) > n / 2 else "never"
    fires = [sum(x["A"].fired[i] for x in res) / n for i in range(len(build.arts))]
    hp_left = sum(max(0.0, x["A"].hp) / x["A"].hp_max for x in res) / n
    clipped, steps, eff_counts = {}, {}, {}
    for x in res:
        for k, v in x["A"].clipped.items():
            clipped[k] = clipped.get(k, 0) + v
        for k, v in getattr(x["A"], "engine_counts", {}).items():   # step unlocks and empowers (2026-11-13)
            steps[k] = steps.get(k, 0) + v
        for k, v in getattr(x["A"], "effect_counts", {}).items():
            eff_counts[k] = eff_counts.get(k, 0) + v
    return dict(t=t, win=win, loss=loss, other=other, dry_a=dry("A"), dry_b=dry("B"), fires=fires,
                hp_left=hp_left, fat=sum(x["A"].fat for x in res) / n,
                clipped={k: v / n for k, v in clipped.items()}, steps={k: v / n for k, v in steps.items()},
                effect_counts=eff_counts)


def print_row(label, out, build):
    print("fight\t%s\tmean %.1f s\twins %d\tlosses %d\tdraws/time %d\tdry you %s\tdry foe %s\thealth left %.0f %%"
          % (label, out["t"], out["win"], out["loss"], out["other"], out["dry_a"], out["dry_b"], 100 * out["hp_left"]))
    for k, v in sorted(out.get("clipped", {}).items()):
        print("clipped	%s	%s	%.1f per fight" % (label, k, v))
    for a, f in zip(build.arts, out["fires"]):
        print("fires\t%s\t%s\t%.1f per fight%s" % (label, a.name, f, "\tNEVER_FIRED" if f == 0 else ""))
    for (ev, art), v in sorted(out.get("steps", {}).items()):
        print("%s\t%s\t%s\t%.1f per fight" % ("steps" if ev == "step_unlocked" else "empowers", label, art, v))


def matchups(args, d, r):
    if args.matrix:
        return [(k, g) for k in ("typical", "top_end") for g in (0, 1, 2) if r + g < 5]
    return [(args.enemy or d.get("enemy", "typical"), args.gap)]


def run_all(d, r, args, label_prefix=""):
    notes = []
    build = to_build(d, r, notes, "build")
    results = {}
    for kind, gap in matchups(args, d, r):
        er = r + gap
        if er > 4:
            raise BadInput("--gap %d from %s is past Deity Transformation" % (gap, REALMS[r]))
        enemy = to_build(merge(enemy_file(kind, er), d.get("enemy_overrides", {})), er, notes, "enemy")
        label = "%s%s %s+%d" % (label_prefix, kind, REALMS[er], gap)
        results[(kind, gap)] = run(build, enemy, args.seeds)
        print_row(label, results[(kind, gap)], build)
    return build, notes, results


def remove_piece(d, piece):
    d = copy.deepcopy(d)
    eids = [e.get("id") for e in d.get("effects", [])]
    if piece in eids:
        d["effects"] = [e for e in d["effects"] if e.get("id") != piece]
        return d
    ids = [a.get("id") for a in d.get("arts", [])]
    if piece in ids:
        d["arts"] = [a for a in d["arts"] if a.get("id") != piece]
        return d
    parts = piece.split(".")
    node = d
    for p in parts[:-1]:
        if not isinstance(node, dict) or p not in node:
            raise BadInput("WITHOUT_NOT_FOUND\t%s" % piece)
        node = node[p]
    if not isinstance(node, dict) or parts[-1] not in node:
        raise BadInput("WITHOUT_NOT_FOUND\t%s (an art id, a top-level key or a dotted key)" % piece)
    del node[parts[-1]]
    return d


# ------------------------------------------------------------------ selftest: the simulator's own scenario table
EXPECTED = {  # sim.scenarios(), 20 seeds, recorded 2026-11-11 after the ward and body layers
    "typical mirror": (36.7, 6, 13), "sustain vs typical": (35.7, 20, 0), "burst vs typical": (22.8, 0, 20),
    "healer mirror (stall check)": (65.8, 5, 7), "healer vs typical": (47.2, 8, 12),
    "fire stacks vs typical": (26.3, 19, 0), "fire stacks vs cleanser": (24.4, 20, 0),
    "water/wood vs typical": (31.7, 18, 1), "ice lock vs typical": (23.7, 20, 0),
    "typical vs +1 realm": (8.8, 0, 20), "top-end mirror (layers)": (35.2, 13, 7),
    "top-end vs typical": (2.0, 20, 0), "top-end the^ tu vs top-end": (57.6, 10, 9),
    "top-end the^ tu mirror": (69.3, 5, 6),
}


def selftest():
    ok = check_constants()
    names = set()
    for name, a, b in sim.scenarios():
        names.add(name)
        res = [sim.fight(a, b, seed=s) for s in range(20)]
        got = (round(sum(x["t"] for x in res) / 20, 1), sum(x["win"] == "A" for x in res),
               sum(x["win"] == "B" for x in res))
        exp = EXPECTED.get(name)
        if exp is None:
            print("SELFTEST_NEW\t%s\t%s (no recorded value: add it to EXPECTED)" % (name, got))
            ok = False
        elif abs(got[0] - exp[0]) > 0.05 or got[1:] != exp[1:]:
            print("SELFTEST_FAIL\t%s\texpected %s, got %s" % (name, exp, got))
            ok = False
        else:
            print("selftest_ok\t%s\t%.1f s, %d-%d" % (name, got[0], got[1], got[2]))
    for name in sorted(set(EXPECTED) - names):
        print("SELFTEST_MISSING\t%s\tno longer in sim.scenarios()" % name)
        ok = False
    # The loader's reference enemies must reproduce the simulator's own builds at Qi Refining
    for name, a, b in (("typical mirror", "typical", "typical"), ("top-end mirror (layers)", "top_end", "top_end"),
                       ("top-end vs typical", "top_end", "typical"),
                       ("top-end the^ tu vs top-end", "top_end_the_tu", "top_end")):
        notes = []
        A = to_build(enemy_file(a, 0), 0, notes, "a")
        B = to_build(enemy_file(b, 0), 0, notes, "b")
        res = [engine.fight(A, B, seed=s) for s in range(20)]
        got = (round(sum(x["t"] for x in res) / 20, 1), sum(x["win"] == "A" for x in res),
               sum(x["win"] == "B" for x in res))
        sb = {n: (x, y) for n, x, y in sim.scenarios()}[name]
        ref = [engine.fight(engine.from_sim(sb[0]), engine.from_sim(sb[1]), seed=s) for s in range(20)]
        exp = (round(sum(x["t"] for x in ref) / 20, 1), sum(x["win"] == "A" for x in ref),
               sum(x["win"] == "B" for x in ref))
        # the engine is millisecond-exact, so rounding in the loader's anchors (M 3.27325 against 3.273) can move a
        # kill across a pulse: 2 % and two wins of tolerance
        if abs(got[0] - exp[0]) > 0.02 * exp[0] or abs(got[1] - exp[1]) > 2 or abs(got[2] - exp[2]) > 2:
            print("LOADER_FAIL\t%s\tthe loader's enemies give %s, sim.py's builds %s" % (name, got, exp))
            ok = False
        else:
            print("loader_ok\t%s\t%.1f s, %d-%d" % (name, got[0], got[1], got[2]))
    for r in range(5):
        notes = []
        for kind, target in (("typical", C["typical_M"][r]), ("top_end", C["topend_M"][r])):
            m = to_build(enemy_file(kind, r), r, notes, kind).M
            if abs(m - target) > 0.01 * target:
                print("LOADER_FAIL\t%s at %s\tM %.2f, anchor %.2f" % (kind, REALMS[r], m, target))
                ok = False
    import regress
    import test_engine
    print("engine regression against sim.py (40 seeds):")
    if regress.main():
        ok = False
    print("engine mechanism tests:")
    if test_engine.main():
        ok = False
    print("selftest\t%s" % ("passed" if ok else "FAILED"))
    return ok


def print_numbers():
    """The numbers a build is designed against, each read from this file's GDD-anchored table (checked first), so
    a session does not read GDD sections for them. Exit 1 when an anchor drifted: the numbers are then stale."""
    ok = check_constants()
    if not ok:
        print("NOT_VERIFIED\tthe values below may be out of date; read the drifted GDD lines named above")
    realm_names = "Qi Refining / Foundation / Core Formation / Nascent Soul / Deity Transformation"
    rows = [
        ("realms", realm_names),
        ("fight unit U_r", " / ".join(str(u) for u in sim.U)),
        ("health, linh luc", "health_units %s x U x n_body; qi_units %s x U x n_qi (Combat A)"
         % (C["health_units"], C["qi_units"])),
        ("offence layers", "M = L1..L5; caps %s; L1 past +%d counts x%s (Combat B). W fills only L1"
         % (" / ".join(map(str, C["layer_caps"])), C["l1_soft"][0], C["l1_soft"][1])),
        ("typical M", " / ".join(map(str, C["typical_M"])) + "  (L2-L5 typical 1.4, 1.4, 1.2, 1.1)"),
        ("top-end M", " / ".join(map(str, C["topend_M"])) + "  (L2-L5 at their caps)"),
        ("crit caps", "chance %s, multiplier %s; base chance 0, base multiplier 1.5" % (C["crit_chance_cap"],
                                                                                      C["crit_mult_cap"])),
        ("art lint", "c_art <= 1 x (1 + %s x cost_share) + %s x (cooldown - 1); heal lint x%s"
         % (C["art_lint"][0], C["art_lint"][1], C["heal_lint_ratio"])),
        ("art cost, cooldown", "cost_share %s-%s of qi_max; cooldown %s-%s s, floor %s s"
         % (C["cost_share"][0], C["cost_share"][1], C["cooldown_range"][0], C["cooldown_range"][1], C["cooldown_min"])),
        ("art slots", " / ".join(map(str, C["slots_by_realm"])) + " by realm, plus bonus slots"),
        ("linh luc regen", "%s of qi_max a pulse; bonus on a log curve, k %s, no cap (Combat E)"
         % (C["regen_base"], C["regen_k"])),
        ("fatigue", "from %s s: %s x U x n^%s a pulse, n = 1, 2, 3 ...; ends every fight"
         % (C["fatigue_start"], C["fatigue_units"], C["fatigue_pow"])),
        ("suppression", " / ".join(map(str, C["suppression"])) + " for a gap of 0-4 realms"),
        ("resistance", "points, R / (100 + R) stopped, no cap; the Common Ward %s points at ws 0, drain 0.328"
         % C["common_ward"]),
        ("typical ward strength", " / ".join(map(str, C["typical_ws"])) + " by realm (ws = ws_base for typical layers)"),
        ("typical block", " / ".join(map(str, C["typical_block"])) + " rating; block_unit "
         + " / ".join(map(str, C["block_unit"]))),
        ("default ward", "%s points, drain %s, ward strength does not apply" % C["default_ward"]),
        ("ward layers W2-W5", "caps %s; 1 + ws/100 = (1 + ws_base/100) x M_w / %s; W3 = 100 x %s x a_w; ward gear also "
         "adds 100 x %s x a_w to ws_base (Combat Defence A0)"
         % (" / ".join(map(str, C["defence_layer_caps"])), C["w_ref"], C["layer_gear_scale"], C["ward_gear_scale"])),
        ("body layers B2-B5", "same caps; bs_mult scales body block, body resistance, health regen, not the body "
         "shield; B3 = 100 x %s x a_b; no reference value" % C["layer_gear_scale"]),
        ("top-end anchors", "top-end mirror ~35 s, top end vs typical one volley (2 s), typical mirror ~37 s, "
         "top-end the^ tu vs top-end ward build about even at 10.8 % health regen a pulse (simulator)"),
    ]
    for k, v in rows:
        print("number\t%s\t%s" % (k, v))
    print("number\telement stacks\tper stack, simulator's table (Effects System Formulas D): buff %s; debuff %s" % (
        ", ".join("%s %s" % (e, " ".join("%s %s" % kv for kv in d.items())) for e, d in sim.BUFF.items()),
        ", ".join("%s %s" % (e, " ".join("%s %s" % kv for kv in d.items())) for e, d in sim.DEBUFF.items())))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description="A build file on the canonical combat simulator")
    ap.add_argument("build", nargs="?")
    ap.add_argument("--selftest", action="store_true")
    ap.add_argument("--matrix", action="store_true")
    ap.add_argument("--enemy", choices=["typical", "top_end", "top_end_the_tu"])
    ap.add_argument("--gap", type=int, default=0)
    ap.add_argument("--timeline", action="store_true")
    ap.add_argument("--without")
    ap.add_argument("--seeds", type=int, default=20)
    ap.add_argument("--numbers", action="store_true")
    args = ap.parse_args()
    if args.selftest:
        return 0 if selftest() else 1
    if args.numbers:
        return print_numbers()
    if not args.build:
        ap.error("a build file or --selftest is needed")
    try:
        with open(args.build, encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError) as e:
        print("BAD_INPUT\t%s" % e)
        return 2
    try:
        drift_ok = check_constants()
        if not drift_ok:
            print("NOT_ASSESSED\tconstants drifted: results below are observations from out-of-date values")
        d = expand_library(d)
        r = realm_index(d.get("realm", "luyen_khi"))
        layer_budget(d, r)
        field_budget(d, r)
        build, notes, base = run_all(d, r, args)
        if args.without:
            print("without\t%s" % args.without)
            _, _, wo = run_all(remove_piece(d, args.without), r, args, label_prefix="without ")
            for key in base:
                b, w = base[key], wo[key]
                same = abs(b["t"] - w["t"]) < 0.05 and b["win"] == w["win"] and b["loss"] == w["loss"]
                print("identity\t%s+%d\t%s\tmean %.1f -> %.1f s\twins %d -> %d" % (
                    key[0], key[1], "NO_CHANGE" if same else "changed", b["t"], w["t"], b["win"], w["win"]))
        if args.timeline:
            kind, gap = matchups(args, d, r)[0]
            enemy = to_build(merge(enemy_file(kind, r + gap), d.get("enemy_overrides", {})), r + gap, [], "enemy")
            out = sim.fight(build, enemy, seed=0, trace=True)
            print("timeline\tt\tyou_hp\tyou_qi\tfoe_hp\tfoe_qi\t(shares of maximum; seed 0 against %s+%d)" % (kind, gap))
            for row in out["rows"]:
                print("timeline\t%d\t%.2f\t%.2f\t%.2f\t%.2f" % row[:5])
            print("timeline_end\t%s\t%.2f s" % (out["win"].replace("A", "you").replace("B", "foe"), out["t"]))
        for n in sorted(set(notes)):
            if n.startswith("soft_knee\tenemy"):
                continue  # the reference enemies' own L1 fit, the same on every run
            print(n)
        if r > 0:
            print("model_note\tenemies are exact at Qi Refining and fitted at %s (Combat Formulas B: re-derive)"
                  % REALMS[r])
        print("model_note\tnot modelled by the engine: escape, a main ward paid other than by drain (extra wards run "
              "every model), companion targets (shield, heal, Down), boss phases and telegraphs, carried spirit "
              "stones; everything else runs as Effects (engine.py, assets/data/combat_effects.json)")
        for u in d.get("unmodelled", []):
            print("UNMODELLED\t%s" % u)
    except BadInput as e:
        print("BAD_INPUT\t%s" % e)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
