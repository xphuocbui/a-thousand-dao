class_name NpcAgencyEngine
extends RefCounted
## All-Agent NPC Agency Engine — 3-Tier Deterministic Cadence, Formula B Ambition Scoring,
## Formula E Derived/Sticky Tiers, Travel Launch & Co-Location Orchestration
## (`EPIC-NA-01` Stories 3.1 & 3.2; `ADR-0017` Decision 5.1–5.4; `design/gdd/npc-agency-and-arcs.md` #51).
##
## Runs strictly in `WorldTicker.tick()` step `S8.3`:
## - After `S8` (`InteractionService`, `EventEngine`, `ScriptedWorldEvents`, `CastLifeEngine`,
##   `EvergreenWorldCycles`).
## - Before `S8_natal_sync` (`BuildGenerator.sync_natal_pause`) and `S8b_ties` (`TieTick.run`).
##
## Determinism & Read-Only Observer Guarantees:
## - Formula A cadence phase derives strictly from `agent_phase_id(pid)` (`RngUtils.stable_hash`)
##   — ZERO dependency on `WorldDB.person_slots_view()`, 100% invariant across `from_dict()` & S11.
## - Consumes ZERO draws from `session.rng`; all stochastic rolls seed a local `RandomNumberGenerator`
##   via domain-prefixed `RngUtils.stable_hash(...)` keys over canonically sorted IDs.
## - `observer_watched`, `divine_touched`, and UI `outliner_pins` NEVER enter `derived_floor(p)`,
##   ambition scoring, travel launch, or encounter pairing.
## - Idle Tier-2 cultivators whose chosen goal is `cultivate_diligently` with no active travel,
##   cooldowns, or arc OMIT `p["agent"]` completely (`0` bytes; `last_eval_season` is NEVER persisted).

## Agent lifecycle states persisted in `people[pid].agent.state`.
const STATE_IDLE := "IDLE_CULTIVATING"
const STATE_PURSUING_LOCAL := "PURSUING_LOCAL"
const STATE_TRAVELING := "TRAVELING"
const STATE_IN_ARC := "IN_ARC"

## Deterministic local fallback ambition when all 9 primary ambitions score `<= 0.0`.
const GOAL_CULTIVATE_DILIGENTLY := "cultivate_diligently"

## Default Formula A evaluation cadences by effective tier (`0 = Spotlight`, `1 = Notable`, `2 = Ordinary`).
const DEFAULT_CADENCES := {
	"0": 1,
	"1": 3,
	"2": 10,
}

## Default Formula E idle seasons before soft-demoting `sticky_tier` by 1 (never below `derived_floor`).
const DEFAULT_DEMOTE_IDLE_SEASONS: int = 80
## Default Formula I pre-duel win-probability ceiling for an upset promotion (distinct from `duel_is_underdog`'s `< 0.50`).
const DEFAULT_UPSET_THRESHOLD: float = 0.35
## Default Formula C maximum permissible NPC travel length in seasons (never teleports).
const DEFAULT_MAX_TRAVEL_SEASONS: int = 12
## Default Friendly attitude threshold for mortal-play strong player ties (`ui_hud.json` & `npc_agency.json`).
const DEFAULT_AMBITION_REVEAL_ATTITUDE: int = 30
## Top-N rating ladder threshold granting Tier-1 `derived_floor`.
const TOP_RATING_FLOOR_CUTOFF: int = 50

## Canonical 9 senior & core sect ranks granting Tier-1 `derived_floor` (or Tier-0 for `tong_chu`),
## composed from `Ties.DAO_LU_CELIBATE_ELDER_RANKS` + `SectMembers` + `assets/data/npc_agency.json`.
const SENIOR_AND_CORE_RANKS: PackedStringArray = [
	"tong_chu",
	"truong_lao",
	"thai_thuong",
	"pho_tong",
	"pho_tong_chu",
	"retired_head",
	"khach_khanh",
	"chan_truyen",
	"chap_su",
]

const _SENIOR_RANK_SET := {
	"tong_chu": true,
	"truong_lao": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
	"khach_khanh": true,
	"chan_truyen": true,
	"chap_su": true,
}

const _DEFAULT_RANK_ALIASES := {
	"sect_master": "tong_chu",
	"grand_elder": "thai_thuong",
	"elder": "truong_lao",
	"peak_master": "truong_lao",
	"deacon_chief": "chap_su",
	"core_disciple": "chan_truyen",
	"successor": "chan_truyen",
}

const _RELOCATION_GOAL_IDS := {
	"wander_for_fate": true,
	"migrate_for_qi": true,
}

const _LEGENDARY_RARITIES := {
	"legendary": true,
	"mythic": true,
	"celestial": true,
	"tien_pham": true,
	"cuc_pham": true,
}

const _ACTOR_CLAIM_OWNERS := {
	"cast_life": true,
	"scripted": true,
	"evergreen": true,
	"arc": true,
}

const _ACTIVE_QUEST_STATES := {
	"active": true,
	"accepted": true,
	"open": true,
	"orphaned": true,
}

const _MOBILITY_HIGH_TRAITS := {
	"wanderer": true,
	"ambitious": true,
	"pilgrim": true,
	"restless_heart": true,
}

const _MOBILITY_LOW_TRAITS := {
	"reclusive": true,
	"homebody": true,
	"content": true,
	"buried_in_seclusion": true,
	"long_seclusion": true,
}

const _NpcWorldPull := preload("res://src/gameplay/world/npc_world_pull.gd")
const _TravelCostMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _ColocResolver := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _CastLifeEngine := preload("res://src/gameplay/world/cast_life_engine.gd")
const _EvergreenWorldCycles := preload("res://src/gameplay/world/evergreen_world_cycles.gd")
const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")
const _NpcMilestones := preload("res://src/gameplay/world/npc_milestones.gd")

const _GK_OTHER: int = 0
const _GK_SERVE_SECT: int = 1
const _GK_EXPLORE_SR: int = 2
const _GK_SEEK_TREASURE: int = 3
const _GK_FLEE_DANGER: int = 4
const _GK_HUNT_RIVAL: int = 5
const _GK_SEEK_BREAKTHROUGH: int = 6
const _GK_WANDER_FOR_FATE: int = 7
const _GK_TRADE_OR_AUCTION: int = 8
const _GK_SEEK_MASTER_OR_DAO_LU: int = 9
const _GK_CULTIVATE_DILIGENTLY: int = 10

## Per-db transient cache (currently kept lightweight and evicted cleanly via [method evict_db_cache]).
static var _db_caches: Dictionary = {}
## Pure immutable cache of `pid -> agent_phase_id(pid)` (depends strictly on `pid` string, never DB state).
static var _phase_id_cache: Dictionary = {}
static var _phase_prefix_hash: int = -1
const _MAX_PHASE_CACHE := 32768
static var _last_compiled_cfg_ref: Dictionary = {}
static var _last_compiled_cfg_hash: int = 0
static var _last_compiled_ambs: Dictionary = {}
static var _cfg_sig_seq: int = 0


# --- Public Cache, Relocation & Phase 4 Arc Seams ------------------------------------------------


## Evicts cached per-WorldDB state in both [NpcAgencyEngine] and [NpcTravelResolver].
## When [param db_id] is `< 0`, clears all cached databases.
static func evict_db_cache(db_id: int = -1) -> void:
	if db_id < 0:
		_db_caches.clear()
		_phase_id_cache.clear()
	else:
		_db_caches.erase(db_id)
	_TravelResolver.evict_db_cache(db_id)


## Clears any active transit for [param pid] from both `agent.travel` and the lazy traveler index.
static func clear_travel(db: WorldDB, pid: String) -> bool:
	return _TravelResolver.clear_travel(db, pid)


## Canonical Phase 4 emergent arc seeder delegating to [NpcArcEngine.seed_arc_for].
## Accepts either `(db, gd, params: Dictionary)` or `(db, gd, abs_season: int, seed_value, arc_params: Dictionary)`.
static func seed_arc_for(
	db: WorldDB,
	gd: GameData,
	params_or_season: Variant = {},
	seed_value: Variant = 0,
	arc_params: Dictionary = {}
) -> Dictionary:
	var eff_params: Dictionary
	var eff_season: int = -1
	var eff_seed: int = 0
	if params_or_season is Dictionary:
		eff_params = (params_or_season as Dictionary).duplicate(false)
		eff_season = int(eff_params.get("abs_season", -1))
		var raw_s: Variant = eff_params.get("seed", eff_params.get("game_seed", 0))
		eff_seed = int(raw_s) if (raw_s is int or raw_s is float) else int(RngUtils.stable_hash(str(raw_s)))
	else:
		eff_season = int(params_or_season)
		eff_seed = (
			int(seed_value)
			if (seed_value is int or seed_value is float)
			else int(RngUtils.stable_hash(str(seed_value)))
		)
		eff_params = arc_params
	return _ArcEngine.seed_arc_for(db, gd, eff_season, eff_seed, eff_params)


# --- Formula A: Hash-Based Cadence Phase (Zero Slot Dependency, Zero `last_eval_season`) ----------


## Immutable hash-based Formula A cadence phase for [param pid].
## 100% invariant across `WorldDB.from_dict()`, S11 compaction, small worlds, and GDScript/native.
static func agent_phase_id(pid: String) -> int:
	var cached: Variant = _phase_id_cache.get(pid, null)
	if cached != null:
		return int(cached)
	if _phase_prefix_hash < 0:
		_phase_prefix_hash = RngUtils.stable_hash("agency_phase:")
	var h: int = int(RngUtils.stable_hash_continue(_phase_prefix_hash, pid) & 0x7fffffff)
	if _phase_id_cache.size() < _MAX_PHASE_CACHE:
		_phase_id_cache[pid] = h
	return h


## Formula A: returns `true` when cultivator [param p] at effective [param tier] is due for
## evaluation at [param abs_season], or was promoted on [param abs_season].
## Clamps invalid cadences `<= 0` safely to `1`. Never persists or reads `last_eval_season`.
static func should_eval_agent(
	p: Dictionary, tier: int, abs_season: int, cadences: Dictionary = {}
) -> bool:
	var t_clamped: int = clampi(tier, 0, 2)
	var t_key: String = str(t_clamped)
	var def_cad: int = int(DEFAULT_CADENCES.get(t_key, 10))
	var raw_cad: Variant = def_cad
	if cadences.has(t_key):
		raw_cad = cadences[t_key]
	elif cadences.has(t_clamped):
		raw_cad = cadences[t_clamped]
	var cad: int = maxi(1, int(raw_cad))

	var agent_v: Variant = p.get("agent", null)
	if agent_v is Dictionary and int((agent_v as Dictionary).get("promoted_season", -1)) == abs_season:
		return true

	var pid: String = str(p.get("id", ""))
	return posmod(abs_season + agent_phase_id(pid), cad) == 0


# --- Formula E & Formula I: Derived Tier Floor, Sticky Promotion & 80-Season Soft Demotion --------


## Normalizes a raw `sect_rank` string against canonical senior/core rank aliases.
static func normalize_rank(raw_rank: String, cfg: Dictionary = {}) -> String:
	var clean: String = raw_rank.strip_edges().to_lower()
	if clean == "":
		return ""
	var aliases_v: Variant = cfg.get("senior_rank_aliases", null)
	if aliases_v is Dictionary and (aliases_v as Dictionary).has(clean):
		return str((aliases_v as Dictionary)[clean]).strip_edges().to_lower()
	if _DEFAULT_RANK_ALIASES.has(clean):
		return str(_DEFAULT_RANK_ALIASES[clean])
	return clean


## Formula I: returns `true` iff [param winner_pre_chance] qualifies for an underdog upset
## promotion (`winner_pre_chance < upset_chance_threshold`, default `0.35`, distinct from
## `WorldTicker.duel_is_underdog()`'s `< 0.50` trait helper).
static func is_upset_promotion(winner_pre_chance: float, cfg: Dictionary = {}) -> bool:
	var threshold: float = float(cfg.get("upset_chance_threshold", DEFAULT_UPSET_THRESHOLD))
	return winner_pre_chance < threshold


## Precomputes O(1) Formula E & Mortal-Play Protection lookup sets ONCE per season from live
## [param db] and [param gd] without mutating any record or consulting `observer_watched`.
static func build_tier_context(
	db: WorldDB, gd: GameData, abs_season: int, cfg: Dictionary = {}, ctx: Dictionary = {}, fast_native_ties: bool = false
) -> Dictionary:
	var featured_cast_set: Dictionary = {}
	var active_arc_pids: Dictionary = {}
	var active_prodigy_pids: Dictionary = {}
	var top50_rating_pids: Dictionary = {}
	var unique_relic_holders: Dictionary = {}
	var strong_tie_pids: Dictionary = {}
	var tie_flags_by_pid: Dictionary = {}
	var feud_pids: Dictionary = {}
	var feud_pair_set: Dictionary = {}
	var mortal_player_tie_pids: Dictionary = {}
	var mortal_relocation_protected: Dictionary = {}

	var senior_rank_set: Dictionary
	var rank_aliases: Dictionary
	if not _last_compiled_ambs.is_empty() and is_same(cfg, _last_compiled_cfg_ref) and _last_compiled_ambs.has("senior_rank_set"):
		senior_rank_set = _last_compiled_ambs["senior_rank_set"] as Dictionary
		rank_aliases = _last_compiled_ambs["rank_aliases"] as Dictionary
	else:
		senior_rank_set = _build_senior_rank_set(cfg)
		rank_aliases = _build_rank_alias_map(cfg)
	var reveal_att: int = int(cfg.get("ambition_reveal_attitude", DEFAULT_AMBITION_REVEAL_ATTITUDE))

	var out: Dictionary = {
		"featured_cast_set": featured_cast_set,
		"active_arc_pids": active_arc_pids,
		"active_prodigy_pids": active_prodigy_pids,
		"top50_rating_pids": top50_rating_pids,
		"unique_relic_holders": unique_relic_holders,
		"strong_tie_pids": strong_tie_pids,
		"tie_flags_by_pid": tie_flags_by_pid,
		"feud_pids": feud_pids,
		"feud_pair_set": feud_pair_set,
		"mortal_player_id": "",
		"mortal_player_tie_pids": mortal_player_tie_pids,
		"mortal_relocation_protected": mortal_relocation_protected,
		"senior_rank_set": senior_rank_set,
		"rank_aliases": rank_aliases,
		"reveal_att": reveal_att,
		"is_embodied": false,
	}
	if db == null:
		return out

	var world_tbl: Dictionary = db.table_view("world")
	var people_tbl: Dictionary = db.table_view("people")

	# 1. Featured cast roster (CastLifeEngine._featured_roster(doc, st)), cached per db_id + arrived_featured state.
	var db_id_tc: int = db.get_instance_id()
	var cast_doc: Dictionary = gd.cast_life_events() if gd != null else {}
	var cast_st_v: Variant = world_tbl.get(_CastLifeEngine.WORLD_STATE_ID, null)
	var cast_st: Dictionary = cast_st_v as Dictionary if cast_st_v is Dictionary else {}
	var arr_feat_v: Variant = cast_st.get("arrived_featured", null)
	var arr_feat_len: int = (arr_feat_v as Array).size() if arr_feat_v is Array else 0
	var arr_feat_last: String = (
		str((arr_feat_v as Array)[arr_feat_len - 1])
		if arr_feat_len > 0
		else ""
	)
	var db_c: Dictionary
	var db_c_v: Variant = _db_caches.get(db_id_tc, null)
	if db_c_v is Dictionary:
		db_c = db_c_v as Dictionary
	else:
		db_c = {}
		_db_caches[db_id_tc] = db_c
	if (
		db_c.has("featured_cast_set")
		and is_same(db_c.get("featured_cast_doc", null), cast_doc)
		and int(db_c.get("featured_arr_len", -1)) == arr_feat_len
		and str(db_c.get("featured_arr_last", "")) == arr_feat_last
	):
		var cached_fc: Dictionary = db_c["featured_cast_set"] as Dictionary
		featured_cast_set = cached_fc if fast_native_ties else cached_fc.duplicate(false)
		out["featured_cast_set"] = featured_cast_set
	else:
		var built_fc: Dictionary = {}
		var base_fc_v: Variant = cast_doc.get("featured_cast", null)
		if base_fc_v is Array:
			for raw_ck in base_fc_v as Array:
				var ck: String = raw_ck as String if raw_ck is String else str(raw_ck)
				ck = ck.strip_edges()
				if ck != "":
					built_fc[ck] = true
		if arr_feat_v is Array:
			for raw_ck in arr_feat_v as Array:
				var ck: String = raw_ck as String if raw_ck is String else str(raw_ck)
				ck = ck.strip_edges()
				if ck != "":
					built_fc[ck] = true
		db_c["featured_cast_doc"] = cast_doc
		db_c["featured_arr_len"] = arr_feat_len
		db_c["featured_arr_last"] = arr_feat_last
		db_c["featured_cast_set"] = built_fc
		featured_cast_set = built_fc if fast_native_ties else built_fc.duplicate(false)
		out["featured_cast_set"] = featured_cast_set

	# 2. Active Emergent Arc participants (world:w_npc_arcs.active).
	var arcs_v: Variant = world_tbl.get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if arcs_v is Dictionary:
		var active_v: Variant = (arcs_v as Dictionary).get("active", null)
		if active_v is Array:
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
							active_arc_pids[rp] = true
				elif roles_v is Array:
					for raw_rp in roles_v as Array:
						var rp: String = str(raw_rp).strip_edges()
						if rp != "":
							active_arc_pids[rp] = true

	# 3. Active prodigy_wave prodigy_ids (zero-copy direct read from world:w_evergreen_cycles).
	var cyc_st_v: Variant = world_tbl.get(_EvergreenWorldCycles.WORLD_STATE_ID, null)
	if cyc_st_v is Dictionary:
		var raw_cyc_arr_v: Variant = (cyc_st_v as Dictionary).get("active_cycles", null)
		if raw_cyc_arr_v is Array:
			for raw_cyc in raw_cyc_arr_v as Array:
				if not (raw_cyc is Dictionary):
					continue
				var cyc: Dictionary = raw_cyc as Dictionary
				var exp_s: int = int(cyc.get("expires_season", -1))
				if abs_season >= 0 and exp_s >= 0 and abs_season >= exp_s:
					continue
				if (
					str(cyc.get("cycle_id", "")) != _EvergreenWorldCycles.CYCLE_PRODIGY_WAVE
					and str(cyc.get("kind", "")) != _EvergreenWorldCycles.CYCLE_PRODIGY_WAVE
				):
					continue
				var pids_v: Variant = cyc.get("prodigy_ids", null)
				if pids_v is Array:
					for raw_pp in pids_v as Array:
						var pp: String = str(raw_pp).strip_edges()
						if pp != "":
							active_prodigy_pids[pp] = true

	# 4. Top-50 living rated cultivators from RatingService.TABLE (O(dirty) watermarked cache via
	#    RatingService when wired; O(N) bounded insertion fallback when standalone without RatingService).
	var ratings_obj_tc: Variant = ctx.get("ratings", null)
	if ratings_obj_tc is RatingService:
		var top50_fast: Dictionary = (ratings_obj_tc as RatingService).top50_living_pids(TOP_RATING_FLOOR_CUTOFF)
		top50_rating_pids = top50_fast if fast_native_ties else top50_fast.duplicate(false)
		out["top50_rating_pids"] = top50_rating_pids
	else:
		var ratings_tbl: Dictionary = db.table_view(RatingService.TABLE)
		if not ratings_tbl.is_empty():
			var top_pids: Array[String] = []
			var top_rated := PackedByteArray()
			var top_scores := PackedFloat64Array()
			var cur_top_n: int = 0
			var min_rated: int = 0
			var min_score: float = -1.0e20
			var min_pid: String = ""
			for raw_rid in ratings_tbl:
				var rrec_v: Variant = ratings_tbl[raw_rid]
				if not (rrec_v is Dictionary):
					continue
				var rrec: Dictionary = rrec_v as Dictionary
				var st_v: Variant = rrec.get("state", "")
				if st_v == RatingService.GONE:
					continue
				var rpid: String = raw_rid as String if raw_rid is String else str(rrec.get("id", raw_rid))
				var prec_v: Variant = people_tbl.get(rpid, null)
				if not (prec_v is Dictionary):
					continue
				var prec: Dictionary = prec_v as Dictionary
				if prec.get("alive") != true or prec.get("is_beast") == true:
					continue
				var r_flag: int = 1 if st_v == RatingService.RATED else 0
				var score: float = float(rrec.get("base", 0.0)) + float(rrec.get("offset", 0.0))
				if cur_top_n == TOP_RATING_FLOOR_CUTOFF:
					if r_flag < min_rated:
						continue
					if r_flag == min_rated:
						if score < min_score and not is_equal_approx(score, min_score):
							continue
						if is_equal_approx(score, min_score) and rpid >= min_pid:
							continue
				var ins: int = cur_top_n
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
				if cur_top_n < TOP_RATING_FLOOR_CUTOFF:
					top_pids.insert(ins, rpid)
					top_rated.insert(ins, r_flag)
					top_scores.insert(ins, score)
					cur_top_n += 1
				else:
					for mv in range(cur_top_n - 1, ins, -1):
						top_pids[mv] = top_pids[mv - 1]
						top_rated[mv] = top_rated[mv - 1]
						top_scores[mv] = top_scores[mv - 1]
					top_pids[ins] = rpid
					top_rated[ins] = r_flag
					top_scores[ins] = score
				if cur_top_n == TOP_RATING_FLOOR_CUTOFF:
					var last_i: int = TOP_RATING_FLOOR_CUTOFF - 1
					min_rated = top_rated[last_i]
					min_score = top_scores[last_i]
					min_pid = top_pids[last_i]
			for i in cur_top_n:
				top50_rating_pids[top_pids[i]] = true

	# 5. Unique / legendary relic holders (O(1) zero-copy view from WorldDB's incremental `_relic_owner_pids`).
	var relic_owners_v: Dictionary = db.relic_owner_pids_view()
	if fast_native_ties:
		unique_relic_holders = relic_owners_v
		out["unique_relic_holders"] = unique_relic_holders
	else:
		for raw_oid in relic_owners_v:
			unique_relic_holders[raw_oid] = true

	# 6. Embodied mortal-play player detection (strictly false when player == null / Observer Mode).
	var pl_id: String = ""
	if not bool(ctx.get("is_observer_mode", false)):
		pl_id = str(ctx.get("player_id", "")).strip_edges()
		if pl_id == "":
			pl_id = db.player_id()
		if pl_id != "":
			var pl_rec_v: Variant = people_tbl.get(pl_id, null)
			if not (pl_rec_v is Dictionary) or not bool((pl_rec_v as Dictionary).get("alive", false)):
				pl_id = ""
	out["mortal_player_id"] = pl_id
	out["is_embodied"] = pl_id != ""

	# 7. Incremental Agency Tie Index (O(k_hostile_soft + deg(player)) instead of scanning all ~7,625 ties).
	var rate_rival: int = 0
	var rate_enmity: int = 0
	var has_tie_rates: bool = false
	if gd != null and Ties.enabled(gd):
		var ties_cfg: Dictionary = Ties.cfg(gd)
		var rate_v: Variant = ties_cfg.get("rate", null)
		if rate_v is Dictionary:
			var rd: Dictionary = rate_v as Dictionary
			rate_rival = int(rd.get("rival", 0))
			rate_enmity = int(rd.get("enmity", 0))
			has_tie_rates = true
	out["_rate_rival"] = rate_rival
	out["_rate_enmity"] = rate_enmity
	out["_has_tie_rates"] = has_tie_rates

	if not (fast_native_ties and db.is_agency_native_ready()):
		db.ensure_agency_tie_index()
		var tie_idx_view: Dictionary = db.agency_tie_index_view()
		feud_pids = tie_idx_view["feud_pids"] as Dictionary
		feud_pair_set = tie_idx_view["feud_pair_set"] as Dictionary
		out["feud_pids"] = feud_pids
		out["feud_pair_set"] = feud_pair_set

		var hostile_soft_tbl: Dictionary = tie_idx_view["hostile_soft"] as Dictionary
		if fast_native_ties:
			# Zero-copy native fast path: avoid duplicating 2,500-key static tie Dictionaries every season.
			out["strong_tie_pids"] = tie_idx_view["strong_static"] as Dictionary
			out["tie_flags_by_pid"] = tie_idx_view["static_mask"] as Dictionary
			out["_slot_tie_static_mask"] = db.ensure_agency_slot_tie_static_mask()
			out["_hostile_soft_slots"] = db.collect_live_hostile_soft_slots(abs_season, rate_rival, rate_enmity, has_tie_rates)
		else:
			strong_tie_pids = (tie_idx_view["strong_static"] as Dictionary).duplicate(false)
			tie_flags_by_pid = (tie_idx_view["static_mask"] as Dictionary).duplicate(false)
			out["strong_tie_pids"] = strong_tie_pids
			out["tie_flags_by_pid"] = tie_flags_by_pid
			if not hostile_soft_tbl.is_empty():
				for raw_t in hostile_soft_tbl.values():
					if not (raw_t is Dictionary):
						continue
					var t: Dictionary = raw_t as Dictionary
					var a_v: Variant = t.get("a", "")
					var b_v: Variant = t.get("b", "")
					var a_id: String = a_v as String if a_v is String else str(a_v).strip_edges()
					var b_id: String = b_v as String if b_v is String else str(b_v).strip_edges()
					if a_id == "" or b_id == "":
						continue
					var has_live_hostile_soft: bool = false
					var soft_v: Variant = t.get("soft", null)
					if soft_v is Dictionary and not (soft_v as Dictionary).is_empty():
						var soft: Dictionary = soft_v as Dictionary
						var sk_v: Variant = soft.get("kind", "")
						if sk_v == "rival":
							var s_cur: int = int(soft.get("s", 0))
							if has_tie_rates:
								s_cur -= rate_rival * maxi(0, abs_season - int(soft.get("set", abs_season)))
							has_live_hostile_soft = s_cur > 0
						elif sk_v == "enmity":
							var dir_v: Variant = soft.get("dir", null)
							if dir_v is Dictionary:
								for raw_part in (dir_v as Dictionary).values():
									if raw_part is Dictionary and not (raw_part as Dictionary).is_empty():
										var part: Dictionary = raw_part as Dictionary
										var s_val: int = int(part.get("s", 0))
										if has_tie_rates:
											s_val -= rate_enmity * maxi(0, abs_season - int(part.get("set", abs_season)))
										if s_val > 0:
											has_live_hostile_soft = true
											break
							else:
								var s_cur_e: int = int(soft.get("s", 0))
								if has_tie_rates:
									s_cur_e -= rate_enmity * maxi(0, abs_season - int(soft.get("set", abs_season)))
								has_live_hostile_soft = s_cur_e > 0
					if has_live_hostile_soft:
						strong_tie_pids[a_id] = true
						strong_tie_pids[b_id] = true
						tie_flags_by_pid[a_id] = int(tie_flags_by_pid.get(a_id, 0)) | 2
						tie_flags_by_pid[b_id] = int(tie_flags_by_pid.get(b_id, 0)) | 2

	if pl_id != "":
		for raw_pt in db.ties_of_any(pl_id):
			if not (raw_pt is Dictionary):
				continue
			var pt: Dictionary = raw_pt as Dictionary
			var pa_v: Variant = pt.get("a", "")
			var pb_v: Variant = pt.get("b", "")
			var pa_id: String = pa_v as String if pa_v is String else str(pa_v).strip_edges()
			var pb_id: String = pb_v as String if pb_v is String else str(pb_v).strip_edges()
			if pa_id == "" or pb_id == "":
				continue
			var other_id: String = pb_id if pa_id == pl_id else pa_id
			var p_strong_mortal: bool = false
			var fv_m: Variant = pt.get("feud", null)
			if (fv_m is Dictionary and not (fv_m as Dictionary).is_empty()) or (fv_m is bool and bool(fv_m)):
				p_strong_mortal = true
			else:
				var pin_m_v: Variant = pt.get("pin", null)
				if pin_m_v is Dictionary and not (pin_m_v as Dictionary).is_empty():
					var pin_m: Dictionary = pin_m_v as Dictionary
					if (
						pin_m.get("dao_lu") == true
						or pin_m.get("ket_nghia") == true
						or pin_m.get("companion") == true
						or pin_m.get("kin") == true
					):
						p_strong_mortal = true
					elif pin_m.has("su_do"):
						var sdm_v: Variant = pin_m["su_do"]
						if (sdm_v is String and (sdm_v as String) != "") or (sdm_v != null and str(sdm_v).strip_edges() != ""):
							p_strong_mortal = true
			if p_strong_mortal:
				mortal_player_tie_pids[other_id] = true
				mortal_relocation_protected[other_id] = true

	# 8. Mortal-Play relocation protection: active/accepted quests & active event stories.
	if pl_id != "":
		var quests_tbl: Dictionary = db.table_view("quests")
		for raw_q in quests_tbl.values():
			if not (raw_q is Dictionary):
				continue
			var q: Dictionary = raw_q as Dictionary
			var q_state: String = str(q.get("state", q.get("status", ""))).strip_edges().to_lower()
			if not _ACTIVE_QUEST_STATES.has(q_state):
				continue
			var q_pl: String = str(q.get("player_id", "")).strip_edges()
			if q_pl != "" and q_pl != pl_id:
				continue
			_collect_quest_npc_ids(q, people_tbl, mortal_relocation_protected)

		var stories_tbl: Dictionary = db.table_view("event_stories")
		for raw_st in stories_tbl.values():
			if not (raw_st is Dictionary):
				continue
			var st: Dictionary = raw_st as Dictionary
			if str(st.get("status", "")).strip_edges().to_lower() != "active":
				continue
			_collect_story_npc_ids(st, people_tbl, mortal_relocation_protected)

	return out


