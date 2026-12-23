class_name DaoLineages
extends RefCounted
## Named Blood (*Huyết Mạch*) & Master-Disciple (*Sư Môn*) Dao Lineages
## (`design/gdd/dynamic-ages-and-lineages.md` #52 Rules 10–11, Formula E; `ADR-0011` v2).
##
## Persists inside `world:w_world_ledgers["dao_lineages"]` under `SAVE_VERSION = 3` (zero new tables,
## hard cap `<= 128`). Never draws from `session.rng`; cap eviction honors GDD Rule 10 protection.

## Global cap on persisted lineage records (`#52` Rule 10).
const MAX_LINEAGES: int = 128
## Cap on stored `member_ids` per lineage (living + notable bounded sample).
const MAX_MEMBER_IDS: int = 16
## Non-stacking hard ceilings on inheritable cultivation & breakthrough bonuses (`#52` Formula E).
const CULT_BONUS_CAP: float = 0.08
const BT_BONUS_CAP: float = 0.03

## Valid lineage kinds.
const KIND_BLOOD := "blood"
const KIND_SU_MON := "su_mon"

## Canonical two-syllable Hán-Việt compound surnames (24-entry unified superset) preserved intact during surname extraction.
const COMPOUND_SURNAMES: PackedStringArray = [
	"Công Tôn",
	"Thượng Quan",
	"Tư Không",
	"Độc Cô",
	"Âu Dương",
	"Nam Cung",
	"Gia Cát",
	"Đông Phương",
	"Tây Môn",
	"Mộ Dung",
	"Hoàng Phủ",
	"Hạ Hầu",
	"Lệnh Hồ",
	"Vũ Văn",
	"Trưởng Tôn",
	"Bách Lý",
	"Đoan Mộc",
	"Tư Mã",
	"Tư Đồ",
	"Huyền Minh",
	"Bắc Minh",
	"Đông Quách",
	"Hiên Viên",
	"Uất Trì",
]

const _COMPOUND_SURNAMES_LOWER := {
	"công tôn": true,
	"thượng quan": true,
	"tư không": true,
	"độc cô": true,
	"âu dương": true,
	"nam cung": true,
	"gia cát": true,
	"đông phương": true,
	"tây môn": true,
	"mộ dung": true,
	"hoàng phủ": true,
	"hạ hầu": true,
	"lệnh hồ": true,
	"vũ văn": true,
	"trưởng tôn": true,
	"bách lý": true,
	"đoan mộc": true,
	"tư mã": true,
	"tư đồ": true,
	"huyền minh": true,
	"bắc minh": true,
	"đông quách": true,
	"hiên viên": true,
	"uất trì": true,
}

const _SU_MON_SUFFIXES_LOWER: PackedStringArray = [
	"nhất mạch",
	"tông mạch",
	"mạch",
	"đạo thống",
	"sư môn",
	"truyền thừa",
	"school",
	"lineage",
	"teaching line",
	"inheritance",
]

const _BLOOD_MARKERS_LOWER: PackedStringArray = [
	"gia tộc",
	"thế gia",
	"chi tộc",
	"tông tộc",
	"huyết mạch",
	"tộc",
	"clan",
	"house",
	"dynasty",
	"bloodline",
]

## Renown tier thresholds & per-tier bonuses (`0..3`, matching `#52` Rule 11 table 1:1).
const TIER_THRESHOLDS: PackedFloat64Array = [0.0, 25.0, 100.0, 250.0]
const TIER_CULT_BONUSES: PackedFloat64Array = [0.0, 0.025, 0.05, 0.08]
const TIER_BT_BONUSES: PackedFloat64Array = [0.0, 0.01, 0.02, 0.03]
## Extra boost from `blessed == true` (still strictly clamped under `0.08` / `0.03`).
const BLESSED_CULT_DELTA: float = 0.02
const BLESSED_BT_DELTA: float = 0.01

## Bootstrap caps so Y1200 seeding leaves generous headroom below 128 for live century milestones.
const _BOOTSTRAP_MAX_BLOOD: int = 44
const _BOOTSTRAP_MAX_SU_MON: int = 44
const _TREE_BRANCH_CAP: int = 12

## Per-WorldDB lazy reverse index `db_id -> {lineage_id: {pid: true}}` so S2 dirtying on
## lineage eviction / renown tier shifts runs in O(holders) instead of scanning all 5,000 people.
static var _holders_by_db: Dictionary = {}
## Per-WorldDB reverse index `db_id -> {obj_ref, lins_ref, lins_size, by_heir, by_founder}`
## so `on_person_death` exits in O(1) when the deceased is neither heir nor founder.
static var _role_idx_by_db: Dictionary = {}
static var _evictor_reg: bool = false


static func _ensure_evictor() -> void:
	if not _evictor_reg:
		_evictor_reg = true
		WorldDB.register_cache_evictor(&"DaoLineages", Callable(DaoLineages, "evict_db_cache"))


## Evicts cached lineage holder and role indices for [param db_id] (or all DBs when `db_id < 0`).
static func evict_db_cache(db_id: int) -> void:
	if db_id < 0:
		_holders_by_db.clear()
		_role_idx_by_db.clear()
	else:
		_holders_by_db.erase(db_id)
		_role_idx_by_db.erase(db_id)


## Invalidates the per-DB `by_heir`/`by_founder` reverse index (e.g. after native C++ clan creation).
static func invalidate_role_index(db_id: int) -> void:
	if db_id < 0:
		_role_idx_by_db.clear()
	else:
		_role_idx_by_db.erase(db_id)


static func _role_map_add(rmap: Dictionary, pid: String, lid: String) -> void:
	if pid == "" or lid == "":
		return
	var b_v: Variant = rmap.get(pid, null)
	if b_v is Dictionary:
		(b_v as Dictionary)[lid] = true
	else:
		rmap[pid] = {lid: true}


static func _role_map_remove(rmap: Dictionary, pid: String, lid: String) -> void:
	if pid == "" or lid == "":
		return
	var b_v: Variant = rmap.get(pid, null)
	if b_v is Dictionary:
		var bd: Dictionary = b_v as Dictionary
		bd.erase(lid)
		if bd.is_empty():
			rmap.erase(pid)


static func _ensure_role_index(db: WorldDB, lineages: Dictionary) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var ev: Variant = _role_idx_by_db.get(db_id, null)
	if ev is Dictionary:
		var ent: Dictionary = ev as Dictionary
		var wr: Variant = ent.get("obj_ref", null)
		if (
			wr is WeakRef and is_same((wr as WeakRef).get_ref(), db)
			and is_same(ent.get("lins_ref"), lineages)
			and int(ent.get("lins_size", -1)) == lineages.size()
		):
			return ent
	_ensure_evictor()
	if _role_idx_by_db.size() >= 16:
		var dead_k: Array = []
		for k in _role_idx_by_db:
			var dv: Variant = _role_idx_by_db[k]
			if not (dv is Dictionary) or not ((dv as Dictionary).get("obj_ref") is WeakRef) or ((dv as Dictionary)["obj_ref"] as WeakRef).get_ref() == null:
				dead_k.append(k)
		for k in dead_k: _role_idx_by_db.erase(k)
		if _role_idx_by_db.size() >= 16: _role_idx_by_db.clear()
	var by_heir: Dictionary = {}
	var by_founder: Dictionary = {}
	for raw_lid in lineages:
		var lv: Variant = lineages[raw_lid]
		if not (lv is Dictionary):
			continue
		var ld: Dictionary = lv as Dictionary
		var lid_s: String = str(raw_lid)
		_role_map_add(by_heir, str(ld.get("heir_id", "")).strip_edges(), lid_s)
		_role_map_add(by_founder, str(ld.get("founder_id", "")).strip_edges(), lid_s)
	var built := {
		"obj_ref": weakref(db),
		"lins_ref": lineages,
		"lins_size": lineages.size(),
		"by_heir": by_heir,
		"by_founder": by_founder,
	}
	_role_idx_by_db[db_id] = built
	return built


