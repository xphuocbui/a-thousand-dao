class_name FighterCompiler
extends RefCounted
## Builds [FighterProfile]s for the fight engine (ADR-0001 decision 2).

## The data file the reference fighters live in.
const REFERENCE_FILE := "combat_reference_fighters"
## The combat library (arts, named items' combat records, the typical build file per realm).
const LIBRARY_FILE := "combat_library"
## Preloaded insect colony keeper so headless runs never depend on global_script_class_cache.cfg.
const _Colonies := preload("res://src/gameplay/character/insect_colony_keeper.gd")
## Maximum user-configured guard conditions permitted per regular art (WC-P0-01).
const MAX_USER_ART_GUARDS := 2

## Thread-safe weak cache of combat modifier key lists/sets per [GameData] instance.
static var _ck_mutex: Mutex = Mutex.new()
static var _ck_cache: Dictionary = {}  # gid -> {"ref": WeakRef, "eng": Dictionary, "keys": Array, "set": Dictionary}
const _MAX_CK_CACHE: int = 64


static func _combat_keys_for(gd: GameData) -> Dictionary:
	var eng: Dictionary = gd.file("combat_engine")
	var gid: int = gd.get_instance_id()
	_ck_mutex.lock()
	var entry: Variant = _ck_cache.get(gid, null)
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		if is_same(ed.get("eng", null), eng):
			_ck_mutex.unlock()
			return ed
	_ck_mutex.unlock()
	var cm: Dictionary = eng.get("CHARACTER_MODS", {})
	var keys: Array = Array(cm.get("passive", {}).keys()) + Array(cm.get("static", []))
	var key_set: Dictionary = {}
	for k in keys:
		key_set[str(k)] = true
	var built := {"eng": eng, "keys": keys, "set": key_set}
	_ck_mutex.lock()
	if _ck_cache.size() >= _MAX_CK_CACHE:
		var dead_ids: Array = []
		for cid in _ck_cache:
			if not is_instance_id_valid(int(cid)):
				dead_ids.append(cid)
		for cid in dead_ids:
			_ck_cache.erase(cid)
		if _ck_cache.size() >= _MAX_CK_CACHE:
			_ck_cache.clear()
	_ck_cache[gid] = built
	_ck_mutex.unlock()
	return built


## The reference fighter [param kind] (typical, top_end or top_end_the_tu) at [param realm] (0-4), or null with the
static func from_data(kind: String, realm: int, gd: GameData, errors: Array = []) -> FighterProfile:
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	if not k.errors.is_empty():
		errors.append_array(k.errors)
		return null
	var data: Dictionary = gd.file(REFERENCE_FILE)
	var fighters: Dictionary = data.get("fighters", {})
	if not fighters.has(kind):
		errors.append("%s.json: no reference fighter %s (have %s)" % [REFERENCE_FILE, kind, str(fighters.keys())])
		return null
	var rows: Array = fighters[kind]
	if realm < 0 or realm >= rows.size():
		errors.append("%s.json: %s has no realm %d" % [REFERENCE_FILE, kind, realm])
		return null
	var loader := FighterProfileLoader.new(k)
	var p: FighterProfile = loader.from_sim_build(rows[realm], "%s-r%d" % [kind, realm])
	errors.append_array(loader.errors)
	return p


## [param c]'s fighter, or null with the reasons in [param errors]. [param report] gets what the fight does not run
static func compile(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	report: Array = [],
	errors: Array = [],
	fight_prep: Dictionary = {}
) -> FighterProfile:
	if c.has_capability(16) and c.has_capability(17):
		errors.append(
			"Capabilities #16 (Vạn Thú Đồng Tâm) and #17 (Thú Hồn Hợp Thể) are mutually exclusive (AC-EF-32)."
		)
		return null
	var prep_chk: Dictionary = validate_fight_prep(c, gd, db, fight_prep)
	if not bool(prep_chk.get("ok", true)):
		errors.append(str(prep_chk.get("message", "Invalid Fight Preparation overrides.")))
		return null
	var bf: Dictionary = character_build_file(c, gd, db, sheet, report, fight_prep)
	if not c.is_player and bf.has("max_companions") and bf.has("companions"):
		var mc: int = maxi(0, int(bf["max_companions"]))
		var comps: Array = bf["companions"] as Array
		if comps.size() > mc:
			bf["companions"] = comps.slice(0, mc)
	return from_build_file(bf, gd, report, errors)


## The profile for build file [param d] (the second half of [method compile]): a rating worker process rebuilds a fighter
static func from_build_file(d: Dictionary, gd: GameData, report: Array = [], errors: Array = []) -> FighterProfile:
	var bfc := BuildFileCompiler.new(gd)
	var bfc_in: Dictionary = d
	if d.has("diagram"):
		bfc_in = d.duplicate()
		bfc_in.erase("diagram")
	var rec: Dictionary = bfc.compile(bfc_in)
	report.append_array(bfc.unmodelled)
	if rec.is_empty():
		errors.append_array(bfc.errors)
		return null
	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var loader := FighterProfileLoader.new(k)
	var p: FighterProfile = loader.from_sim_build(rec, str(d.get("name", "build")))
	report.append_array(loader.warnings)
	errors.append_array(loader.errors)
	if p != null and d.has("diagram"):  # a rating panel's build carries the Set combat diagram (Diagrams.panel_payload)
		Diagrams.apply_payload(gd, p, d.diagram)
	return p


## Emits a combat modifier line, splitting `art_cost_pct` magnitudes > 95 into exact-sum chunks
static func _append_mod_line(lines: Array, key: String, value: float, scope: Array = []) -> void:
	if key == "art_cost_pct" and absf(value) > 95.0:
		var rem: float = value
		while absf(rem) > 95.0:
			var chunk: float = 95.0 if rem > 0.0 else -95.0
			var ln: Dictionary = {"key": key, "value": chunk}
			if not scope.is_empty():
				ln["scope"] = scope.duplicate()
			lines.append(ln)
			rem -= chunk
		if absf(rem) > 1e-12:
			var tail: Dictionary = {"key": key, "value": rem}
			if not scope.is_empty():
				tail["scope"] = scope.duplicate()
			lines.append(tail)
		return
	var line: Dictionary = {"key": key, "value": value}
	if not scope.is_empty():
		line["scope"] = scope.duplicate()
	lines.append(line)


static func _merge_held_effects_list(tree_held: Array, way_held: Array, mastery_held: Array) -> Array:
	if way_held.is_empty() and mastery_held.is_empty():
		return tree_held
	var merged: Array = tree_held.duplicate()
	var seen: Dictionary = {}
	for ef in merged:
		seen[str(ef).split(" (")[0]] = true
	for ef_w in way_held:
		var ws: String = str(ef_w)
		var wshort: String = ws.split(" (")[0]
		if not seen.has(wshort):
			seen[wshort] = true
			merged.append(ws)
	for ef_m in mastery_held:
		var ms: String = str(ef_m)
		var mshort: String = ms.split(" (")[0]
		if not seen.has(mshort):
			seen[mshort] = true
			merged.append(ms)
	return merged


const _DEFAULT_SCOPE_EL := {
	"hoa": "fire",
	"thuy": "water",
	"tho": "earth",
	"kim": "metal",
	"moc": "wood",
	"bang": "ice",
	"loi": "thunder",
	"phong": "wind",
	"quang": "light",
	"am": "dark",
}


const _FREE_SLOT_KINDS := ["artifact_active", "escape", "pill", "feint", "palm"]


static func _count_ordinary_arts(arts: Array) -> int:
	var n: int = 0
	for existing in arts:
		if not (
			existing is Dictionary
			and (
				bool((existing as Dictionary).get("talisman_free_slot", false))
				or str((existing as Dictionary).get("free_slot_kind", "")) != ""
			)
		):
			n += 1
	return n


## Computes total non-talisman `free_slots` budgets and per-slot `free_slots_min_cd` thresholds (FP-14)
## across StatSheet lines, held Đạo Đồ / Way / Mastery effects, technique effects, and worn named item effects.
static func _compute_free_slot_state(
	gd: GameData, sheet: StatSheet, held: Array, tech_effects: Array, db: WorldDB = null,
	used_ids: Array = [], lib: Dictionary = {}, items_tbl_in: Dictionary = {}
) -> Dictionary:
	var rem_slots: Dictionary = {}
	var totals: Dictionary = {}
	var add_slots := func(kind: String, cnt: int, min_cd: float) -> void:
		if cnt <= 0:
			return
		totals[kind] = int(totals.get(kind, 0)) + cnt
		if not rem_slots.has(kind):
			rem_slots[kind] = []
		var arr: Array = rem_slots[kind] as Array
		for _i in cnt:
			arr.append(min_cd)
	if sheet != null:
		for fkind in _FREE_SLOT_KINDS:
			var fv: int = int(roundf(sheet.total("free_slots_" + str(fkind))))
			if fv > 0:
				add_slots.call(str(fkind), fv, 0.0)
	if gd != null and gd.registry != null and gd.registry.has_file("combat_effects"):
		var eff_lib: Dictionary = gd.file("combat_effects").get("effects", {})
		var eff_names: Array = []
		eff_names.append_array(held)
		eff_names.append_array(tech_effects)
		if (db != null or not items_tbl_in.is_empty()) and not used_ids.is_empty():
			var lib_items: Dictionary = lib.get("items", {})
			var itbl: Dictionary = items_tbl_in if not items_tbl_in.is_empty() else db.table_view("items")
			for iid in used_ids:
				var rv: Variant = itbl.get(iid, null)
				var named: String = str((rv as Dictionary).get("named", "")) if rv is Dictionary else ""
				if named != "" and lib_items.has(named):
					for ief in Array(lib_items[named].get("effects", [])):
						eff_names.append(str(ief))
		var seen_eff: Dictionary = {}
		for raw_ef in eff_names:
			var eshort: String = str(raw_ef).split(" (")[0]
			if eshort == "" or seen_eff.has(eshort):
				continue
			seen_eff[eshort] = true
			var ed: Variant = eff_lib.get(eshort, null)
			if not (ed is Dictionary):
				continue
			var ed_d: Dictionary = ed as Dictionary
			if ed_d.get("not_run"):
				continue
			var fsd: Variant = ed_d.get("free_slots", null)
			if fsd is Dictionary:
				var min_cd: float = float(ed_d.get("free_slots_min_cd", 0.0))
				for fk in fsd as Dictionary:
					var fks: String = str(fk)
					if fks in _FREE_SLOT_KINDS:
						add_slots.call(fks, int((fsd as Dictionary)[fk]), min_cd)
	for fk_sort in rem_slots:
		(rem_slots[fk_sort] as Array).sort()
	return {"rem_slots": rem_slots, "totals": totals}


## Claims the strictest eligible `min_cd` slot from [param fs_state] for [param kind] given art [param cd].
static func _try_claim_free_slot(fs_state: Dictionary, kind: String, cd: float) -> bool:
	if fs_state.is_empty():
		return false
	var rem_slots: Dictionary = fs_state.get("rem_slots", {})
	if not rem_slots.has(kind):
		return false
	var arr: Array = rem_slots[kind] as Array
	if arr.is_empty():
		return false
	# Pick the highest min_cd threshold <= cd so restricted slots (e.g. min_cd=10s) are spent before unrestricted ones.
	var best_idx: int = -1
	for i in range(arr.size() - 1, -1, -1):
		if cd + 1e-6 >= float(arr[i]):
			best_idx = i
			break
	if best_idx < 0:
		return false
	arr.remove_at(best_idx)
	return true


## Attempts to tag an overflow art entry with a matching `free_slot_kind` from [param fs_state] (FP-14).
## Mutates [param art_entry] in place (merging `"artifact_active"` into `tags` when needed) and returns true if claimed.
static func _try_overflow_art(
	art_entry: Dictionary, base_art: Dictionary, is_artifact_source: bool, fs_state: Dictionary
) -> bool:
	if fs_state.is_empty():
		return false
	var base_tags: Array = Array(art_entry.get("tags", base_art.get("tags", [])))
	var cd: float = float(art_entry.get("cooldown", base_art.get("cooldown", 4.0)))
	if float(art_entry.get("escape", base_art.get("escape", 0.0))) > 0.0 or ("escape" in base_tags):
		if _try_claim_free_slot(fs_state, "escape", cd):
			art_entry["free_slot_kind"] = "escape"
			return true
	if "feint" in base_tags:
		if _try_claim_free_slot(fs_state, "feint", cd):
			art_entry["free_slot_kind"] = "feint"
			return true
	if "palm" in base_tags:
		if _try_claim_free_slot(fs_state, "palm", cd):
			art_entry["free_slot_kind"] = "palm"
			return true
	if is_artifact_source:
		if _try_claim_free_slot(fs_state, "artifact_active", cd):
			var merged_tags: Array = base_tags.duplicate()
			if not ("artifact_active" in merged_tags):
				merged_tags.append("artifact_active")
			art_entry["tags"] = merged_tags
			art_entry["free_slot_kind"] = "artifact_active"
			return true
	return false


static func _compile_controlled_items_into(
	db: WorldDB, lib: Dictionary, used_ids: Array, combat_keys_set: Dictionary, slots: int,
	lines: Array, items: Array, arts: Array, art_seen: Dictionary, wards: Array,
	report: Array = [], record_missing: bool = false, scope_el: Dictionary = {}, fs_state: Dictionary = {},
	items_tbl_in: Dictionary = {}
) -> void:
	var el_map: Dictionary = scope_el if not scope_el.is_empty() else _DEFAULT_SCOPE_EL
	var ord_count: int = _count_ordinary_arts(arts)
	var itbl: Dictionary = items_tbl_in if not items_tbl_in.is_empty() else (db.table_view("items") if db != null else {})
	for item_id in used_ids:
		var rv: Variant = itbl.get(item_id, null)
		var rec: Dictionary = rv as Dictionary if rv is Dictionary else {}
		var named: String = str(rec.get("named", ""))
		if named != "":
			if not lib.items.has(named):
				if record_missing:
					report.append(
						"item %s: named %s has no combat record; not compiled" % [str(rec.get("name", item_id)), named]
					)
				continue
			items.append(named)
			for aid in lib.items[named].arts:
				var aids: String = str(aid)
				if art_seen.has(aids) or not lib.arts.has(aids):
					continue
				if ord_count < slots:
					art_seen[aids] = true
					arts.append({"lib": aids})
					ord_count += 1
				else:
					var ov_entry: Dictionary = {"lib": aids}
					if _try_overflow_art(ov_entry, lib.arts[aids] as Dictionary, true, fs_state):
						art_seen[aids] = true
						arts.append(ov_entry)
			continue
		for a in rec.get("affixes", []):
			var st_a: String = str(a.stat)
			if combat_keys_set.has(st_a):
				var line := {"key": st_a, "value": float(a.value)}
				var sc_a: Variant = a.get("scope", null)
				if sc_a is Array and not (sc_a as Array).is_empty():
					line["scope"] = (sc_a as Array).duplicate()
				lines.append(line)
		# MP-17: compile authored arts rolled onto Grade-3+ masterwork non-named artifacts (`item["arts"]`).
		for raw_aid in Array(rec.get("arts", [])):
			var aids_mw: String = str(raw_aid)
			if aids_mw == "" or not lib.arts.has(aids_mw) or art_seen.has(aids_mw):
				continue
			if ord_count < slots:
				art_seen[aids_mw] = true
				arts.append({"lib": aids_mw})
				ord_count += 1
			else:
				var ov_mw: Dictionary = {"lib": aids_mw}
				if _try_overflow_art(ov_mw, lib.arts[aids_mw] as Dictionary, true, fs_state):
					art_seen[aids_mw] = true
					arts.append(ov_mw)
		# Item Database rule 21 + 0.1 Elemental Base Weapon Tag Inheritance:
		# a rolled weapon gives its base's common attack art (flagged is_common_rolled=true)
		# and inherits its weapon element onto the compiled art's element/extra_elements and tags.
		var b: Dictionary = lib.get("bases", {}).get(str(rec.get("base", "")), {})
		var roles: Array = b.get("roles", [])
		var common_art: String = str(b.get("common_art", ""))
		if (
			"weapon" in roles
			and common_art != ""
			and lib.arts.has(common_art)
			and not art_seen.has(common_art)
		):
			var art_entry: Dictionary = {"lib": common_art, "is_common_rolled": true}
			var raw_el: String = str(rec.get("element", rec.get("el", ""))).strip_edges().to_lower()
			if raw_el != "":
				var eng_el: String = str(el_map.get(raw_el, raw_el))
				if eng_el != "" and CombatConstants.ELEMENT_SET.has(eng_el):
					var base_art: Dictionary = lib.arts[common_art] as Dictionary
					var base_el: String = str(base_art.get("element", ""))
					if base_el == "":
						art_entry["element"] = eng_el
					elif base_el != eng_el:
						var ex_els: Array = Array(base_art.get("extra_elements", [])).duplicate()
						if not (eng_el in ex_els):
							ex_els.append(eng_el)
						art_entry["extra_elements"] = ex_els
					var merged_tags: Array = Array(base_art.get("tags", [])).duplicate()
					if not (eng_el in merged_tags):
						merged_tags.append(eng_el)
					art_entry["tags"] = merged_tags
			if ord_count < slots:
				art_seen[common_art] = true
				arts.append(art_entry)
				ord_count += 1
			elif _try_overflow_art(art_entry, lib.arts[common_art] as Dictionary, true, fs_state):
				art_seen[common_art] = true
				arts.append(art_entry)
		if b.get("common_ward") != null and not roles.is_empty() and str(roles[0]) in ["body_gear", "ward_gear"]:
			var w: Dictionary = (b.common_ward as Dictionary).duplicate(true)
			w["source"] = "item %s" % str(rec.get("name", item_id))
			w["own_slot"] = str(roles[0]) == "body_gear"
			wards.append(w)


