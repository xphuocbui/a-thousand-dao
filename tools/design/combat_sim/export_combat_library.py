"""Validate the canonical combat library (assets/data/combat_library.json): every authored art, each named item's
combat record, the typical fighter as a build file per realm, and the fight.py constants a Character's fighter needs
(ADR-0001 step 3; user decisions 2026-11-14: all arts and parsed wards, typical layers until the Đạo Đồ returns).

SSOT (council ruling FP-02 / TR-01, 2026-12-11): assets/data/combat_library.json is CANONICAL. It has moved past
fight.py's library (merge waves added arts, weapon bases, named items and technique Effects, and retuned arts), so
this tool no longer regenerates it. fight.py's projection (build_all(): its library, ward parser parse_ward,
reference enemies enemy_file and GDD-checked constants C) is now only the reference the canonical file is checked
against. Writing the file from fight.py would silently delete authored content, so the write path refuses.

--check validates the canonical file (exit 1 on any problem):
  schema     top-level keys, schema_version, non-empty arts / items / bases / tech_effects, typical per realm 0-4,
             per-record field sets and types (art fields within fight.LIB_ART_KEYS + the game's id/name/rule/source/
             effects/counters/states/requires; kind phys|elem as native build_compiler.hpp requires; element in
             fight.ELEMENTS; effect triggers in engine.EVENTS).
  constants  `constants` and `typical` equal fight.py's (K / CONST / build defaults alignment with fight.py and,
             through combat_engine.json, the native fight_engine.hpp).
  refs       items == items_named.json (same ids, arts, effects, reserve arts, ward count, role from the base);
             every item art, base common art and items_cong_phap.json ability is a library art; every item base is a
             library base; a tech_effects entry agrees with its cong_phap template's inline Effects (the game reads the
             template first); every item / technique Effect resolves
             in combat_effects.json (by its short name, as build_file_compiler.gd does).
  coverage   every art, item, base and technique Effect fight.py's library still produces exists in the canonical
             file (nothing fight.py knows was dropped). Value differences are reported, not failed: the JSON wins.

What is written:
  arts       every art fight.py's library resolves (family arts, the part arts, design/items/common-arts.json, item
             arts; fight.py's precedence), as library forms: the build-file art fields, its effects, counters and
             states, and id, name, rule and source for the game.
  items      per named item: the first role of its base, its modifiers (with scope), Effects by name, art ids, wards
             parsed by parse_ward() (unscaled, with what is not run), and reserve arts with their grants.
  typical    the typical fighter's build file at each realm (enemy_file("typical", r)): a Character's base until the
             Đạo Đồ gives it layers of its own.
  constants  the fight.py constants the compiler reads.

Run:
  python -I tools/design/combat_sim/export_combat_library.py --check   validate the canonical file; exit 1 on problems
  python -I tools/design/combat_sim/export_combat_library.py --report  --check plus where fight.py lags the JSON
  python -I tools/design/combat_sim/export_combat_library.py           refuses (exit 2): never regenerate from fight.py
"""
import glob
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import dataclasses  # noqa: E402
import engine  # noqa: E402
import fight as F  # noqa: E402
import sim  # noqa: E402

ROOT = os.path.normpath(os.path.join(HERE, "..", "..", ".."))
OUT = os.path.join(ROOT, "assets", "data", "combat_library.json")
# The fight.py constants a Character's fighter is compiled with (fight.py CONST, GDD-checked by check_constants)
CONST_KEYS = ("typical_ws", "typical_block", "w_ref", "drain_44", "default_ward", "common_ward", "layer_caps",
              "l1_soft", "defence_layer_caps", "crit_chance_cap", "crit_mult_cap", "slots_by_realm",
              "ward_slots_by_realm", "ward_slot_sense_step")


def _art_record(a, source):
    rec = {k: a[k] for k in sorted(a) if k in F.LIB_ART_KEYS}
    rec["id"] = a["id"]
    rec["name"] = a.get("name", a["id"])
    rec["rule"] = a.get("rule", "")
    rec["source"] = source
    for k in ("effects", "counters", "states", "requires"):   # requires: root gates (2026-11-26)
        if a.get(k):
            rec[k] = a[k]
    return rec