static func _role_idx_drop_lineage(db: WorldDB, lid: String, ld: Dictionary, new_size: int) -> void:
	var ev: Variant = _role_idx_by_db.get(db.get_instance_id(), null)
	if not (ev is Dictionary):
		return
	var ent: Dictionary = ev as Dictionary
	_role_map_remove(ent["by_heir"] as Dictionary, str(ld.get("heir_id", "")).strip_edges(), lid)
	_role_map_remove(ent["by_founder"] as Dictionary, str(ld.get("founder_id", "")).strip_edges(), lid)
	ent["lins_size"] = new_size


## Returns the per-WorldDB reverse lineage holder index (`lineage_id -> {pid: true}`) for C++ batch fast-paths.
static func holders_index_view(db: WorldDB) -> Dictionary:
	return _ensure_holders_index(db)


static func _ensure_holders_index(db: WorldDB) -> Dictionary:
	var db_id: int = db.get_instance_id()
	var idx_v: Variant = _holders_by_db.get(db_id, null)
	if idx_v is Dictionary:
		return idx_v as Dictionary
	if _holders_by_db.size() >= 16:
		_holders_by_db.clear()
	_ensure_evictor()
	var idx: Dictionary = {}
	var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
	for raw_p in living_src:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var dl_v: Variant = p.get("dao_lineage_id", null)
		var sm_v: Variant = p.get("su_mon_lineage_id", null)
		if dl_v == null and sm_v == null:
			continue
		var pid_v: Variant = p.get("id", null)
		if not (pid_v is String) or (pid_v as String) == "":
			continue
		var pid_s: String = pid_v as String
		if dl_v is String and (dl_v as String) != "":
			var dl_s: String = dl_v as String
			var b1_v: Variant = idx.get(dl_s, null)
			if b1_v is Dictionary:
				(b1_v as Dictionary)[pid_s] = true
			else:
				idx[dl_s] = {pid_s: true}
		if sm_v is String and (sm_v as String) != "":
			var sm_s: String = sm_v as String
			var b2_v: Variant = idx.get(sm_s, null)
			if b2_v is Dictionary:
				(b2_v as Dictionary)[pid_s] = true
			else:
				idx[sm_s] = {pid_s: true}
	_holders_by_db[db_id] = idx
	return idx


static func _record_holder_in_index(db: WorldDB, pid: String, lin_id: String) -> void:
	if db == null or pid == "" or lin_id == "":
		return
	var idx_v: Variant = _holders_by_db.get(db.get_instance_id(), null)
	if not (idx_v is Dictionary):
		return
	var idx: Dictionary = idx_v as Dictionary
	var b_v: Variant = idx.get(lin_id, null)
	if b_v is Dictionary:
		(b_v as Dictionary)[pid] = true
	else:
		idx[lin_id] = {pid: true}


## Returns the mutable `dao_lineages` dictionary inside `world:w_world_ledgers`, initializing
## backward-compatible defaults when absent on legacy `SAVE_VERSION = 3` saves.
static func ensure_store(db: WorldDB) -> Dictionary:
	if db == null:
		return {}
	var rec: Dictionary = WorldLedgers.ensure(db)
	if not (rec.get("dao_lineages") is Dictionary):
		rec["dao_lineages"] = {}
		db.put("world", rec)
	return rec["dao_lineages"] as Dictionary


## Enforces the hard global lineage ceiling (`<= max_cap`, default `128`) via deterministic GDD Rule 10
## eviction (unprotected extinct first, then lowest-renown unprotected active, protecting `renown_points >= 100`,
## `observer_watched` member/founder, and living players). Fast-path O(1) no-op when at or below cap.
static func enforce_cap(db: WorldDB, max_cap: int = MAX_LINEAGES) -> int:
	if db == null:
		return 0
	var lim: int = maxi(1, max_cap)
	var w_peek: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_peek.is_empty():
		return 0
	var lins_peek: Variant = w_peek.get("dao_lineages", null)
	if not (lins_peek is Dictionary) or (lins_peek as Dictionary).size() <= lim:
		return 0
	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary
	var evicted: int = 0
	while lineages.size() > lim:
		if not _evict_one_lineage(db, lineages):
			# Fallback deterministic eviction if every remaining lineage somehow had a living player.
			var keys: Array = lineages.keys()
			keys.sort()
			if keys.is_empty():
				break
			var drop_id: String = str(keys[0])
			var dv: Variant = lineages.get(drop_id, null)
			var mems: Array = Array((dv as Dictionary).get("member_ids", [])) if dv is Dictionary else []
			lineages.erase(drop_id)
			if dv is Dictionary:
				_role_idx_drop_lineage(db, drop_id, dv as Dictionary, lineages.size())
			_mark_all_lineage_holders_s2_dirty(db, drop_id, mems)
			var idx_ev_v: Variant = _holders_by_db.get(db.get_instance_id(), null)
			if idx_ev_v is Dictionary:
				(idx_ev_v as Dictionary).erase(drop_id)
		evicted += 1
	if evicted > 0:
		rec["dao_lineages"] = lineages
		db.put("world", rec)
	return evicted


## Converts cumulative [param renown_points] into one of the 4 discrete Renown tiers (`0..3`).
static func renown_tier_for_points(renown_points: float) -> int:
	if renown_points >= TIER_THRESHOLDS[3]:
		return 3
	if renown_points >= TIER_THRESHOLDS[2]:
		return 2
	if renown_points >= TIER_THRESHOLDS[1]:
		return 1
	return 0


## Computes strictly clamped `{"cult_bonus": [0.0..0.08], "bt_bonus": [0.0..0.03]}` for a given
## renown tier (`0..3`) and optional [param blessed] flag.
static func bonuses_for_tier(renown_tier: int, blessed: bool = false) -> Dictionary:
	var t: int = clampi(renown_tier, 0, 3)
	var cb: float = TIER_CULT_BONUSES[t] + (BLESSED_CULT_DELTA if blessed else 0.0)
	var bb: float = TIER_BT_BONUSES[t] + (BLESSED_BT_DELTA if blessed else 0.0)
	return {
		"cult_bonus": clampf(cb, 0.0, CULT_BONUS_CAP),
		"bt_bonus": clampf(bb, 0.0, BT_BONUS_CAP),
	}