## 0.1 Conversion tag propagation from StatSheet `convert_pct` (e.g. `physical>fire` >= 15%) onto physical arts.
static func _apply_sheet_convert_tags(
	d: Dictionary, sheet: StatSheet, lib: Dictionary, scope_el: Dictionary
) -> void:
	if sheet == null:
		return
	var conv_totals: Dictionary = {}
	for m in sheet.scoped_lines():
		if str(m.stat) != "convert_pct":
			continue
		for sc_v in Array(m.scope):
			var scs: String = str(sc_v).strip_edges().to_lower()
			if scs.begins_with("physical>"):
				var tgt: String = scs.substr(9)
				conv_totals[tgt] = float(conv_totals.get(tgt, 0.0)) + float(m.value)
	var grant_els: Array = []
	var el_map: Dictionary = scope_el if not scope_el.is_empty() else _DEFAULT_SCOPE_EL
	const _DT_TO_EL := {
		"fire": "fire",
		"cold": "water",
		"lightning": "thunder",
		"force": "wind",
		"chaos": "wood",
		"light": "light",
	}
	for tgt_k in conv_totals:
		if float(conv_totals[tgt_k]) < 15.0 - 1e-9:
			continue
		var tks: String = str(tgt_k)
		var eng_el: String = str(el_map.get(tks, _DT_TO_EL.get(tks, tks)))
		if eng_el != "" and CombatConstants.ELEMENT_SET.has(eng_el) and not (eng_el in grant_els):
			grant_els.append(eng_el)
	if grant_els.is_empty():
		return
	var lib_arts: Dictionary = lib.get("arts", {})
	var patch_list := func(art_list: Array) -> void:
		for raw_a in art_list:
			if not (raw_a is Dictionary):
				continue
			var ad: Dictionary = raw_a as Dictionary
			var base_a: Dictionary = lib_arts.get(str(ad.get("lib", "")), {}) if ad.has("lib") else {}
			var kind_s: String = str(ad.get("kind", base_a.get("kind", "phys")))
			if kind_s != "phys":
				continue
			var cur_el: String = str(ad.get("element", base_a.get("element", "")))
			var ex_els: Array = Array(ad.get("extra_elements", base_a.get("extra_elements", []))).duplicate()
			var tgs: Array = Array(ad.get("tags", base_a.get("tags", []))).duplicate()
			var changed := false
			for ge in grant_els:
				var ges: String = str(ge)
				if cur_el != ges and not (ges in ex_els):
					ex_els.append(ges)
					changed = true
				if not (ges in tgs):
					tgs.append(ges)
					changed = true
			if changed:
				if not ex_els.is_empty():
					ad["extra_elements"] = ex_els
				ad["tags"] = tgs
	if d.get("arts") is Array:
		patch_list.call(d["arts"] as Array)
	if d.get("alt_arts") is Array:
		patch_list.call(d["alt_arts"] as Array)


## Returns the `combat_belt` spec Dictionary from `items_recipes.json` for [param recipe_id], or `{}` if not belt-eligible.
static func combat_belt_recipe_spec(gd: GameData, recipe_id: String) -> Dictionary:
	if gd == null or recipe_id == "":
		return {}
	var rec: Dictionary = gd.recipe(recipe_id)
	if rec.is_empty():
		return {}
	var cb: Variant = rec.get("combat_belt", null)
	return (cb as Dictionary).duplicate(true) if cb is Dictionary else {}


## Pure read-only list of Combat Belt-eligible brewed pills currently held by [param c] in [param db] (MP-30).
static func held_combat_belt_pills(c: Character, gd: GameData, db: WorldDB) -> Array:
	var out: Array = []
	if c == null or gd == null or db == null:
		return out
	var items: Array = db.items_of(c.id)
	for raw_it in items:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) != "pill" or bool(it.get("reserved", false)):
			continue
		var qty: int = int(it.get("qty", 0))
		if qty <= 0:
			continue
		var rid: String = str(it.get("template", ""))
		var cb: Dictionary = combat_belt_recipe_spec(gd, rid)
		if cb.is_empty():
			continue
		var rdef: Dictionary = gd.recipe(rid)
		out.append(
			{
				"item_id": str(it.get("id", "")),
				"recipe_id": rid,
				"name": str(it.get("name", rdef.get("name", rid))),
				"quality": clampi(int(it.get("quality", 0)), 0, 3),
				"qty": qty,
				"trigger": str(cb.get("trigger", "")),
				"threshold": float(cb.get("threshold", 0.0)),
				"effect": str(cb.get("effect", "")),
				"value": float(cb.get("value", 0.0)),
				"dan_doc": int(cb.get("dan_doc", 0)),
			}
		)
	out.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			var ra: String = str(a.get("recipe_id", ""))
			var rb: String = str(b.get("recipe_id", ""))
			if ra != rb:
				return ra < rb
			return int(a.get("quality", 0)) > int(b.get("quality", 0))
	)
	return out


## Returns maximum Combat Belt pill slots for [param c] (`1 + free_slots.pill`, FP-14/FP-53).
static func combat_belt_slot_cap(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, tree_override: DaoDoTree = null) -> int:
	if c == null or gd == null:
		return 1
	var tree: DaoDoTree = tree_override if tree_override != null else (DaoDoTree.load_map(gd) if gd.registry.has_file("dao_do_map") else null)
	var held: Array = _merge_held_effects_list(
		tree.held_effects(c) if tree != null else [],
		DaoWay.held_effects(c, gd),
		DaoDoMastery.held_effects(c, gd)
	)
	var tech_effects: Array = []
	var lib: Dictionary = gd.file(LIBRARY_FILE) if gd.registry.has_file(LIBRARY_FILE) else {}
	var lib_tech_effects: Dictionary = lib.get("tech_effects", {})
	for key in CongPhap.slotted(c):
		var e: Dictionary = c.techniques.get(str(key), {}) if str(key) != "" else {}
		if e.is_empty() or not CongPhap.usable(c, e.def, e):
			continue
		var tid: String = str(e.def.get("tech_id", str(key)))
		var layer: int = int(e.layer)
		var te_list: Variant = e.def.get("effects")
		if not (te_list is Array) or (te_list as Array).is_empty():
			te_list = lib_tech_effects.get(tid, [])
		for ef in te_list:
			if ef is Dictionary and layer < int(ef.get("unlock_layer", 1)):
				continue
			var ename: String = str(ef.get("name", "")) if ef is Dictionary else str(ef)
			if ename != "" and not tech_effects.has(ename):
				tech_effects.append(ename)
	var fs_state: Dictionary = _compute_free_slot_state(gd, sheet, held, tech_effects, db, c.equipped, lib)
	return 1 + int((fs_state.get("totals", {}) as Dictionary).get("pill", 0))


static func _compile_single_belt_pill_entry(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	bp: Dictionary,
	slot_idx: int,
	eff_id: String,
	claimed_qty_by_item: Dictionary,
	multi_slot: bool = false
) -> Dictionary:
	var item_id: String = str(bp.get("item_id", "")).strip_edges()
	var rid: String = str(bp.get("recipe_id", bp.get("template", ""))).strip_edges()
	var quality: int = clampi(int(bp.get("quality", 0)), 0, 3)
	var pill_name: String = ""
	if db != null:
		var matched: Dictionary = {}
		if item_id != "":
			var rec_it: Dictionary = db.peek_record("items", item_id)
			var avail_q: int = int(rec_it.get("qty", 0)) - int(claimed_qty_by_item.get(item_id, 0))
			if (
				not rec_it.is_empty()
				and str(rec_it.get("owner_id", "")) == c.id
				and str(rec_it.get("kind", "")) == "pill"
				and not bool(rec_it.get("reserved", false))
				and avail_q > 0
			):
				matched = rec_it
		if matched.is_empty() and rid != "":
			var best_q: int = -1
			for raw_it in db.items_of(c.id):
				if not (raw_it is Dictionary):
					continue
				var it: Dictionary = raw_it as Dictionary
				var cand_id: String = str(it.get("id", ""))
				var avail_c: int = int(it.get("qty", 0)) - int(claimed_qty_by_item.get(cand_id, 0))
				if (
					str(it.get("kind", "")) == "pill"
					and str(it.get("template", "")) == rid
					and not bool(it.get("reserved", false))
					and avail_c > 0
				):
					var iq: int = int(it.get("quality", 0))
					if iq > best_q:
						best_q = iq
						matched = it
		if matched.is_empty():
			return {}
		item_id = str(matched.get("id", item_id))
		rid = str(matched.get("template", rid))
		quality = clampi(int(matched.get("quality", quality)), 0, 3)
		pill_name = str(matched.get("name", ""))
		if item_id != "":
			claimed_qty_by_item[item_id] = int(claimed_qty_by_item.get(item_id, 0)) + 1
	var cb: Dictionary = combat_belt_recipe_spec(gd, rid)
	if cb.is_empty():
		return {}
	var rdef: Dictionary = gd.recipe(rid)
	if pill_name == "":
		pill_name = str(rdef.get("name", rid))
	var trigger_k: String = str(cb.get("trigger", "")).strip_edges().to_lower()
	var threshold: float = float(cb.get("threshold", 0.0))
	var eff_kind: String = str(cb.get("effect", "")).strip_edges().to_lower()
	var base_val: float = float(cb.get("value", 0.0))
	var pill_eff_pct: float = sheet.total("pill_effect_pct") if sheet != null else 0.0
	var scale: float = (1.0 + 0.15 * float(quality)) * maxf(0.5, 1.0 + pill_eff_pct / 100.0)
	var eff_val: float = base_val * scale
	if eff_kind == "cleanse_debuffs":
		eff_val = float(maxi(1, roundi(eff_val)))
	var conds: Array = []
	match trigger_k:
		"hp_below":
			conds.append({"read": "own.hp_share", "op": "<=", "value": threshold})
		"qi_below":
			conds.append({"read": "own.qi_share", "op": "<=", "value": threshold})
		"debuffs_gte":
			conds.append({"read": "own.cleansable", "op": ">=", "value": threshold})
		_:
			return {}
	if multi_slot:
		# Shared per-fighter belt cooldown prevents stacked pills from burst-burning on the same pulse.
		conds.append({"read": "tag.belt_pill_cd", "op": "==", "value": 0})
	if slot_idx > 0 and eff_kind == "soul_shield_pct":
		# Extra soul-shield pills wait until the prior body/soul barrier has worn down.
		conds.append({"read": "own.body_shield_share", "op": "<=", "value": 0.05})
	var do_actions: Array = []
	if slot_idx == 0 and eff_kind != "soul_shield_pct":
		do_actions.append({"burn_pill": {"belt_effect": eff_kind, "value": eff_val}})
	else:
		# Extra Combat Belt slots (`free_slots.pill` via Nine Furnaces / Pill Belt / Thrown Pill) — and all
		# `soul_shield_pct` slots for slot 0..N parity (Council P1 #10) — compile directly to native inline verbs
		# so C++'s single `s.belt_pill_used` flag never blocks slots 2..N and Soul Shield protection is identical
		# across every belt slot with zero C++ rebuilds (FP-14 / FP-53).
		match eff_kind:
			"heal_hp_pct":
				do_actions.append({"heal": {"share": eff_val}})
			"gain_qi_pct":
				do_actions.append({"gain_qi": {"share": eff_val}})
			"cleanse_debuffs":
				do_actions.append({"cleanse": {"n": eff_val}})
				do_actions.append({"cleanse": {"curses": 1}})
			"soul_shield_pct":
				do_actions.append({"shield": {"body": eff_val}})
				do_actions.append(
					{
						"mod":
						{
							"for": 8.0,
							"body_stops_soul": minf(0.30, eff_val),
							"soul_res": roundf(eff_val * 100.0),
						}
					}
				)
			_:
				return {}
	if multi_slot:
		do_actions.append({"ground_tag": {"tag": "belt_pill_cd", "for": 3.0}})
	var inline_eff := {
		"id": eff_id if eff_id != "" else ("combat_belt:" + rid),
		"on": "pulse",
		"limit": {"per_fight": 1},
		"if": conds,
		"do": do_actions,
	}
	return {
		"ok": true,
		"item_id": item_id,
		"recipe_id": rid,
		"name": pill_name,
		"quality": quality,
		"dan_doc": int(cb.get("dan_doc", 0)),
		"trigger": trigger_k,
		"threshold": threshold,
		"effect_kind": eff_kind,
		"value": eff_val,
		"effect": inline_eff,
	}


## Compiles up to [param max_slots] (`1 + free_slots.pill`) armed Combat Belt Pills from [param fight_prep]
## into inline combat Effects (FP-14 / FP-53). Accepts `combat_belt_pills` (Array) or legacy `combat_belt_pill` (Dict).
static func compile_combat_belt_pills(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, fight_prep: Dictionary, max_slots: int = 1
) -> Array:
	var out: Array = []
	if c == null or gd == null or fight_prep.is_empty() or max_slots <= 0:
		return out
	if bool(fight_prep.get("for_ranking", false)) or bool(fight_prep.get("exclude_consumables", false)):
		return out
	if str(fight_prep.get("situation", "foreseen")).strip_edges().to_lower() == "blind":
		return out
	var raw_list: Array = []
	var raw_multi: Variant = fight_prep.get("combat_belt_pills", null)
	if raw_multi is Array and not (raw_multi as Array).is_empty():
		for entry in raw_multi as Array:
			if entry is Dictionary and not (entry as Dictionary).is_empty():
				raw_list.append(entry)
	else:
		var raw_bp: Variant = fight_prep.get("combat_belt_pill", null)
		if raw_bp is Dictionary and not (raw_bp as Dictionary).is_empty():
			raw_list.append(raw_bp)
			# If the fighter has extra `free_slots.pill` slots and holds spare units of the armed pill, allow
			# extra belt triggers up to `max_slots` (capped by owned inventory stock).
			if max_slots > 1 and db != null:
				for _extra in range(1, max_slots):
					raw_list.append(raw_bp)
	if raw_list.is_empty():
		return out
	var is_multi_slot: bool = max_slots > 1 and raw_list.size() > 1
	var claimed_qty: Dictionary = {}
	var seen_rids: Dictionary = {}
	for bp_v in raw_list:
		if out.size() >= max_slots:
			break
		var bp: Dictionary = bp_v as Dictionary
		var peek_rid: String = str(bp.get("recipe_id", bp.get("template", ""))).strip_edges()
		if peek_rid == "" and db != null and str(bp.get("item_id", "")) != "":
			peek_rid = str(db.peek_record("items", str(bp.get("item_id", ""))).get("template", ""))
		var occ: int = int(seen_rids.get(peek_rid, 0)) + 1
		var eid: String = ("combat_belt:" + peek_rid) if occ == 1 else ("combat_belt:%s#%d" % [peek_rid, occ])
		var compiled: Dictionary = _compile_single_belt_pill_entry(
			c, gd, db, sheet, bp, out.size(), eid, claimed_qty, is_multi_slot
		)
		if bool(compiled.get("ok", false)):
			var actual_rid: String = str(compiled.get("recipe_id", peek_rid))
			seen_rids[actual_rid] = int(seen_rids.get(actual_rid, 0)) + 1
			var actual_occ: int = int(seen_rids[actual_rid])
			if actual_rid != peek_rid:
				(compiled["effect"] as Dictionary)["id"] = (
					("combat_belt:" + actual_rid) if actual_occ == 1 else ("combat_belt:%s#%d" % [actual_rid, actual_occ])
				)
			out.append(compiled)
	return out


## Compiles the armed 1-slot Combat Belt Pill from [param fight_prep] into an inline combat Effect (MP-30).
## Skipped in Blind encounters, Power Rankings (`for_ranking`), or when `exclude_consumables` is set.
static func compile_combat_belt_pill(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, fight_prep: Dictionary
) -> Dictionary:
	var compiled: Array = compile_combat_belt_pills(c, gd, db, sheet, fight_prep, 1)
	return compiled[0] as Dictionary if not compiled.is_empty() else {}


## 0.6 SYS-A07: NPC Combat Pill Belt auto-preload (2 realm-appropriate default pills when carrying pill-smoke,
## Alchemist's Heart, or dan_dao >= 5 with a pill-consuming trigger and no manual belt pill).
static func _apply_npc_pill_belt(
	c: Character, d: Dictionary, held: Array, tech_effects: Array, fight_prep: Dictionary, r: int
) -> void:
	var prep_pill: Variant = fight_prep.get("pill", null)
	if prep_pill is Dictionary and not (prep_pill as Dictionary).is_empty():
		d["pill"] = (prep_pill as Dictionary).duplicate(true)
		return
	if d.has("pill") or c == null or c.is_player:
		return
	var has_pill_smoke := false
	var has_pill_trigger := false
	for raw_a in Array(d.get("arts", [])):
		if not (raw_a is Dictionary):
			continue
		var ad: Dictionary = raw_a as Dictionary
		var aid: String = str(ad.get("lib", ad.get("id", "")))
		if aid == "pill-smoke":
			has_pill_smoke = true
			has_pill_trigger = true
			break
		if "pill" in Array(ad.get("tags", [])):
			has_pill_trigger = true
	var has_alchemist_heart := false
	for ef in held + tech_effects:
		if str(ef).split(" (")[0] == "Alchemist's Heart":
			has_alchemist_heart = true
			break
	if not has_pill_smoke and not has_alchemist_heart and not (c.skill_level("dan_dao") >= 5 and has_pill_trigger):
		return
	var pill_el: String = ""
	var best_p: float = -1.0
	var pur: Dictionary = d.get("purity", {}) if d.get("purity") is Dictionary else {}
	var pkeys: Array = pur.keys()
	pkeys.sort()
	for pk in pkeys:
		var pv: float = float(pur[pk])
		if pv > best_p:
			best_p = pv
			pill_el = str(pk)
	d["pill"] = {
		"element": pill_el,
		"grade": clampi(r + 1, 1, 5),
		"count": 2,
		"fail": 0.0,
	}


