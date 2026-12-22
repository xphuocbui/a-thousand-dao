class_name SeasonBatch
extends RefCounted
## One season's rating work (design/gdd/power-rankings.md Core Rules rules 7, 8, 13, 14, 16; ADR-0003 decisions 4, 6,

## The ADR-0002 keyed-stream prefix of a pair fight (rule 13): "rankf:<game seed>:<season>:<lo id>:<hi id>:<index>".
const PAIR_KEY := "rankf:%d:%d:%s:%s:%d"
## Optional environment cap on per-process native C++ batch threads (e.g. for parallel multi-seed runners).
const THREADS_ENV_VAR := "TTD_RATING_THREADS"

## Monotonic epoch bumped whenever FightCore's native FighterRegistry is globally cleared (invalidates cached handles).
static var _registry_epoch: int = 0


## A queued panel: the fighter's id, compiled profile and the panel's settings, filled in at planning.
class PanelJob:
	extends RefCounted
	var id: String = ""
	var realm: int = 0
	var profile: RefCounted
	## Cached native FighterRegistry handle for [member profile] (0 = unregistered).
	var profile_handle: int = 0
	## Canonical FightCore FighterRegistry key hash snapshotted on the main thread (0 = uncomputed).
	var profile_key_hash: int = 0
	var coarse: bool = false
	var warm: bool = false
	var start_k: int = 0
	## The fighter's build signature when it was compiled (stored on the record when the panel applies).
	var sig: String = ""
	## The fighter's panel count when planned; a panel that ran for it since (the player's on-open one) wins.
	var panels_before: int = 0
	## This fighter's panel fight counts per rung this season (rule 13), carried in and continued by the run.
	var counts: Dictionary = {}
	## The most fights this panel can take (PanelSearch.max_fights), for the budget share.
	var max_fights: int = 0
	## Set by the run: {base, probes, fights}; empty when it did not run.
	var result: Dictionary = {}


## A planned pair fight: [member a] sorts before [member b] (rule 13), [member index] counts this pair's fights this
class PairFight:
	extends RefCounted
	var a: String = ""
	var b: String = ""
	var index: int = 0
	var kind: String = ""
	var seed: int = 0
	## a's score, set by the run: 1, 0.5 or 0; -1 when it did not run.
	var score: float = -1.0


## A planned `T-2` Market Auction mirror duel (`"m"` wave, market.md Rule 11 & AC-MK-13a): runs strictly outside
class MirrorEval:
	extends RefCounted
	var auction_id: String = ""
	var npc_id: String = ""
	var item_id: String = ""
	var id_a: String = ""
	var id_b: String = ""
	var duel_idx: int = 0
	var seed: int = 0
	var swap_sides: bool = false
	## Result set by run(): `[win_code ("A"/"B"/"D"), a_hp_frac, b_hp_frac]`; empty when not run.
	var result: Array = []


var game_seed: int = 0
## The season key every seed uses (GameSession.season_index(); 0 at world generation).
var season: int = 0
## Fights this batch may run, and the share of them panels may use (rule 14).
var budget: int = 0
var panel_budget: int = 0
## Panels in rule 14's order; the run admits them while their worst case fits the panel share.
var panels: Array[PanelJob] = []
## Fighters waiting for a panel this season (Stale or Provisional, the player included); [member panels] holds only
var waiting: int = 0
## PairFight fights in rule 14's order (round robin, matchmaking, Kết Đan slice); the run plays a prefix.
var pairs: Array[PairFight] = []
## `T-2` Market Auction mirror duels (`"m"` wave); executed strictly outside `budget`/`panel_budget`.
var mirrors: Array[MirrorEval] = []
## Compiled fighters of the pair fights and mirror evals, by id.
var profiles: Dictionary = {}
## Native FightCore FighterRegistry handles snapshotted on the main thread for [member profiles] (id -> int32 handle).
var profile_handles: Dictionary = {}
## Canonical FightCore FighterRegistry key hashes snapshotted on the main thread for [member profiles] (id -> int64 hash).
var _profile_key_hashes: Dictionary = {}
## Set by the run.
var panel_fights: int = 0
var pair_fights: int = 0
var mirror_fights: int = 0
var ran: bool = false
## Each fighter's build file (id -> build file), kept by the planner beside its compiled profile, so worker processes
var builds: Dictionary = {}
## Worker processes for this batch's fights (ADR-0003 decision 13); null runs everything on threads. Set by the planner.
var pool: RatingWorkerPool = null
## Optional cap on in-process native C++ `std::thread` batch workers (`0` = default effective worker cap:
## `mini(4, maxi(1, cpus / 2))` in interactive GUI background mode so UI/tick frames stay smooth, or
## `maxi(4, cpus - 2)` in foreground runs and headless background overlap when `TTD_RATING_THREADS` is unset;
## `> 0` = caller ceiling further clamped by that cap and any `TTD_RATING_THREADS` environment override).
## Operational execution cap only: does not affect determinism, fight seeds, or [method results_to_dict].
var batch_threads: int = 0
## True when executed on a background thread (via [method start] or caller setting `ratings_background == true`).
## Keeps interactive GUI background workers clamped to `mini(4, maxi(1, cpus / 2))`; foreground runs and
## headless background overlap (when `TTD_RATING_THREADS` is unset) lift the cap to `maxi(4, cpus - 2)`.
var background_mode: bool = false
## Lightweight per-batch diagnostic counters (never serialized into saves; read via [method last_batch_diag]).
var diag_fights_planned: int = 0
var diag_profiles_compiled: int = 0
var diag_profiles_natal_patched: int = 0
var diag_profiles_cache_hit: int = 0
var diag_plan_ms: float = 0.0
var diag_compile_ms: float = 0.0
var diag_refresh_ms: float = 0.0
var diag_pairs_ms: float = 0.0
var diag_mirror_plan_ms: float = 0.0
var diag_eph_ms: float = 0.0
var diag_sig_ms: float = 0.0
var diag_upsert_ms: float = 0.0
var diag_exec_ms: float = 0.0
var diag_apply_ms: float = 0.0
var diag_threads_used: int = 0
## Non-serialized compact-snapshot background compile plan executed inside [method run] when `background_mode` is true.
var bg_compile: RefCounted = null
## Tasks that ran in worker processes, and those that fell back to threads (for measurements and tests).
var worker_tasks: int = 0
var _use_pool := false
var fallback_tasks: int = 0

var _service: RatingService
var _admitted: Array[PanelJob] = []
var _todo: Array[PairFight] = []
var _todo_mirrors: Array[MirrorEval] = []
## Per-batch private non-read-only copy of panel scalar knobs so background threads never index frozen GameData.
var _panel_knobs: Dictionary = {}
var _thread: Thread
var _cancelled := false
var _cancel_token: RefCounted = null


func _init(service: RatingService) -> void:
	_service = service


## Appends a `T-2` Market Auction mirror duel (`"m"` wave) to [member mirrors].
func add_mirror(
	auction_id: String, npc_id: String, item_id: String, duel_idx: int, fight_seed: int, swap_sides: bool
) -> MirrorEval:
	var m := MirrorEval.new()
	m.auction_id = auction_id
	m.npc_id = npc_id
	m.item_id = item_id
	m.id_a = npc_id
	m.id_b = "%s|m|%s" % [npc_id, item_id]
	m.duel_idx = duel_idx
	m.seed = fight_seed
	m.swap_sides = swap_sides
	mirrors.append(m)
	return m


