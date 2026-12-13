class_name BuildFileCompiler
extends RefCounted
## Compiles a Character-shaped build file into a fully resolved fighter record (the sim's engine [code]Build[/code]

const LIBRARY_FILE := "combat_library"
## Build-file fields a Character's fighter may have (before and after expansion).
const KEYS := [
	"name",
	"realm",
	"layers",
	"n_body",
	"n_qi",
	"ward",
	"arts",
	"items",
	"modifiers",
	"purity",
	"effects",
	"counters",
	"states",
	"unmodelled",
	"wards",
	"reserved",
	"stack_eff",
	"stack_dur",
	"body",
	"divine_sense",
	"stage_mult",
	"tree_effects",
	"tree_lines_on_sheet",
	"counts",
	"stack_alias",
	"no_ward",
	"diagram_always",
	"pill",
	"tech_layers",
	"tech_effects",
	"meters",
	"companions",
	"bonus_slots",
	"max_companions",
	"phu_bao",
	"tags",
	"life",
	"free_slots",
	"prep_choices",
	"alt_arts",
	"chosen_tag",
	"art_guards",
	"plain_order"
]
## Base elements among slotted arts (the art_elements count: Utmost Yang, Utmost Yin).
const BASE_ELEMENTS := ["fire", "water", "earth", "metal", "wood"]
const FREE_SLOT_KINDS := ["talisman", "artifact_active", "escape", "pill", "feint", "palm"]
const _FREE_SLOT_KINDS_SET := {
	"talisman": true, "artifact_active": true, "escape": true, "pill": true, "feint": true, "palm": true
}
const WARD_KEYS := ["model", "payload", "drain_base", "ws_base", "we", "layers", "block", "shield_prep_pts"]
const BODY_KEYS := ["block", "resistance", "shield", "layers"]
const ART_KEYS := [
	"id",
	"c_art",
	"cost_share",
	"cooldown",
	"element",
	"kind",
	"buff",
	"debuff",
	"c_heal",
	"qi_restore",
	"cleanse",
	"x",
	"_comment",
	"tags",
	"guards",
	"statuses",
	"split",
	"soul_pct",
	"soul_part",
	"bypass",
	"pool",
	"convert",
	"hp_cost",
	"charges",
	"group",
	"steps",
	"empower",
	"escape",
	"movements",
	"movement_counter",
	"is_talisman",
	"talisman_tier",
	"talisman_stock",
	"talisman_ward_s",
	"talisman_ward_dur",
	"talisman_cleanse_share",
	"talisman_cleanse_curses",
	"talisman_template",
	"talisman_free_slot",
	"talisman_cost_cd_mult",
	"free_slot_kind",
	"extra_elements",
	"is_common_rolled",
	"has_user_guard",
	"adapted_copy"
]
## Maximum context tags per art (mirrors C++ fc::MAX_CTX_TAGS).
const MAX_CTX_TAGS := 16
## The synthetic technique a Character's sheet lines are compiled as (fight.py treats it like any technique).
const SHEET_ID := "character"

const _KEYS_SET := {
	"name": true,
	"realm": true,
	"layers": true,
	"n_body": true,
	"n_qi": true,
	"ward": true,
	"arts": true,
	"items": true,
	"modifiers": true,
	"purity": true,
	"effects": true,
	"counters": true,
	"states": true,
	"unmodelled": true,
	"wards": true,
	"reserved": true,
	"stack_eff": true,
	"stack_dur": true,
	"body": true,
	"divine_sense": true,
	"stage_mult": true,
	"tree_effects": true,
	"tree_lines_on_sheet": true,
	"counts": true,
	"stack_alias": true,
	"no_ward": true,
	"diagram_always": true,
	"pill": true,
	"tech_layers": true,
	"tech_effects": true,
	"meters": true,
	"companions": true,
	"bonus_slots": true,
	"max_companions": true,
	"phu_bao": true,
	"tags": true,
	"life": true,
	"free_slots": true,
	"prep_choices": true,
	"alt_arts": true,
	"chosen_tag": true,
	"art_guards": true,
	"plain_order": true,
}
const _WARD_KEYS_SET := {
	"model": true,
	"payload": true,
	"drain_base": true,
	"ws_base": true,
	"we": true,
	"layers": true,
	"block": true,
	"shield_prep_pts": true
}
const _BODY_KEYS_SET := {"block": true, "resistance": true, "shield": true, "layers": true}
const _ART_KEYS_SET := {
	"id": true,
	"c_art": true,
	"cost_share": true,
	"cooldown": true,
	"element": true,
	"kind": true,
	"buff": true,
	"debuff": true,
	"c_heal": true,
	"qi_restore": true,
	"cleanse": true,
	"x": true,
	"_comment": true,
	"tags": true,
	"guards": true,
	"statuses": true,
	"split": true,
	"soul_pct": true,
	"soul_part": true,
	"bypass": true,
	"pool": true,
	"convert": true,
	"hp_cost": true,
	"charges": true,
	"group": true,
	"steps": true,
	"empower": true,
	"escape": true,
	"movements": true,
	"movement_counter": true,
	"is_talisman": true,
	"talisman_tier": true,
	"talisman_stock": true,
	"talisman_ward_s": true,
	"talisman_ward_dur": true,
	"talisman_cleanse_share": true,
	"talisman_cleanse_curses": true,
	"talisman_template": true,
	"talisman_free_slot": true,
	"talisman_cost_cd_mult": true,
	"free_slot_kind": true,
	"extra_elements": true,
	"is_common_rolled": true,
	"has_user_guard": true,
	"adapted_copy": true,
}

## Thread-safe weak cache of the 5 static lookup dictionaries per [GameData] instance.
static var _lookup_mutex: Mutex = Mutex.new()
static var _lookup_cache: Dictionary = {}
const _MAX_LOOKUP_CACHE: int = 64

## Problems with the last build file; empty when it compiled.
var errors: PackedStringArray = []
## What the last build file has that the fight does not run, in fight.py's wording.
var unmodelled: PackedStringArray = []

var _gd: GameData
var _arts: Dictionary
var _items: Dictionary
var _c: Dictionary
var _defaults: Dictionary
var _file: Dictionary
var _effects_lib: Dictionary
var _mod_keys: Dictionary = {}
var _passive: Dictionary
var _ctx: Dictionary = {}
var _out_of_fight: Dictionary = {}
var _static: Dictionary = {}
var _scope_el: Dictionary
var _scope_dt: Dictionary
var _lib_art_keys: Dictionary = {}
## items_sets.json (Item Database rule 22): {constants, sets}.
var _sets: Dictionary = {}
## Track C R8/R37 constants from combat_engine.json.
var _prep_choices_meta: Dictionary = {}
var _body_as_l3_pts: Array = [35.0, 50.0, 70.0, 95.0, 125.0]
var _n_realms: int = 5
## The reserved share the last _extra_wards() call added (fight.py's extra_wards second return value).
var _xres := 0.0


## Clears cached static lookup dictionaries (primarily for test isolation).
static func clear_cache() -> void:
	_lookup_mutex.lock()
	_lookup_cache.clear()
	_lookup_mutex.unlock()


static func _lookups_for(gd: GameData, lib: Dictionary, eng: Dictionary) -> Dictionary:
	var gid: int = gd.get_instance_id()
	_lookup_mutex.lock()
	var entry: Variant = _lookup_cache.get(gid, null)
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		if is_same(ed.get("lib", null), lib) and is_same(ed.get("eng", null), eng):
			_lookup_mutex.unlock()
			return ed
	_lookup_mutex.unlock()
	var c_dict: Dictionary = lib.get("constants", {})
	var lib_art_keys: Dictionary = {}
	for k in c_dict.get("lib_art_keys", []):
		lib_art_keys[str(k)] = true
	var mod_keys: Dictionary = {}
	for k in eng.get("MOD_KEYS", []):
		mod_keys[str(k)] = true
	var cm: Dictionary = eng.get("CHARACTER_MODS", {})
	var ctx_map: Dictionary = {}
	for k in cm.get("ctx_mods", []):
		ctx_map[str(k)] = true
	var out_of_fight: Dictionary = {}
	for k in cm.get("out_of_fight", []):
		out_of_fight[str(k)] = true
	var static_keys: Dictionary = {}
	for k in cm.get("static", []):
		static_keys[str(k)] = true
	var built := {
		"lib": lib,
		"eng": eng,
		"lib_art_keys": lib_art_keys,
		"mod_keys": mod_keys,
		"ctx": ctx_map,
		"out_of_fight": out_of_fight,
		"static_keys": static_keys
	}
	_lookup_mutex.lock()
	if _lookup_cache.size() >= _MAX_LOOKUP_CACHE:
		var dead_ids: Array = []
		for cid in _lookup_cache:
			if not is_instance_id_valid(int(cid)):
				dead_ids.append(cid)
		for cid in dead_ids:
			_lookup_cache.erase(cid)
		if _lookup_cache.size() >= _MAX_LOOKUP_CACHE:
			_lookup_cache.clear()
	_lookup_cache[gid] = built
	_lookup_mutex.unlock()
	return built


