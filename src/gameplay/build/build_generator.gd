class_name BuildGenerator
extends RefCounted
## Generates complete NPC builds with the same rules the player uses: linh căn and
## thiên phú, a công pháp, pháp bảo limited by thần thức, Đạo Đồ points spent
## greedily toward the archetype's focus lands (Đạo Đồ rule 5), and đạo nghệ skills. Every build is
## registered in the WorldDB (person + owned items) and its chiến lực cached.
## Design: game-concept.md (one ruleset for everyone; Dwarf Fortress-style people).
## Data: world_generation.json (archetypes, npc_builds, people).
##
## Usage:
## [codeblock]
## var gen := BuildGenerator.new(gd, tree, db)
## var pid: String = gen.create_person(rng, {"realm_index": 1, "archetype": "kiem_tu"})
## var c := Character.from_dict(db.get_record("people", pid))
## [/codeblock]

const _ItemSets = preload("res://src/gameplay/items/item_sets.gd")
const _MarketAppraisal = preload("res://src/gameplay/economy/market_appraisal.gd")
const _NativeDaoDoAllocator = preload("res://src/gameplay/dao_do/native_dao_do_allocator.gd")
const _Colonies = preload("res://src/gameplay/character/insect_colony_keeper.gd")
const _Fast = preload("res://src/gameplay/build/build_generator_fast.gd")
const _CanonCache = preload("res://src/gameplay/build/build_generator_canon_cache.gd")

const _COMBAT_STATS := {
	"attack_pct": true,
	"defense_pct": true,
	"khi_huyet_pct": true,
	"linh_luc_pct": true,
	"can_cot": true,
	"ngo_tinh": true,
	"than_thuc": true,
	"than_thuc_pct": true,
}
const _DEFAULT_CALLING_SKILLS := {
	"alchemist": "dan_dao",
	"herbalist": "linh_thuc",
	"formation_master": "tran_phap",
	"refiner": "luyen_khi",
	"talisman_maker": "phu_luc",
	"beast_tamer": "ngu_thu",
}
const _LINEAGE_RANK_ORDER := {
	"ngoai_mon": 0,
	"": 0,
	"noi_mon": 1,
	"chap_su": 1,
	"chan_truyen": 2,
	"truong_lao": 3,
	"thai_thuong": 3,
	"retired_head": 3,
	"war_marshal": 3,
	"former_officer": 3,
	"tong_chu": 4,
	"founder": 4,
	"last_head": 4,
	"forbidden": 999,
}
const _FOCUS_GROUP_MAP := {
	"hoa": "fire_offense",
	"thuy": "water_ice",
	"bang": "water_ice",
	"moc": "wood_wind",
	"phong": "wood_wind",
	"tho": "earth_weight",
	"kim": "metal_blade",
	"loi": "variant_chaos",
	"quang": "variant_chaos",
	"am": "variant_chaos",
	"hon_don": "variant_chaos",
}
const _COMBAT_MASTERY_STATS := {
	"khi_huyet_pct": true,
	"defense_pct": true,
	"linh_luc_pct": true,
	"health_regen_pct": true,
	"health_regen_inc_pct": true,
	"linh_luc_regen_pct": true,
	"linh_luc_regen_inc_pct": true,
	"attack_pct": true,
	"crit_damage_pct": true,
	"crit_chance_pct": true,
	"art_speed_pct": true,
	"basic_speed_pct": true,
	"art_cost_pct": true,
	"resist_pct": true,
	"resist_pen_pct": true,
	"pierce_pct": true,
	"body_shield_pct": true,
	"ward_efficiency_pct": true,
	"artifact_power_pct": true,
	"artifact_defense_pct": true,
	"artifact_slots": true,
	"leech_health_pct": true,
	"leech_linh_luc_pct": true,
	"stack_grant": true,
	"stack_effect_pct": true,
	"than_thuc_pct": true,
	"soul_res_pct": true,
}

var _gd: GameData
var _tree: DaoDoTree
var _db: WorldDB
## The world's seed, salting each person's trait roll (NPC Traits F4); read from the world's w_meta when unset.
var trait_seed: String = ""
var _items: ItemFactory
var _tmp_power_char: Character = null
var _tmp_power_lc: LinhCan = null
var _native_core: RefCounted = null
var _native_graph: RefCounted = null
var _native_cfg: RefCounted = null
var _native_ready: bool = false
var _tmp_rng: RandomNumberGenerator = null
var _tmp_alloc_stats: Dictionary = {}
var _arch_focus_packed: Dictionary = {}
var _layers_per_realm: int = -1
var _stage_first_lv := PackedInt32Array()
var _points_total_lut := PackedInt32Array()
var _realm_of_lv_lut := PackedInt32Array()
var _ladder_cached: bool = false
var _ladder_ref: Variant = null
var _pcache_ref: Dictionary = {}
var _intake_ctx: Dictionary = {}
## Count of Đạo Đồ allocations terminated early by wall-clock budget or max-pops cap (npc-builds.md Rule 5c, AC-NB-09).
static var alloc_timeout_count: int = 0
## Forces the GDScript reference allocator in [method allocate] (parity oracle and benchmarks).
static var force_gdscript_allocator: bool = false
static var _power_cache_by_db: Dictionary = {}
static var _gd_neg_slots_cache: Dictionary = {}
static var _tree_slot_flags_cache: Dictionary = {}
static var _tree_diag_nodes_cache: Dictionary = {}
static var _combat_halls_by_gd: Dictionary = {}
static var _diag_elig_cache: Dictionary = {}
static var _tech_tpl_cache: Dictionary = {}
static var _alloc_lib_cache: Dictionary = {}
static var _tree_alloc_cache: Dictionary = {}
static var _starter_cfg_cache: Dictionary = {}
static var _alloc_prof_by_db: Dictionary = {}
var _last_alloc_snap: Array = []

const _AF_HEAL: int = 1 << 0
const _AF_CURSE: int = 1 << 1
const _AF_STATUS: int = 1 << 2
const _AF_WARD: int = 1 << 3
const _AF_SUMMON: int = 1 << 4
const _AF_HP_COST: int = 1 << 5
const _AF_EXPOSED: int = 1 << 6
const _AF_BURN: int = 1 << 7
const _AF_WOOD_BUFF: int = 1 << 8
const _AF_WOOD_DEBUFF: int = 1 << 9
const _AF_ICE: int = 1 << 10
const _AF_SWORD: int = 1 << 11
const _AF_TALISMAN: int = 1 << 12
const _AF_SONG: int = 1 << 13
const _AF_SPEAR: int = 1 << 14
const _AF_BOW: int = 1 << 15
const _AF_WATER_BUFF: int = 1 << 16
const _AF_WATER_DEBUFF: int = 1 << 17

const _COEXISTING_STANCE_IDS := {
	"the-pot-is-finished": true,
	"rooted-form": true,
	"haze-field": true,
	"pine-against-the-wind": true,
	"deep-winter-form": true,
	"eighth-month-snow": true,
}

const _CANON_TO_VN_ROOT := {
	"metal": "kim", "kim": "kim",
	"wood": "moc", "moc": "moc",
	"water": "thuy", "thuy": "thuy",
	"fire": "hoa", "hoa": "hoa",
	"earth": "tho", "tho": "tho",
	"thunder": "loi", "loi": "loi", "lightning": "loi",
	"light": "quang", "quang": "quang",
	"ice": "bang", "bang": "bang", "cold": "bang", "frost": "bang",
	"dark": "am", "am": "am", "shadow": "am", "darkness": "am",
	"wind": "phong", "phong": "phong",
	"chaos": "hon_don", "hon_don": "hon_don",
	"blood": "huyet", "huyet": "huyet",
}

const _SHIELD_BLOCKING_KEYSTONES := {
	"Keen Edge": true,
	"Hidden Moon": true,
	"One Sword Only": true,
	"No Ward": true,
}


static func _prune_id_cache(cache: Dictionary, limit: int = 64, clear_if_full: bool = true) -> void:
	var dead: Array = []
	for cid in cache:
		var v: Variant = cache[cid]; var ok: bool = false
		if v is Dictionary and (v as Dictionary).has("_wr"):
			var wr: Variant = (v as Dictionary)["_wr"]
			ok = wr is WeakRef and (wr as WeakRef).get_ref() != null
		elif v is Array and not (v as Array).is_empty() and (v as Array)[-1] is WeakRef:
			ok = ((v as Array)[-1] as WeakRef).get_ref() != null
		else:
			ok = is_instance_id_valid(int(cid))
		if not ok: dead.append(cid)
	for cid in dead: cache.erase(cid)
	if clear_if_full and cache.size() >= limit: cache.clear()


static func _as_arr(v: Variant, fallback: Array = []) -> Array:
	return v as Array if v is Array else fallback


static func _as_dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _arr_len(v: Variant) -> int:
	return (v as Array).size() if v is Array else 0


static func _dict_len(v: Variant) -> int:
	return (v as Dictionary).size() if v is Dictionary else 0


static func _is_living_npc(rec: Dictionary, default_alive: bool = false) -> bool:
	return (
		not rec.is_empty()
		and bool(rec.get("alive", default_alive))
		and not bool(rec.get("is_player", false))
		and not bool(rec.get("is_beast", false))
	)


static func _starter_cfg(gd: GameData) -> Dictionary:
	if gd == null: return {}
	var frozen: bool = gd.is_frozen()
	var gid: int = gd.get_instance_id() if frozen else 0
	var has_reg: bool = gd.registry != null
	var lib_cl: Dictionary = gd.file("combat_library") if (has_reg and gd.registry.has_file("combat_library")) else {}
	var eq_cfg: Dictionary = gd.artifacts_file().equip
	var nb: Dictionary = gd.world_gen().npc_builds
	if frozen:
		var hit: Variant = _starter_cfg_cache.get(gid)
		if hit is Dictionary and (hit as Dictionary).get("_wr") is WeakRef and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), gd) and is_same((hit as Dictionary).get("eq_ref"), eq_cfg) and is_same((hit as Dictionary).get("nb_ref"), nb) and is_same((hit as Dictionary).get("clib_ref"), lib_cl):
			return hit as Dictionary
	var base_slots: Dictionary = eq_cfg.base_slots
	var wg: Dictionary = gd.world_gen()
	var realms_n: int = gd.realms().size()
	var st_max := PackedInt32Array(); st_max.resize(realms_n)
	var ls_arr := PackedFloat64Array(); ls_arr.resize(realms_n)
	for ri in realms_n:
		st_max[ri] = gd.stage_count(ri) - 1; ls_arr[ri] = float(gd.realm(ri).lifespan)
	var arch_bases: Dictionary = {}; var arch_focus: Dictionary = {}
	for ad in _as_arr(wg.get("archetypes")):
		if ad is Dictionary:
			var aid_s: String = str((ad as Dictionary).get("id", ""))
			if aid_s != "":
				arch_bases[aid_s] = (ad as Dictionary).get("artifact_bases", [])
				arch_focus[aid_s] = (ad as Dictionary).get("tree_focus", [])
	var m_use: bool = DaoDoMastery.npc_use(gd)
	var out := {
		"eq_ref": eq_cfg, "nb_ref": nb, "base_slots": base_slots, "slot_roles": eq_cfg.slot_roles, "base_names": base_slots.keys(),
		"extra_by_realm": eq_cfg.extra_slots_by_realm, "people_cfg": wg.people, "arch_bases": arch_bases, "arch_focus": arch_focus,
		"q0": ProgressionEdges.config(gd).npc.get("fate_start_share", []), "has_traits": has_reg and gd.registry.has_file(NpcTraits.FILE),
		"npc_use_diag": has_reg and gd.registry.has_file(Diagrams.FILE) and bool(Diagrams.cfg(gd).get("npc_use", false)),
		"has_diag_file": has_reg and gd.registry.has_file(Diagrams.FILE), "has_realms": has_reg and gd.registry.has_file("cultivation_realms"),
		"mastery_use": m_use, "mastery_curve": DaoDoMastery.npc_budget_by_realm(gd) if m_use else [], "mastery_bcurve": DaoDoMastery.budget_by_realm(gd) if m_use else [],
		"clib_ref": lib_cl, "lib_tech_effects": lib_cl.get("tech_effects", {}),
		"realms_n": realms_n, "st_max": st_max, "ls_arr": ls_arr,
	}
	if frozen:
		out["_wr"] = weakref(gd)
		_prune_id_cache(_starter_cfg_cache)
		_starter_cfg_cache[gid] = out
	return out


static func _realm_extra_slots(gd: GameData, realm_index: int) -> int:
	var by_realm: Array = _starter_cfg(gd)["extra_by_realm"] as Array
	return int(by_realm[clampi(realm_index, 0, by_realm.size() - 1)])


static func _art_slot_limit(c: Character, gd: GameData, sh: StatSheet) -> int:
	var slots_arr: Array = Array(gd.file("combat_library").get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7]))
	var r: int = clampi(c.realm_index, 0, maxi(0, slots_arr.size() - 1))
	return maxi(1, int(slots_arr[r]) + (int(roundf(sh.total("bonus_slots"))) if sh != null else 0))


static func _resolve_control(
	c: Character, gd: GameData, db: WorldDB, sh: StatSheet, hint: Dictionary = {}
) -> Dictionary:
	if not hint.is_empty():
		return hint
	if db == null or c.equipped.is_empty():
		return {}
	if sh != null and sh.has_valid_cached_control(c):
		return sh.cached_control() as Dictionary
	return CombatPower.controlled(c, gd, db, sh)


## Enables per-season invariant caching across a batch of [method create_person] intake births.
func begin_intake_cache() -> void:
	var sc: Dictionary = _starter_cfg(_gd)
	var use_d: bool = bool(sc["npc_use_diag"])
	_intake_ctx = {"sc": sc, "ccfg": _Fast.create_cfg(_gd, sc), "lcfg": _Fast.learn_cfg(_gd), "now_s": Ties.now(_db), "sects": {}, "bp_kind": {}, "m_lean": {}, "eq_meta": {}, "diag_elig": _diag_elig_meta(_gd) if use_d else {}, "tree_diag": _tree_diag_meta(_tree, _gd) if use_d else [], "gd_risks": _gd_slot_risks(_gd), "tree_flags": _tree_slot_flags(_tree)}


## Clears the transient per-season intake cache started by [method begin_intake_cache].
func end_intake_cache() -> void:
	_intake_ctx = {}


func _intake_sect_info(sect_id: String, exempt: bool) -> Dictionary:
	if _db == null or sect_id == "" or exempt: return {}
	if _intake_ctx.is_empty():
		var sr: Dictionary = _db.get_record("sects", sect_id)
		return {"rec": sr, "lineage": _as_dict(sr.get("lineage")), "lib": _scripture_tier_bonus(sect_id)}
	var smap: Dictionary = _intake_ctx["sects"] as Dictionary
	if smap.has(sect_id): return smap[sect_id] as Dictionary
	var sr2: Dictionary = _db.peek_record("sects", sect_id)
	var info := {"rec": sr2, "lineage": _as_dict(sr2.get("lineage")), "lib": _scripture_tier_bonus(sect_id)}
	smap[sect_id] = info
	return info
## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_power_cache_by_db.erase(db_id); _alloc_prof_by_db.erase(db_id)
	for c_d in [_gd_neg_slots_cache, _tree_slot_flags_cache, _tree_diag_nodes_cache, _combat_halls_by_gd, _diag_elig_cache, _tech_tpl_cache, _alloc_lib_cache, _tree_alloc_cache, _starter_cfg_cache]:
		if not (c_d as Dictionary).is_empty(): _prune_id_cache(c_d as Dictionary, 64, false)
	_Fast.prune_all()
	_CanonCache.prune_all()


static func _combat_hall_keys(gd: GameData) -> Array:
	if gd == null:
		return []
	var gid: int = gd.get_instance_id()
	var pb_cfg: Dictionary = ProvinceBuildings.cfg(gd)
	var hit: Variant = _combat_halls_by_gd.get(gid)
	if hit is Dictionary and (hit as Dictionary).get("_wr") is WeakRef and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), gd) and is_same((hit as Dictionary).get("cfg", null), pb_cfg):
		return (hit as Dictionary)["keys"] as Array
	var out: Array = []
	var kinds: Dictionary = pb_cfg.get("kinds", {})
	for k in kinds:
		var kd: Dictionary = kinds[k]
		var touches: bool = false
		for blk in ["member_stats", "seat_stats"]:
			for st in kd.get(blk, {}):
				if _COMBAT_STATS.has(str(st)):
					touches = true
					break
			if touches:
				break
		if touches:
			out.append(str(k))
	_prune_id_cache(_combat_halls_by_gd)
	_combat_halls_by_gd[gid] = {"_wr": weakref(gd), "cfg": pb_cfg, "keys": out}
	return out


static func _db_power_cache(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var db_id: int = db.get_instance_id()
	var sub: Variant = _power_cache_by_db.get(db_id)
	if sub == null:
		_prune_id_cache(_power_cache_by_db, 64, false)
		sub = {}
		_power_cache_by_db[db_id] = sub
	return sub as Dictionary


func _init(gd: GameData, tree: DaoDoTree, db: WorldDB) -> void:
	_gd = gd
	_tree = tree
	_db = db
	_items = ItemFactory.new(gd)
	_pcache_ref = _db_power_cache(db)


## Returns the [GameData] instance bound to this generator.
func game_data() -> GameData:
	return _gd


## Returns the [WorldDB] instance bound to this generator.
func world_db() -> WorldDB:
	return _db


## Returns the [DaoDoTree] instance bound to this generator.
func dao_do_tree() -> DaoDoTree:
	return _tree


## Returns the fallback calling -> craft skill dictionary used when `npc_builds.calling_skills` is absent.
static func default_calling_skills() -> Dictionary:
	return _DEFAULT_CALLING_SKILLS


## Evicts cached power profile entries for [param person_ids] in [param db_id].
static func evict_people_from_power_cache(db_id: int, person_ids: Array) -> void:
	var ap: Variant = _alloc_prof_by_db.get(db_id)
	if ap is Dictionary:
		for pv in person_ids: (ap as Dictionary).erase(str(pv))
	var sub: Variant = _power_cache_by_db.get(db_id)
	if not (sub is Dictionary) or (sub as Dictionary).is_empty():
		return
	var pcache: Dictionary = sub as Dictionary
	for pid_v in person_ids:
		pcache.erase(str(pid_v))


## Removes [param person_id]'s cached power profile entry for [param db].
static func erase_db_power_cache(db: WorldDB, person_id: String) -> void:
	if db == null or person_id == "":
		return
	var sub: Variant = _power_cache_by_db.get(db.get_instance_id())
	if sub is Dictionary:
		(sub as Dictionary).erase(person_id)


## Returns true when [param art] fits base [param slot] according to [param slot_roles].
static func art_fits_base_slot(gd: GameData, slot_roles: Dictionary, art: Dictionary, slot: String) -> bool:
	return _art_fits_base_slot(gd, slot_roles, art, slot)


## Returns cached `{has_neg, has_single}` flags indicating whether any static data source in [param gd]
## contains negative `artifact_slots` or positive `single_artifact` modifiers.
static func gd_slot_risks(gd: GameData) -> Dictionary:
	return _gd_slot_risks(gd)


## Returns cached `[node_count, neg_artifact_slots_node_ids, single_artifact_node_ids]` for [param tree].
static func tree_slot_flags(tree: DaoDoTree) -> Array:
	return _tree_slot_flags(tree)


func _ensure_ladder_lut() -> void:
	if _gd == null:
		return
	var cur_lad: Dictionary = _gd.ladder()
	if _ladder_cached and is_same(_ladder_ref, cur_lad):
		return
	var r_cnt: int = _gd.realms().size()
	_stage_first_lv.resize(r_cnt * 4)
	for ri in r_cnt:
		for st in 4:
			_stage_first_lv[ri * 4 + st] = Ladder.stage_first_level(_gd, ri, st)
	var lv_cap: int = int(cur_lad.level_cap)
	_points_total_lut.resize(lv_cap + 1)
	_realm_of_lv_lut.resize(lv_cap + 1)
	var has_realms: bool = _gd.registry != null and _gd.registry.has_file("cultivation_realms")
	for lv in range(lv_cap + 1):
		_points_total_lut[lv] = Ladder.points_total(_gd, lv)
		_realm_of_lv_lut[lv] = Ladder.realm_of_level(_gd, maxi(1, lv)) if has_realms else 0
	_ladder_ref = cur_lad
	_ladder_cached = true


func _realm_of_level_fast(level: int) -> int:
	if not _ladder_cached:
		_ensure_ladder_lut()
	var idx: int = maxi(1, level)
	return _realm_of_lv_lut[idx] if idx < _realm_of_lv_lut.size() else Ladder.realm_of_level(_gd, idx)


func _stage_first_level_fast(realm_index: int, stage: int) -> int:
	if not _ladder_cached:
		_ensure_ladder_lut()
	var idx: int = realm_index * 4 + clampi(stage, 0, 3)
	return (
		_stage_first_lv[idx]
		if idx >= 0 and idx < _stage_first_lv.size()
		else Ladder.stage_first_level(_gd, realm_index, stage)
	)


func _points_total_fast(level: int) -> int:
	if not _ladder_cached:
		_ensure_ladder_lut()
	return (
		_points_total_lut[level] if level >= 0 and level < _points_total_lut.size() else Ladder.points_total(_gd, level)
	)


static func _art_fits_base_slot(gd: GameData, slot_roles: Dictionary, art: Dictionary, slot: String) -> bool:
	var allowed_v: Variant = slot_roles.get(slot)
	if not (allowed_v is Array):
		return false
	var allowed: Array = allowed_v as Array
	var r_list: Array = (
		art["roles"] as Array if art.has("roles") else gd.artifact_base(str(art.get("base", ""))).get("roles", [])
	)
	for r in r_list:
		if allowed.has(r):
			return true
	return false


static func _assign_base_slots_fast(equipped: Array, equip_slots: Dictionary, gd: GameData, db: WorldDB) -> Dictionary:
	var sc: Dictionary = _starter_cfg(gd)
	var base_slots: Dictionary = sc["base_slots"] as Dictionary
	var slot_roles: Dictionary = sc["slot_roles"] as Dictionary
	var base_names: Array = sc["base_names"] as Array
	var free: Dictionary = {}
	for slot in base_names:
		free[slot] = int(base_slots[slot])
	if equipped.is_empty():
		return {"slot_of": {}, "free": free, "arts": {}, "extra_count": 0, "base_names": base_names, "slot_roles": slot_roles}
	var slot_of: Dictionary = {}
	var arts: Dictionary = {}
	var ids := PackedStringArray()
	ids.resize(equipped.size())
	for i in equipped.size():
		var raw_id: Variant = equipped[i]
		var item_id: String = raw_id if raw_id is String else str(raw_id)
		ids[i] = item_id
		if db != null:
			var art: Dictionary = db.peek_record("items", item_id)
			if not art.is_empty():
				arts[item_id] = art
	for item_id in ids:
		if not arts.has(item_id):
			continue
		var want_v: Variant = equip_slots.get(item_id)
		var want: String = want_v if want_v is String else ("" if want_v == null else str(want_v))
		if want != "" and want != EquipSlots.EXTRA and int(free.get(want, 0)) > 0 and _art_fits_base_slot(gd, slot_roles, arts[item_id], want):
			slot_of[item_id] = want
			free[want] = int(free[want]) - 1
	var extra_count: int = 0
	for item_id in ids:
		if not arts.has(item_id) or slot_of.has(item_id):
			continue
		var placed: String = EquipSlots.EXTRA
		var want_v2: Variant = equip_slots.get(item_id)
		var want2: String = want_v2 if want_v2 is String else ("" if want_v2 == null else str(want_v2))
		if want2 != EquipSlots.EXTRA:
			for slot in base_names:
				if int(free[slot]) > 0 and _art_fits_base_slot(gd, slot_roles, arts[item_id], str(slot)):
					placed = str(slot)
					free[slot] = int(free[slot]) - 1
					break
		slot_of[item_id] = placed
		if placed == EquipSlots.EXTRA:
			extra_count += 1
	return {"slot_of": slot_of, "free": free, "arts": arts, "extra_count": extra_count, "base_names": base_names, "slot_roles": slot_roles}


static func _risk_full(risk: Dictionary) -> bool:
	return bool(risk["has_neg"]) and bool(risk["has_single"])


static func _scan_slot_stat(st: String, val: Variant, risk: Dictionary) -> void:
	if st == "artifact_slots" and float(val if val != null else 0.0) < 0.0:
		risk["has_neg"] = true
	elif st == "single_artifact" and float(val if val != null else 1.0) > 0.0:
		risk["has_single"] = true


static func _scan_slot_dict(d: Dictionary, risk: Dictionary) -> void:
	if float(d.get("artifact_slots", 0.0)) < 0.0:
		risk["has_neg"] = true
	if float(d.get("single_artifact", 0.0)) > 0.0:
		risk["has_single"] = true


static func _scan_slot_rows(rows: Array, risk: Dictionary) -> void:
	for r in rows:
		if r is Dictionary:
			var rd: Dictionary = r as Dictionary
			_scan_slot_stat(str(rd.get("stat", rd.get("key", ""))), rd.get("value", null), risk)
			var sub_v: Variant = rd.get("mods")
			if sub_v is Array:
				_scan_slot_rows(sub_v as Array, risk)
			if _risk_full(risk):
				return


static func _gd_slot_risks(gd: GameData) -> Dictionary:
	if gd == null:
		return {"has_neg": true, "has_single": true}
	var gid: int = gd.get_instance_id()
	var tr_file: Variant = (
		gd.file(NpcTraits.FILE) if (gd.registry != null and gd.registry.has_file(NpcTraits.FILE)) else null
	)
	var ef_file: Variant = (
		gd.file("combat_effects") if (gd.registry != null and gd.registry.has_file("combat_effects")) else null
	)
	var hit: Variant = _gd_neg_slots_cache.get(gid)
	if hit is Dictionary and (hit as Dictionary).get("_wr") is WeakRef and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), gd):
		var hd: Dictionary = hit as Dictionary
		if (
			bool(hd.get("frozen", false))
			or (
				gd.registry != null
				and is_same(hd.get("reg", null), gd.registry)
				and is_same(hd.get("tr_file", null), tr_file)
				and is_same(hd.get("ef_file", null), ef_file)
			)
		):
			return hd["risk"] as Dictionary
	var risk := {"has_neg": false, "has_single": false}
	if tr_file != null:
		var cat: Dictionary = NpcTraits.catalogue(gd)
		if bool(cat.get("has_neg_artifact_slots", false)):
			risk["has_neg"] = true
		var by_id: Dictionary = _as_dict(cat.get("by_id"))
		for tid_k in by_id:
			if not (by_id[tid_k] is Dictionary):
				continue
			var tr: Dictionary = by_id[tid_k] as Dictionary
			_scan_slot_stat(str(tr.get("stat", "")), tr.get("value", null), risk)
			for gk in ["boon", "cost", "rows"]:
				if tr.get(gk) is Array:
					_scan_slot_rows(tr[gk] as Array, risk)
			for tier in _as_arr(tr.get("tiers")):
				if tier is Dictionary and (tier as Dictionary).get("rows") is Array:
					_scan_slot_rows((tier as Dictionary)["rows"] as Array, risk)
			if _risk_full(risk):
				break
	if not _risk_full(risk) and gd.registry != null and gd.registry.has_file("character_edges"):
		for pk in ProgressionEdges.perks(gd):
			if pk is Dictionary and (pk as Dictionary).get("effects") is Array:
				_scan_slot_rows((pk as Dictionary)["effects"] as Array, risk)
			if _risk_full(risk):
				break
	if not _risk_full(risk):
		for t in Array(gd.cong_phap_file().get("templates", [])):
			if t is Dictionary:
				for blk in ["bonuses", "passives"]:
					if (t as Dictionary).get(blk) is Array:
						_scan_slot_rows((t as Dictionary)[blk] as Array, risk)
			if _risk_full(risk):
				break
	if not _risk_full(risk):
		var kinds: Dictionary = ProvinceBuildings.cfg(gd).get("kinds", {})
		for k in kinds:
			var kd: Dictionary = kinds[k]
			for stat_blk in ["member_stats", "seat_stats"]:
				_scan_slot_dict(Dictionary(kd.get(stat_blk, {})), risk)
			if _risk_full(risk):
				break
	if not _risk_full(risk):
		for nt in gd.named_items():
			if nt is Dictionary and (nt as Dictionary).get("modifiers") is Array:
				_scan_slot_rows((nt as Dictionary)["modifiers"] as Array, risk)
			if _risk_full(risk):
				break
	if not _risk_full(risk):
		for s in Array(gd.file("items_sets").get("sets", [])):
			if s is Dictionary:
				for b in Array((s as Dictionary).get("bonuses", [])):
					if b is Dictionary and (b as Dictionary).get("modifiers") is Array:
						_scan_slot_rows((b as Dictionary)["modifiers"] as Array, risk)
			if _risk_full(risk):
				break
	if not _risk_full(risk):
		var effs: Dictionary = gd.file("combat_effects").get("effects", {})
		for ek in effs:
			if not (effs[ek] is Dictionary):
				continue
			var ed: Dictionary = effs[ek] as Dictionary
			if ed.get("not_run"):
				continue
			if ed.get("lines") is Array:
				_scan_slot_rows(ed["lines"] as Array, risk)
			for sf in _as_arr(ed.get("sheet_from")):
				if sf is Dictionary:
					var sfk: String = str((sf as Dictionary).get("key", ""))
					if sfk == "artifact_slots":
						risk["has_neg"] = true
					elif sfk == "single_artifact":
						risk["has_single"] = true
			if _risk_full(risk):
				break
	if not _risk_full(risk):
		for vdef in gd.variant_defs():
			if vdef is Dictionary:
				for vk in ["lines", "modifiers", "bonuses", "effects", "stats"]:
					var vv: Variant = (vdef as Dictionary).get(vk)
					if vv is Array:
						_scan_slot_rows(vv as Array, risk)
					elif vv is Dictionary:
						_scan_slot_dict(vv as Dictionary, risk)
			if _risk_full(risk):
				break
	_prune_id_cache(_gd_neg_slots_cache, 32, false)
	_gd_neg_slots_cache[gid] = {"_wr": weakref(gd), "risk": risk, "frozen": gd.is_frozen(), "reg": gd.registry, "tr_file": tr_file, "ef_file": ef_file}
	return risk


const _DIAG_TOUCH_STATS := {
	"bonus_slots": true,
	"artifact_slots": true,
	"single_artifact": true,
	"no_ward": true,
	"reserve_eff_pct": true,
}
const _DIAG_SENSE_STATS := {
	"than_thuc": true,
	"than_thuc_pct": true,
	"ward_efficiency_pct": true,
}


static func _eff_touches_reserve(eff_name: String, eff_lib: Dictionary) -> bool:
	var short: String = eff_name.split(" (")[0]
	if short == "":
		return false
	var ed: Variant = eff_lib.get(short, null)
	if not (ed is Dictionary) or bool((ed as Dictionary).get("not_run", false)):
		return false
	var edd: Dictionary = ed as Dictionary
	return bool(edd.get("no_ward", false)) or edd.get("reserve", null) != null


static func _node_diag_flags(d: Dictionary, eff_lib: Dictionary) -> int:
	# bit 1 = hard diagram-affecting (slots / reserve_eff_pct / reserve effect / cap 15 or 17);
	# bit 2 = sense / ward / equip-slot (than_thuc / than_thuc_pct / ward_efficiency_pct / cap 2 or 3).
	var flags: int = 0
	var ef_v: Variant = d.get("effect", null)
	if ef_v != null and str(ef_v) != "" and _eff_touches_reserve(str(ef_v), eff_lib):
		flags |= 1
	var efs_v: Variant = d.get("effects", null)
	if efs_v is Array:
		for e in efs_v as Array:
			if _eff_touches_reserve(str(e), eff_lib):
				flags |= 1
				break
	var cap_v: Variant = d.get("capability", d.get("cap", null))
	if cap_v != null:
		var cid: int = int(cap_v)
		if cid == 15 or cid == 17:
			flags |= 1
		elif cid == 2 or cid == 3:
			flags |= 2
	if _DIAG_TOUCH_STATS.has(str(d.get("flag", ""))):
		flags |= 1
	var stat_s: String = str(d.get("stat", ""))
	if _DIAG_TOUCH_STATS.has(stat_s):
		flags |= 1
	elif _DIAG_SENSE_STATS.has(stat_s):
		flags |= 2
	for blk in ["mods", "rows", "stats"]:
		var bv: Variant = d.get(blk)
		if bv is Array:
			for row in bv as Array:
				if row is Dictionary:
					var st_k: String = str((row as Dictionary).get("stat", (row as Dictionary).get("key", "")))
					if _DIAG_TOUCH_STATS.has(st_k):
						flags |= 1
					elif _DIAG_SENSE_STATS.has(st_k):
						flags |= 2
		elif bv is Dictionary:
			for k in bv as Dictionary:
				var ks: String = str(k)
				if _DIAG_TOUCH_STATS.has(ks):
					flags |= 1
				elif _DIAG_SENSE_STATS.has(ks):
					flags |= 2
	return flags


static func _tree_diag_meta(tree: DaoDoTree, gd: GameData) -> Array:
	if tree == null or gd == null:
		return [0, null, {}, {}, {}, null, null, null, {}, {}]
	var tid: int = tree.get_instance_id()
	var n_nodes: int = tree.nodes.size()
	var has_reg: bool = gd.registry != null
	var eff_lib: Dictionary = gd.file("combat_effects").get("effects", {}) if (has_reg and gd.registry.has_file("combat_effects")) else {}
	var lib: Dictionary = gd.file("combat_library") if (has_reg and gd.registry.has_file("combat_library")) else {}
	var lib_arts: Dictionary = lib.get("arts", {})
	var lib_items: Dictionary = lib.get("items", {})
	var lib_bases: Dictionary = lib.get("bases", {})
	var hit: Variant = _tree_diag_nodes_cache.get(tid)
	if (
		hit is Array
		and (hit as Array).size() >= 12
		and (hit as Array)[10] is WeakRef
		and is_same(((hit as Array)[10] as WeakRef).get_ref(), gd)
		and (hit as Array)[11] is WeakRef
		and is_same(((hit as Array)[11] as WeakRef).get_ref(), tree)
		and int((hit as Array)[0]) == n_nodes
		and is_same((hit as Array)[1], eff_lib)
		and is_same((hit as Array)[5], lib_arts)
		and is_same((hit as Array)[6], lib_items)
		and is_same((hit as Array)[7], lib_bases)
	):
		return hit as Array
	var hard_nids: Dictionary = {}
	var sense_nids: Dictionary = {}
	for raw_nid in tree.nodes:
		var nd: Variant = tree.nodes[raw_nid]
		if nd is Dictionary:
			var f: int = _node_diag_flags(nd as Dictionary, eff_lib)
			if (f & 1) != 0:
				hard_nids[int(raw_nid)] = true
			if (f & 2) != 0:
				sense_nids[int(raw_nid)] = true
	# Collect Vietnamese element keys referenced by any combat art's requires.{root_has, root_lacks}.
	var req_elems: Dictionary = {}
	if not lib_arts.is_empty() and has_reg and gd.registry.has_file("combat_engine"):
		var to_engine: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {}).get("scope_element", {})
		var rev_el: Dictionary = {}
		for vi_el in to_engine:
			rev_el[str(to_engine[vi_el])] = str(vi_el)
		for aid in lib_arts:
			var req_v: Variant = (lib_arts[aid] as Dictionary).get("requires", null)
			if req_v is Dictionary and not (req_v as Dictionary).is_empty():
				var rd: Dictionary = req_v as Dictionary
				for rk in ["root_has", "root_lacks"]:
					var rv: Variant = rd.get(rk, null)
					if rv is String and rev_el.has(rv):
						req_elems[rev_el[rv]] = true
					elif rv is Array:
						for el in rv as Array:
							if rev_el.has(str(el)):
								req_elems[rev_el[str(el)]] = true
	var named_ward: Dictionary = {}
	for nk in lib_items:
		var it_v: Variant = lib_items[nk]
		if it_v is Dictionary:
			var ws: Variant = (it_v as Dictionary).get("wards", null)
			if ws is Array:
				for w in ws as Array:
					if w is Dictionary and (w as Dictionary).get("fields") is Dictionary:
						if str(((w as Dictionary).fields as Dictionary).get("model", "")) == "reserved":
							named_ward[str(nk)] = true
							break
	var base_ward: Dictionary = {}
	for bk in lib_bases:
		var b_v: Variant = lib_bases[bk]
		if b_v is Dictionary:
			var bd: Dictionary = b_v as Dictionary
			var cw: Variant = bd.get("common_ward", null)
			if cw is Dictionary and (cw as Dictionary).get("fields") is Dictionary:
				if str(((cw as Dictionary).fields as Dictionary).get("model", "")) == "reserved":
					var roles: Array = _as_arr(bd.get("roles"))
					if not roles.is_empty() and str(roles[0]) in ["body_gear", "ward_gear"]:
						base_ward[str(bk)] = true
	var res := [n_nodes, eff_lib, hard_nids, sense_nids, req_elems, lib_arts, lib_items, lib_bases, named_ward, base_ward, weakref(gd), weakref(tree)]
	_prune_id_cache(_tree_diag_nodes_cache)
	_tree_diag_nodes_cache[tid] = res
	return res


static func _has_reserved_ward_rec(
	rec: Dictionary, db: WorldDB, named_ward: Dictionary, base_ward: Dictionary
) -> bool:
	if db == null or (named_ward.is_empty() and base_ward.is_empty()):
		return false
	var eq_v: Variant = rec.get("equipped")
	if not (eq_v is Array):
		return false
	var check_base: bool = not base_ward.is_empty()
	for raw_iid in eq_v as Array:
		var it: Dictionary = db.get_record("items", str(raw_iid))
		if it.is_empty():
			continue
		var named_v: Variant = it.get("named", null)
		if named_v != null and str(named_v) != "":
			if named_ward.has(str(named_v)):
				return true
			continue
		if check_base and base_ward.has(str(it.get("base", ""))):
			return true
	return false


static func _tree_slot_flags(tree: DaoDoTree) -> Array:
	if tree == null:
		return [0, {}, {}]
	var tid: int = tree.get_instance_id()
	var n_nodes: int = tree.nodes.size()
	var hit: Variant = _tree_slot_flags_cache.get(tid)
	if hit is Array and (hit as Array).size() >= 4 and (hit as Array)[3] is WeakRef and is_same(((hit as Array)[3] as WeakRef).get_ref(), tree) and int((hit as Array)[0]) == n_nodes:
		return hit as Array
	var neg_set := {}
	var single_set := {}
	for raw_nid in tree.nodes:
		var nd: Variant = tree.nodes[raw_nid]
		if not (nd is Dictionary):
			continue
		var d: Dictionary = nd as Dictionary
		var nid: int = int(raw_nid)
		var r := {"has_neg": false, "has_single": false}
		for blk in ["mods", "rows", "stats"]:
			var bv: Variant = d.get(blk)
			if bv is Array:
				_scan_slot_rows(bv as Array, r)
			elif bv is Dictionary:
				_scan_slot_dict(bv as Dictionary, r)
		var stat_s: String = str(d.get("stat", ""))
		if stat_s == "single_artifact" or str(d.get("flag", "")) == "single_artifact":
			r["has_single"] = true
		elif stat_s == "artifact_slots" and float(d.get("value", 0.0)) < 0.0:
			r["has_neg"] = true
		if bool(r["has_neg"]):
			neg_set[nid] = true
		if bool(r["has_single"]):
			single_set[nid] = true
	var res := [n_nodes, neg_set, single_set, weakref(tree)]
	_prune_id_cache(_tree_slot_flags_cache)
	_tree_slot_flags_cache[tid] = res
	return res


