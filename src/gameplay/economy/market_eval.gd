class_name MarketEval
extends RefCounted
## 2-Stage NPC Build-Upgrade Funnel (`fit_raw`, Stage-2A immutable mirror duels, Stage-2B domain-fit
## dispatch, smooth continuous `WTP_mult`, provenance anti-flip clamps, `0.79` permanent `max_uses`
## pill cap, and `1.25x` NPC unequipped surplus ask).
##
## Strictly pure read-only: never mutates live `WorldDB` NPC records (`ADR-0006`), runs mirror duels
## on immutable `Character.from_dict(npc)` clones with fresh `StatSheet.build()` / `builds.sheet_of()`
## (`ADR-0013`) and per-life keyed RNG `RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d")` (`ADR-0002`),
## and routes fights through `FightBackend.run()` (`ADR-0001`, `ADR-0015`).
##
## Spec: design/gdd/market.md (Rules 10-11, Formula F7, AC-MK-13a, AC-MK-13b).
## Data: assets/data/economy.json (`appraisal`, `money`, `auction`), assets/data/combat_rankings.json,
## assets/data/combat_library.json, assets/data/crafting_refining.json, assets/data/crafting_talismans.json.

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _ItemSets := preload("res://src/gameplay/items/item_sets.gd")
const _EvalCache := preload("res://src/gameplay/economy/auction_eval_cache.gd")

const _UNIVERSAL_BASE_ROLES: Array[String] = ["body_gear", "ring", "necklace"]
const _AFFINITY_STAT_TAGS := {
	"artifact_attack_pct": "weapon",
	"artifact_defense_pct": "ward_gear",
	"body_shield_pct": "body",
	"block_rating": "ward_gear",
}
const _ARCH_TAGS := {
	"kiem_tu": ["weapon", "sword", "blade", "physical"],
	"the_tu": ["body", "physical"],
	"phu_tu": ["talisman"],
	"tran_tu": ["formation"],
	"ngu_thu": ["companion", "beast", "insect", "swarm"],
}

## Bounded thread-safe per-NPC baseline cache for Clone A reuse across candidate items in [method eval_mirror_duels].
static var _baseline_mutex: Mutex = Mutex.new()
static var _baseline_cache: Dictionary = {}
const _MAX_BASELINE_CACHE: int = 32

## Lightweight per-GameData cache for `_variant_constituents(gd, el)` (validated by `instance_from_id`; zero strong refs).
static var _vc_gd_id: int = 0
static var _vc_cache: Dictionary = {}
## Lightweight per-(GameData, DaoDoTree) slot/diagram metadata cache (validated by `instance_from_id`; zero strong refs).
static var _sm_gd_id: int = 0
static var _sm_tree_id: int = -1
static var _sm_default_tree_id: int = 0
static var _sm_cache: Dictionary = {}
## Persistent per-WorldDB fingerprint-validated NPC build tags cache: `db_id -> {pid: Array}`.
static var _npc_tags_by_db: Dictionary = {}
## Persistent per-WorldDB fingerprint-validated fast artifact base-slot assignment cache: `db_id -> {pid: Array}`.
static var _base_assign_by_db: Dictionary = {}
static var _evictor_registered: bool = false
const _MAX_NPC_CACHE_DBS: int = 32
const _DEFAULT_RESERVE_BY_REALM: Array = [20, 160, 1200, 8000, 60000]
const _SLOT_WATCH_STATS := {"single_artifact": true, "artifact_slots": true, "bonus_slots": true}


static func _ensure_evictor_registered() -> void:
	if not _evictor_registered:
		_evictor_registered = true
		WorldDB.register_cache_evictor(&"MarketEval", Callable(MarketEval, "evict_db_cache"))


## Clears cached per-NPC mirror-duel baselines and per-WorldDB evaluation caches (primarily for test isolation).
static func clear_baseline_cache() -> void:
	_baseline_mutex.lock()
	_baseline_cache.clear()
	_npc_tags_by_db.clear()
	_base_assign_by_db.clear()
	_baseline_mutex.unlock()
	_EvalCache.clear_all()
	_vc_gd_id = 0
	_vc_cache.clear()
	_sm_gd_id = 0
	_sm_tree_id = -1
	_sm_default_tree_id = 0
	_sm_cache.clear()


## Evicts cached NPC tag and base-slot assignment entries for [param person_ids] in [param db_id] (mutex-guarded).
static func evict_people_from_npc_caches(db_id: int, person_ids: Array) -> void:
	evict_npc_caches(db_id, person_ids)


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	if db_id == 0 or _baseline_mutex == null:
		return
	_EvalCache.evict_db_cache(db_id)
	_baseline_mutex.lock()
	_npc_tags_by_db.erase(db_id)
	_base_assign_by_db.erase(db_id)
	var drop_keys: Array = []
	for ck in _baseline_cache:
		var ce: Variant = _baseline_cache[ck]
		if ce is Dictionary and int((ce as Dictionary).get("db_id", 0)) == db_id:
			drop_keys.append(ck)
	for ck in drop_keys:
		_baseline_cache.erase(ck)
	_baseline_mutex.unlock()


## Evicts cached per-NPC build tags and base-slot assignments for [param pids] under [param db_id].
static func evict_npc_caches(db_id: int, pids: Array) -> void:
	if db_id == 0 or pids.is_empty() or _baseline_mutex == null:
		return
	_EvalCache.evict_people(db_id, pids)
	_baseline_mutex.lock()
	var tags_sub: Dictionary = (
		_npc_tags_by_db.get(db_id, {}) as Dictionary if _npc_tags_by_db.get(db_id) is Dictionary else {}
	)
	var base_sub: Dictionary = (
		_base_assign_by_db.get(db_id, {}) as Dictionary if _base_assign_by_db.get(db_id) is Dictionary else {}
	)
	if not tags_sub.is_empty() or not base_sub.is_empty():
		for raw_pid in pids:
			var pid: String = str(raw_pid)
			if pid != "":
				tags_sub.erase(pid)
				base_sub.erase(pid)
	_baseline_mutex.unlock()


static func _store_db_sub_entry(cache: Dictionary, db_id: int, nid: String, entry: Array) -> void:
	_baseline_mutex.lock()
	var cur_sub: Dictionary
	if cache.get(db_id) is Dictionary:
		cur_sub = cache[db_id] as Dictionary
	else:
		if cache.size() >= _MAX_NPC_CACHE_DBS:
			var dead: Array = []
			for k in cache:
				if not is_instance_id_valid(int(k)):
					dead.append(k)
			for k in dead:
				cache.erase(k)
			if cache.size() >= _MAX_NPC_CACHE_DBS:
				cache.clear()
		cur_sub = {}
		cache[db_id] = cur_sub
	cur_sub[nid] = entry
	_baseline_mutex.unlock()


static func _slot_meta_for(gd: GameData, tree: DaoDoTree = null) -> Dictionary:
	if gd == null:
		return {}
	var gid: int = gd.get_instance_id()
	var tid: int = tree.get_instance_id() if tree != null else 0
	if (
		_sm_gd_id == gid
		and (tid == 0 or tid == _sm_tree_id or tid == _sm_default_tree_id)
		and is_instance_id_valid(_sm_gd_id)
		and is_same(instance_from_id(_sm_gd_id), gd)
	):
		return _sm_cache

	var eq_cfg: Dictionary = (
		gd.artifacts_file().get("equip", {}) as Dictionary
		if gd.artifacts_file().get("equip", null) is Dictionary
		else {}
	)
	var base_slots_d: Dictionary = (
		eq_cfg.get("base_slots", {}) as Dictionary if eq_cfg.get("base_slots", null) is Dictionary else {}
	)
	var base_slot_names: Array = base_slots_d.keys()
	var base_slot_sizes: Dictionary = {}
	for sn in base_slot_names:
		base_slot_sizes[str(sn)] = int(base_slots_d.get(sn, 0))
	var slot_roles_d: Dictionary = (
		eq_cfg.get("slot_roles", {}) as Dictionary if eq_cfg.get("slot_roles", null) is Dictionary else {}
	)
	var extra_by_realm: Array = _as_array(eq_cfg.get("extra_slots_by_realm", null))
	if extra_by_realm.is_empty():
		extra_by_realm = [2, 3, 4, 5, 6]
	var cap17_bonus_slots: int = int(roundf(float(gd.capability(17).get("params", {}).get("bonus_slots", -1.0))))
	var has_reg: bool = gd.registry != null
	var eff_tree: DaoDoTree = tree if tree != null else (DaoDoTree.load_map(gd) if (has_reg and gd.registry.has_file(DaoDoTree.MAP_FILE)) else null)
	var tree_slot_nodes: Dictionary = {}
	if eff_tree != null:
		for nid_k in eff_tree._fast_plain_mods:
			for st in (eff_tree._fast_plain_mods[nid_k] as Array)[2] as PackedStringArray:
				if _SLOT_WATCH_STATS.has(st):
					tree_slot_nodes[int(nid_k)] = true
					break

	var trait_slot_ids: Dictionary = {}
	if has_reg and gd.registry.has_file(NpcTraits.FILE) and _dict_touches_slot_stats(gd.file(NpcTraits.FILE)):
		var by_id: Dictionary = NpcTraits.catalogue(gd).get("by_id", {}) as Dictionary
		for tr_id in by_id:
			if _dict_touches_slot_stats(by_id[tr_id]):
				trait_slot_ids[str(tr_id)] = true

	var any_variant_slot: bool = false
	for vdef in gd.variant_defs():
		if vdef is Dictionary and _dict_touches_slot_stats(vdef):
			any_variant_slot = true
			break

	var any_perk_slot: bool = false
	var any_edge_slot: bool = false
	if has_reg and gd.registry.has_file("progression_edges"):
		var pe_f: Dictionary = gd.file("progression_edges")
		if _dict_touches_slot_stats(pe_f):
			for pv in _as_array(pe_f.get("perks", null)):
				if pv is Dictionary and _dict_touches_slot_stats(pv):
					any_perk_slot = true
					break
			any_edge_slot = (
				pe_f.get("protagonist", null) is Dictionary and _dict_touches_slot_stats(pe_f["protagonist"])
			)

	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	_sm_gd_id = gid
	_sm_tree_id = eff_tree.get_instance_id() if eff_tree != null else 0
	_sm_default_tree_id = (
		_sm_tree_id
		if tree == null
		else (DaoDoTree.load_map(gd).get_instance_id() if (has_reg and gd.registry.has_file(DaoDoTree.MAP_FILE)) else 0)
	)
	_sm_cache = {
		"base_slot_names": base_slot_names,
		"base_slot_sizes": base_slot_sizes,
		"slot_roles": slot_roles_d,
		"extra_slots_by_realm": extra_by_realm,
		"cap17_bonus_slots": cap17_bonus_slots,
		"tree_slot_nodes": tree_slot_nodes,
		"tree_effect_nodes": eff_tree._effect_nodes if eff_tree != null else {},
		"effects_loaded": false,
		"slot_touching_effects": {},
		"only_tag_effects": {},
		"tree_only_tag_nodes": {},
		"trait_slot_ids": trait_slot_ids,
		"any_variant_slot": any_variant_slot,
		"any_perk_slot": any_perk_slot,
		"any_edge_slot": any_edge_slot,
		"any_set_slot":
		has_reg and gd.registry.has_file("items_sets") and _dict_touches_slot_stats(gd.file("items_sets")),
		"any_formation_slot":
		has_reg and gd.registry.has_file("formations") and _dict_touches_slot_stats(gd.file("formations")),
		"any_hall_slot":
		(
			has_reg
			and gd.registry.has_file("sects")
			and gd.file("sects").get("halls", null) is Dictionary
			and _dict_touches_slot_stats(gd.file("sects")["halls"])
		),
		"base_cargo_cap": int(app_cfg.get("base_cargo_capacity", 30)),
		"storage_caps": Array(app_cfg.get("storage_capacity_by_rarity", [150, 400, 1000, 2500, 6000, 15000])),
	}
	return _sm_cache


static func _ensure_slot_meta_effects(gd: GameData, meta: Dictionary) -> void:
	if bool(meta.get("effects_loaded", false)):
		return
	var effects_lib: Dictionary = (
		gd.file("combat_effects").get("effects", {}) as Dictionary
		if (gd != null and gd.registry != null and gd.registry.has_file("combat_effects"))
		else {}
	)
	var only_tag_effects: Dictionary = {}
	var slot_touching_effects: Dictionary = {}
	for ek in effects_lib:
		if not (effects_lib[ek] is Dictionary):
			continue
		var ed: Dictionary = effects_lib[ek] as Dictionary
		var ot: String = str(ed.get("only_tag", ""))
		if ot != "":
			only_tag_effects[str(ek)] = ot
		if not ed.get("not_run"):
			for ln in _as_array(ed.get("lines", null)):
				if ln is Dictionary and _SLOT_WATCH_STATS.has(str((ln as Dictionary).get("key", ""))):
					slot_touching_effects[str(ek)] = true
					break
		for sf in _as_array(ed.get("sheet_from", null)):
			if sf is Dictionary and _SLOT_WATCH_STATS.has(str((sf as Dictionary).get("key", ""))):
				slot_touching_effects[str(ek)] = true
				break
	var tree_slot_nodes: Dictionary = meta.get("tree_slot_nodes", {}) as Dictionary
	var tree_only_tag_nodes: Dictionary = {}
	var tree_eff_nodes: Dictionary = meta.get("tree_effect_nodes", {}) as Dictionary
	for nid_k in tree_eff_nodes:
		var ef_s: String = str(tree_eff_nodes[nid_k])
		if ef_s != "":
			var ef_short: String = ef_s.split(" (")[0]
			if slot_touching_effects.has(ef_short):
				tree_slot_nodes[int(nid_k)] = true
			if only_tag_effects.has(ef_short):
				tree_only_tag_nodes[int(nid_k)] = str(only_tag_effects[ef_short])
	meta["slot_touching_effects"] = slot_touching_effects
	meta["only_tag_effects"] = only_tag_effects
	meta["tree_only_tag_nodes"] = tree_only_tag_nodes
	meta["effects_loaded"] = true


static func _ensure_slots_by_realm(gd: GameData, meta: Dictionary) -> Array:
	if meta.has("slots_by_realm"):
		return meta["slots_by_realm"] as Array
	var sbr: Array = [3, 4, 5, 6, 7]
	if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
		var sbr_v: Variant = gd.file("combat_library").get("constants", {}).get("slots_by_realm", null)
		if sbr_v is Array and not (sbr_v as Array).is_empty():
			sbr = sbr_v as Array
	meta["slots_by_realm"] = sbr
	return sbr