## Formula E: computes the structural `derived_floor(p)` (`0`, `1`, or `2`) for cultivator [param p].
## NEVER reads `observer_watched`, `divine_touched`, or UI `outliner_pins`.
## Uses prebuilt [param tier_ctx] in O(1) during `tick_season()`, or evaluates directly against
## [param db] & [param gd] when called standalone in unit tests.
static func derived_floor(
	p: Dictionary,
	db: WorldDB = null,
	gd: GameData = null,
	abs_season: int = 0,
	tier_ctx: Dictionary = {},
	cfg: Dictionary = {}
) -> int:
	if p.is_empty():
		return 2
	var eff_cfg: Dictionary = _resolve_cfg(gd, cfg)
	var pid: String = str(p.get("id", "")).strip_edges()
	var cast_key: String = str(p.get("cast_key", "")).strip_edges()
	var realm_idx: int = int(p.get("realm_index", 0))
	var raw_rank: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
	var rank_aliases: Dictionary = (
		tier_ctx["rank_aliases"] as Dictionary
		if tier_ctx.has("rank_aliases")
		else _build_rank_alias_map(eff_cfg)
	)
	var norm_rank: String = str(rank_aliases.get(raw_rank, raw_rank))
	var agent_v: Variant = p.get("agent", null)
	var arc_id: String = str((agent_v as Dictionary).get("arc_id", "")).strip_edges() if agent_v is Dictionary else ""

	var has_ctx: bool = not tier_ctx.is_empty()

	# --- Tier 0 predicates ---
	if realm_idx >= 3 or norm_rank == "tong_chu" or arc_id != "" or bool(p.get("prior_player", false)):
		return 0
	if bool(p.get("evergreen_prodigy", false)):
		return 0

	if has_ctx:
		if cast_key != "" and (tier_ctx["featured_cast_set"] as Dictionary).has(cast_key):
			return 0
		if pid != "" and (tier_ctx["active_arc_pids"] as Dictionary).has(pid):
			return 0
		if pid != "" and (tier_ctx["active_prodigy_pids"] as Dictionary).has(pid):
			return 0
	else:
		if cast_key != "" and _is_featured_cast_direct(db, gd, cast_key):
			return 0
		if pid != "" and _is_active_arc_pid_direct(db, pid):
			return 0
		if pid != "" and _is_active_prodigy_direct(db, pid, abs_season):
			return 0

	# --- Tier 1 predicates ---
	if cast_key != "" or realm_idx >= 2:
		return 1
	var senior_ranks: Dictionary = (
		tier_ctx["senior_rank_set"] as Dictionary
		if tier_ctx.has("senior_rank_set")
		else _build_senior_rank_set(eff_cfg)
	)
	if senior_ranks.has(norm_rank) or senior_ranks.has(raw_rank):
		return 1

	if has_ctx:
		if pid != "" and (tier_ctx["top50_rating_pids"] as Dictionary).has(pid):
			return 1
		if pid != "" and (tier_ctx["unique_relic_holders"] as Dictionary).has(pid):
			return 1
		if pid != "" and (tier_ctx["strong_tie_pids"] as Dictionary).has(pid):
			return 1
		if bool(tier_ctx.get("is_embodied", false)):
			var reveal_att: int = int(tier_ctx.get("reveal_att", DEFAULT_AMBITION_REVEAL_ATTITUDE))
			if int(p.get("attitude", 0)) >= reveal_att:
				return 1
			if pid != "" and (tier_ctx["mortal_player_tie_pids"] as Dictionary).has(pid):
				return 1
	else:
		if pid != "" and _is_top50_rated_direct(db, pid):
			return 1
		if pid != "" and _holds_unique_relic_direct(db, pid):
			return 1
		if pid != "" and _has_strong_tie_direct(db, gd, pid, abs_season):
			return 1
		if _has_strong_mortal_player_tie_direct(db, p, eff_cfg):
			return 1

	return 2


## Formula E: effective tier is `min(derived_floor(p), sticky_tier)`.
static func effective_tier(p: Dictionary, floor_tier: int) -> int:
	var agent_v: Variant = p.get("agent", null)
	var sticky: int = clampi(int((agent_v as Dictionary).get("sticky_tier", 2)), 0, 2) if agent_v is Dictionary else 2
	return mini(clampi(floor_tier, 0, 2), sticky)


## Formula E: returns `true` when a sticky-promoted agent has been idle for `>= demote_idle_seasons`
## (`80`) without notable milestones and its `sticky_tier` sits strictly above `derived_floor(p)`.
static func should_demote(
	p: Dictionary, floor_tier: int, abs_season: int, cfg: Dictionary = {}
) -> bool:
	var agent_v: Variant = p.get("agent", null)
	if not (agent_v is Dictionary):
		return false
	var agent: Dictionary = agent_v as Dictionary
	var sticky: int = clampi(int(agent.get("sticky_tier", 2)), 0, 2)
	var floor_c: int = clampi(floor_tier, 0, 2)
	if sticky >= 2 or sticky >= floor_c:
		return false
	var last_notable: int = int(agent.get("last_notable_season", -1))
	if last_notable < 0:
		return false
	var idle_seasons: int = maxi(1, int(cfg.get("demote_idle_seasons", DEFAULT_DEMOTE_IDLE_SEASONS)))
	return (abs_season - last_notable) >= idle_seasons


## Immediate event-driven upward promotion (`Tier 2 -> 1 -> 0`): lowers `sticky_tier` to
## `min(cur_sticky, target_tier)`, stamps `promoted_season` & `last_notable_season` to [param abs_season],
## and optionally marks `has_ledger_or_biography_milestone = true`.
static func promote_agent(
	db: WorldDB, pid: String, target_tier: int, abs_season: int, mark_milestone: bool = true
) -> bool:
	if db == null or pid == "":
		return false
	var raw_p: Variant = db.table_view("people").get(pid, null)
	if not (raw_p is Dictionary):
		return false
	var p_ro: Dictionary = raw_p as Dictionary
	if not _is_eligible_cultivator(p_ro):
		return false

	var clamped_target: int = clampi(target_tier, 0, 2)
	var agent_v: Variant = p_ro.get("agent", null)
	var agent: Dictionary = (agent_v as Dictionary).duplicate(false) if agent_v is Dictionary else {}
	var cur_sticky: int = clampi(int(agent.get("sticky_tier", 2)), 0, 2)
	var new_sticky: int = mini(cur_sticky, clamped_target)
	agent["sticky_tier"] = new_sticky
	agent["tier"] = mini(clampi(int(agent.get("tier", 2)), 0, 2), new_sticky)
	agent["promoted_season"] = abs_season
	agent["last_notable_season"] = abs_season
	if not agent.has("state") or str(agent.get("state", "")) == "":
		agent["state"] = STATE_IDLE
	agent.erase("last_eval_season")
	return db.set_person_agent_raw(pid, agent, mark_milestone)


## Returns `true` when [param p] is protected from off-map relocation ambitions in embodied mortal play
## (bound to an active player quest, active story, or strong mortal player tie).
## Strictly `false` when `player == null` (Observer Mode).
static func is_mortal_relocation_protected(
	p: Dictionary, db: WorldDB = null, tier_ctx: Dictionary = {}, cfg: Dictionary = {}
) -> bool:
	if p.is_empty():
		return false
	var pid: String = str(p.get("id", "")).strip_edges()
	if not tier_ctx.is_empty():
		if not bool(tier_ctx.get("is_embodied", false)):
			return false
		var reveal_att: int = int(tier_ctx.get("reveal_att", DEFAULT_AMBITION_REVEAL_ATTITUDE))
		if int(p.get("attitude", 0)) >= reveal_att:
			return true
		return pid != "" and (tier_ctx["mortal_relocation_protected"] as Dictionary).has(pid)

	if db == null:
		return false
	var pl_id: String = db.player_id()
	if pl_id == "":
		return false
	var pl_rec: Variant = db.table_view("people").get(pl_id, null)
	if not (pl_rec is Dictionary) or not bool((pl_rec as Dictionary).get("alive", false)):
		return false
	if _has_strong_mortal_player_tie_direct(db, p, cfg):
		return true
	if pid == "":
		return false
	var prot: Dictionary = {}
	var people_tbl: Dictionary = db.table_view("people")
	for raw_q in db.table_view("quests").values():
		if raw_q is Dictionary:
			var q: Dictionary = raw_q as Dictionary
			var qs: String = str(q.get("state", q.get("status", ""))).strip_edges().to_lower()
			if _ACTIVE_QUEST_STATES.has(qs):
				var qpl: String = str(q.get("player_id", "")).strip_edges()
				if qpl == "" or qpl == pl_id:
					_collect_quest_npc_ids(q, people_tbl, prot)
					if prot.has(pid):
						return true
	for raw_st in db.table_view("event_stories").values():
		if raw_st is Dictionary and str((raw_st as Dictionary).get("status", "")).strip_edges().to_lower() == "active":
			_collect_story_npc_ids(raw_st as Dictionary, people_tbl, prot)
			if prot.has(pid):
				return true
	return false


# --- Formula B & Formula K: Ambition Scoring, Weighted Roulette & Migration / Admission -----------


## Scores all ambitions from [param cfg] (including `cultivate_diligently`) via Formula B in canonical
## sorted ID order, matching live `_score_and_select_ambition_fast` parity.
## Returns `{goal_id: float_weight}` with every component clamped per `formula_b` bounds.
static func score_ambitions(
	p: Dictionary,
	tier: int,
	abs_season: int,
	snap: Dictionary,
	cfg: Dictionary = {},
	db: WorldDB = null,
	tier_ctx: Dictionary = {},
	local_only: bool = false,
	block_travel_when_reloc_protected: bool = false
) -> Dictionary:
	var scores: Dictionary = {}
	if p.is_empty() or cfg.is_empty():
		return scores
	var ambs_v: Variant = cfg.get("ambitions", null)
	if not (ambs_v is Array):
		return scores

	var fb_v: Variant = cfg.get("formula_b", null)
	var fb: Dictionary = fb_v as Dictionary if fb_v is Dictionary else {}
	var tb_min: float = float(fb.get("trait_bias_min", -0.8))
	var tb_max: float = float(fb.get("trait_bias_max", 2.0))
	var tp_min: float = float(fb.get("tie_pressure_min", 0.0))
	var tp_max: float = float(fb.get("tie_pressure_max", 3.0))
	var wp_min: float = float(fb.get("world_pull_min", 0.0))
	var wp_max: float = float(fb.get("world_pull_max", 2.5))

	var t_clamped: int = clampi(tier, 0, 2)
	var t_key: String = str(t_clamped)
	var realm_idx: int = int(p.get("realm_index", 0))
	var sect_id: String = str(p.get("sect_id", "")).strip_edges()
	var pid: String = str(p.get("id", "")).strip_edges()

	var agent_v: Variant = p.get("agent", null)
	var cooldowns: Dictionary = (
		(agent_v as Dictionary).get("goal_cooldowns", {}) as Dictionary
		if agent_v is Dictionary and (agent_v as Dictionary).get("goal_cooldowns", null) is Dictionary
		else {}
	)
	var reloc_protected: bool = is_mortal_relocation_protected(p, db, tier_ctx, cfg)
	var traits: Array[String] = _extract_trait_ids(p)
	var tie_mask: int = _tie_mask_for_person(p, pid, db, tier_ctx)
	var injured: bool = int(p.get("injured_seasons", 0)) > 0 or bool(p.get("injured_this_season", false))
	var pull_cfg := {"max_pull": wp_max}

	# Collect & sort all ambition defs (including cultivate_diligently) by canonical ID order.
	var ordered: Array[Dictionary] = []
	for raw_amb in ambs_v as Array:
		if not (raw_amb is Dictionary):
			continue
		var amb: Dictionary = raw_amb as Dictionary
		var gid: String = str(amb.get("id", "")).strip_edges()
		if gid == "":
			continue
		ordered.append(amb)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))

	for amb in ordered:
		var gid: String = str(amb["id"])
		var base_w: float = float(amb.get("base_weight", 0.0))
		if base_w <= 0.0:
			scores[gid] = 0.0
			continue

		# Cooldown gate (Formula J).
		if cooldowns.has(gid) and abs_season < int(cooldowns[gid]):
			scores[gid] = 0.0
			continue

		# Realm & travel & mortal relocation gates.
		var r_min: int = int(amb.get("realm_min", 0))
		var r_max: int = int(amb.get("realm_max", 4))
		if realm_idx < r_min or realm_idx > r_max:
			scores[gid] = 0.0
			continue
		if local_only and bool(amb.get("requires_travel", false)):
			scores[gid] = 0.0
			continue
		var is_reloc: bool = bool(amb.get("is_relocation", false)) or _RELOCATION_GOAL_IDS.has(gid)
		if reloc_protected and (is_reloc or (block_travel_when_reloc_protected and bool(amb.get("requires_travel", false)))):
			scores[gid] = 0.0
			continue

		var tg_v: Variant = amb.get("tier_gates", null)
		var tier_gate: float = 1.0
		if tg_v is Dictionary:
			var tg: Dictionary = tg_v as Dictionary
			if tg.has(t_key):
				tier_gate = float(tg[t_key])
			elif tg.has(t_clamped):
				tier_gate = float(tg[t_clamped])
		if tier_gate <= 0.0:
			scores[gid] = 0.0
			continue

		# World-target eligibility checks (mirroring live _score_and_select_ambition_fast parity).
		var p_for_pull: Dictionary = p
		if gid == "trade_or_auction" and db != null and pid != "" and bool(snap.get("_has_mkts", false)):
			var live_lt: float = db.peek_purse(pid)
			var raw_lt: float = float(p["linh_thach"]) if p.has("linh_thach") else 0.0
			if (live_lt >= 200.0) != (raw_lt >= 200.0):
				p_for_pull = p.duplicate(false)
				p_for_pull["linh_thach"] = live_lt
		var wp: float = clampf(_NpcWorldPull.score_pull(p_for_pull, gid, snap, pull_cfg), wp_min, wp_max)
		var tp: float = clampf(_compute_tie_pressure(gid, tie_mask, realm_idx, injured), tp_min, tp_max)
		if gid == "serve_sect" and sect_id == "":
			scores[gid] = 0.0
			continue
		if gid == "explore_secret_realm" and not bool(snap.get("_has_srs", false)):
			scores[gid] = 0.0
			continue
		if gid == "seek_treasure" and not bool(snap.get("_has_relics", false)) and not bool(snap.get("_has_srs", false)):
			scores[gid] = 0.0
			continue
		if gid == "flee_danger" and wp <= 0.0 and tp <= 0.0:
			scores[gid] = 0.0
			continue
		if gid == "hunt_rival" and tp <= 0.0 and wp <= 0.0:
			scores[gid] = 0.0
			continue

		# Trait + realm/life-stage + away-from-HQ bias clamped to [tb_min, tb_max], plus bounded memory bias.
		var tb_raw: float = _compute_trait_and_stage_bias(p, amb, traits, realm_idx, snap)
		var tb: float = clampf(tb_raw, tb_min, tb_max)
		var mb: float = _NpcMemories.memory_bias(p, gid) if p.has("memories") else 0.0

		var mult: float = maxf(0.0, 1.0 + tb + mb + tp + wp)
		scores[gid] = base_w * mult * tier_gate

	return scores


## Selects an ambition via deterministic weighted roulette over [param scores] using a local
## [RandomNumberGenerator] seeded strictly by `RngUtils.stable_hash("agency:%s:%d:%s:goal")`.
## Falls back deterministically to `"cultivate_diligently"` when all weights are `<= 0.0`.
## Pass `include_fallback = true` to include `"cultivate_diligently"` in the weighted roulette
## (mirroring the live seasonal tick when its weight is positive).
static func select_ambition(
	scores: Dictionary,
	pid: String,
	abs_season: int,
	game_seed: int,
	rng_out: RandomNumberGenerator = null,
	include_fallback: bool = false
) -> String:
	var keys: Array[String] = []
	for raw_k in scores:
		var ks: String = str(raw_k)
		if (include_fallback or ks != GOAL_CULTIVATE_DILIGENTLY) and float(scores[raw_k]) > 0.0:
			keys.append(ks)
	if keys.is_empty():
		return GOAL_CULTIVATE_DILIGENTLY
	keys.sort()

	var total_w: float = 0.0
	for k in keys:
		total_w += float(scores[k])
	if total_w <= 0.0:
		return GOAL_CULTIVATE_DILIGENTLY

	var rng: RandomNumberGenerator = rng_out if rng_out != null else RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("agency:%s:%d:%s:goal" % [str(game_seed), abs_season, pid])
	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	for k in keys:
		acc += float(scores[k])
		if roll < acc:
			return k
	return keys[keys.size() - 1]


## Formula K: migration probability `p_migrate` in `[0.0, 0.60]` (`0.0` for sect members,
## mortal-play relocation-protected NPCs, or non-improving destinations).
static func p_migrate(
	p: Dictionary,
	home_qi: float,
	dest_qi: float,
	relocation_protected: bool,
	cfg: Dictionary = {}
) -> float:
	if relocation_protected:
		return 0.0
	if str(p.get("sect_id", "")).strip_edges() != "":
		return 0.0
	if dest_qi <= home_qi:
		return 0.0
	var ms_v: Variant = cfg.get("migration_and_sect", null)
	var ms: Dictionary = ms_v as Dictionary if ms_v is Dictionary else {}
	var base_mig: float = float(ms.get("base_migrate", 0.25))
	var max_mig: float = float(ms.get("max_migrate_prob", 0.60))
	return clampf(base_mig * ((dest_qi / maxf(0.1, home_qi)) - 1.0) * _mobility_trait_mult(p), 0.0, max_mig)


## Formula K: sect admission probability `p_sect_admit` in `[0.05, 0.90]` derived from
## `TalentPlace.root_factor(gd, p)`, realm bonus, and sect-tier selectivity.
static func p_sect_admit(
	gd: GameData, p: Dictionary, sect_tier: String = "default", cfg: Dictionary = {}
) -> float:
	var ms_v: Variant = cfg.get("migration_and_sect", null)
	var ms: Dictionary = ms_v as Dictionary if ms_v is Dictionary else {}
	var base_admit: float = float(ms.get("base_admit", 0.30))
	var max_rq: float = float(ms.get("max_root_quality_bonus", 0.35))
	var max_rb: float = float(ms.get("max_realm_bonus", 0.25))
	var admit_min: float = float(ms.get("admit_min", 0.05))
	var admit_max: float = float(ms.get("admit_max", 0.90))
	var sel_v: Variant = ms.get("sect_selectivity", null)
	var sel_map: Dictionary = sel_v as Dictionary if sel_v is Dictionary else {}

	var rf: float = TalentPlace.root_factor(gd, p) if gd != null else 0.3
	var root_bonus: float = clampf(max_rq * (rf - 0.3) / 0.7, 0.0, max_rq)
	var realm_bonus: float = clampf(float(int(p.get("realm_index", 0))) * (max_rb / 4.0), 0.0, max_rb)
	var sel: float = float(sel_map.get(sect_tier, sel_map.get("default", 0.15)))
	return clampf(base_admit + root_bonus + realm_bonus - sel, admit_min, admit_max)


# --- Main S8.3 Seasonal Entry Point ---------------------------------------------------------------


