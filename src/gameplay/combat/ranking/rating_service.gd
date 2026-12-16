class_name RatingService
extends RefCounted
## Power Rankings' ratings (design/gdd/power-rankings.md; ADR-0003): each fighter's base from a ladder panel, its

const TABLE := "ratings"
const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")
## The ratings-table record holding the season work that outlives a season (the year's Kết Đan round robin).
const SEASON_RECORD := "~season"

## The state names stored on a rating record (GDD States and Transitions).
const PROVISIONAL := "provisional"
const RATED := "rated"
const STALE := "stale"
const GONE := "gone"

## The ADR-0002 keyed-stream prefix of a matchmaking draw (rule 7): game seed, season, realm, round.
const MATCH_KEY := "rankm:%d:%d:%d:%d"
## The prefix of the Kết Đan round robin's slice order (rule 8): game seed, year, season.
const KD_KEY := "rankkd:%d:%d:%d"
## The realm of the yearly Kết Đan round robin (rule 8); every-season realms come from [method top_realms].
const KD_REALM := 2
## The worker-process settings (ADR-0003 decision 13).
const WORKERS_FILE := "combat_rating_workers"
## Offline precomputed full-panel base ratings for living authored cast and beasts (Core Rule 16a).
const CAST_RATINGS_FILE := "cast_ratings"
## Build/combat data files hashed into cast_ratings.json's asset_digest beyond combat_rankings.json data_version.
const CAST_ASSET_FILES := [
	"combat_library",
	"dao",
	"dao_do_map",
	"items_sets",
	"items_named",
	"items_cong_phap",
	"traits",
	"combat_rules",
	"creatures_linh_thu",
	"creatures_linh_trung"
]
## Diagram and sect-teaching data files additionally hashed into cast_asset_digest when crafting_diagrams.json:npc_use == true (npc-builds.md Rule 12).
const CAST_DIAGRAM_ASSET_FILES := ["crafting_diagrams", "sects_teaching"]
## Cluster Mastery data file additionally hashed into cast_asset_digest when dao_do_masteries.json:npc_use == true.
const CAST_MASTERY_ASSET_FILES := ["dao_do_masteries"]

var ladder: RatingLadder
## Callable(c: Character) -> StatSheet used to compile NPCs; defaults to a sheet without the Đạo Đồ.
var sheet_fn: Callable
## Problems met while rating (compile refusals, fighters off a ladder end), newest last; the caller may clear it.
var log_lines: PackedStringArray = []
var _gd: GameData
var _db: WorldDB
var _k: CombatConstants
var _knobs: Dictionary
const _EMPTY_DICT := {}
const _EMPTY_ARR := []
var _compiled: Dictionary = {}  # person id -> {sig, eph, profile, build} (NPCs only)
var _sig_cache: Dictionary = {}  # person id -> fast fingerprint + cached build_sig
var _eph_cache: Dictionary = {}  # person id -> fast fingerprint + cached _compile_ephemeral_key
var _pool: RatingWorkerPool = null  # worker processes (ADR-0003 decision 13); null: threads
var _pool_checked := false
var _max_fights: Dictionary = {}  # "start_k:step:stop:fights" -> PanelSearch.max_fights
var _min_fights: Dictionary = {}  # "start_k:step:stop:fights" -> exact minimum possible fights
var _prebuilt := false
var _plan_sigs: Dictionary = {}  # person id -> build_sig while a plan runs (nothing changes during one)
var _plan_ephs: Dictionary = {}  # person id -> ephemeral compile key while a plan runs
var _planning := false
var _plan_native_core: Object = null
var _plan_native_k: RefCounted = null
var _plan_native_lib: RefCounted = null
var _plan_sheet_bg: BuildGenerator = null
var _plan_sheet_tree: DaoDoTree = null
var _plan_sheet_fast: bool = false
var _prev_synced: bool = false
var _prev_dirty: Dictionary = {}  # rating record id -> true when rating/realm mutated or record created since snapshot_prev
var _prev_table_count: int = -1
var _spy: float = 4.0
var _natal_sig_step: float = 0.5
var _n_realms: int = 5
var _top_realms: Array = []
var _hash_core: Object = null
var _active_ids: Dictionary = {}  # person id -> true for rating records not yet confirmed GONE
var _active_synced: bool = false
var _tracked_table_count: int = -1
var _ln10: float = 2.3025850929940459
var _provisional_cache: Dictionary = {}
const _TOP_BUF_CAP: int = 128
const _TOP_CACHE_MIN_TABLE: int = 256
var _top_buf_ready: bool = false
var _top_buf_full_rebuild: bool = true
var _top_buf_table_count: int = -1
var _top_buf_cutoff: int = 50
var _top_buf_pids: Array[String] = []
var _top_buf_rated := PackedByteArray()
var _top_buf_scores := PackedFloat64Array()
var _top_buf_has_watermark: bool = false
var _top_buf_wm_rated: int = 0
var _top_buf_wm_score: float = -1.0e20
var _top_dirty_pids: Dictionary = {}
var _top_buf_set: Dictionary = {}
var _top_cached_set: Dictionary = {}
## Monotonically incremented whenever rating records mutate via [RatingService] so [GameQuery.rankings]
var table_version: int = 0


## [param db] holds the ratings table; the ladder and knobs come from [param gd].
func _init(gd: GameData, db: WorldDB) -> void:
	_gd = gd
	_db = db
	ladder = RatingLadder.from_game_data(gd)
	_knobs = ladder.data
	_k = CombatConstants.from_game_data(gd)
	_spy = maxf(1.0, float(_gd.cultivation_rules().get("seasons_per_year", 4)))
	_natal_sig_step = maxf(0.01, float(_gd.world_gen().get("npc_builds", {}).get("natal_sig_step", 0.5)))
	var r_cnt: int = _gd.realms().size()
	_n_realms = maxi(1, r_cnt if r_cnt > 0 else ladder.realm_count())
	_top_realms = top_realms(_gd)
	_hash_core = FightBackend.get_core()
	_ln10 = log(10.0)
	sheet_fn = func(c: Character) -> StatSheet: return StatSheet.build_combat(c, _gd, _db, null)


## Derives the every-season round-robin realms dynamically from [param gd] (realms >= 0 with
static func top_realms(gd: GameData = null) -> Array:
	if gd == null:
		return [3, 4]
	var mf: Array = Array(gd.file(RatingLadder.DATA_FILE).get("match_fights", []))
	var nr: int = gd.realms().size()
	if nr <= 0:
		nr = mf.size()
	if nr <= 0:
		return [3, 4]
	if mf.size() == nr:
		var out: Array = []
		var floor_r: int = maxi(0, nr - 2)
		for r in range(floor_r, nr):
			if int(mf[r]) == 0:
				out.append(r)
		if not out.is_empty():
			return out
	var fallback: Array = []
	for r in range(maxi(0, nr - 2), nr):
		fallback.append(r)
	return fallback


func _max_realm() -> int:
	return maxi(0, _n_realms - 1)


## The feature flag (combat_rankings.json "enabled").
func enabled() -> bool:
	return bool(_knobs.get("enabled", false))


## A knob from combat_rankings.json (for callers and tests).
func knob(key: String) -> Variant:
	return _knobs.get(key)


## [param c]'s rating record, made Provisional (Formulas G) when it has none. Fields: base, offset, n, state, realm
func ensure(c: Character) -> Dictionary:
	return _ensure(c.id, c.realm_index, c.stage)


func _provisional_base(realm: int, stage: int) -> float:
	var key: int = realm * 32 + stage
	var hit: Variant = _provisional_cache.get(key, null)
	if hit != null:
		return float(hit)
	var v: float = _snap(ladder.provisional(realm, stage, _gd))
	_provisional_cache[key] = v
	return v


func _mark_top_dirty(id: String, state: String = "", base_v: float = 0.0, off_v: float = 0.0, has_vals: bool = false) -> void:
	if not _top_buf_ready or _top_buf_full_rebuild or id == "":
		return
	if has_vals and _top_buf_has_watermark and not _top_buf_set.has(id):
		if state == GONE:
			return
		var r_flag: int = 1 if (state == RATED or state == STALE) else 0
		if r_flag < _top_buf_wm_rated:
			return
		if r_flag == _top_buf_wm_rated and (base_v + off_v) < _top_buf_wm_score - 0.01:
			return
	_top_dirty_pids[id] = true


func _mark_prev_dirty(id: String) -> void:
	if _prev_synced and id != "":
		_prev_dirty[id] = true


## Clears in-memory signature, ephemeral-key, and incremental prev-snapshot caches (safe on reset / reload).
func clear_caches() -> void:
	_sig_cache.clear()
	_eph_cache.clear()
	_plan_sigs.clear()
	_plan_ephs.clear()
	_prev_synced = false
	_prev_dirty.clear()
	_prev_table_count = -1


func _ensure(id: String, realm: int, stage: int) -> Dictionary:
	var rec: Dictionary = _db.get_record(TABLE, id)
	if rec.is_empty():
		var r: int = clampi(realm, 0, _max_realm())
		var pbase: float = _provisional_base(r, stage)
		rec = {
			"id": id,
			"base": pbase,
			"offset": 0.0,
			"n": 0,
			"state": PROVISIONAL,
			"realm": r,
			"version": str(_knobs.get("data_version", "")),
			"sig": "",
			"seeds": {"season": -1, "counts": {}}
		}
		_db.put(TABLE, rec)
		_active_ids[id] = true
		_mark_prev_dirty(id)
		_mark_top_dirty(id, PROVISIONAL, pbase, 0.0, true)
		table_version += 1
		if _active_synced or _prev_synced or (_top_buf_ready and not _top_buf_full_rebuild):
			var cur_cnt: int = _db.count(TABLE)
			if _active_synced:
				_tracked_table_count = cur_cnt
			if _prev_synced:
				_prev_table_count = cur_cnt
			if _top_buf_ready and not _top_buf_full_rebuild:
				_top_buf_table_count = cur_cnt
	return rec


## After a load: re-snaps every stored base and offset to 0.1. Godot's JSON parse does not give back every double
func normalise_loaded() -> void:
	for rec in _db.all(TABLE):
		if rec.has("base"):
			rec["base"] = _snap(float(rec.base))
			rec["offset"] = _snap(float(rec.offset))
			if rec.has("prev"):
				rec["prev"] = _snap(float(rec.prev))
			rec["n"] = int(rec.get("n", 0))
	clear_caches()
	_top_buf_full_rebuild = true
	table_version += 1


## [param c]'s rating, base + offset (Core Rules rule 2).
func rating(c: Character) -> float:
	var rec: Dictionary = ensure(c)
	return float(rec.base) + float(rec.offset)


## The rating of the fighter with id [param id] (0 when it has no record).
func rating_of(id: String) -> float:
	var rec: Dictionary = _db.get_record(TABLE, id)
	return 0.0 if rec.is_empty() else float(rec.base) + float(rec.offset)


## [param c]'s shown power number (Formulas E).
func power_number(c: Character) -> int:
	return ladder.power_number(rating(c))


## Marks [param c] Stale after a build change (Core Rules rule 5); its rating stands until its panel runs.
func mark_stale(c: Character) -> void:
	var rec: Dictionary = ensure(c)
	if str(rec.state) == RATED:
		rec["state"] = STALE
		_mark_top_dirty(c.id, STALE, float(rec.get("base", 0.0)), float(rec.get("offset", 0.0)), true)
		table_version += 1


func _stable_hash(s: String) -> int:
	if _hash_core != null:
		return int(_hash_core.call(&"stable_hash_probe", s))
	return RngUtils.stable_hash(s)


## Indexed slots for flat-Array `_sig_cache[pid]` entries (avoids 28 String-key Dictionary lookups per hit).
const _SC_SIG := 0
const _SC_REALM := 1
const _SC_STAGE := 2
const _SC_LEVEL := 3
const _SC_MT := 4
const _SC_ST := 5
const _SC_NAT_ID := 6
const _SC_NAT_PAUSED := 7
const _SC_NAT_BUCKET := 8
const _SC_LAYERS := 9
const _SC_TALENTS := 10
const _SC_EQ_IDS := 11
const _SC_EQ_HASHES := 12
const _SC_EQ_SIZES := 13
const _SC_LC_H := 14
const _SC_AUX_H := 15
const _SC_SLOTS_H := 16
const _SC_TREE_H := 17
const _SC_CAPS_H := 18
const _SC_PERKS_H := 19
const _SC_DG_H := 20
const _SC_NGU_THU := 21
const _SC_NO_COMP := 22
const _SC_COMP_SIG := 23
const _SC_WAYS_U_H := 24
const _SC_WAY_N_H := 25
const _SC_AVATAR := 26
const _SC_MAST_H := 27
const _SC_AG_H := 28
const _SC_PO_H := 29
const _SC_LEN := 30

## Sentinel hash for absent/empty containers in `_sig_cache` / `_eph_cache` (size-tagged `h * 31 + sz` cannot collide with empty).
const _HASH_EMPTY := -9223372036854775807


static func _dict_hash_tag(raw_v: Variant) -> int:
	if raw_v is Dictionary:
		var d: Dictionary = raw_v as Dictionary
		var sz: int = d.size()
		if sz > 0:
			return (d.hash() << 16) ^ sz
	return _HASH_EMPTY


static func _arr_hash_tag(raw_v: Variant) -> int:
	if raw_v is Array:
		var a: Array = raw_v as Array
		var sz: int = a.size()
		if sz > 0:
			return (a.hash() << 16) ^ sz
	return _HASH_EMPTY


static func _eph_val_hash_tag(raw_v: Variant) -> int:
	if raw_v is Dictionary:
		var d: Dictionary = raw_v as Dictionary
		var sz: int = d.size()
		if sz > 0:
			return (d.hash() << 17) ^ (sz << 1)
	elif raw_v is Array:
		var a: Array = raw_v as Array
		var sz: int = a.size()
		if sz > 0:
			return ((a.hash() << 17) ^ (sz << 1)) | 1
	return _HASH_EMPTY