static func _dict_touches_slot_stats(v: Variant) -> bool:
	var js: String = JSON.stringify(v)
	return js.contains("bonus_slots") or js.contains("artifact_slots") or js.contains("single_artifact")


static func _diagram_record_of(gd: GameData, did: String) -> Dictionary:
	if gd == null or did == "":
		return {}
	var meta: Dictionary = _slot_meta_for(gd, null)
	if not meta.has("diag_by_id"):
		var diag_by_id: Dictionary = {}
		if gd.registry != null and gd.registry.has_file(Diagrams.FILE):
			for dv in _as_array(gd.file(Diagrams.FILE).get("diagrams", null)):
				if dv is Dictionary and str((dv as Dictionary).get("id", "")) != "":
					diag_by_id[str((dv as Dictionary)["id"])] = dv
		meta["diag_by_id"] = diag_by_id
	var hit: Variant = (meta["diag_by_id"] as Dictionary).get(did, null)
	return hit as Dictionary if hit is Dictionary else {}


static func _npc_combat_fingerprint(_gd: GameData, db: WorldDB, npc: Dictionary) -> String:
	var eq_recs: Array = []
	var beast_recs: Array = []
	var sect_halls: Variant = null
	var sid: String = str(npc.get("sect_id", ""))
	if db != null:
		for eid in _as_array(npc.get("equipped", null)):
			eq_recs.append(db.get_record("items", str(eid)))
		if sid != "" and db.has_record("sects", sid):
			var srec: Dictionary = db.get_record("sects", sid)
			sect_halls = [srec.get("halls", {}), str(srec.get("hq_place_id", ""))]
		for bid in _as_array(npc.get("beasts", null)):
			beast_recs.append(db.peek_record("people", str(bid)))
	return (
		JSON
		. stringify(
			[
				str(npc.get("id", "")),
				str(npc.get("name", "")),
				bool(npc.get("is_player", false)),
				bool(npc.get("is_beast", false)),
				int(npc.get("realm_index", 0)),
				int(npc.get("stage", 0)),
				int(npc.get("level", 1)),
				float(npc.get("vitality", 1.0)),
				float(npc.get("tam_ma", 0.0)),
				npc.get("thien_phu", {}),
				npc.get("linh_can", {}),
				str(npc.get("main_tech", "")),
				str(npc.get("second_tech", "")),
				npc.get("aux_tech", []),
				npc.get("techniques", {}),
				npc.get("equipped", []),
				npc.get("equip_slots", {}),
				str(npc.get("natal_item_id", npc.get("nurtured_id", ""))),
				int(npc.get("natal_seasons", 0)),
				bool(npc.get("natal_paused", false)),
				npc.get("tree_nodes", []),
				npc.get("capabilities", []),
				npc.get("perks", []),
				bool(npc.get("has_edge", false)),
				npc.get("formations", {}),
				npc.get("npc_traits", {}),
				npc.get("tie_rows", []),
				npc.get("quest_boons", []),
				npc.get("interaction_buffs", []),
				npc.get("tribulation_buffs", []),
				sid,
				str(npc.get("location_id", "")),
				str(npc.get("home_id", "")),
				beast_recs,
				npc.get("insect_colonies", []),
				npc.get("skills", {}),
				npc.get("diagram", {}),
				npc.get("diagram_preset_foreseen", {}),
				npc.get("known_diagrams", []),
				npc.get("fight_meters", {}),
				int(npc.get("sealing_exhaustion_seasons", 0)),
				eq_recs,
				sect_halls,
			]
		)
	)


static func _combat_baseline_for(gd: GameData, db: WorldDB, npc: Dictionary, tree: DaoDoTree) -> Dictionary:
	_ensure_evictor_registered()
	var gid: int = gd.get_instance_id()
	var db_id: int = db.get_instance_id()
	var tid: int = tree.get_instance_id() if tree != null else 0
	var ckey: String = "%d:%d:%d:%s" % [gid, db_id, tid, str(npc.get("id", ""))]
	var fp: String = _npc_combat_fingerprint(gd, db, npc)
	var sets_src: Dictionary = gd.file("items_sets")
	_baseline_mutex.lock()
	var hit: Variant = _baseline_cache.get(ckey, null)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var tree_ok: bool = (
			(tree == null and int(hd.get("tid", -1)) == 0)
			or (tree != null and is_same(instance_from_id(int(hd.get("tid", 0))), tree))
		)
		if (
			is_same(instance_from_id(int(hd.get("gid", 0))), gd)
			and is_same(instance_from_id(int(hd.get("db_id", 0))), db)
			and tree_ok
			and is_same(hd.get("sets_src", null), sets_src)
			and str(hd.get("fp", "")) == fp
		):
			_baseline_mutex.unlock()
			return hd
	_baseline_mutex.unlock()

	var baseline: Dictionary = FighterCompiler.build_swap_baseline(
		npc, gd, db, tree, {"for_ranking": true, "include_diagram": true}
	)
	var build_a: Dictionary = baseline.build_a as Dictionary
	var entry := {
		"gid": gid,
		"db_id": db_id,
		"tid": tid,
		"sets_src": sets_src,
		"fp": fp,
		"baseline": baseline,
		"build_a": build_a,
		"prof_a": _compile_bf(gd, build_a)
	}
	_baseline_mutex.lock()
	if _baseline_cache.size() >= _MAX_BASELINE_CACHE:
		var dead_keys: Array = []
		for ck in _baseline_cache:
			var ce: Dictionary = _baseline_cache[ck] as Dictionary
			if not is_instance_id_valid(int(ce.get("gid", 0))) or not is_instance_id_valid(int(ce.get("db_id", 0))):
				dead_keys.append(ck)
		for ck in dead_keys:
			_baseline_cache.erase(ck)
		if _baseline_cache.size() >= _MAX_BASELINE_CACHE:
			_baseline_cache.clear()
	_baseline_cache[ckey] = entry
	_baseline_mutex.unlock()
	return entry


## Returns the `money.reserve_by_realm` array from `assets/data/economy.json` (read-only, zero-copy when present).
static func reserve_by_realm(gd: GameData) -> Array:
	if gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE):
		var m_cfg: Variant = gd.file(WorldEconomy.FILE).get("money", null)
		if m_cfg is Dictionary:
			var arr_v: Variant = (m_cfg as Dictionary).get("reserve_by_realm", null)
			if arr_v is Array and not (arr_v as Array).is_empty():
				return arr_v as Array
	return _DEFAULT_RESERVE_BY_REALM


## Pure-peek disposable cash ceiling (`cash_max = max(0, floor(purse - reserve_by_realm[r]))`,
## market.md Formula F7). Never mutates [param db] or [param npc].
static func npc_cash_max(gd: GameData, _db: WorldDB, npc: Dictionary, reserve_arr_override: Variant = null) -> int:
	if npc.is_empty():
		return 0
	var reserve_arr: Array = (
		reserve_arr_override as Array
		if (reserve_arr_override is Array and not (reserve_arr_override as Array).is_empty())
		else reserve_by_realm(gd)
	)
	var r: int = clampi(int(npc.get("realm_index", 0)), 0, reserve_arr.size() - 1)
	return maxi(0, int(floor(float(npc.get("linh_thach", 0.0)) - float(reserve_arr[r]))))


static func _sorted_dict_field_pairs(d_v: Variant, field: String) -> Array:
	var out: Array = []
	if d_v is Dictionary:
		var ks: Array = (d_v as Dictionary).keys()
		ks.sort()
		for k in ks:
			var v: Variant = (d_v as Dictionary)[k]
			out.append([str(k), int((v as Dictionary).get(field, 0)) if v is Dictionary else 0])
	return out


## Pure-peek deterministic build signature for [param npc], used to key ephemeral appraisal caches
## inside `GameSession._read_cache` (`(state_revision, npc_id, item_id, build_sig)`, ADR-0006).
static func npc_build_sig(gd: GameData, db: WorldDB, npc: Dictionary) -> String:
	if npc.is_empty():
		return ""
	var eq_ids: Array = []
	for eid in Array(npc.get("equipped", [])):
		eq_ids.append(str(eid))
	eq_ids.sort()
	var worn: Array = []
	if db != null:
		for eid in eq_ids:
			var it: Dictionary = db.get_record("items", str(eid))
			worn.append(
				[
					str(eid),
					str(it.get("base", "")),
					int(it.get("tier", 0)),
					int(it.get("grade", 0)),
					str(it.get("named", "")),
					str(it.get("element", ""))
				]
			)
	return (
		"%08x"
		% (
			RngUtils
			. stable_hash(
				(
					JSON
					. stringify(
						[
							str(npc.get("id", "")),
							int(npc.get("realm_index", 0)),
							int(npc.get("stage", 0)),
							int(npc.get("level", 0)),
							npc.get("linh_can", {}),
							str(npc.get("main_tech", "")),
							Array(npc.get("aux_tech", [])),
							str(npc.get("second_tech", "")),
							_sorted_dict_field_pairs(npc.get("techniques", {}), "layer"),
							worn,
							npc.get("equip_slots", {}),
							str(npc.get("natal_item_id", npc.get("nurtured_id", ""))),
							int(npc.get("natal_seasons", 0)),
							bool(npc.get("natal_paused", false)),
							_sorted_dict_field_pairs(npc.get("skills", {}), "level"),
							npc.get("known_diagrams", []),
							npc.get("known_blueprints", []),
							npc.get("known_talisman_patterns", []),
							npc.get("pill_uses", {}),
							npc.get("diagram", {}),
							npc.get("beasts", []),
							npc.get("insect_colonies", []),
							NpcTraits.held(npc),
							npc.get("tree_nodes", []),
							npc.get("capabilities", []),
							npc.get("perks", []),
							_npc_max_storage_capacity(gd, db, npc),
						]
					)
				)
			)
		)
	)


## True iff `combat_rankings.json` enables combat ranking / mirror duel evaluation.
static func rankings_enabled(gd: GameData) -> bool:
	return (
		gd != null
		and gd.registry != null
		and gd.registry.has_file("combat_rankings")
		and bool(gd.file("combat_rankings").get("enabled", false))
	)


## Stage-1 element match (`elem_match`, market.md Formula F7):
## `+1.0` matches `npc.root` AND main `cong_phap`; `+0.5` matches `npc.root` or variant constituent;
## `0.0` elementless or empty `cp.names == []` Body/element-free manuals; `-0.70` absent from `npc.root`.
## Clamped `>= 0.0` for `is_phu_bao == true` and `kind == "treasure"`.
static func element_match(gd: GameData, npc: Dictionary, item: Dictionary) -> float:
	var kind: String = str(item.get("kind", ""))
	if kind == "cong_phap":
		var cp_names: Array = Array(item.get("names", []))
		if cp_names.is_empty():
			return 0.0
		var best: float = -0.70
		for el_v in cp_names:
			if str(el_v) != "":
				best = maxf(best, _single_element_match(gd, npc, str(el_v)))
		return best
	var is_pb: bool = bool(item.get("is_phu_bao", false))
	var el: String = str(item.get("sealed_element", item.get("element", ""))) if is_pb else str(item.get("element", ""))
	if not is_pb and el == "" and gd != null:
		if kind == "artifact_blueprint":
			el = str(gd.named_item(str(item.get("template", ""))).get("element", ""))
		elif kind == "talisman_pattern" and not bool(item.get("is_phu_bao_pattern", false)):
			el = str(Talismans.def_of(gd, str(item.get("template_id", item.get("template", "")))).get("element", ""))
	var sc: float = _single_element_match(gd, npc, el)
	return maxf(0.0, sc) if (is_pb or kind == "treasure") else sc


static func _add_tag_arr(out: Array[String], seen: Dictionary, raw: String) -> void:
	var t: String = raw.strip_edges().to_lower()
	if t != "" and not seen.has(t):
		seen[t] = true
		out.append(t)


static func _add_tag_dict(tags: Dictionary, raw: String) -> void:
	var t: String = raw.strip_edges().to_lower()
	if t != "":
		tags[t] = true