## Executes one season of `S8.3` All-Agent NPC Agency on [param db]:
## 1. Prebuilds world-pull snapshot & O(1) Formula E / mortal-protection context ONCE.
## 2. Steps all in-transit travelers in `O(T_traveling)` via [NpcTravelResolver].
## 3. Evaluates due living cultivators in canonical sorted ID order (Formula A/B/E/J, soft demotion,
##    zero-byte idle Tier-2 omission, travel launch).
## 4. Resolves bounded co-location encounters via [NpcColocationResolver] and promotes upset winners.
##
## Consumes ZERO `session.rng` draws. Returns counts, emitted `event_ids`, and `timing` breakdown
## `{eval_ms, travel_ms, coloc_ms, arcs_ms, total_s8_3_ms}`.
static func tick_season(
	db: WorldDB,
	gd: GameData,
	abs_season: int,
	game_seed: int,
	ctx: Dictionary = {}
) -> Dictionary:
	var t_total0: int = Time.get_ticks_usec()
	var empty_timing := {
		"eval_ms": 0.0,
		"travel_ms": 0.0,
		"coloc_ms": 0.0,
		"arcs_ms": 0.0,
		"total_s8_3_ms": 0.0,
	}
	if db == null or gd == null:
		return {
			"eval_count": 0,
			"traveled_started": 0,
			"arrived_count": 0,
			"encounters": 0,
			"duels": 0,
			"deaths": 0,
			"event_ids": [],
			"timing": empty_timing,
		}

	var cfg: Dictionary = (
		ctx["cfg_override"] as Dictionary
		if ctx.has("cfg_override") and ctx["cfg_override"] is Dictionary and not (ctx["cfg_override"] as Dictionary).is_empty()
		else _resolve_cfg(gd, {})
	)
	if cfg.is_empty():
		return {
			"eval_count": 0,
			"traveled_started": 0,
			"arrived_count": 0,
			"encounters": 0,
			"duels": 0,
			"deaths": 0,
			"event_ids": [],
			"timing": empty_timing,
		}

	var cadences: Dictionary = (
		cfg["tier_cadence"] as Dictionary
		if cfg.get("tier_cadence", null) is Dictionary
		else DEFAULT_CADENCES
	)
	var cad_0: int = maxi(1, int(cadences.get("0", cadences.get(0, DEFAULT_CADENCES["0"]))))
	var cad_1: int = maxi(1, int(cadences.get("1", cadences.get(1, DEFAULT_CADENCES["1"]))))
	var cad_2: int = maxi(1, int(cadences.get("2", cadences.get(2, DEFAULT_CADENCES["2"]))))
	var demote_idle: int = maxi(1, int(cfg.get("demote_idle_seasons", DEFAULT_DEMOTE_IDLE_SEASONS)))
	var max_travel_seasons: int = maxi(1, int(cfg.get("max_npc_travel_seasons", DEFAULT_MAX_TRAVEL_SEASONS)))
	var compiled_ambs: Dictionary = _compile_ambitions_for_season(cfg)
	var amb_by_id: Dictionary = compiled_ambs["by_id"] as Dictionary

	# Step 1: Build O(1) world-pull snapshot, sync persistent C++ AgencyWorldState (when native),
	#         build Formula E / mortal-protection lookup sets, and fetch cached travel cost matrix.
	var t_snap0: int = Time.get_ticks_usec()
	var use_fast_native: bool = WorldSimBackend.is_native_available() and bool(compiled_ambs["all_canonical"]) and db.count("places") > 0
	var use_cached_native: bool = use_fast_native and WorldSimBackend.has_agency_cached_kernels()
	# Collect living non-beast non-player NPCs with non-empty `memories` so native eval skips them
	# and GDScript evaluates them with exact `NpcMemories.memory_bias()` (100% Native <-> GDScript parity).
	var memory_pids: Dictionary = {}
	if use_cached_native or use_fast_native:
		var liv_mem_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_pm in liv_mem_src:
			if raw_pm is Dictionary:
				var pm: Dictionary = raw_pm as Dictionary
				if pm.has("memories") and pm.get("alive") == true and pm.get("is_beast") != true and pm.get("is_player") != true:
					var mv: Variant = pm["memories"]
					if mv is Array and not (mv as Array).is_empty():
						var mpid_v: Variant = pm.get("id", null)
						if mpid_v is String and (mpid_v as String) != "":
							memory_pids[mpid_v as String] = true
	var snap: Dictionary = _NpcWorldPull.build_snapshot(db, gd, abs_season)
	if use_cached_native:
		var sr_sync: Dictionary = compiled_ambs["senior_rank_set"] as Dictionary
		var ra_sync: Dictionary = compiled_ambs["rank_aliases"] as Dictionary
		if not db.sync_agency_native_state(gd, compiled_ambs, sr_sync, ra_sync, str(compiled_ambs["cfg_sig"])):
			use_cached_native = false
	# Small worlds (< 256 slots) force `need_full = true` inside C++ `agency_sync_state` (clearing
	# `st.travelers` and `st.last_arr_slots`), so keep Step 1 sync fresh for Step 2 travel stepping
	# and run Steps 3 & 4 via the < 0.1ms GDScript oracle path without a mid-tick second sync.
	var small_world_mem_gd: bool = use_cached_native and not memory_pids.is_empty() and db.slot_records_view().size() < 256
	var tier_ctx: Dictionary = build_tier_context(db, gd, abs_season, cfg, ctx, use_fast_native and not small_world_mem_gd)
	var non_arc_claimed_pids: Dictionary = {}
	var claimed_pids: Dictionary = _collect_claimed_pids(db, abs_season, ctx, non_arc_claimed_pids)
	var has_claims: bool = not claimed_pids.is_empty()
	var matrix: _TravelCostMatrix = _TravelCostMatrix.get_or_build(gd, db)
	var snap_us: int = Time.get_ticks_usec() - t_snap0

	# Step 2: Advance in-transit travelers in O(T_traveling).
	var t_tr0: int = Time.get_ticks_usec()
	var travel_res: Dictionary = _TravelResolver.step_season(
		db, gd, abs_season, snap, matrix, (not use_cached_native) or small_world_mem_gd
	)
	var arrivals: Array = travel_res.get("arrived", []) as Array
	var arrived_count: int = int(travel_res.get("arrived_count", arrivals.size()))
	var travel_us: int = Time.get_ticks_usec() - t_tr0

	# Step 3: Pre-filter due living non-beast non-player cultivators in one pass BEFORE sorting,
	#         preserving 100% bit-identical canonical evaluation order while avoiding sorting ~5,000 IDs.
	var t_ev0: int = Time.get_ticks_usec()
	var traveling_idx: Dictionary = _TravelResolver.traveling_index_view(db)
	var is_embodied: bool = bool(tier_ctx.get("is_embodied", false))
	var reveal_att: int = int(tier_ctx.get("reveal_att", DEFAULT_AMBITION_REVEAL_ATTITUDE))
	var mortal_reloc_prot: Dictionary = tier_ctx["mortal_relocation_protected"] as Dictionary
	var eval_count: int = 0
	var traveled_started: int = 0
	var goal_seed_prefix_hash: int = RngUtils.stable_hash("agency:%s:%d:" % [str(game_seed), abs_season])
	var snap_fast: Dictionary = _compile_snap_fast(snap)

	var eval_claimed_pids: Dictionary = claimed_pids
	if not memory_pids.is_empty():
		eval_claimed_pids = claimed_pids.duplicate(false)
		for mpid in memory_pids:
			eval_claimed_pids[mpid] = true

	var used_native_eval: bool = false
	if use_cached_native and not small_world_mem_gd and db.is_agency_native_ready():
		var cached_eval_res: Dictionary = _run_eval_and_commit_native_cached(
			db,
			abs_season,
			cad_0,
			cad_1,
			cad_2,
			demote_idle,
			max_travel_seasons,
			goal_seed_prefix_hash,
			snap,
			snap_fast,
			tier_ctx,
			compiled_ambs,
			traveling_idx,
			eval_claimed_pids,
			matrix
		)
		if not cached_eval_res.is_empty():
			used_native_eval = true
			eval_count = int(cached_eval_res["eval_count"])
			traveled_started = int(cached_eval_res["traveled_started"])

	var people_tbl: Dictionary = {}
	var featured_cast_set: Dictionary = {}
	var active_arc_pids: Dictionary = {}
	var active_prodigy_pids: Dictionary = {}
	var senior_rank_set: Dictionary = {}
	var rank_aliases: Dictionary = {}
	var top50_rating_pids: Dictionary = {}
	var unique_relic_holders: Dictionary = {}
	var strong_tie_pids: Dictionary = {}
	var mortal_player_tie_pids: Dictionary = {}
	var tie_flags_by_pid: Dictionary = {}
	var has_active_arcs: bool = false
	var has_prodigies: bool = false
	var has_top50: bool = false
	var has_relic_holders: bool = false
	var has_strong_ties: bool = false
	var place_region: Dictionary = {}
	var crisis_regions: Dictionary = {}
	var has_crisis_regions: bool = false
	var local_rng: RandomNumberGenerator = null
	var c_ids: Array[String] = []
	var c_defs: Array[Dictionary] = []
	var c_cds := PackedInt32Array()
	var c_ttls := PackedInt32Array()
	var c_req_tr := PackedByteArray()
	if not used_native_eval:
		people_tbl = db.table_view("people")
		featured_cast_set = tier_ctx["featured_cast_set"] as Dictionary
		active_arc_pids = tier_ctx["active_arc_pids"] as Dictionary
		active_prodigy_pids = tier_ctx["active_prodigy_pids"] as Dictionary
		senior_rank_set = tier_ctx["senior_rank_set"] as Dictionary
		rank_aliases = tier_ctx["rank_aliases"] as Dictionary
		top50_rating_pids = tier_ctx["top50_rating_pids"] as Dictionary
		unique_relic_holders = tier_ctx["unique_relic_holders"] as Dictionary
		strong_tie_pids = tier_ctx["strong_tie_pids"] as Dictionary
		mortal_player_tie_pids = tier_ctx["mortal_player_tie_pids"] as Dictionary
		tie_flags_by_pid = tier_ctx["tie_flags_by_pid"] as Dictionary
		has_active_arcs = not active_arc_pids.is_empty()
		has_prodigies = not active_prodigy_pids.is_empty()
		has_top50 = not top50_rating_pids.is_empty()
		has_relic_holders = not unique_relic_holders.is_empty()
		has_strong_ties = not strong_tie_pids.is_empty()
		place_region = snap.get("_place_region", {}) as Dictionary
		crisis_regions = snap.get("_crisis_region_set", {}) as Dictionary
		has_crisis_regions = not crisis_regions.is_empty()
		local_rng = RandomNumberGenerator.new()
		local_rng.seed = 0
		c_ids = compiled_ambs["ids"] as Array[String]
		c_defs = compiled_ambs["defs"] as Array[Dictionary]
		c_cds = compiled_ambs["cd_seasons"] as PackedInt32Array
		c_ttls = compiled_ambs["ttl_seasons"] as PackedInt32Array
		c_req_tr = compiled_ambs["requires_travel"] as PackedByteArray

	if not used_native_eval and use_fast_native and not small_world_mem_gd:
		var native_eval_res: Dictionary = _run_eval_due_native(
			db,
			gd,
			abs_season,
			cad_0,
			cad_1,
			cad_2,
			demote_idle,
			max_travel_seasons,
			goal_seed_prefix_hash,
			snap,
			snap_fast,
			tier_ctx,
			compiled_ambs,
			traveling_idx,
			eval_claimed_pids,
			matrix
		)
		if not native_eval_res.is_empty():
			used_native_eval = true
			eval_count = int(native_eval_res["eval_count"])
			var slot_ids: PackedStringArray = db.slot_ids_view()
			var slot_recs: Array = db.slot_records_view()
			var dem_slots: PackedInt32Array = native_eval_res["demote_slots"] as PackedInt32Array
			var dem_floors: PackedInt32Array = native_eval_res["demote_floor"] as PackedInt32Array
			var dem_stickies: PackedInt32Array = native_eval_res["demote_sticky"] as PackedInt32Array
			for di in dem_slots.size():
				_commit_demotion_only(db, slot_ids[dem_slots[di]], dem_floors[di], dem_stickies[di], abs_season)

			var d_slots: PackedInt32Array = native_eval_res["out_slots"] as PackedInt32Array
			var d_tiers: PackedByteArray = native_eval_res["out_eff_tier"] as PackedByteArray
			var d_stickies: PackedByteArray = native_eval_res["out_sticky"] as PackedByteArray
			var d_demotes: PackedByteArray = native_eval_res["out_did_demote"] as PackedByteArray
			var d_chosen: PackedInt32Array = native_eval_res["out_chosen_idx"] as PackedInt32Array
			var d_dest_mat: PackedInt32Array = native_eval_res["out_dest_mat_idx"] as PackedInt32Array
			var d_eta: PackedInt32Array = native_eval_res["out_eta"] as PackedInt32Array
			var d_rng_st: PackedInt64Array = native_eval_res["out_rng_state"] as PackedInt64Array
			var s2_place_ids: PackedStringArray = db.agency_soa_view()["place_idx_to_id"] as PackedStringArray
			var sr_p2c: Dictionary = snap.get("_sr_place_to_cycle", {}) as Dictionary
			var rel_p2i: Dictionary = snap.get("_relic_place_to_item", {}) as Dictionary
			var auc_p2i: Dictionary = snap.get("_auc_place_to_id", {}) as Dictionary
			var wf_snap: Dictionary = snap.get("war_fronts", {}) as Dictionary
			var new_tr_pids: Array[String] = []
			var new_tr_slots := PackedInt32Array()
			var new_tr_dicts: Array = []

			for k in d_slots.size():
				var sl: int = d_slots[k]
				var pid: String = slot_ids[sl]
				var p_ro: Dictionary = slot_recs[sl] as Dictionary
				var agent_ro_v: Variant = p_ro.get("agent", null)
				var has_agent: bool = agent_ro_v is Dictionary
				var agent_ro: Dictionary = agent_ro_v as Dictionary if has_agent else {}
				var eff_tier: int = int(d_tiers[k])
				var cur_sticky: int = int(d_stickies[k])
				var did_demote: bool = d_demotes[k] != 0
				var chosen_idx: int = d_chosen[k]

				var next_cooldowns: Dictionary = _prune_cooldowns(agent_ro.get("goal_cooldowns", null), abs_season) if has_agent else {}
				var active_cyc_ids: Dictionary = snap.get("_active_cycle_ids", {}) as Dictionary
				var next_visited: Array = _prune_visited_cycles(agent_ro.get("visited_cycle_ids", null), active_cyc_ids) if has_agent else []

				if chosen_idx < 0 or c_ids[chosen_idx] == GOAL_CULTIVATE_DILIGENTLY:
					_commit_idle_cultivating(
						db, pid, has_agent, agent_ro, eff_tier, cur_sticky, did_demote, abs_season, next_cooldowns, next_visited
					)
					continue

				var chosen_goal: String = c_ids[chosen_idx]
				var amb_def: Dictionary = c_defs[chosen_idx]
				var cd_seasons: int = c_cds[chosen_idx]
				var ttl_seasons: int = c_ttls[chosen_idx]
				var loc_v: Variant = p_ro.get("location_id", "")
				var cur_loc: String = loc_v as String if loc_v is String else str(loc_v).strip_edges()

				var dest_id: String = ""
				var hook_kind: String = str(amb_def.get("hook_kind", "")).strip_edges()
				var dest_ref_id: String = ""
				var started_trip: bool = false
				var travel_dict: Dictionary = {}
				var dm_idx: int = d_dest_mat[k]

				if dm_idx == -2:
					# Delegated to GDScript (hunt_rival / seek_master_or_dao_lu person target lookup).
					local_rng.state = d_rng_st[k]
					var travel_mult_d: float = 1.0
					if has_crisis_regions:
						var cur_reg_d: String = str(place_region.get(cur_loc, ""))
						if cur_reg_d != "" and crisis_regions.has(cur_reg_d):
							travel_mult_d = 0.75
					var visited_set_d: Dictionary = _visited_array_to_set(next_visited)
					var dest_info: Dictionary = _resolve_goal_destination(
						db, p_ro, chosen_goal, amb_def, snap, local_rng, tier_ctx,
						matrix, abs_season, max_travel_seasons, travel_mult_d, visited_set_d
					)
					dest_id = str(dest_info["dest_id"])
					hook_kind = str(dest_info["hook_kind"])
					dest_ref_id = str(dest_info["dest_ref_id"])
					if dest_id != "" and dest_id != cur_loc:
						var tr_res: Dictionary = _TravelResolver.start_travel(
							db,
							gd,
							pid,
							dest_id,
							chosen_goal,
							hook_kind,
							dest_ref_id,
							travel_mult_d,
							max_travel_seasons,
							matrix,
							false
						)
						started_trip = bool(tr_res.get("ok", false))
						if started_trip:
							travel_dict = tr_res["travel"] as Dictionary
							traveled_started += 1
				elif dm_idx >= 0:
					dest_id = s2_place_ids[dm_idx]
					var eta_n: int = d_eta[k]
					if chosen_goal == "explore_secret_realm":
						dest_ref_id = str(sr_p2c.get(dest_id, ""))
					elif chosen_goal == "seek_treasure":
						dest_ref_id = str(rel_p2i.get(dest_id, ""))
						if dest_ref_id == "":
							dest_ref_id = str(sr_p2c.get(dest_id, ""))
					elif chosen_goal == "trade_or_auction":
						var aid_f: String = str(auc_p2i.get(dest_id, ""))
						if aid_f != "":
							dest_ref_id = aid_f
							hook_kind = "trade_or_auction"
					elif chosen_goal == "serve_sect":
						var sid_f: String = str(p_ro.get("sect_id", "")).strip_edges()
						if sid_f != "" and wf_snap.has(sid_f) and (wf_snap[sid_f] as Array).has(dest_id):
							hook_kind = "war_enemy"
							dest_ref_id = sid_f
						else:
							hook_kind = "sect_duty"
					if eta_n > 0 and dest_id != cur_loc and cur_loc != "":
						travel_dict = {
							"origin_id": cur_loc,
							"dest_id": dest_id,
							"route_step_id": cur_loc,
							"eta_seasons": eta_n,
							"total_seasons": eta_n,
							"hook_kind": hook_kind,
							"goal_id": chosen_goal,
							"dest_ref_id": dest_ref_id,
						}
						started_trip = true
						traveled_started += 1

				if not started_trip and dest_id != cur_loc and c_req_tr[chosen_idx] == 1:
					_commit_idle_cultivating(
						db, pid, has_agent, agent_ro, eff_tier, cur_sticky, did_demote, abs_season, next_cooldowns, next_visited
					)
					continue

				if cd_seasons > 0:
					next_cooldowns[chosen_goal] = abs_season + cd_seasons

				var amb_entry := {
					"id": chosen_goal,
					"started_season": abs_season,
					"expires_season": abs_season + ttl_seasons,
					"hook_kind": hook_kind,
					"dest_id": dest_id if dest_id != "" else cur_loc,
				}
				if dest_ref_id != "":
					amb_entry["dest_ref_id"] = dest_ref_id

				_commit_active_ambition_fast(
					db,
					pid,
					has_agent,
					agent_ro,
					eff_tier,
					cur_sticky,
					did_demote,
					started_trip,
					travel_dict,
					abs_season,
					amb_entry,
					next_cooldowns,
					next_visited
				)
				if started_trip:
					new_tr_pids.append(pid)
					new_tr_slots.append(sl)
					new_tr_dicts.append(travel_dict)

			if not new_tr_pids.is_empty():
				_TravelResolver.register_travelers_packed_batch(db, new_tr_pids, new_tr_slots, new_tr_dicts, matrix)

	if used_native_eval and not memory_pids.is_empty():
		var mem_eval_res: Dictionary = _eval_memory_pids_gdscript(
			db,
			gd,
			abs_season,
			cad_0,
			cad_1,
			cad_2,
			demote_idle,
			max_travel_seasons,
			goal_seed_prefix_hash,
			snap,
			snap_fast,
			tier_ctx,
			compiled_ambs,
			amb_by_id,
			traveling_idx,
			claimed_pids,
			memory_pids,
			matrix
		)
		eval_count += int(mem_eval_res.get("eval_count", 0))
		traveled_started += int(mem_eval_res.get("traveled_started", 0))
		var mem_upd_slots: PackedInt32Array = mem_eval_res.get("updated_slots", PackedInt32Array()) as PackedInt32Array
		if use_cached_native and db.is_agency_native_ready() and not mem_upd_slots.is_empty():
			_sync_memory_agent_slots_native(db, compiled_ambs, mem_upd_slots)

	if not used_native_eval:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
		var due_pids: Array[String] = []
		var due_meta: Dictionary = {}

		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var p_ro: Dictionary = raw_p as Dictionary
			if p_ro.get("alive") != true or p_ro.get("is_beast") == true or p_ro.get("is_player") == true:
				continue
			var pid_v: Variant = p_ro.get("id")
			if not (pid_v is String):
				continue
			var pid: String = pid_v as String
			if pid == "" or traveling_idx.has(pid) or (has_claims and claimed_pids.has(pid)):
				continue

			var agent_ro_v: Variant = p_ro.get("agent", null)
			var has_agent: bool = agent_ro_v is Dictionary
			var agent_ro: Dictionary = agent_ro_v as Dictionary if has_agent else {}

			# Inline O(1) Formula E derived_floor(p_ro, tier_ctx).
			var realm_idx: int = int(p_ro.get("realm_index", 0))
			var floor_tier: int = 2
			var sr_v: Variant = p_ro.get("sect_rank", "")
			var raw_rank: String = sr_v as String if sr_v is String else str(sr_v).strip_edges().to_lower()
			var norm_rank: String = str(rank_aliases.get(raw_rank, raw_rank)) if raw_rank != "" else ""
			var has_arc_id: bool = has_agent and agent_ro.has("arc_id") and str(agent_ro["arc_id"]) != ""
			if (
				realm_idx >= 3
				or norm_rank == "tong_chu"
				or has_arc_id
				or p_ro.get("prior_player") == true
				or p_ro.get("evergreen_prodigy") == true
				or (has_active_arcs and active_arc_pids.has(pid))
				or (has_prodigies and active_prodigy_pids.has(pid))
			):
				floor_tier = 0
			else:
				var ck_v: Variant = p_ro.get("cast_key", "")
				var cast_key: String = ck_v as String if ck_v is String else str(ck_v).strip_edges()
				if cast_key != "" and featured_cast_set.has(cast_key):
					floor_tier = 0
				elif (
					cast_key != ""
					or realm_idx >= 2
					or (raw_rank != "" and (senior_rank_set.has(norm_rank) or senior_rank_set.has(raw_rank)))
					or (has_top50 and top50_rating_pids.has(pid))
					or (has_relic_holders and unique_relic_holders.has(pid))
					or (has_strong_ties and strong_tie_pids.has(pid))
					or (is_embodied and (int(p_ro.get("attitude", 0)) >= reveal_att or mortal_player_tie_pids.has(pid)))
				):
					floor_tier = 1

			var cur_sticky: int = clampi(int(agent_ro.get("sticky_tier", 2)), 0, 2) if has_agent else 2
			var did_demote: bool = false
			if has_agent and cur_sticky < 2 and cur_sticky < floor_tier:
				var last_notable: int = int(agent_ro.get("last_notable_season", -1))
				if last_notable >= 0 and (abs_season - last_notable) >= demote_idle:
					cur_sticky = mini(2, cur_sticky + 1)
					did_demote = true

			var eff_tier: int = floor_tier if floor_tier < cur_sticky else cur_sticky

			# Formula A cadence gate (with promotion-season immediate eval).
			var is_due: bool = has_agent and int(agent_ro.get("promoted_season", -1)) == abs_season
			if not is_due:
				var cad: int = cad_0 if eff_tier == 0 else (cad_1 if eff_tier == 1 else cad_2)
				is_due = posmod(abs_season + agent_phase_id(pid), cad) == 0

			if not is_due:
				if did_demote:
					_commit_demotion_only(db, pid, floor_tier, cur_sticky, abs_season)
				continue

			eval_count += 1

			# Check if an active non-expired local ambition is still running; let it continue cleanly.
			if has_agent and not did_demote and _has_active_unexpired_ambition(agent_ro, amb_by_id, abs_season):
				continue

			due_pids.append(pid)
			due_meta[pid] = [p_ro, eff_tier, cur_sticky, did_demote, has_agent, agent_ro]

		due_pids.sort()

		var weights_buf := PackedFloat64Array()
		weights_buf.resize(c_ids.size())
		var traits_buf: Array[String] = []

		for pid in due_pids:
			var meta: Array = due_meta[pid] as Array
			var p_ro: Dictionary = meta[0] as Dictionary
			var eff_tier: int = int(meta[1])
			var cur_sticky: int = int(meta[2])
			var did_demote: bool = bool(meta[3])
			var has_agent: bool = bool(meta[4])
			var agent_ro: Dictionary = meta[5] as Dictionary

			# Score all 9 precompiled ambitions via Formula B & pick deterministically with local keyed RNG.
			var chosen_idx: int = _score_and_select_ambition_fast(
				p_ro,
				pid,
				eff_tier,
				abs_season,
				snap,
				snap_fast,
				compiled_ambs,
				weights_buf,
				traits_buf,
				tie_flags_by_pid,
				is_embodied,
				reveal_att,
				mortal_reloc_prot,
				goal_seed_prefix_hash,
				local_rng,
				db
			)

			# Prune expired goal cooldowns & expired visited_cycle_ids so idle Tier-2 records collapse cleanly back to 0 bytes.
			var next_cooldowns: Dictionary = _prune_cooldowns(agent_ro.get("goal_cooldowns", null), abs_season)
			var active_cyc_ids_g: Dictionary = snap.get("_active_cycle_ids", {}) as Dictionary
			var next_visited_g: Array = _prune_visited_cycles(agent_ro.get("visited_cycle_ids", null), active_cyc_ids_g) if has_agent else []

			if chosen_idx < 0 or c_ids[chosen_idx] == GOAL_CULTIVATE_DILIGENTLY:
				_commit_idle_cultivating(
					db, pid, has_agent, agent_ro, eff_tier, cur_sticky, did_demote, abs_season, next_cooldowns, next_visited_g
				)
				continue

			var chosen_goal: String = c_ids[chosen_idx]
			var amb_def: Dictionary = c_defs[chosen_idx]
			var cd_seasons: int = c_cds[chosen_idx]
			var ttl_seasons: int = c_ttls[chosen_idx]
			var loc_v: Variant = p_ro.get("location_id", "")
			var cur_loc: String = loc_v as String if loc_v is String else str(loc_v).strip_edges()

			var travel_mult: float = 1.0
			if has_crisis_regions:
				var cur_reg: String = str(place_region.get(cur_loc, ""))
				if cur_reg != "" and crisis_regions.has(cur_reg):
					travel_mult = 0.75
			var visited_set_g: Dictionary = _visited_array_to_set(next_visited_g)
			var dest_info: Dictionary = _resolve_goal_destination(
				db, p_ro, chosen_goal, amb_def, snap, local_rng, tier_ctx,
				matrix, abs_season, max_travel_seasons, travel_mult, visited_set_g
			)
			var dest_id: String = str(dest_info["dest_id"])
			var hook_kind: String = str(dest_info["hook_kind"])
			var dest_ref_id: String = str(dest_info["dest_ref_id"])

			var started_trip: bool = false
			var travel_dict: Dictionary = {}
			if dest_id != "" and dest_id != cur_loc:
				var tr_res: Dictionary = _TravelResolver.start_travel(
					db,
					gd,
					pid,
					dest_id,
					chosen_goal,
					hook_kind,
					dest_ref_id,
					travel_mult,
					max_travel_seasons,
					matrix,
					false
				)
				started_trip = bool(tr_res.get("ok", false))
				if started_trip:
					travel_dict = tr_res["travel"] as Dictionary
					traveled_started += 1

			if not started_trip and dest_id != cur_loc and c_req_tr[chosen_idx] == 1:
				# Unreachable or > 12-season trip disqualified without teleporting -> fall back to idle cultivating.
				_commit_idle_cultivating(
					db, pid, has_agent, agent_ro, eff_tier, cur_sticky, did_demote, abs_season, next_cooldowns, next_visited_g
				)
				continue

			if cd_seasons > 0:
				next_cooldowns[chosen_goal] = abs_season + cd_seasons

			var amb_entry := {
				"id": chosen_goal,
				"started_season": abs_season,
				"expires_season": abs_season + ttl_seasons,
				"hook_kind": hook_kind,
				"dest_id": dest_id if dest_id != "" else cur_loc,
			}
			if dest_ref_id != "":
				amb_entry["dest_ref_id"] = dest_ref_id

			# Single combined DB write for both travel + ambition + cooldowns via set_person_agent_raw!
			_commit_active_ambition_fast(
				db,
				pid,
				has_agent,
				agent_ro,
				eff_tier,
				cur_sticky,
				did_demote,
				started_trip,
				travel_dict,
				abs_season,
				amb_entry,
				next_cooldowns,
				next_visited_g
			)
			if started_trip:
				_TravelResolver.register_traveler(db, pid)

	var eval_us: int = Time.get_ticks_usec() - t_ev0

	# Step 4: Bounded co-location encounter resolution & Formula I upset promotions.
	# Skip non-arrival hotspot resolution on degenerate <= 1-place synthetic unit fixtures where
	# no inter-place travel topology exists and 0 arrivals occurred.
	var t_col0: int = Time.get_ticks_usec()
	var coloc_res: Dictionary = {
		"encounters": 0,
		"duels": 0,
		"deaths": 0,
		"ties_formed": 0,
		"event_ids": [],
		"promoted_pids": [],
		"pairs_evaluated": 0,
	}
	if arrived_count > 0 or db.count("places") > 1:
		var ticker_obj: Object = ctx.get("ticker", null) as Object if ctx.get("ticker", null) is Object else null
		var ratings_obj: Object = ctx.get("ratings", null) as Object if ctx.get("ratings", null) is Object else null
		tier_ctx["_use_last_arrivals"] = bool(travel_res.get("_used_native_cached", false)) and not small_world_mem_gd
		tier_ctx["_disable_cached_native"] = (not use_cached_native) or small_world_mem_gd
		tier_ctx["_claimed_pids"] = claimed_pids
		tier_ctx["_non_arc_claimed_pids"] = non_arc_claimed_pids
		coloc_res = _ColocResolver.resolve_season(
			db, gd, abs_season, game_seed, arrivals, ticker_obj, ratings_obj, cfg, tier_ctx
		)
	var event_ids: Array = coloc_res.get("event_ids", []) as Array
	for raw_up_pid in coloc_res.get("promoted_pids", []):
		var up_pid: String = str(raw_up_pid).strip_edges()
		if up_pid != "":
			promote_agent(db, up_pid, 1, abs_season, false)
	var coloc_us: int = Time.get_ticks_usec() - t_col0

	# Step 5: Emergent Multi-Stage NPC Arcs (EPIC-NA-02 Story 4.1 — NpcArcEngine).
	# Skip organic seeding on degenerate <= 1-place synthetic agency fixtures with zero existing arcs.
	var t_arc0: int = Time.get_ticks_usec()
	var arc_res: Dictionary = {
		"active_count": 0,
		"seeded": 0,
		"advanced": 0,
		"resolved": 0,
		"fallback": 0,
		"duels": 0,
		"deaths": 0,
		"event_ids": [],
		"promoted_pids": [],
	}
	var existing_arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	var has_existing_arcs: bool = (
		existing_arcs_v is Dictionary
		and (existing_arcs_v as Dictionary).get("active", null) is Array
		and not ((existing_arcs_v as Dictionary)["active"] as Array).is_empty()
	)
	if not bool(ctx.get("skip_arcs", false)) and (db.count("places") > 1 or has_existing_arcs):
		var arc_ctx: Dictionary = {
			"player_id": str(ctx.get("player_id", db.player_id())),
			"ticker": ctx.get("ticker", null),
			"ratings": ctx.get("ratings", null),
			"money": ctx.get("money", null),
			"matrix": matrix,
			"max_travel_seasons": max_travel_seasons,
			"is_embodied": is_embodied,
			"reveal_att": reveal_att,
			"mortal_relocation_protected": mortal_reloc_prot,
		}
		if ctx.has("year"):
			arc_ctx["year"] = int(ctx["year"])
		if ctx.has("season"):
			arc_ctx["season"] = int(ctx["season"])
		arc_res = _ArcEngine.tick_season(db, gd, abs_season, game_seed, arc_ctx)
		var arc_eids_v: Variant = arc_res.get("event_ids", null)
		if arc_eids_v is Array and not (arc_eids_v as Array).is_empty():
			event_ids.append_array(arc_eids_v as Array)
		var arc_prom_v: Variant = arc_res.get("promoted_pids", null)
		if arc_prom_v is Array and not (arc_prom_v as Array).is_empty():
			for raw_aup in arc_prom_v as Array:
				var aup_pid: String = raw_aup if raw_aup is String else str(raw_aup)
				if aup_pid != "":
					promote_agent(db, aup_pid, 1, abs_season, false)
	var arcs_us: int = Time.get_ticks_usec() - t_arc0

	# Step 6: Lull-Breaker 2-Beat Personal Milestones (`#51` Rule 10, Formula M — zero arc-slot contention).
	var t_ms0: int = Time.get_ticks_usec()
	var ms_res: Dictionary = {"started": 0, "resolved": 0, "yielded": 0, "event_ids": []}
	if not bool(ctx.get("skip_milestones", false)) and db.count("places") > 1:
		var spy_ms: int = 4
		if gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"):
			spy_ms = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
		@warning_ignore("integer_division")
		var ms_year: int = int(ctx["year"]) if ctx.has("year") else (abs_season / spy_ms)
		var ms_season: int = int(ctx["season"]) if ctx.has("season") else posmod(abs_season, spy_ms)
		var recent_beat_pids: Dictionary = _collect_recent_beat_pids(db, event_ids)
		ms_res = _NpcMilestones.step_season(
			db,
			tier_ctx,
			abs_season,
			ms_year,
			ms_season,
			ctx.get("money", null),
			gd,
			recent_beat_pids
		)
		var ms_eids_v: Variant = ms_res.get("event_ids", null)
		if ms_eids_v is Array and not (ms_eids_v as Array).is_empty():
			event_ids.append_array(ms_eids_v as Array)
	var milestones_us: int = Time.get_ticks_usec() - t_ms0
	var total_us: int = Time.get_ticks_usec() - t_total0

	return {
		"eval_count": eval_count,
		"traveled_started": traveled_started,
		"arrived_count": arrived_count,
		"encounters": int(coloc_res.get("encounters", 0)),
		"duels": int(coloc_res.get("duels", 0)) + int(arc_res.get("duels", 0)),
		"deaths": int(coloc_res.get("deaths", 0)) + int(arc_res.get("deaths", 0)),
		"arcs_active": int(arc_res.get("active_count", 0)),
		"arcs_seeded": int(arc_res.get("seeded", 0)),
		"arcs_resolved": int(arc_res.get("resolved", 0)),
		"arcs_fallback": int(arc_res.get("fallback", 0)),
		"arc_deaths": int(arc_res.get("deaths", 0)),
		"milestones_started": int(ms_res.get("started", 0)),
		"milestones_resolved": int(ms_res.get("resolved", 0)),
		"event_ids": event_ids,
		"timing": {
			"eval_ms": float(snap_us + eval_us) / 1000.0,
			"travel_ms": float(travel_us) / 1000.0,
			"coloc_ms": float(coloc_us) / 1000.0,
			"arcs_ms": float(arcs_us) / 1000.0,
			"milestones_ms": float(milestones_us) / 1000.0,
			"total_s8_3_ms": float(total_us) / 1000.0,
		},
	}


