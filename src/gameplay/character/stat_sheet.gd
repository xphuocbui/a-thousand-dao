class_name StatSheet
extends RefCounted
## Aggregates every stat modifier a character has, keeping the source of each one so any total
## can be explained. Design: design/gdd/character-stats.md rules 12-15, Formulas I.
##
## Stat keys are shared with data files (dao_do_map.json, items_*.json,
## character_elements.json), e.g. cultivation_speed_pct, attack_pct, field_plots.
## Stats that are local to one artifact (artifact_attack_pct, artifact_defense_pct,
## element_affinity_pct, artifact_slots) are excluded here and applied by CombatPower and EquipSlots.
##
## Rules implemented here:
## - Modifiers are quantized once, on entry, to their key's grid (floored, with a tolerance).
## - The tree's breakthrough_chance follows the curve k * ln(1 + sum / k), k = tree_breakthrough_k (Đạo Đồ Formulas F);
##   other sources are not curved.
## - A scoped modifier (a Đạo Đồ line such as attack_pct [hoa]) is held apart from the totals, which stay the plain
##   lines; [method scoped_lines] hands them on with their scopes (to the fighter, ADR-0004 decision 4).
## - herb_growth_pct follows the bonus curve k * ln(1 + sum+ / k) + sum- (k from bonus_curves; Character Stats rule 14,
##   Formulas I: curves replaced the ceilings 2026-11-10). alchemy_success has no cap: Alchemy divides the failure chance
##   by it (Alchemy F1). The lifespan bonus has its own curve (CultivationRules.lifespan_bonus_curved). A key put in
##   bonus_ceilings would still cap its positive modifiers; none is there now.
##
## Usage:
## [codeblock]
## var sheet := StatSheet.build(character, gd, db, tree)
## var speed_pct: float = sheet.total("cultivation_speed_pct")
## for s in sheet.sources("cultivation_speed_pct"): print(s.source, s.value)
## var ngo: float = sheet.effective("ngo_tinh", character)
## [/codeblock]

## Stats a piece applies to itself, not to the sheet. `artifact_slots` from a worn piece is counted by EquipSlots,
## so a piece never opens the slot it sits in.
const ARTIFACT_LOCAL_STATS := ["artifact_attack_pct", "artifact_defense_pct", "element_affinity_pct", "artifact_slots"]
const _ARTIFACT_LOCAL_SET := {"artifact_attack_pct": true, "artifact_defense_pct": true, "element_affinity_pct": true, "artifact_slots": true}
const _CONTROL_STATS := {"than_thuc_pct": true, "artifact_slots": true, "single_artifact": true, "than_hon": true}
## Modifier kinds that breakthrough_chance treats apart (Realms Formulas C).
const KIND_TREE := "tree"
const KIND_PERK := "perk"
## Modifiers worn pieces put on the sheet (the item-slot count leaves them out: Item Database rule 11).
const KIND_ITEM := "item"
## NPC Relationships rule 15a: a row the hook pass gives from a tie (source `tie`).
const KIND_TIE := "tie"
## NPC Interaction & Dialogue (#30): temporary seasonal buff granted by an interaction (e.g. teaching insight).
const KIND_INTERACTION := "interaction"
## Heavenly Tribulation (#22): lasting stat buff granted on surviving a tribulation (tribulation_tempered).
const KIND_TRIBULATION := "tribulation"
## Template Quests (#31): lasting stat boon granted on completing a Major or Legendary quest.
const KIND_QUEST_BOON := "quest_boon"
## The Way (#39, ADR-0016 Decision 5): Way node stat lines & held Way Effect lines.
## Distinct from KIND_TREE so Way breakthrough_chance enters other_breakthrough() under the 10 pp q-extras ceiling (AC-DAO-18).
const KIND_WAY := "way"

## stat -> Array of {source, value, kind}
var _mods: Dictionary = {}
## Scoped lines, in order: {source, stat, value, kind, scope}
var _scoped: Array = []
var _held_effects: Array = []
var _gd: GameData = null
var _units_cache: Dictionary = {}
## Numeric-only fast mode for CombatPower.compute_total (no Breakdown/source strings; exact integer grid sums).
var _numeric: bool = false
## Combat fast mode (build_combat / build_combat_pre_item): tracks both all-source and non-item integer sums
## plus pre-aggregated non-item scoped lines without Breakdown/source string allocations.
var _combat_mode: bool = false
var _split_item_sums: bool = false
var _building: bool = false
var _num_sums: Dictionary = {}
var _num_sums_no_item: Dictionary = {}
var _item_num_sums: Dictionary = {}
var _t_min: float = 1.0
var _t_max: float = 150.0
var _has_t_bounds: bool = false
## Pre-aggregated non-item scoped sums in integer grid units: scope_key -> int; _scoped_meta: scope_key -> [stat, scope].
var _scoped_sums: Dictionary = {}
var _scoped_meta: Dictionary = {}
var _scoped_built: bool = false
var _scoped_shared: bool = false
var _cached_control: Variant = null
var _cached_control_arts: Array = []
var _cached_control_eq: Array = []
var _cached_control_slots: Dictionary = {}
var _cached_control_natal: String = ""
static var _units_mutex: Mutex = Mutex.new()
static var _gd_units_cache: Dictionary = {}   # gid -> {reg, src, units, non_fight_labels, ...}
static var _last_gd_id: int = 0
static var _last_meta: Dictionary = {}
static var _last_frozen: bool = false
const _MAX_UNITS_CACHE: int = 64


static func _gd_meta_for(gd: GameData) -> Dictionary:
	if gd == null:
		return {
			"units": {},
			"non_fight_labels": {},
			"t_min": 1.0,
			"t_max": 150.0,
			"pair_pct": 0.0,
			"cycle": PackedStringArray(),
			"hall_lut": {},
			"combat_effects": {},
		}
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_units_mutex.lock()
	if gid == _last_gd_id and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) and not _last_meta.is_empty():
		if _last_frozen and is_frz:
			var fast_frz: Dictionary = _last_meta
			_units_mutex.unlock()
			return fast_frz
		if is_same(_last_meta.reg, gd.registry) and is_same(_last_meta.src, gd.file("character_stat_labels")):
			_last_frozen = is_frz
			var fast_m: Dictionary = _last_meta
			_units_mutex.unlock()
			return fast_m
	var src: Dictionary = gd.file("character_stat_labels")
	var entry: Variant = _gd_units_cache.get(gid, null)
	if entry is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var ed: Dictionary = entry as Dictionary
		if is_same(ed.get("reg", null), gd.registry) and is_same(ed.get("src", null), src):
			_last_gd_id = gid
			_last_meta = ed
			_last_frozen = is_frz
			_units_mutex.unlock()
			return ed
	_units_mutex.unlock()

	var attr_src: Dictionary = gd.attributes()
	var pb_src: Dictionary = gd.file(ProvinceBuildings.FILE)
	var el_src: Dictionary = gd.elements_file()
	var fx_src: Dictionary = gd.file("combat_effects")

	var units_dict: Dictionary = {}
	var non_fight_labels: Dictionary = {}
	var labels_v: Variant = src.get("labels", null)
	if labels_v is Dictionary:
		var labels_d: Dictionary = labels_v as Dictionary
		for k in labels_d:
			var ks: String = str(k)
			units_dict[ks] = 1.0 / gd.stat_precision(ks)
			var lv: Variant = labels_d[k]
			if not (lv is Dictionary) or not bool((lv as Dictionary).get("fight_only", false)):
				non_fight_labels[ks] = true
	var overrides_v: Variant = src.get("precision_overrides", null)
	if overrides_v is Dictionary:
		for k in (overrides_v as Dictionary):
			var ks: String = str(k)
			units_dict[ks] = 1.0 / gd.stat_precision(ks)

	var derived: Dictionary = attr_src.get("derived", {})
	var t_min: float = float(derived.get("effective_talent_min", 1.0))
	var t_max: float = float(derived.get("effective_talent_max", 150.0))
	var pair_pct: float = float(Dictionary(attr_src.get("linh_can", {})).get("pair_bonus_pct", 0.0))

	var raw_cycle: Array = Array(el_src.get("cycle", []))
	var cycle := PackedStringArray()
	cycle.resize(raw_cycle.size())
	for ci in raw_cycle.size():
		cycle[ci] = str(raw_cycle[ci])

	var hall_lut: Dictionary = {}
	var kinds_v: Variant = pb_src.get("kinds", null)
	if kinds_v is Dictionary:
		var kinds_d: Dictionary = kinds_v as Dictionary
		for hk in kinds_d:
			var kd_v: Variant = kinds_d[hk]
			if not (kd_v is Dictionary):
				continue
			var kd: Dictionary = kd_v as Dictionary
			var ms_v: Variant = kd.get("member_stats", null)
			var ss_v: Variant = kd.get("seat_stats", null)
			var m_stats := PackedStringArray()
			var m_vals := PackedFloat64Array()
			if ms_v is Dictionary:
				for st in (ms_v as Dictionary):
					m_stats.append(str(st))
					m_vals.append(float((ms_v as Dictionary)[st]))
			var s_stats := PackedStringArray()
			var s_vals := PackedFloat64Array()
			if ss_v is Dictionary:
				for st in (ss_v as Dictionary):
					s_stats.append(str(st))
					s_vals.append(float((ss_v as Dictionary)[st]))
			if not m_stats.is_empty() or not s_stats.is_empty():
				hall_lut[str(hk)] = [m_stats, m_vals, s_stats, s_vals]

	var meta := {
		"reg": gd.registry,
		"src": src,
		"units": units_dict,
		"non_fight_labels": non_fight_labels,
		"t_min": t_min,
		"t_max": t_max,
		"pair_pct": pair_pct,
		"cycle": cycle,
		"hall_lut": hall_lut,
		"combat_effects": fx_src.get("effects", {}),
	}
	_units_mutex.lock()
	if _gd_units_cache.size() >= _MAX_UNITS_CACHE:
		var dead_ids: Array = []
		for cid in _gd_units_cache:
			if not is_instance_id_valid(int(cid)) or instance_from_id(int(cid)) == null:
				dead_ids.append(cid)
		for cid in dead_ids:
			_gd_units_cache.erase(cid)
		if _gd_units_cache.size() >= _MAX_UNITS_CACHE:
			_gd_units_cache.clear()
	_gd_units_cache[gid] = meta
	_last_gd_id = gid
	_last_meta = meta
	_last_frozen = is_frz
	_units_mutex.unlock()
	return meta