static func _slotted_tech_keys(npc: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for k in [str(npc.get("main_tech", "")), str(npc.get("second_tech", ""))]:
		if k != "" and not out.has(k):
			out.append(k)
	for ak in _as_array(npc.get("aux_tech", null)):
		var aks: String = str(ak)
		if aks != "" and not out.has(aks):
			out.append(aks)
	return out


## Extracts normalized combat/domain tags from [param item] for Stage-1 `tag_overlap` (market.md F7).
## Returns empty array for universal items (e.g., `giap`/`dao_bao` armor, `storage`, universal elixirs)
## so callers yield the canonical `0.50` universal `tag_overlap`.
static func extract_item_tags(gd: GameData, item: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for tv in _as_array(item.get("tags", null)):
		_add_tag_arr(out, seen, str(tv))
	var kind: String = str(item.get("kind", ""))
	if kind == "artifact" or kind == "artifact_blueprint":
		var named_id: String = str(item.get("named", "")) if kind == "artifact" else str(item.get("template", ""))
		var named_def: Dictionary = gd.named_item(named_id) if (gd != null and named_id != "") else {}
		var base_id: String = str(item.get("base", named_def.get("base", "")))
		var base_def: Dictionary = gd.artifact_base(base_id) if (gd != null and base_id != "") else {}
		var base_roles: Array = _as_array(base_def.get("roles", null))
		var scoped_tags: Array[String] = []
		if not named_def.is_empty():
			for mv in _as_array(named_def.get("modifiers", null)):
				if mv is Dictionary:
					for sv in _as_array((mv as Dictionary).get("scope", null)):
						var ss: String = str(sv).strip_edges().to_lower()
						if ss != "" and ss != "buff" and ss != "debuff":
							scoped_tags.append(ss)
			var fam: String = str(named_def.get("family", "")).strip_edges().to_lower()
			if fam != "" and fam != "general":
				scoped_tags.append(fam)
		for av in _as_array(item.get("affixes", null)):
			if av is Dictionary:
				var ad: Dictionary = av as Dictionary
				for sv in _as_array(ad.get("scope", null)):
					var ss: String = str(sv).strip_edges().to_lower()
					if ss != "" and ss != "buff" and ss != "debuff":
						scoped_tags.append(ss)
				var st_key: String = str(ad.get("stat", ""))
				if _AFFINITY_STAT_TAGS.has(st_key):
					scoped_tags.append(str(_AFFINITY_STAT_TAGS[st_key]))
		var is_univ: bool = not base_roles.is_empty()
		for br in base_roles:
			if not _UNIVERSAL_BASE_ROLES.has(str(br)):
				is_univ = false
				break
		if is_univ and out.is_empty() and scoped_tags.is_empty():
			return []
		for br in base_roles:
			if not _UNIVERSAL_BASE_ROLES.has(str(br)):
				_add_tag_arr(out, seen, str(br))
		if base_id == "phi_kiem":
			_add_tag_arr(out, seen, "sword")
		elif base_id == "an":
			_add_tag_arr(out, seen, "seal")
		var dtype: String = str(base_def.get("damage_type", "")).strip_edges().to_lower()
		if dtype != "" and not is_univ:
			_add_tag_arr(out, seen, dtype)
		for st in scoped_tags:
			_add_tag_arr(out, seen, st)
	elif kind == "cong_phap":
		if str(item.get("tech_kind", "")) == "body":
			_add_tag_arr(out, seen, "body")
		for ab in _as_array(item.get("abilities", null)):
			if ab is Dictionary:
				for tv in _as_array((ab as Dictionary).get("tags", null)):
					_add_tag_arr(out, seen, str(tv))
		for fk in ["bonuses", "passives"]:
			for bn in _as_array(item.get(fk, null)):
				if bn is Dictionary:
					for sv in _as_array((bn as Dictionary).get("scope", null)):
						_add_tag_arr(out, seen, str(sv))
	elif kind == "diagram_manual":
		for nv in _as_array(_diagram_record_of(gd, str(item.get("diagram_id", ""))).get("nodes", null)):
			if nv is Dictionary and (nv as Dictionary).get("rule", null) is Dictionary:
				for sv in _as_array(((nv as Dictionary)["rule"] as Dictionary).get("scope", null)):
					_add_tag_arr(out, seen, str(sv))
	elif kind == "talisman_pattern" and not bool(item.get("is_phu_bao_pattern", false)) and gd != null:
		for tv in _as_array(
			Talismans.def_of(gd, str(item.get("template_id", item.get("template", "")))).get("tags", null)
		):
			_add_tag_arr(out, seen, str(tv))
	return out


## Extracts normalized build tags from [param npc]'s main/slotted techniques, equipped gear,
## archetype, and companion ownership/`ngu_thu` skill (`R3-R3`, market.md Formula F7).
static func extract_npc_build_tags(gd: GameData, db: WorldDB, npc: Dictionary) -> Dictionary:
	var tags: Dictionary = {}
	for tv in _as_array(npc.get("build_tags", null)):
		_add_tag_dict(tags, str(tv))
	for at in _as_array(_ARCH_TAGS.get(str(npc.get("archetype", "")).to_lower(), null)):
		tags[str(at)] = true

	var techs_v: Variant = npc.get("techniques", {})
	if techs_v is Dictionary:
		var techs: Dictionary = techs_v as Dictionary
		for tk in _slotted_tech_keys(npc):
			if not techs.has(tk):
				continue
			var td: Dictionary = _tech_def(techs[tk])
			if str(td.get("tech_kind", "")) == "body":
				tags["body"] = true
				tags["physical"] = true
			for nm in _as_array(td.get("names", null)):
				_add_tag_dict(tags, str(nm))
			for ab in _as_array(td.get("abilities", null)):
				if ab is Dictionary:
					var abd: Dictionary = ab as Dictionary
					for tv in _as_array(abd.get("tags", null)):
						_add_tag_dict(tags, str(tv))
					if str(abd.get("group", "")).to_lower().find("sword") >= 0:
						tags["sword"] = true
						tags["weapon"] = true
						tags["blade"] = true
			for fk in ["bonuses", "passives"]:
				for bn in _as_array(td.get(fk, null)):
					if bn is Dictionary:
						for sv in _as_array((bn as Dictionary).get("scope", null)):
							_add_tag_dict(tags, str(sv))

	if db != null:
		for eid in _as_array(npc.get("equipped", null)):
			var eq_it: Dictionary = db.get_record("items", str(eid))
			if eq_it.is_empty():
				continue
			for tg in extract_item_tags(gd, eq_it):
				tags[tg] = true
			_add_tag_dict(tags, str(eq_it.get("element", "")))

	var raw_beasts: Array = _as_array(npc.get("beasts", null))
	var colonies: Array = _as_array(npc.get("insect_colonies", null))
	var has_living_beast: bool = false
	for bid in raw_beasts:
		if (
			db == null
			or db.peek_record("people", str(bid)).is_empty()
			or bool(db.peek_record("people", str(bid)).get("alive", true))
		):
			has_living_beast = true
			break
	if _skill_level(npc, "ngu_thu") > 0 or has_living_beast or not colonies.is_empty():
		for ct in ["companion", "beast", "insect", "swarm"]:
			tags[ct] = true
		for col in colonies:
			if col is Dictionary:
				_add_tag_dict(tags, str((col as Dictionary).get("species_id", "")))
		if db != null:
			for bid in raw_beasts:
				var brec: Dictionary = db.peek_record("people", str(bid))
				for bt in _as_array(brec.get("tags", null)):
					_add_tag_dict(tags, str(bt))
				_add_tag_dict(tags, str(brec.get("beast_family", brec.get("family", ""))))
	return tags


static func _npc_build_tags_cached(gd: GameData, db: WorldDB, npc: Dictionary, npc_tags_cache: Variant) -> Dictionary:
	var nid: String = str(npc.get("id", ""))
	if npc_tags_cache is Dictionary and nid != "":
		var hit: Variant = (npc_tags_cache as Dictionary).get(nid, null)
		if hit is Dictionary:
			return hit as Dictionary
	if (
		db != null
		and gd != null
		and nid != ""
		and not (npc.get("build_tags", null) is Array)
		and _as_array(npc.get("beasts", null)).is_empty()
		and _as_array(npc.get("insect_colonies", null)).is_empty()
	):
		var gid: int = gd.get_instance_id()
		var arch: String = str(npc.get("archetype", ""))
		var mk: String = str(npc.get("main_tech", ""))
		var sk2: String = str(npc.get("second_tech", ""))
		var techs_v: Variant = npc.get("techniques", null)
		var techs_d: Dictionary = techs_v as Dictionary if techs_v is Dictionary else {}
		var t_sz: int = techs_d.size()
		var mk_ref: Variant = techs_d.get(mk, null) if mk != "" else null
		var sk2_ref: Variant = techs_d.get(sk2, null) if sk2 != "" else null
		var nt_pos: bool = _skill_level(npc, "ngu_thu") > 0
		var aux_arr: Array = _as_array(npc.get("aux_tech", null))
		var eq_arr: Array = _as_array(npc.get("equipped", null))
		if _EvalCache.is_main_thread():
			var mt_hit: Variant = _EvalCache.get_mt_tags(
				db, gid, nid, arch, mk, sk2, t_sz, nt_pos, techs_v, mk_ref, sk2_ref, aux_arr, eq_arr
			)
			if mt_hit is Dictionary:
				if npc_tags_cache is Dictionary:
					(npc_tags_cache as Dictionary)[nid] = mt_hit
				return mt_hit as Dictionary
			var built_mt: Dictionary = extract_npc_build_tags(gd, db, npc)
			_EvalCache.put_mt_tags(
				db, gid, nid, arch, mk, sk2, t_sz, nt_pos, techs_v, mk_ref, sk2_ref, aux_arr, eq_arr, built_mt
			)
			_ensure_evictor_registered()
			_store_db_sub_entry(
				_npc_tags_by_db, db.get_instance_id(), nid,
				[gid, arch, mk, sk2, t_sz, nt_pos, techs_v, mk_ref, sk2_ref, aux_arr.duplicate(), eq_arr.duplicate(), built_mt]
			)
			if npc_tags_cache is Dictionary:
				(npc_tags_cache as Dictionary)[nid] = built_mt
			return built_mt
		var db_id: int = db.get_instance_id()
		_ensure_evictor_registered()
		var hit_tags: Dictionary = {}
		var found_tags: bool = false
		_baseline_mutex.lock()
		var sub_v: Variant = _npc_tags_by_db.get(db_id)
		if sub_v is Dictionary and (sub_v as Dictionary).get(nid) is Array:
			var e: Array = (sub_v as Dictionary)[nid] as Array
			if (
				int(e[0]) == gid
				and str(e[1]) == arch
				and str(e[2]) == mk
				and str(e[3]) == sk2
				and int(e[4]) == t_sz
				and bool(e[5]) == nt_pos
				and is_same(e[6], techs_v)
				and is_same(e[7], mk_ref)
				and is_same(e[8], sk2_ref)
				and (e[9] as Array) == aux_arr
				and (e[10] as Array) == eq_arr
			):
				hit_tags = e[11] as Dictionary
				found_tags = true
		_baseline_mutex.unlock()
		if found_tags:
			if npc_tags_cache is Dictionary:
				(npc_tags_cache as Dictionary)[nid] = hit_tags
			return hit_tags
		var built_p: Dictionary = extract_npc_build_tags(gd, db, npc)
		_store_db_sub_entry(
			_npc_tags_by_db,
			db_id,
			nid,
			[gid, arch, mk, sk2, t_sz, nt_pos, techs_v, mk_ref, sk2_ref, aux_arr.duplicate(), eq_arr.duplicate(), built_p]
		)
		if npc_tags_cache is Dictionary:
			(npc_tags_cache as Dictionary)[nid] = built_p
		return built_p
	var built: Dictionary = extract_npc_build_tags(gd, db, npc)
	if npc_tags_cache is Dictionary and nid != "":
		(npc_tags_cache as Dictionary)[nid] = built
	return built


static func _tag_overlap(
	gd: GameData, db: WorldDB, npc: Dictionary, item_tags: Array, npc_tags_cache: Variant
) -> float:
	if item_tags.is_empty():
		return 0.50
	var n_tags: Dictionary = _npc_build_tags_cached(gd, db, npc, npc_tags_cache)
	var hits: int = 0
	for tg in item_tags:
		if n_tags.has(tg):
			hits += 1
	return float(hits) / float(item_tags.size())


## Computes exact Stage-1 `fit_raw` for a combat artifact WITHOUT running `_pick_artifact_slot_target()`
## (`Character.from_dict` + `StatSheet.build_combat`). Used by `MarketAuctions.select_stage2a_finalists()`
## to sort candidates by `(fit_raw desc, budget desc, npc_id asc)` and evaluate slot targeting lazily
## only for the top `K_bidders` finalists.
static func stage1_artifact_fit_raw(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	item_tags: Array,
	item_named_id: String,
	item_set_id: String,
	item_id: String,
	npc_tags_cache: Variant = null,
	npc_combat_cache: Variant = null
) -> float:
	var em: float = element_match(gd, npc, item)
	var tag_ov: float = _tag_overlap(gd, db, npc, item_tags, npc_tags_cache)
	var set_gain: float = 0.0
	if item_set_id != "":
		var ce: Dictionary = _ensure_npc_cache_entry(npc_combat_cache, str(npc.get("id", "")))
		if _EvalCache.npc_has_other_set_piece_fast(gd, db, npc, item_set_id, item_named_id, item_id, ce):
			set_gain = 1.0
	return clampf(0.50 * em + 0.50 * tag_ov + 0.40 * set_gain, -0.35, 1.40)


## Resolves the compatible base/extra artifact slot or lowest-value displaced item for [param npc]
## equipping [param item]. Pure read-only wrapper around `_pick_artifact_slot_target()`.
static func pick_artifact_slot_target(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	builds: BuildGenerator = null,
	npc_combat_cache: Variant = null
) -> Dictionary:
	return _pick_artifact_slot_target(gd, db, npc, item, builds, npc_combat_cache)


static func _s1_res(
	eligible: bool,
	usable: bool,
	fit_raw: float,
	target_slot: String,
	displaced_id: String,
	em: float,
	tag_ov: float,
	set_gain: float,
	reason: String
) -> Dictionary:
	return {
		"eligible": eligible,
		"usable": usable,
		"fit_raw": fit_raw,
		"target_slot": target_slot,
		"displaced_id": displaced_id,
		"elem_match": em,
		"tag_overlap": tag_ov,
		"set_gain": set_gain,
		"reason": reason
	}


## Stage-1 O(1) usability gate, slot-swap targeting, and `fit_raw` computation across all 10 Tier-2 kinds
## (market.md Rule 11 & Formula F7, AC-MK-13a). Pure read-only: never mutates live `WorldDB` records.
## Returns `{eligible, usable, fit_raw, target_slot, displaced_id, elem_match, tag_overlap, set_gain, reason}`.
## When [param require_eligible] is true, cheap usability checks and `fit_raw < 0.0` short-circuit BEFORE
## expensive `_pick_artifact_slot_target()` (`Character.from_dict` + `StatSheet.build_combat`) while
## preserving exact results whenever `eligible == true`.
static func stage1_usability_and_fit(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	builds: BuildGenerator = null,
	item_tags_override: Variant = null,
	require_eligible: bool = false,
	npc_tags_cache: Variant = null,
	npc_combat_cache: Variant = null
) -> Dictionary:
	if npc.is_empty() or item.is_empty():
		return _s1_res(false, false, 0.0, "", "", 0.0, 0.0, 0.0, "empty_input")
	if Market.is_npc_trade_banned(item):
		return _s1_res(false, false, 0.0, "", "", 0.0, 0.0, 0.0, "npc_trade_banned")
	var kind: String = str(item.get("kind", ""))
	var npc_realm: int = int(npc.get("realm_index", 0))
	if kind == "beast_egg" or kind == "insect_brood":
		if require_eligible and int(item.get("realm_index" if kind == "beast_egg" else "tier", 0)) > npc_realm:
			return _s1_res(false, false, 0.0, "", "", 0.0, 0.0, 0.0, "realm_too_high")
		var comp: Dictionary = Market.evaluate_companion_offer(gd, db, npc, item)
		var comp_reason: String = str(comp.get("reason", ""))
		var out_c: Dictionary = _s1_res(
			bool(comp.get("eligible", false)),
			bool(comp.get("eligible", false)) or comp_reason == "negative_fit",
			float(comp.get("fit_raw", 0.0)),
			"",
			"",
			float(comp.get("elem_match", 0.0)),
			float(comp.get("tag_overlap", 0.0)),
			0.0,
			comp_reason
		)
		out_c["companion_g_eval"] = float(comp.get("g_eval", 0.0))
		return out_c

	if require_eligible:
		var early_reason: String = _cheap_usability_reject_reason(gd, db, npc, item, kind, npc_realm, npc_combat_cache)
		if early_reason != "":
			return _s1_res(false, false, 0.0, "", "", 0.0, 0.0, 0.0, early_reason)

	var em: float = element_match(gd, npc, item)
	var i_tags: Array = item_tags_override as Array if item_tags_override is Array else extract_item_tags(gd, item)
	var tag_ov: float = _tag_overlap(gd, db, npc, i_tags, npc_tags_cache)
	var set_gain: float = 0.0
	if kind == "artifact":
		var nid: String = str(item.get("named", ""))
		var sid: String = _ItemSets.set_of(gd, nid) if (gd != null and nid != "") else ""
		if sid != "" and _EvalCache.npc_has_other_set_piece_fast(
			gd, db, npc, sid, nid, str(item.get("id", "")), _ensure_npc_cache_entry(npc_combat_cache, str(npc.get("id", "")))
		):
			set_gain = 1.0
	var fit_raw: float = clampf(0.50 * em + 0.50 * tag_ov + 0.40 * set_gain, -0.35, 1.40)

	if require_eligible:
		if fit_raw < 0.0:
			return _s1_res(false, true, fit_raw, "", "", em, tag_ov, set_gain, "negative_fit")
		var ts: String = ""
		var di: String = ""
		if kind == "artifact":
			var sr: Dictionary = _pick_artifact_slot_target(gd, db, npc, item, builds, npc_combat_cache)
			if not bool(sr.ok):
				return _s1_res(false, false, fit_raw, "", "", em, tag_ov, set_gain, str(sr.reason))
			ts = str(sr.target_slot)
			di = str(sr.displaced_id)
		return _s1_res(true, true, fit_raw, ts, di, em, tag_ov, set_gain, "")

	var usable: bool = true
	var reason: String = _cheap_usability_reject_reason(gd, db, npc, item, kind, npc_realm, npc_combat_cache)
	var target_slot: String = ""
	var displaced_id: String = ""
	if reason != "":
		usable = false
	elif kind == "artifact":
		var slot_res: Dictionary = _pick_artifact_slot_target(gd, db, npc, item, builds, npc_combat_cache)
		if not bool(slot_res.ok):
			usable = false
			reason = str(slot_res.reason)
		else:
			target_slot = str(slot_res.target_slot)
			displaced_id = str(slot_res.displaced_id)
	var eligible: bool = usable and fit_raw >= 0.0
	return _s1_res(
		eligible,
		usable,
		fit_raw,
		target_slot,
		displaced_id,
		em,
		tag_ov,
		set_gain,
		"negative_fit" if (not eligible and reason == "") else reason
	)


static func _refining_bp_req(gd: GameData, grade: int) -> Array:
	var ref_cfg: Dictionary = (
		gd.file("crafting_refining")
		if (gd != null and gd.registry != null and gd.registry.has_file("crafting_refining"))
		else {}
	)
	var ml: Array = _as_array(ref_cfg.get("blueprint_min_level", null))
	if ml.is_empty():
		ml = [0, 1, 3, 5]
	var mt: Array = _as_array(ref_cfg.get("blueprint_min_tier", null))
	if mt.is_empty():
		mt = [0, 0, 1, 2]
	return [int(ml[clampi(grade, 0, ml.size() - 1)]), int(mt[clampi(grade, 0, mt.size() - 1)])]


static func _talisman_pb_req(gd: GameData, th: int) -> Array:
	var t_cfg: Dictionary = (
		gd.file("crafting_talismans")
		if (gd != null and gd.registry != null and gd.registry.has_file("crafting_talismans"))
		else {}
	)
	var ml_arr: Array = _as_array(t_cfg.get("min_level_by_tier", null))
	if ml_arr.is_empty():
		ml_arr = [0, 2, 4, 6, 8]
	var pb_cfg: Dictionary = t_cfg.get("phu_bao", {}) as Dictionary if t_cfg.get("phu_bao", null) is Dictionary else {}
	return [
		maxi(int(pb_cfg.get("min_realm", 2)), th),
		maxi(int(pb_cfg.get("min_level", 5)), int(ml_arr[clampi(th, 0, ml_arr.size() - 1)]))
	]


static func _is_max_uses_reached(npc: Dictionary, tpl: String, eff_v: Variant, require_pos: bool) -> bool:
	if not (eff_v is Dictionary):
		return false
	var ed: Dictionary = eff_v as Dictionary
	if require_pos and not ed.has("max_uses"):
		return false
	var max_u: int = int(ed.get("max_uses", 0))
	if require_pos and max_u <= 0:
		return false
	var pu: Dictionary = npc.get("pill_uses", {}) as Dictionary if npc.get("pill_uses", null) is Dictionary else {}
	return int(pu.get(tpl, 0)) >= max_u


static func _cheap_usability_reject_reason(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	kind: String,
	npc_realm: int,
	npc_combat_cache: Variant = null
) -> String:
	match kind:
		"artifact":
			if int(item.get("tier", 0)) > npc_realm:
				return "realm_too_high"
		"cong_phap":
			if int(item.get("tier", 0)) > npc_realm + 1:
				return "realm_too_high"
		"diagram_manual":
			var drec: Dictionary = _diagram_record_of(gd, str(item.get("diagram_id", "")))
			if drec.is_empty():
				return "unknown_diagram"
			if int(drec.get("realm_min", 0)) > npc_realm:
				return "realm_too_high"
		"artifact_blueprint":
			if int(_refining_bp_req(gd, int(item.get("grade", 0)))[1]) > npc_realm + 1:
				return "realm_too_high"
		"talisman_pattern":
			var pl_lv: int = _skill_level(npc, "phu_luc")
			if bool(item.get("is_phu_bao_pattern", false)):
				var req: Array = _talisman_pb_req(gd, int(item.get("tier_hint", 2)))
				if npc_realm < int(req[0]):
					return "realm_too_high"
				if pl_lv < int(req[1]):
					return "skill_too_low"
			else:
				var tdef: Dictionary = (
					Talismans.def_of(gd, str(item.get("template_id", item.get("template", "")))) if gd != null else {}
				)
				if tdef.is_empty():
					return "unknown_talisman"
				if pl_lv < int(tdef.get("min_level", 0)):
					return "skill_too_low"
		"talisman":
			if bool(item.get("is_phu_bao", false)):
				if int(item.get("charges", 0)) < 1:
					return "spent_phu_bao"
				var pb_t: int = int(item.get("tier", 0))
				if pb_t < npc_realm or pb_t > npc_realm + 2:
					return "realm_mismatch"
		"storage":
			if _storage_capacity_of(gd, item) <= _npc_max_storage_capacity(gd, db, npc, npc_combat_cache):
				return "no_capacity_gain"
		"pill":
			if _MarketAppraisal.is_permanent_max_uses_pill(gd, item):
				var tpl: String = str(item.get("template", ""))
				var rec: Dictionary = gd.recipe(tpl) if gd != null else {}
				if _is_max_uses_reached(npc, tpl, rec.get("effect", {}), false):
					return "max_uses_reached"
		"treasure":
			var tpl_tr: String = str(item.get("template", ""))
			var tdef_tr: Dictionary = gd.treasure(tpl_tr) if gd != null else {}
			if _is_max_uses_reached(npc, tpl_tr, tdef_tr.get("effect", null), true):
				return "max_uses_reached"
	return ""


static func _proxy_mirror_res(fit_raw: float) -> Dictionary:
	return {
		"g_eval": clampf(fit_raw * 0.50, 0.0, 0.70) if fit_raw >= 0.0 else 0.0,
		"wins_b": 0,
		"wins_a": 0,
		"draws": 0,
		"mean_hp_margin": 0.0,
		"n_mirror": 0,
		"used_proxy": true,
		"max_fight_ms": 0.0
	}


## Stage-2A `N_mirror = 6` deterministic `ADR-0001` mirror duels on immutable `Character.from_dict(npc)`
## clones (clone `A` current build vs. clone `B` wearing [param item] in [param target_slot], replacing
## [param displaced_id] if non-empty; market.md Rule 11 & Formula F7, AC-MK-13a).
##
## Uses keyed `ADR-0002` seed `"mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx]`
## swapping sides on odd `duel_idx`. Falls back to deterministic proxy `clamp(fit_raw * 0.50, 0.0, 0.70)`
## when `combat_rankings.enabled == false` or [param use_proxy] is true.
## Returns `{g_eval, wins_b, wins_a, draws, mean_hp_margin, n_mirror, used_proxy, max_fight_ms}`.
static func eval_mirror_duels(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	game_seed: int,
	target_slot: String = "",
	displaced_id: String = "",
	builds: BuildGenerator = null,
	fit_raw: float = 0.0,
	use_proxy: bool = false,
	baseline_override: Variant = null
) -> Dictionary:
	var n_mirror: int = maxi(1, int(_MarketAppraisal.config(gd).get("N_mirror", 6)))
	if use_proxy or not rankings_enabled(gd):
		return _proxy_mirror_res(fit_raw)
	var npc_id: String = str(npc.get("id", ""))
	var item_id: String = str(item.get("id", ""))
	if npc_id == "" or item_id == "" or db == null or not db.has_record("items", item_id):
		return _proxy_mirror_res(fit_raw)

	var baseline: Dictionary
	var prof_a: RefCounted
	if baseline_override is Dictionary and not (baseline_override as Dictionary).is_empty():
		var ov: Dictionary = baseline_override as Dictionary
		baseline = ov
		var ov_pa: Variant = ov.get("prof_a", null)
		if NativeFightPack.is_native_profile(ov_pa) or ov_pa is FighterProfile:
			prof_a = ov_pa as RefCounted
		else:
			prof_a = _compile_bf(gd, ov.build_a as Dictionary)
			ov["prof_a"] = prof_a
	else:
		var cached: Dictionary = _combat_baseline_for(gd, db, npc, _eff_tree(gd, builds))
		baseline = cached.baseline as Dictionary
		prof_a = cached.prof_a as RefCounted

	var prof_b: RefCounted = _compile_bf(
		gd,
		FighterCompiler.character_build_file_with_item_swap(
			baseline, item_id, target_slot, displaced_id, {"for_ranking": true, "include_diagram": true}
		)
	)
	if prof_a == null or prof_b == null:
		return _proxy_mirror_res(fit_raw)

	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var wins_a: int = 0
	var wins_b: int = 0
	var hp_margin_sum: float = 0.0
	var max_fight_ms: float = 0.0
	var a_profs: Array = []
	a_profs.resize(n_mirror)
	var b_profs: Array = []
	b_profs.resize(n_mirror)
	var seeds := PackedInt64Array()
	seeds.resize(n_mirror)
	var swaps := PackedByteArray()
	swaps.resize(n_mirror)
	for duel_idx in range(n_mirror):
		a_profs[duel_idx] = prof_a
		b_profs[duel_idx] = prof_b
		seeds[duel_idx] = RngUtils.stable_hash("mkt_eval:%d:%s:%s:%d" % [game_seed, npc_id, item_id, duel_idx])
		swaps[duel_idx] = 1 if (duel_idx % 2 == 1) else 0

	var batch_ok: bool = false
	if FightBackend.is_native_available():
		var tb0: int = Time.get_ticks_usec()
		var batch_res: Dictionary = FightBackend.run_mirrors_batch(a_profs, b_profs, seeds, swaps, k, 0)
		var batch_ms: float = float(Time.get_ticks_usec() - tb0) / 1000.0
		if batch_res.has("win_codes") and batch_res.has("a_hp_frac") and batch_res.has("b_hp_frac"):
			var win_codes: PackedByteArray = batch_res["win_codes"]
			var a_hp: PackedFloat64Array = batch_res["a_hp_frac"]
			var b_hp: PackedFloat64Array = batch_res["b_hp_frac"]
			if win_codes.size() == n_mirror and a_hp.size() == n_mirror and b_hp.size() == n_mirror:
				batch_ok = true
				max_fight_ms = batch_ms
				for i in range(n_mirror):
					var wc_b: int = win_codes[i]
					if wc_b == 255:
						continue
					if wc_b == 1:
						wins_b += 1
					elif wc_b == 0:
						wins_a += 1
					hp_margin_sum += (b_hp[i] - a_hp[i])

	if not batch_ok:
		for duel_idx in range(n_mirror):
			var swap_sides: bool = swaps[duel_idx] == 1
			var t0: int = Time.get_ticks_usec()
			var res: FightResult = FightBackend.run(
				prof_b if swap_sides else prof_a,
				prof_a if swap_sides else prof_b,
				k,
				seeds[duel_idx],
				Fight.Order.COIN,
				{},
				false
			)
			max_fight_ms = maxf(max_fight_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
			if res == null:
				continue
			var end_a: FighterEnd = res.b_end if swap_sides else res.a_end
			var end_b: FighterEnd = res.a_end if swap_sides else res.b_end
			var b_win: FightResult.Winner = FightResult.Winner.A if swap_sides else FightResult.Winner.B
			var a_win: FightResult.Winner = FightResult.Winner.B if swap_sides else FightResult.Winner.A
			if res.winner == b_win:
				wins_b += 1
			elif res.winner == a_win:
				wins_a += 1
			hp_margin_sum += (
				clampf(end_b.health / maxf(1.0, end_b.health_max), 0.0, 1.0)
				- clampf(end_a.health / maxf(1.0, end_a.health_max), 0.0, 1.0)
			)

	var mean_hp_margin: float = hp_margin_sum / float(n_mirror)
	return {
		"g_eval": clampf(float(wins_b - wins_a) / float(n_mirror) + 0.25 * mean_hp_margin, -1.0, 1.0),
		"wins_b": wins_b,
		"wins_a": wins_a,
		"draws": maxi(0, n_mirror - wins_a - wins_b),
		"mean_hp_margin": mean_hp_margin,
		"n_mirror": n_mirror,
		"used_proxy": false,
		"max_fight_ms": max_fight_ms,
	}


static func _ensure_npc_cache_entry(npc_combat_cache: Variant, nid: String) -> Dictionary:
	if not (npc_combat_cache is Dictionary) or nid == "":
		return {}
	var cd: Dictionary = npc_combat_cache as Dictionary
	var hit: Variant = cd.get(nid, null)
	if hit is Dictionary:
		return hit as Dictionary
	var fresh: Dictionary = {}
	cd[nid] = fresh
	return fresh


static func _get_snap_ctrl(snap: Dictionary, clone: Character, gd: GameData, db: WorldDB, sh: StatSheet) -> Dictionary:
	if snap.has("ctrl"):
		return snap["ctrl"] as Dictionary
	var ctrl: Dictionary = (
		sh.cached_control() as Dictionary
		if sh.has_valid_cached_control(clone)
		else CombatPower.controlled(clone, gd, db, sh)
	)
	snap["ctrl"] = ctrl
	return ctrl


## Stage-2B deterministic O(1) domain-fit dispatch for all non-artifact Tier-2 item kinds
## (market.md Rule 11 Stage 2B, AC-MK-13a). Pure read-only. Returns `g_eval ∈ [0.0, 1.0]`.
static func eval_stage2b(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	fit_raw: float,
	builds: BuildGenerator = null,
	npc_combat_cache: Variant = null
) -> float:
	if npc.is_empty() or item.is_empty() or fit_raw < 0.0:
		return 0.0
	var kind: String = str(item.get("kind", ""))
	var npc_realm: int = int(npc.get("realm_index", 0))

	match kind:
		"cong_phap":
			var cp_tier: int = int(item.get("tier", 0))
			if cp_tier > npc_realm + 1:
				return 0.0
			var tech_id: String = str(item.get("tech_id", ""))
			var techs: Dictionary = (
				npc.get("techniques", {}) as Dictionary if npc.get("techniques", null) is Dictionary else {}
			)
			if tech_id != "" and techs.has(tech_id):
				return 0.0
			var cp_kind: String = str(item.get("tech_kind", "main"))
			var cp_names: Array = Array(item.get("names", []))
			var ref_tier: int = -1
			if cp_kind == "main":
				var mk: String = str(npc.get("main_tech", ""))
				if mk != "" and techs.has(mk):
					ref_tier = int(_tech_def(techs[mk]).get("tier", -1))
			else:
				for tk in techs:
					var td: Dictionary = _tech_def(techs[tk])
					if str(td.get("tech_kind", "")) != cp_kind:
						continue
					var overlaps: bool = cp_names.is_empty()
					if not overlaps:
						var td_names: Array = Array(td.get("names", []))
						for n_el in cp_names:
							if td_names.has(n_el):
								overlaps = true
								break
					if overlaps:
						ref_tier = maxi(ref_tier, int(td.get("tier", 0)))
			return (
				0.0
				if cp_tier <= ref_tier
				else clampf(0.45 + 0.35 * float(cp_tier - ref_tier) + 0.20 * fit_raw, 0.0, 1.0)
			)

		"diagram_manual":
			var did: String = str(item.get("diagram_id", ""))
			var meta_d: Dictionary = (
				_slot_meta_for(gd, builds.dao_do_tree() if builds != null else null) if gd != null else {}
			)
			var d: Dictionary = _diagram_record_of(gd, did)
			if (
				d.is_empty()
				or _npc_knows_diagram(npc, did)
				or npc_realm < int(d.get("realm_min", 0))
				or _skill_level(npc, "tran_phap") < int(d.get("skill_min", 0))
			):
				return 0.0
			var open_l1_nodes: int = 0
			for nv in _as_array(d.get("nodes", null)):
				if nv is Dictionary and int((nv as Dictionary).get("unlock", 1)) <= 1:
					open_l1_nodes += 1
			var nid_d: String = str(npc.get("id", ""))
			var cache_entry: Dictionary = _ensure_npc_cache_entry(npc_combat_cache, nid_d)
			if cache_entry.has("diag_slot_count") and open_l1_nodes > int(cache_entry["diag_slot_count"]):
				return 0.0
			var tree_d: DaoDoTree = _eff_tree(gd, builds)
			var tid_d: int = tree_d.get_instance_id() if tree_d != null else 0
			var use_mt_d: bool = db != null and gd != null and nid_d != "" and _EvalCache.is_main_thread()
			var diag_sig: Array = []
			if use_mt_d and not cache_entry.has("diag_arts"):
				diag_sig = _EvalCache.diag_eval_sig(db, npc)
				var mt_diag_hit: Variant = _EvalCache.get_mt_diag_eval(db, gd.get_instance_id(), tid_d, nid_d, diag_sig)
				if mt_diag_hit is Array:
					var md_a: Array = mt_diag_hit as Array
					cache_entry["diag_slot_count"] = int(md_a[0])
					cache_entry["diag_arts"] = md_a[1]
					cache_entry["diag_best_known_fit"] = float(md_a[2])
			var npc_slot_count: int = 0
			var fast_flags: Dictionary = {}
			if cache_entry.has("diag_slot_count"):
				npc_slot_count = int(cache_entry["diag_slot_count"])
			else:
				var slots_arr: Array = _ensure_slots_by_realm(gd, meta_d)
				var base_slots: int = int(slots_arr[clampi(npc_realm, 0, slots_arr.size() - 1)])
				var base_assign_d: Dictionary = _get_fast_base_assign(gd, db, npc, meta_d, cache_entry)
				fast_flags = _npc_fast_slot_flags(gd, npc, meta_d)
				if bool(fast_flags.safe) and not bool(base_assign_d.has_item_slot_mod):
					npc_slot_count = base_slots + int(fast_flags.bonus_slots)
				else:
					var sh_d: StatSheet = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)["sh"] as StatSheet
					npc_slot_count = base_slots + (int(sh_d.total("bonus_slots")) if sh_d != null else 0)
				cache_entry["diag_slot_count"] = npc_slot_count
			if open_l1_nodes > npc_slot_count:
				return 0.0

			var arts: Array
			var best_known_fit: float
			if cache_entry.has("diag_arts"):
				arts = cache_entry["diag_arts"] as Array
				best_known_fit = float(cache_entry["diag_best_known_fit"])
			else:
				if (
					gd != null
					and not bool(npc.get("is_beast", false))
					and _as_array(npc.get("slotted_talismans", null)).is_empty()
				):
					var base_assign_a: Dictionary = _get_fast_base_assign(gd, db, npc, meta_d, cache_entry)
					if fast_flags.is_empty():
						fast_flags = _npc_fast_slot_flags(gd, npc, meta_d)
					var extra_arr_d: Array = meta_d.get("extra_slots_by_realm", [2, 3, 4, 5, 6]) as Array
					var min_extra_d: int = int(extra_arr_d[clampi(npc_realm, 0, extra_arr_d.size() - 1)])
					var used_ids_d: Array
					var slots_eff: int
					if (
						bool(fast_flags.safe)
						and not bool(base_assign_a.has_neg_base_art_slot)
						and not bool(base_assign_a.has_item_slot_mod)
						and int(base_assign_a.extra_count) <= min_extra_d
					):
						used_ids_d = base_assign_a.used_in_order as Array
						slots_eff = maxi(1, npc_slot_count)
					else:
						var snap_a: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
						var sh_a: StatSheet = snap_a["sh"] as StatSheet
						used_ids_d = Array(
							_get_snap_ctrl(snap_a, snap_a["clone"] as Character, gd, db, sh_a).get("used", [])
						)
						var sbr_a: Array = _ensure_slots_by_realm(gd, meta_d)
						slots_eff = maxi(
							1,
							int(sbr_a[clampi(npc_realm, 0, sbr_a.size() - 1)]) + int(roundf(sh_a.total("bonus_slots")))
						)
					_ensure_slot_meta_effects(gd, meta_d)
					arts = _extract_npc_diagram_arts(gd, db, npc, used_ids_d, slots_eff, meta_d)
				else:
					var snap_fb: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
					var prof: FighterProfile = FighterCompiler.compile(
						snap_fb["clone"] as Character, gd, db, snap_fb["sh"] as StatSheet
					)
					arts = []
					if prof != null:
						for a in prof.arts:
							arts.append({"id": str(a.id), "tags": Array(a.tags_s)})
				best_known_fit = 0.0
				var seen_known: Dictionary = {}
				var known_ids: Array = []
				for kd in _as_array(npc.get("known_diagrams", null)):
					known_ids.append(str((kd as Dictionary).get("id", "")) if kd is Dictionary else str(kd))
				if npc.get("diagram", null) is Dictionary:
					known_ids.append(str((npc["diagram"] as Dictionary).get("id", "")))
				for kid in known_ids:
					if kid != "" and not seen_known.has(kid):
						seen_known[kid] = true
						var krec: Dictionary = _diagram_record_of(gd, kid)
						if not krec.is_empty():
							best_known_fit = maxf(best_known_fit, float(Diagrams.place_for(gd, krec, arts, 1).get("fit", 0.0)))
				cache_entry["diag_arts"] = arts
				cache_entry["diag_best_known_fit"] = best_known_fit
				if use_mt_d:
					_EvalCache.put_mt_diag_eval(
						db, gd.get_instance_id(), tid_d, nid_d,
						diag_sig if not diag_sig.is_empty() else _EvalCache.diag_eval_sig(db, npc),
						npc_slot_count, arts, best_known_fit
					)
			return clampf(
				(float(Diagrams.place_for(gd, d, arts, 1).get("fit", 0.0)) - best_known_fit) / maxf(20.0, best_known_fit),
				0.0,
				1.0
			)

		"artifact_blueprint":
			var tpl: String = str(item.get("template", ""))
			var known_bps: Array = _as_array(npc.get("known_blueprints", null))
			if tpl != "" and known_bps.has(tpl):
				return 0.0
			var grade: int = int(item.get("grade", 0))
			var req: Array = _refining_bp_req(gd, grade)
			if _skill_level(npc, "luyen_khi") < int(req[0]) or int(req[1]) > npc_realm + 1:
				return 0.0
			var highest_known_g: int = 0
			for kb in known_bps:
				var kdef: Dictionary = gd.named_item(str(kb)) if gd != null else {}
				if not kdef.is_empty():
					highest_known_g = maxi(highest_known_g, int(kdef.get("grade", 0)))
			return clampf(0.35 + 0.25 * float(maxi(0, grade - highest_known_g)) + 0.25 * fit_raw, 0.0, 1.0)

		"talisman_pattern":
			var tid: String = str(item.get("template_id", item.get("template", "")))
			var is_pb: bool = bool(item.get("is_phu_bao_pattern", false))
			var th: int = int(item.get("tier_hint", 2))
			var pat_key: String = tid if tid != "" else ("phu_bao_t%d" % th if is_pb else "")
			if pat_key != "" and _as_array(npc.get("known_talisman_patterns", null)).has(pat_key):
				return 0.0
			var pl_lv: int = _skill_level(npc, "phu_luc")
			if is_pb:
				var req: Array = _talisman_pb_req(gd, th)
				if npc_realm < int(req[0]) or pl_lv < int(req[1]):
					return 0.0
			else:
				var tdef: Dictionary = Talismans.def_of(gd, tid) if gd != null else {}
				if tdef.is_empty() or pl_lv < int(tdef.get("min_level", 0)):
					return 0.0
			var rar: int = ItemRarity.of(gd, item) if gd != null else int(item.get("rarity", 2))
			return clampf(0.35 + 0.25 * float(maxi(0, rar - 3)) + 0.25 * fit_raw, 0.0, 1.0)

		"beast_egg", "insect_brood":
			return float(Market.evaluate_companion_offer(gd, db, npc, item).get("g_eval", 0.0))

		"talisman":
			if not bool(item.get("is_phu_bao", false)):
				return 0.0
			var ch: int = int(item.get("charges", 0))
			var pb_t: int = int(item.get("tier", 0))
			if ch <= 0 or pb_t < npc_realm or pb_t > npc_realm + 2:
				return 0.0
			var em: float = maxf(0.0, element_match(gd, npc, item))
			return clampf(
				(
					0.35
					+ 0.35 * float(mini(2, pb_t - npc_realm))
					+ 0.20 * em
					+ 0.10 * (float(ch) / float(maxi(1, int(item.get("max_charges", 3)))))
				),
				0.0,
				1.0
			)

		"storage":
			return 0.65 if _storage_capacity_of(gd, item) > _npc_max_storage_capacity(gd, db, npc) else 0.0

		"pill":
			if not _MarketAppraisal.is_permanent_max_uses_pill(gd, item):
				return 0.0
			var tpl_p: String = str(item.get("template", ""))
			var eff_p: Dictionary = (gd.recipe(tpl_p) if gd != null else {}).get("effect", {}) as Dictionary
			var max_u_p: int = int(eff_p.get("max_uses", 0))
			return 0.65 if (max_u_p > 0 and not _is_max_uses_reached(npc, tpl_p, eff_p, false)) else 0.0

		"treasure":
			var tpl_t: String = str(item.get("template", ""))
			var tdef_t: Dictionary = gd.treasure(tpl_t) if gd != null else {}
			return 0.0 if _is_max_uses_reached(npc, tpl_t, tdef_t.get("effect", null), true) else 0.65

	return 0.0


## Auction-only sect-treasury / disciple-gift valuation for active Sect Elders (`truong_lao` / `tong_chu`)
## bidding on Great-Seat T4 artifacts (`realm == tier - 1`), `beast_egg`s, or non-market-bought `cong_phap`
## manuals (`MP-29` / `SB-10`). Pure read-only; returns `g_eval ∈ [0.0, 0.85]` (`0.0` when ineligible).
static func sect_treasury_gift_g_eval(
	_gd: GameData,
	_db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	fit_raw: float,
	is_great_seat: bool,
	consignor_sect_id: String = ""
) -> float:
	if npc.is_empty() or item.is_empty() or Market.is_npc_trade_banned(item):
		return 0.0
	var rank: String = str(npc.get("sect_rank", ""))
	if rank != "truong_lao" and rank != "tong_chu":
		return 0.0
	var sid: String = str(npc.get("sect_id", ""))
	if sid == "" or (consignor_sect_id != "" and sid == consignor_sect_id):
		return 0.0
	if bool(item.get("shelf_origin", false)):
		return 0.0
	var kind: String = str(item.get("kind", ""))
	var npc_realm: int = int(npc.get("realm_index", 0))
	match kind:
		"artifact":
			var tier: int = int(item.get("tier", 0))
			if not is_great_seat or tier < 4 or npc_realm < tier - 1 or fit_raw < 0.0:
				return 0.0
			return clampf(0.45 + 0.25 * fit_raw, 0.45, 0.80)
		"beast_egg":
			var egg_r: int = int(item.get("realm_index", 0))
			var rar: int = int(item.get("rarity", 1))
			if rar < 2:
				return 0.0
			if npc_realm < egg_r and not (is_great_seat and npc_realm >= maxi(2, egg_r - 1)):
				return 0.0
			return clampf(0.45 + 0.15 * maxf(0.0, fit_raw) + 0.10 * float(maxi(0, rar - 2)), 0.40, 0.85)
		"cong_phap":
			if bool(item.get("market_bought", false)):
				return 0.0
			var cp_tier: int = int(item.get("tier", 0))
			if npc_realm < maxi(1, cp_tier - 1):
				return 0.0
			return clampf(0.42 + 0.14 * float(clampi(cp_tier, 0, 4)) + 0.12 * maxf(0.0, fit_raw), 0.42, 0.85)
	return 0.0


static func _check_heir_eligible(
	gd: GameData,
	db: WorldDB,
	person: Dictionary,
	item: Dictionary,
	min_r: int,
	max_r: int,
	builds: BuildGenerator,
	item_tags_override: Variant,
	npc_tags_cache: Variant,
	npc_combat_cache: Variant
) -> bool:
	if person.is_empty() or not bool(person.get("alive", false)) or bool(person.get("is_beast", false)):
		return false
	var r: int = int(person.get("realm_index", 0))
	if r < min_r or r > max_r:
		return false
	return bool(
		(
			stage1_usability_and_fit(
				gd, db, person, item, builds, item_tags_override, true, npc_tags_cache, npc_combat_cache
			)
			. get("eligible", false)
		)
	)


## True iff [param npc] receives the `+0.25` collector/heir fodder baseline (`fodder_mult = 0.80`):
## `NpcTraits.held(npc).has("collector")` OR (`NpcTraits.held(npc).has("refiner")` on artifact/blueprint)
## OR a living `#46` disciple or child/heir passes Stage 1 (market.md Formula F7).
static func is_collector_or_heir_fit(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	item_tags_override: Variant = null,
	npc_tags_cache: Variant = null,
	npc_combat_cache: Variant = null,
	builds: BuildGenerator = null
) -> bool:
	if npc.is_empty() or item.is_empty():
		return false
	var kind: String = str(item.get("kind", ""))
	if _EvalCache.has_collector_or_refiner_fast(npc, kind == "artifact" or kind == "artifact_blueprint"):
		return true
	var npc_id: String = str(npc.get("id", ""))
	if db == null or npc_id == "" or Market.is_npc_trade_banned(item):
		return false
	var min_r: int = -999
	var max_r: int = 999
	match kind:
		"artifact", "insect_brood":
			min_r = int(item.get("tier", 0))
		"cong_phap":
			min_r = int(item.get("tier", 0)) - 1
		"beast_egg":
			min_r = int(item.get("realm_index", 0))
		"diagram_manual":
			var drec_h: Dictionary = _diagram_record_of(gd, str(item.get("diagram_id", "")))
			if drec_h.is_empty():
				return false
			min_r = int(drec_h.get("realm_min", 0))
		"artifact_blueprint":
			min_r = int(_refining_bp_req(gd, int(item.get("grade", 0)))[1]) - 1
		"talisman":
			if bool(item.get("is_phu_bao", false)):
				if int(item.get("charges", 0)) < 1:
					return false
				var pb_th: int = int(item.get("tier", 0))
				min_r = pb_th - 2
				max_r = pb_th
		"talisman_pattern":
			if bool(item.get("is_phu_bao_pattern", false)):
				min_r = int(_talisman_pb_req(gd, int(item.get("tier_hint", 2)))[0])
	if db.is_tie_index_ready():
		var tie_ix: Dictionary = db.tie_index_view()
		if tie_ix.has(npc_id):
			var ce_h: Dictionary = _ensure_npc_cache_entry(npc_combat_cache, npc_id)
			var discs: PackedStringArray = _EvalCache.disciple_ids_of(db, npc_id, tie_ix, db.table_view("ties"), ce_h)
			if not discs.is_empty():
				var people_tbl: Dictionary = db.table_view("people")
				for disc_id in discs:
					if _check_heir_eligible(gd, db, people_tbl.get(disc_id, {}) as Dictionary, item, min_r, max_r, builds, item_tags_override, npc_tags_cache, npc_combat_cache):
						return true
		return false
	for tie in db.ties_of_any(npc_id):
		if (
			tie is Dictionary
			and (tie as Dictionary).get("pin", null) is Dictionary
			and str(((tie as Dictionary)["pin"] as Dictionary).get("su_do", "")) == npc_id
		):
			var a_id: String = str((tie as Dictionary).get("a", ""))
			var disc_id: String = str((tie as Dictionary).get("b", "")) if a_id == npc_id else a_id
			if disc_id != "" and disc_id != npc_id and _check_heir_eligible(gd, db, db.peek_record("people", disc_id), item, min_r, max_r, builds, item_tags_override, npc_tags_cache, npc_combat_cache):
				return true
	return false


## Smooth continuous `WTP_mult`, personal valuation `V_npc`, provenance anti-flip caps (`0.55` / `0.80`),
## permanent `max_uses` `0.79` cap on BOTH `if` and `else` branches (Barter & player-consign), and
## structured [Breakdown] payload (market.md Formula F7, AC-MK-13a, AC-MK-13b).
static func compute_wtp(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	channel: String,
	s_abs: int,
	g_eval: float,
	fit_raw: float,
	consignor_id: String = "",
	include_breakdown: bool = true,
	v_app_override: int = -1,
	item_tags_override: Variant = null,
	npc_tags_cache: Variant = null,
	npc_combat_cache: Variant = null,
	builds: BuildGenerator = null,
	min_v_npc: int = 0
) -> Dictionary:
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var fodder_base: float = float(app_cfg.get("fodder_mult_base", 0.55))
	var collector_bonus: float = float(app_cfg.get("fodder_mult_collector_bonus", 0.25))
	var barter_cap: float = float(app_cfg.get("barter_bid_cap", 1.15))
	var auction_cap: float = float(app_cfg.get("auction_bid_cap", 1.35))
	var max_uses_cap: float = float(app_cfg.get("max_uses_upgrade_cap", 0.79))
	var eval_half: float = maxf(1e-6, float(app_cfg.get("eval_half", 0.35)))
	var prov_cap: float = float(app_cfg.get("provenance_resale_cap", 0.55))
	var auc_lock_s: int = int(app_cfg.get("auction_resale_lock_seasons", 4))
	var auc_barter_cap: float = float(app_cfg.get("auction_resale_barter_cap", 0.80))

	var is_shelf_origin: bool = bool(item.get("shelf_origin", false))
	var kind: String = str(item.get("kind", ""))
	var is_market_bought_cp: bool = kind == "cong_phap" and bool(item.get("market_bought", false))
	var is_upgrade: bool = g_eval > 0.0 and fit_raw >= 0.0
	var is_max_uses: bool = _MarketAppraisal.is_permanent_max_uses_pill(gd, item)
	var is_auction: bool = channel == "auction"
	var max_uses_clamped: bool = is_max_uses and not (is_auction and consignor_id == "")
	var upgrade_cap: float = max_uses_cap if max_uses_clamped else (auction_cap if is_auction else barter_cap)

	var v_app: int = v_app_override if v_app_override >= 0 else _MarketAppraisal.v_appraised(gd, item)
	var u: float = (1.0 + eval_half) * g_eval / (g_eval + eval_half) if is_upgrade else 0.0
	var auc_locked: bool = (
		channel == "barter"
		and item.has("auction_bought_s")
		and (s_abs - int(item.get("auction_bought_s", 0))) < auc_lock_s
	)
	var collector_fit: bool = false
	if include_breakdown:
		collector_fit = is_collector_or_heir_fit(
			gd, db, npc, item, item_tags_override, npc_tags_cache, npc_combat_cache, builds
		)
	elif not (is_shelf_origin or is_market_bought_cp) and v_app > 0:
		var fodder_hi: float = fodder_base + collector_bonus
		var mult_lo: float = (
			minf(upgrade_cap, fodder_base + maxf(0.0, upgrade_cap - fodder_base) * u)
			if is_upgrade
			else minf(upgrade_cap, fodder_base)
		)
		var mult_hi: float = (
			minf(upgrade_cap, fodder_hi + maxf(0.0, upgrade_cap - fodder_hi) * u)
			if is_upgrade
			else minf(upgrade_cap, fodder_hi)
		)
		if auc_locked:
			mult_lo = minf(mult_lo, auc_barter_cap)
			mult_hi = minf(mult_hi, auc_barter_cap)
		var v_lo: int = maxi(1, int(floor(float(v_app) * mult_lo)))
		var v_hi: int = maxi(1, int(floor(float(v_app) * mult_hi)))
		if v_hi > v_lo and (min_v_npc <= 0 or v_hi >= min_v_npc):
			collector_fit = is_collector_or_heir_fit(
				gd, db, npc, item, item_tags_override, npc_tags_cache, npc_combat_cache, builds
			)

	var fodder_mult: float = fodder_base + (collector_bonus if collector_fit else 0.0)
	var wtp_mult: float = (
		minf(upgrade_cap, fodder_mult + maxf(0.0, upgrade_cap - fodder_mult) * u)
		if is_upgrade
		else minf(upgrade_cap, fodder_mult)
	)
	var pre_prov_mult: float = wtp_mult
	var prov_flag: String = ""
	if is_shelf_origin or is_market_bought_cp:
		wtp_mult = prov_cap
		prov_flag = "shelf_origin" if is_shelf_origin else "market_bought"
	elif auc_locked and wtp_mult > auc_barter_cap:
		wtp_mult = auc_barter_cap
		prov_flag = "auction_resale_lock"

	var v_npc: int = 0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * wtp_mult)))
	var bd_dict: Dictionary = {}
	if include_breakdown:
		var b := Breakdown.new("NPC Barter valuation" if channel == "barter" else "NPC Auction valuation")
		if v_app <= 0:
			b.base("Unavailable", 0.0)
		else:
			b.base("Appraised value (V_appraised)", float(v_app))
			if is_upgrade:
				b.mul("Build-upgrade WTP multiplier", pre_prov_mult)
				if max_uses_clamped and pre_prov_mult >= max_uses_cap - 1e-9:
					b.clamp_to(-INF, float(v_app) * max_uses_cap, "Permanent elixir private-resale cap (0.79x)", "ceil")
			else:
				b.mul("Collector/heir resale baseline" if collector_fit else "Resale fodder baseline", fodder_mult)
				if pre_prov_mult < fodder_mult - 1e-9:
					b.clamp_to(
						-INF, float(v_app) * pre_prov_mult, "Permanent elixir private-resale cap (0.79x)", "ceil"
					)
			if prov_flag == "shelf_origin":
				b.clamp_to(-INF, float(v_app) * prov_cap, "Shelf-origin provenance cap (0.55x)", "ceil")
			elif prov_flag == "market_bought":
				b.clamp_to(-INF, float(v_app) * prov_cap, "Market-bought manual cap (0.55x)", "ceil")
			elif prov_flag == "auction_resale_lock":
				b.clamp_to(-INF, float(v_app) * auc_barter_cap, "Recent Auction resale cap (0.80x)", "ceil")
			if absf(float(v_npc) - b.total) > 1e-9:
				b.add("Rounding (floor)", float(v_npc) - b.total)
		bd_dict = b.to_dict()

	return {
		"v_appraised": v_app,
		"wtp_mult": wtp_mult,
		"v_npc": v_npc,
		"fodder_mult": fodder_mult,
		"upgrade_cap": upgrade_cap,
		"u": u,
		"g_eval": g_eval,
		"fit_raw": fit_raw,
		"is_upgrade": is_upgrade,
		"will_equip": kind == "artifact" and g_eval > 0.0 and fit_raw >= 0.0,
		"collector_or_heir_fit": collector_fit,
		"is_max_uses_pill": is_max_uses,
		"max_uses_capped": max_uses_clamped,
		"provenance_cap": prov_flag,
		"breakdown": bd_dict,
	}