# --- Internal Persistence & Zero-Byte Idle Tier-2 Hygiene Helpers ---------------------------------


static func _commit_demotion_only(
	db: WorldDB, pid: String, floor_tier: int, new_sticky: int, abs_season: int
) -> void:
	var raw_p: Variant = db.table_view("people").get(pid, null)
	if not (raw_p is Dictionary):
		return
	var agent_v: Variant = (raw_p as Dictionary).get("agent", null)
	var agent: Dictionary = (agent_v as Dictionary).duplicate(false) if agent_v is Dictionary else {}
	var eff: int = mini(floor_tier, new_sticky)
	agent["sticky_tier"] = new_sticky
	agent["tier"] = eff
	agent["last_notable_season"] = abs_season
	agent.erase("last_eval_season")
	db.set_person_agent_raw(pid, null if _is_default_idle_tier2_agent(agent, eff) else agent)


static func _commit_idle_cultivating(
	db: WorldDB,
	pid: String,
	had_agent: bool,
	agent_ro: Dictionary,
	eff_tier: int,
	sticky_tier: int,
	did_demote: bool,
	abs_season: int,
	next_cooldowns: Dictionary,
	next_visited: Array = []
) -> void:
	var arc_id: String = str(agent_ro.get("arc_id", "")).strip_edges() if had_agent else ""
	var has_travel: bool = (
		had_agent
		and agent_ro.get("travel", null) is Dictionary
		and not (agent_ro["travel"] as Dictionary).is_empty()
	)
	var has_visited: bool = not next_visited.is_empty()
	var should_omit: bool = (
		eff_tier >= 2
		and sticky_tier >= 2
		and arc_id == ""
		and not has_travel
		and next_cooldowns.is_empty()
		and not has_visited
		and not did_demote
	)
	if should_omit:
		if not had_agent:
			return
		db.set_person_agent_raw(pid, null)
		return

	# Check whether an already-minimal idle Tier-2 agent with demotion can omit `agent` completely
	# (once demoted to sticky_tier == 2, keep last_notable_season only if needed for non-Tier-2).
	if eff_tier >= 2 and sticky_tier >= 2 and arc_id == "" and not has_travel and next_cooldowns.is_empty() and not has_visited:
		db.set_person_agent_raw(pid, null)
		return

	# Avoid redundant DB writes when nothing changed on an already-idle record.
	if (
		had_agent
		and not did_demote
		and str(agent_ro.get("state", "")) == (STATE_IN_ARC if arc_id != "" else STATE_IDLE)
		and int(agent_ro.get("tier", -1)) == eff_tier
		and int(agent_ro.get("sticky_tier", -1)) == sticky_tier
		and not agent_ro.has("last_eval_season")
		and (not agent_ro.has("ambitions") or (agent_ro.get("ambitions", []) as Array).is_empty())
		and _dicts_equal_int(agent_ro.get("goal_cooldowns", null), next_cooldowns)
		and _arrays_equal_str(agent_ro.get("visited_cycle_ids", null), next_visited)
	):
		return

	var agent: Dictionary = agent_ro.duplicate(false) if had_agent else {}
	agent["state"] = STATE_IN_ARC if arc_id != "" else STATE_IDLE
	agent["tier"] = eff_tier
	agent["sticky_tier"] = sticky_tier
	agent.erase("ambitions")
	agent.erase("last_eval_season")
	if next_cooldowns.is_empty():
		agent.erase("goal_cooldowns")
	else:
		agent["goal_cooldowns"] = next_cooldowns
	if not has_visited:
		agent.erase("visited_cycle_ids")
	else:
		agent["visited_cycle_ids"] = next_visited
	if did_demote:
		agent["last_notable_season"] = abs_season
	db.set_person_agent_raw(pid, null if _is_default_idle_tier2_agent(agent, eff_tier) else agent)


static func _commit_active_ambition_fast(
	db: WorldDB,
	pid: String,
	had_agent: bool,
	agent_ro: Dictionary,
	eff_tier: int,
	sticky_tier: int,
	did_demote: bool,
	started_trip: bool,
	travel_dict: Dictionary,
	abs_season: int,
	amb_entry: Dictionary,
	next_cooldowns: Dictionary,
	next_visited: Array = []
) -> void:
	var agent: Dictionary = agent_ro.duplicate(false) if had_agent else {}
	var arc_id: String = str(agent.get("arc_id", "")).strip_edges() if had_agent else ""
	agent["tier"] = eff_tier
	agent["sticky_tier"] = sticky_tier
	if started_trip:
		agent["travel"] = travel_dict
		agent["state"] = STATE_TRAVELING
	elif arc_id != "":
		agent["state"] = STATE_IN_ARC
	else:
		agent["state"] = STATE_PURSUING_LOCAL
	agent["ambitions"] = [amb_entry]
	agent.erase("last_eval_season")
	if next_cooldowns.is_empty():
		agent.erase("goal_cooldowns")
	else:
		agent["goal_cooldowns"] = next_cooldowns
	if next_visited.is_empty():
		agent.erase("visited_cycle_ids")
	else:
		agent["visited_cycle_ids"] = next_visited
	if did_demote:
		agent["last_notable_season"] = abs_season
	elif eff_tier <= 1 and not agent.has("last_notable_season"):
		agent["last_notable_season"] = abs_season
	db.set_person_agent_raw(pid, agent)


static func _is_default_idle_tier2_agent(agent: Dictionary, eff_tier: int) -> bool:
	if eff_tier < 2:
		return false
	if agent.is_empty():
		return true
	if agent.has("travel"):
		return false
	var st: String = str(agent.get("state", STATE_IDLE))
	if st != "" and st != STATE_IDLE:
		return false
	if int(agent.get("sticky_tier", 2)) < 2:
		return false
	if str(agent.get("arc_id", "")).strip_edges() != "":
		return false
	var ambs_v: Variant = agent.get("ambitions", null)
	if ambs_v is Array and not (ambs_v as Array).is_empty():
		return false
	var cds_v: Variant = agent.get("goal_cooldowns", null)
	if cds_v is Dictionary and not (cds_v as Dictionary).is_empty():
		return false
	var vcyc_v: Variant = agent.get("visited_cycle_ids", null)
	if vcyc_v is Array and not (vcyc_v as Array).is_empty():
		return false
	return true


static func _has_active_unexpired_ambition(
	agent: Dictionary, amb_by_id: Dictionary, abs_season: int
) -> bool:
	var ambs_v: Variant = agent.get("ambitions", null)
	if not (ambs_v is Array) or (ambs_v as Array).is_empty():
		return false
	var first_v: Variant = (ambs_v as Array)[0]
	if not (first_v is Dictionary):
		return false
	var first: Dictionary = first_v as Dictionary
	var gid: String = str(first.get("id", "")).strip_edges()
	if gid == "" or gid == GOAL_CULTIVATE_DILIGENTLY:
		return false
	var exp_s: int = int(first.get("expires_season", -1))
	if exp_s >= 0:
		return abs_season < exp_s
	var started_s: int = int(first.get("started_season", -1))
	if started_s < 0:
		return false
	var ttl: int = maxi(1, int((amb_by_id.get(gid, {}) as Dictionary).get("ttl_seasons", 8)))
	return (abs_season - started_s) < ttl


static func _prune_cooldowns(raw_cds: Variant, abs_season: int) -> Dictionary:
	var out: Dictionary = {}
	if not (raw_cds is Dictionary):
		return out
	for k in raw_cds as Dictionary:
		var until_s: int = int((raw_cds as Dictionary)[k])
		if until_s > abs_season:
			out[str(k)] = until_s
	return out


static func _dicts_equal_int(a_v: Variant, b: Dictionary) -> bool:
	if not (a_v is Dictionary):
		return b.is_empty()
	var a: Dictionary = a_v as Dictionary
	if a.size() != b.size():
		return false
	for k in b:
		if not a.has(k) or int(a[k]) != int(b[k]):
			return false
	return true


# --- Internal Destination & Target Reference Resolution -------------------------------------------


static func _prune_visited_cycles(raw_vc: Variant, active_cycle_ids: Dictionary) -> Array:
	var out: Array = []
	if not (raw_vc is Array) or active_cycle_ids.is_empty():
		return out
	for raw_id in raw_vc as Array:
		var cid: String = str(raw_id)
		if cid != "" and active_cycle_ids.has(cid) and not out.has(cid):
			out.append(cid)
			if out.size() >= 8:
				break
	return out


static func _visited_array_to_set(arr: Array) -> Dictionary:
	var out: Dictionary = {}
	for v in arr:
		out[str(v)] = true
	return out


static func _arrays_equal_str(a_v: Variant, b: Array) -> bool:
	if not (a_v is Array):
		return b.is_empty()
	var a: Array = a_v as Array
	if a.size() != b.size():
		return false
	for i in a.size():
		if str(a[i]) != str(b[i]):
			return false
	return true


static func _pick_entry_filtered(
	entries: Array,
	cur_region: String,
	cur_place: String,
	rng: RandomNumberGenerator,
	ref_key: String,
	visited_set: Dictionary,
	place_region_fb: Dictionary = {}
) -> String:
	var local_c: Array[String] = []
	var all_c: Array[String] = []
	var has_vis: bool = not visited_set.is_empty()
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var pid: String = str(ed.get("place_id", ""))
		if pid == "":
			continue
		if has_vis and ref_key != "":
			var rid_ref: String = str(ed.get(ref_key, ""))
			if rid_ref != "" and visited_set.has(rid_ref):
				continue
		all_c.append(pid)
		var reg: String = str(ed.get("region_id", place_region_fb.get(pid, "")))
		if cur_region != "" and reg == cur_region:
			local_c.append(pid)
	var pool: Array[String] = local_c if not local_c.is_empty() else all_c
	if pool.is_empty():
		return ""
	var chosen_p: String = pool[0] if pool.size() == 1 else pool[rng.randi_range(0, pool.size() - 1)]
	return "" if chosen_p == cur_place else chosen_p


static func _pick_auction_reachable_filtered(
	aucs: Array,
	cur_region: String,
	cur_place: String,
	realm_idx: int,
	abs_season: int,
	max_travel_seasons: int,
	travel_mult: float,
	matrix: _TravelCostMatrix,
	rng: RandomNumberGenerator,
	visited_set: Dictionary
) -> String:
	var local_c: Array[String] = []
	var all_c: Array[String] = []
	var has_vis: bool = not visited_set.is_empty()
	for raw_e in aucs:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var pid: String = str(ed.get("place_id", ""))
		if pid == "" or pid == cur_place:
			continue
		if has_vis:
			var aid_ref: String = str(ed.get("auction_id", ""))
			if aid_ref != "" and visited_set.has(aid_ref):
				continue
		if matrix != null and cur_place != "":
			var fire_s: int = int(ed.get("fire_season", abs_season))
			var max_eta_allowed: int = mini(max_travel_seasons, maxi(1, fire_s - abs_season))
			var eta_a: int = matrix.eta_seasons(cur_place, pid, realm_idx, max_eta_allowed, travel_mult)
			if eta_a <= 0 or eta_a > max_eta_allowed:
				continue
		all_c.append(pid)
		var reg: String = str(ed.get("region_id", ""))
		if cur_region != "" and reg == cur_region:
			local_c.append(pid)
	var pool: Array[String] = local_c if not local_c.is_empty() else all_c
	if pool.is_empty():
		return ""
	if pool.size() == 1:
		return pool[0]
	return pool[rng.randi_range(0, pool.size() - 1)]


static func _resolve_goal_destination(
	db: WorldDB,
	p: Dictionary,
	goal_id: String,
	amb_def: Dictionary,
	snap: Dictionary,
	rng: RandomNumberGenerator,
	tier_ctx: Dictionary = {},
	matrix: _TravelCostMatrix = null,
	abs_season: int = 0,
	max_travel_seasons: int = 12,
	travel_mult: float = 1.0,
	visited_set: Dictionary = {}
) -> Dictionary:
	var cur_place: String = str(p.get("location_id", ""))
	var place_region: Dictionary = snap.get("_place_region", {}) as Dictionary
	var cur_region: String = str(place_region.get(cur_place, ""))
	var realm_idx: int = int(p.get("realm_index", 0))
	var dest_id: String = ""
	if goal_id == "trade_or_auction":
		var aucs: Array = snap.get("auction_venues", []) as Array
		var trns: Array = snap.get("tournaments", []) as Array
		if not aucs.is_empty():
			dest_id = _pick_auction_reachable_filtered(
				aucs, cur_region, cur_place, realm_idx, abs_season, max_travel_seasons, travel_mult, matrix, rng, visited_set
			)
		if dest_id == "" and not trns.is_empty():
			dest_id = _pick_entry_filtered(trns, cur_region, cur_place, rng, "cycle_id", visited_set)
		if dest_id == "":
			var mkts: Array = snap.get("market_places", []) as Array
			if not mkts.is_empty():
				var m_pick: String = str(mkts[0] if mkts.size() == 1 else mkts[rng.randi_range(0, mkts.size() - 1)])
				dest_id = "" if m_pick == cur_place else m_pick
	elif goal_id == "explore_secret_realm" and not visited_set.is_empty():
		dest_id = _pick_entry_filtered(snap.get("secret_realms", []) as Array, cur_region, cur_place, rng, "cycle_id", visited_set)
	elif goal_id == "seek_treasure" and not visited_set.is_empty():
		var rels: Array = snap.get("unclaimed_relics", []) as Array
		if not rels.is_empty():
			dest_id = _pick_entry_filtered(rels, cur_region, cur_place, rng, "item_id", visited_set, place_region)
		else:
			dest_id = _pick_entry_filtered(snap.get("secret_realms", []) as Array, cur_region, cur_place, rng, "cycle_id", visited_set)
	elif goal_id == "serve_sect" and not visited_set.is_empty():
		var sect_id_v: String = str(p.get("sect_id", ""))
		var wf_v: Dictionary = snap.get("war_fronts", {}) as Dictionary
		var hq_v: String = str((snap.get("_sect_hq", {}) as Dictionary).get(sect_id_v, "")) if sect_id_v != "" else ""
		if sect_id_v != "" and wf_v.has(sect_id_v):
			dest_id = _NpcWorldPull.pick_destination(p, goal_id, snap, rng, db)
		elif hq_v != "" and cur_place != "" and cur_place != hq_v:
			dest_id = hq_v
		else:
			dest_id = _pick_entry_filtered(snap.get("tournaments", []) as Array, cur_region, cur_place, rng, "cycle_id", visited_set)
	else:
		dest_id = _NpcWorldPull.pick_destination(p, goal_id, snap, rng, db)
	var hook_kind: String = str(amb_def.get("hook_kind", "")).strip_edges()
	var dest_ref_id: String = ""

	if dest_id == "":
		return {"dest_id": "", "hook_kind": hook_kind, "dest_ref_id": ""}

	match goal_id:
		"hunt_rival", "pursue_vendetta":
			dest_ref_id = _find_rival_pid_at(db, p, dest_id, tier_ctx)
		"explore_secret_realm":
			if snap.has("_sr_place_to_cycle"):
				dest_ref_id = str((snap["_sr_place_to_cycle"] as Dictionary).get(dest_id, ""))
			else:
				for raw_sr in snap.get("secret_realms", []):
					if raw_sr is Dictionary and str((raw_sr as Dictionary).get("place_id", "")) == dest_id:
						dest_ref_id = str((raw_sr as Dictionary).get("cycle_id", ""))
						break
		"seek_treasure", "hunt_lost_relic":
			if snap.has("_relic_place_to_item"):
				dest_ref_id = str((snap["_relic_place_to_item"] as Dictionary).get(dest_id, ""))
			else:
				for raw_rel in snap.get("unclaimed_relics", []):
					if raw_rel is Dictionary and str((raw_rel as Dictionary).get("place_id", "")) == dest_id:
						dest_ref_id = str((raw_rel as Dictionary).get("item_id", ""))
						break
			if dest_ref_id == "":
				if snap.has("_sr_place_to_cycle"):
					dest_ref_id = str((snap["_sr_place_to_cycle"] as Dictionary).get(dest_id, ""))
				else:
					for raw_sr in snap.get("secret_realms", []):
						if raw_sr is Dictionary and str((raw_sr as Dictionary).get("place_id", "")) == dest_id:
							dest_ref_id = str((raw_sr as Dictionary).get("cycle_id", ""))
							break
		"trade_or_auction", "attend_grand_gathering":
			if snap.has("_auc_place_to_id"):
				var aid_fast: String = str((snap["_auc_place_to_id"] as Dictionary).get(dest_id, ""))
				if aid_fast != "":
					dest_ref_id = aid_fast
					hook_kind = "trade_or_auction"
			else:
				for raw_auc in snap.get("auction_venues", []):
					if raw_auc is Dictionary and str((raw_auc as Dictionary).get("place_id", "")) == dest_id:
						dest_ref_id = str((raw_auc as Dictionary).get("auction_id", ""))
						hook_kind = "trade_or_auction"
						break
		"serve_sect", "campaign_war_front":
			var sid: String = str(p.get("sect_id", "")).strip_edges()
			var wf: Dictionary = snap.get("war_fronts", {}) as Dictionary
			if sid != "" and wf.has(sid) and (wf[sid] as Array).has(dest_id):
				hook_kind = "war_enemy"
				dest_ref_id = sid
			else:
				hook_kind = "sect_duty"
		"seek_master_or_dao_lu", "court_dao_companion":
			var target_pid: String = str(p.get("dao_lu_id", "")).strip_edges()
			if target_pid == "":
				target_pid = str(p.get("master_id", "")).strip_edges()
			if target_pid != "":
				var trec_v: Variant = db.table_view("people").get(target_pid, null)
				if trec_v is Dictionary and str((trec_v as Dictionary).get("location_id", "")) == dest_id:
					dest_ref_id = target_pid

	return {
		"dest_id": dest_id,
		"hook_kind": hook_kind,
		"dest_ref_id": dest_ref_id,
	}