## Returns lightweight diagnostic counters for this batch (never serialized into save files).
func last_batch_diag() -> Dictionary:
	return {
		"season": season,
		"fights_worst_case": diag_fights_planned,
		"fights_planned": diag_fights_planned,
		"fights_executed": panel_fights + pair_fights + mirror_fights,
		"profiles_compiled": diag_profiles_compiled,
		"profiles_natal_patched": diag_profiles_natal_patched,
		"profiles_cache_hit": diag_profiles_cache_hit,
		"plan_ms": diag_plan_ms,
		"compile_ms": diag_compile_ms,
		"refresh_ms": diag_refresh_ms,
		"pairs_ms": diag_pairs_ms,
		"mirror_plan_ms": diag_mirror_plan_ms,
		"eph_ms": diag_eph_ms,
		"sig_ms": diag_sig_ms,
		"upsert_ms": diag_upsert_ms,
		"exec_ms": diag_exec_ms,
		"apply_ms": diag_apply_ms,
		"threads_used": diag_threads_used,
	}


## Zeroed diagnostic dictionary matching [method last_batch_diag] keys.
static func zero_diag() -> Dictionary:
	return {
		"season": -1,
		"fights_worst_case": 0,
		"fights_planned": 0,
		"fights_executed": 0,
		"profiles_compiled": 0,
		"profiles_natal_patched": 0,
		"profiles_cache_hit": 0,
		"plan_ms": 0.0,
		"compile_ms": 0.0,
		"refresh_ms": 0.0,
		"pairs_ms": 0.0,
		"mirror_plan_ms": 0.0,
		"eph_ms": 0.0,
		"sig_ms": 0.0,
		"upsert_ms": 0.0,
		"exec_ms": 0.0,
		"apply_ms": 0.0,
		"threads_used": 0,
	}


## Merges the latest planned batch's plan/compile counters with the latest completed batch's exec/apply counters
## (plus dedicated [param stride_completed] telemetry so `X+2` mirror batches never obscure stride `exec_ms`).
static func merge_service_diag(
	planned: Dictionary, completed: Dictionary, stride_completed: Dictionary = {}
) -> Dictionary:
	var p: Dictionary = planned if not planned.is_empty() else completed
	var c: Dictionary = completed
	var sc: Dictionary = stride_completed if not stride_completed.is_empty() else c
	return {
		"planned_season": int(planned.get("season", -1)),
		"completed_season": int(c.get("season", -1)),
		"stride_completed_season": int(sc.get("season", -1)),
		"fights_worst_case": int(p.get("fights_worst_case", p.get("fights_planned", 0))),
		"fights_planned": int(p.get("fights_planned", p.get("fights_worst_case", 0))),
		"fights_executed": int(c.get("fights_executed", 0)),
		"stride_fights_executed": int(sc.get("fights_executed", 0)),
		"profiles_compiled": int(p.get("profiles_compiled", 0)),
		"profiles_natal_patched": int(p.get("profiles_natal_patched", 0)),
		"profiles_cache_hit": int(p.get("profiles_cache_hit", 0)),
		"plan_ms": float(p.get("plan_ms", 0.0)),
		"compile_ms": float(p.get("compile_ms", 0.0)),
		"refresh_ms": float(p.get("refresh_ms", 0.0)),
		"pairs_ms": float(p.get("pairs_ms", 0.0)),
		"mirror_plan_ms": float(p.get("mirror_plan_ms", 0.0)),
		"eph_ms": float(p.get("eph_ms", 0.0)),
		"sig_ms": float(p.get("sig_ms", 0.0)),
		"upsert_ms": float(p.get("upsert_ms", 0.0)),
		"exec_ms": float(c.get("exec_ms", 0.0)),
		"apply_ms": float(c.get("apply_ms", 0.0)),
		"threads_used": int(c.get("threads_used", 0)),
		"stride_exec_ms": float(sc.get("exec_ms", 0.0)),
		"stride_apply_ms": float(sc.get("apply_ms", 0.0)),
		"stride_threads_used": int(sc.get("threads_used", 0)),
	}


## Populates plan-phase diagnostic counters on [param b] and returns its snapshot dict.
static func record_plan_diag(
	b: SeasonBatch,
	compiled: int,
	cache_hits: int,
	compile_usec: int,
	t0_usec: int,
	natal_patched: int = 0,
	refresh_usec: int = 0,
	pairs_usec: int = 0,
	mirror_usec: int = 0,
	eph_usec: int = 0,
	sig_usec: int = 0
) -> Dictionary:
	if b == null:
		return zero_diag()
	var t_up0: int = Time.get_ticks_usec()
	b.bind_service_handles()
	b.diag_upsert_ms = float(Time.get_ticks_usec() - t_up0) / 1000.0
	var panel_max_sum := 0
	for pj in b.panels:
		panel_max_sum += pj.max_fights
	b.diag_fights_planned = panel_max_sum + b.pairs.size() + b.mirrors.size()
	b.diag_profiles_compiled = compiled
	b.diag_profiles_natal_patched = natal_patched
	b.diag_profiles_cache_hit = cache_hits
	b.diag_compile_ms = float(compile_usec) / 1000.0
	b.diag_refresh_ms = float(refresh_usec) / 1000.0
	b.diag_pairs_ms = float(pairs_usec) / 1000.0
	b.diag_mirror_plan_ms = float(mirror_usec) / 1000.0
	b.diag_eph_ms = float(eph_usec) / 1000.0
	b.diag_sig_ms = float(sig_usec) / 1000.0
	b.diag_plan_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	return b.last_batch_diag()


## Increments the global FighterRegistry epoch so cached handles on surviving RatingService instances re-upsert cleanly.
static func bump_registry_epoch() -> void:
	_registry_epoch += 1


## Clears native FightCore FighterRegistry entries belonging to [param wid] (or all entries when `< 0`).
static func clear_native_registry_world_id(wid: int) -> void:
	if wid < 0:
		_registry_epoch += 1
	var core: Object = FightBackend.get_core()
	if core != null and core.has_method(&"clear_fighter_registry"):
		core.call(&"clear_fighter_registry", wid)


## Clears native FightCore FighterRegistry entries belonging to [param service] (or all entries if null).
static func clear_native_registry(service: Object = null, predelete: bool = false) -> void:
	if service == null:
		clear_native_registry_world_id(-1)
		return
	var wid: int = service.get_instance_id()
	if not predelete and service is RatingService:
		var comp: Dictionary = (service as RatingService)._compiled
		for cid in comp:
			var entry_v: Variant = comp[cid]
			if entry_v is Dictionary:
				(entry_v as Dictionary).erase("handle")
				(entry_v as Dictionary).erase("reg_epoch")
				(entry_v as Dictionary).erase("reg_key")
	clear_native_registry_world_id(wid)


static func _fighter_key_hash(world_id: int, fighter_id: String, sig: String, eph: String, prof: Object) -> int:
	var s1: String = "%d|%s|%s" % [world_id, fighter_id, sig]
	var s2: String = "%s|%d" % [eph, prof.get_instance_id() if prof != null else 0]
	var lo: int = s1.hash() & 0xFFFFFFFF
	var hi: int = s2.hash() & 0xFFFFFFFF
	return (hi << 32) | lo


