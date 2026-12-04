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
var _gd: GameData
var _tree: DaoDoTree
var _db: WorldDB
## The world's seed, salting each person's trait roll (NPC Traits F4); read from the world's w_meta when unset.
var trait_seed: String = ""
var _items: ItemFactory
## Reusable read-only shallow Character/LinhCan shell for zero-copy power recomputation in on_stage_up / refresh_power.
var _tmp_power_char: Character = null
var _tmp_power_lc: LinhCan = null
## Cached native DaoDoAllocator handles and per-instance scratch objects for hot on_stage_up calls.
var _native_core: RefCounted = null
var _native_graph: RefCounted = null
var _native_cfg: RefCounted = null
var _native_ready: bool = false
var _tmp_rng: RandomNumberGenerator = null
var _tmp_alloc_stats: Dictionary = {}
var _arch_focus_packed: Dictionary = {}   # arch_id -> PackedStringArray
var _layers_per_realm: int = -1
var _stage_first_lv := PackedInt32Array()
var _points_total_lut := PackedInt32Array()
var _ladder_cached: bool = false
var _ladder_ref: Variant = null
var _pcache_ref: Dictionary = {}
## Count of Đạo Đồ allocations terminated early by wall-clock budget or max-pops cap (npc-builds.md Rule 5c, AC-NB-09).
static var alloc_timeout_count: int = 0
## Forces the GDScript reference allocator in [method allocate] (parity oracle and benchmarks).
static var force_gdscript_allocator: bool = false
## Runtime-only per-WorldDB stage-invariant power profile cache: db_id -> {pid: Dictionary}
static var _power_cache_by_db: Dictionary = {}


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_power_cache_by_db.erase(db_id)
## Per-GameData cache of whether any static data source carries a negative `artifact_slots` modifier.
static var _gd_neg_slots_cache: Dictionary = {}
## Per-DaoDoTree cache of `[node_count, neg_artifact_slots_node_ids, single_artifact_node_ids]`.
static var _tree_slot_flags_cache: Dictionary = {}
## Per-GameData list of hall kinds whose member_stats/seat_stats touch any combat-power stat (usually empty).
static var _combat_halls_by_gd: Dictionary = {}
## Per-GameData cache of static NPC diagram eligibility metadata (`special_set`, `manual_only_set`, `starter_id`, `entries`).
static var _diag_elig_cache: Dictionary = {}
const _COMBAT_STATS := {
	"attack_pct": true, "defense_pct": true, "khi_huyet_pct": true, "linh_luc_pct": true,
	"can_cot": true, "ngo_tinh": true, "than_thuc": true, "than_thuc_pct": true,
}
## Fallback calling -> craft skill mapping used if `world_generation.json:npc_builds.calling_skills` is absent.
const _DEFAULT_CALLING_SKILLS := {
	"alchemist": "dan_dao",
	"herbalist": "linh_thuc",
	"formation_master": "tran_phap",
	"refiner": "luyen_khi",
	"talisman_maker": "phu_luc",
	"beast_tamer": "ngu_thu",
}


static func _combat_hall_keys(gd: GameData) -> Array:
	if gd == null:
		return []
	var gid: int = gd.get_instance_id()
	var pb_cfg: Dictionary = ProvinceBuildings.cfg(gd)
	var hit: Variant = _combat_halls_by_gd.get(gid)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) and is_same(hd.get("cfg", null), pb_cfg):
			return hd["keys"] as Array
	var out: Array = []
	var kinds: Dictionary = pb_cfg.get("kinds", {})
	for k in kinds:
		var kd: Dictionary = kinds[k]
		var touches: bool = false
		for st in kd.get("member_stats", {}):
			if _COMBAT_STATS.has(str(st)):
				touches = true
				break
		if not touches:
			for st in kd.get("seat_stats", {}):
				if _COMBAT_STATS.has(str(st)):
					touches = true
					break
		if touches:
			out.append(str(k))
	if _combat_halls_by_gd.size() >= 64:
		var dead: Array = []
		for cid in _combat_halls_by_gd:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_combat_halls_by_gd.erase(cid)
		if _combat_halls_by_gd.size() >= 64:
			_combat_halls_by_gd.clear()
	_combat_halls_by_gd[gid] = {"cfg": pb_cfg, "keys": out}
	return out