def common_wards():
    """The Combat Defence & Healing ward table (Formulas H), name -> its row, read as fight.py's parse_ward reads
    a ward: payload, and payment with activation."""
    path = os.path.join(ROOT, "design", "gdd", "combat-defence.md")
    rows, on = {}, False
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines(True)
    for line in lines:
        if line.startswith("| Ward | Payload | Payment, activation |"):
            on = True
            continue
        if on:
            if not line.startswith("|"):
                break
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            if cells[0].startswith("---"):
                continue
            rows[cells[0]] = {"name": cells[0], "payload": cells[1], "payment": cells[2], "activation": cells[2]}
    return rows


def bases_record(bases):
    """Item Database rule 21: a rolled weapon gives its base's common attack art, a rolled armour or ward gear piece
    its base's common ward (parsed here, unscaled, as an item's ward)."""
    table = common_wards()
    out = {}
    for bid in sorted(bases):
        b = bases[bid]
        ward = None
        if b.get("common_ward"):
            row = table.get(b["common_ward"])
            if row is None:
                raise SystemExit("bases.json %s: common ward %r is not in the combat-defence.md ward table" % (bid, b["common_ward"]))
            fields, skip = F.parse_ward(dict(row, id=b["common_ward"]))
            ward = {"id": b["common_ward"], "name": b["common_ward"], "fields": fields, "not_run": skip}
        out[bid] = {"roles": list(b.get("roles", [])), "common_art": b.get("common_art") or "", "common_ward": ward}
    return out