static func _to_native_profile(core: Object, nk: RefCounted, k: CombatConstants, prof_v: Variant) -> RefCounted:
	if NativeFightPack.is_native_profile(prof_v):
		if str((prof_v as Object).call(&"get_error")) == "":
			return prof_v as RefCounted
		return null
	if prof_v is FighterProfile:
		var packed: Dictionary = NativeFightPack.pack_profile_cached(core, nk, k, prof_v as FighterProfile)
		if bool(packed.get("ok", false)):
			return packed["handle"] as RefCounted
	return null


## Snapshots cached native FighterRegistry handles from [member _service] on the main thread and batch-upserts
## any newly-compiled fighters once so background batch runs pass compact int32 handles instead of Objects/Dicts.
func bind_service_handles() -> void:
	if _service == null or _service._k == null or not FightBackend.is_native_available():
		return
	var core: Object = FightBackend.get_core()
	if core == null or not core.has_method(&"upsert_fighters_packed"):
		return
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _service._k)
	if nk == null:
		return
	var wid: int = _service.get_instance_id()
	var compiled: Dictionary = _service._compiled
	var epoch: int = _registry_epoch
	var up_keys := PackedInt64Array()
	var up_profs: Array = []
	var up_targets: Array = []
	var seen_obj: Dictionary = {}  # instance_id -> index in up_profs
	for id_v in profiles:
		var fid: String = str(id_v)
		var prof_v: Variant = profiles[id_v]
		if prof_v == null:
			continue
		var hit_v: Variant = compiled.get(fid, null)
		if hit_v is Dictionary:
			var hit: Dictionary = hit_v as Dictionary
			if (
				hit.get("profile", null) == prof_v
				and int(hit.get("handle", 0)) > 0
				and int(hit.get("reg_epoch", -1)) == epoch
			):
				profile_handles[fid] = int(hit["handle"])
				if hit.has("reg_key"):
					_profile_key_hashes[fid] = int(hit["reg_key"])
				continue
		var np: RefCounted = _to_native_profile(core, nk, _service._k, prof_v)
		if np == null:
			continue
		var oid: int = (np as Object).get_instance_id()
		var idx: int = int(seen_obj.get(oid, -1))
		if idx < 0:
			idx = up_profs.size()
			seen_obj[oid] = idx
			var sig_s: String = str((hit_v as Dictionary).get("sig", "")) if hit_v is Dictionary else ""
			var eph_s: String = str((hit_v as Dictionary).get("eph", "")) if hit_v is Dictionary else ""
			up_keys.append(_fighter_key_hash(wid, fid, sig_s, eph_s, np))
			up_profs.append(np)
		up_targets.append([0, fid, idx, hit_v if hit_v is Dictionary else null])
	for pj in panels:
		if pj.profile == null:
			continue
		var hit_v: Variant = compiled.get(pj.id, null)
		if hit_v is Dictionary:
			var hit: Dictionary = hit_v as Dictionary
			if (
				hit.get("profile", null) == pj.profile
				and int(hit.get("handle", 0)) > 0
				and int(hit.get("reg_epoch", -1)) == epoch
			):
				pj.profile_handle = int(hit["handle"])
				if hit.has("reg_key"):
					pj.profile_key_hash = int(hit["reg_key"])
				continue
		var np: RefCounted = _to_native_profile(core, nk, _service._k, pj.profile)
		if np == null:
			continue
		var oid: int = (np as Object).get_instance_id()
		var idx: int = int(seen_obj.get(oid, -1))
		if idx < 0:
			idx = up_profs.size()
			seen_obj[oid] = idx
			var sig_s: String = str((hit_v as Dictionary).get("sig", "")) if hit_v is Dictionary else ""
			var eph_s: String = str((hit_v as Dictionary).get("eph", "")) if hit_v is Dictionary else ""
			up_keys.append(_fighter_key_hash(wid, pj.id, sig_s, eph_s, np))
			up_profs.append(np)
		up_targets.append([1, pj, idx, hit_v if hit_v is Dictionary else null])
	if up_profs.is_empty():
		return
	var got: PackedInt32Array = core.call(&"upsert_fighters_packed", nk, wid, up_keys, up_profs)
	if got.size() != up_profs.size():
		return
	for tgt in up_targets:
		var slot: int = int(tgt[2])
		var h: int = got[slot]
		if h <= 0:
			continue
		var key_h: int = up_keys[slot]
		if int(tgt[0]) == 0:
			var tfid: String = str(tgt[1])
			profile_handles[tfid] = h
			_profile_key_hashes[tfid] = key_h
		else:
			var tpj: PanelJob = tgt[1] as PanelJob
			tpj.profile_handle = h
			tpj.profile_key_hash = key_h
		var hit_d: Variant = tgt[3]
		if hit_d is Dictionary:
			(hit_d as Dictionary)["handle"] = h
			(hit_d as Dictionary)["reg_epoch"] = epoch
			(hit_d as Dictionary)["reg_key"] = key_h


func _upsert_missing_map_handles(
	core: Object, nk: RefCounted, ids: Array, force_reupsert: bool = false
) -> bool:
	var wid: int = _service.get_instance_id() if _service != null else 0
	var up_keys := PackedInt64Array()
	var up_profs: Array = []
	var up_fids: Array[String] = []
	var seen_fids: Dictionary = {}
	for raw_id in ids:
		var fid: String = str(raw_id)
		if seen_fids.has(fid):
			continue
		seen_fids[fid] = true
		if not force_reupsert and int(profile_handles.get(fid, 0)) > 0:
			continue
		var prof_v: Variant = profiles.get(fid, null)
		var np: RefCounted = _to_native_profile(core, nk, _service._k, prof_v)
		if np == null:
			return false
		var key_h: int = int(_profile_key_hashes.get(fid, 0))
		if key_h == 0:
			key_h = _fighter_key_hash(wid, fid, "", "", np)
			_profile_key_hashes[fid] = key_h
		up_keys.append(key_h)
		up_profs.append(np)
		up_fids.append(fid)
	if up_profs.is_empty():
		return true
	var got: PackedInt32Array = core.call(&"upsert_fighters_packed", nk, wid, up_keys, up_profs)
	if got.size() != up_profs.size():
		return false
	for i in up_fids.size():
		if got[i] <= 0:
			return false
		profile_handles[up_fids[i]] = got[i]
	return true


func _upsert_missing_panel_handles(
	core: Object, nk: RefCounted, jobs: Array[PanelJob], force_reupsert: bool = false
) -> bool:
	var wid: int = _service.get_instance_id() if _service != null else 0
	var up_keys := PackedInt64Array()
	var up_profs: Array = []
	var up_jobs: Array[PanelJob] = []
	for pj in jobs:
		if not force_reupsert and pj.profile_handle > 0:
			continue
		var np: RefCounted = _to_native_profile(core, nk, _service._k, pj.profile)
		if np == null:
			return false
		var key_h: int = pj.profile_key_hash
		if key_h == 0:
			key_h = _fighter_key_hash(wid, pj.id, pj.sig, "", np)
			pj.profile_key_hash = key_h
		up_keys.append(key_h)
		up_profs.append(np)
		up_jobs.append(pj)
	if up_profs.is_empty():
		return true
	var got: PackedInt32Array = core.call(&"upsert_fighters_packed", nk, wid, up_keys, up_profs)
	if got.size() != up_profs.size():
		return false
	for i in up_jobs.size():
		if got[i] <= 0:
			return false
		up_jobs[i].profile_handle = got[i]
	return true