static func _append_way_arts_into(
	way_arts: Array, lib_arts: Dictionary, slots: int, arts: Array, art_seen: Dictionary, fs_state: Dictionary = {}
) -> void:
	var ord_count: int = _count_ordinary_arts(arts)
	for waid_v in way_arts:
		var waid: String = str(waid_v)
		if not lib_arts.has(waid) or art_seen.has(waid):
			continue
		if ord_count < slots:
			art_seen[waid] = true
			arts.append({"lib": waid})
			ord_count += 1
		else:
			var ov_w: Dictionary = {"lib": waid}
			if _try_overflow_art(ov_w, lib_arts[waid] as Dictionary, false, fs_state):
				art_seen[waid] = true
				arts.append(ov_w)


static func _compute_own_l2(lines: Array, items: Array, lib_items: Dictionary) -> float:
	var own_l2: float = 0.0
	for ln in lines:
		if str(ln.key) == "damage_more":
			var ln_sc: Variant = ln.get("scope", null)
			if ln_sc == null or (ln_sc is Array and (ln_sc as Array).is_empty()):
				own_l2 += float(ln.value)
	for named in items:
		for mline in lib_items[named].get("modifiers", []):
			if str(mline.key) == "damage_more" and Array(mline.get("scope", [])).is_empty():
				own_l2 += float(mline.value)
	return own_l2


## The build file [method compile] resolves for [param c] (see the class description). [param report] gets the
static func character_build_file(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, report: Array = [], fight_prep: Dictionary = {}, tree_override: DaoDoTree = null
) -> Dictionary:
	var lib: Dictionary = gd.file(LIBRARY_FILE)
	var typical: Array = lib.get("typical", [])
	var r: int = clampi(c.realm_index, 0, typical.size() - 1)
	if r != c.realm_index:
		report.append(
			"realm %d: the fight engine has realms 0-%d; compiled at %d" % [c.realm_index, typical.size() - 1, r]
		)
	var base: Dictionary = typical[r] as Dictionary
	if c.is_beast:
		return _beast_build_file(c, gd, db, base, r)
	var control: Dictionary = (
		sheet.cached_control() as Dictionary
		if (sheet != null and sheet.has_valid_cached_control(c))
		else CombatPower.controlled(c, gd, db, sheet)
	)
	var art_for_ranking: bool = bool(fight_prep.get("for_ranking", false))
	var art_nums: Array = (
		CombatPower.artifact_numbers(c, gd, db, sheet, control, art_for_ranking)
		if not (control.used as Array).is_empty()
		else []
	)
	var pools: Dictionary = pool_sizes(c, gd, sheet, r)
	var layers: Array = Array(base.layers).duplicate()
	layers[0] = 0.0  # L1 is the Character's own attack_pct (its sheet lines), no typical stand-in (user, 2026-11-14)
	layers[2] = gear_layer(c, gd, db, sheet, art_nums)
	var items_tbl_v: Variant = fight_prep.get("items_tbl", null)
	var items_tbl: Dictionary = items_tbl_v as Dictionary if (items_tbl_v is Dictionary and not (items_tbl_v as Dictionary).is_empty()) else (db.table_view("items") if db != null else {})
	var gear: Dictionary = gear_defence(c, gd, db, sheet, float(pools.n_body) * sheet.mult("khi_huyet_pct"), base.ward, art_nums, items_tbl)
	var stage_m: float = Ladder.stage_mult(gd, c.stage)
	var n_body_v: float = float(pools.n_body)
	var npc_way_mult: float = DaoWay.npc_power_mult(c, gd)
	if npc_way_mult != 1.0:
		var m_way: float = sqrt(maxf(0.01, npc_way_mult))
		stage_m *= m_way
		n_body_v *= m_way
	var d := {
		"name": c.name if c.name != "" else c.id,
		"realm": r,
		"layers": layers,
		"n_body": n_body_v,
		"n_qi": pools.n_qi,
		"ward": gear.ward,
		"stage_mult": stage_m
	}
	if not gear.body.is_empty():
		d["body"] = gear.body
	var ck: Dictionary = _combat_keys_for(gd)
	var combat_keys: Array = ck.keys
	var combat_keys_set: Dictionary = ck.set
	var cm: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {})
	# the sheet's combat keys from every source but worn pieces (their lines come below, with their scopes)
	var lines: Array = []
	for key in combat_keys:
		var v: float = sheet.total_except_kind(str(key), StatSheet.KIND_ITEM)
		if v != 0.0:
			_append_mod_line(lines, str(key), v)
	# the sheet's scoped lines (the Đạo Đồ's, ADR-0004 decision 4) aggregated by (stat, scope) in deterministic order
	if sheet.is_combat_mode():
		for m in sheet.scoped_lines():
			var st: String = str(m.stat)
			if combat_keys_set.has(st):
				_append_mod_line(lines, st, float(m.value), Array(m.scope))
	else:
		var scoped_raw: Array = sheet.scoped_lines()
		if not scoped_raw.is_empty():
			var s_sums: Dictionary = {}
			var s_meta: Dictionary = {}
			for m in scoped_raw:
				var st: String = str(m.stat)
				if combat_keys_set.has(st) and str(m.kind) != StatSheet.KIND_ITEM:
					var sc: Array = Array(m.scope)
					var sk: String = StatSheet.scope_key(st, sc)
					var u: float = sheet.units_for(st)
					var q: int = int(roundf(float(m.value) * u))
					if s_sums.has(sk):
						s_sums[sk] = int(s_sums[sk]) + q
					else:
						s_sums[sk] = q
						s_meta[sk] = [st, sc]
			if not s_sums.is_empty():
				var skeys: Array = s_sums.keys()
				skeys.sort()
				for sk in skeys:
					var q_tot: int = int(s_sums[sk])
					if q_tot == 0:
						continue
					var meta: Array = s_meta[sk]
					var st_k: String = meta[0]
					_append_mod_line(lines, st_k, float(q_tot) / sheet.units_for(st_k), meta[1] as Array)
	var items: Array = []
	var arts: Array = []
	var art_seen: Dictionary = {}
	var wards: Array = []
	var tech_layers := {}
	var tech_effects: Array = []
	var meters := {}
	var lib_tech_effects: Dictionary = lib.get("tech_effects", {})
	var bonus_slots: int = int(roundf(sheet.total("bonus_slots")))
	if bonus_slots != 0:
		d["bonus_slots"] = bonus_slots
	var slots: int = maxi(1, int(lib.constants.slots_by_realm[r]) + bonus_slots)
	var max_companions: int = -1
	if c.has_capability(17):
		max_companions = int(gd.capability(17).get("params", {}).get("max_combat_companions", 1))
		d["max_companions"] = max_companions
	var held: Array
	if sheet != null and bool(fight_prep.get("sheet_held_ready", false)) and c.dao_do_masteries.is_empty() and c.way_nodes_open.is_empty():
		held = sheet.held_effects_list()
	elif c.tree_nodes.is_empty() and c.way_nodes_open.is_empty() and c.dao_do_masteries.is_empty():
		held = []
	else:
		var tree: DaoDoTree = tree_override if tree_override != null else DaoDoTree.load_map(gd)
		held = _merge_held_effects_list(
			tree.held_effects(c) if not c.tree_nodes.is_empty() else [],
			DaoWay.held_effects(c, gd) if not c.way_nodes_open.is_empty() else [],
			DaoDoMastery.held_effects(c, gd) if not c.dao_do_masteries.is_empty() else []
		)
	var tech_art_candidates: Array = []
	for key in CongPhap.slotted(c):
		var e: Dictionary = c.techniques.get(str(key), {}) if str(key) != "" else {}
		if e.is_empty() or not CongPhap.usable(c, e.def, e):  # rule 8 + 0.6 adapted_copy bypass
			continue
		var tid: String = str(e.def.get("tech_id", str(key)))
		var layer: int = int(e.layer)
		var is_adapted: bool = CongPhap.is_adapted_bypass(c, e.def, e)
		tech_layers[tid] = layer
		var passives: Variant = e.def.get("passives")  # null on generated techniques and older copies
		if passives is Array:
			for pl in passives:
				var pl_copy: Dictionary = (pl as Dictionary).duplicate(true)
				if is_adapted and pl_copy.has("value"):
					pl_copy["value"] = float(pl_copy["value"]) * 0.90
				lines.append(pl_copy)
		for ab in e.def.get("abilities", []):
			var aid: String = str(ab.get("ability_id", ""))
			if layer >= int(ab.get("unlock_layer", 1)) and lib.arts.has(aid):
				tech_art_candidates.append({"aid": aid, "adapted": is_adapted})
		var te_list: Variant = e.def.get("effects")
		if not (te_list is Array) or (te_list as Array).is_empty():
			te_list = lib_tech_effects.get(tid, [])
		for ef in te_list:
			if ef is Dictionary and layer < int(ef.get("unlock_layer", 1)):
				continue
			var ename: String = str(ef.get("name", "")) if ef is Dictionary else str(ef)
			if ename == "":
				continue
			if not tech_effects.has(ename):
				tech_effects.append(ename)
			if ename.split(" (")[0] == "Playing Past the Break" and not meters.has("playing_past_the_break"):
				var th: float = sheet.effective("than_hon", c)
				var kv: float = sheet.effective("khi_van", c)
				meters["playing_past_the_break"] = {
					"start": clampf(float(c.fight_meters.get("playing_past_the_break", 0.0)), 0.0, 1.0),
					"p": clampf((th + kv) / 400.0, 0.0, 1.0)
				}
	var fs_state: Dictionary = _compute_free_slot_state(gd, sheet, held, tech_effects, db, control.used as Array, lib, items_tbl)
	var ord_tech: int = 0
	for cand_v in tech_art_candidates:
		var cand: Dictionary = cand_v as Dictionary
		var aid: String = str(cand.aid)
		if art_seen.has(aid):
			continue
		var ab_entry: Dictionary = {"lib": aid}
		if bool(cand.adapted):
			ab_entry["adapted_copy"] = true
		if ord_tech < slots:
			art_seen[aid] = true
			arts.append(ab_entry)
			ord_tech += 1
		elif _try_overflow_art(ab_entry, lib.arts[aid] as Dictionary, false, fs_state):
			art_seen[aid] = true
			arts.append(ab_entry)
	var to_engine_items: Dictionary = cm.get("scope_element", {})
	_compile_controlled_items_into(
		db, lib, control.used as Array, combat_keys_set, slots, lines, items, arts, art_seen, wards, report, true,
		to_engine_items, fs_state, items_tbl
	)
	# Rare Way arts (`dao.md` Rule 3 & Edge Cases): fill open slots in deterministic sorted order, plus matching free_slots.
	if not c.way_nodes_open.is_empty():
		_append_way_arts_into(DaoWay.held_arts(c, gd), lib.arts, slots, arts, art_seen, fs_state)
	d["items"] = items
	d["modifiers"] = lines
	if not tech_layers.is_empty():
		d["tech_layers"] = tech_layers
	if not tech_effects.is_empty():
		d["tech_effects"] = tech_effects
	if not meters.is_empty():
		d["meters"] = meters
	# L2 (art "more", Combat Formulas B): the typical +40 stands in for sources few Characters have yet (Way art
	# nodes); the Character's own unscoped damage_more replaces that much of it, so L2 = max(typical, own) and nothing
	# counts twice (2026-11-14, the L1 principle)
	d.layers[1] = maxf(0.0, float(d.layers[1]) - _compute_own_l2(lines, items, lib.items))
	if not wards.is_empty():
		d["wards"] = wards
	var had_own_arts: bool = not arts.is_empty()
	d["arts"] = arts
	var purity := {}
	var to_engine: Dictionary = cm.get("scope_element", {})
	# owned elements and variants, and any element or variant roads raised without owning it (linh-can.md rule 8a: that
	# purity powers its stacks too; AC-KMD-97, AC-LC-53)
	for el in Array(c.linh_can.elements.keys()) + Array(c.linh_can.variants.keys()) + Array(c.linh_can.road.keys()):
		if to_engine.has(str(el)) and c.linh_can.purity(str(el)) > 0.0:
			purity[to_engine[str(el)]] = c.linh_can.purity(str(el))
	d["purity"] = purity
	# the Đạo Đồ's, Cluster Masteries', and The Way's held Effects (ADR-0004 decision 3, ADR-0016 decision 5): their records
	# run in the single C++17 fight core through d["tree_effects"], their plain lines are already on the sheet.
	d["counts"] = tree_counts(c, gd, db, control, items_tbl)
	if not held.is_empty():
		d["tree_effects"] = held
		d["tree_lines_on_sheet"] = true
	var inline_effects: Array = []
	if c.has_capability(16):
		var c16: Dictionary = gd.capability(16).get("params", {})
		var dmg_pen: float = float(c16.get("closes_non_comp_dmg_more", -0.15))
		var cost_pen: float = float(c16.get("closes_art_cost_pct", 15.0))
		inline_effects.append({
			"id": "cap:16:closes", "on": "always",
			"do": [{"mod": {"dmg_more": dmg_pen, "kind": "art"}}, {"mod": {"dmg_more": dmg_pen, "kind": "basic"}}, {"mod": {"cost_red": -cost_pen / 100.0}}],
		})
	var cc: Dictionary = compile_companions(c, gd, db, sheet, fight_prep)
	if not (cc.get("companions", []) as Array).is_empty():
		d["companions"] = cc.companions
	inline_effects.append_array(cc.get("effects", []))
	# M1 Talismans (story-004): strip all finite talismans, Fight-Start Prep, and Phù Bảo for Power Rankings.
	var for_ranking: bool = (
		bool(fight_prep.get("for_ranking", false)) or bool(fight_prep.get("exclude_consumables", false))
	)
	if for_ranking and max_companions >= 0 and d.has("companions"):
		var comps_rank: Array = d["companions"] as Array
		if comps_rank.size() > max_companions:
			d["companions"] = comps_rank.slice(0, max_companions)
	if not for_ranking:
		_compile_talismans_and_prep(c, gd, db, sheet, d, slots, inline_effects, fight_prep)
		var belt_cap: int = 1 + int((fs_state.get("totals", {}) as Dictionary).get("pill", 0))
		for bp_rec in compile_combat_belt_pills(c, gd, db, sheet, fight_prep, belt_cap):
			if (
				bp_rec is Dictionary
				and bool((bp_rec as Dictionary).get("ok", false))
				and (bp_rec as Dictionary).get("effect") is Dictionary
			):
				inline_effects.append((bp_rec as Dictionary).effect)
	_apply_typical_kit_fallback(d, had_own_arts, base.arts, slots, report)
	if not inline_effects.is_empty():
		d["effects"] = inline_effects
	var tl: Dictionary = _character_tags_and_life(c, sheet)
	if not (tl.tags as Array).is_empty():
		d["tags"] = tl.tags
	d["life"] = tl.life
	_compile_track_c_hooks(c, gd, sheet, d, held, tech_effects, lib, fight_prep, for_ranking)
	_apply_sheet_convert_tags(d, sheet, lib, to_engine)
	_apply_npc_pill_belt(c, d, held, tech_effects, fight_prep, r)
	_apply_character_art_guards_and_order(c, gd, d, lib)
	return d


## Validates a regular-art user guard specification (`Array` of `{read, op, value}` dicts, max
## [constant MAX_USER_ART_GUARDS] = 2) through [EffectCompiler.compile_conds]. Accepts `"fight.time"`
## as an alias for `"time"` so curated [FormationBoard.REGULAR_ART_GUARDS] presets compile identically
## across GDScript and C++ FightCore while preserving the stored UI key.
## Returns `{ok, code, reason, compiled_spec, stored_spec}`.
static func validate_art_guard_spec(
	gd: GameData, guard_spec: Variant, counters: Dictionary = {}
) -> Dictionary:
	if guard_spec == null:
		return {"ok": true, "code": "", "reason": "", "compiled_spec": [], "stored_spec": []}
	if not (guard_spec is Array):
		return {
			"ok": false,
			"code": "invalid_guard_spec",
			"reason": "Guard specification must be a list of conditions.",
			"compiled_spec": [],
			"stored_spec": [],
		}
	var raw_arr: Array = guard_spec as Array
	if raw_arr.is_empty():
		return {"ok": true, "code": "", "reason": "", "compiled_spec": [], "stored_spec": []}
	if raw_arr.size() > MAX_USER_ART_GUARDS:
		return {
			"ok": false,
			"code": "too_many_guards",
			"reason": "At most %d guard conditions may be set per art." % MAX_USER_ART_GUARDS,
			"compiled_spec": [],
			"stored_spec": [],
		}
	var compiled_spec: Array = []
	var stored_spec: Array = []
	for raw_cond in raw_arr:
		if not (raw_cond is Dictionary):
			return {
				"ok": false,
				"code": "invalid_guard_spec",
				"reason": "Each guard condition must be a Dictionary.",
				"compiled_spec": [],
				"stored_spec": [],
			}
		var cd: Dictionary = raw_cond as Dictionary
		var rk_raw: String = str(cd.get("read", "")).strip_edges()
		var op_s: String = str(cd.get("op", "")).strip_edges()
		var val_v: Variant = cd.get("value", null)
		if rk_raw == "" or op_s == "" or not (val_v is int or val_v is float):
			return {
				"ok": false,
				"code": "invalid_guard_spec",
				"reason": "Guard condition requires read, op, and numeric value.",
				"compiled_spec": [],
				"stored_spec": [],
			}
		var rk_norm: String = "time" if rk_raw == "fight.time" else rk_raw
		var val_f: float = float(val_v)
		compiled_spec.append({"read": rk_norm, "op": op_s, "value": val_f})
		stored_spec.append({"read": rk_raw, "op": op_s, "value": val_f})
	if gd != null:
		var k: CombatConstants = CombatConstants.from_game_data(gd)
		var ec := EffectCompiler.new(k)
		var compiled: Array[EffectDef.CondDef] = ec.compile_conds(compiled_spec, "art_guard", counters)
		if not ec.errors.is_empty() or compiled.size() != compiled_spec.size():
			return {
				"ok": false,
				"code": "invalid_guard_spec",
				"reason": "; ".join(ec.errors) if not ec.errors.is_empty() else "Guard condition failed to compile.",
				"compiled_spec": [],
				"stored_spec": [],
			}
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"compiled_spec": compiled_spec,
		"stored_spec": stored_spec,
	}


