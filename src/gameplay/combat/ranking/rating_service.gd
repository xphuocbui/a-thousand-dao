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
var _mirror_baseline_cache: Dictionary = {}  # person id -> {_sig, baseline, build_a, prof_a} (auction T-2 mirrors)
var _pool: RatingWorkerPool = null  # worker processes (ADR-0003 decision 13); null: threads
var _pool_checked := false
var _max_fights: Dictionary = {}  # "start_k:step:stop:fights" -> PanelSearch.max_fights
var _min_fights: Dictionary = {}  # "start_k:step:stop:fights" -> exact minimum possible fights
var _prebuilt := false
var _plan_sigs: Dictionary = {}  # person id -> build_sig while a plan runs (nothing changes during one)
var _plan_ephs: Dictionary = {}  # person id -> ephemeral compile key while a plan runs
var _planning := false
const _NON_COMBAT_EPHEMERAL_STATS := {
	"cultivation_pct": true,
	"breakthrough_pct": true,
	"alchemy_success": true,
	"refining_success": true,
	"talisman_success": true,
	"formation_success": true,
}
var _plan_native_core: Object = null
var _plan_native_k: RefCounted = null
var _plan_native_lib: RefCounted = null
var _plan_sheet_bg: BuildGenerator = null
var _plan_sheet_tree: DaoDoTree = null
var _plan_sheet_fast: bool = false
var _cached_tree: DaoDoTree = null
var _plan_now_s: int = 0
var _plan_items_tbl: Dictionary = _EMPTY_DICT
var _plan_sects_tbl: Dictionary = _EMPTY_DICT
var _plan_sect_halls_h: Dictionary = {}
var _plan_item_h: Dictionary = {}
var _plan_scratch_char: Character = null
var _plan_profiles_compiled: int = 0
var _plan_profiles_natal_patched: int = 0
var _plan_profiles_cache_hit: int = 0
var _plan_compile_usec: int = 0
var _plan_refresh_usec: int = 0
var _plan_pairs_usec: int = 0
var _plan_mirror_usec: int = 0
var _plan_eph_usec: int = 0
var _plan_sig_usec: int = 0
var _last_planned_diag: Dictionary = {}
var _last_completed_diag: Dictionary = {}
var _last_stride_completed_diag: Dictionary = {}
var _last_mirror_completed_diag: Dictionary = {}
var _ladder_strict_mono: Dictionary = {}  # realm -> bool (cached monotonicity check for binary-search nearest_rung)
var _prev_synced: bool = false
var _prev_dirty: Dictionary = {}  # rating record id -> true when rating/realm mutated or record created since snapshot_prev
var _prev_table_count: int = -1
var _spy: float = 4.0
var _natal_sig_step: float = 0.5
var _data_version: String = ""
var _combat_hall_kinds: Dictionary = {}
var _n_realms: int = 5
var _top_realms: Array = []
var _hash_core: Object = null
var _db_id: int = 0
var _plan_now_season: int = -1
var _native_sig_fp: Dictionary = {}  # person id -> C++17 scan_rating_refresh_fast fingerprint cache (Cycle 9 #10)
var cache_hits: int = 0
var cache_misses: int = 0
var cache_invalidations: int = 0
var sig_cache_hits: int = 0
var sig_cache_misses: int = 0
var _native_world_id: int = 0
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
	_data_version = str(_knobs.get("data_version", ""))
	_combat_hall_kinds = _build_combat_hall_kinds(_gd)
	_db_id = _db.get_instance_id() if _db != null else 0
	var r_cnt: int = _gd.realms().size()
	_n_realms = maxi(1, r_cnt if r_cnt > 0 else ladder.realm_count())
	_top_realms = top_realms(_gd)
	_hash_core = FightBackend.get_core()
	_native_world_id = get_instance_id()
	_ln10 = log(10.0)
	sheet_fn = RatingNatalPatch.default_sheet_fn(_gd, _db)


## Classifies sect/province hall kinds by their combat-stat dependency so non-combat halls
## (e.g. `alchemy_hall`) never trigger spurious FighterCompiler invalidations:
## `1` = affects any non-formation combat stat; `2` = affects ONLY `formation_power_pct`
## (only read by `Diagrams.panel_payload` / `Formations.add_mods` when a fighter has a diagram or formations).
static func _build_combat_hall_kinds(gd: GameData) -> Dictionary:
	var out: Dictionary = {}
	if gd == null or gd.registry == null or not gd.registry.has_file(ProvinceBuildings.FILE):
		return out
	var kinds_v: Variant = gd.file(ProvinceBuildings.FILE).get("kinds", null)
	if not (kinds_v is Dictionary):
		return out
	for k in kinds_v as Dictionary:
		var kd_v: Variant = (kinds_v as Dictionary)[k]
		if not (kd_v is Dictionary):
			continue
		var kd: Dictionary = kd_v as Dictionary
		var mode: int = 0
		for grp_k in ["member_stats", "seat_stats"]:
			var gv: Variant = kd.get(grp_k, null)
			if gv is Dictionary:
				for st_k in gv as Dictionary:
					var st_s: String = str(st_k)
					if _NON_COMBAT_EPHEMERAL_STATS.has(st_s):
						continue
					if st_s == "formation_power_pct":
						if mode == 0:
							mode = 2
					else:
						mode = 1
						break
			if mode == 1:
				break
		if mode > 0:
			out[str(k)] = mode
	return out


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


## Returns merged diagnostic counters (latest planned batch's plan/compile metrics + latest completed batch's exec/apply metrics
## plus dedicated stride completed metrics so `X+2` mirror batches never obscure stride `exec_ms`).
func last_batch_diag() -> Dictionary:
	return SeasonBatch.merge_service_diag(_last_planned_diag, _last_completed_diag, _last_stride_completed_diag)


## Returns diagnostic counters for the most recently completed (applied) batch.
func last_completed_batch_diag() -> Dictionary:
	return _last_completed_diag.duplicate() if not _last_completed_diag.is_empty() else SeasonBatch.zero_diag()


## Returns diagnostic counters for the most recently completed stride batch (non-empty panels or pairs; never clobbered by mirror-only batches).
func last_stride_completed_diag() -> Dictionary:
	return (
		_last_stride_completed_diag.duplicate()
		if not _last_stride_completed_diag.is_empty()
		else SeasonBatch.zero_diag()
	)


## Returns diagnostic counters for the most recently completed mirror-only batch.
func last_mirror_completed_diag() -> Dictionary:
	return (
		_last_mirror_completed_diag.duplicate()
		if not _last_mirror_completed_diag.is_empty()
		else SeasonBatch.zero_diag()
	)


## Returns diagnostic counters for the most recently planned batch.
func last_planned_batch_diag() -> Dictionary:
	return _last_planned_diag.duplicate() if not _last_planned_diag.is_empty() else SeasonBatch.zero_diag()


## Fast O(log N) binary-search equivalent of [method RatingLadder.nearest_rung].
func nearest_rung(r: int, rating_val: float) -> int:
	return SeasonBatch.nearest_rung(ladder, r, rating_val, _ladder_strict_mono)


func _natal_sig_bucket_fast(person: Dictionary, now_s: int) -> int:
	var eff: int = BuildGenerator.natal_seasons_eff(person, now_s)
	return int(floor(sqrt(float(eff) / _spy) / _natal_sig_step)) if eff > 0 else 0