static func _db_power_cache(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var db_id: int = db.get_instance_id()
	var sub: Variant = _power_cache_by_db.get(db_id)
	if sub == null:
		if _power_cache_by_db.size() >= 64:
			var dead: Array = []
			for cid in _power_cache_by_db:
				if not is_instance_id_valid(int(cid)):
					dead.append(cid)
			for cid in dead:
				_power_cache_by_db.erase(cid)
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
	var sub: Variant = _power_cache_by_db.get(db_id)
	if not (sub is Dictionary):
		return
	var pcache: Dictionary = sub as Dictionary
	if pcache.is_empty():
		return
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
	_points_total_lut[0] = Ladder.points_total(_gd, 0)
	for lv in range(1, lv_cap + 1):
		_points_total_lut[lv] = Ladder.points_total(_gd, lv)
	_ladder_ref = cur_lad
	_ladder_cached = true


func _stage_first_level_fast(realm_index: int, stage: int) -> int:
	if not _ladder_cached:
		_ensure_ladder_lut()
	var idx: int = realm_index * 4 + clampi(stage, 0, 3)
	if idx >= 0 and idx < _stage_first_lv.size():
		return _stage_first_lv[idx]
	return Ladder.stage_first_level(_gd, realm_index, stage)


func _points_total_fast(level: int) -> int:
	if not _ladder_cached:
		_ensure_ladder_lut()
	if level >= 0 and level < _points_total_lut.size():
		return _points_total_lut[level]
	return Ladder.points_total(_gd, level)


static func _art_fits_base_slot(gd: GameData, slot_roles: Dictionary, art: Dictionary, slot: String) -> bool:
	var allowed_v: Variant = slot_roles.get(slot)
	if not (allowed_v is Array):
		return false
	var allowed: Array = allowed_v as Array
	var r_list: Array = art["roles"] as Array if art.has("roles") else gd.artifact_base(str(art.get("base", ""))).get("roles", [])
	for r in r_list:
		if allowed.has(r):
			return true
	return false


static func _assign_base_slots_fast(equipped: Array, equip_slots: Dictionary, gd: GameData, db: WorldDB) -> Dictionary:
	var eq_cfg: Dictionary = gd.artifacts_file().equip
	var base_slots: Dictionary = eq_cfg.base_slots
	var slot_roles: Dictionary = eq_cfg.slot_roles
	var base_names: Array = base_slots.keys()
	var free: Dictionary = {}
	for slot in base_names:
		free[slot] = int(base_slots[slot])
	var slot_of: Dictionary = {}
	var arts: Dictionary = {}
	for raw_id in equipped:
		var item_id: String = raw_id if raw_id is String else str(raw_id)
		var art: Dictionary = db.get_record("items", item_id) if db != null else {}
		if not art.is_empty():
			arts[item_id] = art
	for raw_id in equipped:
		var item_id: String = raw_id if raw_id is String else str(raw_id)
		if not arts.has(item_id):
			continue
		var want_v: Variant = equip_slots.get(item_id)
		var want: String = want_v if want_v is String else ("" if want_v == null else str(want_v))
		if want != "" and want != EquipSlots.EXTRA and int(free.get(want, 0)) > 0 and _art_fits_base_slot(gd, slot_roles, arts[item_id], want):
			slot_of[item_id] = want
			free[want] = int(free[want]) - 1
	var extra_count: int = 0
	for raw_id in equipped:
		var item_id: String = raw_id if raw_id is String else str(raw_id)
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
	return {
		"slot_of": slot_of,
		"free": free,
		"arts": arts,
		"extra_count": extra_count,
		"base_names": base_names,
		"slot_roles": slot_roles,
	}


static func _scan_slot_rows(rows: Array, risk: Dictionary) -> void:
	for r in rows:
		if r is Dictionary:
			var rd: Dictionary = r as Dictionary
			var st: String = str(rd.get("stat", rd.get("key", "")))
			if st == "artifact_slots" and float(rd.get("value", 0.0)) < 0.0:
				risk["has_neg"] = true
			elif st == "single_artifact" and float(rd.get("value", 1.0)) > 0.0:
				risk["has_single"] = true
			var sub_v: Variant = rd.get("mods")
			if sub_v is Array:
				_scan_slot_rows(sub_v as Array, risk)
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				return


static func _gd_slot_risks(gd: GameData) -> Dictionary:
	if gd == null:
		return {"has_neg": true, "has_single": true}
	var gid: int = gd.get_instance_id()
	var hit: Variant = _gd_neg_slots_cache.get(gid)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
			if bool(hd.get("frozen", false)) or (gd.registry != null and is_same(hd.get("reg", null), gd.registry) \
					and is_same(hd.get("tr_file", null), gd.file(NpcTraits.FILE) if gd.registry.has_file(NpcTraits.FILE) else null) \
					and is_same(hd.get("ef_file", null), gd.file("combat_effects") if gd.registry.has_file("combat_effects") else null)):
				return hd["risk"] as Dictionary
	var risk := {"has_neg": false, "has_single": false}
	if gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		var cat: Dictionary = NpcTraits.catalogue(gd)
		if bool(cat.get("has_neg_artifact_slots", false)):
			risk["has_neg"] = true
		var by_id_v: Variant = cat.get("by_id")
		if by_id_v is Dictionary:
			for tid_k in by_id_v as Dictionary:
				var tr_v: Variant = (by_id_v as Dictionary)[tid_k]
				if not (tr_v is Dictionary):
					continue
				var tr: Dictionary = tr_v as Dictionary
				var top_st: String = str(tr.get("stat", ""))
				if top_st == "artifact_slots" and float(tr.get("value", 0.0)) < 0.0:
					risk["has_neg"] = true
				elif top_st == "single_artifact" and float(tr.get("value", 1.0)) > 0.0:
					risk["has_single"] = true
				for gk in ["boon", "cost", "rows"]:
					var gv: Variant = tr.get(gk)
					if gv is Array:
						_scan_slot_rows(gv as Array, risk)
				var tv: Variant = tr.get("tiers")
				if tv is Array:
					for tier in tv as Array:
						if tier is Dictionary:
							var trv: Variant = (tier as Dictionary).get("rows")
							if trv is Array:
								_scan_slot_rows(trv as Array, risk)
				if bool(risk["has_neg"]) and bool(risk["has_single"]):
					break
	if (not bool(risk["has_neg"]) or not bool(risk["has_single"])) and gd.registry != null and gd.registry.has_file("character_edges"):
		for pk in ProgressionEdges.perks(gd):
			if pk is Dictionary:
				var ef_v: Variant = (pk as Dictionary).get("effects")
				if ef_v is Array:
					_scan_slot_rows(ef_v as Array, risk)
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if not bool(risk["has_neg"]) or not bool(risk["has_single"]):
		for t in Array(gd.cong_phap_file().get("templates", [])):
			if t is Dictionary:
				for blk in ["bonuses", "passives"]:
					var bv: Variant = (t as Dictionary).get(blk)
					if bv is Array:
						_scan_slot_rows(bv as Array, risk)
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if not bool(risk["has_neg"]) or not bool(risk["has_single"]):
		var kinds: Dictionary = ProvinceBuildings.cfg(gd).get("kinds", {})
		for k in kinds:
			var kd: Dictionary = kinds[k]
			for stat_blk in ["member_stats", "seat_stats"]:
				var sb: Dictionary = Dictionary(kd.get(stat_blk, {}))
				if float(sb.get("artifact_slots", 0.0)) < 0.0:
					risk["has_neg"] = true
				if float(sb.get("single_artifact", 0.0)) > 0.0:
					risk["has_single"] = true
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if not bool(risk["has_neg"]) or not bool(risk["has_single"]):
		for nt in gd.named_items():
			if nt is Dictionary:
				var mv: Variant = (nt as Dictionary).get("modifiers")
				if mv is Array:
					_scan_slot_rows(mv as Array, risk)
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if not bool(risk["has_neg"]) or not bool(risk["has_single"]):
		for s in Array(gd.file("items_sets").get("sets", [])):
			if s is Dictionary:
				for b in Array((s as Dictionary).get("bonuses", [])):
					if b is Dictionary:
						var mv: Variant = (b as Dictionary).get("modifiers")
						if mv is Array:
							_scan_slot_rows(mv as Array, risk)
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if not bool(risk["has_neg"]) or not bool(risk["has_single"]):
		var effs: Dictionary = gd.file("combat_effects").get("effects", {})
		for ek in effs:
			var ed_v: Variant = effs[ek]
			if not (ed_v is Dictionary):
				continue
			var ed: Dictionary = ed_v as Dictionary
			if ed.get("not_run"):
				continue
			var lv: Variant = ed.get("lines")
			if lv is Array:
				_scan_slot_rows(lv as Array, risk)
			var sf_v: Variant = ed.get("sheet_from")
			if sf_v is Array:
				for sf in sf_v as Array:
					if sf is Dictionary:
						var sfk: String = str((sf as Dictionary).get("key", ""))
						if sfk == "artifact_slots":
							risk["has_neg"] = true
						elif sfk == "single_artifact":
							risk["has_single"] = true
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if not bool(risk["has_neg"]) or not bool(risk["has_single"]):
		for vdef in gd.variant_defs():
			if vdef is Dictionary:
				for vk in ["lines", "modifiers", "bonuses", "effects", "stats"]:
					var vv: Variant = (vdef as Dictionary).get(vk)
					if vv is Array:
						_scan_slot_rows(vv as Array, risk)
					elif vv is Dictionary:
						if float((vv as Dictionary).get("artifact_slots", 0.0)) < 0.0:
							risk["has_neg"] = true
						if float((vv as Dictionary).get("single_artifact", 0.0)) > 0.0:
							risk["has_single"] = true
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	if _gd_neg_slots_cache.size() >= 32:
		var dead_gids: Array = []
		for k in _gd_neg_slots_cache:
			if not is_instance_id_valid(int(k)):
				dead_gids.append(k)
		for dk in dead_gids:
			_gd_neg_slots_cache.erase(dk)
	_gd_neg_slots_cache[gid] = {
		"risk": risk,
		"frozen": gd.is_frozen(),
		"reg": gd.registry,
		"tr_file": gd.file(NpcTraits.FILE) if (gd.registry != null and gd.registry.has_file(NpcTraits.FILE)) else null,
		"ef_file": gd.file("combat_effects") if (gd.registry != null and gd.registry.has_file("combat_effects")) else null,
	}
	return risk


static func _tree_slot_flags(tree: DaoDoTree) -> Array:
	if tree == null:
		return [0, {}, {}]
	var tid: int = tree.get_instance_id()
	var n_nodes: int = tree.nodes.size()
	var hit: Variant = _tree_slot_flags_cache.get(tid)
	if hit is Array and is_instance_id_valid(tid) and is_same(instance_from_id(tid), tree) and int((hit as Array)[0]) == n_nodes:
		return hit as Array
	var neg_set := {}
	var single_set := {}
	for raw_nid in tree.nodes:
		var nd: Variant = tree.nodes[raw_nid]
		if not (nd is Dictionary):
			continue
		var d: Dictionary = nd as Dictionary
		var nid: int = int(raw_nid)
		for blk in ["mods", "rows", "stats"]:
			var bv: Variant = d.get(blk)
			if bv is Array:
				for row in bv as Array:
					if row is Dictionary:
						var st: String = str((row as Dictionary).get("stat", (row as Dictionary).get("key", "")))
						if st == "single_artifact" and float((row as Dictionary).get("value", 1.0)) > 0.0:
							single_set[nid] = true
						elif st == "artifact_slots" and float((row as Dictionary).get("value", 0.0)) < 0.0:
							neg_set[nid] = true
			elif bv is Dictionary:
				var bd: Dictionary = bv as Dictionary
				if bd.has("single_artifact") and float(bd["single_artifact"]) > 0.0:
					single_set[nid] = true
				if bd.has("artifact_slots") and float(bd["artifact_slots"]) < 0.0:
					neg_set[nid] = true
		var stat_s: String = str(d.get("stat", ""))
		if stat_s == "single_artifact":
			single_set[nid] = true
		elif stat_s == "artifact_slots" and float(d.get("value", 0.0)) < 0.0:
			neg_set[nid] = true
		if str(d.get("flag", "")) == "single_artifact":
			single_set[nid] = true
	var res := [n_nodes, neg_set, single_set]
	if _tree_slot_flags_cache.size() >= 64:
		var dead: Array = []
		for cid in _tree_slot_flags_cache:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_tree_slot_flags_cache.erase(cid)
		if _tree_slot_flags_cache.size() >= 64:
			_tree_slot_flags_cache.clear()
	_tree_slot_flags_cache[tid] = res
	return res


static func _slot_risk_check(gd: GameData, tree: DaoDoTree, rec_or_c: Variant, arts: Dictionary) -> Dictionary:
	var base_risk: Dictionary = _gd_slot_risks(gd)
	var risk := {"has_neg": bool(base_risk["has_neg"]), "has_single": bool(base_risk["has_single"])}
	if bool(risk["has_neg"]) and bool(risk["has_single"]):
		return risk
	var tree_nodes: Array = []
	var tie_rows: Array = []
	var trib_buffs: Array = []
	var quest_boons: Array = []
	var int_buffs: Array = []
	var techniques: Dictionary = {}
	var has_formations: bool = false
	var has_way_nodes: bool = false
	if rec_or_c is Character:
		var c: Character = rec_or_c as Character
		tree_nodes = c.tree_nodes
		tie_rows = c.tie_rows
		trib_buffs = c.tribulation_buffs
		quest_boons = c.quest_boons
		int_buffs = c.interaction_buffs
		techniques = c.techniques
		has_formations = not c.formations.is_empty()
		has_way_nodes = not c.way_nodes_open.is_empty()
	elif rec_or_c is Dictionary:
		var d: Dictionary = rec_or_c as Dictionary
		var tn_v: Variant = d.get("tree_nodes")
		if tn_v is Array: tree_nodes = tn_v as Array
		var tr_v: Variant = d.get("tie_rows")
		if tr_v is Array: tie_rows = tr_v as Array
		var tb_v: Variant = d.get("tribulation_buffs")
		if tb_v is Array: trib_buffs = tb_v as Array
		var qb_v: Variant = d.get("quest_boons")
		if qb_v is Array: quest_boons = qb_v as Array
		var ib_v: Variant = d.get("interaction_buffs", d.get("season_buffs"))
		if ib_v is Array: int_buffs = ib_v as Array
		var tech_v: Variant = d.get("techniques")
		if tech_v is Dictionary: techniques = tech_v as Dictionary
		var fm_v: Variant = d.get("formations")
		if fm_v is Array: has_formations = not (fm_v as Array).is_empty()
		elif fm_v is Dictionary: has_formations = not (fm_v as Dictionary).is_empty()
		var wno_v: Variant = d.get("way_nodes_open")
		if wno_v is Dictionary: has_way_nodes = not (wno_v as Dictionary).is_empty()
	if has_formations or has_way_nodes:
		risk["has_neg"] = true
		risk["has_single"] = true
		return risk
	if not tree_nodes.is_empty():
		var eff_tree: DaoDoTree = tree if tree != null else DaoDoTree.load_map(gd)
		var tf: Array = _tree_slot_flags(eff_tree)
		var neg_set: Dictionary = tf[1] as Dictionary
		var single_set: Dictionary = tf[2] as Dictionary
		if not neg_set.is_empty() or not single_set.is_empty():
			for raw_n in tree_nodes:
				var nid: int = int(raw_n)
				if not bool(risk["has_neg"]) and neg_set.has(nid):
					risk["has_neg"] = true
				if not bool(risk["has_single"]) and single_set.has(nid):
					risk["has_single"] = true
				if bool(risk["has_neg"]) and bool(risk["has_single"]):
					return risk
	if not techniques.is_empty():
		for tk in techniques:
			var t_v: Variant = techniques[tk]
			if t_v is Dictionary:
				var def_v: Variant = (t_v as Dictionary).get("def")
				if def_v is Dictionary:
					var dd: Dictionary = def_v as Dictionary
					var bon_v: Variant = dd.get("bonuses")
					if bon_v is Array:
						_scan_slot_rows(bon_v as Array, risk)
					var pas_v: Variant = dd.get("passives")
					if pas_v is Array:
						_scan_slot_rows(pas_v as Array, risk)
				if bool(risk["has_neg"]) and bool(risk["has_single"]):
					return risk
	if not tie_rows.is_empty():
		_scan_slot_rows(tie_rows, risk)
	if not trib_buffs.is_empty() and not (bool(risk["has_neg"]) and bool(risk["has_single"])):
		_scan_slot_rows(trib_buffs, risk)
	if not quest_boons.is_empty() and not (bool(risk["has_neg"]) and bool(risk["has_single"])):
		_scan_slot_rows(quest_boons, risk)
	if not int_buffs.is_empty() and not (bool(risk["has_neg"]) and bool(risk["has_single"])):
		_scan_slot_rows(int_buffs, risk)
	if not (bool(risk["has_neg"]) and bool(risk["has_single"])):
		for iid in arts:
			var art: Dictionary = arts[iid] as Dictionary
			var mods_v: Variant = art.get("modifiers")
			if mods_v is Array:
				_scan_slot_rows(mods_v as Array, risk)
			var aff_v: Variant = art.get("affixes")
			if aff_v is Array:
				_scan_slot_rows(aff_v as Array, risk)
			if bool(risk["has_neg"]) and bool(risk["has_single"]):
				break
	return risk


## Creates and registers a person. Options (all optional):
## realm_index, stage, archetype, sect_id, sect_rank, location_id, birthplace,
## linh_can (LinhCan or Dictionary), land (province land dict for LinhCan.roll),
## name, gender, is_beast, age, created_by, id, master_id. Returns the person id.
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
	var tick_cfg: Dictionary = gd.world_gen().get("tick", {})
	var raw_ns: Variant = tick_cfg.get("npc_cultivation_seasons_per_stage", 14.0)
	var seasons_per_stage: float = 14.0
	if raw_ns is Array and not (raw_ns as Array).is_empty():
		var ns_arr: Array = raw_ns as Array
		seasons_per_stage = maxf(1.0, float(ns_arr[clampi(realm_index, 0, ns_arr.size() - 1)]))
	else:
		seasons_per_stage = maxf(1.0, float(raw_ns))
	return float(st_max) * seasons_per_stage / spy


## Generates, equips, allocates Đạo Đồ, and registers a new character in `_db`, returning the person id.
func create_person(rng: RandomNumberGenerator, opts: Dictionary = {}) -> String:
	var wg: Dictionary = _gd.world_gen()
	var people_cfg: Dictionary = wg.people
	var c := Character.new()
	c.is_beast = bool(opts.get("is_beast", false))
	c.realm_index = clampi(int(opts.get("realm_index", roll_realm(rng))), 0, _gd.realms().size() - 1)
	var st_max: int = _gd.stage_count(c.realm_index) - 1
	var lifespan: float = float(_gd.realm(c.realm_index).lifespan)
	var min_age: float = float(people_cfg.age_min_by_realm[c.realm_index])
	var max_age: float = maxf(min_age + 1.0, lifespan * float(people_cfg.age_max_lifespan_frac))
	var age_span: float = maxf(1.0, max_age - min_age)
	var t_stage: float = realm_climb_years(_gd, c.realm_index)
	var eq_stage_rolled: bool = false
	if opts.has("stage"):
		c.stage = clampi(int(opts["stage"]), 0, st_max)
	elif not c.is_beast and st_max > 0:
		# Equilibrium renewal seeding: f_climb = min(0.9, T_stage[r] / (L[r] - age_min[r])) start climbing (stages 0..st_max-1);
		# the remaining 1 - f_climb start mature at peak stage with fate_start_share[r] already rolled.
		var f_climb: float = clampf(t_stage / age_span, 0.0, 0.9)
		if rng.randf() < f_climb:
			c.stage = rng.randi_range(0, st_max - 1)
		else:
			c.stage = st_max
		eq_stage_rolled = true
	else:
		c.stage = clampi(rng.randi_range(0, st_max), 0, st_max)
	c.level = _stage_first_level_fast(c.realm_index, c.stage)
	c.level_peak = c.level
	c.tu_vi = 0.0
	var arch_id: String = str(opts.get("archetype", ""))
	if arch_id == "" or _gd.archetype(arch_id).is_empty():
		arch_id = str(RngUtils.weighted_pick(rng, wg.archetypes).id)
	c.archetype = "yeu_thu" if c.is_beast else arch_id
	c.gender = str(opts.get("gender", "female" if rng.randf() < float(people_cfg.female_chance) else "male"))
	c.name = str(opts.get("name", beast_name(rng) if c.is_beast else person_name(rng, c.gender)))
	if opts.has("thien_phu") and opts["thien_phu"] is Dictionary and not (opts["thien_phu"] as Dictionary).is_empty():
		var raw_tp: Dictionary = opts["thien_phu"] as Dictionary
		c.thien_phu = {}
		for tk in raw_tp:
			c.thien_phu[str(tk)] = int(raw_tp[tk])
	else:
		c.thien_phu = CharacterFactory.roll_thien_phu(_gd, rng)
	if opts.has("linh_can"):
		var raw_lc: Variant = opts["linh_can"]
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
	else:
		c.linh_can = LinhCan.roll(_gd, rng, opts.get("land", {}))
	if not c.is_beast:
		arch_id = _fit_archetype(rng, arch_id, c.linh_can)
		c.archetype = arch_id
	if opts.has("age"):
		c.age = float(opts["age"])
	elif eq_stage_rolled:
		var climb_cap: float = minf(t_stage, age_span * 0.9)
		if c.stage < st_max:
			var step_y: float = climb_cap / float(st_max)
			var a_lo: float = min_age + float(c.stage) * step_y
			var a_hi: float = min_age + float(c.stage + 1) * step_y
			c.age = rng.randf_range(a_lo, maxf(a_lo, a_hi))
		else:
			c.age = rng.randf_range(min_age + climb_cap, max_age)
	else:
		c.age = rng.randf_range(min_age, max_age)
	c.sect_id = str(opts.get("sect_id", ""))
	c.sect_rank = str(opts.get("sect_rank", ""))
	c.location_id = str(opts.get("location_id", ""))
	if not c.is_beast:
		ProgressionEdges.assign_npc_edges(c, _gd, rng)

	c.id = str(opts.get("id", ""))   # a person whose id was reserved earlier (WorldBuilder's cast)
	c.master_id = str(opts.get("master_id", ""))   # Sects rule 20a: a master given at joining
	var birthplace: String = str(opts.get("birthplace", ""))
	var created_by: String = str(opts.get("created_by", "worldgen"))
	var q0: Array = ProgressionEdges.config(_gd).npc.get("fate_start_share", [])
	var is_mature_cast: bool = created_by == "cast" and c.age > min_age + t_stage
	if not c.is_beast and (c.stage == st_max or is_mature_cast) and c.realm_index < _gd.realms().size() - 1:
		# Authored p.fates[r] takes precedence over fate_start_share[r] with 0 RNG draws (PE-B05, AC-PE-19).
		var af: Variant = ProgressionEdges.authored_fate(opts, c.realm_index) if opts.has("fates") else null
		if af != null:
			c.bt_fate = {"realm": c.realm_index, "ok": bool(af), "authored": true}
		elif c.realm_index < q0.size():
			# World Generation fate0: a person starting at a gate (or mature Year-0 cast) has rolled its fate already, at a mature gate's share
			c.bt_fate = {"realm": c.realm_index, "ok": rng.randf() < float(q0[c.realm_index])}
	var pid: String = c.id if c.id != "" else _db.reserve_id("people")
	c.id = pid
	var defer_tp: bool = bool(opts.get("defer_traits_and_power", false))
	var skip_power: bool = defer_tp or bool(opts.get("skip_power", false))
	if not defer_tp and not c.is_beast and _gd.registry.has_file(NpcTraits.FILE):   # NPC Traits F4 & F4b, keyed on the world and the id
		var lean: Array = []   # NPC Traits F5: a master known at creation leans the roll toward the master's personality
		if c.master_id != "":
			lean = _db.peek_record("people", c.master_id).get("npc_traits", {}).get("personality", [])
		var bp_kind: String = str(_db.get_record("places", birthplace).get("kind", "")) if birthplace != "" else ""
		var roll_opts := {
			"realm_index": c.realm_index,
			"linh_can": c.linh_can,
			"birthplace_kind": bp_kind,
			"parents": Array(opts.get("parent_traits", [])),
			"now": Ties.now(_db),
		}
		if opts.has("family_kind"):
			roll_opts["family_kind"] = str(opts.family_kind)
		c.npc_traits = NpcTraits.roll(_gd, trait_key(pid), str(arch_id), c.sect_id != "", lean, c.thien_phu, roll_opts)
	var exception: String = str(opts.get("exception", ""))
	var post_sheet: StatSheet = null
	if not c.is_beast:
		_learn_techniques(c, rng, arch_id, exception)
		if not c.is_player:
			if opts.has("ways_unlocked"):
				c.ways_unlocked = Character.normalize_ways_unlocked(opts["ways_unlocked"])
			elif c.realm_index >= 2 and bool(opts.get("roll_dao_way", true)):
				var way_seed: String = "cast" if created_by == "cast" else _resolve_grow_seed(str(opts.get("game_seed", "")))
				DaoWay.npc_roll_way(c, _gd, _db, way_seed)
		var alloc_budget_ms: float = float(opts.get("tree_alloc_budget_ms", NAN))
		_allocate_tree(c, rng, arch_id, alloc_budget_ms, exception)
		var pre_sheet: StatSheet = _equip_build(c, rng, arch_id)
		_train_skills(c, rng, arch_id)
		attune_npc_natal(c, _gd, _db, _tree, Ties.now(_db), false, pre_sheet)
		var npc_use_diag: bool = _gd.registry.has_file(Diagrams.FILE) and bool(Diagrams.cfg(_gd).get("npc_use", false))
		if npc_use_diag:
			post_sheet = pre_sheet.clone_and_apply_items(c, _gd, _db) if pre_sheet != null else StatSheet.build_combat(c, _gd, _db, _tree)
			c.diagram = select_npc_diagram(c, _gd, _db, post_sheet, _tree)
		elif not skip_power and pre_sheet != null:
			post_sheet = pre_sheet.clone_and_apply_items(c, _gd, _db)
		populate_talisman_pouch(c, _gd, _db, _items, _resolve_grow_seed(str(opts.get("game_seed", ""))), false)
	var fresh: Dictionary = c.to_dict()
	fresh["created_by"] = created_by
	if birthplace != "":
		fresh["birthplace"] = birthplace
	if exception != "":
		fresh["exception"] = exception
	if opts.has("fates") and opts.fates != null:
		fresh["fates"] = opts.fates.duplicate(true) if (opts.fates is Dictionary or opts.fates is Array) else opts.fates
	fresh["power"] = 0.0 if skip_power else _power_and_cache(c, fresh, post_sheet)
	_db.add("people", fresh)
	if c.master_id != "":   # NPC Relationships rule 2: the tie and master_id together
		Ties.set_master(_gd, _db, pid, c.master_id, Ties.now(_db))
	return pid


## Finalizes traits and combat power once for a seasonal newcomer created with `defer_traits_and_power: true`.
func finalize_newcomer(rec: Dictionary, master_id: String = "") -> void:
	var pid: String = str(rec.id)
	if not bool(rec.get("is_beast", false)) and _gd.registry.has_file(NpcTraits.FILE) and not rec.has("cast_key"):
		var lean: Array = []
		if master_id != "":
			lean = _db.peek_record("people", master_id).get("npc_traits", {}).get("personality", [])
		var bp_id: String = str(rec.get("birthplace", ""))
		var bp_kind: String = str(_db.get_record("places", bp_id).get("kind", "")) if bp_id != "" else ""
		var parents: Array = []
		var par_id: String = str(rec.get("parent_id", ""))
		if par_id != "":
			var par: Dictionary = _db.peek_record("people", par_id)
			if not par.is_empty():
				parents.append(par.get("npc_traits", {}))
		var roll_opts := {
			"realm_index": int(rec.get("realm_index", 0)),
			"linh_can": rec.get("linh_can", {}),
			"birthplace_kind": bp_kind,
			"parents": parents,
			"now": Ties.now(_db),
		}
		rec["npc_traits"] = NpcTraits.roll(_gd, trait_key(pid), str(rec.get("archetype", "")), str(rec.get("sect_id", "")) != "", lean, rec.get("thien_phu", {}), roll_opts)
		ensure_npc_talisman_pouch(pid, "")
	refresh_power(pid)


func _power_fp_matches(cd: Dictionary, rec: Dictionary) -> bool:
	if int(cd.ri) != int(rec.get("realm_index", 0)):
		return false
	var sid: String = str(rec.get("sect_id", ""))
	if str(cd.sid) != sid:
		return false
	if str(cd.loc) != str(rec.get("location_id", "")):
		return false
	var eq_v: Variant = rec.get("equipped")
	var eq_n: int = (eq_v as Array).size() if eq_v is Array else 0
	if int(cd.eq_n) != eq_n:
		return false
	if eq_n > 0 and str(cd.eq0) != str((eq_v as Array)[0]):
		return false
	var tn_v: Variant = rec.get("tree_nodes")
	if int(cd.tn_n) != ((tn_v as Array).size() if tn_v is Array else 0):
		return false
	var tr_v: Variant = rec.get("tie_rows")
	var ctr_n: int = 0
	if tr_v is Array and not (tr_v as Array).is_empty():
		for r in tr_v as Array:
			if _COMBAT_STATS.has(str((r as Dictionary).get("stat", ""))):
				ctr_n += 1
	if int(cd.tr_n) != ctr_n:
		return false
	var nt_v: Variant = rec.get("npc_traits")
	var gained_n: int = 0
	var health_n: int = 0
	var pers0: String = ""
	if nt_v is Dictionary:
		var nt: Dictionary = nt_v as Dictionary
		var gv: Variant = nt.get("gained")
		if gv is Array:
			gained_n = (gv as Array).size()
		var hv: Variant = nt.get("health")
		if hv is Array:
			health_n = (hv as Array).size()
		elif hv is String and str(hv) != "":
			health_n = 1
		var pv: Variant = nt.get("personality")
		if pv is Array and not (pv as Array).is_empty():
			pers0 = str((pv as Array)[0])
	if int(cd.gn) != gained_n or int(cd.hn) != health_n or str(cd.p0) != pers0:
		return false
	var cap_v: Variant = rec.get("capabilities")
	if int(cd.cap_n) != ((cap_v as Array).size() if cap_v is Array else 0):
		return false
	var tech_v: Variant = rec.get("techniques")
	if int(cd.tech_n) != ((tech_v as Dictionary).size() if tech_v is Dictionary else 0):
		return false
	var tb_v: Variant = rec.get("tribulation_buffs")
	if int(cd.tb_n) != ((tb_v as Array).size() if tb_v is Array else 0):
		return false
	var qb_v: Variant = rec.get("quest_boons")
	if int(cd.qb_n) != ((qb_v as Array).size() if qb_v is Array else 0):
		return false
	var ib_v: Variant = rec.get("interaction_buffs")
	if int(cd.ib_n) != ((ib_v as Array).size() if ib_v is Array else 0):
		return false
	var bs_v: Variant = rec.get("beasts")
	if int(cd.get("bs_n", 0)) != ((bs_v as Array).size() if bs_v is Array else 0):
		return false
	var ic_v: Variant = rec.get("insect_colonies")
	if int(cd.get("ic_n", 0)) != ((ic_v as Array).size() if ic_v is Array else 0):
		return false
	if str(cd.get("nat_id", "")) != str(rec.get("natal_item_id", "")):
		return false
	if bool(cd.get("nat_p", false)) != bool(rec.get("natal_paused", false)):
		return false
	var wu_v: Variant = rec.get("ways_unlocked")
	if int(cd.get("wu_n", 0)) != ((wu_v as Array).size() if wu_v is Array else 0):
		return false
	var dm_v: Variant = rec.get("dao_do_masteries")
	var dm_n: int = (dm_v as Dictionary).size() if dm_v is Dictionary else 0
	if int(cd.get("dm_n", 0)) != dm_n:
		return false
	if dm_n > 0 and str(cd.get("dm_k", "")) != JSON.stringify(dm_v as Dictionary, "", true):
		return false
	var ch_keys: Array = _combat_hall_keys(_gd)
	if ch_keys.is_empty():
		return true
	var hsum: int = 0
	if sid != "" and _db != null:
		var s: Dictionary = _db.get_record("sects", sid)
		var halls_v: Variant = s.get("halls")
		if halls_v is Dictionary:
			for k in ch_keys:
				hsum += int((halls_v as Dictionary).get(k, 0))
	return int(cd.hsum) == hsum


func _make_power_entry(rec: Dictionary, prof: Dictionary, cap_mult: float) -> Dictionary:
	var sid: String = str(rec.get("sect_id", ""))
	var hsum: int = 0
	var ch_keys: Array = _combat_hall_keys(_gd)
	if not ch_keys.is_empty() and sid != "" and _db != null:
		var s: Dictionary = _db.get_record("sects", sid)
		var halls_v: Variant = s.get("halls")
		if halls_v is Dictionary:
			for k in ch_keys:
				hsum += int((halls_v as Dictionary).get(k, 0))
	var eq_v: Variant = rec.get("equipped")
	var eq_n: int = (eq_v as Array).size() if eq_v is Array else 0
	var nt_v: Variant = rec.get("npc_traits")
	var gained_n: int = 0
	var health_n: int = 0
	var pers0: String = ""
	if nt_v is Dictionary:
		var nt: Dictionary = nt_v as Dictionary
		var gv: Variant = nt.get("gained")
		if gv is Array:
			gained_n = (gv as Array).size()
		var hv: Variant = nt.get("health")
		if hv is Array:
			health_n = (hv as Array).size()
		elif hv is String and str(hv) != "":
			health_n = 1
		var pv: Variant = nt.get("personality")
		if pv is Array and not (pv as Array).is_empty():
			pers0 = str((pv as Array)[0])
	var tn_v: Variant = rec.get("tree_nodes")
	var tr_v: Variant = rec.get("tie_rows")
	var ctr_n: int = 0
	if tr_v is Array and not (tr_v as Array).is_empty():
		for r in tr_v as Array:
			if _COMBAT_STATS.has(str((r as Dictionary).get("stat", ""))):
				ctr_n += 1
	var cap_v: Variant = rec.get("capabilities")
	var tech_v: Variant = rec.get("techniques")
	var tb_v: Variant = rec.get("tribulation_buffs")
	var qb_v: Variant = rec.get("quest_boons")
	var ib_v: Variant = rec.get("interaction_buffs")
	var bs_v: Variant = rec.get("beasts")
	var ic_v: Variant = rec.get("insect_colonies")
	return {
		"ri": int(rec.get("realm_index", 0)),
		"sid": sid,
		"loc": str(rec.get("location_id", "")),
		"hsum": hsum,
		"eq_n": eq_n,
		"eq0": str((eq_v as Array)[0]) if eq_n > 0 else "",
		"tn_n": (tn_v as Array).size() if tn_v is Array else 0,
		"tr_n": ctr_n,
		"gn": gained_n,
		"hn": health_n,
		"p0": pers0,
		"cap_n": (cap_v as Array).size() if cap_v is Array else 0,
		"tech_n": (tech_v as Dictionary).size() if tech_v is Dictionary else 0,
		"tb_n": (tb_v as Array).size() if tb_v is Array else 0,
		"qb_n": (qb_v as Array).size() if qb_v is Array else 0,
		"ib_n": (ib_v as Array).size() if ib_v is Array else 0,
		"bs_n": (bs_v as Array).size() if bs_v is Array else 0,
		"ic_n": (ic_v as Array).size() if ic_v is Array else 0,
		"nat_id": str(rec.get("natal_item_id", "")),
		"nat_p": bool(rec.get("natal_paused", false)),
		"wu_n": (rec.get("ways_unlocked") as Array).size() if rec.get("ways_unlocked") is Array else 0,
		"dm_n": (rec.get("dao_do_masteries") as Dictionary).size() if rec.get("dao_do_masteries") is Dictionary else 0,
		"dm_k": JSON.stringify(rec.get("dao_do_masteries") as Dictionary, "", true) if (rec.get("dao_do_masteries") is Dictionary and not (rec.get("dao_do_masteries") as Dictionary).is_empty()) else "",
		"prof": prof,
		"cap_mult": cap_mult,
	}


## Computes [param c]'s combat power, updates the per-WorldDB power profile cache for [param rec], and returns total power.
func power_and_cache(c: Character, rec: Dictionary, sheet_hint: StatSheet = null) -> float:
	return _power_and_cache(c, rec, sheet_hint)


func _power_and_cache(c: Character, rec: Dictionary, sheet_hint: StatSheet = null) -> float:
	var sheet: StatSheet
	if sheet_hint != null and (c.equipped.is_empty() or sheet_hint.has_valid_cached_control(c)):
		sheet = sheet_hint
	else:
		sheet = StatSheet.build_numeric(c, _gd, _db, _tree)
	var res: Dictionary = CombatPower.compute_total_with_profile(c, _gd, _db, sheet)
	var cap_mult: float = 1.0
	if not c.is_player:
		for id in c.capabilities:
			var fx: Dictionary = _gd.capability(int(id)).get("npc_effect", {})
			if str(fx.get("type", "")) == "chien_luc_mult":
				cap_mult *= float(fx.value)
		cap_mult *= DaoWay.npc_power_mult(c, _gd)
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

	var tp_v: Variant = rec.get("thien_phu", null)
	c.thien_phu = tp_v as Dictionary if tp_v is Dictionary else {}
	var lc_v: Variant = rec.get("linh_can", null)
	if lc_v is Dictionary:
		var lcd: Dictionary = lc_v as Dictionary
		var el_v: Variant = lcd.get("elements", null)
		var va_v: Variant = lcd.get("variants", null)
		var rd_v: Variant = lcd.get("road", null)
		lc.elements = el_v as Dictionary if el_v is Dictionary else {}
		lc.variants = va_v as Dictionary if va_v is Dictionary else {}
		lc.road = rd_v as Dictionary if rd_v is Dictionary else {}
	else:
		lc.elements = {}
		lc.variants = {}
		lc.road = {}
	var tn_v: Variant = rec.get("tree_nodes", null)
	c.tree_nodes = tn_v as Array if tn_v is Array else []
	var str_v: Variant = rec.get("side_tree_ranks", null)
	c.side_tree_ranks = str_v as Dictionary if str_v is Dictionary else {}
	var dm_v: Variant = rec.get("dao_do_masteries", null)
	c.dao_do_masteries = dm_v as Dictionary if dm_v is Dictionary else {}
	var wu_v: Variant = rec.get("ways_unlocked", null)
	c.ways_unlocked = wu_v as Array if wu_v is Array else []
	var wno_v: Variant = rec.get("way_nodes_open", null)
	c.way_nodes_open = wno_v as Dictionary if wno_v is Dictionary else {}
	c.canonical_dao = str(rec.get("canonical_dao", ""))
	c.dao_facet = str(rec.get("dao_facet", ""))
	var sd_v: Variant = rec.get("scripted_dao", null)
	c.scripted_dao = sd_v as Dictionary if sd_v is Dictionary else {}
	var cap_v: Variant = rec.get("capabilities", null)
	c.capabilities = cap_v as Array if cap_v is Array else []
	var pk_v: Variant = rec.get("perks", null)
	c.perks = pk_v as Array if pk_v is Array else []
	var fm_v: Variant = rec.get("formations", null)
	c.formations = fm_v as Dictionary if fm_v is Dictionary else {}
	var nt_v: Variant = rec.get("npc_traits", null)
	c.npc_traits = nt_v as Dictionary if nt_v is Dictionary else {}
	var tb_v: Variant = rec.get("tribulation_buffs", null)
	c.tribulation_buffs = tb_v as Array if tb_v is Array else []
	var tc_v: Variant = rec.get("techniques", null)
	c.techniques = tc_v as Dictionary if tc_v is Dictionary else {}
	var ax_v: Variant = rec.get("aux_tech", null)
	c.aux_tech = ax_v as Array if ax_v is Array else ["", ""]
	var tr_v: Variant = rec.get("tie_rows", null)
	c.tie_rows = tr_v as Array if tr_v is Array else []
	var qb_v: Variant = rec.get("quest_boons", null)
	c.quest_boons = qb_v as Array if qb_v is Array else []
	var ib_v: Variant = rec.get("interaction_buffs", rec.get("season_buffs", null))
	c.interaction_buffs = ib_v as Array if ib_v is Array else []
	var eq_v: Variant = rec.get("equipped", null)
	c.equipped = eq_v as Array if eq_v is Array else []
	var es_v: Variant = rec.get("equip_slots", null)
	c.equip_slots = es_v as Dictionary if es_v is Dictionary else {}
	var bs_v: Variant = rec.get("beasts", null)
	c.beasts = bs_v as Array if bs_v is Array else []
	var ic_v: Variant = rec.get("insect_colonies", null)
	c.insect_colonies = ic_v as Array if ic_v is Array else []
	var sk_v: Variant = rec.get("skills", null)
	c.skills = sk_v as Dictionary if sk_v is Dictionary else {}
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
	var pcache: Dictionary = _db_power_cache(_db)
	var cached: Variant = pcache.get(person_id)
	if cached is Dictionary:
		var cd: Dictionary = cached as Dictionary
		if _power_fp_matches(cd, rec):
			var p_fast: float = CombatPower.eval_profile(cd.prof, int(rec.get("realm_index", 0)), int(rec.get("stage", 0)), float(rec.get("vitality", 1.0)), bool(rec.get("is_beast", false)), _gd) * float(cd.cap_mult)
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
	var power: float = CombatPower.compute_total(c, _gd, _db, sheet)
	# An NPC's capabilities and abstract Way act through their simplified multipliers (Formulas G, D3).
	for id in c.capabilities:
		var fx: Dictionary = _gd.capability(int(id)).get("npc_effect", {})
		if str(fx.get("type", "")) == "chien_luc_mult" and not c.is_player:
			power *= float(fx.value)
	if not c.is_player:
		power *= DaoWay.npc_power_mult(c, _gd)
	return power


## An archetype never changes a root (linh-can.md rule 15). An NPC whose root lacks its
## archetype's elements usually switches to one that fits, and may keep it anyway.
func _fit_archetype(rng: RandomNumberGenerator, arch_id: String, lc: LinhCan) -> String:
	var arch_cur: Dictionary = _gd.archetype(arch_id)
	var cur_ok: bool = true
	for e in arch_cur.get("elements", []):
		if not lc.has(e):
			cur_ok = false
			break
	if cur_ok or rng.randf() < float(_gd.world_gen().npc_builds.archetype_keep_chance):
		return arch_id
	var options: Array = []
	for a in _gd.world_gen().archetypes:
		var ok: bool = true
		for e in a.get("elements", []):
			if not lc.has(e):
				ok = false
				break
		if ok:
			options.append(a)
	return arch_id if options.is_empty() else str(RngUtils.weighted_pick(rng, options).id)


## Realm index rolled from world_generation.json's distribution.
func roll_realm(rng: RandomNumberGenerator) -> int:
	var dist: Array = _gd.world_gen().realm_distribution
	return _gd.realm_index(str(RngUtils.weighted_pick(rng, dist).realm))


## Total Đạo Đồ points a cultivator at this realm/stage has earned (Realms rule 12: an
## NPC's level is the first level of its stage).
func tree_points_for(realm_index: int, stage: int) -> int:
	return _points_total_fast(_stage_first_level_fast(realm_index, stage))


## Random Hán-Việt person name.
func person_name(rng: RandomNumberGenerator, gender: String) -> String:
	var n: Dictionary = _gd.names()
	var given: Array = n.given_female if gender == "female" else n.given_male
	return "%s %s" % [RngUtils.pick(rng, n.surnames), RngUtils.pick(rng, given)]


## Random demon-beast name.
func beast_name(rng: RandomNumberGenerator) -> String:
	var b: Dictionary = _gd.combat().beast
	return "%s %s" % [RngUtils.pick(rng, b.name_prefixes), RngUtils.pick(rng, b.name_bases)]


## Returns true if the named Effect (with optional parenthetical Hán-Việt suffix) is tagged `"npc": false`
## in combat_effects.json (npc-builds.md Rule 5d, AC-EF-34, AC-NB-09).
static func is_effect_npc_forbidden(gd: GameData, ef_name: String) -> bool:
	if ef_name == "" or gd == null:
		return false
	var effs: Dictionary = gd.file("combat_effects").get("effects", {})
	return _is_effect_forbidden_in(effs, ef_name)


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
		var ename: String = str(ef.get("name", "")) if ef is Dictionary else str(ef)
		if is_effect_npc_forbidden(gd, ename):
			return true
	return false


static func _cap_incompat_ids(cap_def: Dictionary, cap_id: int) -> Array:
	var out: Array = []
	var has_field: bool = false
	if cap_def.has("incompatible"):
		has_field = true
		for x in Array(cap_def.get("incompatible", [])):
			var xi: int = int(x)
			if not out.has(xi):
				out.append(xi)
	if cap_def.has("mutually_exclusive_with"):
		has_field = true
		for x in Array(cap_def.get("mutually_exclusive_with", [])):
			var xi: int = int(x)
			if not out.has(xi):
				out.append(xi)
	if not has_field:
		# Defensive AC-SB-13 fallback when neither incompatibility field is present in data.
		if cap_id == 16:
			out.append(17)
		elif cap_id == 17:
			out.append(16)
	return out


## Returns true if capability [param cap_id] is symmetrically incompatible with any capability already held by [param c]
## (npc-builds.md Rule 5d, AC-SB-13, AC-NB-09).
static func is_cap_incompatible(gd: GameData, c: Character, cap_id: int) -> bool:
	if cap_id <= 0 or c == null or c.capabilities.is_empty():
		return false
	var cand_def: Dictionary = gd.capability(cap_id) if gd != null else {}
	var cand_excl: Array = _cap_incompat_ids(cand_def, cap_id)
	for held_raw in c.capabilities:
		var held_id: int = int(held_raw)
		if held_id == cap_id:
			continue
		if cand_excl.has(held_id):
			return true
		var held_def: Dictionary = gd.capability(held_id) if gd != null else {}
		if _cap_incompat_ids(held_def, held_id).has(cap_id):
			return true
	return false


# --- Sect Lineage Helpers (sects.md Rule 20b, npc-builds.md Rule 5e, AC-NB-17) --------------------------------------

## Returns true if [param c] is exempt from learning its sect's lineage methods and `tree_route`
## (loose cultivator, guest elder `khach_khanh`, servant `tap_dich`, or hired-craft / explicit exception).
static func is_lineage_exempt(c: Character, exception: String = "") -> bool:
	if c == null or c.sect_id == "":
		return true
	if exception != "":
		return true
	if SectAdmission.EXEMPT_RANKS.has(c.sect_rank):
		return true
	return false


## Teaching-rank ordinal for `sects.md` Rule 19b / 20b:
## `ngoai_mon (0) < noi_mon = chap_su (1) < chan_truyen (2) < truong_lao = thai_thuong (3) < tong_chu (4)`.
## Returns `999` for `"forbidden"` (never taught).
static func lineage_rank_order(rank: String) -> int:
	match rank:
		"ngoai_mon", "":
			return 0
		"noi_mon", "chap_su":
			return 1
		"chan_truyen":
			return 2
		"truong_lao", "thai_thuong", "retired_head", "war_marshal", "former_officer":
			return 3
		"tong_chu", "founder", "last_head":
			return 4
		"forbidden":
			return 999
		_:
			return 0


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
		if rnk == "":
			rnk = default_rank
		return {"id": tid, "rank": rnk}
	return {}


static var _tech_tpl_cache: Dictionary = {}


static func _tech_template(gd: GameData, tech_id: String) -> Dictionary:
	if gd == null or tech_id == "":
		return {}
	var gid: int = gd.get_instance_id()
	var cp_file: Dictionary = gd.cong_phap_file()
	var by_id: Dictionary
	var hit: Variant = _tech_tpl_cache.get(gid, null)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) and is_same(hd.get("src", null), cp_file):
			by_id = hd["by_id"] as Dictionary
			return by_id.get(tech_id, {}) as Dictionary
	by_id = {}
	for t in cp_file.get("templates", []):
		if t is Dictionary:
			var tid: String = str((t as Dictionary).get("id", ""))
			if tid != "" and not by_id.has(tid):
				by_id[tid] = t
	if _tech_tpl_cache.size() >= 64:
		var dead: Array = []
		for cid in _tech_tpl_cache:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_tech_tpl_cache.erase(cid)
		if _tech_tpl_cache.size() >= 64:
			_tech_tpl_cache.clear()
	_tech_tpl_cache[gid] = {"src": cp_file, "by_id": by_id}
	return by_id.get(tech_id, {}) as Dictionary