static func _units_map_for(gd: GameData) -> Dictionary:
	return _gd_meta_for(gd).units as Dictionary


## Canonical bucket key for a scoped modifier line preserving exact tag order for engine parity.
static func scope_key(stat: String, scope: Array) -> String:
	var n: int = scope.size()
	if n == 1:
		return stat + "|" + str(scope[0])
	var parts := PackedStringArray()
	parts.resize(n)
	for i in n:
		parts[i] = str(scope[i])
	return stat + "|" + ",".join(parts)


## True iff [member _cached_control] is populated and still matches [param c]'s current equipped state.
func has_valid_cached_control(c: Character) -> bool:
	if not (_cached_control is Dictionary) or c == null or _cached_control_natal != c.natal_item_id:
		return false
	if not (_cached_control_slots.is_empty() and c.equip_slots.is_empty()) and _cached_control_slots != c.equip_slots:
		return false
	return _cached_control_eq == c.equipped


func _set_cached_control(c: Character, ctrl: Dictionary, used_arts: Array = []) -> void:
	_cached_control = ctrl
	_cached_control_arts = used_arts
	_cached_control_eq = c.equipped.duplicate()
	_cached_control_slots = {} if c.equip_slots.is_empty() else c.equip_slots.duplicate()
	_cached_control_natal = c.natal_item_id


## Fast numeric-only StatSheet for CombatPower / BuildGenerator.power_of (exact integer-grid totals,
## zero Breakdown/source dict allocations). Do not use when Breakdown/sources() or breakthrough_chance are needed.
static func build_numeric(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree) -> StatSheet:
	var sheet := StatSheet.new()
	sheet._gd = gd
	sheet._numeric = true
	sheet._building = true
	var meta: Dictionary = _gd_meta_for(gd)
	if gd != null:
		sheet._units_cache = meta.units as Dictionary
		sheet._t_min = float(meta.t_min)
		sheet._t_max = float(meta.t_max)
		sheet._has_t_bounds = true
	var els: Dictionary = c.linh_can.elements
	if els.size() >= 2:
		var cycle: PackedStringArray = meta.cycle
		var clen: int = cycle.size()
		var pair_count: int = 0
		for ci in clen:
			if els.has(cycle[ci]) and els.has(cycle[(ci + 1) % clen]):
				pair_count += 1
		if pair_count > 0:
			var u_cs: float = sheet._units("cultivation_speed_pct")
			var q_pair: int = int(floorf(float(meta.pair_pct) * u_cs + 1e-6))
			sheet._num_sums["cultivation_speed_pct"] = int(sheet._num_sums.get("cultivation_speed_pct", 0)) + pair_count * q_pair
	if not c.linh_can.variants.is_empty():
		for def in gd.variant_defs():
			if c.linh_can.variants.has(def.id):
				for line in c.linh_can.variant_lines(gd, str(def.id)):
					sheet.add_mod_num(str(line.stat), float(line.value))
	var held_fx: Array = []
	var fx_lib: Dictionary = meta.combat_effects as Dictionary
	if tree != null:
		tree.add_mods_numeric(c, gd, sheet)
		held_fx = tree.held_effects(c)
		sheet._held_effects = held_fx
		if not held_fx.is_empty():
			for ename in held_fx:
				var e: Dictionary = fx_lib.get(str(ename).split(" (")[0], {})
				if e.is_empty() or e.get("not_run"):
					continue
				for ln in e.get("lines", []):
					var sc: Variant = ln.get("scope", null)
					if sc == null or (sc is Array and (sc as Array).is_empty()):
						sheet.add_mod_num(str(ln.key), float(ln.value))
	if not c.side_tree_ranks.is_empty():
		SideTree.add_mods_to_sheet(c, gd, db, sheet)
	# Đạo Đồ Cluster Mastery: O(1) empty fast-exit before Phase 7 CombatPower.controlled()
	# so Mastery than_thuc_pct, than_hon, and artifact_slots apply cleanly to artifact control.
	var mastery_fx: Array = []
	if not c.dao_do_masteries.is_empty() and tree != null:
		DaoDoMastery.add_mods_numeric(c, gd, tree, sheet)
		var raw_mfx: Array = DaoDoMastery.held_effects(c, gd)
		if not raw_mfx.is_empty():
			if not sheet._held_effects.is_empty():
				sheet._held_effects = sheet._held_effects.duplicate()
			for mname in raw_mfx:
				if not sheet._held_effects.has(mname):
					sheet._held_effects.append(mname)
					mastery_fx.append(mname)
			for ename in mastery_fx:
				var em: Dictionary = fx_lib.get(str(ename).split(" (")[0], {})
				if em.is_empty() or em.get("not_run"):
					continue
				for ln in em.get("lines", []):
					var sc: Variant = ln.get("scope", null)
					if sc == null or (sc is Array and (sc as Array).is_empty()):
						sheet.add_mod_num(str(ln.key), float(ln.value))
	# The Way (#39, ADR-0016 Decision 5): O(1) empty fast-exit. Plain Way stat lines (including
	# than_thuc_pct on Kiếm/Hồn/Càn Khôn) & static Way Effect lines run before Phase 7 CombatPower.controlled()
	# so artifact control stays 100% acyclic; Way Effect `sheet_from` post-pass runs in Phase 8 below.
	var way_fx: Array = []
	if not c.way_nodes_open.is_empty():
		DaoWay.add_mods_numeric(c, gd, sheet)
		way_fx = DaoWay.held_effects(c, gd)
		if not way_fx.is_empty():
			if not sheet._held_effects.is_empty():
				sheet._held_effects = sheet._held_effects.duplicate()
			for wname in way_fx:
				if not sheet._held_effects.has(wname):
					sheet._held_effects.append(wname)
			for ename in way_fx:
				var ew: Dictionary = fx_lib.get(str(ename).split(" (")[0], {})
				if ew.is_empty() or ew.get("not_run"):
					continue
				for ln in ew.get("lines", []):
					var sc: Variant = ln.get("scope", null)
					if sc == null or (sc is Array and (sc as Array).is_empty()):
						sheet.add_mod_num(str(ln.key), float(ln.value))
	if not c.perks.is_empty():
		ProgressionEdges.add_perk_mods(c, gd, sheet)
	if c.has_edge:
		ProgressionEdges.add_protagonist_mods(c, gd, sheet)
	if not c.formations.is_empty():
		Formations.add_mods(c, gd, sheet, db)
	if not c.npc_traits.is_empty() and gd.registry.has_file(NpcTraits.FILE):
		NpcTraits.add_mods_numeric(gd, c.npc_traits, sheet)
	if not c.tribulation_buffs.is_empty():
		sheet._add_tribulation_mods(c)
	if not c.techniques.is_empty() and (c.main_tech != "" or not c.aux_tech.is_empty()):
		CongPhap.add_bonus_mods_numeric(c, gd, sheet.effective("can_cot", c), sheet.effective("ngo_tinh", c), sheet)
	if not c.capabilities.is_empty():
		sheet._add_capability_mods(c)
	if not c.tie_rows.is_empty():
		for row in c.tie_rows:
			sheet.add_mod_num(str(row.stat), float(row.value))
	if not c.quest_boons.is_empty():
		sheet._add_quest_boon_mods(c)
	if not c.interaction_buffs.is_empty():
		sheet._add_interaction_buff_mods(c)
	if db != null and c.sect_id != "":
		sheet._add_hall_mods_numeric(c, db, meta.hall_lut as Dictionary)
	if db != null and not c.equipped.is_empty():
		var non_fight: Dictionary = meta.non_fight_labels as Dictionary
		var ctrl_pair: Array = CombatPower._controlled_with_arts(c, gd, db, sheet)
		var ctrl: Dictionary = ctrl_pair[0] as Dictionary
		var used_arts: Array = ctrl_pair[1] as Array
		sheet._set_cached_control(c, ctrl, used_arts)
		if not used_arts.is_empty():
			var worn: Dictionary = {}
			var sums: Dictionary = sheet._num_sums
			var isums: Dictionary = sheet._item_num_sums
			var ucache: Dictionary = sheet._units_cache
			for raw_art in used_arts:
				var art: Dictionary = raw_art as Dictionary
				var named_v: Variant = art.get("named")
				if named_v is String and (named_v as String) != "":
					worn[named_v as String] = true
				var aff_v: Variant = art.get("affixes")
				if aff_v is Array and not (aff_v as Array).is_empty():
					for a in aff_v as Array:
						var ad: Dictionary = a as Dictionary
						var sc: Variant = ad.get("scope")
						if sc == null or (sc is Array and (sc as Array).is_empty()):
							var lst: String = ad.stat if ad.stat is String else str(ad.stat)
							if not _ARTIFACT_LOCAL_SET.has(lst) and non_fight.has(lst):
								var u_v: Variant = ucache.get(lst)
								var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(lst))
								var q: int = int(floorf(float(ad.value) * u + 1e-6))
								sums[lst] = int(sums.get(lst, 0)) + q
								isums[lst] = int(isums.get(lst, 0)) + q
				var mod_v: Variant = art.get("modifiers")
				if mod_v is Array and not (mod_v as Array).is_empty():
					for m in mod_v as Array:
						var md: Dictionary = m as Dictionary
						var sc: Variant = md.get("scope")
						if sc == null or (sc is Array and (sc as Array).is_empty()):
							var lst: String = md.key if md.key is String else str(md.key)
							if not _ARTIFACT_LOCAL_SET.has(lst) and non_fight.has(lst):
								var u_v: Variant = ucache.get(lst)
								var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(lst))
								var q: int = int(floorf(float(md.value) * u + 1e-6))
								sums[lst] = int(sums.get(lst, 0)) + q
								isums[lst] = int(isums.get(lst, 0)) + q
			if not worn.is_empty():
				sheet._add_set_lines_numeric(gd, worn, non_fight)
	if db != null and not c.beasts.is_empty():
		sheet._add_mount_mod(c, db)
	if c.sealing_exhaustion_seasons > 0:
		sheet._add_sealing_exhaustion_mod(c)
	if not held_fx.is_empty():
		for ename in held_fx:
			var e: Dictionary = fx_lib.get(str(ename).split(" (")[0], {})
			if e.is_empty() or e.get("not_run"):
				continue
			for f in e.get("sheet_from", []):
				sheet.add_mod_num(str(f.key), sheet.total(str(f.from)) * float(f.factor))
	if not way_fx.is_empty():
		for ename in way_fx:
			var ew: Dictionary = fx_lib.get(str(ename).split(" (")[0], {})
			if ew.is_empty() or ew.get("not_run"):
				continue
			for f in ew.get("sheet_from", []):
				sheet.add_mod_num(str(f.key), sheet.total(str(f.from)) * float(f.factor))
	if not mastery_fx.is_empty():
		for ename in mastery_fx:
			var em2: Dictionary = fx_lib.get(str(ename).split(" (")[0], {})
			if em2.is_empty() or em2.get("not_run"):
				continue
			for f in em2.get("sheet_from", []):
				sheet.add_mod_num(str(f.key), sheet.total(str(f.from)) * float(f.factor))
	sheet._building = false
	return sheet