func _try_cached_build_sig(person: Dictionary, pid: String) -> String:
	var entry_v: Variant = _sig_cache.get(pid, null)
	if entry_v == null:
		return ""
	var c: Array = entry_v as Array
	if int(person.get("realm_index", 0)) != int(c[_SC_REALM]):
		return ""
	if int(person.get("stage", 0)) != int(c[_SC_STAGE]):
		return ""
	if int(person.get("level", 0)) != int(c[_SC_LEVEL]):
		return ""
	var mt: Variant = person.get("main_tech", "")
	var c_mt: Variant = c[_SC_MT]
	if typeof(mt) != typeof(c_mt) or mt != c_mt:
		return ""
	var st: Variant = person.get("second_tech", "")
	var c_st: Variant = c[_SC_ST]
	if typeof(st) != typeof(c_st) or st != c_st:
		return ""
	var nat_id_v: Variant = person.get("natal_item_id", "")
	var nat_id: String = nat_id_v if nat_id_v is String else str(nat_id_v)
	if nat_id != str(c[_SC_NAT_ID]):
		return ""
	if nat_id != "":
		if bool(person.get("natal_paused", false)) != bool(c[_SC_NAT_PAUSED]):
			return ""
		var now_s: int = Ties.now(_db) if _db != null else 0
		if BuildGenerator.natal_sig_bucket(_gd, person, now_s) != int(c[_SC_NAT_BUCKET]):
			return ""
	# techniques: compare layer ints only (mastery changes every season without affecting build_sig)
	var techs_v: Variant = person.get("techniques", null)
	var c_layers: Dictionary = c[_SC_LAYERS] as Dictionary
	if techs_v is Dictionary:
		var techs: Dictionary = techs_v as Dictionary
		if techs.size() != c_layers.size():
			return ""
		for tk in techs:
			var ks: String = tk if tk is String else str(tk)
			var cl_v: Variant = c_layers.get(ks, null)
			if cl_v == null:
				return ""
			var tv: Variant = techs[tk]
			var lv: int = int((tv as Dictionary).get("layer", 0)) if tv is Dictionary else 0
			if lv != int(cl_v):
				return ""
	elif not c_layers.is_empty():
		return ""
	# equipped: verify item IDs and C++ recursive hash+size of each item record
	var raw_eq: Variant = person.get("equipped", null)
	var c_eq_ids: PackedStringArray = c[_SC_EQ_IDS] as PackedStringArray
	if raw_eq is Array:
		var eq_arr: Array = raw_eq as Array
		var eq_n: int = eq_arr.size()
		if eq_n != c_eq_ids.size():
			return ""
		if eq_n > 0:
			var items_tbl: Dictionary = _db.table_view("items") if _db != null else _EMPTY_DICT
			var c_eq_h: PackedInt64Array = c[_SC_EQ_HASHES] as PackedInt64Array
			var c_eq_sz: PackedInt32Array = c[_SC_EQ_SIZES] as PackedInt32Array
			for i in eq_n:
				var eid_v: Variant = eq_arr[i]
				var eid: String = eid_v if eid_v is String else str(eid_v)
				if eid != c_eq_ids[i]:
					return ""
				var it_v: Variant = items_tbl.get(eid, null)
				if it_v is Dictionary:
					var itd: Dictionary = it_v as Dictionary
					if itd.size() != c_eq_sz[i] or itd.hash() != c_eq_h[i]:
						return ""
				elif c_eq_sz[i] != 0:
					return ""
	elif not c_eq_ids.is_empty():
		return ""
	# thien_phu: compare all keys except khi_van
	var raw_tp: Variant = person.get("thien_phu", null)
	var c_tal: Dictionary = c[_SC_TALENTS] as Dictionary
	if raw_tp is Dictionary:
		var td: Dictionary = raw_tp as Dictionary
		var exp_n: int = td.size() - (1 if td.has("khi_van") else 0)
		if exp_n != c_tal.size():
			return ""
		for tk in td:
			var tks: String = tk if tk is String else str(tk)
			if tks == "khi_van":
				continue
			if not c_tal.has(tks):
				return ""
			var tv2: Variant = td[tk]
			var cv2: Variant = c_tal[tks]
			if typeof(tv2) == TYPE_FLOAT:
				var tf: float = tv2
				var nv: Variant = int(tf) if (is_finite(tf) and tf == floorf(tf) and absf(tf) < 1e15) else tf
				if typeof(nv) != typeof(cv2) or nv != cv2:
					return ""
			elif typeof(tv2) != typeof(cv2) or tv2 != cv2:
				return ""
	elif not c_tal.is_empty():
		return ""
	# container hash+size checks (zero allocations, C++ recursive hash)
	var v_lc: Variant = person.get("linh_can", null)
	var h_lc: int = ((v_lc as Dictionary).hash() << 16) ^ (v_lc as Dictionary).size() if (v_lc is Dictionary and not (v_lc as Dictionary).is_empty()) else _HASH_EMPTY
	if h_lc != int(c[_SC_LC_H]):
		return ""
	var v_aux: Variant = person.get("aux_tech", null)
	var h_aux: int = ((v_aux as Array).hash() << 16) ^ (v_aux as Array).size() if (v_aux is Array and not (v_aux as Array).is_empty()) else _HASH_EMPTY
	if h_aux != int(c[_SC_AUX_H]):
		return ""
	var v_sl: Variant = person.get("equip_slots", null)
	var h_sl: int = ((v_sl as Dictionary).hash() << 16) ^ (v_sl as Dictionary).size() if (v_sl is Dictionary and not (v_sl as Dictionary).is_empty()) else _HASH_EMPTY
	if h_sl != int(c[_SC_SLOTS_H]):
		return ""
	var v_tr: Variant = person.get("tree_nodes", null)
	var h_tr: int = ((v_tr as Array).hash() << 16) ^ (v_tr as Array).size() if (v_tr is Array and not (v_tr as Array).is_empty()) else _HASH_EMPTY
	if h_tr != int(c[_SC_TREE_H]):
		return ""
	var v_cp: Variant = person.get("capabilities", null)
	var h_cp: int = ((v_cp as Array).hash() << 16) ^ (v_cp as Array).size() if (v_cp is Array and not (v_cp as Array).is_empty()) else _HASH_EMPTY
	if h_cp != int(c[_SC_CAPS_H]):
		return ""
	var v_pk: Variant = person.get("perks", null)
	var h_pk: int = ((v_pk as Array).hash() << 16) ^ (v_pk as Array).size() if (v_pk is Array and not (v_pk as Array).is_empty()) else _HASH_EMPTY
	if h_pk != int(c[_SC_PERKS_H]):
		return ""
	# diagram (player uses diagram_preset_foreseen when present)
	var dg_v: Variant = (
		person.get("diagram_preset_foreseen", null)
		if (bool(person.get("is_player", false)) and person.has("diagram_preset_foreseen"))
		else person.get("diagram", null)
	)
	var h_dg: int = ((dg_v as Dictionary).hash() << 16) ^ (dg_v as Dictionary).size() if (dg_v is Dictionary and not (dg_v as Dictionary).is_empty()) else _HASH_EMPTY
	if h_dg != int(c[_SC_DG_H]):
		return ""
	# companions (skills.ngu_thu + beasts + insect_colonies)
	var skills_v: Variant = person.get("skills", null)
	var ngu_thu_lv: int = 0
	if skills_v is Dictionary:
		var nt_v: Variant = (skills_v as Dictionary).get("ngu_thu", null)
		if nt_v is Dictionary:
			ngu_thu_lv = int((nt_v as Dictionary).get("level", 0))
		elif nt_v is int or nt_v is float:
			ngu_thu_lv = int(nt_v)
	if ngu_thu_lv != int(c[_SC_NGU_THU]):
		return ""
	var raw_beasts_v: Variant = person.get("beasts", null)
	var has_beasts: bool = raw_beasts_v is Array and not (raw_beasts_v as Array).is_empty()
	var raw_cols_v: Variant = person.get("insect_colonies", null)
	var has_cols: bool = raw_cols_v is Array and not (raw_cols_v as Array).is_empty()
	if not has_beasts and not has_cols:
		if not bool(c[_SC_NO_COMP]):
			return ""
	else:
		if bool(c[_SC_NO_COMP]):
			return ""
		if _companion_sig(person) != (c[_SC_COMP_SIG] as Array):
			return ""
	# ways, avatar_way, masteries, interaction_flags (absent on >99% of NPCs)
	var v_wu: Variant = person.get("ways_unlocked", null)
	var h_wu: int = ((v_wu as Array).hash() << 16) ^ (v_wu as Array).size() if (v_wu is Array and not (v_wu as Array).is_empty()) else _HASH_EMPTY
	if h_wu != int(c[_SC_WAYS_U_H]):
		return ""
	var v_wn: Variant = person.get("way_nodes_open", null)
	var h_wn: int = ((v_wn as Dictionary).hash() << 16) ^ (v_wn as Dictionary).size() if (v_wn is Dictionary and not (v_wn as Dictionary).is_empty()) else _HASH_EMPTY
	if h_wn != int(c[_SC_WAY_N_H]):
		return ""
	var raw_aw: Variant = person.get("avatar_way_id", "")
	var aw_s: String = (raw_aw as String).strip_edges() if raw_aw is String else (str(raw_aw).strip_edges() if raw_aw != null else "")
	if aw_s != str(c[_SC_AVATAR]):
		return ""
	var v_ms: Variant = person.get("dao_do_masteries", null)
	var h_ms: int = ((v_ms as Dictionary).hash() << 16) ^ (v_ms as Dictionary).size() if (v_ms is Dictionary and not (v_ms as Dictionary).is_empty()) else _HASH_EMPTY
	if h_ms != int(c[_SC_MAST_H]):
		return ""
	var raw_if: Variant = person.get("interaction_flags", null)
	if raw_if is Dictionary and not (raw_if as Dictionary).is_empty():
		var ifd: Dictionary = raw_if as Dictionary
		var v_ag: Variant = ifd.get("art_guards", null)
		var h_ag: int = ((v_ag as Dictionary).hash() << 16) ^ (v_ag as Dictionary).size() if (v_ag is Dictionary and not (v_ag as Dictionary).is_empty()) else _HASH_EMPTY
		if h_ag != int(c[_SC_AG_H]):
			return ""
		var v_po: Variant = ifd.get("plain_order", null)
		var h_po: int = ((v_po as Array).hash() << 16) ^ (v_po as Array).size() if (v_po is Array and not (v_po as Array).is_empty()) else _HASH_EMPTY
		if h_po != int(c[_SC_PO_H]):
			return ""
	elif int(c[_SC_AG_H]) != _HASH_EMPTY or int(c[_SC_PO_H]) != _HASH_EMPTY:
		return ""
	return str(c[_SC_SIG])


## Full uncached build signature computation (reference path for [method build_sig] and parity tests).
func build_sig_uncached(person: Dictionary) -> String:
	return _compute_build_sig(person, false)


## A person record's build signature (rule 5): a hash of what a build change changes — realm, stage, level, talents.
## Uses an in-memory structural fingerprint cache to avoid JSON.stringify + _norm_dict on unchanged NPCs.
func build_sig(person: Dictionary) -> String:
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	if _planning and _plan_sigs.has(pid):
		return _plan_sigs[pid]
	if pid != "":
		var cached: String = _try_cached_build_sig(person, pid)
		if cached != "":
			if _planning:
				_plan_sigs[pid] = cached
			return cached
	var sig: String = _compute_build_sig(person, pid != "")
	if _planning:
		_plan_sigs[pid] = sig
	return sig


func _compute_build_sig(person: Dictionary, store_cache: bool) -> String:
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	var layers := {}
	var techs_v: Variant = person.get("techniques", null)
	if techs_v is Dictionary:
		var techs: Dictionary = techs_v as Dictionary
		for k in techs:
			var tv: Variant = techs[k]
			layers[k if k is String else str(k)] = int((tv as Dictionary).get("layer", 0)) if tv is Dictionary else 0
	var talents := {}
	var raw_talents: Variant = person.get("thien_phu", null)
	if raw_talents is Dictionary:
		var td: Dictionary = raw_talents as Dictionary
		for tk in td:
			var tks: String = tk if tk is String else str(tk)
			if tks == "khi_van":
				continue
			var tv2: Variant = td[tk]
			if typeof(tv2) == TYPE_FLOAT:
				var tf: float = tv2
				talents[tks] = int(tf) if (is_finite(tf) and tf == floorf(tf) and absf(tf) < 1e15) else tf
			else:
				talents[tks] = tv2
	var worn: Array = []
	var eq_ids_cache := PackedStringArray()
	var eq_hashes_cache := PackedInt64Array()
	var eq_sizes_cache := PackedInt32Array()
	var raw_eq: Variant = person.get("equipped", null)
	if raw_eq is Array:
		var eq_arr: Array = raw_eq as Array
		var eq_n: int = eq_arr.size()
		var items_tbl: Dictionary = _db.table_view("items") if _db != null else _EMPTY_DICT
		if store_cache and eq_n > 0:
			eq_ids_cache.resize(eq_n)
			eq_hashes_cache.resize(eq_n)
			eq_sizes_cache.resize(eq_n)
			for i in eq_n:
				var eid: String = eq_arr[i] if eq_arr[i] is String else str(eq_arr[i])
				eq_ids_cache[i] = eid
				var it_v: Variant = items_tbl.get(eid, null)
				if it_v is Dictionary:
					var itd: Dictionary = it_v as Dictionary
					eq_hashes_cache[i] = itd.hash()
					eq_sizes_cache[i] = itd.size()
				else:
					eq_hashes_cache[i] = 0
					eq_sizes_cache[i] = 0
		if eq_n == 1:
			var eid0: String = eq_arr[0] if eq_arr[0] is String else str(eq_arr[0])
			var it0: Variant = items_tbl.get(eid0, null)
			worn.append(_norm_dict(it0 as Dictionary if it0 is Dictionary else _EMPTY_DICT))
		elif eq_n > 1:
			var eq: Array[String] = []
			eq.resize(eq_n)
			for i in eq_n:
				eq[i] = eq_arr[i] if eq_arr[i] is String else str(eq_arr[i])
			eq.sort()
			worn.resize(eq_n)
			for i in eq_n:
				var it_i: Variant = items_tbl.get(eq[i], null)
				worn[i] = _norm_dict(it_i as Dictionary if it_i is Dictionary else _EMPTY_DICT)
	var nat_id: String = str(person.get("natal_item_id", ""))
	var raw_lc: Variant = person.get("linh_can", null)
	var norm_lc: Variant = _norm_dict(raw_lc as Dictionary) if raw_lc is Dictionary else {}
	var raw_aux: Variant = person.get("aux_tech", null)
	var norm_aux: Variant = _norm_array(raw_aux as Array) if raw_aux is Array else []
	var raw_slots: Variant = person.get("equip_slots", null)
	var norm_slots: Variant = _norm_dict(raw_slots as Dictionary) if raw_slots is Dictionary else {}
	var raw_tree: Variant = person.get("tree_nodes", null)
	var norm_tree: Variant = _norm_array(raw_tree as Array) if raw_tree is Array else []
	var raw_caps: Variant = person.get("capabilities", null)
	var norm_caps: Variant = _norm_array(raw_caps as Array) if raw_caps is Array else []
	var raw_perks: Variant = person.get("perks", null)
	var norm_perks: Variant = _norm_array(raw_perks as Array) if raw_perks is Array else []
	var r_idx: int = int(person.get("realm_index", 0))
	var stg: int = int(person.get("stage", 0))
	var lvl: int = int(person.get("level", 0))
	var mt_v: Variant = person.get("main_tech", "")
	var st_v: Variant = person.get("second_tech", "")
	var parts: Array = [
		r_idx,
		stg,
		lvl,
		talents,
		norm_lc,
		layers,
		mt_v,
		norm_aux,
		st_v,
		norm_slots,
		norm_tree,
		norm_caps,
		norm_perks,
		nat_id,
		worn,
	]
	var nat_paused: bool = false
	var nat_bucket: int = 0
	if nat_id != "":
		nat_paused = bool(person.get("natal_paused", false))
		nat_bucket = BuildGenerator.natal_sig_bucket(_gd, person, Ties.now(_db) if _db != null else 0)
		parts.append(["natal", nat_bucket, nat_paused])
	# Q4b (AC-GL-16, formations.md Rule 9): for the player, track `diagram_preset_foreseen` (falling back to
	# legacy `diagram` on pre-migration dicts); NPCs keep `diagram`. Editing `diagram_preset_foreseen` invalidates `build_sig`.
	var dg_v: Variant = null
	if bool(person.get("is_player", false)):
		if person.has("diagram_preset_foreseen"):
			dg_v = person.get("diagram_preset_foreseen", null)
		else:
			dg_v = person.get("diagram", null)
	else:
		dg_v = person.get("diagram", null)
	if dg_v is Dictionary and not (dg_v as Dictionary).is_empty():
		var dg: Dictionary = dg_v as Dictionary
		parts.append(
			[
				str(dg.get("id", "")),
				int(dg.get("level", 1)),
				_norm_array(Array(dg.get("placement", []))),
				bool(dg.get("lay", true))
			]
		)
	var comp_sig: Array = _companion_sig(person)
	if not comp_sig.is_empty():
		parts.append(comp_sig)
	# System #39 The Way (ADR-0016 Decision 5): append normalized ways_unlocked & way_nodes_open when non-empty
	# so pre-M3 cast_ratings.json signatures remain bit-identical while any Way glimpse or node buy invalidates cache.
	var raw_ways_u: Variant = person.get("ways_unlocked", null)
	var raw_way_nodes: Variant = person.get("way_nodes_open", null)
	var has_ways_u: bool = raw_ways_u is Array and not (raw_ways_u as Array).is_empty()
	var has_way_nodes: bool = raw_way_nodes is Dictionary and not (raw_way_nodes as Dictionary).is_empty()
	if has_ways_u or has_way_nodes:
		var norm_ways_u: Array = Character.normalize_ways_unlocked(raw_ways_u) if has_ways_u else []
		var norm_way_nodes: Dictionary = {}
		if has_way_nodes:
			var clean_wn: Dictionary = Character.normalize_way_nodes_open(raw_way_nodes)
			var wkeys: Array = clean_wn.keys()
			wkeys.sort()
			for wk in wkeys:
				var arr_i: Array = Array(clean_wn[wk]).duplicate()
				arr_i.sort()
				norm_way_nodes[str(wk)] = arr_i
		parts.append(["ways", norm_ways_u, norm_way_nodes])
	# R15b The Avatar Walks (5th Dao slot): include non-empty avatar_way_id so taking or changing the 5th Way
	# invalidates cached ratings while keeping empty/absent avatar_way_id signatures bit-identical.
	var raw_avatar_way: Variant = person.get("avatar_way_id", "")
	var avatar_way_s: String = str(raw_avatar_way).strip_edges() if raw_avatar_way != null else ""
	if avatar_way_s != "":
		parts.append(["avatar_way", avatar_way_s])
	# Đạo Đồ Cluster Mastery: append normalized dao_do_masteries only when non-empty so existing
	# player/NPC build_sig hashes (and all 1,769 precomputed cast_ratings.json entries) stay bit-identical.
	var raw_masteries: Variant = person.get("dao_do_masteries", null)
	if raw_masteries is Dictionary and not (raw_masteries as Dictionary).is_empty():
		var norm_masteries: Dictionary = Character.normalize_dao_do_masteries(raw_masteries)
		if not norm_masteries.is_empty():
			parts.append(["masteries", norm_masteries])
	# Codex R11: append canonical non-empty art_guards and ordered plain_order from interaction_flags so
	# editing guards or Plain-Row priority invalidates cached ratings while NPCs/unchanged players stay bit-identical.
	var raw_iflags: Variant = person.get("interaction_flags", null)
	var raw_ag_src: Variant = null
	var raw_po_src: Variant = null
	if raw_iflags is Dictionary and not (raw_iflags as Dictionary).is_empty():
		var iflags: Dictionary = raw_iflags as Dictionary
		raw_ag_src = iflags.get("art_guards", null)
		if raw_ag_src is Dictionary and not (raw_ag_src as Dictionary).is_empty():
			var norm_ag: Dictionary = {}
			var ag_keys: Array = (raw_ag_src as Dictionary).keys()
			ag_keys.sort()
			for raw_ak in ag_keys:
				var ak: String = str(raw_ak).strip_edges()
				var conds_v: Variant = (raw_ag_src as Dictionary)[raw_ak]
				if ak != "" and conds_v is Array and not (conds_v as Array).is_empty():
					norm_ag[ak] = _norm_array(conds_v as Array)
			if not norm_ag.is_empty():
				parts.append(["art_guards", norm_ag])
		raw_po_src = iflags.get("plain_order", null)
		if raw_po_src is Array and not (raw_po_src as Array).is_empty():
			var norm_po: Array = []
			for raw_oid in raw_po_src as Array:
				var oid: String = str(raw_oid).strip_edges()
				if oid != "" and not norm_po.has(oid):
					norm_po.append(oid)
			if not norm_po.is_empty():
				parts.append(["plain_order", norm_po])
	var sig := str(_stable_hash(JSON.stringify(parts, "", true)))
	if store_cache and pid != "":
		var skills_v: Variant = person.get("skills", null)
		var ngu_thu_lv: int = 0
		if skills_v is Dictionary:
			var nt_v: Variant = (skills_v as Dictionary).get("ngu_thu", null)
			if nt_v is Dictionary:
				ngu_thu_lv = int((nt_v as Dictionary).get("level", 0))
			elif nt_v is int or nt_v is float:
				ngu_thu_lv = int(nt_v)
		var raw_beasts_v: Variant = person.get("beasts", null)
		var has_beasts: bool = raw_beasts_v is Array and not (raw_beasts_v as Array).is_empty()
		var raw_cols_v: Variant = person.get("insect_colonies", null)
		var has_cols: bool = raw_cols_v is Array and not (raw_cols_v as Array).is_empty()
		var entry: Array = []
		entry.resize(_SC_LEN)
		entry[_SC_SIG] = sig
		entry[_SC_REALM] = r_idx
		entry[_SC_STAGE] = stg
		entry[_SC_LEVEL] = lvl
		entry[_SC_MT] = mt_v
		entry[_SC_ST] = st_v
		entry[_SC_NAT_ID] = nat_id
		entry[_SC_NAT_PAUSED] = nat_paused
		entry[_SC_NAT_BUCKET] = nat_bucket
		entry[_SC_LAYERS] = layers
		entry[_SC_TALENTS] = talents
		entry[_SC_EQ_IDS] = eq_ids_cache
		entry[_SC_EQ_HASHES] = eq_hashes_cache
		entry[_SC_EQ_SIZES] = eq_sizes_cache
		entry[_SC_LC_H] = _dict_hash_tag(raw_lc)
		entry[_SC_AUX_H] = _arr_hash_tag(raw_aux)
		entry[_SC_SLOTS_H] = _dict_hash_tag(raw_slots)
		entry[_SC_TREE_H] = _arr_hash_tag(raw_tree)
		entry[_SC_CAPS_H] = _arr_hash_tag(raw_caps)
		entry[_SC_PERKS_H] = _arr_hash_tag(raw_perks)
		entry[_SC_DG_H] = _dict_hash_tag(dg_v)
		entry[_SC_NGU_THU] = ngu_thu_lv
		entry[_SC_NO_COMP] = not has_beasts and not has_cols
		entry[_SC_COMP_SIG] = comp_sig if (has_beasts or has_cols) else _EMPTY_ARR
		entry[_SC_WAYS_U_H] = _arr_hash_tag(raw_ways_u)
		entry[_SC_WAY_N_H] = _dict_hash_tag(raw_way_nodes)
		entry[_SC_AVATAR] = avatar_way_s
		entry[_SC_MAST_H] = _dict_hash_tag(raw_masteries)
		entry[_SC_AG_H] = _dict_hash_tag(raw_ag_src)
		entry[_SC_PO_H] = _arr_hash_tag(raw_po_src)
		_sig_cache[pid] = entry
	return sig