static func _is_regular_plain_art_entry(ad: Dictionary) -> bool:
	return (
		not bool(ad.get("is_talisman", false))
		and not bool(ad.get("talisman_free_slot", false))
		and str(ad.get("free_slot_kind", "")) == ""
	)


static func _art_entry_id(ad: Dictionary, lib_arts: Dictionary) -> String:
	var explicit_id: String = str(ad.get("id", "")).strip_edges()
	if explicit_id != "":
		return explicit_id
	if ad.has("lib"):
		var lid: String = str(ad["lib"]).strip_edges()
		var base_v: Variant = lib_arts.get(lid, null)
		if base_v is Dictionary:
			var bid: String = str((base_v as Dictionary).get("id", "")).strip_edges()
			if bid != "":
				return bid
		return lid
	return ""


## Shared compilation pass applying validated `art_guards` (appending to mandatory/library guards and
## setting `has_user_guard = true`) and stable `plain_order` reordering to regular arts on build dict [param d].
## Empty/default guards & order leave [param d] completely untouched so default replays stay byte-identical.
static func apply_art_guards_and_plain_order_to_build(
	d: Dictionary, art_guards: Dictionary, plain_order: Array, gd: GameData, lib_arts: Dictionary = {}
) -> void:
	if not (d.get("arts") is Array) or (d["arts"] as Array).is_empty():
		return
	if art_guards.is_empty() and plain_order.is_empty():
		return
	var arts_arr: Array = (d["arts"] as Array).duplicate()
	var changed := false
	if not art_guards.is_empty():
		var counters_map: Dictionary = {}
		for raw_c in Array(d.get("counters", [])):
			if raw_c is Dictionary and str((raw_c as Dictionary).get("id", "")) != "":
				counters_map[str((raw_c as Dictionary)["id"])] = raw_c
		for i in arts_arr.size():
			if not (arts_arr[i] is Dictionary):
				continue
			var ad: Dictionary = arts_arr[i] as Dictionary
			if not _is_regular_plain_art_entry(ad):
				continue
			var aid: String = _art_entry_id(ad, lib_arts)
			if aid == "" or not art_guards.has(aid):
				continue
			var chk: Dictionary = validate_art_guard_spec(gd, art_guards[aid], counters_map)
			var compiled_spec: Array = Array(chk.get("compiled_spec", []))
			if not bool(chk.get("ok", false)) or compiled_spec.is_empty():
				continue
			var ad_copy: Dictionary = ad.duplicate(true)
			var merged_guards: Array = []
			if ad_copy.has("guards") and ad_copy["guards"] is Array:
				merged_guards.append_array((ad_copy["guards"] as Array).duplicate(true))
			elif ad_copy.has("lib"):
				var base_v: Variant = lib_arts.get(str(ad_copy["lib"]), null)
				if base_v is Dictionary and (base_v as Dictionary).get("guards", null) is Array:
					merged_guards.append_array(((base_v as Dictionary)["guards"] as Array).duplicate(true))
			merged_guards.append_array(compiled_spec.duplicate(true))
			ad_copy["guards"] = merged_guards
			ad_copy["has_user_guard"] = true
			arts_arr[i] = ad_copy
			changed = true
	if not plain_order.is_empty():
		var order_rank: Dictionary = {}
		var next_rank: int = 0
		for raw_oid in plain_order:
			var oid: String = str(raw_oid).strip_edges()
			if oid != "" and not order_rank.has(oid):
				order_rank[oid] = next_rank
				next_rank += 1
		if not order_rank.is_empty():
			const _UNLISTED_RANK := 1000000000
			var reg_slots: Array[int] = []
			var reg_items: Array = []
			var matched_any := false
			for i in arts_arr.size():
				if not (arts_arr[i] is Dictionary):
					continue
				var ad: Dictionary = arts_arr[i] as Dictionary
				if not _is_regular_plain_art_entry(ad):
					continue
				var aid: String = _art_entry_id(ad, lib_arts)
				var rk: int = int(order_rank.get(aid, _UNLISTED_RANK))
				if rk < _UNLISTED_RANK:
					matched_any = true
				reg_slots.append(i)
				reg_items.append({"art": arts_arr[i], "rank": rk, "orig_idx": i})
			if matched_any and reg_items.size() > 1:
				reg_items.sort_custom(
					func(a: Dictionary, b: Dictionary) -> bool:
						var ra: int = int(a.rank)
						var rb: int = int(b.rank)
						if ra != rb:
							return ra < rb
						return int(a.orig_idx) < int(b.orig_idx)
				)
				for k in reg_slots.size():
					arts_arr[reg_slots[k]] = (reg_items[k] as Dictionary)["art"]
				changed = true
	if changed:
		d["arts"] = arts_arr


static func _apply_character_art_guards_and_order(
	c: Character, gd: GameData, d: Dictionary, lib: Dictionary
) -> void:
	if c == null or not (c.interaction_flags is Dictionary) or c.interaction_flags.is_empty():
		return
	var raw_guards: Variant = c.interaction_flags.get("art_guards", null)
	var raw_order: Variant = c.interaction_flags.get("plain_order", null)
	var ag: Dictionary = raw_guards as Dictionary if raw_guards is Dictionary else {}
	var po: Array = raw_order as Array if raw_order is Array else []
	if ag.is_empty() and po.is_empty():
		return
	apply_art_guards_and_plain_order_to_build(d, ag, po, gd, Dictionary(lib.get("arts", {})))


## Wires Track C Lane C1 hooks (R4 free_slots, R8 prep_choices, R9 carried_ground, R30 second_arts/stored_jade_art,
static func _compile_track_c_hooks(
	c: Character,
	gd: GameData,
	sheet: StatSheet,
	d: Dictionary,
	held: Array,
	tech_effects: Array,
	lib: Dictionary,
	fight_prep: Dictionary,
	for_ranking: bool
) -> void:
	# R4: non-talisman free_slots[kind] from StatSheet
	var fs_map: Dictionary = {}
	if sheet != null:
		for fkind in ["artifact_active", "escape", "pill", "feint", "palm"]:
			var fv: int = int(roundf(sheet.total("free_slots_" + fkind)))
			if fv > 0:
				fs_map[fkind] = fv
	if not fs_map.is_empty():
		d["free_slots"] = fs_map
	# R8: pre-fight preparation choices (situation-gated inside BuildFileCompiler).
	# Pure-arena bouts (tournaments, Head Trials) suppress Dao prep and skip persistent character preset fallback.
	var suppress_dao_prep: bool = (
		bool(fight_prep.get("exclude_dao_prep", false))
		or bool(fight_prep.get("pure_arena", false))
	)
	if suppress_dao_prep:
		d.erase("prep_choices")
	else:
		var raw_pc: Variant = fight_prep.get("prep_choices", null)
		if not (raw_pc is Dictionary) or (raw_pc as Dictionary).is_empty():
			raw_pc = c.get("prep_choice_presets")
		if raw_pc is Dictionary and not (raw_pc as Dictionary).is_empty():
			var pc_out: Dictionary = (raw_pc as Dictionary).duplicate(true)
			if not pc_out.has("_situation"):
				pc_out["_situation"] = str(fight_prep.get("situation", "foreseen"))
			d["prep_choices"] = pc_out
	# R9: carried_ground scaling by situation ([1.0, 0.7, 0.5] for foreseen/ambush/blind);
	# FP-15: The Sky Is Your Array grants full 1.0 carried strength in every encounter situation.
	var eff_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var has_carried_ground: bool = false
	var has_sky_array: bool = false
	for ef_name in held + tech_effects:
		var eshort: String = str(ef_name).split(" (")[0]
		if eshort == "The Sky Is Your Array":
			has_sky_array = true
		var ed: Variant = eff_lib.get(eshort, null)
		if ed is Dictionary and bool((ed as Dictionary).get("carried_ground", false)):
			has_carried_ground = true
	var carried_l4: float = float(fight_prep.get("carried_l4_pts", 0.0))
	if has_carried_ground or has_sky_array or carried_l4 > 0.0:
		var sit: String = str(fight_prep.get("situation", "foreseen"))
		var sit_idx: int = 0 if sit == "foreseen" else (1 if sit == "ambush" else 2)
		var eng_k: Dictionary = gd.file("combat_engine").get("K", {})
		var shares: Array = Array(eng_k.get("carried_ground_shares", [1.0, 0.7, 0.5]))
		var share: float = 1.0 if has_sky_array else float(shares[clampi(sit_idx, 0, shares.size() - 1)])
		if not (d.get("life") is Dictionary):
			d["life"] = {}
		(d["life"] as Dictionary)["carried_ground_share"] = share
		if carried_l4 > 0.0 and d.get("layers") is Array and (d["layers"] as Array).size() >= 4:
			(d["layers"] as Array)[3] = float((d["layers"] as Array)[3]) + carried_l4 * share
	# R30: Luân Hồi second loadout (`alt_arts`)
	var raw_alt: Variant = fight_prep.get("second_arts", null)
	if not (raw_alt is Array) or (raw_alt as Array).is_empty():
		raw_alt = c.get("second_arts")
	if raw_alt is Array and not (raw_alt as Array).is_empty():
		var lib_arts: Dictionary = lib.get("arts", {})
		var alt_out: Array = []
		for entry in raw_alt as Array:
			if entry is String or entry is StringName:
				var aid: String = str(entry)
				if lib_arts.has(aid):
					alt_out.append({"lib": aid})
			elif entry is Dictionary:
				alt_out.append((entry as Dictionary).duplicate(true))
		if not alt_out.is_empty():
			d["alt_arts"] = alt_out
	# R30: Ngọc Đạo stored_jade_art (1-use free-slot slip; stripped for rankings)
	if not for_ranking:
		var raw_jade: Variant = fight_prep.get("stored_jade_art", null)
		if (
			raw_jade == null
			or (raw_jade is String and (raw_jade as String) == "")
			or (raw_jade is Dictionary and (raw_jade as Dictionary).is_empty())
		):
			raw_jade = c.get("stored_jade_art")
		var lib_arts_j: Dictionary = lib.get("arts", {})
		if (raw_jade is String or raw_jade is StringName) and str(raw_jade) != "":
			var jid: String = str(raw_jade)
			if lib_arts_j.has(jid):
				var arts_j: Array = Array(d.get("arts", [])).duplicate()
				arts_j.append(
					{
						"lib": jid,
						"id": "jade:" + jid,
						"is_talisman": true,
						"talisman_stock": 1,
						"talisman_free_slot": true
					}
				)
				d["arts"] = arts_j
		elif raw_jade is Dictionary and not (raw_jade as Dictionary).is_empty():
			var jd: Dictionary = (raw_jade as Dictionary).duplicate(true)
			jd["is_talisman"] = true
			jd["talisman_stock"] = 1
			jd["talisman_free_slot"] = true
			var arts_j2: Array = Array(d.get("arts", [])).duplicate()
			arts_j2.append(jd)
			d["arts"] = arts_j2
	# R37: Si Đạo chosen_tag
	var raw_ctag: Variant = fight_prep.get("si_chosen_tag", null)
	if raw_ctag == null or str(raw_ctag) == "":
		raw_ctag = c.get("si_chosen_tag")
	if raw_ctag != null and str(raw_ctag) != "":
		d["chosen_tag"] = str(raw_ctag)


## Populates Lane B3b fighter tags (`creature`, `demonic`, `ghost`, `undead`) and extensible R13 `life` readables
static func _character_tags_and_life(c: Character, sheet: StatSheet) -> Dictionary:
	var tags: Array = []
	var seen: Dictionary = {}
	if c.is_beast:
		seen["creature"] = true
		tags.append("creature")
	if c.npc_traits is Dictionary and not c.npc_traits.is_empty():
		var raw_ids: Array = []
		for tv in c.npc_traits.values():
			if tv is String or tv is StringName:
				var s: String = str(tv)
				if s != "":
					raw_ids.append(s)
			elif tv is Array:
				for item in tv as Array:
					var s2: String = str(item)
					if s2 != "":
						raw_ids.append(s2)
		for tid_raw in raw_ids:
			var tl_s: String = str(tid_raw).to_lower()
			if (
				(tl_s in ["demonic_path", "demon_tainted", "demon_seeded", "demonic"] or tl_s.contains("demon"))
				and not seen.has("demonic")
			):
				seen["demonic"] = true
				tags.append("demonic")
			if (tl_s == "ghost" or tl_s.contains("ghost")) and not seen.has("ghost"):
				seen["ghost"] = true
				tags.append("ghost")
			if (tl_s == "undead" or tl_s.contains("undead") or tl_s.contains("corpse")) and not seen.has("undead"):
				seen["undead"] = true
				tags.append("undead")
	var dao_tam: float = sheet.effective("dao_tam", c) if sheet != null else float(c.base_stat("dao_tam"))
	var life := {"dao_tam": dao_tam, "dan_doc": float(c.dan_doc), "age_years": float(c.age)}
	# Sprint 3 (C9/D8): Bridge out-of-fight craft/life skill levels & sheet stats into opt-in life["skill.*"].
	for sid in ["dan_dao", "luyen_khi", "linh_thuc", "phu_luc", "tran_phap", "ngu_thu"]:
		var slv: int = c.skill_level(sid)
		if slv > 0:
			life["skill." + sid] = float(slv)
	if sheet != null:
		for st_key in [
			"travel_speed_pct",
			"pill_effect_pct",
			"herb_growth_pct",
			"alchemy_success",
			"refining_success",
			"dan_doc_resist_pct"
		]:
			var sv: float = sheet.total(st_key)
			if not is_zero_approx(sv):
				life["skill." + st_key] = sv
	return {"tags": tags, "life": life}


## Resolves standalone Spirit Beast power multiplier for [param realm_index] from `combat_rules.json:beast`:
## uses `power_mult_by_realm[clampi(realm_index, 0, arr.size() - 1)]` when `power_mult_by_realm` is a non-empty Array,
## else falls back to scalar `power_mult` (default [param fallback]).
static func beast_power_mult(gd: GameData, realm_index: int, fallback: float = 1.1) -> float:
	var beast_cfg: Variant = gd.combat().get("beast", {})
	if not (beast_cfg is Dictionary):
		return fallback
	var bdict: Dictionary = beast_cfg as Dictionary
	var arr_v: Variant = bdict.get("power_mult_by_realm", null)
	if arr_v is Array and not (arr_v as Array).is_empty():
		var arr: Array = arr_v as Array
		return float(arr[clampi(realm_index, 0, arr.size() - 1)])
	return float(bdict.get("power_mult", fallback))