def build_all():
    arts_lib, _techs = F._library()
    items, bases = F._LIB["items"], F._LIB["bases"]
    sources = {}
    for f in sorted(glob.glob(os.path.join(ROOT, "design", "arts", "family-*.json"))):
        with open(f, encoding="utf-8") as fh:
            for a in json.load(fh):
                sources.setdefault(a["id"], "family")
    for f in sorted(glob.glob(os.path.join(ROOT, "design", "arts", "part-*.json"))):
        with open(f, encoding="utf-8") as fh:
            for a in json.load(fh):
                sources.setdefault(a["id"], "part_" + str(a.get("tier", "")))
    common = os.path.join(ROOT, "design", "items", "common-arts.json")
    with open(common, encoding="utf-8") as fh:
        for a in json.load(fh):
            sources.setdefault(a["id"], "common_arts")
    for it in items.values():
        for a in it.get("arts", []):
            sources.setdefault(a["id"], "item")
    arts = {aid: _art_record(a, sources.get(aid, "item")) for aid, a in arts_lib.items()}
    out_items = {}
    for iid in sorted(items):
        it = items[iid]
        roles = bases.get(it.get("base"), {}).get("roles") or []
        wards = []
        for w in it.get("wards", []):
            fields, skip = F.parse_ward(w)
            wards.append({"id": w.get("id", ""), "name": w.get("name", w.get("id", "ward")), "fields": fields,
                          "not_run": skip})
        out_items[iid] = {
            "name": it.get("name", iid),
            "role": roles[0] if roles else "",
            "modifiers": [{k: m[k] for k in ("key", "value", "scope") if k in m} for m in it.get("modifiers", [])],
            "effects": [e if isinstance(e, str) else e.get("name") for e in it.get("effects", [])],
            "arts": [a["id"] for a in it.get("arts", [])],
            "art_tags": [list(a.get("tags", [])) for a in it.get("arts", [])],
            "wards": wards,
            "reserve_arts": [{k: r[k] for k in ("id", "name", "reserve", "rule", "grants") if k in r}
                             for r in it.get("reserve_arts", [])],
        }
    consts = {k: F.C[k] for k in CONST_KEYS}
    consts["cost_scale"] = sim.K["cost_scale"]
    consts["lib_art_keys"] = sorted(F.LIB_ART_KEYS)
    # literal defaults in fight.py's build-file path (to_build, ward_fields, apply_static, offence_M); the compile
    # parity cases fail if fight.py changes one and this list does not follow
    consts["file_defaults"] = {"crit": [0.15, 1.7], "cost_share": 0.05, "cooldown": 3.0, "n_body": 1.0883,
                               "n_qi": 1.053, "ward_layers": [40, 40, 20, 10], "body_layers": [0, 0, 0, 0],
                               "drain_base": 0.328, "ws_floor": 0.1, "l1_floor": -90.0, "reserved_cap": 0.9}
    # an engine Build as to_build() starts it: sim.Build's defaults through engine.from_sim(), so the compiler fills
    # every field the same way (the fighter records are fully resolved; FighterProfileLoader)
    defaults = dataclasses.asdict(engine.from_sim(sim.Build("default")))
    defaults.pop("name")
    for late, dv in (("pill", {}), ("tech_layers", {}), ("meters", {}), ("phu_bao", {}), ("alt_arts", [])):   # fields added later stay out at their default (world-depth Stage 5), as
        if defaults.get(late) == dv:        # in the parity and compile files, so compiled builds keep their shape
            defaults.pop(late)
    consts["build_defaults"] = defaults
    tech_effects = {}
    for tid in sorted(_techs):
        ef_list = _techs[tid].get("effects") or []
        if ef_list:
            tech_effects[tid] = [
                {"name": e["name"], "unlock_layer": int(e.get("unlock_layer", 1))}
                for e in ef_list if isinstance(e, dict) and e.get("name")
            ]
    return {
        "schema_version": 1,
        "_doc": "The combat library (ADR-0001 step 3). Written by tools/design/combat_sim/export_combat_library.py "
                "from fight.py's library, ward parser, reference enemies and constants; do not edit by hand. Read by "
                "FighterCompiler. arts: library forms by id (build-file art fields, effects, counters, states; source "
                "family | part_common | part_authored | common_arts | item). items: named items' combat records "
                "(role = the base's first role; wards parsed and unscaled, fields null when not run). tech_effects: "
                "technique id -> [{name, unlock_layer}] for techniques carrying passive-art / technique Effects. "
                "bases: per artifact base, its roles, common art id and common ward (Item Database rule 21: what a "
                "rolled piece gives). typical: the "
                "typical fighter's build file per realm 0-4. constants: fight.py constants (Combat Formulas B, "
                "Combat Defence & Healing A0-D) the compiler reads; lib_art_keys: the art fields a library art "
                "brings; build_defaults: an engine Build's fields before to_build() sets them; file_defaults: fight.py's literal "
                "defaults for a build file's missing fields.",
        "arts": {k: arts[k] for k in sorted(arts)},
        "items": out_items,
        "tech_effects": tech_effects,
        "typical": [F.enemy_file("typical", r) for r in range(5)],
        "bases": bases_record(bases),
        "constants": consts,
    }


def dumps(doc):
    return json.dumps(doc, indent=1, ensure_ascii=False, sort_keys=False) + "\n"


# ------------------------------------------------------------------ canonical-file validation (FP-02)
TOP_KEYS = ("schema_version", "_doc", "arts", "items", "tech_effects", "typical", "bases", "constants")
ART_GAME_KEYS = {"id", "name", "rule", "source", "effects", "counters", "states", "requires"}
ART_REQUIRED = ("id", "name", "rule", "source", "c_art", "cooldown", "cost_share", "element", "kind", "tags")
ART_SOURCES = {"family", "part_common", "part_authored", "common_arts", "item"}
ART_KINDS = {"phys", "elem"}          # native build_compiler.hpp rejects any other art kind
ITEM_KEYS = {"name", "role", "modifiers", "effects", "arts", "art_tags", "wards", "reserve_arts"}
MAX_LISTED = 12                        # problems printed per check before "... and N more"


def _load(name):
    with open(os.path.join(ROOT, "assets", "data", name), encoding="utf-8") as f:
        return json.load(f)


def _num(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool)


def _short(effect_name):
    """An Effect's library key: its name before " (" (build_file_compiler.gd / fighter_compiler.gd)."""
    return str(effect_name).split(" (")[0]