## Registers a named `"blood"` (*Huyết Mạch*) or `"su_mon"` (*Sư Môn*) lineage in
## `world:w_world_ledgers["dao_lineages"]`, enforcing cap `<= 128`, linking `people[founder_id]`,
## and optionally emitting a `"lineage_founded"` chronicle event with the shared `ProseComposer` payload.
## Idempotent per `(founder_id, kind)`.
static func register_lineage(
	db: WorldDB,
	founder_id: String,
	kind: String,
	lineage_name: String,
	founded_year: int,
	sect_id: String = "",
	initial_points: float = 15.0,
	emit_event: bool = true,
	season: int = 0,
	lineage_parts_override: Dictionary = {}
) -> Dictionary:
	if db == null or founder_id == "":
		return {}
	var clean_kind: String = kind.strip_edges().to_lower()
	if clean_kind != KIND_BLOOD and clean_kind != KIND_SU_MON:
		return {}
	var people_tbl: Dictionary = db.table_view("people")
	var f_v: Variant = people_tbl.get(founder_id, null)
	if not (f_v is Dictionary):
		return {}
	var founder: Dictionary = f_v as Dictionary

	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary

	# Idempotency check: reuse existing lineage if founder already founded this kind.
	var lin_id: String = "lin_%s_%s" % [clean_kind, founder_id]
	var existing_v: Variant = lineages.get(lin_id, null)
	if existing_v is Dictionary:
		return (existing_v as Dictionary).duplicate(false)

	# Enforce global cap <= 128 via deterministic GDD Rule 10 eviction.
	while lineages.size() >= MAX_LINEAGES:
		if not _evict_one_lineage(db, lineages):
			return {}

	var actor_name: String = str(founder.get("name", founder_id)).strip_edges()
	var surname_tok: String = extract_surname(actor_name)
	var bare_founder: String = surname_tok if clean_kind == KIND_BLOOD else actor_name
	var eff_parts: Dictionary = {}
	if not lineage_parts_override.is_empty():
		var ov_founder: String = str(lineage_parts_override.get("founder", bare_founder)).strip_edges()
		if ov_founder == "":
			ov_founder = bare_founder
		var ov_surname: String = str(lineage_parts_override.get("surname", surname_tok)).strip_edges()
		if ov_surname == "":
			ov_surname = extract_surname(ov_founder)
		eff_parts = {
			"founder": ov_founder,
			"surname": ov_surname,
			"kind": clean_kind,
			"style": int(lineage_parts_override.get("style", 0)),
		}
	else:
		eff_parts = {
			"founder": bare_founder,
			"surname": surname_tok,
			"kind": clean_kind,
			"style": int(RngUtils.stable_hash("lineage_style:" + lin_id) % 4),
		}
	var eff_name: String = lineage_name.strip_edges()
	if eff_name == "":
		eff_name = (
			format_su_mon_name(str(eff_parts["founder"]))
			if clean_kind == KIND_SU_MON
			else format_blood_name(str(eff_parts["surname"]))
		)
	elif clean_kind == KIND_SU_MON and eff_name == actor_name:
		eff_name = format_su_mon_name(eff_name)
	elif clean_kind == KIND_BLOOD and (eff_name == surname_tok or eff_name == actor_name):
		eff_name = format_blood_name(eff_name)
	var eff_sect: String = sect_id.strip_edges()
	if eff_sect == "":
		eff_sect = str(founder.get("sect_id", "")).strip_edges()

	var pts: float = maxf(0.0, initial_points)
	var r_tier: int = renown_tier_for_points(pts)
	var bonuses: Dictionary = bonuses_for_tier(r_tier, false)

	var entry := {
		"id": lin_id,
		"name": eff_name,
		"lineage_parts": eff_parts,
		"kind": clean_kind,
		"founder_id": founder_id,
		"founded_year": founded_year,
		"sect_id": eff_sect,
		"renown": r_tier,
		"renown_points": pts,
		"cult_bonus": float(bonuses["cult_bonus"]),
		"bt_bonus": float(bonuses["bt_bonus"]),
		"blessed": false,
		"member_ids": [founder_id],
		"heir_id": "",
	}
	lineages[lin_id] = entry
	var ridx_reg_v: Variant = _role_idx_by_db.get(db.get_instance_id(), null)
	if ridx_reg_v is Dictionary:
		var ridx_reg: Dictionary = ridx_reg_v as Dictionary
		if is_same(ridx_reg.get("lins_ref"), lineages):
			_role_map_add(ridx_reg["by_founder"] as Dictionary, founder_id.strip_edges(), lin_id)
			ridx_reg["lins_size"] = lineages.size()
	_bind_person_lineage(founder, lin_id, clean_kind, db, founder_id)
	db.set_person_flag_raw(founder_id, "has_ledger_or_biography_milestone", true)
	db.mark_s2_only_dirty(founder_id)

	if emit_event:
		var place_id: String = str(founder.get("location_id", ""))
		var ev_places: Array = [place_id] if place_id != "" else []
		var lin_slots := {
			"lineage_kind": clean_kind,
			"lineage_name": eff_name,
			"lineage_parts": eff_parts,
			"actor": actor_name,
		}
		if eff_sect != "":
			lin_slots["sect_id"] = eff_sect
		if place_id != "":
			lin_slots["place_id"] = place_id
		db.log_event_owned(
			founded_year,
			season,
			"lineage_founded",
			"",
			[founder_id],
			ev_places,
			[],
			{
				"lineage_id": lin_id,
				"lineage_kind": clean_kind,
				"lineage_name": eff_name,
				"lineage_parts": eff_parts,
				"founder_id": founder_id,
				"prose": {
					"comp_id": "lineage_founded",
					"slots": lin_slots,
				},
			}
		)

	return entry.duplicate(false)


## Enrolls [param pid] into lineage [param lineage_id], keeping `member_ids` bounded (`<= 16`),
## updating `heir_id` cleanly when vacant/dead, and linking `people[pid]["dao_lineage_id"]`.
static func enroll_member(db: WorldDB, lineage_id: String, pid: String) -> bool:
	if db == null or lineage_id == "" or pid == "":
		return false
	var people_tbl: Dictionary = db.table_view("people")
	var p_v: Variant = people_tbl.get(pid, null)
	if not (p_v is Dictionary):
		return false
	var p: Dictionary = p_v as Dictionary

	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary
	var lin_v: Variant = lineages.get(lineage_id, null)
	if not (lin_v is Dictionary):
		return false
	var lin: Dictionary = lin_v as Dictionary
	var members: Array = Array(lin.get("member_ids", []))
	var founder_id: String = str(lin.get("founder_id", ""))
	var heir_id: String = str(lin.get("heir_id", ""))
	var kind: String = str(lin.get("kind", KIND_BLOOD))

	if not members.has(pid):
		if members.size() >= MAX_MEMBER_IDS:
			# Evict oldest dead non-founder, non-heir member first; else oldest non-founder.
			var drop_idx: int = -1
			for i in members.size():
				var mid: String = str(members[i])
				if mid == founder_id or mid == heir_id:
					continue
				var mp_v: Variant = people_tbl.get(mid, null)
				if not (mp_v is Dictionary) or not bool((mp_v as Dictionary).get("alive", false)):
					drop_idx = i
					break
			if drop_idx < 0:
				for i in members.size():
					var mid2: String = str(members[i])
					if mid2 != founder_id and mid2 != heir_id:
						drop_idx = i
						break
			if drop_idx >= 0:
				members.remove_at(drop_idx)
		members.append(pid)
		lin["member_ids"] = members

	if pid != founder_id and bool(p.get("alive", false)):
		var heir_alive: bool = false
		if heir_id != "":
			var hp_v: Variant = people_tbl.get(heir_id, null)
			heir_alive = hp_v is Dictionary and bool((hp_v as Dictionary).get("alive", false))
		if heir_id == "" or not heir_alive:
			lin["heir_id"] = pid
			var ridx_en_v: Variant = _role_idx_by_db.get(db.get_instance_id(), null)
			if ridx_en_v is Dictionary and is_same((ridx_en_v as Dictionary).get("lins_ref"), lineages):
				var bh_en: Dictionary = (ridx_en_v as Dictionary)["by_heir"] as Dictionary
				_role_map_remove(bh_en, heir_id.strip_edges(), lineage_id)
				_role_map_add(bh_en, pid.strip_edges(), lineage_id)

	_bind_person_lineage(p, lineage_id, kind, db, pid)
	db.mark_s2_only_dirty(pid)
	return true