## Fast combat-oriented StatSheet for [FighterCompiler] & [Diagrams.panel_payload]:
## skips source strings and Breakdown dict allocations while preserving exact [method total],
## [method total_except_kind] (for [constant KIND_ITEM]), [method effective], [method has_flag],
## [method has_held_effect], cached [method CombatPower.controlled], and pre-aggregated
## non-item [method scoped_lines] in deterministic sorted order.
static func build_combat(c: Character, gd: GameData, db: WorldDB = null, tree: DaoDoTree = null, edge_override: Variant = null) -> StatSheet:
	var sheet := StatSheet.new()
	_build_combat_pre_item_into(sheet, c, gd, db, tree, edge_override)
	sheet._apply_items_and_post_combat(c, gd, db)
	sheet._building = false
	return sheet


## Pre-item combat StatSheet snapshot (all Đạo Đồ, Công Pháp, traits, perks, capabilities, halls, ties,
## mount, sealing exhaustion — everything EXCEPT equipped items and post-item `sheet_from`).
## Pair with [method clone_and_apply_items] to evaluate candidate item swaps in O(equipped) time.
static func build_combat_pre_item(c: Character, gd: GameData, db: WorldDB = null, tree: DaoDoTree = null, edge_override: Variant = null) -> StatSheet:
	var sheet := StatSheet.new()
	_build_combat_pre_item_into(sheet, c, gd, db, tree, edge_override)
	sheet.scoped_lines()   # materialize once so all clones share the immutable sorted array
	sheet._building = false
	return sheet


## Clones a pre-item combat StatSheet and applies [param c]'s equipped items and post-item `sheet_from`
## Đạo Đồ lines (e.g. Hundred Refinements). Pure read-only on `self`.
func clone_and_apply_items(c: Character, gd: GameData, db: WorldDB) -> StatSheet:
	var copy := StatSheet.new()
	copy._gd = _gd
	copy._units_cache = _units_cache
	copy._t_min = _t_min
	copy._t_max = _t_max
	copy._has_t_bounds = _has_t_bounds
	copy._numeric = true
	copy._combat_mode = true
	copy._split_item_sums = true
	copy._building = true
	copy._num_sums = _num_sums.duplicate()
	copy._num_sums_no_item = _num_sums_no_item.duplicate()
	copy._held_effects = _held_effects
	copy._scoped = _scoped
	copy._scoped_sums = _scoped_sums
	copy._scoped_meta = _scoped_meta
	copy._scoped_built = _scoped_built
	copy._scoped_shared = true
	copy._apply_items_and_post_combat(c, gd, db)
	copy._building = false
	return copy