## Reads the library and constants from [param gd].
func _init(gd: GameData) -> void:
	_gd = gd
	var lib: Dictionary = gd.file(LIBRARY_FILE)
	_arts = lib.get("arts", {})
	_items = lib.get("items", {})
	_sets = gd.file("items_sets")  # Item Database rule 22 (2026-11-26); empty when the file is absent
	_c = lib.get("constants", {})
	_defaults = _c.get("build_defaults", {})
	_file = _c.get("file_defaults", {})
	_effects_lib = gd.file("combat_effects").get("effects", {})
	var eng: Dictionary = gd.file("combat_engine")
	var cm: Dictionary = eng.get("CHARACTER_MODS", {})
	_prep_choices_meta = eng.get("PREP_CHOICES", {}) if eng.get("PREP_CHOICES") is Dictionary else {}
	var eng_k: Dictionary = eng.get("K", {}) if eng.get("K") is Dictionary else {}
	if eng_k.get("body_as_l3_pts") is Array and not (eng_k.get("body_as_l3_pts") as Array).is_empty():
		_body_as_l3_pts = eng_k.get("body_as_l3_pts")
	var u_arr: Variant = eng.get("U", null)
	if u_arr is Array and not (u_arr as Array).is_empty():
		_n_realms = (u_arr as Array).size()
	elif gd != null and not gd.realms().is_empty():
		_n_realms = gd.realms().size()
	_passive = cm.get("passive", {})
	_scope_el = cm.get("scope_element", {})
	_scope_dt = cm.get("scope_dtype", {})
	var lk: Dictionary = _lookups_for(gd, lib, eng)
	_lib_art_keys = lk.lib_art_keys
	_mod_keys = lk.mod_keys
	_ctx = lk.ctx
	_out_of_fight = lk.out_of_fight
	_static = lk.static_keys
	if _arts.is_empty() or _defaults.is_empty() or _passive.is_empty():
		errors.append("combat_library.json or combat_engine.json CHARACTER_MODS is missing")


## The resolved fighter record for [param build_file], or {} with [member errors] naming each problem.
func compile(build_file: Dictionary) -> Dictionary:
	errors = []
	unmodelled = []
	for key in build_file:
		if not _KEYS_SET.has(str(key)):
			errors.append("%s: field %s is not compiled for a Character" % [_who(build_file), str(key)])
	if not errors.is_empty():
		return {}
	var r_pre: int = int(build_file.get("realm", 0))
	var max_r: int = _max_realm()
	if r_pre < 0 or r_pre > max_r:
		errors.append("%s: realm %d is not 0-%d" % [_who(build_file), r_pre, max_r])
		return {}
	var d: Dictionary = _expand(build_file)
	if not errors.is_empty():
		return {}
	var rec: Dictionary = _to_build(d, int(d.get("realm", 0)), _who(build_file))
	unmodelled = PackedStringArray(d.get("unmodelled", []))
	return rec if errors.is_empty() else {}


func _who(d: Dictionary) -> String:
	return str(d.get("name", "character"))


## An art's root gate (2026-11-26): requires.root_has / root_lacks against the build's purity. Returns why it fails,
static func _root_gate(req: Variant, purity: Dictionary) -> String:
	if not (req is Dictionary) or (req as Dictionary).is_empty():
		return ""
	var has := {}
	for k in purity:
		if float(purity[k]) > 0.0:
			has[str(k)] = true
	var need: Variant = req.get("root_has", [])
	for el in [need] if need is String else need:
		if not has.has(str(el)):
			return "needs a root with %s" % str(el)
	var lack: Variant = req.get("root_lacks", [])
	for el in [lack] if lack is String else lack:
		if has.has(str(el)):
			return "needs a root without %s" % str(el)
	return ""