## Handles lineage heir succession when [param dead_id] dies: if [param dead_id] was a lineage's
## `heir_id` (or `founder_id` with no living heir), deterministically elects the highest-realm,
## then oldest (logical age), then lexicographically lowest living member as the new `heir_id`.
## Returns the sorted list of lineage IDs whose `heir_id` was updated.
static func on_person_death(
	db: WorldDB, dead_id: String, _dead_rec: Dictionary = {}
) -> Array[String]:
	var changed_ids: Array[String] = []
	if db == null or dead_id == "":
		return changed_ids
	var w_rec_ro: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec_ro.is_empty() or not (w_rec_ro.get("dao_lineages") is Dictionary):
		return changed_ids
	var lineages_ro: Dictionary = w_rec_ro["dao_lineages"] as Dictionary
	if lineages_ro.is_empty():
		return changed_ids

	var ridx: Dictionary = _ensure_role_index(db, lineages_ro)
	var by_heir_ro: Dictionary = ridx["by_heir"] as Dictionary
	var by_founder_ro: Dictionary = ridx["by_founder"] as Dictionary
	var h_bkt_v: Variant = by_heir_ro.get(dead_id, null)
	var f_bkt_v: Variant = by_founder_ro.get(dead_id, null)
	if h_bkt_v == null and f_bkt_v == null:
		return changed_ids

	var people_tbl: Dictionary = db.table_view("people")
	var affected_lids: Array[String] = []
	var seen_lids: Dictionary = {}
	if h_bkt_v is Dictionary:
		for raw_hlid in h_bkt_v as Dictionary:
			var hlid: String = str(raw_hlid)
			var lv_h: Variant = lineages_ro.get(hlid, null)
			if lv_h is Dictionary and str((lv_h as Dictionary).get("heir_id", "")).strip_edges() == dead_id:
				seen_lids[hlid] = true
				affected_lids.append(hlid)
	if f_bkt_v is Dictionary:
		for raw_flid in f_bkt_v as Dictionary:
			var flid: String = str(raw_flid)
			if seen_lids.has(flid):
				continue
			var lv_f: Variant = lineages_ro.get(flid, null)
			if not (lv_f is Dictionary):
				continue
			var ld_f: Dictionary = lv_f as Dictionary
			if str(ld_f.get("founder_id", "")).strip_edges() != dead_id:
				continue
			var cur_heir_f: String = str(ld_f.get("heir_id", "")).strip_edges()
			var heir_alive: bool = false
			if cur_heir_f != "" and cur_heir_f != dead_id:
				var hp_v: Variant = people_tbl.get(cur_heir_f, null)
				heir_alive = hp_v is Dictionary and bool((hp_v as Dictionary).get("alive", false))
			if not heir_alive:
				affected_lids.append(flid)
	if affected_lids.is_empty():
		return changed_ids
	affected_lids.sort()

	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary
	var has_dirty_age: bool = db.has_dirty_ages()
	var s2_ages: PackedFloat64Array = db.s2_age_view() if has_dirty_age else PackedFloat64Array()
	var s2_dirty: PackedByteArray = db.s2_age_dirty_view() if has_dirty_age else PackedByteArray()
	var pslot: Dictionary = db.person_slots_view() if has_dirty_age else {}
	var any_changed: bool = false

	for lid in affected_lids:
		var lin_v: Variant = lineages.get(lid, null)
		if not (lin_v is Dictionary):
			continue
		var lin: Dictionary = lin_v as Dictionary
		var members: Array = Array(lin.get("member_ids", []))
		var kind: String = str(lin.get("kind", KIND_BLOOD))
		var founder_id_l: String = str(lin.get("founder_id", "")).strip_edges()
		var cand_set: Dictionary = {}
		for raw_mid in members:
			var mid: String = str(raw_mid).strip_edges()
			if mid != "" and mid != dead_id and mid != founder_id_l:
				cand_set[mid] = true
		if kind == KIND_BLOOD:
			for raw_kid in db.children_of(dead_id):
				var kid: String = str(raw_kid).strip_edges()
				if kid != "" and kid != dead_id and kid != founder_id_l:
					cand_set[kid] = true

		var best_id: String = ""
		var best_realm: int = -1
		var best_age: float = -1.0
		for raw_cid in cand_set:
			var cid: String = str(raw_cid)
			var cp_v: Variant = people_tbl.get(cid, null)
			if not (cp_v is Dictionary):
				continue
			var cp: Dictionary = cp_v as Dictionary
			if not bool(cp.get("alive", false)) or bool(cp.get("is_beast", false)):
				continue
			var cr: int = int(cp.get("realm_index", 0))
			var ca: float = float(cp.get("age", 0.0))
			if has_dirty_age:
				var sl_v: Variant = pslot.get(cid, null)
				if sl_v != null:
					var sl: int = int(sl_v)
					if sl >= 0 and sl < s2_dirty.size() and s2_dirty[sl] == 1 and sl < s2_ages.size():
						ca = s2_ages[sl]
			var better: bool = false
			if best_id == "":
				better = true
			elif cr != best_realm:
				better = cr > best_realm
			elif not is_equal_approx(ca, best_age):
				better = ca > best_age
			elif cid < best_id:
				better = true
			if better:
				best_id = cid
				best_realm = cr
				best_age = ca

		var prev_heir_l: String = str(lin.get("heir_id", ""))
		if prev_heir_l != best_id:
			lin["heir_id"] = best_id
			if is_same(ridx.get("lins_ref"), lineages):
				_role_map_remove(by_heir_ro, prev_heir_l.strip_edges(), lid)
				_role_map_add(by_heir_ro, best_id, lid)
			if best_id != "" and not members.has(best_id):
				if members.size() >= MAX_MEMBER_IDS:
					var f_id: String = str(lin.get("founder_id", ""))
					var drop_idx: int = -1
					for i in members.size():
						var mid_d: String = str(members[i])
						if mid_d == f_id:
							continue
						var mp_v: Variant = people_tbl.get(mid_d, null)
						if not (mp_v is Dictionary) or not bool((mp_v as Dictionary).get("alive", false)):
							drop_idx = i
							break
					if drop_idx >= 0:
						members.remove_at(drop_idx)
				if members.size() < MAX_MEMBER_IDS:
					members.append(best_id)
					lin["member_ids"] = members
			any_changed = true
			changed_ids.append(lid)

	if any_changed:
		db.put("world", rec)
	return changed_ids


## Adjusts lineage renown by [param delta] (Formula E), recomputes `renown` (`0..3`), and clamps
## `cult_bonus` (`<= 0.08`) and `bt_bonus` (`<= 0.03`).
static func add_renown(db: WorldDB, lineage_id: String, delta: float, return_copy: bool = true) -> Dictionary:
	if db == null or lineage_id == "":
		return {}
	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary
	var lin_v: Variant = lineages.get(lineage_id, null)
	if not (lin_v is Dictionary):
		return {}
	var lin: Dictionary = lin_v as Dictionary
	var prev_tier: int = clampi(int(lin.get("renown", 0)), 0, 3)
	var pts: float = maxf(0.0, float(lin.get("renown_points", TIER_THRESHOLDS[prev_tier])) + delta)
	var r_tier: int = renown_tier_for_points(pts)
	var blessed: bool = bool(lin.get("blessed", false))
	var bonuses: Dictionary = bonuses_for_tier(r_tier, blessed)
	lin["renown_points"] = pts
	lin["renown"] = r_tier
	lin["cult_bonus"] = float(bonuses["cult_bonus"])
	lin["bt_bonus"] = float(bonuses["bt_bonus"])
	if r_tier != prev_tier:
		_mark_all_lineage_holders_s2_dirty(db, lineage_id, Array(lin.get("member_ids", [])))
	return lin.duplicate(true) if return_copy else lin