static func _build_combat_pre_item_into(sheet: StatSheet, c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree, edge_override: Variant) -> void:
	sheet._gd = gd
	sheet._numeric = true
	sheet._combat_mode = true
	sheet._building = true
	var meta: Dictionary = _gd_meta_for(gd)
	if gd != null:
		sheet._units_cache = meta.units as Dictionary
		sheet._t_min = float(meta.t_min)
		sheet._t_max = float(meta.t_max)
		sheet._has_t_bounds = true
	var els: Dictionary = c.linh_can.elements
	if els.size() >= 2:
		var cycle: PackedStringArray = meta.cycle
		var clen: int = cycle.size()
		var pair_count: int = 0
		for ci in clen:
			if els.has(cycle[ci]) and els.has(cycle[(ci + 1) % clen]):
				pair_count += 1
		if pair_count > 0:
			var u_cs: float = sheet._units("cultivation_speed_pct")
			var q_pair: int = int(floorf(float(meta.pair_pct) * u_cs + 1e-6))
			sheet._num_sums["cultivation_speed_pct"] = int(sheet._num_sums.get("cultivation_speed_pct", 0)) + pair_count * q_pair
	if not c.linh_can.variants.is_empty():
		for def in gd.variant_defs():
			if c.linh_can.variants.has(def.id):
				for line in c.linh_can.variant_lines(gd, str(def.id)):
					sheet.add_mod_num(str(line.stat), float(line.value))
	var held_fx: Array = []
	if tree != null:
		sheet._add_tree_mods_combat(c, gd, tree)
		held_fx = tree.held_effects(c)
		sheet._held_effects = held_fx
		if not held_fx.is_empty():
			var lib: Dictionary = meta.combat_effects as Dictionary
			for ename in held_fx:
				var e: Dictionary = lib.get(str(ename).split(" (")[0], {})
				if e.is_empty() or e.get("not_run"):
					continue
				for ln in e.get("lines", []):
					var sc: Variant = ln.get("scope", null)
					if sc == null or (sc is Array and (sc as Array).is_empty()):
						sheet.add_mod_num(str(ln.key), float(ln.value))
					else:
						sheet._add_scoped_combat(str(ln.key), float(ln.value), sc as Array)
	if not c.side_tree_ranks.is_empty():
		SideTree.add_mods_to_sheet(c, gd, db, sheet, SideTree.KIND_TECHNIQUE)
	# Đạo Đồ Cluster Mastery: O(1) empty fast-exit before Phase 7 CombatPower.controlled().
	# Held mastery effects join _held_effects so Phase 8 `sheet_from` in _apply_items_and_post_combat runs acyclically.
	if not c.dao_do_masteries.is_empty() and tree != null:
		DaoDoMastery.add_mods_combat(c, gd, tree, sheet)
		var mastery_fx_c: Array = DaoDoMastery.held_effects(c, gd)
		if not mastery_fx_c.is_empty():
			var added_mfx_c: Array = []
			if not sheet._held_effects.is_empty():
				sheet._held_effects = sheet._held_effects.duplicate()
			for mname in mastery_fx_c:
				if not sheet._held_effects.has(mname):
					sheet._held_effects.append(mname)
					added_mfx_c.append(mname)
			var lib_mc: Dictionary = meta.combat_effects as Dictionary
			for ename in added_mfx_c:
				var emc: Dictionary = lib_mc.get(str(ename).split(" (")[0], {})
				if emc.is_empty() or emc.get("not_run"):
					continue
				for ln in emc.get("lines", []):
					var sc: Variant = ln.get("scope", null)
					if sc == null or (sc is Array and (sc as Array).is_empty()):
						sheet.add_mod_num(str(ln.key), float(ln.value))
					else:
						sheet._add_scoped_combat(str(ln.key), float(ln.value), sc as Array)
	# The Way (#39, ADR-0016 Decision 5): O(1) empty fast-exit before Phase 7 CombatPower.controlled().
	# Way held effects join _held_effects so Phase 8 `sheet_from` in _apply_items_and_post_combat runs acyclically.
	if not c.way_nodes_open.is_empty():
		DaoWay.add_mods_combat(c, gd, sheet)
		var way_fx_c: Array = DaoWay.held_effects(c, gd)
		if not way_fx_c.is_empty():
			if not sheet._held_effects.is_empty():
				sheet._held_effects = sheet._held_effects.duplicate()
			for wname in way_fx_c:
				if not sheet._held_effects.has(wname):
					sheet._held_effects.append(wname)
			var lib_wc: Dictionary = meta.combat_effects as Dictionary
			for ename in way_fx_c:
				var ewc: Dictionary = lib_wc.get(str(ename).split(" (")[0], {})
				if ewc.is_empty() or ewc.get("not_run"):
					continue
				for ln in ewc.get("lines", []):
					var sc: Variant = ln.get("scope", null)
					if sc == null or (sc is Array and (sc as Array).is_empty()):
						sheet.add_mod_num(str(ln.key), float(ln.value))
					else:
						sheet._add_scoped_combat(str(ln.key), float(ln.value), sc as Array)
	if not c.perks.is_empty():
		ProgressionEdges.add_perk_mods(c, gd, sheet)
	var edge_on: bool = c.has_edge if edge_override == null else bool(edge_override)
	if edge_on:
		ProgressionEdges.add_protagonist_mods(c, gd, sheet)
	if not c.formations.is_empty():
		Formations.add_mods(c, gd, sheet, db)
	if not c.npc_traits.is_empty() and gd.registry.has_file(NpcTraits.FILE):
		NpcTraits.add_mods_numeric(gd, c.npc_traits, sheet, c.linh_can)
	if not c.tribulation_buffs.is_empty():
		sheet._add_tribulation_mods(c)
	if not c.techniques.is_empty() and (c.main_tech != "" or not c.aux_tech.is_empty()):
		CongPhap.add_bonus_mods_numeric(c, gd, sheet.effective("can_cot", c), sheet.effective("ngo_tinh", c), sheet)
	if not c.capabilities.is_empty():
		sheet._add_capability_mods(c)
	if not c.tie_rows.is_empty():
		for row in c.tie_rows:
			sheet.add_mod_num(str(row.stat), float(row.value))
	if not c.quest_boons.is_empty():
		sheet._add_quest_boon_mods(c)
	if not c.interaction_buffs.is_empty():
		sheet._add_interaction_buff_mods(c)
	if db != null and c.sect_id != "":
		sheet._add_hall_mods_numeric(c, db, meta.hall_lut as Dictionary)
	if db != null and not c.beasts.is_empty():
		sheet._add_mount_mod(c, db)
	if c.sealing_exhaustion_seasons > 0:
		sheet._add_sealing_exhaustion_mod(c)
	sheet._num_sums_no_item = sheet._num_sums.duplicate()
	sheet._split_item_sums = true


func _apply_items_and_post_combat(c: Character, gd: GameData, db: WorldDB) -> void:
	if db != null and not c.equipped.is_empty():
		var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
		var ctrl: Dictionary = CombatPower.controlled(c, gd, db, self)
		_set_cached_control(c, ctrl)
		var used: Array = ctrl.used
		if not used.is_empty():
			_add_set_lines_combat(gd, db, used, labels)
			for item_id in used:
				var art: Dictionary = db.get_record("items", item_id)
				for line in ItemStats.lines(art):
					var lst: String = str(line.stat)
					if not _ARTIFACT_LOCAL_SET.has(lst) and labels.has(lst) and not labels[lst].get("fight_only", false):
						_add_item_mod_num(lst, float(line.value))
	if not c.side_tree_ranks.is_empty():
		SideTree.add_mods_to_sheet(c, gd, db, self, SideTree.KIND_ITEM)
	if not _held_effects.is_empty():
		var lib: Dictionary = gd.file("combat_effects").get("effects", {})
		for ename in _held_effects:
			var e: Dictionary = lib.get(str(ename).split(" (")[0], {})
			if e.is_empty() or e.get("not_run"):
				continue
			for f in e.get("sheet_from", []):
				add_mod_num(str(f.key), total(str(f.from)) * float(f.factor))


func _add_tree_mods_combat(c: Character, gd: GameData, tree: DaoDoTree) -> void:
	var scales: Dictionary = {}
	var lc: LinhCan = c.linh_can
	var fx: Dictionary = gd.element_effects()
	var parents: Dictionary = gd.attributes().linh_can.get("variant_parents", {})
	var gate_checked: bool = false
	var gate: bool = false
	var nodes_map: Dictionary = tree.nodes
	var sums: Dictionary = _num_sums
	var ucache: Dictionary = _units_cache
	var s_sums: Dictionary = _scoped_sums
	var s_meta: Dictionary = _scoped_meta
	for a in c.tree_nodes:
		var nd_v: Variant = nodes_map.get(int(a))
		if nd_v == null:
			continue
		var nd: Dictionary = nd_v as Dictionary
		if not nd.has("mods"):
			continue
		var mods_arr: Array = nd.mods
		if mods_arr.is_empty():
			continue
		var ak: String = str(nd.get("area", "exact"))
		var scale: float
		if scales.has(ak):
			scale = float(scales[ak])
		else:
			if int(nd.get("area_kind", DaoDoTree.AREA_EXACT)) == DaoDoTree.AREA_CHAOS and not gate_checked:
				gate = tree.gate_open(lc, gd)
				gate_checked = true
			scale = tree._node_scale_cached(nd, lc, gd, fx, parents, gate)
			scales[ak] = scale
		for m in mods_arr:
			var st: String = str(m.stat)
			var u_v: Variant = ucache.get(st)
			var u: float = float(u_v) if u_v != null else (1.0 / gd.stat_precision(st))
			var q: int = int(floorf(float(m.value) * scale * u + 1e-6))
			var sc: Variant = m.get("scope", null)
			if sc == null or (sc is Array and (sc as Array).is_empty()):
				sums[st] = int(sums.get(st, 0)) + q
			elif q != 0:
				var sc_arr: Array = sc as Array
				var sk: String = scope_key(st, sc_arr)
				if s_sums.has(sk):
					s_sums[sk] = int(s_sums[sk]) + q
				else:
					s_sums[sk] = q
					s_meta[sk] = [st, sc_arr]
				_scoped_built = false


func _add_scoped_combat(stat: String, value: float, scope: Array) -> void:
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	if q == 0:
		return
	if _scoped_shared:
		_scoped_sums = _scoped_sums.duplicate()
		_scoped_meta = _scoped_meta.duplicate()
		_scoped_shared = false
	var sk: String = scope_key(stat, scope)
	if _scoped_sums.has(sk):
		_scoped_sums[sk] = int(_scoped_sums[sk]) + q
	else:
		_scoped_sums[sk] = q
		_scoped_meta[sk] = [stat, scope.duplicate()]
	_scoped_built = false