func _expand(src: Dictionary) -> Dictionary:
	var d: Dictionary = src.duplicate(true)
	var lines: Array = d.get("modifiers", [])
	d.erase("modifiers")
	var effects: Array = d.get("effects", []).duplicate()
	var counters: Array = d.get("counters", []).duplicate()
	var states: Array = d.get("states", []).duplicate()
	var have_c := {}
	for c in counters:
		have_c[c.get("id")] = true
	var have_s := {}
	for s in states:
		have_s[s.get("id")] = true
	var expand_art_list := func(raw_list: Array, add_extras: bool, field_label: String) -> Array:
		var res: Array = []
		for a in raw_list:
			if a is Dictionary and a.has("lib"):
				var aid: String = str(a.lib)
				if not _arts.has(aid):
					errors.append("%s: library art '%s' not found in combat_library.json" % [field_label, aid])
					continue
				var s: Dictionary = _arts[aid]
				var gate: String = _root_gate(s.get("requires", {}), d.get("purity", {}))
				var adapted_copy: bool = bool(a.get("adapted_copy", false))
				if gate != "" and not adapted_copy:  # a root gate the owner fails: not slotted (2026-11-26; Bronze Answers, Dawn Call)
					if not d.has("unmodelled"):
						d["unmodelled"] = []
					d.unmodelled.append("art %s: %s (not slotted)" % [aid, gate])
					continue
				var x := {}
				for k in s:
					if _lib_art_keys.has(str(k)):
						x[k] = s[k]
				x["id"] = s.id
				if (
					not Array(s.get("movements", [])).is_empty()
					and not s.has("movement_counter")
					and not Array(s.get("counters", [])).is_empty()
				):
					x["movement_counter"] = str(s.counters[0].id)  # a piece counts on the art's first own counter
				for k in a:
					if str(k) != "lib":
						x[k] = a[k]
				if gate != "" and adapted_copy:
					x["_adapted_penalized"] = true
				res.append(x.duplicate(true))
				if add_extras:
					effects.append_array(s.get("effects", []).duplicate(true))
					for c in s.get("counters", []):
						if not have_c.has(c.get("id")):
							have_c[c.get("id")] = true
							counters.append(c.duplicate(true))
					for st in s.get("states", []):
						if not have_s.has(st.get("id")):
							have_s[st.get("id")] = true
							states.append(st.duplicate(true))
			else:
				res.append(a)
		return res
	d["arts"] = expand_art_list.call(Array(d.get("arts", [])), true, "arts")
	if d.get("alt_arts") is Array and not (d.alt_arts as Array).is_empty():
		d["alt_arts"] = expand_art_list.call(Array(d.alt_arts), false, "alt_arts")
	# Build-level R4 free_slots budgets
	var free_slots_acc: Dictionary = {}
	var free_slots_cd_rules: Dictionary = {}
	if d.has("free_slots") and d["free_slots"] != null:
		if not (d["free_slots"] is Dictionary):
			errors.append("%s.free_slots must be a Dictionary" % _who(d))
		else:
			for fk in d["free_slots"] as Dictionary:
				var fks: String = str(fk)
				if not _FREE_SLOT_KINDS_SET.has(fks):
					errors.append("%s.free_slots: unknown kind %s" % [_who(d), fks])
					continue
				var cnt: int = int((d["free_slots"] as Dictionary)[fk])
				if cnt > 0:
					free_slots_acc[fks] = int(free_slots_acc.get(fks, 0)) + cnt
					if not free_slots_cd_rules.has(fks):
						free_slots_cd_rules[fks] = []
					(free_slots_cd_rules[fks] as Array).append({"count": cnt, "min_cd": 0.0})
	d["_free_slots"] = free_slots_acc
	d["_free_slots_cd_rules"] = free_slots_cd_rules
	var unmod: Array = Array(d.get("unmodelled", [])).duplicate()
	# the Character's sheet lines, exactly as fight.py compiles a technique's passives
	_apply_static(d, lines, "technique %s" % SHEET_ID, unmod)
	var te: Variant = _passive_effect(SHEET_ID, unmod, lines, "technique", "tech")
	if te != null:
		effects.append(te)
	var worn: Array = Array(d.get("items", []))
	var lib_done := {}
	# Track C R37: if worn is empty and build holds any body_as_L3 library effect,
	# suppress "Flesh Beats Treasure" order-independently.
	if worn.is_empty():
		var has_bal3 := false
		for ef_pre in Array(d.get("tech_effects", [])) + Array(d.get("tree_effects", [])):
			var sh_pre: String = str(ef_pre).split(" (")[0]
			if _effects_lib.has(sh_pre):
				var le_pre: Dictionary = _effects_lib[sh_pre]
				if not le_pre.get("not_run") and bool(le_pre.get("body_as_L3", false)):
					has_bal3 = true
					break
		if has_bal3:
			lib_done["Flesh Beats Treasure"] = true
	var teffs: Array = Array(d.get("tech_effects", [])).duplicate()
	d.erase("tech_effects")
	for ef in teffs:
		var tname: String = str(ef)
		var tshort: String = tname.split(" (")[0]
		if tshort == "":
			continue
		var town := false
		for x in src.get("effects", []):
			var xid: String = str(x.get("id", ""))
			if xid.begins_with("eff:") and xid.to_lower().contains(tshort.to_lower()):
				town = true
		if town or lib_done.has(tshort):
			continue
		lib_done[tshort] = true
		if not _add_library_effect(tshort, d, effects, counters, states, unmod, "technique", worn):
			unmod.append("technique Effect %s: not in assets/data/combat_effects.json (not run)" % tname)
	for iid_v in worn:
		var iid: String = str(iid_v)
		if not _items.has(iid):
			errors.append("items: '%s' not found in combat_library.json" % iid)
			continue
		var it: Dictionary = _items[iid]
		_apply_static(d, it.get("modifiers", []), "item %s" % iid, unmod)
		var ie: Variant = _passive_effect(iid, unmod, it.get("modifiers", []), "item", "item")
		if ie != null:
			effects.append(ie)
		var armour: bool = str(it.get("role", "")) == "body_gear"
		for w in it.get("wards", []):
			var wd: Dictionary = (w as Dictionary).duplicate(true)
			wd["source"] = "item %s" % iid
			wd["own_slot"] = armour
			if not d.has("wards"):
				d["wards"] = []
			d.wards.append(wd)
		for r in it.get("reserve_arts", []):
			d["reserved"] = float(d.get("reserved", 0.0)) + float(r.reserve)
			var grants: Array = r.get("grants", [])
			_apply_static(d, grants, "item %s reserve %s" % [iid, str(r.id)], unmod)
			var re: Variant = _passive_effect("%s:%s" % [iid, str(r.id)], unmod, grants, "reserve art", "reserve")
			if re != null:
				effects.append(re)
			if grants.is_empty():
				(
					unmod
					. append(
						(
							'item %s reserve art %s: reserves %d %% of linh luc; its rule (%s) is not run unless written in "effects"'
							% [
								iid,
								str(r.name),
								_py_round(100.0 * float(r.reserve)),
								str(r.get("rule", "")).substr(0, 60)
							]
						)
					)
				)
		for ef in it.get("effects", []):
			var name: String = str(ef)
			var short: String = name.split(" (")[0]
			var own := false
			for x in src.get("effects", []):
				var xid: String = str(x.get("id", ""))
				if xid.begins_with("eff:") and xid.to_lower().contains(short.to_lower()):
					own = true
			if own or lib_done.has(short):
				continue
			lib_done[short] = true
			if not _add_library_effect(short, d, effects, counters, states, unmod, "item %s" % iid, worn):
				(
					unmod
					. append(
						(
							'item %s Effect %s: not in assets/data/combat_effects.json; write it in "effects" (id "eff:<name>") to run it'
							% [iid, name]
						)
					)
				)
	# Sprint 3 (C4/C5/D5): Compute weapon/sword counts and pre-detect disable_full_set before sets.
	var wc := 0
	var sc := 0
	for iid in worn:
		var it_c: Dictionary = _items.get(str(iid), {})
		if str(it_c.get("role", "")) == "weapon":
			wc += 1
		for tags_row in it_c.get("art_tags", []):
			if "sword" in Array(tags_row):
				sc += 1
				break
	d["_weapon_count"] = wc
	d["_sword_count"] = sc
	var tree: Array = Array(d.get("tree_effects", [])).duplicate()
	if not bool(d.get("_disable_full_set", false)):
		if _effects_have_disable_full_set(effects) or _lib_names_disable_full_set(tree):
			d["_disable_full_set"] = true
	_add_sets(worn, d, effects, unmod, counters, states)
	d.erase("items")
	# the Đạo Đồ's held Effects by name (keystones and crown notables; ADR-0004 decision 3), as fight.py
	var on_sheet: bool = bool(d.get("tree_lines_on_sheet", false))
	d.erase("tree_effects")
	d.erase("tree_lines_on_sheet")
	for ef in tree:
		var short: String = str(ef).split(" (")[0]
		if lib_done.has(short):
			continue
		lib_done[short] = true
		if not _add_library_effect(
			short, d, effects, counters, states, unmod, "Đạo Đồ", worn, build_counts(d), not on_sheet
		):
			unmod.append("Đạo Đồ Effect %s: not in assets/data/combat_effects.json (not run)" % str(ef))
	var pm: Dictionary = d.get("_pool_more", {})
	var pool_pct_qi: float = 0.0
	if d.get("_pool_pct") is Dictionary and (d._pool_pct as Dictionary).get("n_qi") is Array:
		var nq_arr: Array = (d._pool_pct as Dictionary)["n_qi"] as Array
		if nq_arr.size() >= 2:
			pool_pct_qi = float(nq_arr[1])
	var pool_more_qi: float = float(pm.get("n_qi", 1.0))
	d["_qi_max_bonus_pct"] = maxf(0.0, (1.0 + pool_pct_qi / 100.0) * pool_more_qi - 1.0)
	for f in pm:
		d[f] = float(d.get(f, _file.n_body if str(f) == "n_body" else _file.n_qi)) * float(pm[f])
	d.erase("_pool_more")
	if d.has("_stack_alias"):
		var alias: Dictionary = d.get("stack_alias", {}).duplicate(true)
		for k in d._stack_alias:
			alias[k] = _union(alias.get(k, []), d._stack_alias[k])
		d["stack_alias"] = alias
		d.erase("_stack_alias")
	_apply_art_tag_grants(d)
	d.erase("_art_tag_grant")
	for tag in d.get("_only_tag", []):
		var kept: Array = Array(d.get("arts", [])).filter(
			func(a): return a is Dictionary and str(tag) in Array(a.get("tags", []))
		)
		if kept.size() < Array(d.get("arts", [])).size():
			unmod.append(
				(
					"Đạo Đồ: only arts tagged %s may be slotted; %d left out"
					% [str(tag), Array(d.arts).size() - kept.size()]
				)
			)
		d["arts"] = kept
	d.erase("_only_tag")
	# Sprint 3 (C9/D8): Merge bridged out_of_fight life skills when not already supplied by Character sheet.
	if d.get("_life_add") is Dictionary and not (d._life_add as Dictionary).is_empty():
		var life_m: Dictionary = (d.get("life", {}) as Dictionary).duplicate() if d.get("life") is Dictionary else {}
		for lk in d._life_add as Dictionary:
			var lks: String = str(lk)
			if not life_m.has(lks):
				life_m[lks] = float((d._life_add as Dictionary)[lk])
		d["life"] = life_m
	d.erase("_life_add")
	# Track C R8: pre-fight preparation choices (situation-gated)
	if d.get("prep_choices") is Dictionary and not (d.prep_choices as Dictionary).is_empty():
		_apply_prep_choices(d, effects, lib_done)
	# Track C R37: unscoped_to_scope + chosen_tag (Si Dao Single Obsession)
	var uts_factor: float = float(d.get("_unscoped_to_scope", 0.0))
	var chosen_tag: String = str(d.get("chosen_tag", ""))
	if uts_factor > 0.0 and chosen_tag != "":
		_apply_unscoped_to_scope(effects, chosen_tag, uts_factor)
	# Track C R37: body_as_L3 (The Dao Body Is the Treasure — empty gear floors L3)
	if bool(d.get("_body_as_L3", false)) and worn.is_empty() and not _body_as_l3_pts.is_empty():
		var r_idx: int = clampi(int(d.get("realm", 0)), 0, _body_as_l3_pts.size() - 1)
		d["_body_l3_floor"] = float(_body_as_l3_pts[r_idx])
	d["effects"] = effects
	d["counters"] = counters
	d["states"] = states
	d["unmodelled"] = unmod
	d.erase("_pool_pct")
	d.erase("_disable_full_set")
	var raw_ag: Variant = d.get("art_guards", null)
	var raw_po: Variant = d.get("plain_order", null)
	if d.has("art_guards"):
		if raw_ag != null and not (raw_ag is Dictionary):
			errors.append("%s.art_guards must be a Dictionary" % _who(d))
		d.erase("art_guards")
	if d.has("plain_order"):
		if raw_po != null and not (raw_po is Array):
			errors.append("%s.plain_order must be an Array" % _who(d))
		d.erase("plain_order")
	var ag_d: Dictionary = raw_ag as Dictionary if raw_ag is Dictionary else {}
	var po_a: Array = raw_po as Array if raw_po is Array else []
	if not ag_d.is_empty() or not po_a.is_empty():
		FighterCompiler.apply_art_guards_and_plain_order_to_build(d, ag_d, po_a, _gd, _arts)
	return d


func _apply_art_tag_grants(d: Dictionary) -> void:
	var rules: Array = Array(d.get("_art_tag_grant", []))
	if rules.is_empty():
		return
	var apply_list := func(art_list: Array) -> void:
		for raw_a in art_list:
			if not (raw_a is Dictionary):
				continue
			var a: Dictionary = raw_a as Dictionary
			var el: String = str(a.get("element", ""))
			var tags: Array = Array(a.get("tags", [])).duplicate()
			var extra_els: Array = Array(a.get("extra_elements", [])).duplicate()
			var changed := false
			for raw_rule in rules:
				if not (raw_rule is Dictionary):
					continue
				var rule: Dictionary = raw_rule as Dictionary
				var if_tag: String = str(rule.get("if_tag", ""))
				if if_tag == "":
					continue
				var if_el: String = str(_scope_el.get(if_tag, if_tag))
				var matched: bool = (el == if_tag) or (el == if_el) or (if_tag in tags)
				if not matched:
					continue
				for t_v in Array(rule.get("add_tags", [])):
					var ts: String = str(t_v)
					if ts == "" or (ts in tags):
						continue
					if tags.size() >= MAX_CTX_TAGS:
						break
					tags.append(ts)
					changed = true
				var also_el: String = str(rule.get("also_element", ""))
				if also_el != "" and not CombatConstants.ELEMENT_SET.has(also_el) and _scope_el.has(also_el):
					also_el = str(_scope_el[also_el])
				if also_el != "" and CombatConstants.ELEMENT_SET.has(also_el):
					if not (also_el in extra_els):
						extra_els.append(also_el)
						changed = true
			if changed:
				a["tags"] = tags
				if not extra_els.is_empty():
					a["extra_elements"] = extra_els
	apply_list.call(Array(d.get("arts", [])))
	if d.get("alt_arts") is Array:
		apply_list.call(d.alt_arts as Array)


static func _scale_prep_mods(base_mods: Dictionary, factor: float) -> Dictionary:
	var out: Dictionary = {}
	for mk in base_mods:
		out[str(mk)] = float(base_mods[mk]) * factor
	return out


func _effective_prep_max_picks(sd: Dictionary, lib_done: Dictionary, fallback: int) -> int:
	var easy_eff: String = str(sd.get("easy_trial_effect", ""))
	var easy_max: int = int(sd.get("easy_trial_max_picks", 0))
	if easy_eff != "" and easy_max > 0 and lib_done.has(easy_eff):
		return easy_max
	var max_bonus: int = int(sd.get("max_bonus_picks", 0))
	return max_bonus if max_bonus > 0 else fallback


