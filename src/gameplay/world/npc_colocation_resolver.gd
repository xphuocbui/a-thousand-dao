class_name NpcColocationResolver
extends RefCounted
## Bounded, purely world-derived co-location encounter resolver for All-Agent NPC Agency
## (EPIC-NA-01 Story 3.2; ADR-0017 Decision 5.3; design/gdd/npc-agency-and-arcs.md #51 Formulas D, H, I).
##
## Guarantees:
## - Never performs a dense O(N^2) scan: indexes touched places by arrivals + hotspots and joins
##   arrivals against arrivals & eligible local residents strictly via tie / war / hook buckets
##   into a partial top-k shortlist capped at `max_coloc_shortlist = 16`.
## - Sorts candidate pairs strictly by purely world-derived priority:
##   `active_arc > tier_0_spotlight > blood_feud / war_enemy > canonical (pid_a, pid_b)`
##   (NEVER consulting `observer_watched` before an encounter commits).
## - Resolves at most `max_coloc_encounters_per_place = 3` disjoint actor pairs per place per season.
## - Seeds local [RandomNumberGenerator] via `RngUtils.stable_hash("agency:%s:%d:%s:%s:coloc")`
##   (zero `session.rng` draws).
## - Executes duels strictly in O(1) via `RatingService.world_fight()` (with deterministic O(1)
##   power-ratio fallback when `ratings == null` or disabled; NEVER `CombatService.resolve()` in-tick).
## - Checks `observer_watched` strictly post-commit (pre-settlement, before `ticker.npc_death()`)
##   to capture `"reenactment"` replay descriptors into `w_observer_state.replay_descriptors`.
## - Settles lethal deaths once via `ticker.npc_death(...)` (conserving `MoneyLedger`), queues ties
##   cleanly for S8b (`TieTick.run`), and returns upset winners (`winner_pre_chance < 0.35`) in
##   `promoted_pids`.

const DEFAULT_MAX_SHORTLIST: int = 16
const DEFAULT_MAX_ENCOUNTERS_PER_PLACE: int = 3
const DEFAULT_MAX_PAIRS_PER_ACTOR: int = 3
const DEFAULT_UPSET_THRESHOLD: float = 0.35
const DEFAULT_CROWD_DAMPENER_REF: float = 6.0
const DEFAULT_PROB_MIN: float = 0.05
const DEFAULT_PROB_MAX: float = 0.85
const DEFAULT_ENCOUNTER_CHANCE: float = 0.32

const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")
const _S8FastCache := preload("res://src/gameplay/world/s8_fast_cache.gd")
const _AgencyGuards := preload("res://src/gameplay/world/npc_agency_guards.gd")

static var _coloc_outcome_w := PackedFloat64Array()
static var _coloc_outcome_w_cfg_ref: Variant = null
static var _coloc_re_packed := PackedFloat64Array()
static var _coloc_chunk_params: Dictionary = {}
static var _coloc_courtship_prob_cur: float = 0.35

const _ACTOR_CLAIM_OWNERS := {
	"cast_life": true,
	"scripted": true,
	"evergreen": true,
}

const _DEFAULT_BASE_HOOK_PROB := {
	"blood_feud": 0.80,
	"war_enemy": 0.65,
	"relic_contest": 0.60,
	"rival": 0.45,
	"courtship": 0.35,
	"sect_duty": 0.32,
	"trade": 0.30,
	"fate": 0.25,
}

const _DEFAULT_OUTCOME_WEIGHTS := {
	"lethal": 0.12,
	"spar": 0.34,
	"bond": 0.28,
	"trade": 0.26,
}

const _DEFAULT_OUTCOME_WEIGHTS_BY_HOOK := {
	"blood_feud": {"lethal": 0.52, "spar": 0.42, "bond": 0.04, "trade": 0.02},
	"war_enemy": {"lethal": 0.36, "spar": 0.54, "bond": 0.05, "trade": 0.05},
	"relic_contest": {"lethal": 0.14, "spar": 0.54, "bond": 0.12, "trade": 0.20},
	"rival": {"lethal": 0.06, "spar": 0.66, "bond": 0.16, "trade": 0.12},
	"courtship": {"lethal": 0.00, "spar": 0.14, "bond": 0.72, "trade": 0.14},
	"sect_duty": {"lethal": 0.04, "spar": 0.36, "bond": 0.36, "trade": 0.24},
	"trade": {"lethal": 0.02, "spar": 0.08, "bond": 0.22, "trade": 0.68},
	"fate": {"lethal": 0.02, "spar": 0.28, "bond": 0.42, "trade": 0.28},
}

const _DEFAULT_BASE_FATAL := {
	"duel": 0.12,
	"vendetta_ambush": 0.28,
	"secret_realm_trap": 0.18,
	"war_front": 0.15,
	"extreme_execution": 0.50,
}

const _DEFAULT_REALM_ESCAPE := [0.0, 0.10, 0.22, 0.35, 0.45]

const _CAUTIOUS_TRAITS := {"cautious": true, "prudent": true, "paranoid": true}

static var _elo_slot_buf := PackedFloat64Array()
static var _prov_lut_by_rsvc: Dictionary = {}
const _RECKLESS_TRAITS := {"reckless": true, "bloodthirsty": true, "wrathful": true, "warlike": true}

const _HOOK_CODE_BY_CANON := {
	"blood_feud": 1,
	"courtship": 2,
	"fate": 3,
	"relic_contest": 4,
	"rival": 5,
	"sect_duty": 6,
	"trade": 7,
	"war_enemy": 8,
}
const _HOOK_NAME_BY_CODE: PackedStringArray = [
	"",
	"blood_feud",
	"courtship",
	"fate",
	"relic_contest",
	"rival",
	"sect_duty",
	"trade",
	"war_enemy",
]

const _HOOK_NORM_MAP := {
	"blood_feud": "blood_feud",
	"vendetta": "blood_feud",
	"pursue_vendetta": "blood_feud",
	"hunt_rival": "blood_feud",
	"war_enemy": "war_enemy",
	"war": "war_enemy",
	"campaign_war_front": "war_enemy",
	"relic_contest": "relic_contest",
	"secret_realm": "relic_contest",
	"explore_secret_realm": "relic_contest",
	"relic": "relic_contest",
	"hunt_lost_relic": "relic_contest",
	"seek_treasure": "relic_contest",
	"rival": "rival",
	"enmity": "rival",
	"seek_breakthrough": "rival",
	"seek_breakthrough_resource": "rival",
	"courtship": "courtship",
	"court": "courtship",
	"court_dao_companion": "courtship",
	"seek_master_or_dao_lu": "courtship",
	"dao_lu": "courtship",
	"trade": "trade",
	"auction": "trade",
	"grand_auction": "trade",
	"trade_or_auction": "trade",
	"attend_grand_gathering": "trade",
	"sect_duty": "sect_duty",
	"serve_sect": "sect_duty",
	"fate": "fate",
	"wander_for_fate": "fate",
	"migrate_for_qi": "fate",
	"none": "",
	"flee_danger": "",
	"cultivate_diligently": "",
	"": "",
}

const _NOTABLE_RANKS := {
	"truong_lao": true,
	"tong_chu": true,
	"thai_thuong": true,
	"retired_head": true,
	"khach_khanh": true,
}


static func _is_notable_fast(p: Dictionary, pid: String, met_set: Dictionary) -> bool:
	if p.is_empty():
		return false
	if bool(p.get("is_player", false)) or int(p.get("realm_index", 0)) >= 3:
		return true
	var ck_v: Variant = p.get("cast_key", null)
	if ck_v != null and str(ck_v) != "":
		return true
	var sr_v: Variant = p.get("sect_rank", null)
	if sr_v != null and _NOTABLE_RANKS.has(sr_v if sr_v is String else str(sr_v)):
		return true
	var ar_v: Variant = p.get("authored_rank", null)
	if ar_v != null and _NOTABLE_RANKS.has(ar_v if ar_v is String else str(ar_v)):
		return true
	return not met_set.is_empty() and met_set.has(pid)


static func _agent_tier_fast(p: Dictionary) -> int:
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ag: Dictionary = ag_v as Dictionary
		if ag.has("tier"):
			return int(ag["tier"])
		if ag.has("sticky_tier"):
			return int(ag["sticky_tier"])
	return 2


static func _has_active_arc_fast(p: Dictionary) -> bool:
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var aid_v: Variant = (ag_v as Dictionary).get("arc_id", "")
		return aid_v is String and (aid_v as String) != ""
	return false


const _ESCAPE_SHIELD_TALISMAN_TEMPLATES := {
	"than_hanh": true,
	"kim_cuong": true,
	"an_than": true,
	"huyen_thuan_phu": true,
}


static func _is_escape_or_shield_talisman(it: Dictionary) -> bool:
	if str(it.get("kind", "")) != "talisman":
		return false
	if bool(it.get("reserved", false)) or bool(it.get("is_phu_bao", false)):
		return false
	if int(it.get("qty", 1)) <= 0:
		return false
	var tmpl: String = str(it.get("template", "")).strip_edges().to_lower()
	if _ESCAPE_SHIELD_TALISMAN_TEMPLATES.has(tmpl):
		return true
	var cat: String = str(it.get("category", "")).strip_edges().to_lower()
	var eff: String = str(it.get("effect", it.get("use", ""))).strip_edges().to_lower()
	var combined: String = "%s %s %s" % [tmpl, cat, eff]
	return (
		combined.contains("escape")
		or combined.contains("shield")
		or combined.contains("ward")
		or combined.contains("teleport")
		or combined.contains("blink")
		or combined.contains("evade")
		or combined.contains("conceal")
	)