func _add_item_mod_num(stat: String, value: float) -> void:
	var u: float = _units(stat)
	_num_sums[stat] = int(_num_sums.get(stat, 0)) + int(floorf(value * u + 1e-6))


func _add_item_mod_num_numeric(stat: String, value: float) -> void:
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	_num_sums[stat] = int(_num_sums.get(stat, 0)) + q
	_item_num_sums[stat] = int(_item_num_sums.get(stat, 0)) + q
	if not _building and _CONTROL_STATS.has(stat):
		_cached_control = null


func _add_set_lines_numeric(gd: GameData, worn: Dictionary, non_fight: Dictionary) -> void:
	var data: Dictionary = gd.file("items_sets")
	var sets_v: Variant = data.get("sets")
	if not (sets_v is Array) or (sets_v as Array).is_empty():
		return
	var need: int = int(Dictionary(data.get("constants", {})).get("set_bonus_min_pieces", 2))
	for s in sets_v as Array:
		var sd: Dictionary = s as Dictionary
		var n: int = 0
		for pc in sd.pieces:
			if worn.has(str(pc)):
				n += 1
		if n < need:
			continue
		for b in sd.get("bonuses", []):
			var bd: Dictionary = b as Dictionary
			if n < int(bd.get("pieces", need)):
				continue
			for line in bd.get("modifiers", []):
				var ld: Dictionary = line as Dictionary
				var sc: Variant = ld.get("scope", null)
				if sc != null and sc is Array and not (sc as Array).is_empty():
					continue
				var stat: String = str(ld.key)
				if non_fight.has(stat):
					_add_item_mod_num_numeric(stat, float(ld.value))


func _add_set_lines_combat(gd: GameData, db: WorldDB, used: Array, labels: Dictionary) -> void:
	var worn := {}
	for item_id in used:
		var named: String = str(db.get_record("items", item_id).get("named", ""))
		if named != "":
			worn[named] = true
	if worn.is_empty():
		return
	var data: Dictionary = gd.file("items_sets")
	if data.get("sets", []).is_empty():
		return
	var need: int = int(data.get("constants", {}).get("set_bonus_min_pieces", 2))
	for s in data.sets:
		var n: int = 0
		for pc in s.pieces:
			if worn.has(str(pc)):
				n += 1
		if n < need:
			continue
		for b in s.get("bonuses", []):
			if n < int(b.get("pieces", need)):
				continue
			for line in b.get("modifiers", []):
				var sc: Variant = line.get("scope", null)
				if sc != null and sc is Array and not (sc as Array).is_empty():
					continue
				var stat: String = str(line.key)
				if labels.has(stat) and not labels[stat].get("fight_only", false):
					_add_item_mod_num(stat, float(line.value))


## Fast integer-grid accumulator for numeric-only sheets (identical quantization to add_mod + _sum).
func add_mod_num(stat: String, value: float) -> void:
	var u: float = _units(stat)
	var q: int = int(floorf(value * u + 1e-6))
	_num_sums[stat] = int(_num_sums.get(stat, 0)) + q
	if _split_item_sums:
		_num_sums_no_item[stat] = int(_num_sums_no_item.get(stat, 0)) + q
	if not _building and _CONTROL_STATS.has(stat):
		_cached_control = null


## Collects all modifiers for [param c]. [param db] resolves item ids; [param tree] may be null.
## [param edge_override] optionally overrides [member Character.has_edge] when non-null (testing/preview).
static func build(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree, edge_override: Variant = null) -> StatSheet:
	var sheet := StatSheet.new()
	sheet._gd = gd
	sheet._building = true
	if gd != null:
		sheet._units_cache = _units_map_for(gd)
	var pair_pct: float = float(gd.attributes().linh_can.pair_bonus_pct)
	for pair in c.linh_can.generating_pairs(gd):
		sheet.add_mod("Tương sinh: %s → %s" % [gd.element_name(pair.from), gd.element_name(pair.to)], "cultivation_speed_pct", pair_pct)
	if not c.linh_can.variants.is_empty():
		for def in gd.variant_defs():
			if c.linh_can.variants.has(def.id):
				for line in c.linh_can.variant_lines(gd, str(def.id)):
					sheet.add_mod("Biến dị: %s" % def.name, str(line.stat), float(line.value))
	var held_fx: Array = []
	if tree != null:
		tree.add_mods_to_sheet(c, gd, sheet)
		held_fx = tree.held_effects(c)
		sheet._held_effects = held_fx
		if not held_fx.is_empty():
			sheet._add_tree_effect_lines_list(held_fx)
	if not c.side_tree_ranks.is_empty():
		SideTree.add_mods_to_sheet(c, gd, db, sheet)
	# Đạo Đồ Cluster Mastery: O(1) empty fast-exit before Phase 7 CombatPower.controlled()
	# so Mastery than_thuc_pct, than_hon, and artifact_slots apply cleanly to artifact control.
	var mastery_fx: Array = []
	if not c.dao_do_masteries.is_empty() and tree != null:
		DaoDoMastery.add_mods_to_sheet(c, gd, tree, sheet)
		var raw_mfx_b: Array = DaoDoMastery.held_effects(c, gd)
		if not raw_mfx_b.is_empty():
			if not sheet._held_effects.is_empty():
				sheet._held_effects = sheet._held_effects.duplicate()
			for mname in raw_mfx_b:
				if not sheet._held_effects.has(mname):
					sheet._held_effects.append(mname)
					mastery_fx.append(mname)
			if not mastery_fx.is_empty():
				sheet._add_mastery_effect_lines_list(mastery_fx)
	# The Way (#39, ADR-0016 Decision 5): O(1) empty fast-exit. Plain Way stat lines (including
	# than_thuc_pct on Kiếm/Hồn/Càn Khôn) & static Way Effect lines run before Phase 7 CombatPower.controlled()
	# so artifact control stays 100% acyclic; Way Effect `sheet_from` post-pass runs in Phase 8 below.
	var way_fx: Array = []
	if not c.way_nodes_open.is_empty():
		DaoWay.add_mods_to_sheet(c, gd, sheet)
		way_fx = DaoWay.held_effects(c, gd)
		if not way_fx.is_empty():
			if not sheet._held_effects.is_empty():
				sheet._held_effects = sheet._held_effects.duplicate()
			for wname in way_fx:
				if not sheet._held_effects.has(wname):
					sheet._held_effects.append(wname)
			sheet._add_way_effect_lines_list(way_fx)
	ProgressionEdges.add_perk_mods(c, gd, sheet)
	var edge_on: bool = c.has_edge if edge_override == null else bool(edge_override)
	if edge_on:
		ProgressionEdges.add_protagonist_mods(c, gd, sheet)
	Formations.add_mods(c, gd, sheet, db)
	sheet._add_trait_mods(c)
	if not c.tribulation_buffs.is_empty():
		sheet._add_tribulation_mods(c)
	# Physique and comprehension may be raised by anything above (including talent tiers), so techniques come after them.
	for line in CongPhap.bonus_lines(c, gd, sheet.effective("can_cot", c), sheet.effective("ngo_tinh", c)):
		sheet.add_mod(line.source, line.stat, line.value)
	if not c.capabilities.is_empty():
		sheet._add_capability_mods(c)
	if not c.tie_rows.is_empty():
		sheet._add_tie_mods(c)
	if not c.quest_boons.is_empty():
		sheet._add_quest_boon_mods(c)
	if not c.interaction_buffs.is_empty():
		sheet._add_interaction_buff_mods(c)
	if db != null and c.sect_id != "":
		sheet._add_hall_mods(c, db)
	# Last, because control is limited by thần thức, which everything above can raise. No affix
	# touches thần thức, so reading it here is not circular (item-database.md rule 11).
	if db != null and not c.equipped.is_empty():
		# Named pieces may carry combat keys (art speed, crit) the game does not run yet; they stay on the record.
		var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
		var ctrl: Dictionary = CombatPower.controlled(c, gd, db, sheet)
		sheet._set_cached_control(c, ctrl)
		var used: Array = ctrl.used
		if not used.is_empty():
			sheet._add_set_lines(gd, db, used, labels)
			for item_id in used:
				var art: Dictionary = db.get_record("items", item_id)
				for line in ItemStats.lines(art):
					if not _ARTIFACT_LOCAL_SET.has(line.stat) and labels.has(line.stat) and not labels[line.stat].get("fight_only", false):
						sheet.add_mod("Pháp bảo: %s" % art.get("name", "?"), line.stat, line.value, KIND_ITEM)
	if db != null and not c.beasts.is_empty():
		sheet._add_mount_mod(c, db)
	if c.sealing_exhaustion_seasons > 0:
		sheet._add_sealing_exhaustion_mod(c)
	if not held_fx.is_empty():
		sheet._add_tree_effect_from_list(held_fx)
	if not way_fx.is_empty():
		sheet._add_way_effect_from_list(way_fx)
	if not mastery_fx.is_empty():
		sheet._add_mastery_effect_from_list(mastery_fx)
	sheet._building = false
	return sheet


