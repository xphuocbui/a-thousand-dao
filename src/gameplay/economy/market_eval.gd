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

const _UNIVERSAL_BASE_ROLES: Array[String] = ["body_gear", "ring", "necklace"]
const _AFFINITY_STAT_TAGS := {
	"artifact_attack_pct": "weapon",
	"artifact_defense_pct": "ward_gear",
	"body_shield_pct": "body",
	"block_rating": "ward_gear",
}

## Bounded thread-safe per-NPC baseline cache for Clone A reuse across candidate items in [method eval_mirror_duels].
static var _baseline_mutex: Mutex = Mutex.new()
static var _baseline_cache: Dictionary = {}   # key -> {gd_ref, db_ref, tree_ref, sets_src, fp, baseline, prof_a}
const _MAX_BASELINE_CACHE: int = 32

## Lightweight per-GameData cache for `_variant_constituents(gd, el)` (validated by `instance_from_id`; zero strong refs).
static var _vc_gd_id: int = 0
static var _vc_cache: Dictionary = {}   # el -> Array[String]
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
	if db_id == 0:
		return
	if _baseline_mutex != null:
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
	if db_id == 0 or pids.is_empty():
		return
	if _baseline_mutex != null:
		_baseline_mutex.lock()
		var tags_v: Variant = _npc_tags_by_db.get(db_id)
		var tags_sub: Dictionary = tags_v as Dictionary if tags_v is Dictionary else {}
		var base_v: Variant = _base_assign_by_db.get(db_id)
		var base_sub: Dictionary = base_v as Dictionary if base_v is Dictionary else {}
		if not tags_sub.is_empty() or not base_sub.is_empty():
			for raw_pid in pids:
				var pid: String = str(raw_pid)
				if pid == "":
					continue
				if not tags_sub.is_empty():
					tags_sub.erase(pid)
				if not base_sub.is_empty():
					base_sub.erase(pid)
		_baseline_mutex.unlock()


static func _prune_dead_npc_db_cache(cache: Dictionary) -> void:
	if cache.size() < _MAX_NPC_CACHE_DBS:
		return
	var dead: Array = []
	for k in cache:
		if not is_instance_id_valid(int(k)):
			dead.append(k)
	for k in dead:
		cache.erase(k)
	if cache.size() >= _MAX_NPC_CACHE_DBS:
		cache.clear()


static func _slot_meta_for(gd: GameData, tree: DaoDoTree = null) -> Dictionary:
	if gd == null:
		return {}
	var gid: int = gd.get_instance_id()
	var tid: int = tree.get_instance_id() if tree != null else 0
	if _sm_gd_id == gid \
			and (tid == 0 or tid == _sm_tree_id or tid == _sm_default_tree_id) \
			and is_instance_id_valid(_sm_gd_id) and is_same(instance_from_id(_sm_gd_id), gd):
		return _sm_cache

	var eq_cfg: Dictionary = gd.artifacts_file().get("equip", {}) as Dictionary if gd.artifacts_file().get("equip", null) is Dictionary else {}
	var base_slots_d: Dictionary = eq_cfg.get("base_slots", {}) as Dictionary if eq_cfg.get("base_slots", null) is Dictionary else {}
	var base_slot_names: Array = base_slots_d.keys()
	var base_slot_sizes: Dictionary = {}
	for sn in base_slot_names:
		base_slot_sizes[str(sn)] = int(base_slots_d.get(sn, 0))
	var slot_roles_d: Dictionary = eq_cfg.get("slot_roles", {}) as Dictionary if eq_cfg.get("slot_roles", null) is Dictionary else {}
	var extra_by_realm: Array = _as_array(eq_cfg.get("extra_slots_by_realm", null))
	if extra_by_realm.is_empty():
		extra_by_realm = [2, 3, 4, 5, 6]

	var cap17_bonus_slots: int = int(roundf(float(gd.capability(17).get("params", {}).get("bonus_slots", -1.0))))

	var tree_slot_nodes: Dictionary = {}
	var eff_tree: DaoDoTree = tree if tree != null else (DaoDoTree.load_map(gd) if (gd.registry != null and gd.registry.has_file(DaoDoTree.MAP_FILE)) else null)
	if eff_tree != null:
		for nid_k in eff_tree._fast_plain_mods:
			var pk: Array = eff_tree._fast_plain_mods[nid_k] as Array
			var p_stats: PackedStringArray = pk[2] as PackedStringArray
			for si in p_stats.size():
				if _SLOT_WATCH_STATS.has(p_stats[si]):
					tree_slot_nodes[int(nid_k)] = true
					break

	var trait_slot_ids: Dictionary = {}
	if gd.registry != null and gd.registry.has_file(NpcTraits.FILE) and _dict_touches_slot_stats(gd.file(NpcTraits.FILE)):
		var tcat: Dictionary = NpcTraits.catalogue(gd)
		var by_id: Dictionary = tcat.get("by_id", {}) as Dictionary if tcat.get("by_id", null) is Dictionary else {}
		for tr_id in by_id:
			var tr_d: Dictionary = by_id[tr_id] as Dictionary
			if _dict_touches_slot_stats(tr_d):
				trait_slot_ids[str(tr_id)] = true

	var any_variant_slot: bool = false
	for vdef in gd.variant_defs():
		if vdef is Dictionary and _dict_touches_slot_stats(vdef as Dictionary):
			any_variant_slot = true
			break

	var any_perk_slot: bool = false
	var any_edge_slot: bool = false
	if gd.registry != null and gd.registry.has_file("progression_edges"):
		var pe_f: Dictionary = gd.file("progression_edges")
		if _dict_touches_slot_stats(pe_f):
			for pv in _as_array(pe_f.get("perks", null)):
				if pv is Dictionary and _dict_touches_slot_stats(pv as Dictionary):
					any_perk_slot = true
					break
			if pe_f.get("protagonist", null) is Dictionary and _dict_touches_slot_stats(pe_f["protagonist"] as Dictionary):
				any_edge_slot = true

	var any_set_slot: bool = false
	if gd.registry != null and gd.registry.has_file("items_sets"):
		any_set_slot = _dict_touches_slot_stats(gd.file("items_sets"))

	var any_formation_slot: bool = false
	if gd.registry != null and gd.registry.has_file("formations"):
		any_formation_slot = _dict_touches_slot_stats(gd.file("formations"))

	var any_hall_slot: bool = false
	if gd.registry != null and gd.registry.has_file("sects"):
		var halls_v: Variant = gd.file("sects").get("halls", null)
		if halls_v is Dictionary:
			any_hall_slot = _dict_touches_slot_stats(halls_v as Dictionary)

	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var storage_caps: Array = Array(app_cfg.get("storage_capacity_by_rarity", [150, 400, 1000, 2500, 6000, 15000]))

	_sm_gd_id = gid
	_sm_tree_id = eff_tree.get_instance_id() if eff_tree != null else 0
	_sm_default_tree_id = _sm_tree_id if tree == null else (DaoDoTree.load_map(gd).get_instance_id() if (gd.registry != null and gd.registry.has_file(DaoDoTree.MAP_FILE)) else 0)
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
		"any_set_slot": any_set_slot,
		"any_formation_slot": any_formation_slot,
		"any_hall_slot": any_hall_slot,
		"base_cargo_cap": int(app_cfg.get("base_cargo_capacity", 30)),
		"storage_caps": storage_caps,
	}
	return _sm_cache


static func _ensure_slot_meta_effects(gd: GameData, meta: Dictionary) -> void:
	if bool(meta.get("effects_loaded", false)):
		return
	var effects_lib: Dictionary = gd.file("combat_effects").get("effects", {}) as Dictionary \
		if (gd != null and gd.registry != null and gd.registry.has_file("combat_effects")) else {}
	var only_tag_effects: Dictionary = {}
	var slot_touching_effects: Dictionary = {}
	for ek in effects_lib:
		var ev: Variant = effects_lib[ek]
		if not (ev is Dictionary):
			continue
		var ed: Dictionary = ev as Dictionary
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
	var slots_by_realm: Array = [3, 4, 5, 6, 7]
	if gd != null and gd.registry != null and gd.registry.has_file("combat_library"):
		var sbr_v: Variant = gd.file("combat_library").get("constants", {}).get("slots_by_realm", null)
		if sbr_v is Array and not (sbr_v as Array).is_empty():
			slots_by_realm = sbr_v as Array
	meta["slots_by_realm"] = slots_by_realm
	return slots_by_realm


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
				if dv is Dictionary:
					var d_id: String = str((dv as Dictionary).get("id", ""))
					if d_id != "":
						diag_by_id[d_id] = dv
		meta["diag_by_id"] = diag_by_id
	var hit: Variant = (meta["diag_by_id"] as Dictionary).get(did, null)
	return hit as Dictionary if hit is Dictionary else {}