func _apply_prep_choices(d: Dictionary, effects: Array, lib_done: Dictionary) -> void:
	var pc: Dictionary = d.prep_choices
	var situation: String = str(pc.get("_situation", "foreseen"))
	var life: Dictionary = (d.get("life", {}) as Dictionary).duplicate() if d.get("life") is Dictionary else {}
	var add_passive := func(eid: String, mod_d: Dictionary) -> void:
		effects.append({"id": eid, "on": "always", "do": [{"mod": mod_d}]})
	for raw_k in pc:
		var src_id: String = str(raw_k)
		if src_id == "_situation" or pc[raw_k] == null:
			continue
		var spec_v: Variant = _prep_choices_meta.get(src_id, null)
		var has_spec: bool = spec_v is Dictionary
		var sd: Dictionary = spec_v as Dictionary if has_spec else {}
		if has_spec:
			var sits: Array = Array(sd.get("allowed_situations", sd.get("situations", [])))
			if not sits.is_empty() and not (situation in sits):
				continue
		var val: Variant = pc[raw_k]
		if val is String or val is StringName:
			var sv: String = str(val)
			if sv == "":
				continue
			life["prep." + src_id] = 1.0
			life["prep." + src_id + "." + sv] = 1.0
			life["prep." + src_id + ".first." + sv] = 1.0
			if has_spec:
				var opt_vals: Variant = sd.get("option_life_vals", null)
				if opt_vals is Dictionary and (opt_vals as Dictionary).has(sv):
					var val_key: String = str(sd.get("life_val_key", "val"))
					life["prep." + src_id + "." + val_key] = float((opt_vals as Dictionary)[sv])
				var opt_mods: Variant = sd.get("option_mods", null)
				if opt_mods is Dictionary and (opt_mods as Dictionary).get(sv) is Dictionary:
					var md: Dictionary = (opt_mods as Dictionary)[sv] as Dictionary
					if not md.is_empty():
						add_passive.call("prep:" + src_id + ":" + sv, md.duplicate())
		elif val is Array:
			var seen_opts: Dictionary = {}
			var unique_opts: Array = []
			for elem in val as Array:
				if elem is String or elem is StringName:
					var es: String = str(elem)
					if es != "" and not seen_opts.has(es):
						seen_opts[es] = true
						unique_opts.append(es)
						life["prep." + src_id + "." + es] = 1.0
			var cnt: int = unique_opts.size()
			life["prep." + src_id + ".count"] = float(cnt)
			if unique_opts.size() >= 1:
				life["prep." + src_id + ".first." + str(unique_opts[0])] = 1.0
			if unique_opts.size() >= 2:
				life["prep." + src_id + ".second." + str(unique_opts[1])] = 1.0
			if has_spec:
				var sets_val: String = str(sd.get("sets_life_value", ""))
				if sets_val == "flag_nonzero" and cnt > 0:
					life["prep." + src_id] = 1.0
				elif sets_val == "clamped_count":
					var max_c: int = _effective_prep_max_picks(sd, lib_done, cnt)
					life["prep." + src_id] = float(clampi(cnt, 0, max_c))
				var opt_mods_a: Variant = sd.get("option_mods", null)
				if opt_mods_a is Dictionary:
					var oma: Dictionary = opt_mods_a as Dictionary
					for es in unique_opts:
						if oma.get(es) is Dictionary and not (oma[es] as Dictionary).is_empty():
							add_passive.call("prep:" + src_id + ":" + es, (oma[es] as Dictionary).duplicate())
				var per_pick: Variant = sd.get("per_pick_mods", null)
				if per_pick is Dictionary and not (per_pick as Dictionary).is_empty() and cnt > 0:
					var max_b: int = _effective_prep_max_picks(sd, lib_done, cnt)
					var capped: int = clampi(cnt, 0, max_b)
					if capped > 0:
						add_passive.call("prep:" + src_id, _scale_prep_mods(per_pick as Dictionary, float(capped)))
		elif val is bool:
			life["prep." + src_id] = 1.0 if bool(val) else 0.0
		elif val is int or val is float:
			var nv: float = float(val)
			if has_spec:
				var per_pick_n: Variant = sd.get("per_pick_mods", null)
				var sets_val_n: String = str(sd.get("sets_life_value", ""))
				if (
					(per_pick_n is Dictionary and not (per_pick_n as Dictionary).is_empty())
					or sets_val_n == "clamped_count"
				):
					var max_t: int = _effective_prep_max_picks(sd, lib_done, int(nv))
					var trials: int = clampi(int(nv), 0, max_t)
					nv = float(trials)
					if trials > 0 and per_pick_n is Dictionary and not (per_pick_n as Dictionary).is_empty():
						add_passive.call("prep:" + src_id, _scale_prep_mods(per_pick_n as Dictionary, nv))
				elif bool(sd.get("clamp_int_range", false)):
					var iv: int = int(nv)
					if sd.has("min"):
						iv = maxi(iv, int(sd["min"]))
					if sd.has("max"):
						iv = mini(iv, int(sd["max"]))
					nv = float(iv)
			life["prep." + src_id] = nv
	if not life.is_empty():
		d["life"] = life


func _apply_unscoped_to_scope(effects: Array, chosen_tag: String, factor: float) -> void:
	const _SCOPING_KEYS := {
		"for": true,
		"dtype": true,
		"element": true,
		"tags": true,
		"kind": true,
		"status": true,
		"art_id": true,
		"not_tags": true,
		"not_art_id": true,
		"is_crit": true,
		"source": true,
		"group": true,
	}
	for ef in effects:
		if not (ef is Dictionary) or str(ef.get("on", "")) != "always":
			continue
		if not Array(ef.get("if", [])).is_empty():
			continue
		var acts: Array = Array(ef.get("do", []))
		var extra: Array = []
		for act in acts:
			if not (act is Dictionary) or not (act as Dictionary).has("mod"):
				continue
			var md: Dictionary = act["mod"]
			if float(md.get("for", 0.0)) != 0.0:
				continue
			var has_scope := false
			for mk in md:
				if _SCOPING_KEYS.has(str(mk)):
					has_scope = true
					break
			if has_scope:
				continue
			var moved := {}
			var kept := {}
			for mk in md:
				var mks: String = str(mk)
				if mks == "L1" or mks == "L2":
					moved[mks] = float(md[mk]) * factor
				else:
					kept[mk] = md[mk]
			if not moved.is_empty():
				act["mod"] = kept
				moved["tags"] = [chosen_tag]
				extra.append({"mod": moved})
		if not extra.is_empty():
			acts.append_array(extra)
			ef["do"] = acts


static func _is_free_slot_art(a: Variant) -> bool:
	if not (a is Dictionary):
		return false
	var ad: Dictionary = a as Dictionary
	return bool(ad.get("talisman_free_slot", false)) or str(ad.get("free_slot_kind", "")) != ""


static func _count_ordinary_arts(arts: Array) -> int:
	var n: int = 0
	for a in arts:
		if not _is_free_slot_art(a):
			n += 1
	return n


func _max_realm() -> int:
	var sbr: Variant = _c.get("slots_by_realm", null)
	if sbr is Array and not (sbr as Array).is_empty():
		return (sbr as Array).size() - 1
	return maxi(0, _n_realms - 1)


func _realm_float(arr_v: Variant, r: int, def: float = 0.0) -> float:
	if not (arr_v is Array) or (arr_v as Array).is_empty():
		return def
	var arr: Array = arr_v as Array
	return float(arr[clampi(r, 0, arr.size() - 1)])


func _realm_int(arr_v: Variant, r: int, def: int = 0) -> int:
	if not (arr_v is Array) or (arr_v as Array).is_empty():
		return def
	var arr: Array = arr_v as Array
	return int(arr[clampi(r, 0, arr.size() - 1)])


func _max_art_slots(d: Dictionary, r: int) -> int:
	var sbr: Variant = _c.get("slots_by_realm", null)
	if not (sbr is Array) or (sbr as Array).is_empty():
		return 0
	var sbr_arr: Array = sbr as Array
	var rc: int = clampi(r, 0, sbr_arr.size() - 1)
	return maxi(1, int(sbr_arr[rc]) + int(d.get("bonus_slots", 0)))


## The compile-time counts a library Effect may multiply by (fight.py build_counts): the build file's own "counts"
func build_counts(d: Dictionary) -> Dictionary:
	var out: Dictionary = (d.get("counts", {}) as Dictionary).duplicate()
	var arts: Array = d.get("arts", [])
	var r: int = int(d.get("realm", 0))
	if not out.has("weapon_count"):
		out["weapon_count"] = int(d.get("_weapon_count", 0))
	if not out.has("sword_count"):
		out["sword_count"] = int(out["carried_sword"]) if out.has("carried_sword") else int(d.get("_sword_count", 0))
	if not out.has("incomplete_sets"):
		out["incomplete_sets"] = mini(3, maxi(0, int(d.get("_incomplete_sets", 0))))
	if not out.has("active_art_count"):
		var act_cnt := 0
		for a in arts:
			if a is Dictionary and not bool((a as Dictionary).get("is_common_rolled", false)):
				act_cnt += 1
		out["active_art_count"] = act_cnt
	if not out.has("empty_art_slots"):
		out["empty_art_slots"] = maxi(0, _max_art_slots(d, r) - _count_ordinary_arts(arts))
	if not out.has("art_elements"):
		var els := {}
		for a in arts:
			if a is Dictionary and str(a.get("element", "")) in BASE_ELEMENTS:
				els[str(a.element)] = true
		out["art_elements"] = els.size()
	return out


static func _union(a: Array, b: Array) -> Array:
	var seen := {}
	for x in a + b:
		seen[str(x)] = true
	var out: Array = seen.keys()
	out.sort()
	return out