## Item Database rule 22 (2026-11-26): each set's modifiers while set_bonus_min_pieces distinct pieces of it are
## worn (counted from the pieces that count under rule 11), as item lines under "Bộ: <name> (n/N)", so the
## Breakdown shows the set and its count. The full-set Effect reaches fights through the build file (BuildFileCompiler).
func _add_set_lines(gd: GameData, db: WorldDB, used: Array, labels: Dictionary) -> void:
	var worn := {}
	for item_id in used:
		var named: String = str(db.get_record("items", item_id).get("named", ""))
		if named != "":
			worn[named] = true
	if worn.is_empty():
		return
	var data: Dictionary = gd.file("items_sets")
	if data.get("sets", []).is_empty():
		return
	var need: int = int(data.get("constants", {}).get("set_bonus_min_pieces", 2))
	for s in data.sets:
		var n: int = 0
		for pc in s.pieces:
			if worn.has(str(pc)):
				n += 1
		if n < need:
			continue
		var src: String = "Bộ: %s (%d/%d)" % [str(s.get("name", s.id)), n, s.pieces.size()]
		for b in s.get("bonuses", []):
			if n < int(b.get("pieces", need)):
				continue
			for line in b.get("modifiers", []):
				var stat: String = str(line.key)
				if labels.has(stat) and not labels[stat].get("fight_only", false):
					add_mod(src, stat, float(line.value), KIND_ITEM, Array(line.get("scope", [])))


## NPC Traits rule 5: each held trait's stat rows (a personality trait's or calling's boon and cost; a fate-given or
## gained trait's rows), under the source "<kind>: <name>" (tính tình, nghề nghiệp, bẩm sinh, hậu thiên).
## NPC Relationships rule 15a: the hook pass's rows from ties (a master, a đạo lữ), under the source "Quan hệ: ...".
## Provinces Stage 4 (design/quick-specs/province-building-catalogue.md): the sect halls at the member's sect seat:
## member_stats for every member, seat_stats while the member is at the seat, a level at a time (source "Sect hall: ...").
func _add_hall_mods_numeric(c: Character, db: WorldDB, hall_lut: Dictionary) -> void:
	if c.sect_id == "":
		return
	var s: Dictionary = db.get_record("sects", c.sect_id)
	if s.is_empty():
		return
	var halls_v: Variant = s.get("halls")
	if not (halls_v is Dictionary) or (halls_v as Dictionary).is_empty():
		return
	var halls: Dictionary = halls_v as Dictionary
	var at_seat: bool = c.location_id == str(s.get("hq_place_id", ""))
	var fast_sum: bool = _numeric and _building and not _split_item_sums
	var sums: Dictionary = _num_sums
	var ucache: Dictionary = _units_cache
	for k in halls:
		var entry_v: Variant = hall_lut.get(k if k is String else str(k))
		if entry_v == null:
			continue
		var entry: Array = entry_v as Array
		var lv: float = float(halls[k])
		var m_stats: PackedStringArray = entry[0]
		var m_vals: PackedFloat64Array = entry[1]
		if fast_sum:
			for i in m_stats.size():
				var st: String = m_stats[i]
				var u_v: Variant = ucache.get(st)
				var u: float = float(u_v) if u_v != null else (1.0 / _gd.stat_precision(st))
				sums[st] = int(sums.get(st, 0)) + int(floorf(m_vals[i] * lv * u + 1e-6))
		else:
			for i in m_stats.size():
				add_mod_num(m_stats[i], m_vals[i] * lv)
		if at_seat:
			var s_stats: PackedStringArray = entry[2]
			var s_vals: PackedFloat64Array = entry[3]
			if fast_sum:
				for i in s_stats.size():
					var st: String = s_stats[i]
					var u_v: Variant = ucache.get(st)
					var u: float = float(u_v) if u_v != null else (1.0 / _gd.stat_precision(st))
					sums[st] = int(sums.get(st, 0)) + int(floorf(s_vals[i] * lv * u + 1e-6))
			else:
				for i in s_stats.size():
					add_mod_num(s_stats[i], s_vals[i] * lv)


func _add_hall_mods(c: Character, db: WorldDB) -> void:
	if _numeric:
		_add_hall_mods_numeric(c, db, _gd_meta_for(_gd).hall_lut as Dictionary)
		return
	if c.sect_id == "":
		return
	var s: Dictionary = db.get_record("sects", c.sect_id)
	if s.is_empty():
		return
	var halls: Dictionary = s.get("halls", {})
	if halls.is_empty():
		return
	var at_seat: bool = c.location_id == str(s.get("hq_place_id", ""))
	var kinds: Dictionary = _gd.file(ProvinceBuildings.FILE).get("kinds", {})
	for k in halls:
		var ks: String = str(k)
		var kd: Dictionary = kinds.get(ks, {})
		var lv: float = float(halls[k])
		var src: String = "Sect hall: %s" % str(kd.get("name_vi", kd.get("name", ks)))
		var ms_v: Variant = kd.get("member_stats")
		if ms_v is Dictionary:
			var ms: Dictionary = ms_v as Dictionary
			for stat in ms:
				add_mod(src, str(stat), float(ms[stat]) * lv)
		if at_seat:
			var ss_v: Variant = kd.get("seat_stats")
			if ss_v is Dictionary:
				var ss: Dictionary = ss_v as Dictionary
				for stat in ss:
					add_mod(src, str(stat), float(ss[stat]) * lv)


func _add_tie_mods(c: Character) -> void:
	var label := {"master": "sư phụ", "dao_lu": "đạo lữ"}
	for row in c.tie_rows:
		add_mod("Quan hệ: %s" % label.get(str(row.get("source", "")), str(row.get("source", ""))), str(row.stat), float(row.value), KIND_TIE)


## Template Quests (#31): applies lasting stat boons stored in [member Character.quest_boons]
## under source "Ủy thác: <title>" with kind [constant KIND_QUEST_BOON] (AC-QS-71).
func _add_quest_boon_mods(c: Character) -> void:
	for raw in c.quest_boons:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var title: String = str(row.get("title", row.get("quest_id", "Ủy thác")))
		var src: String = title if title.begins_with("Ủy thác:") else ("Ủy thác: %s" % title)
		for m in Array(row.get("mods", [])):
			if m is Dictionary:
				var st: String = str((m as Dictionary).get("stat", ""))
				var val: float = float((m as Dictionary).get("value", 0.0))
				if st != "" and val != 0.0:
					add_mod(src, st, val, KIND_QUEST_BOON)


## NPC Interaction & Dialogue (#30): applies active temporary seasonal buffs stored in [member Character.interaction_buffs].
func _add_interaction_buff_mods(c: Character) -> void:
	for raw in c.interaction_buffs:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var st: String = str(row.get("stat", ""))
		var val: float = float(row.get("value", 0.0))
		if st != "" and val != 0.0:
			add_mod(str(row.get("source", "Giao tế")), st, val, KIND_INTERACTION)


## Heavenly Tribulation (#22): applies lasting buffs (e.g. tribulation_tempered, 60 W) stored in
## [member Character.tribulation_buffs], preserving their source key for Breakdown & save/reload (AC-TK-49).
func _add_tribulation_mods(c: Character) -> void:
	for raw in c.tribulation_buffs:
		if not (raw is Dictionary):
			continue
		var row: Dictionary = raw as Dictionary
		var src: String = str(row.get("source", "tribulation_tempered"))
		for m in Array(row.get("mods", [])):
			if m is Dictionary:
				var st: String = str((m as Dictionary).get("stat", ""))
				var val: float = float((m as Dictionary).get("value", 0.0))
				if st != "" and val != 0.0:
					add_mod(src, st, val, KIND_TRIBULATION)


func _add_trait_mods(c: Character) -> void:
	if c.npc_traits.is_empty() or not _gd.registry.has_file(NpcTraits.FILE):
		return
	for row in NpcTraits.stat_rows(_gd, {"npc_traits": c.npc_traits}, c.linh_can):
		add_mod(str(row.source), str(row.stat), float(row.value), "", Array(row.get("scope", [])))


## The plain lines of the Đạo Đồ Effects the character holds (their closings: maximum health -15 %, art speed -20 %;
## combat_effects.json "lines"), under the source "Đạo Đồ: <Effect>". An Effect whose host is outside fights
## (not_run) adds nothing. ADR-0004 decision 3.
func _add_tree_effect_lines(c: Character, tree: DaoDoTree) -> void:
	_add_tree_effect_lines_list(tree.held_effects(c))