## Author Ruling A1 Option A standalone Spirit Beast build file (`c.is_beast == true`; npc-builds.md Rule 11b,
static func _beast_build_file(c: Character, gd: GameData, db: WorldDB, base: Dictionary, r: int) -> Dictionary:
	var rec_v: Variant = db.table_view("people").get(c.id, {}) if (db != null and c.id != "") else {}
	var rec: Dictionary = rec_v as Dictionary if rec_v is Dictionary else {}
	var btags: Array = Array(rec["tags"]).duplicate() if (rec.has("tags") and rec["tags"] is Array) else []
	var cfg_b: Dictionary = (
		gd.file("creatures_linh_thu") if (gd.registry != null and gd.registry.has_file("creatures_linh_thu")) else {}
	)
	var fid: String = str(rec.get("family_id", ""))
	if fid == "" and not cfg_b.is_empty() and not btags.is_empty():
		fid = BeastKeeper.infer_family(cfg_b, btags)
	var fdef: Dictionary = cfg_b.get("beast_families", {}).get(fid, {}) if fid != "" else {}
	var eval_rec: Dictionary = {
		"family_id": fid,
		"tags": btags,
		"combat": rec.get("combat", {}) if rec.get("combat", null) is Dictionary else {},
		"root": rec.get("root", {}) if rec.get("root", null) is Dictionary else {},
		"linh_can": c.linh_can.to_dict(),
	}
	var primary_el: String = BeastKeeper.beast_primary_element(gd, eval_rec)
	var ce: Dictionary = gd.file("combat_engine")
	var cm: Dictionary = ce.get("CHARACTER_MODS", {})
	var to_engine: Dictionary = cm.get("scope_element", {})
	var elem_type: Dictionary = ce.get("ELEM_TYPE", {})
	var el: String = str(to_engine.get(primary_el, primary_el))
	if not CombatConstants.ELEMENT_SET.has(el):
		el = ""
	var art_el: String = "fire" if el == "light" else el
	var dtype: String = ""
	if el == "metal" or el == "earth":
		dtype = "phys"
	elif el != "" and elem_type.has(el):
		dtype = str(elem_type[el])
	elif not fdef.is_empty():
		dtype = str(fdef.get("default_dtype", "phys"))
	else:
		dtype = "phys"
	var art_kind: String = "phys" if dtype == "phys" else "elem"
	var power_mult: float = beast_power_mult(gd, c.realm_index, 1.1)
	var m_beast: float = sqrt(maxf(0.01, power_mult))
	var layers: Array = Array(base.layers).duplicate()
	var stage_mult: float = Ladder.stage_mult(gd, c.stage) * m_beast
	var n_body: float = float(base.n_body) * m_beast
	var n_qi: float = float(base.n_qi)
	var ward := {"ws_base": float((base.ward as Dictionary).get("ws_base", 0.0))}
	var purity := {}
	for pel in Array(c.linh_can.elements.keys()) + Array(c.linh_can.variants.keys()) + Array(c.linh_can.road.keys()):
		if to_engine.has(str(pel)) and c.linh_can.purity(str(pel)) > 0.0:
			purity[str(to_engine[str(pel)])] = c.linh_can.purity(str(pel))
	if purity.is_empty() and rec.has("root") and rec["root"] is Dictionary:
		var rlc := LinhCan.from_dict(rec["root"] as Dictionary)
		for pel in Array(rlc.elements.keys()) + Array(rlc.variants.keys()) + Array(rlc.road.keys()):
			if to_engine.has(str(pel)) and rlc.purity(str(pel)) > 0.0:
				purity[str(to_engine[str(pel)])] = rlc.purity(str(pel))
	var comp_id: String = "beast:" + (c.id if c.id != "" else (c.name if c.name != "" else "wild"))
	var art_tags: Array = [comp_id, "creature"]
	if fid != "":
		art_tags.append(fid)
	var base_arts: Array = Array(base.get("arts", []))
	var bs_cfg: Dictionary = (
		ce.get("BEAST_STANDALONE_STRIKES", {}) if ce.get("BEAST_STANDALONE_STRIKES") is Dictionary else {}
	)
	var bs_quick: Dictionary = bs_cfg.get("quick", {}) if bs_cfg.get("quick") is Dictionary else {}
	var bs_heavy: Dictionary = bs_cfg.get("heavy", {}) if bs_cfg.get("heavy") is Dictionary else {}
	var def_c_quick: float = float(bs_quick.get("c_art", 1.773))
	var def_c_heavy: float = float(bs_heavy.get("c_art", 2.655))
	var c_quick: float = (
		float((base_arts[0] as Dictionary).get("c_art", def_c_quick)) if base_arts.size() > 0 else def_c_quick
	)
	var c_heavy: float = (
		float((base_arts[1] as Dictionary).get("c_art", def_c_heavy)) if base_arts.size() > 1 else def_c_heavy
	)
	var arts: Array = [
		{
			"id": str(bs_quick.get("id", "beast_quick")),
			"c_art": c_quick,
			"cost_share": float(bs_quick.get("cost_share", 0.03)),
			"cooldown": float(bs_quick.get("cooldown", 2.0)),
			"element": art_el,
			"kind": art_kind,
			"tags": art_tags.duplicate(),
		},
		{
			"id": str(bs_heavy.get("id", "beast_heavy")),
			"c_art": c_heavy,
			"cost_share": float(bs_heavy.get("cost_share", 0.05)),
			"cooldown": float(bs_heavy.get("cooldown", 4.0)),
			"element": art_el,
			"kind": art_kind,
			"tags": art_tags.duplicate(),
		},
	]
	var inline_effects: Array = []
	if not fdef.is_empty():
		var hook_min_b: float = float(cfg_b.get("hook_min_threshold", 0.10))
		var inj_mult_cfg: float = float(cfg_b.get("injured_power_mult", 0.70))
		var injured_s: int = int(rec.get("injured_seasons", 0))
		var beast_hook_scale: float = 1.0 * (inj_mult_cfg if injured_s > 0 else 1.0)
		var el_map: Dictionary = cfg_b.get("element_stack_map", {}).get(el, {})
		var hooks_map: Dictionary = fdef.get("hooks", {})
		var hooks: Array = Array(hooks_map.get(primary_el, hooks_map.get("default", [])))
		for raw_h in hooks:
			if not (raw_h is Dictionary):
				continue
			var eff: Dictionary = _compile_beast_hook(
				raw_h as Dictionary, comp_id, beast_hook_scale, hook_min_b, el_map
			)
			if not eff.is_empty():
				inline_effects.append(eff)
	var tl_b: Dictionary = _character_tags_and_life(c, null)
	return {
		"name": c.name if c.name != "" else c.id,
		"realm": r,
		"layers": layers,
		"n_body": n_body,
		"n_qi": n_qi,
		"ward": ward,
		"arts": arts,
		"purity": purity,
		"effects": inline_effects,
		"stage_mult": stage_mult,
		"tags": tl_b.tags,
		"life": tl_b.life,
	}


## Precomputes all item-independent character state once for incremental single-item swap evaluation
static func build_swap_baseline(
	npc: Dictionary, gd: GameData, db: WorldDB, tree: DaoDoTree, opts: Dictionary = {}
) -> Dictionary:
	var c_base: Character = RatingNatalPatch.shallow_character_for_compile(npc)
	var pre_sheet: StatSheet = StatSheet.build_combat_pre_item(c_base, gd, db, tree)
	var lib: Dictionary = gd.file(LIBRARY_FILE)
	var typical: Array = lib.get("typical", [])
	var r: int = clampi(c_base.realm_index, 0, typical.size() - 1)
	var base_typical: Dictionary = typical[r] as Dictionary
	var stage_mult: float = Ladder.stage_mult(gd, c_base.stage)
	var name_str: String = c_base.name if c_base.name != "" else c_base.id
	var ck: Dictionary = _combat_keys_for(gd)
	var combat_keys: Array = ck.keys
	var combat_keys_set: Dictionary = ck.set
	var cm: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {})
	var has_sheet_from: bool = false
	var pre_held: Array = pre_sheet.held_effects_list()
	if not pre_held.is_empty():
		var eff_lib: Dictionary = gd.file("combat_effects").get("effects", {})
		for ename in pre_held:
			var ed: Dictionary = eff_lib.get(str(ename).split(" (")[0], {})
			if not Array(ed.get("sheet_from", [])).is_empty():
				has_sheet_from = true
				break
	var base_plain_lines: Array = []
	if not has_sheet_from:
		for key in combat_keys:
			var v: float = pre_sheet.total_except_kind(str(key), StatSheet.KIND_ITEM)
			if v != 0.0:
				_append_mod_line(base_plain_lines, str(key), v)
	var base_scoped_lines: Array = []
	for m in pre_sheet.scoped_lines():
		var st: String = str(m.stat)
		if combat_keys_set.has(st):
			_append_mod_line(base_scoped_lines, st, float(m.value), Array(m.scope))
	var tech_layers := {}
	var tech_effects: Array = []
	var tech_art_ids: Array = []
	var tech_art_seen: Dictionary = {}
	var tech_passives: Array = []
	var has_pptb_meter: bool = false
	var lib_tech_effects: Dictionary = lib.get("tech_effects", {})
	var tech_art_adapted: Dictionary = {}
	for key in CongPhap.slotted(c_base):
		var e: Dictionary = c_base.techniques.get(str(key), {}) if str(key) != "" else {}
		if e.is_empty() or not CongPhap.usable(c_base, e.def, e):
			continue
		var tid: String = str(e.def.get("tech_id", str(key)))
		var layer: int = int(e.layer)
		var is_adapted_b: bool = CongPhap.is_adapted_bypass(c_base, e.def, e)
		tech_layers[tid] = layer
		var passives: Variant = e.def.get("passives")
		if passives is Array:
			for pl in passives:
				var pl_b: Dictionary = (pl as Dictionary).duplicate(true)
				if is_adapted_b and pl_b.has("value"):
					pl_b["value"] = float(pl_b["value"]) * 0.90
				tech_passives.append(pl_b)
		for ab in e.def.get("abilities", []):
			var aid: String = str(ab.get("ability_id", ""))
			if layer >= int(ab.get("unlock_layer", 1)) and lib.arts.has(aid) and not tech_art_seen.has(aid):
				tech_art_seen[aid] = true
				tech_art_ids.append(aid)
				if is_adapted_b:
					tech_art_adapted[aid] = true
		var te_list: Variant = e.def.get("effects")
		if not (te_list is Array) or (te_list as Array).is_empty():
			te_list = lib_tech_effects.get(tid, [])
		for ef in te_list:
			if ef is Dictionary and layer < int(ef.get("unlock_layer", 1)):
				continue
			var ename: String = str(ef.get("name", "")) if ef is Dictionary else str(ef)
			if ename == "":
				continue
			if not tech_effects.has(ename):
				tech_effects.append(ename)
			if ename.split(" (")[0] == "Playing Past the Break":
				has_pptb_meter = true
	var purity := {}
	var to_engine: Dictionary = cm.get("scope_element", {})
	for el in (
		Array(c_base.linh_can.elements.keys())
		+ Array(c_base.linh_can.variants.keys())
		+ Array(c_base.linh_can.road.keys())
	):
		if to_engine.has(str(el)) and c_base.linh_can.purity(str(el)) > 0.0:
			purity[to_engine[str(el)]] = c_base.linh_can.purity(str(el))
	var build_held: Array = (
		pre_held
		if (tree != null and c_base.dao_do_masteries.is_empty() and c_base.way_nodes_open.is_empty())
		else _merge_held_effects_list(
			(tree if tree != null else DaoDoTree.load_map(gd)).held_effects(c_base) if not c_base.tree_nodes.is_empty() else [],
			DaoWay.held_effects(c_base, gd) if not c_base.way_nodes_open.is_empty() else [],
			DaoDoMastery.held_effects(c_base, gd) if not c_base.dao_do_masteries.is_empty() else []
		)
	)
	var way_art_ids_b: Array = DaoWay.held_arts(c_base, gd) if not c_base.way_nodes_open.is_empty() else []
	var npc_way_mult_b: float = DaoWay.npc_power_mult(c_base, gd)
	var npc_way_sqrt_b: float = sqrt(maxf(0.01, npc_way_mult_b)) if npc_way_mult_b != 1.0 else 1.0
	var cap16_effects: Array = []
	if c_base.has_capability(16):
		var c16: Dictionary = gd.capability(16).get("params", {})
		var dmg_pen: float = float(c16.get("closes_non_comp_dmg_more", -0.15))
		var cost_pen: float = float(c16.get("closes_art_cost_pct", 15.0))
		cap16_effects.append({
			"id": "cap:16:closes", "on": "always",
			"do": [{"mod": {"dmg_more": dmg_pen, "kind": "art"}}, {"mod": {"dmg_more": dmg_pen, "kind": "basic"}}, {"mod": {"cost_red": -cost_pen / 100.0}}],
		})
	var has_colonies: bool = not c_base.insect_colonies.is_empty()
	var base_companions: Array = []
	var base_comp_effects: Array = []
	if not has_colonies and not c_base.beasts.is_empty():
		var cc0: Dictionary = compile_companions(c_base, gd, db, pre_sheet, opts)
		base_companions = cc0.get("companions", []) as Array
		base_comp_effects = cc0.get("effects", []) as Array
	var active_diag: Dictionary = Diagrams.player_foreseen_preset(c_base) if c_base.is_player else c_base.diagram
	var has_diagram: bool = not active_diag.is_empty()
	var baseline := {
		"c_base": c_base,
		"gd": gd, "db": db, "items_tbl": db.table_view("items") if db != null else {}, "tree": tree,
		"opts": opts.duplicate(true),
		"r": r,
		"base_typical": base_typical,
		"stage_mult": stage_mult * npc_way_sqrt_b,
		"npc_way_sqrt": npc_way_sqrt_b,
		"way_art_ids": way_art_ids_b,
		"name_str": name_str,
		"lib": lib,
		"combat_keys": combat_keys,
		"combat_keys_set": combat_keys_set,
		"pre_sheet": pre_sheet,
		"has_sheet_from": has_sheet_from,
		"base_plain_lines": base_plain_lines,
		"base_scoped_lines": base_scoped_lines,
		"tech_layers": tech_layers,
		"tech_effects": tech_effects,
		"tech_art_ids": tech_art_ids,
		"tech_art_adapted": tech_art_adapted,
		"tech_passives": tech_passives,
		"scope_el": to_engine,
		"has_pptb_meter": has_pptb_meter,
		"purity": purity,
		"build_held": build_held,
		"cap16_effects": cap16_effects,
		"has_colonies": has_colonies,
		"base_companions": base_companions,
		"base_comp_effects": base_comp_effects,
		"has_diagram": has_diagram,
		"max_companions":
		int(gd.capability(17).get("params", {}).get("max_combat_companions", 1)) if c_base.has_capability(17) else -1,
	}
	baseline["build_a"] = _compile_swap_variant(baseline, c_base, opts)
	return baseline


## Builds a candidate item-swap build file directly from [param baseline] ([method build_swap_baseline]),
static func character_build_file_with_item_swap(
	baseline: Dictionary, item_id: String, target_slot: String, displaced_id: String, opts: Dictionary = {}
) -> Dictionary:
	var c_base: Character = baseline.c_base as Character
	var new_eq: Array = c_base.equipped.duplicate()
	var new_slots: Dictionary = c_base.equip_slots.duplicate()
	if displaced_id != "":
		new_eq.erase(displaced_id)
		new_slots.erase(displaced_id)
	if item_id != "" and not new_eq.has(item_id):
		new_eq.append(item_id)
	if item_id != "" and target_slot != "":
		new_slots[item_id] = target_slot
	var c_swap: Character = _shallow_clone_for_swap(c_base, new_eq, new_slots)
	var eff_opts: Dictionary = baseline.opts as Dictionary
	if not opts.is_empty():
		eff_opts = eff_opts.duplicate()
		for ok in opts:
			eff_opts[ok] = opts[ok]
	return _compile_swap_variant(baseline, c_swap, eff_opts)


static func _shallow_clone_for_swap(src: Character, new_eq: Array, new_slots: Dictionary) -> Character:
	var c := Character.new()
	c.id = src.id
	c.name = src.name
	c.is_player = src.is_player
	c.is_beast = src.is_beast
	c.realm_index = src.realm_index
	c.stage = src.stage
	c.level = src.level
	c.vitality = src.vitality
	c.age = src.age
	c.dan_doc = src.dan_doc
	c.npc_traits = src.npc_traits
	c.tam_ma = src.tam_ma
	c.thien_phu = src.thien_phu
	c.linh_can = src.linh_can
	c.techniques = src.techniques
	c.main_tech = src.main_tech
	c.second_tech = src.second_tech
	c.aux_tech = src.aux_tech
	c.tree_nodes = src.tree_nodes
	c.side_tree_ranks = src.side_tree_ranks
	c.dao_do_masteries = src.dao_do_masteries
	c.ways_unlocked = src.ways_unlocked
	c.way_nodes_open = src.way_nodes_open
	c.avatar_way_id = src.avatar_way_id
	c.prep_choice_presets = src.prep_choice_presets
	c.stored_jade_art = src.stored_jade_art
	c.si_chosen_tag = src.si_chosen_tag
	c.canonical_dao = src.canonical_dao
	c.dao_facet = src.dao_facet
	c.scripted_dao = src.scripted_dao
	c.capabilities = src.capabilities
	c.tie_rows = src.tie_rows
	c.tribulation_buffs = src.tribulation_buffs
	c.quest_boons = src.quest_boons
	c.interaction_buffs = src.interaction_buffs
	c.formations = src.formations
	c.natal_item_id = src.natal_item_id
	c.natal_seasons = src.natal_seasons
	c.natal_base_seasons = src.natal_base_seasons
	c.natal_anchor_season = src.natal_anchor_season
	c.natal_paused = src.natal_paused
	c.skills = src.skills
	c.beasts = src.beasts
	c.insect_colonies = src.insect_colonies
	c.fight_meters = src.fight_meters
	c._diagram = src._diagram
	c.diagram_preset_foreseen = src.diagram_preset_foreseen
	c.diagram_preset_ambush = src.diagram_preset_ambush
	c.known_diagrams = src.known_diagrams
	c.slotted_talismans = src.slotted_talismans
	c.slotted_phu_bao = src.slotted_phu_bao
	c.talisman_pouch = src.talisman_pouch
	c.sealing_exhaustion_seasons = src.sealing_exhaustion_seasons
	c.sect_id = src.sect_id
	c.location_id = src.location_id
	c.home_id = src.home_id
	c.has_edge = src.has_edge
	c.perks = src.perks
	c.interaction_flags = src.interaction_flags
	c.equipped = new_eq
	c.equip_slots = new_slots
	return c