func _lib_count(spec: Dictionary, worn: Array, counts: Dictionary = {}) -> float:
	var res: float = 0.0
	if spec.has("of"):
		var c: float = float(counts.get(str(spec.of), 0))
		res = minf(c, float(spec.cap)) if spec.get("cap") != null else c
	else:
		var n := 0
		for iid in worn:
			var it: Dictionary = _items.get(str(iid), {})
			if spec.has("role"):
				if str(it.get("role", "")) == str(spec.role) and str(spec.role) != "":
					n += 1
			else:
				for tags in it.get("art_tags", []):
					if str(spec.art_tag) in Array(tags):
						n += 1
						break
		res = float(maxi(0, n - int(spec.get("minus", 0))))
	if spec.get("exact") != null:
		return 1.0 if absf(res - float(spec.exact)) < 1e-9 else 0.0
	return res


## fight.py add_library_effect: a named Effect's library form. A Đạo Đồ entry (2026-11-20) may also carry "lines"
func _add_library_effect(
	name: String,
	d: Dictionary,
	effects: Array,
	counters: Array,
	states: Array,
	unmod: Array,
	who: String,
	worn: Array,
	counts: Dictionary = {},
	lines: bool = true
) -> bool:
	if not _effects_lib.has(name):
		return false
	var lib: Dictionary = _effects_lib[name]
	if lib.get("not_run"):
		var nr_str: String = "True" if (lib.not_run is bool and bool(lib.not_run)) else str(lib.not_run)
		unmod.append("%s Effect %s: not run (%s)" % [who, name, nr_str])
		return true
	if lib.get("pending"):
		unmod.append("%s Effect %s: part not run yet (%s)" % [who, name, str(lib.pending)])
	if lines and lib.get("lines"):
		_apply_static(d, lib.lines, "%s Effect %s" % [who, name], unmod)
		var pe: Variant = _passive_effect(name, unmod, lib.lines, "Effect", "lines")
		if pe != null:
			effects.append(pe)
	if lib.get("pool_more"):
		if not d.has("_pool_more"):
			d["_pool_more"] = {}
		for k in lib.pool_more:
			d._pool_more[k] = float(d._pool_more.get(k, 1.0)) * float(lib.pool_more[k])
	if lib.get("stack_alias"):
		if not d.has("_stack_alias"):
			d["_stack_alias"] = {}
		for k in lib.stack_alias:
			d._stack_alias[k] = _union(d._stack_alias.get(k, []), lib.stack_alias[k])
	if lib.get("no_ward"):
		d["no_ward"] = true
	if lib.get("diagram_always"):
		d["diagram_always"] = true
	if lib.get("only_tag"):
		if not d.has("_only_tag"):
			d["_only_tag"] = []
		d._only_tag.append(str(lib.only_tag))
	var n: float = _lib_count(lib["count"], worn, counts) if lib.get("count") else 1.0
	var have := {}
	for e in effects:
		have[e.get("id")] = true
	for r0 in lib.get("records", []):
		if have.has(r0.id):
			continue
		var r: Dictionary = (r0 as Dictionary).duplicate(true)
		var fixed: bool = bool(r.get("fixed", false))
		r.erase("fixed")
		if n != 1.0 and not fixed:
			for a in r.get("do", []):
				if a.has("mod"):
					var m := {}
					for k in a.mod:
						m[k] = float(a.mod[k]) * n if _mod_keys.has(str(k)) and not (a.mod[k] is bool) else a.mod[k]
					a["mod"] = m
		if n > 0.0 or fixed:
			effects.append(r)
	var have_c := {}
	for c in counters:
		have_c[c.get("id")] = true
	for c in lib.get("counters", []):
		if not have_c.has(c.id):
			have_c[c.id] = true
			counters.append((c as Dictionary).duplicate(true))
	var have_s := {}
	for st in states:
		have_s[st.get("id")] = true
	for st in lib.get("states", []):
		var sid: Variant = (st as Dictionary).get("id")
		if not have_s.has(sid):
			have_s[sid] = true
			states.append((st as Dictionary).duplicate(true))
	if lib.get("static"):
		_apply_static(d, lib.static, "%s Effect %s" % [who, name], unmod)
	if lib.get("reserve"):
		d["reserved"] = float(d.get("reserved", 0.0)) + float(lib.reserve)
	if lib.get("free_slots") is Dictionary:
		if not d.has("_free_slots"):
			d["_free_slots"] = {}
		if not d.has("_free_slots_cd_rules"):
			d["_free_slots_cd_rules"] = {}
		var min_cd_rule: float = float(lib.get("free_slots_min_cd", 0.0))
		for fk in lib.free_slots as Dictionary:
			var fks: String = str(fk)
			var cnt_f: int = int((lib.free_slots as Dictionary)[fk])
			d._free_slots[fks] = int(d._free_slots.get(fks, 0)) + cnt_f
			if cnt_f > 0:
				if not (d._free_slots_cd_rules as Dictionary).has(fks):
					(d._free_slots_cd_rules as Dictionary)[fks] = []
				((d._free_slots_cd_rules as Dictionary)[fks] as Array).append({"count": cnt_f, "min_cd": min_cd_rule})
	if bool(lib.get("body_as_L3", false)):
		d["_body_as_L3"] = true
	if float(lib.get("unscoped_to_scope", 0.0)) > 0.0:
		d["_unscoped_to_scope"] = float(lib.unscoped_to_scope)
	if bool(lib.get("carried_ground", false)):
		d["_carried_ground"] = true
	if bool(lib.get("disable_full_set", false)):
		d["_disable_full_set"] = true
	if lib.get("art_tag_grant") is Array:
		if not d.has("_art_tag_grant"):
			d["_art_tag_grant"] = []
		for raw_rule in lib.art_tag_grant as Array:
			if raw_rule is Dictionary:
				(d._art_tag_grant as Array).append((raw_rule as Dictionary).duplicate(true))
	if name == "Playing Past the Break":  # Effects rule 12 / carried-meter (Stage 6 b01): neutral fallback if unseeded
		if not d.has("meters") or not (d.meters is Dictionary):
			d["meters"] = {}
		if not (d.meters as Dictionary).has("playing_past_the_break"):
			d.meters["playing_past_the_break"] = {"start": 0.0, "p": 0.25}
	if lib.get("approx"):
		unmod.append("%s Effect %s: run from the library, approximately (%s)" % [who, name, str(lib.approx)])
	return true


static func _effects_have_disable_full_set(effects: Array) -> bool:
	for ef in effects:
		if not (ef is Dictionary):
			continue
		for act in Array((ef as Dictionary).get("do", [])):
			if act is Dictionary and (act as Dictionary).get("mod") is Dictionary:
				var md: Dictionary = (act as Dictionary)["mod"] as Dictionary
				if float(md.get("disable_full_set", 0.0)) > 0.0:
					return true
	return false


func _lib_names_disable_full_set(names: Array) -> bool:
	for raw_n in names:
		var short: String = str(raw_n).split(" (")[0]
		if not _effects_lib.has(short):
			continue
		var lib: Dictionary = _effects_lib[short] as Dictionary
		if lib.get("not_run"):
			continue
		if bool(lib.get("disable_full_set", false)):
			return true
		if _effects_have_disable_full_set(Array(lib.get("records", []))):
			return true
	return false


## Item sets (Item Database rule 22, Formulas J): distinct worn pieces of each set; its modifiers from
func _add_sets(worn: Array, d: Dictionary, effects: Array, unmod: Array, counters: Array, states: Array = []) -> void:
	var need: int = int(_sets.get("constants", {}).get("set_bonus_min_pieces", 2))
	var disable_full: bool = bool(d.get("_disable_full_set", false))
	var incomplete_cnt := 0
	for s in _sets.get("sets", []):
		var pieces := {}
		for pc in s.pieces:
			pieces[str(pc)] = true
		var n: int = 0
		var seen := {}
		for iid in worn:
			if pieces.has(str(iid)) and not seen.has(str(iid)):
				seen[str(iid)] = true
				n += 1
		if n <= 0:
			continue
		var total_pieces: int = pieces.size()
		if n < total_pieces:
			incomplete_cnt += 1
		for b in s.get("bonuses", []):
			var mods: Array = b.get("modifiers", [])
			var mod_need: int = int(b.get("pieces", need))
			if not mods.is_empty() and n >= mod_need:
				if not (disable_full and mod_need >= total_pieces):
					_apply_static(d, mods, "set %s" % str(s.id), unmod)
					var se: Variant = _passive_effect(str(s.id), unmod, mods, "set", "set")
					if se != null:
						effects.append(se)
			var eff_need: int = int(b.get("pieces", total_pieces))
			if (b.get("effect") != null or b.get("record") != null) and n >= eff_need:
				if not (disable_full and eff_need >= total_pieces):
					if b.get("record") is Dictionary:
						var rec: Dictionary = (b.record as Dictionary).duplicate(true)
						rec["id"] = (
							"set:%s:full" % str(s.id) if eff_need == total_pieces else "set:%s:%d" % [str(s.id), eff_need]
						)
						effects.append(rec)
					elif not _add_library_effect(
						str(b.effect).split(" (")[0], d, effects, counters, states, unmod, "set %s" % str(s.id), worn
					):
						unmod.append(
							"set %s full-set Effect %s: no engine record yet (not run)" % [str(s.id), str(b.effect)]
						)
	d["_incomplete_sets"] = mini(3, incomplete_cnt)