## Fast O(log N) binary-search equivalent of [method RatingLadder.nearest_rung] (exact tie-breaking:
## prefers the smaller rung index on exact midpoint ties; falls back to linear scan if a synthetic ladder
## is not strictly increasing).
static func nearest_rung(ladder: RatingLadder, r: int, rating_val: float, mono_cache: Dictionary) -> int:
	var lad: PackedFloat64Array = ladder.ladder(r)
	var n: int = lad.size()
	if n <= 1:
		return ladder.k_min
	var is_mono: bool = false
	if mono_cache.has(r):
		is_mono = bool(mono_cache[r])
	else:
		is_mono = true
		for i in range(1, n):
			if not (lad[i - 1] < lad[i]):
				is_mono = false
				break
		mono_cache[r] = is_mono
	if not is_mono:
		return ladder.nearest_rung(r, rating_val)
	if rating_val <= lad[0]:
		return ladder.k_min
	if rating_val >= lad[n - 1]:
		return n - 1 + ladder.k_min
	var lo: int = 0
	var hi: int = n - 1
	while lo < hi:
		@warning_ignore("integer_division")
		var mid: int = (lo + hi) >> 1
		if lad[mid] < rating_val:
			lo = mid + 1
		else:
			hi = mid
	var best: int = lo if (lad[lo] - rating_val) < (rating_val - lad[lo - 1]) else (lo - 1)
	return best + ladder.k_min


## Cancels and joins a list of optional [SeasonBatch] handles cleanly.
static func cancel_and_finish_all(batches: Array) -> void:
	for b_v in batches:
		if b_v is SeasonBatch:
			(b_v as SeasonBatch).cancel()
	for b_v in batches:
		if b_v is SeasonBatch:
			(b_v as SeasonBatch).finish()


## Configures [member background_mode] on [param b] and launches it on a background thread when [param bg] is true.
static func launch_if_bg(b: SeasonBatch, bg: bool) -> void:
	if b == null:
		return
	b.background_mode = bg
	if bg:
		b.start()


## Plans Observer Mode's stride/mirror batches on [param s] (`GameSession`) for season [param abs_s],
## supporting optional full-stride overlap (`X -> X + stride`) with an independent `M -> M + 2` mirror lane.
static func start_observer_ratings(s: Object, abs_s: int, full_overlap: bool) -> void:
	var st: Dictionary = s._ensure_observer_state_shallow()
	var rc: Dictionary = Dictionary(st.get("rating_cursor", {})).duplicate(false)
	var anchor: int = int(rc.get("observer_rating_anchor", -1))
	if anchor < 0:
		anchor = abs_s
		rc["observer_rating_anchor"] = anchor
	var obs_cfg: Dictionary = s.gd.observer_mode() if s.gd != null else {}
	var rat_cfg: Dictionary = Dictionary(obs_cfg.get("ratings", {}))
	var stride: int = maxi(1, int(rat_cfg.get("observer_rating_stride", 4)))
	var b_min: int = maxi(1, int(rat_cfg.get("budget_min", 2000)))
	var b_max: int = maxi(b_min, int(rat_cfg.get("budget_max", 20000)))
	var obs_budget: int = clampi(int(rat_cfg.get("observer_season_fight_budget", 6000)), b_min, b_max)
	if posmod(abs_s - anchor, stride) == 0:
		s._rating_batch = s.ratings.plan_season(
			s.seed_value, abs_s, s.year, s.season, null, null, obs_budget, true, full_overlap, s.ratings_background
		)
		rc["planned_season"] = abs_s
		st["rating_cursor"] = rc
		s.db.put("world", st)
		launch_if_bg(s._rating_batch, s.ratings_background)
		if full_overlap and s._has_t2_announced_auction(abs_s):
			s._rating_mirror_batch = s.ratings.plan_mirror_only_batch(s.seed_value, abs_s, s.ratings_background)
			launch_if_bg(s._rating_mirror_batch, s.ratings_background)
	elif s._has_t2_announced_auction(abs_s):
		var mb: SeasonBatch = s.ratings.plan_mirror_only_batch(s.seed_value, abs_s, s.ratings_background)
		if full_overlap:
			s._rating_batch = null
			s._rating_mirror_batch = mb
		else:
			s._rating_batch = mb
		st["rating_cursor"] = rc
		s.db.put("world", st)
		launch_if_bg(mb, s.ratings_background)
	else:
		s._rating_batch = null
		st["rating_cursor"] = rc
		s.db.put("world", st)


## Advances [param s]'s (`GameSession`) rating & mirror queues one season.
## When [param full_overlap] is true (`observer_rating_stride >= 4`), holds the stride rating batch in `_rating_prev`
## across `X+1..X+stride-1` and joins/applies it at `X + stride`, while mirror batches always apply at `M + 2`.
static func roll_session_ratings(s: Object, full_overlap: bool, stride: int) -> void:
	var m_prev: SeasonBatch = s._rating_mirror_prev
	s._rating_mirror_prev = s._rating_mirror_batch
	s._rating_mirror_batch = null
	if m_prev != null:
		s._apply_batch(m_prev)
	var prev: SeasonBatch = s._rating_prev
	var cur: SeasonBatch = s._rating_batch
	var hold_prev: bool = (
		prev != null
		and cur == null
		and full_overlap
		and prev.mirrors.is_empty()
		and (s.season_index() - prev.season) < stride
	)
	if not hold_prev:
		s._rating_prev = cur
		s._rating_batch = null
	if s.db != null and s.db.has_record("world", s.OBSERVER_STATE_RECORD_ID):
		var st: Dictionary = s._ensure_observer_state_shallow()
		var rc: Dictionary = Dictionary(st.get("rating_cursor", {})).duplicate(false)
		rc["pending_season"] = s._rating_prev.season if s._rating_prev != null else -1
		st["rating_cursor"] = rc
		s.db.put("world", st)
	if not hold_prev and prev != null:
		s._apply_batch(prev)


## Runs the batch now, blocking: panels in waves (each wave admits the queue's next panels while their worst cases
func run(threaded: bool) -> void:
	var t0_usec: int = Time.get_ticks_usec()
	diag_threads_used = 0
	if _cancel_token == null:
		_cancel_token = FightBackend.make_batch_cancel()
	if _cancelled and _cancel_token != null:
		_cancel_token.call(&"cancel")
	if pool != null and _cancel_token != null:
		pool.set_cancel_token(_cancel_token)
	_use_pool = pool != null and not _cancelled and pool.begin(builds)
	if bg_compile != null and not _cancelled:
		RatingBgCompile.execute(self, bg_compile as RatingBgCompile.Plan)
	if _use_pool and pool != null:
		diag_threads_used = maxi(diag_threads_used, pool.workers)
	var left: int = panel_budget
	var next := 0
	while next < panels.size() and not _cancelled:
		_admitted = []
		var reserve := 0
		while next < panels.size() and reserve + panels[next].max_fights <= left:
			reserve += panels[next].max_fights
			_admitted.append(panels[next])
			next += 1
		if _admitted.is_empty() or _cancelled:
			break
		_run_panels(threaded)
		if _cancelled:
			break
		for p in _admitted:
			left -= int(p.result.get("fights", 0))
			panel_fights += int(p.result.get("fights", 0))
	_admitted = []
	if not _cancelled:
		var room: int = maxi(0, budget - panel_fights)
		_todo = pairs.slice(0, mini(room, pairs.size()))
		_run_pairs(threaded)
		pair_fights = _todo.size() if not _cancelled else 0
		_todo = []
	if not _cancelled and not mirrors.is_empty():
		_todo_mirrors = mirrors.duplicate()
		_run_mirrors(threaded)
		mirror_fights = 0
		for m in mirrors:
			if not m.result.is_empty():
				mirror_fights += 1
		_todo_mirrors = []
	if _use_pool:
		pool.end()
	_use_pool = false
	diag_exec_ms = float(Time.get_ticks_usec() - t0_usec) / 1000.0
	ran = true