static func _npc_combat_fingerprint(gd: GameData, db: WorldDB, npc: Dictionary) -> String:
	var eq_recs: Array = []
	if db != null:
		for eid in _as_array(npc.get("equipped", null)):
			eq_recs.append(db.get_record("items", str(eid)))
	var sect_halls: Variant = null
	var sid: String = str(npc.get("sect_id", ""))
	if db != null and sid != "" and db.has_record("sects", sid):
		var srec: Dictionary = db.get_record("sects", sid)
		sect_halls = [srec.get("halls", {}), str(srec.get("hq_place_id", ""))]
	var beast_recs: Array = []
	if db != null:
		for bid in _as_array(npc.get("beasts", null)):
			beast_recs.append(db.peek_record("people", str(bid)))
	var payload: Array = [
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
	return JSON.stringify(payload)


static func _combat_baseline_for(gd: GameData, db: WorldDB, npc: Dictionary, tree: DaoDoTree) -> Dictionary:
	_ensure_evictor_registered()
	var npc_id: String = str(npc.get("id", ""))
	var gid: int = gd.get_instance_id()
	var db_id: int = db.get_instance_id()
	var tid: int = tree.get_instance_id() if tree != null else 0
	var ckey: String = "%d:%d:%d:%s" % [gid, db_id, tid, npc_id]
	var fp: String = _npc_combat_fingerprint(gd, db, npc)
	var sets_src: Dictionary = gd.file("items_sets")
	_baseline_mutex.lock()
	var hit: Variant = _baseline_cache.get(ckey, null)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		var tree_ok: bool = (tree == null and int(hd.get("tid", -1)) == 0) \
			or (tree != null and is_same(instance_from_id(int(hd.get("tid", 0))), tree))
		if is_same(instance_from_id(int(hd.get("gid", 0))), gd) \
				and is_same(instance_from_id(int(hd.get("db_id", 0))), db) \
				and tree_ok \
				and is_same(hd.get("sets_src", null), sets_src) \
				and str(hd.get("fp", "")) == fp:
			_baseline_mutex.unlock()
			return hd
	_baseline_mutex.unlock()

	var baseline: Dictionary = FighterCompiler.build_swap_baseline(
		npc, gd, db, tree, {"for_ranking": true, "include_diagram": true}
	)
	var build_a: Dictionary = baseline.build_a as Dictionary
	var prof_a: RefCounted = _compile_bf(gd, build_a)
	var entry := {
		"gid": gid,
		"db_id": db_id,
		"tid": tid,
		"sets_src": sets_src,
		"fp": fp,
		"baseline": baseline,
		"build_a": build_a,
		"prof_a": prof_a,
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
static func npc_cash_max(
	gd: GameData,
	_db: WorldDB,
	npc: Dictionary,
	reserve_arr_override: Variant = null
) -> int:
	if npc.is_empty():
		return 0
	var purse: float = float(npc.get("linh_thach", 0.0))
	var reserve_arr: Array = reserve_arr_override as Array \
		if (reserve_arr_override is Array and not (reserve_arr_override as Array).is_empty()) \
		else reserve_by_realm(gd)
	var r: int = clampi(int(npc.get("realm_index", 0)), 0, reserve_arr.size() - 1)
	var reserve: float = float(reserve_arr[r])
	return maxi(0, int(floor(purse - reserve)))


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
			worn.append([
				str(eid),
				str(it.get("base", "")),
				int(it.get("tier", 0)),
				int(it.get("grade", 0)),
				str(it.get("named", "")),
				str(it.get("element", "")),
			])
	var tech_keys: Array = []
	var techs_v: Variant = npc.get("techniques", {})
	if techs_v is Dictionary:
		var tks: Array = (techs_v as Dictionary).keys()
		tks.sort()
		for tk in tks:
			var tv: Variant = (techs_v as Dictionary)[tk]
			var layer: int = int((tv as Dictionary).get("layer", 0)) if tv is Dictionary else 0
			tech_keys.append([str(tk), layer])
	var skill_pairs: Array = []
	var sk_v: Variant = npc.get("skills", {})
	if sk_v is Dictionary:
		var sks: Array = (sk_v as Dictionary).keys()
		sks.sort()
		for sk in sks:
			var sv: Variant = (sk_v as Dictionary)[sk]
			var lv: int = int((sv as Dictionary).get("level", 0)) if sv is Dictionary else 0
			skill_pairs.append([str(sk), lv])
	var payload: Array = [
		str(npc.get("id", "")),
		int(npc.get("realm_index", 0)),
		int(npc.get("stage", 0)),
		int(npc.get("level", 0)),
		npc.get("linh_can", {}),
		str(npc.get("main_tech", "")),
		Array(npc.get("aux_tech", [])),
		str(npc.get("second_tech", "")),
		tech_keys,
		worn,
		npc.get("equip_slots", {}),
		str(npc.get("natal_item_id", npc.get("nurtured_id", ""))),
		int(npc.get("natal_seasons", 0)),
		bool(npc.get("natal_paused", false)),
		skill_pairs,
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
	return "%08x" % RngUtils.stable_hash(JSON.stringify(payload))


## True iff `combat_rankings.json` enables combat ranking / mirror duel evaluation.
static func rankings_enabled(gd: GameData) -> bool:
	if gd == null or gd.registry == null or not gd.registry.has_file("combat_rankings"):
		return false
	return bool(gd.file("combat_rankings").get("enabled", false))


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
			var el: String = str(el_v)
			if el == "":
				continue
			best = maxf(best, _single_element_match(gd, npc, el))
		return best
	var is_pb: bool = bool(item.get("is_phu_bao", false))
	var el: String = ""
	if is_pb:
		el = str(item.get("sealed_element", item.get("element", "")))
	elif kind == "artifact_blueprint":
		el = str(item.get("element", ""))
		if el == "" and gd != null:
			el = str(gd.named_item(str(item.get("template", ""))).get("element", ""))
	elif kind == "talisman_pattern":
		el = str(item.get("element", ""))
		if el == "" and not bool(item.get("is_phu_bao_pattern", false)) and gd != null:
			var tdef: Dictionary = Talismans.def_of(gd, str(item.get("template_id", item.get("template", ""))))
			el = str(tdef.get("element", ""))
	else:
		el = str(item.get("element", ""))
	var sc: float = _single_element_match(gd, npc, el)
	if is_pb or kind == "treasure":
		return maxf(0.0, sc)
	return sc


static func _add_tag_arr(out: Array[String], seen: Dictionary, raw: String) -> void:
	var t: String = raw.strip_edges().to_lower()
	if t != "" and not seen.has(t):
		seen[t] = true
		out.append(t)


static func _add_tag_dict(tags: Dictionary, raw: String) -> void:
	var t: String = raw.strip_edges().to_lower()
	if t != "":
		tags[t] = true


## Extracts normalized combat/domain tags from [param item] for Stage-1 `tag_overlap` (market.md F7).
## Returns empty array for universal items (e.g., `giap`/`dao_bao` armor, `storage`, universal elixirs)
## so callers yield the canonical `0.50` universal `tag_overlap`.
static func extract_item_tags(gd: GameData, item: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}

	var explicit_tags: Variant = item.get("tags", null)
	if explicit_tags is Array:
		for tv in (explicit_tags as Array):
			_add_tag_arr(out, seen, str(tv))

	var kind: String = str(item.get("kind", ""))
	if kind == "artifact" or kind == "artifact_blueprint":
		var named_id: String = str(item.get("named", "")) if kind == "artifact" else str(item.get("template", ""))
		var named_def: Dictionary = gd.named_item(named_id) if (gd != null and named_id != "") else {}
		var base_id: String = str(item.get("base", named_def.get("base", "")))
		var base_def: Dictionary = gd.artifact_base(base_id) if (gd != null and base_id != "") else {}
		var base_roles: Array = _as_array(base_def.get("roles", null))

		# Collect scoped modifiers from named template or rolled affixes.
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

		var is_universal_armor_or_jewelry: bool = false
		if not base_roles.is_empty():
			is_universal_armor_or_jewelry = true
			for br in base_roles:
				if not _UNIVERSAL_BASE_ROLES.has(str(br)):
					is_universal_armor_or_jewelry = false
					break

		if is_universal_armor_or_jewelry and out.is_empty() and scoped_tags.is_empty():
			return []

		for br in base_roles:
			var bs: String = str(br)
			if not _UNIVERSAL_BASE_ROLES.has(bs):
				_add_tag_arr(out, seen, bs)
		if base_id == "phi_kiem":
			_add_tag_arr(out, seen, "sword")
		elif base_id == "an":
			_add_tag_arr(out, seen, "seal")
		var dtype: String = str(base_def.get("damage_type", "")).strip_edges().to_lower()
		if dtype != "" and not is_universal_armor_or_jewelry:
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
		for bn in _as_array(item.get("bonuses", null)):
			if bn is Dictionary:
				for sv in _as_array((bn as Dictionary).get("scope", null)):
					_add_tag_arr(out, seen, str(sv))
		for bn in _as_array(item.get("passives", null)):
			if bn is Dictionary:
				for sv in _as_array((bn as Dictionary).get("scope", null)):
					_add_tag_arr(out, seen, str(sv))
	elif kind == "diagram_manual":
		var did: String = str(item.get("diagram_id", ""))
		var drec: Dictionary = _diagram_record_of(gd, did)
		for nv in _as_array(drec.get("nodes", null)):
			if nv is Dictionary:
				var rule_v: Variant = (nv as Dictionary).get("rule", null)
				if rule_v is Dictionary:
					for sv in _as_array((rule_v as Dictionary).get("scope", null)):
						_add_tag_arr(out, seen, str(sv))
	elif kind == "talisman_pattern" and not bool(item.get("is_phu_bao_pattern", false)) and gd != null:
		var tdef: Dictionary = Talismans.def_of(gd, str(item.get("template_id", item.get("template", ""))))
		for tv in _as_array(tdef.get("tags", null)):
			_add_tag_arr(out, seen, str(tv))
	return out


## Extracts normalized build tags from [param npc]'s main/slotted techniques, equipped gear,
## archetype, and companion ownership/`ngu_thu` skill (`R3-R3`, market.md Formula F7).
static func extract_npc_build_tags(gd: GameData, db: WorldDB, npc: Dictionary) -> Dictionary:
	var tags: Dictionary = {}

	# Optional explicit test/fixture build tags.
	var explicit: Variant = npc.get("build_tags", null)
	if explicit is Array:
		for tv in (explicit as Array):
			_add_tag_dict(tags, str(tv))

	# Archetype hints.
	var arch: String = str(npc.get("archetype", "")).to_lower()
	match arch:
		"kiem_tu":
			tags["weapon"] = true
			tags["sword"] = true
			tags["blade"] = true
			tags["physical"] = true
		"the_tu":
			tags["body"] = true
			tags["physical"] = true
		"phu_tu":
			tags["talisman"] = true
		"tran_tu":
			tags["formation"] = true
		"ngu_thu":
			tags["companion"] = true
			tags["beast"] = true
			tags["insect"] = true
			tags["swarm"] = true

	# Main and slotted cong_phap abilities & scopes.
	var techs_v: Variant = npc.get("techniques", {})
	if techs_v is Dictionary:
		var techs: Dictionary = techs_v as Dictionary
		var slotted: Array[String] = []
		var mk: String = str(npc.get("main_tech", ""))
		if mk != "":
			slotted.append(mk)
		var sk2: String = str(npc.get("second_tech", ""))
		if sk2 != "" and not slotted.has(sk2):
			slotted.append(sk2)
		for ak in _as_array(npc.get("aux_tech", null)):
			var aks: String = str(ak)
			if aks != "" and not slotted.has(aks):
				slotted.append(aks)
		for tk in slotted:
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
					var grp: String = str(abd.get("group", "")).to_lower()
					if grp.find("sword") >= 0:
						tags["sword"] = true
						tags["weapon"] = true
						tags["blade"] = true
			for bn in _as_array(td.get("bonuses", null)):
				if bn is Dictionary:
					for sv in _as_array((bn as Dictionary).get("scope", null)):
						_add_tag_dict(tags, str(sv))
			for bn in _as_array(td.get("passives", null)):
				if bn is Dictionary:
					for sv in _as_array((bn as Dictionary).get("scope", null)):
						_add_tag_dict(tags, str(sv))

	# Equipped artifacts.
	if db != null:
		for eid in _as_array(npc.get("equipped", null)):
			var eq_it: Dictionary = db.get_record("items", str(eid))
			if eq_it.is_empty():
				continue
			for tg in extract_item_tags(gd, eq_it):
				tags[tg] = true
			var eq_el: String = str(eq_it.get("element", ""))
			if eq_el != "":
				_add_tag_dict(tags, eq_el)

	# Companion tags whenever ngu_thu > 0 or owns any beast/colony (R3-R3).
	var ngu_thu_lv: int = _skill_level(npc, "ngu_thu")
	var raw_beasts: Array = _as_array(npc.get("beasts", null))
	var colonies: Array = _as_array(npc.get("insect_colonies", null))
	var has_living_beast: bool = false
	for bid in raw_beasts:
		if db == null:
			has_living_beast = true
			break
		var brec: Dictionary = db.peek_record("people", str(bid))
		if brec.is_empty() or bool(brec.get("alive", true)):
			has_living_beast = true
			break
	if ngu_thu_lv > 0 or has_living_beast or not colonies.is_empty():
		tags["companion"] = true
		tags["beast"] = true
		tags["insect"] = true
		tags["swarm"] = true
		for col in colonies:
			if col is Dictionary:
				_add_tag_dict(tags, str((col as Dictionary).get("species_id", "")))
		if db != null:
			for bid in raw_beasts:
				var brec: Dictionary = db.peek_record("people", str(bid))
				for bt in _as_array(brec.get("tags", null)):
					_add_tag_dict(tags, str(bt))
				var bfam: String = str(brec.get("beast_family", brec.get("family", "")))
				if bfam != "":
					_add_tag_dict(tags, bfam)
	return tags


static func _npc_build_tags_cached(gd: GameData, db: WorldDB, npc: Dictionary, npc_tags_cache: Variant) -> Dictionary:
	var nid: String = str(npc.get("id", ""))
	if npc_tags_cache is Dictionary and nid != "":
		var cache_d: Dictionary = npc_tags_cache as Dictionary
		var hit: Variant = cache_d.get(nid, null)
		if hit is Dictionary:
			return hit as Dictionary
	if db != null and gd != null and nid != "" \
			and not (npc.get("build_tags", null) is Array) \
			and _as_array(npc.get("beasts", null)).is_empty() \
			and _as_array(npc.get("insect_colonies", null)).is_empty():
		var db_id: int = db.get_instance_id()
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
		_ensure_evictor_registered()
		var aux_arr: Array = _as_array(npc.get("aux_tech", null))
		var eq_arr: Array = _as_array(npc.get("equipped", null))
		var hit_tags: Dictionary = {}
		var found_tags: bool = false
		_baseline_mutex.lock()
		var sub_v: Variant = _npc_tags_by_db.get(db_id)
		if sub_v is Dictionary:
			var sub: Dictionary = sub_v as Dictionary
			var e_v: Variant = sub.get(nid)
			if e_v is Array:
				var e: Array = e_v as Array
				if int(e[0]) == gid and str(e[1]) == arch and str(e[2]) == mk and str(e[3]) == sk2 \
						and int(e[4]) == t_sz and bool(e[5]) == nt_pos and is_same(e[6], techs_v) \
						and is_same(e[7], mk_ref) and is_same(e[8], sk2_ref) \
						and (e[9] as Array) == aux_arr and (e[10] as Array) == eq_arr:
					hit_tags = e[11] as Dictionary
					found_tags = true
		_baseline_mutex.unlock()
		if found_tags:
			if npc_tags_cache is Dictionary:
				(npc_tags_cache as Dictionary)[nid] = hit_tags
			return hit_tags
		var built_p: Dictionary = extract_npc_build_tags(gd, db, npc)
		var entry_tags: Array = [gid, arch, mk, sk2, t_sz, nt_pos, techs_v, mk_ref, sk2_ref, aux_arr.duplicate(), eq_arr.duplicate(), built_p]
		_baseline_mutex.lock()
		var cur_sub_v: Variant = _npc_tags_by_db.get(db_id)
		var cur_sub: Dictionary
		if cur_sub_v is Dictionary:
			cur_sub = cur_sub_v as Dictionary
		else:
			_prune_dead_npc_db_cache(_npc_tags_by_db)
			cur_sub = {}
			_npc_tags_by_db[db_id] = cur_sub
		cur_sub[nid] = entry_tags
		_baseline_mutex.unlock()
		if npc_tags_cache is Dictionary:
			(npc_tags_cache as Dictionary)[nid] = built_p
		return built_p
	var built: Dictionary = extract_npc_build_tags(gd, db, npc)
	if npc_tags_cache is Dictionary and nid != "":
		(npc_tags_cache as Dictionary)[nid] = built
	return built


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
	npc_tags_cache: Variant = null
) -> float:
	var em: float = element_match(gd, npc, item)
	var tag_ov: float = 0.50
	if not item_tags.is_empty():
		var n_tags: Dictionary = _npc_build_tags_cached(gd, db, npc, npc_tags_cache)
		var hits: int = 0
		for tg in item_tags:
			if n_tags.has(tg):
				hits += 1
		tag_ov = float(hits) / float(item_tags.size())
	var set_gain: float = 0.0
	if item_set_id != "" and _npc_has_other_set_piece(gd, db, npc, item_set_id, item_named_id, item_id):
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
		return {
			"eligible": false, "usable": false, "fit_raw": 0.0,
			"target_slot": "", "displaced_id": "",
			"elem_match": 0.0, "tag_overlap": 0.0, "set_gain": 0.0, "reason": "empty_input",
		}
	if Market.is_npc_trade_banned(item):
		return {
			"eligible": false, "usable": false, "fit_raw": 0.0,
			"target_slot": "", "displaced_id": "",
			"elem_match": 0.0, "tag_overlap": 0.0, "set_gain": 0.0, "reason": "npc_trade_banned",
		}

	var kind: String = str(item.get("kind", ""))
	var npc_realm: int = int(npc.get("realm_index", 0))
	if kind == "beast_egg" or kind == "insect_brood":
		if require_eligible:
			if kind == "beast_egg" and int(item.get("realm_index", 0)) > npc_realm:
				return {
					"eligible": false, "usable": false, "fit_raw": 0.0,
					"target_slot": "", "displaced_id": "",
					"elem_match": 0.0, "tag_overlap": 0.0, "set_gain": 0.0, "reason": "realm_too_high",
				}
			if kind == "insect_brood" and int(item.get("tier", 0)) > npc_realm:
				return {
					"eligible": false, "usable": false, "fit_raw": 0.0,
					"target_slot": "", "displaced_id": "",
					"elem_match": 0.0, "tag_overlap": 0.0, "set_gain": 0.0, "reason": "realm_too_high",
				}
		var comp: Dictionary = Market.evaluate_companion_offer(gd, db, npc, item)
		var comp_reason: String = str(comp.get("reason", ""))
		var comp_usable: bool = bool(comp.get("eligible", false)) or comp_reason == "negative_fit"
		return {
			"eligible": bool(comp.get("eligible", false)),
			"usable": comp_usable,
			"fit_raw": float(comp.get("fit_raw", 0.0)),
			"target_slot": "",
			"displaced_id": "",
			"elem_match": float(comp.get("elem_match", 0.0)),
			"tag_overlap": float(comp.get("tag_overlap", 0.0)),
			"set_gain": 0.0,
			"reason": comp_reason,
			"companion_g_eval": float(comp.get("g_eval", 0.0)),
		}

	# When caller only proceeds on `eligible == true`, run O(1) cheap usability checks BEFORE
	# element_match / extract_npc_build_tags / _pick_artifact_slot_target.
	if require_eligible:
		var early_reason: String = _cheap_usability_reject_reason(gd, db, npc, item, kind, npc_realm, npc_combat_cache)
		if early_reason != "":
			return {
				"eligible": false, "usable": false, "fit_raw": 0.0,
				"target_slot": "", "displaced_id": "",
				"elem_match": 0.0, "tag_overlap": 0.0, "set_gain": 0.0, "reason": early_reason,
			}

	var em: float = element_match(gd, npc, item)
	var i_tags: Array = item_tags_override as Array if item_tags_override is Array else extract_item_tags(gd, item)
	var tag_ov: float = 0.50
	if not i_tags.is_empty():
		var n_tags: Dictionary = _npc_build_tags_cached(gd, db, npc, npc_tags_cache)
		var hits: int = 0
		for tg in i_tags:
			if n_tags.has(tg):
				hits += 1
		tag_ov = float(hits) / float(i_tags.size())

	var set_gain: float = 0.0
	if kind == "artifact":
		var nid: String = str(item.get("named", ""))
		var sid: String = _ItemSets.set_of(gd, nid) if (gd != null and nid != "") else ""
		if sid != "" and _npc_has_other_set_piece(gd, db, npc, sid, nid, str(item.get("id", ""))):
			set_gain = 1.0

	var fit_raw: float = clampf(0.50 * em + 0.50 * tag_ov + 0.40 * set_gain, -0.35, 1.40)

	var usable: bool = true
	var reason: String = ""
	var target_slot: String = ""
	var displaced_id: String = ""

	if require_eligible:
		if fit_raw < 0.0:
			return {
				"eligible": false, "usable": true, "fit_raw": fit_raw,
				"target_slot": "", "displaced_id": "",
				"elem_match": em, "tag_overlap": tag_ov, "set_gain": set_gain, "reason": "negative_fit",
			}
		if kind == "artifact":
			var slot_res_req: Dictionary = _pick_artifact_slot_target(gd, db, npc, item, builds, npc_combat_cache)
			if not bool(slot_res_req.ok):
				return {
					"eligible": false, "usable": false, "fit_raw": fit_raw,
					"target_slot": "", "displaced_id": "",
					"elem_match": em, "tag_overlap": tag_ov, "set_gain": set_gain, "reason": str(slot_res_req.reason),
				}
			target_slot = str(slot_res_req.target_slot)
			displaced_id = str(slot_res_req.displaced_id)
		return {
			"eligible": true,
			"usable": true,
			"fit_raw": fit_raw,
			"target_slot": target_slot,
			"displaced_id": displaced_id,
			"elem_match": em,
			"tag_overlap": tag_ov,
			"set_gain": set_gain,
			"reason": "",
		}

	var cheap_reason: String = _cheap_usability_reject_reason(gd, db, npc, item, kind, npc_realm, npc_combat_cache)
	if cheap_reason != "":
		usable = false
		reason = cheap_reason
	elif kind == "artifact":
		var slot_res: Dictionary = _pick_artifact_slot_target(gd, db, npc, item, builds, npc_combat_cache)
		if not bool(slot_res.ok):
			usable = false
			reason = str(slot_res.reason)
		else:
			target_slot = str(slot_res.target_slot)
			displaced_id = str(slot_res.displaced_id)

	var eligible: bool = usable and fit_raw >= 0.0
	if not eligible and reason == "":
		reason = "negative_fit"
	return {
		"eligible": eligible,
		"usable": usable,
		"fit_raw": fit_raw,
		"target_slot": target_slot,
		"displaced_id": displaced_id,
		"elem_match": em,
		"tag_overlap": tag_ov,
		"set_gain": set_gain,
		"reason": reason,
	}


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
			var ref_cfg: Dictionary = gd.file("crafting_refining") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_refining")) else {}
			var min_tiers_v: Variant = ref_cfg.get("blueprint_min_tier", null)
			var min_tiers: Array = min_tiers_v as Array if min_tiers_v is Array else [0, 0, 1, 2]
			var g_idx: int = clampi(int(item.get("grade", 0)), 0, maxi(0, min_tiers.size() - 1))
			var req_tier: int = int(min_tiers[g_idx]) if not min_tiers.is_empty() else 0
			if req_tier > npc_realm + 1:
				return "realm_too_high"
		"talisman_pattern":
			var pl_lv: int = _skill_level(npc, "phu_luc")
			var t_cfg: Dictionary = gd.file("crafting_talismans") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_talismans")) else {}
			if bool(item.get("is_phu_bao_pattern", false)):
				var th: int = int(item.get("tier_hint", 2))
				var ml_v: Variant = t_cfg.get("min_level_by_tier", null)
				var ml_arr: Array = ml_v as Array if ml_v is Array else [0, 2, 4, 6, 8]
				var ml_t: int = int(ml_arr[clampi(th, 0, maxi(0, ml_arr.size() - 1))]) if not ml_arr.is_empty() else 4
				var pb_cfg: Dictionary = t_cfg.get("phu_bao", {}) as Dictionary if t_cfg.get("phu_bao", null) is Dictionary else {}
				var min_r: int = maxi(int(pb_cfg.get("min_realm", 2)), th)
				var min_l: int = maxi(int(pb_cfg.get("min_level", 5)), ml_t)
				if npc_realm < min_r:
					return "realm_too_high"
				if pl_lv < min_l:
					return "skill_too_low"
			else:
				var tid: String = str(item.get("template_id", item.get("template", "")))
				var tdef: Dictionary = Talismans.def_of(gd, tid) if gd != null else {}
				if tdef.is_empty():
					return "unknown_talisman"
				if pl_lv < int(tdef.get("min_level", 0)):
					return "skill_too_low"
		"talisman":
			if bool(item.get("is_phu_bao", false)):
				var ch: int = int(item.get("charges", 0))
				var pb_t: int = int(item.get("tier", 0))
				if ch < 1:
					return "spent_phu_bao"
				if pb_t < npc_realm or pb_t > npc_realm + 2:
					return "realm_mismatch"
		"storage":
			var new_cap: int = _storage_capacity_of(gd, item)
			var cur_cap: int = _npc_max_storage_capacity(gd, db, npc, npc_combat_cache)
			if new_cap <= cur_cap:
				return "no_capacity_gain"
		"pill":
			if _MarketAppraisal.is_permanent_max_uses_pill(gd, item):
				var tpl: String = str(item.get("template", ""))
				var rec: Dictionary = gd.recipe(tpl) if gd != null else {}
				var eff: Dictionary = rec.get("effect", {}) as Dictionary if rec.get("effect", null) is Dictionary else {}
				var max_u: int = int(eff.get("max_uses", 0))
				var pu: Dictionary = npc.get("pill_uses", {}) as Dictionary if npc.get("pill_uses", null) is Dictionary else {}
				if int(pu.get(tpl, 0)) >= max_u:
					return "max_uses_reached"
		"treasure":
			var tpl_tr: String = str(item.get("template", ""))
			var tdef_tr: Dictionary = gd.treasure(tpl_tr) if gd != null else {}
			var eff_v: Variant = tdef_tr.get("effect", null)
			if eff_v is Dictionary and (eff_v as Dictionary).has("max_uses"):
				var max_u_tr: int = int((eff_v as Dictionary).get("max_uses", 0))
				var pu_tr: Dictionary = npc.get("pill_uses", {}) as Dictionary if npc.get("pill_uses", null) is Dictionary else {}
				if max_u_tr > 0 and int(pu_tr.get(tpl_tr, 0)) >= max_u_tr:
					return "max_uses_reached"
	return ""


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
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var n_mirror: int = maxi(1, int(app_cfg.get("N_mirror", 6)))
	if use_proxy or not rankings_enabled(gd):
		var proxy_g: float = clampf(fit_raw * 0.50, 0.0, 0.70) if fit_raw >= 0.0 else 0.0
		return {
			"g_eval": proxy_g,
			"wins_b": 0,
			"wins_a": 0,
			"draws": 0,
			"mean_hp_margin": 0.0,
			"n_mirror": 0,
			"used_proxy": true,
			"max_fight_ms": 0.0,
		}

	var npc_id: String = str(npc.get("id", ""))
	var item_id: String = str(item.get("id", ""))
	if npc_id == "" or item_id == "" or db == null or not db.has_record("items", item_id):
		var fb_g: float = clampf(fit_raw * 0.50, 0.0, 0.70) if fit_raw >= 0.0 else 0.0
		return {
			"g_eval": fb_g,
			"wins_b": 0,
			"wins_a": 0,
			"draws": 0,
			"mean_hp_margin": 0.0,
			"n_mirror": 0,
			"used_proxy": true,
			"max_fight_ms": 0.0,
		}

	# Incremental delta-compile with cached Clone A baseline (never mutates live WorldDB NPC).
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
		var tree: DaoDoTree = builds.dao_do_tree() if builds != null else null
		var cached: Dictionary = _combat_baseline_for(gd, db, npc, tree)
		baseline = cached.baseline as Dictionary
		prof_a = cached.prof_a as RefCounted

	var build_b: Dictionary = FighterCompiler.character_build_file_with_item_swap(
		baseline, item_id, target_slot, displaced_id, {"for_ranking": true, "include_diagram": true}
	)
	var prof_b: RefCounted = _compile_bf(gd, build_b)
	if prof_a == null or prof_b == null:
		var fb2: float = clampf(fit_raw * 0.50, 0.0, 0.70) if fit_raw >= 0.0 else 0.0
		return {
			"g_eval": fb2,
			"wins_b": 0,
			"wins_a": 0,
			"draws": 0,
			"mean_hp_margin": 0.0,
			"n_mirror": 0,
			"used_proxy": true,
			"max_fight_ms": 0.0,
		}

	var k: CombatConstants = CombatConstants.from_game_data(gd)
	var wins_a: int = 0
	var wins_b: int = 0
	var hp_margin_sum: float = 0.0
	var max_fight_ms: float = 0.0

	var a_profs: Array = []
	var b_profs: Array = []
	var seeds := PackedInt64Array()
	var swaps := PackedByteArray()
	a_profs.resize(n_mirror)
	b_profs.resize(n_mirror)
	seeds.resize(n_mirror)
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
			var fight_seed: int = seeds[duel_idx]
			var swap_sides: bool = (swaps[duel_idx] == 1)
			var t0: int = Time.get_ticks_usec()
			var res: FightResult = FightBackend.run(
				prof_b if swap_sides else prof_a,
				prof_a if swap_sides else prof_b,
				k,
				fight_seed,
				Fight.Order.COIN,
				{},
				false
			)
			var dt_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
			if dt_ms > max_fight_ms:
				max_fight_ms = dt_ms
			if res == null:
				continue
			var end_a: FighterEnd = res.b_end if swap_sides else res.a_end
			var end_b: FighterEnd = res.a_end if swap_sides else res.b_end
			if swap_sides:
				if res.winner == FightResult.Winner.A:
					wins_b += 1
				elif res.winner == FightResult.Winner.B:
					wins_a += 1
			else:
				if res.winner == FightResult.Winner.B:
					wins_b += 1
				elif res.winner == FightResult.Winner.A:
					wins_a += 1
			var hp_a_frac: float = clampf(end_a.health / maxf(1.0, end_a.health_max), 0.0, 1.0)
			var hp_b_frac: float = clampf(end_b.health / maxf(1.0, end_b.health_max), 0.0, 1.0)
			hp_margin_sum += (hp_b_frac - hp_a_frac)

	var mean_hp_margin: float = hp_margin_sum / float(n_mirror)
	var g_eval: float = clampf(
		float(wins_b - wins_a) / float(n_mirror) + 0.25 * mean_hp_margin,
		-1.0,
		1.0
	)
	return {
		"g_eval": g_eval,
		"wins_b": wins_b,
		"wins_a": wins_a,
		"draws": maxi(0, n_mirror - wins_a - wins_b),
		"mean_hp_margin": mean_hp_margin,
		"n_mirror": n_mirror,
		"used_proxy": false,
		"max_fight_ms": max_fight_ms,
	}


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
			var techs: Dictionary = npc.get("techniques", {}) as Dictionary if npc.get("techniques", null) is Dictionary else {}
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
					if cp_names.is_empty():
						ref_tier = maxi(ref_tier, int(td.get("tier", 0)))
					else:
						var td_names: Array = Array(td.get("names", []))
						var overlaps: bool = false
						for n_el in cp_names:
							if td_names.has(n_el):
								overlaps = true
								break
						if overlaps:
							ref_tier = maxi(ref_tier, int(td.get("tier", 0)))
			if cp_tier <= ref_tier:
				return 0.0
			return clampf(0.45 + 0.35 * float(cp_tier - ref_tier) + 0.20 * fit_raw, 0.0, 1.0)

		"diagram_manual":
			var did: String = str(item.get("diagram_id", ""))
			var tree_d: DaoDoTree = builds.dao_do_tree() if builds != null else null
			var meta_d: Dictionary = _slot_meta_for(gd, tree_d) if gd != null else {}
			var d: Dictionary = _diagram_record_of(gd, did)
			if d.is_empty():
				return 0.0
			if _npc_knows_diagram(npc, did):
				return 0.0
			if npc_realm < int(d.get("realm_min", 0)):
				return 0.0
			if _skill_level(npc, "tran_phap") < int(d.get("skill_min", 0)):
				return 0.0
			var open_l1_nodes: int = 0
			for nv in _as_array(d.get("nodes", null)):
				if nv is Dictionary and int((nv as Dictionary).get("unlock", 1)) <= 1:
					open_l1_nodes += 1

			var nid_d: String = str(npc.get("id", ""))
			var cache_entry: Dictionary = {}
			if npc_combat_cache is Dictionary and nid_d != "":
				var hit_ce: Variant = (npc_combat_cache as Dictionary).get(nid_d, null)
				if hit_ce is Dictionary:
					cache_entry = hit_ce as Dictionary
				else:
					(npc_combat_cache as Dictionary)[nid_d] = cache_entry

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
					var snap_sc: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
					var sh_d: StatSheet = snap_sc["sh"] as StatSheet
					var bonus_slots: int = int(sh_d.total("bonus_slots")) if sh_d != null else 0
					npc_slot_count = base_slots + bonus_slots
				cache_entry["diag_slot_count"] = npc_slot_count
			if open_l1_nodes > npc_slot_count:
				return 0.0

			var arts: Array
			var best_known_fit: float
			if cache_entry.has("diag_arts"):
				arts = cache_entry["diag_arts"] as Array
				best_known_fit = float(cache_entry["diag_best_known_fit"])
			else:
				var can_fast_arts: bool = gd != null and not bool(npc.get("is_beast", false)) \
					and _as_array(npc.get("slotted_talismans", null)).is_empty()
				if can_fast_arts:
					var base_assign_a: Dictionary = _get_fast_base_assign(gd, db, npc, meta_d, cache_entry)
					if fast_flags.is_empty():
						fast_flags = _npc_fast_slot_flags(gd, npc, meta_d)
					var extra_arr_d: Array = meta_d.get("extra_slots_by_realm", [2, 3, 4, 5, 6]) as Array
					var min_extra_d: int = int(extra_arr_d[clampi(npc_realm, 0, extra_arr_d.size() - 1)])
					var used_ids_d: Array
					var slots_eff: int
					if bool(fast_flags.safe) and not bool(base_assign_a.has_neg_base_art_slot) \
							and not bool(base_assign_a.has_item_slot_mod) \
							and int(base_assign_a.extra_count) <= min_extra_d:
						used_ids_d = base_assign_a.used_in_order as Array
						slots_eff = maxi(1, npc_slot_count)
					else:
						var snap_a: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
						var clone_a: Character = snap_a["clone"] as Character
						var sh_a: StatSheet = snap_a["sh"] as StatSheet
						var ctrl_a: Dictionary
						if snap_a.has("ctrl"):
							ctrl_a = snap_a["ctrl"] as Dictionary
						else:
							ctrl_a = sh_a.cached_control() as Dictionary \
								if sh_a.has_valid_cached_control(clone_a) \
								else CombatPower.controlled(clone_a, gd, db, sh_a)
							snap_a["ctrl"] = ctrl_a
						used_ids_d = Array(ctrl_a.get("used", []))
						var sbr_a: Array = _ensure_slots_by_realm(gd, meta_d)
						var base_sl_a: int = int(sbr_a[clampi(npc_realm, 0, sbr_a.size() - 1)])
						slots_eff = maxi(1, base_sl_a + int(roundf(sh_a.total("bonus_slots"))))
					_ensure_slot_meta_effects(gd, meta_d)
					arts = _extract_npc_diagram_arts(gd, db, npc, used_ids_d, slots_eff, meta_d)
				else:
					var snap_fb: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
					var clone_d: Character = snap_fb["clone"] as Character
					var sh_d2: StatSheet = snap_fb["sh"] as StatSheet
					var prof: FighterProfile = FighterCompiler.compile(clone_d, gd, db, sh_d2)
					arts = []
					if prof != null:
						for a in prof.arts:
							arts.append({"id": str(a.id), "tags": Array(a.tags_s)})
				best_known_fit = 0.0
				var seen_known: Dictionary = {}
				for kd in _as_array(npc.get("known_diagrams", null)):
					var kid: String = str((kd as Dictionary).get("id", "")) if kd is Dictionary else str(kd)
					if kid != "" and not seen_known.has(kid):
						seen_known[kid] = true
						var krec: Dictionary = _diagram_record_of(gd, kid)
						if not krec.is_empty():
							best_known_fit = maxf(best_known_fit, float(Diagrams.place(krec, arts, 1).get("fit", 0.0)))
				var set_did: String = str((npc.get("diagram", {}) as Dictionary).get("id", "")) if npc.get("diagram", null) is Dictionary else ""
				if set_did != "" and not seen_known.has(set_did):
					var srec: Dictionary = _diagram_record_of(gd, set_did)
					if not srec.is_empty():
						best_known_fit = maxf(best_known_fit, float(Diagrams.place(srec, arts, 1).get("fit", 0.0)))
				cache_entry["diag_arts"] = arts
				cache_entry["diag_best_known_fit"] = best_known_fit
			var fit_d: float = float(Diagrams.place(d, arts, 1).get("fit", 0.0))
			return clampf((fit_d - best_known_fit) / maxf(20.0, best_known_fit), 0.0, 1.0)

		"artifact_blueprint":
			var tpl: String = str(item.get("template", ""))
			var known_bps: Array = _as_array(npc.get("known_blueprints", null))
			if tpl != "" and known_bps.has(tpl):
				return 0.0
			var ref_cfg: Dictionary = gd.file("crafting_refining") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_refining")) else {}
			var min_levels: Array = _as_array(ref_cfg.get("blueprint_min_level", null))
			if min_levels.is_empty():
				min_levels = [0, 1, 3, 5]
			var min_tiers: Array = _as_array(ref_cfg.get("blueprint_min_tier", null))
			if min_tiers.is_empty():
				min_tiers = [0, 0, 1, 2]
			var grade: int = int(item.get("grade", 0))
			var req_lv: int = int(min_levels[clampi(grade, 0, min_levels.size() - 1)])
			var req_t: int = int(min_tiers[clampi(grade, 0, min_tiers.size() - 1)])
			if _skill_level(npc, "luyen_khi") < req_lv or req_t > npc_realm + 1:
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
			var known_pats: Array = _as_array(npc.get("known_talisman_patterns", null))
			if pat_key != "" and known_pats.has(pat_key):
				return 0.0
			var pl_lv: int = _skill_level(npc, "phu_luc")
			var t_cfg: Dictionary = gd.file("crafting_talismans") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_talismans")) else {}
			if is_pb:
				var ml_arr: Array = _as_array(t_cfg.get("min_level_by_tier", null))
				if ml_arr.is_empty():
					ml_arr = [0, 2, 4, 6, 8]
				var ml_t: int = int(ml_arr[clampi(th, 0, ml_arr.size() - 1)])
				var pb_cfg: Dictionary = t_cfg.get("phu_bao", {}) as Dictionary if t_cfg.get("phu_bao", null) is Dictionary else {}
				if npc_realm < maxi(int(pb_cfg.get("min_realm", 2)), th):
					return 0.0
				if pl_lv < maxi(int(pb_cfg.get("min_level", 5)), ml_t):
					return 0.0
			else:
				var tdef: Dictionary = Talismans.def_of(gd, tid) if gd != null else {}
				if tdef.is_empty() or pl_lv < int(tdef.get("min_level", 0)):
					return 0.0
			var rar: int = ItemRarity.of(gd, item) if gd != null else int(item.get("rarity", 2))
			return clampf(0.35 + 0.25 * float(maxi(0, rar - 3)) + 0.25 * fit_raw, 0.0, 1.0)

		"beast_egg", "insect_brood":
			var comp: Dictionary = Market.evaluate_companion_offer(gd, db, npc, item)
			return float(comp.get("g_eval", 0.0))

		"talisman":
			if not bool(item.get("is_phu_bao", false)):
				return 0.0
			var ch: int = int(item.get("charges", 0))
			var max_ch: int = maxi(1, int(item.get("max_charges", 3)))
			var pb_t: int = int(item.get("tier", 0))
			if ch <= 0 or pb_t < npc_realm or pb_t > npc_realm + 2:
				return 0.0
			var em: float = maxf(0.0, element_match(gd, npc, item))
			return clampf(
				0.35
				+ 0.35 * float(mini(2, pb_t - npc_realm))
				+ 0.20 * em
				+ 0.10 * (float(ch) / float(max_ch)),
				0.0,
				1.0
			)

		"storage":
			return 0.65 if _storage_capacity_of(gd, item) > _npc_max_storage_capacity(gd, db, npc) else 0.0

		"pill":
			if not _MarketAppraisal.is_permanent_max_uses_pill(gd, item):
				return 0.0
			var tpl_p: String = str(item.get("template", ""))
			var rec_p: Dictionary = gd.recipe(tpl_p) if gd != null else {}
			var eff_p: Dictionary = rec_p.get("effect", {}) as Dictionary if rec_p.get("effect", null) is Dictionary else {}
			var max_u_p: int = int(eff_p.get("max_uses", 0))
			var pu_p: Dictionary = npc.get("pill_uses", {}) as Dictionary if npc.get("pill_uses", null) is Dictionary else {}
			return 0.65 if (max_u_p > 0 and int(pu_p.get(tpl_p, 0)) < max_u_p) else 0.0

		"treasure":
			var tpl_t: String = str(item.get("template", ""))
			var tdef_t: Dictionary = gd.treasure(tpl_t) if gd != null else {}
			var eff_v: Variant = tdef_t.get("effect", null)
			if eff_v is Dictionary and (eff_v as Dictionary).has("max_uses"):
				var max_u_t: int = int((eff_v as Dictionary).get("max_uses", 0))
				var pu_t: Dictionary = npc.get("pill_uses", {}) as Dictionary if npc.get("pill_uses", null) is Dictionary else {}
				if max_u_t > 0 and int(pu_t.get(tpl_t, 0)) >= max_u_t:
					return 0.0
			return 0.65

	return 0.0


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
	var nt_v: Variant = npc.get("npc_traits", null)
	if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
		var held: Array = NpcTraits.held(npc)
		if held.has("collector"):
			return true
		if held.has("refiner") and (kind == "artifact" or kind == "artifact_blueprint"):
			return true
	if db == null or Market.is_npc_trade_banned(item):
		return false
	var npc_id: String = str(npc.get("id", ""))
	if npc_id == "":
		return false
	# Cheap O(1) item realm bounds hoisted outside child/disciple loops (exact subset of Stage-1 checks).
	var min_r: int = -999
	var max_r: int = 999
	match kind:
		"artifact":
			min_r = int(item.get("tier", 0))
		"cong_phap":
			min_r = int(item.get("tier", 0)) - 1
		"beast_egg":
			min_r = int(item.get("realm_index", 0))
		"insect_brood":
			min_r = int(item.get("tier", 0))
		"diagram_manual":
			var drec_h: Dictionary = _diagram_record_of(gd, str(item.get("diagram_id", "")))
			if drec_h.is_empty():
				return false
			min_r = int(drec_h.get("realm_min", 0))
		"artifact_blueprint":
			var ref_cfg_h: Dictionary = gd.file("crafting_refining") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_refining")) else {}
			var min_tiers_vh: Variant = ref_cfg_h.get("blueprint_min_tier", null)
			var min_tiers_h: Array = min_tiers_vh as Array if min_tiers_vh is Array else [0, 0, 1, 2]
			var g_idx_h: int = clampi(int(item.get("grade", 0)), 0, maxi(0, min_tiers_h.size() - 1))
			min_r = (int(min_tiers_h[g_idx_h]) - 1) if not min_tiers_h.is_empty() else -1
		"talisman":
			if bool(item.get("is_phu_bao", false)):
				if int(item.get("charges", 0)) < 1:
					return false
				var pb_th: int = int(item.get("tier", 0))
				min_r = pb_th - 2
				max_r = pb_th
		"talisman_pattern":
			if bool(item.get("is_phu_bao_pattern", false)):
				var t_cfg_h: Dictionary = gd.file("crafting_talismans") if (gd != null and gd.registry != null and gd.registry.has_file("crafting_talismans")) else {}
				var pb_cfg_h: Dictionary = t_cfg_h.get("phu_bao", {}) as Dictionary if t_cfg_h.get("phu_bao", null) is Dictionary else {}
				min_r = maxi(int(pb_cfg_h.get("min_realm", 2)), int(item.get("tier_hint", 2)))
	var seen_ids: Dictionary = {}
	if not (db.is_kids_index_ready() and not db.kids_index_view().has(npc_id)):
		for child in db.children_of(npc_id):
			if child is Dictionary and bool((child as Dictionary).get("alive", false)) and not bool((child as Dictionary).get("is_beast", false)):
				var cd: Dictionary = child as Dictionary
				var cid: String = str(cd.get("id", ""))
				if cid != "" and cid != npc_id and not seen_ids.has(cid):
					seen_ids[cid] = true
					var cr: int = int(cd.get("realm_index", 0))
					if cr < min_r or cr > max_r:
						continue
					var s1c: Dictionary = stage1_usability_and_fit(gd, db, cd, item, builds, item_tags_override, true, npc_tags_cache, npc_combat_cache)
					if bool(s1c.get("eligible", false)):
						return true
	if not (db.is_tie_index_ready() and not db.tie_index_view().has(npc_id)):
		for tie in db.ties_of_any(npc_id):
			if not (tie is Dictionary):
				continue
			var pin_v: Variant = (tie as Dictionary).get("pin", null)
			if pin_v is Dictionary and str((pin_v as Dictionary).get("su_do", "")) == npc_id:
				var a_id: String = str((tie as Dictionary).get("a", ""))
				var b_id: String = str((tie as Dictionary).get("b", ""))
				var disc_id: String = b_id if a_id == npc_id else a_id
				if disc_id != "" and disc_id != npc_id and not seen_ids.has(disc_id):
					seen_ids[disc_id] = true
					var drec: Dictionary = db.peek_record("people", disc_id)
					if not drec.is_empty() and bool(drec.get("alive", false)) and not bool(drec.get("is_beast", false)):
						var dr: int = int(drec.get("realm_index", 0))
						if dr < min_r or dr > max_r:
							continue
						var s1d: Dictionary = stage1_usability_and_fit(gd, db, drec, item, builds, item_tags_override, true, npc_tags_cache, npc_combat_cache)
						if bool(s1d.get("eligible", false)):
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
	var is_market_bought_cp: bool = (kind == "cong_phap" and bool(item.get("market_bought", false)))
	var is_upgrade: bool = (g_eval > 0.0 and fit_raw >= 0.0)
	var is_max_uses: bool = _MarketAppraisal.is_permanent_max_uses_pill(gd, item)
	var is_auction: bool = (channel == "auction")

	var upgrade_cap: float = auction_cap if is_auction else barter_cap
	var max_uses_clamped: bool = false
	if is_max_uses:
		if is_auction and consignor_id == "":
			upgrade_cap = auction_cap
		else:
			upgrade_cap = max_uses_cap
			max_uses_clamped = true

	var v_app: int = v_app_override if v_app_override >= 0 else _MarketAppraisal.v_appraised(gd, item)
	var u: float = (1.0 + eval_half) * g_eval / (g_eval + eval_half) if is_upgrade else 0.0
	var collector_fit: bool = false
	if include_breakdown:
		collector_fit = is_collector_or_heir_fit(gd, db, npc, item, item_tags_override, npc_tags_cache, npc_combat_cache, builds)
	elif not (is_shelf_origin or is_market_bought_cp) and v_app > 0:
		var mult_lo: float
		var mult_hi: float
		var fodder_hi: float = fodder_base + collector_bonus
		if is_upgrade:
			mult_lo = minf(upgrade_cap, fodder_base + maxf(0.0, upgrade_cap - fodder_base) * u)
			mult_hi = minf(upgrade_cap, fodder_hi + maxf(0.0, upgrade_cap - fodder_hi) * u)
		else:
			mult_lo = minf(upgrade_cap, fodder_base)
			mult_hi = minf(upgrade_cap, fodder_hi)
		if channel == "barter" and item.has("auction_bought_s"):
			var delta_s_chk: int = s_abs - int(item.get("auction_bought_s", 0))
			if delta_s_chk < auc_lock_s:
				mult_lo = minf(mult_lo, auc_barter_cap)
				mult_hi = minf(mult_hi, auc_barter_cap)
		var v_lo: int = maxi(1, int(floor(float(v_app) * mult_lo)))
		var v_hi: int = maxi(1, int(floor(float(v_app) * mult_hi)))
		if v_hi > v_lo and (min_v_npc <= 0 or v_hi >= min_v_npc):
			collector_fit = is_collector_or_heir_fit(gd, db, npc, item, item_tags_override, npc_tags_cache, npc_combat_cache, builds)

	var fodder_mult: float = fodder_base + (collector_bonus if collector_fit else 0.0)
	var wtp_mult: float = 0.0
	if is_upgrade:
		wtp_mult = minf(upgrade_cap, fodder_mult + maxf(0.0, upgrade_cap - fodder_mult) * u)
	else:
		# Clamps BOTH `if` and `else` branches so collectors (0.80) stay <= 0.79 on max_uses pills.
		wtp_mult = minf(upgrade_cap, fodder_mult)

	var pre_prov_mult: float = wtp_mult
	var prov_flag: String = ""
	if is_shelf_origin or is_market_bought_cp:
		wtp_mult = prov_cap
		prov_flag = "shelf_origin" if is_shelf_origin else "market_bought"
	elif channel == "barter" and item.has("auction_bought_s"):
		var delta_s: int = s_abs - int(item.get("auction_bought_s", 0))
		if delta_s < auc_lock_s and wtp_mult > auc_barter_cap:
			wtp_mult = auc_barter_cap
			prov_flag = "auction_resale_lock"

	var v_npc: int = 0 if v_app <= 0 else maxi(1, int(floor(float(v_app) * wtp_mult)))
	var will_equip: bool = (kind == "artifact" and g_eval > 0.0 and fit_raw >= 0.0)

	var bd_dict: Dictionary = {}
	if include_breakdown:
		# Structured Breakdown (ADR-0013).
		var b := Breakdown.new("NPC Barter valuation" if channel == "barter" else "NPC Auction valuation")
		if v_app <= 0:
			b.base("Unavailable", 0.0)
		else:
			b.base("Appraised value (V_appraised)", float(v_app))
			if is_upgrade:
				b.mul("Build-upgrade WTP multiplier", pre_prov_mult)
			else:
				b.mul("Collector/heir resale baseline" if collector_fit else "Resale fodder baseline", fodder_mult)
				if pre_prov_mult < fodder_mult - 1e-9:
					b.clamp_to(-INF, float(v_app) * pre_prov_mult, "Permanent elixir private-resale cap (0.79x)", "ceil")
			if is_upgrade and max_uses_clamped and pre_prov_mult >= max_uses_cap - 1e-9:
				b.clamp_to(-INF, float(v_app) * max_uses_cap, "Permanent elixir private-resale cap (0.79x)", "ceil")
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
		"will_equip": will_equip,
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

	var wtp: Dictionary = compute_wtp(gd, db, npc, item, channel, s_abs, g_eval, fit_raw, consignor_id, true, -1, null, null, null, builds)
	wtp["item_id"] = str(item.get("id", ""))
	wtp["item_name"] = str(item.get("name", item.get("id", "")))
	wtp["kind"] = kind
	wtp["eligible"] = bool(s1.get("eligible", false))
	wtp["usable"] = bool(s1.get("usable", false))
	wtp["reason"] = str(s1.get("reason", ""))
	wtp["target_slot"] = str(s1.get("target_slot", ""))
	wtp["displaced_id"] = str(s1.get("displaced_id", ""))
	wtp["elem_match"] = float(s1.get("elem_match", 0.0))
	wtp["tag_overlap"] = float(s1.get("tag_overlap", 0.0))
	wtp["set_gain"] = float(s1.get("set_gain", 0.0))
	wtp["mirror"] = mirror
	return wtp


## Computes an NPC's Barter ask price on one unit of their own unequipped Tier-2 surplus
## (`V_npc_ask = max(1, ceil(V_appraised * ask_mult - 1e-6))`, `ask_mult = 1.25`; market.md Formula F7).
static func npc_surplus_ask(gd: GameData, item: Dictionary) -> Dictionary:
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var v_app: int = _MarketAppraisal.v_appraised(gd, item)
	var ask_mult: float = float(app_cfg.get("ask_mult", 1.25))
	var v_ask: int = 0 if v_app <= 0 else maxi(1, int(ceil(float(v_app) * ask_mult - 1e-6)))
	var b := Breakdown.new("NPC Barter surplus ask")
	if v_app <= 0:
		b.base("Unavailable", 0.0)
	else:
		b.base("Appraised value (V_appraised)", float(v_app))
		b.mul("NPC unequipped surplus ask", ask_mult)
		if absf(float(v_ask) - b.total) > 1e-9:
			b.add("Rounding (ceil)", float(v_ask) - b.total)
	return {
		"v_appraised": v_app,
		"ask_mult": ask_mult,
		"v_ask": v_ask,
		"breakdown": b.to_dict(),
	}


# --- Internal Helpers -------------------------------------------------------------

static func _compile_bf(gd: GameData, bf: Dictionary) -> RefCounted:
	if FightBackend.get_core() != null:
		return FightBackend.compile_build_file(gd, bf, [])
	return FighterCompiler.from_build_file(bf, gd)


static func _as_array(v: Variant) -> Array:
	return v as Array if v is Array else []


static func _skill_level(npc: Dictionary, skill_id: String) -> int:
	var sk_v: Variant = npc.get("skills", null)
	if not (sk_v is Dictionary):
		return 0
	var entry: Variant = (sk_v as Dictionary).get(skill_id, null)
	if entry is Dictionary:
		return int((entry as Dictionary).get("level", 0))
	return int(entry) if entry != null else 0


static func _tech_def(entry: Variant) -> Dictionary:
	if not (entry is Dictionary):
		return {}
	var d: Dictionary = entry as Dictionary
	var def_v: Variant = d.get("def", null)
	return def_v as Dictionary if def_v is Dictionary else d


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
		# Reverse check: npc owns a variant whose constituent parents include `el`.
		for vk in vars:
			if float(vars.get(vk, 0.0)) <= 0.0:
				continue
			if _variant_constituents(gd, str(vk)).has(el):
				const_match = true
				break

	var cp_match: bool = false
	var main_k: String = str(npc.get("main_tech", ""))
	var techs_v: Variant = npc.get("techniques", null)
	if main_k != "" and techs_v is Dictionary and (techs_v as Dictionary).has(main_k):
		var td: Dictionary = _tech_def((techs_v as Dictionary)[main_k])
		var cp_names: Array = _as_array(td.get("names", null))
		if cp_names.has(el):
			cp_match = true
		else:
			for cel in constituents:
				if cp_names.has(str(cel)):
					cp_match = true
					break

	if direct and cp_match:
		return 1.0
	if direct or const_match:
		return 0.5
	return -0.70


static func _variant_constituents(gd: GameData, el: String) -> Array:
	if gd == null or el == "":
		return []
	var gid: int = gd.get_instance_id()
	if _vc_gd_id != gid or not is_instance_id_valid(_vc_gd_id) or not is_same(instance_from_id(_vc_gd_id), gd):
		_vc_gd_id = gid
		_vc_cache.clear()
	var hit: Variant = _vc_cache.get(el, null)
	if hit is Array:
		return hit as Array
	var out: Array = []
	var attrs: Dictionary = gd.attributes()
	var lc_cfg: Variant = attrs.get("linh_can", null)
	if lc_cfg is Dictionary:
		var vp: Variant = (lc_cfg as Dictionary).get("variant_parents", null)
		if vp is Dictionary and (vp as Dictionary).has(el):
			for p in Array((vp as Dictionary)[el]):
				var ps: String = str(p)
				if ps != "" and not out.has(ps):
					out.append(ps)
	var vdef: Dictionary = gd.variant(el)
	if not vdef.is_empty():
		for r in Array(vdef.get("requires", [])):
			var rs: String = str(r)
			if rs != "" and not out.has(rs):
				out.append(rs)
	if gd.registry != null and gd.registry.has_file("creatures_linh_thu"):
		var vc: Variant = gd.file("creatures_linh_thu").get("variant_constituents", null)
		if vc is Dictionary and (vc as Dictionary).has(el):
			for c in Array((vc as Dictionary)[el]):
				var cs: String = str(c)
				if cs != "" and not out.has(cs):
					out.append(cs)
	_vc_cache[el] = out
	return out


static func _npc_has_other_set_piece(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	set_id: String,
	item_named_id: String,
	item_id: String
) -> bool:
	if db == null or set_id == "":
		return false
	var npc_id: String = str(npc.get("id", ""))
	if npc_id == "":
		return false
	var checked: Dictionary = {}
	for eid in Array(npc.get("equipped", [])):
		var eids: String = str(eid)
		if eids == "" or eids == item_id or checked.has(eids):
			continue
		checked[eids] = true
		var it: Dictionary = db.get_record("items", eids)
		var nid: String = str(it.get("named", ""))
		if nid != "" and nid != item_named_id and _ItemSets.set_of(gd, nid) == set_id:
			return true
	for it in db.items_of(npc_id):
		var iid: String = str(it.get("id", ""))
		if iid == "" or iid == item_id or checked.has(iid):
			continue
		if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
			continue
		var nid: String = str(it.get("named", ""))
		if nid != "" and nid != item_named_id and _ItemSets.set_of(gd, nid) == set_id:
			return true
	return false


static func _get_npc_combat_snap(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	builds: BuildGenerator,
	npc_combat_cache: Variant
) -> Dictionary:
	var nid: String = str(npc.get("id", ""))
	if npc_combat_cache is Dictionary and nid != "":
		var cache_d: Dictionary = npc_combat_cache as Dictionary
		var hit: Variant = cache_d.get(nid, null)
		if hit is Dictionary:
			var hd: Dictionary = hit as Dictionary
			if hd.has("clone") and hd.has("sh"):
				return hd
			var clone_m := Character.from_dict(npc)
			var sh_m: StatSheet = StatSheet.build_combat(clone_m, gd, db, builds.dao_do_tree() if builds != null else null)
			hd["clone"] = clone_m
			hd["sh"] = sh_m
			return hd
		var clone := Character.from_dict(npc)
		var sh: StatSheet = StatSheet.build_combat(clone, gd, db, builds.dao_do_tree() if builds != null else null)
		var snap := {"clone": clone, "sh": sh}
		cache_d[nid] = snap
		return snap
	var clone_nc := Character.from_dict(npc)
	var sh_nc: StatSheet = StatSheet.build_combat(clone_nc, gd, db, builds.dao_do_tree() if builds != null else null)
	return {"clone": clone_nc, "sh": sh_nc}


static func _fast_fits(gd: GameData, art: Dictionary, slot: String, meta: Dictionary) -> bool:
	if slot == EquipSlots.EXTRA:
		return true
	var slot_roles: Dictionary = meta.get("slot_roles", {}) as Dictionary
	var allowed: Array = _as_array(slot_roles.get(slot, null))
	var r_arr: Array = art["roles"] as Array \
		if (art.has("roles") and art["roles"] is Array) \
		else _as_array(gd.artifact_base(str(art.get("base", ""))).get("roles", null))
	for r in r_arr:
		if allowed.has(r):
			return true
	return false


static func _get_fast_base_assign(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	meta: Dictionary,
	cache_entry: Dictionary
) -> Dictionary:
	if cache_entry.has("_base_assign"):
		return cache_entry["_base_assign"] as Dictionary
	var eq_list: Array = _as_array(npc.get("equipped", null))
	var eq_slots_v: Variant = npc.get("equip_slots", null)
	var eq_slots: Dictionary = eq_slots_v as Dictionary if eq_slots_v is Dictionary else {}
	var nid_ba: String = str(npc.get("id", ""))
	var use_persist_ba: bool = (db != null and gd != null and nid_ba != "")
	var db_id_ba: int = db.get_instance_id() if use_persist_ba else 0
	var gid_ba: int = gd.get_instance_id() if use_persist_ba else 0
	if use_persist_ba:
		_ensure_evictor_registered()
		var hit_res_ba: Dictionary = {}
		var found_ba: bool = false
		_baseline_mutex.lock()
		var sub_v_ba: Variant = _base_assign_by_db.get(db_id_ba)
		if sub_v_ba is Dictionary:
			var db_sub: Dictionary = sub_v_ba as Dictionary
			var hit_ba: Variant = db_sub.get(nid_ba)
			if hit_ba is Array:
				var e_ba: Array = hit_ba as Array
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
	# Pinned base pieces first (matching EquipSlots.assign).
	for item_id in used_in_order:
		var want: String = str(eq_slots.get(item_id, ""))
		if want != "" and want != EquipSlots.EXTRA and int(free.get(want, 0)) > 0 and _fast_fits(gd, arts[item_id] as Dictionary, want, meta):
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
		"has_item_slot_mod": has_item_slot_mod,
	}
	cache_entry["_base_assign"] = res
	if use_persist_ba:
		var entry_ba: Array = [gid_ba, eq_list.duplicate(), eq_slots.duplicate(), res]
		_baseline_mutex.lock()
		var cur_sub_v_ba: Variant = _base_assign_by_db.get(db_id_ba)
		var cur_sub_ba: Dictionary
		if cur_sub_v_ba is Dictionary:
			cur_sub_ba = cur_sub_v_ba as Dictionary
		else:
			_prune_dead_npc_db_cache(_base_assign_by_db)
			cur_sub_ba = {}
			_base_assign_by_db[db_id_ba] = cur_sub_ba
		cur_sub_ba[nid_ba] = entry_ba
		_baseline_mutex.unlock()
	return res


static func _arr_has_int(arr: Array, target: int) -> bool:
	for v in arr:
		if typeof(v) in [TYPE_INT, TYPE_FLOAT] and int(v) == target:
			return true
	return false


static func _npc_fast_slot_flags(gd: GameData, npc: Dictionary, meta: Dictionary) -> Dictionary:
	var caps: Array = _as_array(npc.get("capabilities", null))
	var bonus_slots: int = int(meta.get("cap17_bonus_slots", -1)) if _arr_has_int(caps, 17) else 0
	if bool(meta.get("any_variant_slot", false)):
		var lc_v: Variant = npc.get("linh_can", null)
		if lc_v is Dictionary:
			var vars_v: Variant = (lc_v as Dictionary).get("variants", null)
			if vars_v is Dictionary and not (vars_v as Dictionary).is_empty():
				return {"safe": false, "bonus_slots": 0}
	if bool(meta.get("any_perk_slot", false)) and not _as_array(npc.get("perks", null)).is_empty():
		return {"safe": false, "bonus_slots": 0}
	if bool(meta.get("any_edge_slot", false)) and bool(npc.get("has_edge", false)):
		return {"safe": false, "bonus_slots": 0}
	if bool(meta.get("any_set_slot", false)) and not _as_array(npc.get("equipped", null)).is_empty():
		return {"safe": false, "bonus_slots": 0}
	if bool(meta.get("any_formation_slot", false)):
		var fm_v: Variant = npc.get("formations", null)
		if fm_v is Dictionary and not (fm_v as Dictionary).is_empty():
			return {"safe": false, "bonus_slots": 0}
	if bool(meta.get("any_hall_slot", false)) and str(npc.get("sect_id", "")) != "":
		return {"safe": false, "bonus_slots": 0}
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
					return {"safe": false, "bonus_slots": 0}
	var trait_slot_ids: Dictionary = meta.get("trait_slot_ids", {}) as Dictionary
	if not trait_slot_ids.is_empty():
		var nt_v: Variant = npc.get("npc_traits", null)
		if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
			for tr_id in NpcTraits.held(npc):
				if trait_slot_ids.has(str(tr_id)):
					return {"safe": false, "bonus_slots": 0}
	for row in _as_array(npc.get("tie_rows", null)):
		if row is Dictionary and _SLOT_WATCH_STATS.has(str((row as Dictionary).get("stat", ""))):
			return {"safe": false, "bonus_slots": 0}
	for row in _as_array(npc.get("interaction_buffs", null)):
		if row is Dictionary and _SLOT_WATCH_STATS.has(str((row as Dictionary).get("stat", ""))):
			return {"safe": false, "bonus_slots": 0}
	for row in _as_array(npc.get("quest_boons", null)):
		if row is Dictionary:
			for m in _as_array((row as Dictionary).get("mods", null)):
				if m is Dictionary and _SLOT_WATCH_STATS.has(str((m as Dictionary).get("stat", ""))):
					return {"safe": false, "bonus_slots": 0}
	for row in _as_array(npc.get("tribulation_buffs", null)):
		if row is Dictionary:
			for m in _as_array((row as Dictionary).get("mods", null)):
				if m is Dictionary and _SLOT_WATCH_STATS.has(str((m as Dictionary).get("stat", ""))):
					return {"safe": false, "bonus_slots": 0}
	var techs_v: Variant = npc.get("techniques", null)
	if techs_v is Dictionary:
		var techs_d: Dictionary = techs_v as Dictionary
		var slotted_keys: Array = [str(npc.get("main_tech", "")), str(npc.get("second_tech", ""))]
		for ak in _as_array(npc.get("aux_tech", null)):
			slotted_keys.append(str(ak))
		for tk in slotted_keys:
			if tk == "" or not techs_d.has(tk):
				continue
			var td: Dictionary = _tech_def(techs_d[tk])
			for bn in _as_array(td.get("bonuses", null)):
				if bn is Dictionary and _SLOT_WATCH_STATS.has(str((bn as Dictionary).get("stat", ""))):
					return {"safe": false, "bonus_slots": 0}
	return {"safe": true, "bonus_slots": bonus_slots}


static func _extract_npc_diagram_arts(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	used_ids: Array,
	slots: int,
	meta: Dictionary
) -> Array:
	var caps: Array = _as_array(npc.get("capabilities", null))
	if _arr_has_int(caps, 16) and _arr_has_int(caps, 17):
		return []
	var lib: Dictionary = gd.file(FighterCompiler.LIBRARY_FILE)
	var typical: Array = _as_array(lib.get("typical", null))
	if typical.is_empty():
		return []
	var r: int = clampi(int(npc.get("realm_index", 0)), 0, typical.size() - 1)
	var base_typ: Dictionary = typical[r] as Dictionary
	var lib_arts: Dictionary = lib.get("arts", {}) as Dictionary
	var lib_items: Dictionary = lib.get("items", {}) as Dictionary
	var lib_bases: Dictionary = lib.get("bases", {}) as Dictionary
	var lib_tech_effects: Dictionary = lib.get("tech_effects", {}) as Dictionary

	var lc_v: Variant = npc.get("linh_can", null)
	var lc_d: Dictionary = lc_v as Dictionary if lc_v is Dictionary else {}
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
		var slotted_keys: Array = [str(npc.get("main_tech", "")), str(npc.get("second_tech", ""))]
		for ak in _as_array(npc.get("aux_tech", null)):
			slotted_keys.append(str(ak))
		for key_s in slotted_keys:
			if key_s == "" or not techs_d.has(key_s):
				continue
			var e_v: Variant = techs_d[key_s]
			if not (e_v is Dictionary):
				continue
			var e: Dictionary = e_v as Dictionary
			var def_v: Variant = e.get("def", null)
			if not (def_v is Dictionary):
				continue
			var edef: Dictionary = def_v as Dictionary
			var cp_names: Array = _as_array(edef.get("names", null))
			if not cp_names.is_empty():
				var usable_cp: bool = false
				for nm_v in cp_names:
					var nm: String = str(nm_v)
					if lc_els.has(nm) or lc_vars.has(nm):
						usable_cp = true
						break
				if not usable_cp:
					continue
			var layer: int = int(e.get("layer", 0))
			for ab in _as_array(edef.get("abilities", null)):
				if ab is Dictionary:
					var aid: String = str((ab as Dictionary).get("ability_id", ""))
					if layer >= int((ab as Dictionary).get("unlock_layer", 1)) and lib_arts.has(aid) \
							and raw_arts.size() < slots and not art_seen.has(aid):
						art_seen[aid] = true
						raw_arts.append({"lib": aid})
			if has_ot_check:
				var tid: String = str(edef.get("tech_id", key_s))
				var te_list: Variant = edef.get("effects", null)
				if not (te_list is Array) or (te_list as Array).is_empty():
					te_list = lib_tech_effects.get(tid, [])
				for ef in _as_array(te_list):
					if ef is Dictionary and layer < int((ef as Dictionary).get("unlock_layer", 1)):
						continue
					var ename: String = str((ef as Dictionary).get("name", "")) if ef is Dictionary else str(ef)
					if ename != "":
						var short_e: String = ename.split(" (")[0]
						if only_tag_effects.has(short_e):
							var ot_t: String = str(only_tag_effects[short_e])
							if not active_only_tags.has(ot_t):
								active_only_tags.append(ot_t)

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
						var sh_i: String = str(ef_i).split(" (")[0]
						if only_tag_effects.has(sh_i):
							var ot_i: String = str(only_tag_effects[sh_i])
							if not active_only_tags.has(ot_i):
								active_only_tags.append(ot_i)
				continue
			var b: Dictionary = lib_bases.get(str(rec.get("base", "")), {}) as Dictionary
			var roles: Array = _as_array(b.get("roles", null))
			var common_art: String = str(b.get("common_art", ""))
			if roles.has("weapon") and common_art != "" and lib_arts.has(common_art) \
					and raw_arts.size() < slots and not art_seen.has(common_art):
				art_seen[common_art] = true
				raw_arts.append({"lib": common_art})

	if raw_arts.is_empty():
		var typ_arts: Array = _as_array(base_typ.get("arts", null))
		var take_n: int = mini(slots, typ_arts.size())
		for i in take_n:
			raw_arts.append(typ_arts[i])

	if has_ot_check:
		var tot_nodes: Dictionary = meta.get("tree_only_tag_nodes", {}) as Dictionary
		if not tot_nodes.is_empty():
			for tn in _as_array(npc.get("tree_nodes", null)):
				var tn_i: int = int(tn)
				if tot_nodes.has(tn_i):
					var ot_n: String = str(tot_nodes[tn_i])
					if not active_only_tags.has(ot_n):
						active_only_tags.append(ot_n)

	var purity_built: bool = false
	var purity: Dictionary = {}
	var out_arts: Array = []
	for i in raw_arts.size():
		var a_v: Variant = raw_arts[i]
		if not (a_v is Dictionary):
			continue
		var a: Dictionary = a_v as Dictionary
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
					var to_engine: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {}).get("scope_element", {}) as Dictionary
					for el_k in Array(lc_obj.elements.keys()) + Array(lc_obj.variants.keys()) + Array(lc_obj.road.keys()):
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
		if not active_only_tags.is_empty():
			var ok_ot: bool = true
			for ot_req in active_only_tags:
				if not tags_out.has(ot_req):
					ok_ot = false
					break
			if not ok_ot:
				continue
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
	# Fast exact free-slot check without Character.from_dict / StatSheet.build_combat:
	# 1. Free fitting base slot never depends on StatSheet.
	# 2. Extra slot is guaranteed free when extra_count < extra_slots_by_realm[r] and NPC has no slot penalties.
	if gd != null:
		var tree_p: DaoDoTree = builds.dao_do_tree() if builds != null else null
		var meta_p: Dictionary = _slot_meta_for(gd, tree_p)
		var nid_p: String = str(npc.get("id", ""))
		var cache_entry_p: Dictionary = {}
		if npc_combat_cache is Dictionary and nid_p != "":
			var hit_p: Variant = (npc_combat_cache as Dictionary).get(nid_p, null)
			if hit_p is Dictionary:
				cache_entry_p = hit_p as Dictionary
			else:
				(npc_combat_cache as Dictionary)[nid_p] = cache_entry_p
		var base_assign: Dictionary = _get_fast_base_assign(gd, db, npc, meta_p, cache_entry_p)
		var free_map: Dictionary = base_assign.free as Dictionary
		for slot in (meta_p.base_slot_names as Array):
			var slot_s: String = str(slot)
			if int(free_map.get(slot_s, 0)) > 0 and _fast_fits(gd, item, slot_s, meta_p):
				return {"ok": true, "target_slot": slot_s, "displaced_id": "", "reason": ""}
		var extra_arr: Array = meta_p.extra_slots_by_realm as Array
		var npc_r: int = int(npc.get("realm_index", 0))
		var min_extra: int = int(extra_arr[clampi(npc_r, 0, extra_arr.size() - 1)])
		if int(base_assign.extra_count) < min_extra and not bool(base_assign.has_neg_base_art_slot) \
				and not bool(base_assign.has_item_slot_mod):
			var flags_p: Dictionary = _npc_fast_slot_flags(gd, npc, meta_p)
			if bool(flags_p.safe):
				return {"ok": true, "target_slot": EquipSlots.EXTRA, "displaced_id": "", "reason": ""}

	var snap: Dictionary = _get_npc_combat_snap(gd, db, npc, builds, npc_combat_cache)
	var clone: Character = snap["clone"] as Character
	var sh: StatSheet = snap["sh"] as StatSheet
	# Try compatible free base or extra slot first (honoring single_artifact 1-extra-slot cap).
	var free_slot: String = EquipSlots.slot_for(clone, gd, db, sh, item, "", true)
	if free_slot != "":
		return {"ok": true, "target_slot": free_slot, "displaced_id": "", "reason": ""}

	# Otherwise pick lowest-V_appraised compatible controlled equipped item, protecting Natal/unique/set pieces.
	var ctrl: Dictionary
	if snap.has("ctrl"):
		ctrl = snap["ctrl"] as Dictionary
	else:
		ctrl = sh.cached_control() as Dictionary \
			if sh.has_valid_cached_control(clone) \
			else CombatPower.controlled(clone, gd, db, sh)
		snap["ctrl"] = ctrl
	var slot_of: Dictionary = ctrl.get("slot_of", {}) as Dictionary
	var used_ids: Array = Array(ctrl.get("used", []))

	# Count active equipped distinct pieces per set to detect set-completing pieces.
	var set_piece_counts: Dictionary = {}   # set_id -> Dictionary[named_id -> true]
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
		var eq_v: int = _MarketAppraisal.v_appraised(gd, eq_it)
		var eq_nid: String = str(eq_it.get("named", ""))
		var is_nat: bool = (nat_id != "" and eid == nat_id)
		var is_uniq: bool = _is_item_unique(gd, eq_it)
		var is_set_comp: bool = false
		if eq_nid != "":
			var eq_sid: String = _ItemSets.set_of(gd, eq_nid)
			if eq_sid != "" and (set_piece_counts.get(eq_sid, {}) as Dictionary).size() >= 2:
				is_set_comp = true
		var entry := {"id": eid, "slot": sl, "item": eq_it, "v": eq_v}
		if is_nat or is_uniq or is_set_comp:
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
		var w_item: Dictionary = weakest.item as Dictionary
		var new_tier: int = int(item.get("tier", 0))
		var w_tier: int = int(w_item.get("tier", 0))
		if new_tier > w_tier or _is_item_unique(gd, item):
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
	var offset: int = int(named_cfg.get("rarity_offset", 1))
	var uniq_min: int = int(named_cfg.get("unique_rarity_min", 5))
	return int(tpl.get("grade", 0)) + offset >= uniq_min


