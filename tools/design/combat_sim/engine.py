"""Combat engine v2: Python bindings over the single-source-of-truth C++17 combat engine
(native/fight_core, ADR-0015 Stage 2 cutover).

Keeps all combat constants (loaded from assets/data/combat_engine.json), dataclasses (Art, Shield,
Build), validation, and pure helper functions (ms, from_sim, stack_pct, stack_power, supp,
art_ctx, match, override, validate). All simulation execution runs in native C++17 via
_native_bridge.py (fight_core_py.dll / libfight_core_py.so).

Run: python -I tools/design/combat_sim/engine.py          (self-check scenarios)
"""
import copy
import json
import math
import os
from dataclasses import dataclass, field

# ------------------------------------------------------------------ constants
# One source for all engines (ADR-0001 / ADR-0015): assets/data/combat_engine.json.
_DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "data", "combat_engine.json")
with open(_DATA, encoding="utf-8") as _f:
    _C = json.load(_f)
K = {k: (tuple(v) if isinstance(v, list) else v) for k, v in _C["K"].items()}
U = list(_C["U"])
SUPP = list(_C["SUPP"])
BLOCK_UNIT = list(_C["BLOCK_UNIT"])
_REALMS_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "data", "cultivation_realms.json")
with open(_REALMS_PATH, encoding="utf-8") as _rf:
    REALM_LIFESPAN = [float(r.get("lifespan", 0.0)) for r in json.load(_rf).get("realms", [])]

BUFF = _C["BUFF"]
DEBUFF = _C["DEBUFF"]
ELEMENTS = {"", "fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "light", "dark"}
DTYPES = {"phys", "elem", "fire", "cold", "lightning", "force", "chaos", "soul", "light"}
TICK_TYPE = _C["TICK_TYPE"]
ELEM_TYPE = _C["ELEM_TYPE"]
STATUS = _C["STATUS"]

EVENTS = set(_C["EVENTS"])
EVENT_ALIAS = dict(_C.get("EVENT_ALIAS", {}))
MOD_KEYS = set(_C["MOD_KEYS"])
ACTIONS = set(_C["ACTIONS"])
MAX_EFFECT_DEPTH = 64
# MP-15 (SB-06 Phase 1): fastest active non-escape art opens at 0.45x initial CD (enforced in native/fight_core).
FIRST_ART_OPENING_CD_MULT = 0.45

# MP-30 / W2-19: Combat Belt Pill parity (matches native/fight_core pack_common.hpp:2094-2111 & fighter_compiler.gd:445-486).
BELT_PILL_MODES = {
    "heal_hp_pct": 1,
    "gain_qi_pct": 2,
    "cleanse_debuffs": 3,
    "soul_shield_pct": 4,
}
BELT_PILL_TRIGGERS = {
    "hp_below": ("own.hp_share", "<="),
    "qi_below": ("own.qi_share", "<="),
    "debuffs_gte": ("own.cleansable", ">="),
}
BELT_PILL_QUALITY_STEP = 0.15
BELT_PILL_EFFECT_PCT_FLOOR = 0.5
_RECIPES_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "assets", "data", "items_recipes.json")
_BELT_RECIPES_CACHE = None


class EngineError(Exception):
    pass


def ms(sec):
    return int(math.floor(sec * 1000 + 0.5))