static func _slot_risk_check(gd: GameData, tree: DaoDoTree, rec_or_c: Variant, arts: Dictionary) -> Dictionary:
	var base_risk: Dictionary = _gd_slot_risks(gd)
	var risk := {"has_neg": bool(base_risk["has_neg"]), "has_single": bool(base_risk["has_single"])}
	if _risk_full(risk):
		return risk
	var tree_nodes: Array = []
	var row_lists: Array = []
	var techniques: Dictionary = {}
	var has_dyn: bool = false
	if rec_or_c is Character:
		var c: Character = rec_or_c as Character
		tree_nodes = c.tree_nodes
		row_lists = [c.tie_rows, c.tribulation_buffs, c.quest_boons, c.interaction_buffs]
		techniques = c.techniques
		has_dyn = not c.formations.is_empty() or not c.way_nodes_open.is_empty()
	elif rec_or_c is Dictionary:
		var d: Dictionary = rec_or_c as Dictionary
		tree_nodes = _as_arr(d.get("tree_nodes"))
		row_lists = [
			_as_arr(d.get("tie_rows")),
			_as_arr(d.get("tribulation_buffs")),
			_as_arr(d.get("quest_boons")),
			_as_arr(d.get("interaction_buffs", d.get("season_buffs"))),
		]
		techniques = _as_dict(d.get("techniques"))
		var fm_v: Variant = d.get("formations")
		var has_fm: bool = (
			(not (fm_v as Array).is_empty())
			if fm_v is Array
			else (not (fm_v as Dictionary).is_empty() if fm_v is Dictionary else false)
		)
		has_dyn = has_fm or not _as_dict(d.get("way_nodes_open")).is_empty()
	if has_dyn:
		return {"has_neg": true, "has_single": true}
	if not tree_nodes.is_empty():
		var tf: Array = _tree_slot_flags(tree if tree != null else DaoDoTree.load_map(gd))
		var neg_set: Dictionary = tf[1] as Dictionary
		var single_set: Dictionary = tf[2] as Dictionary
		if not neg_set.is_empty() or not single_set.is_empty():
			for raw_n in tree_nodes:
				var nid: int = int(raw_n)
				if neg_set.has(nid):
					risk["has_neg"] = true
				if single_set.has(nid):
					risk["has_single"] = true
				if _risk_full(risk):
					return risk
	for tk in techniques:
		var dd: Dictionary = _as_dict(_as_dict(techniques[tk]).get("def"))
		for blk in ["bonuses", "passives"]:
			if dd.get(blk) is Array:
				_scan_slot_rows(dd[blk] as Array, risk)
		if _risk_full(risk):
			return risk
	for rl in row_lists:
		if not (rl as Array).is_empty():
			_scan_slot_rows(rl as Array, risk)
			if _risk_full(risk):
				return risk
	for iid in arts:
		var art: Dictionary = arts[iid] as Dictionary
		for blk in ["modifiers", "affixes"]:
			if art.get(blk) is Array:
				_scan_slot_rows(art[blk] as Array, risk)
		if _risk_full(risk):
			break
	return risk


## The key of person [param pid]'s trait roll: the world's seed and the id.
func trait_key(pid: String) -> String:
	if trait_seed == "" and _db != null:
		trait_seed = str(_db.get_record("world", "w_meta").get("seed", ""))
	return pid if trait_seed == "" else "%s:%s" % [trait_seed, pid]


## Expected years for an NPC to climb from stage 0 to peak stage (`stage_count(r) - 1`) in realm [param realm_index],
## derived from `world_generation.json:tick.npc_cultivation_seasons_per_stage` and `seasons_per_year`.
static func realm_climb_years(gd: GameData, realm_index: int) -> float:
	var st_max: int = maxi(0, gd.stage_count(realm_index) - 1)
	if st_max <= 0:
		return 0.0
	var spy: float = maxf(1.0, float(gd.cultivation_rules().get("seasons_per_year", 4)))
	var raw_ns: Variant = gd.world_gen().get("tick", {}).get("npc_cultivation_seasons_per_stage", 14.0)
	var ns: float = (
		maxf(1.0, float((raw_ns as Array)[clampi(realm_index, 0, (raw_ns as Array).size() - 1)]))
		if (raw_ns is Array and not (raw_ns as Array).is_empty())
		else maxf(1.0, float(raw_ns))
	)
	return float(st_max) * ns / spy


func _roll_npc_traits(
	pid: String,
	arch_id: String,
	realm_index: int,
	linh_can: Variant,
	has_sect: bool,
	master_id: String,
	bp_id: String,
	thien_phu: Dictionary,
	parents: Array,
	family_kind_opt: Variant = null
) -> Dictionary:
	var lean: Array = []
	var in_ctx: bool = not _intake_ctx.is_empty()
	if master_id != "":
		if in_ctx and (_intake_ctx["m_lean"] as Dictionary).has(master_id): lean = (_intake_ctx["m_lean"] as Dictionary)[master_id] as Array
		else:
			lean = _db.peek_record("people", master_id).get("npc_traits", {}).get("personality", [])
			if in_ctx: (_intake_ctx["m_lean"] as Dictionary)[master_id] = lean
	var bp_kind: String = ""
	if bp_id != "":
		if in_ctx and (_intake_ctx["bp_kind"] as Dictionary).has(bp_id): bp_kind = (_intake_ctx["bp_kind"] as Dictionary)[bp_id] as String
		else:
			bp_kind = str(_db.peek_record("places", bp_id).get("kind", ""))
			if in_ctx: (_intake_ctx["bp_kind"] as Dictionary)[bp_id] = bp_kind
	var roll_opts := {"realm_index": realm_index, "linh_can": linh_can, "birthplace_kind": bp_kind, "parents": parents, "now": int(_intake_ctx["now_s"]) if in_ctx else Ties.now(_db)}
	if family_kind_opt != null:
		roll_opts["family_kind"] = str(family_kind_opt)
	return NpcTraits.roll(_gd, trait_key(pid), arch_id, has_sect, lean, thien_phu, roll_opts)


## Creates and registers a person. Options (all optional):
## realm_index, stage, archetype, sect_id, sect_rank, location_id, birthplace,
## linh_can (LinhCan or Dictionary), land (province land dict for LinhCan.roll),
## name, gender, is_beast, age, created_by, id, master_id. Returns the person id.
func create_person(rng: RandomNumberGenerator, opts: Dictionary = {}) -> String:
	var in_ctx: bool = not _intake_ctx.is_empty()
	var sc: Dictionary = _intake_ctx["sc"] as Dictionary if in_ctx else _starter_cfg(_gd)
	var ccfg: Dictionary = _intake_ctx["ccfg"] as Dictionary if in_ctx else _Fast.create_cfg(_gd, sc)
	var c := Character.new()
	c.is_beast = bool(opts.get("is_beast", false))
	c.realm_index = clampi(int(opts.get("realm_index", roll_realm(rng))), 0, int(sc["realms_n"]) - 1)
	var st_max: int = (sc["st_max"] as PackedInt32Array)[c.realm_index]
	var lifespan: float = (sc["ls_arr"] as PackedFloat64Array)[c.realm_index]
	var min_age: float = (ccfg["age_min_by_realm"] as PackedFloat64Array)[c.realm_index]
	var max_age: float = maxf(min_age + 1.0, lifespan * float(ccfg["age_max_lifespan_frac"]))
	var age_span: float = maxf(1.0, max_age - min_age)
	var t_stage: float = (ccfg["climb_years"] as PackedFloat64Array)[c.realm_index]
	var eq_stage_rolled: bool = false
	if opts.has("stage"):
		c.stage = clampi(int(opts["stage"]), 0, st_max)
	elif not c.is_beast and st_max > 0:
		c.stage = rng.randi_range(0, st_max - 1) if rng.randf() < clampf(t_stage / age_span, 0.0, 0.9) else st_max
		eq_stage_rolled = true
	else:
		c.stage = clampi(rng.randi_range(0, st_max), 0, st_max)
	c.level = _stage_first_level_fast(c.realm_index, c.stage)
	c.level_peak = c.level
	c.tu_vi = 0.0
	var arch_id: String = str(opts.get("archetype", ""))
	if arch_id == "" or _gd.archetype(arch_id).is_empty():
		arch_id = str(RngUtils.weighted_pick(rng, ccfg["archetypes"] as Array).id)
	c.archetype = "yeu_thu" if c.is_beast else arch_id
	c.gender = str(opts.get("gender", "female" if rng.randf() < float(ccfg["female_chance"]) else "male"))
	c.name = str(opts.get("name", beast_name(rng) if c.is_beast else _Fast.person_name_fast(_gd, rng, c.gender)))
	if opts.has("thien_phu") and opts["thien_phu"] is Dictionary and not (opts["thien_phu"] as Dictionary).is_empty():
		c.thien_phu = {}
		for tk in opts["thien_phu"] as Dictionary:
			c.thien_phu[str(tk)] = int((opts["thien_phu"] as Dictionary)[tk])
	else:
		c.thien_phu = CharacterFactory.roll_thien_phu(_gd, rng)
	var raw_lc: Variant = opts.get("linh_can", null)
	if raw_lc is LinhCan:
		if bool(opts.get("take_linh_can", false)):
			c.linh_can = raw_lc as LinhCan
		else:
			var src_lc: LinhCan = raw_lc as LinhCan
			var cloned := LinhCan.new()
			cloned.elements = src_lc.elements.duplicate()
			cloned.variants = src_lc.variants.duplicate()
			cloned.road = src_lc.road.duplicate()
			cloned.rolled = src_lc.rolled.duplicate()
			cloned.declined = src_lc.declined.duplicate()
			c.linh_can = cloned
	elif raw_lc is Dictionary:
		c.linh_can = LinhCan.from_dict(raw_lc)
	else:
		c.linh_can = LinhCan.roll(_gd, rng, opts.get("land", {}))
	if not c.is_beast:
		arch_id = _fit_archetype(rng, arch_id, c.linh_can, ccfg)
		c.archetype = arch_id
	if opts.has("age"):
		c.age = float(opts["age"])
	elif eq_stage_rolled:
		var climb_cap: float = minf(t_stage, age_span * 0.9)
		if c.stage < st_max:
			var step_y: float = climb_cap / float(st_max)
			var a_lo: float = min_age + float(c.stage) * step_y
			c.age = rng.randf_range(a_lo, maxf(a_lo, min_age + float(c.stage + 1) * step_y))
		else:
			c.age = rng.randf_range(min_age + climb_cap, max_age)
	else:
		c.age = rng.randf_range(min_age, max_age)
	c.sect_id = str(opts.get("sect_id", ""))
	c.sect_rank = str(opts.get("sect_rank", ""))
	c.location_id = str(opts.get("location_id", ""))
	if not c.is_beast:
		_Fast.assign_npc_edges_fast(c, _gd, rng)
	c.id = str(opts.get("id", ""))
	c.master_id = str(opts.get("master_id", ""))
	var birthplace: String = str(opts.get("birthplace", ""))
	var created_by: String = str(opts.get("created_by", "worldgen"))
	var q0: Array = sc["q0"] as Array
	var is_mature_cast: bool = created_by == "cast" and c.age > min_age + t_stage
	if not c.is_beast and (c.stage == st_max or is_mature_cast) and c.realm_index < int(sc["realms_n"]) - 1:
		var af: Variant = ProgressionEdges.authored_fate(opts, c.realm_index) if opts.has("fates") else null
		if af != null:
			c.bt_fate = {"realm": c.realm_index, "ok": bool(af), "authored": true}
		elif c.realm_index < q0.size():
			c.bt_fate = {"realm": c.realm_index, "ok": rng.randf() < float(q0[c.realm_index])}
	var pid: String = c.id if c.id != "" else _db.reserve_id("people")
	c.id = pid
	var defer_tp: bool = bool(opts.get("defer_traits_and_power", false))
	var skip_power: bool = defer_tp or bool(opts.get("skip_power", false))
	if not defer_tp and not c.is_beast and bool(sc["has_traits"]):
		c.npc_traits = _roll_npc_traits(
			pid,
			str(arch_id),
			c.realm_index,
			c.linh_can,
			c.sect_id != "",
			c.master_id,
			birthplace,
			c.thien_phu,
			Array(opts.get("parent_traits", [])),
			opts.family_kind if opts.has("family_kind") else null,
		)
	var exception: String = str(opts.get("exception", ""))
	var post_sheet: StatSheet = null
	if not c.is_beast:
		_learn_techniques(c, rng, arch_id, exception)
		if not c.is_player:
			if opts.has("ways_unlocked"):
				c.ways_unlocked = Character.normalize_ways_unlocked(opts["ways_unlocked"])
			elif c.realm_index >= 2 and bool(opts.get("roll_dao_way", true)):
				var way_seed: String = (
					"cast" if created_by == "cast" else _resolve_grow_seed(str(opts.get("game_seed", "")))
				)
				DaoWay.npc_roll_way(c, _gd, _db, way_seed)
		_allocate_tree(c, rng, arch_id, float(opts.get("tree_alloc_budget_ms", NAN)), exception, sc)
		var pre_sheet: StatSheet = _equip_build(c, rng, arch_id, sc)
		_train_skills(c, rng, arch_id)
		if c.realm_index >= 2:
			attune_npc_natal(c, _gd, _db, _tree, int(_intake_ctx["now_s"]) if in_ctx else Ties.now(_db), false, pre_sheet)
		var npc_use_diag: bool = bool(sc["npc_use_diag"])
		var d_elig: Dictionary = _intake_ctx["diag_elig"] as Dictionary if (in_ctx and npc_use_diag) else (_diag_elig_meta(_gd) if npc_use_diag else {})
		if npc_use_diag and _Fast.has_basic_diag_elig_fast(c, _gd, _db, d_elig):
			var fast_d: Dictionary = _Fast.select_npc_diagram_or_sheet_fast(
				c, _gd, _db, _tree, d_elig,
				_intake_ctx["tree_diag"] as Array if in_ctx else _tree_diag_meta(_tree, _gd), sc,
				_intake_ctx["gd_risks"] as Dictionary if in_ctx else _gd_slot_risks(_gd),
				_intake_ctx["tree_flags"] as Array if in_ctx else _tree_slot_flags(_tree)
			) if (skip_power and c.realm_index == 0) else {}
			if bool(fast_d.get("handled", false)):
				var fd: Dictionary = fast_d["diagram"] as Dictionary
				if not fd.is_empty(): c.diagram = fd
			else:
				post_sheet = pre_sheet.clone_and_apply_items(c, _gd, _db) if pre_sheet != null else StatSheet.build_combat(c, _gd, _db, _tree)
				c.diagram = select_npc_diagram(c, _gd, _db, post_sheet, _tree)
		else:
			if not skip_power and pre_sheet != null:
				post_sheet = pre_sheet.clone_and_apply_items(c, _gd, _db)
		if is_talisman_pouch_eligible(c):
			populate_talisman_pouch(c, _gd, _db, _items, _resolve_grow_seed(str(opts.get("game_seed", ""))), false)
	var fresh: Dictionary = _Fast.newborn_to_dict(c) if (not c.is_player and not c.is_beast and c.realm_index == 0 and c.ways_unlocked.is_empty() and c.dao_do_masteries.is_empty() and c.natal_item_id == "" and c.natal_seasons == 0) else c.to_dict()
	fresh["created_by"] = created_by
	if birthplace != "":
		fresh["birthplace"] = birthplace
	if exception != "":
		fresh["exception"] = exception
	if opts.has("fates") and opts.fates != null:
		fresh["fates"] = opts.fates.duplicate(true) if (opts.fates is Dictionary or opts.fates is Array) else opts.fates
	fresh["power"] = 0.0 if skip_power else _power_and_cache(c, fresh, post_sheet)
	_db.add("people", fresh)
	if c.master_id != "":
		Ties.set_master(_gd, _db, pid, c.master_id, Ties.now(_db))
	return pid


## Finalizes traits and combat power once for a seasonal newcomer created with `defer_traits_and_power: true`.
func finalize_newcomer(rec: Dictionary, master_id: String = "") -> void:
	var pid: String = str(rec.id)
	if not bool(rec.get("is_beast", false)) and _gd.registry.has_file(NpcTraits.FILE) and not rec.has("cast_key"):
		var parents: Array = []
		var par_id: String = str(rec.get("parent_id", ""))
		if par_id != "":
			var par: Dictionary = _db.peek_record("people", par_id)
			if not par.is_empty():
				parents.append(par.get("npc_traits", {}))
		rec["npc_traits"] = _roll_npc_traits(
			pid,
			str(rec.get("archetype", "")),
			int(rec.get("realm_index", 0)),
			rec.get("linh_can", {}),
			str(rec.get("sect_id", "")) != "",
			master_id,
			str(rec.get("birthplace", "")),
			rec.get("thien_phu", {}),
			parents,
		)
		ensure_npc_talisman_pouch(pid, "")
	refresh_power(pid)


func _combat_hall_sum(sid: String) -> int:
	var ch_keys: Array = _combat_hall_keys(_gd)
	if ch_keys.is_empty() or sid == "" or _db == null:
		return 0
	var halls: Dictionary = _as_dict(_db.get_record("sects", sid).get("halls"))
	if halls.is_empty():
		return 0
	var hsum: int = 0
	for k in ch_keys:
		hsum += int(halls.get(k, 0))
	return hsum


static func _rec_combat_ties(rec: Dictionary) -> int:
	var tr_v: Variant = rec.get("tie_rows")
	if not (tr_v is Array) or (tr_v as Array).is_empty():
		return 0
	var n: int = 0
	for r in tr_v as Array:
		if _COMBAT_STATS.has(str((r as Dictionary).get("stat", ""))):
			n += 1
	return n


static func _rec_trait_fp(rec: Dictionary) -> Array:
	var nt_v: Variant = rec.get("npc_traits")
	if not (nt_v is Dictionary):
		return [0, 0, ""]
	var nt: Dictionary = nt_v as Dictionary
	var hv: Variant = nt.get("health")
	var hn: int = (hv as Array).size() if hv is Array else (1 if (hv is String and str(hv) != "") else 0)
	var pv: Variant = nt.get("personality")
	var p0: String = str((pv as Array)[0]) if (pv is Array and not (pv as Array).is_empty()) else ""
	return [_arr_len(nt.get("gained")), hn, p0]


func _power_fp_matches(cd: Dictionary, rec: Dictionary) -> bool:
	var sid: String = str(rec.get("sect_id", ""))
	if (
		int(cd.ri) != int(rec.get("realm_index", 0))
		or str(cd.sid) != sid
		or str(cd.loc) != str(rec.get("location_id", ""))
	):
		return false
	var eq_v: Variant = rec.get("equipped")
	var eq_n: int = _arr_len(eq_v)
	if int(cd.eq_n) != eq_n or (eq_n > 0 and str(cd.eq0) != str((eq_v as Array)[0])):
		return false
	if int(cd.tn_n) != _arr_len(rec.get("tree_nodes")) or int(cd.tr_n) != _rec_combat_ties(rec):
		return false
	var tfp: Array = _rec_trait_fp(rec)
	if int(cd.gn) != int(tfp[0]) or int(cd.hn) != int(tfp[1]) or str(cd.p0) != str(tfp[2]):
		return false
	if (
		int(cd.cap_n) != _arr_len(rec.get("capabilities"))
		or int(cd.tech_n) != _dict_len(rec.get("techniques"))
		or int(cd.tb_n) != _arr_len(rec.get("tribulation_buffs"))
		or int(cd.qb_n) != _arr_len(rec.get("quest_boons"))
		or int(cd.ib_n) != _arr_len(rec.get("interaction_buffs"))
		or int(cd.get("bs_n", 0)) != _arr_len(rec.get("beasts"))
		or int(cd.get("ic_n", 0)) != _arr_len(rec.get("insect_colonies"))
		or int(cd.get("wu_n", 0)) != _arr_len(rec.get("ways_unlocked"))
		or str(cd.get("nat_id", "")) != str(rec.get("natal_item_id", ""))
		or bool(cd.get("nat_p", false)) != bool(rec.get("natal_paused", false))
	):
		return false
	var dm_v: Variant = rec.get("dao_do_masteries")
	var dm_n: int = _dict_len(dm_v)
	if (
		int(cd.get("dm_n", 0)) != dm_n
		or (dm_n > 0 and str(cd.get("dm_k", "")) != JSON.stringify(dm_v as Dictionary, "", true))
	):
		return false
	return _combat_hall_keys(_gd).is_empty() or int(cd.hsum) == _combat_hall_sum(sid)


func _make_power_entry(rec: Dictionary, prof: Dictionary, cap_mult: float) -> Dictionary:
	var sid: String = str(rec.get("sect_id", ""))
	var eq_v: Variant = rec.get("equipped")
	var eq_n: int = _arr_len(eq_v)
	var tfp: Array = _rec_trait_fp(rec)
	var dm_v: Variant = rec.get("dao_do_masteries")
	var dm_n: int = _dict_len(dm_v)
	return {
		"ri": int(rec.get("realm_index", 0)),
		"sid": sid,
		"loc": str(rec.get("location_id", "")),
		"hsum": _combat_hall_sum(sid),
		"eq_n": eq_n,
		"eq0": str((eq_v as Array)[0]) if eq_n > 0 else "",
		"tn_n": _arr_len(rec.get("tree_nodes")),
		"tr_n": _rec_combat_ties(rec),
		"gn": int(tfp[0]),
		"hn": int(tfp[1]),
		"p0": str(tfp[2]),
		"cap_n": _arr_len(rec.get("capabilities")),
		"tech_n": _dict_len(rec.get("techniques")),
		"tb_n": _arr_len(rec.get("tribulation_buffs")),
		"qb_n": _arr_len(rec.get("quest_boons")),
		"ib_n": _arr_len(rec.get("interaction_buffs")),
		"bs_n": _arr_len(rec.get("beasts")),
		"ic_n": _arr_len(rec.get("insect_colonies")),
		"nat_id": str(rec.get("natal_item_id", "")),
		"nat_p": bool(rec.get("natal_paused", false)),
		"wu_n": _arr_len(rec.get("ways_unlocked")),
		"dm_n": dm_n,
		"dm_k": JSON.stringify(dm_v as Dictionary, "", true) if dm_n > 0 else "",
		"prof": prof,
		"cap_mult": cap_mult,
	}


func _npc_power_mult(c: Character) -> float:
	if c.is_player:
		return 1.0
	var mult: float = 1.0
	for id in c.capabilities:
		var fx: Dictionary = _gd.capability(int(id)).get("npc_effect", {})
		if str(fx.get("type", "")) == "chien_luc_mult":
			mult *= float(fx.value)
	return mult * DaoWay.npc_power_mult(c, _gd)


## Computes [param c]'s combat power, updates the per-WorldDB power profile cache for [param rec], and returns total power.
func power_and_cache(c: Character, rec: Dictionary, sheet_hint: StatSheet = null) -> float:
	return _power_and_cache(c, rec, sheet_hint)


func _power_and_cache(c: Character, rec: Dictionary, sheet_hint: StatSheet = null) -> float:
	var sheet: StatSheet = (
		sheet_hint
		if (sheet_hint != null and (c.equipped.is_empty() or sheet_hint.has_valid_cached_control(c)))
		else StatSheet.build_numeric(c, _gd, _db, _tree)
	)
	var res: Dictionary = CombatPower.compute_total_with_profile(c, _gd, _db, sheet)
	var cap_mult: float = _npc_power_mult(c)
	var prof: Dictionary = res.profile
	if not prof.is_empty() and c.id != "" and _db != null:
		_db_power_cache(_db)[c.id] = _make_power_entry(rec, prof, cap_mult)
	return float(res.total) * cap_mult


func _shallow_character_for_power(rec: Dictionary) -> Character:
	if _tmp_power_char == null:
		_tmp_power_char = Character.new()
		_tmp_power_lc = LinhCan.new()
		_tmp_power_char.linh_can = _tmp_power_lc
	var c: Character = _tmp_power_char
	var lc: LinhCan = _tmp_power_lc
	c.id = str(rec.get("id", ""))
	c.is_player = bool(rec.get("is_player", false))
	c.is_beast = bool(rec.get("is_beast", false))
	c.alive = bool(rec.get("alive", true))
	c.realm_index = int(rec.get("realm_index", 0))
	c.stage = int(rec.get("stage", 0))
	c.level = int(rec.get("level", 1))
	c.vitality = float(rec.get("vitality", 1.0))
	c.tam_ma = clampf(float(rec.get("tam_ma", 0.0)), 0.0, 100.0)
	c.has_edge = bool(rec.get("has_edge", false))
	c.sect_id = str(rec.get("sect_id", ""))
	c.sect_rank = str(rec.get("sect_rank", ""))
	c.location_id = str(rec.get("location_id", ""))
	c.home_id = str(rec.get("home_id", ""))
	c.sealing_exhaustion_seasons = maxi(0, int(rec.get("sealing_exhaustion_seasons", 0)))
	c.main_tech = str(rec.get("main_tech", ""))
	c.second_tech = str(rec.get("second_tech", ""))
	if rec.has("natal_item_id") or rec.has("natal_seasons") or rec.has("natal_paused"):
		c.natal_item_id = str(rec.get("natal_item_id", ""))
		c.natal_seasons = maxi(0, int(rec.get("natal_seasons", 0)))
		c.natal_paused = bool(rec.get("natal_paused", false))
	elif str(rec.get("nurtured_id", "")) != "":
		c.natal_item_id = str(rec.get("nurtured_id", ""))
		c.natal_seasons = maxi(0, int(rec.get("nurture_years", 0)) * 4)
		c.natal_paused = false
	else:
		c.natal_item_id = ""
		c.natal_seasons = 0
		c.natal_paused = false
	c.natal_base_seasons = maxi(0, int(rec.get("natal_base_seasons", 0)))
	c.natal_anchor_season = int(rec.get("natal_anchor_season", -1))
	c.thien_phu = _as_dict(rec.get("thien_phu"))
	var lcd: Dictionary = _as_dict(rec.get("linh_can"))
	lc.elements = _as_dict(lcd.get("elements"))
	lc.variants = _as_dict(lcd.get("variants"))
	lc.road = _as_dict(lcd.get("road"))
	c.tree_nodes = _as_arr(rec.get("tree_nodes"))
	c.side_tree_ranks = _as_dict(rec.get("side_tree_ranks"))
	c.dao_do_masteries = _as_dict(rec.get("dao_do_masteries"))
	c.ways_unlocked = _as_arr(rec.get("ways_unlocked"))
	c.way_nodes_open = _as_dict(rec.get("way_nodes_open"))
	c.canonical_dao = str(rec.get("canonical_dao", ""))
	c.dao_facet = str(rec.get("dao_facet", ""))
	c.scripted_dao = _as_dict(rec.get("scripted_dao"))
	c.capabilities = _as_arr(rec.get("capabilities"))
	c.perks = _as_arr(rec.get("perks"))
	c.formations = _as_dict(rec.get("formations"))
	c.npc_traits = _as_dict(rec.get("npc_traits"))
	c.tribulation_buffs = _as_arr(rec.get("tribulation_buffs"))
	c.techniques = _as_dict(rec.get("techniques"))
	c.aux_tech = _as_arr(rec.get("aux_tech"), ["", ""])
	c.tie_rows = _as_arr(rec.get("tie_rows"))
	c.quest_boons = _as_arr(rec.get("quest_boons"))
	c.interaction_buffs = _as_arr(rec.get("interaction_buffs", rec.get("season_buffs")))
	c.equipped = _as_arr(rec.get("equipped"))
	c.equip_slots = _as_dict(rec.get("equip_slots"))
	c.beasts = _as_arr(rec.get("beasts"))
	c.insect_colonies = _as_arr(rec.get("insect_colonies"))
	c.skills = _as_dict(rec.get("skills"))
	return c


func _clear_power_char() -> void:
	if _tmp_power_char == null:
		return
	var c: Character = _tmp_power_char
	var lc: LinhCan = _tmp_power_lc
	c.thien_phu = {}
	lc.elements = {}
	lc.variants = {}
	lc.road = {}
	c.tree_nodes = []
	c.side_tree_ranks = {}
	c.dao_do_masteries = {}
	c.ways_unlocked = []
	c.way_nodes_open = {}
	c.canonical_dao = ""
	c.dao_facet = ""
	c.scripted_dao = {}
	c.capabilities = []
	c.perks = []
	c.formations = {}
	c.npc_traits = {}
	c.tribulation_buffs = []
	c.techniques = {}
	c.aux_tech = []
	c.tie_rows = []
	c.quest_boons = []
	c.interaction_buffs = []
	c.equipped = []
	c.equip_slots = {}
	c.beasts = []
	c.insect_colonies = []
	c.skills = {}


## Recomputes and caches chiến lực for a person record.
func refresh_power(person_id: String) -> float:
	var rec: Dictionary = _db.get_record("people", person_id)
	if rec.is_empty():
		return 0.0
	var cached: Variant = _db_power_cache(_db).get(person_id)
	if cached is Dictionary and _power_fp_matches(cached as Dictionary, rec):
		var cd: Dictionary = cached as Dictionary
		var p_fast: float = (
			CombatPower.eval_profile(
				cd.prof,
				int(rec.get("realm_index", 0)),
				int(rec.get("stage", 0)),
				float(rec.get("vitality", 1.0)),
				bool(rec.get("is_beast", false)),
				_gd
			)
			* float(cd.cap_mult)
		)
		rec["power"] = p_fast
		return p_fast
	var c: Character = _shallow_character_for_power(rec)
	var p: float = _power_and_cache(c, rec)
	_clear_power_char()
	rec["power"] = p
	return p


## The stat sheet of [param c] with its Đạo Đồ allocations (chiến lực and fights read the same sheet).
func sheet_of(c: Character) -> StatSheet:
	return StatSheet.build(c, _gd, _db, _tree)


## Chiến lực of a character under the shared rules.
func power_of(c: Character) -> float:
	var sheet := StatSheet.build_numeric(c, _gd, _db, _tree)
	return CombatPower.compute_total(c, _gd, _db, sheet) * _npc_power_mult(c)


static func _arch_fits_root(arch: Dictionary, lc: LinhCan) -> bool:
	for e in arch.get("elements", []):
		if not lc.has(e):
			return false
	return true


func _fit_archetype(rng: RandomNumberGenerator, arch_id: String, lc: LinhCan, ccfg_opt: Dictionary = {}) -> String:
	var keep_ch: float = float(ccfg_opt["keep_chance"]) if ccfg_opt.has("keep_chance") else float(_gd.world_gen().npc_builds.archetype_keep_chance)
	if _arch_fits_root(_gd.archetype(arch_id), lc) or rng.randf() < keep_ch:
		return arch_id
	var options: Array = []
	for a in (ccfg_opt["archetypes"] as Array if ccfg_opt.has("archetypes") else _gd.world_gen().archetypes):
		if _arch_fits_root(a, lc):
			options.append(a)
	return arch_id if options.is_empty() else str(RngUtils.weighted_pick(rng, options).id)


## Realm index rolled from world_generation.json's distribution.
func roll_realm(rng: RandomNumberGenerator) -> int:
	return _gd.realm_index(str(RngUtils.weighted_pick(rng, _gd.world_gen().realm_distribution).realm))


## Total Đạo Đồ points a cultivator at this realm/stage has earned (Realms rule 12: an
## NPC's level is the first level of its stage).
func tree_points_for(realm_index: int, stage: int) -> int:
	return _points_total_fast(_stage_first_level_fast(realm_index, stage))


## Random Hán-Việt person name (guards against surname/given stutter such as "Lâm Lâm" or "Âu Dương Dương").
func person_name(rng: RandomNumberGenerator, gender: String) -> String:
	return _Fast.person_name_fast(_gd, rng, gender)


## Random demon-beast name.
func beast_name(rng: RandomNumberGenerator) -> String:
	var b: Dictionary = _gd.combat().beast
	return "%s %s" % [RngUtils.pick(rng, b.name_prefixes), RngUtils.pick(rng, b.name_bases)]


## Returns true if the named Effect (with optional parenthetical Hán-Việt suffix) is tagged `"npc": false`
## in combat_effects.json (npc-builds.md Rule 5d, AC-EF-34, AC-NB-09).
static func is_effect_npc_forbidden(gd: GameData, ef_name: String) -> bool:
	if ef_name == "" or gd == null:
		return false
	return _is_effect_forbidden_in(gd.file("combat_effects").get("effects", {}), ef_name)


static func _is_effect_forbidden_in(effs: Dictionary, ef_name: String) -> bool:
	if ef_name == "" or effs.is_empty():
		return false
	var rec: Variant = effs.get(ef_name, null)
	if rec == null:
		rec = effs.get(ef_name.split(" (")[0], null)
	return rec is Dictionary and not bool((rec as Dictionary).get("npc", true))


## Returns true if a named item or technique template declares `"npc": false` or hosts any `npc: false` Effect
## (npc-builds.md Rule 5d, AC-EF-34, AC-NB-09).
static func is_record_npc_forbidden(gd: GameData, rec: Dictionary) -> bool:
	if rec.is_empty():
		return false
	if not bool(rec.get("npc", true)):
		return true
	var ef_single: String = str(rec.get("effect", ""))
	if ef_single != "" and is_effect_npc_forbidden(gd, ef_single):
		return true
	for ef in rec.get("effects", []):
		if is_effect_npc_forbidden(gd, str(ef.get("name", "")) if ef is Dictionary else str(ef)):
			return true
	return false


static func _cap_incompat_ids(cap_def: Dictionary, cap_id: int) -> Array:
	var out: Array = []
	var has_field: bool = false
	for k in ["incompatible", "mutually_exclusive_with"]:
		if cap_def.has(k):
			has_field = true
			for x in Array(cap_def.get(k, [])):
				var xi: int = int(x)
				if not out.has(xi):
					out.append(xi)
	if not has_field and (cap_id == 16 or cap_id == 17):
		out.append(17 if cap_id == 16 else 16)
	return out


## Returns true if capability [param cap_id] is symmetrically incompatible with any capability already held by [param c]
## (npc-builds.md Rule 5d, AC-SB-13, AC-NB-09).
static func is_cap_incompatible(gd: GameData, c: Character, cap_id: int) -> bool:
	if cap_id <= 0 or c == null or c.capabilities.is_empty():
		return false
	var cand_excl: Array = _cap_incompat_ids(gd.capability(cap_id) if gd != null else {}, cap_id)
	for held_raw in c.capabilities:
		var held_id: int = int(held_raw)
		if held_id == cap_id:
			continue
		if (
			cand_excl.has(held_id)
			or _cap_incompat_ids(gd.capability(held_id) if gd != null else {}, held_id).has(cap_id)
		):
			return true
	return false


# --- Sect Lineage Helpers (sects.md Rule 20b, npc-builds.md Rule 5e, AC-NB-17) --------------------------------------


## Returns true if [param c] is exempt from learning its sect's lineage methods and `tree_route`
## (loose cultivator, guest elder `khach_khanh`, servant `tap_dich`, or hired-craft / explicit exception).
static func is_lineage_exempt(c: Character, exception: String = "") -> bool:
	return c == null or c.sect_id == "" or exception != "" or SectAdmission.EXEMPT_RANKS.has(c.sect_rank)


## Teaching-rank ordinal for `sects.md` Rule 19b / 20b:
## `ngoai_mon (0) < noi_mon = chap_su (1) < chan_truyen (2) < truong_lao = thai_thuong (3) < tong_chu (4)`.
## Returns `999` for `"forbidden"` (never taught).
static func lineage_rank_order(rank: String) -> int:
	return int(_LINEAGE_RANK_ORDER.get(rank, 0))


static func _lineage_slot(raw_slot: Variant, default_rank: String) -> Dictionary:
	if raw_slot is String:
		var s: String = (raw_slot as String).strip_edges()
		return {"id": s, "rank": default_rank} if s != "" else {}
	if raw_slot is Dictionary:
		var d: Dictionary = raw_slot as Dictionary
		var tid: String = str(d.get("id", d.get("tech", d.get("tech_id", "")))).strip_edges()
		if tid == "":
			return {}
		var rnk: String = str(d.get("rank", default_rank)).strip_edges()
		return {"id": tid, "rank": rnk if rnk != "" else default_rank}
	return {}


static func _tech_template(gd: GameData, tech_id: String) -> Dictionary:
	if gd == null or tech_id == "":
		return {}
	var gid: int = gd.get_instance_id()
	var cp_file: Dictionary = gd.cong_phap_file()
	var hit: Variant = _tech_tpl_cache.get(gid, null)
	if hit is Dictionary and (hit as Dictionary).get("_wr") is WeakRef and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), gd) and is_same((hit as Dictionary).get("src", null), cp_file):
		return ((hit as Dictionary)["by_id"] as Dictionary).get(tech_id, {}) as Dictionary
	var by_id: Dictionary = {}
	for t in cp_file.get("templates", []):
		if t is Dictionary:
			var tid: String = str((t as Dictionary).get("id", ""))
			if tid != "" and not by_id.has(tid):
				by_id[tid] = t
	_prune_id_cache(_tech_tpl_cache)
	_tech_tpl_cache[gid] = {"_wr": weakref(gd), "src": cp_file, "by_id": by_id}
	return by_id.get(tech_id, {}) as Dictionary


func _sect_lineage_for(c: Character, exception: String = "") -> Dictionary:
	if _db == null or is_lineage_exempt(c, exception):
		return {}
	return _as_dict(_db.get_record("sects", c.sect_id).get("lineage"))


func _is_usable_lineage_tpl(c: Character, tech_id: String, skip_known: bool = false) -> bool:
	if tech_id == "" or (skip_known and c.techniques.has(tech_id)):
		return false
	var tpl: Dictionary = _tech_template(_gd, tech_id)
	return (
		not tpl.is_empty()
		and not is_record_npc_forbidden(_gd, tpl)
		and not bool(tpl.get("forbidden", false))
		and CongPhap.usable(c, tpl)
	)


func _commit_manual(c: Character, cp: Dictionary, layers_per_realm: int, bound_manual: bool = false) -> String:
	cp["owner_id"] = c.id
	if bound_manual:
		cp["bound"] = true
	_db.add("items", cp)
	CongPhap.learn(c, cp)
	var tid: String = str(cp.tech_id)
	c.techniques[tid]["layer"] = clampi(layers_per_realm * (c.realm_index + 1), 1, int(cp.layers))
	return tid


func _learn_lineage_template(
	c: Character, tech_id: String, layers_per_realm: int, is_main: bool, bound_manual: bool = false
) -> String:
	if tech_id == "" or c.techniques.has(tech_id):
		return ""
	var tpl: Dictionary = _tech_template(_gd, tech_id)
	if tpl.is_empty() or is_record_npc_forbidden(_gd, tpl) or bool(tpl.get("forbidden", false)):
		return ""
	var cp: Dictionary = _items.manual_from_template(tpl)
	if cp.is_empty() or is_record_npc_forbidden(_gd, cp) or not CongPhap.usable(c, cp):
		return ""
	var tid: String = _commit_manual(c, cp, layers_per_realm, bound_manual)
	if is_main:
		c.main_tech = tid
	return tid