## Sets the `blessed` flag on lineage [param lineage_id] while strictly honoring hard caps (`<= +8% / +3%`).
static func set_blessed(db: WorldDB, lineage_id: String, blessed: bool) -> Dictionary:
	if db == null or lineage_id == "":
		return {}
	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary
	var lin_v: Variant = lineages.get(lineage_id, null)
	if not (lin_v is Dictionary):
		return {}
	var lin: Dictionary = lin_v as Dictionary
	var prev_blessed: bool = bool(lin.get("blessed", false))
	lin["blessed"] = blessed
	var r_tier: int = clampi(int(lin.get("renown", 0)), 0, 3)
	var bonuses: Dictionary = bonuses_for_tier(r_tier, blessed)
	lin["cult_bonus"] = float(bonuses["cult_bonus"])
	lin["bt_bonus"] = float(bonuses["bt_bonus"])
	if prev_blessed != blessed:
		_mark_all_lineage_holders_s2_dirty(db, lineage_id, Array(lin.get("member_ids", [])))
	return lin.duplicate(true)


static func _mark_all_lineage_holders_s2_dirty(
	db: WorldDB, lineage_id: String, member_ids: Array
) -> void:
	for raw_mid in member_ids:
		db.mark_s2_only_dirty(raw_mid as String if raw_mid is String else str(raw_mid))
	if db.count("people") < 256:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if p.get("dao_lineage_id") == lineage_id or p.get("su_mon_lineage_id") == lineage_id:
				var pid_v: Variant = p.get("id", null)
				if pid_v is String and (pid_v as String) != "":
					db.mark_s2_only_dirty(pid_v as String)
		return
	var idx: Dictionary = _ensure_holders_index(db)
	var bucket_v: Variant = idx.get(lineage_id, null)
	if bucket_v is Dictionary:
		for hpid in bucket_v as Dictionary:
			db.mark_s2_only_dirty(hpid as String if hpid is String else str(hpid))


## Deterministic Y1200 bootstrap of initial major cast Bloodlines (*Huyết Mạch*) and Master-Disciple
## (*Sư Môn*) lineages from existing `people` (`parent_id`, `master_id`) and `ties` (`pin.su_do`).
## Idempotent and consumes zero `session.rng` draws.
static func bootstrap_initial_lineages(db: WorldDB, start_year: int = 1200) -> Dictionary:
	var summary := {"blood_added": 0, "su_mon_added": 0, "total_lineages": 0}
	if db == null:
		return summary
	var rec: Dictionary = WorldLedgers.ensure(db)
	var lineages: Dictionary = rec["dao_lineages"] as Dictionary
	var people_tbl: Dictionary = db.table_view("people")
	if people_tbl.is_empty():
		summary["total_lineages"] = lineages.size()
		return summary

	# Build deterministic reverse maps: children_by_parent and disciples_by_master.
	var children_by_parent: Dictionary = {}
	var disciples_by_master: Dictionary = {}
	var sorted_pids: Array[String] = []
	for raw_pid in people_tbl:
		sorted_pids.append(str(raw_pid))
	sorted_pids.sort()

	for pid in sorted_pids:
		var pv: Variant = people_tbl.get(pid, null)
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if bool(p.get("is_beast", false)):
			continue
		for pk in ["parent_id", "co_parent_id"]:
			var par_id: String = str(p.get(pk, "")).strip_edges()
			if par_id != "" and par_id != pid and people_tbl.has(par_id):
				if not children_by_parent.has(par_id):
					children_by_parent[par_id] = []
				var clist: Array = children_by_parent[par_id] as Array
				if not clist.has(pid):
					clist.append(pid)
		var mid: String = str(p.get("master_id", "")).strip_edges()
		if mid != "" and mid != pid and people_tbl.has(mid):
			if not disciples_by_master.has(mid):
				disciples_by_master[mid] = []
			var dlist: Array = disciples_by_master[mid] as Array
			if not dlist.has(pid):
				dlist.append(pid)

	# Also harvest `pin.su_do` ties in canonical sorted tie order.
	var ties_tbl: Dictionary = db.table_view("ties")
	var sorted_tids: Array[String] = []
	for raw_tid in ties_tbl:
		sorted_tids.append(str(raw_tid))
	sorted_tids.sort()
	for tid in sorted_tids:
		var tv: Variant = ties_tbl.get(tid, null)
		if not (tv is Dictionary):
			continue
		var t: Dictionary = tv as Dictionary
		var pin_v: Variant = t.get("pin", null)
		if not (pin_v is Dictionary):
			continue
		var sd_master: String = str((pin_v as Dictionary).get("su_do", "")).strip_edges()
		if sd_master == "" or not people_tbl.has(sd_master):
			continue
		var a_id: String = str(t.get("a", "")).strip_edges()
		var b_id: String = str(t.get("b", "")).strip_edges()
		var disc_id: String = b_id if a_id == sd_master else (a_id if b_id == sd_master else "")
		if disc_id != "" and people_tbl.has(disc_id):
			if not disciples_by_master.has(sd_master):
				disciples_by_master[sd_master] = []
			var dlist2: Array = disciples_by_master[sd_master] as Array
			if not dlist2.has(disc_id):
				dlist2.append(disc_id)

	# Rank candidate bloodline founders deterministically (highest ancestor with descendants).
	var blood_cands: Array[Dictionary] = []
	for par_id_v in children_by_parent:
		var par_id: String = str(par_id_v)
		var par: Dictionary = people_tbl[par_id] as Dictionary
		if bool(par.get("is_beast", false)):
			continue
		# Prefer root ancestors (whose own parent isn't also a listed parent) so families don't fragment.
		var own_par: String = str(par.get("parent_id", "")).strip_edges()
		if own_par != "" and children_by_parent.has(own_par):
			continue
		var kids: Array = children_by_parent[par_id] as Array
		var realm_i: int = int(par.get("realm_index", 0))
		var is_cast: bool = str(par.get("cast_key", "")).strip_edges() != ""
		if not is_cast and realm_i < 2 and kids.size() < 2:
			continue
		var score: int = realm_i * 100 + (80 if is_cast else 0) + kids.size() * 25
		blood_cands.append({"pid": par_id, "score": score, "kids": kids})

	blood_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["score"])
		var sb: int = int(b["score"])
		if sa != sb:
			return sa > sb
		return str(a["pid"]) < str(b["pid"])
	)

	var blood_added: int = 0
	for bc in blood_cands:
		if blood_added >= _BOOTSTRAP_MAX_BLOOD or lineages.size() >= MAX_LINEAGES:
			break
		var fid: String = str(bc["pid"])
		var lin_id: String = "lin_%s_%s" % [KIND_BLOOD, fid]
		if lineages.has(lin_id):
			continue
		var f_rec: Dictionary = people_tbl[fid] as Dictionary
		var init_pts: float = _initial_renown_points(f_rec, (bc["kids"] as Array).size())
		var created: Dictionary = register_lineage(
			db, fid, KIND_BLOOD, "", start_year, str(f_rec.get("sect_id", "")), init_pts, false, 0
		)
		if created.is_empty():
			continue
		var cid_list: Array = (bc["kids"] as Array).duplicate()
		cid_list.sort()
		for kid_v in cid_list:
			var kid_id: String = str(kid_v)
			enroll_member(db, str(created["id"]), kid_id)
			# Also enroll grandchildren if present.
			if children_by_parent.has(kid_id):
				var gkids: Array = (children_by_parent[kid_id] as Array).duplicate()
				gkids.sort()
				for gk_v in gkids:
					enroll_member(db, str(created["id"]), str(gk_v))
		blood_added += 1

	# Rank candidate Su Mon (Master-Disciple) founders deterministically.
	var sumon_cands: Array[Dictionary] = []
	for mid_v in disciples_by_master:
		var mid: String = str(mid_v)
		var mrec: Dictionary = people_tbl[mid] as Dictionary
		if bool(mrec.get("is_beast", false)):
			continue
		var discs: Array = disciples_by_master[mid] as Array
		var realm_i: int = int(mrec.get("realm_index", 0))
		var is_cast: bool = str(mrec.get("cast_key", "")).strip_edges() != ""
		var rk: String = str(mrec.get("sect_rank", "")).strip_edges().to_lower()
		var is_elder: bool = rk in ["tong_chu", "thai_thuong", "truong_lao", "retired_head"]
		if not is_cast and not is_elder and realm_i < 2:
			continue
		var score: int = realm_i * 100 + (90 if is_elder else 0) + (60 if is_cast else 0) + discs.size() * 20
		sumon_cands.append({"pid": mid, "score": score, "discs": discs})

	sumon_cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = int(a["score"])
		var sb: int = int(b["score"])
		if sa != sb:
			return sa > sb
		return str(a["pid"]) < str(b["pid"])
	)

	var sumon_added: int = 0
	for sc in sumon_cands:
		if sumon_added >= _BOOTSTRAP_MAX_SU_MON or lineages.size() >= MAX_LINEAGES:
			break
		var mid: String = str(sc["pid"])
		var lin_id: String = "lin_%s_%s" % [KIND_SU_MON, mid]
		if lineages.has(lin_id):
			continue
		var m_rec: Dictionary = people_tbl[mid] as Dictionary
		var init_pts: float = _initial_renown_points(m_rec, (sc["discs"] as Array).size())
		var created: Dictionary = register_lineage(
			db, mid, KIND_SU_MON, "", start_year, str(m_rec.get("sect_id", "")), init_pts, false, 0
		)
		if created.is_empty():
			continue
		var d_list: Array = (sc["discs"] as Array).duplicate()
		d_list.sort()
		for did_v in d_list:
			enroll_member(db, str(created["id"]), str(did_v))
		sumon_added += 1

	summary["blood_added"] = blood_added
	summary["su_mon_added"] = sumon_added
	summary["total_lineages"] = ensure_store(db).size()
	return summary