static func _compile_swap_variant(baseline: Dictionary, c_swap: Character, eff_opts: Dictionary) -> Dictionary:
	var gd: GameData = baseline.gd as GameData
	var db: WorldDB = baseline.db as WorldDB
	var lib: Dictionary = baseline.lib as Dictionary
	var r: int = int(baseline.r)
	var base_typical: Dictionary = baseline.base_typical as Dictionary
	var combat_keys: Array = baseline.combat_keys as Array
	var combat_keys_set: Dictionary = baseline.combat_keys_set as Dictionary
	var sheet_swap: StatSheet = (baseline.pre_sheet as StatSheet).clone_and_apply_items(c_swap, gd, db)
	var control: Dictionary = (
		sheet_swap.cached_control() as Dictionary
		if sheet_swap.has_valid_cached_control(c_swap)
		else CombatPower.controlled(c_swap, gd, db, sheet_swap)
	)
	var art_for_ranking_swap: bool = bool(eff_opts.get("for_ranking", false))
	var art_nums: Array = (
		CombatPower.artifact_numbers(c_swap, gd, db, sheet_swap, control, art_for_ranking_swap)
		if not (control.used as Array).is_empty()
		else []
	)
	var pools: Dictionary = pool_sizes(c_swap, gd, sheet_swap, r)
	var layers: Array = Array(base_typical.layers).duplicate()
	layers[0] = 0.0
	layers[2] = gear_layer(c_swap, gd, db, sheet_swap, art_nums)
	var items_tbl_s: Dictionary = baseline.get("items_tbl", {}) as Dictionary
	var gear: Dictionary = gear_defence(c_swap, gd, db, sheet_swap, float(pools.n_body) * sheet_swap.mult("khi_huyet_pct"), base_typical.ward, art_nums, items_tbl_s)
	var d := {
		"name": str(baseline.name_str),
		"realm": r,
		"layers": layers,
		"n_body": float(pools.n_body) * float(baseline.get("npc_way_sqrt", 1.0)),
		"n_qi": pools.n_qi,
		"ward": gear.ward,
		"stage_mult": float(baseline.stage_mult),
	}
	if not gear.body.is_empty():
		d["body"] = gear.body
	var lines: Array = []
	if bool(baseline.has_sheet_from):
		for key in combat_keys:
			var v: float = sheet_swap.total_except_kind(str(key), StatSheet.KIND_ITEM)
			if v != 0.0:
				_append_mod_line(lines, str(key), v)
	else:
		lines.append_array(baseline.base_plain_lines as Array)
	lines.append_array(baseline.base_scoped_lines as Array)
	lines.append_array(baseline.tech_passives as Array)
	var bonus_slots: int = int(roundf(sheet_swap.total("bonus_slots")))
	if bonus_slots != 0:
		d["bonus_slots"] = bonus_slots
	var slots: int = maxi(1, int(lib.constants.slots_by_realm[r]) + bonus_slots)
	if int(baseline.max_companions) >= 0:
		d["max_companions"] = int(baseline.max_companions)
	var arts: Array = []
	var art_seen: Dictionary = {}
	var build_held_s: Array = baseline.build_held as Array
	var tech_effects_s: Array = baseline.tech_effects as Array
	var fs_state_s: Dictionary = _compute_free_slot_state(gd, sheet_swap, build_held_s, tech_effects_s, db, control.used as Array, lib, items_tbl_s)
	var tech_art_adapted_s: Dictionary = baseline.get("tech_art_adapted", {}) as Dictionary
	var ord_s: int = 0
	for aid_v in baseline.tech_art_ids as Array:
		var aid: String = str(aid_v)
		if art_seen.has(aid) or not lib.arts.has(aid):
			continue
		var ab_s: Dictionary = {"lib": aid}
		if bool(tech_art_adapted_s.get(aid, false)):
			ab_s["adapted_copy"] = true
		if ord_s < slots:
			art_seen[aid] = true
			arts.append(ab_s)
			ord_s += 1
		elif _try_overflow_art(ab_s, lib.arts[aid] as Dictionary, false, fs_state_s):
			art_seen[aid] = true
			arts.append(ab_s)
	var items: Array = []
	var wards: Array = []
	var scope_el_s: Dictionary = baseline.get("scope_el", {}) as Dictionary
	_compile_controlled_items_into(
		db, lib, control.used as Array, combat_keys_set, slots, lines, items, arts, art_seen, wards, [], false,
		scope_el_s, fs_state_s, items_tbl_s
	)
	# Rare Way arts (`dao.md` Rule 3 & Edge Cases): fill open slots in deterministic sorted order, plus matching free_slots.
	_append_way_arts_into(baseline.get("way_art_ids", []) as Array, lib.arts, slots, arts, art_seen, fs_state_s)
	d["items"] = items
	d["modifiers"] = lines
	var tech_layers: Dictionary = baseline.tech_layers as Dictionary
	if not tech_layers.is_empty():
		d["tech_layers"] = tech_layers.duplicate()
	var tech_effects: Array = baseline.tech_effects as Array
	if not tech_effects.is_empty():
		d["tech_effects"] = tech_effects.duplicate()
	if bool(baseline.has_pptb_meter):
		var th: float = sheet_swap.effective("than_hon", c_swap)
		var kv: float = sheet_swap.effective("khi_van", c_swap)
		d["meters"] = {
			"playing_past_the_break":
			{
				"start": clampf(float(c_swap.fight_meters.get("playing_past_the_break", 0.0)), 0.0, 1.0),
				"p": clampf((th + kv) / 400.0, 0.0, 1.0)
			}
		}
	d.layers[1] = maxf(0.0, float(d.layers[1]) - _compute_own_l2(lines, items, lib.items))
	if not wards.is_empty():
		d["wards"] = wards
	var had_own_arts: bool = not arts.is_empty()
	d["arts"] = arts
	d["purity"] = (baseline.purity as Dictionary).duplicate()
	var build_held: Array = baseline.build_held as Array
	d["counts"] = tree_counts(c_swap, gd, db, control, items_tbl_s)
	if not build_held.is_empty():
		d["tree_effects"] = build_held.duplicate()
		d["tree_lines_on_sheet"] = true
	var inline_effects: Array = (baseline.cap16_effects as Array).duplicate(true)
	if bool(baseline.has_colonies):
		var cc: Dictionary = compile_companions(c_swap, gd, db, sheet_swap, eff_opts)
		if not (cc.get("companions", []) as Array).is_empty():
			d["companions"] = cc.companions
		inline_effects.append_array(cc.get("effects", []))
	else:
		var bc: Array = baseline.base_companions as Array
		if not bc.is_empty():
			d["companions"] = bc.duplicate(true)
		var bce: Array = baseline.base_comp_effects as Array
		if not bce.is_empty():
			inline_effects.append_array(bce.duplicate(true))
	var for_ranking: bool = bool(eff_opts.get("for_ranking", false)) or bool(eff_opts.get("exclude_consumables", false))
	if not for_ranking:
		_compile_talismans_and_prep(c_swap, gd, db, sheet_swap, d, slots, inline_effects, eff_opts)
		var belt_cap_s: int = 1 + int((fs_state_s.get("totals", {}) as Dictionary).get("pill", 0))
		for bp_rec_s in compile_combat_belt_pills(c_swap, gd, db, sheet_swap, eff_opts, belt_cap_s):
			if (
				bp_rec_s is Dictionary
				and bool((bp_rec_s as Dictionary).get("ok", false))
				and (bp_rec_s as Dictionary).get("effect") is Dictionary
			):
				inline_effects.append((bp_rec_s as Dictionary).effect)
	_apply_typical_kit_fallback(d, had_own_arts, base_typical.arts, slots)
	if not inline_effects.is_empty():
		d["effects"] = inline_effects
	if bool(baseline.has_diagram) and bool(eff_opts.get("include_diagram", true)):
		var pay: Dictionary = Diagrams.panel_payload(gd, c_swap, sheet_swap)
		if not pay.is_empty():
			d["diagram"] = pay
	var tl_s: Dictionary = _character_tags_and_life(c_swap, sheet_swap)
	if not (tl_s.tags as Array).is_empty():
		d["tags"] = tl_s.tags
	d["life"] = tl_s.life
	_compile_track_c_hooks(c_swap, gd, sheet_swap, d, build_held, tech_effects, lib, eff_opts, for_ranking)
	_apply_sheet_convert_tags(d, sheet_swap, lib, scope_el_s)
	_apply_npc_pill_belt(c_swap, d, build_held, tech_effects, eff_opts, r)
	_apply_character_art_guards_and_order(c_swap, gd, d, lib)
	return d


## Backfills remaining empty ordinary art slots from [param typical_arts] when the character had no
static func _apply_typical_kit_fallback(
	d: Dictionary, had_own_arts: bool, typical_arts: Array, slots: int, report: Array = []
) -> void:
	if had_own_arts:
		return
	var arts_arr: Array = Array(d.get("arts", [])).duplicate()
	var ord_count: int = 0
	for existing in arts_arr:
		if not (
			existing is Dictionary
			and (
				bool((existing as Dictionary).get("talisman_free_slot", false))
				or str((existing as Dictionary).get("free_slot_kind", "")) != ""
			)
		):
			ord_count += 1
	var rem: int = maxi(0, slots - ord_count)
	if rem > 0:
		arts_arr.append_array(Array(typical_arts).slice(0, rem).duplicate(true))
		d["arts"] = arts_arr
	if ord_count == 0:
		report.append("no arts of its own: fights with the typical kit")


## True when [param c] (or its build file [param d] / [param fight_prep]) has at least one shield-payload ward slotted
static func has_slotted_shield_ward(c: Character, gd: GameData, db: WorldDB, fight_prep: Dictionary = {}) -> bool:
	if bool(fight_prep.get("has_slotted_shield_ward", false)):
		return true
	if c != null:
		for raw_st in c.slotted_talismans:
			if raw_st is Dictionary:
				var tpl: String = str((raw_st as Dictionary).get("template", ""))
				var tdef: Dictionary = Talismans.def_of(gd, tpl)
				var aspec: Dictionary = (
					tdef.get("art_spec", {}) as Dictionary if tdef.get("art_spec") is Dictionary else {}
				)
				if float(aspec.get("s_tal", 0.0)) > 0.0:
					return true
		if not c.is_player and db != null and not c.talisman_pouch.is_empty():
			for raw_p in c.talisman_pouch:
				var pid_item: String = (
					str((raw_p as Dictionary).get("item_id", (raw_p as Dictionary).get("id", "")))
					if raw_p is Dictionary
					else str(raw_p)
				)
				if pid_item == "":
					continue
				var pit: Dictionary = db.get_record("items", pid_item)
				if (
					pit.is_empty()
					or str(pit.get("owner_id", "")) != c.id
					or int(pit.get("qty", 0)) <= 0
					or bool(pit.get("reserved", false))
					or bool(pit.get("is_phu_bao", false))
				):
					continue
				var ptdef: Dictionary = Talismans.def_of(gd, str(pit.get("template", "")))
				var paspec: Dictionary = (
					ptdef.get("art_spec", {}) as Dictionary if ptdef.get("art_spec") is Dictionary else {}
				)
				if float(paspec.get("s_tal", 0.0)) > 0.0:
					return true
		if db != null and gd != null and gd.registry.has_file(LIBRARY_FILE):
			var lib: Dictionary = gd.file(LIBRARY_FILE)
			var lib_items: Dictionary = lib.get("items", {})
			var lib_bases: Dictionary = lib.get("bases", {})
			for item_id in c.equipped:
				var rec: Dictionary = db.get_record("items", str(item_id))
				if rec.is_empty():
					continue
				var named: String = str(rec.get("named", ""))
				if named != "" and lib_items.has(named):
					for w in Array(lib_items[named].get("wards", [])):
						if w is Dictionary and float((w as Dictionary).get("fields", {}).get("shield", 0.0)) > 0.0:
							return true
				var b_rec: Dictionary = lib_bases.get(str(rec.get("base", "")), {})
				var cw: Variant = b_rec.get("common_ward", null)
				if cw is Dictionary and float((cw as Dictionary).get("fields", {}).get("shield", 0.0)) > 0.0:
					return true
	return false