func _sect_lineage_for(c: Character, exception: String = "") -> Dictionary:
	if _db == null or is_lineage_exempt(c, exception):
		return {}
	var sect: Dictionary = _db.get_record("sects", c.sect_id)
	if sect.is_empty():
		return {}
	var lin_v: Variant = sect.get("lineage", null)
	return lin_v as Dictionary if lin_v is Dictionary else {}


func _learn_lineage_template(c: Character, tech_id: String, layers_per_realm: int, is_main: bool, bound_manual: bool = false) -> String:
	if tech_id == "" or c.techniques.has(tech_id):
		return ""
	var tpl: Dictionary = _tech_template(_gd, tech_id)
	if tpl.is_empty() or is_record_npc_forbidden(_gd, tpl):
		return ""
	if bool(tpl.get("forbidden", false)):
		return ""
	var cp: Dictionary = _items.manual_from_template(tpl)
	if cp.is_empty() or is_record_npc_forbidden(_gd, cp) or not CongPhap.usable(c, cp):
		return ""
	cp["owner_id"] = c.id
	if bound_manual:
		cp["bound"] = true
	_db.add("items", cp)
	CongPhap.learn(c, cp)
	var tid: String = str(cp.tech_id)
	c.techniques[tid]["layer"] = clampi(layers_per_realm * (c.realm_index + 1), 1, int(cp.layers))
	if is_main:
		c.main_tech = tid
	return tid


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
		if c.tree_nodes.has(tid):
			continue
		var tnd: Dictionary = tree.node(tid)
		if tnd.is_empty():
			continue
		if bool(tnd.get("gated", false)) and not gate_ok:
			continue
		var tcap: int = int(tnd.get("cap", 0))
		if tcap > 0 and (c.realm_index < rmin or is_cap_incompatible(gd, c, tcap)):
			continue
		if is_effect_npc_forbidden(gd, str(tnd.get("effect", ""))):
			continue
		var path: Array = tree.path_to(c, gd, tid)
		if path.is_empty():
			continue
		var blocked: bool = false
		for pnid in path:
			var pnd: Dictionary = tree.node(int(pnid))
			if pnd.is_empty():
				blocked = true
				break
			if bool(pnd.get("gated", false)) and not gate_ok:
				blocked = true
				break
			var pcap: int = int(pnd.get("cap", 0))
			if pcap > 0 and (c.realm_index < rmin or is_cap_incompatible(gd, c, pcap)):
				blocked = true
				break
			if is_effect_npc_forbidden(gd, str(pnd.get("effect", ""))):
				blocked = true
				break
		if blocked:
			continue
		for nid in path:
			if c.tree_points <= 0:
				break
			var nnd: Dictionary = tree.node(int(nid))
			var ncap: int = int(nnd.get("cap", 0))
			if ncap > 0 and (c.realm_index < rmin or is_cap_incompatible(gd, c, ncap)):
				break
			var ores: Dictionary = tree.open_node(c, int(nid), gd)
			if not gate_ok and not Dictionary(ores.get("road", {})).is_empty() and tree.gate_open(c.linh_can, gd):
				gate_ok = true


func _pick_lineage_main_id(c: Character, lineage: Dictionary) -> String:
	if lineage.is_empty():
		return ""
	var my_rank: int = lineage_rank_order(c.sect_rank)
	var inner_slot: Dictionary = _lineage_slot(lineage.get("inner", null), "noi_mon")
	var main_def_rank: String = "chan_truyen" if not inner_slot.is_empty() else "noi_mon"
	var main_slot: Dictionary = _lineage_slot(lineage.get("main", null), main_def_rank)
	var outer_slot: Dictionary = _lineage_slot(lineage.get("outer", null), "ngoai_mon")
	for slot in [main_slot, inner_slot, outer_slot]:
		if slot.is_empty():
			continue
		if lineage_rank_order(str(slot.rank)) <= my_rank:
			var tid: String = str(slot.id)
			var tpl: Dictionary = _tech_template(_gd, tid)
			if not tpl.is_empty() and not is_record_npc_forbidden(_gd, tpl) and not bool(tpl.get("forbidden", false)):
				if CongPhap.usable(c, tpl):
					return tid
	return ""


func _pick_lineage_aux_id(c: Character, lineage: Dictionary, want_body: bool) -> String:
	if lineage.is_empty():
		return ""
	var my_rank: int = lineage_rank_order(c.sect_rank)
	if want_body:
		var bslot: Dictionary = _lineage_slot(lineage.get("body", null), "noi_mon")
		if not bslot.is_empty() and lineage_rank_order(str(bslot.rank)) <= my_rank:
			var btid: String = str(bslot.id)
			if not c.techniques.has(btid):
				var btpl: Dictionary = _tech_template(_gd, btid)
				if not btpl.is_empty() and not is_record_npc_forbidden(_gd, btpl) and not bool(btpl.get("forbidden", false)) and CongPhap.usable(c, btpl):
					return btid
	var raw_sec: Variant = lineage.get("secret", [])
	var sec_list: Array = raw_sec as Array if raw_sec is Array else ([raw_sec] if raw_sec != null and str(raw_sec) != "" else [])
	for raw_entry in sec_list:
		var sslot: Dictionary = _lineage_slot(raw_entry, "ngoai_mon")
		if sslot.is_empty() or lineage_rank_order(str(sslot.rank)) > my_rank:
			continue
		var stid: String = str(sslot.id)
		if c.techniques.has(stid):
			continue
		var stpl: Dictionary = _tech_template(_gd, stid)
		if not stpl.is_empty() and not is_record_npc_forbidden(_gd, stpl) and not bool(stpl.get("forbidden", false)) and CongPhap.usable(c, stpl):
			return stid
	return ""


## Selects the best eligible authored technique template matching [param c]'s owned `accepted_variants`
## for [param sect] (up to [param max_tier] and [param tech_kind]). Prefers higher tier `<= max_tier` and
## full variant match, skipping already-known, forbidden, or `npc: false` templates. Returns `""` if none fits.
static func pick_accepted_variant_template(gd: GameData, c: Character, sect: Dictionary, max_tier: int, tech_kind: String, rng: RandomNumberGenerator = null) -> String:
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
	for raw_t in gd.cong_phap_file().get("templates", []):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		if str(t.get("tech_kind", "")) != tech_kind:
			continue
		var t_tier: int = int(t.get("tier", 99))
		if t_tier > max_tier:
			continue
		var tid: String = str(t.get("id", ""))
		if tid == "" or c.techniques.has(tid) or bool(t.get("forbidden", false)) or is_record_npc_forbidden(gd, t):
			continue
		var t_names: Array = Array(t.get("names", []))
		if t_names.is_empty():
			continue
		var all_in_acc: bool = true
		var owned_hits: int = 0
		for n_v in t_names:
			var ns: String = str(n_v)
			if not acc_vars.has(ns):
				all_in_acc = false
				break
			if owned_acc.has(ns):
				owned_hits += 1
		if not all_in_acc or owned_hits <= 0:
			continue
		if not CongPhap.usable(c, t):
			continue
		var full_match: int = 1 if owned_hits == t_names.size() else 0
		if t_tier > best_tier or (t_tier == best_tier and full_match > best_full):
			best_tier = t_tier
			best_full = full_match
			cands = [tid]
		elif t_tier == best_tier and full_match == best_full:
			cands.append(tid)
	if cands.is_empty():
		return ""
	cands.sort()
	if rng != null and cands.size() > 1:
		return str(RngUtils.pick(rng, cands))
	return str(cands[0])