def validate(doc, named, cong_phap, effects_lib, ref):
    """Check the canonical combat library against its sources and fight.py's projection `ref` (build_all()).
    Returns (problems: {check: [message]}, notes: {name: [id]}); notes are fight.py-behind-canonical differences."""
    probs = {}

    def bad(check, msg):
        probs.setdefault(check, []).append(msg)

    # schema: the top level
    if not isinstance(doc, dict):
        return {"schema": ["the file is not a JSON object"]}, {}
    for k in TOP_KEYS:
        if k not in doc:
            bad("schema", "missing top-level key %r" % k)
    for k in sorted(set(doc) - set(TOP_KEYS)):
        bad("schema", "unknown top-level key %r" % k)
    if doc.get("schema_version") != 1:
        bad("schema", "schema_version is %r, expected 1" % doc.get("schema_version"))
    if not isinstance(doc.get("_doc"), str) or not doc.get("_doc"):
        bad("schema", "_doc must be a non-empty string")
    for k in ("arts", "items", "bases", "tech_effects", "constants"):
        if not isinstance(doc.get(k), dict) or not doc.get(k):
            bad("schema", "%s must be a non-empty object" % k)
    if probs:
        return probs, {}
    arts, items, bases, techs = doc["arts"], doc["items"], doc["bases"], doc["tech_effects"]

    # schema: arts
    art_keys = set(F.LIB_ART_KEYS) | ART_GAME_KEYS
    for aid, a in arts.items():
        if not isinstance(a, dict):
            bad("schema", "art %s is not an object" % aid)
            continue
        for k in ART_REQUIRED:
            if k not in a:
                bad("schema", "art %s: missing %r" % (aid, k))
        extra = sorted(set(a) - art_keys)
        if extra:
            bad("schema", "art %s: fields fight.py / the compiler do not know: %s" % (aid, ", ".join(extra)))
        if a.get("id") != aid:
            bad("schema", "art %s: id field is %r" % (aid, a.get("id")))
        for k in ("c_art", "cooldown", "cost_share"):
            if k in a and (not _num(a[k]) or a[k] < 0):
                bad("schema", "art %s: %s must be a number >= 0, got %r" % (aid, k, a[k]))
        if "kind" in a and a["kind"] not in ART_KINDS:
            bad("schema", "art %s: kind %r is not phys|elem" % (aid, a["kind"]))
        if "element" in a and a["element"] not in F.ELEMENTS:
            bad("schema", "art %s: element %r is not in fight.ELEMENTS" % (aid, a["element"]))
        if "source" in a and a["source"] not in ART_SOURCES:
            bad("schema", "art %s: source %r" % (aid, a["source"]))
        if not isinstance(a.get("tags", []), list) or not all(isinstance(t, str) and t for t in a.get("tags", [])):
            bad("schema", "art %s: tags must be a list of non-empty strings" % aid)
        for e in a.get("effects", []):
            on = e.get("on") if isinstance(e, dict) else None
            if on not in engine.EVENTS and on not in engine.EVENT_ALIAS:
                bad("schema", "art %s: effect %r triggers on unknown event %r" % (aid, (e or {}).get("id"), on))

    # schema: items, bases, technique Effects, typical
    for iid, it in items.items():
        if not isinstance(it, dict) or set(it) != ITEM_KEYS:
            bad("schema", "item %s: fields %s, expected %s" % (iid, sorted(it) if isinstance(it, dict) else it,
                                                                sorted(ITEM_KEYS)))
            continue
        if len(it["art_tags"]) != len(it["arts"]) and not (not it["arts"] and len(it["art_tags"]) == 1):
            # one tag set and no arts: a signature item fighting with its base's common art (items_named exception)
            bad("schema", "item %s: %d art_tags for %d arts" % (iid, len(it["art_tags"]), len(it["arts"])))
        for w in it["wards"]:
            if not isinstance(w, dict) or not {"id", "name", "fields", "not_run"} <= set(w):
                bad("schema", "item %s: ward %r lacks id/name/fields/not_run" % (iid, w))
    for bid, b in bases.items():
        if not isinstance(b, dict) or set(b) != {"roles", "common_art", "common_ward"}:
            bad("schema", "base %s: fields %r" % (bid, sorted(b) if isinstance(b, dict) else b))
            continue
        if not b["roles"] or not all(isinstance(r, str) for r in b["roles"]):
            bad("schema", "base %s: roles must be a non-empty list of strings" % bid)
        cw = b["common_ward"]
        if cw is not None and (not isinstance(cw, dict) or not {"id", "name", "fields", "not_run"} <= set(cw)):
            bad("schema", "base %s: common_ward must be null or {id, name, fields, not_run}" % bid)
    for tid, lst in techs.items():
        if not isinstance(lst, list) or not lst:
            bad("schema", "tech_effects %s must be a non-empty list" % tid)
            continue
        for e in lst:
            if not isinstance(e, dict) or set(e) != {"name", "unlock_layer"} or not e.get("name") \
                    or not isinstance(e.get("unlock_layer"), int) or e["unlock_layer"] < 1:
                bad("schema", "tech_effects %s: entry %r must be {name, unlock_layer >= 1}" % (tid, e))
    if not isinstance(doc["typical"], list) or len(doc["typical"]) != 5:
        bad("schema", "typical must hold one build file per realm 0-4")

    # constants: fight.py / combat_engine.json alignment
    for k in sorted(set(ref["constants"]) | set(doc["constants"])):
        if doc["constants"].get(k) != ref["constants"].get(k):
            bad("constants", "constants.%s differs from fight.py's (%s)" % (
                k, "missing in JSON" if k not in doc["constants"] else "not exported by fight.py"
                if k not in ref["constants"] else "value"))
    if doc["typical"] != ref["typical"]:
        bad("constants", "typical differs from fight.py's enemy_file('typical', 0-4)")

    # refs: items_named.json
    named_by_id = {}
    for n in named:
        if n.get("id") in named_by_id:
            bad("refs", "items_named.json: duplicate id %s" % n.get("id"))
        named_by_id[n.get("id")] = n
    for iid in sorted(set(named_by_id) - set(items)):
        bad("refs", "item %s is in items_named.json but not in the combat library" % iid)
    for iid in sorted(set(items) - set(named_by_id)):
        bad("refs", "item %s is in the combat library but not in items_named.json" % iid)
    for iid in sorted(set(items) & set(named_by_id)):
        it, n = items[iid], named_by_id[iid]
        if not isinstance(it, dict) or set(it) != ITEM_KEYS:
            continue
        base = n.get("base")
        if base not in bases:
            bad("refs", "item %s: base %r is not a library base" % (iid, base))
        else:
            want_role = (bases[base]["roles"] or [""])[0]
            if it["role"] != want_role:
                bad("refs", "item %s: role %r, its base %s gives %r" % (iid, it["role"], base, want_role))
        if not it["arts"] and len(it["art_tags"]) == 1 and not (base in bases and bases[base]["common_art"]):
            bad("refs", "item %s: one art tag set, no arts and its base %r has no common art" % (iid, base))
        if it["name"] != n.get("name", iid):
            bad("refs", "item %s: name differs from items_named.json" % iid)
        if it["arts"] != [a.get("id") for a in n.get("arts", [])]:
            bad("refs", "item %s: arts differ from items_named.json" % iid)
        if [_short(e) for e in it["effects"]] != [_short(e if isinstance(e, str) else e.get("name"))
                                                   for e in n.get("effects", [])]:
            bad("refs", "item %s: Effects differ from items_named.json" % iid)
        if [r.get("id") for r in it["reserve_arts"]] != [r.get("id") for r in n.get("reserve_arts", [])]:
            bad("refs", "item %s: reserve arts differ from items_named.json" % iid)
        if len(it["wards"]) != len(n.get("wards", [])):
            bad("refs", "item %s: %d wards, items_named.json has %d" % (iid, len(it["wards"]), len(n.get("wards", []))))
        for aid in it["arts"]:
            if aid not in arts:
                bad("refs", "item %s: art %s is not a library art" % (iid, aid))
        for e in it["effects"]:
            if _short(e) not in effects_lib:
                bad("refs", "item %s: Effect %r is not in combat_effects.json" % (iid, e))
    for bid, b in bases.items():
        if isinstance(b, dict) and b.get("common_art") and b["common_art"] not in arts:
            bad("refs", "base %s: common art %s is not a library art" % (bid, b["common_art"]))

    # refs: items_cong_phap.json templates (abilities are library arts; Effects match tech_effects)
    templates = {t.get("id"): t for t in cong_phap.get("templates", [])}
    for tid, t in sorted(templates.items()):
        for ab in t.get("abilities", []):
            if ab.get("ability_id") not in arts:
                bad("refs", "cong_phap %s: ability %s is not a library art" % (tid, ab.get("ability_id")))
        want = [{"name": e["name"], "unlock_layer": int(e.get("unlock_layer", 1))}
                for e in (t.get("effects") or []) if isinstance(e, dict) and e.get("name")]
        # the game reads a template's inline Effects first and falls back to tech_effects (fighter_compiler.gd,
        # build_generator.gd), so an entry may be absent, but a present one must agree with the template
        if want and tid in techs and techs[tid] != want:
            bad("refs", "tech_effects %s differs from items_cong_phap.json template Effects" % tid)
    for tid, lst in sorted(techs.items()):
        if tid not in templates:
            bad("refs", "tech_effects %s names no items_cong_phap.json template" % tid)
        for e in lst if isinstance(lst, list) else []:
            if isinstance(e, dict) and _short(e.get("name", "")) not in effects_lib:
                bad("refs", "tech_effects %s: Effect %r is not in combat_effects.json" % (tid, e.get("name")))

    # coverage: nothing fight.py's library produces is missing from the canonical file
    notes = {}
    for sec in ("arts", "items", "bases", "tech_effects"):
        for k in sorted(set(ref[sec]) - set(doc[sec])):
            bad("coverage", "%s %s is in fight.py's library but not in the canonical file" % (sec, k))
        notes[sec + " newer in JSON"] = sorted(k for k in set(doc[sec]) & set(ref[sec]) if doc[sec][k] != ref[sec][k])
        notes[sec + " only in JSON"] = sorted(set(doc[sec]) - set(ref[sec]))
    return probs, notes