func _passive_effect(id: String, unmod: Array, lines: Array, what: String, prefix: String) -> Variant:
	var do: Array = []
	for p in lines:
		var key: String = str(p.key)
		var val: float = float(p.value)
		var scope: Array = Array(p.get("scope", []))
		if _static.has(key) or _out_of_fight.has(key):
			continue
		if not _passive.has(key):
			unmod.append(
				(
					"%s %s passive %s %s %s: no engine stat (not run)"
					% [what, id, key, _py_g_signed(val), _py_list(scope) if not scope.is_empty() else ""]
				)
			)
			continue
		var mk: String = str(_passive[key][0])
		var f: float = float(_passive[key][1])
		var m := {mk: val * f}
		if not scope.is_empty():
			if not _ctx.has(mk):
				unmod.append(
					(
						"%s %s passive %s scope %s: the engine reads %s without hit context, so it applies to every art"
						% [what, id, key, _py_list(scope), mk]
					)
				)
			else:
				for tag_v in scope:
					var tag: String = str(tag_v)
					if _scope_el.has(tag):
						m["element"] = _scope_el[tag]
					elif _scope_dt.has(tag):
						m["dtype"] = _scope_dt[tag]
					elif tag in ["buff", "debuff"] and mk == "stack_grant":
						m["kind"] = tag
					else:
						if not m.has("tags"):
							m["tags"] = []
						m.tags.append(tag)
		do.append({"mod": m})
	return {"id": "%s:%s" % [prefix, id], "on": "always", "do": do} if not do.is_empty() else null


const _BRIDGED_OOF_LIFE_KEYS := {
	"travel_speed_pct": true,
	"pill_effect_pct": true,
	"herb_growth_pct": true,
	"alchemy_success": true,
	"refining_success": true,
	"dan_doc_resist_pct": true,
}


func _apply_static(d: Dictionary, lines: Array, who: String, unmod: Array) -> void:
	var r: int = int(d.get("realm", 0))
	if not d.has("_pool_pct"):
		d["_pool_pct"] = {
			"n_body": [float(d.get("n_body", _file.n_body)), 0.0], "n_qi": [float(d.get("n_qi", _file.n_qi)), 0.0]
		}
	var pools: Dictionary = d._pool_pct
	for ln in lines:
		var key: String = str(ln.key)
		var val: float = float(ln.value)
		var scope: Array = Array(ln.get("scope", []))
		if _out_of_fight.has(key) and _BRIDGED_OOF_LIFE_KEYS.has(key):
			if not d.has("_life_add"):
				d["_life_add"] = {}
			var lkey: String = "skill." + key
			d._life_add[lkey] = float(d._life_add.get(lkey, 0.0)) + val
			continue
		if not _static.has(key):
			continue
		if key == "khi_huyet_pct" or key == "linh_luc_pct":
			var f: String = "n_body" if key == "khi_huyet_pct" else "n_qi"
			pools[f][1] = float(pools[f][1]) + val
			d[f] = float(pools[f][0]) * (1 + float(pools[f][1]) / 100)
		elif key == "body_shield_pct":
			if not d.has("body"):
				d["body"] = {}
			d.body["shield"] = float(d.body.get("shield", 0.0)) + val / 100
		elif key == "defense_pct" or key == "ward_efficiency_pct":
			if not d.has("ward"):
				d["ward"] = {}
			var ward: Dictionary = d.ward
			if str(ward.get("model", "drain")) != "drain":
				unmod.append("%s %s %s: the build's ward is not a drain ward" % [who, key, _py_g_signed(val)])
				continue
			var ws: float = float(ward.get("ws_base", _realm_float(_c.get("typical_ws", []), r)))
			if not ward.has("we"):
				ward["we"] = ws
			if key == "defense_pct":
				ward["ws_base"] = ws + val
			else:
				ward["we"] = float(ward.we) + val
		elif key == "than_thuc_pct":
			d["divine_sense"] = float(d.get("divine_sense", 1.0)) * (1 + val / 100)
		else:
			var els: Array = []
			var kinds: Array = []
			var other: Array = []
			for t_v in scope:
				var t: String = str(t_v)
				if _scope_el.has(t):
					els.append(_scope_el[t])
				elif t in ["buff", "debuff"]:
					kinds.append(t)
				else:
					other.append(t)
			if not other.is_empty():
				unmod.append(
					(
						"%s %s scope %s: only element and buff/debuff scopes are run; read as unscoped for %s"
						% [who, key, _py_list(scope), _py_list(other)]
					)
				)
			var k: String = "%s|%s" % [els[0] if not els.is_empty() else "*", kinds[0] if not kinds.is_empty() else "*"]
			var tname: String = "stack_eff" if key == "stack_effect_pct" else "stack_dur"
			if not d.has(tname):
				d[tname] = {}
			d[tname][k] = float(d[tname].get(k, 0.0)) + val


func _offence_m(x_in: Array) -> float:
	var caps: Array = _c.layer_caps
	var start: float = float(_c.l1_soft[0])
	var slope: float = float(_c.l1_soft[1])
	var x: Array = _pad(x_in, 5)
	var x1: float = maxf(float(_file.l1_floor), float(x[0]))
	var x1e: float = x1 if x1 <= start else start + slope * (x1 - start)
	var m: float = 1 + minf(x1e, float(caps[0])) / 100
	for i in range(1, 5):
		m *= 1 + minf(maxf(0.0, float(x[i])), float(caps[i])) / 100
	return m


func _defence_layers(y_in: Array) -> float:
	var caps: Array = _c.defence_layer_caps
	var y: Array = _pad(y_in, 4)
	var m := 1.0
	for i in 4:
		m *= 1 + minf(maxf(0.0, float(y[i])), float(caps[i])) / 100
	return m


static func _pad(a: Array, n: int) -> Array:
	var out: Array = a.duplicate()
	while out.size() < n:
		out.append(0)
	return out


func _check_set(d: Dictionary, allowed: Dictionary, where: String) -> void:
	for k in d:
		if not allowed.has(str(k)):
			errors.append("%s: unknown field %s" % [where, str(k)])