func _add_tree_effect_lines_list(held_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	for name in held_fx:
		var e: Dictionary = lib.get(str(name).split(" (")[0], {})
		if e.is_empty() or e.get("not_run"):
			continue
		for ln in e.get("lines", []):
			add_mod("Đạo Đồ: %s" % name, str(ln.key), float(ln.value), KIND_TREE, Array(ln.get("scope", [])))


## Lines computed from another stat after every other source (Hundred Refinements: half your artifact power counts as
## attack; combat_effects.json "sheet_from").
func _add_tree_effect_from(c: Character, tree: DaoDoTree) -> void:
	_add_tree_effect_from_list(tree.held_effects(c))


func _add_tree_effect_from_list(held_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	for name in held_fx:
		var e: Dictionary = lib.get(str(name).split(" (")[0], {})
		for f in e.get("sheet_from", []):
			add_mod("Đạo Đồ: %s" % name, str(f.key), total(str(f.from)) * float(f.factor), KIND_TREE)


## Static "lines" of held Way Effects in combat_effects.json (ADR-0016 Decision 5, KIND_WAY).
func _add_way_effect_lines_list(way_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	for name in way_fx:
		var e: Dictionary = lib.get(str(name).split(" (")[0], {})
		if e.is_empty() or e.get("not_run"):
			continue
		for ln in e.get("lines", []):
			add_mod("The Way: %s" % name, str(ln.key), float(ln.value), KIND_WAY, Array(ln.get("scope", [])))


## Phase 8 post-item `sheet_from` lines of held Way Effects (ADR-0016 Decision 5, KIND_WAY).
func _add_way_effect_from_list(way_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	for name in way_fx:
		var e: Dictionary = lib.get(str(name).split(" (")[0], {})
		if e.is_empty() or e.get("not_run"):
			continue
		for f in e.get("sheet_from", []):
			add_mod("The Way: %s" % name, str(f.key), total(str(f.from)) * float(f.factor), KIND_WAY)


## Static "lines" of held Đạo Đồ Cluster Mastery Effects in combat_effects.json (KIND_TREE).
func _add_mastery_effect_lines_list(mastery_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	for name in mastery_fx:
		var e: Dictionary = lib.get(str(name).split(" (")[0], {})
		if e.is_empty() or e.get("not_run"):
			continue
		for ln in e.get("lines", []):
			add_mod("Đạo Đồ Mastery: %s" % name, str(ln.key), float(ln.value), KIND_TREE, Array(ln.get("scope", [])))


## Phase 8 post-item `sheet_from` lines of held Đạo Đồ Cluster Mastery Effects (KIND_TREE).
func _add_mastery_effect_from_list(mastery_fx: Array) -> void:
	var lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	for name in mastery_fx:
		var e: Dictionary = lib.get(str(name).split(" (")[0], {})
		if e.is_empty() or e.get("not_run"):
			continue
		for f in e.get("sheet_from", []):
			add_mod("Đạo Đồ Mastery: %s" % name, str(f.key), total(str(f.from)) * float(f.factor), KIND_TREE)


## Capabilities hosted by this sheet: #2, #4, #13, #17, and #25 (rules 17-18; talismans.md Rule 7; spirit-beasts.md Rule 11).
func _add_capability_mods(c: Character) -> void:
	if c.has_capability(2):
		add_mod("Thần Thức Phân Hóa", "than_thuc_pct", float(_gd.capability(2).params.than_thuc_pct))
	if c.has_capability(4) and int(roundf(c.vitality * 1000.0)) < 300:
		add_mod("Huyết Ngự Linh", "attack_pct", -20.0)
	if c.has_capability(13):
		var cap13: Dictionary = _gd.capability(13)
		var keep_pts: float = float(cap13.get("params", {}).get("talisman_keep_pct", 30.0))
		add_mod(str(cap13.get("name", "Phù Lục Bất Tận")), "talisman_keep_pct", keep_pts)
	if c.has_capability(17):
		var cap17: Dictionary = _gd.capability(17)
		var slot_delta: float = float(cap17.get("params", {}).get("bonus_slots", -1.0))
		add_mod(str(cap17.get("name", "Thú Hồn Hợp Thể")), "bonus_slots", slot_delta)
	if c.has_capability(25):
		var hd: Dictionary = _gd.attributes().derived.heart_demon_strength
		add_mod("Tâm Ma Hóa Lực", "qi_deviation_pct", float(hd.deviation_pct))
		if c.tam_ma > float(hd.threshold):
			add_mod("Tâm Ma Hóa Lực", "attack_pct", c.tam_ma / float(hd.divisor))


## Spirit Beasts Rule 6 (AC-SB-06): non-stacking travel_speed_pct from the single highest living
## owned "mount" beast that is uninjured and loyal (Active or Benched). Pure read (never mutates db).
func _add_mount_mod(c: Character, db: WorldDB) -> void:
	if _gd == null or _gd.registry == null or not _gd.registry.has_file("creatures_linh_thu"):
		return
	var best: Dictionary = BeastKeeper.best_mount(c, _gd, db)
	if not best.is_empty() and float(best.bonus_pct) > 0.0:
		add_mod("Tọa kỵ: %s" % str(best.name), "travel_speed_pct", float(best.bonus_pct))


## Talismans Rule 5d (AC-TL-12a): active Sealing Exhaustion penalty on `cultivation_speed_pct`
## (data-driven from `crafting_talismans.json` `phu_bao.exhaustion_cultivation_speed_pct`, `-30%`).
func _add_sealing_exhaustion_mod(c: Character) -> void:
	if c == null or c.sealing_exhaustion_seasons <= 0:
		return
	var pen: float = -30.0
	if _gd != null and _gd.registry != null and _gd.registry.has_file(Talismans.CONFIG_FILE):
		var pb_cfg: Dictionary = _gd.file(Talismans.CONFIG_FILE).get("phu_bao", {})
		pen = float(pb_cfg.get("exhaustion_cultivation_speed_pct", -30.0))
	if pen != 0.0:
		add_mod("Sealing Exhaustion (%d seasons)" % c.sealing_exhaustion_seasons, "cultivation_speed_pct", pen)


## Adds one modifier, quantized to its key's grid. [param kind] marks tree or perk sources. A non-empty
## [param scope] keeps the line out of the totals ([method scoped_lines]).
func add_mod(source: String, stat: String, value: float, kind: String = "", scope: Array = []) -> void:
	if _combat_mode:
		if not scope.is_empty():
			if kind != KIND_ITEM:
				_add_scoped_combat(stat, value, scope)
			return
		if kind == KIND_ITEM and _split_item_sums:
			_add_item_mod_num(stat, value)
			if not _building and _CONTROL_STATS.has(stat):
				_cached_control = null
		else:
			add_mod_num(stat, value)
		return
	if _numeric:
		if scope.is_empty():
			if kind == KIND_ITEM:
				_add_item_mod_num_numeric(stat, value)
			else:
				add_mod_num(stat, value)
		return
	if not _building and _CONTROL_STATS.has(stat):
		_cached_control = null
	if not scope.is_empty():
		_scoped.append({"source": source, "stat": stat, "value": _quantize(stat, value), "kind": kind, "scope": scope.duplicate()})
		return
	if not _mods.has(stat):
		_mods[stat] = []
	_mods[stat].append({"source": source, "value": _quantize(stat, value), "kind": kind})


## Total of a stat, after any cap or ceiling that applies to it.
func total(stat: String) -> float:
	if _numeric:
		if stat == "stealth" and has_held_effect(DaoDoTree.EFFECT_SUN_NEVER_SETS):
			return 0.0
		var nv: Variant = _num_sums.get(stat)
		if nv == null:
			return 0.0
		var u_v: Variant = _units_cache.get(stat)
		var u: float = float(u_v) if u_v != null else (_units(stat))
		return float(int(nv)) / u
	if stat == "stealth" and has_held_effect(DaoDoTree.EFFECT_SUN_NEVER_SETS):
		return 0.0
	var list: Variant = _mods.get(stat)
	if list == null:
		return 0.0
	var arr: Array = list as Array
	if arr.is_empty():
		return 0.0
	if stat == "breakthrough_chance":
		return tree_breakthrough() + other_breakthrough() + perk_breakthrough()
	var k: float = _curve(stat)
	if k > 0.0:
		var pos: float = positive(stat)
		return (k * log(1.0 + pos / k) if pos > 0.0 else 0.0) + negative(stat)
	var ceiling: float = _ceiling(stat)
	if ceiling >= 0.0:
		return minf(positive(stat), ceiling) + negative(stat)
	var units: float = _units(stat)
	var t: int = 0
	for m in arr:
		t += int(roundf(float(m.value) * units))
	return float(t) / units


## max(0, 1 + total / 100): the single multiplier of a _pct key.
func mult(stat: String) -> float:
	return maxf(0.0, 1.0 + total(stat) / 100.0)


## A stat's total without the modifiers of one kind (no ceiling applied).
func total_except_kind(stat: String, kind: String) -> float:
	if _combat_mode and kind == KIND_ITEM:
		var nv: Variant = _num_sums_no_item.get(stat) if _split_item_sums else _num_sums.get(stat)
		if nv == null:
			return 0.0
		return float(int(nv)) / _units(stat)
	if _numeric and kind == KIND_ITEM:
		var nv2: Variant = _num_sums.get(stat)
		if nv2 == null:
			return 0.0
		var iv: int = int(_item_num_sums.get(stat, 0))
		return float(int(nv2) - iv) / _units(stat)
	var list: Variant = _mods.get(stat)
	if list == null:
		return 0.0
	var units: float = _units(stat)
	var t: int = 0
	for m in list as Array:
		if str(m.kind) != kind:
			t += int(roundf(float(m.value) * units))
	return float(t) / units


## Sum of a stat's positive modifiers.
func positive(stat: String) -> float:
	var list: Variant = _mods.get(stat)
	if list == null:
		return 0.0
	var units: float = _units(stat)
	var t: int = 0
	for m in list as Array:
		var v: float = float(m.value)
		if v > 0.0:
			t += int(roundf(v * units))
	return float(t) / units


## Sum of a stat's negative modifiers.
func negative(stat: String) -> float:
	var list: Variant = _mods.get(stat)
	if list == null:
		return 0.0
	var units: float = _units(stat)
	var t: int = 0
	for m in list as Array:
		var v: float = float(m.value)
		if v < 0.0:
			t += int(roundf(v * units))
	return float(t) / units


## The tree's share of breakthrough_chance on its curve (percentage points): k * ln(1 + raw / k), Đạo Đồ Formulas F.
func tree_breakthrough() -> float:
	var raw: float = tree_breakthrough_raw()
	if _gd == null or raw <= 0.0:
		return raw
	var k: float = float(_gd.dao_do_config().tree_breakthrough_k)
	return k * log(1.0 + raw / k)


## The tree's summed breakthrough_chance before the curve (percentage points).
func tree_breakthrough_raw() -> float:
	var list: Variant = _mods.get("breakthrough_chance")
	if list == null:
		return 0.0
	var units: float = _units("breakthrough_chance")
	var t: int = 0
	for m in list as Array:
		if str(m.kind) == KIND_TREE:
			t += int(roundf(float(m.value) * units))
	return float(t) / units


## Every scoped line, in the order added: {source, stat, value, kind, scope}.
## On [method build_combat] sheets, returns pre-aggregated non-item rows in deterministic sorted key order.
func scoped_lines() -> Array:
	if _combat_mode:
		if not _scoped_built:
			var keys: Array = _scoped_sums.keys()
			keys.sort()
			var out: Array = []
			for sk in keys:
				var q: int = int(_scoped_sums[sk])
				if q == 0:
					continue
				var meta: Array = _scoped_meta[sk]
				var st: String = meta[0]
				out.append({"source": "", "stat": st, "value": float(q) / _units(st), "kind": "", "scope": meta[1]})
			_scoped = out
			_scoped_built = true
		return _scoped
	return _scoped


## Scoped lines of one stat.
func scoped(stat: String) -> Array:
	var out: Array = []
	for m in scoped_lines():
		if str(m.stat) == stat:
			out.append(m)
	return out


## Destiny perks' share of breakthrough_chance (percentage points).
func perk_breakthrough() -> float:
	var list: Variant = _mods.get("breakthrough_chance")
	if list == null:
		return 0.0
	var units: float = _units("breakthrough_chance")
	var t: int = 0
	for m in list as Array:
		if str(m.kind) == KIND_PERK:
			t += int(roundf(float(m.value) * units))
	return float(t) / units


## Everything else on breakthrough_chance (percentage points).
func other_breakthrough() -> float:
	var list: Variant = _mods.get("breakthrough_chance")
	if list == null:
		return 0.0
	var units: float = _units("breakthrough_chance")
	var t: int = 0
	for m in list as Array:
		var mk: String = str(m.kind)
		if mk != KIND_TREE and mk != KIND_PERK:
			t += int(roundf(float(m.value) * units))
	return float(t) / units


## Individual modifiers for a stat.
func sources(stat: String) -> Array:
	return _mods.get(stat, [])


## Itemized [Breakdown] of every modifier contributing to [param stat] on this sheet.
## Preserves signed unclamped totals for downstream formulas (such as [code]talisman_success[/code],
## [code]talisman_keep_pct[/code], and [code]talisman_ink_pct[/code]) without mutating [GameData].
func explain(stat: String, label: String = "") -> Breakdown:
	var title: String = label if label != "" else (_gd.stat_name(stat) if _gd != null else stat)
	var b := Breakdown.new(title)
	b.base("Base", 0.0)
	for m in sources(stat):
		b.add(str(m.source), float(m.value))
	if stat == "stealth" and has_held_effect(DaoDoTree.EFFECT_SUN_NEVER_SETS):
		b.clamp_to(0.0, 0.0, "Đạo Đồ: Sun That Never Sets (Bất Lạc Nhật)", "ceil")
	return b


## True if any source grants a positive flag-style stat (e.g. "single_artifact").
func has_flag(stat: String) -> bool:
	return total(stat) > 0.0


## True iff this sheet recorded a held Đạo Đồ keystone/crown Effect whose base name matches
## [param effect_name] (e.g. "Spirit Garden", stripping any parenthesized Hán-Việt suffix).
func has_held_effect(effect_name: String) -> bool:
	for ename in _held_effects:
		var s: String = str(ename)
		if s == effect_name or s.split(" (")[0] == effect_name:
			return true
	return false


## Every stat key that has at least one modifier.
func stat_keys() -> Array:
	var keys: Array = _num_sums.keys() if _numeric else _mods.keys()
	keys.sort()
	return keys


## Effective thiên phú: base value plus flat bonuses from the sheet, clamped.
func effective(thien_phu_id: String, c: Character) -> float:
	if _has_t_bounds:
		return clampf(float(c.base_stat(thien_phu_id)) + total(thien_phu_id), _t_min, _t_max)
	return clampf(float(c.base_stat(thien_phu_id)) + total(thien_phu_id), _talent_min(), _talent_max())


## Breakdown of an effective thiên phú.
func explain_thien_phu(thien_phu_id: String, c: Character, label: String) -> Breakdown:
	var b := Breakdown.new(label)
	b.base("Thiên phú (innate)", float(c.base_stat(thien_phu_id)))
	for m in sources(thien_phu_id):
		b.add(m.source, float(m.value))
	b.clamp_to(_talent_min(), _talent_max())
	return b


## The curve or ceiling line for a key, or "" when nothing is curved or clamped.
func clamp_note(stat: String) -> String:
	var k: float = _curve(stat)
	if k > 0.0 and positive(stat) > 0.0:
		return "%s %.1f, curved to %.1f (k %.0f)" % [stat, positive(stat), k * log(1.0 + positive(stat) / k), k]
	var ceiling: float = _ceiling(stat)
	if ceiling >= 0.0 and positive(stat) > ceiling:
		return "%s %.1f, ceiling %.1f" % [stat, positive(stat), ceiling]
	return ""


## The bonus-curve scale k of a key (bonus_curves), or 0 when the key is not curved.
func _curve(stat: String) -> float:
	if _gd == null:
		return 0.0
	return float(_gd.attributes().get("bonus_curves", {}).get(stat, 0.0))


func _ceiling(stat: String) -> float:
	if _gd == null:
		return -1.0
	return float(_gd.attributes().bonus_ceilings.get(stat, -1.0))


func _talent_min() -> float:
	return float(_gd.attributes().derived.effective_talent_min) if _gd != null else 1.0


func _talent_max() -> float:
	return float(_gd.attributes().derived.effective_talent_max) if _gd != null else 150.0


## Sums matching modifiers in integer grid units, so totals are exact.
func _sum(stat: String, keep: Callable) -> float:
	var units: float = _units(stat)
	var t: int = 0
	for m in _mods.get(stat, []):
		if keep.call(m):
			t += int(roundf(float(m.value) * units))
	return float(t) / units


func _quantize(stat: String, value: float) -> float:
	var units: float = _units(stat)
	return floorf(value * units + 1e-6) / units


func _units(stat: String) -> float:
	if _gd == null:
		return 100.0
	var cached: Variant = _units_cache.get(stat)
	if cached != null:
		return float(cached)
	return 1.0 / _gd.stat_precision(stat)