static func _node_blocked_for_npc(c: Character, gd: GameData, nd: Dictionary, rmin: int, gate_ok: bool) -> bool:
	if nd.is_empty() or (bool(nd.get("gated", false)) and not gate_ok):
		return true
	var cap: int = int(nd.get("cap", 0))
	if cap > 0:
		if c.realm_index < rmin or is_cap_incompatible(gd, c, cap):
			return true
		if cap == 17 and (c.beasts.size() + c.insect_colonies.size()) > 1:
			return true
	return is_effect_npc_forbidden(gd, str(nd.get("effect", "")))


## Opens Đạo Đồ route targets in [param targets] via `tree.path_to` while `c.tree_points > 0`,
## honoring `cap_realm_min`, Chaos gate, `npc: false` Effects, and Cap `#16/#17` exclusivity
## (sects.md Rule 20b `lineage.tree_route` & CastBuilds authored targets).
static func open_tree_targets(c: Character, gd: GameData, tree: DaoDoTree, targets: Array) -> void:
	if c == null or gd == null or tree == null or targets.is_empty() or c.tree_points <= 0:
		return
	var rmin: int = int(gd.tree_config().cap_realm_min)
	var gate_ok: bool = tree.gate_open(c.linh_can, gd)
	for raw_t in targets:
		if c.tree_points <= 0:
			break
		var tid: int = int(raw_t)
		if c.tree_nodes.has(tid) or _node_blocked_for_npc(c, gd, tree.node(tid), rmin, gate_ok):
			continue
		var path: Array = tree.path_to(c, gd, tid)
		if path.is_empty():
			continue
		var blocked: bool = false
		for pnid in path:
			if _node_blocked_for_npc(c, gd, tree.node(int(pnid)), rmin, gate_ok):
				blocked = true
				break
		if blocked:
			continue
		for nid in path:
			if c.tree_points <= 0:
				break
			var ncap: int = int(tree.node(int(nid)).get("cap", 0))
			if ncap > 0 and (
				c.realm_index < rmin
				or is_cap_incompatible(gd, c, ncap)
				or (ncap == 17 and (c.beasts.size() + c.insect_colonies.size()) > 1)
			):
				break
			var ores: Dictionary = tree.open_node(c, int(nid), gd)
			if not gate_ok and not Dictionary(ores.get("road", {})).is_empty() and tree.gate_open(c.linh_can, gd):
				gate_ok = true


func _pick_lineage_main_id(c: Character, lineage: Dictionary) -> String:
	if lineage.is_empty():
		return ""
	var my_rank: int = lineage_rank_order(c.sect_rank)
	var inner_slot: Dictionary = _lineage_slot(lineage.get("inner", null), "noi_mon")
	var main_slot: Dictionary = _lineage_slot(
		lineage.get("main", null), "chan_truyen" if not inner_slot.is_empty() else "noi_mon"
	)
	var outer_slot: Dictionary = _lineage_slot(lineage.get("outer", null), "ngoai_mon")
	for slot in [main_slot, inner_slot, outer_slot]:
		if (
			not slot.is_empty()
			and lineage_rank_order(str(slot.rank)) <= my_rank
			and _is_usable_lineage_tpl(c, str(slot.id))
		):
			return str(slot.id)
	return ""


func _pick_lineage_aux_id(
	c: Character, lineage: Dictionary, want_body: bool, aux_ctx: Dictionary = {}, layers_per_realm: int = 3
) -> String:
	if lineage.is_empty():
		return ""
	var my_rank: int = lineage_rank_order(c.sect_rank)
	var use_ctx: bool = not aux_ctx.is_empty()
	if want_body:
		var bslot: Dictionary = _lineage_slot(lineage.get("body", null), "noi_mon")
		if (
			not bslot.is_empty()
			and lineage_rank_order(str(bslot.rank)) <= my_rank
			and _is_usable_lineage_tpl(c, str(bslot.id), true)
		):
			var bid: String = str(bslot.id)
			if not use_ctx or not _aux_candidate_blocked(c, _tech_template(_gd, bid), layers_per_realm, aux_ctx):
				return bid
	var raw_sec: Variant = lineage.get("secret", [])
	var sec_list: Array = (
		raw_sec as Array if raw_sec is Array else ([raw_sec] if raw_sec != null and str(raw_sec) != "" else [])
	)
	var best_id: String = ""
	var best_score: int = -1
	for raw_entry in sec_list:
		var sslot: Dictionary = _lineage_slot(raw_entry, "ngoai_mon")
		if (
			not sslot.is_empty()
			and lineage_rank_order(str(sslot.rank)) <= my_rank
			and _is_usable_lineage_tpl(c, str(sslot.id), true)
		):
			var sid: String = str(sslot.id)
			var tpl: Dictionary = _tech_template(_gd, sid)
			if use_ctx and _aux_candidate_blocked(c, tpl, layers_per_realm, aux_ctx):
				continue
			if not use_ctx:
				return sid
			var sc: int = _aux_synergy_score(tpl, layers_per_realm, c.realm_index, aux_ctx)
			if sc > best_score:
				best_score = sc
				best_id = sid
	return best_id


## Selects the best eligible authored technique template matching [param c]'s owned `accepted_variants`
## for [param sect] (up to [param max_tier] and [param tech_kind]). Prefers higher tier `<= max_tier` and
## full variant match, skipping already-known, forbidden, or `npc: false` templates. Returns `""` if none fits.
static func pick_accepted_variant_template(
	gd: GameData, c: Character, sect: Dictionary, max_tier: int, tech_kind: String, rng: RandomNumberGenerator = null
) -> String:
	if gd == null or c == null or c.linh_can == null or sect.is_empty():
		return ""
	var acc_vars: Array = SectAdmission.accepted_variants_of(gd, sect)
	if acc_vars.is_empty():
		return ""
	var owned_acc: Array = []
	for av in acc_vars:
		var avs: String = str(av)
		if c.linh_can.has(avs) and c.linh_can.purity(avs) > 0.0:
			owned_acc.append(avs)
	if owned_acc.is_empty():
		return ""
	var best_tier: int = -1
	var best_full: int = -1
	var cands: Array = []
	for raw_e in _Fast.variant_templates_by_kind(gd, tech_kind, is_record_npc_forbidden):
		var e: Dictionary = raw_e as Dictionary
		var t_tier: int = int(e["tier"])
		if t_tier > max_tier:
			continue
		if t_tier < best_tier:
			break
		var tid: String = str(e["id"])
		if c.techniques.has(tid):
			continue
		var t_names: Array = e["names"] as Array
		var all_in_acc: bool = true
		var owned_hits: int = 0
		for raw_ns in t_names:
			var ns: String = raw_ns as String
			if not acc_vars.has(ns):
				all_in_acc = false
				break
			if owned_acc.has(ns):
				owned_hits += 1
		if not all_in_acc or owned_hits <= 0 or not CongPhap.usable(c, e["t"] as Dictionary):
			continue
		var full_match: int = 1 if owned_hits == t_names.size() else 0
		if t_tier > best_tier or full_match > best_full:
			best_tier = t_tier
			best_full = full_match
			cands = [tid]
		elif full_match == best_full:
			cands.append(tid)
	if cands.is_empty():
		return ""
	if cands.size() > 1:
		cands.sort()
		return str(RngUtils.pick(rng, cands)) if rng != null else str(cands[0])
	return str(cands[0])


func _scripture_tier_bonus(sect_id: String) -> float:
	return (
		(
			float(ProvinceBuildings.kind(_gd, "scripture_pavilion").get("tier_per_level", 0.0))
			* ProvinceBuildings.sect_hall(_db, sect_id, "scripture_pavilion")
		)
		+ float(GreatProjects.sect_scripture_bonus(_gd, _db, sect_id).intake_tier_bonus)
	)


func _sect_rec_for(c: Character, exception: String) -> Dictionary:
	return (
		_db.get_record("sects", c.sect_id)
		if (_db != null and c.sect_id != "" and not is_lineage_exempt(c, exception))
		else {}
	)


func _roll_cp_with_retries(
	rng: RandomNumberGenerator,
	tier: int,
	elems: Array,
	opts: Dictionary,
	retries: int,
	reject_fn: Callable,
	fb_allowed: bool = true
) -> Dictionary:
	var cp: Dictionary = _items.cong_phap(rng, tier, elems, "", opts)
	for _attempt in retries:
		if cp.is_empty() or not bool(reject_fn.call(cp, false)):
			break
		cp = _items.cong_phap(rng, tier, elems, "", opts)
	if not cp.is_empty() and bool(reject_fn.call(cp, true)):
		cp = _items.cong_phap(rng, int(_gd.cong_phap_file().commons_tiers[-1]), elems, "", opts) if fb_allowed else {}
	return cp


func _learn_techniques(c: Character, rng: RandomNumberGenerator, arch_id: String, exception: String = "") -> void:
	var lcfg: Dictionary = _intake_ctx["lcfg"] as Dictionary if not _intake_ctx.is_empty() else _Fast.learn_cfg(_gd)
	var tier_max: int = int(lcfg["tier_max"])
	var layers_per_realm: int = int(lcfg["layers_per_realm"])
	var aux_retries: int = int(lcfg["aux_retries"])
	var tier_per_realm: float = float(lcfg["tier_per_realm"])
	var sinfo: Dictionary = _intake_sect_info(c.sect_id, is_lineage_exempt(c, exception)) if c.sect_id != "" else {}
	var lineage: Dictionary = sinfo["lineage"] as Dictionary if not sinfo.is_empty() else {}
	var sect_rec: Dictionary = sinfo["rec"] as Dictionary if not sinfo.is_empty() else {}
	var lib: float = float(sinfo["lib"]) if not sinfo.is_empty() else _scripture_tier_bonus(c.sect_id)
	var lin_main_id: String = _pick_lineage_main_id(c, lineage)
	if lin_main_id != "":
		_learn_lineage_template(c, lin_main_id, layers_per_realm, true, false)
	if c.main_tech == "":
		var tier: int = clampi(int(float(c.realm_index) * tier_per_realm + rng.randf() + lib), 0, tier_max)
		var var_main_id: String = pick_accepted_variant_template(_gd, c, sect_rec, tier, "main", rng)
		if var_main_id != "":
			_learn_lineage_template(c, var_main_id, layers_per_realm, true, false)
		if c.main_tech == "":
			var cp: Dictionary = _roll_cp_with_retries(
				rng,
				tier,
				[c.linh_can.strongest_element()],
				{},
				aux_retries,
				func(x: Dictionary, _fb: bool) -> bool: return is_record_npc_forbidden(_gd, x)
			)
			if not cp.is_empty() and not is_record_npc_forbidden(_gd, cp):
				c.main_tech = _commit_manual(c, cp, layers_per_realm, false)
	var aux_by_realm: Array = lcfg["aux_by_realm"] as Array
	var n_aux: int = mini(int(aux_by_realm[mini(c.realm_index, aux_by_realm.size() - 1)]), c.aux_tech.size())
	if n_aux <= 0:
		return
	var own: Array = c.linh_can.elements.keys()
	var body: bool = (lcfg["aux_body_set"] as Dictionary).has(arch_id)
	for i in n_aux:
		var lin_aux_id: String = _pick_lineage_aux_id(c, lineage, body)
		if lin_aux_id != "":
			var learned_id: String = _learn_lineage_template(c, lin_aux_id, layers_per_realm, false, false)
			if learned_id != "":
				c.aux_tech[i] = learned_id
				continue
		var t_aux: int = clampi(int(float(c.realm_index) * tier_per_realm + rng.randf() + lib), 0, tier_max)
		if not body:
			var var_aux_id: String = pick_accepted_variant_template(_gd, c, sect_rec, t_aux, "secret", rng)
			if var_aux_id != "":
				var v_learned_id: String = _learn_lineage_template(c, var_aux_id, layers_per_realm, false, false)
				if v_learned_id != "":
					c.aux_tech[i] = v_learned_id
					continue
		var names: Array = [] if body or own.is_empty() else [str(RngUtils.pick(rng, own))]
		var aux: Dictionary = _roll_cp_with_retries(
			rng,
			t_aux,
			names,
			{"kind": "body" if body else "secret"},
			aux_retries,
			func(x: Dictionary, _fb: bool) -> bool:
				return c.techniques.has(str(x.tech_id)) or is_record_npc_forbidden(_gd, x)
		)
		if not aux.is_empty() and not c.techniques.has(str(aux.tech_id)) and not is_record_npc_forbidden(_gd, aux):
			c.aux_tech[i] = _commit_manual(c, aux, layers_per_realm, false)


func _equip_build(c: Character, rng: RandomNumberGenerator, arch_id: String, sc_opt: Dictionary = {}) -> StatSheet:
	var sc_use: Dictionary = sc_opt if not sc_opt.is_empty() else _starter_cfg(_gd)
	var eq_meta: Dictionary = {}
	if not _intake_ctx.is_empty():
		var em_map: Dictionary = _intake_ctx["eq_meta"] as Dictionary
		var ek: String = "%d|%s" % [c.realm_index, arch_id]
		eq_meta = em_map[ek] as Dictionary if em_map.has(ek) else _Fast.equip_role_cfg(_gd, sc_use, c.realm_index, arch_id)
		if not em_map.has(ek): em_map[ek] = eq_meta
	else: eq_meta = _Fast.equip_role_cfg(_gd, sc_use, c.realm_index, arch_id)
	var bases: Array = eq_meta["bases"] as Array
	var grade_cap: int = int(eq_meta["grade_cap"])
	var count: int = int(eq_meta["count"])
	var base_caps: Dictionary = eq_meta["base_caps"] as Dictionary
	var realm_extra: int = int(eq_meta["realm_extra"])
	var root_elem_chance: float = float(eq_meta["root_elem_chance"])
	var slot_risk: Dictionary = _slot_risk_check(_gd, _tree, c, {})
	var no_neg_slots: bool = not bool(slot_risk["has_neg"])
	var has_single_risk: bool = bool(slot_risk["has_single"])
	var pre_sheet: StatSheet = null
	var extra_used: int = 0
	var used_base := {}
	for _i in count:
		var base_id: String = str(RngUtils.pick(rng, bases)) if not bases.is_empty() else ""
		var grade: int = _items.roll_grade(rng, grade_cap)
		var elem: String = c.linh_can.strongest_element() if rng.randf() < root_elem_chance else "none"
		var art: Dictionary = _items.artifact(rng, c.realm_index, grade, elem, base_id)
		art["owner_id"] = c.id
		var aid: String = _db.add("items", art)
		var slot: String = ""
		for bsn in _Fast.fit_slots_for_art(_gd, eq_meta, art):
			if int(used_base.get(bsn, 0)) < int(base_caps[bsn]):
				slot = str(bsn)
				used_base[slot] = int(used_base.get(slot, 0)) + 1
				break
		if slot == "":
			if no_neg_slots and extra_used < realm_extra and (extra_used == 0 or not has_single_risk):
				slot = EquipSlots.EXTRA
			else:
				if pre_sheet == null:
					pre_sheet = StatSheet.build_combat_pre_item(c, _gd, _db, _tree)
				slot = EquipSlots.slot_for(c, _gd, _db, pre_sheet, art, "", true)
		if slot == "":
			continue
		if slot == EquipSlots.EXTRA:
			extra_used += 1
		c.equipped.append(aid)
		c.equip_slots[aid] = slot
	return pre_sheet


func _allocate_tree(
	c: Character, rng: RandomNumberGenerator, arch_id: String, budget_ms_override: float = NAN, exception: String = "", sc_opt: Dictionary = {}
) -> void:
	var sc: Dictionary = sc_opt if not sc_opt.is_empty() else _starter_cfg(_gd)
	var start: int = _tree.npc_start(c.linh_can, _gd)
	c.tree_nodes = [start] if start >= 0 else []
	var raw_pts: int = tree_points_for(c.realm_index, c.stage)
	c.tree_points = raw_pts if c.ways_unlocked.is_empty() else int(DaoWay.npc_point_split(c, _gd, raw_pts).map_points)
	if c.tree_points <= 0:
		return
	var m_curve: Array = sc["mastery_curve"] as Array
	var has_mastery: bool = bool(sc["mastery_use"]) and not m_curve.is_empty() and int(m_curve[clampi(c.realm_index, 0, m_curve.size() - 1)]) > 0
	if c.sect_id != "":
		var route: Array = Array(_sect_lineage_for(c, exception).get("tree_route", []))
		if not route.is_empty():
			open_tree_targets(c, _gd, _tree, route)
		if c.tree_points <= 0:
			if has_mastery:
				_allocate_masteries(c, _gd, _tree)
			return
	var cached_f: Array = (sc["arch_focus"] as Dictionary).get(arch_id, []) as Array
	var focus: Array = cached_f if not cached_f.is_empty() else [c.linh_can.strongest_element()]
	allocate(c, rng, focus, {}, budget_ms_override)


static func _allocate_masteries(c: Character, gd: GameData, tree: DaoDoTree) -> void:
	if c == null or c.is_player or c.is_beast or gd == null or tree == null:
		return
	var sc: Dictionary = _starter_cfg(gd)
	if not bool(sc["mastery_use"]):
		return
	var npc_curve: Array = sc["mastery_curve"] as Array
	var b_curve: Array = sc["mastery_bcurve"] as Array
	if npc_curve.is_empty() or b_curve.is_empty():
		return
	var peak_r: int = DaoDoMastery.peak_realm(c, gd)
	var npc_cap: int = maxi(0, int(npc_curve[clampi(peak_r, 0, npc_curve.size() - 1)]))
	var pts_total: int = maxi(0, int(b_curve[clampi(peak_r, 0, b_curve.size() - 1)])) + maxi(0, c.bonus_mastery_points)
	var slots_left: int = maxi(0, mini(npc_cap, pts_total) - c.dao_do_masteries.size())
	if slots_left <= 0:
		return
	var unlocked: Array[int] = DaoDoMastery.unlocked_clusters(c, tree)
	if unlocked.is_empty():
		return
	var opened_in_cluster: Dictionary = {}
	var nodes_map: Dictionary = tree.nodes
	for raw_nid in c.tree_nodes:
		var nd_v: Variant = nodes_map.get(int(raw_nid))
		if nd_v is Dictionary and (nd_v as Dictionary).has("cluster") and (nd_v as Dictionary)["cluster"] != null:
			var ncid: int = int((nd_v as Dictionary)["cluster"])
			opened_in_cluster[ncid] = int(opened_in_cluster.get(ncid, 0)) + 1
	var focus: Array = (sc["arch_focus"] as Dictionary).get(c.archetype, []) as Array
	if focus.is_empty() and c.linh_can != null:
		var strong: String = c.linh_can.strongest_element()
		if strong != "":
			focus = [strong]
	var focus_groups: Dictionary = {}
	for f_v in focus:
		var fg: String = str(_FOCUS_GROUP_MAP.get(str(f_v), ""))
		if fg != "":
			focus_groups[fg] = true
	var has_companions: bool = not c.beasts.is_empty() or not c.insect_colonies.is_empty()
	var cands: Array = []
	for cid in unlocked:
		var ckey: String = str(cid)
		if c.dao_do_masteries.has(ckey):
			continue
		var gid: String = DaoDoMastery.cluster_group(tree, cid)
		if gid == "":
			continue
		var g_score: float = _mastery_group_priority(gid, focus_groups, c.archetype, has_companions)
		var inv_n: int = int(opened_in_cluster.get(cid, 1))
		for raw_opt in DaoDoMastery.group_options(gd, gid):
			if not (raw_opt is Dictionary):
				continue
			var opt: Dictionary = raw_opt as Dictionary
			var mid: String = str(opt.get("id", "")).strip_edges()
			if mid == "":
				continue
			var score: float = (
				g_score + (minf(2.5, float(inv_n) * 0.45) if float(opt.get("cluster_amp_pct", 0.0)) > 0.0 else 0.0)
			)
			for raw_m in _as_arr(opt.get("mods")):
				if raw_m is Dictionary and _COMBAT_MASTERY_STATS.has(str((raw_m as Dictionary).get("stat", ""))):
					score += 0.8
			cands.append(
				{
					"cluster_id": cid,
					"mastery_id": mid,
					"score": score,
					"tie": RngUtils.stable_hash("npc_mastery:%s:%d:%s" % [c.id, cid, mid])
				}
			)
	if cands.is_empty():
		return
	cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a["score"]), float(b["score"])):
				return float(a["score"]) > float(b["score"])
			if int(a["tie"]) != int(b["tie"]):
				return int(a["tie"]) < int(b["tie"])
			return (
				int(a["cluster_id"]) < int(b["cluster_id"])
				if int(a["cluster_id"]) != int(b["cluster_id"])
				else str(a["mastery_id"]) < str(b["mastery_id"])
			)
	)
	var sim: Dictionary = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	var picks: Dictionary = {}
	for cand_v in cands:
		if picks.size() >= slots_left:
			break
		var cand: Dictionary = cand_v as Dictionary
		var cid: int = int(cand["cluster_id"])
		var mid: String = str(cand["mastery_id"])
		var ckey: String = str(cid)
		if not sim.has(ckey) and bool(DaoDoMastery.can_allocate(c, gd, tree, cid, mid, sim).get("ok", false)):
			sim[ckey] = mid
			picks[ckey] = mid
	if not picks.is_empty():
		DaoDoMastery.apply_masteries(c, gd, tree, picks)


static func _mastery_group_priority(
	gid: String, focus_groups: Dictionary, arch_id: String, has_companions: bool
) -> float:
	if focus_groups.has(gid):
		return 3.0
	match gid:
		"metal_blade":
			return 2.6 if (arch_id == "kiem_tu" or arch_id == "luyen_khi") else 2.0
		"vitality_regen", "guard_ward", "linh_luc_flow", "crit_precision", "art_tempo", "penetration", "soul_mind", "ailment_curse":
			return 2.2
		"companion":
			return 2.5 if (has_companions or arch_id == "ngu_thu") else 0.3
		"formation_alchemy", "evasion_shadow":
			return 1.2
		"fire_offense", "water_ice", "wood_wind", "earth_weight", "variant_chaos":
			return 1.4
		_:
			return 0.4


## Computes the deterministic pre-jitter frontier score for Đạo Đồ node [param node_id] under [param c] and [param focus]
## (npc-builds.md Formula F3: kind_score * focus_weight * node_scale).
func score_tree_node(c: Character, node_id: int, focus: Array) -> float:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var nd: Dictionary = _tree.node(node_id)
	if nd.is_empty():
		return 0.0
	var s: float = float(cfg.tree_kind_scores.get(str(nd.kind), 1.0))
	if _node_matches_focus(nd, focus, focus.has(DaoDoTree.CHAOS)):
		s *= float(cfg.tree_focus_weight)
	return s * _tree.node_scale(node_id, c.linh_can, _gd)


static func _node_matches_focus(nd: Dictionary, focus: Array, has_chaos_focus: bool) -> bool:
	if int(nd.get("area_kind", DaoDoTree.AREA_EXACT)) == DaoDoTree.AREA_CHAOS and has_chaos_focus:
		return true
	var area_ids: Array = Array(nd.get("area_ids", []))
	var grants: Dictionary = nd.get("grants", {})
	for f in focus:
		if area_ids.has(f) or grants.has(f):
			return true
	return false


static func _is_rec_authored_cast(rec: Dictionary) -> bool:
	return str(rec.get("created_by", "")) == "cast" or str(rec.get("cast_key", "")) != ""


static func _alloc_lib_meta(gd: GameData) -> Dictionary:
	if gd == null:
		return {"arts": {}, "effects": {}, "lib_items": {}, "lib_bases": {}, "lib_tech_effects": {}, "scope_el": {}}
	var gid: int = gd.get_instance_id()
	var clib: Dictionary = gd.file("combat_library") if (gd.registry != null and gd.registry.has_file("combat_library")) else {}
	var cfx: Dictionary = gd.file("combat_effects") if (gd.registry != null and gd.registry.has_file("combat_effects")) else {}
	var ceng: Dictionary = gd.file("combat_engine") if (gd.registry != null and gd.registry.has_file("combat_engine")) else {}
	var hit: Variant = _alloc_lib_cache.get(gid, null)
	if (
		hit is Dictionary
		and (hit as Dictionary).get("_wr") is WeakRef
		and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), gd)
		and is_same((hit as Dictionary).get("clib", null), clib)
		and is_same((hit as Dictionary).get("cfx", null), cfx)
		and is_same((hit as Dictionary).get("ceng", null), ceng)
	):
		return hit as Dictionary
	var status_defs: Dictionary = _as_dict(ceng.get("STATUS"))
	var scope_el: Dictionary = _as_dict(_as_dict(ceng.get("CHARACTER_MODS")).get("scope_element"))
	var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
	var el_mask_all: int = _NativeDaoDoAllocator.ELEMENT_TAG_MASK
	var arts_out: Dictionary = {}
	var lib_arts: Dictionary = _as_dict(clib.get("arts"))
	for aid_v in lib_arts:
		var a_v: Variant = lib_arts[aid_v]
		if not (a_v is Dictionary):
			continue
		var a: Dictionary = a_v as Dictionary
		var aid: String = str(aid_v)
		var tmask: int = 0
		var emask: int = 0
		var aflags: int = 0
		var el_raw: Variant = a.get("element", "")
		var el_s: String = (str(el_raw).strip_edges().to_lower() if el_raw != null else "")
		if el_s != "":
			var eb: int = int(tag_bits.get(el_s, 0))
			tmask |= eb
			emask |= (eb & el_mask_all)
		for ex_el in _as_arr(a.get("extra_elements")):
			if ex_el == null:
				continue
			var exb: int = int(tag_bits.get(str(ex_el).strip_edges().to_lower(), 0))
			tmask |= exb
			emask |= (exb & el_mask_all)
		var kind_raw: Variant = a.get("kind", "")
		var kind_s: String = (str(kind_raw) if kind_raw != null else "")
		var is_phys: bool = kind_s == "phys"
		if is_phys:
			tmask |= _NativeDaoDoAllocator.TAG_PHYSICAL
		var cd_v: float = float(a.get("cooldown", 0.0)) if a.get("cooldown", null) != null else 0.0
		var has_heavy: bool = false
		for raw_tg in _as_arr(a.get("tags")):
			if raw_tg == null:
				continue
			var tg: String = str(raw_tg).strip_edges().to_lower()
			var tb: int = int(tag_bits.get(tg, 0))
			tmask |= tb
			if tg == "heal":
				aflags |= _AF_HEAL
			elif tg == "curse":
				aflags |= _AF_CURSE
			elif tg == "ward" or tg == "guard" or tg == "shield":
				aflags |= _AF_WARD
			elif tg == "summon" or tg == "companion":
				aflags |= _AF_SUMMON
			elif tg == "burn":
				aflags |= _AF_BURN
			elif tg == "ice" or tg == "cold" or tg == "frost":
				aflags |= _AF_ICE
			elif tg == "sword" or tg == "saber" or tg == "sabre":
				aflags |= _AF_SWORD
			elif tg == "talisman":
				aflags |= _AF_TALISMAN
			elif tg == "song":
				aflags |= _AF_SONG
			elif tg == "spear":
				aflags |= _AF_SPEAR
			elif tg == "bow":
				aflags |= _AF_BOW
			elif tg == "heavy":
				has_heavy = true
		if has_heavy and cd_v >= 5.0 - 1e-9:
			tmask |= _NativeDaoDoAllocator.TAG_SLOW
		if float(a.get("c_heal", 0.0) if a.get("c_heal", null) != null else 0.0) > 0.0:
			aflags |= _AF_HEAL
			tmask |= _NativeDaoDoAllocator.TAG_HEAL
		if float(a.get("hp_cost", 0.0) if a.get("hp_cost", null) != null else 0.0) > 0.0:
			aflags |= _AF_HP_COST
		var is_dmg: bool = (
			float(a.get("c_art", 0.0) if a.get("c_art", null) != null else 0.0) > 0.0
			or float(a.get("soul_pct", 0.0) if a.get("soul_pct", null) != null else 0.0) > 0.0
		)
		if (
			float(a.get("soul_pct", 0.0) if a.get("soul_pct", null) != null else 0.0) > 0.0
			or float(a.get("soul_part", 0.0) if a.get("soul_part", null) != null else 0.0) > 0.0
		):
			tmask |= _NativeDaoDoAllocator.TAG_SOUL
		if a.get("buff", null) != null:
			tmask |= _NativeDaoDoAllocator.TAG_BUFF
			if (emask & _NativeDaoDoAllocator.TAG_WOOD) != 0:
				aflags |= _AF_WOOD_BUFF
			if (emask & _NativeDaoDoAllocator.TAG_WATER) != 0:
				aflags |= _AF_WATER_BUFF
		if a.get("debuff", null) != null:
			tmask |= _NativeDaoDoAllocator.TAG_DEBUFF
			if (emask & _NativeDaoDoAllocator.TAG_FIRE) != 0:
				aflags |= _AF_BURN
				tmask |= _NativeDaoDoAllocator.TAG_BURN | _NativeDaoDoAllocator.TAG_OVER_TIME
			if (emask & _NativeDaoDoAllocator.TAG_WOOD) != 0:
				aflags |= _AF_WOOD_DEBUFF
				tmask |= _NativeDaoDoAllocator.TAG_POISON | _NativeDaoDoAllocator.TAG_OVER_TIME
			if (emask & _NativeDaoDoAllocator.TAG_WATER) != 0:
				aflags |= _AF_WATER_DEBUFF
			if (emask & _NativeDaoDoAllocator.TAG_ICE) != 0:
				aflags |= _AF_ICE
		if (emask & _NativeDaoDoAllocator.TAG_ICE) != 0:
			aflags |= _AF_ICE
		for st_v in _as_arr(a.get("statuses")):
			if st_v is Dictionary:
				var sid_raw: Variant = (st_v as Dictionary).get("id", "")
				var sid: String = (str(sid_raw).strip_edges().to_lower() if sid_raw != null else "")
				if sid != "":
					aflags |= _AF_STATUS
					if sid == "exposed":
						aflags |= _AF_EXPOSED
					if str(_as_dict(status_defs.get(sid)).get("kind", "")) == "curse":
						aflags |= _AF_CURSE
						tmask |= _NativeDaoDoAllocator.TAG_CURSE
		for lst_k in ["steps", "empower"]:
			for sp_v in _as_arr(a.get(lst_k)):
				if sp_v is Dictionary:
					var sp: Dictionary = sp_v as Dictionary
					var sp_heal_v: Variant = sp.get("heal", false)
					if float(sp.get("c_heal", 0.0) if sp.get("c_heal", null) != null else 0.0) > 0.0 or (sp_heal_v != null and (true if sp_heal_v else false)):
						aflags |= _AF_HEAL
						tmask |= _NativeDaoDoAllocator.TAG_HEAL
		for ef_v in _as_arr(a.get("effects")):
			if ef_v is Dictionary:
				for act_v in _as_arr((ef_v as Dictionary).get("do")):
					if act_v is Dictionary:
						var act: Dictionary = act_v as Dictionary
						if act.has("heal"):
							aflags |= _AF_HEAL
							tmask |= _NativeDaoDoAllocator.TAG_HEAL
						if act.has("shield") or act.has("protect"):
							aflags |= _AF_WARD
							tmask |= _NativeDaoDoAllocator.TAG_WARD
						if act.has("summon"):
							aflags |= _AF_SUMMON
							tmask |= _NativeDaoDoAllocator.TAG_COMPANION
						if act.has("apply_status"):
							aflags |= _AF_STATUS
							var as_v: Variant = act["apply_status"]
							var as_raw: Variant = (as_v as Dictionary).get("id", "") if as_v is Dictionary else as_v
							var as_id: String = (str(as_raw).strip_edges().to_lower() if as_raw != null else "")
							if as_id == "exposed":
								aflags |= _AF_EXPOSED
							if str(_as_dict(status_defs.get(as_id)).get("kind", "")) == "curse":
								aflags |= _AF_CURSE
								tmask |= _NativeDaoDoAllocator.TAG_CURSE
		arts_out[aid] = {"tags_mask": tmask, "el_mask": emask, "is_damaging": is_dmg, "is_phys": is_phys, "flags": aflags}

	var effs_out: Dictionary = {}
	var raw_effs: Dictionary = _as_dict(cfx.get("effects"))
	for ek_v in raw_effs:
		var ev: Variant = raw_effs[ek_v]
		if not (ev is Dictionary):
			continue
		var ed: Dictionary = ev as Dictionary
		var ename: String = str(ek_v)
		if ed.get("not_run", false):
			continue
		var eflags: int = 0
		var etags: int = 0
		var closed_mask: int = 0
		if bool(ed.get("no_ward", false)):
			closed_mask |= _NativeDaoDoAllocator.PROF_CLOSED_WARD
		for ln_v in _as_arr(ed.get("lines")):
			if ln_v is Dictionary:
				var ln: Dictionary = ln_v as Dictionary
				if str(ln.get("key", "")) == "healing_taken_pct" and float(ln.get("value", 0.0)) <= -50.0:
					closed_mask |= _NativeDaoDoAllocator.PROF_CLOSED_HEAL
		var ot_raw: Variant = ed.get("only_tag", "")
		var only_tg: String = (str(ot_raw).strip_edges().to_lower() if ot_raw != null else "")
		var prot_ctr: bool = false
		var has_res: bool = ed.get("reserve", null) != null
		var req_aids: Array = []
		if ename == "Figure on the Clouds":
			req_aids.append("cloud-in-the-pool")
		for rec_v in _as_arr(ed.get("records")):
			if not (rec_v is Dictionary):
				continue
			var r: Dictionary = rec_v as Dictionary
			var flt: Dictionary = _as_dict(r.get("filter"))
			var f_aid_raw: Variant = flt.get("art_id", "")
			var f_aid: String = (str(f_aid_raw).strip_edges() if f_aid_raw != null else "")
			if f_aid != "" and not req_aids.has(f_aid):
				req_aids.append(f_aid)
			for fa in _as_arr(flt.get("arts")):
				if fa == null:
					continue
				var fas: String = str(fa).strip_edges()
				if fas != "" and not req_aids.has(fas):
					req_aids.append(fas)
			for act_v in _as_arr(r.get("do")):
				if not (act_v is Dictionary):
					continue
				var act: Dictionary = act_v as Dictionary
				if act.has("heal"):
					eflags |= _AF_HEAL
					etags |= _NativeDaoDoAllocator.TAG_HEAL
				if act.has("shield") or act.has("protect"):
					eflags |= _AF_WARD
					etags |= _NativeDaoDoAllocator.TAG_WARD
				if act.has("summon"):
					eflags |= _AF_SUMMON
					etags |= _NativeDaoDoAllocator.TAG_COMPANION
				if act.has("apply_status"):
					eflags |= _AF_STATUS
					var as_v: Variant = act["apply_status"]
					var as_raw: Variant = (as_v as Dictionary).get("id", "") if as_v is Dictionary else as_v
					var as_id: String = (str(as_raw).strip_edges().to_lower() if as_raw != null else "")
					if as_id == "exposed":
						eflags |= _AF_EXPOSED
					if str(_as_dict(status_defs.get(as_id)).get("kind", "")) == "curse":
						eflags |= _AF_CURSE
						etags |= _NativeDaoDoAllocator.TAG_CURSE
				if act.has("add_stack"):
					var ast: Dictionary = _as_dict(act["add_stack"])
					var ael_raw: Variant = ast.get("element", "")
					var akd_raw: Variant = ast.get("kind", "")
					var ael: String = (str(ael_raw).strip_edges().to_lower() if ael_raw != null else "")
					var akd: String = (str(akd_raw).strip_edges().to_lower() if akd_raw != null else "")
					etags |= int(tag_bits.get(ael, 0)) | int(tag_bits.get(akd, 0))
					if ael == "fire" and akd == "debuff":
						eflags |= _AF_BURN
						etags |= _NativeDaoDoAllocator.TAG_BURN | _NativeDaoDoAllocator.TAG_OVER_TIME
					elif ael == "wood" and akd == "buff":
						eflags |= _AF_WOOD_BUFF
					elif ael == "wood" and akd == "debuff":
						eflags |= _AF_WOOD_DEBUFF
						etags |= _NativeDaoDoAllocator.TAG_POISON | _NativeDaoDoAllocator.TAG_OVER_TIME
					elif ael == "water" and akd == "buff":
						eflags |= _AF_WATER_BUFF
					elif ael == "water" and akd == "debuff":
						eflags |= _AF_WATER_DEBUFF
					elif ael == "ice":
						eflags |= _AF_ICE
				var mod_v: Variant = act.get("mod", null)
				if mod_v is Dictionary:
					var md: Dictionary = mod_v as Dictionary
					if float(md.get("protect_counter", 0.0) if md.get("protect_counter", null) != null else 0.0) > 0.0:
						prot_ctr = true
					if str(r.get("on", "")) == "always":
						if float(md.get("no_block", 0.0) if md.get("no_block", null) != null else 0.0) > 0.0 or float(md.get("block", 0.0) if md.get("block", null) != null else 0.0) <= -50.0:
							closed_mask |= _NativeDaoDoAllocator.PROF_CLOSED_BLOCK
						if float(md.get("no_evade", 0.0) if md.get("no_evade", null) != null else 0.0) > 0.0:
							closed_mask |= _NativeDaoDoAllocator.PROF_CLOSED_EVADE
						if float(md.get("crit", 0.0) if md.get("crit", null) != null else 0.0) <= -100.0:
							closed_mask |= _NativeDaoDoAllocator.PROF_CLOSED_CRIT
						if float(md.get("speed_locked", 0.0) if md.get("speed_locked", null) != null else 0.0) > 0.0:
							closed_mask |= _NativeDaoDoAllocator.PROF_CLOSED_ART_SPEED
					var m_aid_raw: Variant = md.get("art_id", "")
					var m_aid: String = (str(m_aid_raw).strip_edges() if m_aid_raw != null else "")
					if m_aid != "" and not req_aids.has(m_aid):
						req_aids.append(m_aid)
		for rule_v in _as_arr(ed.get("art_tag_grant")):
			if rule_v is Dictionary:
				var rd: Dictionary = rule_v as Dictionary
				for rt_v in _as_arr(rd.get("add_tags")):
					if rt_v != null:
						etags |= int(tag_bits.get(str(rt_v).strip_edges().to_lower(), 0))
				var also_raw: Variant = rd.get("also_element", "")
				var also_el: String = (str(also_raw).strip_edges().to_lower() if also_raw != null else "")
				if also_el != "":
					etags |= int(tag_bits.get(also_el, 0))
		effs_out[ename] = {
			"flags": eflags,
			"extra_tags": etags,
			"closed_mask": closed_mask,
			"only_tag": only_tg,
			"protect_counter": prot_ctr,
			"has_reserve": has_res,
			"req_art_ids": req_aids,
			"block_shield": _SHIELD_BLOCKING_KEYSTONES.has(ename),
		}
	var has_sets: bool = gd.registry != null and gd.registry.has_file("items_sets")
	var sets_data: Dictionary = gd.file("items_sets") if has_sets else {}
	var built := {
		"_wr": weakref(gd), "clib": clib, "cfx": cfx, "ceng": ceng, "arts": arts_out, "effects": effs_out,
		"lib_items": _as_dict(clib.get("items")), "lib_bases": _as_dict(clib.get("bases")),
		"lib_tech_effects": _as_dict(clib.get("tech_effects")), "scope_el": scope_el,
		"sets_min_pcs": int(_as_dict(sets_data.get("constants")).get("set_bonus_min_pieces", 2)) if has_sets else 99,
		"sets_list": _as_arr(sets_data.get("sets")) if has_sets else [],
	}
	_prune_id_cache(_alloc_lib_cache)
	_alloc_lib_cache[gid] = built
	return built