func _to_build(d: Dictionary, r: int, who: String) -> Dictionary:
	var max_r: int = _max_realm()
	if r < 0 or r > max_r:
		errors.append("%s: realm %d is not 0-%d" % [who, r, max_r])
		return {}
	for req in ["layers", "arts"]:
		if not d.has(req):
			errors.append('%s: "%s" is required' % [who, req])
			return {}
	var b: Dictionary = _defaults.duplicate(true)
	b["name"] = d.get("name", who)
	b["realm"] = r
	var body_l3_floor: float = float(d.get("_body_l3_floor", 0.0))
	var layers: Array = _pad(Array(d.layers), 5)
	if body_l3_floor > 0.0 and float(layers[2]) < body_l3_floor:
		layers[2] = body_l3_floor
	b["M"] = _offence_m(layers)
	b["crit"] = minf(float(_file.crit[0]), float(_c.crit_chance_cap))
	b["crit_mult"] = minf(float(_file.crit[1]), float(_c.crit_mult_cap))
	for key in ["n_body", "n_qi"]:
		if d.has(key):
			b[key] = float(d[key]) * 1
	var ward: Dictionary = d.get("ward", {})
	_check_set(ward, _WARD_KEYS_SET, who + ".ward")
	var model: String = str(ward.get("model", "drain"))
	if model != "drain":
		errors.append("%s.ward: model %s is not compiled for a Character (a drain ward)" % [who, model])
		return {}
	var ws_base: float = float(ward.get("ws_base", _realm_float(_c.get("typical_ws", []), r)))
	var we_main: float = float(ward.get("we", ws_base))
	var w_layers: Array = _pad(Array(ward.get("layers", _file.ward_layers)), 4)
	if body_l3_floor > 0.0 and float(w_layers[1]) < body_l3_floor:
		w_layers[1] = body_l3_floor
	var m_w: float = _defence_layers(w_layers)
	var ws_mult: float = maxf(float(_file.ws_floor), 1 + ws_base / 100) * m_w / float(_c.w_ref)
	var sprep: float = float(ward.get("shield_prep_pts", 0.0))
	var ws_shield_mult: float = ws_mult
	if sprep > 0.0:
		var wl_sh: Array = _pad(w_layers, 4)
		wl_sh[2] = float(wl_sh[2]) + sprep
		ws_shield_mult = maxf(float(_file.ws_floor), 1 + ws_base / 100) * _defence_layers(wl_sh) / float(_c.w_ref)
	var drain_base: float = float(ward.get("drain_base", _file.drain_base))
	var ws_floor: float = float(_file.get("ws_floor", 0.1))
	var eff_main: float = maxf(ws_floor, 1.0 + we_main / 100.0)
	b["ward_pts"] = float(ward.get("payload", _c.common_ward)) * ws_mult
	b["drain"] = drain_base / float(_c.drain_44) / (ws_mult * eff_main)
	b["block"] = float(ward.get("block", _realm_float(_c.get("typical_block", []), r)))
	var xw: Array = _extra_wards(d, r, ws_mult, we_main, ws_shield_mult)
	var body: Dictionary = d.get("body", {})
	_check_set(body, _BODY_KEYS_SET, who + ".body")
	if not body.is_empty():
		var b_layers: Array = _pad(Array(body.get("layers", _file.body_layers)), 4)
		if body_l3_floor > 0.0 and float(b_layers[1]) < body_l3_floor:
			b_layers[1] = body_l3_floor
		b["bs_mult"] = _defence_layers(b_layers)
		b["body_block"] = float(body.get("block", 0.0))
		b["body_pts"] = float(body.get("resistance", 0.0))
		b["body_shield"] = float(body.get("shield", 0.0))
	b["cleanse_pulse"] = 0
	b["cleanse_cost"] = 0.0
	b["cleanse_share"] = 0.0
	var pur: Dictionary = d.get("purity", {})
	for el in pur:
		if not CombatConstants.ELEMENT_SET.has(str(el)) or str(el) == "":
			errors.append("%s.purity: unknown field %s" % [who, str(el)])
	b["purity"] = pur.duplicate()
	var base_x: Array = layers.duplicate()
	base_x.append_array([0, 0, 0, 0, 0])
	var art_files: Array = d.arts
	var max_art_slots: int = _max_art_slots(d, r)
	var free_slot_budgets: Dictionary = d.get("_free_slots", {}) if d.get("_free_slots") is Dictionary else {}
	var free_slot_cd_rules: Dictionary = (
		d.get("_free_slots_cd_rules", {}) if d.get("_free_slots_cd_rules") is Dictionary else {}
	)
	var used_free_slots: Dictionary = {}
	var used_free_slot_cds: Dictionary = {}
	var ord_arts: int = 0
	for a_cnt in art_files:
		if a_cnt is Dictionary:
			var ad_cnt: Dictionary = a_cnt as Dictionary
			if bool(ad_cnt.get("talisman_free_slot", false)):
				continue
			var fsk: String = str(ad_cnt.get("free_slot_kind", ""))
			if fsk != "":
				var aid_c: String = str(ad_cnt.get("id", "art"))
				if not _FREE_SLOT_KINDS_SET.has(fsk):
					errors.append("%s: art %s unknown free_slot_kind %s" % [who, aid_c, fsk])
					continue
				if not _art_matches_free_slot_kind(ad_cnt, fsk):
					errors.append("%s: art %s does not match free_slot_kind %s" % [who, aid_c, fsk])
					continue
				var used_k: int = int(used_free_slots.get(fsk, 0)) + 1
				used_free_slots[fsk] = used_k
				var budget_k: int = int(free_slot_budgets.get(fsk, 0))
				if used_k > budget_k:
					errors.append("%s: %d free_slot_kind=%s arts exceed budget %d" % [who, used_k, fsk, budget_k])
				if not used_free_slot_cds.has(fsk):
					used_free_slot_cds[fsk] = []
				(used_free_slot_cds[fsk] as Array).append(float(ad_cnt.get("cooldown", _file.cooldown)))
				continue
		ord_arts += 1
	# FP-14: enforce free_slots_min_cd (e.g. Hundred Weapons Answer: artifact_active cooldown >= 10 s)
	for fsk_cd in used_free_slot_cds:
		var cds_arr: Array = (used_free_slot_cds[fsk_cd] as Array).duplicate()
		var rules_arr: Array = Array(free_slot_cd_rules.get(fsk_cd, []))
		var thresholds: Array = []
		var has_min_cd: bool = false
		for rr in rules_arr:
			if rr is Dictionary:
				var rcnt: int = int((rr as Dictionary).get("count", 0))
				var rmin: float = float((rr as Dictionary).get("min_cd", 0.0))
				if rmin > 0.0:
					has_min_cd = true
				for _ri in rcnt:
					thresholds.append(rmin)
		if not has_min_cd or thresholds.size() < cds_arr.size():
			continue
		cds_arr.sort()
		thresholds.sort()
		for ci in cds_arr.size():
			var art_cd: float = float(cds_arr[ci])
			var req_cd: float = float(thresholds[ci])
			if art_cd + 1e-6 < req_cd:
				errors.append(
					"%s: free_slot_kind=%s art cooldown %.2f below free_slots_min_cd %.2f"
					% [who, str(fsk_cd), art_cd, req_cd]
				)
				break
	if ord_arts > max_art_slots:
		errors.append("%s: %d arts in %d slots (slots_by_realm + bonus_slots)" % [who, ord_arts, max_art_slots])
	b["arts"] = _compile_art_entries(art_files, base_x, float(b.M), who, "arts")
	var alt_files: Array = Array(d.get("alt_arts", []))
	if not alt_files.is_empty():
		var alt_ord: int = 0
		for a_alt in alt_files:
			if not (
				a_alt is Dictionary
				and (
					bool((a_alt as Dictionary).get("talisman_free_slot", false))
					or str((a_alt as Dictionary).get("free_slot_kind", "")) != ""
				)
			):
				alt_ord += 1
		if alt_ord > max_art_slots:
			errors.append("%s: %d alt_arts in %d slots (slots_by_realm + bonus_slots)" % [who, alt_ord, max_art_slots])
		b["alt_arts"] = _compile_art_entries(alt_files, base_x, float(b.M), who, "alt_arts")
	else:
		b.erase("alt_arts")
	var comps: Array = Array(d.get("companions", [])).duplicate(true)
	if d.has("max_companions") and d["max_companions"] != null:
		var max_c: int = int(d["max_companions"])
		if comps.size() > max_c:
			var extra_c: Variant = comps[max_c] if (max_c >= 0 and max_c < comps.size()) else comps[comps.size() - 1]
			var second_name: String = ""
			if extra_c is Dictionary:
				second_name = str((extra_c as Dictionary).get("comp_name", ""))
				if second_name == "":
					second_name = str((extra_c as Dictionary).get("comp_id", ""))
			if second_name == "":
				second_name = "companion #%d" % (max_c + 1)
			errors.append(
				"%s: %d companions exceed max_companions %d (rejected: %s)" % [who, comps.size(), max_c, second_name]
			)
	b["companions"] = comps
	b["layers"] = _pad(layers, 5)
	b["effects"] = Array(d.get("effects", [])).duplicate(true)
	b["counters"] = Array(d.get("counters", [])).duplicate(true)
	if d.get("tech_layers") is Dictionary and not (d.tech_layers as Dictionary).is_empty():  # as fight.py
		b["tech_layers"] = (d.tech_layers as Dictionary).duplicate()
	if d.get("meters") is Dictionary and not (d.meters as Dictionary).is_empty():  # kept counted chances, as fight.py
		b["meters"] = (d.meters as Dictionary).duplicate(true)
	if d.get("pill") is Dictionary and not (d.pill as Dictionary).is_empty():  # absent while empty, as fight.py's cases
		b["pill"] = (d.pill as Dictionary).duplicate()
	if d.get("phu_bao") is Dictionary and not (d.phu_bao as Dictionary).is_empty():
		b["phu_bao"] = (d.phu_bao as Dictionary).duplicate(true)
	if d.get("tags") is Array or d.get("tags") is PackedStringArray:
		b["tags"] = Array(d.tags).duplicate()
	if d.get("life") is Dictionary and not (d.life as Dictionary).is_empty():
		b["life"] = (d.life as Dictionary).duplicate()
	else:
		b.erase("life")  # late build field: absent while empty, matching fight.py / LATE_BUILD_FIELDS
	b["states"] = Array(d.get("states", [])).duplicate(true)
	if d.has("divine_sense"):
		b["divine_sense"] = float(d.divine_sense)
	if d.has("stage_mult"):
		b["stage_mult"] = float(d.stage_mult)
	b["wards"] = xw
	var no_ward: bool = bool(d.get("no_ward", false))
	var total_res: float = float(d.get("reserved", 0.0)) + (0.0 if no_ward else _xres)
	b["reserved"] = minf(float(_file.reserved_cap), maxf(0.0, total_res))
	b["stack_eff"] = (d.get("stack_eff", {}) as Dictionary).duplicate()
	b["stack_dur"] = (d.get("stack_dur", {}) as Dictionary).duplicate()
	b["stack_alias"] = (d.get("stack_alias", {}) as Dictionary).duplicate(true)
	if no_ward:
		# No Ward (Đạo Đồ keystone): no ward of any kind, the default ward included (Combat Defence & Healing rule 5)
		b["ward_pts"] = 0.0
		b["drain"] = 0.0
		b["wards"] = []
	if bool(d.get("diagram_always", false)):
		b["diagram_always"] = true
	if _effects_use_copy_foe_art(b["effects"]):
		b["max_art_slots"] = max_art_slots
	# Sprint 3 compile-time Profile metadata (C4, C5, C10, C11, C16) — omit when 0/empty so legacy snapshots stay unchanged.
	var bc_final: Dictionary = build_counts(d)
	var wc_f: int = int(bc_final.get("weapon_count", 0))
	var sc_f: int = int(bc_final.get("sword_count", 0))
	var inc_f: int = mini(3, maxi(0, int(bc_final.get("incomplete_sets", 0))))
	var qmb_f: float = float(d.get("_qi_max_bonus_pct", 0.0))
	if wc_f != 0:
		b["weapon_count"] = wc_f
	if sc_f != 0:
		b["sword_count"] = sc_f
	if inc_f != 0:
		b["incomplete_sets"] = inc_f
	if qmb_f > 0.0:
		b["qi_max_bonus_pct"] = qmb_f
	var best_ve: String = ""
	var best_pur: float = 0.0
	for el_v in CombatConstants.ELEMENTS:
		var els: String = str(el_v)
		if not (els in ["ice", "thunder", "wind", "light", "dark"]):
			continue
		var pv: float = float(pur.get(els, 0.0))
		if pv <= 0.0:
			continue
		var has_art := false
		for a_v in b["arts"] as Array:
			if not (a_v is Dictionary):
				continue
			var ad: Dictionary = a_v as Dictionary
			if bool(ad.get("is_common_rolled", false)):
				continue
			if str(ad.get("element", "")) == els or (els in Array(ad.get("extra_elements", []))):
				has_art = true
				break
		if not has_art and pv > best_pur:
			best_pur = pv
			best_ve = els
	if best_ve != "":
		b["untaught_variant_elem"] = best_ve
	return b


static func _art_matches_free_slot_kind(a: Dictionary, kind: String) -> bool:
	var tags: Array = Array(a.get("tags", []))
	if kind == "talisman":
		return bool(a.get("is_talisman", false)) or ("talisman" in tags)
	if kind == "escape":
		if float(a.get("escape", 0.0)) > 0.0:
			return true
	return kind in tags