static func _find_rival_pid_at(
	db: WorldDB, p: Dictionary, dest_id: String, tier_ctx: Dictionary = {}
) -> String:
	var people_tbl: Dictionary = db.table_view("people")
	var direct_rid: String = str(p.get("rival_id", "")).strip_edges()
	if direct_rid != "":
		var rrec_v: Variant = people_tbl.get(direct_rid, null)
		if rrec_v is Dictionary and bool((rrec_v as Dictionary).get("alive", false)) and str((rrec_v as Dictionary).get("location_id", "")) == dest_id:
			return direct_rid
	var pid_v: Variant = p.get("id", "")
	var pid: String = pid_v as String if pid_v is String else str(pid_v).strip_edges()
	if pid == "":
		return ""
	var best_id: String = ""
	var best_prio: int = -1
	if tier_ctx.has("hostile_ties_by_pid"):
		var hlist_v: Variant = (tier_ctx["hostile_ties_by_pid"] as Dictionary).get(pid, null)
		if hlist_v is Array:
			for raw_h in hlist_v as Array:
				var h: Array = raw_h as Array
				var other: String = str(h[0])
				var prio: int = int(h[1])
				if prio < best_prio or (prio == best_prio and best_id != "" and other >= best_id):
					continue
				var orec_v: Variant = people_tbl.get(other, null)
				if not (orec_v is Dictionary):
					continue
				var orec: Dictionary = orec_v as Dictionary
				if orec.get("alive") == true and orec.get("location_id") == dest_id:
					best_prio = prio
					best_id = other
		return best_id
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var other: String = str(t.get("b", "")) if str(t.get("a", "")) == pid else str(t.get("a", ""))
		if other == "" or other == pid:
			continue
		var orec_v: Variant = people_tbl.get(other, null)
		if not (orec_v is Dictionary):
			continue
		var orec: Dictionary = orec_v as Dictionary
		if not bool(orec.get("alive", false)) or str(orec.get("location_id", "")) != dest_id:
			continue
		var prio: int = 0
		var fv: Variant = t.get("feud", null)
		if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
			prio = 3
		else:
			var sv: Variant = t.get("soft", null)
			if sv is Dictionary:
				var sk: String = str((sv as Dictionary).get("kind", ""))
				if sk == "enmity":
					prio = 2
				elif sk == "rival":
					prio = 1
		if prio > 0 and (prio > best_prio or (prio == best_prio and (best_id == "" or other < best_id))):
			best_prio = prio
			best_id = other
	return best_id


# --- Internal Scoring, Predicate & Config Helpers -------------------------------------------------


static func _compile_ambitions_for_season(cfg: Dictionary) -> Dictionary:
	if not _last_compiled_ambs.is_empty():
		if is_same(cfg, _last_compiled_cfg_ref):
			return _last_compiled_ambs
		var h_cfg: int = cfg.hash()
		if h_cfg == _last_compiled_cfg_hash and cfg == _last_compiled_cfg_ref:
			_last_compiled_cfg_ref = cfg
			return _last_compiled_ambs
	var fb_v: Variant = cfg.get("formula_b", null)
	var fb: Dictionary = fb_v as Dictionary if fb_v is Dictionary else {}
	var tb_min: float = float(fb.get("trait_bias_min", -0.8))
	var tb_max: float = float(fb.get("trait_bias_max", 2.0))
	var tp_min: float = float(fb.get("tie_pressure_min", 0.0))
	var tp_max: float = float(fb.get("tie_pressure_max", 3.0))
	var wp_min: float = float(fb.get("world_pull_min", 0.0))
	var wp_max: float = float(fb.get("world_pull_max", 2.5))

	var by_id: Dictionary = {}
	var ordered: Array[Dictionary] = []
	var ambs_v: Variant = cfg.get("ambitions", null)
	if ambs_v is Array:
		for raw_amb in ambs_v as Array:
			if not (raw_amb is Dictionary):
				continue
			var amb: Dictionary = raw_amb as Dictionary
			var gid: String = str(amb.get("id", "")).strip_edges()
			if gid == "":
				continue
			by_id[gid] = amb
			ordered.append(amb)
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))

	var n: int = ordered.size()
	var ids: Array[String] = []
	var defs: Array[Dictionary] = []
	var base_weights := PackedFloat64Array()
	var realm_mins := PackedInt32Array()
	var realm_maxs := PackedInt32Array()
	var req_travel := PackedByteArray()
	var is_reloc := PackedByteArray()
	var tg0 := PackedFloat64Array()
	var tg1 := PackedFloat64Array()
	var tg2 := PackedFloat64Array()
	var trait_weights: Array[Dictionary] = []
	var goal_kinds := PackedInt32Array()
	var cd_seasons := PackedInt32Array()
	var ttl_seasons := PackedInt32Array()

	ids.resize(n)
	defs.resize(n)
	base_weights.resize(n)
	realm_mins.resize(n)
	realm_maxs.resize(n)
	req_travel.resize(n)
	is_reloc.resize(n)
	tg0.resize(n)
	tg1.resize(n)
	tg2.resize(n)
	trait_weights.resize(n)
	goal_kinds.resize(n)
	cd_seasons.resize(n)
	ttl_seasons.resize(n)

	var all_canonical: bool = true
	for i in n:
		var amb: Dictionary = ordered[i]
		var gid: String = str(amb["id"])
		ids[i] = gid
		defs[i] = amb
		base_weights[i] = float(amb.get("base_weight", 0.0))
		realm_mins[i] = int(amb.get("realm_min", 0))
		realm_maxs[i] = int(amb.get("realm_max", 4))
		req_travel[i] = 1 if bool(amb.get("requires_travel", false)) else 0
		is_reloc[i] = 1 if (bool(amb.get("is_relocation", false)) or _RELOCATION_GOAL_IDS.has(gid)) else 0
		var tg_v: Variant = amb.get("tier_gates", null)
		if tg_v is Dictionary:
			var tg: Dictionary = tg_v as Dictionary
			tg0[i] = float(tg.get("0", tg.get(0, 1.0)))
			tg1[i] = float(tg.get("1", tg.get(1, 1.0)))
			tg2[i] = float(tg.get("2", tg.get(2, 1.0)))
		else:
			tg0[i] = 1.0
			tg1[i] = 1.0
			tg2[i] = 1.0
		var tw_v: Variant = amb.get("trait_weights", null)
		trait_weights[i] = tw_v as Dictionary if tw_v is Dictionary else {}
		var gk: int = _GK_OTHER
		match gid:
			"serve_sect":
				gk = _GK_SERVE_SECT
			"explore_secret_realm":
				gk = _GK_EXPLORE_SR
			"seek_treasure":
				gk = _GK_SEEK_TREASURE
			"flee_danger":
				gk = _GK_FLEE_DANGER
			"hunt_rival":
				gk = _GK_HUNT_RIVAL
			"seek_breakthrough":
				gk = _GK_SEEK_BREAKTHROUGH
			"wander_for_fate":
				gk = _GK_WANDER_FOR_FATE
			"trade_or_auction":
				gk = _GK_TRADE_OR_AUCTION
			"seek_master_or_dao_lu":
				gk = _GK_SEEK_MASTER_OR_DAO_LU
			"cultivate_diligently":
				gk = _GK_CULTIVATE_DILIGENTLY
		if gk == _GK_OTHER:
			all_canonical = false
		goal_kinds[i] = gk
		cd_seasons[i] = maxi(0, int(amb.get("cooldown_seasons", 6)))
		ttl_seasons[i] = maxi(1, int(amb.get("ttl_seasons", 8)))

	var default_hooks := PackedStringArray()
	default_hooks.resize(n)
	for i in n:
		default_hooks[i] = str(defs[i].get("hook_kind", "")).strip_edges()

	_cfg_sig_seq += 1
	var compiled_out := {
		"by_id": by_id,
		"ids": ids,
		"ids_packed": PackedStringArray(ids),
		"default_hooks": default_hooks,
		"defs": defs,
		"base_weights": base_weights,
		"realm_mins": realm_mins,
		"realm_maxs": realm_maxs,
		"requires_travel": req_travel,
		"is_reloc": is_reloc,
		"tg0": tg0,
		"tg1": tg1,
		"tg2": tg2,
		"trait_weights": trait_weights,
		"goal_kinds": goal_kinds,
		"cd_seasons": cd_seasons,
		"ttl_seasons": ttl_seasons,
		"tb_min": tb_min,
		"tb_max": tb_max,
		"tp_min": tp_min,
		"tp_max": tp_max,
		"wp_min": wp_min,
		"wp_max": wp_max,
		"pull_cfg": {"max_pull": wp_max},
		"all_canonical": all_canonical,
		"cfg_sig": "cfg_%d" % _cfg_sig_seq,
		"senior_rank_set": _build_senior_rank_set(cfg),
		"rank_aliases": _build_rank_alias_map(cfg),
	}
	_last_compiled_cfg_ref = cfg
	_last_compiled_cfg_hash = cfg.hash()
	_last_compiled_ambs = compiled_out
	return compiled_out


static func _pack_pid_set_to_slots(pid_set: Dictionary, pslot: Dictionary) -> PackedInt32Array:
	var n: int = pid_set.size()
	if n == 0:
		return PackedInt32Array()
	var out := PackedInt32Array()
	out.resize(n)
	var k: int = 0
	for raw_pid in pid_set:
		var sl_v: Variant = pslot.get(raw_pid, null)
		if sl_v != null:
			out[k] = int(sl_v)
			k += 1
	if k != n:
		out.resize(k)
	return out


static func _pack_entry_list_to_mat(
	entries: Array,
	mat_p2i: Dictionary,
	reg_to_idx: Dictionary,
	place_region: Dictionary,
	ref_key: String = "",
	include_fire_season: bool = false,
	default_fire_season: int = 0
) -> Array:
	var n: int = entries.size()
	if n == 0:
		return [PackedInt32Array(), PackedInt32Array(), PackedStringArray(), PackedInt32Array()]
	var pidxs := PackedInt32Array()
	var ridxs := PackedInt32Array()
	var ref_ids := PackedStringArray()
	var fire_seasons := PackedInt32Array()
	pidxs.resize(n)
	ridxs.resize(n)
	if ref_key != "":
		ref_ids.resize(n)
	if include_fire_season:
		fire_seasons.resize(n)
	var k: int = 0
	for raw_e in entries:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var pid: String = str(ed.get("place_id", ""))
		if pid == "":
			continue
		var mi_v: Variant = mat_p2i.get(pid, null)
		if mi_v == null:
			continue
		var rid_s: String = str(ed.get("region_id", place_region.get(pid, "")))
		var ri_v: Variant = reg_to_idx.get(rid_s, null) if rid_s != "" else null
		pidxs[k] = int(mi_v)
		ridxs[k] = int(ri_v) if ri_v != null else -1
		if ref_key != "":
			ref_ids[k] = str(ed.get(ref_key, ""))
		if include_fire_season:
			fire_seasons[k] = int(ed.get("fire_season", default_fire_season))
		k += 1
	if k != n:
		pidxs.resize(k)
		ridxs.resize(k)
		if ref_key != "":
			ref_ids.resize(k)
		if include_fire_season:
			fire_seasons.resize(k)
	return [pidxs, ridxs, ref_ids, fire_seasons]


static func _run_eval_and_commit_native_cached(
	db: WorldDB,
	abs_season: int,
	cad_0: int,
	cad_1: int,
	cad_2: int,
	demote_idle: int,
	max_travel_seasons: int,
	goal_seed_prefix_hash: int,
	snap: Dictionary,
	sf: Dictionary,
	tier_ctx: Dictionary,
	compiled: Dictionary,
	traveling_idx: Dictionary,
	claimed_pids: Dictionary,
	matrix: _TravelCostMatrix
) -> Dictionary:
	var pslot: Dictionary = db.person_slots_view()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var sid_to_idx: Dictionary = db.s2_sid_to_idx_view()
	var reg_to_idx: Dictionary = db.s2_reg_to_idx_view()

	var n_places: int = place_to_idx.size()
	var n_sects: int = sid_to_idx.size()
	var n_regs: int = reg_to_idx.size()
	var is_embodied: bool = bool(tier_ctx.get("is_embodied", false))

	var packed_pl: Dictionary = _NpcWorldPull.get_packed_place_arrays(snap, place_to_idx, n_places)

	var db_id_ec: int = db.get_instance_id()
	var ec_cache: Dictionary
	var ec_v: Variant = _db_caches.get(db_id_ec, null)
	if ec_v is Dictionary:
		ec_cache = ec_v as Dictionary
	else:
		ec_cache = {}
		_db_caches[db_id_ec] = ec_cache

	var place_pull_flags: PackedByteArray
	if ec_cache.has("place_pull_flags"):
		place_pull_flags = ec_cache["place_pull_flags"] as PackedByteArray
		if place_pull_flags.size() != n_places:
			place_pull_flags.resize(n_places)
	else:
		place_pull_flags = PackedByteArray()
		place_pull_flags.resize(n_places)
		ec_cache["place_pull_flags"] = place_pull_flags
	place_pull_flags.fill(0)
	var auc_ps: Dictionary = sf["auc_place_set"] as Dictionary
	if not auc_ps.is_empty():
		for pk in auc_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 1
	var sr_ps: Dictionary = sf["sr_place_set"] as Dictionary
	if not sr_ps.is_empty():
		for pk in sr_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 2
	var rel_ps: Dictionary = sf["relic_place_set"] as Dictionary
	if not rel_ps.is_empty():
		for pk in rel_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 4
	var cri_ps: Dictionary = sf["crisis_place_set"] as Dictionary
	if not cri_ps.is_empty():
		for pk in cri_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 8
	var war_ps: Dictionary = sf["war_place_set"] as Dictionary
	if not war_ps.is_empty():
		for pk in war_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 16

	var reg_pull_flags: PackedByteArray
	if ec_cache.has("reg_pull_flags"):
		reg_pull_flags = ec_cache["reg_pull_flags"] as PackedByteArray
		if reg_pull_flags.size() != n_regs:
			reg_pull_flags.resize(n_regs)
	else:
		reg_pull_flags = PackedByteArray()
		reg_pull_flags.resize(n_regs)
		ec_cache["reg_pull_flags"] = reg_pull_flags
	reg_pull_flags.fill(0)
	var auc_rs: Dictionary = sf["auc_region_set"] as Dictionary
	if not auc_rs.is_empty():
		for rk in auc_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 1
	var sr_rs: Dictionary = sf["sr_region_set"] as Dictionary
	if not sr_rs.is_empty():
		for rk in sr_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 2
	var rel_rs: Dictionary = sf["relic_region_set"] as Dictionary
	if not rel_rs.is_empty():
		for rk in rel_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 4
	var trn_rs: Dictionary = sf["trn_region_set"] as Dictionary
	if not trn_rs.is_empty():
		for rk in trn_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 8
	var cri_rs: Dictionary = sf["crisis_region_set"] as Dictionary
	if not cri_rs.is_empty():
		for rk in cri_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 16
	var war_rs: Dictionary = sf["war_region_set"] as Dictionary
	if not war_rs.is_empty():
		for rk in war_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 32
	var hub_rs: Dictionary = sf["hub_region_set"] as Dictionary
	if not hub_rs.is_empty():
		for rk in hub_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 64

	var sect_has_war_front: PackedByteArray
	if ec_cache.has("sect_has_war_front"):
		sect_has_war_front = ec_cache["sect_has_war_front"] as PackedByteArray
		if sect_has_war_front.size() != n_sects:
			sect_has_war_front.resize(n_sects)
	else:
		sect_has_war_front = PackedByteArray()
		sect_has_war_front.resize(n_sects)
		ec_cache["sect_has_war_front"] = sect_has_war_front
	sect_has_war_front.fill(0)
	var wf_dict: Dictionary = sf["war_fronts"] as Dictionary
	if not wf_dict.is_empty():
		for sk in wf_dict:
			var si_v: Variant = sid_to_idx.get(sk)
			if si_v != null:
				sect_has_war_front[int(si_v)] = 1

	var params := {
		"db_id": db.get_instance_id(),
		"slot_recs": db.slot_records_view(),
		"slot_ids": db.slot_ids_view(),
		"s2_place_ids": db.s2_place_idx_to_id_view(),
		"person_slot": pslot,
		"traveling_idx": traveling_idx,
		"abs_season": abs_season,
		"rate_rival": int(tier_ctx.get("_rate_rival", 0)),
		"rate_enmity": int(tier_ctx.get("_rate_enmity", 0)),
		"has_tie_rates": bool(tier_ctx.get("_has_tie_rates", false)),
		"featured_cast_set": tier_ctx["featured_cast_set"],
		"claimed_slots": _pack_pid_set_to_slots(claimed_pids, pslot),
		"active_arc_slots": _pack_pid_set_to_slots(tier_ctx["active_arc_pids"] as Dictionary, pslot),
		"active_prodigy_slots": _pack_pid_set_to_slots(tier_ctx["active_prodigy_pids"] as Dictionary, pslot),
		"top50_slots": _pack_pid_set_to_slots(tier_ctx["top50_rating_pids"] as Dictionary, pslot),
		"relic_holder_slots": _pack_pid_set_to_slots(tier_ctx["unique_relic_holders"] as Dictionary, pslot),
		"mortal_tie_slots": _pack_pid_set_to_slots(tier_ctx["mortal_player_tie_pids"] as Dictionary, pslot) if is_embodied else PackedInt32Array(),
		"mortal_reloc_slots": _pack_pid_set_to_slots(tier_ctx["mortal_relocation_protected"] as Dictionary, pslot) if is_embodied else PackedInt32Array(),
		"cad_0": cad_0,
		"cad_1": cad_1,
		"cad_2": cad_2,
		"demote_idle": demote_idle,
		"is_embodied": is_embodied,
		"reveal_att": int(tier_ctx.get("reveal_att", DEFAULT_AMBITION_REVEAL_ATTITUDE)),
		"max_travel_seasons": max_travel_seasons,
		"goal_seed_prefix_hash": goal_seed_prefix_hash,
		"place_qi": packed_pl["place_qi"],
		"place_danger": packed_pl["place_danger"],
		"place_pull_flags": place_pull_flags,
		"reg_pull_flags": reg_pull_flags,
		"sect_has_war_front": sect_has_war_front,
		"has_hq": bool(sf["has_hq"]),
		"has_aucs": bool(sf["has_aucs"]),
		"has_srs": bool(sf["has_srs"]),
		"has_relics": bool(sf["has_relics"]),
		"has_trns": bool(sf["has_trns"]),
		"has_mkts": bool(sf["has_mkts"]),
		"has_sects": bool(sf["has_sects"]),
		"has_hubs": bool(sf["has_hubs"]),
		"has_war_regions": bool(sf["has_war_regions"]),
		"has_war_any": bool(sf["has_war_any"]),
		"has_crisis_regions": bool(sf["has_crisis_regions"]),
		"has_crisis_any": bool(sf["has_crisis_any"]),
		"median_qi": float(sf["median_qi"]),
		"top_qi_85": float(sf["top_qi_85"]),
		"sr_base_pull": float(sf["sr_base_pull"]),
		"relic_base_pull": float(sf["relic_base_pull"]),
		"base_weights": compiled["base_weights"],
		"realm_mins": compiled["realm_mins"],
		"realm_maxs": compiled["realm_maxs"],
		"requires_travel": compiled["requires_travel"],
		"is_reloc": compiled["is_reloc"],
		"tg0": compiled["tg0"],
		"tg1": compiled["tg1"],
		"tg2": compiled["tg2"],
		"goal_kinds": compiled["goal_kinds"],
		"cd_seasons": compiled["cd_seasons"],
		"ttl_seasons": compiled["ttl_seasons"],
		"c_ids": compiled["ids_packed"],
		"c_default_hooks": compiled["default_hooks"],
		"tb_min": float(compiled["tb_min"]),
		"tb_max": float(compiled["tb_max"]),
		"tp_min": float(compiled["tp_min"]),
		"tp_max": float(compiled["tp_max"]),
		"wp_min": float(compiled["wp_min"]),
		"wp_max": float(compiled["wp_max"]),
		"sr_p2c": snap.get("_sr_place_to_cycle", {}),
		"rel_p2i": snap.get("_relic_place_to_item", {}),
		"auc_p2i": snap.get("_auc_place_to_id", {}),
		"active_cycle_ids": snap.get("_active_cycle_ids", {}),
		"purse_buf": db.purse_buf_view(),
		"purse_dirty": db.purse_dirty_view(),
	}

	var sect_hq_map_c: Dictionary = snap.get("_sect_hq", {}) as Dictionary
	var sect_hq_pidx_c: PackedInt32Array
	if (
		ec_cache.has("sect_hq_pidx")
		and int(ec_cache.get("sect_hq_n_sects", -1)) == n_sects
		and int(ec_cache.get("sect_hq_n_places", -1)) == n_places
		and is_same(ec_cache.get("sect_hq_src", null), sect_hq_map_c)
	):
		sect_hq_pidx_c = ec_cache["sect_hq_pidx"] as PackedInt32Array
	else:
		sect_hq_pidx_c = PackedInt32Array()
		sect_hq_pidx_c.resize(n_sects)
		sect_hq_pidx_c.fill(-1)
		for sk in sect_hq_map_c:
			var si_v: Variant = sid_to_idx.get(sk, null)
			if si_v != null:
				var pi_v: Variant = place_to_idx.get(sect_hq_map_c[sk], null)
				if pi_v != null:
					sect_hq_pidx_c[int(si_v)] = int(pi_v)
		ec_cache["sect_hq_pidx"] = sect_hq_pidx_c
		ec_cache["sect_hq_n_sects"] = n_sects
		ec_cache["sect_hq_n_places"] = n_places
		ec_cache["sect_hq_src"] = sect_hq_map_c
	params["sect_hq_pidx"] = sect_hq_pidx_c

	if matrix != null and WorldSimBackend.ensure_travel_matrix_registered(matrix):
		var mat_key: String = matrix.cache_key()
		var place_region: Dictionary = sf["place_region"] as Dictionary
		var static_dest: Dictionary = _NpcWorldPull.get_packed_static_dest_arrays(snap, "s2:%d" % n_places, place_to_idx, reg_to_idx, n_regs)
		if not static_dest.is_empty():
			var sr_pr: Array = _pack_entry_list_to_mat(snap["secret_realms"] as Array, place_to_idx, reg_to_idx, place_region, "cycle_id")
			var auc_pr: Array = _pack_entry_list_to_mat(snap["auction_venues"] as Array, place_to_idx, reg_to_idx, place_region, "auction_id", true, abs_season)
			var trn_pr: Array = _pack_entry_list_to_mat(snap["tournaments"] as Array, place_to_idx, reg_to_idx, place_region, "cycle_id")
			var rel_pr: Array = _pack_entry_list_to_mat(snap["unclaimed_relics"] as Array, place_to_idx, reg_to_idx, place_region, "item_id")
			var hub_pr: Array = _pack_entry_list_to_mat(snap["scripted_hubs"] as Array, place_to_idx, reg_to_idx, place_region)

			var sp_arr: Array = snap.get("_sect_places", []) as Array
			var sect_places_pidx: PackedInt32Array
			if (
				ec_cache.has("sect_places_pidx")
				and int(ec_cache.get("sect_places_n_places", -1)) == n_places
				and is_same(ec_cache.get("sect_places_src", null), sp_arr)
			):
				sect_places_pidx = ec_cache["sect_places_pidx"] as PackedInt32Array
			else:
				sect_places_pidx = PackedInt32Array()
				sect_places_pidx.resize(sp_arr.size())
				var sp_k: int = 0
				for sp_id in sp_arr:
					var pi_v: Variant = place_to_idx.get(sp_id, null)
					if pi_v != null:
						sect_places_pidx[sp_k] = int(pi_v)
						sp_k += 1
				if sp_k != sect_places_pidx.size():
					sect_places_pidx.resize(sp_k)
				ec_cache["sect_places_pidx"] = sect_places_pidx
				ec_cache["sect_places_n_places"] = n_places
				ec_cache["sect_places_src"] = sp_arr

			var wf_offsets := PackedInt32Array()
			wf_offsets.resize(n_sects + 1)
			var wf_pidx := PackedInt32Array()
			if not wf_dict.is_empty():
				var wf_buckets: Array = []
				wf_buckets.resize(n_sects)
				for si in n_sects:
					wf_buckets[si] = null
				var tot_wf: int = 0
				for sk in wf_dict:
					var si_v: Variant = sid_to_idx.get(sk, null)
					if si_v != null:
						var lst: Array = wf_dict[sk] as Array
						wf_buckets[int(si_v)] = lst
						tot_wf += lst.size()
				wf_pidx.resize(tot_wf)
				var cw: int = 0
				for si in n_sects:
					wf_offsets[si] = cw
					var lst_v: Variant = wf_buckets[si]
					if lst_v is Array:
						for wp in lst_v as Array:
							var pi_v: Variant = place_to_idx.get(wp, null)
							if pi_v != null:
								wf_pidx[cw] = int(pi_v)
								cw += 1
				wf_offsets[n_sects] = cw
				if cw != tot_wf:
					wf_pidx.resize(cw)
			else:
				wf_offsets.fill(0)

			params["mat_key"] = mat_key
			params["place_to_mat_idx"] = matrix.s2_to_mat_idx(place_to_idx, n_places)
			params["sr_pidx"] = sr_pr[0]
			params["sr_ridx"] = sr_pr[1]
			params["sr_ref_ids"] = sr_pr[2]
			params["auc_pidx"] = auc_pr[0]
			params["auc_ridx"] = auc_pr[1]
			params["auc_ref_ids"] = auc_pr[2]
			params["auc_fire_season"] = auc_pr[3]
			params["trn_pidx"] = trn_pr[0]
			params["trn_ridx"] = trn_pr[1]
			params["trn_ref_ids"] = trn_pr[2]
			params["mkt_pidx"] = static_dest["mkt_pidx"]
			params["relic_pidx"] = rel_pr[0]
			params["relic_ridx"] = rel_pr[1]
			params["relic_ref_ids"] = rel_pr[2]
			params["hq_pidx"] = static_dest["hq_pidx"]
			params["hq_qi"] = static_dest["hq_qi"]
			params["hq_reg_offsets"] = static_dest["hq_reg_offsets"]
			params["hq_reg_pidx"] = static_dest["hq_reg_pidx"]
			params["hq_reg_qi"] = static_dest["hq_reg_qi"]
			params["safe_pidx"] = static_dest["safe_pidx"]
			params["safe_reg_offsets"] = static_dest["safe_reg_offsets"]
			params["safe_reg_pidx"] = static_dest["safe_reg_pidx"]
			params["hub_pidx"] = hub_pr[0]
			params["hub_ridx"] = hub_pr[1]
			params["sect_places_pidx"] = sect_places_pidx
			params["wf_offsets"] = wf_offsets
			params["wf_pidx"] = wf_pidx

	return WorldSimBackend.agency_eval_and_commit_cached(params)