def check(report=False):
    """Validate assets/data/combat_library.json as the canonical SSOT. Returns the exit code (0 clean, 1 problems)."""
    if not os.path.exists(OUT):
        print("FAIL  %s is missing" % OUT)
        return 1
    try:
        doc = _load("combat_library.json")
    except ValueError as e:
        print("FAIL  %s is not valid JSON: %s" % (OUT, e))
        return 1
    probs, notes = validate(doc, _load("items_named.json").get("named", []), _load("items_cong_phap.json"),
                            _load("combat_effects.json").get("effects", {}), json.loads(dumps(build_all())))
    for chk in ("schema", "constants", "refs", "coverage"):
        msgs = probs.get(chk, [])
        print("%-5s %-9s %d problem(s)" % ("FAIL" if msgs else "ok", chk, len(msgs)))
        for m in msgs[:MAX_LISTED]:
            print("        " + m)
        if len(msgs) > MAX_LISTED:
            print("        ... and %d more" % (len(msgs) - MAX_LISTED))
    if isinstance(doc, dict) and all(isinstance(doc.get(k), dict) for k in ("arts", "items", "bases", "tech_effects")):
        print("canonical %s: %d arts, %d items, %d bases, %d tech_effects" % (
            os.path.relpath(OUT, ROOT).replace(os.sep, "/"), len(doc["arts"]), len(doc["items"]), len(doc["bases"]),
            len(doc["tech_effects"])))
    if notes:
        print("fight.py lags the canonical file (info, not a failure): " + ", ".join(
            "%s %d" % (k, len(v)) for k, v in notes.items() if v))
        if report:
            for k, v in notes.items():
                if v:
                    print("  %s: %s" % (k, ", ".join(v)))
    return 1 if probs else 0


def main(argv):
    if "--check" in argv or "--report" in argv:
        return check(report="--report" in argv)
    print("REFUSED: assets/data/combat_library.json is the canonical SSOT (FP-02, 2026-12-11) and is ahead of "
          "fight.py's library; regenerating it from fight.py would delete authored arts, bases, items and "
          "technique Effects. Edit the JSON (or its merge tools) and run --check.", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