static func _compile_talismans_and_prep(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	d: Dictionary,
	slots: int,
	inline_effects: Array,
	fight_prep: Dictionary
) -> void:
	if c == null or gd == null or not gd.registry.has_file(Talismans.CONFIG_FILE):
		return
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var eng: Dictionary = gd.file("combat_engine")
	var cm: Dictionary = eng.get("CHARACTER_MODS", {})
	var scope_el: Dictionary = cm.get("scope_element", {})
	var elem_type: Dictionary = eng.get("ELEM_TYPE", {})
	var lib_c: Dictionary = gd.file(LIBRARY_FILE).get("constants", {})
	var w_ref: float = float(lib_c.get("w_ref", 2.0944))
	var tp: float = sheet.total("talisman_power_pct") if sheet != null else 0.0
	var floor_pct: float = float(cfg.get("talisman_power_floor_pct", -50.0))
	var floor_mult: float = 1.0 + floor_pct / 100.0
	var sit: String = str(fight_prep.get("situation", "foreseen")).to_lower()
	var has_sh: bool = has_slotted_shield_ward(c, gd, db, fight_prep)
	var prep_info: Dictionary = Talismans.validate_fight_prep(db, c, gd, fight_prep, has_sh)
	var off_prep: Dictionary = prep_info.get("offense", {}) if bool(prep_info.get("ok", false)) else {}
	var def_prep: Dictionary = prep_info.get("defense", {}) if bool(prep_info.get("ok", false)) else {}
	# Phase B4 (npc-builds.md Rule 9b, AC-NB-22): resolve NPC real-fight talisman_pouch items strictly outside ranking.
	var npc_pouch_slotted: Array = []
	if not c.is_player and db != null and not c.talisman_pouch.is_empty():
		var seen_tpls: Dictionary = {}
		for raw_s0 in c.slotted_talismans:
			if raw_s0 is Dictionary:
				seen_tpls[str((raw_s0 as Dictionary).get("template", ""))] = true
		for raw_p in c.talisman_pouch:
			var pid_item: String = (
				str((raw_p as Dictionary).get("item_id", (raw_p as Dictionary).get("id", "")))
				if raw_p is Dictionary
				else str(raw_p)
			)
			if pid_item == "":
				continue
			var pit: Dictionary = db.get_record("items", pid_item)
			if pit.is_empty() or str(pit.get("owner_id", "")) != c.id or str(pit.get("kind", "")) != "talisman":
				continue
			if bool(pit.get("is_phu_bao", false)) or bool(pit.get("reserved", false)) or int(pit.get("qty", 0)) <= 0:
				continue
			var ptpl: String = str(pit.get("template", ""))
			var ptier: int = int(pit.get("tier", 0))
			var ptdef: Dictionary = Talismans.def_of(gd, ptpl)
			if ptdef.is_empty() or ptpl == "pha_canh" or bool(ptdef.get("requires_pattern", false)):
				continue
			var pcat: String = str(ptdef.get("category", ""))
			if pcat == "breakthrough":
				continue
			if ptier < 0 or ptier > c.realm_index:
				continue
			if pcat == "fight_prep":
				if sit != "blind":
					var puse: String = str(ptdef.get("use", ""))
					var pfp: Dictionary = (
						ptdef.get("fight_payload", {}) as Dictionary if ptdef.get("fight_payload") is Dictionary else {}
					)
					if puse == "prep_offense" and off_prep.is_empty():
						off_prep = {"template": ptpl, "tier": ptier, "def": ptdef, "payload": pfp}
					elif puse == "prep_defense" and def_prep.is_empty():
						if str(pfp.get("scope_gate", "")) != "has_slotted_shield_ward" or has_sh:
							def_prep = {"template": ptpl, "tier": ptier, "def": ptdef, "payload": pfp}
			elif pcat == "slotted_combat" or bool(ptdef.get("dual_use_combat", false)):
				if seen_tpls.has(ptpl):
					continue
				seen_tpls[ptpl] = true
				var paspec: Dictionary = (
					ptdef.get("art_spec", {}) as Dictionary if ptdef.get("art_spec") is Dictionary else {}
				)
				(
					npc_pouch_slotted
					. append(
						{
							"template": ptpl,
							"tier": ptier,
							"guard_spec": Talismans.parse_default_guard(str(paspec.get("default_guard", ""))),
							"free_slot": false,
							"_from_npc_pouch": true,
						}
					)
				)
	var prep_pts_arr: Array = Array(cfg.get("prep_base_pts", [12, 16, 20, 25, 30]))
	var huyen_tier: int = -1
	if not def_prep.is_empty():
		var dtpl: String = str(def_prep.get("template", ""))
		var dtier: int = int(def_prep.get("tier", 0))
		var pbase_d: float = float(prep_pts_arr[clampi(dtier, 0, prep_pts_arr.size() - 1)])
		var peff_d: float = pbase_d * maxf(floor_mult, 1.0 + tp / 100.0)
		if dtpl == "huyen_thuan_phu":
			huyen_tier = dtier
			var wdict: Dictionary = d.get("ward", {})
			wdict["shield_prep_pts"] = peff_d
			d["ward"] = wdict
		elif dtpl == "thiet_cot_phu":
			var bdict: Dictionary = d.get("body", {})
			var blayers: Array = Array(bdict.get("layers", [0, 0, 0, 0])).duplicate()
			while blayers.size() < 4:
				blayers.append(0.0)
			blayers[2] = float(blayers[2]) + peff_d
			bdict["layers"] = blayers
			d["body"] = bdict
	if not off_prep.is_empty():
		var otpl: String = str(off_prep.get("template", ""))
		var otier: int = int(off_prep.get("tier", 0))
		var pbase_o: float = float(prep_pts_arr[clampi(otier, 0, prep_pts_arr.size() - 1)])
		var peff_o: float = pbase_o * maxf(floor_mult, 1.0 + tp / 100.0)
		var opay: Dictionary = off_prep.get("payload", {})
		var oscope: Array = Array(opay.get("scope", []))
		var mod_non_tal: Dictionary = {"L4": peff_o, "not_tags": ["talisman"]}
		var mod_tal: Dictionary = {"L4": pbase_o, "tags": ["talisman"]}
		var emit_tal_mod: bool = true
		if not oscope.is_empty():
			var sc0: String = str(oscope[0]).to_lower()
			if scope_el.has(sc0):
				var eng_sc: String = str(scope_el[sc0])
				mod_non_tal["element"] = eng_sc
				mod_tal["element"] = eng_sc
			elif sc0 in ["fire", "water", "earth", "metal", "wood", "ice", "thunder", "wind", "dark"]:
				mod_non_tal["element"] = sc0
				mod_tal["element"] = sc0
			else:
				mod_non_tal["tags"] = [sc0]
				# Engine `tags` filter is any-of; scope talisman non-element tags per matching talisman art only.
				emit_tal_mod = false
		var do_list: Array = [{"mod": mod_non_tal}]
		if emit_tal_mod:
			do_list.append({"mod": mod_tal})
		inline_effects.append({"id": "prep:%s" % otpl, "on": "always", "do": do_list})
	# Slotted normal combat talismans (ordinary first, then free_slots[talisman], then NPC pouch slips)
	var has_slotted_attack: bool = false
	if not c.slotted_talismans.is_empty() or not npc_pouch_slotted.is_empty():
		var arts_arr: Array = Array(d.get("arts", [])).duplicate()
		var ord_count: int = 0
		for existing in arts_arr:
			if not (
				existing is Dictionary
				and (
					bool((existing as Dictionary).get("talisman_free_slot", false))
					or str((existing as Dictionary).get("free_slot_kind", "")) != ""
				)
			):
				ord_count += 1
		var w_info: Dictionary = d.get("ward", {})
		var w_layers: Array = Array(w_info.get("layers", [40, 40, 20, 10]))
		var y2: float = float(w_layers[0]) if w_layers.size() > 0 else 40.0
		var y3: float = float(w_layers[1]) if w_layers.size() > 1 else 40.0
		var y4_other: float = float(w_layers[2]) if w_layers.size() > 2 else 20.0
		var y5: float = float(w_layers[3]) if w_layers.size() > 3 else 10.0
		var w235_over_wref: float = (
			(
				(1.0 + minf(150.0, maxf(0.0, y2)) / 100.0)
				* (1.0 + minf(150.0, maxf(0.0, y3)) / 100.0)
				* (1.0 + minf(150.0, maxf(0.0, y5)) / 100.0)
			)
			/ w_ref
		)
		var typical_ws: Array = Array(lib_c.get("typical_ws", []))
		var max_tw_r: int = maxi(0, typical_ws.size() - 1)
		var r_idx: int = clampi(int(d.get("realm", c.realm_index)), 0, max_tw_r)
		var def_ws: float = float(typical_ws[r_idx]) if not typical_ws.is_empty() else 0.0
		var ws_base: float = float(w_info.get("ws_base", def_ws))
		var stage_m: float = float(d.get("stage_mult", 1.0))
		var ordered_slotted: Array = []
		for raw_s in c.slotted_talismans:
			if raw_s is Dictionary and not bool((raw_s as Dictionary).get("free_slot", false)):
				ordered_slotted.append(raw_s)
		for raw_s in c.slotted_talismans:
			if raw_s is Dictionary and bool((raw_s as Dictionary).get("free_slot", false)):
				ordered_slotted.append(raw_s)
		ordered_slotted.append_array(npc_pouch_slotted)
		var free_uses_tal: int = Talismans.free_uses_per_talisman(c, gd)
		var extra_stock_cap: int = 0
		for tef_v in Array(d.get("tree_effects", [])):
			if str(tef_v).split(" (")[0] == "World in a Sleeve":
				extra_stock_cap = 1
				break
		for raw_st in ordered_slotted:
			var st: Dictionary = raw_st as Dictionary
			var tpl: String = str(st.get("template", ""))
			var tier: int = int(st.get("tier", 0))
			var is_free: bool = bool(st.get("free_slot", false))
			if bool(st.get("_from_npc_pouch", false)) and ord_count >= slots:
				is_free = true
			if not is_free and ord_count >= slots:
				continue
			var tdef: Dictionary = Talismans.def_of(gd, tpl)
			if tdef.is_empty():
				continue
			var aspec: Dictionary = tdef.get("art_spec", {}) as Dictionary if tdef.get("art_spec") is Dictionary else {}
			var stock: int = 0
			if db != null:
				var owned_q: int = Talismans.owned_talisman_qty(db, c.id, tpl, tier)
				if owned_q > 0:
					stock = mini(owned_q, Talismans.fight_stock_cap(sheet, gd) + extra_stock_cap) + free_uses_tal
			else:
				stock = Talismans.fight_stock_cap(sheet, gd) + extra_stock_cap + free_uses_tal
			var el_hv: String = str(tdef.get("element", ""))
			var el_eng: String = str(scope_el.get(el_hv, el_hv)).to_lower()
			var raw_tags: Array = Array(aspec.get("tags", ["talisman"])).duplicate()
			var clean_tags: Array = []
			for tg in raw_tags:
				var ts: String = str(tg)
				if ts != "cheap" and not clean_tags.has(ts):
					clean_tags.append(ts)
			if not clean_tags.has("talisman"):
				clean_tags.insert(0, "talisman")
			var guards_st: Array = Array(st.get("guard_spec", [])).duplicate(true)
			var art_rec: Dictionary = {
				"id": "tal:%s:t%d" % [tpl, tier],
				"c_art": float(aspec.get("c_art", 0.0)),
				"cost_share": 0.0,
				"cooldown": float(aspec.get("cooldown", 3.0)),
				"element": el_eng,
				"kind": "elem" if (el_eng != "" and elem_type.has(el_eng)) else "phys",
				"tags": clean_tags,
				"guards": guards_st,
				"is_talisman": true,
				"talisman_tier": tier,
				"talisman_stock": stock,
				"talisman_template": tpl,
				"talisman_free_slot": is_free,
			}
			if float(aspec.get("c_art", 0.0)) > 0.0:
				has_slotted_attack = true
			if float(aspec.get("s_tal", 0.0)) > 0.0:
				art_rec["talisman_ward_s"] = Talismans.compute_kim_cuong_shield(
					float(aspec.s_tal),
					tier,
					c.realm_index,
					stage_m,
					y4_other,
					ws_base,
					w235_over_wref,
					tp,
					huyen_tier,
					gd
				)
				art_rec["talisman_ward_dur"] = float(aspec.get("duration", 4.0))
			if bool(aspec.get("cleanse", false)) or tpl == "thanh_tam":
				art_rec["talisman_cleanse_share"] = float(cfg.get("cleanse_share_talisman", 0.50))
				art_rec["talisman_cleanse_curses"] = int(aspec.get("cleanse_curses", 1))
			if float(aspec.get("e_art", 0.0)) > 0.0 or tpl == "than_hanh":
				art_rec["escape"] = float(aspec.get("e_art", cfg.get("than_hanh_e_art", 0.55)))
			arts_arr.append(art_rec)
			if not is_free:
				ord_count += 1
		d["arts"] = arts_arr
	if has_slotted_attack and absf(tp) > 1e-9:
		if tp > 0.0:
			inline_effects.append(
				{"id": "talisman:power_l4", "on": "always", "do": [{"mod": {"L4": tp, "tags": ["talisman"]}}]}
			)
		else:
			inline_effects.append(
				{
					"id": "talisman:power_l1",
					"on": "always",
					"do": [{"mod": {"L1": maxf(floor_pct, tp), "tags": ["talisman"]}}]
				}
			)
	# Slotted Phù Bảo
	if not c.slotted_phu_bao.is_empty() and db != null:
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var pb_item: Dictionary = db.get_record("items", pb_id)
		if not pb_item.is_empty() and bool(pb_item.get("is_phu_bao", false)) and int(pb_item.get("charges", 0)) > 0:
			var pb_opts: Dictionary = {
				"situation": sit,
				"phu_bao_armed": bool(fight_prep.get("phu_bao_armed", false)),
				"blind_auto_arm": bool(c.slotted_phu_bao.get("blind_auto_arm", pb_item.get("blind_auto_arm", true))),
				"guard_spec": Array(c.slotted_phu_bao.get("guard_spec", [])),
			}
			if fight_prep.has("sealed_art_def"):
				pb_opts["sealed_art_def"] = fight_prep["sealed_art_def"]
			var pb_spec: Dictionary = Talismans.compile_phu_bao_spec(pb_item, c, sheet, gd, pb_opts)
			if not pb_spec.is_empty():
				d["phu_bao"] = pb_spec


## Validates per-fight companion overrides from Fight Preparation (Rule 9, AC-SB-14a).
static func validate_fight_prep(c: Character, gd: GameData, db: WorldDB, fight_prep: Dictionary) -> Dictionary:
	if fight_prep.is_empty() or c == null:
		return {"ok": true, "ignored": false}
	if bool(fight_prep.get("for_ranking", false)) or bool(fight_prep.get("exclude_consumables", false)):
		return {"ok": true, "ignored": true}
	var sit: String = str(fight_prep.get("situation", "")).to_lower()
	if sit == "blind":
		return {"ok": true, "ignored": true}
	if gd != null and gd.registry != null and gd.registry.has_file(Talismans.CONFIG_FILE):
		var has_sh: bool = has_slotted_shield_ward(c, gd, db, fight_prep)
		var tp_chk: Dictionary = Talismans.validate_fight_prep(db, c, gd, fight_prep, has_sh)
		if not bool(tp_chk.get("ok", true)):
			return {
				"ok": false,
				"reason": "talisman_prep",
				"message": str(tp_chk.get("reason", "Invalid talisman Fight Preparation."))
			}
	var col_by_id: Dictionary = {}
	for raw_col in c.insect_colonies:
		if raw_col is Dictionary:
			col_by_id[str((raw_col as Dictionary).get("id", ""))] = raw_col
	for raw_wid in Array(fight_prep.get("wake_colonies", [])):
		var wid: String = str(raw_wid)
		var col: Dictionary = col_by_id.get(wid, {})
		if not col.is_empty() and str(col.get("mode", "maintain")) == "dormant":
			return {
				"ok": false,
				"reason": "dormant_colony",
				"colony_id": wid,
				"message": "Cannot wake dormant colony %s in Fight Preparation." % wid
			}
	var dep_ov: Variant = fight_prep.get("deploy_overrides", {})
	if dep_ov is Dictionary:
		for raw_cid in dep_ov as Dictionary:
			var cid: String = str(raw_cid)
			if int((dep_ov as Dictionary)[raw_cid]) > 0:
				var col: Dictionary = col_by_id.get(cid, {})
				if not col.is_empty() and str(col.get("mode", "maintain")) == "dormant":
					return {
						"ok": false,
						"reason": "dormant_colony",
						"colony_id": cid,
						"message": "Cannot deploy dormant colony %s in Fight Preparation." % cid
					}
	return {"ok": true, "ignored": false}


## Compiles [param c]'s active loyal Spirit Beasts and non-dormant deployed Spirit Insect colonies into
static func compile_companions(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, fight_prep: Dictionary = {}
) -> Dictionary:
	var out := {
		"companions": [],
		"effects": [],
		"overload_notes": [],
		"active_beasts": [],
		"active_beast_ids": [],
		"n_eff_by_id": {},
		"swarm_metrics": {},
		"side_info_companions": [],
		"errors": [],
	}
	if c == null or gd == null:
		return out
	var sit: String = str(fight_prep.get("situation", "")).to_lower()
	var is_blind: bool = sit == "blind"
	var beast_ov: Dictionary = {}
	var deploy_ov: Dictionary = {}
	if not is_blind and not fight_prep.is_empty():
		var bv: Variant = fight_prep.get("beast_active", {})
		if bv is Dictionary:
			beast_ov = bv as Dictionary
		var dv: Variant = fight_prep.get("deploy_overrides", {})
		if dv is Dictionary:
			deploy_ov = dv as Dictionary
	var u_ov: Array = Array(fight_prep.get("u_table", []))
	var ce: Dictionary = gd.file("combat_engine")
	var u_table: Array = u_ov if not u_ov.is_empty() else Array(ce.get("U", []))
	var basic_cd: float = float(ce.get("K", {}).get("basic_cooldown", 1.0))
	var scope_el: Dictionary = ce.get("CHARACTER_MODS", {}).get("scope_element", {})
	var cfg_b: Dictionary = gd.file("creatures_linh_thu")
	var cfg_i: Dictionary = gd.file("creatures_linh_trung")
	var has_cap17: bool = c.has_capability(17)
	var cap17_params: Dictionary = gd.capability(17).get("params", {}) if has_cap17 else {}
	var r_o: int = clampi(c.realm_index, 0, maxi(0, u_table.size() - 1))
	var u_owner: float = maxf(1e-9, float(u_table[r_o])) if not u_table.is_empty() else 1.0
	var stage_o: float = maxf(1e-9, Ladder.stage_mult(gd, c.stage))
	var candidate_ids: Array = []
	if db != null and not c.beasts.is_empty():
		for raw_id in c.beasts:
			var bid: String = str(raw_id)
			if not candidate_ids.has(bid):
				candidate_ids.append(bid)
	candidate_ids.sort()
	var loyal_active: Array = []
	var plus_one_recs: Array = []
	var people_view: Dictionary = db.table_view("people") if db != null else {}
	for bid in candidate_ids:
		var rec_v: Variant = people_view.get(bid, {})
		var rec: Dictionary = rec_v as Dictionary if rec_v is Dictionary else {}
		if rec.is_empty() or not bool(rec.get("alive", false)) or str(rec.get("owner_id", "")) != c.id:
			continue
		var is_active: bool = bool(beast_ov[bid]) if beast_ov.has(bid) else bool(rec.get("active_in_combat", true))
		if not is_active:
			continue
		var min_loy: int = BeastKeeper.loyalty_min_for(gd, c.realm_index, rec)
		if int(rec.get("loyalty", 0)) < min_loy:
			continue
		loyal_active.append(rec)
		if int(rec.get("realm_index", 0)) > c.realm_index:
			plus_one_recs.append(rec)
	# Cap simultaneous active +1 realm Spirit Beasts at 1 (Natal Beast first, else beast_id asc).
	var kept_plus_one_id: String = ""
	if not plus_one_recs.is_empty():
		plus_one_recs.sort_custom(
			func(x: Dictionary, y: Dictionary) -> bool:
				var nx: bool = bool(x.get("is_natal", false))
				var ny: bool = bool(y.get("is_natal", false))
				if nx != ny:
					return nx
				return str(x.get("id", "")) < str(y.get("id", ""))
		)
		kept_plus_one_id = str(plus_one_recs[0].get("id", ""))
	var compiled_beasts: Array = []
	var compiled_beast_ids: Array = []
	var hook_min_b: float = float(cfg_b.get("hook_min_threshold", 0.10))
	var base_share_b: float = (
		float(cfg_b.get("beast_base_share", 0.35)) * (float(cap17_params.get("share_mult", 2.0)) if has_cap17 else 1.0)
	)
	var inj_mult_cfg: float = float(cfg_b.get("injured_power_mult", 0.70))
	var cap17_natal_cfg: float = float(cap17_params.get("natal_bonus_pct", 20.0))
	var mb_mults: Array = Array(cfg_b.get("multi_beast_share_mults", [1.0, 0.75, 0.55]))
	var mb_floor: float = float(cfg_b.get("multi_beast_share_floor", 0.45))
	# 0.1 Multi-beast power_share diminishing returns: rank active beasts Natal/strongest-first
	var eligible_entries: Array = []
	for rec in loyal_active:
		var bid_e: String = str(rec.get("id", ""))
		if int(rec.get("realm_index", 0)) > c.realm_index and bid_e != kept_plus_one_id:
			continue
		var r_be: int = clampi(int(rec.get("realm_index", 0)), 0, maxi(0, u_table.size() - 1))
		var u_ratio_e: float = float(u_table[r_be]) / u_owner
		var stage_be: float = Ladder.stage_mult(gd, int(rec.get("stage", 0)))
		var is_natal_e: bool = bool(rec.get("is_natal", false))
		var natal_pct_e: float = BeastKeeper.natal_bond_pct(gd, rec)
		var cap17_natal_e: float = cap17_natal_cfg if (has_cap17 and is_natal_e) else 0.0
		var loy_e: float = float(rec.get("loyalty", 0))
		var loy_mult_e: float = 0.85 + 0.15 * clampf((loy_e - 30.0) / 70.0, 0.0, 1.0)
		var inj_mult_e: float = inj_mult_cfg if int(rec.get("injured_seasons", 0)) > 0 else 1.0
		var explicit_share_v: Variant = rec.get("power_share", null)
		var share_base_e: float = float(explicit_share_v) if explicit_share_v != null else base_share_b
		var c_raw_e: float = maxf(
			0.0,
			(
				u_ratio_e
				* (stage_be / stage_o)
				* share_base_e
				* (1.0 + (natal_pct_e + cap17_natal_e) / 100.0)
				* loy_mult_e
				* inj_mult_e
			)
		)
		eligible_entries.append({
			"rec": rec,
			"bid": bid_e,
			"is_natal": is_natal_e,
			"c_raw": c_raw_e,
			"has_explicit_share": explicit_share_v != null,
			"u_ratio": u_ratio_e,
			"natal_pct": natal_pct_e,
			"inj_mult": inj_mult_e,
		})
	eligible_entries.sort_custom(
		func(x: Dictionary, y: Dictionary) -> bool:
			if bool(x.is_natal) != bool(y.is_natal):
				return bool(x.is_natal)
			if not is_equal_approx(float(x.c_raw), float(y.c_raw)):
				return float(x.c_raw) > float(y.c_raw)
			return str(x.bid) < str(y.bid)
	)
	for b_idx in eligible_entries.size():
		var ent: Dictionary = eligible_entries[b_idx] as Dictionary
		var rec: Dictionary = ent.rec as Dictionary
		var bid: String = str(ent.bid)
		compiled_beasts.append(rec)
		compiled_beast_ids.append(bid)
		var u_ratio: float = float(ent.u_ratio)
		var natal_pct: float = float(ent.natal_pct)
		var inj_mult: float = float(ent.inj_mult)
		var dr_mult: float = 1.0
		if not bool(ent.has_explicit_share):
			dr_mult = float(mb_mults[b_idx]) if b_idx < mb_mults.size() else mb_floor
		var c_comp: float = float(ent.c_raw) * dr_mult
		var cd_base: float = basic_cd / maxf(0.01, 1.0 + natal_pct / 100.0)
		var hook_scale: float = (
			(sqrt(u_ratio) if int(rec.get("realm_index", 0)) > c.realm_index else u_ratio) * inj_mult
		)
		var dtype: String = BeastKeeper.beast_combat_dtype(gd, rec)
		var comp_id: String = "beast:" + bid
		var display_name: String = str(rec.get("nickname", ""))
		if display_name == "":
			display_name = str(rec.get("name", bid))
		var pub_tags: Array = ["companion", "beast"]
		for bt in BeastKeeper.beast_tags(rec):
			var bts: String = str(bt)
			if bts != "" and not pub_tags.has(bts):
				pub_tags.append(bts)
		var comp_tags: Array = pub_tags.duplicate()
		if not comp_tags.has(comp_id):
			comp_tags.append(comp_id)
		(out["companions"] as Array).append(
			{
				"c": c_comp,
				"dtype": dtype,
				"cd": cd_base,
				"tags": comp_tags,
				"comp_id": comp_id,
				"comp_name": display_name,
				"comp_kind": "beast",
				"count": 1,
				"share_dr_applied": true,
			}
		)
		# Resolve canonical Beast Family & authored species for presentation VFX/SFX and inline hooks.
		var fid: String = BeastKeeper.beast_family_id(gd, rec)
		var b_species: String = str(rec.get("species", ""))
		(out["side_info_companions"] as Array).append(
			{
				"id": comp_id,
				"name": display_name,
				"kind": "beast",
				"family": fid,
				"species": b_species,
				"dtype": dtype,
				"cd": cd_base,
				"count": 1,
				"tags": pub_tags
			}
		)
		# Compile innate Beast Family inline Effects (2-Effect cooldown split, sub-0.10 skip).
		var fdef: Dictionary = cfg_b.get("beast_families", {}).get(fid, {})
		if not fdef.is_empty():
			var primary_el: String = BeastKeeper.beast_primary_element(gd, rec)
			var eng_el: String = str(scope_el.get(primary_el, primary_el))
			var el_map: Dictionary = cfg_b.get("element_stack_map", {}).get(eng_el, {})
			var hooks_map: Dictionary = fdef.get("hooks", {})
			var hooks: Array = Array(hooks_map.get(primary_el, hooks_map.get("default", [])))
			for raw_h in hooks:
				if not (raw_h is Dictionary):
					continue
				var eff: Dictionary = _compile_beast_hook(raw_h as Dictionary, comp_id, hook_scale, hook_min_b, el_map)
				if not eff.is_empty():
					(out["effects"] as Array).append(eff)
	out["active_beasts"] = compiled_beasts
	out["active_beast_ids"] = compiled_beast_ids
	if not c.insect_colonies.is_empty():
		var col_keeper = _Colonies.new(gd, db)
		var swarm_opts: Dictionary = {"active_beasts_override": compiled_beasts}
		if not deploy_ov.is_empty():
			swarm_opts["deploy_overrides"] = deploy_ov
		if not u_ov.is_empty():
			swarm_opts["u_table"] = u_ov
		var metrics: Dictionary = col_keeper.evaluate_swarm_combat_metrics(c, sheet, swarm_opts)
		out["swarm_metrics"] = metrics
		var trim: Dictionary = metrics.get("trim", {})
		out["n_eff_by_id"] = Dictionary(trim.get("n_eff_by_id", {})).duplicate()
		if bool(trim.get("overloaded", false)):
			var budget_v: int = int(trim.get("budget", 1))
			var raw_ld: int = int(trim.get("raw_total_load", 0))
			for raw_tr in Array(trim.get("trims", [])):
				if not (raw_tr is Dictionary):
					continue
				var tr: Dictionary = raw_tr as Dictionary
				var sid_t: String = str(tr.get("species_id", ""))
				var sdef_t: Dictionary = cfg_i.get("species", {}).get(sid_t, {})
				var sname: String = str(sdef_t.get("name_vi", sdef_t.get("name", sid_t)))
				var stump_note: String = " (zeroed below N_deploy_min)" if bool(tr.get("zeroed_stump", false)) else ""
				(out["overload_notes"] as Array).append(
					(
						"Swarm Overload (%d / %d Load): %s trimmed %d → %d%s"
						% [raw_ld, budget_v, sname, int(tr.get("before", 0)), int(tr.get("after", 0)), stump_note]
					)
				)
		var pay_min_i: float = float(cfg_i.get("payload_min_threshold", 0.10))
		for raw_row in Array(metrics.get("rows", [])):
			if not (raw_row is Dictionary):
				continue
			var row: Dictionary = raw_row as Dictionary
			var cid: String = str(row.get("id", ""))
			var sid: String = str(row.get("species_id", ""))
			var sdef: Dictionary = cfg_i.get("species", {}).get(sid, {})
			if sdef.is_empty():
				continue
			var comp_id: String = "colony:" + cid
			var dtype: String = str(sdef.get("dtype", "phys"))
			var sname: String = str(sdef.get("name_vi", sdef.get("name", sid)))
			var n_eff: int = int(row.get("n_eff", 0))
			var c_comp: float = float(row.get("c_comp_base", 0.0))
			var cd_base: float = float(row.get("cd_swarm_base", basic_cd))
			var pub_tags: Array = ["companion", "insect", "swarm", sid]
			var comp_tags: Array = pub_tags.duplicate()
			comp_tags.append(comp_id)
			(out["companions"] as Array).append(
				{
					"c": c_comp,
					"dtype": dtype,
					"cd": cd_base,
					"tags": comp_tags,
					"comp_id": comp_id,
					"comp_name": sname,
					"comp_kind": "swarm",
					"count": n_eff
				}
			)
			(out["side_info_companions"] as Array).append(
				{
					"id": comp_id,
					"name": sname,
					"kind": "swarm",
					"family": "insect_swarm",
					"species": sid,
					"dtype": dtype,
					"cd": cd_base,
					"count": n_eff,
					"tags": pub_tags
				}
			)
			if bool(row.get("payload_active", false)) and float(row.get("payload_scale", 0.0)) > 0.0:
				var p_scale: float = float(row.get("payload_scale", 0.0))
				for raw_h in Array(sdef.get("hooks", [])):
					if not (raw_h is Dictionary):
						continue
					var eff: Dictionary = _compile_insect_hook(raw_h as Dictionary, comp_id, p_scale, pay_min_i)
					if not eff.is_empty():
						(out["effects"] as Array).append(eff)
	return out