## Full 2-Stage Funnel evaluation for one [param npc] and one [param item] (Stage 1 -> Stage 2A/2B -> WTP).
## Pure read-only: never mutates live `WorldDB` NPC records or `session.rng`.
static func evaluate_item(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	channel: String,
	s_abs: int,
	game_seed: int,
	consignor_id: String = "",
	builds: BuildGenerator = null,
	use_proxy: bool = false
) -> Dictionary:
	var s1: Dictionary = stage1_usability_and_fit(gd, db, npc, item, builds)
	var fit_raw: float = float(s1.get("fit_raw", 0.0))
	var g_eval: float = 0.0
	var mirror: Dictionary = {}
	var kind: String = str(item.get("kind", ""))
	if bool(s1.get("eligible", false)):
		if kind == "artifact":
			mirror = eval_mirror_duels(
				gd,
				db,
				npc,
				item,
				game_seed,
				str(s1.get("target_slot", "")),
				str(s1.get("displaced_id", "")),
				builds,
				fit_raw,
				use_proxy
			)
			g_eval = float(mirror.get("g_eval", 0.0))
		elif s1.has("companion_g_eval"):
			g_eval = float(s1.get("companion_g_eval", 0.0))
		else:
			g_eval = eval_stage2b(gd, db, npc, item, fit_raw, builds)
	var wtp: Dictionary = compute_wtp(
		gd, db, npc, item, channel, s_abs, g_eval, fit_raw, consignor_id, true, -1, null, null, null, builds
	)
	(
		wtp
		. merge(
			{
				"item_id": str(item.get("id", "")),
				"item_name": str(item.get("name", item.get("id", ""))),
				"kind": kind,
				"eligible": bool(s1.get("eligible", false)),
				"usable": bool(s1.get("usable", false)),
				"reason": str(s1.get("reason", "")),
				"target_slot": str(s1.get("target_slot", "")),
				"displaced_id": str(s1.get("displaced_id", "")),
				"elem_match": float(s1.get("elem_match", 0.0)),
				"tag_overlap": float(s1.get("tag_overlap", 0.0)),
				"set_gain": float(s1.get("set_gain", 0.0)),
				"mirror": mirror,
			},
			true
		)
	)
	return wtp