static func _tree_alloc_meta(tree: DaoDoTree) -> Dictionary:
	if tree == null:
		return {"n_nodes": 0, "ks": {}, "info": {}, "notable_cl": {}}
	var tid: int = tree.get_instance_id()
	var n_nodes: int = tree.nodes.size()
	var hit: Variant = _tree_alloc_cache.get(tid, null)
	if hit is Dictionary and (hit as Dictionary).get("_wr") is WeakRef and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), tree) and int((hit as Dictionary).get("n_nodes", -1)) == n_nodes:
		return hit as Dictionary
	var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
	var ks: Dictionary = {}; var info: Dictionary = {}; var notable_cl: Dictionary = {}
	for raw_nid in tree.nodes:
		var nd_v: Variant = tree.nodes[raw_nid]
		if not (nd_v is Dictionary):
			continue
		var nd: Dictionary = nd_v as Dictionary
		var nid: int = int(raw_nid)
		var kind_s: String = str(nd.get("kind", ""))
		if kind_s == "keystone":
			ks[nid] = true
		elif kind_s == "notable" and nd.get("cluster", null) != null:
			var cl_id: int = int(nd["cluster"])
			if DaoDoMastery.cluster_group(tree, cl_id) != "":
				notable_cl[nid] = str(cl_id)
		var eff_short: String = ""
		if nd.has("effect"):
			var raw_ef: Variant = nd["effect"]
			var ename: String = str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef)
			eff_short = ename.split(" (")[0].strip_edges()
		var block_v: float = 0.0
		var evade_v: float = 0.0
		var conv: Array = []
		var stack_tags: int = 0
		var mods_v: Variant = nd.get("mods", null)
		if mods_v is Array:
			for m_v in mods_v as Array:
				if not (m_v is Dictionary):
					continue
				var md: Dictionary = m_v as Dictionary
				var st_k: String = str(md.get("stat", ""))
				if st_k == "block_rating" or st_k == "block_pct":
					var sc_v: Variant = md.get("scope", null)
					if not (sc_v is Array) or (sc_v as Array).is_empty():
						block_v += float(md.get("value", 0.0))
				elif st_k == "evade_pct":
					var sc_v2: Variant = md.get("scope", null)
					if not (sc_v2 is Array) or (sc_v2 as Array).is_empty():
						evade_v += float(md.get("value", 0.0))
				elif st_k == "convert_pct":
					var sc_v3: Variant = md.get("scope", null)
					if sc_v3 is Array:
						var cval: float = float(md.get("value", 0.0))
						for raw_s in sc_v3 as Array:
							var ss: String = str(raw_s).strip_edges().to_lower()
							if ss.begins_with("physical>"):
								conv.append([ss.substr(9), cval])
				elif st_k == "stack_grant":
					var sc_v4: Variant = md.get("scope", null)
					if sc_v4 is Array:
						for raw_s in sc_v4 as Array:
							var tl: String = str(raw_s).strip_edges().to_lower()
							stack_tags |= int(tag_bits.get(tl, 0))
		if eff_short != "" or block_v != 0.0 or evade_v != 0.0 or not conv.is_empty() or stack_tags != 0:
			info[nid] = [eff_short, block_v, evade_v, conv, stack_tags]
	_prune_id_cache(_tree_alloc_cache)
	var built := {"_wr": weakref(tree), "n_nodes": n_nodes, "ks": ks, "info": info, "notable_cl": notable_cl}
	_tree_alloc_cache[tid] = built
	return built


func _build_alloc_profile_core(
	techniques: Dictionary,
	main_tech: String,
	second_tech: String,
	aux_tech: Array,
	equipped: Array,
	gear_specs: Array,
	tree_nodes: Array,
	beasts_count: int,
	colonies_count: int,
	diagram: Dictionary,
	skills: Dictionary,
	is_authored_cast: bool,
	realm_index: int = 0,
	allow_synergy_ks: bool = false
) -> PackedInt64Array:
	var meta: Dictionary = _alloc_lib_meta(_gd)
	var arts_meta: Dictionary = meta["arts"] as Dictionary
	var effs_meta: Dictionary = meta["effects"] as Dictionary
	var lib_items: Dictionary = meta["lib_items"] as Dictionary
	var lib_bases: Dictionary = meta["lib_bases"] as Dictionary
	var lib_tech_effects: Dictionary = meta["lib_tech_effects"] as Dictionary
	var scope_el: Dictionary = meta["scope_el"] as Dictionary
	var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
	var el_mask_all: int = _NativeDaoDoAllocator.ELEMENT_TAG_MASK

	var st := {"active_tags": 0, "dmg_tags": 0, "art_els": 0, "agg_af": 0, "closed_flags": 0, "art_count": 0, "sword_art_count": 0, "heal_art_count": 0, "has_phys_art": false, "has_phys_dmg_art": false, "has_shield_gear": false, "has_ward": false, "has_reserve": false, "block_inv": 0.0, "evade_inv": 0.0}
	var art_entries: Array = []
	var conv_phys_to_el: Dictionary = {}
	var seen_arts: Dictionary = {}
	var seen_effs: Dictionary = {}

	# 3 (combined pass): Already-open tree nodes (keystone count + effects/mods via precomputed O(1) tree table)
	var init_ks_count: int = 0
	if _tree != null and not tree_nodes.is_empty():
		var tmeta: Dictionary = _tree_alloc_meta(_tree)
		var ks_set: Dictionary = tmeta["ks"] as Dictionary
		var ninfo: Dictionary = tmeta["info"] as Dictionary
		for raw_nid in tree_nodes:
			var nid: int = int(raw_nid)
			if ks_set.has(nid):
				init_ks_count += 1
			var ni_v: Variant = ninfo.get(nid, null)
			if ni_v != null:
				var ni: Array = ni_v as Array
				var esh: String = ni[0] as String
				if esh != "" and not seen_effs.has(esh):
					var emd_v: Variant = effs_meta.get(esh, null)
					if emd_v is Dictionary:
						seen_effs[esh] = true
						var emd: Dictionary = emd_v as Dictionary
						st["agg_af"] = int(st["agg_af"]) | int(emd["flags"])
						st["active_tags"] = int(st["active_tags"]) | int(emd["extra_tags"])
						st["closed_flags"] = int(st["closed_flags"]) | int(emd.get("closed_mask", 0))
						if bool(emd["has_reserve"]):
							st["has_reserve"] = true
				st["block_inv"] = float(st["block_inv"]) + float(ni[1])
				st["evade_inv"] = float(st["evade_inv"]) + float(ni[2])
				var c_arr: Array = ni[3] as Array
				if not c_arr.is_empty():
					for cp in c_arr:
						var cpa: Array = cp as Array
						var tgt_k: String = cpa[0] as String
						conv_phys_to_el[tgt_k] = float(conv_phys_to_el.get(tgt_k, 0.0)) + float(cpa[1])
				st["active_tags"] = int(st["active_tags"]) | int(ni[4])

	var comp_total: int = beasts_count + colonies_count
	var pflags: int = _NativeDaoDoAllocator.PROF_ACTIVE
	if is_authored_cast:
		pflags |= (_NativeDaoDoAllocator.PROF_LIMIT_ONE_KEYSTONE | _NativeDaoDoAllocator.PROF_BOOST_SYNERGY_KS) if (allow_synergy_ks and realm_index >= 2 and init_ks_count == 0) else _NativeDaoDoAllocator.PROF_FORBID_KEYSTONES
	else:
		pflags |= _NativeDaoDoAllocator.PROF_LIMIT_ONE_KEYSTONE | (_NativeDaoDoAllocator.PROF_BOOST_SYNERGY_KS if (realm_index >= 2 and init_ks_count == 0) else 0)
	if comp_total > 1: pflags |= _NativeDaoDoAllocator.PROF_MULTI_COMPANION
	if comp_total > 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_COMPANION

	var add_art := func(aid: String, extra_el_bit: int = 0) -> void:
		if aid == "" or seen_arts.has(aid) or not arts_meta.has(aid): return
		seen_arts[aid] = true; st["art_count"] = int(st["art_count"]) + 1
		var am: Dictionary = arts_meta[aid] as Dictionary
		var tm: int = int(am["tags_mask"]) | extra_el_bit
		var em: int = int(am["el_mask"]) | (extra_el_bit & el_mask_all)
		var af: int = int(am["flags"]); var is_d: bool = bool(am["is_damaging"]); var is_p: bool = bool(am["is_phys"])
		art_entries.append({"mask": tm, "is_dmg": is_d, "is_phys": is_p})
		st["active_tags"] = int(st["active_tags"]) | tm; st["art_els"] = int(st["art_els"]) | em; st["agg_af"] = int(st["agg_af"]) | af
		if is_d:
			st["dmg_tags"] = int(st["dmg_tags"]) | tm
			if is_p: st["has_phys_dmg_art"] = true
		if is_p: st["has_phys_art"] = true
		if (af & _AF_SWORD) != 0: st["sword_art_count"] = int(st["sword_art_count"]) + 1
		if (af & _AF_HEAL) != 0: st["heal_art_count"] = int(st["heal_art_count"]) + 1

	var add_eff := func(raw_ef: Variant) -> void:
		var short: String = (str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef)).split(" (")[0].strip_edges()
		if short == "" or seen_effs.has(short) or not effs_meta.has(short): return
		seen_effs[short] = true; var emd: Dictionary = effs_meta[short] as Dictionary
		st["agg_af"] = int(st["agg_af"]) | int(emd["flags"]); st["active_tags"] = int(st["active_tags"]) | int(emd["extra_tags"])
		st["closed_flags"] = int(st["closed_flags"]) | int(emd.get("closed_mask", 0))
		if bool(emd["has_reserve"]): st["has_reserve"] = true

	var scan_mod_line := func(st_k: String, val: float, sc: Array) -> void:
		if st_k == "block_rating" or st_k == "block_pct":
			if sc.is_empty(): st["block_inv"] = float(st["block_inv"]) + val
		elif st_k == "evade_pct":
			if sc.is_empty(): st["evade_inv"] = float(st["evade_inv"]) + val
		elif st_k == "convert_pct":
			for raw_s in sc:
				var ss: String = str(raw_s).strip_edges().to_lower()
				if ss.begins_with("physical>"): var tgt: String = ss.substr(9); conv_phys_to_el[tgt] = float(conv_phys_to_el.get(tgt, 0.0)) + val
		elif st_k == "stack_grant":
			for raw_s in sc: st["active_tags"] = int(st["active_tags"]) | int(tag_bits.get(str(raw_s).strip_edges().to_lower(), 0))

	# 1. Slotted techniques
	var slotted_keys: Array = []
	if main_tech != "": slotted_keys.append(main_tech)
	if second_tech != "" and second_tech != main_tech: slotted_keys.append(second_tech)
	for ax_v in aux_tech:
		var ax: String = str(ax_v)
		if ax != "" and not slotted_keys.has(ax): slotted_keys.append(ax)
	for tk in slotted_keys:
		var e_v: Variant = techniques.get(tk, null)
		if not (e_v is Dictionary): continue
		var e: Dictionary = e_v as Dictionary; var def_d: Dictionary = _as_dict(e.get("def"))
		if def_d.is_empty(): continue
		var layer: int = int(e.get("layer", 1))
		for ab_v in _as_arr(def_d.get("abilities")):
			if ab_v is Dictionary and layer >= int((ab_v as Dictionary).get("unlock_layer", 1)): add_art.call(str((ab_v as Dictionary).get("ability_id", "")), 0)
		var te_list: Array = _as_arr(def_d.get("effects"))
		if te_list.is_empty(): te_list = _as_arr(lib_tech_effects.get(str(def_d.get("tech_id", tk))))
		for ef_v in te_list:
			if ef_v is Dictionary and layer < int((ef_v as Dictionary).get("unlock_layer", 1)): continue
			add_eff.call(ef_v)
		for pl_v in _as_arr(def_d.get("passives")):
			if pl_v is Dictionary: var pl: Dictionary = pl_v as Dictionary; scan_mod_line.call(str(pl.get("key", pl.get("stat", ""))), float(pl.get("value", 0.0)), _as_arr(pl.get("scope")))

	# 2. Equipped gear + optional pre-equip CastBuilds gear_specs
	var worn_named: Array = []
	var gear_count: int = 0
	var gear_iter_named: Array = []
	var gear_iter_rolled: Array = []
	if _db != null and not equipped.is_empty():
		var items_tbl: Dictionary = _db.table_view("items")
		for raw_iid in equipped:
			var it_v: Variant = items_tbl.get(raw_iid as String if raw_iid is String else str(raw_iid), null)
			if not (it_v is Dictionary):
				continue
			var it: Dictionary = it_v as Dictionary
			gear_count += 1
			var named_v: Variant = it.get("named", null)
			if named_v != null and str(named_v) != "":
				gear_iter_named.append(str(named_v))
			else:
				var bk: String = str(it.get("base", ""))
				var rel: String = str(it.get("element", it.get("el", "")))
				gear_iter_rolled.append([bk, rel])
	for gs_v in gear_specs:
		if not (gs_v is Dictionary):
			continue
		var gs: Dictionary = gs_v as Dictionary
		gear_count += 1
		if gs.has("named"):
			var gn: String = str(gs.get("named", ""))
			if gn != "":
				gear_iter_named.append(gn)
		else:
			gear_iter_rolled.append([str(gs.get("base", "")), str(gs.get("element", ""))])

	var process_named := func(named: String) -> void:
		if named == "":
			return
		worn_named.append(named)
		var it_lib: Dictionary = _as_dict(lib_items.get(named))
		var it_def: Dictionary = _gd.named_item(named)
		if str(it_def.get("base", "")) == "thuan":
			st["has_shield_gear"] = true
			st["has_ward"] = true
		for raw_aid in _as_arr(it_lib.get("arts")):
			add_art.call(str(raw_aid), 0)
		if not _as_arr(it_lib.get("wards")).is_empty() or not _as_arr(it_def.get("wards")).is_empty():
			st["has_ward"] = true
		if not _as_arr(it_lib.get("reserve_arts")).is_empty() or not _as_arr(it_def.get("reserve_arts")).is_empty():
			st["has_reserve"] = true
		for ef_v in _as_arr(it_lib.get("effects")):
			add_eff.call(ef_v)
		for ef_v in _as_arr(it_def.get("effects")):
			add_eff.call(ef_v)
		for m_v in _as_arr(it_def.get("modifiers")):
			if m_v is Dictionary:
				var md: Dictionary = m_v as Dictionary
				scan_mod_line.call(str(md.get("key", md.get("stat", ""))), float(md.get("value", 0.0)), _as_arr(md.get("scope")))

	var process_rolled := func(base_k: String, raw_el: String) -> void:
		if base_k == "thuan":
			st["has_shield_gear"] = true
			st["has_ward"] = true
		var b: Dictionary = _as_dict(lib_bases.get(base_k))
		var roles: Array = _as_arr(b.get("roles"))
		var common_art: String = str(b.get("common_art", ""))
		if roles.has("weapon") and common_art != "":
			var el_l: String = raw_el.strip_edges().to_lower()
			var eng_el: String = str(scope_el.get(el_l, el_l))
			var eb: int = int(tag_bits.get(eng_el, 0))
			add_art.call(common_art, eb)
		if b.get("common_ward", null) != null and not roles.is_empty() and str(roles[0]) in ["body_gear", "ward_gear"]:
			st["has_ward"] = true

	for named in gear_iter_named:
		process_named.call(str(named))
	for rpair in gear_iter_rolled:
		var rp: Array = rpair as Array
		process_rolled.call(str(rp[0]), str(rp[1]))
	st["gear_count"] = gear_count

	var has_active_set: bool = false
	var sets_list: Array = meta["sets_list"] as Array
	if worn_named.size() >= 2 and not sets_list.is_empty():
		var min_pcs: int = int(meta["sets_min_pcs"])
		var wn_set: Dictionary = {}
		for wn in worn_named: wn_set[str(wn)] = true
		for s_v in sets_list:
			if not (s_v is Dictionary): continue
			var sd: Dictionary = s_v as Dictionary; var matched_n: int = 0
			for pc in _as_arr(sd.get("pieces")):
				if wn_set.has(str(pc)): matched_n += 1
			if matched_n < min_pcs: continue
			has_active_set = true
			for bn_v in _as_arr(sd.get("bonuses")):
				if bn_v is Dictionary and matched_n >= int((bn_v as Dictionary).get("pieces", 99)):
					var bn: Dictionary = bn_v as Dictionary
					if bn.get("effect", null) != null: add_eff.call(bn["effect"])
					for bm_v in _as_arr(bn.get("modifiers")):
						if bm_v is Dictionary:
							var bmd: Dictionary = bm_v as Dictionary
							scan_mod_line.call(str(bmd.get("key", bmd.get("stat", ""))), float(bmd.get("value", 0.0)), _as_arr(bmd.get("scope")))

	_last_alloc_snap = [pflags, st, art_entries, conv_phys_to_el, has_active_set, init_ks_count]
	return _pack_alloc_profile(pflags, st, art_entries, conv_phys_to_el, tag_bits, diagram, skills, has_active_set)

func _pack_alloc_profile(pflags: int, st: Dictionary, art_entries: Array, conv_phys_to_el: Dictionary, tag_bits: Dictionary, diagram: Dictionary, skills: Dictionary, has_active_set: bool) -> PackedInt64Array:
	var active_tags: int = int(st["active_tags"]); var dmg_tags: int = int(st["dmg_tags"]); var art_els: int = int(st["art_els"]); var agg_af: int = int(st["agg_af"]); var art_count: int = int(st["art_count"])
	var conv_el_bits: int = 0
	if bool(st["has_phys_art"]) and not conv_phys_to_el.is_empty():
		for tgt_k in conv_phys_to_el:
			if float(conv_phys_to_el[tgt_k]) >= 15.0 - 1e-9:
				var tb_c: int = int(tag_bits.get(str(tgt_k), 0))
				conv_el_bits |= tb_c; active_tags |= tb_c
				if bool(st["has_phys_dmg_art"]): dmg_tags |= tb_c
	pflags |= int(st["closed_flags"])
	if art_count > 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_BUILD_ARTS
	if (agg_af & _AF_SUMMON) != 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_COMPANION
	if (agg_af & _AF_HEAL) != 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_HEAL
	if (agg_af & _AF_CURSE) != 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_CURSE
	if (agg_af & _AF_STATUS) != 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_STATUS
	if bool(st["has_ward"]) or (agg_af & _AF_WARD) != 0: pflags |= _NativeDaoDoAllocator.PROF_HAS_WARD
	if bool(st["has_reserve"]): pflags |= _NativeDaoDoAllocator.PROF_HAS_RESERVE
	if bool(st["has_shield_gear"]) or float(st["block_inv"]) >= 10.0: pflags |= _NativeDaoDoAllocator.PROF_KS_NO_BLOCK
	if float(st["evade_inv"]) >= 10.0: pflags |= _NativeDaoDoAllocator.PROF_KS_NO_EVADE
	if (agg_af & _AF_HP_COST) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_HP_COST
	if int(st.get("gear_count", 0)) >= 3: pflags |= _NativeDaoDoAllocator.PROF_KS_HEAVY_GEAR
	if (agg_af & _AF_EXPOSED) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_EXPOSED
	if (agg_af & _AF_BURN) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_BURN
	if (agg_af & _AF_WOOD_BUFF) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_WOOD_BUFF
	if (agg_af & _AF_WOOD_DEBUFF) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_WOOD_DEBUFF
	if (agg_af & _AF_WATER_BUFF) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_WATER_BUFF
	if (agg_af & (_AF_WATER_BUFF | _AF_WATER_DEBUFF)) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_WATER_STACK
	if (agg_af & _AF_ICE) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_ICE
	if art_count > 0 and int(st["sword_art_count"]) == art_count: pflags |= _NativeDaoDoAllocator.PROF_KS_ALL_SWORD
	if (agg_af & _AF_TALISMAN) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_TALISMAN
	if (agg_af & _AF_SONG) != 0: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_SONG
	if not diagram.is_empty(): pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_FORMATION
	var dan_v: Variant = skills.get("dan_dao", 0)
	var dan_lv: int = int((dan_v as Dictionary).get("level", 0)) if dan_v is Dictionary else int(dan_v)
	if (active_tags & _NativeDaoDoAllocator.TAG_PILL) != 0 or dan_lv >= 5: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_PILL
	if has_active_set: pflags |= _NativeDaoDoAllocator.PROF_KS_HAS_SET
	if int(st["heal_art_count"]) >= 2: pflags |= _NativeDaoDoAllocator.PROF_KS_HEAVY_HEAL
	if art_count > 4: pflags |= _NativeDaoDoAllocator.PROF_KS_MANY_ARTS
	var n_ae: int = art_entries.size()
	var prof := PackedInt64Array(); prof.resize(5 + n_ae)
	prof[0] = pflags; prof[1] = active_tags; prof[2] = dmg_tags; prof[3] = art_els; prof[4] = n_ae
	for i_ae in n_ae:
		var ae: Dictionary = art_entries[i_ae] as Dictionary
		prof[5 + i_ae] = ((int(ae["mask"]) | (conv_el_bits if bool(ae["is_phys"]) else 0)) & 0xFFFFFFFF) | ((1 << 32) if bool(ae["is_dmg"]) else 0)
	return prof


func _build_alloc_profile_from_char(c: Character, alloc_opts: Dictionary = {}) -> PackedInt64Array:
	var is_cast: bool = bool(alloc_opts.get("is_authored_cast", false))
	if not is_cast and not alloc_opts.has("is_authored_cast") and _db != null and c.id != "":
		var rec: Dictionary = _db.peek_record("people", c.id)
		if not rec.is_empty():
			is_cast = _is_rec_authored_cast(rec)
	var gear_specs: Array = _as_arr(alloc_opts.get("gear_specs"))
	var b_cnt: int = maxi(c.beasts.size(), int(alloc_opts.get("beast_count", 0)))
	var allow_syn_ks: bool = bool(alloc_opts.get("allow_synergistic_keystone", false))
	return _build_alloc_profile_core(
		c.techniques,
		c.main_tech,
		c.second_tech,
		c.aux_tech,
		c.equipped,
		gear_specs,
		c.tree_nodes,
		b_cnt,
		c.insect_colonies.size(),
		c.diagram,
		c.skills,
		is_cast,
		c.realm_index,
		allow_syn_ks
	)


func _apply_tn_delta(tn_arr: Array, from_i: int, st: Dictionary, conv: Dictionary, meta: Dictionary) -> bool:
	var effs_meta: Dictionary = meta["effects"] as Dictionary; var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
	for ti in range(from_i, tn_arr.size()):
		var nd: Dictionary = _tree.node(int(tn_arr[ti]))
		if nd.is_empty(): continue
		if str(nd.get("kind", "")) == "keystone": return false
		if nd.has("effect"):
			var raw_ef: Variant = nd["effect"]
			var short: String = (str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef)).split(" (")[0].strip_edges()
			if short != "" and effs_meta.has(short):
				var emd: Dictionary = effs_meta[short] as Dictionary
				st["agg_af"] = int(st["agg_af"]) | int(emd["flags"]); st["active_tags"] = int(st["active_tags"]) | int(emd["extra_tags"])
				st["closed_flags"] = int(st["closed_flags"]) | int(emd.get("closed_mask", 0))
				if bool(emd["has_reserve"]): st["has_reserve"] = true
		for m_v in _as_arr(nd.get("mods")):
			if not (m_v is Dictionary): continue
			var md: Dictionary = m_v as Dictionary; var st_k: String = str(md.get("stat", "")); var val: float = float(md.get("value", 0.0)); var sc: Array = _as_arr(md.get("scope"))
			if st_k == "block_rating" or st_k == "block_pct":
				if sc.is_empty(): st["block_inv"] = float(st["block_inv"]) + val
			elif st_k == "evade_pct":
				if sc.is_empty(): st["evade_inv"] = float(st["evade_inv"]) + val
			elif st_k == "convert_pct":
				for raw_s in sc:
					var ss: String = str(raw_s).strip_edges().to_lower()
					if ss.begins_with("physical>"): var tgt: String = ss.substr(9); conv[tgt] = float(conv.get(tgt, 0.0)) + val
			elif st_k == "stack_grant":
				for raw_s in sc: st["active_tags"] = int(st["active_tags"]) | int(tag_bits.get(str(raw_s).strip_edges().to_lower(), 0))
	return true


func _build_alloc_profile_from_rec(rec: Dictionary, allow_synergy_ks: bool = true) -> PackedInt64Array:
	var pid: String = str(rec.get("id", "")); var eq_arr: Array = _as_arr(rec.get("equipped")); var tn_arr: Array = _as_arr(rec.get("tree_nodes"))
	var techs_d: Dictionary = _as_dict(rec.get("techniques")); var mk: String = str(rec.get("main_tech", "")) if rec.get("main_tech") != null else ""
	var sk2: String = str(rec.get("second_tech", "")) if rec.get("second_tech") != null else ""; var aux_arr: Array = _as_arr(rec.get("aux_tech"))
	var diag_d: Dictionary = _as_dict(rec.get("diagram")); var skills_d: Dictionary = _as_dict(rec.get("skills"))
	var realm_i: int = int(rec.get("realm_index", 0)); var is_auth: bool = _is_rec_authored_cast(rec)
	var b_cnt: int = _arr_len(rec.get("beasts")); var c_cnt: int = _arr_len(rec.get("insect_colonies"))
	var dan_v: Variant = skills_d.get("dan_dao", 0); var dan_lv: int = int((dan_v as Dictionary).get("level", 0)) if dan_v is Dictionary else int(dan_v)
	var l_sig: int = (int(_as_dict(techs_d.get(mk)).get("layer", 0)) * 97 + int(_as_dict(techs_d.get(sk2)).get("layer", 0))) if techs_d.size() > 0 else 0
	for ax in aux_arr: l_sig = l_sig * 31 + int(_as_dict(techs_d.get(str(ax))).get("layer", 0))
	var can_cache: bool = _db != null and _gd != null and pid != ""
	var db_id: int = _db.get_instance_id() if can_cache else 0; var gid: int = _gd.get_instance_id() if can_cache else 0
	var tid: int = _tree.get_instance_id() if _tree != null else 0; var items_tbl: Dictionary = _db.table_view("items") if can_cache else {}
	if can_cache:
		var ap_sub: Variant = _alloc_prof_by_db.get(db_id)
		if ap_sub is Dictionary and (ap_sub as Dictionary).has(pid):
			var ce: Array = (ap_sub as Dictionary)[pid] as Array; var tn_prev: PackedInt32Array = ce[15] as PackedInt32Array
			var eq_ok: bool = (ce[13] as Array).size() == eq_arr.size()
			if eq_ok:
				for i in eq_arr.size():
					if (ce[13] as Array)[i] != eq_arr[i] or not is_same(items_tbl.get(eq_arr[i], null), (ce[14] as Array)[i]): eq_ok = false; break
			if eq_ok and int(ce[0]) == gid and int(ce[1]) == tid and int(ce[2]) == realm_i and bool(ce[3]) == is_auth and bool(ce[4]) == allow_synergy_ks and int(ce[5]) == b_cnt and int(ce[6]) == c_cnt and str(ce[7]) == str(diag_d.get("id", "")) and int(ce[8]) == dan_lv and is_same(ce[9], techs_d) and int(ce[10]) == techs_d.size() and str(ce[11]) == mk and str(ce[12]) == sk2 and (ce[16] as Array) == aux_arr and int(ce[17]) == l_sig and tn_arr.size() >= tn_prev.size():
				var pref_ok: bool = true
				for i in tn_prev.size():
					if int(tn_arr[i]) != tn_prev[i]: pref_ok = false; break
				if pref_ok:
					if tn_arr.size() == tn_prev.size(): return ce[18] as PackedInt64Array
					var snap: Array = ce[19] as Array
					if _tree != null and not snap.is_empty() and _apply_tn_delta(tn_arr, tn_prev.size(), snap[1] as Dictionary, snap[3] as Dictionary, _alloc_lib_meta(_gd)):
						var dprof: PackedInt64Array = _pack_alloc_profile(int(snap[0]), snap[1] as Dictionary, snap[2] as Array, snap[3] as Dictionary, _NativeDaoDoAllocator.TAG_BITS, diag_d, skills_d, bool(snap[4]))
						var tn_pk2 := PackedInt32Array(); tn_pk2.resize(tn_arr.size())
						for i in tn_arr.size(): tn_pk2[i] = int(tn_arr[i])
						ce[15] = tn_pk2; ce[18] = dprof; return dprof
	_last_alloc_snap = []
	var prof: PackedInt64Array = _build_alloc_profile_core(techs_d, mk, sk2, aux_arr, eq_arr, [], tn_arr, b_cnt, c_cnt, diag_d, skills_d, is_auth, realm_i, allow_synergy_ks)
	if can_cache:
		var eq_refs: Array = []; eq_refs.resize(eq_arr.size())
		for i in eq_arr.size(): eq_refs[i] = items_tbl.get(eq_arr[i], null)
		var tn_pk := PackedInt32Array(); tn_pk.resize(tn_arr.size())
		for i in tn_arr.size(): tn_pk[i] = int(tn_arr[i])
		var sub_d: Variant = _alloc_prof_by_db.get(db_id)
		if not (sub_d is Dictionary): _prune_id_cache(_alloc_prof_by_db, 64, false); sub_d = {}; _alloc_prof_by_db[db_id] = sub_d
		(sub_d as Dictionary)[pid] = [gid, tid, realm_i, is_auth, allow_synergy_ks, b_cnt, c_cnt, str(diag_d.get("id", "")), dan_lv, techs_d, techs_d.size(), mk, sk2, eq_arr.duplicate(), eq_refs, tn_pk, aux_arr.duplicate(), l_sig, prof, _last_alloc_snap]
	return prof


## Đạo Đồ rule 5 (Computational budget; npc-builds.md Rules 5a-d, Formula F3): spends [param c]'s points greedily
## from its open nodes. Every reachable node is scored once when first seen: its kind's `tree_kind_scores` entry,
## times `tree_focus_weight` when it lies in a land of [param focus] (including `AREA_CHAOS` when `hon_don` is in
## focus, or a road granting a focus id), times `DaoDoTree.node_scale` (cached per area key and invalidated on any
## road purity grant or Chaos gate flip), plus a jitter draw scaled by `tree_score_jitter`. Gated Chaos nodes are
## parked as IDs only and scored lazily upon unparking. Nodes below `cap_realm_min`, `npc: false` Effects, and
## mutually exclusive Capabilities (#16/#17) are permanently skipped. Enforces deterministic `tree_alloc_max_pops`
## and optional wall-clock `tree_alloc_budget_ms` (disabled when `<= 0.0`, or overridden via [param budget_ms_override]).
## [param stats] gets {pushes, pops, scans, budget_exceeded} (AC-KMD-55: no rescan of the frontier per point).
func allocate(
	c: Character,
	rng: RandomNumberGenerator,
	focus: Array,
	stats: Dictionary = {},
	budget_ms_override: float = NAN,
	alloc_opts: Dictionary = {}
) -> void:
	var profile: PackedInt64Array = _build_alloc_profile_from_char(c, alloc_opts)
	if not force_gdscript_allocator and _NativeDaoDoAllocator.is_available():
		if _NativeDaoDoAllocator.allocate(_gd, _tree, c, rng, focus, stats, budget_ms_override, profile):
			if bool(stats.get("budget_exceeded", false)):
				alloc_timeout_count += 1
			_allocate_masteries(c, _gd, _tree)
			return
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var scores: Dictionary = cfg.tree_kind_scores
	var focus_w: float = float(cfg.tree_focus_weight)
	var jitter: float = float(cfg.get("tree_score_jitter", 0.5))
	var budget_ms: float = (
		float(cfg.get("tree_alloc_budget_ms", 50.0)) if is_nan(budget_ms_override) else budget_ms_override
	)
	var use_wall_budget: bool = budget_ms > 0.0
	var budget_usec: int = int(budget_ms * 1000.0) if use_wall_budget else 0
	var max_pops: int = maxi(0, int(cfg.get("tree_alloc_max_pops", 2000)))
	var start_usec: int = Time.get_ticks_usec() if use_wall_budget else 0
	var rmin: int = int(_gd.tree_config().cap_realm_min)
	var eff_lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	var has_chaos_focus: bool = focus.has(DaoDoTree.CHAOS)
	var prof_flags: int = int(profile[0]) if profile.size() >= 1 else 0
	var active_tags: int = int(profile[1]) if profile.size() >= 2 else 0
	var dmg_tags: int = int(profile[2]) if profile.size() >= 3 else 0
	var art_els: int = int(profile[3]) if profile.size() >= 4 else 0
	var n_art_entries: int = maxi(0, mini(int(profile[4]), profile.size() - 5)) if profile.size() >= 5 else 0
	var prof_active: bool = (prof_flags & _NativeDaoDoAllocator.PROF_ACTIVE) != 0
	var forbid_ks: bool = prof_active and (prof_flags & _NativeDaoDoAllocator.PROF_FORBID_KEYSTONES) != 0
	var limit_one_ks: bool = prof_active and (prof_flags & _NativeDaoDoAllocator.PROF_LIMIT_ONE_KEYSTONE) != 0
	var boost_synergy_ks: bool = prof_active and (prof_flags & _NativeDaoDoAllocator.PROF_BOOST_SYNERGY_KS) != 0
	var multi_comp: bool = (prof_flags & _NativeDaoDoAllocator.PROF_MULTI_COMPANION) != 0
	var has_build_arts: bool = prof_active and (prof_flags & _NativeDaoDoAllocator.PROF_HAS_BUILD_ARTS) != 0
	var owned_mech: int = 0
	var closed_nstat: int = 0
	if prof_active:
		if (prof_flags & _NativeDaoDoAllocator.PROF_HAS_COMPANION) != 0:
			owned_mech |= _NativeDaoDoAllocator.MECH_COMPANION
		if (prof_flags & _NativeDaoDoAllocator.PROF_HAS_HEAL) != 0:
			owned_mech |= _NativeDaoDoAllocator.MECH_HEAL
		if (prof_flags & _NativeDaoDoAllocator.PROF_HAS_CURSE) != 0:
			owned_mech |= _NativeDaoDoAllocator.MECH_CURSE
		if (prof_flags & _NativeDaoDoAllocator.PROF_HAS_STATUS) != 0:
			owned_mech |= _NativeDaoDoAllocator.MECH_STATUS
		if (prof_flags & _NativeDaoDoAllocator.PROF_HAS_WARD) != 0:
			owned_mech |= _NativeDaoDoAllocator.MECH_WARD
		if (prof_flags & _NativeDaoDoAllocator.PROF_HAS_RESERVE) != 0:
			owned_mech |= _NativeDaoDoAllocator.MECH_RESERVE
		if (prof_flags & _NativeDaoDoAllocator.PROF_CLOSED_BLOCK) != 0:
			closed_nstat |= _NativeDaoDoAllocator.NSTAT_BLOCK
		if (prof_flags & _NativeDaoDoAllocator.PROF_CLOSED_EVADE) != 0:
			closed_nstat |= _NativeDaoDoAllocator.NSTAT_EVADE
		if (prof_flags & _NativeDaoDoAllocator.PROF_CLOSED_CRIT) != 0:
			closed_nstat |= _NativeDaoDoAllocator.NSTAT_CRIT
		if (prof_flags & _NativeDaoDoAllocator.PROF_CLOSED_WARD) != 0:
			closed_nstat |= _NativeDaoDoAllocator.NSTAT_WARD
		if (prof_flags & _NativeDaoDoAllocator.PROF_CLOSED_HEAL) != 0:
			closed_nstat |= _NativeDaoDoAllocator.NSTAT_HEAL
		if (prof_flags & _NativeDaoDoAllocator.PROF_CLOSED_ART_SPEED) != 0:
			closed_nstat |= _NativeDaoDoAllocator.NSTAT_ART_SPEED
	var smod_matches := func(req_m: int, is_atk: bool) -> bool:
		if req_m == 0:
			return true
		if (req_m & (req_m - 1)) == 0 or n_art_entries == 0:
			var tgt_m: int = dmg_tags if is_atk else active_tags
			return (tgt_m & req_m) == req_m
		for i_ae in n_art_entries:
			var v_ae: int = int(profile[5 + i_ae])
			if is_atk and ((v_ae >> 32) & 1) == 0:
				continue
			if ((v_ae & 0xFFFFFFFF) & req_m) == req_m:
				return true
		return false
	var cls: Dictionary = _NativeDaoDoAllocator.classify_tree_cached(_tree) if prof_active else {}
	var id_to_idx: Dictionary = cls.get("id_to_idx", {}) as Dictionary
	var node_mech_req: PackedByteArray = cls.get("node_mech_req", PackedByteArray()) as PackedByteArray
	var node_stat_flags: PackedByteArray = cls.get("node_stat_flags", PackedByteArray()) as PackedByteArray
	var smod_offsets: PackedInt32Array = cls.get("smod_offsets", PackedInt32Array()) as PackedInt32Array
	var smod_req_masks: PackedInt32Array = cls.get("smod_req_masks", PackedInt32Array()) as PackedInt32Array
	var smod_is_atk: PackedByteArray = cls.get("smod_is_atk", PackedByteArray()) as PackedByteArray
	var ks_flags: PackedByteArray = cls.get("ks_flags", PackedByteArray()) as PackedByteArray
	var ks_forbid_prof: PackedInt64Array = cls.get("ks_forbid_prof", PackedInt64Array()) as PackedInt64Array
	var ks_req_prof: PackedInt64Array = cls.get("ks_req_prof", PackedInt64Array()) as PackedInt64Array
	var ks_forbid_el: PackedInt32Array = cls.get("ks_forbid_el", PackedInt32Array()) as PackedInt32Array
	var ks_req_el: PackedInt32Array = cls.get("ks_req_el", PackedInt32Array()) as PackedInt32Array
	var ks_req_tag: PackedInt32Array = cls.get("ks_req_tag", PackedInt32Array()) as PackedInt32Array

	var init_ks: int = 0
	for a in c.tree_nodes:
		if str(_tree.node(int(a)).get("kind", "")) == "keystone":
			init_ks += 1
	var st := {"gate": _tree.gate_open(c.linh_can, _gd), "ks_opened": init_ks}
	var ranked: Array = []
	var parked: Array = []
	var seen: Dictionary = {}
	var scales: Dictionary = {}
	stats["pushes"] = 0
	stats["pops"] = 0
	stats["scans"] = 0
	stats["budget_exceeded"] = false
	for a in c.tree_nodes:
		seen[int(a)] = true
	var is_blocked := func(nid: int, nd: Dictionary, check_realm: bool) -> bool:
		var cap_id: int = int(nd.cap) if nd.has("cap") else 0
		if cap_id > 0:
			if (check_realm and c.realm_index < rmin) or (cap_id == 17 and multi_comp) or is_cap_incompatible(_gd, c, cap_id):
				return true
		if nd.has("effect"):
			var ef_name: String = str(nd.effect)
			if ef_name != "" and _is_effect_forbidden_in(eff_lib, ef_name):
				return true
		if prof_active:
			var kstr_b: String = str(nd.get("kind", ""))
			if kstr_b == "keystone":
				if forbid_ks:
					return true
				if limit_one_ks and int(st.ks_opened) >= 1:
					return true
				if has_build_arts:
					var di: int = int(id_to_idx.get(nid, -1))
					if di >= 0:
						if (int(ks_flags[di]) & _NativeDaoDoAllocator.KS_NEVER_GREEDY) != 0:
							return true
						if (prof_flags & int(ks_forbid_prof[di])) != 0:
							return true
						if (prof_flags & int(ks_req_prof[di])) != int(ks_req_prof[di]):
							return true
						if (art_els & int(ks_forbid_el[di])) != 0:
							return true
						if (dmg_tags & int(ks_req_el[di])) != int(ks_req_el[di]):
							return true
						if (active_tags & int(ks_req_tag[di])) != int(ks_req_tag[di]):
							return true
			elif kstr_b == "notable":
				var di_n: int = int(id_to_idx.get(nid, -1))
				if di_n >= 0:
					var sf_n: int = int(node_stat_flags[di_n])
					if (sf_n & closed_nstat) != 0:
						return true
					if has_build_arts:
						if (sf_n & _NativeDaoDoAllocator.NSTAT_EMPTY_NOTABLE) != 0:
							return true
						var mreq_n: int = int(node_mech_req[di_n])
						if mreq_n != 0 and (mreq_n & (~owned_mech)) != 0 and cap_id != 16 and cap_id != 17:
							return true
		return false
	var score_node := func(nb: int, nd: Dictionary) -> float:
		var s: float = float(scores.get(str(nd.kind), 1.0))
		if _node_matches_focus(nd, focus, has_chaos_focus):
			s *= focus_w
		var skey: String = (
			"%d|%s" % [int(nd.get("area_kind", DaoDoTree.AREA_EXACT)), str(Array(nd.get("area_ids", [])))]
		)
		var mult: float = float(scales[skey]) if scales.has(skey) else _tree.node_scale(nb, c.linh_can, _gd)
		scales[skey] = mult
		var base_s: float = s * mult
		if prof_active:
			var di: int = int(id_to_idx.get(nb, -1))
			if di >= 0:
				var mreq: int = int(node_mech_req[di])
				var sf_s: int = int(node_stat_flags[di])
				var missing_mech: bool = mreq != 0 and (mreq & (~owned_mech)) != 0
				var kstr: String = str(nd.kind)
				if kstr == "keystone":
					if boost_synergy_ks and int(st.ks_opened) == 0:
						var ks_boost: float = float(scores.get("notable", 4.0)) * focus_w * 1.25
						if base_s < ks_boost:
							base_s = ks_boost
				elif kstr == "notable":
					if missing_mech:
						var ncap_s: int = int(nd.get("cap", 0)) if nd.has("cap") else 0
						if ncap_s == 16 or ncap_s == 17:
							base_s = base_s * 0.02 - 2.0
						else:
							base_s = base_s * 0.02 - 20.0
					elif has_build_arts:
						var sb: int = int(smod_offsets[di])
						var se: int = int(smod_offsets[di + 1])
						if se > sb:
							var matched_sm: int = 0
							var dead_sm: int = 0
							for k in range(sb, se):
								if smod_matches.call(int(smod_req_masks[k]), int(smod_is_atk[k]) != 0):
									matched_sm += 1
								else:
									dead_sm += 1
							if dead_sm > 0 and matched_sm == 0:
								base_s = base_s * 0.02 - 20.0
							elif dead_sm > 0 and matched_sm > 0:
								base_s = base_s * 0.10 - 12.0
							elif matched_sm > 0:
								base_s *= 1.5
				elif kstr == "small":
					if (sf_s & closed_nstat) != 0:
						base_s = base_s * 0.01 - 25.0
					elif missing_mech:
						base_s = base_s * 0.01 - 20.0
					elif has_build_arts:
						var sb2: int = int(smod_offsets[di])
						var se2: int = int(smod_offsets[di + 1])
						if se2 > sb2:
							var matched_sm2: int = 0
							var dead_sm2: int = 0
							for k2 in range(sb2, se2):
								if smod_matches.call(int(smod_req_masks[k2]), int(smod_is_atk[k2]) != 0):
									matched_sm2 += 1
								else:
									dead_sm2 += 1
							if dead_sm2 > 0 and matched_sm2 == 0:
								base_s = base_s * 0.10 - 6.0
							elif dead_sm2 > 0 and matched_sm2 > 0:
								base_s = base_s * 0.25 - 2.0
							elif matched_sm2 > 0 and dead_sm2 == 0:
								base_s *= 1.25
		return base_s + rng.randf() * jitter
	var push := func(id: int, s: float) -> void:
		var at: int = ranked.bsearch_custom([s, id], func(x, y): return float(x[0]) < float(y[0]))
		ranked.insert(at, [s, id])
		stats.pushes = int(stats.pushes) + 1
	var see := func(id: int) -> void:
		for nb in _tree.neighbors(id):
			if seen.has(nb):
				continue
			seen[nb] = true
			var nd: Dictionary = _tree.node(nb)
			if is_blocked.call(nb, nd, true):
				continue
			if bool(nd.gated) and not bool(st.gate):
				parked.append(nb)
			else:
				push.call(nb, score_node.call(nb, nd))
	for a in c.tree_nodes.duplicate():
		see.call(int(a))
	var pops: int = 0
	while c.tree_points > 0 and not ranked.is_empty():
		if (
			(max_pops > 0 and pops >= max_pops)
			or (use_wall_budget and Time.get_ticks_usec() - start_usec >= budget_usec)
		):
			stats["budget_exceeded"] = true
			alloc_timeout_count += 1
			break
		var best: int = int(ranked.pop_back()[1])
		var best_nd: Dictionary = _tree.node(best)
		if is_blocked.call(best, best_nd, false):
			continue
		pops += 1
		stats.pops = pops
		var road_grants: Dictionary = _tree.open_node(c, best, _gd).get("road", {})
		if str(best_nd.get("kind", "")) == "keystone":
			st.ks_opened = int(st.ks_opened) + 1
		var flipped_gate: bool = not bool(st.gate) and not road_grants.is_empty() and _tree.gate_open(c.linh_can, _gd)
		if flipped_gate:
			st.gate = true
		if not road_grants.is_empty() or flipped_gate:
			scales.clear()
		if flipped_gate:
			for p_nid in parked:
				var p_id: int = int(p_nid)
				var pnd: Dictionary = _tree.node(p_id)
				if not is_blocked.call(p_id, pnd, false):
					push.call(p_id, score_node.call(p_id, pnd))
			parked.clear()
		see.call(best)
	_allocate_masteries(c, _gd, _tree)