## Compiles one Beast Family hook template into a concrete inline Effect dict scaled by [param scale].
static func _compile_beast_hook(
	hook: Dictionary, comp_id: String, scale: float, min_thresh: float, el_map: Dictionary
) -> Dictionary:
	var scaled_do: Array = []
	for raw_act in Array(hook.get("do", [])):
		if not (raw_act is Dictionary) or (raw_act as Dictionary).size() != 1:
			continue
		var act: Dictionary = raw_act as Dictionary
		var verb: String = str(act.keys()[0])
		var arg: Dictionary = (act[verb] as Dictionary) if act[verb] is Dictionary else {}
		match verb:
			"stacks":
				var el: String = str(arg.get("el", ""))
				var el_from: String = str(arg.get("el_from", ""))
				if el_from == "mapped_buff":
					var mb: Variant = el_map.get("buff", null)
					if mb == null or str(mb) == "":
						continue
					el = str(mb)
				elif el_from == "mapped_debuff":
					var md: Variant = el_map.get("debuff", null)
					if md == null or str(md) == "":
						continue
					el = str(md)
				var n_val: float = floor(float(arg.get("n", 0.0)) * scale * 100.0 + 1e-9) / 100.0
				if n_val < min_thresh:
					continue
				scaled_do.append(
					{
						"stacks":
						{
							"el": el,
							"n": n_val,
							"for": float(arg.get("for", 4.0)),
							"side": str(arg.get("side", "foe")),
							"kind": str(arg.get("kind", "debuff"))
						}
					}
				)
			"status":
				var raw_ch: float = float(arg.get("chance", 1.0)) * scale
				if raw_ch < min_thresh:
					continue
				scaled_do.append(
					{
						"status":
						{
							"id": str(arg.get("id", "")),
							"stacks": int(arg.get("stacks", 1)),
							"dur": int(arg.get("dur", 3)),
							"chance": clampf(raw_ch, 0.05, 0.95),
							"side": str(arg.get("side", "foe"))
						}
					}
				)
			"heal":
				var sh: float = snappedf(float(arg.get("share", 0.0)) * scale, 0.0001)
				if sh <= 0.0:
					continue
				scaled_do.append({"heal": {"of": str(arg.get("of", "health_max")), "share": sh}})
			"gain_qi":
				var sh_q: float = snappedf(float(arg.get("share", 0.0)) * scale, 0.0001)
				if sh_q <= 0.0:
					continue
				scaled_do.append({"gain_qi": {"share": sh_q}})
			"shield":
				var body_s: float = snappedf(float(arg.get("body", 0.0)) * scale, 0.0001)
				if body_s <= 0.0:
					continue
				scaled_do.append({"shield": {"body": body_s}})
			"mod":
				var mod_out: Dictionary = {}
				var has_stat := false
				for mk in arg:
					var mks: String = str(mk)
					if mks == "for" or mks == "stack":
						mod_out[mks] = arg[mk]
					else:
						var mv: float = snappedf(float(arg[mk]) * scale, 0.01)
						if not is_zero_approx(mv):
							mod_out[mks] = mv
							has_stat = true
				if has_stat:
					scaled_do.append({"mod": mod_out})
	if scaled_do.is_empty():
		return {}
	return {
		"id": "%s:%s" % [comp_id, str(hook.get("slot", "a"))],
		"on": str(hook.get("on", "hit_landed")),
		"filter": {"tags": [comp_id]},
		"limit": (hook.get("limit", {"per_pulse": 1}) as Dictionary).duplicate(true),
		"do": scaled_do,
	}


## Compiles one Insect Species hook template into a concrete inline Effect dict scaled by [param p_scale].
static func _compile_insect_hook(hook: Dictionary, comp_id: String, p_scale: float, min_thresh: float) -> Dictionary:
	var scaled_do: Array = []
	for raw_act in Array(hook.get("do", [])):
		if not (raw_act is Dictionary) or (raw_act as Dictionary).size() != 1:
			continue
		var act: Dictionary = raw_act as Dictionary
		var verb: String = str(act.keys()[0])
		var arg: Dictionary = (act[verb] as Dictionary) if act[verb] is Dictionary else {}
		match verb:
			"stacks":
				var n_val: float = floor(float(arg.get("n", 0.0)) * p_scale * 100.0 + 1e-9) / 100.0
				if n_val < min_thresh:
					continue
				scaled_do.append(
					{
						"stacks":
						{
							"el": str(arg.get("el", "")),
							"n": n_val,
							"for": float(arg.get("for", 4.0)),
							"side": str(arg.get("side", "foe")),
							"kind": str(arg.get("kind", "debuff"))
						}
					}
				)
			"status":
				var raw_ch: float = float(arg.get("chance", 1.0)) * p_scale
				if raw_ch < min_thresh:
					continue
				scaled_do.append(
					{
						"status":
						{
							"id": str(arg.get("id", "")),
							"stacks": int(arg.get("stacks", 1)),
							"dur": int(arg.get("dur", 3)),
							"chance": clampf(raw_ch, 0.05, 0.95),
							"side": str(arg.get("side", "foe"))
						}
					}
				)
			"burn_qi":
				var bq_share: float = float(arg.get("share", 0.0)) * p_scale
				if bq_share <= 0.0:
					continue
				var bq_out: Dictionary = {"of": str(arg.get("of", "qi_max")), "share": bq_share}
				if arg.has("to_self"):
					bq_out["to_self"] = float(arg.get("to_self", 0.0))
				scaled_do.append({"burn_qi": bq_out})
			"heal":
				var h_of: String = str(arg.get("of", "amount"))
				var h_share: float = float(arg.get("share", 0.0))
				if h_of != "amount":
					h_share = snappedf(h_share * p_scale, 0.0001)
				if h_share <= 0.0:
					continue
				scaled_do.append({"heal": {"of": h_of, "share": h_share}})
	if scaled_do.is_empty():
		return {}
	return {
		"id": "%s:%s" % [comp_id, str(hook.get("slot", "a"))],
		"on": str(hook.get("on", "hit_landed")),
		"filter": {"tags": [comp_id]},
		"limit": (hook.get("limit", {"per_pulse": 1}) as Dictionary).duplicate(true),
		"do": scaled_do,
	}


## The build counts a held Đạo Đồ Effect may read (BuildFileCompiler.build_counts): empty extra item slots (Open Sky),
static func tree_counts(c: Character, gd: GameData, db: WorldDB, control: Dictionary, items_tbl_in: Dictionary = {}) -> Dictionary:
	var swords := 0
	var weapons := 0
	var bases: Array = gd.tree_config().get("sword_bases", [])
	var itbl: Dictionary = items_tbl_in if not items_tbl_in.is_empty() else (db.table_view("items") if db != null else {})
	for item_id in control.get("used", []):
		var rv: Variant = itbl.get(item_id, null)
		var rec: Dictionary = rv as Dictionary if rv is Dictionary else {}
		if str(rec.get("base", "")) in bases:
			swords += 1
		var roles: Array = EquipSlots.roles(gd, rec) if not rec.is_empty() else []
		if roles.has("weapon") or str(rec.get("role", "")) == "weapon":
			weapons += 1
	return {
		"empty_extra_slots": maxi(0, int(control.get("limit", 0)) - int(control.get("extra_used", 0))),
		"carried_sword": swords,
		"sword_count": swords,
		"weapon_count": weapons,
		"root_elements": c.linh_can.base_count()
	}


## A Character's pool sizes at engine realm [param r] (Combat Formulas A): {n_body, n_qi}, each
static func pool_sizes(c: Character, gd: GameData, sheet: StatSheet, r: int) -> Dictionary:
	var cfg: Dictionary = gd.combat().fighter_pools
	var d: Dictionary = gd.attributes().derived
	var realm: Dictionary = gd.realm(c.realm_index)
	var ref_realm: Dictionary = gd.realm(r)
	var stage: float = Ladder.stage_mult(gd, c.stage)
	var per: float = float(d.khi_huyet_per_can_cot)
	# CharacterRules.khi_huyet_max and linh_luc without their pct steps
	var body: float = maxf(1.0, sheet.effective("can_cot", c) * per * float(realm.khi_huyet_mult) * stage)
	var qi: float = float(realm.linh_luc_base) * stage * CongPhap.tech_power(c, gd, sheet.effective("ngo_tinh", c))
	if c.has_capability(4):
		# Huyết Ngự Linh adds after the pct step in the game; the build-file path multiplies the whole pool by the pct
		# lines, so this part is divided by that multiplier first and comes out once (exact while the multiplier > 0)
		var conv: float = float(d.linh_luc_conversion) * CharacterRules.khi_huyet_max(c, gd, sheet).total
		var pct_mult: float = sheet.mult("linh_luc_pct")
		qi += conv / pct_mult if pct_mult > 0.0 else 0.0
	var ref_body: float = float(cfg.ref_talent) * per * float(ref_realm.khi_huyet_mult)
	var ref_qi: float = float(ref_realm.linh_luc_base) * float(cfg.ref_tech_power)
	return {
		"n_body": clampf(body / ref_body, float(cfg.n_min), float(cfg.n_max)),
		"n_qi": clampf(qi / ref_qi, float(cfg.n_min), float(cfg.n_max))
	}


## The gear layer's points, x3 (Combat Formulas B, L3): 100 x the attack of the artifacts [param c] controls, as built
static func gear_layer(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, art_nums: Variant = null) -> float:
	var nums: Array = art_nums as Array if art_nums is Array else CombatPower.artifact_numbers(c, gd, db, sheet)
	var atk := 0.0
	for n in nums:
		atk += float(n.attack)
	return 100.0 * atk / (float(gd.realm(c.realm_index).power_base) * sqrt(maxf(1e-9, Ladder.stage_mult(gd, c.stage))))


## A Character's ward and body from its worn gear (Combat Defence & Healing A0, A2): {ward, body}. [param n_body] is
static func gear_defence(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, n_body: float,
	typical_ward: Dictionary, art_nums: Variant = null, items_tbl_in: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = gd.combat().fighter_gear
	var unit: float = float(gd.realm(c.realm_index).power_base) * sqrt(maxf(1e-9, Ladder.stage_mult(gd, c.stage)))
	var nums: Array = art_nums as Array if art_nums is Array else CombatPower.artifact_numbers(c, gd, db, sheet)
	var a_w := 0.0
	var a_b := 0.0
	var itbl: Dictionary = items_tbl_in if not items_tbl_in.is_empty() else (db.table_view("items") if db != null else {})
	for n in nums:
		var rv: Variant = itbl.get(str(n.id), null)
		var art_rec: Dictionary = rv as Dictionary if rv is Dictionary else {}
		var roles: Array = (
			EquipSlots.roles(gd, art_rec) if not art_rec.is_empty() else gd.artifact_base(str(n.base)).get("roles", [])
		)
		if roles.has("body_gear"):
			a_b += float(n.defense) / unit
		else:
			a_w += float(n.defense) / unit
	var layers: Array = Array(typical_ward.get("layers", [40, 40, 20, 10])).duplicate()
	layers[1] = 100.0 * float(cfg.layer_gear_scale) * a_w
	var ws: float = 100.0 * float(cfg.ward_gear_scale) * a_w
	var ward := {
		"ws_base": ws,
		"we": ws,
		"layers": layers,
		"block": float(cfg.flesh_block) * n_body + float(cfg.gear_block) * minf(a_w, 1.0)
	}
	var body := {}
	if a_b > 0.0:
		body = {
			"layers": [0.0, 100.0 * float(cfg.layer_gear_scale) * a_b, 0.0, 0.0], "block": float(cfg.gear_block) * a_b
		}
	return {"ward": ward, "body": body}