## Parses a 64-bit integer from a strict signed decimal String, int, or exact IEEE-754 whole-number float
static func _parse_int64(v: Variant) -> Dictionary:
	var t: int = typeof(v)
	if t == TYPE_INT:
		return {"ok": true, "value": int(v)}
	if t == TYPE_FLOAT:
		if DataRegistry.is_json_int(v):
			return {"ok": true, "value": int(v)}
		return {"ok": false, "value": 0}
	if t == TYPE_STRING:
		var s: String = v
		if s.is_empty() or not s.is_valid_int():
			return {"ok": false, "value": 0}
		var start: int = 1 if (s.unicode_at(0) == 45 or s.unicode_at(0) == 43) else 0
		if start >= s.length():
			return {"ok": false, "value": 0}
		for i in range(start, s.length()):
			var c: int = s.unicode_at(i)
			if c < 48 or c > 57:
				return {"ok": false, "value": 0}
		var norm: String = s.substr(1) if s.unicode_at(0) == 43 else s
		var neg: bool = norm.begins_with("-")
		var digits: String = norm.substr(1) if neg else norm
		while digits.length() > 1 and digits.unicode_at(0) == 48:
			digits = digits.substr(1)
		if digits.length() > 19:
			return {"ok": false, "value": 0}
		if digits.length() == 19:
			var max_digits: String = "9223372036854775808" if neg else "9223372036854775807"
			if digits > max_digits:
				return {"ok": false, "value": 0}
		var n: int = s.to_int()
		var canonical: String = ("-" + digits) if (neg and digits != "0") else digits
		if str(n) != canonical:
			return {"ok": false, "value": 0}
		return {"ok": true, "value": n}
	return {"ok": false, "value": 0}


## The run's results only, for a save (power-rankings.md rule 13; ADR-0011 Section 4: persists both
func results_to_dict() -> Dictionary:
	var ps: Array = []
	for p in panels:
		ps.append(
			{
				"id": p.id,
				"realm": p.realm,
				"coarse": p.coarse,
				"warm": p.warm,
				"start_k": p.start_k,
				"sig": p.sig,
				"panels_before": p.panels_before,
				"counts": p.counts.duplicate(true),
				"result": p.result.duplicate(true)
			}
		)
	var fs: Array = []
	for f in pairs:
		fs.append([f.a, f.b, f.index, f.kind, f.score, str(f.seed)])
	var ms: Array = []
	for m in mirrors:
		ms.append([m.auction_id, m.npc_id, m.item_id, m.duel_idx, str(m.seed), m.swap_sides, m.result.duplicate()])
	return {
		"game_seed": str(game_seed),
		"season": season,
		"budget": budget,
		"panel_budget": panel_budget,
		"waiting": waiting,
		"panel_fights": panel_fights,
		"pair_fights": pair_fights,
		"mirror_fights": mirror_fights,
		"panels": ps,
		"pairs": fs,
		"mirrors": ms
	}


## Validates a serialized SeasonBatch results dictionary before deserializing (ADR-0011 Section 3).
static func validate_results(d: Variant) -> String:
	if not (d is Dictionary):
		return "SeasonBatch results must be a Dictionary."
	var data: Dictionary = d
	if data.has("game_seed") and not bool(_parse_int64(data["game_seed"]).ok):
		return "SeasonBatch 'game_seed' must be a 64-bit integer string or exact JSON integer."
	for k in ["season", "budget", "panel_budget", "waiting", "panel_fights", "pair_fights", "mirror_fights"]:
		if data.has(k) and not DataRegistry.is_json_int(data[k]):
			return "SeasonBatch '%s' must be an exact integer." % k
	if data.has("panels"):
		if not (data["panels"] is Array):
			return "SeasonBatch 'panels' must be an Array."
		for pd_v in data["panels"] as Array:
			if not (pd_v is Dictionary):
				return "SeasonBatch panel entry must be a Dictionary."
			var pd: Dictionary = pd_v
			if not (pd.get("id", null) is String) or not (pd.get("sig", null) is String):
				return "SeasonBatch panel entry requires string 'id' and 'sig'."
			if (
				not DataRegistry.is_json_int(pd.get("realm", null))
				or not DataRegistry.is_json_int(pd.get("panels_before", null))
			):
				return "SeasonBatch panel entry requires exact integer 'realm' and 'panels_before'."
			if not (pd.get("coarse", null) is bool):
				return "SeasonBatch panel entry requires bool 'coarse'."
			if pd.has("warm") and not (pd["warm"] is bool):
				return "SeasonBatch panel entry 'warm' must be a bool."
			if pd.has("start_k") and not DataRegistry.is_json_int(pd["start_k"]):
				return "SeasonBatch panel entry 'start_k' must be an exact integer."
			if not (pd.get("counts", null) is Dictionary) or not (pd.get("result", null) is Dictionary):
				return "SeasonBatch panel entry requires Dictionary 'counts' and 'result'."
	if data.has("pairs"):
		if not (data["pairs"] is Array):
			return "SeasonBatch 'pairs' must be an Array."
		for fd_v in data["pairs"] as Array:
			if not (fd_v is Array):
				return "SeasonBatch pair entry must be an Array."
			var fd: Array = fd_v
			if fd.size() < 5 or fd.size() > 6:
				return "SeasonBatch pair entry must have 5 or 6 elements."
			if not (fd[0] is String) or not (fd[1] is String) or not (fd[3] is String):
				return "SeasonBatch pair entry requires string fighter ids and kind."
			if not DataRegistry.is_json_int(fd[2]):
				return "SeasonBatch pair entry index must be an exact integer."
			var st: int = typeof(fd[4])
			if (st != TYPE_INT and st != TYPE_FLOAT) or is_nan(float(fd[4])) or is_inf(float(fd[4])):
				return "SeasonBatch pair entry score must be a finite number."
			if fd.size() >= 6 and not bool(_parse_int64(fd[5]).ok):
				return "SeasonBatch pair entry seed must be a 64-bit integer string or exact JSON integer."
	if data.has("mirrors"):
		if not (data["mirrors"] is Array):
			return "SeasonBatch 'mirrors' must be an Array."
		for md_v in data["mirrors"] as Array:
			if not (md_v is Array):
				return "SeasonBatch mirror entry must be an Array."
			var md: Array = md_v as Array
			if md.size() != 7:
				return "SeasonBatch mirror entry must have 7 elements."
			if not (md[0] is String) or not (md[1] is String) or not (md[2] is String):
				return "SeasonBatch mirror entry requires string auction/npc/item ids."
			if not DataRegistry.is_json_int(md[3]):
				return "SeasonBatch mirror entry duel_idx must be an exact integer."
			if not bool(_parse_int64(md[4]).ok):
				return "SeasonBatch mirror entry seed must be a 64-bit integer string or exact JSON integer."
			if not (md[5] is bool):
				return "SeasonBatch mirror entry swap_sides must be a bool."
			if not (md[6] is Array):
				return "SeasonBatch mirror entry result must be an Array."
			var mr: Array = md[6] as Array
			if not mr.is_empty():
				if mr.size() != 3 or not (mr[0] is String):
					return "SeasonBatch mirror result must be [win_code, a_hp_frac, b_hp_frac]."
				for ri in [1, 2]:
					var rt: int = typeof(mr[ri])
					if (rt != TYPE_INT and rt != TYPE_FLOAT) or is_nan(float(mr[ri])) or is_inf(float(mr[ri])):
						return "SeasonBatch mirror HP fraction must be a finite number."
	return ""