func _train_skills(c: Character, rng: RandomNumberGenerator, arch_id: String) -> void:
	var sck: Dictionary = _Fast.skill_cfg(_gd, _DEFAULT_CALLING_SKILLS)
	var arch_skill: String = str((sck["arch_skills"] as Dictionary).get(arch_id, ""))
	var call_id: String = str(c.npc_traits.get("calling", "")) if not c.npc_traits.is_empty() else ""
	var call_skill: String = str((sck["calling_skills"] as Dictionary).get(call_id, "")) if call_id != "" else ""
	if arch_skill == "" and call_skill == "":
		return
	var jmax: int = int(sck["jitter_max"])
	var lv_min: int = int(sck["lv_min"])
	var lv_max: int = int(sck["lv_max"])
	var base_r: int = int(sck["base_lv"]) + c.realm_index * int(sck["per_realm"])
	if arch_skill != "" and arch_skill == call_skill:
		var lv_both: int = clampi(base_r + rng.randi_range(0, jmax) + 1, lv_min, lv_max)
		if lv_both > c.skill_level(arch_skill):
			c.skills[arch_skill] = {"level": lv_both, "xp": 0.0}
		return
	if arch_skill != "":
		var lv_a: int = clampi(base_r + rng.randi_range(0, jmax), lv_min, lv_max)
		if lv_a > c.skill_level(arch_skill):
			c.skills[arch_skill] = {"level": lv_a, "xp": 0.0}
	if call_skill != "":
		var lv_c: int = clampi(base_r + rng.randi_range(0, jmax), lv_min, lv_max)
		if lv_c > c.skill_level(call_skill):
			c.skills[call_skill] = {"level": lv_c, "xp": 0.0}


# --- Zero-Write Two-Field Lazy Natal Nourishment (npc-builds.md Rule 7, Formula F5, AC-NB-15) ----------------------


## Evaluates effective Natal nourishment seasons for a [Character] or people record [Dictionary] at absolute season
## [param now_season] with zero WorldDB writes (npc-builds.md Rule 7 & Formula F5, AC-NB-15).
## Returns `0` when unbound, paused, or (for lazy NPCs) `natal_anchor_season < 0` with no ticked `natal_seasons`.
## Clamps corrupted `now_season < natal_anchor_season` delta safely to `0`.
static func natal_seasons_eff(rec_or_c: Variant, now_season: int) -> int:
	var is_player_v: bool = false
	var nid: String = ""
	var paused: bool = false
	var base_s: int = 0
	var anchor: int = -1
	var ticked: int = 0
	var has_cap3: bool = false
	if rec_or_c is Character:
		var c: Character = rec_or_c as Character
		is_player_v = c.is_player
		nid = c.natal_item_id
		paused = c.natal_paused
		base_s = maxi(0, c.natal_base_seasons)
		anchor = c.natal_anchor_season
		ticked = maxi(0, c.natal_seasons)
		has_cap3 = c.has_capability(3)
	elif rec_or_c is Dictionary:
		var d: Dictionary = rec_or_c as Dictionary
		is_player_v = bool(d.get("is_player", false))
		nid = str(d.get("natal_item_id", d.get("nurtured_id", "")))
		paused = bool(d.get("natal_paused", false))
		base_s = maxi(0, int(d.get("natal_base_seasons", 0)))
		anchor = int(d.get("natal_anchor_season", -1))
		ticked = maxi(0, int(d.get("natal_seasons", int(d.get("nurture_years", 0)) * 4)))
		has_cap3 = _arr_has_int(d.get("capabilities", null), 3)
	else:
		return 0
	if nid == "" or paused:
		return 0
	if is_player_v:
		return ticked
	if anchor >= 0:
		return base_s + maxi(0, now_season - anchor) * (2 if has_cap3 else 1)
	return ticked if (ticked > 0 and base_s == 0) else 0


## Evaluates live uncapped Natal Treasure combat multiplier (`1.0 + natal_k * sqrt(eff / spy) / 100`) at
## [param now_season] for both player (ticked) and Core Formation+ NPCs (two-field lazy; npc-builds.md F5).
static func natal_mult(gd: GameData, c: Character, now_season: int) -> float:
	if gd == null or c == null or c.natal_item_id == "" or c.natal_paused:
		return 1.0
	return Refinery.natal_mult_for_seasons(gd, natal_seasons_eff(c, now_season))


## Quantized Natal Treasure combat multiplier for NPC Power Rankings (`for_ranking: true`).
## Matches [method natal_sig_bucket] granularity (`npc-builds.md` Rule 12) so compiled NPC fighter profiles stay
## cache-warm across stride seasons while remaining 100% deterministic across save/reload. Player retains exact mult.
static func natal_mult_for_ranking(gd: GameData, c: Character, now_season: int) -> float:
	if gd == null or c == null or c.natal_item_id == "" or c.natal_paused:
		return 1.0
	if c.is_player:
		return natal_mult(gd, c, now_season)
	var bkt: int = natal_sig_bucket(gd, c, now_season)
	if bkt <= 0:
		return 1.0
	var k: float = float(gd.file("crafting_refining").get("natal_k", 0.0))
	if k <= 0.0:
		return 1.0
	var sig_step: float = maxf(0.01, float(gd.world_gen().get("npc_builds", {}).get("natal_sig_step", 0.5)))
	return 1.0 + (k * float(bkt) * sig_step) / 100.0


## Quantized Natal rating-signature bucket `floor(sqrt(natal_seasons_eff / seasons_per_year) / natal_sig_step)`
## (npc-builds.md Rule 12 & Formula F5; prevents per-season RatingService Stale churn).
static func natal_sig_bucket(gd: GameData, rec_or_c: Variant, now_season: int) -> int:
	if gd == null or rec_or_c == null:
		return 0
	var eff: int = natal_seasons_eff(rec_or_c, now_season)
	if eff <= 0:
		return 0
	var spy: float = maxf(1.0, float(gd.cultivation_rules().get("seasons_per_year", 4)))
	var sig_step: float = maxf(0.01, float(gd.world_gen().get("npc_builds", {}).get("natal_sig_step", 0.5)))
	return int(floor(sqrt(float(eff) / spy) / sig_step))


## Selects the deterministic highest-priority active equipped non-0/0 artifact on living non-beast CF+ [param c]
## (weapons first, then other combat pieces; `unique > named > rolled (tier, grade, attack+defense)`, tie-break
## equip index asc; strictly excluding 0/0 jewellery `nhan`/`ngoc_boi`; npc-builds.md Rule 7, AC-NB-15).
static func pick_natal_target(
	c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree = null, sheet: StatSheet = null
) -> String:
	if (
		c == null
		or gd == null
		or db == null
		or c.is_beast
		or c.is_player
		or not c.alive
		or c.realm_index < 2
		or c.equipped.is_empty()
	):
		return ""
	var used_ids: Array
	if sheet == null:
		var bs: Dictionary = _assign_base_slots_fast(c.equipped, c.equip_slots, gd, db)
		var extra_n: int = int(bs.extra_count)
		var fast_ok: bool = extra_n == 0
		if not fast_ok and extra_n <= _realm_extra_slots(gd, c.realm_index):
			var risk: Dictionary = _slot_risk_check(gd, tree, c, bs.arts as Dictionary)
			fast_ok = not bool(risk.has_neg) and (extra_n <= 1 or not bool(risk.has_single))
		if fast_ok:
			var arts_d: Dictionary = bs.arts as Dictionary
			used_ids = []
			for raw_id in c.equipped:
				var sid: String = raw_id if raw_id is String else str(raw_id)
				if arts_d.has(sid):
					used_ids.append(sid)
		else:
			used_ids = Array(CombatPower.controlled(c, gd, db, StatSheet.build_combat(c, gd, db, tree)).get("used", []))
	else:
		used_ids = Array(CombatPower.controlled(c, gd, db, sheet).get("used", []))
	var pool: Array = []
	for raw_iid in used_ids:
		var iid: String = str(raw_iid)
		var it: Dictionary = db.get_record("items", iid)
		if it.is_empty() or str(it.get("kind", "")) != "artifact":
			continue
		var atk: float = float(it.get("attack", 0.0))
		var dfn: float = float(it.get("defense", 0.0))
		if atk <= 0.0 and dfn <= 0.0:
			continue
		var is_uniq: bool = bool(it.get("unique", false))
		var is_named: bool = str(it.get("named", "")) != ""
		var is_weapon: bool = EquipSlots.roles(gd, it).has("weapon")
		pool.append({
			"id": iid,
			"cat": 2 if is_uniq else (1 if is_named else 0),
			"is_weapon": 1 if is_weapon else 0,
			"tier": int(it.get("tier", 0)),
			"grade": int(it.get("grade", 0)),
			"stat_sum": atk + dfn,
			"eq_idx": c.equipped.find(iid),
		})
	if pool.is_empty():
		return ""
	pool.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			for k in ["cat", "is_weapon", "tier", "grade"]:
				if int(a[k]) != int(b[k]):
					return int(a[k]) > int(b[k])
			if int(a.cat) == 0 and not is_equal_approx(float(a.stat_sum), float(b.stat_sum)):
				return float(a.stat_sum) > float(b.stat_sum)
			return int(a.eq_idx) < int(b.eq_idx)
	)
	return str(pool[0].id)


## Attunes [param c]'s highest-priority active equipped non-0/0 artifact as its Natal Treasure when living, non-beast,
## non-player, and Core Formation+ (`r >= 2`), initializing two-field lazy storage (`natal_base_seasons`,
## `natal_anchor_season`, `natal_paused = false`). Live `1 -> 2` breakthroughs pass `is_live_breakthrough = true`
## so initial tenure starts at `0`.
static func attune_npc_natal(
	c: Character,
	gd: GameData,
	db: WorldDB,
	tree: DaoDoTree,
	now_season: int,
	is_live_breakthrough: bool = false,
	sheet: StatSheet = null
) -> void:
	if c == null or c.is_player:
		return
	var target: String = pick_natal_target(c, gd, db, tree, sheet)
	c.natal_item_id = target
	c.natal_seasons = 0
	c.natal_paused = false
	if target == "":
		c.natal_base_seasons = 0
		c.natal_anchor_season = -1
		return
	c.natal_anchor_season = now_season
	if is_live_breakthrough:
		c.natal_base_seasons = 0
		return
	var wg: Dictionary = gd.world_gen()
	var frac: float = float(wg.get("npc_builds", {}).get("natal_tenure_frac", 0.50))
	var age_mins: Array = Array(wg.get("people", {}).get("age_min_by_realm", [16, 30, 80, 200, 500]))
	var cf_min_age: float = float(age_mins[2]) if age_mins.size() > 2 else 80.0
	var spy: float = maxf(1.0, float(gd.cultivation_rules().get("seasons_per_year", 4)))
	var tenure_seasons: int = int(floor(frac * maxf(0.0, c.age - cf_min_age) * spy))
	c.natal_base_seasons = maxi(0, tenure_seasons * (2 if c.has_capability(3) else 1))