## Formula E: returns strictly non-stacking, clamped inheritable bonuses
## `{"cult_bonus": float <= 0.08, "bt_bonus": float <= 0.03}` across all lineages held by [param person].
static func get_lineage_bonus(db: WorldDB, person: Dictionary) -> Dictionary:
	var out := {"cult_bonus": 0.0, "bt_bonus": 0.0}
	if db == null or person.is_empty():
		return out
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec.is_empty() or not (w_rec.get("dao_lineages") is Dictionary):
		return out
	var lineages: Dictionary = w_rec["dao_lineages"] as Dictionary
	if lineages.is_empty():
		return out

	var max_cult: float = 0.0
	var max_bt: float = 0.0
	var checked: Dictionary = {}

	for key_name in ["dao_lineage_id", "su_mon_lineage_id"]:
		var lid: String = str(person.get(key_name, "")).strip_edges()
		if lid == "" or checked.has(lid):
			continue
		checked[lid] = true
		var lv: Variant = lineages.get(lid, null)
		if lv is Dictionary:
			var ld: Dictionary = lv as Dictionary
			var r_tier: int = clampi(int(ld.get("renown", 0)), 0, 3)
			var b_calc: Dictionary = bonuses_for_tier(r_tier, bool(ld.get("blessed", false)))
			var cb: float = clampf(maxf(float(ld.get("cult_bonus", 0.0)), float(b_calc["cult_bonus"])), 0.0, CULT_BONUS_CAP)
			var bb: float = clampf(maxf(float(ld.get("bt_bonus", 0.0)), float(b_calc["bt_bonus"])), 0.0, BT_BONUS_CAP)
			max_cult = maxf(max_cult, cb)
			max_bt = maxf(max_bt, bb)

	# Fallback scan only when person lacks direct lineage backlink keys (O(1) for all enrolled members).
	var pid: String = str(person.get("id", "")).strip_edges()
	if pid != "" and checked.is_empty():
		for raw_lid in lineages:
			var lids: String = str(raw_lid)
			if checked.has(lids):
				continue
			var lv2: Variant = lineages[raw_lid]
			if not (lv2 is Dictionary):
				continue
			var ld2: Dictionary = lv2 as Dictionary
			var is_mem: bool = str(ld2.get("founder_id", "")) == pid
			if not is_mem:
				var mems_v: Variant = ld2.get("member_ids", null)
				if mems_v is Array and (mems_v as Array).has(pid):
					is_mem = true
			if is_mem:
				checked[lids] = true
				var r_tier2: int = clampi(int(ld2.get("renown", 0)), 0, 3)
				var b_calc2: Dictionary = bonuses_for_tier(r_tier2, bool(ld2.get("blessed", false)))
				var cb2: float = clampf(maxf(float(ld2.get("cult_bonus", 0.0)), float(b_calc2["cult_bonus"])), 0.0, CULT_BONUS_CAP)
				var bb2: float = clampf(maxf(float(ld2.get("bt_bonus", 0.0)), float(b_calc2["bt_bonus"])), 0.0, BT_BONUS_CAP)
				max_cult = maxf(max_cult, cb2)
				max_bt = maxf(max_bt, bb2)

	out["cult_bonus"] = clampf(max_cult, 0.0, CULT_BONUS_CAP)
	out["bt_bonus"] = clampf(max_bt, 0.0, BT_BONUS_CAP)
	return out