## Clears all transient compile, signature, ephemeral, native-registry, and incremental tracking caches cleanly
## (e.g., on world switch, session teardown, reset/reload, or unit-test isolation).
func clear_caches() -> void:
	_compiled.clear(); _mirror_baseline_cache.clear(); _sig_cache.clear(); _native_sig_fp.clear()
	_eph_cache.clear(); _plan_sigs.clear(); _plan_ephs.clear(); _ladder_strict_mono.clear()
	_active_ids.clear(); _active_synced = false; _tracked_table_count = -1
	_prev_synced = false; _prev_dirty.clear(); _prev_table_count = -1
	_top_buf_full_rebuild = true; _top_dirty_pids.clear()
	_top_buf_pids.clear(); _top_buf_rated.clear(); _top_buf_scores.clear()
	_top_buf_set.clear(); _top_cached_set.clear(); _provisional_cache.clear()
	_last_planned_diag.clear(); _last_completed_diag.clear()
	_last_stride_completed_diag.clear(); _last_mirror_completed_diag.clear()
	_cached_tree = null; _plan_scratch_char = null
	cache_hits = 0; cache_misses = 0; cache_invalidations = 0
	sig_cache_hits = 0; sig_cache_misses = 0
	_db_id = _db.get_instance_id() if _db != null else 0
	SeasonBatch.clear_native_registry(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _native_world_id != 0:
		SeasonBatch.clear_native_registry_world_id(_native_world_id)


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
			if _prev_synced:
				_prev_table_count = cur_cnt
	return rec


## Explicitly invalidates all cached compile and signature state for person [param pid].
func invalidate_person(pid: String) -> void:
	if pid == "":
		return
	_compiled.erase(pid)
	_sig_cache.erase(pid)
	_native_sig_fp.erase(pid)
	_eph_cache.erase(pid)
	_plan_sigs.erase(pid)


## Public dirty-invalidated profile compile entry point (persists warmly across stride batches
## while invalidating immediately whenever `build_sig` or ephemeral combat inputs change).
func compile_profile_cached(person: Dictionary) -> RefCounted:
	return _profile(person)


## Returns diagnostic cache counters and resident cache sizes (read-only).
func cache_stats() -> Dictionary:
	return {
		"compiled_size": _compiled.size(),
		"sig_cache_size": _sig_cache.size(),
		"eph_cache_size": _eph_cache.size(),
		"cache_hits": cache_hits,
		"cache_misses": cache_misses,
		"cache_invalidations": cache_invalidations,
		"sig_cache_hits": sig_cache_hits,
		"sig_cache_misses": sig_cache_misses,
	}


func _check_db_identity() -> void:
	var cur_id: int = _db.get_instance_id() if _db != null else 0
	if cur_id != _db_id:
		clear_caches()


func _now_season() -> int:
	if _planning and _plan_now_season >= 0:
		return _plan_now_season
	return Ties.now(_db) if _db != null else 0


## After a load: re-snaps every stored base and offset to 0.1. Godot's JSON parse does not give back every double
func normalise_loaded() -> void:
	for rec in _db.table_view(TABLE).values():
		if rec is Dictionary and (rec as Dictionary).has("base"):
			var rd: Dictionary = rec as Dictionary
			rd["base"] = _snap(float(rd.base))
			rd["offset"] = _snap(float(rd.offset))
			if rd.has("prev"):
				rd["prev"] = _snap(float(rd.prev))
			rd["n"] = int(rd.get("n", 0))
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
const _SC_TECH_RAW_H := 30
const _SC_TP_RAW_H := 31
const _SC_NON_NATAL_SIG := 32
const _SC_LEN := 33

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
	return RatingNatalPatch.try_cached_build_sig(self, person, pid)


## Full uncached build signature computation (reference path for [method build_sig] and parity tests).
func build_sig_uncached(person: Dictionary) -> String:
	return _compute_build_sig(person, false)


## A person record's build signature (rule 5): a hash of what a build change changes — realm, stage, level, talents.
## Uses an in-memory structural fingerprint cache to avoid JSON.stringify + _norm_dict on unchanged NPCs.
func build_sig(person: Dictionary) -> String:
	if not _planning:
		_check_db_identity()
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	if _planning and _plan_sigs.has(pid):
		return _plan_sigs[pid]
	if pid != "":
		var cached: String = _try_cached_build_sig(person, pid)
		if cached != "":
			sig_cache_hits += 1
			if _planning:
				_plan_sigs[pid] = cached
			return cached
	sig_cache_misses += 1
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
		var items_tbl: Dictionary = _plan_items_tbl if _planning else (_db.table_view("items") if _db != null else _EMPTY_DICT)
		if store_cache and eq_n > 0:
			RatingNatalPatch.cache_eq_item_hashes(self, eq_arr, items_tbl, eq_ids_cache, eq_hashes_cache, eq_sizes_cache)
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
	var raw_aux: Variant = person.get("aux_tech", null)
	var raw_slots: Variant = person.get("equip_slots", null)
	var raw_tree: Variant = person.get("tree_nodes", null)
	var raw_caps: Variant = person.get("capabilities", null)
	var raw_perks: Variant = person.get("perks", null)
	var norm_lc: Variant = _norm_dict(raw_lc as Dictionary) if raw_lc is Dictionary else {}
	var norm_aux: Variant = _norm_array(raw_aux as Array) if raw_aux is Array else []
	var norm_slots: Variant = _norm_dict(raw_slots as Dictionary) if raw_slots is Dictionary else {}
	var norm_tree: Variant = _norm_array(raw_tree as Array) if raw_tree is Array else []
	var norm_caps: Variant = _norm_array(raw_caps as Array) if raw_caps is Array else []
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
	var nat_part_idx: int = -1
	if nat_id != "":
		nat_paused = bool(person.get("natal_paused", false))
		var now_s_c: int = _plan_now_s if _planning else (Ties.now(_db) if _db != null else 0)
		nat_bucket = _natal_sig_bucket_fast(person, now_s_c)
		nat_part_idx = parts.size()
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
	var json_s: String = JSON.stringify(parts, "", true)
	var sig := str(_stable_hash(json_s))
	var non_natal_sig: String = (
		RatingNatalPatch.non_natal_sig_from_json(json_s, nat_bucket, nat_paused, parts, nat_part_idx, Callable(self, &"_stable_hash"))
		if (store_cache and pid != "" and nat_part_idx >= 0)
		else sig
	)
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
		entry[_SC_AUX_H] = RatingNatalPatch.aux_hash_tag(raw_aux)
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
		entry[_SC_TECH_RAW_H] = 0
		entry[_SC_TP_RAW_H] = (raw_talents as Dictionary).hash() if raw_talents is Dictionary else _HASH_EMPTY
		entry[_SC_NON_NATAL_SIG] = non_natal_sig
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
	var copied := false
	var idx := 0
	for k in d:
		var val: Variant = d[k]
		var t: int = typeof(val)
		var nk_same: bool = typeof(k) == TYPE_STRING
		var nv: Variant = val
		var v_same := true
		if t == TYPE_FLOAT:
			var vf: float = val
			if is_finite(vf) and vf == floorf(vf) and absf(vf) < 1e15:
				nv = int(vf)
				v_same = false
		elif t == TYPE_ARRAY:
			var na: Array = _norm_array(val as Array)
			if not is_same(na, val):
				nv = na
				v_same = false
		elif t == TYPE_DICTIONARY:
			var nd: Dictionary = _norm_dict(val as Dictionary)
			if not is_same(nd, val):
				nv = nd
				v_same = false
		if not copied:
			if nk_same and v_same:
				idx += 1
				continue
			copied = true
			var j := 0
			for pk in d:
				if j >= idx:
					break
				out[pk] = d[pk]
				j += 1
		out[k if nk_same else str(k)] = nv
		idx += 1
	return out if copied else d


## Brings every person's rating record up to date with the World DB (States and Transitions): a new fighter becomes
func refresh(season_key: int = -1, plan_collect: Dictionary = _EMPTY_DICT) -> void:
	_check_db_identity()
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
	var prev_active_n: int = _active_ids.size()
	var prev_comp_n: int = _compiled.size()
	var matched_active: int = 0
	var matched_comp: int = 0
	var collecting: bool = not plan_collect.is_empty()
	var scan_mode: int = RatingNatalPatch.run_native_refresh_scan(
		self, liv, ratings_tbl, max_r, season_key, collecting, plan_collect
	)
	var used_native_scan: bool = scan_mode > 0
	if not used_native_scan:
		var c_region: String = str(plan_collect.get("region", "")) if collecting else ""
		var c_places: Dictionary = plan_collect.get("places_tbl", _EMPTY_DICT) as Dictionary if collecting else _EMPTY_DICT
		var c_nr: int = int(plan_collect.get("nr", _n_realms)) if collecting else _n_realms
		var c_wh: Array = plan_collect.get("waiting_hi", _EMPTY_ARR) as Array if collecting else _EMPTY_ARR
		var c_wl: Array = plan_collect.get("waiting_lo", _EMPTY_ARR) as Array if collecting else _EMPTY_ARR
		var c_by_realm: Array = plan_collect.get("by_realm", _EMPTY_ARR) as Array if collecting else _EMPTY_ARR
		var c_by_id: Dictionary = plan_collect.get("by_id", _EMPTY_DICT) as Dictionary if collecting else _EMPTY_DICT
		var c_top: Array = plan_collect.get("top", _EMPTY_ARR) as Array if collecting else _EMPTY_ARR
		var c_kd: Array = plan_collect.get("kd_fighters", _EMPTY_ARR) as Array if collecting else _EMPTY_ARR
		var c_waiting: int = 0
		for p: Dictionary in liv:
			if season_key >= 0 and int(p.get("joined_season", -1)) == season_key:
				continue  # created by an event after this season's plan: it joins the next one (AC-PR-48)
			var id_v: Variant = p.get("id", "")
			var id: String = id_v if id_v is String else str(id_v)
			if _active_ids.has(id):
				matched_active += 1
			if prev_comp_n > 0 and _compiled.has(id):
				matched_comp += 1
			var alive_p: bool = p.get("alive", true) == true
			var cur_rec: Dictionary = _EMPTY_DICT
			var handled_fast: bool = false
			if alive_p:
				var rec_v: Variant = ratings_tbl.get(id, null)
				if rec_v is Dictionary:
					var rec: Dictionary = rec_v as Dictionary
					var st_v: Variant = rec.get("state", "")
					if st_v == GONE:
						_active_ids.erase(id)
						cur_rec = rec
						handled_fast = true
					else:
						var realm: int = clampi(int(p.get("realm_index", 0)), 0, max_r)
						if int(rec.get("realm", -1)) == realm:
							cur_rec = rec
							handled_fast = true
							if st_v == PROVISIONAL:
								var stage: int = int(p.get("stage", 0))
								var next_base: float = _provisional_base(realm, stage)
								if float(rec.get("base", 0.0)) != next_base:
									rec["base"] = next_base
									_mark_prev_dirty(id)
									_mark_top_dirty(id, PROVISIONAL, next_base, float(rec.get("offset", 0.0)), true)
									table_version += 1
							elif st_v == RATED:
								if rec.get("version", "") != data_ver or rec.get("sig", "") != build_sig(p):
									rec["state"] = STALE
									_mark_top_dirty(id, STALE, float(rec.get("base", 0.0)), float(rec.get("offset", 0.0)), true)
									table_version += 1
			if not handled_fast:
				cur_rec = _refresh_person_fast(p, ratings_tbl, max_r)
				if cur_rec.is_empty() or str(cur_rec.get("state", "")) == GONE:
					_active_ids.erase(id)
			if collecting and alive_p and not bool(p.get("is_player", false)):
				var ri: int = int(p.get("realm_index", 0))
				var st_c: Variant = cur_rec.get("state", "")
				if st_c == STALE or st_c == PROVISIONAL:
					var r_bkt: int = clampi(ri, 0, c_nr - 1)
					var in_reg: bool = false
					if c_region != "":
						var pl_v: Variant = c_places.get(str(p.get("location_id", "")), null)
						in_reg = pl_v is Dictionary and str((pl_v as Dictionary).get("region_id", "")) == c_region
					if in_reg:
						(c_wh[r_bkt] as Array).append(p)
					else:
						(c_wl[r_bkt] as Array).append(p)
					c_waiting += 1
				if not bool(p.get("is_beast", false)):
					c_by_id[id] = p
					if ri >= 0 and ri < c_nr:
						(c_by_realm[ri] as Array).append(p)
					if _top_realms.has(ri):
						c_top.append(id)
					if ri == KD_REALM:
						c_kd.append(p)
		if collecting:
			plan_collect["waiting_total"] = c_waiting
	var swept_native: bool = scan_mode == 2
	var need_active_sweep: bool = not swept_native and (used_native_scan or matched_active < prev_active_n)
	var need_comp_sweep: bool = not swept_native and prev_comp_n > 0 and (used_native_scan or matched_comp < prev_comp_n or prev_comp_n > liv.size() + 512)
	var need_mirror_sweep: bool = not swept_native and not _mirror_baseline_cache.is_empty() and (used_native_scan or matched_active < prev_active_n or _mirror_baseline_cache.size() > liv.size())
	var need_cache_trim: bool = _sig_cache.size() > liv.size() + 512 or _native_sig_fp.size() > liv.size() + 512 or _eph_cache.size() > liv.size() + 512
	if need_active_sweep or need_comp_sweep or need_cache_trim or need_mirror_sweep:
		var liv_dict: Dictionary = _db.living_table_view()
		if need_active_sweep:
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
				_native_sig_fp.erase(aid_v)
		if need_comp_sweep and not _compiled.is_empty():
			var dead_comp: Array = []
			var orphan_comp: Array = []
			for cid_v in _compiled:
				if not liv_dict.has(cid_v):
					var p_c: Dictionary = _db.peek_record("people", cid_v if cid_v is String else str(cid_v))
					if p_c.is_empty():
						orphan_comp.append(cid_v)
					elif (
						not (season_key >= 0 and int(p_c.get("joined_season", -1)) == season_key)
						and not bool(p_c.get("alive", true))
					):
						dead_comp.append(cid_v)
			for cid_v in dead_comp:
				refresh_person(_db.peek_record("people", cid_v if cid_v is String else str(cid_v)))
			for cid_v in orphan_comp:
				_compiled.erase(cid_v)
		if need_mirror_sweep:
			var dead_mir: Array = []
			for mid_v in _mirror_baseline_cache:
				if not liv_dict.has(mid_v):
					dead_mir.append(mid_v)
			for mid_v in dead_mir:
				_mirror_baseline_cache.erase(mid_v)
		if _sig_cache.size() > liv_dict.size() + 512:
			var stale_sigs: Array = []
			for sid_v in _sig_cache:
				if not liv_dict.has(sid_v):
					stale_sigs.append(sid_v)
			for sid_v in stale_sigs:
				_sig_cache.erase(sid_v)
				_eph_cache.erase(sid_v)
		if _eph_cache.size() > liv_dict.size() + 512:
			var stale_eph: Array = []
			for eid_v in _eph_cache:
				if not liv_dict.has(eid_v):
					stale_eph.append(eid_v)
			for eid_v in stale_eph:
				_eph_cache.erase(eid_v)
		if _native_sig_fp.size() > liv_dict.size() + 512:
			var stale_nfp: Array = []
			for nid_v in _native_sig_fp:
				if not liv_dict.has(nid_v):
					stale_nfp.append(nid_v)
			for nid_v in stale_nfp:
				_native_sig_fp.erase(nid_v)
	_tracked_table_count = ratings_tbl.size()


## [method refresh] for one person record; returns its rating record (empty for a dead person never rated).
func refresh_person(p: Dictionary) -> Dictionary:
	return _refresh_person_fast(p, _db.table_view(TABLE), _max_realm())


func _refresh_person_fast(p: Dictionary, ratings_tbl: Dictionary, max_r_i: int) -> Dictionary:
	var id_v: Variant = p.get("id", "")
	var id: String = id_v if id_v is String else str(id_v)
	if not bool(p.get("alive", true)):
		var gone_v: Variant = ratings_tbl.get(id, null)
		var gone: Dictionary = gone_v as Dictionary if gone_v is Dictionary else {}
		if not gone.is_empty():
			if gone.get("state") != GONE:
				gone["state"] = GONE
				_mark_top_dirty(id, GONE, 0.0, 0.0, true)
				table_version += 1
		_compiled.erase(id)
		_sig_cache.erase(id)
		_native_sig_fp.erase(id)
		_eph_cache.erase(id)
		return gone
	var realm: int = clampi(int(p.get("realm_index", 0)), 0, max_r_i)
	var stage: int = int(p.get("stage", 0))
	var rec_v: Variant = ratings_tbl.get(id, null)
	var rec: Dictionary = rec_v as Dictionary if rec_v is Dictionary else _ensure(id, realm, stage)
	var state: String = str(rec.state)
	if state == GONE:
		return rec
	if int(rec.get("realm", -1)) != realm:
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
	elif state == RATED:
		var ver_v: Variant = rec.get("version", "")
		var sig_v: Variant = rec.get("sig", "")
		if (
			(ver_v as String if ver_v is String else str(ver_v)) != _data_version
			or (sig_v as String if sig_v is String else str(sig_v)) != build_sig(p)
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
	var bf: Dictionary = FighterCompiler.character_build_file(
		c, _gd, _db, sheet, [], {"for_ranking": true}, _resolved_tree()
	)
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
	var start_k: int = nearest_rung(r, float(rec.base) + float(rec.offset)) if warm else 0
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


func _reset_plan_diag() -> void:
	_plan_profiles_compiled = 0
	_plan_profiles_natal_patched = 0
	_plan_profiles_cache_hit = 0
	_plan_compile_usec = 0
	_plan_refresh_usec = 0
	_plan_pairs_usec = 0
	_plan_mirror_usec = 0
	_plan_eph_usec = 0
	_plan_sig_usec = 0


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
	observer_thread_cap: bool = false,
	skip_mirrors: bool = false,
	defer_compile: bool = false
) -> SeasonBatch:
	_check_db_identity()
	var t0_usec: int = Time.get_ticks_usec()
	_planning = true
	_plan_now_season = Ties.now(_db) if _db != null else 0
	_plan_sigs = {}
	_plan_ephs = {}
	_reset_plan_diag()
	_begin_plan_compile_cache()
	var b: SeasonBatch = _plan(
		game_seed, season_key, year, season_in_year, player, player_sheet, budget, observer_thread_cap, skip_mirrors, defer_compile
	)
	_end_plan_compile_cache()
	_planning = false
	_plan_now_season = -1
	_plan_sigs = {}
	_plan_ephs = {}
	_record_plan_diag(b, t0_usec)
	return b


func _mirror_sig(person: Dictionary) -> String:
	return build_sig(person) + "|" + _compile_ephemeral_key(person)


## Plans a lightweight `T-2` auction mirror-only batch (power-rankings.md Formula J; ADR-0017 Decision 3.3).
## Strictly skips [method refresh] and [method _kd_slice], sets [member SeasonBatch.budget] to `0` with empty
## `panels`/`pairs`, populates only `_MarketAuctions.plan_batch_mirrors()`, sets [member SeasonBatch.batch_threads]
## to `maxi(1, OS.get_processor_count() - 2)` (further clamped at runtime in interactive GUI background mode to
## `mini(4, maxi(1, cpus / 2))`), and returns `null` when no `T-2` auction mirrors were planned.
func plan_mirror_only_batch(game_seed: int, season_key: int, defer_compile: bool = false) -> SeasonBatch:
	_check_db_identity()
	var t0_usec: int = Time.get_ticks_usec()
	_reset_plan_diag()
	_planning = true
	_plan_now_season = Ties.now(_db) if _db != null else 0
	_plan_sigs = {}
	_plan_ephs = {}
	_begin_plan_compile_cache()
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = season_key
	b.budget = 0
	b.panel_budget = 0
	b.batch_threads = maxi(1, OS.get_processor_count() - 2)
	b._panel_knobs = _panel_knobs_copy()
	_prebuild(b)
	var bg_plan: RatingBgCompile.Plan = RatingBgCompile.try_new_plan(self, season_key, defer_compile)
	var t_mc0: int = Time.get_ticks_usec()
	if bg_plan != null:
		RatingBgCompile.plan_mirrors_deferred(_gd, _db, self, bg_plan, b); RatingBgCompile.freeze_handles(bg_plan, self); b.bg_compile = bg_plan
	else:
		_MarketAuctions.plan_batch_mirrors(_gd, _db, b, sheet_fn, _mirror_baseline_cache, Callable(self, &"_mirror_sig"))
	var dt_mc: int = Time.get_ticks_usec() - t_mc0
	_plan_mirror_usec += dt_mc
	if not b.mirrors.is_empty() and bg_plan == null:
		_plan_compile_usec += dt_mc
		_plan_profiles_compiled += b.profiles.size()
	_end_plan_compile_cache()
	_planning = false
	_plan_now_season = -1
	_plan_sigs = {}
	_plan_ephs = {}
	if b.mirrors.is_empty():
		return null
	_hand_to_workers(b)
	_record_plan_diag(b, t0_usec)
	return b


func _record_plan_diag(b: SeasonBatch, t0_usec: int) -> void:
	_last_planned_diag = SeasonBatch.record_plan_diag(
		b, _plan_profiles_compiled, _plan_profiles_cache_hit, _plan_compile_usec, t0_usec,
		_plan_profiles_natal_patched, _plan_refresh_usec, _plan_pairs_usec,
		_plan_mirror_usec, _plan_eph_usec, _plan_sig_usec
	)


func _max_playable_pairs(b: SeasonBatch) -> int:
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
	return maxi(0, b.budget - guaranteed_min_panel_fights)


func _plan(
	game_seed: int,
	season_key: int,
	year: int,
	season_in_year: int,
	player: Character,
	player_sheet: StatSheet,
	budget: int,
	observer_thread_cap: bool = false,
	skip_mirrors: bool = false,
	defer_compile: bool = false
) -> SeasonBatch:
	var nr: int = _n_realms
	var region: String = ""
	if player != null:
		region = str(_db.get_record("places", player.location_id).get("region_id", ""))
	var waiting_hi: Array = []  # player's region, by realm 0..nr-1
	var waiting_lo: Array = []  # other regions (or when region == ""), by realm 0..nr-1
	var by_realm: Array = []
	for _ri in nr:
		waiting_hi.append([])
		waiting_lo.append([])
		by_realm.append([])
	var by_id: Dictionary = {}
	var top: Array = []
	var kd_fighters: Array = []
	var places_tbl: Dictionary = _db.table_view("places") if region != "" else _EMPTY_DICT
	var collect_ctx := {
		"region": region,
		"places_tbl": places_tbl,
		"nr": nr,
		"waiting_hi": waiting_hi,
		"waiting_lo": waiting_lo,
		"by_realm": by_realm,
		"by_id": by_id,
		"top": top,
		"kd_fighters": kd_fighters,
		"waiting_total": 0,
	}
	var t_ref0: int = Time.get_ticks_usec()
	refresh(season_key, collect_ctx)
	_plan_refresh_usec = Time.get_ticks_usec() - t_ref0
	waiting_hi = collect_ctx["waiting_hi"]; waiting_lo = collect_ctx["waiting_lo"]; by_realm = collect_ctx["by_realm"]
	by_id = collect_ctx["by_id"]; top = collect_ctx["top"]; kd_fighters = collect_ctx["kd_fighters"]
	var waiting_total: int = int(collect_ctx["waiting_total"])
	var ratings_tbl: Dictionary = _db.table_view(TABLE)
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = season_key
	b.budget = int(_knobs.season_fight_budget) if budget < 0 else budget
	b._panel_knobs = _panel_knobs_copy()
	var is_observer: bool = observer_thread_cap or player == null
	var bg_plan: RatingBgCompile.Plan = RatingBgCompile.try_new_plan(self, season_key, defer_compile) if is_observer else null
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
	var player_build: Dictionary = {}
	# the player's panel first
	var min_panel_fights_sum := 0
	if player != null:
		var prec: Dictionary = ensure(player)
		if str(prec.state) == STALE or str(prec.state) == PROVISIONAL:
			var t_pc0: int = Time.get_ticks_usec()
			player_build = FighterCompiler.character_build_file(
				player, _gd, _db, player_sheet, [], {"for_ranking": true}, _resolved_tree()
			)
			var player_pay: Dictionary = Diagrams.panel_payload(_gd, player, player_sheet)
			if not player_pay.is_empty():
				player_build["diagram"] = player_pay
			var pp: RefCounted = _compile_bf(player_build)
			_plan_compile_usec += Time.get_ticks_usec() - t_pc0
			_plan_profiles_compiled += 1
			if pp != null:
				var pq: SeasonBatch.PanelJob = _queue_panel(
					prec, pp, false, build_sig(_db.peek_record("people", player.id)), season_key
				)
				b.panels.append(pq)
				min_panel_fights_sum += _panel_min_fights(pq)
	b.waiting = b.panels.size() + waiting_total
	if is_observer:
		# Observer Mode (ADR-0017 / AC-OG-25): select high-realm pairs first so Kết Đan / Top-50 contenders are
		# never starved by Luyện Khí. Since `unused_pair_room > b.panel_budget` iff `total_pairs < b.budget - b.panel_budget`,
		# once `rr + realms (nr-1..1)` already meet `pair_floor`, `b.panel_budget` is guaranteed unchanged — we can plan
		# panels first, compute the exact all-wave `max_playable_pairs`, and skip sorting/matching unplayable Luyện Khí pairs!
		var t_pr0: int = Time.get_ticks_usec()
		var met_obs := {}
		var pair_floor: int = maxi(0, b.budget - b.panel_budget)
		top.sort_custom(id_less)
		for i in top.size():
			for j in range(i + 1, top.size()):
				if b.pairs.size() < b.budget:
					_add_pair(b, top[i], top[j], "rr", met_obs, true)
		for r in range(nr - 1, 0, -1):
			if b.pairs.size() < b.budget:
				_matchmake(b, by_realm[r] as Array, r, met_obs, -1, true)
		var high_pairs_enough: bool = b.pairs.size() >= pair_floor
		if not high_pairs_enough:
			if nr > 0 and b.pairs.size() < b.budget:
				_matchmake(b, by_realm[0] as Array, 0, met_obs, -1, true)
			_kd_slice(b, kd_fighters, year, season_in_year, met_obs, -1, true)
			var unused_pair_room: int = maxi(0, b.budget - b.pairs.size())
			b.panel_budget = mini(b.budget, maxi(b.panel_budget, unused_pair_room))
		_plan_pairs_usec += Time.get_ticks_usec() - t_pr0
		_plan_observer_panels(b, waiting_hi, waiting_lo, nr, season_key, min_panel_fights_sum, obs_ratings, bg_plan)
		# Trim unplayable pair tail using the exact all-wave guaranteed panel fight floor so we never compile
		# profiles for pairs that SeasonBatch.run() cannot mathematically reach.
		var t_pr1: int = Time.get_ticks_usec()
		var max_playable_pairs: int = _max_playable_pairs(b)
		if high_pairs_enough:
			if b.pairs.size() > max_playable_pairs:
				b.pairs.resize(max_playable_pairs)
			if nr > 0 and b.pairs.size() < max_playable_pairs:
				_matchmake(b, by_realm[0] as Array, 0, met_obs, max_playable_pairs, true)
			_kd_slice(b, kd_fighters, year, season_in_year, met_obs, max_playable_pairs, true)
		elif b.pairs.size() > max_playable_pairs:
			b.pairs.resize(max_playable_pairs)
		_plan_pairs_usec += Time.get_ticks_usec() - t_pr1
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
					var xstart_k: int = nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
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
		# Cap pair generation to exact all-wave `max_playable_pairs` so we never compile profiles for pairs that
		# SeasonBatch.run() would truncate past `budget - panel_fights`.
		var t_pr2: int = Time.get_ticks_usec()
		var max_playable_mortal: int = _max_playable_pairs(b)
		var met := {}
		top.sort_custom(id_less)
		for i in top.size():
			for j in range(i + 1, top.size()):
				if b.pairs.size() < max_playable_mortal:
					_add_pair(b, top[i], top[j], "rr", met, true)
		for r in nr:
			if b.pairs.size() < max_playable_mortal:
				_matchmake(b, by_realm[r] as Array, r, met, max_playable_mortal, true)
		_kd_slice(b, kd_fighters, year, season_in_year, met, max_playable_mortal, true)
		_plan_pairs_usec += Time.get_ticks_usec() - t_pr2
	var panel_profs: Dictionary = {}
	var pid_player: String = player.id if player != null else ""
	for pj in b.panels:
		if pj.profile != null and pj.id != "" and pj.id != pid_player:
			panel_profs[pj.id] = pj.profile
	var failed_compile: Dictionary = {}
	var b_profs: Dictionary = b.profiles
	var drop_count := 0
	if bg_plan != null:
		RatingBgCompile.queue_pairs_deferred(self, bg_plan, b, by_id, panel_profs)
	else:
		for f in b.pairs:
			var fa: String = f.a
			if not b_profs.has(fa) and not failed_compile.has(fa):
				var pa: RefCounted = panel_profs.get(fa, null) as RefCounted
				if pa == null: pa = _profile(by_id[fa])
				if pa != null: b_profs[fa] = pa
				else: failed_compile[fa] = true
			var fb: String = f.b
			if not b_profs.has(fb) and not failed_compile.has(fb):
				var pb: RefCounted = panel_profs.get(fb, null) as RefCounted
				if pb == null: pb = _profile(by_id[fb])
				if pb != null: b_profs[fb] = pb
				else: failed_compile[fb] = true
			if failed_compile.has(fa) or failed_compile.has(fb): drop_count += 1
	if drop_count > 0:
		var kept: Array[SeasonBatch.PairFight] = []
		kept.resize(b.pairs.size() - drop_count)
		var wi := 0
		for f in b.pairs:
			if not failed_compile.has(f.a) and not failed_compile.has(f.b):
				kept[wi] = f
				wi += 1
		b.pairs = kept
	var t_ps0: int = Time.get_ticks_usec()
	RatingNatalPatch.fill_pair_seeds(_hash_core, b)
	_plan_pairs_usec += Time.get_ticks_usec() - t_ps0
	# T-2 Market Auction `"m"` mirror wave (market.md Rule 11 & AC-MK-13a): populates BOTH clone A & B in
	# b.builds AND b.profiles unconditionally (surviving pool == null thread fallback & budget == 0).
	if not skip_mirrors:
		var t_mr0: int = Time.get_ticks_usec()
		if bg_plan != null: RatingBgCompile.plan_mirrors_deferred(_gd, _db, self, bg_plan, b)
		else: _MarketAuctions.plan_batch_mirrors(_gd, _db, b, sheet_fn, _mirror_baseline_cache, Callable(self, &"_mirror_sig"))
		_plan_mirror_usec += Time.get_ticks_usec() - t_mr0
	if bg_plan != null: RatingBgCompile.freeze_handles(bg_plan, self); b.bg_compile = bg_plan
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
	b: SeasonBatch, waiting_hi: Array, waiting_lo: Array, nr: int, season_key: int, min_panel_fights_sum: int, obs_ratings: Dictionary, bg_plan: RatingBgCompile.Plan = null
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
						nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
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
		_queue_observer_full_range(b, waiting_hi, waiting_lo, ratings_tbl, nr, nr - 1, 0, season_key, cur_min, bg_plan)
		return
	# Pass 1: high-realm (>= coarse_below) full panels — Provisional breakthroughs first, then Stale.
	cur_min = _queue_observer_full_range(b, waiting_hi, waiting_lo, ratings_tbl, nr, nr - 1, coarse_below, season_key, cur_min, bg_plan)
	# Pass 2: ALL low-realm (< coarse_below) Provisional fighters — coarse panels (12-28 fights) first.
	var queued_low: Dictionary = {}
	cur_min = _queue_observer_low_pass(b, waiting_hi, waiting_lo, ratings_tbl, nr, coarse_below, season_key, cur_min, PROVISIONAL, true, queued_low, _EMPTY_DICT, bg_plan)
	# Pass 3: low-realm (< coarse_below) Stale active Emergent Arc participants — full panels ahead of non-arc Stale.
	var arc_pids: Dictionary = _active_arc_pids()
	if not arc_pids.is_empty():
		cur_min = _queue_observer_low_pass(b, waiting_hi, waiting_lo, ratings_tbl, nr, coarse_below, season_key, cur_min, STALE, false, queued_low, arc_pids, bg_plan)
	# Pass 4: remaining low-realm (< coarse_below) Stale fighters — full panels with remaining budget.
	_queue_observer_low_pass(b, waiting_hi, waiting_lo, ratings_tbl, nr, coarse_below, season_key, cur_min, STALE, false, queued_low, _EMPTY_DICT, bg_plan)


func _queue_observer_full_range(
	b: SeasonBatch, waiting_hi: Array, waiting_lo: Array, ratings_tbl: Dictionary, nr: int, r_hi: int, r_lo: int, season_key: int, cur_min: int, bg_plan: RatingBgCompile.Plan = null
) -> int:
	for r_bkt in range(r_hi, r_lo - 1, -1):
		for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
			var bucket: Array = bucket_v as Array
			if bucket.is_empty():
				continue
			var provs: Array = []
			var stales: Array = []
			for x in bucket:
				var xrec0: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
				if str(xrec0.get("state", "")) == PROVISIONAL:
					provs.append(x)
				else:
					stales.append(x)
			_sort_people_by_id(provs)
			_sort_people_by_id(stales)
			for sub_list in [provs, stales]:
				for x in sub_list as Array:
					var xrec: Dictionary = ratings_tbl.get(str(x.id), {}) as Dictionary
					var xr: int = clampi(int(xrec.realm), 0, nr - 1)
					var xwarm: bool = _is_warm(xrec, xr, false)
					var xstart_k: int = nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
					var xbounds: Array = _panel_fight_bounds(xstart_k, xwarm, false)
					if cur_min + int(xbounds[1]) > b.panel_budget:
						return cur_min
					if _append_observer_panel(b, x, xrec, false, season_key, bg_plan):
						cur_min += int(xbounds[0])
	return cur_min


func _queue_observer_low_pass(
	b: SeasonBatch, waiting_hi: Array, waiting_lo: Array, ratings_tbl: Dictionary, nr: int, coarse_below: int, season_key: int, cur_min: int, want_state: String, coarse: bool, queued_low: Dictionary, filter_pids: Dictionary, bg_plan: RatingBgCompile.Plan = null
) -> int:
	var has_filter: bool = not filter_pids.is_empty()
	for r_bkt in range(coarse_below - 1, -1, -1):
		for bucket_v in [waiting_hi[r_bkt], waiting_lo[r_bkt]]:
			var pick: Array = []
			for x in bucket_v as Array:
				var xid: String = str(x.id)
				if queued_low.has(xid) or (has_filter and not filter_pids.has(xid)):
					continue
				if str((ratings_tbl.get(xid, {}) as Dictionary).get("state", "")) == want_state:
					pick.append(x)
			if pick.is_empty():
				continue
			_sort_people_by_id(pick)
			for x in pick:
				var xid: String = str(x.id)
				var xrec: Dictionary = ratings_tbl.get(xid, {}) as Dictionary
				var xbounds: Array
				if coarse:
					xbounds = _panel_fight_bounds(0, false, true)
				else:
					var xr: int = clampi(int(xrec.realm), 0, nr - 1)
					var xwarm: bool = _is_warm(xrec, xr, false)
					var xstart_k: int = nearest_rung(xr, float(xrec.base) + float(xrec.offset)) if xwarm else 0
					xbounds = _panel_fight_bounds(xstart_k, xwarm, false)
				if cur_min + int(xbounds[1]) > b.panel_budget:
					return cur_min
				if _append_observer_panel(b, x, xrec, coarse, season_key, bg_plan):
					cur_min += int(xbounds[0])
					queued_low[xid] = true
	return cur_min


func _append_observer_panel(
	b: SeasonBatch, x: Dictionary, xrec: Dictionary, coarse: bool, season_key: int, bg_plan: RatingBgCompile.Plan = null
) -> bool:
	if bg_plan != null: return RatingBgCompile.append_deferred_panel(self, bg_plan, b, x, xrec, coarse, season_key)
	var p: RefCounted = _profile(x)
	if p != null:
		b.panels.append(_queue_panel(xrec, p, coarse, build_sig(x), season_key))
		return true
	return false


## Applies a run batch in rule 13's fixed order: every panel by fighter id (base, then offset_keep once), then every
## pair fight by (a, b, index). Guards [method snapshot_prev] on non-empty panels or pairs so mirror-only batches
## update auction `eval_cache` without wiping leaderboard `prev` / `prev_realm` deltas (ADR-0017 / Formula J).
func apply_batch(b: SeasonBatch) -> void:
	var t0_usec: int = Time.get_ticks_usec()
	if b.bg_compile != null: RatingBgCompile.commit_caches(self, b)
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
	b.diag_apply_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	var done_diag: Dictionary = b.last_batch_diag()
	_last_completed_diag = done_diag
	if has_rating_work:
		_last_stride_completed_diag = done_diag
	elif not b.mirrors.is_empty():
		_last_mirror_completed_diag = done_diag


## The rankings' change column (design/ux/rankings.md, user 2026-11-24: "change since last season"): every record keeps
## its rating and realm from before the batch. Uses O(touched) incremental updates once synced, falling back to a full
## scan on first sync, load, or table size change (100% identical to full-table snapshotting).
func snapshot_prev() -> void:
	_check_db_identity()
	var tbl: Dictionary = _db.table_view(TABLE)
	var cur_cnt: int = tbl.size()
	if not _prev_synced or cur_cnt != _prev_table_count:
		for rid in tbl:
			var rec_v: Variant = tbl[rid]
			if rec_v is Dictionary:
				var rec: Dictionary = rec_v as Dictionary
				var next_prev: float = _snap(float(rec.get("base", 0.0)) + float(rec.get("offset", 0.0)))
				var next_realm: int = int(rec.get("realm", 0))
				if (
					not rec.has("prev")
					or float(rec["prev"]) != next_prev
					or int(rec.get("prev_realm", -999999)) != next_realm
				):
					rec["prev"] = next_prev
					rec["prev_realm"] = next_realm
		_prev_synced = true
		_prev_dirty.clear()
		_prev_table_count = cur_cnt
	elif not _prev_dirty.is_empty():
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
		_prev_dirty[str(p.id)] = true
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
	var t0_wg: int = Time.get_ticks_usec()
	var b := SeasonBatch.new(self)
	b.game_seed = game_seed
	b.season = 0
	b.budget = int(_knobs.worldgen_fight_budget)
	b.panel_budget = b.budget
	b._panel_knobs = _panel_knobs_copy()
	var wg_bounds: Array = _panel_fight_bounds(0, false, true)
	var wg_min_f: int = int(wg_bounds[0])
	var wg_max_f: int = int(wg_bounds[1])
	var wg_min_sum := 0
	_planning = true
	_plan_sigs = {}
	_plan_ephs = {}
	_plan_profiles_compiled = 0
	_plan_profiles_natal_patched = 0
	_plan_profiles_cache_hit = 0
	_plan_compile_usec = 0
	_plan_refresh_usec = 0
	_plan_pairs_usec = 0
	_begin_plan_compile_cache()
	for x in high + local:
		if wg_min_sum + wg_max_f > b.panel_budget:
			break
		var p: RefCounted = _profile(x)
		if p != null:
			b.panels.append(_queue_panel(_db.get_record(TABLE, str(x.id)), p, true, build_sig(x), 0))
			wg_min_sum += wg_min_f
	_end_plan_compile_cache()
	_planning = false
	_plan_sigs = {}
	_plan_ephs = {}
	if b.panels.is_empty():
		snapshot_prev()
		return out
	_prebuild(b)
	_hand_to_workers(b)
	_record_plan_diag(b, t0_wg)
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
		and _top_buf_table_count >= n_tbl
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
				_top_buf_table_count = n_tbl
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
	q.start_k = nearest_rung(r, float(rec.base) + float(rec.offset)) if q.warm else 0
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
	rec["version"] = _data_version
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


func _resolved_tree() -> DaoDoTree:
	if _plan_sheet_tree != null:
		return _plan_sheet_tree
	if _cached_tree == null and _gd != null and _gd.registry != null and _gd.registry.has_file(DaoDoTree.MAP_FILE):
		_cached_tree = DaoDoTree.load_map(_gd)
	return _cached_tree


func _begin_plan_compile_cache() -> void:
	_plan_native_core = null
	_plan_native_k = null
	_plan_native_lib = null
	_plan_sheet_bg = null
	_plan_sheet_tree = null
	_plan_sheet_fast = false
	_plan_now_s = Ties.now(_db) if _db != null else 0
	_plan_items_tbl = _db.table_view("items") if _db != null else _EMPTY_DICT
	_plan_sects_tbl = _db.table_view("sects") if _db != null else _EMPTY_DICT
	_plan_sect_halls_h.clear()
	_plan_item_h.clear()
	if _plan_scratch_char == null:
		_plan_scratch_char = Character.new()
		_plan_scratch_char.linh_can = LinhCan.new()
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
	if _plan_sheet_tree == null:
		_plan_sheet_tree = _resolved_tree()


func _end_plan_compile_cache() -> void:
	_plan_native_core = null
	_plan_native_k = null
	_plan_native_lib = null
	_plan_sheet_bg = null
	_plan_sheet_tree = null
	_plan_sheet_fast = false
	_plan_items_tbl = _EMPTY_DICT
	_plan_sects_tbl = _EMPTY_DICT
	_plan_sect_halls_h.clear()
	_plan_item_h.clear()
	RatingNatalPatch.clear_shallow_character(_plan_scratch_char)


## Read-only peek of a freshly valid cached `[code]{profile, build, sig, eph}[/code]` entry for mirror planning.
func peek_compiled_for_mirror(id: String) -> Dictionary:
	return RatingNatalPatch.peek_compiled_for_mirror(self, id)


## Returns cached native FightCore handles (`{core, nk, nlib}`) for reuse by mirror planners, or `{}` if unavailable.
func plan_native_handles() -> Dictionary:
	return RatingNatalPatch.plan_native_handles(self)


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


func _compile_ephemeral_parts(person: Dictionary) -> Array:
	return RatingBgCompile.compile_ephemeral_parts_full(self, person)


## Fast compile-cache invalidation key for FighterCompiler inputs intentionally excluded from (or quantized in)
func _compile_ephemeral_key(person: Dictionary) -> String:
	return str(_compile_ephemeral_parts(person)[0])


func _non_natal_build_sig(pid: String, fallback_sig: String) -> String:
	var ce_v: Variant = _sig_cache.get(pid, null)
	if ce_v is Array and (ce_v as Array).size() > _SC_NON_NATAL_SIG:
		return str((ce_v as Array)[_SC_NON_NATAL_SIG])
	return fallback_sig


## An NPC's compiled fighter ([code]NativeProfile[/code] when native is loaded, else [FighterProfile]), cached while
## its `build_sig` and ephemeral combat inputs remain unchanged across stride batches.
func _profile(person: Dictionary) -> RefCounted:
	if not _planning:
		_check_db_identity()
	var id_v: Variant = person.get("id", "")
	var id: String = id_v if id_v is String else str(id_v)
	var sig: String
	var eph_parts: Array
	if _planning:
		var t_sg0: int = Time.get_ticks_usec()
		sig = build_sig(person)
		var t_ep0: int = Time.get_ticks_usec()
		_plan_sig_usec += t_ep0 - t_sg0
		eph_parts = _compile_ephemeral_parts(person)
		_plan_eph_usec += Time.get_ticks_usec() - t_ep0
	else:
		sig = build_sig(person)
		eph_parts = _compile_ephemeral_parts(person)
	var eph: String = str(eph_parts[0])
	var non_natal_eph: String = str(eph_parts[1])
	var nat_eff: int = int(eph_parts[2])
	var hit: Dictionary = _compiled.get(id, _EMPTY_DICT)
	if not hit.is_empty() and str(hit.sig) == sig and str(hit.get("eph", "")) == eph:
		_plan_profiles_cache_hit += 1
		cache_hits += 1
		return hit.profile
	if not hit.is_empty():
		cache_invalidations += 1
	var nn_sig: String = _non_natal_build_sig(id, sig)
	if (
		not hit.is_empty()
		and str(hit.get("non_natal_sig", "")) == nn_sig
		and str(hit.get("non_natal_eph", "")) == non_natal_eph
		and int(hit.get("nat_eff", -1)) != nat_eff
	):
		var t_p0: int = Time.get_ticks_usec()
		var p_core: Object = _plan_native_core if _plan_native_core != null else FightBackend.get_core()
		var p_nk: RefCounted = (
			_plan_native_k
			if _plan_native_k != null
			else (NativeFightPack.pack_constants_cached(p_core, _k) if p_core != null else null)
		)
		var p_nlib: RefCounted = (
			_plan_native_lib
			if _plan_native_lib != null
			else (NativeFightPack.pack_library_cached(p_core, p_nk, _gd) if (p_core != null and p_nk != null) else null)
		)
		var patched: Dictionary = RatingNatalPatch.try_fast_patch(p_core, p_nk, p_nlib, hit, nat_eff)
		if bool(patched.get("ok", false)):
			_plan_compile_usec += Time.get_ticks_usec() - t_p0
			_plan_profiles_compiled += 1
			_plan_profiles_natal_patched += 1
			cache_misses += 1
			var p_fast: RefCounted = patched["profile"] as RefCounted
			_compiled[id] = {
				"sig": sig,
				"non_natal_sig": nn_sig,
				"eph": eph,
				"non_natal_eph": non_natal_eph,
				"nat_eff": nat_eff,
				"profile": p_fast,
				"build": patched["build"],
				"natal_meta": patched["meta"],
			}
			return p_fast
	cache_misses += 1
	var t_c0: int = Time.get_ticks_usec()
	var c: Character = RatingNatalPatch.shallow_character_for_compile(person, _plan_scratch_char if _planning else null)
	var errors: Array = []
	var sh: StatSheet = _combat_sheet(c)
	var prep_rank := {"for_ranking": true, "sheet_held_ready": _plan_sheet_fast and _plan_sheet_tree != null, "items_tbl": _plan_items_tbl}
	var build: Dictionary = FighterCompiler.character_build_file(c, _gd, _db, sh, [], prep_rank, _resolved_tree())
	var pay: Dictionary = Diagrams.panel_payload(_gd, c, sh)
	if not pay.is_empty():
		build["diagram"] = pay  # the worker processes apply it too (FightBackend.compile_build_file)
	var p: RefCounted = _compile_bf(build, errors)
	var natal_meta: Dictionary = (
		RatingNatalPatch.build_meta(c, _gd, _db, sh, build, nat_eff, _spy, _plan_items_tbl)
		if (p != null and c.natal_item_id != "" and not c.natal_paused and not c.is_beast and NativeFightPack.is_native_profile(p))
		else _EMPTY_DICT
	)
	_plan_compile_usec += Time.get_ticks_usec() - t_c0
	_plan_profiles_compiled += 1
	if p == null:
		log_lines.append("cannot compile %s: %s" % [id, "; ".join(errors.map(func(e): return str(e)))])
		_compiled.erase(id)
		return null
	if id != "":
		var ent := {
			"sig": sig, "non_natal_sig": nn_sig, "eph": eph, "non_natal_eph": non_natal_eph,
			"nat_eff": nat_eff, "profile": p,
		}
		if not natal_meta.is_empty() or c.realm_index >= 1 or _compiled.size() < 256 or worker_pool() != null:
			ent["build"] = build
			ent["natal_meta"] = natal_meta
		_compiled[id] = ent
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


func _add_pair(
	b: SeasonBatch, x: String, y: String, kind: String, met: Dictionary, defer_seed: bool = false
) -> void:
	var f := SeasonBatch.PairFight.new()
	f.a = x if id_less(x, y) else y
	f.b = y if f.a == x else x
	var key: String = f.a + "|" + f.b
	f.index = int(met.get(key, 0))
	met[key] = f.index + 1
	f.kind = kind
	f.seed = -1 if defer_seed else _stable_hash(SeasonBatch.PAIR_KEY % [b.game_seed, b.season, f.a, f.b, f.index])
	b.pairs.append(f)


## Rule 7 and its Edge Cases for realm [param r]'s NPCs [param people].
func _matchmake(
	b: SeasonBatch, people: Array, r: int, met: Dictionary, pair_cap: int = -1, defer_seed: bool = false
) -> void:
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
	var matched_adj: Array = []
	matched_adj.resize(n)
	var track_met: bool = (r == KD_REALM) or _top_realms.has(r)
	var cands_idx: Array[int] = []
	for round in rounds:
		var rng := RandomNumberGenerator.new()
		rng.seed = _stable_hash(MATCH_KEY % [b.game_seed, b.season, r, round])
		var used_flags := PackedByteArray()
		used_flags.resize(n)
		var check_adj: bool = round > 0
		for i in n:
			if b.pairs.size() >= cap:
				return
			if used_flags[i] != 0:
				continue
			var me_m_v: Variant = matched_adj[i] if check_adj else null
			var has_me_m: bool = me_m_v != null
			var me_m: Dictionary = me_m_v as Dictionary if has_me_m else _EMPTY_DICT
			cands_idx.clear()
			var lo: int = maxi(0, i - w)
			var hi: int = mini(n, i + w + 1)
			for j in range(lo, hi):
				if j != i and used_flags[j] == 0 and (not has_me_m or not me_m.has(j)):
					cands_idx.append(j)
			if cands_idx.is_empty():
				var lo2: int = maxi(0, i - 2 * w)
				var hi2: int = mini(n, i + 2 * w + 1)
				for j in range(lo2, hi2):
					if j != i and used_flags[j] == 0 and (not has_me_m or not me_m.has(j)):
						cands_idx.append(j)
			if cands_idx.is_empty():
				continue
			var oi: int = cands_idx[rng.randi_range(0, cands_idx.size() - 1)]
			used_flags[i] = 1
			used_flags[oi] = 1
			if matched_adj[i] == null:
				matched_adj[i] = {}
			(matched_adj[i] as Dictionary)[oi] = true
			if matched_adj[oi] == null:
				matched_adj[oi] = {}
			(matched_adj[oi] as Dictionary)[i] = true
			if track_met:
				_add_pair(b, order[i], order[oi], "match", met, defer_seed)
			else:
				var pf := SeasonBatch.PairFight.new()
				var ox: String = order[i]
				var oy: String = order[oi]
				var lx: int = ox.length()
				var ly: int = oy.length()
				var x_first: bool = lx < ly or (lx == ly and ox < oy)
				pf.a = ox if x_first else oy
				pf.b = oy if x_first else ox
				pf.index = 0
				pf.kind = "match"
				pf.seed = -1 if defer_seed else _stable_hash(SeasonBatch.PAIR_KEY % [b.game_seed, b.season, pf.a, pf.b, 0])
				b.pairs.append(pf)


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
	b: SeasonBatch,
	fighters: Array,
	year: int,
	season_in_year: int,
	met: Dictionary,
	pair_cap: int = -1,
	defer_seed: bool = false
) -> void:
	var cap: int = b.budget if pair_cap < 0 else pair_cap
	var st: Dictionary = _db.get_record(TABLE, SEASON_RECORD)
	if st.is_empty() or int(st.get("kd_year", -1)) != year:
		var ids: Array = []
		for x in fighters:
			var xd: Dictionary = x as Dictionary
			if int(xd.realm_index) == KD_REALM:
				ids.append(str(xd.id))
		ids.sort_custom(id_less)
		st = {"id": SEASON_RECORD, "kd_year": year, "kd_ids": ids}
		_db.put(TABLE, st)
		_mark_prev_dirty(SEASON_RECORD)
		if _active_synced or _prev_synced or (_top_buf_ready and not _top_buf_full_rebuild):
			var kd_cnt: int = _db.count(TABLE)
			if _active_synced: _tracked_table_count = kd_cnt
			if _prev_synced: _prev_table_count = kd_cnt
			if _top_buf_ready and not _top_buf_full_rebuild: _top_buf_table_count = kd_cnt
	if b.pairs.size() >= cap:
		return  # the year's deal is recorded above; this season's slice could not play
	var here := {}
	for x in fighters:
		var xd: Dictionary = x as Dictionary
		if int(xd.realm_index) == KD_REALM:
			here[str(xd.id)] = true
	var ids2: Array = st.kd_ids
	var n_kd: int = ids2.size()
	var spy: int = int(_gd.cultivation_rules().seasons_per_year)
	var slice: Array = []
	var t := 0
	for i in n_kd:
		var rem_j: int = n_kd - 1 - i
		var id_i: String = str(ids2[i])
		if not here.has(id_i):
			t += rem_j
			continue
		var first_off: int = posmod(season_in_year - (t % spy), spy)
		var j: int = i + 1 + first_off
		while j < n_kd:
			var id_j: String = str(ids2[j])
			if here.has(id_j):
				slice.append([id_i, id_j])
			j += spy
		t += rem_j
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash(KD_KEY % [b.game_seed, year, season_in_year])
	for pr in RngUtils.shuffled(rng, slice):
		if b.pairs.size() >= cap:
			break
		_add_pair(b, pr[0], pr[1], "kd", met, defer_seed)


func _alive(id: String) -> bool:
	return bool(_db.peek_record("people", id).get("alive", false))


static func _snap(x: float) -> float:
	return snappedf(x, 0.1)