static func _run_eval_due_native(
	db: WorldDB,
	gd: GameData,
	abs_season: int,
	cad_0: int,
	cad_1: int,
	cad_2: int,
	demote_idle: int,
	max_travel_seasons: int,
	goal_seed_prefix_hash: int,
	snap: Dictionary,
	sf: Dictionary,
	tier_ctx: Dictionary,
	compiled: Dictionary,
	traveling_idx: Dictionary,
	claimed_pids: Dictionary,
	matrix: _TravelCostMatrix
) -> Dictionary:
	var senior_rank_set: Dictionary = tier_ctx["senior_rank_set"] as Dictionary
	var rank_aliases: Dictionary = tier_ctx["rank_aliases"] as Dictionary
	db.ensure_agency_soa(gd, compiled, senior_rank_set, rank_aliases, str(compiled["cfg_sig"]))
	var soa: Dictionary = db.agency_soa_view()
	var pslot: Dictionary = db.person_slots_view()
	var slot_recs: Array = db.slot_records_view()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var sid_to_idx: Dictionary = db.s2_sid_to_idx_view()
	var reg_to_idx: Dictionary = db.s2_reg_to_idx_view()

	var n_places: int = place_to_idx.size()
	var n_sects: int = sid_to_idx.size()
	var n_regs: int = reg_to_idx.size()

	var ck_map: Dictionary = soa["ag_cast_key_map"] as Dictionary
	var feat_cast_set: Dictionary = tier_ctx["featured_cast_set"] as Dictionary
	var featured_cast_mask := PackedByteArray()
	featured_cast_mask.resize(ck_map.size())
	featured_cast_mask.fill(0)
	if not feat_cast_set.is_empty():
		for ck in feat_cast_set:
			var cki_v: Variant = ck_map.get(ck)
			if cki_v != null:
				featured_cast_mask[int(cki_v)] = 1

	var slot_tie_static_mask: PackedByteArray = (
		tier_ctx["_slot_tie_static_mask"] as PackedByteArray
		if tier_ctx.has("_slot_tie_static_mask")
		else db.ensure_agency_slot_tie_static_mask()
	)
	var hostile_soft_slots: PackedInt32Array = (
		tier_ctx["_hostile_soft_slots"] as PackedInt32Array
		if tier_ctx.has("_hostile_soft_slots")
		else PackedInt32Array()
	)

	var is_embodied: bool = bool(tier_ctx.get("is_embodied", false))
	var filter_params := {
		"living_slots": soa["living_slots"],
		"s2_flags": soa["s2_flags"],
		"s2_realm": soa["s2_realm"],
		"ag_phase_id": soa["ag_phase_id"],
		"ag_pid_lex_rank": soa["ag_pid_lex_rank"],
		"ag_person_flags": soa["ag_person_flags"],
		"ag_attitude": soa["ag_attitude"],
		"ag_cast_key_idx": soa["ag_cast_key_idx"],
		"ag_agent_flags": soa["ag_agent_flags"],
		"ag_sticky_tier": soa["ag_sticky_tier"],
		"ag_promoted_season": soa["ag_promoted_season"],
		"ag_last_notable": soa["ag_last_notable"],
		"ag_amb_expires": soa["ag_amb_expires"],
		"slot_tie_static_mask": slot_tie_static_mask,
		"hostile_soft_slots": hostile_soft_slots,
		"traveling_slots": _pack_pid_set_to_slots(traveling_idx, pslot),
		"claimed_slots": _pack_pid_set_to_slots(claimed_pids, pslot),
		"active_arc_slots": _pack_pid_set_to_slots(tier_ctx["active_arc_pids"] as Dictionary, pslot),
		"active_prodigy_slots": _pack_pid_set_to_slots(tier_ctx["active_prodigy_pids"] as Dictionary, pslot),
		"top50_slots": _pack_pid_set_to_slots(tier_ctx["top50_rating_pids"] as Dictionary, pslot),
		"relic_holder_slots": _pack_pid_set_to_slots(tier_ctx["unique_relic_holders"] as Dictionary, pslot),
		"mortal_tie_slots": _pack_pid_set_to_slots(tier_ctx["mortal_player_tie_pids"] as Dictionary, pslot) if is_embodied else PackedInt32Array(),
		"mortal_reloc_slots": _pack_pid_set_to_slots(tier_ctx["mortal_relocation_protected"] as Dictionary, pslot) if is_embodied else PackedInt32Array(),
		"featured_cast_mask": featured_cast_mask,
		"abs_season": abs_season,
		"cad_0": cad_0,
		"cad_1": cad_1,
		"cad_2": cad_2,
		"demote_idle": demote_idle,
		"is_embodied": is_embodied,
		"reveal_att": int(tier_ctx.get("reveal_att", DEFAULT_AMBITION_REVEAL_ATTITUDE)),
	}
	var fres: Dictionary = WorldSimBackend.agency_filter_due_batch(filter_params)
	if fres.is_empty():
		return {}

	var due_slots: PackedInt32Array = fres["due_slots"] as PackedInt32Array
	var n_due: int = due_slots.size()
	if n_due == 0:
		return {
			"eval_count": int(fres["eval_count"]),
			"demote_slots": fres["demote_slots"],
			"demote_floor": fres["demote_floor"],
			"demote_sticky": fres["demote_sticky"],
			"out_slots": PackedInt32Array(),
			"out_eff_tier": PackedByteArray(),
			"out_sticky": PackedByteArray(),
			"out_did_demote": PackedByteArray(),
			"out_chosen_idx": PackedInt32Array(),
			"out_dest_mat_idx": PackedInt32Array(),
			"out_eta": PackedInt32Array(),
			"out_rng_state": PackedInt64Array(),
		}

	# Live O(n_due) linh_thach >= 200.0 refresh (~0.08 ms), honoring deferred WorldDB._purse_buf!
	var purse_buf: PackedFloat64Array = db.purse_buf_view()
	var purse_dirty: PackedByteArray = db.purse_dirty_view()
	var has_purse_soa: bool = purse_buf.size() > 0 and purse_dirty.size() == purse_buf.size()
	var n_purse: int = purse_buf.size() if has_purse_soa else 0
	var due_lt200 := PackedByteArray()
	due_lt200.resize(n_due)
	for di in n_due:
		var sl_lt: int = due_slots[di]
		var lt_v: float
		if has_purse_soa and sl_lt >= 0 and sl_lt < n_purse and purse_dirty[sl_lt] == 1:
			lt_v = purse_buf[sl_lt]
		else:
			var p_d: Dictionary = slot_recs[sl_lt] as Dictionary
			lt_v = float(p_d["linh_thach"]) if p_d.has("linh_thach") else 0.0
		due_lt200[di] = 1 if lt_v >= 200.0 else 0

	var packed_pl: Dictionary = _NpcWorldPull.get_packed_place_arrays(snap, place_to_idx, n_places)

	var db_id_ec: int = db.get_instance_id()
	var ec_cache: Dictionary
	var ec_v: Variant = _db_caches.get(db_id_ec, null)
	if ec_v is Dictionary:
		ec_cache = ec_v as Dictionary
	else:
		ec_cache = {}
		_db_caches[db_id_ec] = ec_cache

	var place_pull_flags: PackedByteArray
	if ec_cache.has("place_pull_flags"):
		place_pull_flags = ec_cache["place_pull_flags"] as PackedByteArray
		if place_pull_flags.size() != n_places:
			place_pull_flags.resize(n_places)
	else:
		place_pull_flags = PackedByteArray()
		place_pull_flags.resize(n_places)
		ec_cache["place_pull_flags"] = place_pull_flags
	place_pull_flags.fill(0)
	var auc_ps: Dictionary = sf["auc_place_set"] as Dictionary
	if not auc_ps.is_empty():
		for pk in auc_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 1
	var sr_ps: Dictionary = sf["sr_place_set"] as Dictionary
	if not sr_ps.is_empty():
		for pk in sr_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 2
	var rel_ps: Dictionary = sf["relic_place_set"] as Dictionary
	if not rel_ps.is_empty():
		for pk in rel_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 4
	var cri_ps: Dictionary = sf["crisis_place_set"] as Dictionary
	if not cri_ps.is_empty():
		for pk in cri_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 8
	var war_ps: Dictionary = sf["war_place_set"] as Dictionary
	if not war_ps.is_empty():
		for pk in war_ps:
			var pi_v: Variant = place_to_idx.get(pk)
			if pi_v != null:
				place_pull_flags[int(pi_v)] |= 16

	var reg_pull_flags: PackedByteArray
	if ec_cache.has("reg_pull_flags"):
		reg_pull_flags = ec_cache["reg_pull_flags"] as PackedByteArray
		if reg_pull_flags.size() != n_regs:
			reg_pull_flags.resize(n_regs)
	else:
		reg_pull_flags = PackedByteArray()
		reg_pull_flags.resize(n_regs)
		ec_cache["reg_pull_flags"] = reg_pull_flags
	reg_pull_flags.fill(0)
	var auc_rs: Dictionary = sf["auc_region_set"] as Dictionary
	if not auc_rs.is_empty():
		for rk in auc_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 1
	var sr_rs: Dictionary = sf["sr_region_set"] as Dictionary
	if not sr_rs.is_empty():
		for rk in sr_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 2
	var rel_rs: Dictionary = sf["relic_region_set"] as Dictionary
	if not rel_rs.is_empty():
		for rk in rel_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 4
	var trn_rs: Dictionary = sf["trn_region_set"] as Dictionary
	if not trn_rs.is_empty():
		for rk in trn_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 8
	var cri_rs: Dictionary = sf["crisis_region_set"] as Dictionary
	if not cri_rs.is_empty():
		for rk in cri_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 16
	var war_rs: Dictionary = sf["war_region_set"] as Dictionary
	if not war_rs.is_empty():
		for rk in war_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 32
	var hub_rs: Dictionary = sf["hub_region_set"] as Dictionary
	if not hub_rs.is_empty():
		for rk in hub_rs:
			var ri_v: Variant = reg_to_idx.get(rk)
			if ri_v != null:
				reg_pull_flags[int(ri_v)] |= 64

	var sect_has_war_front: PackedByteArray
	if ec_cache.has("sect_has_war_front"):
		sect_has_war_front = ec_cache["sect_has_war_front"] as PackedByteArray
		if sect_has_war_front.size() != n_sects:
			sect_has_war_front.resize(n_sects)
	else:
		sect_has_war_front = PackedByteArray()
		sect_has_war_front.resize(n_sects)
		ec_cache["sect_has_war_front"] = sect_has_war_front
	sect_has_war_front.fill(0)
	var wf_dict: Dictionary = sf["war_fronts"] as Dictionary
	if not wf_dict.is_empty():
		for sk in wf_dict:
			var si_v: Variant = sid_to_idx.get(sk)
			if si_v != null:
				sect_has_war_front[int(si_v)] = 1

	var plan_params := {
		"due_slots": due_slots,
		"due_eff_tier": fres["due_eff_tier"],
		"due_sticky": fres["due_sticky"],
		"due_did_demote": fres["due_did_demote"],
		"due_reloc_prot": fres["due_reloc_prot"],
		"due_tie_mask": fres["due_tie_mask"],
		"due_lt200": due_lt200,
		"s2_realm": soa["s2_realm"],
		"s2_stage": soa["s2_stage"],
		"s2_sect_idx": soa["s2_sect_idx"],
		"s2_place_idx": soa["s2_place_idx"],
		"s2_reg_idx": soa["s2_reg_idx"],
		"ag_pid_bytes": soa["ag_pid_bytes"],
		"ag_pid_offsets": soa["ag_pid_offsets"],
		"ag_person_flags": soa["ag_person_flags"],
		"ag_agent_flags": soa["ag_agent_flags"],
		"ag_trait_sums": soa["ag_trait_sums"],
		"ag_cd_until": soa["ag_cd_until"],
		"place_qi": packed_pl["place_qi"],
		"place_danger": packed_pl["place_danger"],
		"place_pull_flags": place_pull_flags,
		"reg_pull_flags": reg_pull_flags,
		"sect_has_war_front": sect_has_war_front,
		"has_hq": bool(sf["has_hq"]),
		"has_aucs": bool(sf["has_aucs"]),
		"has_srs": bool(sf["has_srs"]),
		"has_relics": bool(sf["has_relics"]),
		"has_trns": bool(sf["has_trns"]),
		"has_mkts": bool(sf["has_mkts"]),
		"has_sects": bool(sf["has_sects"]),
		"has_hubs": bool(sf["has_hubs"]),
		"has_war_regions": bool(sf["has_war_regions"]),
		"has_war_any": bool(sf["has_war_any"]),
		"has_crisis_regions": bool(sf["has_crisis_regions"]),
		"has_crisis_any": bool(sf["has_crisis_any"]),
		"median_qi": float(sf["median_qi"]),
		"top_qi_85": float(sf["top_qi_85"]),
		"sr_base_pull": float(sf["sr_base_pull"]),
		"relic_base_pull": float(sf["relic_base_pull"]),
		"base_weights": compiled["base_weights"],
		"realm_mins": compiled["realm_mins"],
		"realm_maxs": compiled["realm_maxs"],
		"requires_travel": compiled["requires_travel"],
		"is_reloc": compiled["is_reloc"],
		"tg0": compiled["tg0"],
		"tg1": compiled["tg1"],
		"tg2": compiled["tg2"],
		"goal_kinds": compiled["goal_kinds"],
		"tb_min": float(compiled["tb_min"]),
		"tb_max": float(compiled["tb_max"]),
		"tp_min": float(compiled["tp_min"]),
		"tp_max": float(compiled["tp_max"]),
		"wp_min": float(compiled["wp_min"]),
		"wp_max": float(compiled["wp_max"]),
		"abs_season": abs_season,
		"max_travel_seasons": max_travel_seasons,
		"goal_seed_prefix_hash": goal_seed_prefix_hash,
	}

	var sect_hq_pidx_u := PackedInt32Array()
	sect_hq_pidx_u.resize(n_sects)
	sect_hq_pidx_u.fill(-1)
	var sect_hq_map_u: Dictionary = snap.get("_sect_hq", {}) as Dictionary
	for sk in sect_hq_map_u:
		var si_v: Variant = sid_to_idx.get(sk, null)
		if si_v != null:
			var pi_v: Variant = place_to_idx.get(sect_hq_map_u[sk], null)
			if pi_v != null:
				sect_hq_pidx_u[int(si_v)] = int(pi_v)
	plan_params["sect_hq_pidx"] = sect_hq_pidx_u

	if matrix != null and WorldSimBackend.ensure_travel_matrix_registered(matrix):
		var mat_key: String = matrix.cache_key()
		var place_region: Dictionary = sf["place_region"] as Dictionary
		var static_dest: Dictionary = _NpcWorldPull.get_packed_static_dest_arrays(snap, "s2:%d" % n_places, place_to_idx, reg_to_idx, n_regs)
		if not static_dest.is_empty():
			var sr_pr: Array = _pack_entry_list_to_mat(snap["secret_realms"] as Array, place_to_idx, reg_to_idx, place_region, "cycle_id")
			var auc_pr: Array = _pack_entry_list_to_mat(snap["auction_venues"] as Array, place_to_idx, reg_to_idx, place_region, "auction_id", true, abs_season)
			var trn_pr: Array = _pack_entry_list_to_mat(snap["tournaments"] as Array, place_to_idx, reg_to_idx, place_region, "cycle_id")
			var rel_pr: Array = _pack_entry_list_to_mat(snap["unclaimed_relics"] as Array, place_to_idx, reg_to_idx, place_region, "item_id")
			var hub_pr: Array = _pack_entry_list_to_mat(snap["scripted_hubs"] as Array, place_to_idx, reg_to_idx, place_region)

			var wf_offsets := PackedInt32Array()
			wf_offsets.resize(n_sects + 1)
			var wf_pidx := PackedInt32Array()
			if not wf_dict.is_empty():
				var wf_buckets: Array = []
				wf_buckets.resize(n_sects)
				for si in n_sects:
					wf_buckets[si] = null
				var tot_wf: int = 0
				for sk in wf_dict:
					var si_v: Variant = sid_to_idx.get(sk, null)
					if si_v != null:
						var lst: Array = wf_dict[sk] as Array
						wf_buckets[int(si_v)] = lst
						tot_wf += lst.size()
				wf_pidx.resize(tot_wf)
				var cw: int = 0
				for si in n_sects:
					wf_offsets[si] = cw
					var lst_v: Variant = wf_buckets[si]
					if lst_v is Array:
						for wp in lst_v as Array:
							var pi_v: Variant = place_to_idx.get(wp, null)
							if pi_v != null:
								wf_pidx[cw] = int(pi_v)
								cw += 1
				wf_offsets[n_sects] = cw
				if cw != tot_wf:
					wf_pidx.resize(cw)
			else:
				wf_offsets.fill(0)

			plan_params["mat_key"] = mat_key
			plan_params["place_to_mat_idx"] = matrix.s2_to_mat_idx(place_to_idx, n_places)
			plan_params["sr_pidx"] = sr_pr[0]
			plan_params["sr_ridx"] = sr_pr[1]
			plan_params["auc_pidx"] = auc_pr[0]
			plan_params["auc_ridx"] = auc_pr[1]
			plan_params["auc_fire_season"] = auc_pr[3]
			plan_params["trn_pidx"] = trn_pr[0]
			plan_params["trn_ridx"] = trn_pr[1]
			plan_params["mkt_pidx"] = static_dest["mkt_pidx"]
			plan_params["relic_pidx"] = rel_pr[0]
			plan_params["relic_ridx"] = rel_pr[1]
			plan_params["hq_pidx"] = static_dest["hq_pidx"]
			plan_params["hq_qi"] = static_dest["hq_qi"]
			plan_params["hq_reg_offsets"] = static_dest["hq_reg_offsets"]
			plan_params["hq_reg_pidx"] = static_dest["hq_reg_pidx"]
			plan_params["hq_reg_qi"] = static_dest["hq_reg_qi"]
			plan_params["safe_pidx"] = static_dest["safe_pidx"]
			plan_params["safe_reg_offsets"] = static_dest["safe_reg_offsets"]
			plan_params["safe_reg_pidx"] = static_dest["safe_reg_pidx"]
			plan_params["hub_pidx"] = hub_pr[0]
			plan_params["hub_ridx"] = hub_pr[1]
			plan_params["wf_offsets"] = wf_offsets
			plan_params["wf_pidx"] = wf_pidx

	var pres: Dictionary = WorldSimBackend.agency_score_and_plan_batch(plan_params)
	if pres.is_empty():
		return {}
	pres["eval_count"] = int(fres["eval_count"])
	pres["demote_slots"] = fres["demote_slots"]
	pres["demote_floor"] = fres["demote_floor"]
	pres["demote_sticky"] = fres["demote_sticky"]
	return pres


static func _compile_snap_fast(snap: Dictionary) -> Dictionary:
	var war_p: Dictionary = snap.get("_war_place_set", {}) as Dictionary
	var war_r: Dictionary = snap.get("_war_region_set", {}) as Dictionary
	var crisis_p: Dictionary = snap.get("_crisis_place_set", {}) as Dictionary
	var crisis_r: Dictionary = snap.get("_crisis_region_set", {}) as Dictionary
	return {
		"place_region": snap.get("_place_region", {}) as Dictionary,
		"place_qi": snap.get("_place_qi", {}) as Dictionary,
		"place_danger": snap.get("_place_danger", {}) as Dictionary,
		"sect_hq": snap.get("_sect_hq", {}) as Dictionary,
		"war_fronts": snap.get("war_fronts", {}) as Dictionary,
		"war_place_set": war_p,
		"war_region_set": war_r,
		"has_war_regions": not war_r.is_empty(),
		"has_war_any": not war_p.is_empty() or not war_r.is_empty(),
		"crisis_place_set": crisis_p,
		"crisis_region_set": crisis_r,
		"has_crisis_regions": not crisis_r.is_empty(),
		"has_crisis_any": not crisis_p.is_empty() or not crisis_r.is_empty(),
		"auc_place_set": snap.get("_auction_place_set", {}) as Dictionary,
		"auc_region_set": snap.get("_auction_region_set", {}) as Dictionary,
		"sr_place_set": snap.get("_sr_place_set", {}) as Dictionary,
		"sr_region_set": snap.get("_sr_region_set", {}) as Dictionary,
		"relic_place_set": snap.get("_relic_place_set", {}) as Dictionary,
		"relic_region_set": snap.get("_relic_region_set", {}) as Dictionary,
		"trn_region_set": snap.get("_trn_region_set", {}) as Dictionary,
		"hub_region_set": snap.get("_hub_region_set", {}) as Dictionary,
		"has_hq": bool(snap.get("_has_hq", false)),
		"has_aucs": bool(snap.get("_has_aucs", false)),
		"has_srs": bool(snap.get("_has_srs", false)),
		"has_relics": bool(snap.get("_has_relics", false)),
		"has_trns": bool(snap.get("_has_trns", false)),
		"has_mkts": bool(snap.get("_has_mkts", false)),
		"has_sects": bool(snap.get("_has_sects", false)),
		"has_hubs": bool(snap.get("_has_hubs", false)),
		"median_qi": float(snap.get("_median_qi", 1.0)),
		"top_qi_85": float(snap.get("_top_qi_85", 0.85)),
		"sr_base_pull": float(snap.get("_sr_base_pull", 0.0)),
		"relic_base_pull": float(snap.get("_relic_base_pull", 0.0)),
	}