func _learn_techniques(c: Character, rng: RandomNumberGenerator, arch_id: String, exception: String = "") -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var tier_max: int = int(cfg.get("cong_phap_tier_max", 3))
	var layers_per_realm: int = int(cfg.get("tech_layers_per_realm", 3))
	var aux_retries: int = maxi(0, int(cfg.get("aux_retry_attempts", 3)))
	var lineage: Dictionary = _sect_lineage_for(c, exception)
	var sect_rec: Dictionary = _db.get_record("sects", c.sect_id) if (_db != null and c.sect_id != "" and not is_lineage_exempt(c, exception)) else {}
	# Công pháp: prefer rank-eligible sect lineage main method (sects.md Rule 20b), else accepted-variant ladder, else strongest element.
	var lib: float = float(ProvinceBuildings.kind(_gd, "scripture_pavilion").get("tier_per_level", 0.0)) * ProvinceBuildings.sect_hall(_db, c.sect_id, "scripture_pavilion") + float(GreatProjects.sect_scripture_bonus(_gd, _db, c.sect_id).intake_tier_bonus)   # provinces Stage 4 + tang_kinh_cac
	var lin_main_id: String = _pick_lineage_main_id(c, lineage)
	if lin_main_id != "":
		_learn_lineage_template(c, lin_main_id, layers_per_realm, true, false)
	if c.main_tech == "":
		var tier: int = clampi(int(float(c.realm_index) * float(cfg.cong_phap_tier_per_realm) + rng.randf() + lib), 0, tier_max)
		var var_main_id: String = pick_accepted_variant_template(_gd, c, sect_rec, tier, "main", rng)
		if var_main_id != "":
			_learn_lineage_template(c, var_main_id, layers_per_realm, true, false)
		if c.main_tech == "":
			var elems: Array = [c.linh_can.strongest_element()]
			var cp: Dictionary = _items.cong_phap(rng, tier, elems)
			for attempt in aux_retries:
				if cp.is_empty() or not is_record_npc_forbidden(_gd, cp):
					break
				cp = _items.cong_phap(rng, tier, elems)
			if not cp.is_empty() and is_record_npc_forbidden(_gd, cp):
				cp = _items.cong_phap(rng, int(_gd.cong_phap_file().commons_tiers[-1]), elems)
			if not cp.is_empty() and not is_record_npc_forbidden(_gd, cp):
				cp["owner_id"] = c.id
				_db.add("items", cp)
				CongPhap.learn(c, cp)
				c.main_tech = str(cp.tech_id)
				# NPC Build Generation sets layers to fit the realm (cong-phap.md rule 19; Formula F2).
				c.techniques[c.main_tech]["layer"] = clampi(layers_per_realm * (c.realm_index + 1), 1, int(cp.layers))
	# Auxiliary slots (rule 6; AC-CP-42: at most 2): prefer sect lineage body/secret arts, else accepted-variant secret, else roll secret/body.
	var aux_by_realm: Array = cfg.get("aux_techniques_by_realm", [0])
	var n_aux: int = mini(int(aux_by_realm[mini(c.realm_index, aux_by_realm.size() - 1)]), c.aux_tech.size())
	var own: Array = c.linh_can.elements.keys()
	for i in n_aux:
		var body: bool = Array(cfg.get("aux_body_archetypes", [])).has(arch_id)
		var lin_aux_id: String = _pick_lineage_aux_id(c, lineage, body)
		if lin_aux_id != "":
			var learned_id: String = _learn_lineage_template(c, lin_aux_id, layers_per_realm, false, false)
			if learned_id != "":
				c.aux_tech[i] = learned_id
				continue
		var t_aux: int = clampi(int(float(c.realm_index) * float(cfg.cong_phap_tier_per_realm) + rng.randf() + lib), 0, tier_max)
		if not body:
			var var_aux_id: String = pick_accepted_variant_template(_gd, c, sect_rec, t_aux, "secret", rng)
			if var_aux_id != "":
				var v_learned_id: String = _learn_lineage_template(c, var_aux_id, layers_per_realm, false, false)
				if v_learned_id != "":
					c.aux_tech[i] = v_learned_id
					continue
		var names: Array = [] if body or own.is_empty() else [str(RngUtils.pick(rng, own))]
		var kind_aux: String = "body" if body else "secret"
		var aux: Dictionary = _items.cong_phap(rng, t_aux, names, "", {"kind": kind_aux})
		# an authored template already known or npc-forbidden: a few more picks, then a generated common of the top common tier
		for attempt in aux_retries:
			if aux.is_empty() or (not c.techniques.has(str(aux.tech_id)) and not is_record_npc_forbidden(_gd, aux)):
				break
			aux = _items.cong_phap(rng, t_aux, names, "", {"kind": kind_aux})
		if not aux.is_empty() and (c.techniques.has(str(aux.tech_id)) or is_record_npc_forbidden(_gd, aux)):
			aux = _items.cong_phap(rng, int(_gd.cong_phap_file().commons_tiers[-1]), names, "", {"kind": kind_aux})
		if aux.is_empty() or c.techniques.has(str(aux.tech_id)) or is_record_npc_forbidden(_gd, aux):
			continue
		aux["owner_id"] = c.id
		_db.add("items", aux)
		CongPhap.learn(c, aux)
		c.aux_tech[i] = str(aux.tech_id)
		c.techniques[str(aux.tech_id)]["layer"] = clampi(layers_per_realm * (c.realm_index + 1), 1, int(aux.layers))


func _equip_build(c: Character, rng: RandomNumberGenerator, arch_id: String) -> StatSheet:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var arch: Dictionary = _gd.archetype(arch_id)
	var grade_cap_base: int = int(cfg.get("artifact_grade_cap_base", 1))
	var grade_cap_max: int = int(cfg.get("artifact_grade_cap_max", 4))
	# Pháp bảo, equipped while a slot is free (item-database.md rule 11; runs strictly after _allocate_tree).
	var count: int = mini(int(cfg.artifacts_base) + c.realm_index * int(cfg.artifacts_per_realm), int(cfg.artifacts_max))
	var bases: Array = arch.get("artifact_bases", [])
	var pre_sheet: StatSheet = null
	var eq_cfg: Dictionary = _gd.artifacts_file().equip
	var base_slots: Dictionary = eq_cfg.base_slots
	var slot_roles: Dictionary = eq_cfg.slot_roles
	var base_names: Array = base_slots.keys()
	var by_realm: Array = eq_cfg.extra_slots_by_realm
	var realm_extra: int = int(by_realm[clampi(c.realm_index, 0, by_realm.size() - 1)])
	var slot_risk: Dictionary = _slot_risk_check(_gd, _tree, c, {})
	var no_neg_slots: bool = not bool(slot_risk["has_neg"])
	var has_single_risk: bool = bool(slot_risk["has_single"])
	var extra_used: int = 0
	var used_base := {}
	for i in count:
		var base_id: String = str(RngUtils.pick(rng, bases)) if not bases.is_empty() else ""
		var grade: int = _items.roll_grade(rng, mini(grade_cap_base + c.realm_index, grade_cap_max))
		var elem: String = c.linh_can.strongest_element() if rng.randf() < float(cfg.artifact_root_element_chance) else "none"
		var art: Dictionary = _items.artifact(rng, c.realm_index, grade, elem, base_id)
		art["owner_id"] = c.id
		var aid: String = _db.add("items", art)
		var slot: String = ""
		for bslot in base_names:
			var bsn: String = str(bslot)
			if int(used_base.get(bsn, 0)) < int(base_slots[bslot]) and _art_fits_base_slot(_gd, slot_roles, art, bsn):
				slot = bsn
				used_base[bsn] = int(used_base.get(bsn, 0)) + 1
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


func _allocate_tree(c: Character, rng: RandomNumberGenerator, arch_id: String, budget_ms_override: float = NAN, exception: String = "") -> void:
	var start: int = _tree.npc_start(c.linh_can, _gd)
	c.tree_nodes = [start] if start >= 0 else []
	var pts_total: int = tree_points_for(c.realm_index, c.stage)
	var split: Dictionary = DaoWay.npc_point_split(c, _gd, pts_total)
	c.tree_points = int(split.map_points)
	if c.tree_points <= 0:
		return
	var lineage: Dictionary = _sect_lineage_for(c, exception)
	if not lineage.is_empty():
		var route: Array = Array(lineage.get("tree_route", []))
		if not route.is_empty():
			open_tree_targets(c, _gd, _tree, route)
	if c.tree_points <= 0:
		_allocate_masteries(c, _gd, _tree)
		return
	var focus: Array = _gd.archetype(arch_id).get("tree_focus", []).duplicate()
	if focus.is_empty():
		focus = [c.linh_can.strongest_element()]
	allocate(c, rng, focus, {}, budget_ms_override)
	_allocate_masteries(c, _gd, _tree)


## Gated deterministic NPC Đạo Đồ Cluster Mastery allocator (Expansion 3 Lane M3).
## Strictly respects `dao_do_masteries.json["npc_use"]`: while `false`, exits immediately with zero
## RNG draws and zero NPC/cast mutations (protecting `cast_ratings.json` and R4 ladder headroom).
## When `true`, deterministically allocates up to `min(npc_budget_by_realm[peak_realm], points_total)`
## masteries across unlocked clusters using keyed `RngUtils.stable_hash` tie-breaks (0 shared RNG draws).
static func _allocate_masteries(c: Character, gd: GameData, tree: DaoDoTree) -> void:
	if c == null or c.is_player or c.is_beast or gd == null or tree == null:
		return
	if not DaoDoMastery.npc_use(gd):
		return
	var npc_curve: Array = DaoDoMastery.npc_budget_by_realm(gd)
	if npc_curve.is_empty():
		return
	var r_idx: int = clampi(DaoDoMastery.peak_realm(c, gd), 0, npc_curve.size() - 1)
	var npc_cap: int = maxi(0, int(npc_curve[r_idx]))
	var total_cap: int = mini(npc_cap, DaoDoMastery.points_total(c, gd))
	var slots_left: int = maxi(0, total_cap - DaoDoMastery.points_spent(c))
	if slots_left <= 0:
		return
	var unlocked: Array[int] = DaoDoMastery.unlocked_clusters(c, tree)
	if unlocked.is_empty():
		return
	var opened_in_cluster: Dictionary = {}
	for raw_nid in c.tree_nodes:
		var nd: Dictionary = tree.node(int(raw_nid))
		if nd.has("cluster") and nd["cluster"] != null:
			var ncid: int = int(nd["cluster"])
			opened_in_cluster[ncid] = int(opened_in_cluster.get(ncid, 0)) + 1
	var focus: Array = gd.archetype(c.archetype).get("tree_focus", []).duplicate()
	if focus.is_empty() and c.linh_can != null:
		var strong: String = c.linh_can.strongest_element()
		if strong != "":
			focus = [strong]
	var focus_groups: Dictionary = {}
	for f_v in focus:
		var f: String = str(f_v)
		match f:
			"hoa": focus_groups["fire_offense"] = true
			"thuy", "bang": focus_groups["water_ice"] = true
			"moc", "phong": focus_groups["wood_wind"] = true
			"tho": focus_groups["earth_weight"] = true
			"kim": focus_groups["metal_blade"] = true
			"loi", "quang", "am", "hon_don": focus_groups["variant_chaos"] = true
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
			var score: float = g_score
			var amp_pct: float = float(opt.get("cluster_amp_pct", 0.0))
			if amp_pct > 0.0:
				score += minf(2.5, float(inv_n) * 0.45)
			var mods_v: Variant = opt.get("mods", null)
			if mods_v is Array:
				for raw_m in mods_v as Array:
					if raw_m is Dictionary:
						var st: String = str((raw_m as Dictionary).get("stat", ""))
						if _is_combat_mastery_stat(st):
							score += 0.8
			var tie: int = RngUtils.stable_hash("npc_mastery:%s:%d:%s" % [c.id, cid, mid])
			cands.append({"cluster_id": cid, "mastery_id": mid, "score": score, "tie": tie})
	if cands.is_empty():
		return
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if not is_equal_approx(sa, sb):
			return sa > sb
		var ta: int = int(a["tie"])
		var tb: int = int(b["tie"])
		if ta != tb:
			return ta < tb
		var ca: int = int(a["cluster_id"])
		var cb: int = int(b["cluster_id"])
		return ca < cb if ca != cb else str(a["mastery_id"]) < str(b["mastery_id"])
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
		if sim.has(ckey):
			continue
		var chk: Dictionary = DaoDoMastery.can_allocate(c, gd, tree, cid, mid, sim)
		if bool(chk.get("ok", false)):
			sim[ckey] = mid
			picks[ckey] = mid
	if not picks.is_empty():
		DaoDoMastery.apply_masteries(c, gd, tree, picks)


static func _mastery_group_priority(gid: String, focus_groups: Dictionary, arch_id: String, has_companions: bool) -> float:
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


static func _is_combat_mastery_stat(stat: String) -> bool:
	match stat:
		"khi_huyet_pct", "defense_pct", "linh_luc_pct", "health_regen_pct", "health_regen_inc_pct", \
		"linh_luc_regen_pct", "linh_luc_regen_inc_pct", "attack_pct", "crit_damage_pct", "crit_chance_pct", \
		"art_speed_pct", "basic_speed_pct", "art_cost_pct", "resist_pct", "resist_pen_pct", "pierce_pct", \
		"body_shield_pct", "ward_efficiency_pct", "artifact_power_pct", "artifact_defense_pct", "artifact_slots", \
		"leech_health_pct", "leech_linh_luc_pct", "stack_grant", "stack_effect_pct", "than_thuc_pct", "soul_res_pct":
			return true
		_:
			return false


## Computes the deterministic pre-jitter frontier score for Đạo Đồ node [param node_id] under [param c] and [param focus]
## (npc-builds.md Formula F3: kind_score * focus_weight * node_scale).
func score_tree_node(c: Character, node_id: int, focus: Array) -> float:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var nd: Dictionary = _tree.node(node_id)
	if nd.is_empty():
		return 0.0
	var s: float = float(cfg.tree_kind_scores.get(str(nd.kind), 1.0))
	var ak: int = int(nd.get("area_kind", DaoDoTree.AREA_EXACT))
	var area_ids: Array = Array(nd.get("area_ids", []))
	var matched: bool = (ak == DaoDoTree.AREA_CHAOS and focus.has(DaoDoTree.CHAOS))
	if not matched:
		var grants: Dictionary = nd.get("grants", {})
		for f in focus:
			if area_ids.has(f) or grants.has(f):
				matched = true
				break
	if matched:
		s *= float(cfg.tree_focus_weight)
	return s * _tree.node_scale(node_id, c.linh_can, _gd)


## Đạo Đồ rule 5 (Computational budget; npc-builds.md Rules 5a-d, Formula F3): spends [param c]'s points greedily
## from its open nodes. Every reachable node is scored once when first seen: its kind's `tree_kind_scores` entry,
## times `tree_focus_weight` when it lies in a land of [param focus] (including `AREA_CHAOS` when `hon_don` is in
## focus, or a road granting a focus id), times `DaoDoTree.node_scale` (cached per area key and invalidated on any
## road purity grant or Chaos gate flip), plus a jitter draw scaled by `tree_score_jitter`. Gated Chaos nodes are
## parked as IDs only and scored lazily upon unparking. Nodes below `cap_realm_min`, `npc: false` Effects, and
## mutually exclusive Capabilities (#16/#17) are permanently skipped. Enforces deterministic `tree_alloc_max_pops`
## and optional wall-clock `tree_alloc_budget_ms` (disabled when `<= 0.0`, or overridden via [param budget_ms_override]).
## [param stats] gets {pushes, pops, scans, budget_exceeded} (AC-KMD-55: no rescan of the frontier per point).
func allocate(c: Character, rng: RandomNumberGenerator, focus: Array, stats: Dictionary = {}, budget_ms_override: float = NAN) -> void:
	if not force_gdscript_allocator and _NativeDaoDoAllocator.is_available():
		if _NativeDaoDoAllocator.allocate(_gd, _tree, c, rng, focus, stats, budget_ms_override):
			if bool(stats.get("budget_exceeded", false)):
				alloc_timeout_count += 1
			_allocate_masteries(c, _gd, _tree)
			return
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var scores: Dictionary = cfg.tree_kind_scores
	var focus_w: float = float(cfg.tree_focus_weight)
	var jitter: float = float(cfg.get("tree_score_jitter", 0.5))
	var budget_ms: float = float(cfg.get("tree_alloc_budget_ms", 50.0)) if is_nan(budget_ms_override) else budget_ms_override
	var use_wall_budget: bool = budget_ms > 0.0
	var budget_usec: int = int(budget_ms * 1000.0) if use_wall_budget else 0
	var max_pops: int = maxi(0, int(cfg.get("tree_alloc_max_pops", 2000)))
	var start_usec: int = Time.get_ticks_usec() if use_wall_budget else 0
	var rmin: int = int(_gd.tree_config().cap_realm_min)
	var eff_lib: Dictionary = _gd.file("combat_effects").get("effects", {})
	var has_chaos_focus: bool = focus.has(DaoDoTree.CHAOS)
	var st := {"gate": _tree.gate_open(c.linh_can, _gd)}   # a lambda captures locals by value: shared state
	var ranked: Array = []
	var parked: Array = []   # node IDs only; scored lazily when st.gate flips true
	var seen: Dictionary = {}
	var scales: Dictionary = {}   # "%d|%s" % [area_kind, str(area_ids)] -> float
	stats["pushes"] = 0
	stats["pops"] = 0
	stats["scans"] = 0
	stats["budget_exceeded"] = false
	for a in c.tree_nodes:
		seen[int(a)] = true
	var score_node := func(nb: int, nd: Dictionary) -> float:
		var s: float = float(scores.get(str(nd.kind), 1.0))
		var ak: int = int(nd.get("area_kind", DaoDoTree.AREA_EXACT))
		var area_ids: Array = Array(nd.get("area_ids", []))
		var matched_focus: bool = (ak == DaoDoTree.AREA_CHAOS and has_chaos_focus)
		if not matched_focus:
			var grants: Dictionary = nd.get("grants", {})
			for f in focus:
				if area_ids.has(f) or grants.has(f):
					matched_focus = true
					break
		if matched_focus:
			s *= focus_w
		var skey: String = "%d|%s" % [ak, str(area_ids)]
		var mult: float
		if scales.has(skey):
			mult = float(scales[skey])
		else:
			mult = _tree.node_scale(nb, c.linh_can, _gd)
			scales[skey] = mult
		s *= mult
		s += rng.randf() * jitter
		return s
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
			if nd.has("cap"):
				var cap_id: int = int(nd.cap)
				if cap_id > 0:
					if c.realm_index < rmin:
						continue
					if is_cap_incompatible(_gd, c, cap_id):
						continue
			if nd.has("effect"):
				var ef_name: String = str(nd.effect)
				if ef_name != "" and _is_effect_forbidden_in(eff_lib, ef_name):
					continue
			if bool(nd.gated) and not bool(st.gate):
				parked.append(nb)
			else:
				push.call(nb, score_node.call(nb, nd))
	for a in c.tree_nodes.duplicate():
		see.call(int(a))
	var pops: int = 0
	while c.tree_points > 0 and not ranked.is_empty():
		if (max_pops > 0 and pops >= max_pops) or (use_wall_budget and Time.get_ticks_usec() - start_usec >= budget_usec):
			stats["budget_exceeded"] = true
			alloc_timeout_count += 1
			break
		var best: int = int(ranked.pop_back()[1])
		var bnd: Dictionary = _tree.node(best)
		if bnd.has("cap"):
			var bcap: int = int(bnd.cap)
			if bcap > 0 and is_cap_incompatible(_gd, c, bcap):
				continue
		if bnd.has("effect"):
			var bef: String = str(bnd.effect)
			if bef != "" and _is_effect_forbidden_in(eff_lib, bef):
				continue
		pops += 1
		stats.pops = pops
		var res: Dictionary = _tree.open_node(c, best, _gd)
		var road_grants: Dictionary = res.get("road", {})
		var flipped_gate: bool = not bool(st.gate) and not road_grants.is_empty() and _tree.gate_open(c.linh_can, _gd)
		if flipped_gate:
			st.gate = true
		if not road_grants.is_empty() or flipped_gate:
			scales.clear()
		if flipped_gate:
			for p_nid in parked:
				var p_id: int = int(p_nid)
				var pnd: Dictionary = _tree.node(p_id)
				if pnd.has("cap"):
					var pcap: int = int(pnd.cap)
					if pcap > 0 and is_cap_incompatible(_gd, c, pcap):
						continue
				if pnd.has("effect"):
					var pef: String = str(pnd.effect)
					if pef != "" and _is_effect_forbidden_in(eff_lib, pef):
						continue
				push.call(p_id, score_node.call(p_id, pnd))
			parked.clear()
		see.call(best)
	_allocate_masteries(c, _gd, _tree)


func _train_skills(c: Character, rng: RandomNumberGenerator, arch_id: String) -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var arch_skill: String = str(cfg.get("archetype_skills", {}).get(arch_id, ""))
	var calling_map: Dictionary = cfg.get("calling_skills", _DEFAULT_CALLING_SKILLS)
	var calling_id: String = str(c.npc_traits.get("calling", ""))
	var call_skill: String = str(calling_map.get(calling_id, ""))
	var triggered: Array = []   # Array of [skill_id, synergy_bonus]
	if arch_skill != "" and arch_skill == call_skill:
		triggered.append([arch_skill, 1])
	else:
		if arch_skill != "":
			triggered.append([arch_skill, 0])
		if call_skill != "":
			triggered.append([call_skill, 0])
	if triggered.is_empty():
		return
	var jitter_max: int = maxi(0, int(cfg.get("skill_level_jitter_max", 1)))
	var lv_min: int = int(cfg.get("skill_level_min", 1))
	var lv_max: int = maxi(lv_min, int(cfg.get("skill_level_max", 9)))
	var base_lv: int = int(cfg.skill_level_base)
	var per_realm: int = int(cfg.skill_level_per_realm)
	for entry in triggered:
		var sk: String = str(entry[0])
		var syn: int = int(entry[1])
		var level: int = clampi(base_lv + c.realm_index * per_realm + rng.randi_range(0, jitter_max) + syn, lv_min, lv_max)
		if level > c.skill_level(sk):
			c.skills[sk] = {"level": level, "xp": 0.0}


# --- Zero-Write Two-Field Lazy Natal Nourishment (npc-builds.md Rule 7, Formula F5, AC-NB-15) ----------------------

## Evaluates effective Natal nourishment seasons for a [Character] or people record [Dictionary] at absolute season
## [param now_season] with zero WorldDB writes (npc-builds.md Rule 7 & Formula F5, AC-NB-15).
## Returns `0` when unbound, paused, or (for lazy NPCs) `natal_anchor_season < 0` with no ticked `natal_seasons`.
## Clamps corrupted `now_season < natal_anchor_season` delta safely to `0`.
static func natal_seasons_eff(rec_or_c: Variant, now_season: int) -> int:
	if rec_or_c == null:
		return 0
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
		for raw_cap in Array(d.get("capabilities", [])):
			if int(raw_cap) == 3:
				has_cap3 = true
				break
	else:
		return 0
	if nid == "" or paused:
		return 0
	if is_player_v:
		return ticked
	if anchor >= 0:
		var cap3_mult: int = 2 if has_cap3 else 1
		return base_s + maxi(0, now_season - anchor) * cap3_mult
	# Fallback for legacy/manual NPC records that populate ticked natal_seasons without lazy fields.
	if ticked > 0 and base_s == 0:
		return ticked
	return 0