## Computes an NPC's Barter ask price on one unit of their own unequipped Tier-2 surplus
## (`V_npc_ask = max(1, ceil(V_appraised * ask_mult - 1e-6))`, `ask_mult = 1.25`; market.md Formula F7).
static func npc_surplus_ask(gd: GameData, item: Dictionary) -> Dictionary:
	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var ask_mult: float = float(_MarketAppraisal.config(gd).get("ask_mult", 1.25))
	var v_ask: int = 0 if v_app <= 0 else maxi(1, int(ceil(float(v_app) * ask_mult - 1e-6)))
	var b := Breakdown.new("NPC Barter surplus ask")
	if v_app <= 0:
		b.base("Unavailable", 0.0)
	else:
		b.base("Appraised value (V_appraised)", float(v_app))
		b.mul("NPC unequipped surplus ask", ask_mult)
		if absf(float(v_ask) - b.total) > 1e-9:
			b.add("Rounding (ceil)", float(v_ask) - b.total)
	return {"v_appraised": v_app, "ask_mult": ask_mult, "v_ask": v_ask, "breakdown": b.to_dict()}


# --- Internal Helpers -------------------------------------------------------------


static func _compile_bf(gd: GameData, bf: Dictionary) -> RefCounted:
	return (
		FightBackend.compile_build_file(gd, bf, [])
		if FightBackend.get_core() != null
		else FighterCompiler.from_build_file(bf, gd)
	)