## Deterministic companion combat state signature (spirit-beasts.md Rule 9 & AC-SB-19):
func _companion_sig(person: Dictionary) -> Array:
	var skills_v: Variant = person.get("skills", null)
	var ngu_thu_lv: int = 0
	if skills_v is Dictionary:
		var nt_v: Variant = (skills_v as Dictionary).get("ngu_thu", null)
		if nt_v is Dictionary:
			ngu_thu_lv = int((nt_v as Dictionary).get("level", 0))
		elif nt_v is int or nt_v is float:
			ngu_thu_lv = int(nt_v)
	var raw_beasts_v: Variant = person.get("beasts", null)
	var has_beasts: bool = raw_beasts_v is Array and not (raw_beasts_v as Array).is_empty()
	var raw_cols_v: Variant = person.get("insect_colonies", null)
	var has_cols: bool = raw_cols_v is Array and not (raw_cols_v as Array).is_empty()
	if ngu_thu_lv == 0 and not has_beasts and not has_cols:
		return []
	var beasts_sig: Array = []
	if has_beasts:
		var src_b: Array = raw_beasts_v as Array
		var raw_beasts: Array[String] = []
		raw_beasts.resize(src_b.size())
		for i in src_b.size():
			raw_beasts[i] = str(src_b[i])
		raw_beasts.sort()
		for bid in raw_beasts:
			var brec: Dictionary = _db.peek_record("people", bid) if _db != null else {}
			if brec.is_empty():
				beasts_sig.append([bid, false])
				continue
			var combat_v: Variant = brec.get("combat", {})
			var strikes: String = str((combat_v as Dictionary).get("strikes", "")) if combat_v is Dictionary else ""
			var btags: Array = BeastKeeper.beast_tags(brec)
			btags.sort()
			(
				beasts_sig
				. append(
					[
						bid,
						bool(brec.get("alive", false)),
						int(brec.get("realm_index", 0)),
						int(brec.get("stage", 0)),
						int(brec.get("loyalty", 0)),
						int(brec.get("injured_seasons", 0)) > 0,
						bool(brec.get("is_natal", false)),
						int(floor(float(brec.get("bond_years", 0.0)) * 4.0 + 1e-9)),
						bool(brec.get("active_in_combat", true)),
						BeastKeeper.beast_family_id(_gd, brec),
						BeastKeeper.beast_primary_element(_gd, brec),
						strikes,
						btags,
					]
				)
			)
	var colonies_sig: Array = []
	if has_cols:
		for raw_col in raw_cols_v as Array:
			if not (raw_col is Dictionary):
				continue
			var col: Dictionary = raw_col as Dictionary
			(
				colonies_sig
				. append(
					[
						str(col.get("id", "")),
						str(col.get("species_id", "")),
						int(col.get("tier", 0)),
						int(col.get("count", 1)),
						str(col.get("mode", "maintain")),
						int(col.get("deploy_count", 0)),
						bool(col.get("sovereign", false)),
					]
				)
			)
	if ngu_thu_lv == 0 and beasts_sig.is_empty() and colonies_sig.is_empty():
		return []
	return ["companions", ngu_thu_lv, beasts_sig, colonies_sig]