## Clears all four Natal bond fields in place on a person record on bond break (loss/destruction/death).
static func clear_natal_bond(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	rec["natal_item_id"] = ""
	rec["natal_seasons"] = 0
	rec["natal_base_seasons"] = 0
	rec["natal_anchor_season"] = -1
	rec["natal_paused"] = false


## Targeted zero-scan pause/resume hook for Core Formation+ NPCs (`natal_item_id != ""`) whose `artifact_slots`
## modifier shifts in S8 / S8b (`_hook_dirty`) / S9 / `try_equip_acquired` (npc-builds.md Rule 7 & F5, AC-NB-15).
## Applies selective in-place write-back strictly to `(natal_base_seasons, natal_anchor_season, natal_paused)`
## (plus bond-break cleanup if the Natal item is missing/unequipped), preserving float `linh_thach` and all foreign
## fields, and performing `0` writes when state is unchanged. Returns true iff the record was updated.
static func sync_natal_pause(db: WorldDB, gd: GameData, tree: DaoDoTree, pid: String, now_season: int) -> bool:
	if db == null or gd == null or pid == "":
		return false
	var rec: Dictionary = db.get_record("people", pid)
	var realm_idx: int = int(rec.get("realm_index", 0))
	var nid: String = str(rec.get("natal_item_id", ""))
	if not _is_living_npc(rec) or realm_idx < 2 or nid == "":
		return false
	var item: Dictionary = db.get_record("items", nid)
	var eq: Array = _as_arr(rec.get("equipped"))
	if item.is_empty() or item.has("destroyed_year") or str(item.get("owner_id", "")) != pid or not eq.has(nid):
		clear_natal_bond(rec)
		return true
	var bs: Dictionary = _assign_base_slots_fast(eq, _as_dict(rec.get("equip_slots")), gd, db)
	var placed: String = str((bs.slot_of as Dictionary).get(nid, ""))
	var should_pause: bool = false
	var resolved_fast: bool = placed != "" and placed != EquipSlots.EXTRA
	if not resolved_fast and placed == EquipSlots.EXTRA and _realm_extra_slots(gd, realm_idx) >= 1:
		if not bool(_slot_risk_check(gd, tree, rec, bs.arts as Dictionary).has_neg):
			resolved_fast = true
	if not resolved_fast:
		var c := Character.from_dict(rec)
		var eff_tree: DaoDoTree = (
			tree if tree != null else (DaoDoTree.load_map(gd) if not c.tree_nodes.is_empty() else null)
		)
		var slots: Dictionary = EquipSlots.assign(c, gd, db, StatSheet.build_combat(c, gd, db, eff_tree))
		var slot_of: Dictionary = slots.slot_of
		should_pause = (
			(not slot_of.has(nid))
			or (slots.unslotted as Array).has(nid)
			or (str(slot_of.get(nid, "")) == EquipSlots.EXTRA and int(slots.limit) <= 0)
		)
	var was_paused: bool = bool(rec.get("natal_paused", false))
	if should_pause and not was_paused:
		rec["natal_base_seasons"] = natal_seasons_eff(rec, now_season)
		rec["natal_paused"] = true
		rec["natal_anchor_season"] = -1
		return true
	if not should_pause and was_paused:
		rec["natal_paused"] = false
		rec["natal_anchor_season"] = now_season
		return true
	return false


# --- Dynamic NPC Build Progression (npc-builds.md Rule 6, Formula F4, AC-NB-10..11) -----------------------------------


func _resolve_grow_seed(game_seed: String) -> String:
	if game_seed != "":
		return game_seed
	if trait_seed != "":
		return trait_seed
	return (
		str(_db.get_record("world", "w_meta").get("seed", ""))
		if (_db != null and _db.has_record("world", "w_meta"))
		else ""
	)


func _focus_of(c: Character) -> Array:
	var start_id: String = ""
	if _tree != null and not c.tree_nodes.is_empty():
		start_id = str(_tree.start_of.get(int(c.tree_nodes[0]), ""))
	var focus: Array = []
	if start_id != "":
		focus.append(start_id)
	for f in _gd.archetype(c.archetype).get("tree_focus", []):
		var fs: String = str(f)
		if fs != "" and not focus.has(fs):
			focus.append(fs)
	if focus.is_empty():
		var strongest: String = c.linh_can.strongest_element()
		if strongest != "":
			focus = [strongest]
	return focus


func _write_build_fields(rec: Dictionary, c: Character, update_power: bool, sheet_hint: StatSheet = null, consume_char: bool = false) -> void:
	if consume_char:
		_Fast.write_build_fields_consume(rec, c)
		if update_power: rec["power"] = _power_and_cache(c, rec, sheet_hint)
		elif _db != null: _db_power_cache(_db).erase(str(rec.get("id", "")))
		return
	rec["level"] = c.level
	rec["level_peak"] = c.level_peak
	rec["tree_nodes"] = c.tree_nodes.duplicate()
	rec["tree_points"] = c.tree_points
	rec["tree_baseline"] = c.tree_baseline
	if not c.dao_do_masteries.is_empty():
		rec["dao_do_masteries"] = Character.normalize_dao_do_masteries(c.dao_do_masteries)
	elif rec.has("dao_do_masteries"):
		rec.erase("dao_do_masteries")
	if not c.ways_unlocked.is_empty() or rec.has("ways_unlocked"):
		rec["ways_unlocked"] = Character.normalize_ways_unlocked(c.ways_unlocked)
	if not c.way_nodes_open.is_empty() or rec.has("way_nodes_open"):
		rec["way_nodes_open"] = Character.normalize_way_nodes_open(c.way_nodes_open)
	if c.canonical_dao != "" or rec.has("canonical_dao"):
		rec["canonical_dao"] = c.canonical_dao
	if c.dao_facet != "" or rec.has("dao_facet"):
		rec["dao_facet"] = c.dao_facet
	if not c.scripted_dao.is_empty() or rec.has("scripted_dao"):
		rec["scripted_dao"] = Character.normalize_scripted_dao(c.scripted_dao)
	rec["capabilities"] = c.capabilities.duplicate()
	rec["linh_can"] = c.linh_can.to_dict()
	rec["techniques"] = c.techniques.duplicate(true)
	rec["main_tech"] = c.main_tech
	rec["second_tech"] = c.second_tech
	rec["aux_tech"] = c.aux_tech.duplicate()
	rec["equipped"] = c.equipped.duplicate()
	rec["equip_slots"] = c.equip_slots.duplicate()
	rec["skills"] = c.skills.duplicate(true)
	rec["natal_item_id"] = c.natal_item_id
	rec["natal_base_seasons"] = maxi(0, c.natal_base_seasons)
	rec["natal_anchor_season"] = c.natal_anchor_season
	rec["natal_paused"] = c.natal_paused
	rec["diagram"] = c.diagram.duplicate(true)
	rec["talisman_pouch"] = Character.normalize_talisman_pouch(c.talisman_pouch)
	if update_power:
		rec["power"] = _power_and_cache(c, rec, sheet_hint)
	elif _db != null:
		_db_power_cache(_db).erase(str(rec.get("id", "")))


static func _advance_one_tech_rec(
	techs: Dictionary, tk: String, cap_base: int, lib_tech_effects: Dictionary = {}
) -> bool:
	var entry_v: Variant = techs.get(tk)
	if not (entry_v is Dictionary):
		return false
	var entry: Dictionary = entry_v as Dictionary
	var def_v: Variant = entry.get("def")
	var def_d: Dictionary = def_v as Dictionary if def_v is Dictionary else {}
	var def_layers: int = maxi(1, int(def_d.get("layers", 1))) if not def_d.is_empty() else 1
	var cap: int = maxi(1, mini(cap_base, def_layers))
	var cur: int = int(entry.get("layer", 1))
	if cur >= cap:
		return false
	var nxt: int = mini(cur + 1, cap)
	entry["layer"] = nxt
	if def_d.is_empty():
		return false
	var abs_v: Variant = def_d.get("abilities", null)
	if abs_v is Array:
		for ab in abs_v as Array:
			if ab is Dictionary:
				var ul: int = int((ab as Dictionary).get("unlock_layer", 1))
				if ul > cur and ul <= nxt:
					return true
	var te_v: Variant = def_d.get("effects", null)
	if not (te_v is Array) or (te_v as Array).is_empty():
		te_v = lib_tech_effects.get(str(def_d.get("tech_id", tk)), null)
	if te_v is Array:
		for ef in te_v as Array:
			if ef is Dictionary:
				var ule: int = int((ef as Dictionary).get("unlock_layer", 1))
				if ule > cur and ule <= nxt:
					return true
	return false


func _advance_slotted_techniques(c: Character) -> void:
	if _layers_per_realm < 0:
		_layers_per_realm = int(_gd.world_gen().npc_builds.get("tech_layers_per_realm", 3))
	_Fast.advance_slotted_one_layer(c, _layers_per_realm)


func _apply_stage_up_steps(
	c: Character,
	step_rng: RandomNumberGenerator,
	now_season: int,
	budget_ms_override: float,
	had_way_before: bool = true,
	alloc_opts: Dictionary = {}
) -> int:
	var had_cap3: bool = c.has_capability(3)
	var new_level: int = _stage_first_level_fast(c.realm_index, c.stage)
	c.level = new_level
	var delta_pts: int = 0
	if new_level > c.level_peak:
		var new_tot: int = _points_total_fast(new_level)
		var prev_tot: int = _points_total_fast(c.level_peak)
		if c.ways_unlocked.is_empty():
			delta_pts = maxi(0, new_tot - prev_tot)
		else:
			var new_map: int = int(DaoWay.npc_point_split(c, _gd, new_tot).map_points)
			var prev_map: int = int(DaoWay.npc_point_split(c, _gd, prev_tot).map_points) if had_way_before else prev_tot
			delta_pts = maxi(0, new_map - prev_map)
		c.tree_points += delta_pts
		c.level_peak = new_level
	var ran_alloc: bool = false
	if c.tree_points > 0 and _tree != null:
		if c.tree_nodes.is_empty():
			var start_nid: int = _tree.npc_start(c.linh_can, _gd)
			if start_nid >= 0:
				c.tree_nodes = [start_nid]
		if not c.tree_nodes.is_empty():
			allocate(c, step_rng, _Fast.focus_of_cached(c, _gd, _tree, _starter_cfg(_gd)), {}, budget_ms_override, alloc_opts)
			ran_alloc = true
	if not ran_alloc:
		_allocate_masteries(c, _gd, _tree)
	if (
		not had_cap3
		and c.has_capability(3)
		and c.natal_item_id != ""
		and not c.natal_paused
		and c.natal_anchor_season >= 0
	):
		c.natal_base_seasons = maxi(0, c.natal_base_seasons) + maxi(0, now_season - c.natal_anchor_season)
		c.natal_anchor_season = now_season
	_advance_slotted_techniques(c)
	return delta_pts


static func _arr_has_int(arr_v: Variant, target: int) -> bool:
	if not (arr_v is Array):
		return false
	for x in arr_v as Array:
		if int(x) == target:
			return true
	return false


func _focus_packed_of_rec(rec: Dictionary) -> PackedStringArray:
	var start_id: String = ""
	if _tree != null:
		var tn: Array = _as_arr(rec.get("tree_nodes"))
		if not tn.is_empty():
			start_id = str(_tree.start_of.get(int(tn[0]), ""))
	var arch_id: String = str(rec.get("archetype", "tan_tu"))
	var cache_key: String = "%s|%s" % [start_id, arch_id]
	var cached: Variant = _arch_focus_packed.get(cache_key)
	if cached is PackedStringArray:
		if not (cached as PackedStringArray).is_empty():
			return cached as PackedStringArray
	else:
		var packed := PackedStringArray()
		if start_id != "":
			packed.append(start_id)
		for f in _gd.archetype(arch_id).get("tree_focus", []):
			if f is String or f is StringName:
				var fs: String = String(f)
				if fs != "" and not packed.has(fs):
					packed.append(fs)
		_arch_focus_packed[cache_key] = packed
		if not packed.is_empty():
			return packed
	var lc: Dictionary = _as_dict(rec.get("linh_can"))
	var els: Dictionary = _as_dict(lc.get("elements"))
	if els.is_empty():
		return PackedStringArray()
	var road: Dictionary = _as_dict(lc.get("road"))
	var best: String = ""
	var best_p: float = -1.0
	for e in els.keys():
		var es: String = str(e)
		var p: float = float(els[e]) + float(road.get(es, 0.0))
		if p > best_p:
			best_p = p
			best = es
	return PackedStringArray([best]) if best != "" else PackedStringArray()


func _advance_slotted_techniques_rec(rec: Dictionary, realm_index: int, sc_opt: Dictionary = {}) -> bool:
	var techs: Dictionary = _as_dict(rec.get("techniques"))
	if techs.is_empty():
		return false
	if _layers_per_realm < 0:
		_layers_per_realm = int(_gd.world_gen().npc_builds.get("tech_layers_per_realm", 3))
	var cap_base: int = _layers_per_realm * (realm_index + 1)
	var lib_te: Dictionary = (
		sc_opt["lib_tech_effects"] as Dictionary
		if sc_opt.has("lib_tech_effects")
		else (_gd.file("combat_library").get("tech_effects", {}) if (_gd != null and _gd.registry != null and _gd.registry.has_file("combat_library")) else {})
	)
	var unlocked_diag: bool = false
	var mt_v: Variant = rec.get("main_tech")
	var mt: String = mt_v if mt_v is String else ("" if mt_v == null else str(mt_v))
	var st_v: Variant = rec.get("second_tech")
	var st: String = st_v if st_v is String else ("" if st_v == null else str(st_v))
	if mt != "" and _advance_one_tech_rec(techs, mt, cap_base, lib_te):
		unlocked_diag = true
	if st != "" and st != mt and _advance_one_tech_rec(techs, st, cap_base, lib_te):
		unlocked_diag = true
	var aux_v: Variant = rec.get("aux_tech")
	if aux_v is Array:
		var prev_a: String = ""
		for ax in aux_v as Array:
			if ax == null:
				continue
			var aks: String = ax if ax is String else str(ax)
			if aks != "" and aks != mt and aks != st and aks != prev_a:
				if _advance_one_tech_rec(techs, aks, cap_base, lib_te):
					unlocked_diag = true
				prev_a = aks
	return unlocked_diag


func _ensure_native_handles() -> bool:
	if not _native_ready:
		_native_core = _NativeDaoDoAllocator.get_allocator()
		_native_graph = _NativeDaoDoAllocator.pack_graph_cached(_tree) if _native_core != null else null
		_native_cfg = _NativeDaoDoAllocator.pack_config_cached(_gd) if _native_graph != null else null
		if _native_cfg == null:
			return false
		if _gd.is_frozen():
			_native_ready = true
	return true


func _su_pre(rec: Dictionary, now_season: int, sc_s: Dictionary) -> Array:
	var had_way_init: bool = _arr_len(rec.get("ways_unlocked")) > 0
	var track_diag: bool = bool(sc_s["has_diag_file"]) and (bool(sc_s["npc_use_diag"]) or _dict_len(rec.get("diagram")) > 0)
	var track_mastery: bool = false
	var m_curve: Array = sc_s["mastery_curve"] as Array
	if bool(sc_s["mastery_use"]) and not m_curve.is_empty():
		var rec_r: int = int(rec.get("realm_index", 0))
		var peak_lv: int = maxi(1, int(rec.get("level_peak", int(rec.get("level", 1)))))
		var peak_r: int = _realm_of_level_fast(peak_lv) if bool(sc_s["has_realms"]) else rec_r
		var m_cap: int = maxi(0, int(m_curve[clampi(maxi(rec_r, peak_r), 0, m_curve.size() - 1)]))
		track_mastery = m_cap > 0 and _dict_len(rec.get("dao_do_masteries")) < m_cap
	var realm_index: int = int(rec.get("realm_index", 0))
	var stage: int = int(rec.get("stage", 0))
	var old_tn_len: int = _arr_len(rec.get("tree_nodes")) if track_diag else 0
	var old_cap_len: int = _arr_len(rec.get("capabilities")) if track_diag else 0
	var old_road_len: int = _dict_len(_as_dict(_as_dict(rec.get("linh_can")).get("road"))) if track_diag else 0
	if realm_index >= 2 and not had_way_init and _dict_len(rec.get("scripted_dao")) > 0:
		DaoWay.try_awaken_scripted_rec(
			rec, _gd, _db, now_season / 4 if now_season > 0 else 0, now_season % 4 if now_season > 0 else 0, false
		)
	var level_peak: int = int(rec.get("level_peak", int(rec.get("level", 1))))
	var new_level: int = _stage_first_level_fast(realm_index, stage)
	var delta_pts: int = 0
	var old_tp: int = int(rec.get("tree_points", 0))
	var new_tp: int = old_tp
	if new_level > level_peak:
		var new_total_f: int = _points_total_fast(new_level)
		var prev_total_f: int = _points_total_fast(level_peak)
		if _arr_len(rec.get("ways_unlocked")) > 0:
			var c_split: Character = _shallow_character_for_power(rec)
			var new_map_f: int = int(DaoWay.npc_point_split(c_split, _gd, new_total_f).map_points)
			var prev_map_f: int = (
				int(DaoWay.npc_point_split(c_split, _gd, prev_total_f).map_points) if had_way_init else prev_total_f
			)
			_clear_power_char()
			delta_pts = maxi(0, new_map_f - prev_map_f)
		else:
			delta_pts = maxi(0, new_total_f - prev_total_f)
		new_tp += delta_pts
		level_peak = new_level
	var had_cap3: bool = _arr_has_int(rec.get("capabilities", null), 3)
	var tn_non_empty: bool = _arr_len(rec.get("tree_nodes")) > 0
	if new_tp > 0 and not tn_non_empty:
		var start_nid: int = _tree.npc_start(LinhCan.from_dict(rec.get("linh_can", {})), _gd)
		if start_nid >= 0:
			rec["tree_nodes"] = [start_nid]
			tn_non_empty = true
	return [realm_index, stage, old_tp, new_tp, delta_pts, level_peak, had_cap3, tn_non_empty, old_tn_len, old_cap_len, old_road_len, had_way_init, track_diag, track_mastery, new_level]


func _su_alloc_one(rec: Dictionary, person_id: String, grow_seed: String, realm_index: int, stage: int, new_tp: int, old_tp: int, budget_ms_override: float) -> bool:
	if _tmp_rng == null:
		_tmp_rng = RandomNumberGenerator.new()
	_tmp_rng.seed = RngUtils.stable_hash("%s:npc_grow:%s:%d:%d" % [grow_seed, person_id, realm_index, stage])
	rec["tree_points"] = new_tp
	_tmp_alloc_stats["budget_exceeded"] = false
	var alloc_ok: bool = _NativeDaoDoAllocator.allocate_record_packed(_native_core, _native_graph, _native_cfg, rec, _gd, _tmp_rng, _focus_packed_of_rec(rec), _tmp_alloc_stats, budget_ms_override, _build_alloc_profile_from_rec(rec))
	if not alloc_ok:
		rec["tree_points"] = old_tp
	elif bool(_tmp_alloc_stats.get("budget_exceeded", false)):
		alloc_timeout_count += 1
	return alloc_ok


func _su_post(rec: Dictionary, person_id: String, now_season: int, update_power: bool, sc_s: Dictionary, pre: Array) -> Dictionary:
	var realm_index: int = int(pre[0]); var delta_pts: int = int(pre[4]); var level_peak: int = int(pre[5]); var had_cap3: bool = bool(pre[6])
	var old_tn_len: int = int(pre[8]); var old_cap_len: int = int(pre[9]); var old_road_len: int = int(pre[10])
	var track_diag: bool = bool(pre[12]); var track_mastery: bool = bool(pre[13])
	rec["level"] = int(pre[14])
	rec["level_peak"] = level_peak
	if not had_cap3 and _arr_has_int(rec.get("capabilities", null), 3):
		var nanchor: int = int(rec.get("natal_anchor_season", -1))
		if (str(rec.get("natal_item_id", rec.get("nurtured_id", ""))) != "" and not bool(rec.get("natal_paused", false)) and nanchor >= 0):
			rec["natal_base_seasons"] = maxi(0, int(rec.get("natal_base_seasons", 0))) + maxi(0, now_season - nanchor)
			rec["natal_anchor_season"] = now_season
	var tech_diag_changed: bool = _advance_slotted_techniques_rec(rec, realm_index, sc_s)
	var mastery_changed: bool = false
	if track_mastery:
		var m_curve: Array = sc_s["mastery_curve"] as Array
		var m_bcurve: Array = sc_s["mastery_bcurve"] as Array
		var pk_r2: int = _realm_of_level_fast(maxi(1, level_peak)) if bool(sc_s["has_realms"]) else realm_index
		var m_npc_cap: int = maxi(0, int(m_curve[clampi(pk_r2, 0, m_curve.size() - 1)]))
		var m_tot: int = (maxi(0, int(m_bcurve[clampi(pk_r2, 0, m_bcurve.size() - 1)])) + maxi(0, int(rec.get("bonus_mastery_points", 0)))) if not m_bcurve.is_empty() else 0
		var m_cur: Dictionary = _as_dict(rec.get("dao_do_masteries"))
		var has_open_cl: bool = false
		if mini(m_npc_cap, m_tot) > m_cur.size():
			var not_cl: Dictionary = _tree_alloc_meta(_tree)["notable_cl"] as Dictionary
			for raw_n in _as_arr(rec.get("tree_nodes")):
				var cl_k: Variant = not_cl.get(int(raw_n), null)
				if cl_k != null and not m_cur.has(cl_k):
					has_open_cl = true; break
		if has_open_cl:
			mastery_changed = _Fast.allocate_masteries_rec(rec, _gd, _tree, sc_s, pk_r2, _COMBAT_MASTERY_STATS, _FOCUS_GROUP_MAP)
	var need_diag_refresh: bool = false
	var diag_bs_arts: Dictionary = {}; var diag_has_bs: bool = false; var diag_skip: bool = false
	var emeta_loc: Dictionary = {}; var dmeta_loc: Array = []
	if track_diag:
		var eq_len: int = _arr_len(rec.get("equipped"))
		var has_cur_diag: bool = _dict_len(rec.get("diagram")) > 0
		var can_have_diag: bool = has_cur_diag
		if not can_have_diag and eq_len > 0:
			emeta_loc = _diag_elig_meta(_gd)
			if not (emeta_loc["entries"] as Array).is_empty() and realm_index >= int(emeta_loc["min_realm_min"]):
				var tp_min: int = int(emeta_loc["min_skill_min"])
				if tp_min <= 0:
					can_have_diag = true
				else:
					var sk_v: Variant = rec.get("skills", null)
					var tp_v: Variant = (sk_v as Dictionary).get("tran_phap", null) if sk_v is Dictionary else null
					var tp_lv: int = int((tp_v as Dictionary).get("level", 0)) if tp_v is Dictionary else 0
					can_have_diag = tp_lv >= tp_min
		if can_have_diag:
			need_diag_refresh = tech_diag_changed or mastery_changed
		if can_have_diag and not need_diag_refresh:
			var caps_now: Array = _as_arr(rec.get("capabilities"))
			if caps_now.size() > old_cap_len:
				for ci in range(old_cap_len, caps_now.size()):
					var cid: int = int(caps_now[ci])
					if cid == 15 or cid == 17 or ((cid == 2 or cid == 3) and eq_len > 0):
						need_diag_refresh = true
						break
		if can_have_diag and not need_diag_refresh:
			dmeta_loc = _tree_diag_meta(_tree, _gd)
			var hard_nids: Dictionary = dmeta_loc[2] as Dictionary
			var sense_nids: Dictionary = dmeta_loc[3] as Dictionary
			var req_elems: Dictionary = dmeta_loc[4] as Dictionary
			var named_ward: Dictionary = dmeta_loc[8] as Dictionary
			var base_ward: Dictionary = dmeta_loc[9] as Dictionary
			if eq_len > 0:
				var bs: Dictionary = _assign_base_slots_fast(_as_arr(rec.get("equipped")), _as_dict(rec.get("equip_slots")), _gd, _db)
				var extra_count: int = int(bs.get("extra_count", 0))
				var overflow_possible: bool = false
				if extra_count > 0:
					var by_r: Array = sc_s["extra_by_realm"] as Array
					var realm_extra: int = int(by_r[clampi(realm_index, 0, by_r.size() - 1)])
					if extra_count > realm_extra:
						overflow_possible = true
					else:
						var risk: Dictionary = _slot_risk_check(_gd, _tree, rec, bs.arts as Dictionary)
						overflow_possible = bool(risk.get("has_neg", false)) or (bool(risk.get("has_single", false)) and extra_count > mini(1, realm_extra))
				var has_rw: bool = _Fast.has_reserved_ward_arts(bs.arts as Dictionary, named_ward, base_ward)
				diag_bs_arts = bs.arts as Dictionary; diag_has_bs = true; diag_skip = overflow_possible or has_rw
				if diag_skip:
					need_diag_refresh = true
			if not need_diag_refresh:
				var road_now: Dictionary = _as_dict(_as_dict(rec.get("linh_can")).get("road"))
				if road_now.size() > old_road_len and not req_elems.is_empty():
					for rek in req_elems:
						if road_now.has(rek):
							need_diag_refresh = true
							break
			if not need_diag_refresh:
				var new_tn: Array = _as_arr(rec.get("tree_nodes"))
				if new_tn.size() > old_tn_len:
					var check_sense: bool = eq_len > 0
					for ti in range(old_tn_len, new_tn.size()):
						var nid: int = int(new_tn[ti])
						if hard_nids.has(nid) or (check_sense and sense_nids.has(nid)):
							need_diag_refresh = true
							break
	if need_diag_refresh:
		if emeta_loc.is_empty(): emeta_loc = _diag_elig_meta(_gd)
		if dmeta_loc.is_empty(): dmeta_loc = _tree_diag_meta(_tree, _gd)
		var df: Dictionary = {} if diag_skip else _Fast.refresh_npc_diagram_rec_fast(rec, _gd, _db, _tree, emeta_loc, dmeta_loc, sc_s, diag_bs_arts, diag_has_bs, false, {} if diag_has_bs else _gd_slot_risks(_gd), [] if diag_has_bs else _tree_slot_flags(_tree))
		if bool(df.get("handled", false)):
			if bool(df.get("changed", false)): rec["diagram"] = df["diagram"]
			if update_power:
				rec["power"] = _power_and_cache(_shallow_character_for_power(rec), rec); _clear_power_char()
			elif not _pcache_ref.is_empty(): _pcache_ref.erase(person_id)
		else:
			var c_diag: Character = Character.from_dict(rec)
			var sh_diag := StatSheet.build_combat(c_diag, _gd, _db, _tree)
			if refresh_npc_diagram(c_diag, _gd, _db, sh_diag, _tree, false): rec["diagram"] = c_diag.diagram.duplicate(true)
			if update_power: rec["power"] = _power_and_cache(c_diag, rec, sh_diag)
			elif not _pcache_ref.is_empty(): _pcache_ref.erase(person_id)
	elif update_power:
		rec["power"] = _power_and_cache(_shallow_character_for_power(rec), rec)
		_clear_power_char()
	elif not _pcache_ref.is_empty():
		_pcache_ref.erase(person_id)
	return {"ok": true, "delta_points": delta_pts, "level_peak": level_peak}


func _su_gd_fallback(rec: Dictionary, person_id: String, game_seed: String, now_season: int, update_power: bool, budget_ms_override: float, had_way_init: bool, track_diag: bool) -> Dictionary:
	_db.sync_purse(person_id)
	var c := Character.from_dict(rec)
	if c.realm_index >= 2 and c.ways_unlocked.is_empty() and not c.scripted_dao.is_empty():
		DaoWay.try_awaken_scripted(c, _gd, _db, now_season / 4 if now_season > 0 else 0, now_season % 4 if now_season > 0 else 0, false)
	var step_rng := RandomNumberGenerator.new()
	step_rng.seed = RngUtils.stable_hash("%s:npc_grow:%s:%d:%d" % [_resolve_grow_seed(game_seed), person_id, c.realm_index, c.stage])
	var delta_pts: int = _apply_stage_up_steps(c, step_rng, now_season, budget_ms_override, had_way_init, {"is_authored_cast": _is_rec_authored_cast(rec), "allow_synergistic_keystone": true})
	var sh_after: StatSheet = null
	if track_diag:
		sh_after = StatSheet.build_combat(c, _gd, _db, _tree)
		refresh_npc_diagram(c, _gd, _db, sh_after, _tree, false)
	_write_build_fields(rec, c, update_power, sh_after, true)
	_db.put("people", rec)
	return {"ok": true, "delta_points": delta_pts, "level_peak": c.level_peak}


## Dynamically advances a non-beast, non-player NPC's build upon a within-realm stage-up (`AC-NB-10`).
func on_stage_up(person_id: String, game_seed: String, now_season: int, update_power: bool = true, budget_ms_override: float = NAN, rec_opt: Variant = null) -> Dictionary:
	if _db == null or person_id == "":
		return {"ok": false}
	var rec: Dictionary = rec_opt as Dictionary if rec_opt is Dictionary else _db.get_record("people", person_id)
	if not _is_living_npc(rec, true):
		return {"ok": false}
	var sc_s: Dictionary = _starter_cfg(_gd)
	var had_way_init: bool = _arr_len(rec.get("ways_unlocked")) > 0
	var track_diag: bool = bool(sc_s["has_diag_file"]) and (bool(sc_s["npc_use_diag"]) or _dict_len(rec.get("diagram")) > 0)
	if not force_gdscript_allocator and _tree != null and rec.has("linh_can") and rec.has("tree_nodes") and rec.has("capabilities") and rec.has("techniques") and rec.has("tree_baseline") and _ensure_native_handles():
		var pre: Array = _su_pre(rec, now_season, sc_s)
		var new_tp: int = int(pre[3])
		var alloc_ok: bool = true
		if new_tp > 0 and bool(pre[7]):
			alloc_ok = _su_alloc_one(rec, person_id, _resolve_grow_seed(game_seed), int(pre[0]), int(pre[1]), new_tp, int(pre[2]), budget_ms_override)
		else:
			rec["tree_points"] = new_tp
		if alloc_ok:
			return _su_post(rec, person_id, now_season, update_power, sc_s, pre)
		had_way_init = bool(pre[11])
		track_diag = bool(pre[12])
	return _su_gd_fallback(rec, person_id, game_seed, now_season, update_power, budget_ms_override, had_way_init, track_diag)


## Batched stage-up for S2 `stage_up_slots`: Phase 1 pre-alloc, 1 C++ `allocate_stage_ups_batch` call, Phase 3 post-alloc.
func on_stage_up_batch(recs: Array, game_seed: String, now_season: int, update_power: bool = true, budget_ms_override: float = 0.0) -> Array:
	if _db == null or recs.is_empty(): return []
	var use_nat: bool = not force_gdscript_allocator and not _NativeDaoDoAllocator.force_gdscript and _tree != null and _ensure_native_handles() and _native_core.has_method(&"allocate_stage_ups_batch")
	var be_box: Array = [0]
	var out: Array = _Fast.on_stage_up_batch(self, recs, game_seed, now_season, update_power, budget_ms_override, use_nat, _starter_cfg(_gd) if use_nat else {}, be_box)
	alloc_timeout_count += int(be_box[0])
	return out


## Dynamically advances a non-beast, non-player NPC's build upon a realm breakthrough
## (`realm_index -> r', stage = 0`; npc-builds.md Rule 6b, Rules 4d/F1/F4, AC-NB-11, `#13` OQ `#26` & `#30`, `AC-ID-102`).
## Calls `db.mark_hook_dirty(person_id)` defensively for non-WorldTicker callers, runs `on_stage_up` steps at `(r', 0)`
## on keyed stream `"%s:npc_grow:%s:%d:0"` (`0` `session.rng` draws), runs the prioritized unequipped held-gear equip
## pass (completing worn sets first, uncapped by `artifacts_max` up to full Rule 11 `EquipSlots` capacity), unlocks
## additional auxiliary technique slots (stamping materialized manuals `bound: true`), advances craft skills by
## `+skill_level_per_realm` (capped at `skill_level_max`), performs Market-aware 0-LT baseline technique (`bound: true`)
## and tier-`r'` artifact refresh, and commits strictly `#24`-owned build keys via selective in-place write-back.
## Returns `{ok, delta_points, level_peak, equipped_held, aux_unlocked, baseline_tech_upgraded, baseline_artifact_rolled}`.
func on_breakthrough(
	person_id: String, game_seed: String, now_season: int, update_power: bool = true, budget_ms_override: float = NAN
) -> Dictionary:
	if _db == null or person_id == "":
		return {"ok": false}
	var rec: Dictionary = _db.get_record("people", person_id)
	if not _is_living_npc(rec, true):
		return {"ok": false}
	_db.sync_purse(person_id)
	_db.mark_hook_dirty(person_id)
	var c := Character.from_dict(rec)
	c.stage = 0
	rec["stage"] = 0
	var eff_seed: String = _resolve_grow_seed(game_seed)
	var bt_rng := RandomNumberGenerator.new()
	bt_rng.seed = RngUtils.stable_hash("%s:npc_grow:%s:%d:0" % [eff_seed, person_id, c.realm_index])
	var had_way_before: bool = not c.ways_unlocked.is_empty()
	if c.realm_index >= 2 and not had_way_before:
		var bt_year: int = now_season / 4 if now_season > 0 else 0
		var bt_season: int = now_season % 4 if now_season > 0 else 0
		if not c.scripted_dao.is_empty():
			DaoWay.try_awaken_scripted(c, _gd, _db, bt_year, bt_season, false)
		elif c.canonical_dao != "":
			var live_id: String = DaoWay.resolve_live_way_id(_gd, c.canonical_dao, "")
			if live_id != "":
				c.ways_unlocked = [live_id]
				DaoWay.log_npc_way_fact(
					_db, _gd, c.id, c.name, c.location_id, c.realm_index, live_id, bt_year, bt_season
				)
			else:
				DaoWay.npc_roll_way(c, _gd, _db, eff_seed, null, bt_year, bt_season)
		else:
			DaoWay.npc_roll_way(c, _gd, _db, eff_seed, null, bt_year, bt_season)
	var sc_bt: Dictionary = _starter_cfg(_gd)
	var nb_bt: Dictionary = sc_bt["nb_ref"] as Dictionary
	var is_authored_cast: bool = _is_rec_authored_cast(rec)
	var delta_pts: int = _apply_stage_up_steps(c, bt_rng, now_season, budget_ms_override, had_way_before, {"is_authored_cast": is_authored_cast, "allow_synergistic_keystone": true})
	var held_res: Dictionary = _equip_held_gear_on_breakthrough(c)
	var held_pre: StatSheet = held_res.get("pre_sheet", null) as StatSheet
	var held_sheet: StatSheet = held_res.sheet as StatSheet
	var exception: String = str(rec.get("exception", ""))
	var aux_unlocked: int = _unlock_aux_on_breakthrough(c, bt_rng, exception, is_authored_cast, nb_bt)
	_advance_skills_on_breakthrough(c, nb_bt)
	var refresh_res: Dictionary = _baseline_refresh_on_breakthrough(
		c, bt_rng, held_sheet, exception, is_authored_cast, nb_bt
	)
	var tech_dirty: bool = aux_unlocked > 0 or bool(refresh_res.get("tech_dirty", true))
	var item_dirty: bool = int(refresh_res.get("relics_raised", 0)) > 0 or bool(refresh_res.get("item_equipped", false))
	var bt_sheet: StatSheet = null
	if not tech_dirty and not item_dirty and held_sheet != null:
		bt_sheet = held_sheet
	elif not tech_dirty and held_pre != null:
		bt_sheet = held_pre.clone_and_apply_items(c, _gd, _db)
	if c.realm_index >= 2 and c.natal_item_id == "":
		attune_npc_natal(c, _gd, _db, _tree, now_season, true, bt_sheet)
		if c.natal_item_id != "":
			bt_sheet = held_pre.clone_and_apply_items(c, _gd, _db) if (not tech_dirty and held_pre != null) else null
	if bool(sc_bt["has_diag_file"]) and (bool(sc_bt["npc_use_diag"]) or not c.diagram.is_empty()):
		if not (bool(sc_bt["npc_use_diag"]) and c.diagram.is_empty() and not _Fast.has_basic_diag_elig_fast(c, _gd, _db, _diag_elig_meta(_gd))):
			if bt_sheet == null:
				bt_sheet = StatSheet.build_combat(c, _gd, _db, _tree)
			refresh_npc_diagram(c, _gd, _db, bt_sheet, _tree, true)
	if is_talisman_pouch_eligible(c) or not c.talisman_pouch.is_empty():
		populate_talisman_pouch(c, _gd, _db, _items, eff_seed, true)
	_write_build_fields(rec, c, update_power, bt_sheet, true)
	_db.put("people", rec)
	if c.realm_index >= 2 and str(rec.get("natal_item_id", "")) != "":
		sync_natal_pause(_db, _gd, _tree, person_id, now_season)
	return {
		"ok": true,
		"delta_points": delta_pts,
		"level_peak": c.level_peak,
		"equipped_held": held_res.equipped_ids,
		"aux_unlocked": aux_unlocked,
		"baseline_tech_upgraded": bool(refresh_res.tech_upgraded),
		"baseline_artifact_rolled": bool(refresh_res.artifact_rolled),
		"relics_raised": int(refresh_res.get("relics_raised", 0)),
	}


# --- Unified Post-Worldgen NPC Equip / Surplus-Swap Contract (npc-builds.md Rule 10, AC-NB-19) -----------------------


func _is_artifact_unique(it: Dictionary) -> bool:
	var named_id: String = str(it.get("named", ""))
	return bool(it.get("unique", false)) or (named_id != "" and _items.is_unique(named_id))


func _worn_set_piece_counts(c: Character) -> Dictionary:
	var out: Dictionary = {}
	for raw_eid in c.equipped:
		var named: String = str(_db.peek_record("items", str(raw_eid)).get("named", ""))
		if named == "":
			continue
		var sid: String = _ItemSets.set_of(_gd, named)
		if sid == "":
			continue
		if not out.has(sid):
			out[sid] = {}
		var smap: Dictionary = out[sid] as Dictionary
		smap[named] = int(smap.get(named, 0)) + 1
	return out


func _is_set_completing_piece(item_id: String, min_pieces: int, set_counts: Dictionary) -> bool:
	var named: String = str(_db.get_record("items", item_id).get("named", ""))
	if named == "":
		return false
	var sid: String = _ItemSets.set_of(_gd, named)
	if sid == "" or not set_counts.has(sid):
		return false
	var smap: Dictionary = set_counts[sid] as Dictionary
	if int(smap.get(named, 0)) != 1:
		return false
	var cur_n: int = smap.size()
	var after_n: int = cur_n - 1
	var sdef: Dictionary = _ItemSets.set_def(_gd, sid)
	var thresholds: Array = [min_pieces, Array(sdef.get("pieces", [])).size()]
	for raw_b in Array(sdef.get("bonuses", [])):
		if raw_b is Dictionary:
			thresholds.append(int((raw_b as Dictionary).get("pieces", min_pieces)))
	for req_p in thresholds:
		if int(req_p) >= min_pieces and cur_n >= int(req_p) and after_n < int(req_p):
			return true
	return false


func _set_priority_for_candidate(named_id: String, worn_sets: Dictionary, min_pieces: int) -> int:
	if named_id == "":
		return 0
	var sid: String = _ItemSets.set_of(_gd, named_id)
	if sid == "" or not worn_sets.has(sid):
		return 0
	var worn_named: Dictionary = worn_sets[sid] as Dictionary
	if worn_named.is_empty() or worn_named.has(named_id):
		return 0
	var new_count: int = worn_named.size() + 1
	var sdef: Dictionary = _ItemSets.set_def(_gd, sid)
	var total_pieces: int = Array(sdef.get("pieces", [])).size()
	if new_count == min_pieces or (total_pieces > 0 and new_count >= total_pieces):
		return 2
	for raw_b in Array(sdef.get("bonuses", [])):
		if raw_b is Dictionary and int((raw_b as Dictionary).get("pieces", min_pieces)) == new_count:
			return 2
	return 1


func _is_item_npc_forbidden(it: Dictionary) -> bool:
	if is_record_npc_forbidden(_gd, it):
		return true
	var named: String = str(it.get("named", ""))
	if named != "":
		var tpl: Dictionary = _gd.named_item(named)
		if not tpl.is_empty() and is_record_npc_forbidden(_gd, tpl):
			return true
	return false


func _is_ward_or_reserve_artifact(it: Dictionary) -> bool:
	if not _as_arr(it.get("wards")).is_empty() or not _as_arr(it.get("reserve_arts")).is_empty():
		return true
	var named: String = str(it.get("named", ""))
	if named != "":
		var lib_it: Dictionary = _as_dict(_as_dict(_gd.file("combat_library").get("items")).get(named))
		if not _as_arr(lib_it.get("wards")).is_empty() or not _as_arr(lib_it.get("reserve_arts")).is_empty():
			return true
		var ndef: Dictionary = _gd.named_item(named)
		if not _as_arr(ndef.get("wards")).is_empty() or not _as_arr(ndef.get("reserve_arts")).is_empty():
			return true
	var roles: Array = EquipSlots.roles(_gd, it)
	return roles.has("ward_gear")


func _try_displace_for_equip(
	c: Character,
	incoming: Dictionary,
	max_victim_tier: int = 999,
	allow_protected_upgrade: bool = true,
	allow_worldgen_unique_natal: bool = false
) -> Dictionary:
	var min_pieces: int = int(_gd.file("items_sets").get("constants", {}).get("set_bonus_min_pieces", 2))
	var set_counts: Dictionary = _worn_set_piece_counts(c)
	var inc_tier: int = int(incoming.get("tier", 0))
	var inc_unique: bool = _is_artifact_unique(incoming)
	var buckets: Array = [[], [], []]
	for raw_eid in c.equipped:
		var eid: String = str(raw_eid)
		var erec: Dictionary = _db.get_record("items", eid) if eid != "" else {}
		if erec.is_empty():
			continue
		var vtier: int = int(erec.get("tier", 0))
		if vtier > max_victim_tier:
			continue
		var is_uniq: bool = _is_artifact_unique(erec)
		var is_named: bool = str(erec.get("named", "")) != ""
		var is_protected: bool = (
			is_uniq
			or is_named
			or _is_ward_or_reserve_artifact(erec)
			or _is_set_completing_piece(eid, min_pieces, set_counts)
		)
		var entry := {"id": eid, "v_appraised": _MarketAppraisal.v_appraised(_gd, erec)}
		if c.natal_item_id != "" and eid == c.natal_item_id:
			if allow_worldgen_unique_natal and inc_unique and not is_uniq:
				(buckets[2] as Array).append(entry)
		elif not is_protected:
			(buckets[0] as Array).append(entry)
		elif allow_protected_upgrade and (inc_tier > vtier or inc_unique):
			(buckets[1] as Array).append(entry)
	var sort_v := func(a: Dictionary, b: Dictionary) -> bool:
		return (
			int(a.v_appraised) < int(b.v_appraised)
			if int(a.v_appraised) != int(b.v_appraised)
			else str(a.id) < str(b.id)
		)
	var orig_eq: Array = c.equipped.duplicate()
	var orig_slots: Dictionary = c.equip_slots.duplicate()
	var inc_id: String = str(incoming.get("id", ""))
	var pre_sheet: StatSheet = null
	for tier_list in buckets:
		(tier_list as Array).sort_custom(sort_v)
		for cand in tier_list as Array:
			if pre_sheet == null:
				pre_sheet = StatSheet.build_combat_pre_item(c, _gd, _db, _tree)
			var vid: String = str(cand.id)
			c.equipped.erase(vid)
			c.equip_slots.erase(vid)
			var slot: String = EquipSlots.slot_for(
				c, _gd, _db, pre_sheet.clone_and_apply_items(c, _gd, _db), incoming, "", true
			)
			if slot != "":
				c.equipped.append(inc_id)
				c.equip_slots[inc_id] = slot
				return {"ok": true, "displaced_id": vid, "slot": slot}
			c.equipped = orig_eq.duplicate()
			c.equip_slots = orig_slots.duplicate()
	return {"ok": false, "displaced_id": "", "slot": ""}


func _try_equip_item_on_char(
	c: Character, item: Dictionary, eval_ctx: Dictionary, sheet_hint: StatSheet = null
) -> Dictionary:
	var item_id: String = str(item.get("id", ""))
	if item_id == "":
		return {"equipped": false, "reason": "invalid_item", "slot": "", "displaced_id": ""}
	if c.equipped.has(item_id):
		return {
			"equipped": true,
			"reason": "already_equipped",
			"slot": str(c.equip_slots.get(item_id, "")),
			"displaced_id": ""
		}
	var wanted_slot: String = str(eval_ctx.get("target_slot", ""))
	if sheet_hint == null and wanted_slot == "":
		var bs: Dictionary = _assign_base_slots_fast(c.equipped, c.equip_slots, _gd, _db)
		var free: Dictionary = bs.free as Dictionary
		var slot_roles: Dictionary = bs.slot_roles as Dictionary
		for bslot in bs.base_names as Array:
			var bsn: String = str(bslot)
			if int(free[bslot]) > 0 and _art_fits_base_slot(_gd, slot_roles, item, bsn):
				c.equipped.append(item_id)
				c.equip_slots[item_id] = bsn
				return {"equipped": true, "reason": "", "slot": bsn, "displaced_id": ""}
		var extra_n: int = int(bs.extra_count)
		if extra_n < _realm_extra_slots(_gd, c.realm_index):
			var risk: Dictionary = _slot_risk_check(_gd, _tree, c, bs.arts as Dictionary)
			if not bool(risk.has_neg) and (extra_n == 0 or not bool(risk.has_single)):
				c.equipped.append(item_id)
				c.equip_slots[item_id] = EquipSlots.EXTRA
				return {"equipped": true, "reason": "", "slot": EquipSlots.EXTRA, "displaced_id": ""}
	var sheet: StatSheet = sheet_hint if sheet_hint != null else StatSheet.build_combat(c, _gd, _db, _tree)
	var slot: String = EquipSlots.slot_for(c, _gd, _db, sheet, item, wanted_slot, true)
	if slot == "" and wanted_slot != "":
		slot = EquipSlots.slot_for(c, _gd, _db, sheet, item, "", true)
	if slot != "":
		c.equipped.append(item_id)
		c.equip_slots[item_id] = slot
		return {"equipped": true, "reason": "", "slot": slot, "displaced_id": ""}
	var disp: Dictionary = _try_displace_for_equip(
		c,
		item,
		int(eval_ctx.get("max_victim_tier", 999)),
		bool(eval_ctx.get("allow_protected_upgrade", true)),
		bool(eval_ctx.get("reselect_natal", false)) or str(eval_ctx.get("source", "")) == "named_items",
	)
	if bool(disp.get("ok", false)):
		return {"equipped": true, "reason": "", "slot": str(disp.slot), "displaced_id": str(disp.displaced_id)}
	return {"equipped": false, "reason": "no_compatible_slot", "slot": "", "displaced_id": ""}


static func _equip_acquired_res(
	ok: bool,
	equipped: bool,
	reason: String,
	slot: String = "",
	displaced_id: String = "",
	nat_r: bool = false,
	nat_p: bool = false
) -> Dictionary:
	return {
		"ok": ok,
		"equipped": equipped,
		"reason": reason,
		"slot": slot,
		"displaced_id": displaced_id,
		"natal_reselected": nat_r,
		"natal_pause_synced": nat_p,
	}


## Unified post-worldgen NPC equip / surplus-swap contract (npc-builds.md Rule 10, AC-NB-19).
## Centralizes equipping across `WorldBuilder._step_named_items._equip_held`, `on_breakthrough`,
## Market `#20` Barter/Auction wins, inheritance, and Event Engine loot:
## 1. Refuses `shelf_protected: true` Rule 18 par manuals (`#20` Rule 5) and `npc: false` items.
## 2. For Market acquisitions (or whenever `g_eval` / `fit_raw` are supplied in [param eval_ctx]),
##    equips iff `g_eval > 0.0 and fit_raw >= 0.0`; otherwise leaves the item unequipped in surplus.
## 3. Places into a free Rule-11 slot via `EquipSlots.slot_for(..., true)` (honoring `single_artifact`);
##    if full, displaces the lowest-`V_appraised` compatible non-Natal, non-unique, non-set-completing
##    artifact to unequipped surplus; displaces a non-Natal protected piece only when incoming has
##    strictly higher `tier` or `unique == true`, and NEVER auto-breaks an active Natal bond for a
##    non-unique rolled piece.
## 4. When called from `WorldBuilder._step_named_items` (`source == "named_items"` or `reselect_natal: true`)
##    on a Core Formation+ recipient, immediately re-runs Rule 7 Natal target selection (preserving initial
##    `natal_base_seasons` and `natal_anchor_season`) so worldgen `unique` pieces take Priority 1.
## 5. Writes selectively in-place (preserving float `linh_thach` and foreign fields) and invokes
##    `BuildGenerator.sync_natal_pause(_db, _gd, _tree, pid, now_season)` whenever a CF+ NPC with
##    `natal_item_id != ""` equips or swaps an artifact.
## Returns `{ok, equipped, reason, slot, displaced_id, natal_reselected, natal_pause_synced}`.
func try_equip_acquired(pid: String, item_id: String, eval_ctx: Dictionary = {}) -> Dictionary:
	if _db == null or _gd == null or pid == "" or item_id == "":
		return _equip_acquired_res(false, false, "invalid_args")
	var rec: Dictionary = _db.get_record("people", pid)
	if not _is_living_npc(rec):
		return _equip_acquired_res(false, false, "invalid_npc")
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or (item.has("destroyed_year") and item.get("destroyed_year", null) != null):
		return _equip_acquired_res(false, false, "missing_item")
	if Market.is_npc_trade_banned(item):
		return _equip_acquired_res(false, false, "shelf_protected")
	if str(item.get("owner_id", "")) != pid:
		return _equip_acquired_res(false, false, "not_owned")
	if str(item.get("kind", "")) != "artifact":
		return _equip_acquired_res(true, false, "not_artifact")
	if bool(item.get("reserved", false)) or bool(item.get("consigned", false)) or str(item.get("auction_id", "")) != "":
		return _equip_acquired_res(false, false, "item_locked")
	if int(item.get("tier", 0)) > int(rec.get("realm_index", 0)):
		return _equip_acquired_res(true, false, "realm_too_high")
	if _is_item_npc_forbidden(item):
		return _equip_acquired_res(false, false, "npc_forbidden")
	var src: String = str(eval_ctx.get("source", ""))
	var is_market: bool = src in ["market", "barter", "auction"]
	if (
		(is_market and (float(eval_ctx.get("g_eval", 0.0)) <= 0.0 or float(eval_ctx.get("fit_raw", -1.0)) < 0.0))
		or (
			not is_market
			and (
				(eval_ctx.has("g_eval") and float(eval_ctx.get("g_eval", 0.0)) <= 0.0)
				or (eval_ctx.has("fit_raw") and float(eval_ctx.get("fit_raw", -1.0)) < 0.0)
			)
		)
	):
		return _equip_acquired_res(true, false, "market_gate_failed")
	_db.sync_purse(pid)
	var c := Character.from_dict(rec)
	var now_season: int = int(eval_ctx.get("now_season", Ties.now(_db)))
	var eq_res: Dictionary = _try_equip_item_on_char(c, item, eval_ctx)
	if not bool(eq_res.get("equipped", false)):
		return _equip_acquired_res(true, false, str(eq_res.get("reason", "no_compatible_slot")))
	var natal_reselected: bool = false
	var natal_changed: bool = false
	if (bool(eval_ctx.get("reselect_natal", false)) or src == "named_items") and c.realm_index >= 2:
		var prev_id: String = c.natal_item_id
		var new_target: String = pick_natal_target(c, _gd, _db, _tree)
		if new_target != "":
			if prev_id != "":
				if new_target != prev_id:
					c.natal_item_id = new_target
					natal_reselected = true
					natal_changed = true
			else:
				attune_npc_natal(c, _gd, _db, _tree, now_season, false)
				natal_reselected = c.natal_item_id != ""
				natal_changed = natal_reselected
	rec["equipped"] = c.equipped.duplicate()
	rec["equip_slots"] = c.equip_slots.duplicate()
	if natal_changed:
		rec["natal_item_id"] = c.natal_item_id
		rec["natal_base_seasons"] = maxi(0, c.natal_base_seasons)
		rec["natal_anchor_season"] = c.natal_anchor_season
		rec["natal_paused"] = c.natal_paused
	_db.put("people", rec)
	var natal_pause_synced: bool = (
		c.realm_index >= 2
		and str(rec.get("natal_item_id", "")) != ""
		and sync_natal_pause(_db, _gd, _tree, pid, now_season)
	)
	if (
		_gd.registry.has_file(Diagrams.FILE)
		and (bool(Diagrams.cfg(_gd).get("npc_use", false)) or not c.diagram.is_empty())
	):
		if refresh_npc_diagram(c, _gd, _db, StatSheet.build_combat(c, _gd, _db, _tree), _tree, false):
			rec["diagram"] = c.diagram.duplicate(true)
			_db.put("people", rec)
	_db_power_cache(_db).erase(pid)
	if bool(eval_ctx.get("update_power", true)):
		refresh_power(pid)
	return _equip_acquired_res(
		true,
		true,
		str(eq_res.get("reason", "")),
		str(eq_res.get("slot", "")),
		str(eq_res.get("displaced_id", "")),
		natal_reselected,
		natal_pause_synced
	)


func _equip_held_gear_on_breakthrough(c: Character) -> Dictionary:
	var equipped_set := {}
	for raw_eid in c.equipped:
		equipped_set[str(raw_eid)] = true
	var raw_cands: Array = []
	var any_named: bool = false
	for raw_it in _db.items_of(c.id):
		if not (raw_it is Dictionary): continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		if (
			str(it.get("kind", "")) != "artifact" or iid == "" or equipped_set.has(iid)
			or int(it.get("tier", 0)) > c.realm_index or bool(it.get("reserved", false))
			or bool(it.get("consigned", false)) or str(it.get("auction_id", "")) != ""
			or Market.is_npc_trade_banned(it) or _is_item_npc_forbidden(it)
		): continue
		if str(it.get("named", "")) != "": any_named = true
		raw_cands.append(it)
	if raw_cands.is_empty(): return {"equipped_ids": [], "sheet": null, "pre_sheet": null}
	var worn_sets: Dictionary = _worn_set_piece_counts(c) if any_named else {}
	var min_pieces: int = int(_gd.file("items_sets").get("constants", {}).get("set_bonus_min_pieces", 2)) if not worn_sets.is_empty() else 2
	var cands: Array = []
	for it in raw_cands:
		var named: String = str(it.get("named", ""))
		cands.append({"item": it, "id": str(it.get("id", "")), "set_prio": _set_priority_for_candidate(named, worn_sets, min_pieces) if not worn_sets.is_empty() else 0, "unique": 1 if bool(it.get("unique", false)) else 0, "named": 1 if named != "" else 0, "tier": int(it.get("tier", 0)), "grade": int(it.get("grade", 0)), "val": _items.value_of(it)})
	if cands.size() > 1:
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			for k in ["set_prio", "unique", "named", "tier", "grade", "val"]:
				if int(a[k]) != int(b[k]): return int(a[k]) > int(b[k])
			return str(a.id) < str(b.id))
	var pre_sheet: StatSheet = StatSheet.build_combat_pre_item(c, _gd, _db, _tree)
	var sheet: StatSheet = pre_sheet.clone_and_apply_items(c, _gd, _db)
	var equipped_ids: Array = []
	for entry in cands:
		var it: Dictionary = entry.item as Dictionary
		var iid: String = str(entry.id)
		var slot: String = EquipSlots.slot_for(c, _gd, _db, sheet, it, "", true)
		var did_equip: bool = false
		if slot != "":
			c.equipped.append(iid)
			c.equip_slots[iid] = slot
			did_equip = true
		elif int(entry.set_prio) >= 1 and bool(_try_displace_for_equip(c, it).get("ok", false)):
			did_equip = true
		if did_equip:
			equipped_ids.append(iid)
			var named_eq: String = str(it.get("named", ""))
			if named_eq != "":
				var sid_eq: String = _ItemSets.set_of(_gd, named_eq)
				if sid_eq != "":
					if not worn_sets.has(sid_eq):
						worn_sets[sid_eq] = {}
					(worn_sets[sid_eq] as Dictionary)[named_eq] = true
			sheet = pre_sheet.clone_and_apply_items(c, _gd, _db)
	return {"equipped_ids": equipped_ids, "sheet": sheet, "pre_sheet": pre_sheet}


static func _states_can_coexist(s1: Dictionary, s2: Dictionary) -> bool:
	var g1: String = str(s1.get("stance_group", "")).strip_edges()
	var g2: String = str(s2.get("stance_group", "")).strip_edges()
	if g1 != "" and g2 != "" and g1 == g2:
		return false
	var cw1_v: Variant = s1.get("coexists_with", null)
	var cw2_v: Variant = s2.get("coexists_with", null)
	if (cw1_v is bool and bool(cw1_v)) or str(cw1_v) == "*" or (cw2_v is bool and bool(cw2_v)) or str(cw2_v) == "*":
		return true
	var id1: String = str(s1.get("id", ""))
	var id2: String = str(s2.get("id", ""))
	if id2 != "":
		if cw1_v is Array and (cw1_v as Array).has(id2):
			return true
		if cw1_v is String and str(cw1_v) == id2:
			return true
	if id1 != "":
		if cw2_v is Array and (cw2_v as Array).has(id1):
			return true
		if cw2_v is String and str(cw2_v) == id1:
			return true
	if g1 != "" and g2 != "" and g1 != g2:
		return true
	return false


func _collect_held_effect_shorts(c: Character) -> Array:
	var meta: Dictionary = _alloc_lib_meta(_gd)
	var lib_items: Dictionary = meta["lib_items"] as Dictionary
	var lib_tech_effects: Dictionary = meta["lib_tech_effects"] as Dictionary
	var out: Array = []
	var seen: Dictionary = {}
	var add_ef := func(raw_ef: Variant) -> void:
		var ename: String = str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef)
		var short: String = ename.split(" (")[0].strip_edges()
		if short != "" and not seen.has(short):
			seen[short] = true
			out.append(short)
	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		var e: Dictionary = c.techniques.get(ks, {}) if ks != "" else {}
		if e.is_empty():
			continue
		var def_d: Dictionary = _as_dict(e.get("def"))
		var layer: int = int(e.get("layer", 1))
		var te_list: Array = _as_arr(def_d.get("effects"))
		if te_list.is_empty():
			te_list = _as_arr(lib_tech_effects.get(str(def_d.get("tech_id", ks))))
		for ef_v in te_list:
			if ef_v is Dictionary and layer < int((ef_v as Dictionary).get("unlock_layer", 1)):
				continue
			add_ef.call(ef_v)
	var worn_named: Array = []
	if _db != null:
		for raw_iid in c.equipped:
			var it: Dictionary = _db.get_record("items", str(raw_iid))
			var named: String = str(it.get("named", ""))
			if named == "":
				continue
			worn_named.append(named)
			for ef_v in _as_arr(_as_dict(lib_items.get(named)).get("effects")):
				add_ef.call(ef_v)
			for ef_v in _as_arr(_gd.named_item(named).get("effects")):
				add_ef.call(ef_v)
	if worn_named.size() >= 2 and _gd.registry != null and _gd.registry.has_file("items_sets"):
		var sets_data: Dictionary = _gd.file("items_sets")
		var min_pcs: int = int(_as_dict(sets_data.get("constants")).get("set_bonus_min_pieces", 2))
		var wn_set: Dictionary = {}
		for wn in worn_named:
			wn_set[str(wn)] = true
		for s_v in _as_arr(sets_data.get("sets")):
			if not (s_v is Dictionary):
				continue
			var sd: Dictionary = s_v as Dictionary
			var matched_n: int = 0
			for pc in _as_arr(sd.get("pieces")):
				if wn_set.has(str(pc)):
					matched_n += 1
			if matched_n < min_pcs:
				continue
			for bn_v in _as_arr(sd.get("bonuses")):
				if bn_v is Dictionary and matched_n >= int((bn_v as Dictionary).get("pieces", 99)) and (bn_v as Dictionary).get("effect", null) != null:
					add_ef.call((bn_v as Dictionary)["effect"])
	if _tree != null and not c.tree_nodes.is_empty():
		for tef in _tree.held_effects(c):
			add_ef.call(tef)
	if not c.way_nodes_open.is_empty():
		for wef in DaoWay.held_effects(c, _gd):
			add_ef.call(wef)
	return out


static func _popcount32(x: int) -> int:
	var v: int = x & 0xFFFFFFFF
	var cnt: int = 0
	while v != 0:
		v &= v - 1
		cnt += 1
	return cnt