static func _as_array(v: Variant) -> Array:
	return v as Array if v is Array else []


static func _skill_level(npc: Dictionary, skill_id: String) -> int:
	var sk_v: Variant = npc.get("skills", null)
	if not (sk_v is Dictionary):
		return 0
	var entry: Variant = (sk_v as Dictionary).get(skill_id, null)
	return int((entry as Dictionary).get("level", 0)) if entry is Dictionary else (int(entry) if entry != null else 0)


static func _tech_def(entry: Variant) -> Dictionary:
	if not (entry is Dictionary):
		return {}
	var d: Dictionary = entry as Dictionary
	return d["def"] as Dictionary if d.get("def", null) is Dictionary else d


static func _single_element_match(gd: GameData, npc: Dictionary, el: String) -> float:
	if el == "":
		return 0.0
	var lc_v: Variant = npc.get("linh_can", npc.get("root", {}))
	var lc: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}
	var els: Dictionary = lc.get("elements", {}) as Dictionary if lc.get("elements", null) is Dictionary else {}
	var vars: Dictionary = lc.get("variants", {}) as Dictionary if lc.get("variants", null) is Dictionary else {}
	var direct: bool = float(els.get(el, 0.0)) > 0.0 or float(vars.get(el, 0.0)) > 0.0
	var constituents: Array = _variant_constituents(gd, el)
	var const_match: bool = false
	for cel in constituents:
		var cs: String = str(cel)
		if float(els.get(cs, 0.0)) > 0.0 or float(vars.get(cs, 0.0)) > 0.0:
			const_match = true
			break
	if not const_match:
		for vk in vars:
			if float(vars.get(vk, 0.0)) > 0.0 and _variant_constituents(gd, str(vk)).has(el):
				const_match = true
				break
	var cp_match: bool = false
	var main_k: String = str(npc.get("main_tech", ""))
	var techs_v: Variant = npc.get("techniques", null)
	if main_k != "" and techs_v is Dictionary and (techs_v as Dictionary).has(main_k):
		var cp_names: Array = _as_array(_tech_def((techs_v as Dictionary)[main_k]).get("names", null))
		cp_match = cp_names.has(el)
		if not cp_match:
			for cel in constituents:
				if cp_names.has(str(cel)):
					cp_match = true
					break
	return 1.0 if (direct and cp_match) else (0.5 if (direct or const_match) else -0.70)