# ------------------------------------------------------------------ records
@dataclass
class Art:
    name: str
    c: float = 0.0
    cost: float = 0.05            # pre-#44 cost share (x cost_scale), as in sim.py
    cd: float = 3.0
    element: str = ""
    dtype: str = "phys"
    buff: tuple = ()
    debuff: tuple = ()
    heal: float = 0.0
    qi_restore: float = 0.0
    cleanse: int = 0
    m_mult: float = 1.0
    tags: tuple = ()
    guards: list = field(default_factory=list)   # conditions, all must hold [Combat 13; R30 two guards]
    statuses: list = field(default_factory=list)  # [{"id": "sundered", "stacks": 1}] applied on hit
    split: list = field(default_factory=list)    # sub-hit shares [R23]; empty = one hit
    soul_pct: float = 0.0                        # a soul art [E2]
    soul_part: float = 0.0                       # an added Soul part share [R11]
    bypass: float = 0.0                          # bypass_share on this art's hits [R2]
    pool: str = "qi"                             # qi | tam_ma | than_thuc [R12]
    convert: dict = field(default_factory=dict)  # {"to": dtype, "share": x}: a share of the hit becomes another type
    hp_cost: float = 0.0                         # share of health_max paid on firing, besides linh luc [Effects 6]
    charges: int = 1                             # firings stored; spent ones come back together after the cooldown
    group: str = ""                              # the technique (cong phap) that carries it, for cross-art conditions
    steps: list = field(default_factory=list)    # multi-step art: [{"unlock": conds, "pay": actions, overrides...}]
    empower: list = field(default_factory=list)  # [{"if": conds, "pay": actions, "c_mult", overrides...}]
    escape: float = 0.0                          # an escape art: its base e_art (Combat rule 10, Formulas I)
    movements: list = field(default_factory=list)  # a piece's movements [{n, do}] (2026-11-26; Nine Shao)
    movement_counter: str = ""                   # the counter that holds the last movement played
    # M1 Talismans (story-004): optional combat talisman fields (kept in LATE_ART_FIELDS at default values)
    is_talisman: bool = False                    # source: talisman (zero-qi battery exemption, stock, formation cost->cd)
    talisman_tier: int = -1                      # 0..4 native realm tier for attack/cleanse scaling (-1 = non-talisman)
    talisman_stock: int = -1                     # usable_in_fight cap (-1 = unlimited)
    talisman_ward_s: float = 0.0                 # precomputed cast talisman shield HP (kim_cuong; W4_tal)
    talisman_ward_dur: float = 0.0               # cast talisman shield duration in seconds (kim_cuong)
    talisman_cleanse_share: float = 0.0          # cleanse_share_talisman (0.50 on thanh_tam)
    talisman_cleanse_curses: int = 0             # max cleansable curses attempted per firing (1 on thanh_tam)
    talisman_template: str = ""                  # template id for post-fight usage settlement
    talisman_free_slot: bool = False             # true when slotted in free_slots[talisman]
    talisman_cost_cd_mult: float = 1.0           # Formation +art_cost_pct converted to cooldown mult post-art_speed_pct
    free_slot_kind: str = ""                     # Track C R4: non-talisman free slot kind ("" = normal slot)


@dataclass
class Shield:
    size: float                  # absolute bar size as a share of qi_max (ward) or health_max (body)
    body: bool = False
    standing: bool = True        # standing ward shields recharge
    stops: dict = field(default_factory=dict)   # dtype -> share stopped; default by kind
    pieces: int = 1
    floor: float = 0.0           # R25: past 0 keeps stopping this share