## Evaluates live uncapped Natal Treasure combat multiplier (`1.0 + natal_k * sqrt(eff / spy) / 100`) at
## [param now_season] for both player (ticked) and Core Formation+ NPCs (two-field lazy; npc-builds.md F5).
static func natal_mult(gd: GameData, c: Character, now_season: int) -> float:
	if gd == null or c == null or c.natal_item_id == "" or c.natal_paused:
		return 1.0
	var eff: int = natal_seasons_eff(c, now_season)
	return Refinery.natal_mult_for_seasons(gd, eff)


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
static func pick_natal_target(c: Character, gd: GameData, db: WorldDB, tree: DaoDoTree = null, sheet: StatSheet = null) -> String:
	if c == null or gd == null or db == null:
		return ""
	if c.is_beast or c.is_player or not c.alive or c.realm_index < 2 or c.equipped.is_empty():
		return ""
	var used_ids: Array
	if sheet == null:
		var bs: Dictionary = _assign_base_slots_fast(c.equipped, c.equip_slots, gd, db)
		var extra_n: int = int(bs.extra_count)
		var by_realm: Array = gd.artifacts_file().equip.extra_slots_by_realm
		var realm_extra: int = int(by_realm[clampi(c.realm_index, 0, by_realm.size() - 1)])
		var fast_ok: bool = extra_n == 0
		if not fast_ok and extra_n <= realm_extra:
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
			var sh_fb: StatSheet = StatSheet.build_combat(c, gd, db, tree)
			used_ids = Array(CombatPower.controlled(c, gd, db, sh_fb).get("used", []))
	else:
		used_ids = Array(CombatPower.controlled(c, gd, db, sheet).get("used", []))
	var weapons: Array = []
	var others: Array = []
	for raw_iid in used_ids:
		var iid: String = str(raw_iid)
		var it: Dictionary = db.get_record("items", iid)
		if it.is_empty() or str(it.get("kind", "")) != "artifact":
			continue
		var atk: float = float(it.get("attack", 0.0))
		var dfn: float = float(it.get("defense", 0.0))
		if atk <= 0.0 and dfn <= 0.0:
			continue   # strictly exclude 0/0 jewellery (nhan / ngoc_boi)
		var named_id: String = str(it.get("named", ""))
		var cat: int = 2 if bool(it.get("unique", false)) else (1 if named_id != "" else 0)
		var entry := {
			"id": iid,
			"cat": cat,
			"tier": int(it.get("tier", 0)),
			"grade": int(it.get("grade", 0)),
			"stat_sum": atk + dfn,
			"eq_idx": c.equipped.find(iid),
		}
		if EquipSlots.roles(gd, it).has("weapon"):
			weapons.append(entry)
		else:
			others.append(entry)
	var pool: Array = weapons if not weapons.is_empty() else others
	if pool.is_empty():
		return ""
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.cat) != int(b.cat):
			return int(a.cat) > int(b.cat)
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		if int(a.grade) != int(b.grade):
			return int(a.grade) > int(b.grade)
		if int(a.cat) == 0 and not is_equal_approx(float(a.stat_sum), float(b.stat_sum)):
			return float(a.stat_sum) > float(b.stat_sum)
		return int(a.eq_idx) < int(b.eq_idx))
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
	if target == "":
		c.natal_item_id = ""
		c.natal_seasons = 0
		c.natal_base_seasons = 0
		c.natal_anchor_season = -1
		c.natal_paused = false
		return
	c.natal_item_id = target
	c.natal_seasons = 0
	c.natal_paused = false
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
	var cap3_mult: int = 2 if c.has_capability(3) else 1
	c.natal_base_seasons = maxi(0, tenure_seasons * cap3_mult)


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
	if rec.is_empty() or not bool(rec.get("alive", false)) \
			or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
		return false
	var realm_idx: int = int(rec.get("realm_index", 0))
	if realm_idx < 2:
		return false
	var nid: String = str(rec.get("natal_item_id", ""))
	if nid == "":
		return false
	var item: Dictionary = db.get_record("items", nid)
	var eq_v: Variant = rec.get("equipped")
	var eq: Array = eq_v as Array if eq_v is Array else []
	if item.is_empty() or item.has("destroyed_year") or str(item.get("owner_id", "")) != pid or not eq.has(nid):
		clear_natal_bond(rec)
		return true
	var es_v: Variant = rec.get("equip_slots")
	var es: Dictionary = es_v as Dictionary if es_v is Dictionary else {}
	var bs: Dictionary = _assign_base_slots_fast(eq, es, gd, db)
	var slot_of_fast: Dictionary = bs.slot_of as Dictionary
	var placed: String = str(slot_of_fast.get(nid, ""))
	var should_pause: bool = false
	var resolved_fast: bool = false
	if placed != "" and placed != EquipSlots.EXTRA:
		should_pause = false
		resolved_fast = true
	elif placed == EquipSlots.EXTRA:
		var by_realm: Array = gd.artifacts_file().equip.extra_slots_by_realm
		var realm_extra: int = int(by_realm[clampi(realm_idx, 0, by_realm.size() - 1)])
		if realm_extra >= 1:
			var risk: Dictionary = _slot_risk_check(gd, tree, rec, bs.arts as Dictionary)
			if not bool(risk.has_neg):
				# EquipSlots.assign places natal_item_id at extra_pool[0], so limit >= 1 guarantees slotted.
				should_pause = false
				resolved_fast = true
	if not resolved_fast:
		var c := Character.from_dict(rec)
		var eff_tree: DaoDoTree = tree if tree != null else (DaoDoTree.load_map(gd) if not c.tree_nodes.is_empty() else null)
		var sh: StatSheet = StatSheet.build_combat(c, gd, db, eff_tree)
		var slots: Dictionary = EquipSlots.assign(c, gd, db, sh)
		var slot_of: Dictionary = slots.slot_of
		var unslotted: Array = slots.unslotted
		var in_extra: bool = str(slot_of.get(nid, "")) == EquipSlots.EXTRA
		should_pause = (not slot_of.has(nid)) or unslotted.has(nid) or (in_extra and int(slots.limit) <= 0)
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
	if _db != null and _db.has_record("world", "w_meta"):
		return str(_db.get_record("world", "w_meta").get("seed", ""))
	return ""


func _focus_of(c: Character) -> Array:
	var focus: Array = _gd.archetype(c.archetype).get("tree_focus", []).duplicate()
	if focus.is_empty():
		var strongest: String = c.linh_can.strongest_element()
		if strongest != "":
			focus = [strongest]
	return focus


## Selective in-place write-back of strictly `#24`-owned build keys onto [param rec] before `_db.put("people", rec)`.
## Preserves fractional float `rec["linh_thach"]` (Formula H `MoneyLedger` conservation) and every foreign/Phase-B
## field (`joined_season`, `flags`, `abode`, `abode_slot`, `family_id`, `insect_colonies`, `beasts`, etc.) verbatim.
func _write_build_fields(rec: Dictionary, c: Character, update_power: bool, extra_fields: Dictionary = {}, sheet_hint: StatSheet = null) -> void:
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
	for ek in extra_fields:
		rec[ek] = extra_fields[ek]
	if update_power:
		rec["power"] = _power_and_cache(c, rec, sheet_hint)
	elif _db != null:
		_db_power_cache(_db).erase(str(rec.get("id", "")))


func _advance_slotted_techniques(c: Character) -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var layers_per_realm: int = int(cfg.get("tech_layers_per_realm", 3))
	var seen := {}
	var slotted: Array = [c.main_tech, c.second_tech]
	slotted.append_array(c.aux_tech)
	for raw_k in slotted:
		var tk: String = str(raw_k)
		if tk == "" or seen.has(tk):
			continue
		seen[tk] = true
		var entry_v: Variant = c.techniques.get(tk, null)
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		var def_v: Variant = entry.get("def", {})
		var def_layers: int = maxi(1, int((def_v as Dictionary).get("layers", 1))) if def_v is Dictionary else 1
		var cap: int = clampi(layers_per_realm * (c.realm_index + 1), 1, def_layers)
		var cur: int = int(entry.get("layer", 1))
		if cur < cap:
			entry["layer"] = mini(cur + 1, cap)


func _apply_stage_up_steps(
	c: Character,
	rec: Dictionary,
	step_rng: RandomNumberGenerator,
	now_season: int,
	budget_ms_override: float,
	extra_fields: Dictionary,
	had_way_before: bool = true
) -> int:
	var had_cap3: bool = c.has_capability(3)
	var new_level: int = _stage_first_level_fast(c.realm_index, c.stage)
	c.level = new_level
	var delta_pts: int = 0
	if new_level > c.level_peak:
		var new_total: int = _points_total_fast(new_level)
		var prev_total: int = _points_total_fast(c.level_peak)
		var new_map: int = int(DaoWay.npc_point_split(c, _gd, new_total).map_points)
		var prev_map: int = int(DaoWay.npc_point_split(c, _gd, prev_total).map_points) if had_way_before else prev_total
		delta_pts = maxi(0, new_map - prev_map)
		c.tree_points += delta_pts
		c.level_peak = new_level
	if c.tree_points > 0 and _tree != null:
		if c.tree_nodes.is_empty():
			var start_nid: int = _tree.npc_start(c.linh_can, _gd)
			if start_nid >= 0:
				c.tree_nodes = [start_nid]
		if not c.tree_nodes.is_empty():
			allocate(c, step_rng, _focus_of(c), {}, budget_ms_override)
	_allocate_masteries(c, _gd, _tree)
	# Mid-life Cap #3 Natal tenure banking (npc-builds.md Rule 6a step 3 & Rule 7):
	# bank prior 1x tenure and reset natal_anchor_season = now_season so only future seasons accrue at 2x (zero retroactive doubling).
	if not had_cap3 and c.has_capability(3) and c.natal_item_id != "" and not c.natal_paused and c.natal_anchor_season >= 0:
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
	var arch_id: String = str(rec.get("archetype", "tan_tu"))
	var cached: Variant = _arch_focus_packed.get(arch_id)
	if cached is PackedStringArray:
		var pc: PackedStringArray = cached as PackedStringArray
		if not pc.is_empty():
			return pc
	else:
		var raw_f: Array = _gd.archetype(arch_id).get("tree_focus", [])
		var packed := PackedStringArray()
		for f in raw_f:
			if f is String or f is StringName:
				packed.append(String(f))
		_arch_focus_packed[arch_id] = packed
		if not packed.is_empty():
			return packed
	var lc_v: Variant = rec.get("linh_can", null)
	if not (lc_v is Dictionary):
		return PackedStringArray()
	var lc: Dictionary = lc_v as Dictionary
	var els_v: Variant = lc.get("elements", null)
	if not (els_v is Dictionary) or (els_v as Dictionary).is_empty():
		return PackedStringArray()
	var els: Dictionary = els_v as Dictionary
	var road_v: Variant = lc.get("road", null)
	var road: Dictionary = road_v as Dictionary if road_v is Dictionary else {}
	var best: String = ""
	var best_p: float = -1.0
	for e in els.keys():
		var es: String = str(e)
		var p: float = float(els[e]) + float(road.get(es, 0.0))
		if p > best_p:
			best_p = p
			best = es
	if best == "":
		return PackedStringArray()
	return PackedStringArray([best])


static func _advance_one_tech_rec(techs: Dictionary, tk: String, cap_base: int) -> void:
	var entry_v: Variant = techs.get(tk)
	if not (entry_v is Dictionary):
		return
	var entry: Dictionary = entry_v as Dictionary
	var def_v: Variant = entry.get("def")
	var def_layers: int = maxi(1, int((def_v as Dictionary).get("layers", 1))) if def_v is Dictionary else 1
	var cap: int = mini(cap_base, def_layers)
	if cap < 1:
		cap = 1
	var cur: int = int(entry.get("layer", 1))
	if cur < cap:
		entry["layer"] = mini(cur + 1, cap)


func _advance_slotted_techniques_rec(rec: Dictionary, realm_index: int) -> void:
	var techs_v: Variant = rec.get("techniques")
	if not (techs_v is Dictionary) or (techs_v as Dictionary).is_empty():
		return
	var techs: Dictionary = techs_v as Dictionary
	if _layers_per_realm < 0:
		_layers_per_realm = int(_gd.world_gen().npc_builds.get("tech_layers_per_realm", 3))
	var cap_base: int = _layers_per_realm * (realm_index + 1)
	var mt_v: Variant = rec.get("main_tech")
	var mt: String = mt_v if mt_v is String else ("" if mt_v == null else str(mt_v))
	if mt != "":
		_advance_one_tech_rec(techs, mt, cap_base)
	var st_v: Variant = rec.get("second_tech")
	var st: String = st_v if st_v is String else ("" if st_v == null else str(st_v))
	if st != "" and st != mt:
		_advance_one_tech_rec(techs, st, cap_base)
	var aux_v: Variant = rec.get("aux_tech")
	if aux_v is Array:
		var aux: Array = aux_v as Array
		var prev_a: String = ""
		for ax in aux:
			if ax == null:
				continue
			var aks: String = ax if ax is String else str(ax)
			if aks != "" and aks != mt and aks != st and aks != prev_a:
				_advance_one_tech_rec(techs, aks, cap_base)
				prev_a = aks


func _ensure_native_handles() -> bool:
	if not _native_ready:
		_native_core = _NativeDaoDoAllocator.get_allocator()
		if _native_core == null:
			return false
		_native_graph = _NativeDaoDoAllocator.pack_graph_cached(_tree)
		if _native_graph == null:
			return false
		_native_cfg = _NativeDaoDoAllocator.pack_config_cached(_gd)
		if _native_cfg == null:
			return false
		if _gd.is_frozen():
			_native_ready = true
	return true


## Dynamically advances a non-beast, non-player NPC's build upon a within-realm stage-up
## (`stage -> stage + 1`; npc-builds.md Rule 6a, Formula F4, AC-NB-10).
## Allocates incremental Đạo Đồ points (`Δpts = max(0, points_total(new_level) - points_total(level_peak))`)
## on isolated keyed stream `"%s:npc_grow:%s:%d:%d"` (`0` `session.rng` draws), advances slotted techniques
## by `+1` layer up to realm cap, and commits strictly `#24`-owned build keys via selective in-place write-back
## preserving fractional float `linh_thach` and all foreign/Phase-B WorldDB fields.
## Returns `{ok, delta_points, level_peak}` (or `{ok: false}` if skipped/missing).
func on_stage_up(
	person_id: String,
	game_seed: String,
	now_season: int,
	update_power: bool = true,
	budget_ms_override: float = NAN,
	rec_opt: Variant = null
) -> Dictionary:
	if _db == null or person_id == "":
		return {"ok": false}
	var rec: Dictionary = rec_opt as Dictionary if rec_opt is Dictionary else _db.get_record("people", person_id)
	if rec.is_empty() or not bool(rec.get("alive", true)) \
			or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
		return {"ok": false}
	var wu_init_v: Variant = rec.get("ways_unlocked", null)
	var had_way_init: bool = wu_init_v is Array and not (wu_init_v as Array).is_empty()
	var diag_v: Variant = rec.get("diagram", null)
	var has_diag: bool = diag_v is Dictionary and not (diag_v as Dictionary).is_empty()
	var track_diag: bool = _gd != null and _gd.registry != null and _gd.registry.has_file(Diagrams.FILE) \
			and (bool(Diagrams.cfg(_gd).get("npc_use", false)) or has_diag)
	var track_mastery: bool = false
	if DaoDoMastery.npc_use(_gd):
		var m_curve: Array = DaoDoMastery.npc_budget_by_realm(_gd)
		if not m_curve.is_empty():
			var rec_r: int = int(rec.get("realm_index", 0))
			var peak_lv: int = maxi(1, int(rec.get("level_peak", int(rec.get("level", 1)))))
			var peak_r: int = Ladder.realm_of_level(_gd, peak_lv) if (_gd != null and _gd.registry != null and _gd.registry.has_file("cultivation_realms")) else rec_r
			var eff_r: int = clampi(maxi(rec_r, peak_r), 0, m_curve.size() - 1)
			var m_cap: int = maxi(0, int(m_curve[eff_r]))
			if m_cap > 0:
				var m_v: Variant = rec.get("dao_do_masteries", null)
				var cur_m: int = (m_v as Dictionary).size() if m_v is Dictionary else 0
				track_mastery = cur_m < m_cap
	# In-place native fast path: zero Character.from_dict(), zero deep copies of unchanged fields, zero _db.put().
	if not track_diag and not track_mastery and not force_gdscript_allocator and _tree != null \
			and rec.has("linh_can") and rec.has("tree_nodes") and rec.has("capabilities") \
			and rec.has("techniques") and rec.has("tree_baseline") and _ensure_native_handles():
		var realm_index: int = int(rec.get("realm_index", 0))
		var stage: int = int(rec.get("stage", 0))
		if realm_index >= 2 and not had_way_init:
			var sd_f_v: Variant = rec.get("scripted_dao", null)
			if sd_f_v is Dictionary and not (sd_f_v as Dictionary).is_empty():
				var st_year_f: int = now_season / 4 if now_season > 0 else 0
				var st_season_f: int = now_season % 4 if now_season > 0 else 0
				DaoWay.try_awaken_scripted_rec(rec, _gd, _db, st_year_f, st_season_f, false)
		var old_level: int = int(rec.get("level", 1))
		var level_peak: int = int(rec.get("level_peak", old_level))
		var new_level: int = _stage_first_level_fast(realm_index, stage)
		var delta_pts: int = 0
		var old_tp: int = int(rec.get("tree_points", 0))
		var new_tp: int = old_tp
		if new_level > level_peak:
			var new_total_f: int = _points_total_fast(new_level)
			var prev_total_f: int = _points_total_fast(level_peak)
			var wu_f: Variant = rec.get("ways_unlocked", null)
			if wu_f is Array and not (wu_f as Array).is_empty():
				var c_split: Character = _shallow_character_for_power(rec)
				var new_map_f: int = int(DaoWay.npc_point_split(c_split, _gd, new_total_f).map_points)
				var prev_map_f: int = int(DaoWay.npc_point_split(c_split, _gd, prev_total_f).map_points) if had_way_init else prev_total_f
				_clear_power_char()
				delta_pts = maxi(0, new_map_f - prev_map_f)
			else:
				delta_pts = maxi(0, new_total_f - prev_total_f)
			new_tp += delta_pts
			level_peak = new_level
		var had_cap3: bool = _arr_has_int(rec.get("capabilities", null), 3)
		var tn_v: Variant = rec.get("tree_nodes", null)
		var tn_non_empty: bool = tn_v is Array and not (tn_v as Array).is_empty()
		var alloc_ok: bool = true
		if new_tp > 0:
			if not tn_non_empty:
				var tmp_lc := LinhCan.from_dict(rec.get("linh_can", {}))
				var start_nid: int = _tree.npc_start(tmp_lc, _gd)
				if start_nid >= 0:
					rec["tree_nodes"] = [start_nid]
					tn_non_empty = true
			if tn_non_empty:
				var eff_seed_fast: String = _resolve_grow_seed(game_seed)
				if _tmp_rng == null:
					_tmp_rng = RandomNumberGenerator.new()
				_tmp_rng.seed = RngUtils.stable_hash("%s:npc_grow:%s:%d:%d" % [eff_seed_fast, person_id, realm_index, stage])
				rec["tree_points"] = new_tp
				_tmp_alloc_stats["budget_exceeded"] = false
				alloc_ok = _NativeDaoDoAllocator.allocate_record_packed(_native_core, _native_graph, _native_cfg,
						rec, _gd, _tmp_rng, _focus_packed_of_rec(rec), _tmp_alloc_stats, budget_ms_override)
				if not alloc_ok:
					rec["tree_points"] = old_tp
				elif bool(_tmp_alloc_stats.get("budget_exceeded", false)):
					alloc_timeout_count += 1
			else:
				rec["tree_points"] = new_tp
		else:
			rec["tree_points"] = new_tp
		if alloc_ok:
			rec["level"] = new_level
			rec["level_peak"] = level_peak
			if not had_cap3 and _arr_has_int(rec.get("capabilities", null), 3):
				var nid: String = str(rec.get("natal_item_id", rec.get("nurtured_id", "")))
				var npaused: bool = bool(rec.get("natal_paused", false))
				var nanchor: int = int(rec.get("natal_anchor_season", -1))
				if nid != "" and not npaused and nanchor >= 0:
					rec["natal_base_seasons"] = maxi(0, int(rec.get("natal_base_seasons", 0))) + maxi(0, now_season - nanchor)
					rec["natal_anchor_season"] = now_season
			_advance_slotted_techniques_rec(rec, realm_index)
			if update_power:
				var c_view: Character = _shallow_character_for_power(rec)
				rec["power"] = _power_and_cache(c_view, rec)
				_clear_power_char()
			elif not _pcache_ref.is_empty():
				_pcache_ref.erase(person_id)
			return {"ok": true, "delta_points": delta_pts, "level_peak": level_peak}

	_db.sync_purse(person_id)
	var c := Character.from_dict(rec)
	if c.realm_index >= 2 and c.ways_unlocked.is_empty() and not c.scripted_dao.is_empty():
		var st_year_s: int = now_season / 4 if now_season > 0 else 0
		var st_season_s: int = now_season % 4 if now_season > 0 else 0
		DaoWay.try_awaken_scripted(c, _gd, _db, st_year_s, st_season_s, false)
	var eff_seed: String = _resolve_grow_seed(game_seed)
	var step_rng := RandomNumberGenerator.new()
	step_rng.seed = RngUtils.stable_hash("%s:npc_grow:%s:%d:%d" % [eff_seed, person_id, c.realm_index, c.stage])
	var extra_fields := {}
	var arts_before: Array = _art_id_list(art_tags_of(c, _gd, _db, StatSheet.build_combat(c, _gd, _db, _tree))) if track_diag else []
	var delta_pts: int = _apply_stage_up_steps(c, rec, step_rng, now_season, budget_ms_override, extra_fields, had_way_init)
	var sh_after: StatSheet = null
	if track_diag:
		sh_after = StatSheet.build_combat(c, _gd, _db, _tree)
		var arts_after_list: Array = art_tags_of(c, _gd, _db, sh_after)
		var arts_after: Array = _art_id_list(arts_after_list)
		if arts_after != arts_before or _diagram_has_dead_arts(c.diagram, arts_after) or (c.diagram.is_empty() and bool(Diagrams.cfg(_gd).get("npc_use", false))):
			refresh_npc_diagram(c, _gd, _db, sh_after, _tree, false)
	_write_build_fields(rec, c, update_power, extra_fields, sh_after)
	_db.put("people", rec)
	return {"ok": true, "delta_points": delta_pts, "level_peak": c.level_peak}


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
	person_id: String,
	game_seed: String,
	now_season: int,
	update_power: bool = true,
	budget_ms_override: float = NAN
) -> Dictionary:
	if _db == null or person_id == "":
		return {"ok": false}
	var rec: Dictionary = _db.get_record("people", person_id)
	if rec.is_empty() or not bool(rec.get("alive", true)) \
			or bool(rec.get("is_beast", false)) or bool(rec.get("is_player", false)):
		return {"ok": false}
	_db.sync_purse(person_id)
	_db.mark_hook_dirty(person_id)
	var c := Character.from_dict(rec)
	c.stage = 0
	rec["stage"] = 0
	var eff_seed: String = _resolve_grow_seed(game_seed)
	var bt_rng := RandomNumberGenerator.new()
	bt_rng.seed = RngUtils.stable_hash("%s:npc_grow:%s:%d:0" % [eff_seed, person_id, c.realm_index])
	var extra_fields := {}
	# (0) Core Formation+ NPC Way roll once per eligible realm while holding no Way (`dao.md` Rule 11, AC-DAO-12, 25).
	# Scripted cast members evaluate only their authored awakening rule and never fall back to random RNG rolls.
	var had_way_before: bool = not c.ways_unlocked.is_empty()
	if c.realm_index >= 2 and not had_way_before:
		var bt_year: int = now_season / 4 if now_season > 0 else 0
		var bt_season: int = now_season % 4 if now_season > 0 else 0
		if not c.scripted_dao.is_empty():
			DaoWay.try_awaken_scripted(c, _gd, _db, bt_year, bt_season, false)
		else:
			DaoWay.npc_roll_way(c, _gd, _db, eff_seed, null, bt_year, bt_season)
	# (1) Incremental Đạo Đồ points (deducting P_npc via Formulas D3) & technique layer step at (r', 0).
	var delta_pts: int = _apply_stage_up_steps(c, rec, bt_rng, now_season, budget_ms_override, extra_fields, had_way_before)
	# (2) Prioritized held-gear equip pass (closing #13 OQ #30 & AC-ID-102; uncapped Rule 11 slots #13 OQ #26).
	var held_res: Dictionary = _equip_held_gear_on_breakthrough(c)
	var sheet: StatSheet = held_res.sheet as StatSheet
	var exception: String = str(rec.get("exception", ""))
	# (3) Unlock additional auxiliary slots up to aux_techniques_by_realm[r'] (bound: true manuals).
	var aux_unlocked: int = _unlock_aux_on_breakthrough(c, bt_rng, exception)
	# (4) Advance trained craft skills (+skill_level_per_realm, capped at skill_level_max) + missing implied skills.
	_advance_skills_on_breakthrough(c)
	# (5) Market-aware 0-LT baseline technique (bound: true) & tier-r' artifact refresh.
	var refresh_res: Dictionary = _baseline_refresh_on_breakthrough(c, bt_rng, sheet, exception)
	# (6) Core Formation first Natal Treasure attunement (r' >= 2, live breakthrough starts at 0 seasons; Rule 6b step 6, Rule 7).
	if c.realm_index >= 2 and c.natal_item_id == "":
		attune_npc_natal(c, _gd, _db, _tree, now_season, true)
	# (7) Phase B4 loadout refresh: re-evaluate combat formation diagram & cleanly replace talisman pouch for realm r'
	# (Rule 6b step 7, Rule 9a-b, AC-NB-21, AC-NB-22), then selective in-place write-back preserving float linh_thach.
	var bt_sheet: StatSheet = null
	if _gd.registry.has_file(Diagrams.FILE) and (bool(Diagrams.cfg(_gd).get("npc_use", false)) or not c.diagram.is_empty()):
		bt_sheet = StatSheet.build_combat(c, _gd, _db, _tree)
		refresh_npc_diagram(c, _gd, _db, bt_sheet, _tree, true)
	if is_talisman_pouch_eligible(c) or not c.talisman_pouch.is_empty():
		populate_talisman_pouch(c, _gd, _db, _items, eff_seed, true)
	_write_build_fields(rec, c, update_power, extra_fields, bt_sheet)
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
	}