static func _find_escape_or_shield_talisman(db: WorldDB, loser_id: String) -> Dictionary:
	if db == null or loser_id == "":
		return {}
	var best: Dictionary = {}
	var best_id: String = ""
	for raw_it in db.items_of(loser_id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if not _is_escape_or_shield_talisman(it):
			continue
		var iid: String = str(it.get("id", ""))
		if best.is_empty() or (iid != "" and (best_id == "" or iid < best_id)):
			best = it
			best_id = iid
	return best


static func _consume_one_talisman(db: WorldDB, it: Dictionary) -> void:
	if db == null or it.is_empty():
		return
	var iid: String = str(it.get("id", ""))
	if iid == "":
		return
	var cur_qty: int = int(it.get("qty", 1))
	if cur_qty <= 1:
		db.remove("items", iid)
	else:
		var updated: Dictionary = it.duplicate(false)
		updated["qty"] = cur_qty - 1
		db.put("items", updated)


static func _enqueue_tie_fast(db: WorldDB, tie_queue_box: Array, change: Dictionary) -> void:
	var q_items: Variant = tie_queue_box[0]
	if q_items == null:
		var q: Dictionary = db.get_record("world", TieTick.QUEUE)
		if q.is_empty():
			q = {"id": TieTick.QUEUE, "items": []}
			db.add("world", q)
		q_items = q["items"]
		tie_queue_box[0] = q_items
	(q_items as Array).append(change)


## Resolves bounded co-location encounters for [param abs_season] across all places touched by
## [param arrivals] plus non-arrival hotspots (`>= 2` active-arc / Tier-0 spotlight / blood-feud
## cultivators). Accepts optional prebuilt [param tier_ctx] from [NpcAgencyEngine] to avoid
## redundant per-person tie scans.
##
## Returns `{encounters: int, duels: int, deaths: int, ties_formed: int, event_ids: Array, promoted_pids: Array, pairs_evaluated: int}`.
static func resolve_season(
	db: WorldDB,
	gd: GameData,
	abs_season: int,
	game_seed: int,
	arrivals: Array,
	ticker: Object = null,
	ratings: Object = null,
	cfg: Dictionary = {},
	tier_ctx: Dictionary = {}
) -> Dictionary:
	var event_ids: Array = []
	var promoted_pids: Array = []
	var promoted_seen: Dictionary = {}
	var out_encounters: int = 0
	var out_duels: int = 0
	var out_deaths: int = 0
	var out_ties_formed: int = 0
	var out_pairs_evaluated: int = 0

	if db == null:
		return {
			"encounters": 0,
			"duels": 0,
			"deaths": 0,
			"ties_formed": 0,
			"event_ids": event_ids,
			"promoted_pids": promoted_pids,
			"pairs_evaluated": 0,
		}

	var eff_cfg: Dictionary = _resolve_cfg(gd, cfg)
	var max_shortlist: int = maxi(1, int(eff_cfg.get("max_coloc_shortlist", DEFAULT_MAX_SHORTLIST)))
	_coloc_courtship_prob_cur = clampf(float(eff_cfg.get("coloc_courtship_prob", 0.35)), 0.0, 1.0)
	var max_per_place: int = maxi(1, int(eff_cfg.get("max_coloc_encounters_per_place", DEFAULT_MAX_ENCOUNTERS_PER_PLACE)))
	var upset_threshold: float = float(eff_cfg.get("upset_chance_threshold", DEFAULT_UPSET_THRESHOLD))
	var crowd_ref: float = maxf(1.0, float(eff_cfg.get("coloc_crowd_dampener_ref", DEFAULT_CROWD_DAMPENER_REF)))
	var prob_min: float = float(eff_cfg.get("coloc_prob_min", DEFAULT_PROB_MIN))
	var prob_max: float = float(eff_cfg.get("coloc_prob_max", DEFAULT_PROB_MAX))
	var base_hook_prob: Dictionary = (
		eff_cfg.get("coloc_base_hook_prob", _DEFAULT_BASE_HOOK_PROB) as Dictionary
		if eff_cfg.get("coloc_base_hook_prob", null) is Dictionary
		else _DEFAULT_BASE_HOOK_PROB
	)
	var outcome_weights_default: Dictionary = (
		eff_cfg.get("coloc_outcome_weights", _DEFAULT_OUTCOME_WEIGHTS) as Dictionary
		if eff_cfg.get("coloc_outcome_weights", null) is Dictionary
		else _DEFAULT_OUTCOME_WEIGHTS
	)
	var outcome_weights_by_hook: Dictionary = (
		eff_cfg.get("coloc_outcome_weights_by_hook", _DEFAULT_OUTCOME_WEIGHTS_BY_HOOK) as Dictionary
		if eff_cfg.get("coloc_outcome_weights_by_hook", null) is Dictionary
		else _DEFAULT_OUTCOME_WEIGHTS_BY_HOOK
	)
	var mortality_cfg: Dictionary = (
		eff_cfg.get("mortality", {}) as Dictionary if eff_cfg.get("mortality", null) is Dictionary else {}
	)

	var spy: int = _seasons_per_year(gd)
	@warning_ignore("integer_division")
	var year: int = abs_season / spy if abs_season >= 0 else int(floor(float(abs_season) / float(spy)))
	var season: int = posmod(abs_season, spy)
	var player_id: String = db.player_id()
	var ties_on: bool = gd != null and Ties.enabled(gd)

	# 1. Pre-index non-arc exclusive claims (`cast_life`/`scripted`/`evergreen`), active arc participants
	#    (which participate in co-location with top shortlist priority), active sect wars, and tie indices.
	var claimed_pids: Dictionary = (
		tier_ctx["_non_arc_claimed_pids"] as Dictionary
		if tier_ctx.has("_non_arc_claimed_pids") and tier_ctx["_non_arc_claimed_pids"] is Dictionary
		else _collect_claimed_pids(db, abs_season)
	)
	var has_claims: bool = not claimed_pids.is_empty()
	var active_arc_pids: Dictionary = (
		tier_ctx["active_arc_pids"] as Dictionary
		if tier_ctx.has("active_arc_pids") and tier_ctx["active_arc_pids"] is Dictionary
		else _collect_active_arc_pids(db)
	)
	var has_active_arcs: bool = not active_arc_pids.is_empty()
	var war_enemies_by_sect: Dictionary = _collect_war_enemies_by_sect(db)

	var use_cached_native: bool = (
		WorldSimBackend.is_native_available()
		and db.is_agency_native_ready()
		and WorldSimBackend.has_agency_cached_kernels()
		and db.count("places") > 0
		and not bool(tier_ctx.get("_disable_cached_native", false))
	)
	var feud_pids: Dictionary = {}
	var feud_pair_set: Dictionary = {}
	if not use_cached_native:
		if tier_ctx.has("feud_pids") and tier_ctx.has("feud_pair_set"):
			feud_pids = tier_ctx["feud_pids"] as Dictionary
			feud_pair_set = tier_ctx["feud_pair_set"] as Dictionary
		else:
			var tie_idx: Dictionary = _build_coloc_tie_indices(db)
			feud_pids = tie_idx["feud_pids"] as Dictionary
			feud_pair_set = tie_idx["feud_pair_set"] as Dictionary
	var has_feuds: bool = not feud_pids.is_empty()
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var used_actors: Dictionary = {}
	var coloc_seed_prefix_hash: int = RngUtils.stable_hash("agency:%s:%d:" % [str(game_seed), abs_season])
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = 0
	# Precompute observer watchlist set strictly for post-commit replay capture (NEVER consulted before commit!).
	var world_tbl: Dictionary = db.table_view("world")
	var obs_watchlist_set: Dictionary = _collect_obs_watchlist_set(db) if world_tbl.has("w_observer_state") else {}
	var tie_pair_ro: Dictionary = db.tie_pair_view()
	var pair_hist_cache: Dictionary = {}

	# Hoist per-season encounter lookup tables (100% bit-identical, zero per-encounter overhead).
	var met_set: Dictionary = {}
	if player_id != "":
		var pl_v: Variant = people_tbl.get(player_id, null)
		if pl_v is Dictionary:
			var ml_v: Variant = (pl_v as Dictionary).get("met_list", null)
			if ml_v is Array:
				for mp in ml_v as Array:
					met_set[mp] = true
	var slight_enmity_delta: int = 15
	var close_fight_rival_delta: int = 15
	if ties_on and gd != null:
		var t_cfg_h: Dictionary = Ties.cfg(gd)
		var d_v: Variant = t_cfg_h.get("delta", null)
		if d_v is Dictionary:
			var dd: Dictionary = d_v as Dictionary
			slight_enmity_delta = int(dd.get("slight_enmity", 15))
			close_fight_rival_delta = int(dd.get("close_fight_rival", 15))
	var ratings_active: bool = false
	var ratings_svc: RatingService = null
	if ratings != null and ratings.has_method("world_fight"):
		ratings_active = true if not ratings.has_method("enabled") else bool(ratings.call("enabled"))
		if ratings_active and ratings is RatingService:
			ratings_svc = ratings as RatingService
	var duel_ctx := {
		"ratings_active": ratings_active,
		"ratings_fast": false,
		"ratings_svc": ratings_svc,
		"ratings_tbl": null,
		"r_floor_v": 0.4,
		"r_he": 400.0,
		"has_rules": false,
		"k": 1.0,
		"kv": 0.0,
		"min_c": 0.05,
		"max_c": 0.95,
		"slight_enmity": slight_enmity_delta,
		"close_fight_rival": close_fight_rival_delta,
		"has_obs_watch": not obs_watchlist_set.is_empty(),
		"tal_bonus": float(mortality_cfg.get("talisman_bonus", 0.25)),
		"base_fatal": (
			mortality_cfg.get("base_fatal", _DEFAULT_BASE_FATAL) as Dictionary
			if mortality_cfg.get("base_fatal", null) is Dictionary
			else _DEFAULT_BASE_FATAL
		),
		"realm_escape": (
			mortality_cfg.get("realm_escape", _DEFAULT_REALM_ESCAPE) as Array
			if mortality_cfg.get("realm_escape", null) is Array
			else _DEFAULT_REALM_ESCAPE
		),
		"cautious_b": float(mortality_cfg.get("cautious_bonus", 0.15)),
		"reckless_p": float(mortality_cfg.get("reckless_penalty", -0.15)),
		"severe_inj": float(mortality_cfg.get("severe_injury_penalty", -0.15)),
		"cast_buf_max": float(mortality_cfg.get("cast_early_buffer_max", 0.30)),
		"cast_end_yr": float(mortality_cfg.get("cast_early_buffer_end_year", 1230)),
		"cast_span_yr": maxf(1.0, float(mortality_cfg.get("cast_early_buffer_span_years", 30))),
		"esc_floor": float(mortality_cfg.get("escape_floor", -0.30)),
		"esc_cap": float(mortality_cfg.get("escape_cap", 0.85)),
		"fatal_floor": float(mortality_cfg.get("fatal_floor", 0.02)),
		"fatal_cap": float(mortality_cfg.get("fatal_cap", 0.65)),
	}
	if ratings_svc != null and gd != null and gd.registry != null and gd.registry.has_file("combat_rules"):
		var dcfg_r: Dictionary = gd.combat().duel
		duel_ctx["ratings_fast"] = true
		duel_ctx["ratings_tbl"] = db.table_view(RatingService.TABLE)
		duel_ctx["r_floor_v"] = float(dcfg_r.injured_power_floor)
		duel_ctx["r_he"] = float(ratings_svc.knob("health_elo"))
		duel_ctx["kv"] = float(dcfg_r.khi_van_per_point)
		duel_ctx["min_c"] = float(dcfg_r.min_win_chance)
		duel_ctx["max_c"] = float(dcfg_r.max_win_chance)
	elif not ratings_active and gd != null and gd.registry != null and gd.registry.has_file("combat_rules"):
		var dcfg: Dictionary = gd.combat().duel
		duel_ctx["has_rules"] = true
		duel_ctx["k"] = float(dcfg.ratio_exponent)
		duel_ctx["kv"] = float(dcfg.khi_van_per_point)
		duel_ctx["min_c"] = float(dcfg.min_win_chance)
		duel_ctx["max_c"] = float(dcfg.max_win_chance)
	var tie_queue_box: Array = [null]

	# Native `world_core` fast path: builds ALL touched-place shortlists AND evaluates p_trigger rolls
	# in one C++ batch (< 1 ms vs ~53 ms), returning ONLY the ~50-80 triggered encounters!
	var default_base_p: float = float(eff_cfg.get("coloc_encounter_chance", DEFAULT_ENCOUNTER_CHANCE))
	var base_hook_probs := PackedFloat64Array()
	base_hook_probs.resize(9)
	for hci in 9:
		base_hook_probs[hci] = float(base_hook_prob.get(_HOOK_NAME_BY_CODE[hci], default_base_p))

	var native_shortlists: Dictionary = {}
	if use_cached_native:
		native_shortlists = _try_build_native_cached_shortlists(
			db,
			arrivals,
			bool(tier_ctx.get("_use_last_arrivals", false)),
			people_tbl,
			claimed_pids,
			active_arc_pids,
			war_enemies_by_sect,
			max_shortlist,
			coloc_seed_prefix_hash,
			base_hook_probs,
			crowd_ref,
			prob_min,
			prob_max,
			max_per_place
		)
	if native_shortlists.is_empty() and not bool(tier_ctx.get("_disable_cached_native", false)):
		if use_cached_native:
			if tier_ctx.has("feud_pids") and tier_ctx.has("feud_pair_set"):
				feud_pids = tier_ctx["feud_pids"] as Dictionary
				feud_pair_set = tier_ctx["feud_pair_set"] as Dictionary
			else:
				var tie_idx_fb: Dictionary = _build_coloc_tie_indices(db)
				feud_pids = tie_idx_fb["feud_pids"] as Dictionary
				feud_pair_set = tie_idx_fb["feud_pair_set"] as Dictionary
			has_feuds = not feud_pids.is_empty()
		native_shortlists = _try_build_native_shortlists(
			db,
			arrivals,
			people_tbl,
			claimed_pids,
			active_arc_pids,
			feud_pids,
			war_enemies_by_sect,
			max_shortlist,
			coloc_seed_prefix_hash,
			base_hook_probs,
			crowd_ref,
			prob_min,
			prob_max,
			max_per_place
		)
	if not native_shortlists.is_empty():
		var place_idx_to_id: PackedStringArray = native_shortlists["place_idx_to_id"] as PackedStringArray
		var slot_ids: PackedStringArray = db.slot_ids_view()
		var slot_recs: Array = db.slot_records_view()
		if bool(native_shortlists.get("eval_triggers", false)):
			out_pairs_evaluated = int(native_shortlists["pairs_evaluated"])
			var trig_pidx: PackedInt32Array = native_shortlists["trig_place_idx"] as PackedInt32Array
			var trig_asl: PackedInt32Array = native_shortlists["trig_a_slot"] as PackedInt32Array
			var trig_bsl: PackedInt32Array = native_shortlists["trig_b_slot"] as PackedInt32Array
			var trig_hk: PackedByteArray = native_shortlists["trig_hook_code"] as PackedByteArray
			var trig_rng: PackedInt64Array = native_shortlists["trig_rng_state"] as PackedInt64Array
			var has_pf: bool = native_shortlists.has("trig_pair_flags")
			var trig_pf: PackedByteArray = (
				native_shortlists["trig_pair_flags"] as PackedByteArray if has_pf else PackedByteArray()
			)
			var stm_coloc: PackedByteArray = PackedByteArray() if has_pf else db.ensure_agency_slot_tie_static_mask()
			var n_stm_c: int = stm_coloc.size()
			var n_trig: int = trig_pidx.size()
			var core_coloc: RefCounted = WorldSimBackend.get_core() if WorldSimBackend.is_native_available() else null
			var coloc_elo_ok: bool = (
				not ratings_active
				or (
					bool(duel_ctx["ratings_fast"])
					and core_coloc != null
					and core_coloc.has_method(&"agency_coloc_chunk_supports_elo")
				)
			)
			var use_chunk_native: bool = (
				use_cached_native
				and has_pf
				and n_trig > 0
				and coloc_elo_ok
				and not db.has_event_signal_listeners()
				and WorldSimBackend.has_agency_coloc_chunk_kernel()
			)
			var outcome_w: PackedFloat64Array = _coloc_outcome_w
			if n_trig > 0 and (use_chunk_native or has_pf):
				if outcome_w.size() != 36 or not is_same(_coloc_outcome_w_cfg_ref, outcome_weights_by_hook):
					outcome_w.resize(36)
					for hci in 9:
						var hkn: String = _HOOK_NAME_BY_CODE[hci]
						var ws: Dictionary = (
							outcome_weights_by_hook[hkn] as Dictionary
							if outcome_weights_by_hook.has(hkn) and outcome_weights_by_hook[hkn] is Dictionary
							else outcome_weights_default
						)
						var bi: int = hci * 4
						outcome_w[bi] = maxf(0.0, float(ws.get("lethal", 0.12)))
						outcome_w[bi + 1] = maxf(0.0, float(ws.get("spar", 0.34)))
						outcome_w[bi + 2] = maxf(0.0, float(ws.get("bond", 0.28)))
						outcome_w[bi + 3] = maxf(0.0, float(ws.get("trade", 0.26)))
					_coloc_outcome_w_cfg_ref = outcome_weights_by_hook
			var events_tbl_c: Dictionary = db.table_view("events") if use_chunk_native else {}
			var ties_tbl_c: Dictionary = db.table_view(Ties.TABLE) if use_chunk_native else {}
			var tie_pair_c: Dictionary = tie_pair_ro if use_chunk_native else {}
			var chunk_params: Dictionary = _coloc_chunk_params
			if use_chunk_native:
				var re_arr: Array = duel_ctx["realm_escape"] as Array
				var re_packed: PackedFloat64Array = _coloc_re_packed
				if re_packed.size() != re_arr.size():
					re_packed.resize(re_arr.size())
				for ri_e in re_arr.size():
					re_packed[ri_e] = float(re_arr[ri_e])
				var bf_map: Dictionary = duel_ctx["base_fatal"] as Dictionary
				var tq_arr: Array = []
				if ties_on:
					var q_rec: Dictionary = db.get_record("world", TieTick.QUEUE)
					if q_rec.is_empty():
						q_rec = {"id": TieTick.QUEUE, "items": []}
						db.add("world", q_rec)
					tq_arr = q_rec["items"] as Array
					tie_queue_box[0] = tq_arr
				var r_max_realm: int = 4
				var prov_base_lut := PackedFloat64Array()
				var use_r_tbl: bool = bool(duel_ctx["ratings_fast"])
				if use_r_tbl:
					var r_svc: RatingService = duel_ctx["ratings_svc"] as RatingService
					var rid_k: int = r_svc.get_instance_id()
					var lut_hit: Variant = _prov_lut_by_rsvc.get(rid_k, null)
					if lut_hit is Array and is_same(((lut_hit as Array)[0] as WeakRef).get_ref(), r_svc):
						r_max_realm = int((lut_hit as Array)[1]); prov_base_lut = (lut_hit as Array)[2] as PackedFloat64Array
					else:
						r_max_realm = r_svc._max_realm()
						prov_base_lut.resize((r_max_realm + 1) * 4)
						for r_i in r_max_realm + 1:
							for s_i in 4: prov_base_lut[r_i * 4 + s_i] = r_svc._provisional_base(r_i, s_i)
						if _prov_lut_by_rsvc.size() >= 8: _prov_lut_by_rsvc.clear()
						_prov_lut_by_rsvc[rid_k] = [weakref(r_svc), r_max_realm, prov_base_lut]
				chunk_params = {
					"db_id": db.get_instance_id(), "start_ti": 0, "year": year, "season": season,
					"ties_on": ties_on, "upset_threshold": upset_threshold, "has_rules": bool(duel_ctx["has_rules"]),
					"k": float(duel_ctx["k"]), "kv": float(duel_ctx["kv"]), "min_c": float(duel_ctx["min_c"]), "max_c": float(duel_ctx["max_c"]),
					"elo_scale": 400.0, "elo_min_c": float(duel_ctx["min_c"]), "elo_max_c": float(duel_ctx["max_c"]),
					"health_elo": float(duel_ctx["r_he"]), "injured_power_floor": float(duel_ctx["r_floor_v"]),
					"slight_enmity": int(duel_ctx["slight_enmity"]), "close_fight_rival": int(duel_ctx["close_fight_rival"]),
					"has_obs_watch": bool(duel_ctx["has_obs_watch"]), "talisman_bonus": float(duel_ctx["tal_bonus"]),
					"cautious_b": float(duel_ctx["cautious_b"]), "reckless_p": float(duel_ctx["reckless_p"]), "severe_inj": float(duel_ctx["severe_inj"]),
					"cast_buf_max": float(duel_ctx["cast_buf_max"]), "cast_end_yr": float(duel_ctx["cast_end_yr"]), "cast_span_yr": float(duel_ctx["cast_span_yr"]),
					"esc_floor": float(duel_ctx["esc_floor"]), "esc_cap": float(duel_ctx["esc_cap"]),
					"fatal_floor": float(duel_ctx["fatal_floor"]), "fatal_cap": float(duel_ctx["fatal_cap"]),
					"base_fatal_duel": float(bf_map.get("duel", 0.12)), "base_fatal_vendetta": float(bf_map.get("vendetta_ambush", 0.28)),
					"base_fatal_war": float(bf_map.get("war_front", 0.15)), "base_fatal_sr": float(bf_map.get("secret_realm_trap", 0.18)),
					"realm_escape": re_packed, "outcome_w": outcome_w, "trig_place_idx": trig_pidx, "trig_a_slot": trig_asl,
					"trig_b_slot": trig_bsl, "trig_hook_code": trig_hk, "trig_rng_state": trig_rng, "trig_pair_flags": trig_pf,
					"slot_ids": slot_ids, "place_idx_to_id": place_idx_to_id, "slot_recs": slot_recs, "places_tbl": places_tbl,
					"events_tbl": events_tbl_c, "event_index": db.event_index_view(), "next_id": db.next_id_view(),
					"tie_queue": tq_arr, "met_set": met_set, "obs_watchlist_set": obs_watchlist_set,
					"event_ids_out": event_ids, "promoted_pids_out": promoted_pids, "promoted_seen": promoted_seen,
				}
				if use_r_tbl:
					chunk_params["ratings_tbl"] = duel_ctx["ratings_tbl"]
					chunk_params["prov_base_lut"] = prov_base_lut
					chunk_params["max_realm"] = r_max_realm
					if _elo_slot_buf.size() != slot_recs.size():
						_elo_slot_buf.resize(slot_recs.size())
						_elo_slot_buf.fill(NAN)
			var nat_mem_dirty: Array = []
			var nat_trait_ops: Array = []
			var use_inline_v2: bool = use_chunk_native
			if use_inline_v2:
				chunk_params["v2_prose"] = true
				chunk_params["abs_season"] = abs_season
				chunk_params["mem_dirty_out"] = nat_mem_dirty
				chunk_params["trait_evolve_out"] = nat_trait_ops
			var gd_eids_all: Array = []
			var place_name_cache: Dictionary = {}
			var ti: int = 0
			var coloc_ctx_open: bool = false
			var chunk_resume := {"db_id": db.get_instance_id(), "start_ti": 0}
			while ti < n_trig:
				if use_chunk_native:
					var top_pre: int = nat_trait_ops.size()
					var cres: Dictionary
					if not coloc_ctx_open:
						chunk_params["start_ti"] = ti
						cres = WorldSimBackend.agency_resolve_coloc_chunk(chunk_params)
					else:
						chunk_resume["start_ti"] = ti
						cres = WorldSimBackend.agency_resolve_coloc_chunk(chunk_resume)
					if not cres.is_empty():
						if not gd_eids_all.is_empty() and nat_trait_ops.size() > top_pre:
							_flush_gd_v2(db, events_tbl_c, people_tbl, gd_eids_all, year, season, abs_season, ties_tbl_c, tie_pair_c, nat_mem_dirty, nat_trait_ops, top_pre, tie_queue_box)
						out_encounters += int(cres["encounters"])
						out_duels += int(cres["duels"])
						out_ties_formed += int(cres["ties_formed"])
						if cres.has("elo_slots"):
							var es_c: PackedInt32Array = cres["elo_slots"] as PackedInt32Array
							var ev_c: PackedFloat64Array = cres["elo_vals"] as PackedFloat64Array
							for ei_c in es_c.size(): _elo_slot_buf[es_c[ei_c]] = ev_c[ei_c]
						ti = int(cres["stop_ti"])
						coloc_ctx_open = ti < n_trig
						if ti >= n_trig:
							break
					else:
						use_chunk_native = false
						coloc_ctx_open = false
						if ti == 0:
							use_inline_v2 = false
				var gd_ev_start: int = event_ids.size()
				var pidx_t: int = trig_pidx[ti]
				var place_id: String = place_idx_to_id[pidx_t]
				var sl_a: int = trig_asl[ti]
				var sl_b: int = trig_bsl[ti]
				var pid_a: String = slot_ids[sl_a]
				var pid_b: String = slot_ids[sl_b]
				var pa_ro: Dictionary = slot_recs[sl_a] as Dictionary
				var pb_ro: Dictionary = slot_recs[sl_b] as Dictionary
				var hkc_t: int = trig_hk[ti]
				var hook_kind: String = _HOOK_NAME_BY_CODE[hkc_t]
				local_rng.state = trig_rng[ti]
				out_encounters += 1

				var pf_i: int = trig_pf[ti] if has_pf else -1
				var outcome_code: int = 1 # 0=lethal, 1=spar, 2=bond, 3=trade
				if has_pf:
					var bi_o: int = hkc_t * 4
					var w_let: float = 0.0 if (hkc_t == 2 or (pf_i & 1) != 0 or (((pf_i & 2) != 0 or (not tie_queue_box.is_empty() and tie_queue_box[0] is Array)) and _AgencyGuards.is_protected_sworn_sibling_pair(db, pa_ro, pb_ro, pid_a, pid_b, tie_queue_box))) else outcome_w[bi_o]
					var w_sp: float = outcome_w[bi_o + 1]
					var w_bd: float = outcome_w[bi_o + 2]
					var w_tr: float = outcome_w[bi_o + 3]
					var tot_o: float = w_let + w_sp + w_bd + w_tr
					if tot_o > 0.0:
						var ro_v: float = local_rng.randf() * tot_o
						if ro_v < w_let: outcome_code = 0
						else:
							ro_v -= w_let
							if ro_v < w_sp: outcome_code = 1
							else:
								ro_v -= w_sp
								outcome_code = 2 if ro_v < w_bd else 3
				else:
					var may_dao_lu: bool = hook_kind == "courtship" or (sl_a < n_stm_c and sl_b < n_stm_c and (stm_coloc[sl_a] & 12) != 0 and (stm_coloc[sl_b] & 12) != 0)
					var outcome_s: String = _roll_outcome(db, pa_ro, pb_ro, hook_kind, outcome_weights_by_hook, outcome_weights_default, local_rng, may_dao_lu, tie_queue_box)
					outcome_code = 0 if outcome_s == "lethal" else (1 if outcome_s == "spar" else (2 if outcome_s == "bond" else 3))

				var pname_cached: String = ""
				var pnc_v: Variant = place_name_cache.get(pidx_t, null)
				if pnc_v != null:
					pname_cached = pnc_v as String
				else:
					var prec_c_v: Variant = places_tbl.get(place_id, null)
					pname_cached = str((prec_c_v as Dictionary).get("name", place_id)) if prec_c_v is Dictionary else place_id
					place_name_cache[pidx_t] = pname_cached

				if outcome_code <= 1:
					if outcome_code == 0 and use_inline_v2 and not gd_eids_all.is_empty():
						_flush_gd_v2(db, events_tbl_c, people_tbl, gd_eids_all, year, season, abs_season, ties_tbl_c, tie_pair_c, nat_mem_dirty, nat_trait_ops, -1, tie_queue_box)
					out_duels += 1
					var duel_out: Dictionary = _resolve_duel_encounter(
						db, gd, people_tbl, places_tbl, obs_watchlist_set, abs_season, year, season, game_seed,
						place_id, pid_a, pid_b, hook_kind, outcome_code == 0, upset_threshold, mortality_cfg,
						ticker, ratings, ties_on, local_rng, pa_ro, pb_ro, duel_ctx, tie_queue_box, met_set, event_ids, pname_cached
					)
					if bool(duel_out["died"]):
						out_deaths += 1
					var up_pid: String = duel_out["promoted_pid"] as String
					if up_pid != "" and not promoted_seen.has(up_pid):
						promoted_seen[up_pid] = true
						promoted_pids.append(up_pid)
				elif outcome_code == 2:
					var bond_out: Dictionary = _resolve_bond_encounter(
						db, gd, people_tbl, places_tbl, feud_pair_set, abs_season, year, season, place_id,
						pid_a, pid_b, hook_kind, player_id, ties_on, local_rng, pa_ro, pb_ro, met_set,
						tie_queue_box, pf_i, sects_tbl, sl_a, sl_b, event_ids, pname_cached, tie_pair_ro, pair_hist_cache
					)
					if bool(bond_out["tie_formed"]):
						out_ties_formed += 1
				else:
					var trade_out: Dictionary = _resolve_trade_encounter(
						db, gd, people_tbl, places_tbl, year, season, place_id, pid_a, pid_b, hook_kind,
						ties_on, local_rng, pa_ro, pb_ro, tie_queue_box, met_set, event_ids, pname_cached
					)
					if bool(trade_out["tie_formed"]):
						out_ties_formed += 1
				if use_inline_v2 and event_ids.size() > gd_ev_start:
					for ei_g in range(gd_ev_start, event_ids.size()):
						gd_eids_all.append(event_ids[ei_g])
				ti += 1
			if use_inline_v2 and not gd_eids_all.is_empty():
				_flush_gd_v2(db, events_tbl_c, people_tbl, gd_eids_all, year, season, abs_season, ties_tbl_c, tie_pair_c, nat_mem_dirty, nat_trait_ops, -1, tie_queue_box)
			if coloc_ctx_open:
				var cl_res: Dictionary = WorldSimBackend.agency_resolve_coloc_chunk({"db_id": db.get_instance_id(), "clear_ctx": true})
				if cl_res.has("elo_slots"):
					var es_cl: PackedInt32Array = cl_res["elo_slots"] as PackedInt32Array
					var ev_cl: PackedFloat64Array = cl_res["elo_vals"] as PackedFloat64Array
					for ei_cl in es_cl.size(): _elo_slot_buf[es_cl[ei_cl]] = ev_cl[ei_cl]
			chunk_params.clear()
			if use_inline_v2:
				if not nat_mem_dirty.is_empty():
					db.mark_milestone_dirty_batch(
						PackedStringArray(nat_mem_dirty), PackedStringArray(), PackedStringArray(), PackedStringArray()
					)
				if not nat_trait_ops.is_empty():
					var extra_c: Array[String] = []
					for raw_top_c in nat_trait_ops:
						var top_c: Array = raw_top_c as Array
						var tr_c: Dictionary = _NpcMemories.maybe_evolve_trait(
							db, str(top_c[0]), str(top_c[1]), abs_season, gd, year, season
						)
						if bool(tr_c.get("shifted", false)) and str(tr_c.get("event_id", "")) != "":
							extra_c.append(str(tr_c["event_id"]))
					for ex_c in extra_c:
						event_ids.append(ex_c)
			else:
				_apply_v2_coloc_postpass(db, gd, event_ids, abs_season, year, season, people_tbl, pair_hist_cache, tie_queue_box)
			return {
				"encounters": out_encounters,
				"duels": out_duels,
				"deaths": out_deaths,
				"ties_formed": out_ties_formed,
				"event_ids": event_ids,
				"promoted_pids": promoted_pids,
				"pairs_evaluated": out_pairs_evaluated,
			}

		var out_pidxs: PackedInt32Array = native_shortlists["place_idx"] as PackedInt32Array
		var out_poffs: PackedInt32Array = native_shortlists["place_offsets"] as PackedInt32Array
		var out_asl: PackedInt32Array = native_shortlists["a_slot"] as PackedInt32Array
		var out_bsl: PackedInt32Array = native_shortlists["b_slot"] as PackedInt32Array
		var out_hks: PackedByteArray = native_shortlists["hook_code"] as PackedByteArray
		var n_act_places: int = out_pidxs.size()

		for pi_i in n_act_places:
			var place_id: String = place_idx_to_id[out_pidxs[pi_i]]
			var c_start: int = out_poffs[pi_i]
			var c_end: int = out_poffs[pi_i + 1]
			var shortlist_n: int = c_end - c_start
			var place_encounters: int = 0
			var crowd_dampener: float = minf(1.0, crowd_ref / float(maxi(1, shortlist_n)))

			for ci in range(c_start, c_end):
				if place_encounters >= max_per_place:
					break
				var sl_a: int = out_asl[ci]
				var sl_b: int = out_bsl[ci]
				var pid_a: String = slot_ids[sl_a]
				var pid_b: String = slot_ids[sl_b]
				if used_actors.has(pid_a) or used_actors.has(pid_b):
					continue
				var pa_v: Variant = slot_recs[sl_a]
				var pb_v: Variant = slot_recs[sl_b]
				if not (pa_v is Dictionary) or not (pb_v is Dictionary):
					continue
				var pa_ro: Dictionary = pa_v as Dictionary
				var pb_ro: Dictionary = pb_v as Dictionary
				if not _is_eligible_person(pa_ro) or not _is_eligible_person(pb_ro):
					continue

				out_pairs_evaluated += 1
				var hook_kind: String = _HOOK_NAME_BY_CODE[out_hks[ci]]
				local_rng.seed = RngUtils.stable_hash_continue(
					coloc_seed_prefix_hash, "%s:%s:coloc" % [pid_a, pid_b]
				)

				var base_p: float = float(base_hook_prob.get(hook_kind, float(eff_cfg.get("coloc_encounter_chance", DEFAULT_ENCOUNTER_CHANCE))))
				var p_trigger: float = clampf(base_p * crowd_dampener, prob_min, prob_max)
				if local_rng.randf() >= p_trigger:
					continue

				used_actors[pid_a] = true
				used_actors[pid_b] = true
				place_encounters += 1
				out_encounters += 1

				var outcome: String = _roll_outcome(
					db, pa_ro, pb_ro, hook_kind, outcome_weights_by_hook, outcome_weights_default, local_rng
				)

				if outcome == "lethal" or outcome == "spar":
					var _tc_d0: int = Time.get_ticks_usec()
					out_duels += 1
					var duel_out: Dictionary = _resolve_duel_encounter(
						db,
						gd,
						people_tbl,
						places_tbl,
						obs_watchlist_set,
						abs_season,
						year,
						season,
						game_seed,
						place_id,
						pid_a,
						pid_b,
						hook_kind,
						outcome == "lethal",
						upset_threshold,
						mortality_cfg,
						ticker,
						ratings,
						ties_on,
						local_rng,
						pa_ro,
						pb_ro,
						duel_ctx,
						tie_queue_box,
						met_set
					)
					if bool(duel_out.get("died", false)):
						out_deaths += 1
					for eid in duel_out.get("event_ids", []):
						event_ids.append(str(eid))
					var up_pid: String = str(duel_out.get("promoted_pid", ""))
					if up_pid != "" and not promoted_seen.has(up_pid):
						promoted_seen[up_pid] = true
						promoted_pids.append(up_pid)
				elif outcome == "bond":
					var bond_out: Dictionary = _resolve_bond_encounter(
						db, gd, people_tbl, places_tbl, feud_pair_set, abs_season, year, season, place_id, pid_a, pid_b, hook_kind, player_id, ties_on, local_rng,
						null, null, {}, [], -1, null, -1, -1, null, "", tie_pair_ro, pair_hist_cache
					)
					if bool(bond_out.get("tie_formed", false)):
						out_ties_formed += 1
					for eid in bond_out.get("event_ids", []):
						event_ids.append(str(eid))
				else:
					var trade_out: Dictionary = _resolve_trade_encounter(
						db, gd, people_tbl, places_tbl, year, season, place_id, pid_a, pid_b, hook_kind, ties_on, local_rng
					)
					if bool(trade_out.get("tie_formed", false)):
						out_ties_formed += 1
					for eid in trade_out.get("event_ids", []):
						event_ids.append(str(eid))

		_apply_v2_coloc_postpass(db, gd, event_ids, abs_season, year, season, people_tbl, pair_hist_cache, tie_queue_box)
		return {
			"encounters": out_encounters,
			"duels": out_duels,
			"deaths": out_deaths,
			"ties_formed": out_ties_formed,
			"event_ids": event_ids,
			"promoted_pids": promoted_pids,
			"pairs_evaluated": out_pairs_evaluated,
		}

	# GDScript oracle path (`WORLD_SIM_FORCE_GDSCRIPT=1` or synthetic partial-table unit fixtures).
	if not db.is_tie_index_ready() and db.count(Ties.TABLE) > 0:
		db.ties_of_any("__warm__")
	var tie_ix: Dictionary = db.tie_index_view()
	var ties_tbl: Dictionary = db.table_view(Ties.TABLE)
	var has_ties_ix: bool = not tie_ix.is_empty()

	# 2. Index arrivals by destination place.
	var touched_places: Dictionary = {}
	var arrivals_by_place: Dictionary = {}
	var arrival_info: Dictionary = {}
	for raw_arr in arrivals:
		if not (raw_arr is Dictionary):
			continue
		var arr: Dictionary = raw_arr as Dictionary
		var pid_v: Variant = arr.get("pid", "")
		var pid: String = pid_v as String if pid_v is String else str(pid_v).strip_edges()
		if pid == "" or (has_claims and claimed_pids.has(pid)):
			continue
		var p_v: Variant = people_tbl.get(pid, null)
		if not (p_v is Dictionary):
			continue
		var p: Dictionary = p_v as Dictionary
		if not _is_eligible_person(p):
			continue
		var dest_v: Variant = arr.get("dest_id", p.get("location_id", ""))
		var dest_id: String = dest_v as String if dest_v is String else str(dest_v).strip_edges()
		if dest_id == "":
			continue
		touched_places[dest_id] = true
		if not arrivals_by_place.has(dest_id):
			arrivals_by_place[dest_id] = {}
		(arrivals_by_place[dest_id] as Dictionary)[pid] = true
		var hk_norm: String = _normalize_hook_kind(str(arr.get("hook_kind", "")), str(arr.get("goal_id", "")))
		var ref_v: Variant = arr.get("dest_ref_id", "")
		var ref_s: String = ref_v as String if ref_v is String else str(ref_v).strip_edges()
		arrival_info[pid] = {
			"hook_kind": hk_norm,
			"goal_id": str(arr.get("goal_id", "")),
			"dest_ref_id": ref_s,
			"dest_id": dest_id,
		}

	# 3. Single O(N) pass over living cultivators to populate place occupant lists and detect
	#    non-arrival hotspot places (`>= 2` active-arc / Tier-0 spotlight / blood-feud cultivators).
	#    Zero `db.ties_of_any()` calls inside the scan!
	var occupants_by_place: Dictionary = {}
	var hot_count_by_place: Dictionary = {}
	var is_arc_pid: Dictionary = {}
	var is_tier0_pid: Dictionary = {}

	var living_src: Array = db.living_raw() if db.is_living_index_ready() else people_tbl.values()
	for raw_p in living_src:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
			continue
		var pid_v: Variant = p.get("id")
		if not (pid_v is String):
			continue
		var pid: String = pid_v as String
		if pid == "" or (has_claims and claimed_pids.has(pid)):
			continue
		var loc_v: Variant = p.get("location_id")
		if not (loc_v is String):
			continue
		var loc_id: String = loc_v as String
		if loc_id == "":
			continue
		var agent_v: Variant = p.get("agent", null)
		# Exclude active mid-route travelers from place occupant scans (`CL-P1-1`).
		if agent_v is Dictionary:
			var tr_occ_v: Variant = (agent_v as Dictionary).get("travel", null)
			if tr_occ_v is Dictionary and not (tr_occ_v as Dictionary).is_empty():
				continue
		var occ_v: Variant = occupants_by_place.get(loc_id, null)
		if occ_v == null:
			var new_occ: Array[String] = [pid]
			occupants_by_place[loc_id] = new_occ
		else:
			(occ_v as Array[String]).append(pid)

		var p_arc: bool = has_active_arcs and active_arc_pids.has(pid)
		var p_t0: bool = false
		if agent_v is Dictionary:
			var ad: Dictionary = agent_v as Dictionary
			if not p_arc and ad.has("arc_id"):
				var aid_v: Variant = ad["arc_id"]
				if aid_v is String and (aid_v as String) != "":
					p_arc = true
			if (ad.has("tier") and int(ad["tier"]) == 0) or (ad.has("sticky_tier") and int(ad["sticky_tier"]) == 0):
				p_t0 = true
		if not p_t0:
			if (
				int(p.get("realm_index", 0)) >= 3
				or p.get("sect_rank") == "tong_chu"
				or p.get("prior_player") == true
			):
				p_t0 = true

		if p_arc:
			is_arc_pid[pid] = true
		if p_t0:
			is_tier0_pid[pid] = true

		if not touched_places.has(loc_id):
			if p_arc or p_t0 or (has_feuds and feud_pids.has(pid)):
				var hc: int = int(hot_count_by_place.get(loc_id, 0)) + 1
				hot_count_by_place[loc_id] = hc
				if hc >= 2:
					touched_places[loc_id] = true

	if touched_places.is_empty():
		return {
			"encounters": 0,
			"duels": 0,
			"deaths": 0,
			"ties_formed": 0,
			"event_ids": event_ids,
			"promoted_pids": promoted_pids,
			"pairs_evaluated": 0,
		}

	var sorted_places: Array[String] = []
	sorted_places.resize(touched_places.size())
	var s_i: int = 0
	for raw_pl in touched_places:
		sorted_places[s_i] = raw_pl as String if raw_pl is String else str(raw_pl)
		s_i += 1
	sorted_places.sort()

	# 4. Process each touched place in canonical sorted order.
	for place_id in sorted_places:
		var occ_v: Variant = occupants_by_place.get(place_id, null)
		if occ_v == null:
			continue
		var raw_occ: Array[String] = occ_v as Array[String]
		if raw_occ.size() < 2:
			continue

		var arr_set: Dictionary = arrivals_by_place.get(place_id, {}) as Dictionary
		var shortlist: Array = _build_bounded_shortlist(
			people_tbl,
			ties_tbl,
			tie_ix,
			has_ties_ix,
			raw_occ,
			arr_set,
			arrival_info,
			is_arc_pid,
			is_tier0_pid,
			war_enemies_by_sect,
			feud_pids,
			feud_pair_set,
			used_actors,
			max_shortlist
		)
		if shortlist.is_empty():
			continue

		var shortlist_n: int = shortlist.size()
		var place_encounters: int = 0

		for cand_v in shortlist:
			if place_encounters >= max_per_place:
				break
			var cand: Dictionary = cand_v as Dictionary
			var pid_a: String = str(cand["a"])
			var pid_b: String = str(cand["b"])
			if used_actors.has(pid_a) or used_actors.has(pid_b):
				continue

			var pa_v: Variant = people_tbl.get(pid_a, null)
			var pb_v: Variant = people_tbl.get(pid_b, null)
			if not (pa_v is Dictionary) or not (pb_v is Dictionary):
				continue
			var pa_ro: Dictionary = pa_v as Dictionary
			var pb_ro: Dictionary = pb_v as Dictionary
			if not _is_eligible_person(pa_ro) or not _is_eligible_person(pb_ro):
				continue

			out_pairs_evaluated += 1
			var hook_kind: String = str(cand["hook_kind"])
			local_rng.seed = RngUtils.stable_hash_continue(
				coloc_seed_prefix_hash, "%s:%s:coloc" % [pid_a, pid_b]
			)

			var base_p: float = float(base_hook_prob.get(hook_kind, float(eff_cfg.get("coloc_encounter_chance", DEFAULT_ENCOUNTER_CHANCE))))
			var crowd_dampener: float = minf(1.0, crowd_ref / float(maxi(1, shortlist_n)))
			var p_trigger: float = clampf(base_p * crowd_dampener, prob_min, prob_max)
			if local_rng.randf() >= p_trigger:
				continue

			# Commit actor reservations (disjoint pairs guarantee).
			used_actors[pid_a] = true
			used_actors[pid_b] = true
			place_encounters += 1
			out_encounters += 1

			var outcome: String = _roll_outcome(
				db, pa_ro, pb_ro, hook_kind, outcome_weights_by_hook, outcome_weights_default, local_rng
			)

			if outcome == "lethal" or outcome == "spar":
				out_duels += 1
				var duel_out: Dictionary = _resolve_duel_encounter(
					db,
					gd,
					people_tbl,
					places_tbl,
					obs_watchlist_set,
					abs_season,
					year,
					season,
					game_seed,
					place_id,
					pid_a,
					pid_b,
					hook_kind,
					outcome == "lethal",
					upset_threshold,
					mortality_cfg,
					ticker,
					ratings,
					ties_on,
					local_rng,
					pa_ro,
					pb_ro,
					duel_ctx,
					tie_queue_box,
					met_set
				)
				if bool(duel_out.get("died", false)):
					out_deaths += 1
				for eid in duel_out.get("event_ids", []):
					event_ids.append(str(eid))
				var up_pid: String = str(duel_out.get("promoted_pid", ""))
				if up_pid != "" and not promoted_seen.has(up_pid):
					promoted_seen[up_pid] = true
					promoted_pids.append(up_pid)
			elif outcome == "bond":
				var bond_out: Dictionary = _resolve_bond_encounter(
					db, gd, people_tbl, places_tbl, feud_pair_set, abs_season, year, season, place_id, pid_a, pid_b, hook_kind, player_id, ties_on, local_rng,
					null, null, {}, [], -1, null, -1, -1, null, "", tie_pair_ro, pair_hist_cache
				)
				if bool(bond_out.get("tie_formed", false)):
					out_ties_formed += 1
				for eid in bond_out.get("event_ids", []):
					event_ids.append(str(eid))
			else:
				var trade_out: Dictionary = _resolve_trade_encounter(
					db, gd, people_tbl, places_tbl, year, season, place_id, pid_a, pid_b, hook_kind, ties_on, local_rng
				)
				if bool(trade_out.get("tie_formed", false)):
					out_ties_formed += 1
				for eid in trade_out.get("event_ids", []):
					event_ids.append(str(eid))

	_apply_v2_coloc_postpass(db, gd, event_ids, abs_season, year, season, people_tbl, pair_hist_cache, tie_queue_box)
	return {
		"encounters": out_encounters,
		"duels": out_duels,
		"deaths": out_deaths,
		"ties_formed": out_ties_formed,
		"event_ids": event_ids,
		"promoted_pids": promoted_pids,
		"pairs_evaluated": out_pairs_evaluated,
	}


static func _is_tier01_for_memory(p: Dictionary) -> bool:
	if p.is_empty() or p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
		return false
	var ck_v: Variant = p.get("cast_key", null)
	if ck_v != null and str(ck_v) != "":
		return true
	if int(p.get("realm_index", 0)) >= 3 or p.get("prior_player") == true or p.get("evergreen_prodigy") == true:
		return true
	var sr_v: Variant = p.get("sect_rank", null)
	if sr_v != null:
		var sr_s: String = sr_v if sr_v is String else str(sr_v)
		if sr_s == "tong_chu" or sr_s == "thai_thuong":
			return true
	var ag_v: Variant = p.get("agent", null)
	return ag_v is Dictionary and str((ag_v as Dictionary).get("arc_id", "")) != ""


static func _first_personality_trait(p: Dictionary) -> String:
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		var pers_v: Variant = (nt_v as Dictionary).get("personality", null)
		if pers_v is Array and not (pers_v as Array).is_empty():
			var first: Variant = (pers_v as Array)[0]
			return str((first as Dictionary).get("id", "")) if first is Dictionary else str(first)
	return ""


static func _flush_gd_v2(
	db: WorldDB, events_tbl: Dictionary, people_tbl: Dictionary, gd_eids_all: Array,
	year: int, season: int, abs_season: int, ties_tbl: Dictionary, tie_pair: Dictionary,
	nat_mem_dirty: Array, nat_trait_ops: Array, ins_at: int, tie_queue_box: Array = []
) -> void:
	if gd_eids_all.is_empty(): return
	var gv2: Dictionary = WorldSimBackend.apply_coloc_v2_postpass_full(events_tbl, people_tbl, gd_eids_all, year, season, abs_season, ties_tbl, tie_pair)
	_AgencyGuards.enqueue_coloc_betrayal_ties(db, events_tbl, gd_eids_all, tie_queue_box); gd_eids_all.clear()
	if gv2.is_empty(): return
	for dmp_g in gv2["mem_dirty_pids"] as PackedStringArray: nat_mem_dirty.append(dmp_g)
	var tops_g: Array = gv2["trait_evolve_ops"] as Array
	if ins_at >= 0 and ins_at < nat_trait_ops.size():
		for gi in tops_g.size(): nat_trait_ops.insert(ins_at + gi, tops_g[gi])
	else:
		nat_trait_ops.append_array(tops_g)


## Unified v2 post-pass running identically after BOTH native and GDScript co-location resolution
## so `NpcMemories`, bounded trait evolution, and `data["prose"]` descriptors preserve 100%
## bit-identical Native <-> GDScript parity with zero `observer_watched` branching.
static func _apply_v2_coloc_postpass(
	db: WorldDB, gd: GameData, event_ids: Array, abs_season: int, year: int, season: int,
	people_tbl: Dictionary, pair_hist_cache: Dictionary = {}, tie_queue_box: Array = []
) -> void:
	if db == null or event_ids.is_empty(): return
	var events_tbl: Dictionary = db.table_view("events")
	var nat_full: Dictionary = WorldSimBackend.apply_coloc_v2_postpass_full(events_tbl, people_tbl, event_ids, year, season, abs_season, db.table_view("ties"), db.tie_pair_view())
	if not nat_full.is_empty():
		_AgencyGuards.enqueue_coloc_betrayal_ties(db, events_tbl, event_ids, tie_queue_box)
		var dirty_m_pids: PackedStringArray = nat_full["mem_dirty_pids"] as PackedStringArray
		for dmp in dirty_m_pids:
			db.mark_ag_memory_dirty(dmp)
		var tr_ops: Array = nat_full["trait_evolve_ops"] as Array
		if not tr_ops.is_empty():
			var extra_n: Array[String] = []
			for raw_top in tr_ops:
				var top: Array = raw_top as Array
				var tr_n: Dictionary = _NpcMemories.maybe_evolve_trait(
					db, top[0] as String, top[1] as String, abs_season, gd, year, season
				)
				if bool(tr_n.get("shifted", false)) and str(tr_n.get("event_id", "")) != "":
					extra_n.append(str(tr_n["event_id"]))
			for ex_n in extra_n:
				event_ids.append(ex_n)
		return
	var nat_ops: Variant = WorldSimBackend.apply_coloc_v2_postpass(events_tbl, people_tbl, event_ids)
	if nat_ops is Array:
		_AgencyGuards.enqueue_coloc_betrayal_ties(db, events_tbl, event_ids, tie_queue_box); var extra_n: Array[String] = []
		for raw_op in nat_ops as Array:
			var op: Array = raw_op as Array
			var op_pid: String = op[0] as String
			var op_kind: String = op[1] as String
			var op_eid: String = op[2] as String
			var op_other: String = op[3] as String if typeof(op[3]) == TYPE_STRING else str(op[3])
			var op_tk: String = op[4] as String
			var op_ev: String = op[5] as String
			var op_other_id: String = (
				op[6] as String if typeof(op[6]) == TYPE_STRING else str(op[6])
			) if op.size() > 6 else ""
			var mem_p: Dictionary = {"other": op_other, "other_name": op_other}
			if op_other_id != "":
				mem_p["other_id"] = op_other_id
			if op_tk != "":
				mem_p["tie_kind"] = op_tk
			_NpcMemories.record_memory(db, op_pid, op_kind, op_eid, "mem." + op_kind, mem_p, year, season)
			if op_ev != "":
				var tr_n: Dictionary = _NpcMemories.maybe_evolve_trait(db, op_pid, op_ev, abs_season, gd, year, season)
				if bool(tr_n.get("shifted", false)) and str(tr_n.get("event_id", "")) != "":
					extra_n.append(str(tr_n["event_id"]))
		for ex_n in extra_n:
			event_ids.append(ex_n)
		return
	var n_init: int = event_ids.size()
	var extra_eids: Array[String] = []
	for i in n_init:
		var eid: String = str(event_ids[i])
		var ev_v: Variant = events_tbl.get(eid, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var data_v: Variant = ev.get("data", null)
		if not (data_v is Dictionary):
			continue
		var data: Dictionary = data_v as Dictionary
		var ev_type: String = str(ev.get("type", ""))
		var ev_kind: String = str(data.get("kind", ""))

		if ev_type == "coloc_duel":
			var winner_id: String = str(data.get("winner", ""))
			var loser_id: String = str(data.get("loser", ""))
			var place_id: String = str(data.get("place", ""))
			var is_lethal: bool = bool(data.get("lethal", false))
			var is_upset: bool = bool(data.get("upset", false))
			var pw: Dictionary = people_tbl.get(winner_id, {}) as Dictionary
			var pl: Dictionary = people_tbl.get(loser_id, {}) as Dictionary
			var w_name: String = str(pw.get("name", winner_id))
			var l_name: String = str(pl.get("name", loser_id))
			var outcome_tag: String = "lethal" if is_lethal else ("upset" if is_upset else "victory")
			var duel_slots := {
				"actor": w_name,
				"target": l_name,
				"realm": int(pw.get("realm_index", 0)),
				"outcome": outcome_tag,
				"lethal": is_lethal,
				"upset": is_upset,
			}
			if place_id != "":
				duel_slots["place_id"] = place_id
			var pw_sid: String = str(pw.get("sect_id", ""))
			if pw_sid != "":
				duel_slots["sect_id"] = pw_sid
			var pw_tr: String = _first_personality_trait(pw)
			if pw_tr != "":
				duel_slots["trait_tag"] = pw_tr
			data["prose"] = {
				"comp_id": "coloc_duel",
				"slots": duel_slots,
			}
			ev["text"] = ""
			data.erase("text_params")
			if (is_lethal or is_upset) and _is_tier01_for_memory(pw):
				_NpcMemories.record_memory(
					db, winner_id, "duel_win", eid, "mem.duel_win",
					{"other": l_name, "other_id": loser_id, "other_name": l_name}, year, season
				)
				var tr_w: Dictionary = _NpcMemories.maybe_evolve_trait(
					db, winner_id, "duel_win", abs_season, gd, year, season
				)
				if bool(tr_w.get("shifted", false)) and str(tr_w.get("event_id", "")) != "":
					extra_eids.append(str(tr_w["event_id"]))
			if (is_lethal or is_upset) and _is_tier01_for_memory(pl):
				_NpcMemories.record_memory(
					db, loser_id, "duel_defeat", eid, "mem.duel_defeat",
					{"other": w_name, "other_id": winner_id, "other_name": w_name}, year, season
				)
				var tr_l: Dictionary = _NpcMemories.maybe_evolve_trait(
					db, loser_id, "duel_defeat", abs_season, gd, year, season
				)
				if bool(tr_l.get("shifted", false)) and str(tr_l.get("event_id", "")) != "":
					extra_eids.append(str(tr_l["event_id"]))

		elif ev_type == "tie_formed":
			var tie_kind: String = str(data.get("tie_kind", ""))
			if tie_kind != "dao_lu" and tie_kind != "ket_nghia" and tie_kind != "su_do":
				continue
			var pid_a: String = str(data.get("a", ""))
			var pid_b: String = str(data.get("b", ""))
			var place_id: String = str(data.get("place", ""))
			var pa: Dictionary = people_tbl.get(pid_a, {}) as Dictionary
			var pb: Dictionary = people_tbl.get(pid_b, {}) as Dictionary
			var a_name: String = str(pa.get("name", pid_a))
			var b_name: String = str(pb.get("name", pid_b))
			var bond_outcome: String = (
				"dao_lu"
				if tie_kind == "dao_lu"
				else ("sworn" if tie_kind == "ket_nghia" else "master_disciple")
			)
			var bond_slots := {
				"actor": a_name,
				"target": b_name,
				"realm": int(pa.get("realm_index", 0)),
				"outcome": bond_outcome,
				"tie_kind": tie_kind,
			}
			if place_id != "":
				bond_slots["place_id"] = place_id
			var pa_sid: String = str(pa.get("sect_id", ""))
			if pa_sid != "":
				bond_slots["sect_id"] = pa_sid
			var pa_tr: String = _first_personality_trait(pa)
			if pa_tr != "":
				bond_slots["trait_tag"] = pa_tr
			data["prose"] = {
				"comp_id": "coloc_bond",
				"slots": bond_slots,
			}
			ev["text"] = ""
			data.erase("text_params")
			if tie_kind == "dao_lu" or tie_kind == "ket_nghia":
				if _is_tier01_for_memory(pa):
					_NpcMemories.record_memory(
						db, pid_a, "dao_lu_bond", eid, "mem.dao_lu_bond",
						{"other": b_name, "other_id": pid_b, "other_name": b_name, "tie_kind": tie_kind}, year, season
					)
					if tie_kind == "dao_lu":
						var tr_a: Dictionary = _NpcMemories.maybe_evolve_trait(
							db, pid_a, "dao_lu_bond", abs_season, gd, year, season
						)
						if bool(tr_a.get("shifted", false)) and str(tr_a.get("event_id", "")) != "":
							extra_eids.append(str(tr_a["event_id"]))
				if _is_tier01_for_memory(pb):
					_NpcMemories.record_memory(
						db, pid_b, "dao_lu_bond", eid, "mem.dao_lu_bond",
						{"other": a_name, "other_id": pid_a, "other_name": a_name, "tie_kind": tie_kind}, year, season
					)
					if tie_kind == "dao_lu":
						var tr_b: Dictionary = _NpcMemories.maybe_evolve_trait(
							db, pid_b, "dao_lu_bond", abs_season, gd, year, season
						)
						if bool(tr_b.get("shifted", false)) and str(tr_b.get("event_id", "")) != "":
							extra_eids.append(str(tr_b["event_id"]))

		elif ev_type == "npc_agency" and ev_kind == "coloc_bond":
			var pid_a: String = str(data.get("a", ""))
			var pid_b: String = str(data.get("b", ""))
			var place_id: String = str(data.get("place", ""))
			var hook_kind: String = str(data.get("hook_kind", ""))
			var pa: Dictionary = people_tbl.get(pid_a, {}) as Dictionary
			var pb: Dictionary = people_tbl.get(pid_b, {}) as Dictionary
			var a_name: String = str(pa.get("name", pid_a))
			var b_name: String = str(pb.get("name", pid_b))
			var soft_bond_outcome: String = (
				"reconcile"
				if (hook_kind == "blood_feud" or hook_kind == "war_enemy" or hook_kind == "rival")
				else "friend"
			)
			var sb_slots := {
				"actor": a_name,
				"target": b_name,
				"realm": int(pa.get("realm_index", 0)),
				"outcome": soft_bond_outcome,
			}
			var existing_tie_b: Dictionary = db.tie_between(pid_a, pid_b) if db != null else {}
			var is_known_pair_b: bool = bool(data.get("renewed_bond", false)) or not existing_tie_b.is_empty()
			if not is_known_pair_b:
				is_known_pair_b = _pair_has_hist_cached(pa, pb, pid_a, pid_b, pair_hist_cache)
			if is_known_pair_b:
				sb_slots["renewed_bond"] = true
			if not existing_tie_b.is_empty():
				var epin_v: Variant = existing_tie_b.get("pin", null)
				if epin_v is Dictionary:
					var epin: Dictionary = epin_v as Dictionary
					if epin.has("dao_lu"):
						sb_slots["existing_bond"] = "dao_lu"
					elif epin.has("ket_nghia"):
						sb_slots["existing_bond"] = "ket_nghia"
					elif epin.has("su_do"):
						sb_slots["existing_bond"] = "su_do"
					elif epin.has("kin"):
						sb_slots["existing_bond"] = "kin"
			if place_id != "":
				sb_slots["place_id"] = place_id
			var pas_sid: String = str(pa.get("sect_id", ""))
			if pas_sid != "":
				sb_slots["sect_id"] = pas_sid
			var pas_tr: String = _first_personality_trait(pa)
			if pas_tr != "":
				sb_slots["trait_tag"] = pas_tr
			data["prose"] = {
				"comp_id": "coloc_bond",
				"slots": sb_slots,
			}
			ev["text"] = ""
			data.erase("text_params")

		elif ev_type == "npc_agency" and ev_kind == "coloc_rivalry_spark":
			var pid_a: String = str(data.get("a", ""))
			var pid_b: String = str(data.get("b", ""))
			var place_id: String = str(data.get("place", ""))
			var hook_kind: String = str(data.get("hook_kind", ""))
			var pa: Dictionary = people_tbl.get(pid_a, {}) as Dictionary
			var pb: Dictionary = people_tbl.get(pid_b, {}) as Dictionary
			var sect_a: String = str(pa.get("sect_id", ""))
			var sect_b: String = str(pb.get("sect_id", ""))
			var has_pos_tie: bool = _has_positive_trust_tie(db, pid_a, pid_b)
			var cand_betrayal: bool = has_pos_tie and (
				(sect_a != "" and sect_a == sect_b)
				or hook_kind == "courtship"
				or hook_kind == "sect_duty"
				or hook_kind == "fate"
			)
			var is_betrayal: bool = false
			if cand_betrayal:
				var provoked: bool = _was_provoked_by_target(pa, pid_b, hook_kind)
				var w_bet: float = betrayal_trait_weight(pa, provoked)
				if w_bet >= 1.0:
					is_betrayal = true
				elif w_bet > 0.0:
					var h_bet: int = int(RngUtils.stable_hash("coloc_bet_tr:%s:%s:%d" % [pid_a, pid_b, abs_season]) % 1000)
					is_betrayal = (float(h_bet) / 1000.0) < w_bet
			var bet_outcome: String = (
				"betrayal"
				if is_betrayal
				else ("ambush" if (hook_kind == "blood_feud" or hook_kind == "war_enemy") else "grudge")
			)
			var a_name: String = str(pa.get("name", pid_a))
			var b_name: String = str(pb.get("name", pid_b))
			var bet_slots := {
				"actor": a_name,
				"target": b_name,
				"realm": int(pa.get("realm_index", 0)),
				"outcome": bet_outcome,
			}
			if place_id != "":
				bet_slots["place_id"] = place_id
			if sect_a != "":
				bet_slots["sect_id"] = sect_a
			var pab_tr: String = _first_personality_trait(pa)
			if pab_tr != "":
				bet_slots["trait_tag"] = pab_tr
			data["prose"] = {
				"comp_id": "coloc_betrayal",
				"slots": bet_slots,
			}
			ev["text"] = ""
			data.erase("text_params")
			if is_betrayal:
				_AgencyGuards.enqueue_coloc_betrayal_ties(db, events_tbl, [eid], tie_queue_box); if _is_tier01_for_memory(pa):
					_NpcMemories.record_memory(
						db, pid_a, "betrayal", eid, "mem.betrayal",
						{"other": b_name, "other_id": pid_b, "other_name": b_name}, year, season
					)
					var tr_ba: Dictionary = _NpcMemories.maybe_evolve_trait(
						db, pid_a, "betrayal", abs_season, gd, year, season
					)
					if bool(tr_ba.get("shifted", false)) and str(tr_ba.get("event_id", "")) != "":
						extra_eids.append(str(tr_ba["event_id"]))
				if _is_tier01_for_memory(pb):
					_NpcMemories.record_memory(
						db, pid_b, "betrayal", eid, "mem.betrayal",
						{"other": a_name, "other_id": pid_a, "other_name": a_name}, year, season
					)
					var tr_bb: Dictionary = _NpcMemories.maybe_evolve_trait(
						db, pid_b, "betrayal", abs_season, gd, year, season
					)
					if bool(tr_bb.get("shifted", false)) and str(tr_bb.get("event_id", "")) != "":
						extra_eids.append(str(tr_bb["event_id"]))

	for ex_eid in extra_eids:
		event_ids.append(ex_eid)


# --- Native C++ Shortlist Batch Helper ------------------------------------------------------------


static func _pack_coloc_slots(pid_set: Dictionary, pslot: Dictionary) -> PackedInt32Array:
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


static func _try_build_native_cached_shortlists(
	db: WorldDB,
	arrivals: Array,
	use_last_arrivals: bool,
	people_tbl: Dictionary,
	claimed_pids: Dictionary,
	active_arc_pids: Dictionary,
	war_enemies_by_sect: Dictionary,
	max_shortlist: int,
	coloc_seed_prefix_hash: int,
	base_hook_probs: PackedFloat64Array,
	crowd_ref: float,
	prob_min: float,
	prob_max: float,
	max_per_place: int
) -> Dictionary:
	var place_idx_to_id: PackedStringArray = db.s2_place_idx_to_id_view()
	if place_idx_to_id.is_empty():
		return {}
	var pslot: Dictionary = db.person_slots_view()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var sid_to_idx: Dictionary = db.s2_sid_to_idx_view()

	var arr_slots := PackedInt32Array()
	var arr_place_idx := PackedInt32Array()
	var arr_hook_code := PackedByteArray()
	var arr_ref_slot := PackedInt32Array()
	if not use_last_arrivals and not arrivals.is_empty():
		var has_claims: bool = not claimed_pids.is_empty()
		for raw_arr in arrivals:
			if not (raw_arr is Dictionary):
				continue
			var arr: Dictionary = raw_arr as Dictionary
			var pid_v: Variant = arr.get("pid", "")
			var pid: String = pid_v as String if pid_v is String else str(pid_v).strip_edges()
			if pid == "" or (has_claims and claimed_pids.has(pid)):
				continue
			var sl_v: Variant = pslot.get(pid, null)
			if sl_v == null:
				continue
			var p_v: Variant = people_tbl.get(pid, null)
			if not (p_v is Dictionary) or not _is_eligible_person(p_v as Dictionary):
				continue
			var dest_v: Variant = arr.get("dest_id", (p_v as Dictionary).get("location_id", ""))
			var dest_id: String = dest_v as String if dest_v is String else str(dest_v).strip_edges()
			if dest_id == "":
				continue
			var pidx_v: Variant = place_to_idx.get(dest_id, null)
			if pidx_v == null:
				return {}
			var hk_norm: String = _normalize_hook_kind(str(arr.get("hook_kind", "")), str(arr.get("goal_id", "")))
			var hk_code: int = 0
			if hk_norm != "":
				var hkc_v: Variant = _HOOK_CODE_BY_CANON.get(hk_norm, null)
				if hkc_v == null:
					return {}
				hk_code = int(hkc_v)
			var ref_v: Variant = arr.get("dest_ref_id", "")
			var ref_s: String = ref_v as String if ref_v is String else str(ref_v).strip_edges()
			var rsl: int = int(pslot[ref_s]) if (ref_s != "" and pslot.has(ref_s)) else -1
			arr_slots.append(int(sl_v))
			arr_place_idx.append(int(pidx_v))
			arr_hook_code.append(hk_code)
			arr_ref_slot.append(rsl)

	var res: Dictionary = WorldSimBackend.agency_coloc_cached({
		"db_id": db.get_instance_id(),
		"pack_inline": true,
		"person_slot": pslot,
		"sid_to_idx": sid_to_idx,
		"claimed_pids": claimed_pids,
		"active_arc_pids": active_arc_pids,
		"war_enemies_by_sect": war_enemies_by_sect,
		"max_shortlist": max_shortlist,
		"max_pairs_per_actor": DEFAULT_MAX_PAIRS_PER_ACTOR,
		"use_last_arrivals": use_last_arrivals,
		"arr_slots": arr_slots,
		"arr_place_idx": arr_place_idx,
		"arr_hook_code": arr_hook_code,
		"arr_ref_slot": arr_ref_slot,
		"coloc_seed_prefix_hash": coloc_seed_prefix_hash,
		"base_hook_probs": base_hook_probs,
		"crowd_ref": crowd_ref,
		"prob_min": prob_min,
		"prob_max": prob_max,
		"max_per_place": max_per_place,
	})
	if res.is_empty():
		return {}
	res["place_idx_to_id"] = place_idx_to_id
	return res


static func _try_build_native_shortlists(
	db: WorldDB,
	arrivals: Array,
	people_tbl: Dictionary,
	claimed_pids: Dictionary,
	active_arc_pids: Dictionary,
	feud_pids: Dictionary,
	war_enemies_by_sect: Dictionary,
	max_shortlist: int,
	coloc_seed_prefix_hash: int,
	base_hook_probs: PackedFloat64Array,
	crowd_ref: float,
	prob_min: float,
	prob_max: float,
	max_per_place: int
) -> Dictionary:
	if not WorldSimBackend.is_native_available() or db.count("places") <= 0 or not db.is_people_soa_ready():
		return {}
	var soa: Dictionary = db.agency_soa_view()
	var n_slots: int = db.slot_records_view().size()
	var pid_lex: PackedInt32Array = soa["ag_pid_lex_rank"] as PackedInt32Array
	var pl_lex: PackedInt32Array = soa["place_lex_rank"] as PackedInt32Array
	if n_slots <= 0 or pid_lex.size() != n_slots or pl_lex.is_empty():
		return {}
	# Ensure living slots and person SoA are completely up to date without triggering a full rebuild.
	if db.needs_people_soa_refresh():
		db.ensure_people_soa()
	soa = db.agency_soa_view()
	var pslot: Dictionary = db.person_slots_view()
	var place_to_idx: Dictionary = db.s2_place_to_idx_view()
	var sid_to_idx: Dictionary = db.s2_sid_to_idx_view()

	var arr_slots := PackedInt32Array()
	var arr_place_idx := PackedInt32Array()
	var arr_hook_code := PackedByteArray()
	var arr_ref_slot := PackedInt32Array()
	var has_claims: bool = not claimed_pids.is_empty()
	for raw_arr in arrivals:
		if not (raw_arr is Dictionary):
			continue
		var arr: Dictionary = raw_arr as Dictionary
		var pid_v: Variant = arr.get("pid", "")
		var pid: String = pid_v as String if pid_v is String else str(pid_v).strip_edges()
		if pid == "" or (has_claims and claimed_pids.has(pid)):
			continue
		var sl_v: Variant = pslot.get(pid, null)
		if sl_v == null:
			continue
		var p_v: Variant = people_tbl.get(pid, null)
		if not (p_v is Dictionary) or not _is_eligible_person(p_v as Dictionary):
			continue
		var dest_v: Variant = arr.get("dest_id", (p_v as Dictionary).get("location_id", ""))
		var dest_id: String = dest_v as String if dest_v is String else str(dest_v).strip_edges()
		if dest_id == "":
			continue
		var pidx_v: Variant = place_to_idx.get(dest_id, null)
		if pidx_v == null:
			return {}
		var hk_norm: String = _normalize_hook_kind(str(arr.get("hook_kind", "")), str(arr.get("goal_id", "")))
		var hk_code: int = 0
		if hk_norm != "":
			var hkc_v: Variant = _HOOK_CODE_BY_CANON.get(hk_norm, null)
			if hkc_v == null:
				return {}
			hk_code = int(hkc_v)
		var ref_v: Variant = arr.get("dest_ref_id", "")
		var ref_s: String = ref_v as String if ref_v is String else str(ref_v).strip_edges()
		var rsl: int = int(pslot[ref_s]) if (ref_s != "" and pslot.has(ref_s)) else -1
		arr_slots.append(int(sl_v))
		arr_place_idx.append(int(pidx_v))
		arr_hook_code.append(hk_code)
		arr_ref_slot.append(rsl)

	var war_sect_a := PackedInt32Array()
	var war_sect_b := PackedInt32Array()
	if not war_enemies_by_sect.is_empty():
		for sa in war_enemies_by_sect:
			var sa_v: Variant = sid_to_idx.get(sa, null)
			if sa_v == null:
				continue
			var sa_i: int = int(sa_v)
			for sb in war_enemies_by_sect[sa] as Dictionary:
				if str(sa) < str(sb):
					var sb_v: Variant = sid_to_idx.get(sb, null)
					if sb_v != null:
						war_sect_a.append(sa_i)
						war_sect_b.append(int(sb_v))

	var coloc_ties: Dictionary = db.ensure_agency_coloc_tie_arrays()
	var slot_tie_static_mask: PackedByteArray = db.ensure_agency_slot_tie_static_mask()
	var params := {
		"max_shortlist": max_shortlist,
		"max_pairs_per_actor": DEFAULT_MAX_PAIRS_PER_ACTOR,
		"living_slots": soa["living_slots"],
		"s2_flags": soa["s2_flags"],
		"s2_place_idx": soa["s2_place_idx"],
		"s2_sect_idx": soa["s2_sect_idx"],
		"s2_realm": soa["s2_realm"],
		"ag_pid_lex_rank": soa["ag_pid_lex_rank"],
		"ag_pid_bytes": soa["ag_pid_bytes"],
		"ag_pid_offsets": soa["ag_pid_offsets"],
		"ag_person_flags": soa["ag_person_flags"],
		"ag_agent_flags": soa["ag_agent_flags"],
		"ag_tier": soa["ag_tier"],
		"ag_sticky_tier": soa["ag_sticky_tier"],
		"ag_resident_hook": soa["ag_resident_hook"],
		"place_lex_rank": soa["place_lex_rank"],
		"sect_lex_rank": soa["sect_lex_rank"],
		"claimed_slots": _pack_coloc_slots(claimed_pids, pslot),
		"active_arc_slots": _pack_coloc_slots(active_arc_pids, pslot),
		"slot_tie_static_mask": slot_tie_static_mask,
		"arr_slots": arr_slots,
		"arr_place_idx": arr_place_idx,
		"arr_hook_code": arr_hook_code,
		"arr_ref_slot": arr_ref_slot,
		"war_sect_a": war_sect_a,
		"war_sect_b": war_sect_b,
		"tie_a_slot": coloc_ties["a_slot"],
		"tie_b_slot": coloc_ties["b_slot"],
		"tie_hook_code": coloc_ties["hook_code"],
		"tie_is_feud": coloc_ties["is_feud"],
		"eval_triggers": true,
		"coloc_seed_prefix_hash": coloc_seed_prefix_hash,
		"base_hook_probs": base_hook_probs,
		"crowd_ref": crowd_ref,
		"prob_min": prob_min,
		"prob_max": prob_max,
		"max_per_place": max_per_place,
	}
	var res: Dictionary = WorldSimBackend.agency_build_coloc_shortlists(params)
	if res.is_empty() or (not res.has("trig_place_idx") and not res.has("place_idx")):
		return {}
	res["place_idx_to_id"] = soa["place_idx_to_id"]
	return res


# --- Bounded Indexed Join & Purely World-Derived Shortlist ----------------------------------------


static func _build_bounded_shortlist(
	people_tbl: Dictionary,
	ties_tbl: Dictionary,
	tie_ix: Dictionary,
	has_ties_ix: bool,
	raw_occ: Array[String],
	arr_set: Dictionary,
	arrival_info: Dictionary,
	is_arc_pid: Dictionary,
	is_tier0_pid: Dictionary,
	war_enemies_by_sect: Dictionary,
	feud_pids: Dictionary,
	feud_pair_set: Dictionary,
	used_actors: Dictionary,
	max_shortlist: int
) -> Array:
	# Partition occupants directly into 4 exact world-priority buckets (arc+t0, arc, t0, rest)
	# and sort each bucket with native C++ Array.sort() — zero GDScript lambda sort_custom overhead!
	var b_arc_t0: Array[String] = []
	var b_arc: Array[String] = []
	var b_t0: Array[String] = []
	var b_rest: Array[String] = []
	var occ_set: Dictionary = {}
	var has_used: bool = not used_actors.is_empty()
	var has_arcs: bool = not is_arc_pid.is_empty()
	var has_t0s: bool = not is_tier0_pid.is_empty()
	for pid in raw_occ:
		if has_used and used_actors.has(pid):
			continue
		occ_set[pid] = true
		var pa: bool = has_arcs and is_arc_pid.has(pid)
		var pt: bool = has_t0s and is_tier0_pid.has(pid)
		if pa:
			if pt:
				b_arc_t0.append(pid)
			else:
				b_arc.append(pid)
		elif pt:
			b_t0.append(pid)
		else:
			b_rest.append(pid)

	var n_occ: int = b_arc_t0.size() + b_arc.size() + b_t0.size() + b_rest.size()
	if n_occ < 2:
		return []

	if b_arc_t0.size() > 1:
		b_arc_t0.sort()
	if b_arc.size() > 1:
		b_arc.sort()
	if b_t0.size() > 1:
		b_t0.sort()
	if b_rest.size() > 1:
		b_rest.sort()

	var occ: Array[String] = []
	if not b_arc_t0.is_empty():
		occ.append_array(b_arc_t0)
	if not b_arc.is_empty():
		occ.append_array(b_arc)
	if not b_t0.is_empty():
		occ.append_array(b_t0)
	if not b_rest.is_empty():
		occ.append_array(b_rest)

	var side_cap: int = maxi(4, int(ceil(sqrt(float(max_shortlist) * 2.0))))
	var bucket_cap: int = mini(max_shortlist, 12)
	var has_wars: bool = not war_enemies_by_sect.is_empty()
	var by_sect: Dictionary = {}
	var by_hook: Dictionary = {}
	var hook_of: Dictionary = {}
	var has_arrivals: bool = not arr_set.is_empty()

	for pid in occ:
		var p: Dictionary = people_tbl[pid] as Dictionary
		if has_wars:
			var sid_v: Variant = p.get("sect_id", "")
			var sid: String = sid_v as String if sid_v is String else str(sid_v).strip_edges()
			if sid != "" and war_enemies_by_sect.has(sid):
				var s_arr_v: Variant = by_sect.get(sid, null)
				if s_arr_v == null:
					var s_arr: Array[String] = [pid]
					by_sect[sid] = s_arr
				elif (s_arr_v as Array[String]).size() < side_cap:
					(s_arr_v as Array[String]).append(pid)

		var hk: String = ""
		if has_arrivals and arrival_info.has(pid):
			hk = str((arrival_info[pid] as Dictionary).get("hook_kind", ""))
			hook_of[pid] = hk
		elif p.has("agent"):
			hk = _infer_resident_hook(p)
		if hk != "":
			var h_arr_v: Variant = by_hook.get(hk, null)
			if h_arr_v == null:
				var h_arr: Array[String] = [pid]
				by_hook[hk] = h_arr
			elif (h_arr_v as Array[String]).size() < bucket_cap:
				(h_arr_v as Array[String]).append(pid)

	var raw_candidates: Array = []
	var seen_pairs: Dictionary = {}
	var has_feuds: bool = not feud_pids.is_empty()

	# Pass A: Direct tie join (using WorldDB's persistent O(1) `_tie_ix`) + explicit `dest_ref_id`
	# vendetta/target join. Always inspects ALL arrivals, ALL active-arc / Tier-0 / blood-feud
	# occupants, plus the first `max_shortlist * 2` canonical residents (bounding giant hubs cleanly).
	var pass_a_ord_lim: int = max_shortlist * 2
	for occ_i in n_occ:
		var pid: String = occ[occ_i]
		var is_arr: bool = has_arrivals and arrival_info.has(pid)
		if is_arr:
			var info: Dictionary = arrival_info[pid] as Dictionary
			var ref_id: String = str(info.get("dest_ref_id", ""))
			if ref_id != "" and ref_id != pid and occ_set.has(ref_id):
				var ref_hook: String = str(info.get("hook_kind", ""))
				if ref_hook == "":
					ref_hook = "blood_feud"
				_offer_candidate(
					raw_candidates,
					seen_pairs,
					pid,
					ref_id,
					ref_hook,
					is_arc_pid,
					is_tier0_pid,
					people_tbl,
					war_enemies_by_sect,
					feud_pair_set
				)
		if not has_ties_ix:
			continue
		if (
			occ_i >= pass_a_ord_lim
			and not is_arr
			and not (has_arcs and is_arc_pid.has(pid))
			and not (has_t0s and is_tier0_pid.has(pid))
			and not (has_feuds and feud_pids.has(pid))
		):
			continue
		var tbucket_v: Variant = tie_ix.get(pid, null)
		if not (tbucket_v is Dictionary):
			continue
		for raw_tid in tbucket_v as Dictionary:
			var t_v: Variant = ties_tbl.get(raw_tid, null)
			if not (t_v is Dictionary):
				continue
			var t: Dictionary = t_v as Dictionary
			var a_v: Variant = t.get("a", "")
			var other_v: Variant = t.get("b", "") if a_v == pid else a_v
			if not (other_v is String):
				continue
			var other: String = other_v as String
			if other == "" or other == pid or not occ_set.has(other):
				continue
			var tie_hook: String = _hook_from_tie(t)
			if tie_hook == "":
				continue
			_offer_candidate(
				raw_candidates,
				seen_pairs,
				pid,
				other,
				tie_hook,
				is_arc_pid,
				is_tier0_pid,
				people_tbl,
				war_enemies_by_sect,
				feud_pair_set
			)

	# Pass B: War-enemy sect join (bounded per enemy sect pair; arrivals & residents intersected).
	if by_sect.size() >= 2 and has_wars:
		var sect_keys: Array[String] = []
		for sk in by_sect:
			sect_keys.append(str(sk))
		sect_keys.sort()
		for sa in sect_keys:
			var enemies: Dictionary = war_enemies_by_sect[sa] as Dictionary
			var mem_a: Array[String] = by_sect[sa] as Array[String]
			var lim_a: int = mem_a.size()
			for sb in sect_keys:
				if sa >= sb or not enemies.has(sb):
					continue
				var mem_b: Array[String] = by_sect[sb] as Array[String]
				var lim_b: int = mem_b.size()
				for ia in lim_a:
					for ib in lim_b:
						_offer_candidate(
							raw_candidates,
							seen_pairs,
							mem_a[ia],
							mem_b[ib],
							"war_enemy",
							is_arc_pid,
							is_tier0_pid,
							people_tbl,
							war_enemies_by_sect,
							feud_pair_set
						)

	# Pass C: Indexed `(place_id, active_hook)` bucket join (arrivals × arrivals & matching residents).
	if not by_hook.is_empty():
		var hook_keys: Array[String] = []
		for hk in by_hook:
			hook_keys.append(str(hk))
		hook_keys.sort()
		for hk in hook_keys:
			var members: Array[String] = by_hook[hk] as Array[String]
			var lim: int = members.size()
			if lim < 2:
				continue
			for i in lim:
				var j_end: int = mini(lim, i + 1 + DEFAULT_MAX_PAIRS_PER_ACTOR)
				for j in range(i + 1, j_end):
					_offer_candidate(
						raw_candidates,
						seen_pairs,
						members[i],
						members[j],
						hk,
						is_arc_pid,
						is_tier0_pid,
						people_tbl,
						war_enemies_by_sect,
						feud_pair_set
					)

	# Pass D: Arrivals with an active hook intersecting eligible local residents (same sect / realm band)
	# so an arriving traveler at a populated hub can encounter local residents even if residents have no
	# active ambition dict of their own (bounded strictly by shortlist cap).
	if has_arrivals and raw_candidates.size() < max_shortlist:
		var arr_ordered: Array[String] = []
		for pid in occ:
			if arr_set.has(pid) and str(hook_of.get(pid, "")) != "":
				arr_ordered.append(pid)
				if arr_ordered.size() >= max_shortlist:
					break
		var arr_lim: int = arr_ordered.size()
		var occ_lim: int = mini(n_occ, max_shortlist)
		for ia in arr_lim:
			var u: String = arr_ordered[ia]
			var u_hk: String = str(hook_of.get(u, ""))
			var pu: Dictionary = people_tbl[u] as Dictionary
			var u_sect: String = str(pu.get("sect_id", ""))
			var u_realm: int = int(pu.get("realm_index", 0))
			for io in occ_lim:
				var v: String = occ[io]
				if v == u:
					continue
				var pv: Dictionary = people_tbl[v] as Dictionary
				var v_sect: String = str(pv.get("sect_id", ""))
				var v_realm: int = int(pv.get("realm_index", 0))
				var compatible: bool = (
					u_hk == "relic_contest"
					or u_hk == "trade"
					or u_hk == "fate"
					or u_hk == "courtship"
					or (u_hk == "sect_duty" and u_sect != "" and u_sect == v_sect)
					or (u_hk == "rival" and absi(u_realm - v_realm) <= 1)
				)
				if not compatible:
					continue
				_offer_candidate(
					raw_candidates,
					seen_pairs,
					u,
					v,
					u_hk,
					is_arc_pid,
					is_tier0_pid,
					people_tbl,
					war_enemies_by_sect,
					feud_pair_set
				)

	var n_raw: int = raw_candidates.size()
	if n_raw == 0:
		return []

	# Sort ONCE using native C++ Array[String].sort() on tab-delimited priority keys
	# (`\t` ASCII 9 < all printable ID chars, 100% identical to `_cmp_candidate` with zero GDScript comparator calls!).
	var shortlist: Array = []
	var actor_counts: Dictionary = {}
	if n_raw == 1:
		shortlist.append(raw_candidates[0])
		return shortlist

	var sort_keys: Array[String] = []
	sort_keys.resize(n_raw)
	for ci in n_raw:
		var cd: Dictionary = raw_candidates[ci] as Dictionary
		var rank_inv: int = 17 - (int(cd["prio_arc"]) * 6 + int(cd["prio_t0"]) * 2 + int(cd["prio_feud_war"]))
		sort_keys[ci] = "%02d\t%s\t%s\t%d" % [rank_inv, str(cd["a"]), str(cd["b"]), ci]
	sort_keys.sort()

	for sk in sort_keys:
		var last_tab: int = sk.rfind("\t")
		var ci: int = sk.substr(last_tab + 1).to_int()
		var cand: Dictionary = raw_candidates[ci] as Dictionary
		var pa_id: String = str(cand["a"])
		var pb_id: String = str(cand["b"])
		var ca: int = int(actor_counts.get(pa_id, 0))
		var cb: int = int(actor_counts.get(pb_id, 0))
		if ca >= DEFAULT_MAX_PAIRS_PER_ACTOR or cb >= DEFAULT_MAX_PAIRS_PER_ACTOR:
			continue
		actor_counts[pa_id] = ca + 1
		actor_counts[pb_id] = cb + 1
		shortlist.append(cand)
		if shortlist.size() >= max_shortlist:
			break
	return shortlist


static func _offer_candidate(
	raw_candidates: Array,
	seen_pairs: Dictionary,
	u: String,
	v: String,
	hook_kind: String,
	is_arc_pid: Dictionary,
	is_tier0_pid: Dictionary,
	people_tbl: Dictionary,
	war_enemies_by_sect: Dictionary,
	feud_pair_set: Dictionary
) -> void:
	if u == "" or v == "" or u == v:
		return
	var pid_a: String = u if u < v else v
	var pid_b: String = v if u < v else u
	var pkey: String = "%s|%s" % [pid_a, pid_b]
	if seen_pairs.has(pkey):
		# Upgrade hook_kind / feud priority in O(1) without sorting or reindexing.
		var prev_idx: int = int(seen_pairs[pkey])
		var prev: Dictionary = raw_candidates[prev_idx] as Dictionary
		if _hook_severity(hook_kind) > _hook_severity(str(prev["hook_kind"])):
			prev["hook_kind"] = hook_kind
			if hook_kind == "blood_feud" or hook_kind == "war_enemy":
				prev["prio_feud_war"] = 1
		return

	var prio_arc: int = (1 if is_arc_pid.has(pid_a) else 0) + (1 if is_arc_pid.has(pid_b) else 0)
	var prio_t0: int = (1 if is_tier0_pid.has(pid_a) else 0) + (1 if is_tier0_pid.has(pid_b) else 0)
	var has_feud: bool = feud_pair_set.has(pkey)
	var is_feud_or_war: bool = (
		hook_kind == "blood_feud"
		or hook_kind == "war_enemy"
		or has_feud
	)
	if not is_feud_or_war and not war_enemies_by_sect.is_empty():
		var sa_v: Variant = (people_tbl[pid_a] as Dictionary).get("sect_id", "")
		var sb_v: Variant = (people_tbl[pid_b] as Dictionary).get("sect_id", "")
		if sa_v is String and sb_v is String:
			is_feud_or_war = _are_sects_at_war(sa_v as String, sb_v as String, war_enemies_by_sect)
	var prio_fw: int = 1 if is_feud_or_war else 0
	var eff_hook: String = hook_kind
	if eff_hook == "":
		eff_hook = "blood_feud" if has_feud else ("war_enemy" if is_feud_or_war else "fate")

	seen_pairs[pkey] = raw_candidates.size()
	raw_candidates.append({
		"a": pid_a,
		"b": pid_b,
		"hook_kind": eff_hook,
		"prio_arc": prio_arc,
		"prio_t0": prio_t0,
		"prio_feud_war": prio_fw,
	})


## Purely world-derived deterministic candidate comparator (#51 Formula H):
## `active_arc > tier_0_spotlight > blood_feud / war_enemy > canonical (pid_a, pid_b)`.
## NEVER reads `observer_watched`.
static func _cmp_candidate(x: Dictionary, y: Dictionary) -> bool:
	var xa: int = int(x["prio_arc"])
	var ya: int = int(y["prio_arc"])
	if xa != ya:
		return xa > ya
	var xt: int = int(x["prio_t0"])
	var yt: int = int(y["prio_t0"])
	if xt != yt:
		return xt > yt
	var xf: int = int(x["prio_feud_war"])
	var yf: int = int(y["prio_feud_war"])
	if xf != yf:
		return xf > yf
	var x_a: String = str(x["a"])
	var y_a: String = str(y["a"])
	if x_a != y_a:
		return x_a < y_a
	return str(x["b"]) < str(y["b"])


# --- Outcome Resolution Helpers -------------------------------------------------------------------


static func _roll_outcome_fast(
	hook_kind: String,
	has_dao_lu: bool,
	weights_by_hook: Dictionary,
	weights_default: Dictionary,
	rng: RandomNumberGenerator
) -> String:
	var w_src: Dictionary = (
		weights_by_hook[hook_kind] as Dictionary
		if weights_by_hook.has(hook_kind) and weights_by_hook[hook_kind] is Dictionary
		else weights_default
	)
	var w_lethal: float = 0.0 if (hook_kind == "courtship" or has_dao_lu) else maxf(0.0, float(w_src.get("lethal", 0.12)))
	var w_spar: float = maxf(0.0, float(w_src.get("spar", 0.34)))
	var w_bond: float = maxf(0.0, float(w_src.get("bond", 0.28)))
	var w_trade: float = maxf(0.0, float(w_src.get("trade", 0.26)))
	var total: float = w_lethal + w_spar + w_bond + w_trade
	if total <= 0.0:
		return "spar"
	var r: float = rng.randf() * total
	if r < w_lethal:
		return "lethal"
	r -= w_lethal
	if r < w_spar:
		return "spar"
	r -= w_spar
	if r < w_bond:
		return "bond"
	return "trade"


static func _roll_outcome(
	db: WorldDB,
	pa: Dictionary,
	pb: Dictionary,
	hook_kind: String,
	weights_by_hook: Dictionary,
	weights_default: Dictionary,
	rng: RandomNumberGenerator, check_dao_lu: bool = true, tie_queue_box: Array = []
) -> String:
	var w_src: Dictionary = (
		weights_by_hook[hook_kind] as Dictionary
		if weights_by_hook.has(hook_kind) and weights_by_hook[hook_kind] is Dictionary
		else weights_default
	)
	var w_lethal: float = maxf(0.0, float(w_src.get("lethal", 0.12)))
	var w_spar: float = maxf(0.0, float(w_src.get("spar", 0.34)))
	var w_bond: float = maxf(0.0, float(w_src.get("bond", 0.28)))
	var w_trade: float = maxf(0.0, float(w_src.get("trade", 0.26)))

	if hook_kind == "courtship":
		w_lethal = 0.0
	elif check_dao_lu and w_lethal > 0.0:
		var pid_a: String = str(pa.get("id", ""))
		var pid_b: String = str(pb.get("id", ""))
		if Ties.has_pin(db, pid_a, pid_b, "dao_lu") or _AgencyGuards.is_protected_sworn_sibling_pair(db, pa, pb, pid_a, pid_b, tie_queue_box): w_lethal = 0.0
	var total: float = w_lethal + w_spar + w_bond + w_trade
	if total <= 0.0:
		return "spar"
	var r: float = rng.randf() * total
	if r < w_lethal:
		return "lethal"
	r -= w_lethal
	if r < w_spar:
		return "spar"
	r -= w_spar
	if r < w_bond:
		return "bond"
	return "trade"


static func _resolve_o1_duel(
	pa: Dictionary, pb: Dictionary, gd: GameData, ratings: Object, rng: RandomNumberGenerator, duel_ctx: Dictionary = {}
) -> Dictionary:
	if not duel_ctx.is_empty():
		if bool(duel_ctx["ratings_active"]):
			return ratings.call("world_fight", pa, pb, rng) as Dictionary
		if bool(duel_ctx["has_rules"]):
			var tp_a: Variant = pa.get("thien_phu", null)
			var tp_b: Variant = pb.get("thien_phu", null)
			var kv_a: float = float((tp_a as Dictionary).get("khi_van", 50.0)) if tp_a is Dictionary else 50.0
			var kv_b: float = float((tp_b as Dictionary).get("khi_van", 50.0)) if tp_b is Dictionary else 50.0
			var k: float = float(duel_ctx["k"])
			var pa_c: float = maxf(float(pa.get("power", 1.0)), 1.0)
			var pb_c: float = maxf(float(pb.get("power", 1.0)), 1.0)
			var a: float = pa_c * pa_c if k == 2.0 else (pa_c if k == 1.0 else pow(pa_c, k))
			var b: float = pb_c * pb_c if k == 2.0 else (pb_c if k == 1.0 else pow(pb_c, k))
			var chance_r: float = clampf(
				a / (a + b) + (kv_a - kv_b) * float(duel_ctx["kv"]),
				float(duel_ctx["min_c"]),
				float(duel_ctx["max_c"])
			)
			var roll_r: float = rng.randf()
			return {"win": roll_r < chance_r, "chance": chance_r, "roll": roll_r}
		var p_af: float = maxf(1.0, float(pa.get("power", 1.0)))
		var p_bf: float = maxf(1.0, float(pb.get("power", 1.0)))
		var chance_f: float = clampf(p_af / (p_af + p_bf), 0.05, 0.95)
		var roll_f: float = rng.randf()
		return {"win": roll_f < chance_f, "chance": chance_f, "roll": roll_f}
	if ratings != null and ratings.has_method("world_fight"):
		var enabled_ok: bool = true
		if ratings.has_method("enabled"):
			enabled_ok = bool(ratings.call("enabled"))
		if enabled_ok:
			return ratings.call("world_fight", pa, pb, rng) as Dictionary
	if gd != null and gd.registry != null and gd.registry.has_file("combat_rules"):
		var kv_a: float = float((pa.get("thien_phu", {}) as Dictionary).get("khi_van", 50.0)) if pa.get("thien_phu", null) is Dictionary else 50.0
		var kv_b: float = float((pb.get("thien_phu", {}) as Dictionary).get("khi_van", 50.0)) if pb.get("thien_phu", null) is Dictionary else 50.0
		return CombatPower.duel(
			float(pa.get("power", 1.0)),
			float(pb.get("power", 1.0)),
			kv_a,
			kv_b,
			gd,
			rng
		)
	var p_a: float = maxf(1.0, float(pa.get("power", 1.0)))
	var p_b: float = maxf(1.0, float(pb.get("power", 1.0)))
	var chance: float = clampf(p_a / (p_a + p_b), 0.05, 0.95)
	var roll: float = rng.randf()
	return {"win": roll < chance, "chance": chance, "roll": roll}


static func _compute_fatal_chance_fast(
	loser: Dictionary, hook_kind: String, year: int, dctx: Dictionary, talisman_bonus_in: float = 0.0
) -> float:
	var cause: String = "duel"
	if hook_kind == "blood_feud":
		cause = "vendetta_ambush"
	elif hook_kind == "war_enemy":
		cause = "war_front"
	elif hook_kind == "relic_contest":
		cause = "secret_realm_trap"
	var base_map: Dictionary = dctx["base_fatal"] as Dictionary
	var base_p: float = float(base_map.get(cause, _DEFAULT_BASE_FATAL.get(cause, 0.12)))
	var r_arr: Array = dctx["realm_escape"] as Array
	var r_idx: int = clampi(int(loser.get("realm_index", 0)), 0, maxi(0, r_arr.size() - 1))
	var realm_esc: float = float(r_arr[r_idx]) if not r_arr.is_empty() else 0.0
	var trait_adj: float = 0.0
	var nt_v: Variant = loser.get("npc_traits", null)
	if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
		var cautious_b: float = float(dctx["cautious_b"])
		var reckless_p: float = float(dctx["reckless_p"])
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid: String = str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else (raw_t as String if raw_t is String else str(raw_t))
					if _CAUTIOUS_TRAITS.has(tid):
						trait_adj += cautious_b
					elif _RECKLESS_TRAITS.has(tid):
						trait_adj += reckless_p
	if int(loser.get("injured_seasons", 0)) > 0 or bool(loser.get("injured_this_season", false)):
		trait_adj += float(dctx["severe_inj"])
	trait_adj = clampf(trait_adj, -0.30, 0.15)
	var cast_buf: float = 0.0
	var ck_v: Variant = loser.get("cast_key", null)
	if ck_v != null and str(ck_v) != "":
		var buf_max: float = float(dctx["cast_buf_max"])
		cast_buf = clampf(buf_max * (float(dctx["cast_end_yr"]) - float(year)) / float(dctx["cast_span_yr"]), 0.0, buf_max)
	var escape_mit: float = clampf(realm_esc + trait_adj + cast_buf + talisman_bonus_in, float(dctx["esc_floor"]), float(dctx["esc_cap"]))
	return clampf(base_p * (1.0 - escape_mit), float(dctx["fatal_floor"]), float(dctx["fatal_cap"]))


static func _compute_fatal_chance(
	loser: Dictionary, hook_kind: String, year: int, mortality_cfg: Dictionary, talisman_bonus_in: float = 0.0
) -> float:
	var cause: String = "duel"
	if hook_kind == "blood_feud":
		cause = "vendetta_ambush"
	elif hook_kind == "war_enemy":
		cause = "war_front"
	elif hook_kind == "relic_contest":
		cause = "secret_realm_trap"

	var base_map: Dictionary = (
		mortality_cfg.get("base_fatal", _DEFAULT_BASE_FATAL) as Dictionary
		if mortality_cfg.get("base_fatal", null) is Dictionary
		else _DEFAULT_BASE_FATAL
	)
	var base_p: float = float(base_map.get(cause, _DEFAULT_BASE_FATAL.get(cause, 0.12)))

	var r_arr: Array = (
		mortality_cfg.get("realm_escape", _DEFAULT_REALM_ESCAPE) as Array
		if mortality_cfg.get("realm_escape", null) is Array
		else _DEFAULT_REALM_ESCAPE
	)
	var r_idx: int = clampi(int(loser.get("realm_index", 0)), 0, maxi(0, r_arr.size() - 1))
	var realm_esc: float = float(r_arr[r_idx]) if not r_arr.is_empty() else 0.0

	var trait_adj: float = 0.0
	var cautious_b: float = float(mortality_cfg.get("cautious_bonus", 0.15))
	var reckless_p: float = float(mortality_cfg.get("reckless_penalty", -0.15))
	var nt_v: Variant = loser.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid: String = str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
					if _CAUTIOUS_TRAITS.has(tid):
						trait_adj += cautious_b
					elif _RECKLESS_TRAITS.has(tid):
						trait_adj += reckless_p
	if int(loser.get("injured_seasons", 0)) > 0 or bool(loser.get("injured_this_season", false)):
		trait_adj += float(mortality_cfg.get("severe_injury_penalty", -0.15))
	trait_adj = clampf(trait_adj, -0.30, 0.15)

	var is_cast: bool = str(loser.get("cast_key", "")) != ""
	var cast_buf: float = 0.0
	if is_cast:
		var buf_max: float = float(mortality_cfg.get("cast_early_buffer_max", 0.30))
		var end_yr: float = float(mortality_cfg.get("cast_early_buffer_end_year", 1230))
		var span_yr: float = maxf(1.0, float(mortality_cfg.get("cast_early_buffer_span_years", 30)))
		cast_buf = clampf(buf_max * (end_yr - float(year)) / span_yr, 0.0, buf_max)

	var esc_floor: float = float(mortality_cfg.get("escape_floor", -0.30))
	var esc_cap: float = float(mortality_cfg.get("escape_cap", 0.85))
	var fatal_floor: float = float(mortality_cfg.get("fatal_floor", 0.02))
	var fatal_cap: float = float(mortality_cfg.get("fatal_cap", 0.65))
	var escape_mit: float = clampf(realm_esc + trait_adj + cast_buf + talisman_bonus_in, esc_floor, esc_cap)
	return clampf(base_p * (1.0 - escape_mit), fatal_floor, fatal_cap)


static func _apply_major_realm_duel_guard(pa: Dictionary, pb: Dictionary, chance_a: float) -> float:
	var ra: int = int(pa.get("realm_index", 0))
	var rb: int = int(pb.get("realm_index", 0))
	var rdiff: int = absi(ra - rb)
	if rdiff < 2:
		return chance_a
	var underdog: Dictionary = pb if ra > rb else pa
	if bool(underdog.get("is_player", false)) or bool(underdog.get("prior_player", false)):
		return chance_a
	if rdiff >= 3:
		return 1.0 if ra > rb else 0.0
	return maxf(chance_a, 0.96) if ra > rb else minf(chance_a, 0.04)


static func _resolve_duel_encounter(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	obs_watchlist_set: Dictionary,
	_abs_season: int,
	year: int,
	season: int,
	game_seed: int,
	place_id: String,
	pid_a: String,
	pid_b: String,
	hook_kind: String,
	lethal_intent: bool,
	upset_threshold: float,
	mortality_cfg: Dictionary,
	ticker: Object,
	ratings: Object,
	ties_on: bool,
	rng: RandomNumberGenerator,
	pa_in: Variant = null,
	pb_in: Variant = null,
	duel_ctx: Dictionary = {},
	tie_queue_box: Array = [],
	met_set: Dictionary = {},
	event_ids_out: Variant = null,
	place_name_in: String = ""
) -> Dictionary:
	var pa: Dictionary = pa_in as Dictionary if pa_in is Dictionary else (people_tbl.get(pid_a, {}) as Dictionary)
	var pb: Dictionary = pb_in as Dictionary if pb_in is Dictionary else (people_tbl.get(pid_b, {}) as Dictionary)
	var a_won: bool
	var chance_a: float
	var roll_v: float
	if not duel_ctx.is_empty() and bool(duel_ctx["ratings_fast"]):
		var r_svc: RatingService = duel_ctx["ratings_svc"] as RatingService
		var raw_c: float = r_svc.world_fight_chance_fast(
			pa,
			pb,
			duel_ctx["ratings_tbl"] as Dictionary,
			float(duel_ctx["r_floor_v"]),
			float(duel_ctx["r_he"]),
			float(duel_ctx["kv"]),
			float(duel_ctx["min_c"]),
			float(duel_ctx["max_c"])
		)
		raw_c = _apply_major_realm_duel_guard(pa, pb, raw_c)
		roll_v = rng.randf()
		a_won = roll_v < raw_c
		chance_a = clampf(raw_c, 0.0, 1.0)
	else:
		var duel_res: Dictionary = _resolve_o1_duel(pa, pb, gd, ratings, rng, duel_ctx)
		var guarded_c: float = _apply_major_realm_duel_guard(pa, pb, clampf(float(duel_res.get("chance", 0.5)), 0.0, 1.0))
		roll_v = float(duel_res.get("roll", 0.0))
		a_won = roll_v < guarded_c
		chance_a = clampf(guarded_c, 0.0, 1.0)

	var winner: Dictionary = pa if a_won else pb
	var loser: Dictionary = pb if a_won else pa
	var winner_id: String = pid_a if a_won else pid_b
	var loser_id: String = pid_b if a_won else pid_a
	var winner_pre_chance: float = chance_a if a_won else (1.0 - chance_a)

	var is_lethal: bool = false; var talisman_saved: bool = false
	if lethal_intent and _AgencyGuards.is_protected_bond_pair_for_kill(db, pa, pb, pid_a, pid_b, tie_queue_box): lethal_intent = false
	if lethal_intent and not bool(loser.get("is_player", false)):
		var p_fatal_base: float = (
			_compute_fatal_chance_fast(loser, hook_kind, year, duel_ctx, 0.0)
			if not duel_ctx.is_empty()
			else _compute_fatal_chance(loser, hook_kind, year, mortality_cfg, 0.0)
		)
		var tal_bonus: float = float(duel_ctx["tal_bonus"]) if not duel_ctx.is_empty() else float(mortality_cfg.get("talisman_bonus", 0.25))
		var fatal_roll: float = rng.randf()
		if fatal_roll < p_fatal_base or tal_bonus < 0.0:
			var tal_item: Dictionary = _find_escape_or_shield_talisman(db, loser_id)
			if not tal_item.is_empty():
				var p_fatal_tal: float = (
					_compute_fatal_chance_fast(loser, hook_kind, year, duel_ctx, tal_bonus)
					if not duel_ctx.is_empty()
					else _compute_fatal_chance(loser, hook_kind, year, mortality_cfg, tal_bonus)
				)
				is_lethal = fatal_roll < p_fatal_tal
				if not is_lethal and fatal_roll < p_fatal_base:
					talisman_saved = true
					_consume_one_talisman(db, tal_item)
			else:
				is_lethal = fatal_roll < p_fatal_base

	var is_upset: bool = winner_pre_chance < upset_threshold
	var promoted_pid: String = ""
	if is_upset:
		promoted_pid = winner_id
		var is_milestone_upset: bool = (
			is_lethal
			or hook_kind == "relic_contest"
			or int(winner.get("realm_index", 0)) < int(loser.get("realm_index", 0))
		)
		if is_milestone_upset and not bool(winner.get("has_ledger_or_biography_milestone", false)):
			db.set_person_flag_raw(winner_id, "has_ledger_or_biography_milestone", true)

	var name_a: String = str(pa.get("name", pid_a))
	var name_b: String = str(pb.get("name", pid_b))
	var winner_name: String = name_a if a_won else name_b
	var loser_name: String = name_b if a_won else name_a
	var place_name: String
	if place_name_in != "":
		place_name = place_name_in
	else:
		var place_rec_v: Variant = places_tbl.get(place_id, null)
		place_name = str((place_rec_v as Dictionary).get("name", place_id)) if place_rec_v is Dictionary else place_id

	var has_obs: bool = bool(duel_ctx["has_obs_watch"]) if not duel_ctx.is_empty() else not obs_watchlist_set.is_empty()
	var pa_watched: bool = bool(pa.get("observer_watched", false)) or (has_obs and obs_watchlist_set.has(pid_a))
	var pb_watched: bool = bool(pb.get("observer_watched", false)) or (has_obs and obs_watchlist_set.has(pid_b))
	var tier_a: int = _agent_tier_fast(pa)
	var tier_b: int = _agent_tier_fast(pb)
	var is_chronicle_duel: bool = (
		is_lethal
		or is_upset
		or hook_kind == "blood_feud"
		or tier_a == 0
		or tier_b == 0
		or _has_active_arc_fast(pa)
		or _has_active_arc_fast(pb)
	)
	var ev_type_duel: String = "coloc_duel" if is_chronicle_duel else "npc_agency"
	var duel_ev_data: Dictionary = {
		"a": pid_a,
		"b": pid_b,
		"winner": winner_id,
		"loser": loser_id,
		"place": place_id,
		"hook_kind": hook_kind,
		"lethal": is_lethal,
		"chance": chance_a,
		"roll": roll_v,
		"upset": is_upset,
		"text_key": "history.coloc_duel_kill" if is_lethal else "history.coloc_duel",
		"text_params": {
			"a": pid_a,
			"a_name": name_a,
			"b": pid_b,
			"b_name": name_b,
			"winner": winner_name,
			"winner_name": winner_name,
			"loser": loser_name,
			"loser_name": loser_name,
			"place": place_name,
			"place_name": place_name,
		},
	}
	if not is_chronicle_duel:
		duel_ev_data["kind"] = "coloc_duel"
	if talisman_saved:
		duel_ev_data["talisman_saved"] = true

	var duel_eid: String = db.log_event_owned(
		year,
		season,
		ev_type_duel,
		"%s and %s clashed at %s; %s prevailed." % [name_a, name_b, place_name, winner_name],
		[pid_a, pid_b],
		[place_id],
		[],
		duel_ev_data
	)
	var eids: Array = event_ids_out as Array if event_ids_out is Array else []
	eids.append(duel_eid)

	# Strictly post-commit (and strictly pre-settlement, before npc_death strips gear!)
	# check `observer_watched` to capture a pre-settlement `"reenactment"` spectator replay.
	# Never compiles fighters (`FighterCompiler`) unless `pa_watched or pb_watched`.
	if pa_watched or pb_watched:
		var pa_flushed: Dictionary = db.peek_record("people", pid_a)
		var pb_flushed: Dictionary = db.peek_record("people", pid_b)
		_capture_replay_pre_settlement(
			gd, db, ticker, pa_flushed, pb_flushed, place_id, year, season, winner_id, is_lethal, chance_a, roll_v, str(game_seed), duel_eid
		)

	if is_lethal:
		_TravelResolver.clear_travel(db, loser_id)
		var coloc_cause_key: String = _hook_to_cause_key(hook_kind)
		var loser_mut: Dictionary = db.get_record("people", loser_id)
		if ticker != null and ticker.has_method("npc_death"):
			var death_eids: Array = ticker.call(
				"npc_death",
				loser_mut,
				year,
				season,
				"Tử trận",
				"duel",
				winner_id,
				"tick_duel_kill",
				{"a": winner_id, "b": loser_id, "place": place_id, "cause_key": coloc_cause_key, "cause_kind": coloc_cause_key}
			)
			for deid in death_eids:
				var deid_s: String = str(deid)
				eids.append(deid_s)
				var dev: Dictionary = db.get_record("events", deid_s)
				if not dev.is_empty():
					var ddata: Dictionary = dev.get("data", {}) as Dictionary if dev.get("data") is Dictionary else {}
					ddata["cause_key"] = coloc_cause_key
					ddata["cause_kind"] = coloc_cause_key
					ddata["hook_kind"] = hook_kind
					if ddata.get("prose") is Dictionary and (ddata["prose"] as Dictionary).get("slots") is Dictionary:
						var dslots: Dictionary = (ddata["prose"] as Dictionary)["slots"] as Dictionary
						dslots["cause_key"] = coloc_cause_key
						dslots["cause_kind"] = coloc_cause_key
					dev["data"] = ddata
		else:
			db.sync_purse(loser_id)
			loser_mut["alive"] = false
			db.mark_dead(loser_id)
			loser_mut["death_cause"] = "Tử trận"
			loser_mut["death_year"] = year
			loser_mut["death_season"] = season
			db.put("people", loser_mut)
			Families.apply_widow_transition(gd, db, loser_mut)
			var deid_fb: String = db.log_event_owned(
				year,
				season,
				"npc_agency_death",
				"%s was slain by %s at %s." % [str(loser_mut.get("name", loser_id)), winner_name, place_name],
				[winner_id, loser_id],
				[place_id],
				[],
				{
					"a": winner_id,
					"b": loser_id,
					"killer": winner_id,
					"place": place_id,
					"cause": "duel",
					"cause_key": coloc_cause_key,
					"cause_kind": coloc_cause_key,
					"cause_ref": duel_eid,
				}
			)
			eids.append(deid_fb)
			if ties_on:
				TieTick.enqueue(
					db,
					{
						"kind": "death",
						"dead": loser_id,
						"killer": winner_id,
						"known": true,
						"cause": "duel",
						"place": place_id,
						"event": deid_fb,
					}
				)
	elif ties_on:
		var notable_a_d: bool = (
			_is_notable_fast(pa, pid_a, met_set)
			if pa_in is Dictionary
			else Ties.notable(gd, db, pid_a)
		)
		var notable_b_d: bool = (
			_is_notable_fast(pb, pid_b, met_set)
			if pb_in is Dictionary
			else Ties.notable(gd, db, pid_b)
		)
		var can_tie_duel: bool = (
			is_chronicle_duel
			or hook_kind == "war_enemy"
			or tier_a < 2
			or tier_b < 2
			or (notable_a_d and notable_b_d)
		)
		if can_tie_duel:
			var se_delta: int
			var cf_delta: int
			if not duel_ctx.is_empty():
				se_delta = int(duel_ctx["slight_enmity"])
				cf_delta = int(duel_ctx["close_fight_rival"])
			else:
				var t_cfg: Dictionary = Ties.cfg(gd)
				var deltas: Dictionary = t_cfg.get("delta", {}) as Dictionary if t_cfg.get("delta", null) is Dictionary else {}
				se_delta = int(deltas.get("slight_enmity", 15))
				cf_delta = int(deltas.get("close_fight_rival", 15))
			var cause_duel: Dictionary = {"kind": "coloc_duel", "event": duel_eid} if is_chronicle_duel else {"kind": "coloc_duel"}
			var chg_d: Dictionary
			if hook_kind == "blood_feud" or hook_kind == "war_enemy":
				chg_d = {
					"kind": "soft",
					"holder": loser_id,
					"other": winner_id,
					"sk": "enmity",
					"delta": se_delta,
					"cause": cause_duel,
				}
			else:
				chg_d = {
					"kind": "soft",
					"holder": pid_a,
					"other": pid_b,
					"sk": "rival",
					"delta": cf_delta,
					"cause": cause_duel,
				}
			if not tie_queue_box.is_empty():
				_enqueue_tie_fast(db, tie_queue_box, chg_d)
			else:
				TieTick.enqueue(db, chg_d)

	return {
		"died": is_lethal,
		"event_ids": eids,
		"promoted_pid": promoted_pid,
	}


static func _can_pair_marry_fast(
	db: WorldDB,
	sects_tbl: Dictionary,
	pa: Dictionary,
	pb: Dictionary,
	pid_a: String,
	pid_b: String,
	sl_a: int,
	sl_b: int
) -> bool:
	if pid_a == "" or pid_b == "" or pid_a == pid_b or pa.is_empty() or pb.is_empty():
		return false
	if not bool(pa.get("alive", false)) or not bool(pb.get("alive", false)):
		return false
	if sl_a >= 0:
		db.sync_age_slot(sl_a)
	if sl_b >= 0:
		db.sync_age_slot(sl_b)
	if (
		float(pa.get("age", InteractionRules.ROMANCE_MIN_AGE)) < InteractionRules.ROMANCE_MIN_AGE
		or float(pb.get("age", InteractionRules.ROMANCE_MIN_AGE)) < InteractionRules.ROMANCE_MIN_AGE
	):
		return false
	# Fast O(1) marital status & sect marriage_policy checks before tie/kin scans.
	for i in 2:
		var rec: Dictionary = pa if i == 0 else pb
		var ms_v: Variant = rec.get("marital_status", null)
		if ms_v != null:
			var ms: String = (ms_v as String).strip_edges().to_lower() if ms_v is String else str(ms_v).strip_edges().to_lower()
			if ms == "married" or ms in InteractionRules.DUAL_CULT_MARITAL_BLOCKS:
				return false
		var sp_id_v: String = str(rec.get("spouse_id", "")).strip_edges()
		if sp_id_v != "" and bool(db.peek_record("people", sp_id_v).get("alive", false)):
			return false
		var sid_v: Variant = rec.get("sect_id", null)
		if sid_v != null:
			var sid: String = sid_v as String if sid_v is String else str(sid_v).strip_edges()
			if sid != "":
				var srec_v: Variant = sects_tbl.get(sid, null)
				if srec_v is Dictionary:
					var pol_v: Variant = (srec_v as Dictionary).get("marriage_policy", null)
					if pol_v != null:
						var policy: String = (pol_v as String).strip_edges().to_lower() if pol_v is String else str(pol_v).strip_edges().to_lower()
						if policy == "celibate_strict":
							return false
						if policy == "celibate_elders":
							var rk_a: String = str(rec.get("authored_rank", "")).strip_edges().to_lower()
							var rk_s: String = str(rec.get("sect_rank", "")).strip_edges().to_lower()
							if rk_a in InteractionRules.CELIBATE_ELDER_RANKS or rk_s in InteractionRules.CELIBATE_ELDER_RANKS:
								return false
	if str(pa.get("parent_id", "")) == pid_b or str(pb.get("parent_id", "")) == pid_a:
		return false
	if str(pa.get("master_id", "")) == pid_b or str(pb.get("master_id", "")) == pid_a:
		return false
	if db.has_living_child_fast(pid_a, pid_b) or db.has_living_child_fast(pid_b, pid_a):
		return false
	var t_m: Dictionary = db.tie_between(pid_a, pid_b)
	var pin_m_v: Variant = t_m.get("pin", null) if not t_m.is_empty() else null
	if pin_m_v is Dictionary:
		var pin_m: Dictionary = pin_m_v as Dictionary
		if pin_m.has("kin") or pin_m.has("su_do") or pin_m.has("ket_nghia") or pin_m.has("dao_lu"):
			return false
	if str(pa.get("spouse_id", "")).strip_edges() == pid_b or str(pb.get("spouse_id", "")).strip_edges() == pid_a:
		return false
	if _NpcMemories.has_marriage_history_with(pa, pid_b, str(pb.get("cast_key", "")).strip_edges()) or _NpcMemories.has_marriage_history_with(pb, pid_a, str(pa.get("cast_key", "")).strip_edges()):
		return false
	if db.has_hook_ties(pid_a):
		if Ties.master_of(db, pid_a) == pid_b or Ties.dao_lu_of(db, pid_a) != "":
			return false
	if db.has_hook_ties(pid_b):
		if Ties.master_of(db, pid_b) == pid_a or Ties.dao_lu_of(db, pid_b) != "":
			return false
	return true


static func _hook_to_cause_key(hook_kind: String) -> String:
	match hook_kind.strip_edges().to_lower():
		"blood_feud":
			return "blood_feud"
		"war_enemy":
			return "war_enemy"
		"relic_contest":
			return "relic_claim"
		"sect_duty":
			return "sect_standing"
		"trade":
			return "trade_dispute"
		_:
			return "rivalry"


static func _resolve_bond_encounter(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	feud_pair_set: Dictionary,
	abs_season: int,
	year: int,
	season: int,
	place_id: String,
	pid_a: String,
	pid_b: String,
	hook_kind: String,
	player_id: String,
	ties_on: bool,
	rng: RandomNumberGenerator,
	pa_in: Variant = null,
	pb_in: Variant = null,
	met_set: Dictionary = {},
	tie_queue_box: Array = [],
	pair_flags: int = -1,
	sects_tbl_in: Variant = null,
	sl_a: int = -1,
	sl_b: int = -1,
	event_ids_out: Variant = null,
	place_name_in: String = "",
	tie_pair_in: Variant = null,
	pair_hist_cache: Dictionary = {}
) -> Dictionary:
	var pa: Dictionary = pa_in as Dictionary if pa_in is Dictionary else (people_tbl.get(pid_a, {}) as Dictionary)
	var pb: Dictionary = pb_in as Dictionary if pb_in is Dictionary else (people_tbl.get(pid_b, {}) as Dictionary)
	var name_a: String = str(pa.get("name", pid_a))
	var name_b: String = str(pb.get("name", pid_b))
	var place_name: String
	if place_name_in != "":
		place_name = place_name_in
	else:
		var place_rec_v: Variant = places_tbl.get(place_id, null)
		place_name = str((place_rec_v as Dictionary).get("name", place_id)) if place_rec_v is Dictionary else place_id
	var eids: Array = event_ids_out as Array if event_ids_out is Array else []
	var formed: bool = false

	if ties_on:
		var notable_a_b: bool = (
			_is_notable_fast(pa, pid_a, met_set)
			if pa_in is Dictionary
			else Ties.notable(gd, db, pid_a)
		)
		var notable_b_b: bool = (
			_is_notable_fast(pb, pid_b, met_set)
			if pb_in is Dictionary
			else Ties.notable(gd, db, pid_b)
		)
		var either_notable: bool = notable_a_b or notable_b_b
		var t_bond: Dictionary = {}
		var has_tie_rec: bool = pair_flags > 0 or (pair_flags >= 0 and tie_pair_in is Dictionary and (tie_pair_in as Dictionary).has(WorldDB.tie_key(pid_a, pid_b)))
		var has_dl: bool = (pair_flags & 1) != 0 if pair_flags >= 0 else false
		var has_kn: bool = (pair_flags & 2) != 0 if pair_flags >= 0 else false
		var has_sd: bool = (pair_flags & 8) != 0 if pair_flags >= 0 else false
		if pair_flags < 0:
			t_bond = db.tie_between(pid_a, pid_b)
			has_tie_rec = not t_bond.is_empty()
			if has_tie_rec and t_bond.get("pin", null) is Dictionary:
				var pin_b: Dictionary = t_bond["pin"] as Dictionary
				has_dl = pin_b.has("dao_lu"); has_kn = pin_b.has("ket_nghia"); has_sd = pin_b.has("su_do")
		has_dl = has_dl or str(pa.get("spouse_id", "")) == pid_b or str(pb.get("spouse_id", "")) == pid_a
		has_sd = has_sd or str(pa.get("master_id", "")) == pid_b or str(pb.get("master_id", "")) == pid_a
		var pending_either_dl: bool = false
		var q_check_arr: Array = (
			tie_queue_box[0] as Array
			if (not tie_queue_box.is_empty() and tie_queue_box[0] is Array)
			else TieTick.queued(db)
		)
		for q_v in q_check_arr:
			if not (q_v is Dictionary):
				continue
			var qd: Dictionary = q_v as Dictionary
			if str(qd.get("kind", "")) != "pinned":
				continue
			var qa_v: Variant = qd.get("a", "")
			var qb_v: Variant = qd.get("b", "")
			var qa: String = qa_v if qa_v is String else str(qa_v)
			var qb: String = qb_v if qb_v is String else str(qb_v)
			if qa != pid_a and qb != pid_a and qa != pid_b and qb != pid_b:
				continue
			var qpk: String = str(qd.get("pk", ""))
			var same_pair: bool = (qa == pid_a and qb == pid_b) or (qa == pid_b and qb == pid_a)
			if qpk == "dao_lu":
				if same_pair:
					has_dl = true
				if (pid_a != "" and (qa == pid_a or qb == pid_a)) or (pid_b != "" and (qa == pid_b or qb == pid_b)):
					pending_either_dl = true
			elif same_pair and qpk == "ket_nghia":
				has_kn = true
			elif same_pair and qpk == "su_do":
				has_sd = true
		if hook_kind == "courtship" and either_notable and not has_kn and not has_dl and not has_sd and not pending_either_dl and not Ties.is_past_or_current_spouse(db, pid_a, pid_b) and not _AgencyGuards.is_past_or_current_su_do(db, pa, pb, pid_a, pid_b, tie_queue_box) and not _AgencyGuards.is_past_or_current_ket_nghia(db, pa, pb, pid_a, pid_b, tie_queue_box):
			var can_marry: bool = (
				_can_pair_marry_fast(db, sects_tbl_in as Dictionary, pa, pb, pid_a, pid_b, sl_a, sl_b)
				if sects_tbl_in is Dictionary
				else bool(CastLifeEngine.can_pair_marry(db, pid_a, pid_b, false).get("ok", false))
			)
			if can_marry:
				var a_courted: bool = (
					(player_id != "" or str(pa.get("cast_key", "")) != "")
					and CastLifeEngine.is_player_courting(db, gd, pid_a, player_id, [], abs_season)
				)
				var b_courted: bool = (
					not a_courted
					and (player_id != "" or str(pb.get("cast_key", "")) != "")
					and CastLifeEngine.is_player_courting(db, gd, pid_b, player_id, [], abs_season)
				)
				if not a_courted and not b_courted and rng.randf() < _coloc_courtship_prob_cur:
					# Commit dao_lu atomically via Ties.pin_dao_lu BEFORE logging `tie_formed` or
					# recording `dao_lu_bond` memory/ledger so no unconfirmed phantom marriage ever exists!
					var dl_res: Dictionary = Ties.pin_dao_lu(gd, db, pid_a, pid_b, abs_season, false)
					if bool(dl_res.get("ok", false)) and not bool(dl_res.get("already_spouses", false)):
						var eid: String = db.log_event_owned(
							year,
							season,
							"tie_formed",
							"%s and %s pledged as Dao Companions at %s." % [name_a, name_b, place_name],
							[pid_a, pid_b],
							[place_id],
							[],
							{
								"a": pid_a,
								"b": pid_b,
								"place": place_id,
								"tie_kind": "dao_lu",
								"hook_kind": hook_kind,
								"text_key": "history.tie_formed",
								"text_params": {
									"a": pid_a,
									"a_name": name_a,
									"b": pid_b,
									"b_name": name_b,
									"tie_kind": "dao_lu",
									"place": place_id,
									"place_name": place_name,
								},
							}
						)
						eids.append(eid)
						formed = true
						return {"tie_formed": formed, "event_ids": eids}

		var has_fd: bool
		if pair_flags >= 0:
			has_fd = (pair_flags & 4) != 0
		else:
			has_fd = feud_pair_set.has(WorldDB.tie_key(pid_a, pid_b))
		var ag_a_v: Variant = pa.get("agent", null)
		var ag_b_v: Variant = pb.get("agent", null)
		var arc_a_s: String = str((ag_a_v as Dictionary).get("arc_id", "")) if ag_a_v is Dictionary else ""
		var arc_b_s: String = str((ag_b_v as Dictionary).get("arc_id", "")) if ag_b_v is Dictionary else ""
		var shared_active_arc: bool = (arc_a_s != "" and arc_a_s == arc_b_s)
		if either_notable and not has_dl and not has_kn and not has_fd and not has_sd and not shared_active_arc and not Ties.is_past_or_current_spouse(db, pid_a, pid_b) and not _AgencyGuards.is_past_or_current_su_do(db, pa, pb, pid_a, pid_b, tie_queue_box) and not _AgencyGuards.is_past_or_current_ket_nghia(db, pa, pb, pid_a, pid_b, tie_queue_box) and rng.randf() < 0.15:
			var chg_kn := {"kind": "pinned", "a": pid_a, "b": pid_b, "pk": "ket_nghia", "authored": false}
			if not tie_queue_box.is_empty():
				_enqueue_tie_fast(db, tie_queue_box, chg_kn)
			else:
				TieTick.enqueue(db, chg_kn)
			var eid_kn: String = db.log_event_owned(
				year,
				season,
				"tie_formed",
				"%s and %s swore a bond of fellowship at %s." % [name_a, name_b, place_name],
				[pid_a, pid_b],
				[place_id],
				[],
				{
					"a": pid_a,
					"b": pid_b,
					"place": place_id,
					"tie_kind": "ket_nghia",
					"hook_kind": hook_kind,
					"text_key": "history.coloc_bond_sworn",
					"text_params": {
						"a": name_a,
						"a_name": name_a,
						"b": name_b,
						"b_name": name_b,
						"tie_kind": "ket_nghia",
						"place": place_name,
						"place_name": place_name,
					},
				}
			)
			eids.append(eid_kn)
			formed = true
			return {"tie_formed": formed, "event_ids": eids}

		# Routine soft friendship tie gated strictly to Tier-0/1 or notable-vs-notable pairs (`CL-P1-3`),
		# omitting `cause.event` so S11 does not pin routine `npc_agency` events past 10 years.
		var is_renewed_fr: bool = has_dl or has_kn or has_sd or has_fd or has_tie_rec or _pair_has_hist_cached(pa, pb, pid_a, pid_b, pair_hist_cache)
		var fr_data: Dictionary = {
			"a": pid_a,
			"b": pid_b,
			"place": place_id,
			"kind": "coloc_bond",
			"hook_kind": hook_kind,
			"text_key": "history.coloc_bond",
			"text_params": {
				"a": name_a,
				"b": name_b,
				"place": place_name,
			},
		}
		if is_renewed_fr:
			fr_data["renewed_bond"] = true
		var eid_fr: String = db.log_event_owned(
			year,
			season,
			"npc_agency",
			"%s and %s exchanged Dao insights at %s." % [name_a, name_b, place_name],
			[pid_a, pid_b],
			[place_id],
			[],
			fr_data
		)
		var can_soft_bond: bool = (
			_agent_tier_fast(pa) < 2
			or _agent_tier_fast(pb) < 2
			or (notable_a_b and notable_b_b)
		)
		if can_soft_bond:
			var chg_fr := {
				"kind": "soft",
				"holder": pid_a,
				"other": pid_b,
				"sk": "friend",
				"delta": 12,
				"cause": {"kind": "coloc_bond"},
			}
			if not tie_queue_box.is_empty():
				_enqueue_tie_fast(db, tie_queue_box, chg_fr)
			else:
				TieTick.enqueue(db, chg_fr)
			formed = true
		eids.append(eid_fr)
		return {"tie_formed": formed, "event_ids": eids}

	var is_renewed_rt: bool = pair_flags > 0 or (
		(tie_pair_in as Dictionary).has(WorldDB.tie_key(pid_a, pid_b))
		if tie_pair_in is Dictionary
		else not db.tie_between(pid_a, pid_b).is_empty()
	) or _pair_has_hist_cached(pa, pb, pid_a, pid_b, pair_hist_cache)
	var rt_data: Dictionary = {
		"a": pid_a,
		"b": pid_b,
		"place": place_id,
		"kind": "coloc_bond",
		"hook_kind": hook_kind,
		"text_key": "history.coloc_bond",
		"text_params": {
			"a": name_a,
			"b": name_b,
			"place": place_name,
		},
	}
	if is_renewed_rt:
		rt_data["renewed_bond"] = true
	var eid_routine: String = db.log_event_owned(
		year,
		season,
		"npc_agency",
		"%s and %s met amicably at %s." % [name_a, name_b, place_name],
		[pid_a, pid_b],
		[place_id],
		[],
		rt_data
	)
	eids.append(eid_routine)
	return {"tie_formed": false, "event_ids": eids}


static func _resolve_trade_encounter(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	year: int,
	season: int,
	place_id: String,
	pid_a: String,
	pid_b: String,
	hook_kind: String,
	ties_on: bool,
	rng: RandomNumberGenerator,
	pa_in: Variant = null,
	pb_in: Variant = null,
	tie_queue_box: Array = [],
	met_set: Dictionary = {},
	event_ids_out: Variant = null,
	place_name_in: String = ""
) -> Dictionary:
	var pa: Dictionary = pa_in as Dictionary if pa_in is Dictionary else (people_tbl.get(pid_a, {}) as Dictionary)
	var pb: Dictionary = pb_in as Dictionary if pb_in is Dictionary else (people_tbl.get(pid_b, {}) as Dictionary)
	var name_a: String = str(pa.get("name", pid_a))
	var name_b: String = str(pb.get("name", pid_b))
	var place_name: String
	if place_name_in != "":
		place_name = place_name_in
	else:
		var place_rec_v: Variant = places_tbl.get(place_id, null)
		place_name = str((place_rec_v as Dictionary).get("name", place_id)) if place_rec_v is Dictionary else place_id
	var rivalry_spark: bool = rng.randf() < 0.12

	# Strictly zero off-ledger spirit stone minting (MoneyLedger conservation).
	# Emits prunable routine `npc_agency` event (no `data.tier` / `data.id`).
	var eid: String = db.log_event_owned(
		year,
		season,
		"npc_agency",
		(
			"%s and %s disputed over a bargain at %s." % [name_a, name_b, place_name]
			if rivalry_spark
			else "%s and %s traded wares at %s." % [name_a, name_b, place_name]
		),
		[pid_a, pid_b],
		[place_id],
		[],
		{
			"a": pid_a,
			"b": pid_b,
			"place": place_id,
			"kind": "coloc_rivalry_spark" if rivalry_spark else "coloc_trade",
			"hook_kind": hook_kind,
			"text_key": "history.coloc_rivalry_spark" if rivalry_spark else "history.coloc_trade",
			"text_params": {
				"a": name_a,
				"b": name_b,
				"place": place_name,
			},
		}
	)
	var formed: bool = false
	if ties_on:
		var notable_a_t: bool = (
			_is_notable_fast(pa, pid_a, met_set)
			if pa_in is Dictionary
			else Ties.notable(gd, db, pid_a)
		)
		var notable_b_t: bool = (
			_is_notable_fast(pb, pid_b, met_set)
			if pb_in is Dictionary
			else Ties.notable(gd, db, pid_b)
		)
		var can_soft_trade: bool = (
			_agent_tier_fast(pa) < 2
			or _agent_tier_fast(pb) < 2
			or (notable_a_t and notable_b_t)
		)
		if can_soft_trade:
			var chg_tr := {
				"kind": "soft",
				"holder": pid_a,
				"other": pid_b,
				"sk": "rival" if rivalry_spark else "friend",
				"delta": 10 if rivalry_spark else 8,
				"cause": {"kind": "coloc_trade"},
			}
			if not tie_queue_box.is_empty():
				_enqueue_tie_fast(db, tie_queue_box, chg_tr)
			else:
				TieTick.enqueue(db, chg_tr)
			formed = true
	if event_ids_out is Array:
		(event_ids_out as Array).append(eid)
		return {"tie_formed": formed}
	return {"tie_formed": formed, "event_ids": [eid]}


# --- Pre-Settlement Replay & Read-Only Observer Check (Zero Cyclic Preload) -----------------------


static func _collect_obs_watchlist_set(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	if db == null:
		return out
	var obs_raw: Variant = db.table_view("world").get("w_observer_state", null)
	if not (obs_raw is Dictionary):
		return out
	var obs_d: Dictionary = obs_raw as Dictionary
	for list_key in ["watchlist_npcs", "memorials"]:
		var wl: Variant = obs_d.get(list_key, null)
		if wl is Array:
			for raw_entry in wl as Array:
				var eid: String = (
					str((raw_entry as Dictionary).get("pid", (raw_entry as Dictionary).get("person_id", (raw_entry as Dictionary).get("id", "")))).strip_edges()
					if raw_entry is Dictionary
					else str(raw_entry).strip_edges()
				)
				if eid != "":
					out[eid] = true
		elif wl is Dictionary:
			for wk in (wl as Dictionary):
				var wks: String = str(wk).strip_edges()
				if wks != "":
					out[wks] = true
	return out


static func _build_coloc_tie_indices(db: WorldDB) -> Dictionary:
	var feud_pids: Dictionary = {}
	var feud_pair_set: Dictionary = {}
	if db == null:
		return {
			"feud_pids": feud_pids,
			"feud_pair_set": feud_pair_set,
		}
	var ties_tbl: Dictionary = db.table_view(Ties.TABLE)
	for raw_t in ties_tbl.values():
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var feud_v: Variant = t.get("feud", null)
		if not (feud_v is Dictionary) or (feud_v as Dictionary).is_empty():
			continue
		var a_v: Variant = t.get("a", "")
		var b_v: Variant = t.get("b", "")
		var a_id: String = a_v as String if a_v is String else str(a_v).strip_edges()
		var b_id: String = b_v as String if b_v is String else str(b_v).strip_edges()
		if a_id == "" or b_id == "" or a_id == b_id:
			continue
		feud_pids[a_id] = true
		feud_pids[b_id] = true
		feud_pair_set[WorldDB.tie_key(a_id, b_id)] = true
	return {
		"feud_pids": feud_pids,
		"feud_pair_set": feud_pair_set,
	}


static func _is_observer_watched_raw(db: WorldDB, pid: String) -> bool:
	if db == null or pid == "":
		return false
	var p_raw: Variant = db.table_view("people").get(pid, null)
	if p_raw is Dictionary and bool((p_raw as Dictionary).get("observer_watched", false)):
		return true
	var obs_raw: Variant = db.table_view("world").get("w_observer_state", null)
	if obs_raw is Dictionary:
		var obs_d: Dictionary = obs_raw as Dictionary
		for list_key in ["watchlist_npcs", "memorials"]:
			var wl: Variant = obs_d.get(list_key, null)
			if wl is Array:
				for raw_entry in wl as Array:
					var eid: String = (
						str((raw_entry as Dictionary).get("pid", (raw_entry as Dictionary).get("person_id", (raw_entry as Dictionary).get("id", "")))).strip_edges()
						if raw_entry is Dictionary
						else str(raw_entry).strip_edges()
					)
					if eid == pid:
						return true
			elif wl is Dictionary and (wl as Dictionary).has(pid):
				return true
	return false


static func _capture_replay_pre_settlement(
	gd: GameData,
	db: WorldDB,
	ticker: Object,
	pa: Dictionary,
	pb: Dictionary,
	place_id: String,
	year: int,
	season: int,
	winner_id: String,
	is_lethal: bool,
	chance_a: float,
	roll_v: float,
	seed_str: String,
	cause_ref: String
) -> void:
	var builds_ref: Variant = ticker.get("_builds") if ticker != null else null
	var wt_script: Variant = ticker.get_script() if ticker != null else null
	if wt_script == null or not wt_script.has_method("capture_spectator_replay"):
		wt_script = load("res://src/gameplay/world/world_ticker.gd")
	if wt_script != null:
		wt_script.call(
			"capture_spectator_replay",
			gd,
			db,
			builds_ref,
			pa,
			pb,
			place_id,
			year,
			season,
			winner_id,
			is_lethal,
			chance_a,
			roll_v,
			"coloc",
			"reenactment",
			seed_str,
			cause_ref
		)


# --- Indexing & Classification Helpers ------------------------------------------------------------


static func _resolve_cfg(gd: GameData, cfg: Dictionary) -> Dictionary:
	if not cfg.is_empty():
		return cfg
	if gd != null and gd.registry != null and gd.registry.has_file("npc_agency"):
		return gd.file("npc_agency")
	return {}


static func _seasons_per_year(gd: GameData) -> int:
	if gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"):
		return maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	return 4


static func _is_eligible_person(p: Dictionary) -> bool:
	return (
		bool(p.get("alive", false))
		and not bool(p.get("is_beast", false))
		and not bool(p.get("is_player", false))
	)


static func _collect_claimed_pids(db: WorldDB, abs_season: int) -> Dictionary:
	var out: Dictionary = {}
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return out
	var claims_v: Variant = (arcs_v as Dictionary).get("actor_claims", null)
	if not (claims_v is Dictionary):
		return out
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
			out[str(raw_pid)] = true
	return out


static func _collect_active_arc_pids(db: WorldDB) -> Dictionary:
	var out: Dictionary = {}
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	if not (arcs_v is Dictionary):
		return out
	var active_v: Variant = (arcs_v as Dictionary).get("active", null)
	if not (active_v is Array):
		return out
	for raw_arc in active_v as Array:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var st: String = str(arc.get("state", ""))
		if st != "" and st != "SEEDED" and st != "STAGE_ACTIVE":
			continue
		var roles_v: Variant = arc.get("roles", null)
		if roles_v is Dictionary:
			for raw_rpid in (roles_v as Dictionary).values():
				var rpid: String = str(raw_rpid).strip_edges()
				if rpid != "":
					out[rpid] = true
		elif roles_v is Array:
			for raw_rpid in roles_v as Array:
				var rpid: String = str(raw_rpid).strip_edges()
				if rpid != "":
					out[rpid] = true
	return out


static func _collect_war_enemies_by_sect(db: WorldDB) -> Dictionary:
	var w_wars_v: Variant = db.table_view("world").get(SectPolitics.WARS, null)
	if not WorldSimBackend.force_gdscript:
		var core: RefCounted = WorldSimBackend.get_core()
		if core != null and core.has_method(&"collect_war_enemies_by_sect"):
			return core.call(&"collect_war_enemies_by_sect", w_wars_v, db.table_view("sects")) as Dictionary
	var out: Dictionary = {}
	if w_wars_v is Dictionary:
		var wars_v: Variant = (w_wars_v as Dictionary).get("wars", null)
		if wars_v is Array:
			for raw_w in wars_v as Array:
				if not (raw_w is Dictionary):
					continue
				var w: Dictionary = raw_w as Dictionary
				_add_war_enemy_pair(out, str(w.get("a", "")).strip_edges(), str(w.get("d", "")).strip_edges())
	for raw_s in db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var st_v: Variant = s.get("status", "active")
		if st_v != "active" and str(st_v) != "active":
			continue
		var sid_v: Variant = s.get("id", "")
		var sid: String = sid_v as String if sid_v is String else str(sid_v).strip_edges()
		if sid == "":
			continue
		var sw_v: Variant = s.get("wars", null)
		if sw_v is Array and not (sw_v as Array).is_empty():
			for opp_v in sw_v as Array:
				var opp_s: String = opp_v as String if opp_v is String else str(opp_v).strip_edges()
				_add_war_enemy_pair(out, sid, opp_s)
		var rel_v: Variant = s.get("relation", null)
		if rel_v is Dictionary and not (rel_v as Dictionary).is_empty():
			var rel_d: Dictionary = rel_v as Dictionary
			for opp_k in rel_d:
				if rel_d[opp_k] == "war":
					var opp_ks: String = opp_k as String if opp_k is String else str(opp_k).strip_edges()
					_add_war_enemy_pair(out, sid, opp_ks)
	return out


static func _add_war_enemy_pair(out: Dictionary, a: String, b: String) -> void:
	if a == "" or b == "" or a == b:
		return
	if not out.has(a):
		out[a] = {}
	(out[a] as Dictionary)[b] = true
	if not out.has(b):
		out[b] = {}
	(out[b] as Dictionary)[a] = true


static func _are_sects_at_war(sa: String, sb: String, war_enemies_by_sect: Dictionary) -> bool:
	if sa == "" or sb == "" or sa == sb:
		return false
	var enemies_v: Variant = war_enemies_by_sect.get(sa, null)
	return enemies_v is Dictionary and (enemies_v as Dictionary).has(sb)


static func _person_in_active_arc(p: Dictionary, pid: String, active_arc_pids: Dictionary) -> bool:
	if active_arc_pids.has(pid):
		return true
	var av: Variant = p.get("agent", null)
	return av is Dictionary and str((av as Dictionary).get("arc_id", "")).strip_edges() != ""


static func _person_is_tier0(p: Dictionary) -> bool:
	var av: Variant = p.get("agent", null)
	if av is Dictionary:
		var ad: Dictionary = av as Dictionary
		if ad.has("tier") and int(ad["tier"]) == 0:
			return true
		if ad.has("sticky_tier") and int(ad["sticky_tier"]) == 0:
			return true
	return (
		int(p.get("realm_index", 0)) >= 3
		or str(p.get("sect_rank", "")) == "tong_chu"
		or bool(p.get("prior_player", false))
	)


static func _person_has_hostile_tie(db: WorldDB, pid: String) -> bool:
	for raw_t in db.ties_of_any(pid):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t as Dictionary
		var feud_v: Variant = t.get("feud", null)
		if feud_v is Dictionary and not (feud_v as Dictionary).is_empty():
			return true
		var soft_v: Variant = t.get("soft", null)
		if soft_v is Dictionary:
			var sk: String = str((soft_v as Dictionary).get("kind", ""))
			if sk == "rival" or sk == "enmity":
				return true
	return false


static func _has_feud_tie(db: WorldDB, pid_a: String, pid_b: String) -> bool:
	var t: Dictionary = db.tie_between(pid_a, pid_b)
	if t.is_empty():
		return false
	var feud_v: Variant = t.get("feud", null)
	return feud_v is Dictionary and not (feud_v as Dictionary).is_empty()


## Trait-weighted betrayal propensity (0.0 for unprovoked loyal/trung_nghia/righteous actors;
## ambitious/ruthless/cunning/deceitful/faithless carry betrayal drama).
static func betrayal_trait_weight(p: Dictionary, is_provoked: bool) -> float:
	var has_loyal: bool = false
	var mult: float = 0.55
	var nt_v: Variant = p.get("npc_traits", null)
	var traits_arr: Array = []
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					traits_arr.append(str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t))
	elif nt_v is Array:
		for raw_t2 in nt_v as Array:
			traits_arr.append(str((raw_t2 as Dictionary).get("id", "")) if raw_t2 is Dictionary else str(raw_t2))
	var tr_v: Variant = p.get("traits", null)
	if tr_v is Array:
		for raw_t3 in tr_v as Array:
			traits_arr.append(str((raw_t3 as Dictionary).get("id", "")) if raw_t3 is Dictionary else str(raw_t3))
	for raw_tid in traits_arr:
		var tid: String = str(raw_tid).strip_edges().to_lower()
		if tid == "loyal" or tid == "trung_nghia" or tid == "righteous":
			has_loyal = true
		elif tid == "faithless" or tid == "deceitful" or tid == "cruel" or tid == "ruthless" or tid == "cunning":
			mult *= 2.2
		elif tid == "ambitious" or tid == "greedy" or tid == "callous" or tid == "arbitrary" or tid == "fickle" or tid == "vengeful" or tid == "paranoid":
			mult *= 1.6
		elif tid == "honest" or tid == "just" or tid == "compassionate" or tid == "forgiving" or tid == "trusting" or tid == "humble" or tid == "content":
			mult *= 0.45
	if has_loyal:
		return 0.20 if is_provoked else 0.0
	return clampf(mult, 0.0, 3.0)


static func _pair_has_hist_cached(pa: Dictionary, pb: Dictionary, pid_a: String, pid_b: String, cache: Dictionary) -> bool:
	var pk: String = WorldDB.tie_key(pid_a, pid_b)
	if cache.has(pk):
		return bool(cache[pk])
	var res: bool = _pair_has_prior_history(pa, pid_b) or _pair_has_prior_history(pb, pid_a)
	cache[pk] = res
	return res


static func _pair_has_prior_history(rec: Dictionary, other_id: String) -> bool:
	if rec.is_empty() or other_id == "":
		return false
	var ll_v: Variant = rec.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary:
				var oid_v: Variant = (raw_e as Dictionary).get("other_id", null)
				if oid_v != null and (oid_v == other_id or str(oid_v).strip_edges() == other_id):
					return true
	var mems_v: Variant = rec.get("memories", null)
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if raw_m is Dictionary:
				var mp_v: Variant = (raw_m as Dictionary).get("params", null)
				if mp_v is Dictionary and _NpcMemories._memory_counterpart_key(mp_v as Dictionary) == other_id:
					return true
	return false


static func _has_positive_trust_tie(db: WorldDB, pid_a: String, pid_b: String) -> bool:
	if db == null or pid_a == "" or pid_b == "" or pid_a == pid_b:
		return false
	var t: Dictionary = db.tie_between(pid_a, pid_b)
	if t.is_empty():
		return false
	var pin_v: Variant = t.get("pin", null)
	if pin_v is Dictionary:
		var pin: Dictionary = pin_v as Dictionary
		if pin.has("ket_nghia") or pin.has("dao_lu") or pin.has("su_do") or pin.has("ally"):
			return true
	var soft_v: Variant = t.get("soft", null)
	if soft_v is Dictionary:
		var sk: String = str((soft_v as Dictionary).get("kind", "")).strip_edges().to_lower()
		if sk == "friend" or sk == "ally":
			return true
	return false


static func _was_provoked_by_target(pa: Dictionary, pid_b: String, _hook_kind: String) -> bool:
	if pid_b == "":
		return false
	var mems_v: Variant = pa.get("memories", null)
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if not (raw_m is Dictionary):
				continue
			var md: Dictionary = raw_m as Dictionary
			if str(md.get("kind", "")) != "betrayal":
				continue
			var mp_v: Variant = md.get("params", null)
			if mp_v is Dictionary:
				var mp: Dictionary = mp_v as Dictionary
				if str(mp.get("other_id", "")) == pid_b or str(mp.get("betrayer_id", "")) == pid_b:
					return true
	return false


static func _hook_from_tie(t: Dictionary) -> String:
	var feud_v: Variant = t.get("feud", null)
	if feud_v is Dictionary and not (feud_v as Dictionary).is_empty():
		return "blood_feud"
	var soft_v: Variant = t.get("soft", null)
	if soft_v is Dictionary:
		var sk: String = str((soft_v as Dictionary).get("kind", ""))
		if sk == "enmity" or sk == "rival":
			return "rival"
		if sk == "friend":
			return "fate"
	var pin_v: Variant = t.get("pin", null)
	if pin_v is Dictionary:
		var pin: Dictionary = pin_v as Dictionary
		if pin.has("dao_lu"):
			return "courtship"
		if pin.has("ket_nghia") or pin.has("su_do"):
			return "fate"
	return ""


static func _infer_resident_hook(p: Dictionary) -> String:
	var av: Variant = p.get("agent", null)
	if not (av is Dictionary):
		return ""
	var ad: Dictionary = av as Dictionary
	var direct_v: Variant = ad.get("hook_kind", null)
	if direct_v is String and (direct_v as String) != "":
		return _normalize_hook_kind(direct_v as String, "")
	var ambs_v: Variant = ad.get("ambitions", null)
	if ambs_v is Array and not (ambs_v as Array).is_empty():
		var first_v: Variant = (ambs_v as Array)[0]
		if first_v is Dictionary:
			var fd: Dictionary = first_v as Dictionary
			var hk_v: Variant = fd.get("hook_kind", "")
			var hk_s: String = hk_v as String if hk_v is String else str(hk_v)
			if hk_s != "":
				return _normalize_hook_kind(hk_s, "")
			var id_v: Variant = fd.get("id", fd.get("goal_id", ""))
			return _normalize_hook_kind("", id_v as String if id_v is String else str(id_v))
		if first_v is String:
			return _normalize_hook_kind("", first_v as String)
	return ""


static func _normalize_hook_kind(raw_hook: String, goal_id: String) -> String:
	var src: String = raw_hook if raw_hook != "" else goal_id
	if src == "":
		return ""
	var fast_v: Variant = _HOOK_NORM_MAP.get(src, null)
	if fast_v != null:
		return fast_v as String
	var k: String = src.strip_edges().to_lower()
	if k == "" and goal_id != "":
		k = goal_id.strip_edges().to_lower()
	var mapped_v: Variant = _HOOK_NORM_MAP.get(k, null)
	if mapped_v != null:
		return mapped_v as String
	return k


static func _hook_severity(hk: String) -> int:
	match hk:
		"blood_feud":
			return 6
		"war_enemy":
			return 5
		"relic_contest":
			return 4
		"rival":
			return 3
		"courtship":
			return 2
		"sect_duty", "trade", "fate":
			return 1
		_:
			return 0