@dataclass
class Build:
    name: str
    realm: int = 0
    M: float = 3.273
    layers: list = None          # x1..x5 points; when given, Effect mods on layers are exact
    crit: float = 0.15
    crit_mult: float = 1.7
    evade: float = 0.0
    acc: float = 0.0
    n_body: float = 1.0883
    n_qi: float = 1.053
    ward_pts: float = 448.0
    drain: float = 0.959
    block: float = 15.0
    regen_bonus: float = 0.0
    hregen: float = 0.0
    cost_red: float = 0.0
    gain_on_hit: float = 0.0
    leech_qi: float = 0.0
    leech_hp: float = 0.0
    hp_pay: float = 0.0
    healing: float = 0.0
    cleanse_pulse: int = 0
    cleanse_cost: float = 0.0
    cleanse_share: float = 0.0
    art_speed_pct: float = 0.0
    basic_speed_pct: float = 0.0
    opening_haste_pct: float = 0.0
    basic_coef_add: float = 0.0
    ward_layer: float = 1.0
    body_pts: float = 0.0
    body_block: float = 0.0
    bs_mult: float = 1.0
    body_shield: float = 0.0
    resist: dict = field(default_factory=dict)     # typed resistance points
    shields: list = field(default_factory=list)    # ward shields (Shield)
    arts: list = field(default_factory=list)
    purity: dict = field(default_factory=dict)
    effects: list = field(default_factory=list)    # Effect records (dicts)
    counters: list = field(default_factory=list)   # self-counter definitions (dicts)
    pill: dict = field(default_factory=dict)       # a prepared pill: {element, grade, fail} (2026-11-26, smoke only)
    meters: dict = field(default_factory=dict)     # kept counted chances {id: {start, p}} (2026-11-26; Playing Past the Break)
    tech_layers: dict = field(default_factory=dict)  # technique id -> layer, read as own.tech_layer.<id> (2026-11-26)
    companions: list = field(default_factory=list)  # {"c": coefficient, "dtype": ..., "cd": s}
    divine_sense: float = 1.0
    soul_res: float = 0.0
    x_soul: float = 0.0
    tam_ma: float = 0.0
    timer_resist: float = 0.0
    ward_bill_pct: float = 0.0
    refusals: int = 1
    boss: bool = False
    tags: tuple = ()
    life: dict = field(default_factory=dict)       # extensible R13 life map {key: float} (own/foe.life.<key>)
    states: list = field(default_factory=list)     # forms and stances [R29]: {"id", "mods", "suppress", "start"}
    reserved: float = 0.0
    stage_mult: float = 1.0
    stack_eff: dict = field(default_factory=dict)
    stack_dur: dict = field(default_factory=dict)
    wards: list = field(default_factory=list)
    stack_alias: dict = field(default_factory=dict)
    phu_bao: dict = field(default_factory=dict)
    # Formations rule 9 (a-formation-that-walks): pre-fight diagram laying flag; unannotated class attribute so
    # dataclasses.asdict() leaves combat_library.json / sim_defaults.json untouched while compile parity reads it.
    diagram_always = False
    # Earth Vein Tap (#3839) & Burning Lifespan (#2893, AC-EF-39): unannotated class attributes keeping asdict() clean.
    formation_standing = False
    base_lifespan = 0.0
    # Track C R30: optional 2nd loadout bar & ordinary slot cap (unannotated so build_defaults stays clean unless set).
    alt_arts: list = field(default_factory=list)
    max_art_slots = 0
    # Sprint 3 compile-time Profile metadata (unannotated so dataclasses.asdict() leaves defaults untouched).
    weapon_count = 0
    sword_count = 0
    incomplete_sets = 0
    qi_max_bonus_pct = 0.0
    untaught_variant_elem = ""


def from_sim(b):
    """An old sim.Build (and its sim.Art list) as an engine Build. The old keystone fields become Effects."""
    kw = {k: getattr(b, k) for k in Build.__dataclass_fields__ if hasattr(b, k) and k not in ("arts", "effects")}
    arts = [Art(a.name, a.c, a.cost, a.cd, a.element, a.dtype, tuple(a.buff), tuple(a.debuff), a.heal,
                a.qi_restore, a.cleanse, a.m_mult) for a in b.arts]
    eff = []
    if getattr(b, "k_burn", 0):
        eff.append({"id": "embers", "on": "tick_dealt", "filter": {"element": "fire"}, "do": [{"gain_qi": {"of": "amount", "share": b.k_burn}}]})
    if getattr(b, "k_fire_pen", 0):
        eff.append({"id": "embers-close", "on": "always", "do": [{"mod": {"dmg_more": -b.k_fire_pen, "element": "fire"}}]})
    if getattr(b, "k_art", 0):
        eff.append({"id": "breath-between-blows", "on": "art_fired", "do": [{"gain_qi": {"share": b.k_art}}]})
    if getattr(b, "k_crit_any", 0):
        eff.append({"id": "storm-battery", "on": "crit", "do": [{"gain_qi": {"share": b.k_crit_any}}]})
    if getattr(b, "k_crit_phys", 0):
        eff.append({"id": "edge-returns", "on": "crit", "filter": {"dtype": "phys"}, "do": [{"gain_qi": {"share": b.k_crit_phys}}]})
    if getattr(b, "curse_wither", False):
        eff.append({"id": "wither-on-hit", "on": "hit_landed", "do": [{"status": {"id": "withering"}}]})
    if getattr(b, "curse_stagnate", False):
        eff.append({"id": "stagnate-on-hit", "on": "hit_landed", "do": [{"status": {"id": "stagnation"}}]})
    for k in ("k_noncrit_pen", "k_poison_leech", "k_prevented", "k_water_nodr", "k_water_pp", "k_frost"):
        if getattr(b, k, 0):
            raise EngineError("from_sim: keystone %s has no engine Effect yet" % k)
    kw["arts"], kw["effects"] = arts, eff
    return Build(**kw)