## A batch rebuilt from [method results_to_dict] for [param service]: it has run (so it is never run again) and can only
static func from_results(service: RatingService, d: Dictionary) -> SeasonBatch:
	if validate_results(d) != "":
		return null
	var b := SeasonBatch.new(service)
	b.game_seed = int(_parse_int64(d.get("game_seed", 0)).value)
	b.season = int(d.get("season", 0))
	b.budget = int(d.get("budget", 0))
	b.panel_budget = int(d.get("panel_budget", 0))
	b.waiting = int(d.get("waiting", 0))
	b.panel_fights = int(d.get("panel_fights", 0))
	b.pair_fights = int(d.get("pair_fights", 0))
	b.mirror_fights = int(d.get("mirror_fights", 0))
	for pd_v in Array(d.get("panels", [])):
		var pd: Dictionary = pd_v
		var p := PanelJob.new()
		p.id = str(pd.id)
		p.realm = int(pd.realm)
		p.coarse = bool(pd.coarse)
		p.warm = bool(pd.get("warm", false))
		p.start_k = int(pd.get("start_k", 0))
		p.sig = str(pd.sig)
		p.panels_before = int(pd.panels_before)
		p.counts = Dictionary(pd.counts).duplicate(true)
		p.result = Dictionary(pd.result).duplicate(true)
		b.panels.append(p)
	for fd_v in Array(d.get("pairs", [])):
		var fd: Array = fd_v
		var f := PairFight.new()
		f.a = str(fd[0])
		f.b = str(fd[1])
		f.index = int(fd[2])
		f.kind = str(fd[3])
		f.score = float(fd[4])
		f.seed = int(_parse_int64(fd[5]).value) if fd.size() >= 6 else 0
		b.pairs.append(f)
	for md_v in Array(d.get("mirrors", [])):
		var md: Array = md_v as Array
		var m: MirrorEval = b.add_mirror(
			str(md[0]), str(md[1]), str(md[2]), int(md[3]), int(_parse_int64(md[4]).value), bool(md[5])
		)
		var mr: Array = md[6] as Array
		if mr.size() == 3:
			m.result = [str(mr[0]), float(mr[1]), float(mr[2])]
	b.ran = true
	return b


## Starts [method run] on a background thread (threaded inside); [method finish] waits for it.
func start() -> void:
	if _thread != null:
		return
	if _cancel_token == null:
		_cancel_token = FightBackend.make_batch_cancel()
	elif not _cancelled:
		_cancel_token.call(&"reset")
	if _cancelled and _cancel_token != null:
		_cancel_token.call(&"cancel")
	if pool != null:
		if _cancel_token != null:
			pool.set_cancel_token(_cancel_token)
		if _cancelled:
			pool.cancel()
	if _panel_knobs.is_empty() and _service != null:
		_panel_knobs = _service._panel_knobs_copy()
	background_mode = true
	_thread = Thread.new()
	_thread.start(run.bind(true))


## Stops a running batch at its next fight; its results are then incomplete and must not be applied (quitting).
func cancel() -> void:
	_cancelled = true
	if _cancel_token != null:
		_cancel_token.call(&"cancel")
	if pool != null:
		pool.cancel()


## Waits for a [method start]ed run to end (returns at once when none is running).
func finish() -> void:
	if _thread != null:
		var t: Thread = _thread
		_thread = null
		if t.is_started():
			t.wait_to_finish()


## Defense-in-depth teardown if a [SeasonBatch] is ever dropped directly without [method finish].
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_cancelled = true
		if _cancel_token != null:
			_cancel_token.call(&"cancel")
		if pool != null:
			pool.cancel()
		if _thread != null:
			var t: Thread = _thread
			_thread = null
			if t.is_started():
				t.wait_to_finish()


## Runs the admitted panels: in worker processes when [member pool] is set, otherwise in one native std::thread batch.
func _run_panels(threaded: bool) -> void:
	if _cancelled or _admitted.is_empty():
		return
	if not _use_pool:
		_run_panels_native(_admitted, threaded)
		return
	var tasks: Array = []
	for p in _admitted:
		tasks.append(["p", p.id, p.realm, p.warm, p.start_k, p.coarse, p.counts, game_seed, season])
	var got: Array = pool.run(tasks)
	var left: Array[PanelJob] = []
	for i in _admitted.size():
		var r: Variant = got[i]
		if r is Array and (r as Array).size() == 2:
			_admitted[i].result = r[0]
			_admitted[i].counts = r[1]
			worker_tasks += 1
		else:
			left.append(_admitted[i])
	if not left.is_empty() and not _cancelled:
		fallback_tasks += left.size()
		_run_panels_native(left, threaded)


## Runs the pair fights in [member _todo]: in worker processes when [member pool] is set, otherwise in one native batch.
func _run_pairs(threaded: bool) -> void:
	if _cancelled or _todo.is_empty():
		return
	if not _use_pool:
		_run_pairs_native(_todo, threaded)
		return
	var tasks: Array = []
	for f in _todo:
		tasks.append(["f", f.a, f.b, f.seed])
	var got: Array = pool.run(tasks)
	var left: Array[PairFight] = []
	for i in _todo.size():
		if got[i] != null:
			_todo[i].score = float(got[i])
			worker_tasks += 1
		else:
			left.append(_todo[i])
	if not left.is_empty() and not _cancelled:
		fallback_tasks += left.size()
		_run_pairs_native(left, threaded)


## Runs the `T-2` Market Auction `"m"` mirror eval wave in [member _todo_mirrors] strictly outside
func _run_mirrors(threaded: bool) -> void:
	if _cancelled or _todo_mirrors.is_empty():
		return
	if not _use_pool:
		_run_mirrors_native(_todo_mirrors, threaded)
		return
	var tasks: Array = []
	for m in _todo_mirrors:
		tasks.append(["m", m.id_a, m.id_b, m.seed, m.swap_sides])
	var got: Array = pool.run(tasks)
	var left: Array[MirrorEval] = []
	for i in _todo_mirrors.size():
		if _cancelled:
			return
		var r: Variant = got[i]
		if r is Array and (r as Array).size() == 3:
			_todo_mirrors[i].result = r as Array
			worker_tasks += 1
		else:
			left.append(_todo_mirrors[i])
	if not left.is_empty() and not _cancelled:
		fallback_tasks += left.size()
		_run_mirrors_native(left, threaded)


static func _env_thread_cap() -> int:
	if not OS.has_environment(THREADS_ENV_VAR):
		return 0
	var raw: String = OS.get_environment(THREADS_ENV_VAR).strip_edges()
	if raw.is_empty() or not raw.is_valid_int():
		return 0
	return maxi(0, raw.to_int())