# --- Unified Post-Worldgen NPC Equip / Surplus-Swap Contract (npc-builds.md Rule 10, AC-NB-19) -----------------------

func _is_artifact_unique(it: Dictionary) -> bool:
	if bool(it.get("unique", false)):
		return true
	var named_id: String = str(it.get("named", ""))
	return named_id != "" and _items.is_unique(named_id)


func _worn_set_piece_counts(c: Character) -> Dictionary:
	# set_id -> {named_id: count}
	var out: Dictionary = {}
	for raw_eid in c.equipped:
		var it: Dictionary = _db.get_record("items", str(raw_eid))
		var named: String = str(it.get("named", ""))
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


func _is_set_completing_piece(c: Character, item_id: String, min_pieces: int, set_counts: Dictionary) -> bool:
	var it: Dictionary = _db.get_record("items", item_id)
	var named: String = str(it.get("named", ""))
	if named == "":
		return false
	var sid: String = _ItemSets.set_of(_gd, named)
	if sid == "" or not set_counts.has(sid):
		return false
	var smap: Dictionary = set_counts[sid] as Dictionary
	var copies: int = int(smap.get(named, 0))
	if copies <= 0 or copies > 1:
		return false   # duplicate copy worn: removing one keeps distinct piece count unchanged
	var cur_n: int = smap.size()
	var after_n: int = cur_n - 1
	if cur_n >= min_pieces and after_n < min_pieces:
		return true
	var sdef: Dictionary = _ItemSets.set_def(_gd, sid)
	var total_pieces: int = Array(sdef.get("pieces", [])).size()
	if total_pieces >= min_pieces and cur_n >= total_pieces and after_n < total_pieces:
		return true
	for raw_b in Array(sdef.get("bonuses", [])):
		if raw_b is Dictionary:
			var req_p: int = int((raw_b as Dictionary).get("pieces", min_pieces))
			if req_p >= min_pieces and cur_n >= req_p and after_n < req_p:
				return true
	return false


func _worn_set_members(c: Character) -> Dictionary:
	var sets: Dictionary = {}
	for raw_iid in c.equipped:
		var it: Dictionary = _db.get_record("items", str(raw_iid))
		var named: String = str(it.get("named", ""))
		if named == "":
			continue
		var sid: String = _ItemSets.set_of(_gd, named)
		if sid == "":
			continue
		if not sets.has(sid):
			sets[sid] = {}
		(sets[sid] as Dictionary)[named] = true
	return sets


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


func _is_active_set_piece(c: Character, item_id: String, min_pieces: int) -> bool:
	return _is_set_completing_piece(c, item_id, min_pieces, _worn_set_piece_counts(c))


func _is_item_npc_forbidden(it: Dictionary) -> bool:
	if is_record_npc_forbidden(_gd, it):
		return true
	var named: String = str(it.get("named", ""))
	if named != "":
		var tpl: Dictionary = _gd.named_item(named)
		if not tpl.is_empty() and is_record_npc_forbidden(_gd, tpl):
			return true
	return false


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
	var pass1_unprotected: Array = []
	var pass2_protected: Array = []
	var pass3_worldgen_natal: Array = []
	for raw_eid in c.equipped:
		var eid: String = str(raw_eid)
		if eid == "":
			continue
		var erec: Dictionary = _db.get_record("items", eid)
		if erec.is_empty():
			continue
		var vtier: int = int(erec.get("tier", 0))
		if vtier > max_victim_tier:
			continue
		var is_natal: bool = (c.natal_item_id != "" and eid == c.natal_item_id)
		var is_uniq: bool = _is_artifact_unique(erec)
		var is_set_comp: bool = _is_set_completing_piece(c, eid, min_pieces, set_counts)
		var v_app: int = _MarketAppraisal.v_appraised(_gd, erec)
		var entry := {"id": eid, "v_appraised": v_app}
		if is_natal:
			# Never auto-break an active Natal bond for a non-unique rolled piece (Rule 10, AC-NB-19).
			# Only worldgen _step_named_items placing a unique onto a 0-free-slot CF+ NPC with a non-unique Natal
			# piece may swap and immediately re-select Natal onto the unique piece preserving initial tenure.
			if allow_worldgen_unique_natal and inc_unique and not is_uniq:
				pass3_worldgen_natal.append(entry)
			continue
		if not is_uniq and not is_set_comp:
			pass1_unprotected.append(entry)
		elif allow_protected_upgrade and (inc_tier > vtier or inc_unique):
			pass2_protected.append(entry)

	var sort_v := func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.v_appraised) != int(b.v_appraised):
			return int(a.v_appraised) < int(b.v_appraised)
		return str(a.id) < str(b.id)
	pass1_unprotected.sort_custom(sort_v)
	pass2_protected.sort_custom(sort_v)
	pass3_worldgen_natal.sort_custom(sort_v)

	var orig_eq: Array = c.equipped.duplicate()
	var orig_slots: Dictionary = c.equip_slots.duplicate()
	var inc_id: String = str(incoming.get("id", ""))
	var pre_sheet: StatSheet = null
	for tier_list in [pass1_unprotected, pass2_protected, pass3_worldgen_natal]:
		for cand in tier_list:
			if pre_sheet == null:
				pre_sheet = StatSheet.build_combat_pre_item(c, _gd, _db, _tree)
			var vid: String = str(cand.id)
			c.equipped.erase(vid)
			c.equip_slots.erase(vid)
			var test_sheet: StatSheet = pre_sheet.clone_and_apply_items(c, _gd, _db)
			var slot: String = EquipSlots.slot_for(c, _gd, _db, test_sheet, incoming, "", true)
			if slot != "":
				c.equipped.append(inc_id)
				c.equip_slots[inc_id] = slot
				return {"ok": true, "displaced_id": vid, "slot": slot}
			c.equipped = orig_eq.duplicate()
			c.equip_slots = orig_slots.duplicate()
	return {"ok": false, "displaced_id": "", "slot": ""}


func _try_equip_item_on_char(c: Character, item: Dictionary, eval_ctx: Dictionary, sheet_hint: StatSheet = null) -> Dictionary:
	var item_id: String = str(item.get("id", ""))
	if item_id == "":
		return {"equipped": false, "reason": "invalid_item", "slot": "", "displaced_id": ""}
	if c.equipped.has(item_id):
		return {"equipped": true, "reason": "already_equipped", "slot": str(c.equip_slots.get(item_id, "")), "displaced_id": ""}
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
		var by_realm: Array = _gd.artifacts_file().equip.extra_slots_by_realm
		var realm_extra: int = int(by_realm[clampi(c.realm_index, 0, by_realm.size() - 1)])
		if extra_n < realm_extra:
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
	var max_vtier: int = int(eval_ctx.get("max_victim_tier", 999))
	var allow_prot: bool = bool(eval_ctx.get("allow_protected_upgrade", true))
	var reselect_nat: bool = bool(eval_ctx.get("reselect_natal", false)) or str(eval_ctx.get("source", "")) == "named_items"
	var disp: Dictionary = _try_displace_for_equip(c, item, max_vtier, allow_prot, reselect_nat)
	if bool(disp.get("ok", false)):
		return {
			"equipped": true,
			"reason": "",
			"slot": str(disp.slot),
			"displaced_id": str(disp.displaced_id),
		}
	return {"equipped": false, "reason": "no_compatible_slot", "slot": "", "displaced_id": ""}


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
	var fail := func(rsn: String) -> Dictionary:
		return {
			"ok": false,
			"equipped": false,
			"reason": rsn,
			"slot": "",
			"displaced_id": "",
			"natal_reselected": false,
			"natal_pause_synced": false,
		}
	if _db == null or _gd == null or pid == "" or item_id == "":
		return fail.call("invalid_args")
	var rec: Dictionary = _db.get_record("people", pid)
	if rec.is_empty() or not bool(rec.get("alive", false)) \
			or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
		return fail.call("invalid_npc")
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or (item.has("destroyed_year") and item.get("destroyed_year", null) != null):
		return fail.call("missing_item")
	if Market.is_npc_trade_banned(item):
		return fail.call("shelf_protected")
	if str(item.get("owner_id", "")) != pid:
		return fail.call("not_owned")
	if str(item.get("kind", "")) != "artifact":
		return {
			"ok": true, "equipped": false, "reason": "not_artifact",
			"slot": "", "displaced_id": "", "natal_reselected": false, "natal_pause_synced": false,
		}
	if bool(item.get("reserved", false)) or bool(item.get("consigned", false)) or str(item.get("auction_id", "")) != "":
		return fail.call("item_locked")
	if int(item.get("tier", 0)) > int(rec.get("realm_index", 0)):
		return {
			"ok": true, "equipped": false, "reason": "realm_too_high",
			"slot": "", "displaced_id": "", "natal_reselected": false, "natal_pause_synced": false,
		}
	if _is_item_npc_forbidden(item):
		return fail.call("npc_forbidden")

	# Rule 10 (1): Market #20 Rule 11 gate (strictly g_eval > 0.0 and fit_raw >= 0.0).
	var src: String = str(eval_ctx.get("source", ""))
	var is_market: bool = src in ["market", "barter", "auction"]
	if is_market or eval_ctx.has("g_eval") or eval_ctx.has("fit_raw"):
		if is_market:
			var g_ev: float = float(eval_ctx.get("g_eval", 0.0))
			var f_raw: float = float(eval_ctx.get("fit_raw", -1.0))
			if g_ev <= 0.0 or f_raw < 0.0:
				return {
					"ok": true, "equipped": false, "reason": "market_gate_failed",
					"slot": "", "displaced_id": "", "natal_reselected": false, "natal_pause_synced": false,
				}
		else:
			if eval_ctx.has("g_eval") and float(eval_ctx.get("g_eval", 0.0)) <= 0.0:
				return {
					"ok": true, "equipped": false, "reason": "market_gate_failed",
					"slot": "", "displaced_id": "", "natal_reselected": false, "natal_pause_synced": false,
				}
			if eval_ctx.has("fit_raw") and float(eval_ctx.get("fit_raw", -1.0)) < 0.0:
				return {
					"ok": true, "equipped": false, "reason": "market_gate_failed",
					"slot": "", "displaced_id": "", "natal_reselected": false, "natal_pause_synced": false,
				}

	_db.sync_purse(pid)
	var c := Character.from_dict(rec)
	var now_season: int = int(eval_ctx.get("now_season", Ties.now(_db)))
	var eq_res: Dictionary = _try_equip_item_on_char(c, item, eval_ctx)
	if not bool(eq_res.get("equipped", false)):
		return {
			"ok": true,
			"equipped": false,
			"reason": str(eq_res.get("reason", "no_compatible_slot")),
			"slot": "",
			"displaced_id": "",
			"natal_reselected": false,
			"natal_pause_synced": false,
		}

	var natal_reselected: bool = false
	var natal_changed: bool = false
	var want_reselect: bool = bool(eval_ctx.get("reselect_natal", false)) or src == "named_items"
	if want_reselect and c.realm_index >= 2:
		var had_natal: bool = c.natal_item_id != ""
		var prev_id: String = c.natal_item_id
		var prev_base: int = c.natal_base_seasons
		var prev_anchor: int = c.natal_anchor_season
		var prev_paused: bool = c.natal_paused
		var new_target: String = pick_natal_target(c, _gd, _db, _tree)
		if new_target != "":
			if had_natal:
				if new_target != prev_id:
					c.natal_item_id = new_target
					c.natal_base_seasons = prev_base
					c.natal_anchor_season = prev_anchor
					c.natal_paused = prev_paused
					natal_reselected = true
					natal_changed = true
			else:
				attune_npc_natal(c, _gd, _db, _tree, now_season, false)
				natal_reselected = c.natal_item_id != ""
				natal_changed = natal_reselected

	# Selective in-place write-back preserving float linh_thach and every foreign metadata key.
	rec["equipped"] = c.equipped.duplicate()
	rec["equip_slots"] = c.equip_slots.duplicate()
	if natal_changed:
		rec["natal_item_id"] = c.natal_item_id
		rec["natal_base_seasons"] = maxi(0, c.natal_base_seasons)
		rec["natal_anchor_season"] = c.natal_anchor_season
		rec["natal_paused"] = c.natal_paused
	_db.put("people", rec)

	var natal_pause_synced: bool = false
	if c.realm_index >= 2 and str(rec.get("natal_item_id", "")) != "":
		natal_pause_synced = sync_natal_pause(_db, _gd, _tree, pid, now_season)

	# Phase B4 (npc-builds.md Rule 9a & Rule 10, AC-NB-21): refresh c.diagram placement via lightweight art_tags_of()
	# whenever weapon/named-item equips or swaps change slotted arts or reserved share (0 dead art.ids).
	if _gd.registry.has_file(Diagrams.FILE) and (bool(Diagrams.cfg(_gd).get("npc_use", false)) or not c.diagram.is_empty()):
		var sh_swap := StatSheet.build_combat(c, _gd, _db, _tree)
		if refresh_npc_diagram(c, _gd, _db, sh_swap, _tree, false):
			rec["diagram"] = c.diagram.duplicate(true)
			_db.put("people", rec)

	_db_power_cache(_db).erase(pid)
	if bool(eval_ctx.get("update_power", true)):
		refresh_power(pid)

	return {
		"ok": true,
		"equipped": true,
		"reason": str(eq_res.get("reason", "")),
		"slot": str(eq_res.get("slot", "")),
		"displaced_id": str(eq_res.get("displaced_id", "")),
		"natal_reselected": natal_reselected,
		"natal_pause_synced": natal_pause_synced,
	}


func _equip_held_gear_on_breakthrough(c: Character) -> Dictionary:
	var min_pieces: int = int(_gd.file("items_sets").get("constants", {}).get("set_bonus_min_pieces", 2))
	var worn_sets: Dictionary = _worn_set_members(c)
	var equipped_set := {}
	for raw_eid in c.equipped:
		equipped_set[str(raw_eid)] = true
	var cands: Array = []
	for raw_it in _db.items_of(c.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if str(it.get("kind", "")) != "artifact":
			continue
		var iid: String = str(it.get("id", ""))
		if iid == "" or equipped_set.has(iid):
			continue
		if int(it.get("tier", 0)) > c.realm_index:
			continue
		if bool(it.get("reserved", false)) or bool(it.get("consigned", false)) or str(it.get("auction_id", "")) != "":
			continue
		if Market.is_npc_trade_banned(it) or _is_item_npc_forbidden(it):
			continue
		var named: String = str(it.get("named", ""))
		cands.append({
			"item": it,
			"id": iid,
			"set_prio": _set_priority_for_candidate(named, worn_sets, min_pieces),
			"unique": 1 if bool(it.get("unique", false)) else 0,
			"named": 1 if named != "" else 0,
			"tier": int(it.get("tier", 0)),
			"grade": int(it.get("grade", 0)),
			"val": _items.value_of(it),
		})
	if cands.is_empty():
		return {"equipped_ids": [], "sheet": null}
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.set_prio) != int(b.set_prio):
			return int(a.set_prio) > int(b.set_prio)
		if int(a.unique) != int(b.unique):
			return int(a.unique) > int(b.unique)
		if int(a.named) != int(b.named):
			return int(a.named) > int(b.named)
		if int(a.tier) != int(b.tier):
			return int(a.tier) > int(b.tier)
		if int(a.grade) != int(b.grade):
			return int(a.grade) > int(b.grade)
		if int(a.val) != int(b.val):
			return int(a.val) > int(b.val)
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
		elif int(entry.set_prio) >= 1:
			var disp: Dictionary = _try_displace_for_equip(c, it)
			if bool(disp.get("ok", false)):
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
	return {"equipped_ids": equipped_ids, "sheet": sheet}