def stack_pct(table, el, kind):
    """A build's stack effect or duration % for one element and kind (keys "<el>|<kind>", "*" for any)."""
    return sum(table.get(k, 0.0) for k in ("%s|%s" % (el, kind), "%s|*" % el, "*|%s" % kind, "*|*"))


def stack_power(build, el, kind=None):
    p = build.purity.get(el, 0.0)
    if el == "water":
        p += K["water_ice_share"] * build.purity.get("ice", 0.0)
    elif el == "ice":
        p += K["water_ice_share"] * build.purity.get("water", 0.0)
    extra = stack_pct(build.stack_eff, el, kind or "*") if build.stack_eff else 0.0
    return (1 + K["purity_stack_power"] * p) * (1 + extra / 100)


def supp(att, dfn, pierce=0.0):
    """Combat Formulas H: supp(g, P) = 1 - s_g (1 - P), P = min(pierce_cap, sum pierce_pct / 100)."""
    g = SUPP[min(max(0, dfn.b.realm - att.b.realm), 4)]
    return 1 - g * (1 - min(K["pierce_cap"], max(0.0, pierce)))


def art_ctx(a):
    """The context an art's own reads use (speed, cost, soul multiplier), the same keys as a hit's context, so a
    scoped modifier (Fire arts, Sword arts, curse arts) matches the arts it names and no other."""
    return {"dtype": a.dtype, "element": a.element, "tags": a.tags, "kind": "art", "art_id": a.name, "group": a.group}


def match(filt, ctx):
    if not filt:
        return True
    ctx = ctx or {}
    for k, v in filt.items():
        if k in MOD_KEYS or k in ("for", "stack"):
            continue
        if k == "tags":
            have = ctx.get("tags", ())
            if not (set(v) & set(have) or ("art" in v and ctx.get("kind") == "art")):
                return False
        elif k == "not_tags":
            have = ctx.get("tags", ())
            if (set(v) & set(have)) or ("art" in v and ctx.get("kind") == "art"):
                return False
        elif k == "is_crit":
            if bool(ctx.get("crit", False)) != bool(v):
                return False
        elif k == "source":
            if ctx.get("source") != v:
                return False
        elif k == "dtype":
            got = ctx.get("dtype")
            if got != v and not (got == "elem" and ELEM_TYPE.get(ctx.get("element", "")) == v):
                return False
        elif k == "not_art_id":
            if ctx.get("art_id") in (v if isinstance(v, (list, tuple)) else [v]):
                return False
        elif k in ("element", "kind", "status", "art_id", "group"):
            if ctx.get(k) != v:
                return False
    return True


OVERRIDE = {"c_art": "c", "statuses": "statuses", "buff": "buff", "debuff": "debuff", "split": "split",
            "convert": "convert", "bypass": "bypass", "c_heal": "heal", "qi_restore": "qi_restore", "cleanse": "cleanse",
            "soul_part": "soul_part", "dtype": "dtype", "kind": "dtype", "tags": "tags"}


def override(a, spec):
    """A copy of art `a` with a step's or an empower's fields applied; `c_mult` multiplies the coefficient."""
    b = copy.copy(a)
    for k, v in spec.items():
        if k in OVERRIDE:
            setattr(b, OVERRIDE[k], tuple(v) if k in ("buff", "debuff", "tags") else v)
    if "c_mult" in spec:
        b.c = b.c * spec["c_mult"]
    if "add_statuses" in spec:
        b.statuses = list(b.statuses) + list(spec["add_statuses"])
    return b