## Builds a pure read-only clickable 3-generation ancestor/self/descendant + master/disciple
## lineage tree DTO for `CharacterWindow` (`Phase 4`).
static func build_3gen_tree(db: WorldDB, pid: String) -> Dictionary:
	var empty_out := {
		"subject": {},
		"lineage": {},
		"su_mon_lineage": {},
		"bonus": {"cult_bonus": 0.0, "bt_bonus": 0.0},
		"blood": {
			"grandparents": [],
			"parents": [],
			"siblings": [],
			"children": [],
			"grandchildren": [],
		},
		"su_mon": {
			"grandmasters": [],
			"masters": [],
			"disciples": [],
			"granddisciples": [],
		},
	}
	if db == null or pid == "":
		return empty_out
	var people_tbl: Dictionary = db.table_view("people")
	var subj_v: Variant = people_tbl.get(pid, null)
	if not (subj_v is Dictionary):
		return empty_out
	var subj: Dictionary = subj_v as Dictionary

	# 1. Blood parents & grandparents.
	var parent_ids: Array[String] = _parent_ids_of(subj, people_tbl)
	var grandparent_ids: Array[String] = []
	var gp_seen: Dictionary = {}
	for par_id in parent_ids:
		var par_rec: Dictionary = people_tbl[par_id] as Dictionary
		for gp_id in _parent_ids_of(par_rec, people_tbl):
			if gp_id != pid and not gp_seen.has(gp_id):
				gp_seen[gp_id] = true
				grandparent_ids.append(gp_id)
	grandparent_ids.sort()

	# 2. Blood children, siblings & grandchildren (single deterministic scan over `people`).
	var child_ids: Array[String] = []
	var sibling_ids: Array[String] = []
	var parent_set: Dictionary = {}
	for par_id in parent_ids:
		parent_set[par_id] = true

	var children_by_par_local: Dictionary = {}
	for raw_oid in people_tbl:
		var oid: String = str(raw_oid)
		var ov: Variant = people_tbl[raw_oid]
		if not (ov is Dictionary):
			continue
		var orec: Dictionary = ov as Dictionary
		var op1: String = str(orec.get("parent_id", "")).strip_edges()
		var op2: String = str(orec.get("co_parent_id", "")).strip_edges()
		if oid != pid:
			if op1 == pid or op2 == pid:
				child_ids.append(oid)
			elif not parent_set.is_empty() and ((op1 != "" and parent_set.has(op1)) or (op2 != "" and parent_set.has(op2))):
				sibling_ids.append(oid)
		if op1 != "":
			if not children_by_par_local.has(op1):
				children_by_par_local[op1] = []
			(children_by_par_local[op1] as Array).append(oid)
		if op2 != "" and op2 != op1:
			if not children_by_par_local.has(op2):
				children_by_par_local[op2] = []
			(children_by_par_local[op2] as Array).append(oid)

	child_ids.sort()
	sibling_ids.sort()
	var grandchild_ids: Array[String] = []
	var gc_seen: Dictionary = {}
	for cid in child_ids:
		if children_by_par_local.has(cid):
			for raw_gc in children_by_par_local[cid] as Array:
				var gcid: String = str(raw_gc)
				if gcid != pid and not gc_seen.has(gcid):
					gc_seen[gcid] = true
					grandchild_ids.append(gcid)
	grandchild_ids.sort()

	# 3. Su Mon (masters, grandmasters, disciples, granddisciples).
	var master_ids: Array[String] = _master_ids_of(db, pid, people_tbl)
	var grandmaster_ids: Array[String] = []
	var gm_seen: Dictionary = {}
	for mid in master_ids:
		for gm_id in _master_ids_of(db, mid, people_tbl):
			if gm_id != pid and not gm_seen.has(gm_id):
				gm_seen[gm_id] = true
				grandmaster_ids.append(gm_id)
	grandmaster_ids.sort()

	var disciple_ids: Array[String] = _disciple_ids_of(db, pid, people_tbl)
	var granddisciple_ids: Array[String] = []
	var gd_seen: Dictionary = {}
	for did in disciple_ids:
		for gdid in _disciple_ids_of(db, did, people_tbl):
			if gdid != pid and not gd_seen.has(gdid):
				gd_seen[gdid] = true
				granddisciple_ids.append(gdid)
	granddisciple_ids.sort()

	# 4. Lineage metadata lookup.
	var primary_lin: Dictionary = {}
	var sumon_lin: Dictionary = {}
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if not w_rec.is_empty() and w_rec.get("dao_lineages") is Dictionary:
		var lins: Dictionary = w_rec["dao_lineages"] as Dictionary
		var d_id: String = str(subj.get("dao_lineage_id", "")).strip_edges()
		if d_id != "" and lins.get(d_id) is Dictionary:
			var dl: Dictionary = (lins[d_id] as Dictionary).duplicate(true)
			if str(dl.get("kind", "")) == KIND_SU_MON:
				sumon_lin = dl
			else:
				primary_lin = dl
		var sm_id: String = str(subj.get("su_mon_lineage_id", "")).strip_edges()
		if sm_id != "" and lins.get(sm_id) is Dictionary:
			sumon_lin = (lins[sm_id] as Dictionary).duplicate(true)
		if primary_lin.is_empty() and not sumon_lin.is_empty():
			primary_lin = sumon_lin

	return {
		"subject": _node_dto(people_tbl, pid),
		"lineage": primary_lin,
		"su_mon_lineage": sumon_lin,
		"bonus": get_lineage_bonus(db, subj),
		"blood": {
			"grandparents": _nodes_dto(people_tbl, grandparent_ids),
			"parents": _nodes_dto(people_tbl, parent_ids),
			"siblings": _nodes_dto(people_tbl, sibling_ids),
			"children": _nodes_dto(people_tbl, child_ids),
			"grandchildren": _nodes_dto(people_tbl, grandchild_ids),
		},
		"su_mon": {
			"grandmasters": _nodes_dto(people_tbl, grandmaster_ids),
			"masters": _nodes_dto(people_tbl, master_ids),
			"disciples": _nodes_dto(people_tbl, disciple_ids),
			"granddisciples": _nodes_dto(people_tbl, granddisciple_ids),
		},
	}


# --- Internal Helpers -------------------------------------------------------------


static func _bind_person_lineage(
	person: Dictionary, lin_id: String, kind: String, db: WorldDB = null, pid: String = ""
) -> void:
	if kind == KIND_BLOOD:
		if str(person.get("dao_lineage_id", "")).strip_edges() == "":
			person["dao_lineage_id"] = lin_id
		elif str(person.get("dao_lineage_id", "")).begins_with("lin_su_mon_"):
			var old_sm: String = str(person["dao_lineage_id"])
			person["su_mon_lineage_id"] = old_sm
			person["dao_lineage_id"] = lin_id
			_record_holder_in_index(db, pid, old_sm)
	else:
		person["su_mon_lineage_id"] = lin_id
		if str(person.get("dao_lineage_id", "")).strip_edges() == "":
			person["dao_lineage_id"] = lin_id
	_record_holder_in_index(db, pid, lin_id)


## Extracts the Hán-Việt surname from [param full_name], preserving standard two-syllable
## compound surnames (e.g. `"Công Tôn Duẫn"` -> `"Công Tôn"`) before falling back to the first word.
static func extract_surname(full_name: String) -> String:
	var clean: String = full_name.strip_edges()
	if clean == "":
		return ""
	var parts: PackedStringArray = clean.split(" ", false)
	if parts.is_empty():
		return clean
	if parts.size() >= 2:
		var two_word: String = "%s %s" % [parts[0], parts[1]]
		if _COMPOUND_SURNAMES_LOWER.has(two_word.to_lower()):
			return two_word
	return parts[0]


## Formats a `su_mon` lineage display name with a locale-appropriate suffix:
## `"en"` -> `"{founder_name} Inheritance"` (never `"Nhất Mạch"`),
## `"vi"` -> `"{founder_name} Nhất Mạch"`.
static func format_su_mon_name(founder_name: String, locale: String = "vi") -> String:
	var clean: String = founder_name.strip_edges()
	if clean == "":
		return ""
	var is_en: bool = locale.strip_edges().to_lower().begins_with("en")
	var low: String = clean.to_lower()
	if is_en:
		for vi_suf in [" nhất mạch", " tông mạch", " đạo thống", " sư môn", " truyền thừa"]:
			if low.ends_with(vi_suf):
				clean = clean.substr(0, clean.length() - vi_suf.length()).strip_edges()
				low = clean.to_lower()
				break
		if clean == "":
			return ""
		for en_suf in ["dao lineage", "lineage", "school", "teaching line", "inheritance"]:
			if low.ends_with(en_suf):
				return clean
		return "%s Inheritance" % clean
	for suf in _SU_MON_SUFFIXES_LOWER:
		if low.ends_with(suf):
			return clean
	return "%s Nhất Mạch" % clean


## Formats a blood lineage display name with a locale-appropriate clan/house marker:
## `"en"` -> `"House of {surname}"` (always surname, never full personal name),
## `"vi"` -> `"Gia Tộc {surname}"`.
static func format_blood_name(surname: String, locale: String = "vi") -> String:
	var clean: String = surname.strip_edges()
	if clean == "":
		return ""
	var is_en: bool = locale.strip_edges().to_lower().begins_with("en")
	var low: String = clean.to_lower()
	if is_en:
		for en_pfx in ["house of ", "clan of ", "dynasty of "]:
			if low.begins_with(en_pfx):
				var rest: String = clean.substr(en_pfx.length()).strip_edges()
				if rest != "":
					return "House of %s" % extract_surname(rest)
				return clean
		for en_suf in [" clan", " house", " dynasty", " bloodline"]:
			if low.ends_with(en_suf):
				return clean
		for vi_pfx in ["gia tộc ", "thế gia ", "chi tộc ", "tông tộc ", "huyết mạch "]:
			if low.begins_with(vi_pfx):
				clean = clean.substr(vi_pfx.length()).strip_edges()
				low = clean.to_lower()
				break
		if clean == "":
			return ""
		var sn_en: String = extract_surname(clean)
		return "House of %s" % (sn_en if sn_en != "" else clean)
	for marker in _BLOOD_MARKERS_LOWER:
		if low.begins_with(marker) or low.ends_with(marker):
			return clean
	var sn_vi: String = extract_surname(clean)
	return "Gia Tộc %s" % (sn_vi if sn_vi != "" else clean)