func _build_aux_filter_ctx(c: Character) -> Dictionary:
	var meta: Dictionary = _alloc_lib_meta(_gd)
	var arts_meta: Dictionary = meta["arts"] as Dictionary
	var effs_meta: Dictionary = meta["effects"] as Dictionary
	var lib_arts: Dictionary = _as_dict(_gd.file("combat_library").get("arts"))
	var lib_items: Dictionary = meta["lib_items"] as Dictionary
	var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
	var el_mask_all: int = _NativeDaoDoAllocator.ELEMENT_TAG_MASK
	var existing_art_ids: Dictionary = {}
	var existing_stances: Array = []
	var st := {
		"has_non_metal_art": false,
		"has_song_art": false,
		"main_tags_mask": 0,
		"all_tags_mask": 0,
		"main_el_mask": 0,
		"agg_af": 0,
	}
	var main_elements: Array = []

	var record_art := func(aid: String, is_main: bool) -> void:
		if aid == "" or existing_art_ids.has(aid) or not lib_arts.has(aid):
			return
		existing_art_ids[aid] = true
		var a: Dictionary = lib_arts[aid] as Dictionary
		var am: Dictionary = _as_dict(arts_meta.get(aid))
		var tm: int = int(am.get("tags_mask", 0))
		var em: int = int(am.get("el_mask", 0))
		var af: int = int(am.get("flags", 0))
		st["all_tags_mask"] = int(st["all_tags_mask"]) | tm
		st["agg_af"] = int(st["agg_af"]) | af
		if is_main:
			st["main_tags_mask"] = int(st["main_tags_mask"]) | tm
			st["main_el_mask"] = int(st["main_el_mask"]) | em
		if aid != "the-handle-points-east" and (tm & _NativeDaoDoAllocator.TAG_METAL) == 0:
			st["has_non_metal_art"] = true
		if (af & _AF_SONG) != 0:
			st["has_song_art"] = true
		var has_stance_tag: bool = false
		for tg in _as_arr(a.get("tags")):
			if str(tg).strip_edges().to_lower() == "stance":
				has_stance_tag = true
				break
		if has_stance_tag and not _COEXISTING_STANCE_IDS.has(aid):
			for st_v in _as_arr(a.get("states")):
				if st_v is Dictionary and str((st_v as Dictionary).get("id", "")) != "":
					existing_stances.append(st_v as Dictionary)
					break

	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		var e: Dictionary = c.techniques.get(ks, {}) if ks != "" else {}
		if e.is_empty():
			continue
		var def_d: Dictionary = _as_dict(e.get("def"))
		var is_m: bool = ks == c.main_tech
		if is_m:
			for el_v in _as_arr(def_d.get("names")):
				var els: String = str(el_v)
				if els != "" and c.linh_can.has(els) and not main_elements.has(els):
					main_elements.append(els)
					st["main_el_mask"] = int(st["main_el_mask"]) | (int(tag_bits.get(els.to_lower(), 0)) & el_mask_all)
		var layer: int = int(e.get("layer", 1))
		for ab_v in _as_arr(def_d.get("abilities")):
			if ab_v is Dictionary and layer >= int((ab_v as Dictionary).get("unlock_layer", 1)):
				record_art.call(str((ab_v as Dictionary).get("ability_id", "")), is_m)
	var has_cham_weapon: bool = false
	var has_cung_weapon: bool = false
	if _db != null:
		for raw_iid in c.equipped:
			var it: Dictionary = _db.get_record("items", str(raw_iid))
			var named: String = str(it.get("named", ""))
			var base_k: String = str(it.get("base", ""))
			if named != "":
				var nb: String = str(_gd.named_item(named).get("base", ""))
				if nb != "":
					base_k = nb
				for raw_aid in _as_arr(_as_dict(lib_items.get(named)).get("arts")):
					record_art.call(str(raw_aid), false)
			if base_k == "cham":
				has_cham_weapon = true
			elif base_k == "cung":
				has_cung_weapon = true

	var only_tags: Array = []
	var has_protect_counter: bool = false
	var forbid_block: bool = false
	var forbidden_el_mask: int = 0
	for short_v in _collect_held_effect_shorts(c):
		var short: String = str(short_v)
		var emd: Dictionary = _as_dict(effs_meta.get(short))
		st["agg_af"] = int(st["agg_af"]) | int(emd.get("flags", 0))
		var ot: String = str(emd.get("only_tag", ""))
		if ot != "" and not only_tags.has(ot):
			only_tags.append(ot)
		if bool(emd.get("protect_counter", false)):
			has_protect_counter = true
		if bool(emd.get("block_shield", false)) or (int(emd.get("closed_mask", 0)) & _NativeDaoDoAllocator.PROF_CLOSED_BLOCK) != 0:
			forbid_block = true
		match short:
			"Fire Feeds Fire":
				forbidden_el_mask |= _NativeDaoDoAllocator.TAG_WATER
			"Frost Seal":
				forbidden_el_mask |= _NativeDaoDoAllocator.TAG_FIRE
			"Metal Begets Water":
				forbidden_el_mask |= _NativeDaoDoAllocator.TAG_WOOD
			"Water Begets Wood":
				forbidden_el_mask |= _NativeDaoDoAllocator.TAG_EARTH
			"Wood Begets Fire":
				forbidden_el_mask |= _NativeDaoDoAllocator.TAG_METAL

	var agg_af: int = int(st["agg_af"])
	var owned_el_mask: int = 0
	for ek in c.linh_can.elements:
		owned_el_mask |= int(tag_bits.get(str(ek).to_lower(), 0)) & el_mask_all
	for vk in c.linh_can.variants:
		owned_el_mask |= int(tag_bits.get(str(vk).to_lower(), 0)) & el_mask_all

	return {
		"existing_art_ids": existing_art_ids,
		"existing_stances": existing_stances,
		"has_handle_east": existing_art_ids.has("the-handle-points-east"),
		"has_non_metal_art": bool(st["has_non_metal_art"]),
		"has_remnant_unprotected": existing_art_ids.has("remnant-next-movement") and not has_protect_counter,
		"has_protect_counter": has_protect_counter,
		"has_song_art": bool(st["has_song_art"]),
		"forbid_block": forbid_block,
		"has_cham_no_bow": has_cham_weapon and not has_cung_weapon,
		"only_tags": only_tags,
		"forbidden_el_mask": forbidden_el_mask,
		"main_elements": main_elements,
		"main_el_mask": int(st["main_el_mask"]),
		"owned_el_mask": owned_el_mask,
		"main_tags_mask": int(st["main_tags_mask"]),
		"all_tags_mask": int(st["all_tags_mask"]),
		"has_heal": (agg_af & _AF_HEAL) != 0,
		"has_curse": (agg_af & _AF_CURSE) != 0,
		"has_status": (agg_af & _AF_STATUS) != 0,
		"has_companion": (c.beasts.size() + c.insect_colonies.size()) > 0 or (agg_af & _AF_SUMMON) != 0,
	}


func _aux_candidate_blocked(c: Character, cand: Dictionary, layers_per_realm: int, ctx: Dictionary) -> bool:
	if cand.is_empty():
		return true
	var tid: String = str(cand.get("tech_id", cand.get("id", "")))
	if tid == "" or c.techniques.has(tid) or is_record_npc_forbidden(_gd, cand) or not CongPhap.usable(c, cand):
		return true
	var meta: Dictionary = _alloc_lib_meta(_gd)
	var arts_meta: Dictionary = meta["arts"] as Dictionary
	var lib_arts: Dictionary = _as_dict(_gd.file("combat_library").get("arts"))
	var tag_bits: Dictionary = _NativeDaoDoAllocator.TAG_BITS
	var cap_layer: int = clampi(layers_per_realm * (c.realm_index + 1), 1, maxi(1, int(cand.get("layers", 1))))
	var tpl: Dictionary = _tech_template(_gd, tid)
	var abs_arr: Array = _as_arr(cand.get("abilities"))
	if abs_arr.is_empty() and not tpl.is_empty():
		abs_arr = _as_arr(tpl.get("abilities"))
	var pass_arr: Array = _as_arr(cand.get("passives"))
	if pass_arr.is_empty() and not tpl.is_empty():
		pass_arr = _as_arr(tpl.get("passives"))
	var bonus_arr: Array = _as_arr(cand.get("bonuses"))
	if bonus_arr.is_empty() and not tpl.is_empty():
		bonus_arr = _as_arr(tpl.get("bonuses"))
	var is_adapted: bool = bool(cand.get("adapted_copy", false))
	var existing_art_ids: Dictionary = ctx["existing_art_ids"] as Dictionary
	var existing_stances: Array = ctx["existing_stances"] as Array
	var only_tags: Array = ctx["only_tags"] as Array
	var forbidden_el_mask: int = int(ctx.get("forbidden_el_mask", 0))
	var forbid_block: bool = bool(ctx.get("forbid_block", false))
	var has_cham_no_bow: bool = bool(ctx.get("has_cham_no_bow", false))
	var cand_stances: Array = []
	var cand_af: int = 0
	var cand_has_remnant: bool = false
	var cand_has_other_song: bool = false
	var cand_has_handle_east: bool = false
	var cand_has_non_metal: bool = false

	for ab_v in abs_arr:
		if not (ab_v is Dictionary):
			continue
		var ab: Dictionary = ab_v as Dictionary
		if cap_layer < int(ab.get("unlock_layer", 1)):
			continue
		var aid: String = str(ab.get("ability_id", ""))
		if aid == "" or not lib_arts.has(aid):
			continue
		var a: Dictionary = lib_arts[aid] as Dictionary
		var am: Dictionary = _as_dict(arts_meta.get(aid))
		var tm: int = int(am.get("tags_mask", 0))
		var em: int = int(am.get("el_mask", 0))
		var af: int = int(am.get("flags", 0))
		cand_af |= af

		# 1. Stance collision check (LINT-B12)
		if (aid == "rooted-form" and existing_art_ids.has("thorn-rain")) or (aid == "thorn-rain" and existing_art_ids.has("rooted-form")):
			return true
		var is_stance: bool = false
		for tg in _as_arr(a.get("tags")):
			if str(tg).strip_edges().to_lower() == "stance":
				is_stance = true
				break
		if is_stance and not _COEXISTING_STANCE_IDS.has(aid):
			var st_new: Dictionary = {}
			for st_v in _as_arr(a.get("states")):
				if st_v is Dictionary and str((st_v as Dictionary).get("id", "")) != "":
					st_new = st_v as Dictionary
					break
			if not st_new.is_empty():
				if existing_stances.size() + cand_stances.size() >= 2:
					return true
				for st_old in existing_stances:
					if not _states_can_coexist(st_old as Dictionary, st_new):
						return true
				for st_c in cand_stances:
					if not _states_can_coexist(st_c as Dictionary, st_new):
						return true
				cand_stances.append(st_new)

		# 2. Sequence-breaker check (LINT-B17)
		if aid == "the-handle-points-east":
			cand_has_handle_east = true
		elif (tm & _NativeDaoDoAllocator.TAG_METAL) == 0:
			cand_has_non_metal = true
		if aid == "remnant-next-movement":
			cand_has_remnant = true
		elif (af & _AF_SONG) != 0:
			cand_has_other_song = true
		if bool(ctx["has_handle_east"]) and aid != "the-handle-points-east" and (tm & _NativeDaoDoAllocator.TAG_METAL) == 0:
			return true
		if aid == "the-handle-points-east" and bool(ctx["has_non_metal_art"]):
			return true
		if bool(ctx["has_remnant_unprotected"]) and aid != "remnant-next-movement" and (af & _AF_SONG) != 0:
			return true
		if aid == "remnant-next-movement" and not bool(ctx["has_protect_counter"]) and bool(ctx["has_song_art"]):
			return true

		# 2b. Homograph weapon-tag guard (LINT-B20: reject bow arts when carrying base:cham without base:cung)
		if has_cham_no_bow and (af & _AF_BOW) != 0:
			return true

		# 3. only_tag compatibility check (LINT-B01)
		for ot_v in only_tags:
			var ot: String = str(ot_v)
			var ot_bit: int = int(tag_bits.get(ot, 0))
			if ot_bit != 0:
				if (tm & ot_bit) == 0:
					return true
			else:
				var found_raw: bool = false
				for tg in _as_arr(a.get("tags")):
					if str(tg).strip_edges().to_lower() == ot:
						found_raw = true
						break
				if not found_raw:
					return true

		# 4. Root-gate check (LINT-B07: requires.root_has purity >= 40 unless adapted_copy)
		if not is_adapted:
			var req: Dictionary = _as_dict(a.get("requires"))
			var rh_v: Variant = req.get("root_has", null)
			var rh_arr: Array = [rh_v] if rh_v is String else _as_arr(rh_v)
			for req_el_v in rh_arr:
				var req_el: String = str(req_el_v).strip_edges().to_lower()
				if req_el == "":
					continue
				var vk: String = str(_CANON_TO_VN_ROOT.get(req_el, req_el))
				if c.linh_can.purity(vk) < 40.0 - 1e-9:
					return true

		# 5. Keystone-forbidden element check (LINT-B03: e.g., no Fire art on Frost Seal)
		if forbidden_el_mask != 0 and (em & forbidden_el_mask) != 0:
			return true

	# 2c. Intra-manual sequence-breaker check (LINT-B17): e.g. shao-remnant-score carries both remnant-next-movement
	# and other [song] arts, so it requires protect_counter (Unbroken Measure) to avoid self-resetting.
	if cand_has_remnant and not bool(ctx["has_protect_counter"]) and (bool(ctx["has_song_art"]) or cand_has_other_song):
		return true
	if cand_has_handle_east and (bool(ctx["has_non_metal_art"]) or cand_has_non_metal):
		return true

	# 6. Closed-stat & unscoped dead mechanic passive check (LINT-B02 / LINT-B20 / LINT-B19 / LINT-B08)
	if forbid_block:
		for mod_arr in [pass_arr, bonus_arr]:
			for mv in mod_arr:
				if not (mv is Dictionary):
					continue
				var md: Dictionary = mv as Dictionary
				var mk: String = str(md.get("key", md.get("stat", "")))
				if (mk == "block_rating" or mk == "block_pct" or mk == "block") and float(md.get("value", 0.0)) > 0.0:
					return true
	var p_heal: float = 0.0
	var p_curse: float = 0.0
	var p_status: float = 0.0
	var p_comp: bool = false
	for pv in pass_arr:
		if not (pv is Dictionary):
			continue
		var pd: Dictionary = pv as Dictionary
		var psc: Array = _as_arr(pd.get("scope"))
		var pk: String = str(pd.get("key", pd.get("stat", "")))
		var pval: float = float(pd.get("value", 0.0))
		if has_cham_no_bow:
			for sc_v in psc:
				if str(sc_v).strip_edges().to_lower() == "bow":
					return true
		if pk.begins_with("companion_"):
			p_comp = true
		elif psc.is_empty():
			if pk == "healing_pct":
				p_heal += pval
			elif pk == "curse_effect_pct":
				p_curse += pval
			elif pk == "status_duration_pct":
				p_status += pval
	if p_heal >= 10.0 and not bool(ctx.get("has_heal", false)) and (cand_af & _AF_HEAL) == 0:
		return true
	if p_curse >= 15.0 and not bool(ctx.get("has_curse", false)) and (cand_af & _AF_CURSE) == 0:
		return true
	if p_status >= 25.0 and not bool(ctx.get("has_status", false)) and (cand_af & _AF_STATUS) == 0:
		return true
	if p_comp and not bool(ctx.get("has_companion", false)) and (cand_af & _AF_SUMMON) == 0:
		return true
	return false


func _aux_synergy_score(
	cand: Dictionary, layers_per_realm: int, realm_index: int, ctx: Dictionary, want_body: bool = false
) -> int:
	var score: int = 0
	var main_els: Array = ctx["main_elements"] as Array
	var cand_names: Array = _as_arr(cand.get("names"))
	var matched_names: int = 0
	for el_v in cand_names:
		if main_els.has(str(el_v)):
			score += 20
			matched_names += 1
	if not cand_names.is_empty() and matched_names == cand_names.size():
		score += 12
	var main_tags: int = int(ctx.get("main_tags_mask", 0))
	var all_tags: int = int(ctx.get("all_tags_mask", main_tags))
	var main_el_mask: int = int(ctx.get("main_el_mask", 0))
	var owned_el_mask: int = int(ctx.get("owned_el_mask", 0))
	var arts_meta: Dictionary = _alloc_lib_meta(_gd)["arts"] as Dictionary
	var cap_layer: int = clampi(layers_per_realm * (realm_index + 1), 1, maxi(1, int(cand.get("layers", 1))))
	var unlocked_cnt: int = 0
	for ab_v in _as_arr(cand.get("abilities")):
		if ab_v is Dictionary and cap_layer >= int((ab_v as Dictionary).get("unlock_layer", 1)):
			unlocked_cnt += 1
			var am: Dictionary = _as_dict(arts_meta.get(str((ab_v as Dictionary).get("ability_id", ""))))
			var tm: int = int(am.get("tags_mask", 0))
			var em: int = int(am.get("el_mask", 0))
			if em != 0 and main_el_mask != 0 and (em & main_el_mask) == 0:
				score -= 16 if (owned_el_mask != 0 and (em & owned_el_mask) == 0) else 8
			score += 4 * _popcount32(tm & all_tags)
			if (tm & main_tags) != 0:
				score += 3
	if unlocked_cnt >= 2:
		score += 10
	score += 4 * int(cand.get("tier", 0))
	var tkind: String = str(cand.get("tech_kind", ""))
	if want_body and tkind == "body":
		score += 15
	if tkind == "secret" and not main_els.is_empty() and not cand_names.is_empty():
		var h: float = CongPhap.harmony(_gd, cand_names, main_els)
		if h < 1.0 - 1e-6:
			score -= 25
		elif h > 1.0 + 1e-6:
			score += 8
	return score


func _pick_synergistic_canon_template(
	c: Character,
	tech_kinds: Array,
	max_tier: int,
	layers_per_realm: int,
	aux_ctx: Dictionary,
	rng: RandomNumberGenerator = null,
	want_body: bool = false,
	min_tier: int = 0
) -> String:
	return _CanonCache.pick(_gd, _alloc_lib_meta(_gd), c, tech_kinds, max_tier, layers_per_realm, aux_ctx, rng, want_body, min_tier)


func _unlock_aux_on_breakthrough(
	c: Character, bt_rng: RandomNumberGenerator, exception: String = "", is_authored_cast: bool = false, nb_opt: Dictionary = {}
) -> int:
	var cfg: Dictionary = nb_opt if not nb_opt.is_empty() else _gd.world_gen().npc_builds
	var aux_by_realm: Array = cfg.get("aux_techniques_by_realm", [0])
	if aux_by_realm.is_empty():
		return 0
	var target_aux: int = mini(int(aux_by_realm[mini(c.realm_index, aux_by_realm.size() - 1)]), c.aux_tech.size())
	var pre_filled: int = 0; var need_work: bool = false
	for x0 in c.aux_tech:
		var xs0: String = str(x0)
		if xs0 != "":
			pre_filled += 1
			if not need_work and c.realm_index >= 1 and (xs0.begins_with("dia_") or _is_stub_tech_candidate(_as_dict((c.techniques.get(xs0, {}) as Dictionary).get("def")))): need_work = true
	if not need_work and pre_filled >= target_aux: return 0
	var tier_max: int = int(cfg.get("cong_phap_tier_max", 3))
	var layers_per_realm: int = int(cfg.get("tech_layers_per_realm", 3))
	var aux_retries: int = maxi(0, int(cfg.get("aux_retry_attempts", 3)))
	var lib: float = _scripture_tier_bonus(c.sect_id)
	var body: bool = Array(cfg.get("aux_body_archetypes", [])).has(c.archetype)
	var lineage: Dictionary = _sect_lineage_for(c, exception)
	var sect_rec: Dictionary = _sect_rec_for(c, exception)
	var own: Array = c.linh_can.elements.keys()
	own.sort()
	var added: int = 0
	var aux_ctx: Dictionary = _build_aux_filter_ctx(c)
	var pool_kinds: Array = ["body", "secret"] if body else ["secret"]
	var max_aux_tier: int = mini(c.realm_index, tier_max)

	# Step 1: Upgrade gen_* / dia_* / 0-ability stub aux manuals on breakthrough (r' >= 1) to clean real canons.
	if c.realm_index >= 1:
		for idx in c.aux_tech.size():
			var cur_k: String = str(c.aux_tech[idx])
			if cur_k == "":
				continue
			var cur_e: Dictionary = c.techniques.get(cur_k, {})
			var cur_def: Dictionary = _as_dict(cur_e.get("def"))
			var is_stub: bool = cur_k.begins_with("dia_") or _is_stub_tech_candidate(cur_def)
			if not is_stub or _tech_has_gear_art_dependency(c, cur_e, cur_k):
				continue
			var repl_id: String = _pick_lineage_aux_id(c, lineage, body, aux_ctx, layers_per_realm)
			if repl_id != "" and _is_stub_tech_candidate(_tech_template(_gd, repl_id)):
				repl_id = ""
			if repl_id == "" and not body:
				var v_cand: String = pick_accepted_variant_template(_gd, c, sect_rec, max_aux_tier, "secret", bt_rng)
				if v_cand != "":
					var v_tpl: Dictionary = _tech_template(_gd, v_cand)
					if not _is_stub_tech_candidate(v_tpl) and not _aux_candidate_blocked(c, v_tpl, layers_per_realm, aux_ctx):
						repl_id = v_cand
			if repl_id == "":
				repl_id = _pick_synergistic_canon_template(
					c, pool_kinds, max_aux_tier, layers_per_realm, aux_ctx, bt_rng, body, 0
				)
			if repl_id != "":
				var learned_repl: String = _learn_lineage_template(c, repl_id, layers_per_realm, false, true)
				if learned_repl != "":
					c.aux_tech[idx] = learned_repl
					added += 1
					aux_ctx = _build_aux_filter_ctx(c)

	# Step 2: Fill empty aux slots up to target_aux with synergistic real canons.
	var filled_aux: int = 0
	for x in c.aux_tech:
		if str(x) != "":
			filled_aux += 1
	while filled_aux < target_aux:
		var slot_idx: int = -1
		for idx in c.aux_tech.size():
			if str(c.aux_tech[idx]) == "":
				slot_idx = idx
				break
		if slot_idx < 0:
			break
		var lin_aux_id: String = _pick_lineage_aux_id(c, lineage, body, aux_ctx, layers_per_realm)
		if lin_aux_id != "" and not _is_stub_tech_candidate(_tech_template(_gd, lin_aux_id)):
			var learned_id: String = _learn_lineage_template(c, lin_aux_id, layers_per_realm, false, true)
			if learned_id != "":
				c.aux_tech[slot_idx] = learned_id
				filled_aux += 1
				added += 1
				aux_ctx = _build_aux_filter_ctx(c)
				continue
		var t_aux: int = clampi(
			int(float(c.realm_index) * float(cfg.cong_phap_tier_per_realm) + bt_rng.randf() + lib), 0, tier_max
		)
		if not body:
			var var_aux_id: String = pick_accepted_variant_template(_gd, c, sect_rec, t_aux, "secret", bt_rng)
			if var_aux_id != "":
				var vt: Dictionary = _tech_template(_gd, var_aux_id)
				if not _is_stub_tech_candidate(vt) and not _aux_candidate_blocked(c, vt, layers_per_realm, aux_ctx):
					var v_learned_id: String = _learn_lineage_template(c, var_aux_id, layers_per_realm, false, true)
					if v_learned_id != "":
						c.aux_tech[slot_idx] = v_learned_id
						filled_aux += 1
						added += 1
						aux_ctx = _build_aux_filter_ctx(c)
						continue
		var syn_aux_id: String = _pick_synergistic_canon_template(
			c, pool_kinds, max_aux_tier, layers_per_realm, aux_ctx, bt_rng, body, 0
		)
		if syn_aux_id != "":
			var s_learned_id: String = _learn_lineage_template(c, syn_aux_id, layers_per_realm, false, true)
			if s_learned_id != "":
				c.aux_tech[slot_idx] = s_learned_id
				filled_aux += 1
				added += 1
				aux_ctx = _build_aux_filter_ctx(c)
				continue
		var pref_els: Array = aux_ctx["main_elements"] as Array
		var strongest_el: String = c.linh_can.strongest_element()
		var names: Array = []
		if not body:
			if bool(aux_ctx["has_handle_east"]) and c.linh_can.has("kim"):
				names = ["kim"]
			elif not pref_els.is_empty():
				names = [str(pref_els[0])]
			elif strongest_el != "":
				names = [strongest_el]
			elif not own.is_empty():
				names = [str(RngUtils.pick(bt_rng, own))]
		var skip_gen_bloat: bool = is_authored_cast and (aux_ctx["existing_art_ids"] as Dictionary).size() >= 4
		var bad_aux := func(x: Dictionary, _fb: bool) -> bool:
			if skip_gen_bloat and _is_stub_tech_candidate(x):
				return true
			return _aux_candidate_blocked(c, x, layers_per_realm, aux_ctx)
		var aux: Dictionary = _roll_cp_with_retries(
			bt_rng, t_aux, names, {"kind": "body" if body else "secret"}, aux_retries, bad_aux, not skip_gen_bloat
		)
		if aux.is_empty() or bad_aux.call(aux, true):
			break
		c.aux_tech[slot_idx] = _commit_manual(c, aux, layers_per_realm, true)
		filled_aux += 1
		added += 1
		aux_ctx = _build_aux_filter_ctx(c)
	return added


func _advance_skills_on_breakthrough(c: Character, nb_opt: Dictionary = {}) -> void:
	var cfg: Dictionary = nb_opt if not nb_opt.is_empty() else _gd.world_gen().npc_builds
	var per_realm: int = int(cfg.get("skill_level_per_realm", 2))
	var lv_min: int = int(cfg.get("skill_level_min", 1))
	var lv_max: int = maxi(lv_min, int(cfg.get("skill_level_max", 9)))
	for sk in c.skills.keys():
		var entry: Variant = c.skills[sk]
		var cur_lv: int = int((entry as Dictionary).get("level", 0)) if entry is Dictionary else int(entry)
		if cur_lv >= 1:
			var next_lv: int = mini(lv_max, cur_lv + per_realm)
			if entry is Dictionary:
				(entry as Dictionary)["level"] = next_lv
			else:
				c.skills[str(sk)] = {"level": next_lv, "xp": 0.0}
	var arch_skill: String = str(cfg.get("archetype_skills", {}).get(c.archetype, ""))
	var call_skill: String = str(
		cfg.get("calling_skills", _DEFAULT_CALLING_SKILLS).get(str(c.npc_traits.get("calling", "")), "")
	)
	for imp in [arch_skill, call_skill]:
		if imp != "" and c.skill_level(imp) < 1:
			c.skills[imp] = {"level": clampi(per_realm, lv_min, lv_max), "xp": 0.0}


func _is_stub_tech_candidate(cand: Dictionary) -> bool:
	if cand.is_empty():
		return true
	var tid: String = str(cand.get("tech_id", cand.get("id", "")))
	if tid == "" or tid.begins_with("gen_") or str(cand.get("origin", "")) == "generated":
		return true
	var tpl: Dictionary = _tech_template(_gd, tid)
	if not tpl.is_empty():
		return _as_arr(tpl.get("abilities")).is_empty()
	return _as_arr(cand.get("abilities")).is_empty()


func _required_art_ids_from_gear(c: Character) -> Dictionary:
	var req: Dictionary = {}
	if _db == null or c.equipped.is_empty():
		return req
	var meta: Dictionary = _alloc_lib_meta(_gd)
	var effs_meta: Dictionary = meta["effects"] as Dictionary
	var lib_items: Dictionary = meta["lib_items"] as Dictionary
	var worn_named: Array = []
	var scan_eff := func(raw_ef: Variant) -> void:
		var ename: String = str((raw_ef as Dictionary).get("name", "")) if raw_ef is Dictionary else str(raw_ef)
		var short: String = ename.split(" (")[0].strip_edges()
		if short == "":
			return
		var emd: Dictionary = _as_dict(effs_meta.get(short))
		for aid_v in _as_arr(emd.get("req_art_ids")):
			var aids: String = str(aid_v)
			if aids != "":
				req[aids] = true
	for raw_iid in c.equipped:
		var it: Dictionary = _db.peek_record("items", str(raw_iid))
		var named: String = str(it.get("named", ""))
		if named == "":
			continue
		worn_named.append(named)
		for ef_v in _as_arr(_as_dict(lib_items.get(named)).get("effects")):
			scan_eff.call(ef_v)
		for ef_v in _as_arr(_gd.named_item(named).get("effects")):
			scan_eff.call(ef_v)
	if worn_named.size() >= 2 and _gd.registry != null and _gd.registry.has_file("items_sets"):
		var sets_data: Dictionary = _gd.file("items_sets")
		var min_pcs: int = int(_as_dict(sets_data.get("constants")).get("set_bonus_min_pieces", 2))
		var wn_set: Dictionary = {}
		for wn in worn_named:
			wn_set[str(wn)] = true
		for s_v in _as_arr(sets_data.get("sets")):
			if not (s_v is Dictionary):
				continue
			var sd: Dictionary = s_v as Dictionary
			var matched_n: int = 0
			for pc in _as_arr(sd.get("pieces")):
				if wn_set.has(str(pc)):
					matched_n += 1
			if matched_n < min_pcs:
				continue
			for bn_v in _as_arr(sd.get("bonuses")):
				if bn_v is Dictionary and matched_n >= int((bn_v as Dictionary).get("pieces", 99)) and (bn_v as Dictionary).get("effect", null) != null:
					scan_eff.call((bn_v as Dictionary)["effect"])
	return req


func _tech_has_gear_art_dependency(c: Character, entry: Dictionary, tech_key: String) -> bool:
	if entry.is_empty():
		return false
	var req: Dictionary = _required_art_ids_from_gear(c)
	if req.is_empty():
		return false
	var t_def: Dictionary = _as_dict(entry.get("def"))
	var t_aids: Dictionary = {}
	for ab_v in _as_arr(t_def.get("abilities")):
		if ab_v is Dictionary:
			var aid: String = str((ab_v as Dictionary).get("ability_id", ""))
			if aid != "":
				t_aids[aid] = true
	if t_aids.is_empty():
		return false
	var other_aids: Dictionary = {}
	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		if ks == "" or ks == tech_key:
			continue
		var oe: Dictionary = c.techniques.get(ks, {})
		for ab_v in _as_arr(_as_dict(oe.get("def")).get("abilities")):
			if ab_v is Dictionary:
				other_aids[str((ab_v as Dictionary).get("ability_id", ""))] = true
	if _db != null:
		var lib_items: Dictionary = _alloc_lib_meta(_gd)["lib_items"] as Dictionary
		for raw_iid in c.equipped:
			var named: String = str(_db.peek_record("items", str(raw_iid)).get("named", ""))
			if named != "":
				for raw_aid in _as_arr(_as_dict(lib_items.get(named)).get("arts")):
					other_aids[str(raw_aid)] = true
	for aid in t_aids:
		if req.has(aid) and not other_aids.has(aid):
			return true
	return false


func _main_tech_has_gear_art_dependency(c: Character, main_entry: Dictionary) -> bool:
	return _tech_has_gear_art_dependency(c, main_entry, c.main_tech)


func _raise_signature_gear_on_breakthrough(c: Character) -> int:
	if _db == null or c == null or c.equipped.is_empty():
		return 0
	var cap_tier: int = mini(c.realm_index, 4)
	if cap_tier <= 0:
		return 0
	var raised: int = 0
	for raw_iid in c.equipped:
		var iid: String = str(raw_iid)
		if iid == "":
			continue
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty() or str(it.get("owner_id", "")) != c.id:
			continue
		if not _items.is_tier_raise_eligible(it):
			continue
		var is_sig: bool = (
			bool(it.get("unique", false))
			or str(it.get("named", "")) != ""
			or (c.natal_item_id != "" and iid == c.natal_item_id)
		)
		if not is_sig:
			continue
		var cur_tier: int = int(it.get("tier", 0))
		if cur_tier < 0 or cur_tier >= cap_tier:
			continue
		var target_tier: int = mini(cur_tier + 1, cap_tier)
		if _items.apply_tier_raise(it, target_tier):
			_db.put("items", it)
			raised += 1
	return raised


func _populate_second_tech_on_breakthrough(
	c: Character, bt_rng: RandomNumberGenerator, layers_per_realm: int, tier_max: int
) -> bool:
	var second_cap: int = int(_gd.cong_phap_file().get("second_main_capability", 6))
	if not c.has_capability(second_cap) or c.second_tech != "" or CongPhap.main_entry(c).is_empty():
		return false
	var aux_ctx: Dictionary = _build_aux_filter_ctx(c)
	var picked_id: String = _pick_synergistic_canon_template(
		c, ["main"], mini(c.realm_index, tier_max), layers_per_realm, aux_ctx, bt_rng, false, 0
	)
	if picked_id == "":
		return false
	var learned_id: String = _learn_lineage_template(c, picked_id, layers_per_realm, false, true)
	if learned_id == "":
		return false
	var set_res: Dictionary = CongPhap.set_slot(c, _gd, "second", 0, learned_id)
	return bool(set_res.get("ok", false))


func _advance_all_slotted_to_realm_cap(c: Character, layers_per_realm: int) -> bool:
	return _Fast.advance_all_slotted_to_realm_cap(c, layers_per_realm)


func _try_upgrade_main_tpl(
	c: Character,
	tpl_id: String,
	cur_tier: int,
	has_main: bool,
	layers_per_realm: int,
	protect_multi_art: bool = false
) -> bool:
	if tpl_id == "" or c.techniques.has(tpl_id):
		return false
	var tpl: Dictionary = _tech_template(_gd, tpl_id)
	if protect_multi_art and _is_stub_tech_candidate(tpl):
		return false
	var tpl_tier: int = int(tpl.get("tier", 0))
	return (
		(not has_main or tpl_tier > cur_tier) and _learn_lineage_template(c, tpl_id, layers_per_realm, true, true) != ""
	)