static func _score_and_select_ambition_fast(
	p: Dictionary,
	pid: String,
	tier: int,
	abs_season: int,
	snap: Dictionary,
	sf: Dictionary,
	compiled: Dictionary,
	weights_buf: PackedFloat64Array,
	traits_buf: Array[String],
	tie_flags_by_pid: Dictionary,
	is_embodied: bool,
	reveal_att: int,
	mortal_reloc_prot: Dictionary,
	goal_seed_prefix_hash: int,
	local_rng: RandomNumberGenerator,
	db: WorldDB = null
) -> int:
	var ids: Array[String] = compiled["ids"] as Array[String]
	var n: int = ids.size()
	if n == 0:
		return -1

	var base_weights: PackedFloat64Array = compiled["base_weights"] as PackedFloat64Array
	var realm_mins: PackedInt32Array = compiled["realm_mins"] as PackedInt32Array
	var realm_maxs: PackedInt32Array = compiled["realm_maxs"] as PackedInt32Array
	var req_travel_arr: PackedByteArray = compiled["requires_travel"] as PackedByteArray
	var is_reloc_arr: PackedByteArray = compiled["is_reloc"] as PackedByteArray
	var tg_arr: PackedFloat64Array = (
		compiled["tg0"] as PackedFloat64Array
		if tier <= 0
		else (compiled["tg1"] as PackedFloat64Array if tier == 1 else compiled["tg2"] as PackedFloat64Array)
	)
	var trait_weights: Array[Dictionary] = compiled["trait_weights"] as Array[Dictionary]
	var goal_kinds: PackedInt32Array = compiled["goal_kinds"] as PackedInt32Array
	var tb_min: float = float(compiled["tb_min"])
	var tb_max: float = float(compiled["tb_max"])
	var tp_min: float = float(compiled["tp_min"])
	var tp_max: float = float(compiled["tp_max"])
	var wp_min: float = float(compiled["wp_min"])
	var wp_max: float = float(compiled["wp_max"])
	var pull_cfg: Dictionary = compiled["pull_cfg"] as Dictionary

	var realm_idx: int = int(p.get("realm_index", 0))
	var sid_v: Variant = p.get("sect_id", "")
	var sect_id: String = sid_v as String if sid_v is String else str(sid_v).strip_edges()
	var loc_v: Variant = p.get("location_id", "")
	var cur_place: String = loc_v as String if loc_v is String else ""
	var cur_region: String = str((sf["place_region"] as Dictionary).get(cur_place, "")) if cur_place != "" else ""
	var cur_qi: float = float((sf["place_qi"] as Dictionary).get(cur_place, 1.0)) if cur_place != "" else 1.0

	var agent_v: Variant = p.get("agent", null)
	var has_cds: bool = false
	var cooldowns: Dictionary = {}
	if agent_v is Dictionary:
		var cds_v: Variant = (agent_v as Dictionary).get("goal_cooldowns", null)
		if cds_v is Dictionary and not (cds_v as Dictionary).is_empty():
			cooldowns = cds_v as Dictionary
			has_cds = true

	var reloc_protected: bool = false
	if is_embodied:
		reloc_protected = int(p.get("attitude", 0)) >= reveal_att or mortal_reloc_prot.has(pid)

	_fill_trait_ids_fast(p, traits_buf)
	var has_traits: bool = not traits_buf.is_empty()
	var has_mems: bool = p.has("memories") and p["memories"] is Array and not (p["memories"] as Array).is_empty()
	var mem_biases := PackedFloat64Array()
	if has_mems:
		mem_biases.resize(n)
		_NpcMemories.fill_memory_biases(p, ids, mem_biases)

	var has_feud_field: bool = (p.has("has_feud") and bool(p["has_feud"])) or (p.has("feud_count") and int(p["feud_count"]) > 0)
	var has_rival_field: bool = false
	if p.has("rival_id"):
		var rv_id: Variant = p["rival_id"]
		has_rival_field = (rv_id is String and (rv_id as String) != "") or (rv_id != null and str(rv_id).strip_edges() != "")
	var tie_mask: int = int(tie_flags_by_pid.get(pid, 0))
	if has_feud_field:
		tie_mask |= 1
	if has_rival_field:
		tie_mask |= 2

	var injured: bool = (p.has("injured_seasons") and int(p["injured_seasons"]) > 0) or (p.has("injured_this_season") and bool(p["injured_this_season"]))
	var is_bottleneck: bool = (p.has("bottleneck") and bool(p["bottleneck"])) or (p.has("qi_progress") and float(p["qi_progress"]) >= 0.85)
	var stage_val: int = int(p.get("stage", 0))

	# Hoist snapshot flags once per agent (zero repeated dictionary probes across the 9 goals).
	var has_hq: bool = bool(sf["has_hq"])
	var has_aucs: bool = bool(sf["has_aucs"])
	var has_srs: bool = bool(sf["has_srs"])
	var has_relics: bool = bool(sf["has_relics"])
	var has_trns: bool = bool(sf["has_trns"])
	var has_mkts: bool = bool(sf["has_mkts"])
	var has_sects: bool = bool(sf["has_sects"])
	var has_hubs: bool = bool(sf["has_hubs"])

	var total_w: float = 0.0
	var last_pos: int = -1

	for i in n:
		var base_w: float = base_weights[i]
		if base_w <= 0.0:
			weights_buf[i] = 0.0
			continue
		var gid: String = ids[i]
		if has_cds and cooldowns.has(gid) and abs_season < int(cooldowns[gid]):
			weights_buf[i] = 0.0
			continue
		if realm_idx < realm_mins[i] or realm_idx > realm_maxs[i]:
			weights_buf[i] = 0.0
			continue
		if reloc_protected and (is_reloc_arr[i] == 1 or req_travel_arr[i] == 1):
			weights_buf[i] = 0.0
			continue
		var tier_gate: float = tg_arr[i]
		if tier_gate <= 0.0:
			weights_buf[i] = 0.0
			continue

		var gk: int = goal_kinds[i]
		if gk == _GK_SERVE_SECT and sect_id == "":
			weights_buf[i] = 0.0
			continue
		if gk == _GK_EXPLORE_SR and not has_srs:
			weights_buf[i] = 0.0
			continue
		if gk == _GK_SEEK_TREASURE and not has_relics and not has_srs:
			weights_buf[i] = 0.0
			continue

		# Inline exact NpcWorldPull.score_pull + _compute_tie_pressure per canonical goal kind.
		var raw_pull: float = 0.0
		var raw_tp: float = 0.0
		match gk:
			_GK_SEEK_BREAKTHROUGH:
				raw_pull = 0.90 if is_bottleneck else (0.40 if stage_val >= 2 else 0.15)
				if has_hq:
					raw_pull += 0.35 if cur_qi < float(sf["top_qi_85"]) else 0.15
				if has_aucs:
					raw_pull += 0.30
					if cur_region != "" and (sf["auc_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.15
				if has_srs:
					raw_pull += 0.20
			_GK_HUNT_RIVAL:
				if has_feud_field or has_rival_field:
					raw_pull = 0.95
				if sect_id != "" and (sf["war_fronts"] as Dictionary).has(sect_id):
					raw_pull += 0.65
				elif bool(sf["has_war_regions"]) and cur_region != "" and (sf["war_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.25
				if has_trns:
					raw_pull += 0.30
				if raw_pull > 0.0 and realm_idx >= 1:
					raw_pull += 0.10
				if (tie_mask & 1) != 0:
					raw_tp += 1.6
				if (tie_mask & 2) != 0:
					raw_tp += 0.7
			_GK_EXPLORE_SR:
				raw_pull = float(sf["sr_base_pull"])
				if cur_place != "":
					if cur_region != "" and (sf["sr_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.40
					if (sf["sr_place_set"] as Dictionary).has(cur_place):
						raw_pull += 0.25
				if realm_idx >= 1:
					raw_pull += 0.15
			_GK_SEEK_TREASURE:
				if has_relics:
					raw_pull = float(sf["relic_base_pull"])
					if cur_place != "":
						if cur_region != "" and (sf["relic_region_set"] as Dictionary).has(cur_region):
							raw_pull += 0.40
						if (sf["relic_place_set"] as Dictionary).has(cur_place):
							raw_pull += 0.30
					if realm_idx >= 1:
						raw_pull += 0.15
				else:
					raw_pull = 0.35
			_GK_SERVE_SECT:
				if (sf["war_fronts"] as Dictionary).has(sect_id):
					raw_pull = 1.25
				if has_trns:
					raw_pull += 0.45
					if cur_region != "" and (sf["trn_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.20
				if bool(sf["has_crisis_regions"]) and cur_region != "" and (sf["crisis_region_set"] as Dictionary).has(cur_region):
					raw_pull += 0.40
				raw_pull += 0.20
				if p.has("sect_rank") and _SENIOR_RANK_SET.has(p["sect_rank"]):
					raw_pull += 0.15
				var hq_id_s: String = str((sf["sect_hq"] as Dictionary).get(sect_id, ""))
				if hq_id_s != "" and cur_place != "" and cur_place != hq_id_s:
					raw_pull += 2.20
			_GK_TRADE_OR_AUCTION:
				if has_aucs:
					raw_pull = 0.95
					if cur_place != "":
						if cur_region != "" and (sf["auc_region_set"] as Dictionary).has(cur_region):
							raw_pull += 0.40
						if (sf["auc_place_set"] as Dictionary).has(cur_place):
							raw_pull += 0.25
				if has_trns:
					raw_pull += 0.30
					if cur_place != "" and cur_region != "" and (sf["trn_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.20
				if has_mkts:
					raw_pull += 0.25
					var live_lt: float = (
						db.peek_purse(pid)
						if db != null
						else (float(p["linh_thach"]) if p.has("linh_thach") else 0.0)
					)
					if live_lt >= 200.0:
						raw_pull += 0.20
			_GK_SEEK_MASTER_OR_DAO_LU:
				var no_master: bool = not p.has("master_id") or str(p["master_id"]) == ""
				var no_partner: bool = (
					(not p.has("dao_lu_id") or str(p["dao_lu_id"]) == "")
					and (not p.has("marital_status") or str(p["marital_status"]) != "married")
				)
				if no_master or no_partner:
					raw_pull = 0.55
				if sect_id == "" and has_sects:
					raw_pull += 0.35
				if has_trns:
					raw_pull += 0.35
				if has_hubs:
					raw_pull += 0.30
				if has_aucs:
					raw_pull += 0.20
				if (tie_mask & 4) != 0:
					raw_tp += 0.8
				if (tie_mask & 8) != 0:
					raw_tp += 0.4
			_GK_FLEE_DANGER:
				if bool(sf["has_crisis_any"]):
					if cur_place != "" and (sf["crisis_place_set"] as Dictionary).has(cur_place):
						raw_pull += 1.20
					elif cur_region != "" and (sf["crisis_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.75
				if bool(sf["has_war_any"]):
					if cur_place != "" and (sf["war_place_set"] as Dictionary).has(cur_place):
						raw_pull += 0.95
					elif cur_region != "" and (sf["war_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.40
				var pdanger: int = int((sf["place_danger"] as Dictionary).get(cur_place, 1))
				if pdanger >= realm_idx + 3:
					raw_pull += 0.45
				if injured:
					raw_pull += 0.50
				if (tie_mask & 1) != 0 and (injured or realm_idx <= 1):
					raw_tp = 0.8
			_GK_WANDER_FOR_FATE:
				if has_hubs:
					raw_pull = 0.70
					if cur_place != "" and cur_region != "" and (sf["hub_region_set"] as Dictionary).has(cur_region):
						raw_pull += 0.35
				if has_srs or has_relics:
					raw_pull += 0.30
				if sect_id == "":
					raw_pull += 0.30
				if has_hq and cur_qi < float(sf["median_qi"]):
					raw_pull += 0.25
			_GK_CULTIVATE_DILIGENTLY:
				raw_pull = 0.20
				if cur_qi >= float(sf["top_qi_85"]):
					raw_pull += 0.65
				elif cur_qi >= float(sf["median_qi"]):
					raw_pull += 0.35
				if cur_place != "" and ((sf["crisis_place_set"] as Dictionary).has(cur_place) or (sf["war_place_set"] as Dictionary).has(cur_place)):
					raw_pull -= 0.25
				if sect_id != "" and cur_place != "":
					var hq_id_c: String = str((sf["sect_hq"] as Dictionary).get(sect_id, ""))
					if hq_id_c != "":
						if cur_place == hq_id_c:
							raw_pull += 0.50
						else:
							raw_pull = 0.0
			_:
				raw_pull = _NpcWorldPull.score_pull(p, gid, snap, pull_cfg)
				raw_tp = _compute_tie_pressure(gid, tie_mask, realm_idx, injured)

		var wp: float = clampf(raw_pull, wp_min, wp_max)
		var tp: float = clampf(raw_tp, tp_min, tp_max)
		if (gk == _GK_FLEE_DANGER or gk == _GK_HUNT_RIVAL) and wp <= 0.0 and tp <= 0.0:
			weights_buf[i] = 0.0
			continue

		var tb_raw: float = 0.0
		if has_traits:
			var tw: Dictionary = trait_weights[i]
			if not tw.is_empty():
				for tid in traits_buf:
					var tv: Variant = tw.get(tid, null)
					if tv != null:
						tb_raw += float(tv)
		if gk == _GK_SEEK_BREAKTHROUGH:
			if is_bottleneck:
				tb_raw += 0.35
			elif stage_val >= 2:
				tb_raw += 0.15
		elif gk == _GK_WANDER_FOR_FATE and realm_idx == 0 and sect_id == "":
			tb_raw += 0.15
		elif gk == _GK_FLEE_DANGER and injured:
			tb_raw += 0.35
		elif gk == _GK_CULTIVATE_DILIGENTLY and sect_id != "" and cur_place != "":
			var hq_id_tb: String = str((sf["sect_hq"] as Dictionary).get(sect_id, ""))
			if hq_id_tb != "" and cur_place != hq_id_tb:
				tb_raw -= 0.80
		elif gk == _GK_SERVE_SECT and sect_id != "" and cur_place != "":
			var hq_id_st: String = str((sf["sect_hq"] as Dictionary).get(sect_id, ""))
			if hq_id_st != "" and cur_place != hq_id_st:
				tb_raw += 1.20

		var tb: float = clampf(tb_raw, tb_min, tb_max)
		var mb: float = mem_biases[i] if has_mems else 0.0
		var w: float = base_w * maxf(0.0, 1.0 + tb + mb + tp + wp) * tier_gate
		weights_buf[i] = w
		if w > 0.0:
			total_w += w
			last_pos = i

	if total_w <= 0.0 or last_pos < 0:
		return -1

	local_rng.seed = RngUtils.stable_hash_continue(goal_seed_prefix_hash, pid + ":goal")
	var roll: float = local_rng.randf() * total_w
	var acc: float = 0.0
	for i in n:
		var w: float = weights_buf[i]
		if w > 0.0:
			acc += w
			if roll < acc:
				return i
	return last_pos


static func _fill_trait_ids_fast(p: Dictionary, out: Array[String]) -> void:
	out.clear()
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					if raw_t is String:
						var s: String = raw_t as String
						if s != "":
							out.append(s)
					elif raw_t is Dictionary:
						var id_v: Variant = (raw_t as Dictionary).get("id", "")
						if id_v is String:
							if (id_v as String) != "":
								out.append(id_v as String)
						elif id_v != null:
							var ids: String = str(id_v).strip_edges()
							if ids != "":
								out.append(ids)
	elif nt_v is Array:
		for raw_t in nt_v as Array:
			if raw_t is String:
				var s: String = raw_t as String
				if s != "":
					out.append(s)
			elif raw_t is Dictionary:
				var id_v: Variant = (raw_t as Dictionary).get("id", "")
				if id_v is String:
					if (id_v as String) != "":
						out.append(id_v as String)
				elif id_v != null:
					var ids: String = str(id_v).strip_edges()
					if ids != "":
						out.append(ids)


static func _tie_soft_is_live(
	soft: Dictionary, skind: String, ties_cfg: Dictionary, has_rates: bool, abs_season: int
) -> bool:
	if skind == "enmity" and soft.get("dir", null) is Dictionary:
		var dir_d: Dictionary = soft["dir"] as Dictionary
		for raw_part in dir_d.values():
			if not (raw_part is Dictionary):
				continue
			var part: Dictionary = raw_part as Dictionary
			var s_val: int = (
				Ties.s_now(ties_cfg, "enmity", part, abs_season)
				if has_rates
				else int(part.get("s", 0))
			)
			if s_val > 0:
				return true
		return false
	var s_cur: int = (
		Ties.s_now(ties_cfg, skind, soft, abs_season)
		if has_rates
		else int(soft.get("s", 0))
	)
	return s_cur > 0


static func _resolve_cfg(gd: GameData, cfg: Dictionary) -> Dictionary:
	if not cfg.is_empty():
		return cfg
	if gd != null and gd.registry != null and gd.registry.has_file("npc_agency"):
		return gd.npc_agency()
	return {}


static func _index_ambitions(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var ambs_v: Variant = cfg.get("ambitions", null)
	if ambs_v is Array:
		for raw_a in ambs_v as Array:
			if raw_a is Dictionary:
				var gid: String = str((raw_a as Dictionary).get("id", "")).strip_edges()
				if gid != "":
					out[gid] = raw_a as Dictionary
	return out


static func _is_eligible_cultivator(p: Dictionary) -> bool:
	return (
		bool(p.get("alive", false))
		and not bool(p.get("is_beast", false))
		and not bool(p.get("is_player", false))
	)


static func _build_senior_rank_set(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = _SENIOR_RANK_SET.duplicate()
	var custom_v: Variant = cfg.get("senior_and_core_ranks", null)
	if custom_v is Array:
		for raw_r in custom_v as Array:
			var rs: String = str(raw_r).strip_edges().to_lower()
			if rs != "":
				out[rs] = true
	return out


static func _build_rank_alias_map(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = _DEFAULT_RANK_ALIASES.duplicate()
	var custom_v: Variant = cfg.get("senior_rank_aliases", null)
	if custom_v is Dictionary:
		for k in custom_v as Dictionary:
			var ks: String = str(k).strip_edges().to_lower()
			var vs: String = str((custom_v as Dictionary)[k]).strip_edges().to_lower()
			if ks != "" and vs != "":
				out[ks] = vs
	return out


static func _is_unique_relic(it: Dictionary) -> bool:
	if bool(it.get("destroyed", false)):
		return false
	if bool(it.get("unique", false)) or bool(it.get("legendary", false)):
		return true
	if str(it.get("named", "")).strip_edges() != "" or str(it.get("named_id", "")).strip_edges() != "":
		return true
	var rar: String = str(it.get("rarity", "")).strip_edges().to_lower()
	return _LEGENDARY_RARITIES.has(rar)


static func _tie_has_live_hostile_soft(t: Dictionary, ties_cfg: Dictionary, abs_season: int) -> bool:
	var soft_v: Variant = t.get("soft", null)
	if not (soft_v is Dictionary):
		return false
	var soft: Dictionary = soft_v as Dictionary
	var skind: String = str(soft.get("kind", "")).strip_edges().to_lower()
	if skind != "rival" and skind != "enmity":
		return false
	var has_rates: bool = not ties_cfg.is_empty() and ties_cfg.get("rate", null) is Dictionary
	if skind == "enmity" and soft.get("dir", null) is Dictionary:
		var dir_d: Dictionary = soft["dir"] as Dictionary
		for raw_part in dir_d.values():
			if not (raw_part is Dictionary):
				continue
			var part: Dictionary = raw_part as Dictionary
			var s_val: int = (
				Ties.s_now(ties_cfg, "enmity", part, abs_season)
				if has_rates
				else int(part.get("s", 0))
			)
			if s_val > 0:
				return true
		return false
	var s_cur: int = (
		Ties.s_now(ties_cfg, skind, soft, abs_season)
		if has_rates
		else int(soft.get("s", 0))
	)
	return s_cur > 0


static func _collect_quest_npc_ids(q: Dictionary, people_tbl: Dictionary, out: Dictionary) -> void:
	for fk in ["giver_id", "offerer_id", "target_id", "npc_id", "adversary_id", "contact_id"]:
		var cid: String = str(q.get(fk, "")).strip_edges()
		if cid != "" and people_tbl.has(cid):
			out[cid] = true
	var slots_v: Variant = q.get("slots", null)
	if slots_v is Dictionary:
		for raw_sv in (slots_v as Dictionary).values():
			var sid: String = str(raw_sv).strip_edges()
			if sid != "" and people_tbl.has(sid):
				out[sid] = true
	var plan_v: Variant = q.get("plan", null)
	var stages_v: Variant = (
		(plan_v as Dictionary).get("stages", q.get("stages", null))
		if plan_v is Dictionary
		else q.get("stages", null)
	)
	if stages_v is Array:
		for raw_st in stages_v as Array:
			if not (raw_st is Dictionary):
				continue
			var st: Dictionary = raw_st as Dictionary
			for sfk in ["target_id", "npc_id", "giver_id", "recipient_id"]:
				var sid: String = str(st.get(sfk, "")).strip_edges()
				if sid != "" and people_tbl.has(sid):
					out[sid] = true


static func _collect_story_npc_ids(st: Dictionary, people_tbl: Dictionary, out: Dictionary) -> void:
	for fk in ["root_id", "npc_id", "target_id"]:
		var cid: String = str(st.get(fk, "")).strip_edges()
		if cid != "" and people_tbl.has(cid):
			out[cid] = true
	for dk in ["roles", "scopes", "actors", "cast"]:
		var dv: Variant = st.get(dk, null)
		if dv is Dictionary:
			for raw_v in (dv as Dictionary).values():
				var sid: String = str(raw_v).strip_edges()
				if sid != "" and people_tbl.has(sid):
					out[sid] = true
		elif dv is Array:
			for raw_v in dv as Array:
				var sid: String = str(raw_v).strip_edges()
				if sid != "" and people_tbl.has(sid):
					out[sid] = true


static func _collect_claimed_pids(
	db: WorldDB, abs_season: int, ctx: Dictionary, non_arc_out: Variant = null
) -> Dictionary:
	var out: Dictionary = {}
	var claims_v: Variant = ctx.get("actor_claims", null)
	if not (claims_v is Dictionary):
		var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
		if arcs_v is Dictionary:
			claims_v = (arcs_v as Dictionary).get("actor_claims", null)
	if not (claims_v is Dictionary):
		return out
	var fill_non_arc: bool = non_arc_out is Dictionary
	var na_d: Dictionary = non_arc_out as Dictionary if fill_non_arc else {}
	for raw_pid in claims_v as Dictionary:
		var entry_v: Variant = (claims_v as Dictionary)[raw_pid]
		if not (entry_v is Dictionary):
			continue
		var entry: Dictionary = entry_v as Dictionary
		if int(entry.get("until_season", -1)) < abs_season:
			continue
		var owner_s: String = str(entry.get("owner", ""))
		var ref_s: String = str(entry.get("ref_id", "")).strip_edges()
		if _ACTOR_CLAIM_OWNERS.has(owner_s) and ref_s != "":
			var spid: String = raw_pid as String if raw_pid is String else str(raw_pid)
			out[spid] = true
			if fill_non_arc and owner_s != "arc":
				na_d[spid] = true
	return out


static func _extract_trait_ids(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid: String = (
						str((raw_t as Dictionary).get("id", "")).strip_edges()
						if raw_t is Dictionary
						else str(raw_t).strip_edges()
					)
					if tid != "":
						out.append(tid)
	elif nt_v is Array:
		for raw_t in nt_v as Array:
			var tid: String = (
				str((raw_t as Dictionary).get("id", "")).strip_edges()
				if raw_t is Dictionary
				else str(raw_t).strip_edges()
			)
			if tid != "":
				out.append(tid)
	return out


static func _compute_trait_and_stage_bias(
	p: Dictionary, amb: Dictionary, traits: Array[String], realm_idx: int, snap: Dictionary = {}
) -> float:
	var bias: float = 0.0
	var tw_v: Variant = amb.get("trait_weights", null)
	if tw_v is Dictionary and not traits.is_empty():
		var tw: Dictionary = tw_v as Dictionary
		for tid in traits:
			if tw.has(tid):
				bias += float(tw[tid])
	var gid: String = str(amb.get("id", ""))
	if gid == "seek_breakthrough":
		if bool(p.get("bottleneck", false)) or float(p.get("qi_progress", 0.0)) >= 0.85:
			bias += 0.35
		elif int(p.get("stage", 0)) >= 2:
			bias += 0.15
	elif gid == "wander_for_fate" and realm_idx == 0 and str(p.get("sect_id", "")).strip_edges() == "":
		bias += 0.15
	elif gid == "flee_danger" and (int(p.get("injured_seasons", 0)) > 0 or bool(p.get("injured_this_season", false))):
		bias += 0.35
	elif gid == GOAL_CULTIVATE_DILIGENTLY:
		var sid_c: String = str(p.get("sect_id", "")).strip_edges()
		var cur_pl_c: String = str(p.get("location_id", "")).strip_edges()
		var sh_v: Variant = snap.get("_sect_hq", null)
		if sid_c != "" and cur_pl_c != "" and sh_v is Dictionary:
			var hq_id_c: String = str((sh_v as Dictionary).get(sid_c, ""))
			if hq_id_c != "" and cur_pl_c != hq_id_c:
				bias -= 0.80
	elif gid == "serve_sect":
		var sid_s: String = str(p.get("sect_id", "")).strip_edges()
		var cur_pl_s: String = str(p.get("location_id", "")).strip_edges()
		var sh_s_v: Variant = snap.get("_sect_hq", null)
		if sid_s != "" and cur_pl_s != "" and sh_s_v is Dictionary:
			var hq_id_s: String = str((sh_s_v as Dictionary).get(sid_s, ""))
			if hq_id_s != "" and cur_pl_s != hq_id_s:
				bias += 1.20
	return bias


static func _tie_mask_for_person(p: Dictionary, pid: String, db: WorldDB, tier_ctx: Dictionary) -> int:
	if not tier_ctx.is_empty() and tier_ctx.has("tie_flags_by_pid"):
		var mask_c: int = int((tier_ctx["tie_flags_by_pid"] as Dictionary).get(pid, 0))
		if bool(p.get("has_feud", false)) or int(p.get("feud_count", 0)) > 0:
			mask_c |= 1
		if str(p.get("rival_id", "")).strip_edges() != "":
			mask_c |= 2
		return mask_c

	var mask: int = 0
	if bool(p.get("has_feud", false)) or int(p.get("feud_count", 0)) > 0:
		mask |= 1
	if str(p.get("rival_id", "")).strip_edges() != "":
		mask |= 2
	if db != null and pid != "":
		for raw_t in db.ties_of_any(pid):
			if not (raw_t is Dictionary):
				continue
			var t: Dictionary = raw_t as Dictionary
			var fv: Variant = t.get("feud", null)
			if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
				mask |= 1
			var sv: Variant = t.get("soft", null)
			if sv is Dictionary:
				var sk: String = str((sv as Dictionary).get("kind", ""))
				if sk == "rival" or sk == "enmity":
					mask |= 2
			var pv: Variant = t.get("pin", null)
			if pv is Dictionary:
				var pd: Dictionary = pv as Dictionary
				if bool(pd.get("dao_lu", false)):
					mask |= 4
				if bool(pd.get("ket_nghia", false)) or str(pd.get("su_do", "")).strip_edges() != "":
					mask |= 8
	return mask


static func _compute_tie_pressure(gid: String, tie_mask: int, realm_idx: int, injured: bool) -> float:
	var has_feud: bool = (tie_mask & 1) != 0
	var has_rival: bool = (tie_mask & 2) != 0
	var has_dao_lu: bool = (tie_mask & 4) != 0
	var has_bond: bool = (tie_mask & 8) != 0
	match gid:
		"hunt_rival", "pursue_vendetta":
			var tp: float = 0.0
			if has_feud:
				tp += 1.6
			if has_rival:
				tp += 0.7
			return tp
		"seek_master_or_dao_lu", "court_dao_companion":
			var tp2: float = 0.0
			if has_dao_lu:
				tp2 += 0.8
			if has_bond:
				tp2 += 0.4
			return tp2
		"flee_danger":
			if has_feud and (injured or realm_idx <= 1):
				return 0.8
			return 0.0
		_:
			return 0.0


static func _mobility_trait_mult(p: Dictionary) -> float:
	var mult: float = 1.0
	for tid in _extract_trait_ids(p):
		if _MOBILITY_HIGH_TRAITS.has(tid):
			mult *= 1.35
		elif _MOBILITY_LOW_TRAITS.has(tid):
			mult *= 0.60
	return clampf(mult, 0.5, 1.5)


# --- Standalone Direct Predicate Helpers (for unit calls without prebuilt tier_ctx) ---------------


static func _is_featured_cast_direct(db: WorldDB, gd: GameData, cast_key: String) -> bool:
	var cast_doc: Dictionary = gd.cast_life_events() if gd != null else {}
	var cast_st: Dictionary = {}
	if db != null:
		var st_v: Variant = db.table_view("world").get(_CastLifeEngine.WORLD_STATE_ID, null)
		if st_v is Dictionary:
			cast_st = st_v as Dictionary
	for raw_ck in _CastLifeEngine._featured_roster(cast_doc, cast_st):
		if str(raw_ck).strip_edges() == cast_key:
			return true
	return false


static func _is_active_arc_pid_direct(db: WorldDB, pid: String) -> bool:
	if db == null or pid == "":
		return false
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return false
	var active_v: Variant = (arcs_v as Dictionary).get("active", null)
	if not (active_v is Array):
		return false
	for raw_arc in active_v as Array:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var ast: String = str(arc.get("state", ""))
		if ast != "" and ast != "SEEDED" and ast != "STAGE_ACTIVE":
			continue
		var roles_v: Variant = arc.get("roles", null)
		if roles_v is Dictionary:
			for rv in (roles_v as Dictionary).values():
				if str(rv).strip_edges() == pid:
					return true
		elif roles_v is Array:
			for rv in roles_v as Array:
				if str(rv).strip_edges() == pid:
					return true
	return false


static func _is_active_prodigy_direct(db: WorldDB, pid: String, abs_season: int) -> bool:
	if db == null or pid == "":
		return false
	for raw_cyc in _EvergreenWorldCycles.get_active_cycles(db, abs_season, _EvergreenWorldCycles.CYCLE_PRODIGY_WAVE):
		if not (raw_cyc is Dictionary):
			continue
		var pids_v: Variant = (raw_cyc as Dictionary).get("prodigy_ids", null)
		if pids_v is Array:
			for raw_pp in pids_v as Array:
				if str(raw_pp).strip_edges() == pid:
					return true
	return false


static func _is_top50_rated_direct(db: WorldDB, pid: String) -> bool:
	if db == null or pid == "":
		return false
	var ratings_tbl: Dictionary = db.table_view(RatingService.TABLE)
	if not ratings_tbl.has(pid):
		return false
	var target_v: Variant = ratings_tbl.get(pid, null)
	if not (target_v is Dictionary) or str((target_v as Dictionary).get("state", "")) == RatingService.GONE:
		return false
	var target_rec: Dictionary = target_v as Dictionary
	var t_rated: bool = str(target_rec.get("state", "")) == RatingService.RATED
	var t_score: float = float(target_rec.get("base", 0.0)) + float(target_rec.get("offset", 0.0))
	var people_tbl: Dictionary = db.table_view("people")
	var better_count: int = 0
	for raw_rid in ratings_tbl:
		var rpid: String = str(raw_rid)
		if rpid == pid:
			continue
		var rv: Variant = ratings_tbl[raw_rid]
		if not (rv is Dictionary):
			continue
		var rd: Dictionary = rv as Dictionary
		if str(rd.get("state", "")) == RatingService.GONE:
			continue
		var pv: Variant = people_tbl.get(rpid, null)
		if not (pv is Dictionary) or not bool((pv as Dictionary).get("alive", false)) or bool((pv as Dictionary).get("is_beast", false)):
			continue
		var r_rated: bool = str(rd.get("state", "")) == RatingService.RATED
		var r_score: float = float(rd.get("base", 0.0)) + float(rd.get("offset", 0.0))
		var is_better: bool = false
		if r_rated != t_rated:
			is_better = r_rated
		elif not is_equal_approx(r_score, t_score):
			is_better = r_score > t_score
		else:
			is_better = rpid < pid
		if is_better:
			better_count += 1
			if better_count >= TOP_RATING_FLOOR_CUTOFF:
				return false
	return true


static func _holds_unique_relic_direct(db: WorldDB, pid: String) -> bool:
	if db == null or pid == "":
		return false
	for raw_it in db.items_of(pid):
		if raw_it is Dictionary and _is_unique_relic(raw_it as Dictionary):
			return true
	return false


static func _has_strong_tie_direct(db: WorldDB, gd: GameData, pid: String, abs_season: int) -> bool:
	if db == null or pid == "":
		return false
	var ties_cfg: Dictionary = Ties.cfg(gd) if (gd != null and Ties.enabled(gd)) else {}
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var pin_v: Variant = t.get("pin", null)
		if pin_v is Dictionary:
			var pin: Dictionary = pin_v as Dictionary
			if bool(pin.get("dao_lu", false)) or bool(pin.get("ket_nghia", false)) or str(pin.get("su_do", "")).strip_edges() != "":
				return true
		var fv: Variant = t.get("feud", null)
		if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
			return true
		if _tie_has_live_hostile_soft(t, ties_cfg, abs_season):
			return true
	return false


static func _has_strong_mortal_player_tie_direct(db: WorldDB, p: Dictionary, cfg: Dictionary) -> bool:
	if db == null or p.is_empty():
		return false
	var pl_id: String = db.player_id()
	if pl_id == "":
		return false
	var pl_rec_v: Variant = db.table_view("people").get(pl_id, null)
	if not (pl_rec_v is Dictionary) or not bool((pl_rec_v as Dictionary).get("alive", false)):
		return false
	var reveal_att: int = int(cfg.get("ambition_reveal_attitude", DEFAULT_AMBITION_REVEAL_ATTITUDE))
	if int(p.get("attitude", 0)) >= reveal_att:
		return true
	var pid: String = str(p.get("id", "")).strip_edges()
	if pid == "" or pid == pl_id:
		return false
	var t: Dictionary = db.tie_between(pid, pl_id)
	if t.is_empty():
		return false
	var fv: Variant = t.get("feud", null)
	if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
		return true
	var pv: Variant = t.get("pin", null)
	if pv is Dictionary:
		var pin: Dictionary = pv as Dictionary
		if (
			bool(pin.get("dao_lu", false))
			or bool(pin.get("ket_nghia", false))
			or str(pin.get("su_do", "")).strip_edges() != ""
			or bool(pin.get("companion", false))
			or bool(pin.get("kin", false))
		):
			return true
	return false


static func _collect_recent_beat_pids(db: WorldDB, event_ids: Array) -> Dictionary:
	var out: Dictionary = {}
	if db == null or event_ids.is_empty():
		return out
	var ev_tbl: Dictionary = db.table_view("events")
	for raw_eid in event_ids:
		var ev_v: Variant = ev_tbl.get(str(raw_eid), null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var etype: String = str(ev.get("type", ""))
		if etype == "npc_agency" or etype == "milestone_intent" or etype == "arc_seeded":
			continue
		if etype == "coloc_duel":
			var d_v: Variant = ev.get("data", null)
			if not (d_v is Dictionary) or (not bool((d_v as Dictionary).get("lethal", false)) and not bool((d_v as Dictionary).get("upset", false))):
				continue
		var ppl_v: Variant = ev.get("people", null)
		if ppl_v is Array:
			for raw_pid in ppl_v as Array:
				var pid: String = str(raw_pid)
				if pid != "":
					out[pid] = true
	return out


## Exact GDScript parity evaluator strictly for the small subset of living NPCs holding non-empty
## `people[pid]["memories"]` when native C++ eval handles all memoryless NPCs.
static func _eval_memory_pids_gdscript(
	db: WorldDB,
	gd: GameData,
	abs_season: int,
	cad_0: int,
	cad_1: int,
	cad_2: int,
	demote_idle: int,
	max_travel_seasons: int,
	goal_seed_prefix_hash: int,
	snap: Dictionary,
	snap_fast: Dictionary,
	tier_ctx: Dictionary,
	compiled_ambs: Dictionary,
	amb_by_id: Dictionary,
	traveling_idx: Dictionary,
	claimed_pids: Dictionary,
	memory_pids: Dictionary,
	matrix: _TravelCostMatrix
) -> Dictionary:
	var eval_count: int = 0
	var traveled_started: int = 0
	var people_tbl: Dictionary = db.table_view("people")
	var featured_cast_set: Dictionary = tier_ctx["featured_cast_set"] as Dictionary
	var active_arc_pids: Dictionary = tier_ctx["active_arc_pids"] as Dictionary
	var active_prodigy_pids: Dictionary = tier_ctx["active_prodigy_pids"] as Dictionary
	var senior_rank_set: Dictionary = tier_ctx["senior_rank_set"] as Dictionary
	var rank_aliases: Dictionary = tier_ctx["rank_aliases"] as Dictionary
	var top50_rating_pids: Dictionary = tier_ctx["top50_rating_pids"] as Dictionary
	var unique_relic_holders: Dictionary = tier_ctx["unique_relic_holders"] as Dictionary
	var mortal_player_tie_pids: Dictionary = tier_ctx["mortal_player_tie_pids"] as Dictionary
	var mortal_reloc_prot: Dictionary = tier_ctx["mortal_relocation_protected"] as Dictionary
	var is_embodied: bool = bool(tier_ctx.get("is_embodied", false))
	var reveal_att: int = int(tier_ctx.get("reveal_att", DEFAULT_AMBITION_REVEAL_ATTITUDE))
	var rate_rival: int = int(tier_ctx.get("_rate_rival", 0))
	var rate_enmity: int = int(tier_ctx.get("_rate_enmity", 0))
	var has_tie_rates: bool = bool(tier_ctx.get("_has_tie_rates", false))
	var has_claims: bool = not claimed_pids.is_empty()

	var place_region: Dictionary = snap.get("_place_region", {}) as Dictionary
	var crisis_regions: Dictionary = snap.get("_crisis_region_set", {}) as Dictionary
	var has_crisis_regions: bool = not crisis_regions.is_empty()
	var c_ids: Array[String] = compiled_ambs["ids"] as Array[String]
	var c_defs: Array[Dictionary] = compiled_ambs["defs"] as Array[Dictionary]
	var c_cds: PackedInt32Array = compiled_ambs["cd_seasons"] as PackedInt32Array
	var c_ttls: PackedInt32Array = compiled_ambs["ttl_seasons"] as PackedInt32Array
	var c_req_tr: PackedByteArray = compiled_ambs["requires_travel"] as PackedByteArray

	# Compute exact per-pid strong_tie & tie_flags directly from db.ties_of_any(pid) for memory_pids
	# so results are 100% bit-identical to Forced-GDScript regardless of fast_native_ties.
	var local_tie_flags: Dictionary = {}
	var due_pids: Array[String] = []
	var due_meta: Dictionary = {}
	var pslot_m: Dictionary = db.person_slots_view()
	var updated_slots := PackedInt32Array()

	for raw_mpid in memory_pids:
		var pid: String = str(raw_mpid)
		if pid == "" or traveling_idx.has(pid) or (has_claims and claimed_pids.has(pid)):
			continue
		var p_v: Variant = people_tbl.get(pid, null)
		if not (p_v is Dictionary):
			continue
		var p_ro: Dictionary = p_v as Dictionary
		if p_ro.get("alive") != true or p_ro.get("is_beast") == true or p_ro.get("is_player") == true:
			continue

		var agent_ro_v: Variant = p_ro.get("agent", null)
		var has_agent: bool = agent_ro_v is Dictionary
		var agent_ro: Dictionary = agent_ro_v as Dictionary if has_agent else {}

		# Compute structural floor_tier FIRST so we avoid O(deg) `ties_of_any(pid)` scans on
		# Tier-0/1 memory NPCs that are NOT due this season (~75-85% skip rate, 100% bit-identical).
		var realm_idx: int = int(p_ro.get("realm_index", 0))
		var floor_tier: int = 2
		var sr_v: Variant = p_ro.get("sect_rank", "")
		var raw_rank: String = sr_v as String if sr_v is String else str(sr_v).strip_edges().to_lower()
		var norm_rank: String = str(rank_aliases.get(raw_rank, raw_rank)) if raw_rank != "" else ""
		var has_arc_id: bool = has_agent and agent_ro.has("arc_id") and str(agent_ro["arc_id"]) != ""
		if (
			realm_idx >= 3
			or norm_rank == "tong_chu"
			or has_arc_id
			or p_ro.get("prior_player") == true
			or p_ro.get("evergreen_prodigy") == true
			or active_arc_pids.has(pid)
			or active_prodigy_pids.has(pid)
		):
			floor_tier = 0
		else:
			var ck_v: Variant = p_ro.get("cast_key", "")
			var cast_key: String = ck_v as String if ck_v is String else str(ck_v).strip_edges()
			if cast_key != "" and featured_cast_set.has(cast_key):
				floor_tier = 0
			elif (
				cast_key != ""
				or realm_idx >= 2
				or (raw_rank != "" and (senior_rank_set.has(norm_rank) or senior_rank_set.has(raw_rank)))
				or top50_rating_pids.has(pid)
				or unique_relic_holders.has(pid)
				or (is_embodied and (int(p_ro.get("attitude", 0)) >= reveal_att or mortal_player_tie_pids.has(pid)))
			):
				floor_tier = 1

		var ties_scanned: bool = false
		var t_mask_p: int = 0
		if floor_tier == 2:
			ties_scanned = true
			var has_strong_tie_p: bool = false
			for raw_t in db.ties_of_any(pid):
				if not (raw_t is Dictionary):
					continue
				var t: Dictionary = raw_t as Dictionary
				var fv: Variant = t.get("feud", null)
				if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
					has_strong_tie_p = true
					t_mask_p |= 1
				var pv_t: Variant = t.get("pin", null)
				if pv_t is Dictionary and not (pv_t as Dictionary).is_empty():
					var pin: Dictionary = pv_t as Dictionary
					if pin.get("dao_lu") == true:
						has_strong_tie_p = true
						t_mask_p |= 4
					if pin.get("ket_nghia") == true:
						has_strong_tie_p = true
						t_mask_p |= 8
					if pin.get("companion") == true:
						t_mask_p |= 8
					if pin.has("su_do"):
						var sdv: Variant = pin["su_do"]
						if (sdv is String and (sdv as String) != "") or (sdv != null and str(sdv).strip_edges() != ""):
							has_strong_tie_p = true
							t_mask_p |= 8
				var sv: Variant = t.get("soft", null)
				if sv is Dictionary and not (sv as Dictionary).is_empty():
					var soft: Dictionary = sv as Dictionary
					var sk_v: Variant = soft.get("kind", "")
					var live_h: bool = false
					if sk_v == "rival":
						var s_cur: int = int(soft.get("s", 0))
						if has_tie_rates:
							s_cur -= rate_rival * maxi(0, abs_season - int(soft.get("set", abs_season)))
						live_h = s_cur > 0
					elif sk_v == "enmity":
						var dir_v: Variant = soft.get("dir", null)
						if dir_v is Dictionary:
							for raw_part in (dir_v as Dictionary).values():
								if raw_part is Dictionary and not (raw_part as Dictionary).is_empty():
									var part: Dictionary = raw_part as Dictionary
									var s_val: int = int(part.get("s", 0))
									if has_tie_rates:
										s_val -= rate_enmity * maxi(0, abs_season - int(part.get("set", abs_season)))
									if s_val > 0:
										live_h = true
										break
						else:
							var s_cur_e: int = int(soft.get("s", 0))
							if has_tie_rates:
								s_cur_e -= rate_enmity * maxi(0, abs_season - int(soft.get("set", abs_season)))
							live_h = s_cur_e > 0
					if live_h:
						has_strong_tie_p = true
						t_mask_p |= 2
			if has_strong_tie_p:
				floor_tier = 1

		var cur_sticky: int = clampi(int(agent_ro.get("sticky_tier", 2)), 0, 2) if has_agent else 2
		var did_demote: bool = false
		if has_agent and cur_sticky < 2 and cur_sticky < floor_tier:
			var last_notable: int = int(agent_ro.get("last_notable_season", -1))
			if last_notable >= 0 and (abs_season - last_notable) >= demote_idle:
				cur_sticky = mini(2, cur_sticky + 1)
				did_demote = true

		var eff_tier: int = floor_tier if floor_tier < cur_sticky else cur_sticky
		var is_due: bool = has_agent and int(agent_ro.get("promoted_season", -1)) == abs_season
		if not is_due:
			var cad: int = cad_0 if eff_tier == 0 else (cad_1 if eff_tier == 1 else cad_2)
			is_due = posmod(abs_season + agent_phase_id(pid), cad) == 0
		if not is_due:
			if did_demote:
				_commit_demotion_only(db, pid, floor_tier, cur_sticky, abs_season)
				if pslot_m.has(pid):
					updated_slots.append(int(pslot_m[pid]))
			continue

		eval_count += 1
		if has_agent and not did_demote and _has_active_unexpired_ambition(agent_ro, amb_by_id, abs_season):
			continue
		if not ties_scanned:
			for raw_t2 in db.ties_of_any(pid):
				if not (raw_t2 is Dictionary):
					continue
				var t2: Dictionary = raw_t2 as Dictionary
				var fv2: Variant = t2.get("feud", null)
				if (fv2 is Dictionary and not (fv2 as Dictionary).is_empty()) or (fv2 is bool and bool(fv2)):
					t_mask_p |= 1
				var pv_t2: Variant = t2.get("pin", null)
				if pv_t2 is Dictionary and not (pv_t2 as Dictionary).is_empty():
					var pin2: Dictionary = pv_t2 as Dictionary
					if pin2.get("dao_lu") == true:
						t_mask_p |= 4
					if pin2.get("ket_nghia") == true or pin2.get("companion") == true:
						t_mask_p |= 8
					if pin2.has("su_do"):
						var sdv2: Variant = pin2["su_do"]
						if (sdv2 is String and (sdv2 as String) != "") or (sdv2 != null and str(sdv2).strip_edges() != ""):
							t_mask_p |= 8
				var sv2: Variant = t2.get("soft", null)
				if sv2 is Dictionary and not (sv2 as Dictionary).is_empty():
					var soft2: Dictionary = sv2 as Dictionary
					var sk_v2: Variant = soft2.get("kind", "")
					var live_h2: bool = false
					if sk_v2 == "rival":
						var s_cur2: int = int(soft2.get("s", 0))
						if has_tie_rates:
							s_cur2 -= rate_rival * maxi(0, abs_season - int(soft2.get("set", abs_season)))
						live_h2 = s_cur2 > 0
					elif sk_v2 == "enmity":
						var dir_v2: Variant = soft2.get("dir", null)
						if dir_v2 is Dictionary:
							for raw_part2 in (dir_v2 as Dictionary).values():
								if raw_part2 is Dictionary and not (raw_part2 as Dictionary).is_empty():
									var part2: Dictionary = raw_part2 as Dictionary
									var s_val2: int = int(part2.get("s", 0))
									if has_tie_rates:
										s_val2 -= rate_enmity * maxi(0, abs_season - int(part2.get("set", abs_season)))
									if s_val2 > 0:
										live_h2 = true
										break
						else:
							var s_cur_e2: int = int(soft2.get("s", 0))
							if has_tie_rates:
								s_cur_e2 -= rate_enmity * maxi(0, abs_season - int(soft2.get("set", abs_season)))
							live_h2 = s_cur_e2 > 0
					if live_h2:
						t_mask_p |= 2
		local_tie_flags[pid] = t_mask_p
		due_pids.append(pid)
		due_meta[pid] = [p_ro, eff_tier, cur_sticky, did_demote, has_agent, agent_ro]

	due_pids.sort()
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = 0
	var weights_buf := PackedFloat64Array()
	weights_buf.resize(c_ids.size())
	var traits_buf: Array[String] = []
	var active_cyc_ids_g: Dictionary = snap.get("_active_cycle_ids", {}) as Dictionary
	var new_tr_pids_m: Array[String] = []
	var new_tr_slots_m := PackedInt32Array()
	var new_tr_dicts_m: Array = []

	for pid in due_pids:
		var meta: Array = due_meta[pid] as Array
		var p_ro: Dictionary = meta[0] as Dictionary
		var eff_tier: int = int(meta[1])
		var cur_sticky: int = int(meta[2])
		var did_demote: bool = bool(meta[3])
		var has_agent: bool = bool(meta[4])
		var agent_ro: Dictionary = meta[5] as Dictionary

		var chosen_idx: int = _score_and_select_ambition_fast(
			p_ro,
			pid,
			eff_tier,
			abs_season,
			snap,
			snap_fast,
			compiled_ambs,
			weights_buf,
			traits_buf,
			local_tie_flags,
			is_embodied,
			reveal_att,
			mortal_reloc_prot,
			goal_seed_prefix_hash,
			local_rng,
			db
		)
		var next_cooldowns: Dictionary = _prune_cooldowns(agent_ro.get("goal_cooldowns", null), abs_season)
		var next_visited_g: Array = _prune_visited_cycles(agent_ro.get("visited_cycle_ids", null), active_cyc_ids_g) if has_agent else []

		if chosen_idx < 0 or c_ids[chosen_idx] == GOAL_CULTIVATE_DILIGENTLY:
			_commit_idle_cultivating(
				db, pid, has_agent, agent_ro, eff_tier, cur_sticky, did_demote, abs_season, next_cooldowns, next_visited_g
			)
			if pslot_m.has(pid):
				updated_slots.append(int(pslot_m[pid]))
			continue

		var chosen_goal: String = c_ids[chosen_idx]
		var amb_def: Dictionary = c_defs[chosen_idx]
		var cd_seasons: int = c_cds[chosen_idx]
		var ttl_seasons: int = c_ttls[chosen_idx]
		var loc_v: Variant = p_ro.get("location_id", "")
		var cur_loc: String = loc_v as String if loc_v is String else str(loc_v).strip_edges()

		var travel_mult: float = 1.0
		if has_crisis_regions:
			var cur_reg: String = str(place_region.get(cur_loc, ""))
			if cur_reg != "" and crisis_regions.has(cur_reg):
				travel_mult = 0.75
		var visited_set_g: Dictionary = _visited_array_to_set(next_visited_g)
		var dest_info: Dictionary = _resolve_goal_destination(
			db, p_ro, chosen_goal, amb_def, snap, local_rng, tier_ctx,
			matrix, abs_season, max_travel_seasons, travel_mult, visited_set_g
		)
		var dest_id: String = str(dest_info["dest_id"])
		var hook_kind: String = str(dest_info["hook_kind"])
		var dest_ref_id: String = str(dest_info["dest_ref_id"])

		var started_trip: bool = false
		var travel_dict: Dictionary = {}
		if dest_id != "" and dest_id != cur_loc:
			var tr_res: Dictionary = _TravelResolver.start_travel(
				db,
				gd,
				pid,
				dest_id,
				chosen_goal,
				hook_kind,
				dest_ref_id,
				travel_mult,
				max_travel_seasons,
				matrix,
				false
			)
			started_trip = bool(tr_res.get("ok", false))
			if started_trip:
				travel_dict = tr_res["travel"] as Dictionary
				traveled_started += 1

		if not started_trip and dest_id != cur_loc and c_req_tr[chosen_idx] == 1:
			_commit_idle_cultivating(
				db, pid, has_agent, agent_ro, eff_tier, cur_sticky, did_demote, abs_season, next_cooldowns, next_visited_g
			)
			if pslot_m.has(pid):
				updated_slots.append(int(pslot_m[pid]))
			continue

		if cd_seasons > 0:
			next_cooldowns[chosen_goal] = abs_season + cd_seasons

		var amb_entry := {
			"id": chosen_goal,
			"started_season": abs_season,
			"expires_season": abs_season + ttl_seasons,
			"hook_kind": hook_kind,
			"dest_id": dest_id if dest_id != "" else cur_loc,
		}
		if dest_ref_id != "":
			amb_entry["dest_ref_id"] = dest_ref_id

		_commit_active_ambition_fast(
			db,
			pid,
			has_agent,
			agent_ro,
			eff_tier,
			cur_sticky,
			did_demote,
			started_trip,
			travel_dict,
			abs_season,
			amb_entry,
			next_cooldowns,
			next_visited_g
		)
		if pslot_m.has(pid):
			var sl_m: int = int(pslot_m[pid])
			updated_slots.append(sl_m)
			if started_trip:
				new_tr_pids_m.append(pid)
				new_tr_slots_m.append(sl_m)
				new_tr_dicts_m.append(travel_dict)
		elif started_trip:
			_TravelResolver.register_traveler(db, pid)

	if not new_tr_pids_m.is_empty():
		_TravelResolver.register_travelers_packed_batch(db, new_tr_pids_m, new_tr_slots_m, new_tr_dicts_m, matrix)

	return {"eval_count": eval_count, "traveled_started": traveled_started, "updated_slots": updated_slots}


## Incrementally syncs ONLY agent fields for memory-bearing slots evaluated in GDScript without
## copying `s2_place_idx` or disturbing Step 2's C++ arrival state.
static func _sync_memory_agent_slots_native(
	db: WorldDB, compiled_ambs: Dictionary, updated_slots: PackedInt32Array
) -> void:
	if db == null or updated_slots.is_empty() or not WorldSimBackend.has_agency_cached_kernels():
		return
	var slot_recs: Array = db.slot_records_view()
	if slot_recs.size() < 256:
		return
	var ids_arr: Array[String] = compiled_ambs["ids"] as Array[String]
	WorldSimBackend.agency_sync_state({
		"db_id": db.get_instance_id(),
		"epoch": int(db.get("_ag_epoch")),
		"cfg_sig": str(compiled_ambs["cfg_sig"]),
		"n_slots": slot_recs.size(),
		"n_ambs": ids_arr.size(),
		"n_places": (db.s2_place_to_idx_view() as Dictionary).size(),
		"n_sects": (db.s2_sid_to_idx_view() as Dictionary).size(),
		"n_regs": (db.get("_s2_ctx_reg_to_idx") as Dictionary).size(),
		"has_s2_base": false,
		"force_full": false,
		"slot_recs": slot_recs,
		"slot_ids": db.slot_ids_view(),
		"person_slot": db.person_slots_view(),
		"dirty_slots": PackedInt32Array(),
		"agent_only_dirty_slots": updated_slots,
		"ties_need_full": false,
	})