## [param v] with every whole-number float made an int, recursively (JSON gives back 3 as 3.0).
static func _norm(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 1e15:
				return int(f)
			return v
		TYPE_ARRAY:
			return _norm_array(v as Array)
		TYPE_DICTIONARY:
			return _norm_dict(v as Dictionary)
	return v


static func _norm_array(arr: Array) -> Array:
	var idx := 0
	for elem in arr:
		var t: int = typeof(elem)
		if t == TYPE_INT or t == TYPE_STRING or t == TYPE_BOOL:
			idx += 1
			continue
		if t == TYPE_FLOAT:
			var ef: float = elem
			if is_finite(ef) and ef == floorf(ef) and absf(ef) < 1e15:
				var out: Array = arr.duplicate()
				out[idx] = int(ef)
				for j in range(idx + 1, arr.size()):
					out[j] = _norm(arr[j])
				return out
		elif t == TYPE_ARRAY:
			var na: Array = _norm_array(elem as Array)
			if not is_same(na, elem):
				var out2: Array = arr.duplicate()
				out2[idx] = na
				for j in range(idx + 1, arr.size()):
					out2[j] = _norm(arr[j])
				return out2
		elif t == TYPE_DICTIONARY:
			var nd: Dictionary = _norm_dict(elem as Dictionary)
			if not is_same(nd, elem):
				var out3: Array = arr.duplicate()
				out3[idx] = nd
				for j in range(idx + 1, arr.size()):
					out3[j] = _norm(arr[j])
				return out3
		idx += 1
	return arr


static func _norm_dict(d: Dictionary) -> Dictionary:
	if d.is_empty():
		return d
	var out := {}
	for k in d:
		var val: Variant = d[k]
		var t: int = typeof(val)
		var nk: String = k if typeof(k) == TYPE_STRING else str(k)
		if t == TYPE_FLOAT:
			var vf: float = val
			out[nk] = int(vf) if (is_finite(vf) and vf == floorf(vf) and absf(vf) < 1e15) else vf
		elif t == TYPE_ARRAY:
			out[nk] = _norm_array(val as Array)
		elif t == TYPE_DICTIONARY:
			out[nk] = _norm_dict(val as Dictionary)
		else:
			out[nk] = val
	return out


## Brings every person's rating record up to date with the World DB (States and Transitions): a new fighter becomes
func refresh(season_key: int = -1) -> void:
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	if not _active_synced or ratings_tbl.size() != _tracked_table_count:
		_active_ids.clear()
		for rid_v in ratings_tbl:
			var rec_v: Variant = ratings_tbl[rid_v]
			if rec_v is Dictionary:
				var rid: String = rid_v if rid_v is String else str(rid_v)
				if rid != "" and rid != SEASON_RECORD and (rec_v as Dictionary).get("state", "") != GONE:
					_active_ids[rid] = true
		_active_synced = true
	var max_r: int = _max_realm()
	var data_ver: String = str(_knobs.get("data_version", ""))
	var liv: Array = _db.living_raw()
	for p: Dictionary in liv:
		if season_key >= 0 and int(p.get("joined_season", -1)) == season_key:
			continue  # created by an event after this season's plan: it joins the next one (AC-PR-48)
		var id_v: Variant = p.get("id", "")
		var id: String = id_v if id_v is String else str(id_v)
		if p.get("alive", true) == true:
			var rec_v: Variant = ratings_tbl.get(id, null)
			if rec_v is Dictionary:
				var rec: Dictionary = rec_v as Dictionary
				var st_v: Variant = rec.get("state", "")
				if st_v == GONE:
					_active_ids.erase(id)
					continue
				var realm: int = clampi(int(p.get("realm_index", 0)), 0, max_r)
				if int(rec.get("realm", -1)) == realm:
					if st_v == STALE:
						continue
					if st_v == PROVISIONAL:
						var stage: int = int(p.get("stage", 0))
						var next_base: float = _provisional_base(realm, stage)
						if float(rec.get("base", 0.0)) != next_base:
							rec["base"] = next_base
							_mark_prev_dirty(id)
							_mark_top_dirty(id, PROVISIONAL, next_base, float(rec.get("offset", 0.0)), true)
							table_version += 1
						continue
					if st_v == RATED:
						if str(rec.get("version", "")) != data_ver or str(rec.get("sig", "")) != build_sig(p):
							rec["state"] = STALE
							_mark_top_dirty(id, STALE, float(rec.get("base", 0.0)), float(rec.get("offset", 0.0)), true)
							table_version += 1
						continue
		var r_p: Dictionary = refresh_person(p)
		if r_p.is_empty() or str(r_p.get("state", "")) == GONE:
			_active_ids.erase(id)
	var liv_dict: Dictionary = _db.living_table_view()
	var dead_active: Array = []
	for aid_v in _active_ids:
		if not liv_dict.has(aid_v):
			var aid: String = aid_v if aid_v is String else str(aid_v)
			var p_d: Dictionary = _db.peek_record("people", aid)
			if p_d.is_empty():
				continue
			if season_key >= 0 and int(p_d.get("joined_season", -1)) == season_key:
				continue
			var gone_rec: Dictionary = refresh_person(p_d)
			if gone_rec.is_empty() or str(gone_rec.get("state", "")) == GONE:
				dead_active.append(aid_v)
	for aid_v in dead_active:
		_active_ids.erase(aid_v)
	if not _compiled.is_empty():
		var dead_comp: Array = []
		for cid_v in _compiled:
			if not liv_dict.has(cid_v):
				var p_c: Dictionary = _db.peek_record("people", cid_v if cid_v is String else str(cid_v))
				if (
					not p_c.is_empty()
					and not (season_key >= 0 and int(p_c.get("joined_season", -1)) == season_key)
					and not bool(p_c.get("alive", true))
				):
					dead_comp.append(cid_v)
		for cid_v in dead_comp:
			refresh_person(_db.peek_record("people", cid_v if cid_v is String else str(cid_v)))
	_tracked_table_count = ratings_tbl.size()


## [method refresh] for one person record; returns its rating record (empty for a dead person never rated).
func refresh_person(p: Dictionary) -> Dictionary:
	var id_v: Variant = p.get("id", "")
	var id: String = id_v if id_v is String else str(id_v)
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	if not bool(p.get("alive", true)):
		var gone_v: Variant = ratings_tbl.get(id, null)
		var gone: Dictionary = gone_v as Dictionary if gone_v is Dictionary else {}
		if not gone.is_empty():
			if str(gone.get("state", "")) != GONE:
				gone["state"] = GONE
				_mark_top_dirty(id, GONE, 0.0, 0.0, true)
				table_version += 1
		_compiled.erase(id)
		_sig_cache.erase(id)
		_eph_cache.erase(id)
		return gone
	var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
	var stage: int = int(p.get("stage", 0))
	var rec_v: Variant = ratings_tbl.get(id, null)
	var rec: Dictionary = rec_v as Dictionary if rec_v is Dictionary else _ensure(id, realm, stage)
	var state: String = str(rec.state)
	if state == GONE:
		return rec
	if int(rec.realm) != realm:
		var nb_r: float = _provisional_base(realm, stage)
		rec["state"] = PROVISIONAL
		rec["realm"] = realm
		rec["base"] = nb_r
		_mark_prev_dirty(id)
		_mark_top_dirty(id, PROVISIONAL, nb_r, float(rec.get("offset", 0.0)), true)
		table_version += 1
	elif state == PROVISIONAL:
		var next_base: float = _provisional_base(realm, stage)
		if float(rec.get("base", 0.0)) != next_base:
			rec["base"] = next_base
			_mark_prev_dirty(id)
			_mark_top_dirty(id, PROVISIONAL, next_base, float(rec.get("offset", 0.0)), true)
			table_version += 1
	elif (
		state == RATED
		and (
			str(rec.get("version", "")) != str(_knobs.get("data_version", ""))
			or str(rec.get("sig", "")) != build_sig(p)
		)
	):
		rec["state"] = STALE
		_mark_top_dirty(id, STALE, float(rec.get("base", 0.0)), float(rec.get("offset", 0.0)), true)
		table_version += 1
	return rec


## What [method refresh_person] would say about [param p], without changing anything (ADR-0006 decision 1: reads
func peek_person(p: Dictionary) -> Dictionary:
	var rec: Dictionary = _db.get_record(TABLE, str(p.id))
	var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
	var stage: int = int(p.get("stage", 0))
	if rec.is_empty():
		var state0: String = GONE if not bool(p.get("alive", true)) else PROVISIONAL
		return {"state": state0, "base": _snap(ladder.provisional(realm, stage, _gd)), "offset": 0.0}
	var out := {"state": str(rec.state), "base": float(rec.base), "offset": float(rec.offset)}
	if not bool(p.get("alive", true)) or out.state == GONE:
		out.state = GONE
		return out
	if int(rec.realm) != realm or out.state == PROVISIONAL:
		out.state = PROVISIONAL
		out.base = _snap(ladder.provisional(realm, stage, _gd))
	elif (
		out.state == RATED
		and (
			str(rec.get("version", "")) != str(_knobs.get("data_version", ""))
			or str(rec.get("sig", "")) != build_sig(p)
		)
	):
		out.state = STALE
	return out


## Runs a panel for [param c] now (the player's synchronous panel, ADR-0003 decision 5): compiles it, searches its
func run_panel(c: Character, sheet: StatSheet, game_seed: int, season: int, coarse: bool = false) -> Dictionary:
	var errors: Array = []
	if c.has_capability(16) and c.has_capability(17):
		errors.append(
			"Capabilities #16 (Vạn Thú Đồng Tâm) and #17 (Thú Hồn Hợp Thể) are mutually exclusive (AC-EF-32)."
		)
		return {"ok": false, "errors": errors}
	var bf: Dictionary = FighterCompiler.character_build_file(c, _gd, _db, sheet, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(_gd, c, sheet)
	if not pay.is_empty():
		bf["diagram"] = pay
	var p: RefCounted = _compile_bf(bf, errors)
	if p == null:
		return {"ok": false, "errors": errors}
	var rec: Dictionary = ensure(c)
	var r: int = clampi(c.realm_index, 0, _max_realm())
	_prebuild(null)
	var res: Dictionary = panel(p, r, rec, game_seed, season, coarse)
	_set_base(rec, float(res.base), r, coarse, build_sig(_db.peek_record("people", c.id)))
	return {"ok": true, "base": rec.base, "fights": res.fights, "probes": res.probes}


## Formulas B for a compiled fighter [param p] ([FighterProfile] or [code]NativeProfile[/code]) at realm [param r],
func panel(p: RefCounted, r: int, rec: Dictionary, game_seed: int, season: int, coarse: bool) -> Dictionary:
	var warm: bool = _is_warm(rec, r, coarse)
	var start_k: int = ladder.nearest_rung(r, float(rec.base) + float(rec.offset)) if warm else 0
	if int(rec.seeds.season) != season:
		rec["seeds"] = {"season": season, "counts": {}}
	return panel_core(p, r, str(rec.id), warm, start_k, coarse, rec.seeds.counts, game_seed, season)


## The search with real fights against realm [param r]'s rungs, seeded per rule 13 / ADR-0003 decision 4.
## Pass [param knobs_opt] (a non-read-only copy from [method _panel_knobs_copy]) when invoked on worker threads
## so background GDScript fallback tasks never index frozen [member _knobs].
func panel_core(
	p: RefCounted,
	r: int,
	fid: String,
	warm: bool,
	start_k: int,
	coarse: bool,
	counts: Dictionary,
	game_seed: int,
	season: int,
	knobs_opt: Dictionary = {}
) -> Dictionary:
	var k_src: Dictionary = knobs_opt if not knobs_opt.is_empty() else _knobs
	if FightBackend.is_native_available() and ladder.is_ready_for_native():
		var out: Array = FightBackend.run_panels_batch(
			[
				{
					"profile": p,
					"id": fid,
					"realm": r,
					"warm": warm,
					"start_k": start_k,
					"coarse": coarse,
					"counts": counts
				}
			],
			ladder,
			k_src,
			game_seed,
			season,
			_k,
			0
		)
		if out.size() == 1 and out[0] is Dictionary and not (out[0] as Dictionary).is_empty():
			var item: Dictionary = out[0] as Dictionary
			var new_counts: Dictionary = item["counts"] as Dictionary
			counts.clear()
			for ck in new_counts:
				counts[ck] = new_counts[ck]
			return item["result"] as Dictionary
	var step: int = int(k_src.warm_step) if warm else int(k_src.cold_step)
	var fights: int = int(k_src.coarse_probe_fights) if coarse else int(k_src.probe_fights)
	var stop: int = int(k_src.coarse_bracket) if coarse else 1
	var probe := func(k: int, n: int) -> float:
		var rung: FighterProfile = ladder.rung_profile(r, k)
		var key := str(k)
		var base_seed: int = RngUtils.stable_hash("rankp:%d:%d:%s:%d:%d" % [game_seed, season, fid, r, k])
		var s := 0.0
		for i in n:
			var idx: int = int(counts.get(key, 0))
			counts[key] = idx + 1
			s += fight_score(p, rung, base_seed + idx, i % 2 == 0)
		return s
	return PanelSearch.search(
		probe, ladder.ladder(r), ladder.k_max, start_k, step, stop, fights, float(k_src.prior_games), ladder.k_min
	)


## One fight's score for [param p] against [param q]: 1 a win, 0.5 a draw or the time limit, 0 a loss; [param p] is
func fight_score(p: RefCounted, q: RefCounted, fight_seed: int, as_a: bool) -> float:
	if NativeFightPack.is_native_profile(p) and NativeFightPack.is_native_profile(q):
		var core: Object = FightBackend.get_core()
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _k) if core != null else null
		if nk != null:
			var raw: Dictionary = FightBackend.run_native_handles(
				p if as_a else q, q if as_a else p, nk, fight_seed, Fight.Order.COIN, {}, false
			)
			if raw.is_empty() or (raw.has("error") and str(raw["error"]) != ""):
				push_error(
					(
						"RatingService.fight_score: FightBackend.run_native_handles failed (%s)"
						% str(raw.get("error", "empty"))
					)
				)
				return 0.5
			if (
				bool(raw.get("timed_out", false))
				or (
					int(NativeFightUnpack._to_ending(raw.get("ending", FightResult.Ending.DRAW)))
					== int(FightResult.Ending.FLIGHT)
				)
			):
				return 0.5
			var win: int = int(NativeFightUnpack._to_winner(raw.get("winner", FightResult.Winner.DRAW)))
			if win == int(FightResult.Winner.A):
				return 1.0 if as_a else 0.0
			if win == int(FightResult.Winner.B):
				return 0.0 if as_a else 1.0
			return 0.5
	var res: FightResult = FightBackend.run(
		p if as_a else q, q if as_a else p, _k, fight_seed, Fight.Order.COIN, {}, false
	)
	if res == null:
		push_error(
			(
				"RatingService.fight_score: FightBackend.run returned null (backend=%s)"
				% FightBackend.kind_name(FightBackend.resolved())
			)
		)
		return 0.5
	match res.win_code():
		"A":
			return 1.0 if as_a else 0.0
		"B":
			return 0.0 if as_a else 1.0
	return 0.5


## One Market Auction mirror duel (`"m"` wave, market.md Rule 11 & AC-MK-13a) between immutable profiles
func mirror_duel(p_a: RefCounted, p_b: RefCounted, fight_seed: int, swap_sides: bool) -> Array:
	return _MarketAuctions.run_mirror_duel(p_a, p_b, _k, fight_seed, swap_sides)


## Formulas D's K for a fighter with [param n] rated fights.
func k_factor(n: int) -> float:
	return maxf(float(_knobs.K_min), float(_knobs.K_0) / (1.0 + float(n) / float(_knobs.n_half)))


## Formulas D for one rated fight that [param a] scored [param s_a] in against [param b]: both offsets move from the
func apply_fight(a: Dictionary, b: Dictionary, s_a: float) -> void:
	var ra: float = float(a.base) + float(a.offset)
	var rb: float = float(b.base) + float(b.offset)
	var ka: float = k_factor(int(a.n))
	var kb: float = k_factor(int(b.n))
	var e_a: float = PanelSearch.expected(ra, rb)
	var cap: float = float(_knobs.offset_cap)
	a["offset"] = _snap(clampf(float(a.offset) + ka * (s_a - e_a), -cap, cap))
	b["offset"] = _snap(clampf(float(b.offset) + kb * ((1.0 - s_a) - (1.0 - e_a)), -cap, cap))
	a["n"] = int(a.n) + 1
	b["n"] = int(b.n) + 1
	var aid: String = str(a.get("id", ""))
	var bid: String = str(b.get("id", ""))
	_mark_prev_dirty(aid)
	_mark_prev_dirty(bid)
	_mark_top_dirty(aid, str(a.get("state", "")), float(a.base), float(a.offset), true)
	_mark_top_dirty(bid, str(b.get("state", "")), float(b.base), float(b.offset), true)
	table_version += 1


## Plans season [param season_key]'s batch (rule 14), after [method refresh]: the player's panel, the Stale and
## Provisional NPCs, pair fights, and `T-2` auction mirrors. Pass [param budget] >= 0 to override the configured
## `season_fight_budget` (e.g. `observer_season_fight_budget` in Observer Mode or `0` on bulk overshoot); when
## [param observer_thread_cap] is true or [param player] is null, sets [member SeasonBatch.batch_threads] to
## `maxi(1, OS.get_processor_count() - 2)` (further clamped at runtime to `mini(4, maxi(1, cpus / 2))`;
## ADR-0017 Decision 3.3 / power-rankings.md Formula J).
func plan_season(
	game_seed: int,
	season_key: int,
	year: int,
	season_in_year: int,
	player: Character,
	player_sheet: StatSheet,
	budget: int = -1,
	observer_thread_cap: bool = false
) -> SeasonBatch:
	_planning = true
	_plan_sigs = {}
	_plan_ephs = {}
	_begin_plan_compile_cache()
	var b: SeasonBatch = _plan(
		game_seed, season_key, year, season_in_year, player, player_sheet, budget, observer_thread_cap
	)
	_end_plan_compile_cache()
	_planning = false
	_plan_sigs = {}
	_plan_ephs = {}
	return b


## Plans a lightweight `T-2` auction mirror-only batch (power-rankings.md Formula J; ADR-0017 Decision 3.3).
## Strictly skips [method refresh] and [method _kd_slice], sets [member SeasonBatch.budget] to `0` with empty
## `panels`/`pairs`, populates only `_MarketAuctions.plan_batch_mirrors()`, sets [member SeasonBatch.batch_threads]
## to `maxi(1, OS.get_processor_count() - 2)` (further clamped at runtime to `mini(4, maxi(1, cpus / 2))`),
## and returns `null` when no `T-2` auction mirrors were planned.
func plan_mirror_only_batch(game_seed: int, season_key: int) -> SeasonBatch:
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = season_key
	b.budget = 0
	b.panel_budget = 0
	b.batch_threads = maxi(1, OS.get_processor_count() - 2)
	b._panel_knobs = _panel_knobs_copy()
	_prebuild(b)
	_MarketAuctions.plan_batch_mirrors(_gd, _db, b, sheet_fn)
	if b.mirrors.is_empty():
		return null
	_hand_to_workers(b)
	return b


func _plan(
	game_seed: int,
	season_key: int,
	year: int,
	season_in_year: int,
	player: Character,
	player_sheet: StatSheet,
	budget: int,
	observer_thread_cap: bool = false
) -> SeasonBatch:
	refresh(season_key)
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = season_key
	b.budget = int(_knobs.season_fight_budget) if budget < 0 else budget
	b._panel_knobs = _panel_knobs_copy()
	var is_observer: bool = observer_thread_cap or player == null
	var obs_ratings: Dictionary = (
		Dictionary(_gd.observer_mode().get("ratings", {})) if (is_observer and _gd != null) else {}
	)
	if is_observer:
		var obs_share: float = clampf(
			float(obs_ratings.get("observer_panel_budget_share", float(_knobs.panel_budget_share))),
			0.1,
			0.9
		)
		b.panel_budget = floori(float(b.budget) * obs_share)
		b.batch_threads = maxi(1, OS.get_processor_count() - 2)
	else:
		b.panel_budget = floori(float(b.budget) * float(_knobs.panel_budget_share))
	var region: String = ""
	var player_build: Dictionary = {}
	if player != null:
		region = str(_db.get_record("places", player.location_id).get("region_id", ""))
	# the player's panel first
	var min_panel_fights_sum := 0
	if player != null:
		var prec: Dictionary = ensure(player)
		if str(prec.state) == STALE or str(prec.state) == PROVISIONAL:
			player_build = FighterCompiler.character_build_file(
				player, _gd, _db, player_sheet, [], {"for_ranking": true}
			)
			var player_pay: Dictionary = Diagrams.panel_payload(_gd, player, player_sheet)
			if not player_pay.is_empty():
				player_build["diagram"] = player_pay
			var pp: RefCounted = _compile_bf(player_build)
			if pp != null:
				var pq: SeasonBatch.PanelJob = _queue_panel(
					prec, pp, false, build_sig(_db.peek_record("people", player.id)), season_key
				)
				b.panels.append(pq)
				min_panel_fights_sum += _panel_min_fights(pq)
	var nr: int = _n_realms
	var waiting_hi: Array = []  # player's region, by realm 0..nr-1
	var waiting_lo: Array = []  # other regions (or when region == ""), by realm 0..nr-1
	var by_realm: Array = []
	for _ri in nr:
		waiting_hi.append([])
		waiting_lo.append([])
		by_realm.append([])
	var waiting_total := 0
	var by_id: Dictionary = {}
	var top: Array = []
	var kd_fighters: Array = []
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	var places_tbl: Dictionary = _db.table_view("places") if region != "" else _EMPTY_DICT
	for x: Dictionary in _db.living_raw():
		if (
			not bool(x.get("alive", true))
			or bool(x.get("is_player", false))
			or int(x.get("joined_season", -1)) == season_key
		):
			continue
		var id_v: Variant = x.get("id", "")
		var id: String = id_v if id_v is String else str(id_v)
		var ri: int = int(x.get("realm_index", 0))
		var rrec_v: Variant = ratings_tbl.get(id, null)
		var st: String = str((rrec_v as Dictionary).get("state", "")) if rrec_v is Dictionary else ""
		if st == STALE or st == PROVISIONAL:
			var r_bkt: int = clampi(ri, 0, nr - 1)
			var in_reg: bool = false
			if region != "":
				var pl_v: Variant = places_tbl.get(str(x.get("location_id", "")), null)
				in_reg = pl_v is Dictionary and str((pl_v as Dictionary).get("region_id", "")) == region
			if in_reg:
				(waiting_hi[r_bkt] as Array).append(x)
			else:
				(waiting_lo[r_bkt] as Array).append(x)
			waiting_total += 1
		if not bool(x.get("is_beast", false)):
			by_id[id] = x
			if ri >= 0 and ri < nr:
				(by_realm[ri] as Array).append(x)
			if _top_realms.has(ri):
				top.append(id)
			if ri == KD_REALM:
				kd_fighters.append(x)
	b.waiting = b.panels.size() + waiting_total
	if is_observer:
		# Observer Mode (ADR-0017 / AC-OG-25): select high-realm pairs first so Kết Đan / Top-50 contenders are
		# never starved by Luyện Khí. Since `unused_pair_room > b.panel_budget` iff `total_pairs < b.budget - b.panel_budget`,
		# once `rr + realms (nr-1..1)` already meet `pair_floor`, `b.panel_budget` is guaranteed unchanged — we can plan
		# panels first, compute the exact all-wave `max_playable_pairs`, and skip sorting/matching unplayable Luyện Khí pairs!
		var met_obs := {}
		var pair_floor: int = maxi(0, b.budget - b.panel_budget)
		top.sort_custom(id_less)
		for i in top.size():
			for j in range(i + 1, top.size()):
				if b.pairs.size() < b.budget:
					_add_pair(b, top[i], top[j], "rr", met_obs)
		for r in range(nr - 1, 0, -1):
			if b.pairs.size() < b.budget:
				_matchmake(b, by_realm[r] as Array, r, met_obs)
		var high_pairs_enough: bool = b.pairs.size() >= pair_floor
		if not high_pairs_enough:
			if nr > 0 and b.pairs.size() < b.budget:
				_matchmake(b, by_realm[0] as Array, 0, met_obs)
			_kd_slice(b, kd_fighters, year, season_in_year, met_obs)
			var unused_pair_room: int = maxi(0, b.budget - b.pairs.size())
			b.panel_budget = mini(b.budget, maxi(b.panel_budget, unused_pair_room))
		_plan_observer_panels(
			b,
			waiting_hi,
			waiting_lo,
			nr,
			season_key,
			min_panel_fights_sum,
			obs_ratings
		)
		# Trim unplayable pair tail using the exact all-wave guaranteed panel fight floor so we never compile
		# profiles for pairs that SeasonBatch.run() cannot mathematically reach:
		# - If all panels run: panel_fights >= sum(min_fights)
		# - If waves stop early at panel `next`: left < panels[next].max_fights <= max_single_pf,
		#   so panel_fights = panel_budget - left >= panel_budget - max_single_pf + 1.
		var total_min_pf := 0
		var max_single_pf := 0
		for pj in b.panels:
			total_min_pf += _panel_min_fights(pj)
			if pj.max_fights > max_single_pf:
				max_single_pf = pj.max_fights
		var guaranteed_min_panel_fights := 0
		if not b.panels.is_empty():
			var stop_floor: int = maxi(0, b.panel_budget - max_single_pf + 1)
			guaranteed_min_panel_fights = mini(total_min_pf, stop_floor)
		var max_playable_pairs: int = maxi(0, b.budget - guaranteed_min_panel_fights)
		if high_pairs_enough:
			if b.pairs.size() > max_playable_pairs:
				b.pairs.resize(max_playable_pairs)
			if nr > 0 and b.pairs.size() < max_playable_pairs:
				_matchmake(b, by_realm[0] as Array, 0, met_obs, max_playable_pairs)
			_kd_slice(b, kd_fighters, year, season_in_year, met_obs, max_playable_pairs)
		elif b.pairs.size() > max_playable_pairs:
			b.pairs.resize(max_playable_pairs)
		_prebuild(b)
	else:
		# Only prepare panels that can mathematically fit within panel_budget given every earlier panel's exact
		# minimum possible fight count; buckets past that point are never even sorted.
		var by_id_less := func(x, y): return id_less(str(x.id), str(y.id))
		var panels_full := false
		for r_bkt in range(nr - 1, -1, -1):
			if panels_full:
				break
			for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
				if panels_full:
					break
				var bucket: Array = bucket_v as Array
				if bucket.is_empty():
					continue
				if bucket.size() > 1:
					bucket.sort_custom(by_id_less)
				for x in bucket:
					var xrec: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
					var xr: int = clampi(int(xrec.realm), 0, nr - 1)
					var xwarm: bool = _is_warm(xrec, xr, false)
					var xstart_k: int = ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
					var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
					if min_panel_fights_sum + int(xbounds[1]) > b.panel_budget:
						panels_full = true
						break
					var p: RefCounted = _profile(x)
					if p != null:
						b.panels.append(_queue_panel(xrec, p, false, build_sig(x), season_key))
						min_panel_fights_sum += int(xbounds[0])
		_prebuild(b)
		# pair fights: round robin, matchmaking, Kết Đan slice (rule 14's order).
		# Select pairings first from rating records, then compile profiles lazily only for fighters that enter pairs.
		var met := {}
		top.sort_custom(id_less)
		# Only a prefix of at most the budget can play, and a later pair never changes an earlier one's seed, so pairs
		# past the budget are not generated (a short multi-season budget then plans quickly).
		for i in top.size():
			for j in range(i + 1, top.size()):
				if b.pairs.size() < b.budget:
					_add_pair(b, top[i], top[j], "rr", met)
		for r in nr:
			if b.pairs.size() < b.budget:
				_matchmake(b, by_realm[r] as Array, r, met)
		_kd_slice(b, kd_fighters, year, season_in_year, met)
	var failed_compile: Dictionary = {}
	var drop_count := 0
	for f in b.pairs:
		if not b.profiles.has(f.a) and not failed_compile.has(f.a):
			var pa: RefCounted = _profile(by_id[f.a])
			if pa != null:
				b.profiles[f.a] = pa
			else:
				failed_compile[f.a] = true
		if not b.profiles.has(f.b) and not failed_compile.has(f.b):
			var pb: RefCounted = _profile(by_id[f.b])
			if pb != null:
				b.profiles[f.b] = pb
			else:
				failed_compile[f.b] = true
		if failed_compile.has(f.a) or failed_compile.has(f.b):
			drop_count += 1
	if drop_count > 0:
		var kept: Array[SeasonBatch.PairFight] = []
		kept.resize(b.pairs.size() - drop_count)
		var wi := 0
		for f in b.pairs:
			if not failed_compile.has(f.a) and not failed_compile.has(f.b):
				kept[wi] = f
				wi += 1
		b.pairs = kept
	# T-2 Market Auction `"m"` mirror wave (market.md Rule 11 & AC-MK-13a): populates BOTH clone A & B in
	# b.builds AND b.profiles unconditionally (surviving pool == null thread fallback & budget == 0).
	_MarketAuctions.plan_batch_mirrors(_gd, _db, b, sheet_fn)
	_hand_to_workers(b, player_build, player.id if player != null else "")
	return b


## Returns the set of living actor IDs currently participating in active Emergent Arcs (`world:w_npc_arcs.active`),
## so Observer Mode panel scheduling gives active-arc combatants full panels ahead of low-realm coarse triage.
func _active_arc_pids() -> Dictionary:
	var out: Dictionary = {}
	if _db == null:
		return out
	var arcs_v: Variant = _db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return out
	var active_v: Variant = (arcs_v as Dictionary).get("active", null)
	if not (active_v is Array):
		return out
	for raw_arc in active_v as Array:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var ast: String = str(arc.get("state", ""))
		if ast != "" and ast != "SEEDED" and ast != "STAGE_ACTIVE":
			continue
		var roles_v: Variant = arc.get("roles", null)
		if roles_v is Dictionary:
			for raw_rp in (roles_v as Dictionary).values():
				var rp: String = str(raw_rp).strip_edges()
				if rp != "":
					out[rp] = true
		elif roles_v is Array:
			for raw_rp in roles_v as Array:
				var rp: String = str(raw_rp).strip_edges()
				if rp != "":
					out[rp] = true
	return out


## Observer Mode panel scheduler (ADR-0017 / AC-OG-25): when every waiting fighter fits as a full panel inside
## `b.panel_budget`, queues all as full panels (higher realm first, Provisional before Stale, then id).
## Otherwise applies staged triage: (1) full panels for realms `>= coarse_below` so Top-50 and high-realm
## breakthroughs converge to `RATED` immediately, (2) 12-fight coarse panels for ALL low-realm `PROVISIONAL`
## fighters so zero combatants remain on wildly inaccurate flat provisional guesses, (3) full panels for
## low-realm `STALE` active Emergent Arc participants so lethal arc duels use exact ratings rather than
## coarse-bracket estimates, and (4) full refinement panels for remaining low-realm `STALE` fighters.
static func _sort_people_by_id(arr: Array) -> void:
	var n: int = arr.size()
	if n <= 1:
		return
	var keyed: Array = []
	keyed.resize(n)
	for i in n:
		var x: Dictionary = arr[i] as Dictionary
		var id_v: Variant = x.get("id", "")
		var id: String = id_v if id_v is String else str(id_v)
		keyed[i] = [id.length(), id, x]
	keyed.sort()
	for i in n:
		arr[i] = (keyed[i] as Array)[2]


func _plan_observer_panels(
	b: SeasonBatch,
	waiting_hi: Array,
	waiting_lo: Array,
	nr: int,
	season_key: int,
	min_panel_fights_sum: int,
	obs_ratings: Dictionary
) -> void:
	if b.panel_budget <= 0:
		return
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	var coarse_below: int = clampi(
		int(obs_ratings.get("observer_provisional_coarse_below_realm", KD_REALM)), 0, nr
	)
	var need_coarse_triage := false
	if coarse_below > 0:
		var full_worst: int = min_panel_fights_sum
		for r_bkt in range(nr - 1, -1, -1):
			for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
				for x in bucket_v as Array:
					var xrec: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
					var xr: int = clampi(int(xrec.realm), 0, nr - 1)
					var xwarm: bool = _is_warm(xrec, xr, false)
					var xstart_k: int = (
						ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
					)
					full_worst += int(_panel_fight_bounds(xstart_k, xwarm, false)[1])
					if full_worst > b.panel_budget:
						need_coarse_triage = true
						break
				if need_coarse_triage:
					break
			if need_coarse_triage:
				break
	var cur_min: int = min_panel_fights_sum
	if not need_coarse_triage:
		var full_stop := false
		for r_bkt in range(nr - 1, -1, -1):
			if full_stop:
				break
			for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
				if full_stop:
					break
				var bucket: Array = bucket_v as Array
				if bucket.is_empty():
					continue
				var provs_all: Array = []
				var stales_all: Array = []
				for x in bucket:
					var xrec0: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
					if str(xrec0.get("state", "")) == PROVISIONAL:
						provs_all.append(x)
					else:
						stales_all.append(x)
				_sort_people_by_id(provs_all)
				_sort_people_by_id(stales_all)
				for sub_list in [provs_all, stales_all]:
					if full_stop:
						break
					for x in sub_list as Array:
						var xrec: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
						var xr: int = clampi(int(xrec.realm), 0, nr - 1)
						var xwarm: bool = _is_warm(xrec, xr, false)
						var xstart_k: int = (
							ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
						)
						var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
						if cur_min + int(xbounds[1]) > b.panel_budget:
							full_stop = true
							break
						if _append_observer_panel(b, x, xrec, false, season_key):
							cur_min += int(xbounds[0])
		return
	# Pass 1: high-realm (>= coarse_below) full panels — Provisional breakthroughs first, then Stale.
	var p1_full := false
	for r_bkt in range(nr - 1, coarse_below - 1, -1):
		if p1_full:
			break
		for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
			if p1_full:
				break
			var bucket: Array = bucket_v as Array
			if bucket.is_empty():
				continue
			var provs_hi: Array = []
			var stales_hi: Array = []
			for x in bucket:
				var xrec0: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
				if str(xrec0.get("state", "")) == PROVISIONAL:
					provs_hi.append(x)
				else:
					stales_hi.append(x)
			_sort_people_by_id(provs_hi)
			_sort_people_by_id(stales_hi)
			for sub_list in [provs_hi, stales_hi]:
				if p1_full:
					break
				for x in sub_list as Array:
					var xrec: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
					var xr: int = clampi(int(xrec.realm), 0, nr - 1)
					var xwarm: bool = _is_warm(xrec, xr, false)
					var xstart_k: int = (
						ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
					)
					var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
					if cur_min + int(xbounds[1]) > b.panel_budget:
						p1_full = true
						break
					if _append_observer_panel(b, x, xrec, false, season_key):
						cur_min += int(xbounds[0])
	# Pass 2: ALL low-realm (< coarse_below) Provisional fighters — coarse panels (12-28 fights) first so
	# zero combatants remain on unmeasured flat provisional guesses.
	var queued_low: Dictionary = {}
	var p2_full := false
	for r_bkt in range(coarse_below - 1, -1, -1):
		if p2_full:
			break
		for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
			if p2_full:
				break
			var provs: Array = []
			for x in bucket_v as Array:
				var xid: String = str(x.id)
				var xrec_p: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
				if str(xrec_p.get("state", "")) == PROVISIONAL:
					provs.append(x)
			if provs.is_empty():
				continue
			_sort_people_by_id(provs)
			for x in provs:
				var xid: String = str(x.id)
				var xrec: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
				var xbounds: Array = _panel_fight_bounds(0, false, true)
				if cur_min + int(xbounds[1]) > b.panel_budget:
					p2_full = true
					break
				if _append_observer_panel(b, x, xrec, true, season_key):
					cur_min += int(xbounds[0])
					queued_low[xid] = true
	# Pass 3: low-realm (< coarse_below) Stale active Emergent Arc participants — upgrade to full panels
	# ahead of non-arc Stale fighters so lethal arc climaxes use exact ratings rather than coarse brackets.
	var arc_pids: Dictionary = _active_arc_pids()
	if not arc_pids.is_empty():
		var p3_full := false
		for r_bkt in range(coarse_below - 1, -1, -1):
			if p3_full:
				break
			for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
				if p3_full:
					break
				var arc_stales: Array = []
				for x in bucket_v as Array:
					var xid: String = str(x.id)
					if not queued_low.has(xid) and arc_pids.has(xid):
						var xrec_a: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
						if str(xrec_a.get("state", "")) == STALE:
							arc_stales.append(x)
				if arc_stales.is_empty():
					continue
				_sort_people_by_id(arc_stales)
				for x in arc_stales:
					var xid: String = str(x.id)
					var xrec: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
					var xr: int = clampi(int(xrec.realm), 0, nr - 1)
					var xwarm: bool = _is_warm(xrec, xr, false)
					var xstart_k: int = (
						ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
					)
					var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
					if cur_min + int(xbounds[1]) > b.panel_budget:
						p3_full = true
						break
					if _append_observer_panel(b, x, xrec, false, season_key):
						cur_min += int(xbounds[0])
						queued_low[xid] = true
	# Pass 4: remaining low-realm (< coarse_below) Stale fighters — upgrade to full panels with remaining budget.
	var p4_full := false
	for r_bkt in range(coarse_below - 1, -1, -1):
		if p4_full:
			break
		for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
			if p4_full:
				break
			var stales: Array = []
			for x in bucket_v as Array:
				var xid: String = str(x.id)
				if not queued_low.has(xid):
					var xrec_s: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
					if str(xrec_s.get("state", "")) == STALE:
						stales.append(x)
			if stales.is_empty():
				continue
			_sort_people_by_id(stales)
			for x in stales:
				var xid: String = str(x.id)
				var xrec: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
				var xr: int = clampi(int(xrec.realm), 0, nr - 1)
				var xwarm: bool = _is_warm(xrec, xr, false)
				var xstart_k: int = (
					ladder.nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
				)
				var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
				if cur_min + int(xbounds[1]) > b.panel_budget:
					p4_full = true
					break
				if _append_observer_panel(b, x, xrec, false, season_key):
					cur_min += int(xbounds[0])


func _append_observer_panel(
	b: SeasonBatch, x: Dictionary, xrec: Dictionary, coarse: bool, season_key: int
) -> bool:
	var p: RefCounted = _profile(x)
	if p != null:
		b.panels.append(_queue_panel(xrec, p, coarse, build_sig(x), season_key))
		return true
	return false


## Applies a run batch in rule 13's fixed order: every panel by fighter id (base, then offset_keep once), then every
## pair fight by (a, b, index). Guards [method snapshot_prev] on non-empty panels or pairs so mirror-only batches
## update auction `eval_cache` without wiping leaderboard `prev` / `prev_realm` deltas (ADR-0017 / Formula J).
func apply_batch(b: SeasonBatch) -> void:
	var people_tbl: Dictionary = _db.table_view("people")
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	var has_rating_work: bool = not b.panels.is_empty() or not b.pairs.is_empty()
	var done_keyed: Array = []
	for p in b.panels:
		if not p.result.is_empty():
			done_keyed.append([p.id.length(), p.id, p])
	var fought_keyed: Array = []
	for f in b.pairs:
		if f.score >= 0.0:
			fought_keyed.append([f.a.length(), f.a, f.b.length(), f.b, f.index, f])
	if has_rating_work:
		if _prev_synced:
			for dk in done_keyed:
				_prev_dirty[(dk as Array)[1]] = true
			for fk in fought_keyed:
				var fka: Array = fk as Array
				_prev_dirty[fka[1]] = true
				_prev_dirty[fka[3]] = true
		snapshot_prev()
	done_keyed.sort()
	for dk in done_keyed:
		var p: SeasonBatch.PanelJob = (dk as Array)[2] as SeasonBatch.PanelJob
		var rec_v: Variant = ratings_tbl.get(p.id, null)
		if not (rec_v is Dictionary):
			continue
		var rec: Dictionary = rec_v as Dictionary
		var pv: Variant = people_tbl.get(p.id, null)
		if not (pv is Dictionary) or (pv as Dictionary).get("alive", false) != true:
			continue
		if int(rec.realm) != p.realm or str(rec.state) == GONE:
			continue
		if int(rec.get("panels", 0)) != p.panels_before:
			continue  # a panel already ran for it since planning (the player's on-open panel, Edge Cases)
		rec["seeds"] = {"season": b.season, "counts": p.counts}
		_set_base(rec, float(p.result.base), p.realm, p.coarse, p.sig)
		for pr in p.result.probes:  # Edge Cases: off the ladder's end, the id is logged
			if (
				(int(pr[0]) == ladder.k_max and float(pr[2]) >= float(pr[1]))
				or (int(pr[0]) == ladder.k_min and float(pr[2]) <= 0.0)
			):
				log_lines.append("panel of %s ran off its ladder's end (rung %d)" % [p.id, int(pr[0])])
	fought_keyed.sort()
	for fk in fought_keyed:
		var f: SeasonBatch.PairFight = (fk as Array)[5] as SeasonBatch.PairFight
		var pva: Variant = people_tbl.get(f.a, null)
		if not (pva is Dictionary) or (pva as Dictionary).get("alive", false) != true:
			continue
		var pvb: Variant = people_tbl.get(f.b, null)
		if not (pvb is Dictionary) or (pvb as Dictionary).get("alive", false) != true:
			continue
		var ra: Variant = ratings_tbl.get(f.a, null)
		var rb: Variant = ratings_tbl.get(f.b, null)
		if ra is Dictionary and rb is Dictionary:
			apply_fight(ra as Dictionary, rb as Dictionary, f.score)
	if not b.mirrors.is_empty():
		_MarketAuctions.apply_batch_mirrors(_db, b)
	if has_rating_work:
		table_version += 1


## The rankings' change column (design/ux/rankings.md, user 2026-11-24: "change since last season"): every record keeps
## its rating and realm from before the batch. Uses O(touched) incremental updates once synced, falling back to a full
## scan on first sync, load, or external table growth (100% identical to full-table snapshotting).
func snapshot_prev() -> void:
	var tbl: Dictionary = _db.table_view(TABLE)
	var cur_cnt: int = tbl.size()
	if not _prev_synced or cur_cnt > _prev_table_count:
		for rid in tbl:
			var rec_v: Variant = tbl[rid]
			if rec_v is Dictionary:
				var rec: Dictionary = rec_v as Dictionary
				rec["prev"] = _snap(float(rec.get("base", 0.0)) + float(rec.get("offset", 0.0)))
				rec["prev_realm"] = int(rec.get("realm", 0))
		_prev_synced = true
		_prev_dirty.clear()
		_prev_table_count = cur_cnt
	else:
		for rid in _prev_dirty:
			var rec_v: Variant = tbl.get(rid, null)
			if rec_v is Dictionary:
				var rec: Dictionary = rec_v as Dictionary
				rec["prev"] = _snap(float(rec.get("base", 0.0)) + float(rec.get("offset", 0.0)))
				rec["prev_realm"] = int(rec.get("realm", 0))
		_prev_dirty.clear()
		_prev_table_count = cur_cnt
	table_version += 1


## Returns the ordered list of data file stems hashed into [method cast_asset_digest] for [param gd],
static func cast_asset_files(gd: GameData) -> Array[String]:
	var out: Array[String] = []
	for fid in CAST_ASSET_FILES:
		out.append(str(fid))
	var npc_use: bool = (
		gd != null
		and gd.registry != null
		and gd.registry.has_file(Diagrams.FILE)
		and bool(Diagrams.cfg(gd).get("npc_use", false))
	)
	if npc_use:
		for dfid in CAST_DIAGRAM_ASSET_FILES:
			var ds: String = str(dfid)
			if not out.has(ds):
				out.append(ds)
	if DaoDoMastery.npc_use(gd):
		for mfid in CAST_MASTERY_ASSET_FILES:
			var ms: String = str(mfid)
			if not out.has(ms):
				out.append(ms)
	return out


## Deterministic 16-hex SHA-256 digest of the combat and build data files hashed into cast_ratings.json
static func cast_asset_digest(gd: GameData) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for fid in cast_asset_files(gd):
		ctx.update((fid + "\n").to_utf8_buffer())
		var content: Dictionary = (
			gd.file(fid) if (gd != null and gd.registry != null and gd.registry.has_file(fid)) else {}
		)
		ctx.update(JSON.stringify(content, "", true).to_utf8_buffer())
		ctx.update("\n".to_utf8_buffer())
	if gd != null and gd.registry != null and gd.registry.has_file("world_generation"):
		var wg: Dictionary = gd.file("world_generation")
		var people_v: Variant = wg.get("people", {})
		var age_min: Variant = (people_v as Dictionary).get("age_min_by_realm", []) if people_v is Dictionary else []
		var wg_selective: Dictionary = _norm_dict(
			{
				"archetypes": wg.get("archetypes", []),
				"npc_builds": wg.get("npc_builds", {}),
				"people": {"age_min_by_realm": age_min}
			}
		)
		ctx.update("world_generation:selective\n".to_utf8_buffer())
		ctx.update(JSON.stringify(wg_selective, "", true).to_utf8_buffer())
		ctx.update("\n".to_utf8_buffer())
	return ctx.finish().hex_encode().substr(0, 16)


## Loads offline precomputed full-panel base ratings for living authored cast and beasts (Core Rule 16a).
func _apply_precomputed_cast() -> int:
	if not _gd.registry.has_file(CAST_RATINGS_FILE):
		return 0
	var pre: Dictionary = _gd.file(CAST_RATINGS_FILE)
	if int(pre.get("schema_version", 0)) != 1:
		return 0
	var data_ver: String = str(_knobs.get("data_version", ""))
	if str(pre.get("data_version", "")) != data_ver:
		return 0
	if _gd.registry.has_file(WorldBuilder.HISTORY_FILE):
		var hist: Dictionary = _gd.file(WorldBuilder.HISTORY_FILE)
		if int(pre.get("world_data_version", -1)) != int(hist.get("world_data_version", 0)):
			return 0
		if str(pre.get("world_history_version", "")) != str(hist.get("data_version", "")):
			return 0
	var want_digest: String = str(pre.get("asset_digest", ""))
	if want_digest == "" or want_digest != cast_asset_digest(_gd):
		return 0
	var entries_v: Variant = pre.get("entries", {})
	if not (entries_v is Dictionary) or (entries_v as Dictionary).is_empty():
		return 0
	var entries: Dictionary = entries_v as Dictionary
	var applied := 0
	for p: Dictionary in _db.living_raw():
		if not bool(p.get("alive", true)) or bool(p.get("is_player", false)):
			continue
		var ck: String = str(p.get("cast_key", ""))
		if ck == "" or not entries.has(ck):
			continue
		var e_v: Variant = entries[ck]
		if not (e_v is Dictionary):
			continue
		var e: Dictionary = e_v as Dictionary
		var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
		if int(e.get("realm", -1)) != realm:
			continue
		var sig: String = build_sig(p)
		if str(e.get("sig", "")) != sig:
			continue
		var rec: Dictionary = _db.get_record(TABLE, str(p.id))
		if rec.is_empty():
			rec = _ensure(str(p.id), realm, int(p.get("stage", 0)))
		rec["base"] = _snap(float(e.get("base", 0.0)))
		rec["offset"] = 0.0
		rec["n"] = 0
		rec["state"] = RATED
		rec["realm"] = realm
		rec["version"] = data_ver
		rec["sig"] = sig
		rec["panels"] = 1
		rec["seeds"] = {"season": -1, "counts": {}}
		_active_ids[str(p.id)] = true
		applied += 1
	if applied > 0:
		_prev_synced = false
		_prev_dirty.clear()
		_top_buf_full_rebuild = true
		table_version += 1
	return applied


## World generation's ratings (rules 16 and 16a), outside any season budget: matching precomputed authored cast and
func worldgen(game_seed: int, player: Character, player_sheet: StatSheet, start_place: String) -> Dictionary:
	refresh()
	var out := {"player_fights": 0, "precomputed_cast": 0, "coarse_panels": 0, "fights": 0}
	out.precomputed_cast = _apply_precomputed_cast()
	if player != null:
		var done: Dictionary = run_panel(player, player_sheet, game_seed, 0)
		out.player_fights = int(done.get("fights", 0))
	var living: Array = _db.living_raw().filter(
		func(x):
			if not bool(x.get("alive", true)) or bool(x.get("is_player", false)):
				return false
			return str(_db.get_record(TABLE, str(x.id)).get("state", "")) != RATED
	)
	var by_realm := func(x, y):
		if int(x.realm_index) != int(y.realm_index):
			return int(x.realm_index) > int(y.realm_index)
		return id_less(str(x.id), str(y.id))
	var high: Array = living.filter(func(x): return int(x.realm_index) >= KD_REALM)
	high.sort_custom(by_realm)
	var local: Array = living.filter(
		func(x): return int(x.realm_index) < KD_REALM and str(x.get("location_id", "")) == start_place
	)
	local.sort_custom(by_realm)
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = 0
	b.budget = int(_knobs.worldgen_fight_budget)
	b.panel_budget = b.budget
	b._panel_knobs = _panel_knobs_copy()
	for x in high + local:
		var p: RefCounted = _profile(x)
		if p != null:
			b.panels.append(_queue_panel(_db.get_record(TABLE, str(x.id)), p, true, build_sig(x), 0))
	if b.panels.is_empty():
		snapshot_prev()
		return out
	_prebuild(b)
	_hand_to_workers(b)
	b.run(true)
	apply_batch(b)
	out.coarse_panels = b.panels.filter(func(p): return not p.result.is_empty()).size()
	out.fights = b.panel_fights
	return out


## Rule 13's seed for the player's event fight against rated NPC [param npc_id]: a pair fight keyed on the game seed,
func event_fight_seed(player_id: String, npc_id: String, game_seed: int, season: int) -> int:
	var rec: Dictionary = _db.get_record(TABLE, player_id)
	var ev: Dictionary = rec.get("event_seeds", {})
	if int(ev.get("season", -1)) != season:
		ev = {"season": season, "counts": {}}
	var idx: int = int(ev.counts.get(npc_id, 0))
	ev.counts[npc_id] = idx + 1
	if not rec.is_empty():
		rec["event_seeds"] = ev
	var lo: String = player_id if id_less(player_id, npc_id) else npc_id
	var hi: String = npc_id if lo == player_id else player_id
	return RngUtils.stable_hash(SeasonBatch.PAIR_KEY % [game_seed, season, lo, hi, idx])


## Fast read-only rating (`base + offset`) for [method world_fight]: 100% bit-identical to
## `float(peek_person(p).base) + float(peek_person(p).offset)` without calling `build_sig(p)`
## (since `world_fight` never inspects `state` and `RATED -> STALE` never changes `base` or `offset`).
func _peek_world_fight_rating(p: Dictionary, ratings_tbl: Dictionary) -> float:
	var pid_v: Variant = p.get("id", "")
	var pid: String = pid_v as String if pid_v is String else str(pid_v)
	var realm: int = clampi(int(p.get("realm_index", 0)), 0, _max_realm())
	var stage: int = int(p.get("stage", 0))
	var rec_v: Variant = ratings_tbl.get(pid, null)
	if not (rec_v is Dictionary) or (rec_v as Dictionary).is_empty():
		return _provisional_base(realm, stage)
	var rec: Dictionary = rec_v as Dictionary
	var st_v: Variant = rec.get("state", "")
	var base_v: float = float(rec.get("base", 0.0))
	var off_v: float = float(rec.get("offset", 0.0))
	if not bool(p.get("alive", true)) or st_v == GONE:
		return base_v + off_v
	if int(rec.get("realm", -1)) != realm or st_v == PROVISIONAL:
		return _provisional_base(realm, stage) + off_v
	return base_v + off_v


## Pre-fetched Formulas F win probability for [param a] vs [param b] (zero Dictionary allocations).
func world_fight_chance_fast(
	a: Dictionary,
	b: Dictionary,
	ratings_tbl: Dictionary,
	floor_v: float,
	he: float,
	kv_per_pt: float,
	min_c: float,
	max_c: float
) -> float:
	var r_a: float = _peek_world_fight_rating(a, ratings_tbl)
	var r_b: float = _peek_world_fight_rating(b, ratings_tbl)
	var vit_a: float = maxf(float(a.get("vitality", 1.0)), floor_v)
	var vit_b: float = maxf(float(b.get("vitality", 1.0)), floor_v)
	var roll_a: float = r_a + he * log(vit_a) / _ln10
	var roll_b: float = r_b + he * log(vit_b) / _ln10
	var tp_a: Variant = a.get("thien_phu", null)
	var tp_b: Variant = b.get("thien_phu", null)
	var kv_a: float = float((tp_a as Dictionary).get("khi_van", 50)) if tp_a is Dictionary else 50.0
	var kv_b: float = float((tp_b as Dictionary).get("khi_van", 50)) if tp_b is Dictionary else 50.0
	return clampf(
		PanelSearch.expected(roll_a, roll_b) + (kv_a - kv_b) * kv_per_pt,
		min_c,
		max_c
	)


## Formulas F win probability for [param a] vs [param b] without consuming RNG or allocating a result dict.
func world_fight_chance(a: Dictionary, b: Dictionary) -> float:
	var duel: Dictionary = _gd.combat().duel
	return world_fight_chance_fast(
		a,
		b,
		_db.table_view(TABLE),
		float(duel.injured_power_floor),
		float(_knobs.health_elo),
		float(duel.khi_van_per_point),
		float(duel.min_win_chance),
		float(duel.max_win_chance)
	)


## Formulas F, a world fight between person records [param a] and [param b] (rule 11): each side's rating lowered by
func world_fight(a: Dictionary, b: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var chance: float = world_fight_chance(a, b)
	var roll: float = rng.randf()
	return {"win": roll < chance, "chance": chance, "roll": roll}


## Returns a defensive copy of the exact top-[param cutoff] living non-beast non-GONE rated cultivator IDs
## (`pid -> true`) using an incremental watermarked Top-128 buffer (100% bit-identical to scanning `ratings`,
## O(dirty) steady-state; callers cannot mutate internal cache state).
func top50_living_pids(cutoff: int = 50) -> Dictionary:
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	if ratings_tbl.is_empty():
		return {}
	var people_tbl: Dictionary = _db.table_view("people")
	var n_tbl: int = ratings_tbl.size()
	if n_tbl <= _TOP_CACHE_MIN_TABLE or cutoff <= 0 or cutoff > _TOP_BUF_CAP:
		return _scan_top_living_pids(ratings_tbl, people_tbl, cutoff, false)

	if (
		_top_buf_ready
		and not _top_buf_full_rebuild
		and _top_buf_cutoff == cutoff
		and _top_buf_table_count == n_tbl
	):
		if _top_dirty_pids.is_empty():
			var top_alive_ok: bool = true
			var lim_chk: int = mini(_top_buf_pids.size(), cutoff)
			for ci in lim_chk:
				var cpid: String = _top_buf_pids[ci]
				var cp_v: Variant = people_tbl.get(cpid, null)
				if not (cp_v is Dictionary):
					top_alive_ok = false
					break
				var cp: Dictionary = cp_v as Dictionary
				if cp.get("alive") != true or cp.get("is_beast") == true:
					top_alive_ok = false
					break
				var cr_v: Variant = ratings_tbl.get(cpid, null)
				if not (cr_v is Dictionary) or (cr_v as Dictionary).get("state", "") == GONE:
					top_alive_ok = false
					break
			if top_alive_ok:
				return _top_cached_set.duplicate(false)
		var new_pids: Array[String] = []
		var new_rated := PackedByteArray()
		var new_scores := PackedFloat64Array()
		var new_n: int = 0
		var min_rated: int = 0
		var min_score: float = -1.0e20
		var min_pid: String = ""
		var any_dropped: bool = false
		var seen: Dictionary = {}

		var cand_lists: Array = [_top_buf_pids]
		if not _top_dirty_pids.is_empty():
			cand_lists.append(_top_dirty_pids.keys())
			_top_dirty_pids.clear()

		for clist in cand_lists:
			for raw_cid in clist:
				var rpid: String = raw_cid as String if raw_cid is String else str(raw_cid)
				if rpid == "" or seen.has(rpid):
					continue
				seen[rpid] = true
				var rrec_v: Variant = ratings_tbl.get(rpid, null)
				if not (rrec_v is Dictionary):
					continue
				var rrec: Dictionary = rrec_v as Dictionary
				var st_v: Variant = rrec.get("state", "")
				if st_v == GONE:
					continue
				var prec_v: Variant = people_tbl.get(rpid, null)
				if not (prec_v is Dictionary):
					continue
				var prec: Dictionary = prec_v as Dictionary
				if prec.get("alive") != true or prec.get("is_beast") == true:
					continue
				var r_flag: int = 1 if (st_v == RATED or st_v == STALE) else 0
				var score: float = float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
				if new_n == _TOP_BUF_CAP:
					if r_flag < min_rated:
						any_dropped = true
						continue
					if r_flag == min_rated:
						if score < min_score and not is_equal_approx(score, min_score):
							any_dropped = true
							continue
						if is_equal_approx(score, min_score) and rpid >= min_pid:
							any_dropped = true
							continue
				var ins: int = new_n
				while ins > 0:
					var pr_flag: int = new_rated[ins - 1]
					if r_flag != pr_flag:
						if r_flag > pr_flag:
							ins -= 1
						else:
							break
					else:
						var pr_score: float = new_scores[ins - 1]
						if not is_equal_approx(score, pr_score):
							if score > pr_score:
								ins -= 1
							else:
								break
						elif rpid < new_pids[ins - 1]:
							ins -= 1
						else:
							break
				if new_n < _TOP_BUF_CAP:
					new_pids.insert(ins, rpid)
					new_rated.insert(ins, r_flag)
					new_scores.insert(ins, score)
					new_n += 1
				else:
					any_dropped = true
					for mv in range(new_n - 1, ins, -1):
						new_pids[mv] = new_pids[mv - 1]
						new_rated[mv] = new_rated[mv - 1]
						new_scores[mv] = new_scores[mv - 1]
					new_pids[ins] = rpid
					new_rated[ins] = r_flag
					new_scores[ins] = score
				if new_n == _TOP_BUF_CAP:
					var last_i: int = _TOP_BUF_CAP - 1
					min_rated = new_rated[last_i]
					min_score = new_scores[last_i]
					min_pid = new_pids[last_i]

		var next_has_wm: bool = _top_buf_has_watermark
		var next_wm_rated: int = _top_buf_wm_rated
		var next_wm_score: float = _top_buf_wm_score
		if any_dropped and new_n == _TOP_BUF_CAP:
			var tail_r: int = new_rated[_TOP_BUF_CAP - 1]
			var tail_s: float = new_scores[_TOP_BUF_CAP - 1]
			if not next_has_wm or tail_r > next_wm_rated or (tail_r == next_wm_rated and tail_s > next_wm_score):
				next_has_wm = true
				next_wm_rated = tail_r
				next_wm_score = tail_s

		var wm_ok: bool = false
		if not next_has_wm:
			wm_ok = true
		elif new_n >= cutoff:
			var r_cut: int = new_rated[cutoff - 1]
			var s_cut: float = new_scores[cutoff - 1]
			wm_ok = (r_cut > next_wm_rated) or (r_cut == next_wm_rated and s_cut > next_wm_score + 0.01)

		if wm_ok:
			_top_buf_pids = new_pids
			_top_buf_rated = new_rated
			_top_buf_scores = new_scores
			_top_buf_has_watermark = next_has_wm
			_top_buf_wm_rated = next_wm_rated
			_top_buf_wm_score = next_wm_score
			_top_buf_set.clear()
			for i in new_n:
				_top_buf_set[new_pids[i]] = true
			_top_cached_set.clear()
			var lim_ok: int = mini(new_n, cutoff)
			for i in lim_ok:
				_top_cached_set[new_pids[i]] = true
			return _top_cached_set.duplicate(false)

	return _scan_top_living_pids(ratings_tbl, people_tbl, cutoff, true)


func _scan_top_living_pids(
	ratings_tbl: Dictionary, people_tbl: Dictionary, cutoff: int, store_cache: bool
) -> Dictionary:
	var cap: int = maxi(cutoff, _TOP_BUF_CAP) if store_cache else maxi(1, cutoff)
	var top_pids: Array[String] = []
	var top_rated := PackedByteArray()
	var top_scores := PackedFloat64Array()
	var cur_n: int = 0
	var min_rated: int = 0
	var min_score: float = -1.0e20
	var min_pid: String = ""
	var any_skipped: bool = false

	for raw_rid in ratings_tbl:
		var rrec_v: Variant = ratings_tbl[raw_rid]
		if not (rrec_v is Dictionary):
			continue
		var rrec: Dictionary = rrec_v as Dictionary
		var st_v: Variant = rrec.get("state", "")
		if st_v == GONE:
			continue
		var rpid: String = raw_rid as String if raw_rid is String else str(rrec.get("id", raw_rid))
		var prec_v: Variant = people_tbl.get(rpid, null)
		if not (prec_v is Dictionary):
			continue
		var prec: Dictionary = prec_v as Dictionary
		if prec.get("alive") != true or prec.get("is_beast") == true:
			continue
		var r_flag: int = 1 if (st_v == RATED or st_v == STALE) else 0
		var score: float = float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
		if cur_n == cap:
			if r_flag < min_rated:
				any_skipped = true
				continue
			if r_flag == min_rated:
				if score < min_score and not is_equal_approx(score, min_score):
					any_skipped = true
					continue
				if is_equal_approx(score, min_score) and rpid >= min_pid:
					any_skipped = true
					continue
		var ins: int = cur_n
		while ins > 0:
			var pr_flag: int = top_rated[ins - 1]
			if r_flag != pr_flag:
				if r_flag > pr_flag:
					ins -= 1
				else:
					break
			else:
				var pr_score: float = top_scores[ins - 1]
				if not is_equal_approx(score, pr_score):
					if score > pr_score:
						ins -= 1
					else:
						break
				elif rpid < top_pids[ins - 1]:
					ins -= 1
				else:
					break
		if cur_n < cap:
			top_pids.insert(ins, rpid)
			top_rated.insert(ins, r_flag)
			top_scores.insert(ins, score)
			cur_n += 1
		else:
			any_skipped = true
			for mv in range(cur_n - 1, ins, -1):
				top_pids[mv] = top_pids[mv - 1]
				top_rated[mv] = top_rated[mv - 1]
				top_scores[mv] = top_scores[mv - 1]
			top_pids[ins] = rpid
			top_rated[ins] = r_flag
			top_scores[ins] = score
		if cur_n == cap:
			var last_i: int = cap - 1
			min_rated = top_rated[last_i]
			min_score = top_scores[last_i]
			min_pid = top_pids[last_i]

	var lim: int = mini(cur_n, cutoff)
	if store_cache:
		_top_buf_pids = top_pids
		_top_buf_rated = top_rated
		_top_buf_scores = top_scores
		_top_buf_has_watermark = any_skipped and cur_n == cap
		if _top_buf_has_watermark:
			_top_buf_wm_rated = top_rated[cap - 1]
			_top_buf_wm_score = top_scores[cap - 1]
		else:
			_top_buf_wm_rated = 0
			_top_buf_wm_score = -1.0e20
		_top_buf_table_count = ratings_tbl.size()
		_top_buf_cutoff = cutoff
		_top_buf_ready = true
		_top_buf_full_rebuild = false
		_top_dirty_pids.clear()
		_top_buf_set.clear()
		for i in cur_n:
			_top_buf_set[top_pids[i]] = true
		_top_cached_set.clear()
		for i in lim:
			_top_cached_set[top_pids[i]] = true
		return _top_cached_set.duplicate(false)

	var out: Dictionary = {}
	for i in lim:
		out[top_pids[i]] = true
	return out


## Rule 9: the ranking of realms [param realms]' living rated NPCs plus [param player_id] when given: Rated and Stale
func ranking(realms: Array, player_id: String = "") -> Array:
	var rows: Array = []
	for p: Dictionary in _db.living_raw():
		if not bool(p.get("alive", true)) or bool(p.get("is_beast", false)):
			continue
		if not realms.has(int(p.get("realm_index", 0))):
			continue
		if bool(p.get("is_player", false)) and str(p.id) != player_id:
			continue
		var rec: Dictionary = peek_person(p)
		if str(rec.state) == GONE:
			continue
		var stored: Dictionary = _db.get_record(TABLE, str(p.id))
		var r: float = float(rec.base) + float(rec.offset)
		rows.append(
			{
				"id": str(p.id),
				"rating": r,
				"power": ladder.power_number(r),
				"state": str(rec.state),
				"n": int(stored.get("n", 0)),
				"age": float(p.get("age", 0.0))
			}
		)
	# Rule 9 (user decision 2026-11-24, "Mix by estimate"): one order by rating; a Provisional fighter stands where its
	# estimate puts it, marked, instead of after the Rated and Stale ones.
	rows.sort_custom(
		func(x, y):
			if x.rating != y.rating:
				return x.rating > y.rating
			if x.n != y.n:
				return x.n > y.n
			if x.age != y.age:
				return x.age > y.age
			return id_less(x.id, y.id)
	)
	return rows


## Rule 13's id order: shorter ids first, then by text (so "p9" sorts before "p10").
static func id_less(a: String, b: String) -> bool:
	if a.length() != b.length():
		return a.length() < b.length()
	return a < b


func _panel_fight_bounds(start_k: int, warm: bool, coarse: bool) -> Array:
	var step: int = int(_knobs.warm_step) if warm else int(_knobs.cold_step)
	var fights: int = int(_knobs.coarse_probe_fights) if coarse else int(_knobs.probe_fights)
	var stop: int = int(_knobs.coarse_bracket) if coarse else 1
	var key := "%d:%d:%d:%d" % [start_k, step, stop, fights]
	if not _max_fights.has(key):
		var most := 0
		var least := 1 << 30
		var km: int = ladder.k_max
		var kmin: int = ladder.k_min
		for t in range(kmin - 1, km + 1):
			var count: Array = [0]
			var run := func(k: int) -> bool:
				count[0] += 1
				return k <= t
			PanelSearch.walk(run, km, start_k, step, stop, kmin)
			var c_val: int = int(count[0])
			if c_val > most:
				most = c_val
			if c_val < least:
				least = c_val
		_max_fights[key] = most * fights
		_min_fights[key] = maxi(fights, least * fights)
	return [int(_min_fights[key]), int(_max_fights[key])]


func _panel_min_fights(q: SeasonBatch.PanelJob) -> int:
	return int(_panel_fight_bounds(q.start_k, q.warm, q.coarse)[0])


func _queue_panel(rec: Dictionary, p: RefCounted, coarse: bool, sig: String, season_key: int) -> SeasonBatch.PanelJob:
	var q := SeasonBatch.PanelJob.new()
	var r: int = clampi(int(rec.realm), 0, _max_realm())
	q.id = str(rec.id)
	q.realm = r
	q.profile = p
	q.coarse = coarse
	q.warm = _is_warm(rec, r, coarse)
	q.start_k = ladder.nearest_rung(r, float(rec.base) + float(rec.offset)) if q.warm else 0
	q.sig = sig
	q.panels_before = int(rec.get("panels", 0))
	q.counts = (rec.seeds.counts as Dictionary).duplicate() if int(rec.seeds.season) == season_key else {}
	q.max_fights = int(_panel_fight_bounds(q.start_k, q.warm, coarse)[1])
	return q


func _is_warm(rec: Dictionary, r: int, coarse: bool) -> bool:
	return not coarse and str(rec.state) != PROVISIONAL and int(rec.get("realm", -1)) == r


func _set_base(rec: Dictionary, base: float, r: int, coarse: bool, sig: String) -> void:
	var had_base: bool = str(rec.state) != PROVISIONAL
	rec["base"] = _snap(base)
	if had_base or float(rec.offset) != 0.0:
		rec["offset"] = _snap(float(rec.offset) * float(_knobs.offset_keep))
		rec["n"] = floori(float(rec.n) * float(_knobs.offset_keep))
	rec["state"] = STALE if coarse else RATED
	rec["realm"] = r
	rec["version"] = str(_knobs.get("data_version", ""))
	rec["sig"] = sig
	rec["panels"] = int(rec.get("panels", 0)) + 1
	var rid: String = str(rec.get("id", ""))
	_mark_prev_dirty(rid)
	_mark_top_dirty(rid, str(rec.state), float(rec.base), float(rec.offset), true)
	table_version += 1


func _panel_knobs_copy() -> Dictionary:
	return {
		"warm_step": int(_knobs.get("warm_step", 1)),
		"cold_step": int(_knobs.get("cold_step", 2)),
		"probe_fights": int(_knobs.get("probe_fights", 6)),
		"coarse_probe_fights": int(_knobs.get("coarse_probe_fights", 2)),
		"coarse_bracket": int(_knobs.get("coarse_bracket", 2)),
		"prior_games": float(_knobs.get("prior_games", 1.0)),
	}


func _begin_plan_compile_cache() -> void:
	_plan_native_core = null
	_plan_native_k = null
	_plan_native_lib = null
	_plan_sheet_bg = null
	_plan_sheet_tree = null
	_plan_sheet_fast = false
	if FightBackend.is_native_available():
		var core: Object = FightBackend.get_core()
		if core != null:
			var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _k)
			if nk != null:
				var nlib: RefCounted = NativeFightPack.pack_library_cached(core, nk, _gd)
				if nlib != null:
					_plan_native_core = core
					_plan_native_k = nk
					_plan_native_lib = nlib
	if sheet_fn.is_valid():
		var obj: Object = sheet_fn.get_object()
		if obj is BuildGenerator and sheet_fn.get_method() == &"sheet_of":
			_plan_sheet_bg = obj as BuildGenerator
			_plan_sheet_tree = _plan_sheet_bg.dao_do_tree()
			_plan_sheet_fast = true


func _end_plan_compile_cache() -> void:
	_plan_native_core = null
	_plan_native_k = null
	_plan_native_lib = null
	_plan_sheet_bg = null
	_plan_sheet_tree = null
	_plan_sheet_fast = false


func _combat_sheet(c: Character) -> StatSheet:
	if _plan_sheet_fast and _plan_sheet_bg != null:
		return StatSheet.build_combat(c, _plan_sheet_bg.game_data(), _plan_sheet_bg.world_db(), _plan_sheet_tree)
	if sheet_fn.is_valid():
		var obj: Object = sheet_fn.get_object()
		if obj is BuildGenerator and sheet_fn.get_method() == &"sheet_of":
			var bg: Variant = obj
			return StatSheet.build_combat(c, bg.game_data(), bg.world_db(), bg.dao_do_tree())
		return sheet_fn.call(c)
	return StatSheet.build_combat(c, _gd, _db, null)


func _compile_bf(build: Dictionary, errors: Array = []) -> RefCounted:
	if _plan_native_core != null and _plan_native_k != null and _plan_native_lib != null:
		var np_var: Variant = _plan_native_core.call(&"compile_build_file", _plan_native_k, _plan_native_lib, build)
		if np_var is RefCounted:
			var np: RefCounted = np_var as RefCounted
			var err: String = str(np.call(&"get_error"))
			if err == "":
				return np
			errors.append(err)
			return null
		errors.append("FightCore.compile_build_file returned non-RefCounted handle")
		return null
	if FightBackend.get_core() != null:
		return FightBackend.compile_build_file(_gd, build, errors)
	return FighterCompiler.from_build_file(build, _gd, [], errors)


## Fast compile-cache invalidation key for FighterCompiler inputs intentionally excluded from (or quantized in)
func _compile_ephemeral_key(person: Dictionary) -> String:
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	if _planning and _plan_ephs.has(pid):
		return _plan_ephs[pid]
	var nat_id_v: Variant = person.get("natal_item_id", "")
	var nat_id: String = nat_id_v if nat_id_v is String else str(nat_id_v)
	var nat_eff: int = BuildGenerator.natal_seasons_eff(person, Ties.now(_db)) if (nat_id != "" and _db != null) else 0
	var sid_v: Variant = person.get("sect_id", "")
	var sid: String = sid_v if sid_v is String else str(sid_v)
	var halls: Variant = null
	if sid != "" and _db != null:
		var s_v: Variant = _db.table_view("sects").get(sid, null)
		if s_v is Dictionary:
			halls = (s_v as Dictionary).get("halls", null)
	var seal_ex: int = int(person.get("sealing_exhaustion_seasons", 0))
	var has_edge: bool = bool(person.get("has_edge", false))
	var tp_lv: int = 0
	var sk_v: Variant = person.get("skills", null)
	if sk_v is Dictionary:
		var tp_v: Variant = (sk_v as Dictionary).get("tran_phap", null)
		if tp_v is Dictionary:
			tp_lv = int((tp_v as Dictionary).get("level", 0))
		elif tp_v is int or tp_v is float:
			tp_lv = int(tp_v)
	var raw_nt: Variant = person.get("npc_traits", null)
	var raw_tr: Variant = person.get("tie_rows", null)
	var raw_tb: Variant = person.get("tribulation_buffs", null)
	var raw_qb: Variant = person.get("quest_boons", null)
	var raw_ib: Variant = person.get("interaction_buffs", null)
	var raw_fm: Variant = person.get("formations", null)
	var raw_st: Variant = person.get("side_tree_ranks", null)
	var h_halls: int = _dict_hash_tag(halls)
	var h_nt: int = _eph_val_hash_tag(raw_nt)
	var h_tr: int = _eph_val_hash_tag(raw_tr)
	var h_tb: int = _eph_val_hash_tag(raw_tb)
	var h_qb: int = _eph_val_hash_tag(raw_qb)
	var h_ib: int = _eph_val_hash_tag(raw_ib)
	var h_fm: int = _eph_val_hash_tag(raw_fm)
	var h_st: int = _eph_val_hash_tag(raw_st)
	if pid != "":
		var ce_v: Variant = _eph_cache.get(pid, null)
		if ce_v != null:
			var ce: Array = ce_v as Array
			if (
				nat_eff == int(ce[1])
				and sid == str(ce[2])
				and seal_ex == int(ce[3])
				and has_edge == bool(ce[4])
				and tp_lv == int(ce[5])
				and h_halls == int(ce[6])
				and h_nt == int(ce[7])
				and h_tr == int(ce[8])
				and h_tb == int(ce[9])
				and h_qb == int(ce[10])
				and h_ib == int(ce[11])
				and h_fm == int(ce[12])
				and h_st == int(ce[13])
			):
				var hit_eph: String = str(ce[0])
				if _planning:
					_plan_ephs[pid] = hit_eph
				return hit_eph
	var parts: Array = [nat_eff, sid, seal_ex, has_edge, tp_lv]
	if raw_nt is Dictionary and not (raw_nt as Dictionary).is_empty():
		parts.append(["npc_traits", _norm_dict(raw_nt as Dictionary)])
	elif raw_nt is Array and not (raw_nt as Array).is_empty():
		parts.append(["npc_traits", _norm_array(raw_nt as Array)])
	if raw_tr is Dictionary and not (raw_tr as Dictionary).is_empty():
		parts.append(["tie_rows", _norm_dict(raw_tr as Dictionary)])
	elif raw_tr is Array and not (raw_tr as Array).is_empty():
		parts.append(["tie_rows", _norm_array(raw_tr as Array)])
	if raw_tb is Dictionary and not (raw_tb as Dictionary).is_empty():
		parts.append(["tribulation_buffs", _norm_dict(raw_tb as Dictionary)])
	elif raw_tb is Array and not (raw_tb as Array).is_empty():
		parts.append(["tribulation_buffs", _norm_array(raw_tb as Array)])
	if raw_qb is Dictionary and not (raw_qb as Dictionary).is_empty():
		parts.append(["quest_boons", _norm_dict(raw_qb as Dictionary)])
	elif raw_qb is Array and not (raw_qb as Array).is_empty():
		parts.append(["quest_boons", _norm_array(raw_qb as Array)])
	if raw_ib is Dictionary and not (raw_ib as Dictionary).is_empty():
		parts.append(["interaction_buffs", _norm_dict(raw_ib as Dictionary)])
	elif raw_ib is Array and not (raw_ib as Array).is_empty():
		parts.append(["interaction_buffs", _norm_array(raw_ib as Array)])
	if raw_fm is Dictionary and not (raw_fm as Dictionary).is_empty():
		parts.append(["formations", _norm_dict(raw_fm as Dictionary)])
	elif raw_fm is Array and not (raw_fm as Array).is_empty():
		parts.append(["formations", _norm_array(raw_fm as Array)])
	if raw_st is Dictionary and not (raw_st as Dictionary).is_empty():
		parts.append(["side_tree_ranks", _norm_dict(raw_st as Dictionary)])
	elif raw_st is Array and not (raw_st as Array).is_empty():
		parts.append(["side_tree_ranks", _norm_array(raw_st as Array)])
	if halls is Dictionary and not (halls as Dictionary).is_empty():
		parts.append(["halls", _norm_dict(halls as Dictionary)])
	var eph := str(_stable_hash(JSON.stringify(parts, "", true)))
	if pid != "":
		_eph_cache[pid] = [eph, nat_eff, sid, seal_ex, has_edge, tp_lv, h_halls, h_nt, h_tr, h_tb, h_qb, h_ib, h_fm, h_st]
	if _planning:
		_plan_ephs[pid] = eph
	return eph


## An NPC's compiled fighter ([code]NativeProfile[/code] when native is loaded, else [FighterProfile]), cached while
func _profile(person: Dictionary) -> RefCounted:
	var id_v: Variant = person.get("id", "")
	var id: String = id_v if id_v is String else str(id_v)
	var sig: String = build_sig(person)
	var eph: String = _compile_ephemeral_key(person)
	var hit: Dictionary = _compiled.get(id, _EMPTY_DICT)
	if not hit.is_empty() and str(hit.sig) == sig and str(hit.get("eph", "")) == eph:
		return hit.profile
	var c := Character.from_dict(person)
	var errors: Array = []
	var sh: StatSheet = _combat_sheet(c)
	var build: Dictionary = FighterCompiler.character_build_file(c, _gd, _db, sh, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(_gd, c, sh)
	if not pay.is_empty():
		build["diagram"] = pay  # the worker processes apply it too (FightBackend.compile_build_file)
	var p: RefCounted = _compile_bf(build, errors)
	if p == null:
		log_lines.append("cannot compile %s: %s" % [id, "; ".join(errors.map(func(e): return str(e)))])
		_compiled.erase(id)
		return null
	_compiled[id] = {"sig": sig, "eph": eph, "profile": p, "build": build}
	return p


## The worker pool for batches (ADR-0003 decision 13), from combat_rating_workers.json; null runs on threads.
func worker_pool() -> RatingWorkerPool:
	if not _pool_checked:
		_pool_checked = true
		var w: Dictionary = _gd.file(WORKERS_FILE) if _gd.registry.has_file(WORKERS_FILE) else {}
		var n: int = RatingWorkerPool.worker_count(
			int(w.get("rating_workers", 0)), int(w.get("rating_workers_max", 12))
		)
		if n > 0 and RatingWorkerPool.supported():
			_pool = RatingWorkerPool.new(_gd, n, float(w.get("rating_worker_timeout", 120.0)))
	return _pool


## Gives [param b] the worker pool and the build files of every fighter it fights with.
func _hand_to_workers(b: SeasonBatch, player_build: Dictionary = {}, player_id: String = "") -> void:
	var template: RatingWorkerPool = worker_pool()
	if template == null:
		return
	b.pool = template.for_batch()  # its own pool: two batches can be in flight (rule 13, one season late)
	for p in b.panels:
		if p.id == player_id and not player_build.is_empty():
			b.builds[p.id] = player_build
		elif _compiled.has(p.id):
			b.builds[p.id] = _compiled[p.id].build
	for f in b.pairs:
		b.builds[f.a] = _compiled[f.a].build
		b.builds[f.b] = _compiled[f.b].build


## Prebuilds ladder rungs (once a session): when native [code]NativeLadder[/code] is available, packs only the
func _prebuild(_b: SeasonBatch) -> void:
	if _prebuilt:
		return
	if FightBackend.is_native_available() and ladder.is_ready_for_native():
		var core: Object = FightBackend.get_core()
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _k) if core != null else null
		if nk != null:
			NativeFightPack.pack_library_cached(core, nk, _gd)
			if NativeFightPack.pack_ladder_cached(core, nk, _k, ladder) != null:
				_prebuilt = true
				return
	for r in ladder.anchors.size():
		ladder.prebuild(r)
	_prebuilt = true


func _add_pair(b: SeasonBatch, x: String, y: String, kind: String, met: Dictionary) -> void:
	var f := SeasonBatch.PairFight.new()
	f.a = x if id_less(x, y) else y
	f.b = y if f.a == x else x
	var key: String = f.a + "|" + f.b
	f.index = int(met.get(key, 0))
	met[key] = f.index + 1
	f.kind = kind
	f.seed = _stable_hash(SeasonBatch.PAIR_KEY % [b.game_seed, b.season, f.a, f.b, f.index])
	b.pairs.append(f)


## Rule 7 and its Edge Cases for realm [param r]'s NPCs [param people].
func _matchmake(b: SeasonBatch, people: Array, r: int, met: Dictionary, pair_cap: int = -1) -> void:
	var cap: int = b.budget if pair_cap < 0 else pair_cap
	var rounds: int = int((_knobs.match_fights as Array)[r]) if r < (_knobs.match_fights as Array).size() else 0
	var n: int = people.size()
	if rounds <= 0 or n < 2 or b.pairs.size() >= cap:
		return
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	var keyed: Array = []
	keyed.resize(n)
	for i in n:
		var pd: Dictionary = people[i] as Dictionary
		var id_v: Variant = pd.get("id", "")
		var id: String = id_v if id_v is String else str(id_v)
		var rec_v: Variant = ratings_tbl.get(id, null)
		var rv: float = 0.0
		if rec_v is Dictionary:
			var rec: Dictionary = rec_v as Dictionary
			rv = float(rec.base) + float(rec.offset)
		keyed[i] = [-rv, id.length(), id]
	keyed.sort()
	var order: Array[String] = []
	order.resize(n)
	for i in n:
		order[i] = str((keyed[i] as Array)[2])
	var w: int = int(_knobs.match_window)
	var matched_adj := {}  # id -> {opponent_id: true} for pairs met in this season's matchmaking
	var empty_dict := {}
	for round in rounds:
		var rng := RandomNumberGenerator.new()
		rng.seed = _stable_hash(MATCH_KEY % [b.game_seed, b.season, r, round])
		var used := {}
		for i in n:
			if b.pairs.size() >= cap:
				return
			var me: String = order[i]
			if used.has(me):
				continue
			var me_m: Dictionary = matched_adj.get(me, empty_dict)
			var cands: Array = _candidates_adj(order, i, w, used, me_m)
			if cands.is_empty():
				cands = _candidates_adj(order, i, 2 * w, used, me_m)
			if cands.is_empty():
				continue
			var other: String = cands[rng.randi_range(0, cands.size() - 1)]
			used[me] = true
			used[other] = true
			if not matched_adj.has(me):
				matched_adj[me] = {}
			(matched_adj[me] as Dictionary)[other] = true
			if not matched_adj.has(other):
				matched_adj[other] = {}
			(matched_adj[other] as Dictionary)[me] = true
			_add_pair(b, me, other, "match", met)


static func _candidates_adj(order: Array[String], i: int, w: int, used: Dictionary, me_matched: Dictionary) -> Array:
	var out: Array = []
	var lo: int = maxi(0, i - w)
	var hi: int = mini(order.size(), i + w + 1)
	for j in range(lo, hi):
		if j == i:
			continue
		var o: String = order[j]
		if used.has(o) or me_matched.has(o):
			continue
		out.append(o)
	return out


## Test-only candidate filter retained for `rating_season_batch_test.gd` parity assertions.
func _candidates(order: Array, i: int, w: int, used: Dictionary, matched: Dictionary) -> Array:
	var me: String = order[i]
	var out: Array = []
	for j in range(maxi(0, i - w), mini(order.size(), i + w + 1)):
		var o: String = order[j]
		if j == i or used.has(o):
			continue
		var key: String = (me + "|" + o) if id_less(me, o) else (o + "|" + me)
		if matched.has(key):
			continue
		out.append(o)
	return out


## Rule 8's Kết Đan round robin: at the year's first planning its rated Kết Đan NPCs are listed and their pairs dealt
func _kd_slice(
	b: SeasonBatch, fighters: Array, year: int, season_in_year: int, met: Dictionary, pair_cap: int = -1
) -> void:
	var cap: int = b.budget if pair_cap < 0 else pair_cap
	var st: Dictionary = _db.get_record(TABLE, SEASON_RECORD)
	if st.is_empty() or int(st.get("kd_year", -1)) != year:
		var ids: Array = fighters.filter(func(x): return int(x.realm_index) == KD_REALM).map(func(x): return str(x.id))
		ids.sort_custom(id_less)
		st = {"id": SEASON_RECORD, "kd_year": year, "kd_ids": ids}
		_db.put(TABLE, st)
		_mark_prev_dirty(SEASON_RECORD)
		if _prev_synced:
			_prev_table_count = _db.count(TABLE)
	if b.pairs.size() >= cap:
		return  # the year's deal is recorded above; this season's slice could not play
	var here := {}
	for x in fighters:
		if int(x.realm_index) == KD_REALM:
			here[str(x.id)] = true
	var ids2: Array = st.kd_ids
	var spy: int = int(_gd.cultivation_rules().seasons_per_year)
	var slice: Array = []
	var t := 0
	for i in ids2.size():
		for j in range(i + 1, ids2.size()):
			if t % spy == season_in_year and here.has(ids2[i]) and here.has(ids2[j]):
				slice.append([ids2[i], ids2[j]])
			t += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash(KD_KEY % [b.game_seed, year, season_in_year])
	for pr in RngUtils.shuffled(rng, slice):
		if b.pairs.size() >= cap:
			break
		_add_pair(b, pr[0], pr[1], "kd", met)


func _alive(id: String) -> bool:
	return bool(_db.peek_record("people", id).get("alive", false))


static func _snap(x: float) -> float:
	return snappedf(x, 0.1)