def _check_filter(b, e, filt, where):
    if not isinstance(filt, dict):
        return
    if "dtype" in filt and filt["dtype"] not in DTYPES:
        raise EngineError("%s: Effect %s: %s dtype %r is not one of %s" % (b.name, e["id"], where, filt["dtype"], sorted(DTYPES)))
    if "element" in filt and filt["element"] not in ELEMENTS:
        raise EngineError("%s: Effect %s: %s element %r is not one of %s" % (b.name, e["id"], where, filt["element"], sorted(ELEMENTS)))


def _check_read(b, e, key):
    side, _, k = str(key).partition(".")
    for pre, ok in (("buff.", ELEMENTS - {""}), ("debuff.", ELEMENTS - {""}), ("status.", set(STATUS) | {"internal_injury"})):
        if k.startswith(pre) and k[len(pre):] not in ok:
            raise EngineError("%s: Effect %s: read %r: %r is not one of %s" % (b.name, e["id"], key, k[len(pre):], sorted(ok)))
    if k.startswith("layer.") and k[6:] not in ("L1", "L2", "L3", "L4", "L5"):
        raise EngineError("%s: Effect %s: read %r: %r is not one of L1..L5" % (b.name, e["id"], key, k[6:]))
    if k.startswith("has_tag.") and not k[8:]:
        raise EngineError("%s: Effect %s: read %r: missing tag" % (b.name, e["id"], key))
    if k.startswith("life.") and not k[5:]:
        raise EngineError("%s: Effect %s: read %r: missing life key" % (b.name, e["id"], key))


def _check_conds(b, e, conds):
    for c in conds or []:
        if "any" in c:
            _check_conds(b, e, c["any"])
        elif "read" in c:
            _check_read(b, e, c["read"])


def belt_pill_mode(effect_kind):
    """Map Combat Belt Pill effect kind string to C++ `belt_pill_mode` (1..4, or 0 for legacy smoke)."""
    if not effect_kind:
        return 0
    return BELT_PILL_MODES.get(str(effect_kind).strip().lower(), 0)


def load_combat_belt_recipes():
    """Load belt-eligible alchemy recipes from assets/data/items_recipes.json keyed by recipe id."""
    global _BELT_RECIPES_CACHE
    if _BELT_RECIPES_CACHE is None:
        with open(_RECIPES_PATH, encoding="utf-8") as rf:
            raw = json.load(rf)
        out = {}
        for rec in raw.get("recipes", []):
            if isinstance(rec, dict) and isinstance(rec.get("combat_belt"), dict) and rec.get("id"):
                out[str(rec["id"])] = rec
        _BELT_RECIPES_CACHE = out
    return _BELT_RECIPES_CACHE