func _effective_native_threads(threaded: bool) -> int:
	if not threaded:
		return 1
	var cpus: int = maxi(1, OS.get_processor_count())
	var env_cap: int = _env_thread_cap()
	var eff: int
	if background_mode:
		@warning_ignore("integer_division")
		var bg_cap: int = (
			maxi(4, cpus - 2)
			if (env_cap == 0 and DisplayServer.get_name() == "headless")
			else mini(4, maxi(1, cpus / 2))
		)
		eff = mini(batch_threads, bg_cap) if batch_threads > 0 else bg_cap
	else:
		var fg_cap: int = maxi(4, cpus - 2)
		eff = mini(batch_threads, fg_cap) if batch_threads > 0 else fg_cap
	if env_cap > 0:
		eff = mini(eff, env_cap)
	return maxi(1, eff)


func _run_panels_native(jobs: Array[PanelJob], threaded: bool) -> void:
	if _cancelled or jobs.is_empty():
		return
	var n: int = jobs.size()
	var n_threads: int = _effective_native_threads(threaded)
	diag_threads_used = maxi(diag_threads_used, n_threads)
	if _panel_knobs.is_empty() and _service != null:
		_panel_knobs = _service._panel_knobs_copy()
	var knobs: Dictionary = _panel_knobs
	var core: Object = FightBackend.get_core() if FightBackend.is_native_available() else null
	if (
		core != null
		and _service != null
		and _service._k != null
		and _service.ladder != null
		and core.has_method(&"run_panels_by_handle")
	):
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _service._k)
		var nl: RefCounted = NativeFightPack.pack_ladder_cached(core, nk, _service._k, _service.ladder) if nk != null else null
		if nk != null and nl != null and _upsert_missing_panel_handles(core, nk, jobs, false):
			var handles := PackedInt32Array()
			var ids := PackedStringArray()
			var realms := PackedInt32Array()
			var warms := PackedByteArray()
			var start_ks := PackedInt32Array()
			var coarses := PackedByteArray()
			handles.resize(n)
			ids.resize(n)
			realms.resize(n)
			warms.resize(n)
			start_ks.resize(n)
			coarses.resize(n)
			var any_counts := false
			for i in n:
				var p: PanelJob = jobs[i]
				handles[i] = p.profile_handle
				ids[i] = p.id
				realms[i] = p.realm
				warms[i] = 1 if p.warm else 0
				start_ks[i] = p.start_k
				coarses[i] = 1 if p.coarse else 0
				if not p.counts.is_empty():
					any_counts = true
			var counts_arr: Array = []
			if any_counts:
				counts_arr.resize(n)
				for i in n:
					counts_arr[i] = jobs[i].counts
			var eff_t: int = FightBackend._effective_batch_threads(n_threads)
			var out_v: Variant = core.call(
				&"run_panels_by_handle",
				nk,
				nl,
				handles,
				ids,
				realms,
				warms,
				start_ks,
				coarses,
				counts_arr,
				knobs,
				game_seed,
				season,
				eff_t,
				_cancel_token
			)
			if (
				(not (out_v is Array) or (out_v as Array).size() != n)
				and not _cancelled
				and _upsert_missing_panel_handles(core, nk, jobs, true)
			):
				for i in n:
					handles[i] = jobs[i].profile_handle
				out_v = core.call(
					&"run_panels_by_handle",
					nk,
					nl,
					handles,
					ids,
					realms,
					warms,
					start_ks,
					coarses,
					counts_arr,
					knobs,
					game_seed,
					season,
					eff_t,
					_cancel_token
				)
			if out_v is Array and (out_v as Array).size() == n:
				var out_h: Array = out_v as Array
				for i in n:
					var item_v: Variant = out_h[i]
					if item_v is Dictionary and not (item_v as Dictionary).is_empty():
						var item: Dictionary = item_v as Dictionary
						jobs[i].result = item["result"]
						jobs[i].counts = item["counts"]
				return
			if _cancelled:
				return
	var job_dicts: Array = []
	job_dicts.resize(n)
	for i in n:
		var p: PanelJob = jobs[i]
		job_dicts[i] = {
			"profile": p.profile,
			"id": p.id,
			"realm": p.realm,
			"warm": p.warm,
			"start_k": p.start_k,
			"coarse": p.coarse,
			"counts": p.counts
		}
	var out: Array = FightBackend.run_panels_batch(
		job_dicts, _service.ladder, knobs, game_seed, season, _service._k, n_threads, _cancel_token
	)
	if out.size() == n:
		for i in n:
			var item_v: Variant = out[i]
			if item_v is Dictionary and not (item_v as Dictionary).is_empty():
				var item: Dictionary = item_v as Dictionary
				jobs[i].result = item["result"]
				jobs[i].counts = item["counts"]
		return
	if _cancelled:
		return
	# Safe fallback if native batch failed (e.g. synthetic ladder without typical fighters).
	var keep: Array[PanelJob] = _admitted
	_admitted = jobs
	_each(_admitted.size(), _panel_task, threaded)
	_admitted = keep


func _run_pairs_native(todo: Array[PairFight], threaded: bool) -> void:
	if _cancelled or todo.is_empty():
		return
	var n: int = todo.size()
	var n_threads: int = _effective_native_threads(threaded)
	diag_threads_used = maxi(diag_threads_used, n_threads)
	var seeds := PackedInt64Array()
	var as_a := PackedByteArray()
	seeds.resize(n)
	as_a.resize(n)
	for i in n:
		seeds[i] = todo[i].seed
		as_a[i] = 1
	var core: Object = FightBackend.get_core() if FightBackend.is_native_available() else null
	if core != null and _service != null and _service._k != null and core.has_method(&"run_pairs_by_handle"):
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _service._k)
		if nk != null:
			var a_handles := PackedInt32Array()
			var b_handles := PackedInt32Array()
			a_handles.resize(n)
			b_handles.resize(n)
			var missing_ids: Array = []
			for i in n:
				var f: PairFight = todo[i]
				var ha: int = int(profile_handles.get(f.a, 0))
				var hb: int = int(profile_handles.get(f.b, 0))
				a_handles[i] = ha
				b_handles[i] = hb
				if ha <= 0:
					missing_ids.append(f.a)
				if hb <= 0:
					missing_ids.append(f.b)
			var handles_ok: bool = true
			if not missing_ids.is_empty():
				handles_ok = _upsert_missing_map_handles(core, nk, missing_ids, false)
				if handles_ok:
					for i in n:
						a_handles[i] = int(profile_handles[todo[i].a])
						b_handles[i] = int(profile_handles[todo[i].b])
			if handles_ok:
				var eff_t: int = FightBackend._effective_batch_threads(n_threads)
				var res_v: Variant = core.call(
					&"run_pairs_by_handle", nk, a_handles, b_handles, seeds, as_a, eff_t, _cancel_token
				)
				if (not (res_v is PackedFloat64Array) or (res_v as PackedFloat64Array).size() != n) and not _cancelled:
					var all_ids: Array = []
					all_ids.resize(n * 2)
					for i in n:
						all_ids[i * 2] = todo[i].a
						all_ids[i * 2 + 1] = todo[i].b
					if _upsert_missing_map_handles(core, nk, all_ids, true):
						for i in n:
							a_handles[i] = int(profile_handles[todo[i].a])
							b_handles[i] = int(profile_handles[todo[i].b])
						res_v = core.call(
							&"run_pairs_by_handle", nk, a_handles, b_handles, seeds, as_a, eff_t, _cancel_token
						)
				if res_v is PackedFloat64Array and (res_v as PackedFloat64Array).size() == n:
					var scores_h: PackedFloat64Array = res_v as PackedFloat64Array
					for i in n:
						if scores_h[i] >= 0.0:
							todo[i].score = scores_h[i]
					return
				if _cancelled:
					return
	var a_profs: Array = []
	var b_profs: Array = []
	a_profs.resize(n)
	b_profs.resize(n)
	for i in n:
		var f: PairFight = todo[i]
		a_profs[i] = profiles.get(f.a, null)
		b_profs[i] = profiles.get(f.b, null)
	var scores: PackedFloat64Array = FightBackend.run_pairs_batch(
		a_profs, b_profs, seeds, as_a, _service._k, n_threads, _cancel_token
	)
	if scores.size() == n:
		for i in n:
			if scores[i] >= 0.0:
				todo[i].score = scores[i]
		return
	if _cancelled:
		return
	var keep: Array[PairFight] = _todo
	_todo = todo
	_each(_todo.size(), _pair_task, threaded)
	_todo = keep