static func _append_unique_strs(out: Array, src: Array) -> void:
	for v in src:
		var s: String = str(v)
		if s != "" and not out.has(s):
			out.append(s)


static func _variant_constituents(gd: GameData, el: String) -> Array:
	if gd == null or el == "":
		return []
	var gid: int = gd.get_instance_id()
	if _vc_gd_id != gid or not is_instance_id_valid(_vc_gd_id) or not is_same(instance_from_id(_vc_gd_id), gd):
		_vc_gd_id = gid
		_vc_cache.clear()
	if _vc_cache.get(el) is Array:
		return _vc_cache[el] as Array
	var out: Array = []
	var lc_cfg: Variant = gd.attributes().get("linh_can", null)
	if (
		lc_cfg is Dictionary
		and (lc_cfg as Dictionary).get("variant_parents", null) is Dictionary
		and ((lc_cfg as Dictionary)["variant_parents"] as Dictionary).has(el)
	):
		_append_unique_strs(out, Array(((lc_cfg as Dictionary)["variant_parents"] as Dictionary)[el]))
	var vdef: Dictionary = gd.variant(el)
	if not vdef.is_empty():
		_append_unique_strs(out, Array(vdef.get("requires", [])))
	if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
		var vc: Variant = gd.file("creatures_linh_thu").get("variant_constituents", null)
		if vc is Dictionary and (vc as Dictionary).has(el):
			_append_unique_strs(out, Array((vc as Dictionary)[el]))
	_vc_cache[el] = out
	return out


static func _npc_has_other_set_piece(
	gd: GameData, db: WorldDB, npc: Dictionary, set_id: String, item_named_id: String, item_id: String
) -> bool:
	return _EvalCache.npc_has_other_set_piece_fast(gd, db, npc, set_id, item_named_id, item_id, {})


static func _eff_tree(gd: GameData, builds: BuildGenerator) -> DaoDoTree:
	return builds.dao_do_tree() if builds != null else (DaoDoTree.load_map(gd) if (gd != null and gd.registry != null and gd.registry.has_file(DaoDoTree.MAP_FILE)) else null)


static func _get_npc_combat_snap(
	gd: GameData, db: WorldDB, npc: Dictionary, builds: BuildGenerator, npc_combat_cache: Variant
) -> Dictionary:
	var nid: String = str(npc.get("id", ""))
	var hd: Dictionary = _ensure_npc_cache_entry(npc_combat_cache, nid)
	if hd.has("clone") and hd.has("sh"):
		return hd
	var clone := Character.from_dict(npc)
	var sh: StatSheet = StatSheet.build_combat(clone, gd, db, _eff_tree(gd, builds))
	if npc_combat_cache is Dictionary and nid != "":
		hd["clone"] = clone
		hd["sh"] = sh
		return hd
	return {"clone": clone, "sh": sh}


static func _fast_fits(gd: GameData, art: Dictionary, slot: String, meta: Dictionary) -> bool:
	if slot == EquipSlots.EXTRA:
		return true
	var allowed: Array = _as_array((meta.get("slot_roles", {}) as Dictionary).get(slot, null))
	var r_arr: Array = (
		art["roles"] as Array
		if (art.has("roles") and art["roles"] is Array)
		else _as_array(gd.artifact_base(str(art.get("base", ""))).get("roles", null))
	)
	for r in r_arr:
		if allowed.has(r):
			return true
	return false


static func _get_fast_base_assign(
	gd: GameData, db: WorldDB, npc: Dictionary, meta: Dictionary, cache_entry: Dictionary
) -> Dictionary:
	if cache_entry.has("_base_assign"):
		return cache_entry["_base_assign"] as Dictionary
	var eq_list: Array = _as_array(npc.get("equipped", null))
	var eq_slots: Dictionary = (
		npc.get("equip_slots", {}) as Dictionary if npc.get("equip_slots", null) is Dictionary else {}
	)
	var nid_ba: String = str(npc.get("id", ""))
	var use_persist_ba: bool = db != null and gd != null and nid_ba != ""
	var db_id_ba: int = db.get_instance_id() if use_persist_ba else 0
	var gid_ba: int = gd.get_instance_id() if use_persist_ba else 0
	var use_mt_ba: bool = use_persist_ba and _EvalCache.is_main_thread()
	if use_mt_ba:
		var mt_ba: Variant = _EvalCache.get_mt_base_assign(db, gid_ba, nid_ba, eq_list, eq_slots)
		if mt_ba is Dictionary:
			cache_entry["_base_assign"] = mt_ba
			return mt_ba as Dictionary
	elif use_persist_ba:
		_ensure_evictor_registered()
		var hit_res_ba: Dictionary = {}
		var found_ba: bool = false
		_baseline_mutex.lock()
		var sub_v_ba: Variant = _base_assign_by_db.get(db_id_ba)
		if sub_v_ba is Dictionary and (sub_v_ba as Dictionary).get(nid_ba) is Array:
			var e_ba: Array = (sub_v_ba as Dictionary)[nid_ba] as Array
			if int(e_ba[0]) == gid_ba and (e_ba[1] as Array) == eq_list and (e_ba[2] as Dictionary) == eq_slots:
				hit_res_ba = e_ba[3] as Dictionary
				found_ba = true
		_baseline_mutex.unlock()
		if found_ba:
			cache_entry["_base_assign"] = hit_res_ba
			return hit_res_ba
	var base_slot_names: Array = meta.get("base_slot_names", []) as Array
	var base_slot_sizes: Dictionary = meta.get("base_slot_sizes", {}) as Dictionary
	var free: Dictionary = {}
	for slot in base_slot_names:
		free[slot] = int(base_slot_sizes.get(slot, 0))
	var slot_of: Dictionary = {}
	var arts: Dictionary = {}
	var used_in_order: Array = []
	var has_item_slot_mod: bool = false
	for raw_id in eq_list:
		var item_id: String = str(raw_id)
		var art: Dictionary = db.get_record("items", item_id) if db != null else {}
		if not art.is_empty():
			arts[item_id] = art
			used_in_order.append(item_id)
			if not has_item_slot_mod:
				for ln in ItemStats.lines(art):
					var lst: String = str((ln as Dictionary).get("stat", ""))
					if lst == "bonus_slots" or lst == "single_artifact":
						has_item_slot_mod = true
						break
	for item_id in used_in_order:
		var want: String = str(eq_slots.get(item_id, ""))
		if (
			want != ""
			and want != EquipSlots.EXTRA
			and int(free.get(want, 0)) > 0
			and _fast_fits(gd, arts[item_id] as Dictionary, want, meta)
		):
			slot_of[item_id] = want
			free[want] = int(free[want]) - 1
	for item_id in used_in_order:
		if slot_of.has(item_id):
			continue
		slot_of[item_id] = EquipSlots.EXTRA
		if str(eq_slots.get(item_id, "")) == EquipSlots.EXTRA:
			continue
		for slot in base_slot_names:
			if int(free[slot]) > 0 and _fast_fits(gd, arts[item_id] as Dictionary, str(slot), meta):
				slot_of[item_id] = slot
				free[slot] = int(free[slot]) - 1
				break
	var extra_count: int = 0
	var has_neg_base_art_slot: bool = false
	for item_id in used_in_order:
		if str(slot_of.get(item_id, EquipSlots.EXTRA)) == EquipSlots.EXTRA:
			extra_count += 1
		elif ItemStats.total(arts[item_id] as Dictionary, "artifact_slots") < 0.0:
			has_neg_base_art_slot = true
	var res := {
		"free": free,
		"extra_count": extra_count,
		"used_in_order": used_in_order,
		"has_neg_base_art_slot": has_neg_base_art_slot,
		"has_item_slot_mod": has_item_slot_mod
	}
	cache_entry["_base_assign"] = res
	if use_mt_ba:
		_EvalCache.put_mt_base_assign(db, gid_ba, nid_ba, eq_list, eq_slots, res)
	if use_persist_ba:
		_ensure_evictor_registered()
		_store_db_sub_entry(
			_base_assign_by_db, db_id_ba, nid_ba, [gid_ba, eq_list.duplicate(), eq_slots.duplicate(), res]
		)
	return res


static func _arr_has_int(arr: Array, target: int) -> bool:
	for v in arr:
		if typeof(v) in [TYPE_INT, TYPE_FLOAT] and int(v) == target:
			return true
	return false


static func _rows_touch_slot_stats(rows: Array, nested_key: String = "") -> bool:
	for row in rows:
		if not (row is Dictionary):
			continue
		if nested_key == "":
			if _SLOT_WATCH_STATS.has(str((row as Dictionary).get("stat", ""))):
				return true
		else:
			for m in _as_array((row as Dictionary).get(nested_key, null)):
				if m is Dictionary and _SLOT_WATCH_STATS.has(str((m as Dictionary).get("stat", ""))):
					return true
	return false


static func _npc_fast_slot_flags(gd: GameData, npc: Dictionary, meta: Dictionary) -> Dictionary:
	var unsafe := {"safe": false, "bonus_slots": 0}
	var bonus_slots: int = (
		int(meta.get("cap17_bonus_slots", -1)) if _arr_has_int(_as_array(npc.get("capabilities", null)), 17) else 0
	)
	if bool(meta.get("any_variant_slot", false)):
		var lc_v: Variant = npc.get("linh_can", null)
		if (
			lc_v is Dictionary
			and (lc_v as Dictionary).get("variants", null) is Dictionary
			and not ((lc_v as Dictionary)["variants"] as Dictionary).is_empty()
		):
			return unsafe
	if (
		(bool(meta.get("any_perk_slot", false)) and not _as_array(npc.get("perks", null)).is_empty())
		or (bool(meta.get("any_edge_slot", false)) and bool(npc.get("has_edge", false)))
		or (bool(meta.get("any_set_slot", false)) and not _as_array(npc.get("equipped", null)).is_empty())
		or (
			bool(meta.get("any_formation_slot", false))
			and npc.get("formations", null) is Dictionary
			and not (npc["formations"] as Dictionary).is_empty()
		)
		or (bool(meta.get("any_hall_slot", false)) and str(npc.get("sect_id", "")) != "")
	):
		return unsafe
	var tree_nodes_arr: Array = _as_array(npc.get("tree_nodes", null))
	if not tree_nodes_arr.is_empty():
		if not bool(meta.get("effects_loaded", false)):
			var tree_eff_nodes: Dictionary = meta.get("tree_effect_nodes", {}) as Dictionary
			if not tree_eff_nodes.is_empty():
				for tn in tree_nodes_arr:
					if tree_eff_nodes.has(int(tn)):
						_ensure_slot_meta_effects(gd, meta)
						break
		var tree_slot_nodes: Dictionary = meta.get("tree_slot_nodes", {}) as Dictionary
		if not tree_slot_nodes.is_empty():
			for tn in tree_nodes_arr:
				if tree_slot_nodes.has(int(tn)):
					return unsafe
	var trait_slot_ids: Dictionary = meta.get("trait_slot_ids", {}) as Dictionary
	if (
		not trait_slot_ids.is_empty()
		and npc.get("npc_traits", null) is Dictionary
		and not (npc["npc_traits"] as Dictionary).is_empty()
	):
		for tr_id in NpcTraits.held(npc):
			if trait_slot_ids.has(str(tr_id)):
				return unsafe
	if (
		_rows_touch_slot_stats(_as_array(npc.get("tie_rows", null)))
		or _rows_touch_slot_stats(_as_array(npc.get("interaction_buffs", null)))
		or _rows_touch_slot_stats(_as_array(npc.get("quest_boons", null)), "mods")
		or _rows_touch_slot_stats(_as_array(npc.get("tribulation_buffs", null)), "mods")
	):
		return unsafe
	var techs_v: Variant = npc.get("techniques", null)
	if techs_v is Dictionary:
		var techs_d: Dictionary = techs_v as Dictionary
		for tk in _slotted_tech_keys(npc):
			if techs_d.has(tk) and _rows_touch_slot_stats(_as_array(_tech_def(techs_d[tk]).get("bonuses", null))):
				return unsafe
	return {"safe": true, "bonus_slots": bonus_slots}