def compile_combat_belt_pill(recipe_or_spec, quality=0, pill_effect_pct=0.0, recipe_id=""):
    """Compile a Combat Belt Pill into the exact inline Effect executed by native/fight_core.

    Mirrors FighterCompiler.compile_combat_belt_pill() (fighter_compiler.gd:445-486):
      scale = (1 + 0.15 * quality) * max(0.5, 1 + pill_effect_pct / 100.0)
      cleanse_debuffs rounds to max(1, round(value * scale))
    """
    rid = str(recipe_id or "")
    pill_name = ""
    if isinstance(recipe_or_spec, str):
        rid = recipe_or_spec
        rdef = load_combat_belt_recipes().get(rid)
        if rdef is None:
            raise EngineError("compile_combat_belt_pill: unknown combat belt recipe %r" % (rid,))
        cb = rdef["combat_belt"]
        pill_name = str(rdef.get("name") or rid)
    elif isinstance(recipe_or_spec, dict) and isinstance(recipe_or_spec.get("combat_belt"), dict):
        cb = recipe_or_spec["combat_belt"]
        rid = rid or str(recipe_or_spec.get("id") or "")
        pill_name = str(recipe_or_spec.get("name") or rid)
    elif isinstance(recipe_or_spec, dict):
        cb = recipe_or_spec
        pill_name = rid
    else:
        raise EngineError("compile_combat_belt_pill: expected recipe id or dict, got %r" % (type(recipe_or_spec).__name__,))

    trigger_k = str(cb.get("trigger", "")).strip().lower()
    if trigger_k not in BELT_PILL_TRIGGERS:
        raise EngineError("compile_combat_belt_pill: unknown trigger %r (expected one of %s)"
                          % (trigger_k, sorted(BELT_PILL_TRIGGERS)))
    eff_kind = str(cb.get("effect", "")).strip().lower()
    mode = BELT_PILL_MODES.get(eff_kind, 0)
    if mode <= 0:
        raise EngineError("compile_combat_belt_pill: unknown belt_effect %r (expected one of %s)"
                          % (eff_kind, sorted(BELT_PILL_MODES)))

    threshold = float(cb.get("threshold", 0.0))
    base_val = float(cb.get("value", 0.0))
    q_int = int(quality)
    scale = (1.0 + BELT_PILL_QUALITY_STEP * float(q_int)) * max(BELT_PILL_EFFECT_PCT_FLOOR, 1.0 + float(pill_effect_pct) / 100.0)
    eff_val = max(0.0, base_val * scale)
    if eff_kind == "cleanse_debuffs":
        eff_val = float(max(1, int(math.floor(eff_val + 0.5))))

    read_key, op = BELT_PILL_TRIGGERS[trigger_k]
    eff_id = "combat_belt:" + (rid if rid else eff_kind)
    inline_eff = {
        "id": eff_id,
        "on": "pulse",
        "limit": {"per_fight": 1},
        "if": [{"read": read_key, "op": op, "value": threshold}],
        "do": [{"burn_pill": {"belt_effect": eff_kind, "value": eff_val}}],
    }
    return {
        "ok": True,
        "recipe_id": rid,
        "name": pill_name or rid or eff_kind,
        "quality": q_int,
        "dan_doc": int(cb.get("dan_doc", 0)),
        "trigger": trigger_k,
        "threshold": threshold,
        "effect_kind": eff_kind,
        "belt_pill_mode": mode,
        "value": eff_val,
        "effect": inline_eff,
    }


def attach_combat_belt_pill(build, recipe_or_spec, quality=0, pill_effect_pct=0.0, recipe_id=""):
    """Attach (or replace) a Combat Belt Pill inline Effect on a Build in-place and return its compiled spec."""
    compiled = compile_combat_belt_pill(recipe_or_spec, quality=quality, pill_effect_pct=pill_effect_pct, recipe_id=recipe_id)
    build.effects = [e for e in (build.effects or []) if not str(e.get("id", "")).startswith("combat_belt:")]
    build.effects.append(compiled["effect"])
    return compiled