func _unlock_aux_on_breakthrough(c: Character, bt_rng: RandomNumberGenerator, exception: String = "") -> int:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var aux_by_realm: Array = cfg.get("aux_techniques_by_realm", [0])
	if aux_by_realm.is_empty():
		return 0
	var target_aux: int = mini(int(aux_by_realm[mini(c.realm_index, aux_by_realm.size() - 1)]), c.aux_tech.size())
	var filled_aux: int = 0
	for x in c.aux_tech:
		if str(x) != "":
			filled_aux += 1
	if filled_aux >= target_aux:
		return 0
	var tier_max: int = int(cfg.get("cong_phap_tier_max", 3))
	var layers_per_realm: int = int(cfg.get("tech_layers_per_realm", 3))
	var aux_retries: int = maxi(0, int(cfg.get("aux_retry_attempts", 3)))
	var lib: float = float(ProvinceBuildings.kind(_gd, "scripture_pavilion").get("tier_per_level", 0.0)) * ProvinceBuildings.sect_hall(_db, c.sect_id, "scripture_pavilion") + float(GreatProjects.sect_scripture_bonus(_gd, _db, c.sect_id).intake_tier_bonus)
	var body: bool = Array(cfg.get("aux_body_archetypes", [])).has(c.archetype)
	var lineage: Dictionary = _sect_lineage_for(c, exception)
	var sect_rec: Dictionary = _db.get_record("sects", c.sect_id) if (_db != null and c.sect_id != "" and not is_lineage_exempt(c, exception)) else {}
	var own: Array = c.linh_can.elements.keys()
	own.sort()
	var added: int = 0
	while filled_aux < target_aux:
		var slot_idx: int = -1
		for idx in c.aux_tech.size():
			if str(c.aux_tech[idx]) == "":
				slot_idx = idx
				break
		if slot_idx < 0:
			break
		var lin_aux_id: String = _pick_lineage_aux_id(c, lineage, body)
		if lin_aux_id != "":
			var learned_id: String = _learn_lineage_template(c, lin_aux_id, layers_per_realm, false, true)
			if learned_id != "":
				c.aux_tech[slot_idx] = learned_id
				filled_aux += 1
				added += 1
				continue
		var t_aux: int = clampi(int(float(c.realm_index) * float(cfg.cong_phap_tier_per_realm) + bt_rng.randf() + lib), 0, tier_max)
		if not body:
			var var_aux_id: String = pick_accepted_variant_template(_gd, c, sect_rec, t_aux, "secret", bt_rng)
			if var_aux_id != "":
				var v_learned_id: String = _learn_lineage_template(c, var_aux_id, layers_per_realm, false, true)
				if v_learned_id != "":
					c.aux_tech[slot_idx] = v_learned_id
					filled_aux += 1
					added += 1
					continue
		var names: Array = [] if body or own.is_empty() else [str(RngUtils.pick(bt_rng, own))]
		var kind_aux: String = "body" if body else "secret"
		var aux: Dictionary = _items.cong_phap(bt_rng, t_aux, names, "", {"kind": kind_aux})
		for _attempt in aux_retries:
			if aux.is_empty() or (not c.techniques.has(str(aux.tech_id)) and not is_record_npc_forbidden(_gd, aux) and CongPhap.usable(c, aux)):
				break
			aux = _items.cong_phap(bt_rng, t_aux, names, "", {"kind": kind_aux})
		if not aux.is_empty() and (c.techniques.has(str(aux.tech_id)) or is_record_npc_forbidden(_gd, aux) or not CongPhap.usable(c, aux)):
			aux = _items.cong_phap(bt_rng, int(_gd.cong_phap_file().commons_tiers[-1]), names, "", {"kind": kind_aux})
		if aux.is_empty() or c.techniques.has(str(aux.tech_id)) or is_record_npc_forbidden(_gd, aux) or not CongPhap.usable(c, aux):
			break
		# Author Ruling A1 (AC-NI-31): materialized breakthrough manuals are strictly bound: true.
		aux["owner_id"] = c.id
		aux["bound"] = true
		_db.add("items", aux)
		CongPhap.learn(c, aux)
		c.aux_tech[slot_idx] = str(aux.tech_id)
		c.techniques[str(aux.tech_id)]["layer"] = clampi(layers_per_realm * (c.realm_index + 1), 1, int(aux.layers))
		filled_aux += 1
		added += 1
	return added


func _advance_skills_on_breakthrough(c: Character) -> void:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var per_realm: int = int(cfg.get("skill_level_per_realm", 2))
	var lv_min: int = int(cfg.get("skill_level_min", 1))
	var lv_max: int = maxi(lv_min, int(cfg.get("skill_level_max", 9)))
	for sk in c.skills.keys():
		var sk_s: String = str(sk)
		var entry: Variant = c.skills[sk]
		var cur_lv: int = int((entry as Dictionary).get("level", 0)) if entry is Dictionary else int(entry)
		if cur_lv >= 1:
			var next_lv: int = mini(lv_max, cur_lv + per_realm)
			if entry is Dictionary:
				(entry as Dictionary)["level"] = next_lv
			else:
				c.skills[sk_s] = {"level": next_lv, "xp": 0.0}
	var arch_skill: String = str(cfg.get("archetype_skills", {}).get(c.archetype, ""))
	var calling_map: Dictionary = cfg.get("calling_skills", _DEFAULT_CALLING_SKILLS)
	var calling_id: String = str(c.npc_traits.get("calling", ""))
	var call_skill: String = str(calling_map.get(calling_id, ""))
	for imp in [arch_skill, call_skill]:
		if imp != "" and c.skill_level(imp) < 1:
			c.skills[imp] = {"level": clampi(per_realm, lv_min, lv_max), "xp": 0.0}


func _baseline_refresh_on_breakthrough(c: Character, bt_rng: RandomNumberGenerator, sheet: StatSheet, exception: String = "") -> Dictionary:
	var cfg: Dictionary = _gd.world_gen().npc_builds
	var tier_max: int = int(cfg.get("cong_phap_tier_max", 3))
	var layers_per_realm: int = int(cfg.get("tech_layers_per_realm", 3))
	var aux_retries: int = maxi(0, int(cfg.get("aux_retry_attempts", 3)))
	var tech_upgraded: bool = false
	var artifact_rolled: bool = false

	# 5a. Market-aware main technique baseline refresh (0 LT, bound: true manual; never downgrades higher-tier main_tech).
	var main_entry: Dictionary = CongPhap.main_entry(c)
	var cur_tier: int = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1
	var lineage: Dictionary = _sect_lineage_for(c, exception)
	var lin_main_id: String = _pick_lineage_main_id(c, lineage)
	if lin_main_id != "" and not c.techniques.has(lin_main_id):
		var ltpl: Dictionary = _tech_template(_gd, lin_main_id)
		var lin_tier: int = int(ltpl.get("tier", 0))
		if main_entry.is_empty() or lin_tier > cur_tier:
			if _learn_lineage_template(c, lin_main_id, layers_per_realm, true, true) != "":
				tech_upgraded = true
				main_entry = CongPhap.main_entry(c)
				cur_tier = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1
	var target_tier: int = clampi(maxi(0, c.realm_index - 1), 0, tier_max)
	if main_entry.is_empty() or cur_tier < target_tier:
		var sect_rec_br: Dictionary = _db.get_record("sects", c.sect_id) if (_db != null and c.sect_id != "" and not is_lineage_exempt(c, exception)) else {}
		var var_main_id: String = pick_accepted_variant_template(_gd, c, sect_rec_br, target_tier, "main", bt_rng)
		if var_main_id != "":
			var vtpl: Dictionary = _tech_template(_gd, var_main_id)
			var vt_tier: int = int(vtpl.get("tier", 0))
			if main_entry.is_empty() or vt_tier > cur_tier:
				if _learn_lineage_template(c, var_main_id, layers_per_realm, true, true) != "":
					tech_upgraded = true
					main_entry = CongPhap.main_entry(c)
					cur_tier = int(main_entry.def.get("tier", -1)) if not main_entry.is_empty() else -1
	if main_entry.is_empty() or cur_tier < target_tier:
		var strongest_el: String = c.linh_can.strongest_element()
		var elems: Array = [strongest_el] if strongest_el != "" else []
		var cp: Dictionary = _items.cong_phap(bt_rng, target_tier, elems)
		for _attempt in aux_retries:
			if cp.is_empty() or (not is_record_npc_forbidden(_gd, cp) and not c.techniques.has(str(cp.tech_id)) and CongPhap.usable(c, cp)):
				break
			cp = _items.cong_phap(bt_rng, target_tier, elems)
		if not cp.is_empty() and (is_record_npc_forbidden(_gd, cp) or not CongPhap.usable(c, cp)):
			var fb_tier: int = int(_gd.cong_phap_file().commons_tiers[-1])
			if main_entry.is_empty() or fb_tier > cur_tier:
				cp = _items.cong_phap(bt_rng, fb_tier, elems)
			else:
				cp = {}
		if not cp.is_empty() and not is_record_npc_forbidden(_gd, cp) and CongPhap.usable(c, cp) \
				and (main_entry.is_empty() or int(cp.get("tier", 0)) > cur_tier):
			cp["owner_id"] = c.id
			cp["bound"] = true
			_db.add("items", cp)
			CongPhap.learn(c, cp)
			c.main_tech = str(cp.tech_id)
			c.techniques[c.main_tech]["layer"] = clampi(layers_per_realm * (c.realm_index + 1), 1, int(cp.layers))
			tech_upgraded = true

	# 5b. Market-aware baseline artifact refresh (0 LT; skipped if Market/heirloom gear already reaches tier r').
	var max_worn_tier: int = -1
	for raw_iid in c.equipped:
		var w_it: Dictionary = _db.get_record("items", str(raw_iid))
		if not w_it.is_empty() and str(w_it.get("kind", "")) == "artifact":
			max_worn_tier = maxi(max_worn_tier, int(w_it.get("tier", 0)))
	if max_worn_tier < c.realm_index:
		var arch: Dictionary = _gd.archetype(c.archetype)
		var bases: Array = arch.get("artifact_bases", [])
		var base_id: String = str(RngUtils.pick(bt_rng, bases)) if not bases.is_empty() else ""
		var grade_cap_base: int = int(cfg.get("artifact_grade_cap_base", 1))
		var grade_cap_max: int = int(cfg.get("artifact_grade_cap_max", 4))
		var grade: int = _items.roll_grade(bt_rng, mini(grade_cap_base + c.realm_index, grade_cap_max))
		var strongest_el_g: String = c.linh_can.strongest_element()
		var elem: String = strongest_el_g if (strongest_el_g != "" and bt_rng.randf() < float(cfg.artifact_root_element_chance)) else "none"
		var art: Dictionary = _items.artifact(bt_rng, c.realm_index, grade, elem, base_id)
		art["owner_id"] = c.id
		var aid: String = _db.add("items", art)
		var art_rec: Dictionary = _db.get_record("items", aid)
		artifact_rolled = true
		_try_equip_item_on_char(c, art_rec, {
			"source": "breakthrough",
			"max_victim_tier": c.realm_index - 1,
		}, sheet)
	return {"tech_upgraded": tech_upgraded, "artifact_rolled": artifact_rolled}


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
	for el in ([need] if need is String else Array(need)):
		if not has_el.has(str(el)):
			return false
	var lack: Variant = rd.get("root_lacks", [])
	for el in ([lack] if lack is String else Array(lack)):
		if has_el.has(str(el)):
			return false
	return true


## Lightweight slotted-art extractor for NPC Combat Formation Diagram choosing (`npc-builds.md` Rule 9a,
## `AC-NB-21` Part 1): reads unlocked abilities from usable slotted techniques (`main_tech`, `second_tech`,
## `aux_tech`) + `CombatPower.controlled().used` named-item `arts` and rolled-weapon `common_art` lookups
## directly from `combat_library.json` with **zero** [FighterProfile] or [BuildFileCompiler] construction.
## Returns `Array` of `{"id": String, "tags": Array}` in slot order up to `slots_by_realm[r] + bonus_slots`.
static func art_tags_of(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet = null,
	control_hint: Dictionary = {}
) -> Array:
	var out: Array = []
	if c == null or gd == null or c.is_beast:
		return out
	var lib: Dictionary = gd.file("combat_library")
	var lib_arts: Dictionary = lib.get("arts", {})
	var lib_items: Dictionary = lib.get("items", {})
	var lib_bases: Dictionary = lib.get("bases", {})
	var slots_arr: Array = Array(lib.get("constants", {}).get("slots_by_realm", [3, 4, 5, 6, 7]))
	var r: int = clampi(c.realm_index, 0, maxi(0, slots_arr.size() - 1))
	var bonus_slots: int = int(roundf(sheet.total("bonus_slots"))) if sheet != null else 0
	var slots: int = maxi(1, int(slots_arr[r]) + bonus_slots)

	var to_engine: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {}).get("scope_element", {})
	var purity: Dictionary = {}
	if c.linh_can != null:
		for src_d in [c.linh_can.elements, c.linh_can.variants, c.linh_can.road]:
			if not (src_d as Dictionary).is_empty():
				for el in src_d as Dictionary:
					var els: String = el if el is String else str(el)
					if to_engine.has(els):
						var pv: float = c.linh_can.purity(els)
						if pv > 0.0:
							purity[str(to_engine[els])] = pv

	var seen: Dictionary = {}
	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		if ks == "":
			continue
		var e: Dictionary = c.techniques.get(ks, {})
		if e.is_empty() or not CongPhap.usable(c, e.def):
			continue
		var layer: int = int(e.get("layer", 1))
		for ab in Array(e.def.get("abilities", [])):
			if not (ab is Dictionary):
				continue
			var abd: Dictionary = ab as Dictionary
			var aid: String = str(abd.get("ability_id", ""))
			if aid == "" or layer < int(abd.get("unlock_layer", 1)) or not lib_arts.has(aid) or seen.has(aid):
				continue
			if out.size() >= slots:
				break
			var art_rec: Dictionary = lib_arts[aid] as Dictionary
			if not _root_gate_ok(art_rec.get("requires", {}), purity):
				continue
			seen[aid] = true
			out.append({
				"id": str(art_rec.get("id", aid)),
				"tags": Array(art_rec.get("tags", [])).duplicate(),
			})
		if out.size() >= slots:
			break

	if out.size() < slots and db != null and not c.equipped.is_empty():
		var control: Dictionary = control_hint
		if control.is_empty():
			if sheet != null and sheet.has_valid_cached_control(c):
				control = sheet.cached_control() as Dictionary
			else:
				control = CombatPower.controlled(c, gd, db, sheet)
		for raw_iid in Array(control.get("used", [])):
			if out.size() >= slots:
				break
			var rec: Dictionary = db.get_record("items", str(raw_iid))
			if rec.is_empty():
				continue
			var named: String = str(rec.get("named", ""))
			if named != "":
				if not lib_items.has(named):
					continue
				for raw_aid in Array((lib_items[named] as Dictionary).get("arts", [])):
					if out.size() >= slots:
						break
					var aid: String = str(raw_aid)
					if aid == "" or not lib_arts.has(aid) or seen.has(aid):
						continue
					var art_rec: Dictionary = lib_arts[aid] as Dictionary
					if not _root_gate_ok(art_rec.get("requires", {}), purity):
						continue
					seen[aid] = true
					out.append({
						"id": str(art_rec.get("id", aid)),
						"tags": Array(art_rec.get("tags", [])).duplicate(),
					})
				continue
			var b: Dictionary = lib_bases.get(str(rec.get("base", "")), {})
			var roles: Array = Array(b.get("roles", []))
			var common_art: String = str(b.get("common_art", ""))
			if roles.has("weapon") and common_art != "" and lib_arts.has(common_art) and not seen.has(common_art):
				var art_rec: Dictionary = lib_arts[common_art] as Dictionary
				if _root_gate_ok(art_rec.get("requires", {}), purity):
					seen[common_art] = true
					out.append({
						"id": str(art_rec.get("id", common_art)),
						"tags": Array(art_rec.get("tags", [])).duplicate(),
					})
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
	var file_def: Dictionary = c_consts.get("file_defaults", {})
	var eff_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var reserved_cap: float = float(file_def.get("reserved_cap", 0.9))

	var control: Dictionary = control_hint
	if control.is_empty() and db != null and not c.equipped.is_empty():
		if sheet != null and sheet.has_valid_cached_control(c):
			control = sheet.cached_control() as Dictionary
		else:
			control = CombatPower.controlled(c, gd, db, sheet)

	var direct_res: float = 0.0
	var no_ward: bool = false
	var eff_seen: Dictionary = {}
	var add_eff := func(ename: String) -> void:
		var short: String = ename.split(" (")[0]
		if short == "" or eff_seen.has(short):
			return
		eff_seen[short] = true
		var ed: Variant = eff_lib.get(short, null)
		if not (ed is Dictionary):
			return
		var edd: Dictionary = ed as Dictionary
		if edd.get("not_run"):
			return
		if edd.get("no_ward"):
			no_ward = true
		if edd.get("reserve", null) != null:
			direct_res += float(edd.reserve)

	for key in CongPhap.slotted(c):
		var ks: String = str(key)
		if ks == "":
			continue
		var e: Dictionary = c.techniques.get(ks, {})
		if e.is_empty() or not CongPhap.usable(c, e.def):
			continue
		var tid: String = str(e.def.get("tech_id", ks))
		var layer: int = int(e.get("layer", 1))
		var te_list: Variant = e.def.get("effects")
		if not (te_list is Array) or (te_list as Array).is_empty():
			te_list = lib_tech_effects.get(tid, [])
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
						direct_res += float((ra as Dictionary).get("reserve", 0.0))
				var is_armour: bool = str(it_lib.get("role", "")) == "body_gear"
				for w in Array(it_lib.get("wards", [])):
					if w is Dictionary and (w as Dictionary).get("fields") is Dictionary:
						var f: Dictionary = (w as Dictionary).fields as Dictionary
						if str(f.get("model", "")) == "reserved":
							has_reserved_ward = true
						wards_raw.append({"fields": f, "own_slot": is_armour})
				for ef in Array(it_lib.get("effects", [])):
					add_eff.call(str(ef))
				continue
			var b: Dictionary = lib_bases.get(str(rec.get("base", "")), {})
			var roles: Array = Array(b.get("roles", []))
			var cw: Variant = b.get("common_ward", null)
			if cw is Dictionary and (cw as Dictionary).get("fields") is Dictionary \
					and not roles.is_empty() and str(roles[0]) in ["body_gear", "ward_gear"]:
				var cf: Dictionary = (cw as Dictionary).fields as Dictionary
				if str(cf.get("model", "")) == "reserved":
					has_reserved_ward = true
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
			var cnt: int = 0
			var seen_p: Dictionary = {}
			for wn in worn_named:
				var wns: String = str(wn)
				if pset.has(wns) and not seen_p.has(wns):
					seen_p[wns] = true
					cnt += 1
			if cnt < need_min:
				continue
			for bn in Array(sd.get("bonuses", [])):
				if bn is Dictionary and (bn as Dictionary).get("effect", null) != null:
					var eff_need: int = int((bn as Dictionary).get("pieces", pset.size()))
					if cnt >= eff_need:
						add_eff.call(str((bn as Dictionary).effect))

	if not c.tree_nodes.is_empty():
		var eff_tree: DaoDoTree = tree if tree != null else DaoDoTree.load_map(gd)
		if eff_tree != null:
			for tef in eff_tree.held_effects(c):
				add_eff.call(str(tef))

	var xres: float = 0.0
	if has_reserved_ward and not no_ward:
		var slots_arr: Array = Array(c_consts.get("slots_by_realm", [3, 4, 5, 6, 7]))
		var ward_slots_arr: Array = Array(c_consts.get("ward_slots_by_realm", [1, 1, 2, 2, 3]))
		var r: int = clampi(c.realm_index, 0, maxi(0, mini(slots_arr.size(), ward_slots_arr.size()) - 1))
		var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
		var bonus_slots: int = int(roundf(sh.total("bonus_slots")))
		var max_art_slots: int = maxi(1, int(slots_arr[r]) + bonus_slots)
		var used_arts: int = art_count if art_count >= 0 else art_tags_of(c, gd, db, sh, control).size()
		var ds_pct: float = sh.total("than_thuc_pct")
		var ds_mult: float = 1.0 + ds_pct / 100.0
		var ds_step: float = maxf(0.01, float(c_consts.get("ward_slot_sense_step", 0.5)))
		var free_ward: int = int(ward_slots_arr[r]) + mini(2, int(floorf(ds_mult / ds_step))) - 1
		var free_art: int = maxi(0, max_art_slots - used_arts)
		var a_w: float = 0.0
		var unit: float = maxf(1.0, float(gd.realm(r).power_base) * Ladder.stage_mult(gd, c.stage))
		for n in CombatPower.artifact_numbers(c, gd, db, sh, control):
			var art_rec: Dictionary = db.get_record("items", str(n.id)) if db != null else {}
			var roles: Array = EquipSlots.roles(gd, art_rec) if not art_rec.is_empty() else gd.artifact_base(str(n.base)).get("roles", [])
			if not roles.has("body_gear"):
				a_w += float(n.defense) / unit
		var ws: float = 100.0 * float(gd.combat().fighter_gear.ward_gear_scale) * a_w
		var we: float = ws + sh.total("ward_efficiency_pct")
		var eff_div: float = maxf(0.1, 1.0 + we / 100.0)
		for w_entry in wards_raw:
			var wd: Dictionary = w_entry as Dictionary
			var wf: Dictionary = wd.fields as Dictionary
			if bool(wd.own_slot):
				pass
			elif free_ward > 0:
				free_ward -= 1
			elif free_art > 0:
				free_art -= 1
			else:
				continue
			if str(wf.get("model", "")) == "reserved":
				xres += float(wf.get("reserve", 0.0)) / eff_div

	return minf(reserved_cap, maxf(0.0, direct_res + xres))