static func _effects_use_copy_foe_art(effs: Array) -> bool:
	for ef in effs:
		if not (ef is Dictionary):
			continue
		for act in Array((ef as Dictionary).get("do", [])):
			if act is Dictionary and (act as Dictionary).has("copy_foe_art"):
				return true
	return false


func _compile_art_entries(art_files: Array, base_x: Array, base_m: float, who: String, field_label: String) -> Array:
	var arts: Array = []
	for i in art_files.size():
		var a_raw: Dictionary = art_files[i]
		var adapted_pen: bool = bool(a_raw.get("_adapted_penalized", false))
		var a: Dictionary = a_raw
		if adapted_pen:
			a = a_raw.duplicate()
			a.erase("_adapted_penalized")
		_check_set(a, _ART_KEYS_SET, "%s.%s[%d]" % [who, field_label, i])
		var aid: String = str(a.get("id", "art%d" % (i + 1)))
		var el: String = str(a.get("element", ""))
		if not CombatConstants.ELEMENT_SET.has(el) and _scope_el.has(el.to_lower()):
			el = str(_scope_el[el.to_lower()])
		if not CombatConstants.ELEMENT_SET.has(el):
			errors.append("%s: element %s is not an engine element" % [aid, el])
		var kind: String = str(a.get("kind", "phys"))
		if not (kind in ["phys", "elem"]):
			errors.append("%s: kind must be phys or elem" % aid)
		var m_mult := 1.0
		if a.has("x"):
			var ax: Array = _pad(Array(a.x), 5)
			var mx: Array = []
			for j in 5:
				mx.append(float(base_x[j]) + float(ax[j]))
			m_mult = _offence_m(mx) / base_m
		if adapted_pen:
			m_mult *= 0.90
		var art := {
			"name": aid,
			"c": float(a.get("c_art", 0.0)),
			"cost": float(a.get("cost_share", _file.cost_share)) / float(_c.cost_scale),
			"cd": float(a.get("cooldown", _file.cooldown)),
			"element": el,
			"dtype": kind,
			"buff": Array(a.get("buff", [])).duplicate(),
			"debuff": Array(a.get("debuff", [])).duplicate(),
			"heal": float(a.get("c_heal", 0.0)),
			"qi_restore": float(a.get("qi_restore", 0.0)),
			"cleanse": int(a.get("cleanse", 0)),
			"m_mult": m_mult,
			"tags": Array(a.get("tags", [])).duplicate(),
			"guards": Array(a.get("guards", [])).duplicate(true),
			"statuses": Array(a.get("statuses", [])).duplicate(true),
			"split": Array(a.get("split", [])).duplicate(),
			"soul_pct": float(a.get("soul_pct", 0.0)),
			"soul_part": float(a.get("soul_part", 0.0)),
			"bypass": float(a.get("bypass", 0.0)),
			"pool": str(a.get("pool", "qi")),
			"convert": (a.get("convert", {}) as Dictionary).duplicate(true),
			"hp_cost": float(a.get("hp_cost", 0.0)),
			"charges": int(a.get("charges", 1)),
			"group": str(a.get("group", "")),
			"steps": Array(a.get("steps", [])).duplicate(true),
			"empower": Array(a.get("empower", [])).duplicate(true),
		}
		if adapted_pen:
			art["heal"] = float(art.heal) * 0.90
			art["soul_pct"] = float(art.soul_pct) * 0.90
		if float(art.soul_pct) != 0.0:
			art["c"] = 0.0
		if float(a.get("escape", 0.0)) != 0.0:  # an escape art (world-depth Stage 5); absent at 0, as fight.py's cases
			art["escape"] = float(a.escape)
		if not Array(a.get("movements", [])).is_empty():  # a piece's movements (2026-11-26); absent when none
			art["movements"] = Array(a.movements).duplicate(true)
			art["movement_counter"] = str(a.get("movement_counter", ""))
		if bool(a.get("is_talisman", false)):
			art["is_talisman"] = true
			art["cost"] = 0.0
		if int(a.get("talisman_tier", -1)) >= 0:
			art["talisman_tier"] = int(a.talisman_tier)
		if int(a.get("talisman_stock", -1)) >= 0:
			art["talisman_stock"] = int(a.talisman_stock)
		if float(a.get("talisman_ward_s", 0.0)) != 0.0:
			art["talisman_ward_s"] = float(a.talisman_ward_s)
		if float(a.get("talisman_ward_dur", 0.0)) != 0.0:
			art["talisman_ward_dur"] = float(a.talisman_ward_dur)
		if float(a.get("talisman_cleanse_share", 0.0)) != 0.0:
			art["talisman_cleanse_share"] = float(a.talisman_cleanse_share)
		if int(a.get("talisman_cleanse_curses", 0)) != 0:
			art["talisman_cleanse_curses"] = int(a.talisman_cleanse_curses)
		if str(a.get("talisman_template", "")) != "":
			art["talisman_template"] = str(a.talisman_template)
		if bool(a.get("talisman_free_slot", false)):
			art["talisman_free_slot"] = true
		if float(a.get("talisman_cost_cd_mult", 1.0)) != 1.0:
			art["talisman_cost_cd_mult"] = float(a.talisman_cost_cd_mult)
		var fsk: String = str(a.get("free_slot_kind", ""))
		if fsk != "":
			art["free_slot_kind"] = fsk
		if bool(a.get("is_common_rolled", false)):
			art["is_common_rolled"] = true
			if el != "" and not (el in (art["tags"] as Array)):
				(art["tags"] as Array).append(el)
		if bool(a.get("has_user_guard", false)):
			art["has_user_guard"] = true
		var extra_els_raw: Array = Array(a.get("extra_elements", []))
		if not extra_els_raw.is_empty():
			var extra_els_out: Array = []
			for eel_v in extra_els_raw:
				var eels: String = str(eel_v)
				if eels == "":
					continue
				if not CombatConstants.ELEMENT_SET.has(eels):
					errors.append("%s: extra_element %s is not an engine element" % [aid, eels])
				elif not (eels in extra_els_out):
					extra_els_out.append(eels)
			if not extra_els_out.is_empty():
				art["extra_elements"] = extra_els_out
		arts.append(art)
	return arts


func _extra_wards(d: Dictionary, r: int, ws_mult: float, we: float, ws_shield_mult: float = -1.0) -> Array:
	if ws_shield_mult < 0.0:
		ws_shield_mult = ws_mult
	_xres = 0.0
	if not d.has("unmodelled"):
		d["unmodelled"] = []
	var unmod: Array = d.unmodelled
	var main: int = 0 if str(d.get("ward", {}).get("model", "drain")) == "off" else 1
	var ds: float = float(d.get("divine_sense", 1.0))
	var free_ward: int = (
		_realm_int(_c.get("ward_slots_by_realm", []), r, 1)
		+ mini(2, int(floorf(ds / float(_c.get("ward_slot_sense_step", 1.75)))))
		- main
	)
	var free_art: int = maxi(0, _max_art_slots(d, r) - _count_ordinary_arts(Array(d.get("arts", []))))
	var out: Array = []
	for w in d.get("wards", []):
		var name: String = str(w.get("name", w.get("id", "ward")))
		var src: String = str(w.get("source", "build"))
		for x in w.get("not_run", []):
			unmod.append("%s ward %s: %s is not run" % [src, name, str(x)])
		if w.get("fields") == null:
			continue
		var f: Dictionary = (w.fields as Dictionary).duplicate(true)
		if bool(w.get("own_slot", false)):
			pass  # a worn armour's ward has its armour's own slot (Combat Defence & Healing rule 5)
		elif free_ward > 0:
			free_ward -= 1
		elif free_art > 0:
			free_art -= 1
		else:
			unmod.append("%s ward %s: no free ward or art slot, not slotted" % [src, name])
			continue
		var eff: float = maxf(float(_file.get("ws_floor", 0.1)), 1.0 + we / 100.0)
		var payload := {}
		for k in f.payload:
			payload[k] = float(f.payload[k]) * ws_mult
		f["payload"] = payload
		if f.get("block"):
			f["block"] = float(f.block) * ws_mult
		if f.get("shield"):
			f["shield"] = float(f.shield) * ws_shield_mult
		if f.has("cost"):
			f["cost"] = float(f.cost) / eff
		if str(f.model) == "drain":
			var db: float = float(f.drain_base)
			f.erase("drain_base")
			f["drain"] = db / float(_c.drain_44) / (ws_mult * eff)
		if str(f.model) == "reserved":
			_xres += float(f.reserve) / eff
			f.erase("reserve")
		out.append(f)
	return out


## Python's "%+g".
static func _py_g_signed(v: float) -> String:
	var s: String = _py_g(absf(v))
	return ("-" if v < 0 else "+") + s


## Python's "%g" for a non-negative number (6 significant digits, no trailing zeros).
static func _py_g(v: float) -> String:
	if v == 0.0:
		return "0"
	var e: int = int(floorf(log(v) / log(10.0)))
	if e < -4 or e >= 6:
		return String.num_scientific(v)
	var s: String = String.num(v, maxi(0, 5 - e))
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return s


## Python's repr of a list of strings.
static func _py_list(a: Array) -> String:
	var parts: PackedStringArray = []
	for x in a:
		parts.append("'%s'" % str(x))
	return "[" + ", ".join(parts) + "]"


## Python's round(): halves go to the even neighbour.
static func _py_round(v: float) -> int:
	var f: float = floorf(v)
	var diff: float = v - f
	if diff > 0.5:
		return int(f) + 1
	if diff < 0.5:
		return int(f)
	return int(f) if int(f) % 2 == 0 else int(f) + 1