def validate(b):
    for e in b.effects:
        if "id" not in e:
            raise EngineError("%s: an Effect has no id" % b.name)
        _check_filter(b, e, e.get("filter"), "filter")
        _check_conds(b, e, e.get("if"))
        if e.get("scale"):
            _check_read(b, e, e["scale"].get("read", ""))
        if e.get("on") in EVENT_ALIAS:
            e["on"] = EVENT_ALIAS[e["on"]]
        if e.get("on") not in EVENTS:
            raise EngineError("%s: Effect %s: event %r is not in the engine" % (b.name, e["id"], e.get("on")))
        for a in e.get("do", []):
            if len(a) != 1:
                raise EngineError("%s: Effect %s: one verb per action, got %s" % (b.name, e["id"], list(a)))
            (verb, arg), = a.items()
            if verb == "cull":
                continue
            if verb not in ACTIONS:
                raise EngineError("%s: Effect %s: action %r is not in the engine" % (b.name, e["id"], verb))
            if verb == "mod":
                _check_filter(b, e, arg, "mod")
                if abs(arg.get("cost_red", 0)) > 1:
                    raise EngineError("%s: Effect %s: cost_red %r is a share of the cost (0.1 = 10 %%), not points"
                                      % (b.name, e["id"], arg["cost_red"]))
                bad = [k for k in arg if k not in MOD_KEYS and k not in ("for", "dtype", "element", "tags", "kind", "stack",
                                                                         "status", "not_tags", "is_crit", "group", "art_id")]
                if bad:
                    raise EngineError("%s: Effect %s: mod keys %s are not in the engine" % (b.name, e["id"], bad))
            if verb == "stacks" and isinstance(arg, dict) and arg.get("el", "") not in ELEMENTS:
                raise EngineError("%s: Effect %s: stacks element %r is not an engine element" % (b.name, e["id"], arg.get("el")))
            if verb == "status" and isinstance(arg, dict) and arg.get("dtype") and arg["dtype"] not in DTYPES:
                raise EngineError("%s: Effect %s: status dtype %r is not one of %s" % (b.name, e["id"], arg["dtype"], sorted(DTYPES)))
            if verb == "ground_tag" and (not isinstance(arg, dict) or not arg.get("tag")):
                raise EngineError("%s: Effect %s: ground_tag missing tag" % (b.name, e["id"]))
            if verb == "burn_pill" and isinstance(arg, dict) and arg.get("belt_effect") is not None:
                be = str(arg.get("belt_effect", "")).strip().lower()
                if be not in BELT_PILL_MODES:
                    raise EngineError("%s: Effect %s: burn_pill belt_effect %r is not one of %s"
                                      % (b.name, e["id"], arg.get("belt_effect"), sorted(BELT_PILL_MODES)))
                bv = arg.get("value", 0.0)
                if isinstance(bv, bool) or not isinstance(bv, (int, float)) or float(bv) < 0.0:
                    raise EngineError("%s: Effect %s: burn_pill value %r must be a non-negative number"
                                      % (b.name, e["id"], bv))
    for st in b.states:
        if abs(st.get("mods", {}).get("cost_red", 0)) > 1:
            raise EngineError("%s: state %s: cost_red %r is a share of the cost (0.1 = 10 %%), not points"
                              % (b.name, st.get("id"), st["mods"]["cost_red"]))
        bad = [k for k in st.get("mods", {}) if k not in MOD_KEYS]
        if bad:
            raise EngineError("%s: state %s: mod keys %s are not in the engine" % (b.name, st.get("id"), bad))
        ov_el = st.get("override_element") or ""
        if ov_el and ov_el not in ELEMENTS:
            raise EngineError("%s: state %s: override_element %r is not an engine element" % (b.name, st.get("id"), ov_el))
    for a in list(b.arts) + list(getattr(b, "alt_arts", ()) or ()):
        if a.convert and a.convert.get("to") not in DTYPES and a.convert.get("to") != "least_resisted":
            raise EngineError("%s: art %s: convert to %r" % (b.name, a.name, a.convert.get("to")))
        if a.dtype not in DTYPES:
            raise EngineError("%s: art %s: dtype %r" % (b.name, a.name, a.dtype))
        if a.soul_part > 0.30 + 1e-9:
            raise EngineError("%s: art %s: added Soul part over 30 %% (R11)" % (b.name, a.name))
        if a.movements:
            cd_ = {c.get("id"): c for c in b.counters}.get(a.movement_counter)
            if cd_ is None or cd_.get("each_for"):
                raise EngineError("%s: art %s: movement_counter %r is not a plain counter of this fighter"
                                  % (b.name, a.name, a.movement_counter))
            for m_ in a.movements:
                for act in m_.get("do", []):
                    (vb, _), = act.items()
                    if vb not in ACTIONS:
                        raise EngineError("%s: art %s: movement %s: action %r is not in the engine" % (b.name, a.name, m_.get("n"), vb))


# ------------------------------------------------------------------ native C++17 backend
from _native_bridge import (  # noqa: E402
    FC_FLAG_LOG,
    FC_FLAG_REPLAY,
    FC_FLAG_TELEMETRY,
    NativeFight as Fight,
    NativeSide as Side,
    fight_fast,
    native_fight as fight,
    run_batch,
)


if __name__ == "__main__":
    import regress
    regress.main()