func _baseline_refresh_on_breakthrough(
	c: Character,
	bt_rng: RandomNumberGenerator,
	sheet: StatSheet,
	exception: String = "",
	is_authored_cast: bool = false,
	nb_opt: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = nb_opt if not nb_opt.is_empty() else _gd.world_gen().npc_builds
	var tier_max: int = int(cfg.get("cong_phap_tier_max", 3))
	var layers_per_realm: int = int(cfg.get("tech_layers_per_realm", 3))
	var aux_retries: int = maxi(0, int(cfg.get("aux_retry_attempts", 3)))
	var tech_upgraded: bool = false
	var artifact_rolled: bool = false
	var main_entry: Dictionary = CongPhap.main_entry(c)
	var cur_tier: int = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1

	# Fix #3: Protect authored cast main_tech, gear/set art dependencies, and multi-art canons from stub downgrades.
	var keep_main: bool = false
	var protect_multi_art: bool = false
	var is_gen_main: bool = false
	if not main_entry.is_empty():
		var main_def: Dictionary = _as_dict(main_entry.get("def"))
		is_gen_main = c.main_tech.begins_with("gen_") or str(main_def.get("origin", "")) == "generated"
		var main_tpl: Dictionary = _tech_template(_gd, c.main_tech)
		var auth_abs_cnt: int = (
			_as_arr(main_tpl.get("abilities")).size()
			if not main_tpl.is_empty()
			else (0 if is_gen_main else _as_arr(main_def.get("abilities")).size())
		)
		var lib_te: Dictionary = _alloc_lib_meta(_gd)["lib_tech_effects"] as Dictionary
		var has_main_fx: bool = (
			not _as_arr(main_def.get("effects")).is_empty()
			or (not main_tpl.is_empty() and not _as_arr(main_tpl.get("effects")).is_empty())
			or not _as_arr(lib_te.get(c.main_tech)).is_empty()
		)
		if is_authored_cast and not is_gen_main and (auth_abs_cnt >= 1 or has_main_fx):
			keep_main = true
		elif _main_tech_has_gear_art_dependency(c, main_entry):
			keep_main = true
		if not is_gen_main and (auth_abs_cnt >= 2 or has_main_fx):
			protect_multi_art = true

	if not keep_main:
		var lin_main_id: String = _pick_lineage_main_id(c, _sect_lineage_for(c, exception))
		if _try_upgrade_main_tpl(c, lin_main_id, cur_tier, not main_entry.is_empty(), layers_per_realm, protect_multi_art):
			tech_upgraded = true
			main_entry = CongPhap.main_entry(c)
			cur_tier = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1
			is_gen_main = false
		var target_tier: int = clampi(maxi(0, c.realm_index - 1), 0, tier_max)
		if main_entry.is_empty() or cur_tier < target_tier:
			var var_main_id: String = pick_accepted_variant_template(
				_gd, c, _sect_rec_for(c, exception), target_tier, "main", bt_rng
			)
			if _try_upgrade_main_tpl(c, var_main_id, cur_tier, not main_entry.is_empty(), layers_per_realm, protect_multi_art):
				tech_upgraded = true
				main_entry = CongPhap.main_entry(c)
				cur_tier = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1
				is_gen_main = false
		var want_stub_grad: bool = is_gen_main and cur_tier <= target_tier and c.realm_index >= 1
		if main_entry.is_empty() or cur_tier < target_tier or want_stub_grad:
			var min_main_t: int = maxi(target_tier, cur_tier if want_stub_grad else (cur_tier + 1))
			var syn_main_id: String = _pick_synergistic_canon_template(
				c,
				["main"],
				mini(c.realm_index, tier_max),
				layers_per_realm,
				_build_aux_filter_ctx(c),
				bt_rng,
				false,
				mini(min_main_t, mini(c.realm_index, tier_max))
			)
			if syn_main_id != "":
				var learned_m: String = _learn_lineage_template(c, syn_main_id, layers_per_realm, true, true)
				if learned_m != "":
					tech_upgraded = true
					main_entry = CongPhap.main_entry(c)
					cur_tier = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1
		if main_entry.is_empty() or cur_tier < target_tier:
			var strongest_el: String = c.linh_can.strongest_element()
			var elems: Array = [strongest_el] if strongest_el != "" else []
			var fb_tier: int = int(_gd.cong_phap_file().commons_tiers[-1])
			var cp: Dictionary = _roll_cp_with_retries(
				bt_rng,
				target_tier,
				elems,
				{},
				aux_retries,
				func(x: Dictionary, fb: bool) -> bool:
					return (
						is_record_npc_forbidden(_gd, x)
						or not CongPhap.usable(c, x)
						or (protect_multi_art and _is_stub_tech_candidate(x))
						or (not fb and c.techniques.has(str(x.tech_id)))
					),
				(not protect_multi_art) and (main_entry.is_empty() or fb_tier > cur_tier)
			)
			if (
				not cp.is_empty()
				and not is_record_npc_forbidden(_gd, cp)
				and CongPhap.usable(c, cp)
				and (not protect_multi_art or not _is_stub_tech_candidate(cp))
				and (main_entry.is_empty() or int(cp.get("tier", 0)) > cur_tier)
			):
				c.main_tech = _commit_manual(c, cp, layers_per_realm, true)
				tech_upgraded = true

	# Legal second_tech population (strictly gated by player Capability #6 / second_main_capability).
	var second_added: bool = _populate_second_tech_on_breakthrough(c, bt_rng, layers_per_realm, tier_max)
	# Full realm layer parity across main_tech, second_tech, and all aux_tech on breakthrough.
	var layers_changed: bool = _advance_all_slotted_to_realm_cap(c, layers_per_realm)
	var item_equipped: bool = false

	var max_worn_tier_before: int = -1
	var worn_recs: Array = []
	for raw_iid in c.equipped:
		var w_it: Dictionary = _db.peek_record("items", str(raw_iid))
		if not w_it.is_empty():
			worn_recs.append(w_it)
			if str(w_it.get("kind", "")) == "artifact":
				max_worn_tier_before = maxi(max_worn_tier_before, int(w_it.get("tier", 0)))

	# Player-legal Rule 7 Artifact Tier Raising (Thăng Giai) for worn combat-statted signature/heirloom/natal gear.
	var relics_raised: int = _raise_signature_gear_on_breakthrough(c)

	var combat_at_tier_after: int = 0
	if max_worn_tier_before < c.realm_index:
		for w_it2 in worn_recs:
			if _items.is_tier_raise_eligible(w_it2) and int(w_it2.get("tier", 0)) >= c.realm_index:
				combat_at_tier_after += 1

	if max_worn_tier_before < c.realm_index and combat_at_tier_after < 3:
		# Fix #6: Aligned rolled breakthrough artifact (element matches main_tech/root, excludes conflicting bases).
		var forbid_shield: bool = false
		var only_tags_eq: Array = []
		var meta_eq: Dictionary = _alloc_lib_meta(_gd)
		var effs_meta: Dictionary = meta_eq["effects"] as Dictionary
		var lib_bases_eq: Dictionary = meta_eq["lib_bases"] as Dictionary
		var arts_meta: Dictionary = meta_eq["arts"] as Dictionary
		var tag_bits_eq: Dictionary = _NativeDaoDoAllocator.TAG_BITS
		for short in _collect_held_effect_shorts(c):
			var emd_eq: Dictionary = _as_dict(effs_meta.get(str(short)))
			if bool(emd_eq.get("block_shield", false)):
				forbid_shield = true
			var ot_eq: String = str(emd_eq.get("only_tag", ""))
			if ot_eq != "" and not only_tags_eq.has(ot_eq):
				only_tags_eq.append(ot_eq)
		var has_spear_art: bool = false
		var has_bow_art: bool = false
		for key in CongPhap.slotted(c):
			var te: Dictionary = c.techniques.get(str(key), {})
			var tlay: int = int(te.get("layer", 1))
			for ab_v in _as_arr(_as_dict(te.get("def")).get("abilities")):
				if ab_v is Dictionary and tlay >= int((ab_v as Dictionary).get("unlock_layer", 1)):
					var af: int = int(_as_dict(arts_meta.get(str((ab_v as Dictionary).get("ability_id", "")))).get("flags", 0))
					if (af & _AF_SPEAR) != 0:
						has_spear_art = true
					if (af & _AF_BOW) != 0:
						has_bow_art = true
		var raw_bases: Array = _as_arr(_gd.archetype(c.archetype).get("artifact_bases"))
		if raw_bases.is_empty():
			raw_bases = []
			for bd_v in _as_arr(_gd.artifacts_file().get("bases")):
				if bd_v is Dictionary:
					var bid: String = str((bd_v as Dictionary).get("id", ""))
					if bid != "":
						raw_bases.append(bid)
		var bases: Array = []
		for b_v in raw_bases:
			var bs: String = str(b_v)
			if forbid_shield and bs == "thuan":
				continue
			if has_spear_art and bs == "mao":
				continue
			if has_bow_art and bs == "cham":
				continue
			if not only_tags_eq.is_empty():
				var lb_b: Dictionary = _as_dict(lib_bases_eq.get(bs))
				var ca_b: String = str(lb_b.get("common_art", ""))
				if ca_b != "" and _as_arr(lb_b.get("roles")).has("weapon"):
					var am_b: Dictionary = _as_dict(arts_meta.get(ca_b))
					var tm_b: int = int(am_b.get("tags_mask", 0))
					var ok_ot: bool = true
					for ot_v in only_tags_eq:
						var ot_bit: int = int(tag_bits_eq.get(str(ot_v), 0))
						if ot_bit != 0 and (tm_b & ot_bit) == 0:
							ok_ot = false
							break
					if not ok_ot:
						continue
			bases.append(bs)
		var base_id: String = str(RngUtils.pick(bt_rng, bases)) if not bases.is_empty() else ""
		var grade: int = _items.roll_grade(
			bt_rng,
			mini(int(cfg.get("artifact_grade_cap_base", 1)) + c.realm_index, int(cfg.get("artifact_grade_cap_max", 4)))
		)
		var pref_el: String = ""
		var cur_main: Dictionary = CongPhap.main_entry(c)
		if not cur_main.is_empty():
			for el_v in _as_arr(_as_dict(cur_main.get("def")).get("names")):
				var els: String = str(el_v)
				if els != "" and c.linh_can.has(els):
					pref_el = els
					break
		if pref_el == "":
			pref_el = c.linh_can.strongest_element()
		var elem: String = pref_el if pref_el != "" else "none"
		var art: Dictionary = _items.artifact(bt_rng, c.realm_index, grade, elem, base_id)
		art["owner_id"] = c.id
		var aid: String = _db.add("items", art)
		artifact_rolled = true
		var eq_res: Dictionary = _try_equip_item_on_char(
			c,
			_db.get_record("items", aid),
			{
				"source": "breakthrough",
				"max_victim_tier": c.realm_index - 1,
				"allow_protected_upgrade": false,
			},
			sheet
		)
		item_equipped = bool(eq_res.get("equipped", false))
	return {
		"tech_upgraded": tech_upgraded,
		"artifact_rolled": artifact_rolled,
		"relics_raised": relics_raised,
		"tech_dirty": tech_upgraded or second_added or layers_changed,
		"item_equipped": item_equipped,
	}


# --- Phase B4: Flag-Gated Combat Formation Diagrams (#17), Talisman Pouches (#18), & Procedural Companions (#19) ---


static func _art_id_list(arts: Array) -> Array:
	var out: Array = []
	for raw_a in arts:
		if raw_a is Dictionary:
			var aid: String = str((raw_a as Dictionary).get("id", ""))
			if aid != "":
				out.append(aid)
	return out


static func _diagram_has_dead_arts(diag: Dictionary, live_ids: Array) -> bool:
	if diag.is_empty():
		return false
	var live_set: Dictionary = {}
	for raw_id in live_ids:
		live_set[str(raw_id)] = true
	for raw_pid in Array(diag.get("placement", [])):
		var aid: String = str(raw_pid)
		if aid != "" and not live_set.has(aid):
			return true
	return false


static func _root_gate_ok(req: Variant, purity: Dictionary) -> bool:
	if not (req is Dictionary) or (req as Dictionary).is_empty():
		return true
	var rd: Dictionary = req as Dictionary
	var has_el: Dictionary = {}
	for k in purity:
		if float(purity[k]) > 0.0:
			has_el[str(k)] = true
	var need: Variant = rd.get("root_has", [])
	for el in [need] if need is String else Array(need):
		if not has_el.has(str(el)):
			return false
	var lack: Variant = rd.get("root_lacks", [])
	for el in [lack] if lack is String else Array(lack):
		if has_el.has(str(el)):
			return false
	return true


## Lightweight slotted-art extractor for NPC Combat Formation Diagram choosing (`npc-builds.md` Rule 9a,
## `AC-NB-21` Part 1): reads unlocked abilities from usable slotted techniques (`main_tech`, `second_tech`,
## `aux_tech`) + `CombatPower.controlled().used` named-item `arts` and rolled-weapon `common_art` lookups
## directly from `combat_library.json` with **zero** [FighterProfile] or [BuildFileCompiler] construction.
## Returns `Array` of `{"id": String, "tags": Array}` in slot order up to `slots_by_realm[r] + bonus_slots`.
static func art_tags_of(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet = null, control_hint: Dictionary = {}
) -> Array:
	var out: Array = []
	if c == null or gd == null or c.is_beast:
		return out
	var lib: Dictionary = gd.file("combat_library")
	var lib_arts: Dictionary = lib.get("arts", {})
	var lib_items: Dictionary = lib.get("items", {})
	var lib_bases: Dictionary = lib.get("bases", {})
	var slots: int = _art_slot_limit(c, gd, sheet)
	var to_engine: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {}).get("scope_element", {})
	var purity: Dictionary = {}
	if c.linh_can != null:
		for src_d in [c.linh_can.elements, c.linh_can.variants, c.linh_can.road]:
			for el in src_d as Dictionary:
				var els: String = el if el is String else str(el)
				if to_engine.has(els):
					var pv: float = c.linh_can.purity(els)
					if pv > 0.0:
						purity[str(to_engine[els])] = pv
	var seen: Dictionary = {}
	var try_push := func(aid: String) -> void:
		if aid == "" or out.size() >= slots or not lib_arts.has(aid) or seen.has(aid):
			return
		var art_rec: Dictionary = lib_arts[aid] as Dictionary
		if _root_gate_ok(art_rec.get("requires", {}), purity):
			seen[aid] = true
			out.append({"id": str(art_rec.get("id", aid)), "tags": Array(art_rec.get("tags", [])).duplicate()})
	for key in CongPhap.slotted(c):
		var e: Dictionary = c.techniques.get(str(key), {})
		if e.is_empty() or not CongPhap.usable(c, e.def):
			continue
		var layer: int = int(e.get("layer", 1))
		for ab in Array(e.def.get("abilities", [])):
			if out.size() >= slots:
				break
			if ab is Dictionary and layer >= int((ab as Dictionary).get("unlock_layer", 1)):
				try_push.call(str((ab as Dictionary).get("ability_id", "")))
		if out.size() >= slots:
			break
	if out.size() < slots and db != null and not c.equipped.is_empty():
		var control: Dictionary = _resolve_control(c, gd, db, sheet, control_hint)
		for raw_iid in Array(control.get("used", [])):
			if out.size() >= slots:
				break
			var rec: Dictionary = db.get_record("items", str(raw_iid))
			if rec.is_empty():
				continue
			var named: String = str(rec.get("named", ""))
			if named != "":
				if lib_items.has(named):
					for raw_aid in Array((lib_items[named] as Dictionary).get("arts", [])):
						try_push.call(str(raw_aid))
				continue
			var b: Dictionary = lib_bases.get(str(rec.get("base", "")), {})
			if Array(b.get("roles", [])).has("weapon"):
				try_push.call(str(b.get("common_art", "")))
	return out


## Lightweight pre-diagram reserved linh lực share estimator matching [BuildFileCompiler] without constructing
## a [FighterProfile] or [BuildFileCompiler] (npc-builds.md Rule 9a gate 3, `AC-NB-21`).
static func estimate_reserved_share(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet = null,
	tree: DaoDoTree = null,
	control_hint: Dictionary = {},
	art_count: int = -1
) -> float:
	if c == null or gd == null or c.is_beast:
		return 0.0
	var lib: Dictionary = gd.file("combat_library")
	var lib_items: Dictionary = lib.get("items", {})
	var lib_bases: Dictionary = lib.get("bases", {})
	var lib_tech_effects: Dictionary = lib.get("tech_effects", {})
	var c_consts: Dictionary = lib.get("constants", {})
	var eff_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var reserved_cap: float = float(c_consts.get("file_defaults", {}).get("reserved_cap", 0.9))
	var control: Dictionary = _resolve_control(c, gd, db, sheet, control_hint)
	var st := {"res": 0.0, "no_ward": false}
	var eff_seen: Dictionary = {}
	var add_eff := func(ename: String) -> void:
		var short: String = ename.split(" (")[0]
		if short == "" or eff_seen.has(short):
			return
		eff_seen[short] = true
		var ed: Variant = eff_lib.get(short, null)
		if not (ed is Dictionary) or (ed as Dictionary).get("not_run"):
			return
		var edd: Dictionary = ed as Dictionary
		if edd.get("no_ward"):
			st["no_ward"] = true
		if edd.get("reserve", null) != null:
			st["res"] = float(st["res"]) + float(edd.reserve)
	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		var e: Dictionary = c.techniques.get(ks, {}) if ks != "" else {}
		if e.is_empty() or not CongPhap.usable(c, e.def):
			continue
		var layer: int = int(e.get("layer", 1))
		var te_list: Variant = e.def.get("effects")
		if not (te_list is Array) or (te_list as Array).is_empty():
			te_list = lib_tech_effects.get(str(e.def.get("tech_id", ks)), [])
		for ef in Array(te_list):
			if ef is Dictionary and layer < int((ef as Dictionary).get("unlock_layer", 1)):
				continue
			var ename: String = str((ef as Dictionary).get("name", "")) if ef is Dictionary else str(ef)
			if ename != "":
				add_eff.call(ename)
	var worn_named: Array = []
	var wards_raw: Array = []
	var has_reserved_ward: bool = false
	if db != null:
		for raw_iid in Array(control.get("used", [])):
			var rec: Dictionary = db.get_record("items", str(raw_iid))
			if rec.is_empty():
				continue
			var named: String = str(rec.get("named", ""))
			if named != "":
				if not lib_items.has(named):
					continue
				worn_named.append(named)
				var it_lib: Dictionary = lib_items[named] as Dictionary
				for ra in Array(it_lib.get("reserve_arts", [])):
					if ra is Dictionary:
						st["res"] = float(st["res"]) + float((ra as Dictionary).get("reserve", 0.0))
				var is_armour: bool = str(it_lib.get("role", "")) == "body_gear"
				for w in Array(it_lib.get("wards", [])):
					if w is Dictionary and (w as Dictionary).get("fields") is Dictionary:
						var f: Dictionary = (w as Dictionary).fields as Dictionary
						has_reserved_ward = has_reserved_ward or str(f.get("model", "")) == "reserved"
						wards_raw.append({"fields": f, "own_slot": is_armour})
				for ef in Array(it_lib.get("effects", [])):
					add_eff.call(str(ef))
				continue
			var b: Dictionary = lib_bases.get(str(rec.get("base", "")), {})
			var roles: Array = Array(b.get("roles", []))
			var cw: Variant = b.get("common_ward", null)
			if (
				cw is Dictionary
				and (cw as Dictionary).get("fields") is Dictionary
				and not roles.is_empty()
				and str(roles[0]) in ["body_gear", "ward_gear"]
			):
				var cf: Dictionary = (cw as Dictionary).fields as Dictionary
				has_reserved_ward = has_reserved_ward or str(cf.get("model", "")) == "reserved"
				wards_raw.append({"fields": cf, "own_slot": str(roles[0]) == "body_gear"})
	if worn_named.size() >= 2:
		var sets_data: Dictionary = gd.file("items_sets")
		var need_min: int = int(sets_data.get("constants", {}).get("set_bonus_min_pieces", 2))
		for s in Array(sets_data.get("sets", [])):
			if not (s is Dictionary):
				continue
			var sd: Dictionary = s as Dictionary
			var pset: Dictionary = {}
			for pc in Array(sd.get("pieces", [])):
				pset[str(pc)] = true
			var seen_p: Dictionary = {}
			for wn in worn_named:
				var wns: String = str(wn)
				if pset.has(wns):
					seen_p[wns] = true
			if seen_p.size() < need_min:
				continue
			for bn in Array(sd.get("bonuses", [])):
				if (
					bn is Dictionary
					and (bn as Dictionary).get("effect", null) != null
					and seen_p.size() >= int((bn as Dictionary).get("pieces", pset.size()))
				):
					add_eff.call(str((bn as Dictionary).effect))
	if not c.tree_nodes.is_empty():
		var eff_tree: DaoDoTree = tree if tree != null else DaoDoTree.load_map(gd)
		if eff_tree != null:
			for tef in eff_tree.held_effects(c):
				add_eff.call(str(tef))
	var xres: float = 0.0
	if has_reserved_ward and not bool(st["no_ward"]):
		var slots_arr: Array = Array(c_consts.get("slots_by_realm", [3, 4, 5, 6, 7]))
		var ward_slots_arr: Array = Array(c_consts.get("ward_slots_by_realm", [1, 1, 2, 2, 3]))
		var r: int = clampi(c.realm_index, 0, maxi(0, mini(slots_arr.size(), ward_slots_arr.size()) - 1))
		var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
		var max_art_slots: int = maxi(1, int(slots_arr[r]) + int(roundf(sh.total("bonus_slots"))))
		var used_arts: int = art_count if art_count >= 0 else art_tags_of(c, gd, db, sh, control).size()
		var ds_step: float = maxf(0.01, float(c_consts.get("ward_slot_sense_step", 0.5)))
		var free_ward: int = (
			int(ward_slots_arr[r]) + mini(2, int(floorf((1.0 + sh.total("than_thuc_pct") / 100.0) / ds_step))) - 1
		)
		var free_art: int = maxi(0, max_art_slots - used_arts)
		var a_w: float = 0.0
		var unit: float = maxf(1.0, float(gd.realm(r).power_base) * sqrt(maxf(1e-9, Ladder.stage_mult(gd, c.stage))))
		for n in CombatPower.artifact_numbers(c, gd, db, sh, control):
			var art_rec: Dictionary = db.get_record("items", str(n.id)) if db != null else {}
			var roles: Array = (
				EquipSlots.roles(gd, art_rec)
				if not art_rec.is_empty()
				else gd.artifact_base(str(n.base)).get("roles", [])
			)
			if not roles.has("body_gear"):
				a_w += float(n.defense) / unit
		var eff_div: float = maxf(
			0.1,
			(
				1.0
				+ (
					(100.0 * float(gd.combat().fighter_gear.ward_gear_scale) * a_w + sh.total("ward_efficiency_pct"))
					/ 100.0
				)
			)
		)
		for w_entry in wards_raw:
			var wd: Dictionary = w_entry as Dictionary
			if not bool(wd.own_slot):
				if free_ward > 0:
					free_ward -= 1
				elif free_art > 0:
					free_art -= 1
				else:
					continue
			var wf: Dictionary = wd.fields as Dictionary
			if str(wf.get("model", "")) == "reserved":
				xres += float(wf.get("reserve", 0.0)) / eff_div
	return minf(reserved_cap, maxf(0.0, float(st["res"]) + xres))


static func _diag_elig_meta(gd: GameData) -> Dictionary:
	var dcfg: Dictionary = Diagrams.cfg(gd)
	var raw_diags: Array = _as_arr(dcfg.get("diagrams"))
	var teach: Dictionary = Diagrams.teaching(gd) if gd.registry.has_file(Diagrams.TEACH_FILE) else {}
	var gid: int = gd.get_instance_id()
	var hit: Variant = _diag_elig_cache.get(gid, null)
	if hit is Dictionary and (hit as Dictionary).get("_wr") is WeakRef and is_same(((hit as Dictionary)["_wr"] as WeakRef).get_ref(), gd):
		var hd: Dictionary = hit as Dictionary
		if (
			is_same(hd.get("dcfg", null), dcfg)
			and is_same(hd.get("teach", null), teach)
			and int(hd.get("diag_count", -1)) == raw_diags.size()
		):
			return hd
	var banned: Dictionary = {}
	for k in ["special", "manual_only"]:
		for bid in Array(teach.get(k, [])):
			banned[str(bid)] = true
	var entries: Array = []
	var min_realm_min: int = 999
	var min_skill_min: int = 999
	for raw_d in raw_diags:
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var did: String = str(d.get("id", ""))
		if did == "" or banned.has(did):
			continue
		var rm_v: int = int(d.get("realm_min", 0))
		var sm_v: int = int(d.get("skill_min", 0))
		if rm_v < min_realm_min:
			min_realm_min = rm_v
		if sm_v < min_skill_min:
			min_skill_min = sm_v
		(
			entries
			. append(
				{
					"d": d,
					"id": did,
					"grade": int(d.get("grade", 0)),
					"realm_min": rm_v,
					"skill_min": sm_v,
					"open_l1": Diagrams.open_count(d, 1),
					"reserve_share": float(d.get("reserve_share", 0.0)),
				}
			)
		)
	_prune_id_cache(_diag_elig_cache)
	var built := {"_wr": weakref(gd), "dcfg": dcfg, "teach": teach, "diag_count": raw_diags.size(), "starter_id": str(dcfg.get("starter", "truong_xa")), "entries": entries, "min_realm_min": min_realm_min, "min_skill_min": min_skill_min}
	_diag_elig_cache[gid] = built
	return built


## Returns the filtered candidate diagram records from `crafting_diagrams.json` eligible for NPC [param c],
## enforcing all five Phase B4 eligibility gates (`npc-builds.md` Rule 9a, `AC-NB-21` Part 1):
## (1) `realm_min <= r` and `skill_min <= tran_phap`; (2) `open_count(d, 1) <= slots_by_realm[r] + bonus_slots`;
## (3) `Diagrams.can_set(d, slot_count, p_reserved, eff, reserve_cap, l_eff).ok`; (4) excludes ALL
## `sects_teaching.json:special` and `manual_only` (`phong_hoa_luan`, `van_tuong`) diagrams; and
## (5) `sects_teaching.json:sects` rank gate (or starter `truong_xa`) for sect members vs `grade <= 1` for loose.
static func _has_basic_diag_elig(c: Character, gd: GameData, db: WorldDB) -> bool:
	return _Fast.has_basic_diag_elig_fast(c, gd, db, _diag_elig_meta(gd))


static func allowed_npc_diagrams(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet = null,
	tree: DaoDoTree = null,
	control_hint: Dictionary = {},
	art_count: int = -1
) -> Array:
	var out: Array = []
	if (
		c == null
		or gd == null
		or c.is_beast
		or c.is_player
		or gd.registry == null
		or not gd.registry.has_file(Diagrams.FILE)
	):
		return out
	var meta: Dictionary = _diag_elig_meta(gd)
	var entries: Array = meta["entries"] as Array
	if entries.is_empty():
		return out
	var starter_id: String = str(meta["starter_id"])
	var sect_allowed: Dictionary = {}
	var is_sect: bool = c.sect_id != ""
	if is_sect:
		var sect_key: String = c.sect_id
		if db != null and db.has_record("sects", c.sect_id):
			var sk: String = str(db.get_record("sects", c.sect_id).get("key", ""))
			if sk != "":
				sect_key = sk
		for entry in Diagrams.taught_at(gd, sect_key):
			if entry is Dictionary and Diagrams.rank_reaches(c.sect_rank, str((entry as Dictionary).get("rank", ""))):
				sect_allowed[str((entry as Dictionary).get("id", ""))] = true
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
	var slot_count: int = _art_slot_limit(c, gd, sh)
	var tran_phap: int = c.skill_level("tran_phap")
	var eff_factor: float = 1.0 - minf(sh.total("reserve_eff_pct"), 50.0) / 100.0
	var reserve_cap: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
	var max_res_add: float = reserve_cap + 1e-9 - estimate_reserved_share(c, gd, db, sh, tree, control_hint, art_count)
	for raw_e in entries:
		var e: Dictionary = raw_e as Dictionary
		if is_sect:
			var did: String = str(e["id"])
			if did != starter_id and not sect_allowed.has(did):
				continue
		elif int(e["grade"]) > 1:
			continue
		if (
			int(e["realm_min"]) > c.realm_index
			or int(e["skill_min"]) > tran_phap
			or int(e["open_l1"]) > slot_count
			or float(e["reserve_share"]) * eff_factor > max_res_add
		):
			continue
		out.append(e["d"])
	return out


## Pre-selects the best legal Combat Formation Diagram for NPC [param c] via [method Diagrams.choose] using
## lightweight [method art_tags_of] (`npc-builds.md` Rule 9a, Formula F6, `AC-NB-21`).
## Returns `{"id": d.id, "level": 1, "placement": pick.placement, "lay": true}` or `{}` when `npc_use == false`,
## no diagram passes all 5 eligibility gates, or best fit `<= fit_min`.
static func select_npc_diagram(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet = null, tree: DaoDoTree = null
) -> Dictionary:
	if (
		c == null
		or gd == null
		or c.is_beast
		or c.is_player
		or gd.registry == null
		or not gd.registry.has_file(Diagrams.FILE)
		or not bool(Diagrams.cfg(gd).get("npc_use", false))
	):
		return {}
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
	var control: Dictionary = _resolve_control(c, gd, db, sh)
	var arts: Array = art_tags_of(c, gd, db, sh, control)
	if arts.is_empty():
		return {}
	var allowed: Array = allowed_npc_diagrams(c, gd, db, sh, tree, control, arts.size())
	if allowed.is_empty():
		return {}
	var pick: Dictionary = Diagrams.choose(gd, allowed, arts)
	if pick.is_empty() or (pick.get("diagram", {}) as Dictionary).is_empty():
		return {}
	return {
		"id": str((pick.diagram as Dictionary).id),
		"level": 1,
		"placement": Array(pick.placement).duplicate(),
		"lay": true
	}


static func _replace_diagram(c: Character, picked: Dictionary) -> bool:
	if picked == c.diagram:
		return false
	c.diagram = picked
	return true


## Refreshes [member Character.diagram] placement (or re-chooses a legal diagram when [param rechoose] is true
## or the prior diagram became un-settable) using lightweight [method art_tags_of] so `0` dead `art.id`s remain
## after `on_stage_up`, `on_breakthrough`, or `try_equip_acquired` (`npc-builds.md` Rules 6a-b, 9a, 10, `AC-NB-21`).
## Returns true iff `c.diagram` changed.
static func refresh_npc_diagram(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet = null, tree: DaoDoTree = null, rechoose: bool = false
) -> bool:
	if (
		c == null
		or gd == null
		or c.is_beast
		or c.is_player
		or gd.registry == null
		or not gd.registry.has_file(Diagrams.FILE)
	):
		return false
	var npc_use: bool = bool(Diagrams.cfg(gd).get("npc_use", false))
	if not npc_use and c.diagram.is_empty():
		return false
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
	var control: Dictionary = _resolve_control(c, gd, db, sh)
	var arts: Array = art_tags_of(c, gd, db, sh, control)
	var live_ids: Array = _art_id_list(arts)
	if npc_use:
		if rechoose or c.diagram.is_empty():
			return _replace_diagram(c, select_npc_diagram(c, gd, db, sh, tree))
		var rec_d: Dictionary = Diagrams.record_of(gd, str(c.diagram.get("id", "")))
		var slot_count: int = _art_slot_limit(c, gd, sh)
		var l_eff: int = (
			Diagrams.level_eff(
				gd,
				maxi(1, int(c.diagram.get("level", 1))),
				c.skill_level("tran_phap"),
				c.has_capability(15),
				int(rec_d.get("max_level", 99))
			)
			if not rec_d.is_empty()
			else 1
		)
		var p_res: float = estimate_reserved_share(c, gd, db, sh, tree, control, arts.size())
		var reserve_cap: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
		if (
			rec_d.is_empty()
			or not bool(Diagrams.can_set(rec_d, slot_count, p_res, sh.total("reserve_eff_pct"), reserve_cap, l_eff).ok)
		):
			return _replace_diagram(c, select_npc_diagram(c, gd, db, sh, tree))
		var pl: Dictionary = Diagrams.place_for(gd, rec_d, arts, l_eff)
		if float(pl.fit) <= float(Diagrams.cfg(gd).get("fit_min", 0.0)):
			return _replace_diagram(c, select_npc_diagram(c, gd, db, sh, tree))
		var new_pl: Array = Array(pl.placement).duplicate()
		if new_pl != Array(c.diagram.get("placement", [])):
			c.diagram["placement"] = new_pl
			return true
		return false
	if not _diagram_has_dead_arts(c.diagram, live_ids):
		return false
	var rec_auth: Dictionary = Dictionary(c.diagram.get("record", {}))
	if rec_auth.is_empty():
		rec_auth = Diagrams.record_of(gd, str(c.diagram.get("id", "")))
	if rec_auth.is_empty():
		var live_set: Dictionary = {}
		for lid in live_ids:
			live_set[str(lid)] = true
		var cleaned: Array = []
		for raw_p in Array(c.diagram.get("placement", [])):
			var ps: String = str(raw_p)
			cleaned.append(ps if live_set.has(ps) else "")
		c.diagram["placement"] = cleaned
		return true
	var l_eff_a: int = Diagrams.level_eff(
		gd,
		maxi(1, int(c.diagram.get("level", 1))),
		c.skill_level("tran_phap"),
		c.has_capability(15),
		int(rec_auth.get("max_level", 99))
	)
	c.diagram["placement"] = Array(Diagrams.place_for(gd, rec_auth, arts, l_eff_a).placement).duplicate()
	return true


static func _npc_traits_has(nt: Dictionary, target_id: String) -> bool:
	if nt.is_empty():
		return false
	for k in ["calling", "upbringing", "lifestyle"]:
		if str(nt.get(k, "")) == target_id:
			return true
	for k in ["personality", "fate", "path", "health"]:
		var v: Variant = nt.get(k, null)
		if (v is Array and (v as Array).has(target_id)) or (v is String and str(v) == target_id):
			return true
	for k in ["gained", "talent"]:
		for e in _as_arr(nt.get(k)):
			if (str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)) == target_id:
				return true
	var cop_v: Variant = nt.get("coping", null)
	return (
		(cop_v is Dictionary and str((cop_v as Dictionary).get("id", "")) == target_id)
		or (cop_v is String and str(cop_v) == target_id)
	)


## True iff living non-player, non-beast [param c] qualifies for a Phase B4 real-fight talisman pouch
## (`c.skill_level("phu_luc") >= 1` OR `NpcTraits.held(c).has("talisman_maker")`; `npc-builds.md` Rule 9b, `AC-NB-22`).
static func is_talisman_pouch_eligible(c: Character) -> bool:
	return (
		c != null
		and not c.is_player
		and not c.is_beast
		and c.alive
		and (c.skill_level("phu_luc") >= 1 or _npc_traits_has(c.npc_traits, "talisman_maker"))
	)


## Deterministically generates (or cleanly replaces when [param clear_prior] is true) real-fight talisman pouch
## items for eligible `phu_luc >= 1` / `talisman_maker` NPC [param c] on keyed stream `"%s:npc_talisman:%s:%d"`
## (`0` `session.rng` draws; `npc-builds.md` Rule 9b, Formula F6, `AC-NB-22`).
## Strictly excludes `pha_canh`, `requires_pattern`, and `is_phu_bao == true`, stores real `WorldDB` items owned by
## `c.id`, and deletes superseded prior pouch item rows from [param db] on breakthrough refill (`0` tradable surplus leak).
static func populate_talisman_pouch(
	c: Character, gd: GameData, db: WorldDB, items: ItemFactory, game_seed: String, clear_prior: bool = false
) -> Array:
	if (
		c == null
		or gd == null
		or db == null
		or items == null
		or c.is_player
		or c.is_beast
		or not c.alive
		or gd.registry == null
		or not gd.registry.has_file(Talismans.CONFIG_FILE)
	):
		return []
	if clear_prior and not c.talisman_pouch.is_empty():
		for entry in c.talisman_pouch:
			if entry is String and str(entry) != "":
				var old_id: String = str(entry)
				var old_it: Dictionary = db.get_record("items", old_id)
				if (
					not old_it.is_empty()
					and str(old_it.get("owner_id", "")) == c.id
					and not bool(old_it.get("is_phu_bao", false))
				):
					db.remove("items", old_id)
		c.talisman_pouch = []
	if not is_talisman_pouch_eligible(c):
		return c.talisman_pouch
	var r: int = clampi(c.realm_index, 0, maxi(0, gd.realms().size() - 1))
	var n_templates: int = 1 if r <= 1 else 2
	var lower_chance: float = clampf(
		float(gd.world_gen().get("npc_builds", {}).get("talisman_lower_tier_chance", 0.35)), 0.0, 1.0
	)
	var pouch_qty: int = clampi(1 + int(floor(float(c.skill_level("phu_luc")) / 3.0)), 1, 3)
	var has_shield_ward: bool = FighterCompiler.has_slotted_shield_ward(c, gd, db)
	var pool: Array = []
	for raw_t in Array(gd.file(Talismans.CONFIG_FILE).get("talismans", [])):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var tid: String = str(t.get("id", ""))
		var cat: String = str(t.get("category", ""))
		if (
			tid == ""
			or tid == "pha_canh"
			or cat == "breakthrough"
			or bool(t.get("requires_pattern", false))
			or bool(t.get("is_phu_bao", false))
			or not (cat == "slotted_combat" or cat == "fight_prep" or bool(t.get("dual_use_combat", false)))
		):
			continue
		if str(t.get("tier_mode", "scaled")) == "fixed" and t.get("fixed_tier", null) != null and int(t.fixed_tier) > r:
			continue
		var el: String = str(t.get("element", ""))
		if el != "" and Talismans.element_match_purity(gd, c, el) <= 0.0:
			continue
		if (
			cat == "fight_prep"
			and str(_as_dict(t.get("fight_payload")).get("scope_gate", "")) == "has_slotted_shield_ward"
			and not has_shield_ward
		):
			continue
		pool.append(t)
	if pool.is_empty():
		c.talisman_pouch = []
		return []
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("%s:npc_talisman:%s:%d" % [game_seed, c.id, r])
	var new_ids: Array = []
	for _slot in n_templates:
		if pool.is_empty():
			break
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var picked: Dictionary = pool[idx] as Dictionary
		pool.remove_at(idx)
		var p_use: String = str(picked.get("use", ""))
		if p_use == "prep_offense" or p_use == "prep_defense":
			pool = pool.filter(func(x): return str((x as Dictionary).get("use", "")) != p_use)
		var pouch_tier: int = clampi(r - (1 if (rng.randf() < lower_chance and r > 0) else 0), 0, r)
		var it: Dictionary = items.talisman(str(picked.get("id", "")), pouch_qty, pouch_tier)
		if it.is_empty() or bool(it.get("is_phu_bao", false)):
			continue
		it["owner_id"] = c.id
		var iid: String = db.add("items", it)
		if iid != "":
			new_ids.append(iid)
	c.talisman_pouch = new_ids
	return new_ids


## Ensures an eligible living NPC [param pid] has its real-fight talisman pouch populated (e.g., after a
## master-lean trait re-roll in `WorldBuilder._join` or `finalize_newcomer` grants `talisman_maker` / `phu_luc`).
func ensure_npc_talisman_pouch(pid: String, game_seed: String = "") -> Array:
	if _db == null or _gd == null or _items == null or pid == "":
		return []
	var rec: Dictionary = _db.get_record("people", pid)
	if not _is_living_npc(rec):
		return []
	if not Array(rec.get("talisman_pouch", [])).is_empty():
		return Array(rec.get("talisman_pouch", []))
	var sk_v: Variant = rec.get("skills", null)
	var pl_v: Variant = (sk_v as Dictionary).get("phu_luc", null) if sk_v is Dictionary else null
	if (not (pl_v is Dictionary) or int((pl_v as Dictionary).get("level", 0)) < 1) and not _npc_traits_has(_as_dict(rec.get("npc_traits")), "talisman_maker"):
		return []
	var c := Character.from_dict(rec)
	if not is_talisman_pouch_eligible(c):
		return []
	var ids: Array = populate_talisman_pouch(c, _gd, _db, _items, _resolve_grow_seed(game_seed), false)
	if not ids.is_empty():
		_db.sync_purse(pid)
		rec["talisman_pouch"] = Character.normalize_talisman_pouch(ids)
		_db.put("people", rec)
	return ids


## Spawns bounded procedural Spirit Beasts (`<= npc_generated_beasts_max = 80`) and starter Spirit Insect Colonies
## (`<= npc_generated_colonies_max = 40`) on eligible procedural non-cast, non-beast cultivators (`ngu_thu >= 1`
## or `beast_tamer`) behind `world_generation.json:npc_builds.npc_companions_enabled` (`npc-builds.md` Rule 9c,
## Formula F8, `AC-NB-23`). Iterates [param candidate_pids] in deterministic creation order on isolated keyed
## streams `"%s:npc_comp:%s"` (`0` `session.rng` draws). Returns `{enabled, beasts_spawned, colonies_spawned,
## beast_ids, colony_owners}`.
func spawn_procedural_companions(
	game_seed: String, candidate_pids: Array = [], update_power: bool = true
) -> Dictionary:
	var out := {"enabled": false, "beasts_spawned": 0, "colonies_spawned": 0, "beast_ids": [], "colony_owners": []}
	if _db == null or _gd == null:
		return out
	var cfg: Dictionary = _gd.world_gen().get("npc_builds", {})
	if not bool(cfg.get("npc_companions_enabled", false)):
		return out
	out["enabled"] = true
	var beast_chance: float = clampf(float(cfg.get("npc_beast_tamer_spawn_chance", 0.25)), 0.0, 1.0)
	var insect_chance: float = clampf(float(cfg.get("npc_insect_tamer_spawn_chance", 0.10)), 0.0, 1.0)
	var beasts_max: int = maxi(0, int(cfg.get("npc_generated_beasts_max", 80)))
	var colonies_max: int = maxi(0, int(cfg.get("npc_generated_colonies_max", 40)))
	if beasts_max <= 0 and colonies_max <= 0:
		return out
	var pids: Array = candidate_pids
	if pids.is_empty():
		pids = []
		for p in _db.living():
			if p is Dictionary and not bool((p as Dictionary).get("is_beast", false)):
				pids.append(str((p as Dictionary).get("id", "")))
		pids.sort()
	var eff_seed: String = _resolve_grow_seed(game_seed)
	var beasts_spawned: int = 0
	var colonies_spawned: int = 0
	var max_realm: int = maxi(0, _gd.realms().size() - 1)
	for raw_pid in pids:
		if beasts_spawned >= beasts_max and colonies_spawned >= colonies_max:
			break
		var pid: String = str(raw_pid)
		var rec: Dictionary = _db.get_record("people", pid) if pid != "" else {}
		if not _is_living_npc(rec) or rec.has("cast_key") or str(rec.get("created_by", "")) == "cast":
			continue
		var sks: Dictionary = _as_dict(rec.get("skills"))
		var nt_v: Variant = sks.get("ngu_thu", 0)
		var nt_lv: int = int((nt_v as Dictionary).get("level", 0)) if nt_v is Dictionary else int(nt_v)
		if nt_lv < 1 and not _npc_traits_has(_as_dict(rec.get("npc_traits")), "beast_tamer"):
			continue
		var comp_rng := RandomNumberGenerator.new()
		comp_rng.seed = RngUtils.stable_hash("%s:npc_comp:%s" % [eff_seed, pid])
		var u_b: float = comp_rng.randf()
		var u_r: float = comp_rng.randf()
		var u_i: float = comp_rng.randf()
		var owner_r: int = clampi(int(rec.get("realm_index", 0)), 0, max_realm)
		var owner_changed: bool = false
		if beasts_spawned < beasts_max and u_b < beast_chance:
			var bid: String = BeastKeeper.create_procedural_beast(
				_gd, _db, rec, clampi(owner_r - (1 if (u_r < 0.4 and owner_r > 0) else 0), 0, owner_r), comp_rng
			)
			if bid != "":
				beasts_spawned += 1
				(out["beast_ids"] as Array).append(bid)
				owner_changed = true
				rec = _db.get_record("people", pid)
		if colonies_spawned < colonies_max and u_i < insect_chance:
			if not (
				_Colonies.create_procedural_colony(_gd, _db, rec, clampi(mini(1, owner_r), 0, 1), comp_rng).is_empty()
			):
				colonies_spawned += 1
				(out["colony_owners"] as Array).append(pid)
				owner_changed = true
		if owner_changed and update_power:
			refresh_power(pid)
	out["beasts_spawned"] = beasts_spawned
	out["colonies_spawned"] = colonies_spawned
	return out