static func _default_lineage_name(actor_name: String, kind: String) -> String:
	var clean: String = actor_name.strip_edges()
	if kind == KIND_BLOOD:
		return format_blood_name(extract_surname(clean))
	return format_su_mon_name(clean)


static func _initial_renown_points(founder: Dictionary, follower_count: int) -> float:
	var r: int = clampi(int(founder.get("realm_index", 0)), 0, 4)
	var pts: float = float(r) * 35.0 + float(follower_count) * 8.0
	if str(founder.get("sect_rank", "")) == "tong_chu":
		pts += 40.0
	if str(founder.get("cast_key", "")).strip_edges() != "":
		pts += 20.0
	return pts


static func _evict_one_lineage(db: WorldDB, lineages: Dictionary) -> bool:
	var people_tbl: Dictionary = db.table_view("people")
	var player_id: String = db.player_id()
	var best_id: String = ""
	var nat_ev: Variant = WorldSimBackend.dao_lineage_pick_evict(lineages, people_tbl, player_id)
	if nat_ev is String:
		best_id = nat_ev as String
	else:
		var has_pl: bool = player_id != ""
		var best_prot: int = 99
		var best_extinct: int = -1
		var best_renown: int = 999
		var best_pts: float = 1e18
		var best_yr: int = 999999999

		for raw_lid in lineages:
			var lid: String = raw_lid as String if raw_lid is String else str(raw_lid)
			var lv: Variant = lineages[raw_lid]
			if typeof(lv) != TYPE_DICTIONARY:
				lineages.erase(raw_lid)
				return true
			var ld: Dictionary = lv as Dictionary
			var living_n: int = 0
			var has_living_player: bool = false
			var has_watched: bool = false
			var fid_v: Variant = ld.get("founder_id", null)
			if fid_v != null and str(fid_v) != "":
				var fp_v: Variant = people_tbl.get(fid_v, null)
				if typeof(fp_v) == TYPE_DICTIONARY and (fp_v as Dictionary).get("observer_watched") == true:
					has_watched = true
			var m_arr_v: Variant = ld.get("member_ids", null)
			if typeof(m_arr_v) == TYPE_ARRAY:
				for raw_m in m_arr_v as Array:
					var mp_v: Variant = people_tbl.get(raw_m, null)
					if typeof(mp_v) == TYPE_DICTIONARY:
						var mpd: Dictionary = mp_v as Dictionary
						if mpd.get("observer_watched") == true:
							has_watched = true
						if mpd.get("alive") == true:
							living_n = 1
							if has_pl and (raw_m == player_id or mpd.get("is_player") == true):
								has_living_player = true
								break
			if has_living_player:
				continue
			var extinct_score: int = 1 if living_n == 0 else 0
			var r_tier: int = int(ld.get("renown", 0))
			var pts: float = float(ld.get("renown_points", 0.0))
			var yr: int = int(ld.get("founded_year", 0))
			var prot_rank: int = 2 if has_watched else (1 if pts >= 100.0 else 0)
			# GDD Rule 10: evict unprotected (0) before renown>=100 (1) before watched (2),
			# preferring extinct (1 > 0), then lowest renown tier, lowest points, oldest year, lowest id.
			var better: bool = false
			if best_id == "":
				better = true
			elif prot_rank != best_prot:
				better = prot_rank < best_prot
			elif extinct_score != best_extinct:
				better = extinct_score > best_extinct
			elif r_tier != best_renown:
				better = r_tier < best_renown
			elif not is_equal_approx(pts, best_pts):
				better = pts < best_pts
			elif yr != best_yr:
				better = yr < best_yr
			elif lid < best_id:
				better = true
			if better:
				best_id = lid
				best_prot = prot_rank
				best_extinct = extinct_score
				best_renown = r_tier
				best_pts = pts
				best_yr = yr

	if best_id == "":
		return false
	var evicted_v: Variant = lineages.get(best_id, null)
	if typeof(evicted_v) != TYPE_DICTIONARY:
		lineages.erase(best_id)
		return true
	var evicted_members: Array = Array((evicted_v as Dictionary).get("member_ids", []))
	lineages.erase(best_id)
	_role_idx_drop_lineage(db, best_id, evicted_v as Dictionary, lineages.size())
	_mark_all_lineage_holders_s2_dirty(db, best_id, evicted_members)
	var idx_ev_v: Variant = _holders_by_db.get(db.get_instance_id(), null)
	if idx_ev_v is Dictionary:
		(idx_ev_v as Dictionary).erase(best_id)
	return true


static func _parent_ids_of(person: Dictionary, people_tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for pk in ["parent_id", "co_parent_id"]:
		var pid: String = str(person.get(pk, "")).strip_edges()
		if pid != "" and people_tbl.has(pid) and not out.has(pid):
			out.append(pid)
	out.sort()
	return out


static func _master_ids_of(db: WorldDB, pid: String, people_tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var pv: Variant = people_tbl.get(pid, null)
	if pv is Dictionary:
		var mid: String = str((pv as Dictionary).get("master_id", "")).strip_edges()
		if mid != "" and mid != pid and people_tbl.has(mid):
			out.append(mid)
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var pin_v: Variant = (raw_t as Dictionary).get("pin", null)
		if pin_v is Dictionary:
			var sd_m: String = str((pin_v as Dictionary).get("su_do", "")).strip_edges()
			if sd_m != "" and sd_m != pid and people_tbl.has(sd_m) and not out.has(sd_m):
				out.append(sd_m)
	out.sort()
	return out


static func _disciple_ids_of(db: WorldDB, pid: String, people_tbl: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var seen: Dictionary = {}
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var pin_v: Variant = t.get("pin", null)
		if pin_v is Dictionary and str((pin_v as Dictionary).get("su_do", "")).strip_edges() == pid:
			var a_id: String = str(t.get("a", "")).strip_edges()
			var b_id: String = str(t.get("b", "")).strip_edges()
			var other: String = b_id if a_id == pid else a_id
			if other != "" and other != pid and people_tbl.has(other) and not seen.has(other):
				seen[other] = true
				out.append(other)
	for raw_oid in people_tbl:
		var oid: String = str(raw_oid)
		if oid == pid or seen.has(oid):
			continue
		var ov: Variant = people_tbl[raw_oid]
		if ov is Dictionary and str((ov as Dictionary).get("master_id", "")).strip_edges() == pid:
			seen[oid] = true
			out.append(oid)
	out.sort()
	return out


static func _node_dto(people_tbl: Dictionary, pid: String) -> Dictionary:
	var pv: Variant = people_tbl.get(pid, null)
	if not (pv is Dictionary):
		return {"id": pid, "name": pid, "alive": false, "realm_index": 0, "sect_id": "", "dao_lineage_id": ""}
	var p: Dictionary = pv as Dictionary
	return {
		"id": pid,
		"name": str(p.get("name", pid)),
		"alive": bool(p.get("alive", false)),
		"realm_index": int(p.get("realm_index", 0)),
		"sect_id": str(p.get("sect_id", "")),
		"dao_lineage_id": str(p.get("dao_lineage_id", "")),
	}


static func _nodes_dto(people_tbl: Dictionary, ids: Array[String]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lim: int = mini(ids.size(), _TREE_BRANCH_CAP)
	for i in lim:
		out.append(_node_dto(people_tbl, ids[i]))
	return out