static func _diag_elig_meta(gd: GameData) -> Dictionary:
	var dcfg: Dictionary = Diagrams.cfg(gd)
	var raw_diags_v: Variant = dcfg.get("diagrams", null)
	var raw_diags: Array = raw_diags_v as Array if raw_diags_v is Array else []
	var teach: Dictionary = Diagrams.teaching(gd) if gd.registry.has_file(Diagrams.TEACH_FILE) else {}
	var gid: int = gd.get_instance_id()
	var hit: Variant = _diag_elig_cache.get(gid, null)
	if hit is Dictionary:
		var hd: Dictionary = hit as Dictionary
		if is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) \
				and is_same(hd.get("dcfg", null), dcfg) and is_same(hd.get("teach", null), teach) \
				and int(hd.get("diag_count", -1)) == raw_diags.size():
			return hd
	var special_set: Dictionary = {}
	for sid in Array(teach.get("special", [])):
		special_set[str(sid)] = true
	var manual_only_set: Dictionary = {}
	for mid in Array(teach.get("manual_only", [])):
		manual_only_set[str(mid)] = true
	var starter_id: String = str(dcfg.get("starter", "truong_xa"))
	var entries: Array = []
	for raw_d in raw_diags:
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var did: String = str(d.get("id", ""))
		if did == "" or special_set.has(did) or manual_only_set.has(did):
			continue
		entries.append({
			"d": d,
			"id": did,
			"grade": int(d.get("grade", 0)),
			"realm_min": int(d.get("realm_min", 0)),
			"skill_min": int(d.get("skill_min", 0)),
			"open_l1": Diagrams.open_count(d, 1),
			"reserve_share": float(d.get("reserve_share", 0.0)),
		})
	if _diag_elig_cache.size() >= 64:
		var dead: Array = []
		for cid in _diag_elig_cache:
			if not is_instance_id_valid(int(cid)):
				dead.append(cid)
		for cid in dead:
			_diag_elig_cache.erase(cid)
		if _diag_elig_cache.size() >= 64:
			_diag_elig_cache.clear()
	var built := {
		"dcfg": dcfg,
		"teach": teach,
		"diag_count": raw_diags.size(),
		"starter_id": starter_id,
		"entries": entries,
	}
	_diag_elig_cache[gid] = built
	return built


## Returns the filtered candidate diagram records from `crafting_diagrams.json` eligible for NPC [param c],
## enforcing all five Phase B4 eligibility gates (`npc-builds.md` Rule 9a, `AC-NB-21` Part 1):
## (1) `realm_min <= r` and `skill_min <= tran_phap`; (2) `open_count(d, 1) <= slots_by_realm[r] + bonus_slots`;
## (3) `Diagrams.can_set(d, slot_count, p_reserved, eff, reserve_cap, l_eff).ok`; (4) excludes ALL
## `sects_teaching.json:special` and `manual_only` (`phong_hoa_luan`, `van_tuong`) diagrams; and
## (5) `sects_teaching.json:sects` rank gate (or starter `truong_xa`) for sect members vs `grade <= 1` for loose.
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
	if c == null or gd == null or c.is_beast or c.is_player:
		return out
	if gd.registry == null or not gd.registry.has_file(Diagrams.FILE):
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
			var srec: Dictionary = db.get_record("sects", c.sect_id)
			var sk: String = str(srec.get("key", ""))
			if sk != "":
				sect_key = sk
		for entry in Diagrams.taught_at(gd, sect_key):
			if entry is Dictionary:
				var ed: Dictionary = entry as Dictionary
				if Diagrams.rank_reaches(c.sect_rank, str(ed.get("rank", ""))):
					sect_allowed[str(ed.get("id", ""))] = true

	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
	var lib_consts: Dictionary = gd.file("combat_library").get("constants", {})
	var slots_arr: Array = Array(lib_consts.get("slots_by_realm", [3, 4, 5, 6, 7]))
	var r: int = clampi(c.realm_index, 0, maxi(0, slots_arr.size() - 1))
	var slot_count: int = maxi(1, int(slots_arr[r]) + int(roundf(sh.total("bonus_slots"))))
	var tran_phap: int = c.skill_level("tran_phap")
	var eff: float = sh.total("reserve_eff_pct")
	var eff_factor: float = 1.0 - minf(eff, 50.0) / 100.0
	var reserve_cap: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
	var p_reserved: float = estimate_reserved_share(c, gd, db, sh, tree, control_hint, art_count)
	var max_res_add: float = reserve_cap + 1e-9 - p_reserved

	for raw_e in entries:
		var e: Dictionary = raw_e as Dictionary
		# Gate 5: source gate (sect rank or starter vs loose grade <= 1).
		if is_sect:
			var did: String = str(e["id"])
			if did != starter_id and not sect_allowed.has(did):
				continue
		else:
			if int(e["grade"]) > 1:
				continue
		# Gate 1: realm_min & tran_phap skill_min.
		if int(e["realm_min"]) > c.realm_index or int(e["skill_min"]) > tran_phap:
			continue
		# Gate 2: open_count(d, 1) <= slots_by_realm[r] + bonus_slots.
		if int(e["open_l1"]) > slot_count:
			continue
		# Gate 3: Diagrams.can_set(d, slot_count, p_reserved, eff, reserve_cap, l_eff=1).ok.
		if float(e["reserve_share"]) * eff_factor > max_res_add:
			continue
		out.append(e["d"])
	return out


## Pre-selects the best legal Combat Formation Diagram for NPC [param c] via [method Diagrams.choose] using
## lightweight [method art_tags_of] (`npc-builds.md` Rule 9a, Formula F6, `AC-NB-21`).
## Returns `{"id": d.id, "level": 1, "placement": pick.placement, "lay": true}` or `{}` when `npc_use == false`,
## no diagram passes all 5 eligibility gates, or best fit `<= fit_min`.
static func select_npc_diagram(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet = null,
	tree: DaoDoTree = null
) -> Dictionary:
	if c == null or gd == null or c.is_beast or c.is_player:
		return {}
	if gd.registry == null or not gd.registry.has_file(Diagrams.FILE):
		return {}
	if not bool(Diagrams.cfg(gd).get("npc_use", false)):
		return {}
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
	var control: Dictionary = sh.cached_control() as Dictionary \
		if sh.has_valid_cached_control(c) \
		else (CombatPower.controlled(c, gd, db, sh) if (db != null and not c.equipped.is_empty()) else {})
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
		"lay": true,
	}


## Refreshes [member Character.diagram] placement (or re-chooses a legal diagram when [param rechoose] is true
## or the prior diagram became un-settable) using lightweight [method art_tags_of] so `0` dead `art.id`s remain
## after `on_stage_up`, `on_breakthrough`, or `try_equip_acquired` (`npc-builds.md` Rules 6a-b, 9a, 10, `AC-NB-21`).
## Returns true iff `c.diagram` changed.
static func refresh_npc_diagram(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet = null,
	tree: DaoDoTree = null,
	rechoose: bool = false
) -> bool:
	if c == null or gd == null or c.is_beast or c.is_player:
		return false
	if gd.registry == null or not gd.registry.has_file(Diagrams.FILE):
		return false
	var npc_use: bool = bool(Diagrams.cfg(gd).get("npc_use", false))
	if not npc_use and c.diagram.is_empty():
		return false
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, tree)
	var control: Dictionary = sh.cached_control() as Dictionary \
		if sh.has_valid_cached_control(c) \
		else (CombatPower.controlled(c, gd, db, sh) if (db != null and not c.equipped.is_empty()) else {})
	var arts: Array = art_tags_of(c, gd, db, sh, control)
	var live_ids: Array = _art_id_list(arts)
	if npc_use:
		if rechoose or c.diagram.is_empty():
			var picked: Dictionary = select_npc_diagram(c, gd, db, sh, tree)
			if picked != c.diagram:
				c.diagram = picked
				return true
			return false
		var cur_id: String = str(c.diagram.get("id", ""))
		var rec_d: Dictionary = Diagrams.record_of(gd, cur_id)
		var lib_consts: Dictionary = gd.file("combat_library").get("constants", {})
		var slots_arr: Array = Array(lib_consts.get("slots_by_realm", [3, 4, 5, 6, 7]))
		var r: int = clampi(c.realm_index, 0, maxi(0, slots_arr.size() - 1))
		var slot_count: int = maxi(1, int(slots_arr[r]) + int(roundf(sh.total("bonus_slots"))))
		var tran_phap: int = c.skill_level("tran_phap")
		var lv: int = maxi(1, int(c.diagram.get("level", 1)))
		var l_eff: int = Diagrams.level_eff(gd, lv, tran_phap, c.has_capability(15), int(rec_d.get("max_level", 99))) if not rec_d.is_empty() else 1
		var p_res: float = estimate_reserved_share(c, gd, db, sh, tree, control, arts.size())
		var eff: float = sh.total("reserve_eff_pct")
		var reserve_cap: float = float(gd.file("combat_engine").get("K", {}).get("reserve_cap", 0.9))
		if rec_d.is_empty() or not bool(Diagrams.can_set(rec_d, slot_count, p_res, eff, reserve_cap, l_eff).ok):
			var replacement: Dictionary = select_npc_diagram(c, gd, db, sh, tree)
			if replacement != c.diagram:
				c.diagram = replacement
				return true
			return false
		var pl: Dictionary = Diagrams.place_for(gd, rec_d, arts, l_eff)
		if float(pl.fit) <= float(Diagrams.cfg(gd).get("fit_min", 0.0)):
			var replacement2: Dictionary = select_npc_diagram(c, gd, db, sh, tree)
			if replacement2 != c.diagram:
				c.diagram = replacement2
				return true
			return false
		var new_pl: Array = Array(pl.placement).duplicate()
		if new_pl != Array(c.diagram.get("placement", [])):
			c.diagram["placement"] = new_pl
			return true
		return false
	# npc_use == false with an existing (e.g., hand-authored) diagram: prune/re-place dead art.ids cleanly.
	if not _diagram_has_dead_arts(c.diagram, live_ids):
		return false
	var rec_auth: Dictionary = Dictionary(c.diagram.get("record", {}))
	if rec_auth.is_empty():
		rec_auth = Diagrams.record_of(gd, str(c.diagram.get("id", "")))
	if rec_auth.is_empty():
		var cleaned: Array = []
		var live_set: Dictionary = {}
		for lid in live_ids:
			live_set[str(lid)] = true
		for raw_p in Array(c.diagram.get("placement", [])):
			var ps: String = str(raw_p)
			cleaned.append(ps if live_set.has(ps) else "")
		c.diagram["placement"] = cleaned
		return true
	var lv_a: int = maxi(1, int(c.diagram.get("level", 1)))
	var l_eff_a: int = Diagrams.level_eff(gd, lv_a, c.skill_level("tran_phap"), c.has_capability(15), int(rec_auth.get("max_level", 99)))
	var pl_a: Dictionary = Diagrams.place_for(gd, rec_auth, arts, l_eff_a)
	c.diagram["placement"] = Array(pl_a.placement).duplicate()
	return true


static func _npc_traits_has(nt: Dictionary, target_id: String) -> bool:
	if nt.is_empty():
		return false
	if str(nt.get("calling", "")) == target_id:
		return true
	if str(nt.get("upbringing", "")) == target_id or str(nt.get("lifestyle", "")) == target_id:
		return true
	var pv: Variant = nt.get("personality", null)
	if pv is Array and (pv as Array).has(target_id):
		return true
	var fv: Variant = nt.get("fate", null)
	if fv is Array and (fv as Array).has(target_id):
		return true
	var gv: Variant = nt.get("gained", null)
	if gv is Array:
		for g in gv as Array:
			var gid: String = str((g as Dictionary).get("id", "")) if g is Dictionary else str(g)
			if gid == target_id:
				return true
	var tv: Variant = nt.get("talent", null)
	if tv is Array:
		for e in tv as Array:
			var tid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
			if tid == target_id:
				return true
	var path_v: Variant = nt.get("path", null)
	if path_v is Array and (path_v as Array).has(target_id):
		return true
	elif path_v is String and str(path_v) == target_id:
		return true
	var health_v: Variant = nt.get("health", null)
	if health_v is Array and (health_v as Array).has(target_id):
		return true
	elif health_v is String and str(health_v) == target_id:
		return true
	var cop_v: Variant = nt.get("coping", null)
	if cop_v is Dictionary:
		if str((cop_v as Dictionary).get("id", "")) == target_id:
			return true
	elif cop_v is String and str(cop_v) == target_id:
		return true
	return false


## True iff living non-player, non-beast [param c] qualifies for a Phase B4 real-fight talisman pouch
## (`c.skill_level("phu_luc") >= 1` OR `NpcTraits.held(c).has("talisman_maker")`; `npc-builds.md` Rule 9b, `AC-NB-22`).
static func is_talisman_pouch_eligible(c: Character) -> bool:
	if c == null or c.is_player or c.is_beast or not c.alive:
		return false
	if c.skill_level("phu_luc") >= 1:
		return true
	return _npc_traits_has(c.npc_traits, "talisman_maker")


## Deterministically generates (or cleanly replaces when [param clear_prior] is true) real-fight talisman pouch
## items for eligible `phu_luc >= 1` / `talisman_maker` NPC [param c] on keyed stream `"%s:npc_talisman:%s:%d"`
## (`0` `session.rng` draws; `npc-builds.md` Rule 9b, Formula F6, `AC-NB-22`).
## Strictly excludes `pha_canh`, `requires_pattern`, and `is_phu_bao == true`, stores real `WorldDB` items owned by
## `c.id`, and deletes superseded prior pouch item rows from [param db] on breakthrough refill (`0` tradable surplus leak).
static func populate_talisman_pouch(
	c: Character,
	gd: GameData,
	db: WorldDB,
	items: ItemFactory,
	game_seed: String,
	clear_prior: bool = false
) -> Array:
	if c == null or gd == null or db == null or items == null or c.is_player or c.is_beast or not c.alive:
		return []
	if gd.registry == null or not gd.registry.has_file(Talismans.CONFIG_FILE):
		return []
	if clear_prior and not c.talisman_pouch.is_empty():
		for entry in c.talisman_pouch:
			if entry is String:
				var old_id: String = str(entry)
				if old_id == "":
					continue
				var old_it: Dictionary = db.get_record("items", old_id)
				if not old_it.is_empty() and str(old_it.get("owner_id", "")) == c.id and not bool(old_it.get("is_phu_bao", false)):
					db.remove("items", old_id)
		c.talisman_pouch = []
	if not is_talisman_pouch_eligible(c):
		return c.talisman_pouch

	var r: int = clampi(c.realm_index, 0, maxi(0, gd.realms().size() - 1))
	var n_templates: int = 1 if r <= 1 else 2
	var nb_cfg: Dictionary = gd.world_gen().get("npc_builds", {})
	var lower_chance: float = clampf(float(nb_cfg.get("talisman_lower_tier_chance", 0.35)), 0.0, 1.0)
	var phu_luc_lv: int = c.skill_level("phu_luc")
	var pouch_qty: int = clampi(1 + int(floor(float(phu_luc_lv) / 3.0)), 1, 3)

	var has_shield_ward: bool = FighterCompiler.has_slotted_shield_ward(c, gd, db)
	var pool: Array = []
	for raw_t in Array(gd.file(Talismans.CONFIG_FILE).get("talismans", [])):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var tid: String = str(t.get("id", ""))
		if tid == "" or tid == "pha_canh":
			continue
		var cat: String = str(t.get("category", ""))
		if cat == "breakthrough":
			continue
		if bool(t.get("requires_pattern", false)) or bool(t.get("is_phu_bao", false)):
			continue
		var is_combat_or_prep: bool = (cat == "slotted_combat" or cat == "fight_prep" or bool(t.get("dual_use_combat", false)))
		if not is_combat_or_prep:
			continue
		if str(t.get("tier_mode", "scaled")) == "fixed" and t.get("fixed_tier", null) != null:
			if int(t.fixed_tier) > r:
				continue
		var el: String = str(t.get("element", ""))
		if el != "" and Talismans.element_match_purity(gd, c, el) <= 0.0:
			continue
		if cat == "fight_prep":
			var fp: Dictionary = t.get("fight_payload", {}) if t.get("fight_payload") is Dictionary else {}
			if str(fp.get("scope_gate", "")) == "has_slotted_shield_ward" and not has_shield_ward:
				continue
		pool.append(t)

	if pool.is_empty():
		c.talisman_pouch = []
		return []

	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("%s:npc_talisman:%s:%d" % [game_seed, c.id, r])
	var new_ids: Array = []
	var used_prep_slots: Dictionary = {}
	for _slot in n_templates:
		if pool.is_empty():
			break
		var idx: int = rng.randi_range(0, pool.size() - 1)
		var picked: Dictionary = pool[idx] as Dictionary
		pool.remove_at(idx)
		var tid: String = str(picked.get("id", ""))
		var p_use: String = str(picked.get("use", ""))
		if p_use == "prep_offense" or p_use == "prep_defense":
			used_prep_slots[p_use] = true
			pool = pool.filter(func(x): return str((x as Dictionary).get("use", "")) != p_use)
		var u: float = rng.randf()
		var pouch_tier: int = clampi(r - (1 if (u < lower_chance and r > 0) else 0), 0, r)
		var it: Dictionary = items.talisman(tid, pouch_qty, pouch_tier)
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
	if rec.is_empty() or not bool(rec.get("alive", false)) \
			or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
		return []
	if not Array(rec.get("talisman_pouch", [])).is_empty():
		return Array(rec.get("talisman_pouch", []))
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
func spawn_procedural_companions(game_seed: String, candidate_pids: Array = [], update_power: bool = true) -> Dictionary:
	var out := {
		"enabled": false,
		"beasts_spawned": 0,
		"colonies_spawned": 0,
		"beast_ids": [],
		"colony_owners": [],
	}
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

	var pids: Array = []
	if not candidate_pids.is_empty():
		pids = candidate_pids
	else:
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
		if pid == "":
			continue
		var rec: Dictionary = _db.get_record("people", pid)
		if rec.is_empty() or not bool(rec.get("alive", false)) \
				or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
			continue
		if rec.has("cast_key") or str(rec.get("created_by", "")) == "cast":
			continue
		var sks: Variant = rec.get("skills", {})
		var nt_lv: int = 0
		if sks is Dictionary and (sks as Dictionary).has("ngu_thu"):
			var nt_v: Variant = (sks as Dictionary)["ngu_thu"]
			nt_lv = int((nt_v as Dictionary).get("level", 0)) if nt_v is Dictionary else int(nt_v)
		var nt_raw: Variant = rec.get("npc_traits", null)
		var eligible: bool = nt_lv >= 1 or (nt_raw is Dictionary and _npc_traits_has(nt_raw as Dictionary, "beast_tamer"))
		if not eligible:
			continue

		var comp_rng := RandomNumberGenerator.new()
		comp_rng.seed = RngUtils.stable_hash("%s:npc_comp:%s" % [eff_seed, pid])
		var u_b: float = comp_rng.randf()
		var u_r: float = comp_rng.randf()
		var u_i: float = comp_rng.randf()
		var owner_r: int = clampi(int(rec.get("realm_index", 0)), 0, max_realm)
		var owner_changed: bool = false

		if beasts_spawned < beasts_max and u_b < beast_chance:
			var b_realm: int = clampi(owner_r - (1 if (u_r < 0.4 and owner_r > 0) else 0), 0, owner_r)
			var bid: String = BeastKeeper.create_procedural_beast(_gd, _db, rec, b_realm, comp_rng)
			if bid != "":
				beasts_spawned += 1
				(out["beast_ids"] as Array).append(bid)
				owner_changed = true
				rec = _db.get_record("people", pid)

		if colonies_spawned < colonies_max and u_i < insect_chance:
			var col_tier: int = clampi(mini(1, owner_r), 0, 1)
			var col: Dictionary = _Colonies.create_procedural_colony(_gd, _db, rec, col_tier, comp_rng)
			if not col.is_empty():
				colonies_spawned += 1
				(out["colony_owners"] as Array).append(pid)
				owner_changed = true

		if owner_changed and update_power:
			refresh_power(pid)

	out["beasts_spawned"] = beasts_spawned
	out["colonies_spawned"] = colonies_spawned
	return out