func _run_mirrors_native(todo: Array[MirrorEval], threaded: bool) -> void:
	if _cancelled or todo.is_empty():
		return
	var seeds := PackedInt64Array()
	var swaps := PackedByteArray()
	var valid_indices: Array[int] = []
	for i in todo.size():
		var m: MirrorEval = todo[i]
		if profiles.get(m.id_a, null) == null or profiles.get(m.id_b, null) == null:
			continue
		seeds.append(m.seed)
		swaps.append(1 if m.swap_sides else 0)
		valid_indices.append(i)
	var m_count: int = valid_indices.size()
	if m_count == 0:
		return
	var n_threads: int = _effective_native_threads(threaded)
	diag_threads_used = maxi(diag_threads_used, n_threads)
	var core: Object = FightBackend.get_core() if FightBackend.is_native_available() else null
	if core != null and _service != null and _service._k != null and core.has_method(&"run_mirrors_by_handle"):
		var nk: RefCounted = NativeFightPack.pack_constants_cached(core, _service._k)
		if nk != null:
			var a_handles := PackedInt32Array()
			var b_handles := PackedInt32Array()
			a_handles.resize(m_count)
			b_handles.resize(m_count)
			var missing_ids: Array = []
			for k in m_count:
				var m: MirrorEval = todo[valid_indices[k]]
				var ha: int = int(profile_handles.get(m.id_a, 0))
				var hb: int = int(profile_handles.get(m.id_b, 0))
				a_handles[k] = ha
				b_handles[k] = hb
				if ha <= 0:
					missing_ids.append(m.id_a)
				if hb <= 0:
					missing_ids.append(m.id_b)
			var handles_ok: bool = true
			if not missing_ids.is_empty():
				handles_ok = _upsert_missing_map_handles(core, nk, missing_ids, false)
				if handles_ok:
					for k in m_count:
						var m: MirrorEval = todo[valid_indices[k]]
						a_handles[k] = int(profile_handles[m.id_a])
						b_handles[k] = int(profile_handles[m.id_b])
			if handles_ok:
				var eff_t: int = FightBackend._effective_batch_threads(n_threads)
				var res_v: Variant = core.call(
					&"run_mirrors_by_handle", nk, a_handles, b_handles, seeds, swaps, eff_t, _cancel_token
				)
				if (not (res_v is Dictionary) or not (res_v as Dictionary).has("win_codes")) and not _cancelled:
					var all_ids: Array = []
					all_ids.resize(m_count * 2)
					for k in m_count:
						var m: MirrorEval = todo[valid_indices[k]]
						all_ids[k * 2] = m.id_a
						all_ids[k * 2 + 1] = m.id_b
					if _upsert_missing_map_handles(core, nk, all_ids, true):
						for k in m_count:
							var m: MirrorEval = todo[valid_indices[k]]
							a_handles[k] = int(profile_handles[m.id_a])
							b_handles[k] = int(profile_handles[m.id_b])
						res_v = core.call(
							&"run_mirrors_by_handle", nk, a_handles, b_handles, seeds, swaps, eff_t, _cancel_token
						)
				if res_v is Dictionary and (res_v as Dictionary).has("win_codes"):
					var res_h: Dictionary = res_v as Dictionary
					var wc_h: PackedByteArray = res_h["win_codes"]
					var ah_h: PackedFloat64Array = res_h["a_hp_frac"]
					var bh_h: PackedFloat64Array = res_h["b_hp_frac"]
					if wc_h.size() == m_count and ah_h.size() == m_count and bh_h.size() == m_count:
						for k in m_count:
							var wc_b: int = wc_h[k]
							if wc_b == 255:
								continue
							var wc: String = "A" if wc_b == 0 else ("B" if wc_b == 1 else "D")
							todo[valid_indices[k]].result = [wc, ah_h[k], bh_h[k]]
						return
				if _cancelled:
					return
	var a_profs: Array = []
	var b_profs: Array = []
	a_profs.resize(m_count)
	b_profs.resize(m_count)
	for k in m_count:
		var m: MirrorEval = todo[valid_indices[k]]
		a_profs[k] = profiles.get(m.id_a, null)
		b_profs[k] = profiles.get(m.id_b, null)
	var res: Dictionary = FightBackend.run_mirrors_batch(
		a_profs, b_profs, seeds, swaps, _service._k, n_threads, _cancel_token
	)
	if res.has("win_codes") and res.has("a_hp_frac") and res.has("b_hp_frac"):
		var win_codes: PackedByteArray = res["win_codes"]
		var a_hp: PackedFloat64Array = res["a_hp_frac"]
		var b_hp: PackedFloat64Array = res["b_hp_frac"]
		if win_codes.size() == m_count and a_hp.size() == m_count and b_hp.size() == m_count:
			for k in m_count:
				var wc_b: int = win_codes[k]
				if wc_b == 255:
					continue
				var wc: String = "A" if wc_b == 0 else ("B" if wc_b == 1 else "D")
				todo[valid_indices[k]].result = [wc, a_hp[k], b_hp[k]]
			return
	if _cancelled:
		return
	var keep: Array[MirrorEval] = _todo_mirrors
	_todo_mirrors = todo
	_each(_todo_mirrors.size(), _mirror_task, threaded)
	_todo_mirrors = keep


func _each(n: int, task: Callable, threaded: bool) -> void:
	if n == 0:
		return
	if threaded:
		var gid: int = WorkerThreadPool.add_group_task(task, n, -1, false, "power rankings season")
		WorkerThreadPool.wait_for_group_task_completion(gid)
	else:
		for i in n:
			task.call(i)


func _panel_task(i: int) -> void:
	if _cancelled:
		return
	var p: PanelJob = _admitted[i]
	p.result = _service.panel_core(
		p.profile, p.realm, p.id, p.warm, p.start_k, p.coarse, p.counts, game_seed, season, _panel_knobs
	)


func _pair_task(i: int) -> void:
	if _cancelled:
		return
	var f: PairFight = _todo[i]
	f.score = _service.fight_score(profiles[f.a], profiles[f.b], f.seed, true)


func _mirror_task(i: int) -> void:
	if _cancelled:
		return
	var m: MirrorEval = _todo_mirrors[i]
	var pa: RefCounted = profiles.get(m.id_a, null)
	var pb: RefCounted = profiles.get(m.id_b, null)
	if pa == null or pb == null:
		return
	m.result = _service.mirror_duel(pa, pb, m.seed, m.swap_sides)