static func _npc_knows_diagram(npc: Dictionary, diagram_id: String) -> bool:
	if diagram_id == "":
		return false
	var cur_d: Variant = npc.get("diagram", null)
	if cur_d is Dictionary and str((cur_d as Dictionary).get("id", "")) == diagram_id:
		return true
	for kd in _as_array(npc.get("known_diagrams", null)):
		var kid: String = str((kd as Dictionary).get("id", "")) if kd is Dictionary else str(kd)
		if kid == diagram_id:
			return true
	return false


static func _storage_capacity_of(gd: GameData, item: Dictionary) -> int:
	if item.has("capacity"):
		return int(item.get("capacity", 0))
	var caps: Array
	if gd != null:
		var meta_s: Dictionary = _slot_meta_for(gd, null)
		caps = meta_s.get("storage_caps", [150, 400, 1000, 2500, 6000, 15000]) as Array
	else:
		caps = [150, 400, 1000, 2500, 6000, 15000]
	if caps.is_empty():
		return 150
	var r: int = clampi(int(item.get("rarity", 1)), 1, caps.size())
	return int(caps[r - 1])


static func _npc_max_storage_capacity(gd: GameData, db: WorldDB, npc: Dictionary, npc_combat_cache: Variant = null) -> int:
	var base_cap: int = int(_slot_meta_for(gd, null).get("base_cargo_cap", 30)) if gd != null else 30
	if db == null:
		return base_cap
	var npc_id: String = str(npc.get("id", ""))
	if npc_id == "":
		return base_cap
	var cache_d: Dictionary = {}
	if npc_combat_cache is Dictionary:
		var hit_sc: Variant = (npc_combat_cache as Dictionary).get(npc_id, null)
		if hit_sc is Dictionary:
			cache_d = hit_sc as Dictionary
			if cache_d.has("storage_cap"):
				return int(cache_d["storage_cap"])
		else:
			(npc_combat_cache as Dictionary)[npc_id] = cache_d
	if db.is_owner_index_ready() and not db.owner_index_view().has(npc_id):
		if npc_combat_cache is Dictionary:
			cache_d["storage_cap"] = base_cap
		return base_cap
	var best: int = base_cap
	for it in db.items_of(npc_id):
		if str(it.get("kind", "")) != "storage":
			continue
		if it.has("destroyed_year") and it.get("destroyed_year", null) != null:
			continue
		best = maxi(best, _storage_capacity_of(gd, it))
	if npc_combat_cache is Dictionary:
		cache_d["storage_cap"] = best
	return best