static func _record_only_tag(only_tag_effects: Dictionary, active_only_tags: Array[String], raw_ef: String) -> void:
	if raw_ef != "":
		var sh: String = raw_ef.split(" (")[0]
		if only_tag_effects.has(sh):
			var ot: String = str(only_tag_effects[sh])
			if not active_only_tags.has(ot):
				active_only_tags.append(ot)


static func _extract_npc_diagram_arts(
	gd: GameData, db: WorldDB, npc: Dictionary, used_ids: Array, slots: int, meta: Dictionary
) -> Array:
	var caps: Array = _as_array(npc.get("capabilities", null))
	if _arr_has_int(caps, 16) and _arr_has_int(caps, 17):
		return []
	var lib: Dictionary = gd.file(FighterCompiler.LIBRARY_FILE)
	var typical: Array = _as_array(lib.get("typical", null))
	if typical.is_empty():
		return []
	var base_typ: Dictionary = typical[clampi(int(npc.get("realm_index", 0)), 0, typical.size() - 1)] as Dictionary
	var lib_arts: Dictionary = lib.get("arts", {}) as Dictionary
	var lib_items: Dictionary = lib.get("items", {}) as Dictionary
	var lib_bases: Dictionary = lib.get("bases", {}) as Dictionary
	var lib_tech_effects: Dictionary = lib.get("tech_effects", {}) as Dictionary
	var lc_d: Dictionary = npc.get("linh_can", {}) as Dictionary if npc.get("linh_can", null) is Dictionary else {}
	var lc_els: Dictionary = lc_d.get("elements", {}) as Dictionary if lc_d.get("elements", null) is Dictionary else {}
	var lc_vars: Dictionary = lc_d.get("variants", {}) as Dictionary if lc_d.get("variants", null) is Dictionary else {}

	var raw_arts: Array = []
	var art_seen: Dictionary = {}
	var only_tag_effects: Dictionary = meta.get("only_tag_effects", {}) as Dictionary
	var active_only_tags: Array[String] = []
	var has_ot_check: bool = not only_tag_effects.is_empty()

	var techs_v: Variant = npc.get("techniques", null)
	if techs_v is Dictionary:
		var techs_d: Dictionary = techs_v as Dictionary
		for key_s in _slotted_tech_keys(npc):
			if not techs_d.has(key_s) or not (techs_d[key_s] is Dictionary):
				continue
			var e: Dictionary = techs_d[key_s] as Dictionary
			if not (e.get("def", null) is Dictionary):
				continue
			var edef: Dictionary = e["def"] as Dictionary
			var cp_names: Array = _as_array(edef.get("names", null))
			if not cp_names.is_empty():
				var usable_cp: bool = false
				for nm_v in cp_names:
					if lc_els.has(str(nm_v)) or lc_vars.has(str(nm_v)):
						usable_cp = true
						break
				if not usable_cp:
					continue
			var layer: int = int(e.get("layer", 0))
			for ab in _as_array(edef.get("abilities", null)):
				if ab is Dictionary:
					var aid: String = str((ab as Dictionary).get("ability_id", ""))
					if (
						layer >= int((ab as Dictionary).get("unlock_layer", 1))
						and lib_arts.has(aid)
						and raw_arts.size() < slots
						and not art_seen.has(aid)
					):
						art_seen[aid] = true
						raw_arts.append({"lib": aid})
			if has_ot_check:
				var te_list: Variant = edef.get("effects", null)
				if not (te_list is Array) or (te_list as Array).is_empty():
					te_list = lib_tech_effects.get(str(edef.get("tech_id", key_s)), [])
				for ef in _as_array(te_list):
					if ef is Dictionary and layer < int((ef as Dictionary).get("unlock_layer", 1)):
						continue
					_record_only_tag(
						only_tag_effects,
						active_only_tags,
						str((ef as Dictionary).get("name", "")) if ef is Dictionary else str(ef)
					)

	if db != null:
		for raw_iid in used_ids:
			var rec: Dictionary = db.get_record("items", str(raw_iid))
			if rec.is_empty():
				continue
			var named: String = str(rec.get("named", ""))
			if named != "":
				if not lib_items.has(named):
					continue
				var nit: Dictionary = lib_items[named] as Dictionary
				for aid_v in _as_array(nit.get("arts", null)):
					var aids: String = str(aid_v)
					if raw_arts.size() < slots and not art_seen.has(aids):
						art_seen[aids] = true
						raw_arts.append({"lib": aids})
				if has_ot_check:
					for ef_i in _as_array(nit.get("effects", null)):
						_record_only_tag(only_tag_effects, active_only_tags, str(ef_i))
				continue
			var b: Dictionary = lib_bases.get(str(rec.get("base", "")), {}) as Dictionary
			var common_art: String = str(b.get("common_art", ""))
			if (
				_as_array(b.get("roles", null)).has("weapon")
				and common_art != ""
				and lib_arts.has(common_art)
				and raw_arts.size() < slots
				and not art_seen.has(common_art)
			):
				art_seen[common_art] = true
				raw_arts.append({"lib": common_art})

	if raw_arts.is_empty():
		var typ_arts: Array = _as_array(base_typ.get("arts", null))
		for i in mini(slots, typ_arts.size()):
			raw_arts.append(typ_arts[i])

	if has_ot_check:
		var tot_nodes: Dictionary = meta.get("tree_only_tag_nodes", {}) as Dictionary
		if not tot_nodes.is_empty():
			for tn in _as_array(npc.get("tree_nodes", null)):
				var tn_i: int = int(tn)
				if tot_nodes.has(tn_i) and not active_only_tags.has(str(tot_nodes[tn_i])):
					active_only_tags.append(str(tot_nodes[tn_i]))

	var purity_built: bool = false
	var purity: Dictionary = {}
	var out_arts: Array = []
	for i in raw_arts.size():
		if not (raw_arts[i] is Dictionary):
			continue
		var a: Dictionary = raw_arts[i] as Dictionary
		var aid_out: String
		var tags_out: Array
		if a.has("lib"):
			var aid_lib: String = str(a["lib"])
			if not lib_arts.has(aid_lib):
				continue
			var s: Dictionary = lib_arts[aid_lib] as Dictionary
			var req_v: Variant = s.get("requires", null)
			if req_v is Dictionary and not (req_v as Dictionary).is_empty():
				if not purity_built:
					purity_built = true
					var lc_obj: LinhCan = LinhCan.from_dict(lc_d)
					var to_engine: Dictionary = (
						gd.file("combat_engine").get("CHARACTER_MODS", {}).get("scope_element", {}) as Dictionary
					)
					for el_k in (
						Array(lc_obj.elements.keys()) + Array(lc_obj.variants.keys()) + Array(lc_obj.road.keys())
					):
						var el_s: String = str(el_k)
						if to_engine.has(el_s) and lc_obj.purity(el_s) > 0.0:
							purity[to_engine[el_s]] = lc_obj.purity(el_s)
				if BuildFileCompiler._root_gate(req_v, purity) != "":
					continue
			aid_out = str(s.get("id", aid_lib))
			tags_out = Array(s.get("tags", []))
		else:
			aid_out = str(a.get("id", "art%d" % (i + 1)))
			tags_out = Array(a.get("tags", []))
		var ok_ot: bool = true
		for ot_req in active_only_tags:
			if not tags_out.has(ot_req):
				ok_ot = false
				break
		if ok_ot:
			out_arts.append({"id": aid_out, "tags": tags_out})
	return out_arts


static func _pick_artifact_slot_target(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	item: Dictionary,
	builds: BuildGenerator,
	npc_combat_cache: Variant = null
) -> Dictionary:
	if gd != null:
		var meta_p: Dictionary = _slot_meta_for(gd, builds.dao_do_tree() if builds != null else null)
		var base_assign: Dictionary = _get_fast_base_assign(
			gd, db, npc, meta_p, _ensure_npc_cache_entry(npc_combat_cache, str(npc.get("id", "")))
		)
		var free_map: Dictionary = base_assign.free as Dictionary
		for slot in meta_p.base_slot_names as Array:
			var slot_s: String = str(slot)
			if int(free_map.get(slot_s, 0)) > 0 and _fast_fits(gd, item, slot_s, meta_p):
				return {"ok": true, "target_slot": slot_s, "displaced_id": "", "reason": ""}
		var extra_arr: Array = meta_p.extra_slots_by_realm as Array
		var min_extra: int = int(extra_arr[clampi(int(npc.get("realm_index", 0)), 0, extra_arr.size() - 1)])
		if (
			int(base_assign.extra_count) < min_extra
			and not bool(base_assign.has_neg_base_art_slot)
			and not bool(base_assign.has_item_slot_mod)
		):
			if bool(_npc_fast_slot_flags(gd, npc, meta_p).safe):
				return {"ok": true, "target_slot": EquipSlots.EXTRA, "displaced_id": "", "reason": ""}

	var snap: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
	var clone: Character = snap["clone"] as Character
	var sh: StatSheet = snap["sh"] as StatSheet
	var free_slot: String = EquipSlots.slot_for(clone, gd, db, sh, item, "", true)
	if free_slot != "":
		return {"ok": true, "target_slot": free_slot, "displaced_id": "", "reason": ""}

	var ctrl: Dictionary = _get_snap_ctrl(snap, clone, gd, db, sh)
	var slot_of: Dictionary = ctrl.get("slot_of", {}) as Dictionary
	var used_ids: Array = Array(ctrl.get("used", []))
	var set_piece_counts: Dictionary = {}
	var used_items: Dictionary = {}
	for eid_v in used_ids:
		var eid: String = str(eid_v)
		var eq_it: Dictionary = db.get_record("items", eid) if db != null else {}
		if eq_it.is_empty():
			continue
		used_items[eid] = eq_it
		var eq_nid: String = str(eq_it.get("named", ""))
		if eq_nid != "":
			var eq_sid: String = _ItemSets.set_of(gd, eq_nid)
			if eq_sid != "":
				if not set_piece_counts.has(eq_sid):
					set_piece_counts[eq_sid] = {}
				(set_piece_counts[eq_sid] as Dictionary)[eq_nid] = true

	var nat_id: String = clone.natal_item_id if clone.natal_item_id != "" else clone.nurtured_id
	var unprotected: Array = []
	var protected: Array = []
	for eid_v in used_ids:
		var eid: String = str(eid_v)
		if not used_items.has(eid):
			continue
		var sl: String = str(slot_of.get(eid, EquipSlots.EXTRA))
		if not EquipSlots.fits(gd, item, sl):
			continue
		var eq_it: Dictionary = used_items[eid] as Dictionary
		var eq_nid: String = str(eq_it.get("named", ""))
		var is_set_comp: bool = (
			eq_nid != "" and (set_piece_counts.get(_ItemSets.set_of(gd, eq_nid), {}) as Dictionary).size() >= 2
		)
		var entry := {"id": eid, "slot": sl, "item": eq_it, "v": _MarketAppraisal.v_appraised(gd, eq_it)}
		if (nat_id != "" and eid == nat_id) or _is_item_unique(gd, eq_it) or is_set_comp:
			protected.append(entry)
		else:
			unprotected.append(entry)

	var sort_weakest := func(a: Dictionary, b: Dictionary) -> bool:
		var va: int = int(a.v)
		var vb: int = int(b.v)
		return va < vb or (va == vb and str(a.id) < str(b.id))

	var chosen: Dictionary = {}
	if not unprotected.is_empty():
		unprotected.sort_custom(sort_weakest)
		chosen = unprotected[0] as Dictionary
	elif not protected.is_empty():
		protected.sort_custom(sort_weakest)
		var weakest: Dictionary = protected[0] as Dictionary
		if int(item.get("tier", 0)) > int((weakest.item as Dictionary).get("tier", 0)) or _is_item_unique(gd, item):
			chosen = weakest
		else:
			return {"ok": false, "target_slot": "", "displaced_id": "", "reason": "protected_slots"}
	else:
		return {"ok": false, "target_slot": "", "displaced_id": "", "reason": "no_compatible_slot"}

	var disp: Dictionary = chosen.item as Dictionary
	if int(disp.get("tier", 0)) > int(item.get("tier", 0)) and int(disp.get("grade", 0)) >= int(item.get("grade", 0)):
		return {"ok": false, "target_slot": "", "displaced_id": "", "reason": "slot_dominated"}
	return {"ok": true, "target_slot": str(chosen.slot), "displaced_id": str(chosen.id), "reason": ""}


static func _is_item_unique(gd: GameData, item: Dictionary) -> bool:
	if bool(item.get("unique", false)):
		return true
	var nid: String = str(item.get("named", ""))
	if nid == "" or gd == null:
		return false
	var tpl: Dictionary = gd.named_item(nid)
	if tpl.is_empty():
		return false
	if bool(tpl.get("unique", false)):
		return true
	var named_cfg: Dictionary = gd.artifacts_file().get("named", {})
	return (
		int(tpl.get("grade", 0)) + int(named_cfg.get("rarity_offset", 1)) >= int(named_cfg.get("unique_rarity_min", 5))
	)


static func _npc_knows_diagram(npc: Dictionary, diagram_id: String) -> bool:
	if diagram_id == "":
		return false
	var cur_d: Variant = npc.get("diagram", null)
	if cur_d is Dictionary and str((cur_d as Dictionary).get("id", "")) == diagram_id:
		return true
	for kd in _as_array(npc.get("known_diagrams", null)):
		if (str((kd as Dictionary).get("id", "")) if kd is Dictionary else str(kd)) == diagram_id:
			return true
	return false


static func _storage_capacity_of(gd: GameData, item: Dictionary) -> int:
	if item.has("capacity"):
		return int(item.get("capacity", 0))
	var caps: Array = (
		(_slot_meta_for(gd, null).get("storage_caps", [150, 400, 1000, 2500, 6000, 15000]) as Array)
		if gd != null
		else [150, 400, 1000, 2500, 6000, 15000]
	)
	return 150 if caps.is_empty() else int(caps[clampi(int(item.get("rarity", 1)), 1, caps.size()) - 1])


static func _npc_max_storage_capacity(
	gd: GameData, db: WorldDB, npc: Dictionary, npc_combat_cache: Variant = null
) -> int:
	var meta: Dictionary = _slot_meta_for(gd, null) if gd != null else {}
	var base_cap: int = int(meta.get("base_cargo_cap", 30))
	var caps: Array = meta.get("storage_caps", [150, 400, 1000, 2500, 6000, 15000]) as Array
	var nid: String = str(npc.get("id", ""))
	return _EvalCache.npc_max_storage_capacity_fast(db, nid, base_cap, caps, _ensure_npc_cache_entry(npc_combat_cache, nid))
