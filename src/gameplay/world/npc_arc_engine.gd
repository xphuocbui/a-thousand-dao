class_name NpcArcEngine
extends RefCounted
## Emergent Multi-Stage NPC Arcs Engine (EPIC-NA-02 Story 4.1; ADR-0017 Decision 5.1 & 6.1;
## design/gdd/npc-agency-and-arcs.md #51 Formulas D, F, G; AC-NA-07, AC-NA-08, AC-NA-09).
##
## Manages the 60-80 concurrent multi-stage emergent arcs stored in `world:w_npc_arcs`:
## - Phase 1 (runs FIRST every season): invalidation, actor death, possession, player courtship
##   yield (`CastLifeEngine.is_player_courting`), and `stage_max_seasons` timeout cleanup ->
##   clean `FALLBACK_RESOLVED`, claim release, pair cooldown, and optional causal ripple.
## - Phase 2: Formula G stage advancement in canonical `arc_id` order, O(1) duel resolution via
##   `RatingService.world_fight` / `CombatPower.duel`, Formula D reachable escape mortality with
##   escape/shield talisman consumption, post-commit pre-settlement `#50` spectator replay capture
##   for watched actors, single death settlement via `WorldTicker.npc_death()`, and tie queuing.
## - Phase 3: Formula F weighted organic seeding + queued causal ripples up to Formula D
##   `arc_slots_open` (`max_new_arcs_per_season = 6`, recovery `arc_warmup_cap = 10` below 55,
##   strict hard cap `arc_hard_max = 80`), with O(1) deterministic candidate probing over 5,000+
##   living cultivators (<= 1.0 ms/season budget).
##
## Determinism & Isolation Guarantees:
## - ZERO draws from `session.rng`; all randomness uses local `RandomNumberGenerator` seeded via
##   domain-prefixed `RngUtils.stable_hash(...)`.
## - ZERO dependence on `observer_watched` or `divine_touched` for seeding, advancement, duels,
##   or mortality (`observer_watched` is consulted strictly post-commit for `#50` replay capture).
## - ZERO UI signals emitted from this headless simulation kernel.

const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")
const _NpcMilestones := preload("res://src/gameplay/world/npc_milestones.gd")
const _AgencyGuards := preload("res://src/gameplay/world/npc_agency_guards.gd")

const STATE_SEEDED := "SEEDED"
const STATE_ABORTED := "ABORTED"
const STATE_ACTIVE := "STAGE_ACTIVE"
const STATE_RESOLVED := "RESOLVED"
const STATE_FALLBACK := "FALLBACK_RESOLVED"

const FAMILIES: PackedStringArray = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const _FAMILY_ALIASES := {
	"vengeance": "blood_vendetta",
	"forbidden_romance": "forbidden_bond",
	"relic_hunt": "relic_scramble",
	"sect_coup": "sect_schism",
	"rivalry": "prodigy_rivalry",
}

const _AGENT_STATE_IN_ARC := "IN_ARC"
const _AGENT_STATE_IDLE := "IDLE_CULTIVATING"
const _ARC_TRAVEL_GOAL_ID := "pursue_arc"
const _ARC_TRAVEL_HOOK_KIND := "fate"
const _DEFAULT_MAX_TRAVEL_SEASONS: int = 12
const _STAGE_RELOC_MAX_SEASONS: int = 6
const _DEFAULT_REVEAL_ATTITUDE: int = 30
const _DEFAULT_UPSET_THRESHOLD: float = 0.35
const _DEFERRED_RIPPLES_CAP: int = 16
const _DEFERRED_RIPPLE_MAX_AGE_SEASONS: int = 8

const _DEFAULT_STAGE_MAX_SEASONS: int = 16
const _DEFAULT_STAGE_SOFT_PIVOT_SEASON: int = 10

const _DEFAULT_BASE_ADVANCE := {
	"1": 0.30,
	"2": 0.30,
	"3": 0.28,
	"4": 0.45,
}

const _DEFAULT_STAGE_COOLDOWNS := {
	"1": 3,
	"2": 4,
	"3": 4,
	"4": 3,
}

const _FAMILY_MOTIVE_TAGS := {
	"blood_vendetta": "vengeance",
	"forbidden_bond": "devotion",
	"relic_scramble": "ambition",
	"mentor_betrayal": "treachery",
	"prodigy_rivalry": "pride",
	"sect_schism": "doctrine",
	"fallen_sect_revival": "restoration",
	"hermit_inheritance": "enlightenment",
}

const _SOFT_PIVOT_OUTCOMES := {
	"blood_vendetta": "soft_pivot_ambush",
	"mentor_betrayal": "soft_pivot_ambush",
	"forbidden_bond": "soft_pivot_letter",
	"sect_schism": "soft_pivot_letter",
	"relic_scramble": "soft_pivot_envoy",
	"fallen_sect_revival": "soft_pivot_envoy",
	"prodigy_rivalry": "soft_pivot_trial",
	"hermit_inheritance": "soft_pivot_trial",
}

static var _arc_ev_nat_params: Dictionary = {}
static var _arc_mem_nat_params: Dictionary = {}
static var _arc_probe_nat_params: Dictionary = {}
static var _tick_nat: Dictionary = {}
const _EMPTY_DICT := {}

const _TIER01_SENIOR_RANKS := {
	"tong_chu": true,
	"truong_lao": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
	"khach_khanh": true,
	"chan_truyen": true,
	"chap_su": true,
	"sect_master": true,
	"grand_elder": true,
	"elder": true,
	"peak_master": true,
	"deacon_chief": true,
	"core_disciple": true,
	"successor": true,
}

const _DEFAULT_BASE_FATAL := {
	"duel": 0.12,
	"vendetta_ambush": 0.28,
	"secret_realm_trap": 0.18,
	"war_front": 0.15,
	"extreme_execution": 0.50,
}

const _DEFAULT_REALM_ESCAPE := [0.0, 0.10, 0.22, 0.35, 0.45]

const _CAUTIOUS_TRAITS := {"cautious": true, "prudent": true}
const _RECKLESS_TRAITS := {"reckless": true, "bloodthirsty": true}

const _ESCAPE_SHIELD_TALISMAN_TEMPLATES := {
	"than_hanh": true,
	"kim_cuong": true,
	"an_than": true,
	"huyen_thuan_phu": true,
}

const _ACTOR_CLAIM_OWNERS := {
	"cast_life": true,
	"scripted": true,
	"evergreen": true,
	"arc": true,
}

const _BOOTSTRAP_STAGES: PackedInt32Array = [1, 1, 2, 2, 3]

const _TravelResolver := preload("res://src/gameplay/world/npc_travel_resolver.gd")
const _TravelCostMatrix := preload("res://src/gameplay/world/npc_travel_cost_matrix.gd")
const _CastLifeEngine := preload("res://src/gameplay/world/cast_life_engine.gd")

static var _cached_fam_doc_ref: Dictionary = {}
static var _cached_agency_doc_ref: Dictionary = {}
static var _cached_fam_idx: Dictionary = {}
static var _trait_flag_cache: Dictionary = {}
static var _fam_w_buf: PackedFloat64Array = PackedFloat64Array()


# --- Public Canonical Normalization & Formula D / F / G Helpers -----------------------------------


## Normalizes [param raw_family] (supporting the 8 canonical IDs and legacy UI drawer aliases)
## against [param doc] (or [constant FAMILIES]). Returns `""` when unrecognized.
static func normalize_family_id(raw_family: String, doc: Dictionary = {}) -> String:
	var clean: String = raw_family.strip_edges().to_lower()
	if clean == "":
		return ""
	if _FAMILY_ALIASES.has(clean):
		clean = str(_FAMILY_ALIASES[clean])
	if not doc.is_empty():
		var fams_v: Variant = doc.get("families", null)
		if fams_v is Array:
			for raw_f in fams_v as Array:
				if raw_f is Dictionary and str((raw_f as Dictionary).get("id", "")).strip_edges().to_lower() == clean:
					return clean
			return ""
	for fid in FAMILIES:
		if fid == clean:
			return clean
	return ""


## Formula D: computes open emergent arc seeding slots for the current season, enforcing
## `arc_warmup_cap` when `active_count < arc_band_min - 5`, shared `season_admitted`, and strict
## `active_count + returned <= arc_hard_max`.
static func compute_arc_slots_open(
	active_count: int, season_admitted: int, cfg: Dictionary = {}
) -> int:
	var arc_hard_max: int = maxi(0, int(cfg.get("arc_hard_max", 80)))
	var arc_target: int = clampi(int(cfg.get("arc_target", 70)), 0, arc_hard_max)
	var arc_band_min: int = maxi(0, int(cfg.get("arc_band_min", 60)))
	var max_new: int = maxi(0, int(cfg.get("max_new_arcs_per_season", 6)))
	var warmup_cap: int = maxi(max_new, int(cfg.get("arc_warmup_cap", 10)))
	var eff_active: int = maxi(0, active_count)
	var effective_cap: int = warmup_cap if (eff_active < arc_band_min - 5) else max_new
	var room_target: int = maxi(0, mini(arc_target, arc_hard_max) - eff_active)
	var room_hard: int = maxi(0, arc_hard_max - eff_active)
	var cap_room: int = maxi(0, effective_cap - maxi(0, season_admitted))
	return clampi(mini(room_target, room_hard), 0, cap_room)


## Formula D: computes the decaying early-game cast survival buffer (`0.30` at Y1200 -> `0.0` at
## Y1230+, clamped cleanly to `[0.0, cast_early_buffer_max]` for pre-1200 years such as Y1190).
static func compute_cast_early_buffer(
	year: int, is_cast: bool, cfg: Dictionary = {}
) -> float:
	if not is_cast:
		return 0.0
	var mcfg: Dictionary = _mortality_cfg(cfg)
	var buf_max: float = maxf(0.0, float(mcfg.get("cast_early_buffer_max", 0.30)))
	var end_year: float = float(mcfg.get("cast_early_buffer_end_year", 1230))
	var span_years: float = maxf(1.0, float(mcfg.get("cast_early_buffer_span_years", 30.0)))
	return clampf(buf_max * (end_year - float(year)) / span_years, 0.0, buf_max)


## Formula D: evaluates reachable escape mortality for person [param p] under [param cause].
## Returns `{p_fatal, escape_mitigation, cast_early_buffer, talisman_bonus, cautious_bonus, base_fatal}`.
static func compute_mortality_prob(
	p: Dictionary,
	cause: String,
	year: int,
	is_nonlethal_spar: bool,
	has_escape_talisman: bool,
	cfg: Dictionary = {}
) -> Dictionary:
	var mcfg: Dictionary = _mortality_cfg(cfg)
	var base_map_v: Variant = mcfg.get("base_fatal", null)
	var base_map: Dictionary = base_map_v as Dictionary if base_map_v is Dictionary else _DEFAULT_BASE_FATAL
	var clean_cause: String = cause.strip_edges()
	if clean_cause == "":
		clean_cause = "duel"
	var base_f: float = float(base_map.get(clean_cause, _DEFAULT_BASE_FATAL.get(clean_cause, 0.12)))

	var r_idx: int = clampi(int(p.get("realm_index", 0)), 0, 4)
	var realm_esc: float = _lookup_realm_escape(mcfg, r_idx)

	var tal_val: float = float(mcfg.get("talisman_bonus", 0.25))
	var talisman_bonus: float = tal_val if has_escape_talisman else 0.0

	var cautious_b: float = float(mcfg.get("cautious_bonus", 0.15))
	var reckless_p: float = float(mcfg.get("reckless_penalty", -0.15))
	var severe_inj_p: float = float(mcfg.get("severe_injury_penalty", -0.15))
	var trait_adj: float = 0.0
	var seen_traits: Dictionary = {}
	var has_cautious: bool = false
	var has_reckless: bool = false
	for tid in _extract_trait_ids_lower(p):
		if seen_traits.has(tid):
			continue
		seen_traits[tid] = true
		if _CAUTIOUS_TRAITS.has(tid):
			has_cautious = true
		elif _RECKLESS_TRAITS.has(tid):
			has_reckless = true
	if has_cautious:
		trait_adj += cautious_b
	if has_reckless:
		trait_adj += reckless_p
	if (
		int(p.get("injured_seasons", 0)) > 0
		or bool(p.get("injured_this_season", false))
		or bool(p.get("severe_injury", false))
		or bool(p.get("severely_injured", false))
	):
		trait_adj += severe_inj_p
	var cautious_bonus: float = clampf(trait_adj, -0.30, 0.15)

	var ck_v: Variant = p.get("cast_key", null)
	var is_cast: bool = ck_v != null and str(ck_v).strip_edges() != ""
	var cast_buf: float = compute_cast_early_buffer(year, is_cast, mcfg)

	var esc_floor: float = float(mcfg.get("escape_floor", -0.30))
	var esc_cap: float = float(mcfg.get("escape_cap", 0.85))
	var fatal_floor: float = float(mcfg.get("fatal_floor", 0.02))
	var fatal_cap: float = float(mcfg.get("fatal_cap", 0.65))

	var escape_mit: float = clampf(realm_esc + talisman_bonus + cautious_bonus + cast_buf, esc_floor, esc_cap)
	var p_fatal: float = 0.0 if is_nonlethal_spar else clampf(base_f * (1.0 - escape_mit), fatal_floor, fatal_cap)

	return {
		"p_fatal": p_fatal,
		"escape_mitigation": escape_mit,
		"cast_early_buffer": cast_buf,
		"talisman_bonus": talisman_bonus,
		"cautious_bonus": cautious_bonus,
		"base_fatal": base_f,
	}


## Formula F: computes family seeding weight `base_w * clamp(target_share / max(0.02, observed_share), 0.5, 2.0) * eligible_mask`.
static func compute_family_seed_weight(
	family_def: Dictionary, observed_share: float, eligible_mask: float, cfg: Dictionary = {}
) -> float:
	if eligible_mask <= 0.0:
		return 0.0
	var base_w: float = maxf(0.0, float(family_def.get("base_weight", 1.0)))
	if base_w <= 0.0:
		return 0.0
	var target_share: float = maxf(0.01, float(family_def.get("target_share", 0.125)))
	var share_floor: float = maxf(0.001, float(cfg.get("family_share_floor", 0.02)))
	var min_mult: float = float(cfg.get("family_share_min_mult", 0.5))
	var max_mult: float = float(cfg.get("family_share_max_mult", 2.0))
	var ratio: float = clampf(target_share / maxf(share_floor, observed_share), min_mult, max_mult)
	return base_w * ratio * eligible_mask


## Formula G: evaluates stage advancement probability, soft-pivot state, and timeout state for
## [param arc] at [param abs_season], optionally scaled by [param arc_tempo_mult].
## Returns `{p_advance: float, seasons_in_stage: int, timed_out: bool, should_soft_pivot: bool, stage: int}`.
static func compute_stage_advance_prob(
	arc: Dictionary,
	abs_season: int,
	precondition_met: bool,
	cfg: Dictionary = {},
	arc_tempo_mult: float = 1.0
) -> Dictionary:
	var stage: int = clampi(int(arc.get("stage", 1)), 1, 4)
	var entered: int = int(arc.get("stage_entered_season", abs_season))
	var next_elig: int = int(arc.get("next_eligible_season", entered))
	var default_max: int = maxi(1, int(cfg.get("stage_max_seasons", _DEFAULT_STAGE_MAX_SEASONS)))
	var stage_max: int = maxi(1, int(arc.get("stage_max_seasons", default_max)))
	var soft_pivot_s: int = maxi(1, int(cfg.get("stage_soft_pivot_season", _DEFAULT_STAGE_SOFT_PIVOT_SEASON)))
	var seasons_in_stage: int = maxi(0, abs_season - entered)
	var timed_out: bool = seasons_in_stage >= stage_max
	var should_soft_pivot: bool = (seasons_in_stage >= soft_pivot_s) and (not precondition_met) and (not timed_out)

	var p_advance: float = 0.0
	if abs_season >= next_elig and (precondition_met or should_soft_pivot):
		var base_p: float = _lookup_stage_float(cfg.get("base_advance", null), stage, float(_DEFAULT_BASE_ADVANCE.get(str(stage), 0.30)))
		var urgency: float = float(cfg.get("urgency_per_season", 0.10))
		var adv_floor: float = float(cfg.get("advance_floor", 0.15))
		var adv_cap: float = float(cfg.get("advance_cap", 1.0))
		var raw_p: float = base_p + urgency * float(seasons_in_stage)
		if is_equal_approx(arc_tempo_mult, 1.0):
			p_advance = clampf(raw_p, adv_floor, adv_cap)
		else:
			p_advance = clampf(raw_p * maxf(0.0, arc_tempo_mult), 0.0, 0.95)

	return {
		"p_advance": p_advance,
		"seasons_in_stage": seasons_in_stage,
		"timed_out": timed_out,
		"should_soft_pivot": should_soft_pivot,
		"stage": stage,
	}


# --- Y1200 Pre-Tick Bootstrap (WorldBuilder) ------------------------------------------------------


## Seeds up to `config.bootstrap_count` (60) balanced emergent arcs across all 8 families before
## tick 0. Staggers initial stages across `{1, 1, 2, 2, 3}` and `next_eligible_season` so arcs do
## not synchronize timeouts. Strictly does NOT increment `season_admitted` (AC-NA-07).
static func bootstrap_y1200(
	db: WorldDB, gd: GameData, game_seed: int, abs_season: int = -1
) -> Dictionary:
	if db == null or gd == null:
		return {"seeded": 0, "active_count": 0}
	var doc: Dictionary = gd.npc_emergent_arcs()
	if doc.is_empty():
		return {"seeded": 0, "active_count": 0}
	var fam_idx: Dictionary = _index_families(doc, gd)
	var cfg: Dictionary = fam_idx["cfg"] as Dictionary
	var ordered_fams: Array[Dictionary] = fam_idx["ordered"] as Array[Dictionary]
	if ordered_fams.is_empty():
		return {"seeded": 0, "active_count": 0}

	var spy: int = _seasons_per_year(gd)
	var start_abs: int = abs_season if abs_season >= 0 else _infer_abs_season(db, spy)

	var arcs_rec: Dictionary = db.ensure_npc_arcs()
	var active: Array = arcs_rec.get("active", []) as Array
	if not active.is_empty():
		return {"seeded": 0, "active_count": active.size()}
	if not (arcs_rec.get("pair_cooldowns", null) is Dictionary):
		arcs_rec["pair_cooldowns"] = {}
	var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary

	var arc_hard_max: int = int(fam_idx["arc_hard_max"])
	var boot_cfg_count: int = clampi(int(cfg.get("bootstrap_count", 60)), 0, arc_hard_max)
	var stage_max: int = int(fam_idx["stage_max_default"])
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var events_tbl: Dictionary = db.table_view("events")
	var places_empty: bool = places_tbl.is_empty()
	var player_id: String = db.player_id()

	# Gather canonical sorted living eligible pool once at worldgen (runs once per new game).
	# Prefer non-Sect-Master / non-Hoa-Than cultivators for Tick-0 bootstrap so Great Sect Masters
	# and apex ancestors stay free for Y1200 ScriptedWorldEvents / CastLifeEngine / GodMode openers.
	var eligible_all: Array[String] = []
	var eligible_r1: Array[String] = []
	var fallback_elites: Array[String] = []
	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if not _is_eligible_actor(p, player_id):
			continue
		var pid: String = str(raw_pid)
		if _is_claimed_in_map(claims, pid, start_abs):
			continue
		var rk_s: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
		var r_idx: int = int(p.get("realm_index", 0))
		if rk_s == "tong_chu" or r_idx >= 4:
			fallback_elites.append(pid)
			continue
		eligible_all.append(pid)
		if r_idx >= 1:
			eligible_r1.append(pid)

	var total_elig: int = eligible_all.size() + fallback_elites.size()
	if total_elig < 2:
		return {"seeded": 0, "active_count": 0}
	# On tiny synthetic worlds (< 240 living cultivators), leave >= 50% unclaimed for other engines/ops.
	# On full continents (5,000+ living), total_elig / 4 >> 60 so target_count is always exactly 60.
	var target_count: int = boot_cfg_count
	if total_elig < boot_cfg_count * 4:
		@warning_ignore("integer_division")
		target_count = mini(boot_cfg_count, int(total_elig / 4))
	target_count = mini(target_count, arc_hard_max)
	if target_count <= 0:
		return {"seeded": 0, "active_count": 0}
	if eligible_all.size() < target_count * 2:
		for epid in fallback_elites:
			eligible_all.append(epid)
			if int((people_tbl[epid] as Dictionary).get("realm_index", 0)) >= 1:
				eligible_r1.append(epid)
	eligible_all.sort()
	eligible_r1.sort()
	if eligible_all.size() < 2:
		return {"seeded": 0, "active_count": 0}

	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("arc_bootstrap:%s:%d" % [str(game_seed), start_abs])

	# Deterministic Fisher-Yates shuffle over canonical sorted IDs (100% save/platform invariant).
	_shuffle_string_array(eligible_all, rng)
	_shuffle_string_array(eligible_r1, rng)

	var used_pids: Dictionary = {}
	var all_cursor: int = 0
	var r1_cursor: int = 0
	var seeded: int = 0
	var n_fams: int = ordered_fams.size()
	var next_seq: int = maxi(1, int(arcs_rec.get("next_arc_seq", 1)))
	var max_travel_seasons: int = _resolve_max_travel_seasons(gd, {})
	var matrix: _TravelCostMatrix = _TravelCostMatrix.get_or_build(gd, db) if places_tbl.size() > 1 else null
	var empty_prot: Dictionary = {}

	for i in target_count:
		var fam_def: Dictionary = ordered_fams[i % n_fams]
		var fam_id: String = str(fam_def.get("id", ""))
		var variants: Array = fam_def.get("variants", []) as Array
		if variants.is_empty():
			continue
		var variant: Dictionary = variants[rng.randi_range(0, variants.size() - 1)] as Dictionary
		var min_realm: int = int(fam_def.get("min_realm", 0))
		var is_romance: bool = bool(fam_def.get("is_romance", false))

		var pair: Array[String] = _pick_bootstrap_pair(
			db,
			gd,
			people_tbl,
			sects_tbl,
			claims,
			used_pids,
			eligible_all,
			eligible_r1,
			all_cursor,
			r1_cursor,
			fam_id,
			min_realm,
			is_romance,
			player_id,
			start_abs,
			rng
		)
		if pair.size() < 2:
			# Relax min_realm if r1 pool exhausted on tiny fixtures (still preserving family role plausibility).
			if min_realm > 0:
				pair = _pick_bootstrap_pair(
					db,
					gd,
					people_tbl,
					sects_tbl,
					claims,
					used_pids,
					eligible_all,
					eligible_r1,
					all_cursor,
					r1_cursor,
					fam_id,
					0,
					is_romance,
					player_id,
					start_abs,
					rng
				)
			if pair.size() < 2:
				continue

		var pid_a: String = pair[0]
		var pid_b: String = pair[1]
		var pa: Dictionary = people_tbl[pid_a] as Dictionary
		var pb: Dictionary = people_tbl[pid_b] as Dictionary
		var place_id: String = _pick_arc_place(pa, pb, places_tbl, matrix, max_travel_seasons)
		var arc_id: String = "arc_%06d" % next_seq
		next_seq += 1

		var init_stage: int = _BOOTSTRAP_STAGES[(i + rng.randi_range(0, _BOOTSTRAP_STAGES.size() - 1)) % _BOOTSTRAP_STAGES.size()]
		var entered_s: int = start_abs - (i % 4)
		var next_elig_s: int = start_abs + (i % 4) + 1
		var claim_until: int = start_abs + stage_max + 2

		# Atomic bind in-memory (both verified unclaimed above).
		used_pids[pid_a] = true
		used_pids[pid_b] = true
		claims[pid_a] = {"owner": "arc", "ref_id": arc_id, "until_season": claim_until}
		claims[pid_b] = {"owner": "arc", "ref_id": arc_id, "until_season": claim_until}
		_set_agent_arc_id(db, people_tbl, pid_a, arc_id)
		_set_agent_arc_id(db, people_tbl, pid_b, arc_id)
		if matrix != null:
			_try_start_arc_lead_travel(
				db, gd, places_tbl, pa, pid_a, place_id, arc_id, matrix, max_travel_seasons,
				player_id, false, false, _DEFAULT_REVEAL_ATTITUDE, empty_prot
			)
			_try_start_arc_lead_travel(
				db, gd, places_tbl, pb, pid_b, place_id, arc_id, matrix, max_travel_seasons,
				player_id, false, false, _DEFAULT_REVEAL_ATTITUDE, empty_prot
			)

		# Do NOT log synthetic chronicle events into WorldDB.events during Y1200 worldgen;
		# worldgen holds only authored historical chronicle events, and stage/climax events
		# fire naturally once seasonal ticking starts.
		var boot_arc := {
			"arc_id": arc_id,
			"family": fam_id,
			"variant_id": str(variant.get("id", "")),
			"stage": init_stage,
			"state": STATE_ACTIVE,
			"roles": {"lead_a": pid_a, "lead_b": pid_b},
			"place_id": place_id,
			"seeded_season": entered_s,
			"stage_entered_season": entered_s,
			"next_eligible_season": next_elig_s,
			"stage_max_seasons": stage_max,
			"cause_ref": "bootstrap_y1200",
			"last_event_id": "",
		}
		if fam_id == "relic_scramble" or fam_id == "hermit_inheritance":
			_resolve_arc_relic(db, boot_arc, arc_id, fam_id, place_id, pid_a, pid_b)
		active.append(boot_arc)
		seeded += 1
		# Advance cursors past already-claimed entries so loop stays amortized O(N).
		while all_cursor < eligible_all.size() and used_pids.has(eligible_all[all_cursor]):
			all_cursor += 1
		while r1_cursor < eligible_r1.size() and used_pids.has(eligible_r1[r1_cursor]):
			r1_cursor += 1

	# Strictly do NOT increment season_admitted during Y1200 bootstrap (AC-NA-07).
	arcs_rec["next_arc_seq"] = next_seq
	arcs_rec["season_admitted"] = 0
	arcs_rec["season_admitted_season"] = -1
	arcs_rec["active"] = active
	arcs_rec["actor_claims"] = claims
	db.put("world", arcs_rec)
	return {"seeded": seeded, "active_count": active.size()}


# --- Pure Preview & Canonical Between-Tick Seeding (GodMode / Scripted / Tests) -------------------


## Side-effect-free validation & preview for `GodModeOps._preview_trigger_arc` and callers.
## Never mutates [param db] or `session.rng`.
static func preview_seed_arc(
	db: WorldDB, gd: GameData, abs_season: int, params: Dictionary = {}, game_seed: int = 0
) -> Dictionary:
	return _validate_and_resolve_seed_request(db, gd, abs_season, game_seed, params)


## Canonical between-tick arc seeder (`NpcAgencyEngine.seed_arc_for` / `GodModeOps._apply_trigger_arc`).
## Validates family, actors, claims, courtship, pair cooldowns, and `arc_hard_max = 80`; resets
## `season_admitted` whenever `season_admitted_season != abs_season`; atomically binds `actor_claims`;
## emits Stage 1 `arc_stage_advance`; and returns `{ok: true, arc_id, family, variant_id, roles, place_id, stage: 1, event_id}`.
static func seed_arc_for(
	db: WorldDB, gd: GameData, abs_season: int, game_seed: int, params: Dictionary = {}
) -> Dictionary:
	var plan: Dictionary = _validate_and_resolve_seed_request(db, gd, abs_season, game_seed, params)
	if not bool(plan.get("ok", false)):
		return plan

	var doc: Dictionary = gd.npc_emergent_arcs()
	var fam_idx_s: Dictionary = _index_families(doc, gd)
	var cfg: Dictionary = fam_idx_s["cfg"] as Dictionary
	var spy: int = _seasons_per_year(gd)
	var eff_abs: int = abs_season if abs_season >= 0 else _infer_abs_season(db, spy)
	@warning_ignore("integer_division")
	var year: int = eff_abs / spy if eff_abs >= 0 else 1200
	var season: int = posmod(eff_abs, spy)

	var arcs_rec: Dictionary = db.ensure_npc_arcs()
	if not (arcs_rec.get("pair_cooldowns", null) is Dictionary):
		arcs_rec["pair_cooldowns"] = {}
	if int(arcs_rec.get("season_admitted_season", -1)) != eff_abs:
		arcs_rec["season_admitted"] = 0
		arcs_rec["season_admitted_season"] = eff_abs

	var active: Array = arcs_rec.get("active", []) as Array
	var arc_hard_max: int = int(fam_idx_s["arc_hard_max"])
	if active.size() >= arc_hard_max:
		return {"ok": false, "reason": "arc_cap_reached"}

	if bool(params.get("enforce_seasonal_cap", false)):
		var open_slots: int = compute_arc_slots_open(active.size(), int(arcs_rec.get("season_admitted", 0)), cfg)
		if open_slots <= 0:
			return {"ok": false, "reason": "seasonal_cap_reached"}

	var fam_id: String = str(plan["family"])
	var variant: Dictionary = plan["variant"] as Dictionary
	var pid_a: String = str(plan["lead_a"])
	var pid_b: String = str(plan["lead_b"])
	var place_id: String = str(plan["place_id"])
	var cause_ref: String = str(params.get("cause_ref", "")).strip_edges()

	var stage_max: int = int(fam_idx_s["stage_max_default"])
	var stage_cd_arr_s: PackedInt32Array = fam_idx_s["stage_cd_arr"] as PackedInt32Array
	var stage_def: Dictionary = _find_stage_def(variant, 1)
	var stage_cd: int = stage_cd_arr_s[1] if stage_cd_arr_s.size() > 1 else _stage_cooldown(stage_def, 1, cfg)
	var next_seq: int = maxi(1, int(arcs_rec.get("next_arc_seq", 1)))
	var arc_id: String = "arc_%06d" % next_seq
	var claim_until: int = eff_abs + stage_max + 2

	# Atomic claim via canonical WorldTicker.try_claim_actors (`SEEDED -> ABORTED` on failure, zero chronicle!).
	if not WorldTicker.try_claim_actors(db, [pid_a, pid_b], "arc", arc_id, claim_until, eff_abs):
		return {"ok": false, "reason": "actor_already_claimed"}

	# Reload live arcs_rec reference after try_claim_actors updated actor_claims.
	arcs_rec = db.ensure_npc_arcs()
	active = arcs_rec.get("active", []) as Array
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")

	_set_agent_arc_id(db, people_tbl, pid_a, arc_id)
	_set_agent_arc_id(db, people_tbl, pid_b, arc_id)
	if places_tbl.size() > 1:
		var seed_mat: _TravelCostMatrix = (
			params["matrix"] as _TravelCostMatrix
			if params.get("matrix", null) is _TravelCostMatrix
			else _TravelCostMatrix.get_or_build(gd, db)
		)
		var seed_max_tr: int = _resolve_max_travel_seasons(gd, params)
		var seed_pl_id: String = db.player_id()
		var seed_empty_prot: Dictionary = {}
		var pa_s_v: Variant = people_tbl.get(pid_a, null)
		var pb_s_v: Variant = people_tbl.get(pid_b, null)
		if pa_s_v is Dictionary:
			_try_start_arc_lead_travel(
				db, gd, places_tbl, pa_s_v as Dictionary, pid_a, place_id, arc_id, seed_mat, seed_max_tr,
				seed_pl_id, false, false, _DEFAULT_REVEAL_ATTITUDE, seed_empty_prot
			)
		if pb_s_v is Dictionary:
			_try_start_arc_lead_travel(
				db, gd, places_tbl, pb_s_v as Dictionary, pid_b, place_id, arc_id, seed_mat, seed_max_tr,
				seed_pl_id, false, false, _DEFAULT_REVEAL_ATTITUDE, seed_empty_prot
			)

	var seed_item_id: String = ""
	var seed_item_name: String = ""
	var seed_relic_tmp: Dictionary = {}
	if fam_id == "relic_scramble" or fam_id == "hermit_inheritance":
		var rinfo_s: Dictionary = _resolve_arc_relic(db, seed_relic_tmp, arc_id, fam_id, place_id, pid_a, pid_b)
		seed_item_id = str(rinfo_s.get("item_id", ""))
		seed_item_name = str(rinfo_s.get("item_name", ""))

	var ev_id: String = _log_arc_stage_event(
		db,
		people_tbl,
		places_tbl,
		year,
		season,
		arc_id,
		fam_id,
		variant,
		stage_def,
		"arc_stage_advance",
		1,
		pid_a,
		pid_b,
		place_id,
		cause_ref,
		{},
		"",
		null,
		null,
		seed_item_id,
		seed_item_name
	)
	_reset_agent_life_beat_rec(db, people_tbl.get(pid_a, null), pid_a, eff_abs)
	_reset_agent_life_beat_rec(db, people_tbl.get(pid_b, null), pid_b, eff_abs)

	var tie_eff: String = str(stage_def.get("tie_effect", "")).strip_edges()
	if tie_eff != "" and Ties.enabled(gd):
		_apply_stage_tie_effect(db, gd, people_tbl, db.table_view("sects"), tie_eff, pid_a, pid_b, ev_id, eff_abs, db.player_id())

	var arc_entry := {
		"arc_id": arc_id,
		"family": fam_id,
		"variant_id": str(variant.get("id", "")),
		"stage": 1,
		"state": STATE_ACTIVE,
		"roles": {"lead_a": pid_a, "lead_b": pid_b},
		"place_id": place_id,
		"seeded_season": eff_abs,
		"stage_entered_season": eff_abs,
		"next_eligible_season": eff_abs + stage_cd,
		"stage_max_seasons": stage_max,
		"cause_ref": cause_ref,
		"last_event_id": ev_id,
	}
	if seed_item_name != "":
		arc_entry["item_id"] = seed_item_id
		arc_entry["item_name"] = seed_item_name
	active.append(arc_entry)
	arcs_rec["active"] = active
	arcs_rec["next_arc_seq"] = next_seq + 1
	if not bool(params.get("skip_season_admitted_increment", false)):
		arcs_rec["season_admitted"] = int(arcs_rec.get("season_admitted", 0)) + 1
	arcs_rec["season_admitted_season"] = eff_abs
	db.put("world", arcs_rec)

	return {
		"ok": true,
		"arc_id": arc_id,
		"family": fam_id,
		"variant_id": str(variant.get("id", "")),
		"roles": {"lead_a": pid_a, "lead_b": pid_b},
		"place_id": place_id,
		"stage": 1,
		"event_id": ev_id,
	}


# --- Immediate Possession Fallback (`GameSession.possess_npc`) ------------------------------------


## Immediately transitions any active arc involving possessed actor [param pid] to
## `FALLBACK_RESOLVED` (`"actor_possessed"`), releases all `actor_claims` for those arcs, clears
## `agent.arc_id` on surviving co-leads, and logs clean bilingual fallback chronicle events.
static func on_actor_possessed(
	db: WorldDB, gd: GameData, pid: String, abs_season: int, _game_seed: int = 0
) -> Array:
	var event_ids: Array = []
	if db == null or pid.strip_edges() == "":
		return event_ids
	if not db.has_record("world", WorldDB.NPC_ARCS_RECORD_ID):
		return event_ids

	var clean_pid: String = pid.strip_edges()
	var arcs_rec: Dictionary = db.ensure_npc_arcs()
	var active: Array = arcs_rec.get("active", []) as Array
	if active.is_empty():
		return event_ids

	var doc: Dictionary = gd.npc_emergent_arcs() if gd != null else {}
	var cfg: Dictionary = doc.get("config", {}) as Dictionary if doc.get("config", null) is Dictionary else {}
	var fam_by_id: Dictionary = _index_families(doc, gd)["by_id"] as Dictionary if not doc.is_empty() else {}
	var pair_cd: int = maxi(1, int(cfg.get("pair_arc_cooldown_seasons", 40)))
	var closed_cap: int = maxi(1, int(cfg.get("recent_closed_cap", 64)))

	var spy: int = _seasons_per_year(gd)
	var eff_abs: int = abs_season if abs_season >= 0 else _infer_abs_season(db, spy)
	@warning_ignore("integer_division")
	var year: int = eff_abs / spy if eff_abs >= 0 else 1200
	var season: int = posmod(eff_abs, spy)

	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var claims: Dictionary = arcs_rec.get("actor_claims", {}) as Dictionary
	if not (arcs_rec.get("pair_cooldowns", null) is Dictionary):
		arcs_rec["pair_cooldowns"] = {}
	var pair_cooldowns: Dictionary = arcs_rec["pair_cooldowns"] as Dictionary
	var recent_closed: Array = arcs_rec.get("recent_closed_ids", []) as Array

	active.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str((a as Dictionary).get("arc_id", "")) < str((b as Dictionary).get("arc_id", ""))
	)

	var kept: Array = []
	var changed: bool = false
	for raw_arc in active:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var roles: Dictionary = arc.get("roles", {}) as Dictionary if arc.get("roles", null) is Dictionary else {}
		var lead_a: String = str(roles.get("lead_a", "")).strip_edges()
		var lead_b: String = str(roles.get("lead_b", "")).strip_edges()
		if lead_a != clean_pid and lead_b != clean_pid:
			kept.append(arc)
			continue

		changed = true
		var arc_id: String = str(arc.get("arc_id", ""))
		var fam_id: String = str(arc.get("family", ""))
		var variant: Dictionary = _find_variant_def(fam_by_id, fam_id, str(arc.get("variant_id", "")))
		var survivor_id: String = lead_b if lead_a == clean_pid else lead_a
		var place_id: String = str(arc.get("place_id", ""))

		_release_claims_in_map(claims, "arc", arc_id, [lead_a, lead_b])
		_clear_agent_arc_id(db, people_tbl, lead_a, arc_id)
		_clear_agent_arc_id(db, people_tbl, lead_b, arc_id)
		if lead_a != "" and lead_b != "":
			pair_cooldowns[_pair_key(lead_a, lead_b)] = eff_abs + pair_cd
		_push_recent_closed(recent_closed, arc_id, closed_cap)

		var fb_eid: String = _log_arc_fallback_event(
			db,
			people_tbl,
			places_tbl,
			year,
			season,
			arc_id,
			fam_id,
			variant,
			"actor_possessed",
			survivor_id,
			clean_pid,
			lead_a,
			lead_b,
			place_id,
			str(arc.get("last_event_id", arc.get("cause_ref", ""))),
			"",
			clampi(int(arc.get("stage", 1)), 1, 4)
		)
		if fb_eid != "":
			event_ids.append(fb_eid)

	if changed:
		arcs_rec["active"] = kept
		arcs_rec["actor_claims"] = claims
		arcs_rec["pair_cooldowns"] = pair_cooldowns
		arcs_rec["recent_closed_ids"] = recent_closed
		db.put("world", arcs_rec)
	return event_ids


# --- Seasonal Tick Execution (S8.3 Step 5) --------------------------------------------------------


## Runs one season of emergent multi-stage NPC arcs:
## 1) Invalidation / death / possession / courtship / timeout cleanup -> `FALLBACK_RESOLVED`.
## 2) Formula G stage advancement, O(1) duel + Formula D mortality + replay capture + tie effects.
## 3) Queued causal ripples + Formula F organic seeding up to Formula D `arc_slots_open`.
static func tick_season(
	db: WorldDB, gd: GameData, abs_season: int, game_seed: int, ctx: Dictionary = {}
) -> Dictionary:
	var event_ids: Array = []
	var promoted_pids: Array = []
	var promoted_seen: Dictionary = {}
	if db == null or gd == null:
		return {
			"active_count": 0,
			"seeded": 0,
			"advanced": 0,
			"resolved": 0,
			"fallback": 0,
			"duels": 0,
			"deaths": 0,
			"event_ids": event_ids,
			"promoted_pids": promoted_pids,
		}

	var doc: Dictionary = gd.npc_emergent_arcs()
	if doc.is_empty():
		return {
			"active_count": 0,
			"seeded": 0,
			"advanced": 0,
			"resolved": 0,
			"fallback": 0,
			"duels": 0,
			"deaths": 0,
			"event_ids": event_ids,
			"promoted_pids": promoted_pids,
		}

	var fam_idx: Dictionary = _index_families(doc, gd)
	var ordered_fams: Array[Dictionary] = fam_idx["ordered"] as Array[Dictionary]
	if ordered_fams.is_empty():
		return {
			"active_count": 0,
			"seeded": 0,
			"advanced": 0,
			"resolved": 0,
			"fallback": 0,
			"soft_pivots": 0,
			"duels": 0,
			"deaths": 0,
			"event_ids": event_ids,
			"promoted_pids": promoted_pids,
		}
	var cfg: Dictionary = fam_idx["cfg"] as Dictionary
	var fam_by_id: Dictionary = fam_idx["by_id"] as Dictionary
	var variants_by_fam: Dictionary = fam_idx["variants_by_fam"] as Dictionary
	var stages_by_vid: Dictionary = fam_idx["stages_by_vid"] as Dictionary
	var stage_meta_by_vid: Dictionary = fam_idx["stage_meta_by_vid"] as Dictionary
	var variant_meta_by_vid: Dictionary = fam_idx["variant_meta_by_vid"] as Dictionary
	var title_fb_by_fam: Dictionary = fam_idx["title_fb_by_fam"] as Dictionary
	var cause_key_by_fam: Dictionary = fam_idx["cause_key_by_fam"] as Dictionary
	var is_romance_by_fam: Dictionary = fam_idx["is_romance_by_fam"] as Dictionary

	var spy: int = _seasons_per_year(gd)
	@warning_ignore("integer_division")
	var default_year: int = abs_season / spy if abs_season >= 0 else 1200
	var year: int = int(ctx.get("year", default_year))
	var season: int = int(ctx.get("season", posmod(abs_season, spy)))
	var player_id: String = str(ctx.get("player_id", db.player_id())).strip_edges()
	var ticker_obj: Object = ctx.get("ticker", null) as Object if ctx.get("ticker", null) is Object else null
	var ratings_obj: Object = ctx.get("ratings", null) as Object if ctx.get("ratings", null) is Object else null
	var money_v: Variant = ctx.get("money", null)
	var money_obj: MoneyLedger = money_v as MoneyLedger if money_v is MoneyLedger else null
	var ties_on: bool = Ties.enabled(gd)

	var arc_hard_max: int = int(fam_idx["arc_hard_max"])
	var arc_target: int = int(fam_idx["arc_target"])
	var arc_band_min: int = int(fam_idx["arc_band_min"])
	var max_new_arcs: int = int(fam_idx["max_new_arcs"])
	var warmup_cap: int = int(fam_idx["warmup_cap"])
	var stage_max_default: int = int(fam_idx["stage_max_default"])
	var soft_pivot_s: int = int(fam_idx["soft_pivot_season"])
	var arc_tempo_mult: float = StorytellerRules.mult(db, "arc_tempo_mult", gd)
	var arc_tempo_is_default: bool = is_equal_approx(arc_tempo_mult, 1.0)
	var era_hazard_mult: float = DynamicAgesEngine.active_modifier(db, "hazard_mult", gd)
	var era_martial_mult: float = DynamicAgesEngine.active_modifier(db, "arc_martial_mult", gd)
	var era_sr_mult: float = DynamicAgesEngine.active_modifier(db, "secret_realm_mult", gd)
	var mort_mult: float = StorytellerRules.mult(db, "mortality_mult", gd) * era_hazard_mult
	var mort_is_default: bool = is_equal_approx(mort_mult, 1.0)
	var pair_cd: int = int(fam_idx["pair_cd"])
	var closed_cap: int = int(fam_idx["closed_cap"])
	var max_family_share: float = float(fam_idx["max_family_share"])

	var world_tbl: Dictionary = db.table_view("world")
	var arcs_v: Variant = world_tbl.get(WorldDB.NPC_ARCS_RECORD_ID, null)
	var arcs_rec: Dictionary
	if (
		arcs_v is Dictionary
		and (arcs_v as Dictionary).get("active", null) is Array
		and (arcs_v as Dictionary).get("actor_claims", null) is Dictionary
		and (arcs_v as Dictionary).get("recent_closed_ids", null) is Array
	):
		arcs_rec = arcs_v as Dictionary
	else:
		arcs_rec = db.ensure_npc_arcs()
	if not (arcs_rec.get("pair_cooldowns", null) is Dictionary):
		arcs_rec["pair_cooldowns"] = {}
	if int(arcs_rec.get("season_admitted_season", -1)) != abs_season:
		arcs_rec["season_admitted"] = 0
		arcs_rec["season_admitted_season"] = abs_season

	var pair_cooldowns: Dictionary = arcs_rec["pair_cooldowns"] as Dictionary
	var min_pcd: int = int(arcs_rec.get("min_pair_cd_season", 0))
	if not pair_cooldowns.is_empty() and (min_pcd <= 0 or abs_season >= min_pcd):
		var expired_pks: Array = []
		var next_min_pcd: int = 0
		for pk in pair_cooldowns:
			var exp_s: int = int(pair_cooldowns[pk])
			if exp_s <= abs_season:
				expired_pks.append(pk)
			elif next_min_pcd == 0 or exp_s < next_min_pcd:
				next_min_pcd = exp_s
		if not expired_pks.is_empty():
			for epk in expired_pks:
				pair_cooldowns.erase(epk)
		min_pcd = next_min_pcd
	elif pair_cooldowns.is_empty():
		min_pcd = 0

	var claims: Dictionary = arcs_rec["actor_claims"] as Dictionary
	var recent_closed: Array = arcs_rec["recent_closed_ids"] as Array
	var active_in: Array = arcs_rec["active"] as Array
	if active_in.size() > 1 and not _is_arc_array_sorted(active_in):
		active_in.sort_custom(func(a: Variant, b: Variant) -> bool:
			return str((a as Dictionary).get("arc_id", "")) < str((b as Dictionary).get("arc_id", ""))
		)

	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var events_tbl: Dictionary = db.table_view("events")
	var places_empty: bool = places_tbl.is_empty()
	var is_travel_wave: bool = posmod(abs_season, 4) == 0
	var mat_v: Variant = ctx.get("matrix", null)
	var matrix: _TravelCostMatrix = null
	if places_tbl.size() > 1:
		matrix = mat_v as _TravelCostMatrix if mat_v is _TravelCostMatrix else _TravelCostMatrix.get_or_build(gd, db)
	var max_travel_seasons: int = _resolve_max_travel_seasons(gd, ctx)
	var upset_threshold: float = _DEFAULT_UPSET_THRESHOLD
	if gd != null and gd.registry != null and gd.registry.has_file("npc_agency"):
		upset_threshold = float(gd.npc_agency().get("upset_chance_threshold", _DEFAULT_UPSET_THRESHOLD))
	var has_ctx_prot: bool = ctx.has("is_embodied") and ctx.get("mortal_relocation_protected", null) is Dictionary
	var is_embodied_ctx: bool = bool(ctx.get("is_embodied", false)) if has_ctx_prot else false
	var reveal_att_ctx: int = int(ctx.get("reveal_att", _DEFAULT_REVEAL_ATTITUDE))
	var mortal_reloc_prot_ctx: Dictionary = (
		ctx["mortal_relocation_protected"] as Dictionary if has_ctx_prot else {}
	)
	var local_rng := RandomNumberGenerator.new()
	var seed_str: String = str(game_seed)
	var has_player: bool = player_id != ""
	var adv_pfx_h: int = RngUtils.stable_hash("arc_adv:%s:%d:" % [seed_str, abs_season])
	var rip_pfx_h: int = -1

	# Hoisted cached Formula G, mortality & combat_rules duel constants (zero per-season Dict allocs).
	var base_adv_1: float = float(fam_idx["base_adv_1"])
	var base_adv_2: float = float(fam_idx["base_adv_2"])
	var base_adv_3: float = float(fam_idx["base_adv_3"])
	var base_adv_4: float = float(fam_idx["base_adv_4"])
	var urgency_per_s: float = float(fam_idx["urgency_per_s"])
	var adv_floor: float = float(fam_idx["adv_floor"])
	var adv_cap: float = float(fam_idx["adv_cap"])
	var stage_cd_arr: PackedInt32Array = fam_idx["stage_cd_arr"] as PackedInt32Array

	var mort_base_map: Dictionary = fam_idx["mort_base_map"] as Dictionary
	var mort_realm_esc: PackedFloat64Array = fam_idx["mort_realm_esc"] as PackedFloat64Array
	var mort_tal_val: float = float(fam_idx["mort_tal_val"])
	var mort_cautious_b: float = float(fam_idx["mort_cautious_b"])
	var mort_reckless_p: float = float(fam_idx["mort_reckless_p"])
	var mort_severe_inj_p: float = float(fam_idx["mort_severe_inj_p"])
	var mort_esc_floor: float = float(fam_idx["mort_esc_floor"])
	var mort_esc_cap: float = float(fam_idx["mort_esc_cap"])
	var mort_fatal_floor: float = float(fam_idx["mort_fatal_floor"])
	var mort_fatal_cap: float = float(fam_idx["mort_fatal_cap"])
	var mort_buf_max: float = float(fam_idx["mort_buf_max"])
	var mort_cast_buf_y: float = clampf(
		mort_buf_max * (float(fam_idx["mort_end_year"]) - float(year)) / float(fam_idx["mort_span_years"]),
		0.0,
		mort_buf_max
	)

	var tie_queue_box: Array = [null]
	var duel_ratings_on: bool = false
	var duel_ratings_fast: bool = false
	var ratings_svc: RatingService = null
	var ratings_tbl: Dictionary = {}
	var r_floor_v: float = 0.4
	var r_he: float = 400.0
	var duel_has_rules: bool = false
	var duel_k: float = 1.0
	var duel_kv: float = 0.0
	var duel_min_c: float = 0.05
	var duel_max_c: float = 0.95
	if ratings_obj != null and ratings_obj.has_method("world_fight"):
		duel_ratings_on = true if not ratings_obj.has_method("enabled") else bool(ratings_obj.call("enabled"))
		if duel_ratings_on and ratings_obj is RatingService:
			ratings_svc = ratings_obj as RatingService
	var has_combat_rules: bool = gd.registry != null and gd.registry.has_file("combat_rules")
	if ratings_svc != null and has_combat_rules:
		var dcfg_r: Dictionary = gd.combat().duel
		duel_ratings_fast = true
		ratings_tbl = db.table_view(RatingService.TABLE)
		r_floor_v = float(dcfg_r.injured_power_floor)
		r_he = float(ratings_svc.knob("health_elo"))
		duel_kv = float(dcfg_r.khi_van_per_point)
		duel_min_c = float(dcfg_r.min_win_chance)
		duel_max_c = float(dcfg_r.max_win_chance)
	elif not duel_ratings_on and has_combat_rules:
		var dcfg: Dictionary = gd.combat().duel
		duel_has_rules = true
		duel_k = float(dcfg.ratio_exponent)
		duel_kv = float(dcfg.khi_van_per_point)
		duel_min_c = float(dcfg.min_win_chance)
		duel_max_c = float(dcfg.max_win_chance)
	var nat_ev_ok: bool = WorldSimBackend.is_native_available() and not db.has_event_signal_listeners()
	var ag_nat_tk: bool = db.is_agency_native_ready()
	_tick_nat = {
		"nat_ev_ok": nat_ev_ok, "events_tbl": events_tbl, "items_tbl": db.table_view("items"),
		"ev_idx": db.event_index_view() if nat_ev_ok else _EMPTY_DICT, "next_id": db.next_id_view() if nat_ev_ok else _EMPTY_DICT,
		"pslot": db.person_slots_view() if nat_ev_ok else _EMPTY_DICT,
		"trait_cat": NpcTraits.catalogue(gd) if (nat_ev_ok and gd.registry != null and gd.registry.has_file(NpcTraits.FILE)) else _EMPTY_DICT,
		"ag_nat_ok": ag_nat_tk, "db_id": db.get_instance_id() if ag_nat_tk else 0,
		"slot_recs": db.slot_records_view() if ag_nat_tk else [], "slot_ids": db.slot_ids_view() if ag_nat_tk else PackedStringArray(),
	}

	# Lazily built ONLY when w_observer_state exists and a stage duel commits.
	var has_obs_state: bool = world_tbl.has("w_observer_state")
	var obs_watchlist_built: bool = not has_obs_state
	var obs_watchlist_set: Dictionary = {}
	var obs_watchlist_nonempty: bool = false

	var seeded_count: int = 0
	var advanced_count: int = 0
	var resolved_count: int = 0
	var fallback_count: int = 0
	var soft_pivot_count: int = 0
	var duels_count: int = 0
	var deaths_count: int = 0
	var pending_ripples: Array[Dictionary] = []
	var extra_ripples_v: Variant = ctx.get("pending_ripples", null)
	if extra_ripples_v is Array:
		for raw_er in extra_ripples_v as Array:
			if raw_er is Dictionary:
				pending_ripples.append((raw_er as Dictionary).duplicate(false))

	# =========================================================================
	# PHASE 1: Stale, Dead, Possessed, Player-Courting & Timeout Cleanup FIRST
	# =========================================================================
	var surv_arcs: Array = []
	var due_idx: PackedInt32Array = PackedInt32Array()
	var due_la: Array = []
	var due_lb: Array = []
	var due_pa: Array = []
	var due_pb: Array = []
	var due_ent: PackedInt32Array = PackedInt32Array()
	var due_action: PackedByteArray = PackedByteArray()
	var conv_surv_idx: PackedInt32Array = PackedInt32Array()
	var hook_dirty_p1: Dictionary = db.hook_dirty_view()
	var claim_refresh_thresh: int = abs_season + 2

	var p1_iter: Array = active_in
	var used_nat_p1: bool = false
	if not has_player and not active_in.is_empty():
		var nat_p1: Dictionary = WorldSimBackend.arc_phase1_filter_batch({
			"active_in": active_in,
			"people_tbl": people_tbl,
			"claims": claims,
			"abs_season": abs_season,
			"stage_max_default": stage_max_default,
			"soft_pivot_s": soft_pivot_s,
			"has_player": false,
			"player_id": "",
			"do_roll_filter": true,
			"adv_pfx_h": adv_pfx_h,
			"base_adv_1": base_adv_1,
			"base_adv_2": base_adv_2,
			"base_adv_3": base_adv_3,
			"base_adv_4": base_adv_4,
			"urgency_per_s": urgency_per_s,
			"adv_floor": adv_floor,
			"adv_cap": adv_cap,
			"arc_tempo_is_default": arc_tempo_is_default,
			"arc_tempo_mult": arc_tempo_mult,
			"is_travel_wave": is_travel_wave,
			"hook_dirty": hook_dirty_p1,
		})
		if not nat_p1.is_empty():
			used_nat_p1 = true
			surv_arcs = nat_p1["surv_arcs"] as Array
			due_idx = nat_p1["due_surv_idx"] as PackedInt32Array
			due_action = nat_p1["due_action"] as PackedByteArray
			conv_surv_idx = nat_p1["conv_surv_idx"] as PackedInt32Array
			due_la = nat_p1["due_la"] as Array
			due_lb = nat_p1["due_lb"] as Array
			due_pa = nat_p1["due_pa"] as Array
			due_pb = nat_p1["due_pb"] as Array
			due_ent = nat_p1["due_ent"] as PackedInt32Array
			var fb_idxs: PackedInt32Array = nat_p1["fallback_in_idx"] as PackedInt32Array
			if fb_idxs.is_empty():
				p1_iter = []
			else:
				p1_iter = []
				for fbi in fb_idxs:
					p1_iter.append(active_in[fbi])

	for raw_arc in p1_iter:
		if not (raw_arc is Dictionary):
			continue
		var arc: Dictionary = raw_arc as Dictionary
		var roles_v: Variant = arc.get("roles", null)
		var roles: Dictionary = roles_v as Dictionary if roles_v is Dictionary else {}
		var la_v: Variant = roles.get("lead_a", "")
		var lb_v: Variant = roles.get("lead_b", "")
		var lead_a: String = la_v if la_v is String else str(la_v)
		var lead_b: String = lb_v if lb_v is String else str(lb_v)

		var pa_v: Variant = people_tbl.get(lead_a, null) if lead_a != "" else null
		var pb_v: Variant = people_tbl.get(lead_b, null) if lead_b != "" else null
		var a_alive: bool = (pa_v is Dictionary) and bool((pa_v as Dictionary).get("alive", false))
		var b_alive: bool = (pb_v is Dictionary) and bool((pb_v as Dictionary).get("alive", false))

		var fb_reason: String = ""
		var survivor_id: String = ""
		var fallen_id: String = ""
		var entered: int = abs_season
		var s_max: int = stage_max_default

		if not a_alive or not b_alive:
			fb_reason = "actor_died"
			if a_alive and not b_alive:
				survivor_id = lead_a
				fallen_id = lead_b
			elif b_alive and not a_alive:
				survivor_id = lead_b
				fallen_id = lead_a
			else:
				survivor_id = ""
				fallen_id = lead_b if lead_b != "" else lead_a
		else:
			var pa_1: Dictionary = pa_v as Dictionary
			var pb_1: Dictionary = pb_v as Dictionary
			var a_pl: bool = bool(pa_1.get("is_player", false)) or (has_player and lead_a == player_id)
			var b_pl: bool = bool(pb_1.get("is_player", false)) or (has_player and lead_b == player_id)
			if a_pl or b_pl:
				fb_reason = "actor_possessed"
				survivor_id = lead_b if a_pl else lead_a
				fallen_id = lead_a if a_pl else lead_b
			elif has_player:
				var fam_id_cv: Variant = arc.get("family", "")
				if bool(is_romance_by_fam.get(fam_id_cv if fam_id_cv is String else str(fam_id_cv), false)):
					var a_court: bool = _CastLifeEngine.is_player_courting(db, gd, lead_a, player_id, [], abs_season)
					var b_court: bool = not a_court and _CastLifeEngine.is_player_courting(db, gd, lead_b, player_id, [], abs_season)
					if a_court or b_court:
						fb_reason = "player_courting"
						survivor_id = lead_b if a_court else lead_a
						fallen_id = lead_a if a_court else lead_b
			if fb_reason == "":
				entered = int(arc.get("stage_entered_season", abs_season))
				s_max = maxi(1, int(arc.get("stage_max_seasons", stage_max_default)))
				if abs_season - entered >= s_max:
					fb_reason = "timeout"
					survivor_id = lead_a
					fallen_id = lead_b

		if fb_reason != "":
			var arc_id: String = str(arc.get("arc_id", ""))
			var fam_id: String = str(arc.get("family", ""))
			var variant: Dictionary = _lookup_variant_fast(variants_by_fam, fam_id, str(arc.get("variant_id", "")))
			var place_id: String = str(arc.get("place_id", ""))
			var cur_stage_fb: int = clampi(int(arc.get("stage", 1)), 1, 4)
			var can_pivot_climax: bool = (
				cur_stage_fb >= 2
				and ((fb_reason == "actor_died" and survivor_id != "") or fb_reason == "timeout")
			)
			if can_pivot_climax:
				var pv_item_id: String = ""
				var pv_item_name: String = ""
				if fam_id == "relic_scramble" or fam_id == "hermit_inheritance":
					var rinfo_pv: Dictionary = _resolve_arc_relic(db, arc, arc_id, fam_id, place_id, lead_a, lead_b)
					pv_item_id = str(rinfo_pv.get("item_id", ""))
					pv_item_name = str(rinfo_pv.get("item_name", ""))
				var pa_pv: Dictionary = pa_v as Dictionary if pa_v is Dictionary else {}
				var pb_pv: Dictionary = pb_v as Dictionary if pb_v is Dictionary else {}
				var pivot_place_p1: String = place_id
				if survivor_id != "":
					var sv_rec_v: Variant = people_tbl.get(survivor_id, null)
					if sv_rec_v is Dictionary:
						var sv_loc: String = str((sv_rec_v as Dictionary).get("location_id", "")).strip_edges()
						if sv_loc != "" and (places_tbl.has(sv_loc) or places_empty):
							pivot_place_p1 = sv_loc
				var pv_eid: String = _log_arc_pivot_climax_event(
					db,
					people_tbl,
					places_tbl,
					year,
					season,
					arc_id,
					fam_id,
					variant,
					fb_reason,
					survivor_id,
					fallen_id,
					lead_a,
					lead_b,
					pa_pv,
					pb_pv,
					pivot_place_p1,
					str(arc["last_event_id"] if arc.has("last_event_id") else arc.get("cause_ref", "")),
					str(title_fb_by_fam.get(fam_id, "")),
					cur_stage_fb,
					pv_item_id,
					pv_item_name
				)
				if pv_eid != "":
					event_ids.append(pv_eid)
				if a_alive:
					_mark_milestone_if_unset(db, pa_pv, lead_a)
				if b_alive:
					_mark_milestone_if_unset(db, pb_pv, lead_b)
				_record_arc_in_world_ledgers(
					db, arc, arc_id, fam_id, lead_a, lead_b, pa_pv, pb_pv, pivot_place_p1, year, season, spy, pv_eid
				)
				var pv_winner: String = survivor_id if (fb_reason == "actor_died" and survivor_id != "") else ""
				var pv_loser: String = fallen_id if (fb_reason == "actor_died" and fallen_id != "") else ""
				_record_arc_memories_and_drift(
					db, gd, fam_id, 4, pv_winner != "", false, fb_reason == "actor_died", pv_winner, pv_loser,
					lead_a, lead_b, pa_pv, pb_pv, pivot_place_p1, pv_eid, year, season, abs_season, arc, pv_item_id, pv_item_name
				)
				_release_pair_claims(claims, arc_id, lead_a, lead_b)
				_clear_agent_arc_id_rec(db, pa_v, lead_a, arc_id)
				_clear_agent_arc_id_rec(db, pb_v, lead_b, arc_id)
				if a_alive:
					_reset_agent_life_beat_rec(db, pa_v, lead_a, abs_season)
				if b_alive:
					_reset_agent_life_beat_rec(db, pb_v, lead_b, abs_season)
				if lead_a != "" and lead_b != "":
					var exp_pv: int = abs_season + pair_cd
					pair_cooldowns[_pair_key(lead_a, lead_b)] = exp_pv
					if min_pcd <= 0 or exp_pv < min_pcd:
						min_pcd = exp_pv
				_push_recent_closed(recent_closed, arc_id, closed_cap)
				if survivor_id != "" and fb_reason == "actor_died":
					if rip_pfx_h < 0:
						rip_pfx_h = RngUtils.stable_hash("arc_rip:%s:%d:" % [seed_str, abs_season])
					_maybe_queue_fallback_ripple(
						pending_ripples, variant, fb_reason, survivor_id, pivot_place_p1, pv_eid if pv_eid != "" else arc_id,
						seed_str, abs_season, arc_id, local_rng, rip_pfx_h
					)
				resolved_count += 1
				continue

			_release_pair_claims(claims, arc_id, lead_a, lead_b)
			_clear_agent_arc_id_rec(db, pa_v, lead_a, arc_id)
			_clear_agent_arc_id_rec(db, pb_v, lead_b, arc_id)
			if lead_a != "" and lead_b != "":
				var exp_fb: int = abs_season + pair_cd
				pair_cooldowns[_pair_key(lead_a, lead_b)] = exp_fb
				if min_pcd <= 0 or exp_fb < min_pcd:
					min_pcd = exp_fb
			_push_recent_closed(recent_closed, arc_id, closed_cap)
			var fb_eid: String = _log_arc_fallback_event(
				db,
				people_tbl,
				places_tbl,
				year,
				season,
				arc_id,
				fam_id,
				variant,
				fb_reason,
				survivor_id,
				fallen_id,
				lead_a,
				lead_b,
				place_id,
				str(arc["last_event_id"] if arc.has("last_event_id") else arc.get("cause_ref", "")),
				str(title_fb_by_fam.get(fam_id, "")),
				cur_stage_fb
			)
			if fb_eid != "":
				event_ids.append(fb_eid)
			if survivor_id != "" and fb_reason == "actor_died":
				if rip_pfx_h < 0:
					rip_pfx_h = RngUtils.stable_hash("arc_rip:%s:%d:" % [seed_str, abs_season])
				_maybe_queue_fallback_ripple(
					pending_ripples, variant, fb_reason, survivor_id, place_id, fb_eid if fb_eid != "" else arc_id,
					seed_str, abs_season, arc_id, local_rng, rip_pfx_h
				)
			fallback_count += 1
			continue

		# Keep actor_claims window fresh while arc remains STAGE_ACTIVE.
		var ce_a: Variant = claims.get(lead_a, null)
		if ce_a is Dictionary and int((ce_a as Dictionary).get("until_season", -1)) < claim_refresh_thresh:
			var dca: Dictionary = ce_a as Dictionary
			if dca.get("owner", "") == "arc" and dca.get("ref_id", "") == arc.get("arc_id", ""):
				dca["until_season"] = abs_season + s_max + 2
		var ce_b: Variant = claims.get(lead_b, null)
		if ce_b is Dictionary and int((ce_b as Dictionary).get("until_season", -1)) < claim_refresh_thresh:
			var dcb: Dictionary = ce_b as Dictionary
			if dcb.get("owner", "") == "arc" and dcb.get("ref_id", "") == arc.get("arc_id", ""):
				dcb["until_season"] = abs_season + s_max + 2

		var surv_i: int = surv_arcs.size()
		surv_arcs.append(arc)
		if abs_season >= int(arc.get("next_eligible_season", entered)) or bool(arc.get("stage1_pending", false)):
			due_idx.append(surv_i)
			due_la.append(lead_a)
			due_lb.append(lead_b)
			due_pa.append(pa_v)
			due_pb.append(pb_v)
			due_ent.append(entered)

	# =========================================================================
	# PHASE 2: Advance Due Stages (Canonical `arc_id` Order, Formula G & D)
	# =========================================================================
	var closed_in_p2: int = 0
	var use_nat_act: bool = used_nat_p1 and due_action.size() == due_idx.size()
	for di in due_idx.size():
		var s_idx: int = due_idx[di]
		var arc: Dictionary = surv_arcs[s_idx] as Dictionary
		var entered_s: int = due_ent[di]
		var cur_stage: int = clampi(int(arc.get("stage", 1)), 1, 4)
		var lead_a: String = due_la[di] as String
		var lead_b: String = due_lb[di] as String
		var pa: Dictionary = due_pa[di] as Dictionary
		var pb: Dictionary = due_pb[di] as Dictionary
		var nat_act: int = due_action[di] if use_nat_act else 0

		var aid_v: Variant = arc.get("arc_id", "")
		var arc_id: String = aid_v if aid_v is String else str(aid_v)
		var pl_v_a: Variant = arc.get("place_id", "")
		var place_id: String = pl_v_a if pl_v_a is String else str(pl_v_a)

		# Drain any legacy save arc that was persisted in the old Stage-4 `climax_committed` limbo
		# without emitting a duplicate `s4_headline_key` event.
		if (nat_act == 1) or (nat_act == 0 and cur_stage >= 4 and bool(arc.get("climax_committed", false))):
			var fleg_v: Variant = arc.get("family", "")
			var fam_id_leg: String = fleg_v if fleg_v is String else str(fleg_v)
			var vleg_v: Variant = arc.get("variant_id", "")
			var vid_leg: String = vleg_v if vleg_v is String else str(vleg_v)
			var var_leg: Dictionary = _lookup_variant_fast(variants_by_fam, fam_id_leg, vid_leg)
			var res_vid_leg: String = vid_leg if (vid_leg != "" and variant_meta_by_vid.has(vid_leg)) else str(var_leg.get("id", ""))
			var vmeta_leg: Dictionary = variant_meta_by_vid.get(res_vid_leg, {}) as Dictionary
			var leg_eid: String = str(arc["last_event_id"] if arc.has("last_event_id") else arc.get("cause_ref", ""))
			_mark_milestone_if_unset(db, pa, lead_a)
			_mark_milestone_if_unset(db, pb, lead_b)
			_record_arc_in_world_ledgers(db, arc, arc_id, fam_id_leg, lead_a, lead_b, pa, pb, place_id, year, season, spy, leg_eid)
			_release_pair_claims(claims, arc_id, lead_a, lead_b)
			_clear_agent_arc_id_rec(db, pa, lead_a, arc_id)
			_clear_agent_arc_id_rec(db, pb, lead_b, arc_id)
			var exp_leg: int = abs_season + pair_cd
			pair_cooldowns[_pair_key(lead_a, lead_b)] = exp_leg
			if min_pcd <= 0 or exp_leg < min_pcd:
				min_pcd = exp_leg
			_push_recent_closed(recent_closed, arc_id, closed_cap)
			var r4_ch: float = float(vmeta_leg.get("s4_ripple_chance", 0.0))
			if r4_ch > 0.0:
				var r4_fam: String = str(vmeta_leg.get("s4_ripple_family", ""))
				if r4_fam != "":
					if rip_pfx_h < 0:
						rip_pfx_h = RngUtils.stable_hash("arc_rip:%s:%d:" % [seed_str, abs_season])
					local_rng.seed = RngUtils.stable_hash_continue(rip_pfx_h, arc_id + ":stage")
					if local_rng.randf() < r4_ch:
						pending_ripples.append(
							{"family": r4_fam, "primary_pid": lead_a, "place_id": place_id, "cause_ref": leg_eid if leg_eid != "" else arc_id}
						)
			resolved_count += 1
			surv_arcs[s_idx] = null
			closed_in_p2 += 1
			continue

		# Strict co-location precondition for seasons 0..(soft_pivot_s - 1); at seasons_in_stage >=
		# stage_soft_pivot_season (default 10), execute Season-10 Soft-Pivot Local Resolution at the
		# lead's current location_id rather than stalling cold until stage_max_seasons = 16 (#51 Rule 5, Formula G).
		var loc_a_v: Variant = pa.get("location_id", "")
		var loc_b_v: Variant = pb.get("location_id", "")
		var loc_a: String = loc_a_v if loc_a_v is String else str(loc_a_v).strip_edges()
		var loc_b: String = loc_b_v if loc_b_v is String else str(loc_b_v).strip_edges()
		var seasons_in_cur: int = maxi(0, abs_season - entered_s)
		var do_soft_pivot: bool = nat_act == 2
		if nat_act == 0:
			if loc_a == "" or loc_a != loc_b or _has_active_travel(pa) or _has_active_travel(pb):
				if seasons_in_cur < soft_pivot_s:
					continue
				var base_p_sp: float = base_adv_1 if cur_stage == 1 else (base_adv_2 if cur_stage == 2 else (base_adv_3 if cur_stage == 3 else base_adv_4))
				var raw_p_sp: float = base_p_sp + urgency_per_s * float(seasons_in_cur)
				var p_adv_sp: float = (
					clampf(raw_p_sp, adv_floor, adv_cap)
					if arc_tempo_is_default
					else clampf(raw_p_sp * arc_tempo_mult, 0.0, 0.95)
				)
				if p_adv_sp <= 0.0:
					continue
				local_rng.seed = RngUtils.stable_hash_continue(adv_pfx_h, arc_id + ":pivot:" + str(cur_stage))
				if local_rng.randf() >= p_adv_sp:
					continue
				do_soft_pivot = true
		if do_soft_pivot:
			var pivot_place: String = (
				loc_a if (loc_a != "" and (places_empty or places_tbl.has(loc_a)))
				else (loc_b if (loc_b != "" and (places_empty or places_tbl.has(loc_b))) else place_id)
			)
			var fsp_v: Variant = arc.get("family", "")
			var fam_id_sp: String = fsp_v if fsp_v is String else str(fsp_v)
			var vsp_v: Variant = arc.get("variant_id", "")
			var vid_sp: String = vsp_v if vsp_v is String else str(vsp_v)
			var var_sp: Dictionary = _lookup_variant_fast(variants_by_fam, fam_id_sp, vid_sp)
			var outcome_sp: String = _soft_pivot_outcome_tag(fam_id_sp)
			var sp_cause: String = str(arc["last_event_id"] if arc.has("last_event_id") else arc.get("cause_ref", ""))
			var sp_title_fb: String = str(title_fb_by_fam.get(fam_id_sp, ""))
			var sp_item_id: String = ""
			var sp_item_name: String = ""
			if fam_id_sp == "relic_scramble" or fam_id_sp == "hermit_inheritance":
				var rinfo_sp: Dictionary = _resolve_arc_relic(db, arc, arc_id, fam_id_sp, pivot_place, lead_a, lead_b)
				sp_item_id = str(rinfo_sp.get("item_id", ""))
				sp_item_name = str(rinfo_sp.get("item_name", ""))
			var sp_eid: String
			if cur_stage >= 2:
				sp_eid = _log_arc_pivot_climax_event(
					db, people_tbl, places_tbl, year, season, arc_id, fam_id_sp, var_sp, "soft_pivot",
					lead_a, lead_b, lead_a, lead_b, pa, pb, pivot_place, sp_cause, sp_title_fb,
					cur_stage, sp_item_id, sp_item_name, outcome_sp
				)
			else:
				sp_eid = _log_arc_fallback_event(
					db, people_tbl, places_tbl, year, season, arc_id, fam_id_sp, var_sp, "soft_pivot",
					lead_a, lead_b, lead_a, lead_b, pivot_place, sp_cause, sp_title_fb, cur_stage, outcome_sp
				)
			if sp_eid != "":
				event_ids.append(sp_eid)
			if cur_stage >= 2:
				_mark_milestone_if_unset(db, pa, lead_a)
				_mark_milestone_if_unset(db, pb, lead_b)
				_record_arc_in_world_ledgers(
					db, arc, arc_id, fam_id_sp, lead_a, lead_b, pa, pb, pivot_place, year, season, spy, sp_eid
				)
				_record_arc_memories_and_drift(
					db, gd, fam_id_sp, 4, false, false, false, "", "", lead_a, lead_b, pa, pb, pivot_place, sp_eid, year, season, abs_season, arc, sp_item_id, sp_item_name
				)
				var pa_sp_ref: Variant = people_tbl.get(lead_a, null)
				if pa_sp_ref is Dictionary:
					pa = pa_sp_ref as Dictionary
				var pb_sp_ref: Variant = people_tbl.get(lead_b, null)
				if pb_sp_ref is Dictionary:
					pb = pb_sp_ref as Dictionary
			_release_pair_claims(claims, arc_id, lead_a, lead_b)
			_clear_agent_arc_id_rec(db, pa, lead_a, arc_id)
			_clear_agent_arc_id_rec(db, pb, lead_b, arc_id)
			_reset_agent_life_beat_rec(db, pa, lead_a, abs_season)
			_reset_agent_life_beat_rec(db, pb, lead_b, abs_season)
			if lead_a != "" and lead_b != "":
				var exp_sp: int = abs_season + pair_cd
				pair_cooldowns[_pair_key(lead_a, lead_b)] = exp_sp
				if min_pcd <= 0 or exp_sp < min_pcd:
					min_pcd = exp_sp
			_push_recent_closed(recent_closed, arc_id, closed_cap)
			soft_pivot_count += 1
			if cur_stage >= 2:
				resolved_count += 1
			else:
				fallback_count += 1
			surv_arcs[s_idx] = null
			closed_in_p2 += 1
			continue

		# Deferred Stage-1 opening beat (P1-A): once converging leads actually meet settled at the
		# same place, sync `arc["place_id"]`, clear `stage1_pending`, log the Stage-1 beat, apply
		# the Stage-1 tie, and reset `stage_entered_season = abs_season` (`seasons_in_stage = 0`).
		if (nat_act == 3) or (nat_act == 0 and cur_stage == 1 and bool(arc.get("stage1_pending", false))):
			if loc_a != "" and loc_a == loc_b and loc_a != place_id and (places_empty or places_tbl.has(loc_a)):
				arc["place_id"] = loc_a
				place_id = loc_a
			arc.erase("stage1_pending")
			var fam_id_s1_v: Variant = arc.get("family", "")
			var fam_id_s1: String = fam_id_s1_v if fam_id_s1_v is String else str(fam_id_s1_v)
			var vid_s1_v: Variant = arc.get("variant_id", "")
			var vid_s1: String = vid_s1_v if vid_s1_v is String else str(vid_s1_v)
			var var_s1: Dictionary = _lookup_variant_fast(variants_by_fam, fam_id_s1, vid_s1)
			var res_vid_s1: String = vid_s1 if (vid_s1 != "" and variant_meta_by_vid.has(vid_s1)) else str(var_s1.get("id", ""))
			var vmeta_s1: Dictionary = variant_meta_by_vid.get(res_vid_s1, {}) as Dictionary
			var title_fb_s1: String = str(title_fb_by_fam.get(fam_id_s1, ""))
			var smeta1_map_v: Variant = stage_meta_by_vid.get(res_vid_s1, null)
			var smeta1: Dictionary
			if smeta1_map_v is Dictionary and (smeta1_map_v as Dictionary).has(1):
				smeta1 = (smeta1_map_v as Dictionary)[1] as Dictionary
			else:
				var fb_sd1: Dictionary = _lookup_stage_fast(stages_by_vid, var_s1, 1)
				smeta1 = _build_stage_meta(fb_sd1, 1, str(fam_idx["default_lethal_by_fam"].get(fam_id_s1, "duel")), stage_cd_arr)
			var s1_cd: int = smeta1["cooldown"] as int
			var s1_tie: String = smeta1["tie_effect"] as String
			var s1_ev_type: String = smeta1["ev_type"] as String
			var s1_cause: String = str(arc.get("cause_ref", ""))
			var s1_item_id: String = ""
			var s1_item_name: String = ""
			if fam_id_s1 == "relic_scramble" or fam_id_s1 == "hermit_inheritance":
				var rinfo_s1: Dictionary = _resolve_arc_relic(db, arc, arc_id, fam_id_s1, place_id, lead_a, lead_b)
				s1_item_id = str(rinfo_s1.get("item_id", ""))
				s1_item_name = str(rinfo_s1.get("item_name", ""))
			var s1_eid: String = _log_arc_stage_event_fast(
				db, places_tbl, year, season, arc_id, fam_id_s1, res_vid_s1, str(vmeta_s1.get("title_key", "")),
				smeta1, s1_ev_type, 1, lead_a, lead_b, pa, pb, place_id, s1_cause, title_fb_s1,
				false, "", "", false, 0.5, 0.0, false, false, s1_item_id, s1_item_name
			)
			if s1_eid != "":
				event_ids.append(s1_eid)
				arc["last_event_id"] = s1_eid
			if s1_tie != "" and ties_on:
				_apply_stage_tie_effect(db, gd, people_tbl, sects_tbl, s1_tie, lead_a, lead_b, s1_eid, abs_season, player_id, tie_queue_box, pa, pb)
			_reset_agent_life_beat_rec(db, pa, lead_a, abs_season)
			_reset_agent_life_beat_rec(db, pb, lead_b, abs_season)
			arc["stage_entered_season"] = abs_season
			arc["next_eligible_season"] = abs_season + s1_cd
			continue

		# Inline exact Formula G p_advance (zero Dictionary alloc on non-advancing arcs).
		# When C++ pre-verified `nat_act == 4`, re-seed `local_rng` and consume the single advance roll
		# so downstream `world_fight` / `fatal_roll` draws remain 100% bit-identical.
		if nat_act == 4:
			if arc_id.length() == 10 and arc_id.begins_with("arc_"):
				var aid_n4: int = arc_id.to_int()
				var h_mix4: int = ((adv_pfx_h ^ aid_n4) * 16777619) & 0xFFFFFFFF
				local_rng.seed = ((h_mix4 ^ cur_stage) * 16777619) & 0xFFFFFFFF
			else:
				local_rng.seed = RngUtils.stable_hash_continue(adv_pfx_h, arc_id + ":" + str(cur_stage))
			local_rng.randf()
		else:
			var base_p: float = base_adv_1 if cur_stage == 1 else (base_adv_2 if cur_stage == 2 else (base_adv_3 if cur_stage == 3 else base_adv_4))
			var raw_p_adv: float = base_p + urgency_per_s * float(seasons_in_cur)
			var p_adv: float = (
				clampf(raw_p_adv, adv_floor, adv_cap)
				if arc_tempo_is_default
				else clampf(raw_p_adv * arc_tempo_mult, 0.0, 0.95)
			)
			if p_adv <= 0.0:
				continue

			if arc_id.length() == 10 and arc_id.begins_with("arc_"):
				var aid_n: int = arc_id.to_int()
				var h_mix: int = ((adv_pfx_h ^ aid_n) * 16777619) & 0xFFFFFFFF
				local_rng.seed = ((h_mix ^ cur_stage) * 16777619) & 0xFFFFFFFF
			else:
				local_rng.seed = RngUtils.stable_hash_continue(adv_pfx_h, arc_id + ":" + str(cur_stage))
			if local_rng.randf() >= p_adv:
				continue

		# Sync `arc["place_id"]` to actual co-location place before logging so "At {place}" is always truthful.
		if loc_a != "" and loc_a == loc_b and loc_a != place_id and places_tbl.has(loc_a):
			arc["place_id"] = loc_a
			place_id = loc_a

		var fam_id_v: Variant = arc.get("family", "")
		var fam_id: String = fam_id_v if fam_id_v is String else str(fam_id_v)
		var vid_v: Variant = arc.get("variant_id", "")
		var variant_id_s: String = vid_v if vid_v is String else str(vid_v)
		var variant: Dictionary = _lookup_variant_fast(variants_by_fam, fam_id, variant_id_s)
		var resolved_vid: String = variant_id_s if (variant_id_s != "" and variant_meta_by_vid.has(variant_id_s)) else str(variant.get("id", ""))
		var vmeta: Dictionary = variant_meta_by_vid.get(resolved_vid, {}) as Dictionary
		var title_fb_s: String = str(title_fb_by_fam.get(fam_id, ""))

		advanced_count += 1

		# Determine target beat stage:
		# - cur_stage 1 -> beat 2, 2 -> beat 3, 3 -> beat 4 (climax & single-step RESOLVED)
		# - cur_stage 4 (manual test fixture seeded directly at stage 4) -> beat 4 (climax & single-step RESOLVED)
		var target_stage: int = mini(4, cur_stage + 1) if cur_stage < 4 else 4
		var smeta_map_v: Variant = stage_meta_by_vid.get(resolved_vid, null)
		var smeta: Dictionary
		if smeta_map_v is Dictionary and (smeta_map_v as Dictionary).has(target_stage):
			smeta = (smeta_map_v as Dictionary)[target_stage] as Dictionary
		else:
			var fallback_sd: Dictionary = _lookup_stage_fast(stages_by_vid, variant, target_stage)
			smeta = _build_stage_meta(fallback_sd, target_stage, str(fam_idx["default_lethal_by_fam"].get(fam_id, "duel")), stage_cd_arr)

		var ev_type: String = smeta["ev_type"] as String
		var has_duel: bool = smeta["has_duel"] as bool
		var is_nonlethal_spar: bool = smeta["is_nonlethal_spar"] as bool
		var lethal_cause: String = smeta["lethal_cause"] as String
		var tie_eff: String = smeta["tie_effect"] as String
		var cause_ref: String = str(arc["last_event_id"] if arc.has("last_event_id") else arc.get("cause_ref", ""))

		var is_lethal: bool = false
		var winner_id: String = ""
		var loser_id: String = ""
		var chance_a: float = 0.5
		var roll_v: float = 0.0
		var is_upset: bool = false
		var talisman_saved: bool = false
		if has_duel:
			duels_count += 1
			var a_won: bool
			if duel_ratings_fast:
				var raw_c: float = ratings_svc.world_fight_chance_fast(
					pa, pb, ratings_tbl, r_floor_v, r_he, duel_kv, duel_min_c, duel_max_c
				)
				roll_v = local_rng.randf()
				a_won = roll_v < raw_c
				chance_a = clampf(raw_c, 0.0, 1.0)
			elif duel_ratings_on:
				var duel_res: Dictionary = (
					(ratings_obj as RatingService).world_fight(pa, pb, local_rng)
					if ratings_obj is RatingService
					else ratings_obj.call("world_fight", pa, pb, local_rng) as Dictionary
				)
				a_won = bool(duel_res.get("win", true))
				chance_a = clampf(float(duel_res.get("chance", 0.5)), 0.0, 1.0)
				roll_v = float(duel_res.get("roll", 0.0))
			elif duel_has_rules:
				var tp_a: Variant = pa.get("thien_phu", null)
				var tp_b: Variant = pb.get("thien_phu", null)
				var kv_a: float = float((tp_a as Dictionary).get("khi_van", 50.0)) if tp_a is Dictionary else 50.0
				var kv_b: float = float((tp_b as Dictionary).get("khi_van", 50.0)) if tp_b is Dictionary else 50.0
				var pa_pow: float = pow(maxf(float(pa.get("power", 1.0)), 1.0), duel_k)
				var pb_pow: float = pow(maxf(float(pb.get("power", 1.0)), 1.0), duel_k)
				chance_a = clampf(
					pa_pow / (pa_pow + pb_pow) + (kv_a - kv_b) * duel_kv,
					duel_min_c,
					duel_max_c
				)
				roll_v = local_rng.randf()
				a_won = roll_v < chance_a
			else:
				var pa_pf: float = maxf(1.0, float(pa.get("power", 1.0)))
				var pb_pf: float = maxf(1.0, float(pb.get("power", 1.0)))
				chance_a = clampf(pa_pf / (pa_pf + pb_pf), 0.05, 0.95)
				roll_v = local_rng.randf()
				a_won = roll_v < chance_a

			winner_id = lead_a if a_won else lead_b
			loser_id = lead_b if a_won else lead_a
			var loser_rec: Dictionary = pb if a_won else pa
			var winner_pre_chance: float = chance_a if a_won else (1.0 - chance_a)
			is_upset = winner_pre_chance < upset_threshold

			if not is_nonlethal_spar and not bool(loser_rec.get("is_player", false)) and not _AgencyGuards.is_protected_bond_pair_for_kill(db, pa, pb, lead_a, lead_b, tie_queue_box):
				var p_fatal_base: float = _eval_p_fatal_direct(
					loser_rec, lethal_cause, false,
					mort_base_map, mort_realm_esc, mort_tal_val, mort_cautious_b, mort_reckless_p,
					mort_severe_inj_p, mort_cast_buf_y, mort_esc_floor, mort_esc_cap, mort_fatal_floor, mort_fatal_cap
				)
				if not mort_is_default:
					p_fatal_base = clampf(p_fatal_base * mort_mult, 0.0, 0.95)
				var fatal_roll: float = local_rng.randf()
				if fatal_roll < p_fatal_base:
					var tal_item: Dictionary = _find_escape_or_shield_talisman(db, loser_id)
					if not tal_item.is_empty():
						var p_fatal_tal: float = _eval_p_fatal_direct(
							loser_rec, lethal_cause, true,
							mort_base_map, mort_realm_esc, mort_tal_val, mort_cautious_b, mort_reckless_p,
							mort_severe_inj_p, mort_cast_buf_y, mort_esc_floor, mort_esc_cap, mort_fatal_floor, mort_fatal_cap
						)
						if not mort_is_default:
							p_fatal_tal = clampf(p_fatal_tal * mort_mult, 0.0, 0.95)
						is_lethal = fatal_roll < p_fatal_tal
						if not is_lethal:
							talisman_saved = true
							_consume_one_talisman(db, tal_item)
					else:
						is_lethal = true

			if is_upset:
				if not promoted_seen.has(winner_id):
					promoted_seen[winner_id] = true
					promoted_pids.append(winner_id)
				_mark_milestone_if_unset(db, pa if a_won else pb, winner_id, true)

		var stg_item_id: String = ""
		var stg_item_name: String = ""
		if fam_id == "relic_scramble" or fam_id == "hermit_inheritance":
			var rinfo_stg: Dictionary = _resolve_arc_relic(db, arc, arc_id, fam_id, place_id, lead_a, lead_b)
			stg_item_id = str(rinfo_stg.get("item_id", ""))
			stg_item_name = str(rinfo_stg.get("item_name", ""))
		var is_lethal_mid_climax: bool = is_lethal and target_stage >= 2 and target_stage < 4
		var eff_ev_type: String = "arc_climax" if is_lethal_mid_climax else ev_type

		# Commit stage chronicle event first (so cause_ref exists for replay, death & WorldLedgers).
		var stage_eid: String = _log_arc_stage_event_fast(
			db, places_tbl, year, season, arc_id, fam_id, resolved_vid, str(vmeta.get("title_key", "")),
			smeta, eff_ev_type, target_stage, lead_a, lead_b, pa, pb, place_id, cause_ref, title_fb_s,
			has_duel, winner_id, loser_id, is_lethal, chance_a, roll_v, is_upset, talisman_saved,
			stg_item_id, stg_item_name, is_lethal_mid_climax
		)
		if stage_eid != "":
			event_ids.append(stage_eid)

		# Post-commit, pre-settlement spectator replay capture strictly for watched duelists (#50).
		if has_duel:
			if not obs_watchlist_built:
				obs_watchlist_set = _collect_obs_watchlist_set(db)
				obs_watchlist_nonempty = not obs_watchlist_set.is_empty()
				obs_watchlist_built = true
			var pa_watched: bool = bool(pa.get("observer_watched", false)) or (obs_watchlist_nonempty and obs_watchlist_set.has(lead_a))
			var pb_watched: bool = bool(pb.get("observer_watched", false)) or (obs_watchlist_nonempty and obs_watchlist_set.has(lead_b))
			if pa_watched or pb_watched:
				_capture_replay_pre_settlement(
					gd, db, ticker_obj, pa, pb, place_id, year, season, winner_id, is_lethal, chance_a, roll_v, seed_str, stage_eid
				)

		# Single death settlement via WorldTicker.npc_death() (AC-NA-09; MoneyLedger conserved).
		var arc_cause_key: String = str(cause_key_by_fam[fam_id]) if cause_key_by_fam.has(fam_id) else _arc_family_cause_key(fam_id)
		if stage_eid != "":
			var stg_ev_v: Variant = events_tbl.get(stage_eid, null)
			if stg_ev_v is Dictionary:
				var stg_ev_ck: Dictionary = stg_ev_v as Dictionary
				var sd_ck: Dictionary = stg_ev_ck.get("data", {}) as Dictionary if stg_ev_ck.get("data") is Dictionary else {}
				sd_ck["cause_key"] = arc_cause_key
				sd_ck["cause_kind"] = arc_cause_key
				if sd_ck.get("prose") is Dictionary and (sd_ck["prose"] as Dictionary).get("slots") is Dictionary:
					var s_sl: Dictionary = (sd_ck["prose"] as Dictionary)["slots"] as Dictionary
					if s_sl.get("cause_key") != arc_cause_key:
						s_sl["cause_key"] = arc_cause_key
					if s_sl.get("cause_kind") != arc_cause_key:
						s_sl["cause_kind"] = arc_cause_key
				stg_ev_ck["data"] = sd_ck
		if is_lethal and loser_id != "":
			deaths_count += 1
			_TravelResolver.clear_travel(db, loser_id)
			var death_eids: Array = _settle_arc_duel_death(
				db, people_tbl, places_tbl, ticker_obj, year, season, place_id, winner_id, loser_id, stage_eid, ties_on, money_obj, arc_cause_key, arc_id, fam_id
			)
			for deid in death_eids:
				event_ids.append(str(deid))
			_mark_milestone_if_unset(db, pa if winner_id == lead_a else pb, winner_id)

		# Queue stage tie effect (only if both leads survived).
		var tied_dao_lu: bool = false
		if not is_lethal and tie_eff != "" and ties_on:
			var tie_applied: bool = _apply_stage_tie_effect(db, gd, people_tbl, sects_tbl, tie_eff, lead_a, lead_b, stage_eid, abs_season, player_id, tie_queue_box, pa, pb)
			if tie_eff == "dao_lu" and tie_applied:
				tied_dao_lu = true
			elif tie_eff == "break_tie" and tie_applied:
				arc["betrayal_tie_ended"] = true
				var pin_bt_v: Variant = db.tie_between(lead_a, lead_b).get("pin", null)
				var pin_bt_d: Dictionary = pin_bt_v as Dictionary if pin_bt_v is Dictionary else _EMPTY_DICT
				if fam_id == "mentor_betrayal" or pin_bt_d.has("su_do") or pin_bt_d.has("ket_nghia") or pin_bt_d.has("dao_lu") or pin_bt_d.has("ally"):
					for side_l in [[lead_a, pa, lead_b, pb, "betrayed_by_disciple" if fam_id == "mentor_betrayal" else "betrayed"], [lead_b, pb, lead_a, pa, "renounced_master" if fam_id == "mentor_betrayal" else "betrayal"]]:
						if _NpcMemories.is_life_ledger_eligible(side_l[1] as Dictionary):
							_NpcMemories.append_life_ledger(db, str(side_l[0]), {"y": year, "sn": season, "kind": "betrayal", "detail": str(side_l[4]), "other_id": str(side_l[2]), "other_name": str((side_l[3] as Dictionary).get("name", side_l[2])), "place_id": place_id, "sect_id": str((side_l[1] as Dictionary).get("sect_id", "")), "ev_id": stage_eid})

		# Record structured memories & bounded trait evolution on climaxes, betrayals, relic claims, and duels.
		var mem_stage_num: int = 4 if is_lethal_mid_climax else target_stage
		_record_arc_memories_and_drift(
			db, gd, fam_id, mem_stage_num, has_duel, is_upset, is_lethal, winner_id, loser_id,
			lead_a, lead_b, pa, pb, place_id, stage_eid, year, season, abs_season, arc, stg_item_id, stg_item_name, tied_dao_lu
		)
		var pa_ref: Variant = people_tbl.get(lead_a, null)
		if pa_ref is Dictionary:
			pa = pa_ref as Dictionary
		var pb_ref: Variant = people_tbl.get(lead_b, null)
		if pb_ref is Dictionary:
			pb = pb_ref as Dictionary

		# State transition after stage execution:
		# - Any Stage-4 climax (lethal OR non-lethal) OR lethal Stage-2/3 duel climax resolves cleanly
		#   to `RESOLVED` in ONE step, recording the milestone in `WorldLedgers` and releasing claims.
		# - Mid-arc non-lethal beat advances to `target_stage` (`2` or `3`).
		if target_stage >= 4 or is_lethal_mid_climax:
			if not is_lethal:
				_mark_milestone_if_unset(db, pa, lead_a)
				_mark_milestone_if_unset(db, pb, lead_b)
			_record_arc_in_world_ledgers(
				db, arc, arc_id, fam_id, lead_a, lead_b, pa, pb, place_id, year, season, spy, stage_eid
			)
			_release_pair_claims(claims, arc_id, lead_a, lead_b)
			_clear_agent_arc_id_rec(db, pa, lead_a, arc_id)
			_clear_agent_arc_id_rec(db, pb, lead_b, arc_id)
			if not is_lethal or winner_id == lead_a:
				_reset_agent_life_beat_rec(db, pa, lead_a, abs_season)
			if not is_lethal or winner_id == lead_b:
				_reset_agent_life_beat_rec(db, pb, lead_b, abs_season)
			var exp_r4: int = abs_season + pair_cd
			pair_cooldowns[_pair_key(lead_a, lead_b)] = exp_r4
			if min_pcd <= 0 or exp_r4 < min_pcd:
				min_pcd = exp_r4
			_push_recent_closed(recent_closed, arc_id, closed_cap)
			if is_lethal_mid_climax:
				if rip_pfx_h < 0:
					rip_pfx_h = RngUtils.stable_hash("arc_rip:%s:%d:" % [seed_str, abs_season])
				_maybe_queue_fallback_ripple(
					pending_ripples, variant, "actor_died", winner_id, place_id, stage_eid if stage_eid != "" else arc_id,
					seed_str, abs_season, arc_id, local_rng, rip_pfx_h
				)
			else:
				var r_ch_4: float = smeta["ripple_chance"] as float
				if r_ch_4 > 0.0:
					var r_fam_4: String = smeta["ripple_family"] as String
					if r_fam_4 != "":
						if rip_pfx_h < 0:
							rip_pfx_h = RngUtils.stable_hash("arc_rip:%s:%d:" % [seed_str, abs_season])
						local_rng.seed = RngUtils.stable_hash_continue(rip_pfx_h, arc_id + ":stage")
						if local_rng.randf() < r_ch_4:
							var rip_primary: String = winner_id if (is_lethal and winner_id != "") else lead_a
							pending_ripples.append(
								{"family": r_fam_4, "primary_pid": rip_primary, "place_id": place_id, "cause_ref": stage_eid if stage_eid != "" else arc_id}
							)
			resolved_count += 1
			surv_arcs[s_idx] = null
			closed_in_p2 += 1
		elif is_lethal:
			_release_pair_claims(claims, arc_id, lead_a, lead_b)
			_clear_agent_arc_id_rec(db, pa, lead_a, arc_id)
			_clear_agent_arc_id_rec(db, pb, lead_b, arc_id)
			if winner_id == lead_a:
				_reset_agent_life_beat_rec(db, pa, lead_a, abs_season)
			elif winner_id == lead_b:
				_reset_agent_life_beat_rec(db, pb, lead_b, abs_season)
			var exp_l: int = abs_season + pair_cd
			pair_cooldowns[_pair_key(lead_a, lead_b)] = exp_l
			if min_pcd <= 0 or exp_l < min_pcd:
				min_pcd = exp_l
			_push_recent_closed(recent_closed, arc_id, closed_cap)
			fallback_count += 1
			var mid_fb_eid: String = _log_arc_fallback_event(
				db,
				people_tbl,
				places_tbl,
				year,
				season,
				arc_id,
				fam_id,
				variant,
				"actor_died",
				winner_id,
				loser_id,
				lead_a,
				lead_b,
				place_id,
				stage_eid,
				title_fb_s,
				target_stage
			)
			if mid_fb_eid != "":
				event_ids.append(mid_fb_eid)
			if rip_pfx_h < 0:
				rip_pfx_h = RngUtils.stable_hash("arc_rip:%s:%d:" % [seed_str, abs_season])
			_maybe_queue_fallback_ripple(
				pending_ripples, variant, "actor_died", winner_id, place_id, mid_fb_eid if mid_fb_eid != "" else stage_eid,
				seed_str, abs_season, arc_id, local_rng, rip_pfx_h
			)
			surv_arcs[s_idx] = null
			closed_in_p2 += 1
		else:
			var next_cd: int = smeta["cooldown"] as int
			arc["stage"] = target_stage
			arc["stage_entered_season"] = abs_season
			arc["next_eligible_season"] = abs_season + next_cd
			if stage_eid != "":
				arc["last_event_id"] = stage_eid
			_reset_agent_life_beat_rec(db, pa, lead_a, abs_season)
			_reset_agent_life_beat_rec(db, pb, lead_b, abs_season)

	var next_active: Array
	if closed_in_p2 == 0:
		next_active = surv_arcs
	else:
		next_active = []
		for sa in surv_arcs:
			if sa != null:
				next_active.append(sa)

	# Active arc-lead convergence dispatch: every season, dispatch distant non-traveling leads toward
	# their arc locus (`pursue_arc`), and on Spring waves relocate freshly-entered pre-climax (`stage < 3`)
	# converged arcs to a nearby reachable drama locus (3..6 seasons) so arcs stay geographically active
	# without ever interrupting imminent Stage-3 climaxes or long-converging leads.
	if matrix != null and places_tbl.size() > 1:
		var reloc_max_s: int = mini(max_travel_seasons, _STAGE_RELOC_MAX_SEASONS)
		var hook_dirty: Dictionary = hook_dirty_p1
		var check_mortal_prot: bool = (not has_ctx_prot) or is_embodied_ctx
		var conv_iter: Array
		if used_nat_p1:
			conv_iter = []
			for cs_i in conv_surv_idx:
				var cs_v: Variant = surv_arcs[cs_i]
				if cs_v != null:
					conv_iter.append(cs_v)
		else:
			conv_iter = next_active
		for raw_sa in conv_iter:
			var sa_d: Dictionary = raw_sa as Dictionary
			if str(sa_d.get("state", STATE_ACTIVE)) != STATE_ACTIVE:
				continue
			var sa_pl_v: Variant = sa_d.get("place_id", "")
			var sa_pl: String = sa_pl_v as String if sa_pl_v is String else str(sa_pl_v).strip_edges()
			if sa_pl == "":
				continue
			var sa_roles_v: Variant = sa_d.get("roles", null)
			if not (sa_roles_v is Dictionary):
				continue
			var sa_roles: Dictionary = sa_roles_v as Dictionary
			var sa_aid: String = str(sa_d.get("arc_id", ""))
			var sa_la_v: Variant = sa_roles.get("lead_a", "")
			var sa_lb_v: Variant = sa_roles.get("lead_b", "")
			var sa_la: String = sa_la_v as String if sa_la_v is String else str(sa_la_v)
			var sa_lb: String = sa_lb_v as String if sa_lb_v is String else str(sa_lb_v)
			var pa_s_v: Variant = people_tbl.get(sa_la, null) if sa_la != "" else null
			var pb_s_v: Variant = people_tbl.get(sa_lb, null) if sa_lb != "" else null
			var pa_ok: bool = pa_s_v is Dictionary
			var pb_ok: bool = pb_s_v is Dictionary
			var pa_loc: String = str((pa_s_v as Dictionary).get("location_id", "")) if pa_ok else ""
			var pb_loc: String = str((pb_s_v as Dictionary).get("location_id", "")) if pb_ok else ""
			var pa_at_locus: bool = pa_ok and pa_loc == sa_pl
			var pb_at_locus: bool = pb_ok and pb_loc == sa_pl
			if (
				is_travel_wave
				and pa_at_locus
				and pb_at_locus
				and not bool(sa_d.get("stage1_pending", false))
				and int(sa_d.get("stage", 1)) < 3
				and (abs_season - int(sa_d.get("stage_entered_season", abs_season))) <= 2
				and not _has_active_travel(pa_s_v as Dictionary)
				and not _has_active_travel(pb_s_v as Dictionary)
				and not hook_dirty.has(sa_la)
				and not hook_dirty.has(sa_lb)
				and (not check_mortal_prot or not _is_mortal_reloc_protected(db, pa_s_v as Dictionary, sa_la, player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx))
				and (not check_mortal_prot or not _is_mortal_reloc_protected(db, pb_s_v as Dictionary, sa_lb, player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx))
			):
				local_rng.seed = RngUtils.stable_hash("arc_reloc:%s:%d:%s:%d" % [seed_str, abs_season, sa_aid, int(sa_d.get("stage", 1))])
				var next_locus: String = _pick_next_stage_arc_place(
					places_tbl,
					sa_pl,
					int((pa_s_v as Dictionary).get("realm_index", 0)),
					int((pb_s_v as Dictionary).get("realm_index", 0)),
					matrix,
					reloc_max_s,
					local_rng
				)
				if next_locus != "" and next_locus != sa_pl:
					sa_d["place_id"] = next_locus
					sa_pl = next_locus
					pa_at_locus = false
					pb_at_locus = false
			if check_mortal_prot and pa_ok and pb_ok and pa_loc != pb_loc:
				# If one lead is mortal-relocation-protected while the other is free, converge at the protected lead's place.
				if not pa_at_locus and not _has_active_travel(pa_s_v as Dictionary) and _is_mortal_reloc_protected(db, pa_s_v as Dictionary, sa_la, player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx):
					if pa_loc != "" and places_tbl.has(pa_loc) and matrix.eta_seasons(pb_loc, pa_loc, clampi(int((pb_s_v as Dictionary).get("realm_index", 0)), 0, 4), max_travel_seasons, 1.0) > 0:
						sa_d["place_id"] = pa_loc
						sa_pl = pa_loc
						pa_at_locus = true
						pb_at_locus = false
				elif not pb_at_locus and not _has_active_travel(pb_s_v as Dictionary) and _is_mortal_reloc_protected(db, pb_s_v as Dictionary, sa_lb, player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx):
					if pb_loc != "" and places_tbl.has(pb_loc) and matrix.eta_seasons(pa_loc, pb_loc, clampi(int((pa_s_v as Dictionary).get("realm_index", 0)), 0, 4), max_travel_seasons, 1.0) > 0:
						sa_d["place_id"] = pb_loc
						sa_pl = pb_loc
						pb_at_locus = true
						pa_at_locus = false
			if pa_ok and not pa_at_locus and not _has_active_travel(pa_s_v as Dictionary) and not hook_dirty.has(sa_la):
				_try_start_arc_lead_travel(
					db, gd, places_tbl, pa_s_v as Dictionary, sa_la, sa_pl, sa_aid, matrix, max_travel_seasons,
					player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx
				)
			if pb_ok and not pb_at_locus and not _has_active_travel(pb_s_v as Dictionary) and not hook_dirty.has(sa_lb):
				_try_start_arc_lead_travel(
					db, gd, places_tbl, pb_s_v as Dictionary, sa_lb, sa_pl, sa_aid, matrix, max_travel_seasons,
					player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx
				)

	# =========================================================================
	# PHASE 3: Seed Queued Causal Ripples & Formula F Organic Arcs (O(1) Probes)
	# =========================================================================
	var season_admitted: int = int(arcs_rec.get("season_admitted", 0))
	var eff_active_p3: int = next_active.size()
	var eff_cap_p3: int = warmup_cap if (eff_active_p3 < arc_band_min - 5) else max_new_arcs
	var room_target_p3: int = maxi(0, mini(arc_target, arc_hard_max) - eff_active_p3)
	var room_hard_p3: int = maxi(0, arc_hard_max - eff_active_p3)
	var cap_room_p3: int = maxi(0, eff_cap_p3 - maxi(0, season_admitted))
	var slots_open_pre: int = clampi(mini(room_target_p3, room_hard_p3), 0, cap_room_p3)
	var ripple_budget: int = mini(room_hard_p3, cap_room_p3)
	var next_seq: int = maxi(1, int(arcs_rec.get("next_arc_seq", 1)))

	# Build deterministic FIFO causal ripple queue: unexpired carryover `deferred_ripples` first,
	# followed by new `pending_ripples` from Phase 1 / Phase 2 (`#51` GDD Rule 5, P2-2).
	var combined_ripples: Array[Dictionary] = []
	var prev_def_v: Variant = arcs_rec.get("deferred_ripples", null)
	if prev_def_v is Array:
		for raw_dr in prev_def_v as Array:
			if not (raw_dr is Dictionary):
				continue
			var dr: Dictionary = raw_dr as Dictionary
			var q_s: int = int(dr.get("queued_season", abs_season))
			if abs_season - q_s > _DEFERRED_RIPPLE_MAX_AGE_SEASONS:
				continue
			var dr_fam: String = normalize_family_id(str(dr.get("family", "")), doc)
			var dr_pid: String = str(dr.get("primary_pid", "")).strip_edges()
			if dr_fam == "" or not fam_by_id.has(dr_fam) or dr_pid == "":
				continue
			combined_ripples.append({
				"family": dr_fam,
				"primary_pid": dr_pid,
				"place_id": str(dr.get("place_id", "")).strip_edges(),
				"cause_ref": str(dr.get("cause_ref", "")).strip_edges(),
				"queued_season": q_s,
			})
	for new_rip in pending_ripples:
		var nr_fam: String = normalize_family_id(str(new_rip.get("family", "")), doc)
		var nr_pid: String = str(new_rip.get("primary_pid", "")).strip_edges()
		if nr_fam == "" or not fam_by_id.has(nr_fam) or nr_pid == "":
			continue
		var nr_qs: int = int(new_rip.get("queued_season", abs_season))
		if abs_season - nr_qs > _DEFERRED_RIPPLE_MAX_AGE_SEASONS:
			continue
		combined_ripples.append({
			"family": nr_fam,
			"primary_pid": nr_pid,
			"place_id": str(new_rip.get("place_id", "")).strip_edges(),
			"cause_ref": str(new_rip.get("cause_ref", "")).strip_edges(),
			"queued_season": nr_qs,
		})

	var next_deferred: Array = []
	var need_pool_helpers: bool = (ripple_budget > 0 and not combined_ripples.is_empty()) or slots_open_pre > 0

	if need_pool_helpers:
		var fam_counts: Dictionary = {}
		for raw_a in next_active:
			var af_v: Variant = (raw_a as Dictionary).get("family", "")
			var af: String = af_v if af_v is String else str(af_v)
			fam_counts[af] = int(fam_counts.get(af, 0)) + 1

		var small_pool_built: bool = false
		var small_sorted_ids: Array[String] = []
		var max_pid_num: int = db.next_id_of("people")
		var use_o1_probes: bool = people_tbl.size() > 512 and max_pid_num > 512
		var age_soa_checked: bool = false
		var age_soa_dirty: bool = false
		var slots_view_ro: Dictionary = {}

		# 3a. Process queued causal ripples first (bounded by `ripple_budget` & `arc_hard_max`;
		#     any unconsumed eligible ripples when capacity is full are persisted in `deferred_ripples`).
		var ripple_idx: int = 0
		var seed_rip_pfx_h: int = -1
		for rip in combined_ripples:
			var r_primary: String = rip["primary_pid"] as String
			var rp_v: Variant = people_tbl.get(r_primary, null)
			if not (rp_v is Dictionary) or not _is_eligible_actor(rp_v as Dictionary, player_id):
				continue
			if ripple_budget <= 0 or next_active.size() >= arc_hard_max:
				next_deferred.append(rip)
				continue
			var r_fam_id: String = rip["family"] as String
			var r_fam_def: Dictionary = fam_by_id[r_fam_id] as Dictionary
			if claims.has(r_primary) and _is_claimed_in_map(claims, r_primary, abs_season):
				continue
			if _has_active_travel(rp_v as Dictionary):
				next_deferred.append(rip)
				continue
			if bool(is_romance_by_fam.get(r_fam_id, false)) or r_fam_id == "mentor_betrayal" or r_fam_id == "prodigy_rivalry":
				if not age_soa_checked:
					age_soa_dirty = db.has_dirty_ages() and db.is_people_soa_ready() and db.are_person_slots_ready()
					if age_soa_dirty:
						slots_view_ro = db.person_slots_view()
					age_soa_checked = true
				if bool(is_romance_by_fam.get(r_fam_id, false)) and not _is_single_romance_eligible_fast(db, gd, sects_tbl, rp_v as Dictionary, r_primary, player_id, abs_season, age_soa_dirty, slots_view_ro):
					continue

			if seed_rip_pfx_h < 0:
				seed_rip_pfx_h = RngUtils.stable_hash("arc_seed_rip:%s:%d:" % [seed_str, abs_season])
			local_rng.seed = ((seed_rip_pfx_h ^ ripple_idx) * 16777619) & 0xFFFFFFFF
			ripple_idx += 1
			if not use_o1_probes and not small_pool_built:
				small_sorted_ids = _build_sorted_eligible_ids(people_tbl, claims, player_id, abs_season)
				small_pool_built = true
			var r_partner: String = _pick_partner_fast(
				db, gd, people_tbl, sects_tbl, claims, pair_cooldowns, r_primary, rp_v as Dictionary,
				r_fam_def, player_id, abs_season, max_pid_num, use_o1_probes, small_sorted_ids, local_rng,
				age_soa_dirty, slots_view_ro
			)
			if r_partner == "":
				continue
			var r_lead_a: String = r_primary
			var r_lead_b: String = r_partner
			if r_fam_id == "mentor_betrayal":
				var r_pb_v: Variant = people_tbl.get(r_partner, null)
				if r_pb_v is Dictionary and _should_swap_mentor_roles(db, rp_v as Dictionary, r_primary, r_pb_v as Dictionary, r_partner, age_soa_dirty, slots_view_ro):
					r_lead_a = r_partner
					r_lead_b = r_primary
			var variants_r: Array = r_fam_def.get("variants", []) as Array
			if variants_r.is_empty():
				continue
			var variant_r: Dictionary = variants_r[local_rng.randi_range(0, variants_r.size() - 1)] as Dictionary
			var seeded_res: Dictionary = _commit_in_tick_arc(
				db, gd, people_tbl, places_tbl, sects_tbl, claims, next_active,
				next_seq, r_fam_id, variant_r, r_lead_a, r_lead_b,
				rip["place_id"] as String, rip["cause_ref"] as String,
				abs_season, year, season, stage_max_default, cfg, ties_on, player_id, tie_queue_box,
				stages_by_vid, title_fb_by_fam, stage_cd_arr, stage_meta_by_vid, variant_meta_by_vid,
				matrix, max_travel_seasons, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx
			)
			if bool(seeded_res.get("ok", false)):
				next_seq += 1
				season_admitted += 1
				ripple_budget -= 1
				seeded_count += 1
				fam_counts[r_fam_id] = int(fam_counts.get(r_fam_id, 0)) + 1
				var seid_r: String = str(seeded_res.get("event_id", ""))
				if seid_r != "":
					event_ids.append(seid_r)

		# 3b. Organic Formula F weighted draws up to remaining `slots_open` (capped by `arc_target` & `arc_hard_max`).
		var eff_active_3b: int = next_active.size()
		var eff_cap_3b: int = warmup_cap if (eff_active_3b < arc_band_min - 5) else max_new_arcs
		var room_target_3b: int = maxi(0, mini(arc_target, arc_hard_max) - eff_active_3b)
		var room_hard_3b: int = maxi(0, arc_hard_max - eff_active_3b)
		var cap_room_3b: int = maxi(0, eff_cap_3b - maxi(0, season_admitted))
		var slots_open: int = clampi(mini(room_target_3b, room_hard_3b), 0, cap_room_3b)
		var seed_pfx_h: int = RngUtils.stable_hash("arc_seed:%s:%d:" % [seed_str, abs_season]) if slots_open > 0 else 0
		var share_floor_f: float = float(fam_idx["share_floor"])
		var min_mult_f: float = float(fam_idx["min_mult"])
		var max_mult_f: float = float(fam_idx["max_mult"])
		for slot_i in slots_open:
			if next_active.size() >= arc_hard_max:
				break
			local_rng.seed = ((seed_pfx_h ^ slot_i) * 16777619) & 0xFFFFFFFF
			var fam_def: Dictionary = _pick_weighted_family_fast(
				fam_idx,
				fam_counts,
				next_active.size(),
				max_family_share,
				share_floor_f,
				min_mult_f,
				max_mult_f,
				local_rng,
				era_martial_mult,
				era_sr_mult,
				era_hazard_mult
			)
			if fam_def.is_empty():
				break
			var fam_id: String = fam_def["id"] as String
			var variants: Array = fam_def["variants"] as Array
			if variants.is_empty():
				continue
			var variant: Dictionary = variants[local_rng.randi_range(0, variants.size() - 1)] as Dictionary

			if not use_o1_probes and not small_pool_built:
				small_sorted_ids = _build_sorted_eligible_ids(people_tbl, claims, player_id, abs_season)
				small_pool_built = true
			if not age_soa_checked and (year >= 1350 or bool(is_romance_by_fam.get(fam_id, false)) or fam_id == "mentor_betrayal" or fam_id == "prodigy_rivalry"):
				age_soa_dirty = db.has_dirty_ages() and db.is_people_soa_ready() and db.are_person_slots_ready()
				if age_soa_dirty:
					slots_view_ro = db.person_slots_view()
				age_soa_checked = true

			var pair: Array[String] = _pick_organic_pair_fast(
				db, gd, people_tbl, sects_tbl, claims, pair_cooldowns, fam_def,
				player_id, abs_season, year, max_pid_num, use_o1_probes, small_sorted_ids, local_rng,
				age_soa_dirty, slots_view_ro
			)
			if pair.size() < 2 and use_o1_probes and people_tbl.get("p1", null) == null and people_tbl.get("p2", null) == null:
				# Fallback to sorted eligible scan ONLY on synthetic large worlds with non-`p<int>` IDs
				# (never triggers an O(N) scan on live 5,000+ worlds).
				if not small_pool_built:
					small_sorted_ids = _build_sorted_eligible_ids(people_tbl, claims, player_id, abs_season)
					small_pool_built = true
				pair = _pick_organic_pair_fast(
					db, gd, people_tbl, sects_tbl, claims, pair_cooldowns, fam_def,
					player_id, abs_season, year, max_pid_num, false, small_sorted_ids, local_rng,
					age_soa_dirty, slots_view_ro
				)
			if pair.size() < 2:
				continue

			var seeded_org: Dictionary = _commit_in_tick_arc(
				db, gd, people_tbl, places_tbl, sects_tbl, claims, next_active,
				next_seq, fam_id, variant, pair[0], pair[1],
				"", "", abs_season, year, season, stage_max_default, cfg, ties_on, player_id, tie_queue_box,
				stages_by_vid, title_fb_by_fam, stage_cd_arr, stage_meta_by_vid, variant_meta_by_vid,
				matrix, max_travel_seasons, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx
			)
			if bool(seeded_org.get("ok", false)):
				next_seq += 1
				season_admitted += 1
				seeded_count += 1
				fam_counts[fam_id] = int(fam_counts.get(fam_id, 0)) + 1
				var seid_o: String = str(seeded_org.get("event_id", ""))
				if seid_o != "":
					event_ids.append(seid_o)
	elif not combined_ripples.is_empty():
		# Capacity is full this season (`ripple_budget <= 0` and `slots_open_pre <= 0`):
		# persist eligible ripples into `deferred_ripples` instead of dropping them.
		for rip in combined_ripples:
			var r_primary_d: String = rip["primary_pid"] as String
			var rp_d_v: Variant = people_tbl.get(r_primary_d, null)
			if rp_d_v is Dictionary and _is_eligible_actor(rp_d_v as Dictionary, player_id):
				next_deferred.append(rip)

	# Enforce deterministic FIFO bound on `deferred_ripples` (max 16 entries).
	if next_deferred.size() > _DEFERRED_RIPPLES_CAP:
		var def_excess: int = next_deferred.size() - _DEFERRED_RIPPLES_CAP
		for _di in def_excess:
			next_deferred.pop_front()

	# Single `db.put("world", arcs_rec)` per season!
	arcs_rec["next_arc_seq"] = next_seq
	arcs_rec["season_admitted"] = season_admitted
	arcs_rec["season_admitted_season"] = abs_season
	arcs_rec["min_pair_cd_season"] = min_pcd
	arcs_rec["active"] = next_active
	arcs_rec["actor_claims"] = claims
	arcs_rec["pair_cooldowns"] = pair_cooldowns
	arcs_rec["recent_closed_ids"] = recent_closed
	arcs_rec["deferred_ripples"] = next_deferred
	db.put("world", arcs_rec)
	_arc_ev_nat_params.clear(); _arc_mem_nat_params.clear(); _arc_probe_nat_params.clear(); _tick_nat.clear()

	return {
		"active_count": next_active.size(),
		"seeded": seeded_count,
		"advanced": advanced_count,
		"resolved": resolved_count,
		"fallback": fallback_count,
		"soft_pivots": soft_pivot_count,
		"duels": duels_count,
		"deaths": deaths_count,
		"event_ids": event_ids,
		"promoted_pids": promoted_pids,
	}


# --- Internal Validation & Seeding Helpers --------------------------------------------------------


static func _validate_and_resolve_seed_request(
	db: WorldDB, gd: GameData, abs_season: int, game_seed: int, params: Dictionary
) -> Dictionary:
	if db == null or gd == null:
		return {"ok": false, "reason": "missing_world_or_data"}
	var doc: Dictionary = gd.npc_emergent_arcs()
	if doc.is_empty():
		return {"ok": false, "reason": "arcs_data_missing"}
	var cfg: Dictionary = doc.get("config", {}) as Dictionary if doc.get("config", null) is Dictionary else {}
	var raw_fam: String = str(params.get("family", params.get("family_id", ""))).strip_edges()
	if raw_fam == "":
		return {"ok": false, "reason": "missing_arc_family"}
	var fam_id: String = normalize_family_id(raw_fam, doc)
	if fam_id == "":
		return {"ok": false, "reason": "unknown_arc_family"}

	var fam_by_id: Dictionary = _index_families(doc, gd)["by_id"] as Dictionary
	var fam_def: Dictionary = fam_by_id.get(fam_id, {}) as Dictionary
	var variants: Array = fam_def.get("variants", []) as Array
	if fam_def.is_empty() or variants.is_empty():
		return {"ok": false, "reason": "unknown_arc_family"}

	var spy: int = _seasons_per_year(gd)
	var eff_abs: int = abs_season if abs_season >= 0 else _infer_abs_season(db, spy)
	var arcs_v: Variant = db.table_view("world").get(WorldDB.NPC_ARCS_RECORD_ID, null)
	var arcs_ro: Dictionary = arcs_v as Dictionary if arcs_v is Dictionary else {}
	var active_ro: Array = arcs_ro.get("active", []) as Array if arcs_ro.get("active", null) is Array else []
	var arc_hard_max: int = maxi(0, int(cfg.get("arc_hard_max", 80)))
	if active_ro.size() >= arc_hard_max:
		return {"ok": false, "reason": "arc_cap_reached"}

	var claims_ro: Dictionary = (
		arcs_ro.get("actor_claims", {}) as Dictionary if arcs_ro.get("actor_claims", null) is Dictionary else {}
	)
	var pair_cds_ro: Dictionary = (
		arcs_ro.get("pair_cooldowns", {}) as Dictionary if arcs_ro.get("pair_cooldowns", null) is Dictionary else {}
	)

	var role_map: Dictionary = params.get("role_map", {}) as Dictionary if params.get("role_map", null) is Dictionary else {}
	var pid_a: String = str(params.get("target_id", role_map.get("lead_a", ""))).strip_edges()
	var pid_b_in: String = str(params.get("secondary_id", role_map.get("lead_b", ""))).strip_edges()
	var player_id: String = db.player_id()
	var people_tbl: Dictionary = db.table_view("people")
	var places_tbl: Dictionary = db.table_view("places")
	var sects_tbl: Dictionary = db.table_view("sects")
	var events_tbl: Dictionary = db.table_view("events")
	var places_empty: bool = places_tbl.is_empty()

	var pa_v: Variant = people_tbl.get(pid_a, null) if pid_a != "" else null
	if not (pa_v is Dictionary) or not _is_eligible_actor(pa_v as Dictionary, player_id):
		return {"ok": false, "reason": "actor_dead_or_invalid"}
	var pa: Dictionary = pa_v as Dictionary
	if _is_claimed_in_map(claims_ro, pid_a, eff_abs):
		return {"ok": false, "reason": "actor_already_claimed"}

	var is_romance: bool = bool(fam_def.get("is_romance", false))
	if is_romance:
		if player_id != "" and _CastLifeEngine.is_player_courting(db, gd, pid_a, player_id, [], eff_abs):
			return {"ok": false, "reason": "player_courting_blocked"}
		if not _is_single_romance_eligible(db, gd, sects_tbl, pa, pid_a, player_id, eff_abs):
			return {"ok": false, "reason": "actor_ineligible_for_romance"}

	var pid_b: String = pid_b_in
	if pid_b != "":
		if pid_b == pid_a:
			return {"ok": false, "reason": "actor_dead_or_invalid"}
		var pb_v: Variant = people_tbl.get(pid_b, null)
		if not (pb_v is Dictionary) or not _is_eligible_actor(pb_v as Dictionary, player_id):
			return {"ok": false, "reason": "actor_dead_or_invalid"}
		var pb: Dictionary = pb_v as Dictionary
		if _is_claimed_in_map(claims_ro, pid_b, eff_abs):
			return {"ok": false, "reason": "actor_already_claimed"}
		if int(pair_cds_ro.get(_pair_key(pid_a, pid_b), -1)) > eff_abs:
			return {"ok": false, "reason": "pair_on_cooldown"}
		if not _is_spouse_pair_allowed_for_family(db, pa, pb, pid_a, pid_b, fam_id):
			return {"ok": false, "reason": "spouse_family_mismatch"}
		if is_romance:
			if player_id != "" and _CastLifeEngine.is_player_courting(db, gd, pid_b, player_id, [], eff_abs):
				return {"ok": false, "reason": "player_courting_blocked"}
			if not _can_pair_romance_fast(db, sects_tbl, pa, pb, pid_a, pid_b):
				return {"ok": false, "reason": "actor_ineligible_for_romance"}
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = RngUtils.stable_hash("arc_seed_partner:%s:%d:%s:%s" % [str(game_seed), eff_abs, fam_id, pid_a])
		var max_pid_num: int = db.next_id_of("people")
		var use_o1: bool = people_tbl.size() > 512 and max_pid_num > 512
		var small_ids: Array[String] = (
			[] as Array[String]
			if use_o1
			else _build_sorted_eligible_ids(people_tbl, claims_ro, player_id, eff_abs)
		)
		# Relax min_realm for explicit seed_arc_for partner search so GodMode works on any realm.
		var relaxed_fam: Dictionary = fam_def.duplicate(false)
		relaxed_fam["min_realm"] = 0
		pid_b = _pick_partner_fast(
			db, gd, people_tbl, sects_tbl, claims_ro, pair_cds_ro, pid_a, pa,
			relaxed_fam, player_id, eff_abs, max_pid_num, use_o1, small_ids, rng,
			false, {}, true
		)
		if pid_b == "" and use_o1:
			small_ids = _build_sorted_eligible_ids(people_tbl, claims_ro, player_id, eff_abs)
			pid_b = _pick_partner_fast(
				db, gd, people_tbl, sects_tbl, claims_ro, pair_cds_ro, pid_a, pa,
				relaxed_fam, player_id, eff_abs, max_pid_num, false, small_ids, rng,
				false, {}, true
			)
		if pid_b == "":
			if small_ids.is_empty():
				small_ids = _build_sorted_eligible_ids(people_tbl, claims_ro, player_id, eff_abs)
			pid_b = _pick_partner_fast(
				db, gd, people_tbl, sects_tbl, claims_ro, pair_cds_ro, pid_a, pa,
				relaxed_fam, player_id, eff_abs, max_pid_num, false, small_ids, rng,
				false, {}, false
			)
		if pid_b == "":
			return {"ok": false, "reason": "no_partner_available"}
		if fam_id == "mentor_betrayal":
			var pb_auto_v: Variant = people_tbl.get(pid_b, null)
			if pb_auto_v is Dictionary and _should_swap_mentor_roles(db, pa, pid_a, pb_auto_v as Dictionary, pid_b, false, {}):
				var tmp_id: String = pid_a
				pid_a = pid_b
				pid_b = tmp_id
				pa = people_tbl[pid_a] as Dictionary

	var req_vid: String = str(params.get("variant_id", "")).strip_edges()
	var variant: Dictionary = variants[0] as Dictionary
	if req_vid != "":
		for rv in variants:
			if rv is Dictionary and str((rv as Dictionary).get("id", "")) == req_vid:
				variant = rv as Dictionary
				break
	elif variants.size() > 1:
		var vrng := RandomNumberGenerator.new()
		vrng.seed = RngUtils.stable_hash("arc_var:%s:%d:%s:%s" % [str(game_seed), eff_abs, fam_id, pid_a])
		variant = variants[vrng.randi_range(0, variants.size() - 1)] as Dictionary

	var pb_final: Dictionary = people_tbl[pid_b] as Dictionary
	var place_id: String = str(params.get("place_id", "")).strip_edges()
	if place_id == "" or not places_tbl.has(place_id):
		var val_mat: _TravelCostMatrix = (
			params["matrix"] as _TravelCostMatrix
			if params.get("matrix", null) is _TravelCostMatrix
			else (_TravelCostMatrix.get_or_build(gd, db) if places_tbl.size() > 1 else null)
		)
		place_id = _pick_arc_place(pa, pb_final, places_tbl, val_mat, _resolve_max_travel_seasons(gd, params))
	var s1_def: Dictionary = _find_stage_def(variant, 1)

	return {
		"ok": true,
		"family": fam_id,
		"variant": variant,
		"variant_id": str(variant.get("id", "")),
		"title_key": str(variant.get("title_key", "")),
		"lead_a": pid_a,
		"lead_b": pid_b,
		"roles": {"lead_a": pid_a, "lead_b": pid_b},
		"place_id": place_id,
		"stage": 1,
		"opening_beat_key": str(s1_def.get("beat_label_key", "")),
		"opening_headline_key": str(s1_def.get("headline_key", "")),
	}


static func _commit_in_tick_arc(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	sects_tbl: Dictionary,
	claims: Dictionary,
	active_out: Array,
	seq_num: int,
	fam_id: String,
	variant: Dictionary,
	pid_a: String,
	pid_b: String,
	preferred_place: String,
	cause_ref: String,
	abs_season: int,
	year: int,
	season: int,
	stage_max: int,
	cfg: Dictionary,
	ties_on: bool,
	player_id: String,
	tie_queue_box: Array = [],
	stages_by_vid: Dictionary = {},
	title_fb_by_fam: Dictionary = {},
	stage_cd_arr: PackedInt32Array = PackedInt32Array(),
	stage_meta_by_vid: Dictionary = {},
	variant_meta_by_vid: Dictionary = {},
	matrix: _TravelCostMatrix = null,
	max_travel_seasons: int = _DEFAULT_MAX_TRAVEL_SEASONS,
	has_ctx_prot: bool = false,
	is_embodied_ctx: bool = false,
	reveal_att_ctx: int = _DEFAULT_REVEAL_ATTITUDE,
	mortal_reloc_prot_ctx: Dictionary = {}
) -> Dictionary:
	if pid_a == "" or pid_b == "" or pid_a == pid_b:
		return {"ok": false}
	var pa_v: Variant = people_tbl.get(pid_a, null)
	var pb_v: Variant = people_tbl.get(pid_b, null)
	if not (pa_v is Dictionary) or not (pb_v is Dictionary):
		return {"ok": false}
	var pa: Dictionary = pa_v as Dictionary
	var pb: Dictionary = pb_v as Dictionary
	if not _is_eligible_actor(pa, player_id) or not _is_eligible_actor(pb, player_id):
		return {"ok": false}
	if (claims.has(pid_a) and _is_claimed_in_map(claims, pid_a, abs_season)) or (claims.has(pid_b) and _is_claimed_in_map(claims, pid_b, abs_season)):
		return {"ok": false}

	var arc_id: String = "arc_%06d" % seq_num
	var claim_until: int = abs_season + stage_max + 2
	claims[pid_a] = {"owner": "arc", "ref_id": arc_id, "until_season": claim_until}
	claims[pid_b] = {"owner": "arc", "ref_id": arc_id, "until_season": claim_until}
	_set_agent_arc_id_rec(db, pa, pid_a, arc_id)
	_set_agent_arc_id_rec(db, pb, pid_b, arc_id)

	var loc_a_v: Variant = pa.get("location_id", "")
	var loc_b_v: Variant = pb.get("location_id", "")
	var loc_a: String = loc_a_v if loc_a_v is String else str(loc_a_v).strip_edges()
	var loc_b: String = loc_b_v if loc_b_v is String else str(loc_b_v).strip_edges()
	var already_colocated: bool = (
		loc_a != ""
		and loc_a == loc_b
		and not _has_active_travel(pa)
		and not _has_active_travel(pb)
	)

	var place_id: String
	if already_colocated and (places_tbl.has(loc_a) or places_tbl.is_empty()):
		place_id = loc_a
	else:
		place_id = (
			preferred_place
			if (preferred_place != "" and places_tbl.has(preferred_place))
			else _pick_arc_place(pa, pb, places_tbl, matrix, max_travel_seasons)
		)
		if preferred_place == "" and matrix != null:
			if loc_a != loc_b:
				if loc_a != "" and places_tbl.has(loc_a) and _is_mortal_reloc_protected(db, pa, pid_a, player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx):
					if matrix.eta_seasons(loc_b, loc_a, clampi(int(pb.get("realm_index", 0)), 0, 4), max_travel_seasons, 1.0) > 0:
						place_id = loc_a
				elif loc_b != "" and places_tbl.has(loc_b) and _is_mortal_reloc_protected(db, pb, pid_b, player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx):
					if matrix.eta_seasons(loc_a, loc_b, clampi(int(pa.get("realm_index", 0)), 0, 4), max_travel_seasons, 1.0) > 0:
						place_id = loc_b
		if matrix != null:
			_try_start_arc_lead_travel(
				db, gd, places_tbl, pa, pid_a, place_id, arc_id, matrix, max_travel_seasons,
				player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx
			)
			_try_start_arc_lead_travel(
				db, gd, places_tbl, pb, pid_b, place_id, arc_id, matrix, max_travel_seasons,
				player_id, has_ctx_prot, is_embodied_ctx, reveal_att_ctx, mortal_reloc_prot_ctx
			)

	var vid_s: String = str(variant.get("id", ""))
	var tk_item_id: String = ""
	var tk_item_name: String = ""
	var tk_relic_tmp: Dictionary = {}
	if fam_id == "relic_scramble" or fam_id == "hermit_inheritance":
		var rinfo_tk: Dictionary = _resolve_arc_relic(db, tk_relic_tmp, arc_id, fam_id, place_id, pid_a, pid_b)
		tk_item_id = str(rinfo_tk.get("item_id", ""))
		tk_item_name = str(rinfo_tk.get("item_name", ""))
	if not already_colocated:
		# Defer Stage-1 beat & tie until converging leads meet settled at the same place (P1-A).
		var pend_arc := {
			"arc_id": arc_id,
			"family": fam_id,
			"variant_id": vid_s,
			"stage": 1,
			"stage1_pending": true,
			"state": STATE_ACTIVE,
			"roles": {"lead_a": pid_a, "lead_b": pid_b},
			"place_id": place_id,
			"seeded_season": abs_season,
			"stage_entered_season": abs_season,
			"next_eligible_season": abs_season,
			"stage_max_seasons": stage_max,
			"cause_ref": cause_ref,
			"last_event_id": "",
		}
		if tk_item_name != "":
			pend_arc["item_id"] = tk_item_id
			pend_arc["item_name"] = tk_item_name
		active_out.append(pend_arc)
		return {"ok": true, "arc_id": arc_id, "event_id": ""}

	var ev_id: String
	var stage_cd: int
	var tie_eff: String
	var smeta_map_v: Variant = stage_meta_by_vid.get(vid_s, null) if not stage_meta_by_vid.is_empty() else null
	if smeta_map_v is Dictionary and (smeta_map_v as Dictionary).has(1):
		var smeta: Dictionary = (smeta_map_v as Dictionary)[1] as Dictionary
		var vmeta: Dictionary = variant_meta_by_vid.get(vid_s, {}) as Dictionary
		stage_cd = smeta["cooldown"] as int
		tie_eff = smeta["tie_effect"] as String
		ev_id = _log_arc_stage_event_fast(
			db, places_tbl, year, season, arc_id, fam_id, vid_s, str(vmeta.get("title_key", "")),
			smeta, "arc_stage_advance", 1, pid_a, pid_b, pa, pb, place_id, cause_ref,
			str(title_fb_by_fam.get(fam_id, "")), false, "", "", false, 0.5, 0.0, false, false,
			tk_item_id, tk_item_name
		)
	else:
		var stage_def: Dictionary = (
			_lookup_stage_fast(stages_by_vid, variant, 1) if not stages_by_vid.is_empty() else _find_stage_def(variant, 1)
		)
		stage_cd = (
			stage_cd_arr[1]
			if stage_cd_arr.size() > 1
			else _stage_cooldown(stage_def, 1, cfg)
		)
		ev_id = _log_arc_stage_event(
			db,
			people_tbl,
			places_tbl,
			year,
			season,
			arc_id,
			fam_id,
			variant,
			stage_def,
			"arc_stage_advance",
			1,
			pid_a,
			pid_b,
			place_id,
			cause_ref,
			{},
			str(title_fb_by_fam.get(fam_id, "")),
			pa,
			pb,
			tk_item_id,
			tk_item_name
		)
		tie_eff = str(stage_def.get("tie_effect", "")).strip_edges()
	if tie_eff != "" and ties_on:
		_apply_stage_tie_effect(db, gd, people_tbl, sects_tbl, tie_eff, pid_a, pid_b, ev_id, abs_season, player_id, tie_queue_box, pa, pb)
	_reset_agent_life_beat_rec(db, pa, pid_a, abs_season)
	_reset_agent_life_beat_rec(db, pb, pid_b, abs_season)

	var act_arc := {
		"arc_id": arc_id,
		"family": fam_id,
		"variant_id": vid_s,
		"stage": 1,
		"state": STATE_ACTIVE,
		"roles": {"lead_a": pid_a, "lead_b": pid_b},
		"place_id": place_id,
		"seeded_season": abs_season,
		"stage_entered_season": abs_season,
		"next_eligible_season": abs_season + stage_cd,
		"stage_max_seasons": stage_max,
		"cause_ref": cause_ref,
		"last_event_id": ev_id,
	}
	if tk_item_name != "":
		act_arc["item_id"] = tk_item_id
		act_arc["item_name"] = tk_item_name
	active_out.append(act_arc)
	return {"ok": true, "arc_id": arc_id, "event_id": ev_id}


# --- Fast Deterministic Candidate Selection (O(1) Probes on Large Worlds) -------------------------


static func _era_family_weight_mult(
	fam_id: String, martial_mult: float, secret_realm_mult: float, hazard_mult: float
) -> float:
	match fam_id:
		"blood_vendetta":
			return martial_mult * hazard_mult
		"prodigy_rivalry", "sect_schism":
			return martial_mult
		"relic_scramble":
			return secret_realm_mult * hazard_mult
		"hermit_inheritance":
			return secret_realm_mult
		"fallen_sect_revival":
			return hazard_mult
	return 1.0


static func _pick_weighted_family_fast(
	fam_idx: Dictionary,
	fam_counts: Dictionary,
	active_total: int,
	max_family_share: float,
	share_floor: float,
	min_mult: float,
	max_mult: float,
	rng: RandomNumberGenerator,
	martial_mult: float = 1.0,
	secret_realm_mult: float = 1.0,
	hazard_mult: float = 1.0
) -> Dictionary:
	var ordered_fams: Array[Dictionary] = fam_idx["ordered"] as Array[Dictionary]
	var fam_ids: PackedStringArray = fam_idx["fam_ids"] as PackedStringArray
	var fam_base_w: PackedFloat64Array = fam_idx["fam_base_w"] as PackedFloat64Array
	var fam_target_s: PackedFloat64Array = fam_idx["fam_target_share"] as PackedFloat64Array
	var n: int = ordered_fams.size()
	if _fam_w_buf.size() != n:
		_fam_w_buf.resize(n)
	var weights: PackedFloat64Array = _fam_w_buf
	var total_w: float = 0.0
	var any_under_cap: bool = false
	var inv_denom: float = 1.0 / float(maxi(1, active_total))
	var cap_thresh: float = max_family_share - 0.01
	var has_era_w: bool = (
		not is_equal_approx(martial_mult, 1.0)
		or not is_equal_approx(secret_realm_mult, 1.0)
		or not is_equal_approx(hazard_mult, 1.0)
	)

	for i in n:
		var obs_share: float = float(int(fam_counts.get(fam_ids[i], 0))) * inv_denom if active_total > 0 else 0.0
		if obs_share < cap_thresh:
			any_under_cap = true
		var bw: float = fam_base_w[i]
		if bw <= 0.0:
			weights[i] = 0.0
		else:
			var ratio: float = clampf(fam_target_s[i] / maxf(share_floor, obs_share), min_mult, max_mult)
			var ew: float = _era_family_weight_mult(fam_ids[i], martial_mult, secret_realm_mult, hazard_mult) if has_era_w else 1.0
			weights[i] = bw * ratio * ew

	if active_total >= 8 and any_under_cap:
		for i in n:
			var obs_share: float = float(int(fam_counts.get(fam_ids[i], 0))) * inv_denom
			if obs_share >= cap_thresh:
				weights[i] = 0.0

	for i in n:
		total_w += weights[i]
	if total_w <= 0.0:
		return {}

	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	for i in n:
		acc += weights[i]
		if roll < acc:
			return ordered_fams[i]
	return ordered_fams[n - 1]


static func _has_seniority_over(
	db: WorldDB,
	p_hi: Dictionary,
	id_hi: String,
	p_lo: Dictionary,
	id_lo: String,
	age_soa_dirty: bool,
	slots_view_ro: Dictionary
) -> bool:
	var r_hi: int = int(p_hi.get("realm_index", 0))
	var r_lo: int = int(p_lo.get("realm_index", 0))
	if r_hi > r_lo:
		return true
	if r_hi < r_lo:
		return false
	var age_hi: float = _logical_age_readonly(db, p_hi, id_hi, age_soa_dirty, slots_view_ro)
	var age_lo: float = _logical_age_readonly(db, p_lo, id_lo, age_soa_dirty, slots_view_ro)
	return age_hi >= age_lo + 15.0


static func _should_swap_mentor_roles(
	db: WorldDB,
	pa: Dictionary,
	pid_a: String,
	pb: Dictionary,
	pid_b: String,
	age_soa_dirty: bool,
	slots_view_ro: Dictionary
) -> bool:
	if db != null and pid_a != "" and pid_b != "":
		var tie_rec: Dictionary = db.tie_between(pid_a, pid_b)
		if not tie_rec.is_empty():
			var pin_v: Variant = tie_rec.get("pin", null)
			if pin_v is Dictionary:
				var m_id: String = str((pin_v as Dictionary).get("su_do", "")).strip_edges()
				if m_id == pid_a:
					return false
				if m_id == pid_b:
					return true
		if str(pa.get("master_id", "")).strip_edges() == pid_b:
			return true
		if str(pb.get("master_id", "")).strip_edges() == pid_a:
			return false
	if _has_seniority_over(db, pa, pid_a, pb, pid_b, age_soa_dirty, slots_view_ro):
		return false
	return _has_seniority_over(db, pb, pid_b, pa, pid_a, age_soa_dirty, slots_view_ro)


static func _is_prodigy_rivalry_pair_valid(
	db: WorldDB,
	pa: Dictionary,
	id_a: String,
	pb: Dictionary,
	id_b: String,
	age_soa_dirty: bool,
	slots_view_ro: Dictionary
) -> bool:
	var ra: int = int(pa.get("realm_index", 0))
	var rb: int = int(pb.get("realm_index", 0))
	if absi(ra - rb) > 1:
		return false
	var t_pr: Dictionary = db.tie_between(id_a, id_b)
	var pin_pr_v: Variant = t_pr.get("pin", null) if not t_pr.is_empty() else null
	if pin_pr_v is Dictionary:
		var pin_pr: Dictionary = pin_pr_v as Dictionary
		if pin_pr.has("ket_nghia") or pin_pr.has("dao_lu") or pin_pr.has("su_do") or pin_pr.has("kin"):
			return false
	var age_a: float = _logical_age_readonly(db, pa, id_a, age_soa_dirty, slots_view_ro)
	var age_b: float = _logical_age_readonly(db, pb, id_b, age_soa_dirty, slots_view_ro)
	var max_age_gap: float = 150.0 if mini(ra, rb) >= 3 else 100.0
	return absf(age_a - age_b) <= max_age_gap


static func _prodigy_actor_score(
	db: WorldDB,
	p: Dictionary,
	pid: String,
	age_soa_dirty: bool,
	slots_view_ro: Dictionary
) -> float:
	var sc: float = 0.0
	if bool(p.get("evergreen_prodigy", false)):
		sc += 2.0
	var age_f: float = _logical_age_readonly(db, p, pid, age_soa_dirty, slots_view_ro)
	if age_f <= 50.0:
		sc += 1.5
	elif age_f <= 100.0:
		sc += 0.8
	elif age_f >= 250.0:
		sc -= 1.2
	return sc


static func _fallen_sect_affinity(p: Dictionary, sects_tbl: Dictionary) -> float:
	var fsid_v: Variant = p.get("former_sect_id", null)
	if fsid_v != null and str(fsid_v).strip_edges() != "":
		return 3.0
	var sid_v: Variant = p.get("sect_id", null)
	var sid: String = sid_v if sid_v is String else ("" if sid_v == null else str(sid_v))
	if sid == "":
		return 0.6
	var srec_v: Variant = sects_tbl.get(sid, null)
	if srec_v is Dictionary:
		var srec: Dictionary = srec_v as Dictionary
		var st: String = str(srec.get("status", "active")).strip_edges().to_lower()
		if st == "fallen":
			return 3.0
		if st == "weakened":
			return 2.0
		var mems_v: Variant = srec.get("members", null)
		if mems_v is Array and (mems_v as Array).size() <= 15:
			return 1.5
		var skind: String = str(srec.get("kind", "")).strip_edges().to_lower()
		if skind == "minor" or skind == "clan":
			return 1.0
	return 0.0


static func _pick_same_sect_peer_fast(
	db: WorldDB,
	claims: Dictionary,
	pair_cooldowns: Dictionary,
	used_pids: Dictionary,
	pid_a: String,
	sect_a: String,
	min_realm: int,
	player_id: String,
	abs_season: int,
	skip_traveling: bool,
	rng: RandomNumberGenerator
) -> String:
	if db == null or sect_a == "":
		return ""
	if not db.is_inheritance_index_ready():
		db.inheritance_index()
	var peers_v: Variant = db.inheritance_by_sect_view().get(sect_a, null)
	if not (peers_v is Array):
		return ""
	var peers: Array = peers_v as Array
	if peers.is_empty():
		return ""
	var pick_salt: int = rng.randi()
	var has_player: bool = player_id != ""
	var has_pcds: bool = not pair_cooldowns.is_empty()
	var has_used: bool = not used_pids.is_empty()
	var best_cid: String = ""
	var best_h: int = 0x7FFFFFFF
	for raw_peer in peers:
		if not (raw_peer is Dictionary):
			continue
		var pb: Dictionary = raw_peer as Dictionary
		var cid_v: Variant = pb.get("id", "")
		var cid: String = cid_v if cid_v is String else str(cid_v)
		if cid == "" or cid == pid_a:
			continue
		if pb.get("alive") != true or pb.get("is_beast") == true or pb.get("is_player") == true:
			continue
		if has_player and cid == player_id:
			continue
		var sb_v: Variant = pb.get("sect_id", "")
		var sb_s: String = sb_v if sb_v is String else ("" if sb_v == null else str(sb_v))
		if sb_s != sect_a:
			continue
		if skip_traveling and _has_active_travel(pb):
			continue
		if min_realm > 0 and int(pb.get("realm_index", 0)) < min_realm:
			continue
		var h: int = RngUtils.stable_hash_continue(pick_salt, cid) & 0x7FFFFFFF
		if best_cid != "" and (h > best_h or (h == best_h and cid >= best_cid)):
			continue
		if has_used and used_pids.has(cid):
			continue
		if claims.has(cid) and _is_claimed_in_map(claims, cid, abs_season):
			continue
		if has_pcds and int(pair_cooldowns.get(_pair_key(pid_a, cid), -1)) > abs_season:
			continue
		var t_ss: Dictionary = db.tie_between(pid_a, cid)
		if not t_ss.is_empty() and t_ss.get("pin", null) is Dictionary and ((t_ss["pin"] as Dictionary).has("dao_lu") or (t_ss["pin"] as Dictionary).has("ket_nghia")):
			continue
		best_h = h
		best_cid = cid
	return best_cid


static func _pick_su_do_partner_fast(
	db: WorldDB,
	people_tbl: Dictionary,
	claims: Dictionary,
	pair_cooldowns: Dictionary,
	used_pids: Dictionary,
	pid_a: String,
	pa: Dictionary,
	min_realm: int,
	player_id: String,
	abs_season: int,
	skip_traveling: bool,
	rng: RandomNumberGenerator
) -> Dictionary:
	if db == null or pid_a == "":
		return {}
	var pick_salt: int = rng.randi()
	var has_player: bool = player_id != ""
	var has_pcds: bool = not pair_cooldowns.is_empty()
	var has_used: bool = not used_pids.is_empty()
	var best_lead_a: String = ""
	var best_lead_b: String = ""
	var best_other: String = ""
	var best_h: int = 0x7FFFFFFF

	for raw_t in db.ties_of_any(pid_a):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var pin_v: Variant = td.get("pin", null)
		if not (pin_v is Dictionary):
			continue
		var master_id: String = str((pin_v as Dictionary).get("su_do", "")).strip_edges()
		if master_id == "":
			continue
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		var other_id: String = tb if ta == pid_a else (ta if tb == pid_a else "")
		if other_id == "" or other_id == pid_a or (td.get("pin", null) is Dictionary and (td["pin"] as Dictionary).has("ket_nghia")):
			continue
		if master_id != pid_a and master_id != other_id:
			continue
		var pb_v: Variant = people_tbl.get(other_id, null)
		if not (pb_v is Dictionary):
			continue
		var pb: Dictionary = pb_v as Dictionary
		if pb.get("alive") != true or pb.get("is_beast") == true or pb.get("is_player") == true:
			continue
		if has_player and other_id == player_id:
			continue
		if skip_traveling and _has_active_travel(pb):
			continue
		if min_realm > 0 and int(pb.get("realm_index", 0)) < min_realm:
			continue
		var h: int = RngUtils.stable_hash_continue(pick_salt, other_id) & 0x7FFFFFFF
		if best_other != "" and (h > best_h or (h == best_h and other_id >= best_other)):
			continue
		if has_used and used_pids.has(other_id):
			continue
		if claims.has(other_id) and _is_claimed_in_map(claims, other_id, abs_season):
			continue
		if has_pcds and int(pair_cooldowns.get(_pair_key(pid_a, other_id), -1)) > abs_season:
			continue
		best_h = h
		best_other = other_id
		best_lead_a = master_id
		best_lead_b = other_id if master_id == pid_a else pid_a

	if best_other == "":
		var direct_master: String = str(pa.get("master_id", "")).strip_edges()
		if direct_master != "" and direct_master != pid_a:
			var pm_v: Variant = people_tbl.get(direct_master, null)
			if pm_v is Dictionary:
				var pm: Dictionary = pm_v as Dictionary
				if (
					pm.get("alive") == true
					and pm.get("is_beast") != true
					and pm.get("is_player") != true
					and not (has_player and direct_master == player_id)
					and not (skip_traveling and _has_active_travel(pm))
					and (min_realm <= 0 or int(pm.get("realm_index", 0)) >= min_realm)
					and not (has_used and used_pids.has(direct_master))
					and not (claims.has(direct_master) and _is_claimed_in_map(claims, direct_master, abs_season))
					and not (has_pcds and int(pair_cooldowns.get(_pair_key(pid_a, direct_master), -1)) > abs_season)
				):
					best_lead_a = direct_master
					best_lead_b = pid_a
					best_other = direct_master

	if best_other == "":
		return {}
	return {"lead_a": best_lead_a, "lead_b": best_lead_b, "other": best_other}


static func _hostile_tie_priority(td: Dictionary) -> int:
	var fv: Variant = td.get("feud", null)
	if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
		return 3
	var tk_s: String = str(td.get("kind", "")).strip_edges().to_lower()
	if tk_s == "feud" or tk_s == "vendetta" or tk_s == "betrayal":
		return 3
	var sv: Variant = td.get("soft", null)
	if sv is Dictionary:
		var sd: Dictionary = sv as Dictionary
		var sk: String = str(sd.get("kind", "")).strip_edges().to_lower()
		if sk == "enmity" or sk == "betrayal" or sk == "vendetta":
			var dir_v: Variant = sd.get("dir", null)
			if dir_v is Dictionary:
				if not (dir_v as Dictionary).is_empty():
					return 2
			elif int(sd.get("s", 1)) > 0:
				return 2
		elif sk == "rival":
			if int(sd.get("s", 1)) > 0:
				return 1
	return 0


static func _pick_hostile_tie_partner_fast(
	db: WorldDB,
	people_tbl: Dictionary,
	claims: Dictionary,
	pair_cooldowns: Dictionary,
	used_pids: Dictionary,
	pid_a: String,
	min_realm: int,
	player_id: String,
	abs_season: int,
	skip_traveling: bool,
	rng: RandomNumberGenerator
) -> String:
	if db == null or pid_a == "":
		return ""
	var pick_salt: int = rng.randi()
	var has_player: bool = player_id != ""
	var has_pcds: bool = not pair_cooldowns.is_empty()
	var has_used: bool = not used_pids.is_empty()
	var best_cid: String = ""
	var best_prio: int = 0
	var best_h: int = 0x7FFFFFFF

	for raw_t in db.ties_of_any(pid_a):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var prio: int = _hostile_tie_priority(td)
		if prio <= 0 or (best_cid != "" and prio < best_prio):
			continue
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		var other_id: String = tb if ta == pid_a else (ta if tb == pid_a else "")
		if other_id == "" or other_id == pid_a or (td.get("pin", null) is Dictionary and (td["pin"] as Dictionary).has("ket_nghia")):
			continue
		var h: int = RngUtils.stable_hash_continue(pick_salt, other_id) & 0x7FFFFFFF
		if best_cid != "" and prio == best_prio and (h > best_h or (h == best_h and other_id >= best_cid)):
			continue
		var pb_v: Variant = people_tbl.get(other_id, null)
		if not (pb_v is Dictionary):
			continue
		var pb: Dictionary = pb_v as Dictionary
		if pb.get("alive") != true or pb.get("is_beast") == true or pb.get("is_player") == true:
			continue
		if has_player and other_id == player_id:
			continue
		if skip_traveling and _has_active_travel(pb):
			continue
		if min_realm > 0 and int(pb.get("realm_index", 0)) < min_realm:
			continue
		if has_used and used_pids.has(other_id):
			continue
		if claims.has(other_id) and _is_claimed_in_map(claims, other_id, abs_season):
			continue
		if has_pcds and int(pair_cooldowns.get(_pair_key(pid_a, other_id), -1)) > abs_season:
			continue
		best_prio = prio
		best_h = h
		best_cid = other_id
	return best_cid


static func _pick_organic_pair_fast(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	sects_tbl: Dictionary,
	claims: Dictionary,
	pair_cooldowns: Dictionary,
	fam_def: Dictionary,
	player_id: String,
	abs_season: int,
	year: int,
	max_pid_num: int,
	use_o1_probes: bool,
	small_sorted_ids: Array[String],
	rng: RandomNumberGenerator,
	age_soa_dirty: bool = false,
	slots_view_ro: Dictionary = {}
) -> Array[String]:
	var fam_id: String = str(fam_def.get("id", ""))
	var min_realm: int = int(fam_def.get("min_realm", 0))
	var is_romance: bool = bool(fam_def.get("is_romance", false))
	var is_sect_schism: bool = fam_id == "sect_schism"
	var is_mentor_betrayal: bool = fam_id == "mentor_betrayal"
	var is_prodigy_rivalry: bool = fam_id == "prodigy_rivalry"
	var is_blood_vendetta: bool = fam_id == "blood_vendetta"
	var is_fallen_revival: bool = fam_id == "fallen_sect_revival"
	var has_player: bool = player_id != ""

	var sample: Array[String] = []
	var sample_recs: Array[Dictionary] = []
	var late_era: bool = year >= 1350
	if use_o1_probes:
		# Probe deterministic IDs in O(1): 6 candidates for role-constrained families, 4 for sect_schism,
		# 3 for romance/late-era, 2 for unconstrained families.
		var target_sample: int = 2
		if is_mentor_betrayal or is_prodigy_rivalry or is_fallen_revival or is_blood_vendetta:
			target_sample = 6
		elif is_sect_schism:
			target_sample = 4
		elif is_romance or late_era:
			target_sample = 3
		var max_probes: int = 96 if (min_realm > 0 or is_romance or is_sect_schism or is_mentor_betrayal or is_prodigy_rivalry or is_fallen_revival) else 48
		var used_nat_probe: bool = false
		if not is_romance and WorldSimBackend.is_native_available():
			var in_tk_p: bool = not _tick_nat.is_empty()
			var ag_nat_ok: bool = bool(_tick_nat["ag_nat_ok"]) if in_tk_p else db.is_agency_native_ready()
			var np_p: Dictionary = _arc_probe_nat_params
			np_p["db_id"] = int(_tick_nat["db_id"]) if in_tk_p else (db.get_instance_id() if ag_nat_ok else 0)
			np_p["people_tbl"] = people_tbl
			np_p["claims"] = claims
			np_p["slot_recs"] = _tick_nat["slot_recs"] if in_tk_p else (db.slot_records_view() if ag_nat_ok else [])
			np_p["slot_ids"] = _tick_nat["slot_ids"] if in_tk_p else (db.slot_ids_view() if ag_nat_ok else PackedStringArray())
			np_p["abs_season"] = abs_season; np_p["max_pid_num"] = max_pid_num; np_p["max_probes"] = max_probes
			np_p["target_sample"] = target_sample; np_p["min_realm"] = min_realm
			np_p["is_sect_schism"] = is_sect_schism; np_p["skip_traveling"] = true
			np_p["player_id"] = player_id; np_p["rng_state"] = rng.state
			var np_res: Dictionary = WorldSimBackend.arc_sample_o1_candidates(np_p)
			if not np_res.is_empty():
				used_nat_probe = true
				rng.state = int(np_res["rng_state"])
				var sids_n: PackedStringArray = np_res["sample_ids"] as PackedStringArray
				var srecs_n: Array = np_res["sample_recs"] as Array
				for si_n in sids_n.size():
					sample.append(sids_n[si_n])
					sample_recs.append(srecs_n[si_n] as Dictionary)
		if not used_nat_probe:
			for _probe in max_probes:
				var cand_id: String = "p" + str(rng.randi_range(1, max_pid_num))
				var pv: Variant = people_tbl.get(cand_id, null)
				if not (pv is Dictionary):
					continue
				var p: Dictionary = pv as Dictionary
				if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
					continue
				if _has_active_travel(p):
					continue
				if min_realm > 0 and int(p.get("realm_index", 0)) < min_realm:
					continue
				if has_player and cand_id == player_id:
					continue
				if is_sect_schism:
					var sv_req: Variant = p.get("sect_id", null)
					if sv_req == null or str(sv_req).strip_edges() == "":
						continue
				if sample.has(cand_id):
					continue
				if claims.has(cand_id) and _is_claimed_in_map(claims, cand_id, abs_season):
					continue
				if is_romance and not _is_single_romance_eligible_fast(db, gd, sects_tbl, p, cand_id, player_id, abs_season, age_soa_dirty, slots_view_ro):
					continue
				sample.append(cand_id)
				sample_recs.append(p)
				if sample.size() >= target_sample:
					break
	else:
		var seen: Dictionary = {}
		var n_s: int = small_sorted_ids.size()
		if n_s < 2:
			return []
		var start_idx: int = rng.randi_range(0, n_s - 1)
		var small_target: int = 8 if (is_mentor_betrayal or is_prodigy_rivalry or is_fallen_revival or is_blood_vendetta) else 6
		for off in mini(n_s, 64):
			var cand_id: String = small_sorted_ids[(start_idx + off) % n_s]
			if seen.has(cand_id):
				continue
			seen[cand_id] = true
			var pv: Variant = people_tbl.get(cand_id, null)
			if not (pv is Dictionary):
				continue
			var p: Dictionary = pv as Dictionary
			if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
				continue
			if _has_active_travel(p):
				continue
			if has_player and cand_id == player_id:
				continue
			if claims.has(cand_id) and _is_claimed_in_map(claims, cand_id, abs_season):
				continue
			if min_realm > 0 and int(p.get("realm_index", 0)) < min_realm:
				continue
			if is_sect_schism:
				var sv_req2: Variant = p.get("sect_id", null)
				if sv_req2 == null or str(sv_req2).strip_edges() == "":
					continue
			if is_romance and not _is_single_romance_eligible_fast(db, gd, sects_tbl, p, cand_id, player_id, abs_season, age_soa_dirty, slots_view_ro):
				continue
			sample.append(cand_id)
			sample_recs.append(p)
			if sample.size() >= small_target:
				break

	var sample_n: int = sample.size()
	if sample_n == 0 or (not is_sect_schism and not is_mentor_betrayal and not is_blood_vendetta and sample_n < 2):
		return []

	# Score lead_a candidates with family-appropriate affinity & late-era generational turnover.
	var has_pcds: bool = not pair_cooldowns.is_empty()
	var best_a_idx: int = 0
	var best_a_score: float = -100.0
	for i in sample_n:
		var cp: Dictionary = sample_recs[i]
		var sc: float = 1.0
		if is_fallen_revival:
			sc += _fallen_sect_affinity(cp, sects_tbl)
		elif is_prodigy_rivalry:
			sc += _prodigy_actor_score(db, cp, sample[i], age_soa_dirty, slots_view_ro)
		if late_era:
			var born_v: Variant = cp.get("born_year", null)
			var born_y: int = (
				int(born_v)
				if (born_v is int or born_v is float)
				else (year - int(floorf(_logical_age_readonly(db, cp, sample[i], age_soa_dirty, slots_view_ro))))
			)
			if born_y >= 1350:
				sc += 1.2
		if not is_prodigy_rivalry and (int(cp.get("realm_index", 0)) >= 2 or cp.get("cast_key", "") != ""):
			sc += 0.4
		if sc > best_a_score:
			best_a_score = sc
			best_a_idx = i

	# 1) sect_schism: strictly require sect_a != "" and sect_b == sect_a via WorldDB.inheritance_by_sect_view().
	if is_sect_schism:
		for step in sample_n:
			var idx: int = (best_a_idx + step) % sample_n
			var cand_a: String = sample[idx]
			var pa_s: Dictionary = sample_recs[idx]
			var sa_v: Variant = pa_s.get("sect_id", "")
			var sect_a: String = sa_v if sa_v is String else ("" if sa_v == null else str(sa_v).strip_edges())
			if sect_a == "":
				continue
			var peer_b: String = _pick_same_sect_peer_fast(
				db, claims, pair_cooldowns, _EMPTY_DICT, cand_a, sect_a, min_realm, player_id, abs_season, true, rng
			)
			if peer_b != "":
				return [cand_a, peer_b]
		return []

	# 2) mentor_betrayal: check existing unclaimed su_do tie first (orienting master -> disciple),
	#    then fall back to clear seniority gap (realm_a > realm_b or age_a >= age_b + 15, swapping if needed; reject if neither).
	#    Enforce trait-weighted betrayal: loyal/trung_nghia/righteous disciples NEVER betray unprovoked (`0.0` weight).
	if is_mentor_betrayal:
		var best_mb_a: String = ""
		var best_mb_b: String = ""
		var best_mb_w: float = 0.0
		for step in sample_n:
			var idx: int = (best_a_idx + step) % sample_n
			var sudo_pair: Dictionary = _pick_su_do_partner_fast(
				db, people_tbl, claims, pair_cooldowns, _EMPTY_DICT, sample[idx], sample_recs[idx], min_realm, player_id, abs_season, true, rng
			)
			if not sudo_pair.is_empty():
				var mb_a: String = str(sudo_pair["lead_a"])
				var mb_b: String = str(sudo_pair["lead_b"])
				var pb_mb_v: Variant = people_tbl.get(mb_b, null)
				var pb_mb: Dictionary = pb_mb_v as Dictionary if pb_mb_v is Dictionary else {}
				var w_mb: float = _mentor_betrayal_trait_weight(db, pb_mb, mb_b, mb_a)
				if w_mb > best_mb_w:
					best_mb_w = w_mb
					best_mb_a = mb_a
					best_mb_b = mb_b
		if best_mb_a != "":
			return [best_mb_a, best_mb_b]
		if sample_n < 2:
			return []
		for step_a in sample_n:
			var ia: int = (best_a_idx + step_a) % sample_n
			var ida: String = sample[ia]
			var pa_m: Dictionary = sample_recs[ia]
			for ib in range(ia + 1, sample_n):
				var idb: String = sample[ib]
				if has_pcds and int(pair_cooldowns.get(_pair_key(ida, idb), -1)) > abs_season:
					continue
				var pb_m: Dictionary = sample_recs[ib]
				if _has_seniority_over(db, pa_m, ida, pb_m, idb, age_soa_dirty, slots_view_ro):
					var w_ab: float = _mentor_betrayal_trait_weight(db, pb_m, idb, ida)
					if w_ab > best_mb_w:
						best_mb_w = w_ab
						best_mb_a = ida
						best_mb_b = idb
				elif _has_seniority_over(db, pb_m, idb, pa_m, ida, age_soa_dirty, slots_view_ro):
					var w_ba: float = _mentor_betrayal_trait_weight(db, pa_m, ida, idb)
					if w_ba > best_mb_w:
						best_mb_w = w_ba
						best_mb_a = idb
						best_mb_b = ida
		if best_mb_a != "":
			return [best_mb_a, best_mb_b]
		return []

	# 3) blood_vendetta: prefer existing unclaimed hostile tie partners (feud, enmity, rival, betrayal, vendetta)
	#    before falling back to random peers.
	if is_blood_vendetta:
		for step in sample_n:
			var idx: int = (best_a_idx + step) % sample_n
			var cand_a: String = sample[idx]
			var hostile_b: String = _pick_hostile_tie_partner_fast(
				db, people_tbl, claims, pair_cooldowns, _EMPTY_DICT, cand_a, min_realm, player_id, abs_season, true, rng
			)
			if hostile_b != "":
				return [cand_a, hostile_b]

	if sample_n < 2:
		return []

	# 4) prodigy_rivalry: enforce abs(realm_a - realm_b) <= 1 & age plausibility, preferring younger/prodigy actors.
	if is_prodigy_rivalry:
		var best_p_a: String = ""
		var best_p_b: String = ""
		var best_p_sc: float = -1000.0
		for step_a in sample_n:
			var ia: int = (best_a_idx + step_a) % sample_n
			var ida: String = sample[ia]
			var pa_p: Dictionary = sample_recs[ia]
			var ra: int = int(pa_p.get("realm_index", 0))
			var sc_a: float = _prodigy_actor_score(db, pa_p, ida, age_soa_dirty, slots_view_ro)
			for ib in range(sample_n):
				if ib == ia:
					continue
				var idb: String = sample[ib]
				if has_pcds and int(pair_cooldowns.get(_pair_key(ida, idb), -1)) > abs_season:
					continue
				var pb_p: Dictionary = sample_recs[ib]
				if not _is_prodigy_rivalry_pair_valid(db, pa_p, ida, pb_p, idb, age_soa_dirty, slots_view_ro):
					continue
				var sc_pair: float = sc_a + _prodigy_actor_score(db, pb_p, idb, age_soa_dirty, slots_view_ro) + (0.8 if ra == int(pb_p.get("realm_index", 0)) else 0.0)
				if best_p_a == "" or sc_pair > best_p_sc:
					best_p_sc = sc_pair
					best_p_a = ida
					best_p_b = idb
			if best_p_a != "":
				break
		if best_p_a == "" or best_p_b == "":
			return []
		return [best_p_a, best_p_b]

	# 5) General families (including fallen_sect_revival affinity, forbidden_bond romance checks, blood_vendetta fallback).
	var best_a: String = sample[best_a_idx]
	var pa: Dictionary = sample_recs[best_a_idx]
	var sa_v2: Variant = pa.get("sect_id", "")
	var sect_a2: String = sa_v2 if sa_v2 is String else ("" if sa_v2 == null else str(sa_v2))
	var fsa_v: Variant = pa.get("former_sect_id", "")
	var former_a: String = fsa_v if fsa_v is String else ("" if fsa_v == null else str(fsa_v))
	var best_b: String = ""
	var best_b_score: float = -100.0
	for i in sample_n:
		if i == best_a_idx:
			continue
		var cid: String = sample[i]
		if has_pcds and int(pair_cooldowns.get(_pair_key(best_a, cid), -1)) > abs_season:
			continue
		var cp: Dictionary = sample_recs[i]
		if not _is_spouse_pair_allowed_for_family(db, pa, cp, best_a, cid, fam_id):
			continue
		if is_romance and not _can_pair_romance_fast(db, sects_tbl, pa, cp, best_a, cid, true):
			continue
		if (fam_id == "blood_vendetta" or fam_id == "sect_schism" or fam_id == "relic_scramble") and Ties.has_pin(db, best_a, cid, "ket_nghia"):
			continue
		var sc_b: float = 1.0
		if is_fallen_revival:
			sc_b += _fallen_sect_affinity(cp, sects_tbl)
			var fb_v: Variant = cp.get("former_sect_id", "")
			var former_b: String = fb_v if fb_v is String else ("" if fb_v == null else str(fb_v))
			if former_a != "" and former_b == former_a:
				sc_b += 1.2
			elif sect_a2 != "" and str(cp.get("sect_id", "")) == sect_a2:
				sc_b += 0.6
		if sc_b > best_b_score:
			best_b_score = sc_b
			best_b = cid

	if best_b == "":
		return []
	return [best_a, best_b]


static func _pick_partner_fast(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	sects_tbl: Dictionary,
	claims: Dictionary,
	pair_cooldowns: Dictionary,
	pid_a: String,
	pa: Dictionary,
	fam_def: Dictionary,
	player_id: String,
	abs_season: int,
	max_pid_num: int,
	use_o1_probes: bool,
	small_sorted_ids: Array[String],
	rng: RandomNumberGenerator,
	age_soa_dirty: bool = false,
	slots_view_ro: Dictionary = {},
	skip_traveling: bool = true
) -> String:
	var fam_id: String = str(fam_def.get("id", ""))
	var min_realm: int = int(fam_def.get("min_realm", 0))
	var is_romance: bool = bool(fam_def.get("is_romance", false))
	var is_sect_schism: bool = fam_id == "sect_schism"
	var is_mentor_betrayal: bool = fam_id == "mentor_betrayal"
	var is_prodigy_rivalry: bool = fam_id == "prodigy_rivalry"
	var is_blood_vendetta: bool = fam_id == "blood_vendetta"
	var is_fallen_revival: bool = fam_id == "fallen_sect_revival"

	# Family-specific O(1) indexed partner resolution BEFORE random probing.
	if is_sect_schism:
		var sa_v: Variant = pa.get("sect_id", "")
		var sect_a: String = sa_v if sa_v is String else ("" if sa_v == null else str(sa_v).strip_edges())
		if sect_a == "":
			return ""
		return _pick_same_sect_peer_fast(
			db, claims, pair_cooldowns, _EMPTY_DICT, pid_a, sect_a, min_realm, player_id, abs_season, skip_traveling, rng
		)

	if is_mentor_betrayal:
		var sudo_pair: Dictionary = _pick_su_do_partner_fast(
			db, people_tbl, claims, pair_cooldowns, _EMPTY_DICT, pid_a, pa, min_realm, player_id, abs_season, skip_traveling, rng
		)
		if not sudo_pair.is_empty():
			var mb_b_id: String = str(sudo_pair["lead_b"])
			var mb_a_id: String = str(sudo_pair["lead_a"])
			var pb_mb2_v: Variant = people_tbl.get(mb_b_id, null)
			var pb_mb2: Dictionary = pb_mb2_v as Dictionary if pb_mb2_v is Dictionary else {}
			if _mentor_betrayal_trait_weight(db, pb_mb2, mb_b_id, mb_a_id) > 0.0:
				return str(sudo_pair["other"])
			return ""

	if is_blood_vendetta:
		var hostile_b: String = _pick_hostile_tie_partner_fast(
			db, people_tbl, claims, pair_cooldowns, _EMPTY_DICT, pid_a, min_realm, player_id, abs_season, skip_traveling, rng
		)
		if hostile_b != "":
			return hostile_b

	var want_best_of: int = 6 if (is_prodigy_rivalry or is_fallen_revival) else 1
	var best_cand: String = ""
	var best_score: float = -1000.0
	var found_count: int = 0
	var ra_p: int = int(pa.get("realm_index", 0))
	var fsa_p: String = str(pa.get("former_sect_id", "")).strip_edges()

	if use_o1_probes:
		if not is_romance and not is_mentor_betrayal and not is_prodigy_rivalry and want_best_of <= 1 and WorldSimBackend.is_native_available():
			var ag_nat_ok_p: bool = db.is_agency_native_ready()
			var np_p: Dictionary = WorldSimBackend.arc_sample_o1_candidates({
				"db_id": db.get_instance_id() if ag_nat_ok_p else 0,
				"people_tbl": people_tbl,
				"claims": claims,
				"pair_cooldowns": pair_cooldowns,
				"slot_recs": db.slot_records_view() if ag_nat_ok_p else [],
				"slot_ids": db.slot_ids_view() if ag_nat_ok_p else PackedStringArray(),
				"abs_season": abs_season,
				"max_pid_num": max_pid_num,
				"max_probes": 96,
				"target_sample": 1,
				"min_realm": min_realm,
				"is_sect_schism": false,
				"skip_traveling": skip_traveling,
				"player_id": player_id,
				"exclude_pid": pid_a,
				"rng_state": rng.state,
			})
			if not np_p.is_empty():
				rng.state = int(np_p["rng_state"])
				var sids_p: PackedStringArray = np_p["sample_ids"] as PackedStringArray
				return (sids_p[0] if _is_spouse_pair_allowed_for_family(db, pa, people_tbl.get(sids_p[0], _EMPTY_DICT) as Dictionary, pid_a, sids_p[0], fam_id) else "") if not sids_p.is_empty() else ""
		var has_player_p: bool = player_id != ""
		var has_pcds_p: bool = not pair_cooldowns.is_empty()
		for _probe in 96:
			var cand_id: String = "p" + str(rng.randi_range(1, max_pid_num))
			if cand_id == pid_a:
				continue
			var pv: Variant = people_tbl.get(cand_id, null)
			if not (pv is Dictionary):
				continue
			var pb: Dictionary = pv as Dictionary
			if pb.get("alive") != true or pb.get("is_beast") == true or pb.get("is_player") == true:
				continue
			if skip_traveling and _has_active_travel(pb):
				continue
			if min_realm > 0 and int(pb.get("realm_index", 0)) < min_realm:
				continue
			if has_player_p and cand_id == player_id:
				continue
			if claims.has(cand_id) and _is_claimed_in_map(claims, cand_id, abs_season):
				continue
			if has_pcds_p and int(pair_cooldowns.get(_pair_key(pid_a, cand_id), -1)) > abs_season:
				continue
			if not _is_spouse_pair_allowed_for_family(db, pa, pb, pid_a, cand_id, fam_id):
				continue
			if is_romance:
				if not _is_single_romance_eligible_fast(db, gd, sects_tbl, pb, cand_id, player_id, abs_season, age_soa_dirty, slots_view_ro):
					continue
				if not _can_pair_romance_fast(db, sects_tbl, pa, pb, pid_a, cand_id, true):
					continue
			elif is_mentor_betrayal:
				var ab_ok: bool = (
					_has_seniority_over(db, pa, pid_a, pb, cand_id, age_soa_dirty, slots_view_ro)
					and _mentor_betrayal_trait_weight(db, pb, cand_id, pid_a) > 0.0
				)
				var ba_ok: bool = (
					_has_seniority_over(db, pb, cand_id, pa, pid_a, age_soa_dirty, slots_view_ro)
					and _mentor_betrayal_trait_weight(db, pa, pid_a, cand_id) > 0.0
				)
				if not ab_ok and not ba_ok:
					continue
			elif is_prodigy_rivalry:
				if not _is_prodigy_rivalry_pair_valid(db, pa, pid_a, pb, cand_id, age_soa_dirty, slots_view_ro):
					continue
			if want_best_of <= 1:
				return cand_id
			var sc: float = 0.0
			if is_prodigy_rivalry:
				sc = _prodigy_actor_score(db, pb, cand_id, age_soa_dirty, slots_view_ro) + (0.8 if ra_p == int(pb.get("realm_index", 0)) else 0.0)
			elif is_fallen_revival:
				sc = _fallen_sect_affinity(pb, sects_tbl)
				if fsa_p != "" and str(pb.get("former_sect_id", "")).strip_edges() == fsa_p:
					sc += 1.2
			if best_cand == "" or sc > best_score:
				best_score = sc
				best_cand = cand_id
			found_count += 1
			if found_count >= want_best_of:
				break
		return best_cand

	var seen: Dictionary = {pid_a: true}
	var n_s: int = small_sorted_ids.size()
	if n_s == 0:
		return ""
	var start_idx: int = rng.randi_range(0, n_s - 1)
	for off in n_s:
		var cand_id: String = small_sorted_ids[(start_idx + off) % n_s]
		if seen.has(cand_id):
			continue
		seen[cand_id] = true
		var pv: Variant = people_tbl.get(cand_id, null)
		if not (pv is Dictionary):
			continue
		var pb: Dictionary = pv as Dictionary
		if not _is_eligible_actor(pb, player_id) or _is_claimed_in_map(claims, cand_id, abs_season):
			continue
		if skip_traveling and _has_active_travel(pb):
			continue
		if int(pb.get("realm_index", 0)) < min_realm:
			continue
		if int(pair_cooldowns.get(_pair_key(pid_a, cand_id), -1)) > abs_season:
			continue
		if not _is_spouse_pair_allowed_for_family(db, pa, pb, pid_a, cand_id, fam_id):
			continue
		if is_romance:
			if not _is_single_romance_eligible_fast(db, gd, sects_tbl, pb, cand_id, player_id, abs_season, age_soa_dirty, slots_view_ro):
				continue
			if not _can_pair_romance_fast(db, sects_tbl, pa, pb, pid_a, cand_id, true):
				continue
		elif is_mentor_betrayal:
			var ab_ok2: bool = (
				_has_seniority_over(db, pa, pid_a, pb, cand_id, age_soa_dirty, slots_view_ro)
				and _mentor_betrayal_trait_weight(db, pb, cand_id, pid_a) > 0.0
			)
			var ba_ok2: bool = (
				_has_seniority_over(db, pb, cand_id, pa, pid_a, age_soa_dirty, slots_view_ro)
				and _mentor_betrayal_trait_weight(db, pa, pid_a, cand_id) > 0.0
			)
			if not ab_ok2 and not ba_ok2:
				continue
		elif is_prodigy_rivalry:
			if not _is_prodigy_rivalry_pair_valid(db, pa, pid_a, pb, cand_id, age_soa_dirty, slots_view_ro):
				continue
		if want_best_of <= 1:
			return cand_id
		var sc2: float = 0.0
		if is_prodigy_rivalry:
			sc2 = _prodigy_actor_score(db, pb, cand_id, age_soa_dirty, slots_view_ro) + (0.8 if ra_p == int(pb.get("realm_index", 0)) else 0.0)
		elif is_fallen_revival:
			sc2 = _fallen_sect_affinity(pb, sects_tbl)
			if fsa_p != "" and str(pb.get("former_sect_id", "")).strip_edges() == fsa_p:
				sc2 += 1.2
		if best_cand == "" or sc2 > best_score:
			best_score = sc2
			best_cand = cand_id
		found_count += 1
		if found_count >= want_best_of:
			break
	return best_cand


static func _pick_bootstrap_pair(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	sects_tbl: Dictionary,
	claims: Dictionary,
	used_pids: Dictionary,
	eligible_all: Array[String],
	eligible_r1: Array[String],
	all_cursor: int,
	r1_cursor: int,
	fam_id: String,
	min_realm: int,
	is_romance: bool,
	player_id: String,
	abs_season: int,
	rng: RandomNumberGenerator
) -> Array[String]:
	var pool: Array[String] = eligible_r1 if min_realm >= 1 else eligible_all
	var start_i: int = r1_cursor if min_realm >= 1 else all_cursor
	var n: int = pool.size()
	var is_sect_schism: bool = fam_id == "sect_schism"
	var is_mentor_betrayal: bool = fam_id == "mentor_betrayal"
	var is_prodigy_rivalry: bool = fam_id == "prodigy_rivalry"
	var is_blood_vendetta: bool = fam_id == "blood_vendetta"
	var is_fallen_revival: bool = fam_id == "fallen_sect_revival"
	var empty_pcds: Dictionary = {}
	var empty_slots: Dictionary = {}

	# 1) sect_schism: require sect_a != "" and same-sect peer from WorldDB.inheritance_by_sect_view().
	if is_sect_schism:
		for i in range(start_i, n):
			var cid: String = pool[i]
			if used_pids.has(cid) or _is_claimed_in_map(claims, cid, abs_season):
				continue
			var pv: Variant = people_tbl.get(cid, null)
			if not (pv is Dictionary):
				continue
			var p: Dictionary = pv as Dictionary
			if not _is_eligible_actor(p, player_id):
				continue
			var sect_a: String = str(p.get("sect_id", "")).strip_edges()
			if sect_a == "":
				continue
			var peer_b: String = _pick_same_sect_peer_fast(
				db, claims, empty_pcds, used_pids, cid, sect_a, min_realm, player_id, abs_season, false, rng
			)
			if peer_b != "":
				return [cid, peer_b]
		return []

	# Pick lead_a (preferring fallen/weakened sect for fallen_sect_revival, younger/prodigy for prodigy_rivalry).
	var pid_a: String = ""
	var pa: Dictionary = {}
	var idx_a: int = -1
	if is_fallen_revival or is_prodigy_rivalry:
		var best_a_sc: float = -1000.0
		var scanned: int = 0
		for i in range(start_i, n):
			var cid: String = pool[i]
			if used_pids.has(cid) or _is_claimed_in_map(claims, cid, abs_season):
				continue
			var pv: Variant = people_tbl.get(cid, null)
			if not (pv is Dictionary):
				continue
			var p: Dictionary = pv as Dictionary
			if not _is_eligible_actor(p, player_id):
				continue
			var sc: float = (
				_fallen_sect_affinity(p, sects_tbl)
				if is_fallen_revival
				else _prodigy_actor_score(db, p, cid, false, empty_slots)
			)
			if pid_a == "" or sc > best_a_sc:
				best_a_sc = sc
				pid_a = cid
				pa = p
				idx_a = i
			scanned += 1
			if scanned >= 32 and best_a_sc >= 1.5:
				break
			if scanned >= 64:
				break
	else:
		for i in range(start_i, n):
			var cid: String = pool[i]
			if used_pids.has(cid) or _is_claimed_in_map(claims, cid, abs_season):
				continue
			var pv: Variant = people_tbl.get(cid, null)
			if not (pv is Dictionary):
				continue
			var p: Dictionary = pv as Dictionary
			if not _is_eligible_actor(p, player_id):
				continue
			if is_romance and not _is_single_romance_eligible(db, gd, sects_tbl, p, cid, player_id, abs_season):
				continue
			pid_a = cid
			pa = p
			idx_a = i
			break
	if pid_a == "":
		return []

	# 2) mentor_betrayal: su_do tie first (oriented master -> disciple), then seniority gap.
	# Retry subsequent eligible candidates only when the first candidate cannot form a valid pair.
	if is_mentor_betrayal:
		for i_mb in range(idx_a, n):
			var mb_a: String = pool[i_mb]
			var mb_pa: Dictionary
			if i_mb == idx_a:
				mb_a = pid_a
				mb_pa = pa
			else:
				if used_pids.has(mb_a) or _is_claimed_in_map(claims, mb_a, abs_season):
					continue
				var mb_pv: Variant = people_tbl.get(mb_a, null)
				if not (mb_pv is Dictionary):
					continue
				mb_pa = mb_pv as Dictionary
				if not _is_eligible_actor(mb_pa, player_id):
					continue
			var sudo_pair: Dictionary = _pick_su_do_partner_fast(
				db, people_tbl, claims, empty_pcds, used_pids, mb_a, mb_pa, min_realm, player_id, abs_season, false, rng
			)
			if not sudo_pair.is_empty():
				var b_la: String = str(sudo_pair["lead_a"])
				var b_lb: String = str(sudo_pair["lead_b"])
				var b_pb_v: Variant = people_tbl.get(b_lb, null)
				if b_pb_v is Dictionary and _mentor_betrayal_trait_weight(db, b_pb_v as Dictionary, b_lb, b_la) > 0.0:
					return [b_la, b_lb]
			for j in range(i_mb + 1, n):
				var cid_b: String = pool[j]
				if cid_b == mb_a or used_pids.has(cid_b) or _is_claimed_in_map(claims, cid_b, abs_season):
					continue
				var pb_v: Variant = people_tbl.get(cid_b, null)
				if not (pb_v is Dictionary):
					continue
				var pb: Dictionary = pb_v as Dictionary
				if not _is_eligible_actor(pb, player_id):
					continue
				if (
					_has_seniority_over(db, mb_pa, mb_a, pb, cid_b, false, empty_slots)
					and _mentor_betrayal_trait_weight(db, pb, cid_b, mb_a) > 0.0
				):
					return [mb_a, cid_b]
				if (
					_has_seniority_over(db, pb, cid_b, mb_pa, mb_a, false, empty_slots)
					and _mentor_betrayal_trait_weight(db, mb_pa, mb_a, cid_b) > 0.0
				):
					return [cid_b, mb_a]
		return []

	# 3) blood_vendetta: hostile tie partner first before random pool peer.
	if is_blood_vendetta:
		var hostile_b: String = _pick_hostile_tie_partner_fast(
			db, people_tbl, claims, empty_pcds, used_pids, pid_a, min_realm, player_id, abs_season, false, rng
		)
		if hostile_b != "":
			return [pid_a, hostile_b]

	# 4) General / prodigy_rivalry / fallen_sect_revival / romance partner scan.
	var best_b: String = ""
	var best_b_sc: float = -1000.0
	var scanned_b: int = 0
	var ra_b: int = int(pa.get("realm_index", 0))
	for j in range(start_i, n):
		if j == idx_a:
			continue
		var cid_b: String = pool[j]
		if cid_b == pid_a or used_pids.has(cid_b) or _is_claimed_in_map(claims, cid_b, abs_season):
			continue
		var pb_v: Variant = people_tbl.get(cid_b, null)
		if not (pb_v is Dictionary):
			continue
		var pb: Dictionary = pb_v as Dictionary
		if not _is_eligible_actor(pb, player_id):
			continue
		if not _is_spouse_pair_allowed_for_family(db, pa, pb, pid_a, cid_b, fam_id):
			continue
		if is_romance:
			if not _is_single_romance_eligible(db, gd, sects_tbl, pb, cid_b, player_id, abs_season):
				continue
			if not _can_pair_romance_fast(db, sects_tbl, pa, pb, pid_a, cid_b):
				continue
			return [pid_a, cid_b]
		if is_prodigy_rivalry:
			if not _is_prodigy_rivalry_pair_valid(db, pa, pid_a, pb, cid_b, false, empty_slots):
				continue
			var psc: float = _prodigy_actor_score(db, pb, cid_b, false, empty_slots) + (0.8 if ra_b == int(pb.get("realm_index", 0)) else 0.0)
			if best_b == "" or psc > best_b_sc:
				best_b_sc = psc
				best_b = cid_b
			scanned_b += 1
			if scanned_b >= 12:
				return [pid_a, best_b]
			continue
		if is_fallen_revival:
			var fsc: float = _fallen_sect_affinity(pb, sects_tbl)
			if best_b == "" or fsc > best_b_sc:
				best_b_sc = fsc
				best_b = cid_b
			scanned_b += 1
			if scanned_b >= 12 or fsc >= 3.0:
				return [pid_a, best_b]
			continue
		return [pid_a, cid_b]
	if best_b != "":
		return [pid_a, best_b]
	return []


static func _build_sorted_eligible_ids(
	people_tbl: Dictionary, claims: Dictionary, player_id: String, abs_season: int
) -> Array[String]:
	var out: Array[String] = []
	for raw_pid in people_tbl:
		var pv: Variant = people_tbl[raw_pid]
		if not (pv is Dictionary):
			continue
		var pid: String = str(raw_pid)
		if _is_eligible_actor(pv as Dictionary, player_id) and not _is_claimed_in_map(claims, pid, abs_season):
			out.append(pid)
	out.sort()
	return out


# --- Talisman, Death Settlement & Replay Capture Helpers ------------------------------------------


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


static func _arc_family_cause_key(fam_id: String) -> String:
	match fam_id.strip_edges().to_lower():
		"blood_vendetta":
			return "blood_feud"
		"relic_scramble", "hermit_inheritance":
			return "relic_claim"
		"mentor_betrayal":
			return "broken_oath"
		"prodigy_rivalry":
			return "rivalry"
		"sect_schism", "fallen_sect_revival":
			return "sect_standing"
		"forbidden_bond":
			return "forbidden_bond"
		_:
			return "rivalry"


## Restricts active `dao_lu` spouses strictly to fitting arc families (`forbidden_bond`,
## `mentor_betrayal`), preventing generic `"long contest"` rivalry / vendetta / scramble arcs (`#3b(f)`).
static func _is_spouse_pair_allowed_for_family(
	db: WorldDB, pa: Dictionary, pb: Dictionary, pid_a: String, pid_b: String, fam_id: String
) -> bool:
	if fam_id == "forbidden_bond" or fam_id == "mentor_betrayal":
		return true
	if str(pa.get("spouse_id", "")).strip_edges() == pid_b or str(pb.get("spouse_id", "")).strip_edges() == pid_a:
		return false
	var t_sp: Dictionary = db.tie_between(pid_a, pid_b)
	return t_sp.is_empty() or not (t_sp.get("pin", null) is Dictionary and ((t_sp["pin"] as Dictionary).has("dao_lu") or (t_sp["pin"] as Dictionary).has("ket_nghia")))


static func _settle_arc_duel_death(
	db: WorldDB,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	ticker: Object,
	year: int,
	season: int,
	place_id: String,
	winner_id: String,
	loser_id: String,
	cause_ref: String,
	ties_on: bool,
	money_opt: MoneyLedger = null,
	cause_key_opt: String = "",
	arc_id_opt: String = "",
	fam_id_opt: String = ""
) -> Array:
	var eids: Array = []
	var loser_mut: Dictionary = db.get_record("people", loser_id)
	if loser_mut.is_empty():
		return eids
	var eff_ck: String = cause_key_opt if cause_key_opt != "" else _arc_family_cause_key(fam_id_opt)
	var kill_args: Dictionary = {"a": winner_id, "b": loser_id, "place": place_id}
	if eff_ck != "":
		kill_args["cause_key"] = eff_ck
		kill_args["cause_kind"] = eff_ck
	if arc_id_opt != "":
		kill_args["arc_id"] = arc_id_opt
	if fam_id_opt != "":
		kill_args["arc_family"] = fam_id_opt
	if ticker is WorldTicker:
		var death_eids_wt: Array = (ticker as WorldTicker).npc_death(
			loser_mut,
			year,
			season,
			"Tử trận",
			"duel",
			winner_id,
			"tick_duel_kill",
			kill_args,
			null,
			null,
			money_opt
		)
		for deid in death_eids_wt:
			var ds: String = deid if deid is String else str(deid)
			eids.append(ds)
			_stamp_kill_event_cause(db, ds, eff_ck, arc_id_opt, fam_id_opt)
		return eids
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
			kill_args,
			null,
			null,
			money_opt
		)
		for deid in death_eids:
			var ds2: String = deid if deid is String else str(deid)
			eids.append(ds2)
			_stamp_kill_event_cause(db, ds2, eff_ck, arc_id_opt, fam_id_opt)
		return eids

	# Deterministic headless fallback when invoked directly without a WorldTicker instance.
	db.sync_purse(loser_id)
	loser_mut["alive"] = false
	db.mark_dead(loser_id)
	loser_mut["death_cause"] = "Tử trận"
	loser_mut["death_year"] = year
	loser_mut["death_season"] = season
	db.put("people", loser_mut)
	Families.apply_widow_transition(null, db, loser_mut)
	var winner_v: Variant = people_tbl.get(winner_id, null)
	var winner_name: String = str((winner_v as Dictionary).get("name", winner_id)) if winner_v is Dictionary else winner_id
	var place_v: Variant = places_tbl.get(place_id, null)
	var place_name: String = str((place_v as Dictionary).get("name", place_id)) if place_v is Dictionary else place_id
	var deid_fb: String = db.log_event_owned(
		year,
		season,
		"npc_agency_death",
		"%s was slain by %s at %s." % [str(loser_mut.get("name", loser_id)), winner_name, place_name],
		[winner_id, loser_id],
		[place_id] if place_id != "" else [],
		[],
		{
			"a": winner_id,
			"b": loser_id,
			"killer": winner_id,
			"loser": loser_id,
			"place": place_id,
			"cause": "duel",
			"cause_key": eff_ck,
			"cause_kind": eff_ck,
			"arc_id": arc_id_opt,
			"arc_family": fam_id_opt,
			"cause_ref": cause_ref,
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
	return eids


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
			for wk in wl as Dictionary:
				var wks: String = str(wk).strip_edges()
				if wks != "":
					out[wks] = true
	return out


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
			"arc_duel",
			"reenactment",
			seed_str,
			cause_ref
		)


# --- Tie Effects & Romance Eligibility Helpers ----------------------------------------------------


static func _is_single_romance_eligible_fast(
	db: WorldDB,
	gd: GameData,
	sects_tbl: Dictionary,
	p: Dictionary,
	pid: String,
	player_id: String,
	abs_season: int,
	age_soa_dirty: bool,
	slots_view_ro: Dictionary
) -> bool:
	if player_id != "" and _CastLifeEngine.is_player_courting(db, gd, pid, player_id, [], abs_season):
		return false
	var a: float = float(p.get("age", InteractionRules.ROMANCE_MIN_AGE))
	if a < InteractionRules.ROMANCE_MIN_AGE:
		if age_soa_dirty:
			var sl_v: Variant = slots_view_ro.get(pid, null)
			if sl_v == null or db.get_s2_age_slot(int(sl_v)) < InteractionRules.ROMANCE_MIN_AGE:
				return false
		else:
			return false
	var ms_v: Variant = p.get("marital_status", null)
	if ms_v != null:
		var ms_raw: String = ms_v if ms_v is String else str(ms_v)
		if ms_raw != "" and ms_raw != "single":
			var ms: String = ms_raw.strip_edges().to_lower()
			if ms == "married" or ms in InteractionRules.DUAL_CULT_MARITAL_BLOCKS:
				return false
	var sid_v: Variant = p.get("sect_id", null)
	var sid: String = sid_v if sid_v is String else ("" if sid_v == null else str(sid_v))
	if sid != "":
		var srec_v: Variant = sects_tbl.get(sid, null)
		if srec_v is Dictionary:
			var pol_v: Variant = (srec_v as Dictionary).get("marriage_policy", null)
			if pol_v != null:
				var pol: String = (pol_v as String).strip_edges().to_lower() if pol_v is String else str(pol_v).strip_edges().to_lower()
				if pol == "celibate_strict":
					return false
				if pol == "celibate_elders":
					var rk_a: String = str(p.get("authored_rank", "")).strip_edges().to_lower()
					var rk_s: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
					if (
						rk_a in Ties.DAO_LU_CELIBATE_ELDER_RANKS
						or rk_s in Ties.DAO_LU_CELIBATE_ELDER_RANKS
						or rk_a in InteractionRules.CELIBATE_ELDER_RANKS
						or rk_s in InteractionRules.CELIBATE_ELDER_RANKS
					):
						return false
	if db.has_hook_ties(pid) and Ties.dao_lu_of(db, pid) != "":
		return false
	return true


static func _is_single_romance_eligible(
	db: WorldDB,
	gd: GameData,
	sects_tbl: Dictionary,
	p: Dictionary,
	pid: String,
	player_id: String,
	abs_season: int
) -> bool:
	var age_dirty: bool = db != null and db.has_dirty_ages() and db.is_people_soa_ready() and db.are_person_slots_ready()
	var slots_ro: Dictionary = db.person_slots_view() if age_dirty else {}
	return _is_single_romance_eligible_fast(db, gd, sects_tbl, p, pid, player_id, abs_season, age_dirty, slots_ro)


static func _can_pair_romance_fast(
	db: WorldDB,
	sects_tbl: Dictionary,
	pa: Dictionary,
	pb: Dictionary,
	pid_a: String,
	pid_b: String,
	skip_celibacy: bool = false
) -> bool:
	if pid_a == "" or pid_b == "" or pid_a == pid_b:
		return false
	if str(pa.get("parent_id", "")) == pid_b or str(pb.get("parent_id", "")) == pid_a:
		return false
	if str(pa.get("master_id", "")) == pid_b or str(pb.get("master_id", "")) == pid_a:
		return false
	if db.has_living_child_fast(pid_a, pid_b) or db.has_living_child_fast(pid_b, pid_a):
		return false
	var t_rm: Dictionary = db.tie_between(pid_a, pid_b)
	var pin_rm_v: Variant = t_rm.get("pin", null) if not t_rm.is_empty() else null
	if pin_rm_v is Dictionary:
		var pin_rm: Dictionary = pin_rm_v as Dictionary
		if pin_rm.has("kin") or pin_rm.has("su_do") or pin_rm.has("ket_nghia") or pin_rm.has("dao_lu"):
			return false
	if str(pa.get("spouse_id", "")).strip_edges() == pid_b or str(pb.get("spouse_id", "")).strip_edges() == pid_a:
		return false
	if _NpcMemories.has_marriage_history_with(pa, pid_b, str(pb.get("cast_key", "")).strip_edges()) or _NpcMemories.has_marriage_history_with(pb, pid_a, str(pa.get("cast_key", "")).strip_edges()):
		return false
	if db.has_hook_ties(pid_a) and Ties.master_of(db, pid_a) == pid_b:
		return false
	if db.has_hook_ties(pid_b) and Ties.master_of(db, pid_b) == pid_a:
		return false
	if skip_celibacy:
		return true
	# Re-verify sect celibacy policies for both actors when caller did not already run single-actor checks.
	for rec in [pa, pb]:
		var sid: String = str((rec as Dictionary).get("sect_id", "")).strip_edges()
		if sid != "":
			var srec_v: Variant = sects_tbl.get(sid, null)
			if srec_v is Dictionary:
				var pol: String = str((srec_v as Dictionary).get("marriage_policy", "")).strip_edges().to_lower()
				if pol == "celibate_strict":
					return false
				if pol == "celibate_elders":
					var rk_a: String = str((rec as Dictionary).get("authored_rank", "")).strip_edges().to_lower()
					var rk_s: String = str((rec as Dictionary).get("sect_rank", "")).strip_edges().to_lower()
					if (
						rk_a in Ties.DAO_LU_CELIBATE_ELDER_RANKS
						or rk_s in Ties.DAO_LU_CELIBATE_ELDER_RANKS
						or rk_a in InteractionRules.CELIBATE_ELDER_RANKS
						or rk_s in InteractionRules.CELIBATE_ELDER_RANKS
					):
						return false
	return true


## Trait-weighted mentor betrayal propensity for disciple [param pb] against master [param pid_a].
## Loyal / trung_nghia / righteous disciples return `0.0` unless provoked (hostile tie or prior betrayal memory).
static func _mentor_betrayal_trait_weight(
	db: WorldDB, pb: Dictionary, pid_b: String, pid_a: String
) -> float:
	var is_provoked: bool = false
	if db != null and pid_a != "" and pid_b != "":
		var t: Dictionary = db.tie_between(pid_b, pid_a)
		if not t.is_empty():
			var fd_v: Variant = t.get("feud", null)
			if fd_v is Dictionary and (fd_v as Dictionary).has(pid_b):
				is_provoked = true
			else:
				var sf_v: Variant = t.get("soft", null)
				if sf_v is Dictionary and str((sf_v as Dictionary).get("kind", "")) == "enmity":
					var dir_v: Variant = (sf_v as Dictionary).get("dir", null)
					if dir_v is Dictionary and (dir_v as Dictionary).has(pid_b):
						is_provoked = true
	if not is_provoked and pid_a != "":
		var mems_v: Variant = pb.get("memories", null)
		if mems_v is Array:
			for raw_m in mems_v as Array:
				if raw_m is Dictionary and str((raw_m as Dictionary).get("kind", "")) == "betrayal":
					var mp_v: Variant = (raw_m as Dictionary).get("params", null)
					if mp_v is Dictionary:
						var mp: Dictionary = mp_v as Dictionary
						if str(mp.get("other_id", "")) == pid_a or str(mp.get("betrayer_id", "")) == pid_a:
							is_provoked = true
							break
	return NpcColocationResolver.betrayal_trait_weight(pb, is_provoked)


static func _enqueue_tie_fast(db: WorldDB, tie_queue_box: Array, change: Dictionary) -> void:
	if tie_queue_box.is_empty():
		TieTick.enqueue(db, change)
		return
	var q_items: Variant = tie_queue_box[0]
	if q_items == null:
		var q: Dictionary = db.get_record("world", TieTick.QUEUE)
		if q.is_empty():
			q = {"id": TieTick.QUEUE, "items": []}
			db.add("world", q)
		q_items = q["items"]
		tie_queue_box[0] = q_items
	(q_items as Array).append(change)


static func _apply_stage_tie_effect(
	db: WorldDB,
	gd: GameData,
	people_tbl: Dictionary,
	sects_tbl: Dictionary,
	tie_eff: String,
	lead_a: String,
	lead_b: String,
	ev_id: String,
	abs_season: int,
	player_id: String,
	tie_queue_box: Array = [],
	pa_opt: Variant = null,
	pb_opt: Variant = null
) -> bool:
	var cause: Dictionary = {"kind": "arc", "event": ev_id} if ev_id != "" else {"kind": "arc"}
	match tie_eff:
		"enmity":
			_enqueue_tie_fast(
				db, tie_queue_box,
				{"kind": "soft", "holder": lead_a, "other": lead_b, "sk": "enmity", "delta": 20, "cause": cause}
			)
			return true
		"feud":
			_enqueue_tie_fast(
				db, tie_queue_box,
				{"kind": "soft", "holder": lead_a, "other": lead_b, "sk": "enmity", "delta": 35, "deed": true, "cause": cause}
			)
			return true
		"rival":
			_enqueue_tie_fast(
				db, tie_queue_box,
				{"kind": "soft", "holder": lead_a, "other": lead_b, "sk": "rival", "delta": 18, "cause": cause}
			)
			return true
		"friend":
			_enqueue_tie_fast(
				db, tie_queue_box,
				{"kind": "soft", "holder": lead_a, "other": lead_b, "sk": "friend", "delta": 15, "cause": cause}
			)
			return true
		"ket_nghia":
			var pa_kn: Variant = pa_opt if pa_opt is Dictionary else people_tbl.get(lead_a, null)
			var pb_kn: Variant = pb_opt if pb_opt is Dictionary else people_tbl.get(lead_b, null)
			var t_kn: Dictionary = db.tie_between(lead_a, lead_b)
			var pin_kn: Dictionary = t_kn["pin"] as Dictionary if (not t_kn.is_empty() and t_kn.get("pin", null) is Dictionary) else _EMPTY_DICT
			if (
				pin_kn.has("dao_lu") or pin_kn.has("su_do") or pin_kn.has("ket_nghia")
				or (pa_kn is Dictionary and (str((pa_kn as Dictionary).get("spouse_id", "")).strip_edges() == lead_b or str((pa_kn as Dictionary).get("master_id", "")).strip_edges() == lead_b))
				or (pb_kn is Dictionary and (str((pb_kn as Dictionary).get("spouse_id", "")).strip_edges() == lead_a or str((pb_kn as Dictionary).get("master_id", "")).strip_edges() == lead_a))
				or Ties.master_of(db, lead_a) == lead_b or Ties.master_of(db, lead_b) == lead_a or _AgencyGuards.is_pending_tie_pair_kind(db, lead_a, lead_b, "dao_lu", tie_queue_box) or _AgencyGuards.is_pending_tie_pair_kind(db, lead_a, lead_b, "su_do", tie_queue_box) or (pa_kn is Dictionary and pb_kn is Dictionary and _AgencyGuards.is_past_or_current_su_do(db, pa_kn as Dictionary, pb_kn as Dictionary, lead_a, lead_b, tie_queue_box))
			):
				return false
			_enqueue_tie_fast(db, tie_queue_box, {"kind": "pinned", "a": lead_a, "b": lead_b, "pk": "ket_nghia", "authored": false})
			return true
		"dao_lu":
			var pa_v: Variant = pa_opt if pa_opt is Dictionary else people_tbl.get(lead_a, null)
			var pb_v: Variant = pb_opt if pb_opt is Dictionary else people_tbl.get(lead_b, null)
			if pa_v is Dictionary and pb_v is Dictionary:
				var dl_age_d: bool = db != null and db.has_dirty_ages() and db.is_people_soa_ready() and db.are_person_slots_ready()
				var dl_slots: Dictionary = db.person_slots_view() if dl_age_d else _EMPTY_DICT
				if (
					not Ties.has_pending_dao_lu_in_queue(db, lead_a, tie_queue_box) and not Ties.has_pending_dao_lu_in_queue(db, lead_b, tie_queue_box) and not Ties.is_past_or_current_spouse(db, lead_a, lead_b) and not _AgencyGuards.is_past_or_current_su_do(db, pa_v as Dictionary, pb_v as Dictionary, lead_a, lead_b, tie_queue_box) and not _AgencyGuards.is_past_or_current_ket_nghia(db, pa_v as Dictionary, pb_v as Dictionary, lead_a, lead_b, tie_queue_box)
					and _is_single_romance_eligible_fast(db, gd, sects_tbl, pa_v as Dictionary, lead_a, player_id, abs_season, dl_age_d, dl_slots)
					and _is_single_romance_eligible_fast(db, gd, sects_tbl, pb_v as Dictionary, lead_b, player_id, abs_season, dl_age_d, dl_slots)
					and _can_pair_romance_fast(db, sects_tbl, pa_v as Dictionary, pb_v as Dictionary, lead_a, lead_b, true)
				):
					# Commit dao_lu atomically via Ties.pin_dao_lu BEFORE returning true so
					# `dao_lu_bond` / `marriage` ledger is ONLY recorded when the tie actually commits!
					var dl_arc_res: Dictionary = Ties.pin_dao_lu(gd, db, lead_a, lead_b, abs_season, false)
					if bool(dl_arc_res.get("ok", false)) and not bool(dl_arc_res.get("already_spouses", false)):
						return true
			return false
		"break_tie":
			# Clear stale person.master_id when severing a su_do bond so Ties.migrate() on
			# save/reload never resurrects a betrayed master-disciple pin (AC-NA-14).
			var pa_bt: Variant = pa_opt if pa_opt is Dictionary else people_tbl.get(lead_a, null)
			var pb_bt: Variant = pb_opt if pb_opt is Dictionary else people_tbl.get(lead_b, null)
			var t_bt: Dictionary = db.tie_between(lead_a, lead_b)
			var pin_bt: Dictionary = t_bt["pin"] as Dictionary if (not t_bt.is_empty() and t_bt.get("pin", null) is Dictionary) else _EMPTY_DICT
			var had_pos_tie: bool = (
				(pb_bt is Dictionary and str((pb_bt as Dictionary).get("master_id", "")) == lead_a)
				or (pa_bt is Dictionary and str((pa_bt as Dictionary).get("master_id", "")) == lead_b)
				or pin_bt.has("su_do") or pin_bt.has("ket_nghia") or pin_bt.has("dao_lu") or pin_bt.has("ally")
			)
			if not had_pos_tie and not t_bt.is_empty():
				var sf_bt: Variant = t_bt.get("soft", null)
				if sf_bt is Dictionary:
					var sk_bt: String = str((sf_bt as Dictionary).get("kind", "")).strip_edges().to_lower()
					if sk_bt == "friend" or sk_bt == "ally":
						had_pos_tie = true
			if pb_bt is Dictionary and str((pb_bt as Dictionary).get("master_id", "")) == lead_a:
				var pb_mut: Dictionary = db.get_record("people", lead_b)
				if not pb_mut.is_empty():
					pb_mut["master_id"] = ""
					db.put("people", pb_mut)
			elif pa_bt is Dictionary and str((pa_bt as Dictionary).get("master_id", "")) == lead_b:
				var pa_mut: Dictionary = db.get_record("people", lead_a)
				if not pa_mut.is_empty():
					pa_mut["master_id"] = ""
					db.put("people", pa_mut)
			if had_pos_tie:
				_enqueue_tie_fast(
					db, tie_queue_box,
					{"kind": "betrayal", "betrayer": lead_b, "betrayed": lead_a, "cause": cause}
				)
			else:
				_enqueue_tie_fast(
					db, tie_queue_box,
					{"kind": "soft", "holder": lead_b, "other": lead_a, "sk": "enmity", "delta": 25, "cause": cause}
				)
			return true
	return false


# --- Bilingual Chronicle Logging Helpers ----------------------------------------------------------


const _ARC_RELIC_PREFIXES: PackedStringArray = [
	"Azure", "Crimson", "Starlight", "Void", "Frost", "Thunder", "Gilded", "Moonlit",
	"Obsidian", "Spirit", "Cloud", "Celestial",
]
const _ARC_RELIC_CORES: PackedStringArray = [
	"Jade", "Lotus", "Phoenix", "Dragon", "Bronze", "Crystal", "Amber", "Cinnabar",
	"Silver", "Coral", "Crane", "Tortoise",
]
const _ARC_RELIC_SUFFIXES: PackedStringArray = [
	"Mirror", "Bell", "Cauldron", "Seal", "Blade", "Sword",
	"Pagoda", "Banner",
]


static func _resolve_arc_relic(
	db: WorldDB,
	arc: Dictionary,
	arc_id: String,
	fam_id: String,
	place_id: String,
	lead_a: String,
	lead_b: String
) -> Dictionary:
	if fam_id != "relic_scramble" and fam_id != "hermit_inheritance":
		return {"item_id": "", "item_name": ""}
	var ex_name: String = str(arc.get("item_name", "")).strip_edges()
	var ex_id: String = str(arc.get("item_id", "")).strip_edges()
	if ex_name != "":
		return {"item_id": ex_id, "item_name": ex_name}

	var picked_id: String = ""
	var picked_name: String = ""
	if db != null:
		var items_tbl: Dictionary = db.table_view("items")
		var relics: Array = db.relic_items()
		if not relics.is_empty():
			var local_cands: Array[String] = []
			var unclaimed_cands: Array[String] = []
			for raw_it in relics:
				if not (raw_it is Dictionary):
					continue
				var it: Dictionary = raw_it as Dictionary
				var rid: String = str(it.get("id", "")).strip_edges()
				var iname: String = str(it.get("name", "")).strip_edges()
				if rid == "" or iname == "":
					continue
				var owner_s: String = str(it.get("owner_id", "")).strip_edges()
				var loc_s: String = str(it.get("location_id", it.get("place_id", ""))).strip_edges()
				if (owner_s != "" and (owner_s == lead_a or owner_s == lead_b)) or (place_id != "" and loc_s == place_id):
					local_cands.append(rid)
				elif owner_s == "":
					unclaimed_cands.append(rid)
			var pool: Array[String] = local_cands if not local_cands.is_empty() else unclaimed_cands
			if not pool.is_empty():
				pool.sort()
				var idx: int = int(RngUtils.stable_hash("arc_relic_pick:" + arc_id) % pool.size())
				picked_id = pool[idx]
				picked_name = str((items_tbl[picked_id] as Dictionary).get("name", "")).strip_edges()

	if picked_name == "":
		var h: int = int(RngUtils.stable_hash("arc_relic_syn:" + arc_id))
		var p_s: String = _ARC_RELIC_PREFIXES[posmod(h, _ARC_RELIC_PREFIXES.size())]
		var c_s: String = _ARC_RELIC_CORES[posmod(int(h >> 8), _ARC_RELIC_CORES.size())]
		var s_s: String = _ARC_RELIC_SUFFIXES[posmod(int(h >> 16), _ARC_RELIC_SUFFIXES.size())]
		if c_s == p_s:
			picked_name = "%s %s" % [p_s, s_s]
		else:
			picked_name = "%s %s %s" % [p_s, c_s, s_s]

	if not arc.is_empty():
		arc["item_id"] = picked_id
		arc["item_name"] = picked_name
	return {"item_id": picked_id, "item_name": picked_name}


static func _pivot_climax_outcome_tag(fam_id: String, reason: String) -> String:
	if fam_id == "relic_scramble" or fam_id == "hermit_inheritance":
		return "unclaimed_spoil_grab"
	if fam_id == "blood_vendetta":
		return "bitter_vendetta_pivot"
	if fam_id == "mentor_betrayal":
		return "public_renunciation_climax"
	if fam_id == "forbidden_bond":
		return "grief_enlightenment_climax" if reason == "actor_died" else "parted_vow_climax"
	return "grief_enlightenment_climax" if reason == "actor_died" else "distant_reckoning_climax"


static func _log_arc_pivot_climax_event(
	db: WorldDB,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	year: int,
	season: int,
	arc_id: String,
	fam_id: String,
	variant: Dictionary,
	reason: String,
	survivor_id: String,
	fallen_id: String,
	lead_a: String,
	lead_b: String,
	pa: Dictionary,
	pb: Dictionary,
	place_id: String,
	cause_ref: String,
	title_fb_opt: String = "",
	stage_num: int = 2,
	item_id: String = "",
	item_name: String = "",
	soft_pivot_outcome: String = ""
) -> String:
	var pl_v: Variant = places_tbl.get(place_id, null) if place_id != "" else null
	var place_name: String = str((pl_v as Dictionary).get("name", place_id)) if pl_v is Dictionary else place_id
	var name_a: String = str(pa.get("name", lead_a)) if not pa.is_empty() else lead_a
	var name_b: String = str(pb.get("name", lead_b)) if not pb.is_empty() else lead_b
	var arc_title_fb: String = title_fb_opt if title_fb_opt != "" else fam_id.replace("_", " ").capitalize()
	var pivot_outcome: String = _pivot_climax_outcome_tag(fam_id, reason)
	var vid_s: String = str(variant.get("id", ""))
	var is_mentor_bet: bool = fam_id == "mentor_betrayal"

	var actor_id: String
	var target_id: String
	if reason == "actor_died" and survivor_id != "":
		# When one lead died, ALWAYS bind (actor = living survivor, target = fallen lead) across EVERY arc family,
		# including `mentor_betrayal` (NEVER "After {living master} fell, {dead disciple} brought...").
		actor_id = survivor_id
		target_id = fallen_id if fallen_id != "" else (lead_b if survivor_id == lead_a else lead_a)
	elif is_mentor_bet:
		actor_id = lead_b
		target_id = lead_a
	else:
		actor_id = survivor_id if survivor_id != "" else lead_a
		target_id = fallen_id if (survivor_id != "" and fallen_id != "") else lead_b
	var actor_name: String = name_b if actor_id == lead_b else name_a
	var target_name: String = name_a if target_id == lead_a else name_b

	var text_fb: String
	if reason == "actor_died":
		if item_name != "":
			text_fb = "After %s fell, %s claimed %s at %s, bringing \"%s\" to a stark climax." % [target_name, actor_name, item_name, place_name, arc_title_fb]
		else:
			text_fb = "After %s fell, %s brought \"%s\" to a bitter climax at %s." % [target_name, actor_name, arc_title_fb, place_name]
	else:
		if item_name != "":
			text_fb = "At %s, %s seized %s decisively over %s, closing \"%s\" in a dramatic climax." % [place_name, actor_name, item_name, target_name, arc_title_fb]
		else:
			text_fb = "At %s, %s brought \"%s\" with %s to a decisive local climax." % [place_name, actor_name, arc_title_fb, target_name]

	var ppl: Array = []
	if actor_id != "":
		ppl.append(actor_id)
	if target_id != "" and target_id != actor_id:
		ppl.append(target_id)
	var ev_items: Array = []
	if item_id != "" and db != null and db.table_view("items").has(item_id):
		ev_items.append(item_id)

	var winner_for_prose: String = survivor_id if reason == "actor_died" else ""
	var data: Dictionary = {
		"arc_id": arc_id,
		"family": fam_id,
		"variant_id": vid_s,
		"stage": 4,
		"origin_stage": clampi(stage_num, 1, 4),
		"arc_title": arc_title_fb,
		"arc_title_key": str(variant.get("title_key", "")),
		"a": lead_a,
		"b": lead_b,
		"actor_id": actor_id,
		"target_id": target_id,
		"place": place_id,
		"resolved": true,
		"pivot_climax": true,
		"pivot_reason": reason,
		"pivot_outcome": pivot_outcome,
		"text_params": {"lead_a": name_a, "lead_b": name_b, "place": place_name},
		"prose": _build_arc_stage_prose(
			fam_id,
			4,
			vid_s,
			pa,
			pb,
			name_a,
			name_b,
			place_id,
			winner_for_prose != "",
			lead_a,
			lead_b,
			winner_for_prose,
			item_name,
			survivor_id if (reason == "actor_died" and survivor_id != "") else ""
		),
	}
	if reason == "soft_pivot":
		data["soft_pivot"] = true
		data["soft_pivot_outcome"] = soft_pivot_outcome if soft_pivot_outcome != "" else _soft_pivot_outcome_tag(fam_id)
	if reason == "actor_died":
		data["survivor"] = survivor_id
		data["fallen"] = fallen_id
	if item_id != "":
		data["item_id"] = item_id
	if item_name != "":
		data["item_name"] = item_name
	if cause_ref != "":
		data["cause_ref"] = cause_ref

	return db.log_event_owned(
		year,
		season,
		"arc_climax",
		text_fb,
		ppl,
		[place_id] if place_id != "" else [],
		ev_items,
		data
	)


static func _log_arc_stage_event_fast(
	db: WorldDB,
	places_tbl: Dictionary,
	year: int,
	season: int,
	arc_id: String,
	fam_id: String,
	variant_id: String,
	title_key: String,
	smeta: Dictionary,
	ev_type: String,
	stage_num: int,
	lead_a: String,
	lead_b: String,
	pa: Dictionary,
	pb: Dictionary,
	place_id: String,
	cause_ref: String,
	title_fb: String,
	has_duel: bool,
	winner_id: String,
	loser_id: String,
	is_lethal: bool,
	chance_a: float,
	roll_v: float,
	is_upset: bool,
	talisman_saved: bool,
	item_id: String = "",
	item_name: String = "",
	is_pivot_climax: bool = false
) -> String:
	var in_tk: bool = not _tick_nat.is_empty()
	var has_valid_item: bool = item_id != "" and db != null and ((_tick_nat["items_tbl"] as Dictionary) if in_tk else db.table_view("items")).has(item_id)
	if (bool(_tick_nat["nat_ev_ok"]) if in_tk else (WorldSimBackend.is_native_available() and not db.has_event_signal_listeners())):
		var np_e: Dictionary = _arc_ev_nat_params
		np_e["mode"] = 0
		np_e["events_tbl"] = _tick_nat["events_tbl"] if in_tk else db.table_view("events")
		np_e["event_index"] = _tick_nat["ev_idx"] if in_tk else db.event_index_view()
		np_e["event_index_ok"] = true if in_tk else db.is_event_index_ready()
		np_e["next_id"] = _tick_nat["next_id"] if in_tk else db.next_id_view()
		np_e["places_tbl"] = places_tbl
		np_e["year"] = year
		np_e["season"] = season
		np_e["arc_id"] = arc_id
		np_e["fam_id"] = fam_id
		np_e["variant_id"] = variant_id
		np_e["title_key"] = title_key
		np_e["headline_key"] = smeta["headline_key"]
		np_e["beat_label_key"] = smeta["beat_label_key"]
		np_e["ev_type"] = ev_type
		np_e["stage_num"] = stage_num
		np_e["lead_a"] = lead_a
		np_e["lead_b"] = lead_b
		np_e["pa"] = pa
		np_e["pb"] = pb
		np_e["place_id"] = place_id
		np_e["cause_ref"] = cause_ref
		np_e["title_fb"] = title_fb
		np_e["has_duel"] = has_duel
		np_e["winner_id"] = winner_id
		np_e["loser_id"] = loser_id
		np_e["is_lethal"] = is_lethal
		np_e["chance_a"] = chance_a
		np_e["roll_v"] = roll_v
		np_e["is_upset"] = is_upset
		np_e["talisman_saved"] = talisman_saved
		np_e["item_id"] = item_id
		np_e["item_name"] = item_name
		np_e["has_valid_item"] = has_valid_item
		np_e["is_pivot_climax"] = is_pivot_climax
		var nat_eid: Variant = WorldSimBackend.arc_stage_commit_native(np_e)
		if nat_eid is String:
			return nat_eid as String

	var pl_v: Variant = places_tbl.get(place_id, null) if place_id != "" else null
	var na_v: Variant = pa.get("name", lead_a)
	var nb_v: Variant = pb.get("name", lead_b)
	var name_a: String = na_v if na_v is String else str(na_v)
	var name_b: String = nb_v if nb_v is String else str(nb_v)
	var pl_n_v: Variant = (pl_v as Dictionary).get("name", place_id) if pl_v is Dictionary else place_id
	var place_name: String = pl_n_v if pl_n_v is String else str(pl_n_v)
	var arc_title_fb: String = title_fb if title_fb != "" else fam_id.replace("_", " ").capitalize()
	var headline_key: String = smeta["headline_key"] as String
	var beat_label_key: String = smeta["beat_label_key"] as String
	var is_mentor_bet: bool = fam_id == "mentor_betrayal"

	var text_fb: String
	var data: Dictionary
	if has_duel:
		var win_name: String = name_a if winner_id == lead_a else name_b
		text_fb = "At " + place_name + ", " + name_a + " and " + name_b + " clashed in " + arc_title_fb + " (Stage " + str(stage_num) + "); " + win_name + " prevailed."
		data = {
			"arc_id": arc_id,
			"family": fam_id,
			"variant_id": variant_id,
			"stage": stage_num,
			"arc_title": arc_title_fb,
			"arc_title_key": title_key,
			"beat_label_key": beat_label_key,
			"a": lead_a,
			"b": lead_b,
			"place": place_id,
			"text_key": headline_key,
			"text_params": {"lead_a": name_a, "lead_b": name_b, "place": place_name},
			"has_duel": true,
			"duel": true,
			"winner": winner_id,
			"winner_id": winner_id,
			"loser": loser_id,
			"loser_id": loser_id,
			"lethal": is_lethal,
			"chance": chance_a,
			"roll": roll_v,
			"upset": is_upset,
		}
		if talisman_saved:
			data["talisman_saved"] = true
	else:
		text_fb = "At " + place_name + ", " + name_a + " and " + name_b + " advanced " + arc_title_fb + " (Stage " + str(stage_num) + ")."
		data = {
			"arc_id": arc_id,
			"family": fam_id,
			"variant_id": variant_id,
			"stage": stage_num,
			"arc_title": arc_title_fb,
			"arc_title_key": title_key,
			"beat_label_key": beat_label_key,
			"a": lead_a,
			"b": lead_b,
			"place": place_id,
			"text_key": headline_key,
			"text_params": {"lead_a": name_a, "lead_b": name_b, "place": place_name},
		}
	if is_mentor_bet:
		data["actor_id"] = lead_b
		data["target_id"] = lead_a
	if stage_num >= 4 or is_pivot_climax:
		data["resolved"] = true
	if is_pivot_climax:
		data["pivot_climax"] = true
	if item_id != "":
		data["item_id"] = item_id
	if item_name != "":
		data["item_name"] = item_name
	if cause_ref != "":
		data["cause_ref"] = cause_ref
	data["prose"] = _build_arc_stage_prose(
		fam_id, stage_num, variant_id, pa, pb, name_a, name_b, place_id, has_duel, lead_a, lead_b, winner_id, item_name
	)

	var ev_ppl: Array = [lead_b, lead_a] if is_mentor_bet else [lead_a, lead_b]
	var ev_items: Array = [item_id] if has_valid_item else []
	return db.log_event_owned(
		year,
		season,
		ev_type,
		text_fb,
		ev_ppl,
		[place_id] if place_id != "" else [],
		ev_items,
		data
	)


static func _record_arc_in_world_ledgers(
	db: WorldDB,
	arc: Dictionary,
	arc_id: String,
	fam_id: String,
	lead_a: String,
	lead_b: String,
	pa: Dictionary,
	pb: Dictionary,
	place_id: String,
	year: int,
	season: int,
	spy: int,
	event_id: String
) -> void:
	if db == null or arc_id == "":
		return
	var seeded_s: int = int(arc.get("seeded_season", year * spy + season))
	@warning_ignore("integer_division")
	var start_yr: int = seeded_s / spy if seeded_s >= 0 else year
	var ppl: Array = []
	if lead_a != "":
		ppl.append(lead_a)
	if lead_b != "" and lead_b != lead_a:
		ppl.append(lead_b)
	var sects: Array = []
	var sa: String = str(pa.get("sect_id", "")).strip_edges()
	var sb: String = str(pb.get("sect_id", "")).strip_edges()
	if sa != "":
		sects.append(sa)
	if sb != "" and sb != sa:
		sects.append(sb)
	var places: Array = [place_id] if place_id != "" else []
	var cause_ref_s: String = str(arc.get("cause_ref", "")).strip_edges()
	WorldLedgers.record_era(db, {
		"source_id": "npc_arc:" + arc_id,
		"era_id": arc_id,
		"kind": "arc_resolved",
		"year": year,
		"season": season,
		"start_year": mini(start_yr, year),
		"end_year": year,
		"people": ppl,
		"sects": sects,
		"places": places,
		"event_id": event_id,
		"cause_ref": cause_ref_s if cause_ref_s != "" else (fam_id if fam_id != "" else event_id),
		"tier": "emergent_arc",
		"compact": true,
	})


static func _log_arc_stage_event(
	db: WorldDB,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	year: int,
	season: int,
	arc_id: String,
	fam_id: String,
	variant: Dictionary,
	stage_def: Dictionary,
	ev_type: String,
	stage_num: int,
	lead_a: String,
	lead_b: String,
	place_id: String,
	cause_ref: String,
	duel_meta: Dictionary,
	title_fb_opt: String = "",
	pa_opt: Variant = null,
	pb_opt: Variant = null,
	item_id: String = "",
	item_name: String = ""
) -> String:
	var pa_v: Variant = pa_opt if pa_opt is Dictionary else people_tbl.get(lead_a, null)
	var pb_v: Variant = pb_opt if pb_opt is Dictionary else people_tbl.get(lead_b, null)
	var pl_v: Variant = places_tbl.get(place_id, null) if place_id != "" else null
	var name_a: String = str((pa_v as Dictionary).get("name", lead_a)) if pa_v is Dictionary else lead_a
	var name_b: String = str((pb_v as Dictionary).get("name", lead_b)) if pb_v is Dictionary else lead_b
	var place_name: String = str((pl_v as Dictionary).get("name", place_id)) if pl_v is Dictionary else place_id
	var variant_id: String = str(variant.get("id", ""))
	var title_key: String = str(variant.get("title_key", ""))
	var headline_key: String = str(stage_def.get("headline_key", ""))
	var beat_label_key: String = str(stage_def.get("beat_label_key", ""))
	var arc_title_fb: String = title_fb_opt if title_fb_opt != "" else fam_id.replace("_", " ").capitalize()
	var is_mentor_bet: bool = fam_id == "mentor_betrayal"

	var has_dm: bool = not duel_meta.is_empty()
	var text_fb: String
	if has_dm and bool(duel_meta.get("has_duel", false)):
		var win_id: String = str(duel_meta.get("winner_id", lead_a))
		var win_name: String = name_a if win_id == lead_a else name_b
		text_fb = "At %s, %s and %s clashed in %s (Stage %d); %s prevailed." % [
			place_name, name_a, name_b, arc_title_fb, stage_num, win_name
		]
	else:
		text_fb = "At %s, %s and %s advanced %s (Stage %d)." % [
			place_name, name_a, name_b, arc_title_fb, stage_num
		]

	var data: Dictionary = {
		"arc_id": arc_id,
		"family": fam_id,
		"variant_id": variant_id,
		"stage": stage_num,
		"arc_title": arc_title_fb,
		"arc_title_key": title_key,
		"beat_label_key": beat_label_key,
		"a": lead_a,
		"b": lead_b,
		"place": place_id,
		"text_key": headline_key,
		"text_params": {
			"lead_a": name_a,
			"lead_b": name_b,
			"place": place_name,
		},
	}
	if is_mentor_bet:
		data["actor_id"] = lead_b
		data["target_id"] = lead_a
	if item_id != "":
		data["item_id"] = item_id
	if item_name != "":
		data["item_name"] = item_name
	if cause_ref != "":
		data["cause_ref"] = cause_ref
	if has_dm:
		for dk in duel_meta:
			data[dk] = duel_meta[dk]
	var pa_prose: Dictionary = pa_v as Dictionary if pa_v is Dictionary else {}
	var pb_prose: Dictionary = pb_v as Dictionary if pb_v is Dictionary else {}
	var has_duel_dm: bool = has_dm and bool(duel_meta.get("has_duel", false))
	var dm_winner_id: String = str(duel_meta.get("winner_id", duel_meta.get("winner", ""))) if has_duel_dm else ""
	data["prose"] = _build_arc_stage_prose(
		fam_id,
		stage_num,
		variant_id,
		pa_prose,
		pb_prose,
		name_a,
		name_b,
		place_id,
		has_duel_dm,
		lead_a,
		lead_b,
		dm_winner_id,
		item_name
	)

	var ev_ppl: Array = [lead_b, lead_a] if is_mentor_bet else [lead_a, lead_b]
	var ev_items: Array = [item_id] if (item_id != "" and db != null and db.table_view("items").has(item_id)) else []
	return db.log_event_owned(
		year,
		season,
		ev_type,
		text_fb,
		ev_ppl,
		[place_id] if place_id != "" else [],
		ev_items,
		data
	)


static func _log_arc_fallback_event(
	db: WorldDB,
	people_tbl: Dictionary,
	places_tbl: Dictionary,
	year: int,
	season: int,
	arc_id: String,
	fam_id: String,
	variant: Dictionary,
	reason: String,
	survivor_id: String,
	fallen_id: String,
	lead_a: String,
	lead_b: String,
	place_id: String,
	cause_ref: String,
	title_fb_opt: String = "",
	stage_num: int = 1,
	outcome_tag_opt: String = ""
) -> String:
	var surv_v: Variant = people_tbl.get(survivor_id, null) if survivor_id != "" else null
	var fall_v: Variant = people_tbl.get(fallen_id, null) if fallen_id != "" else null
	var pl_v: Variant = places_tbl.get(place_id, null) if place_id != "" else null
	var surv_name: String = str((surv_v as Dictionary).get("name", survivor_id)) if surv_v is Dictionary else survivor_id
	var fall_name: String = str((fall_v as Dictionary).get("name", fallen_id)) if fall_v is Dictionary else fallen_id
	var place_name: String = str((pl_v as Dictionary).get("name", place_id)) if pl_v is Dictionary else place_id
	var arc_title_fb: String = title_fb_opt if title_fb_opt != "" else fam_id.replace("_", " ").capitalize()

	var fb_map: Dictionary = variant.get("fallback", {}) as Dictionary if variant.get("fallback", null) is Dictionary else {}
	var fb_lookup_key: String = reason if fb_map.has(reason) else ("timeout" if reason == "soft_pivot" else reason)
	var fb_entry: Dictionary = fb_map.get(fb_lookup_key, {}) as Dictionary if fb_map.get(fb_lookup_key, null) is Dictionary else {}
	var headline_key: String = str(fb_entry.get("headline_key", ""))
	var outcome_tag: String = outcome_tag_opt if outcome_tag_opt != "" else reason
	var eff_stage: int = clampi(stage_num, 1, 4)

	var text_fb: String
	if reason == "actor_died":
		if survivor_id != "":
			text_fb = "With %s fallen, %s let \"%s\" close in silence at %s." % [fall_name, surv_name, arc_title_fb, place_name]
		else:
			text_fb = "With both leads fallen, \"%s\" closed in silence at %s." % [arc_title_fb, place_name]
	elif reason == "actor_possessed":
		text_fb = "An abrupt twist of fate ended \"%s\" at %s, leaving %s to walk away." % [arc_title_fb, place_name, surv_name]
	elif reason == "player_courting":
		text_fb = "A deeper mortal bond turned fate away from \"%s\" at %s, and %s stepped aside." % [arc_title_fb, place_name, surv_name]
	elif reason == "soft_pivot":
		text_fb = "Unable to meet directly, %s settled \"%s\" locally at %s regarding %s." % [surv_name, arc_title_fb, place_name, fall_name]
	else:
		text_fb = "Long seasons wore down \"%s\" at %s, and %s set the matter aside." % [arc_title_fb, place_name, surv_name]

	var ppl: Array = []
	if survivor_id != "":
		ppl.append(survivor_id)
	if fallen_id != "" and not ppl.has(fallen_id):
		ppl.append(fallen_id)
	if ppl.is_empty():
		if lead_a != "":
			ppl.append(lead_a)
		if lead_b != "" and lead_b != lead_a:
			ppl.append(lead_b)

	var data: Dictionary = {
		"arc_id": arc_id,
		"family": fam_id,
		"variant_id": str(variant.get("id", "")),
		"stage": eff_stage,
		"arc_title": arc_title_fb,
		"arc_title_key": str(variant.get("title_key", "")),
		"fallback_reason": reason,
		"survivor": survivor_id,
		"fallen": fallen_id,
		"place": place_id,
		"text_key": headline_key,
		"text_params": {
			"survivor": surv_name if surv_name != "" else fall_name,
			"fallen": fall_name,
			"arc_title": arc_title_fb,
			"place": place_name,
		},
		"prose": _build_arc_fallback_prose(
			fam_id,
			eff_stage,
			_canonical_fallback_outcome(reason),
			surv_v as Dictionary if surv_v is Dictionary else {},
			fall_v as Dictionary if fall_v is Dictionary else {},
			surv_name,
			fall_name,
			place_id,
			outcome_tag if reason == "soft_pivot" else ""
		),
	}
	if reason == "soft_pivot":
		data["soft_pivot"] = true
		data["soft_pivot_outcome"] = outcome_tag
	if cause_ref != "":
		data["cause_ref"] = cause_ref

	return db.log_event_owned(
		year,
		season,
		"arc_fallback_resolved",
		text_fb,
		ppl,
		[place_id] if place_id != "" else [],
		[],
		data
	)


# --- Causal Ripple, Agent & Claim Mutation Helpers ------------------------------------------------


static func _maybe_queue_fallback_ripple(
	out_ripples: Array[Dictionary],
	variant: Dictionary,
	reason: String,
	survivor_id: String,
	place_id: String,
	cause_ref: String,
	seed_str: String,
	abs_season: int,
	arc_id: String,
	rng: RandomNumberGenerator,
	rip_pfx_h: int = -1
) -> void:
	if survivor_id == "":
		return
	var fb_map: Dictionary = variant.get("fallback", {}) as Dictionary if variant.get("fallback", null) is Dictionary else {}
	var fb_entry: Dictionary = fb_map.get(reason, {}) as Dictionary if fb_map.get(reason, null) is Dictionary else {}
	var r_fam: String = str(fb_entry.get("ripple_family", "")).strip_edges()
	var r_chance: float = float(fb_entry.get("ripple_chance", 0.0))
	if r_fam == "" or r_chance <= 0.0:
		return
	rng.seed = (
		RngUtils.stable_hash_continue(rip_pfx_h, "%s:%s" % [arc_id, reason])
		if rip_pfx_h >= 0
		else RngUtils.stable_hash("arc_rip:%s:%d:%s:%s" % [seed_str, abs_season, arc_id, reason])
	)
	if rng.randf() < r_chance:
		out_ripples.append(
			{"family": r_fam, "primary_pid": survivor_id, "place_id": place_id, "cause_ref": cause_ref}
		)


static func _set_agent_arc_id_rec(db: WorldDB, pv: Variant, pid: String, arc_id: String) -> void:
	if pid == "" or not (pv is Dictionary):
		return
	var p: Dictionary = pv as Dictionary
	var ag_v: Variant = p.get("agent", null)
	if not (ag_v is Dictionary):
		db.set_person_agent_raw(pid, {"arc_id": arc_id, "state": _AGENT_STATE_IN_ARC}, false)
		return
	var ag_d: Dictionary = ag_v as Dictionary
	var has_preserved_travel: bool = false
	if ag_d.has("travel"):
		var tr_v: Variant = ag_d.get("travel", null)
		if tr_v is Dictionary and not (tr_v as Dictionary).is_empty():
			if str((tr_v as Dictionary).get("goal_id", "")) == _ARC_TRAVEL_GOAL_ID:
				_TravelResolver.clear_travel(db, pid)
				ag_v = p.get("agent", null)
				if not (ag_v is Dictionary):
					db.set_person_agent_raw(pid, {"arc_id": arc_id, "state": _AGENT_STATE_IN_ARC}, false)
					return
				ag_d = ag_v as Dictionary
			else:
				has_preserved_travel = true
		else:
			_TravelResolver.clear_travel(db, pid)
			ag_v = p.get("agent", null)
			if not (ag_v is Dictionary):
				db.set_person_agent_raw(pid, {"arc_id": arc_id, "state": _AGENT_STATE_IN_ARC}, false)
				return
			ag_d = ag_v as Dictionary
	var ag: Dictionary = ag_d.duplicate(false)
	ag["arc_id"] = arc_id
	ag["state"] = _TravelResolver.STATE_TRAVELING if has_preserved_travel else _AGENT_STATE_IN_ARC
	ag.erase("last_eval_season")
	db.set_person_agent_raw(pid, ag, false)


static func _set_agent_arc_id(db: WorldDB, people_tbl: Dictionary, pid: String, arc_id: String) -> void:
	if pid == "":
		return
	_set_agent_arc_id_rec(db, people_tbl.get(pid, null), pid, arc_id)


static func _clear_agent_arc_id_rec(db: WorldDB, pv: Variant, pid: String, arc_id: String) -> void:
	if pid == "" or not (pv is Dictionary):
		return
	var ag_v: Variant = (pv as Dictionary).get("agent", null)
	if not (ag_v is Dictionary):
		return
	var ag_ro: Dictionary = ag_v as Dictionary
	var cur_aid_v: Variant = ag_ro.get("arc_id", "")
	var cur_aid: String = cur_aid_v if cur_aid_v is String else str(cur_aid_v)
	if cur_aid == "" or (arc_id != "" and cur_aid != arc_id):
		return
	var tr_v: Variant = ag_ro.get("travel", null)
	if tr_v is Dictionary and str((tr_v as Dictionary).get("goal_id", "")) == _ARC_TRAVEL_GOAL_ID:
		_TravelResolver.clear_travel(db, pid)
		ag_v = (pv as Dictionary).get("agent", null)
		if not (ag_v is Dictionary):
			return
		ag_ro = ag_v as Dictionary
	# Fast path: default Tier-2 NPC that only had {arc_id, state: IN_ARC} -> erase agent with zero duplicate!
	if ag_ro.size() == 2 and ag_ro.get("state", "") == _AGENT_STATE_IN_ARC:
		db.set_person_agent_raw(pid, null, false)
		return
	var ag: Dictionary = ag_ro.duplicate(false)
	ag.erase("arc_id")
	if ag.get("state", "") == _AGENT_STATE_IN_ARC:
		ag["state"] = _AGENT_STATE_IDLE
	ag.erase("last_eval_season")
	if _is_default_idle_tier2_agent(ag):
		db.set_person_agent_raw(pid, null, false)
	else:
		db.set_person_agent_raw(pid, ag, false)


static func _clear_agent_arc_id(db: WorldDB, people_tbl: Dictionary, pid: String, arc_id: String) -> void:
	if pid == "":
		return
	_clear_agent_arc_id_rec(db, people_tbl.get(pid, null), pid, arc_id)


static func _release_pair_claims(claims: Dictionary, arc_id: String, lead_a: String, lead_b: String) -> void:
	if lead_a != "" and claims.has(lead_a):
		var eva: Variant = claims[lead_a]
		if eva is Dictionary:
			var ea: Dictionary = eva as Dictionary
			if ea.get("owner", "") == "arc" and ea.get("ref_id", "") == arc_id:
				claims.erase(lead_a)
	if lead_b != "" and claims.has(lead_b):
		var evb: Variant = claims[lead_b]
		if evb is Dictionary:
			var eb: Dictionary = evb as Dictionary
			if eb.get("owner", "") == "arc" and eb.get("ref_id", "") == arc_id:
				claims.erase(lead_b)


static func _is_default_idle_tier2_agent(ag: Dictionary) -> bool:
	if ag.is_empty():
		return true
	if int(ag.get("sticky_tier", 2)) < 2 or int(ag.get("tier", 2)) < 2:
		return false
	if str(ag.get("arc_id", "")) != "":
		return false
	if ag.has("travel") and ag["travel"] is Dictionary and not (ag["travel"] as Dictionary).is_empty():
		return false
	if ag.has("milestone") and ag["milestone"] is Dictionary and not (ag["milestone"] as Dictionary).is_empty():
		return false
	if int(ag.get("seasons_since_life_beat", 0)) > 0:
		return false
	if ag.has("last_trait_shift_season"):
		return false
	if ag.has("goal_cooldowns") and ag["goal_cooldowns"] is Dictionary and not (ag["goal_cooldowns"] as Dictionary).is_empty():
		return false
	if ag.has("visited_cycle_ids") and ag["visited_cycle_ids"] is Array and not (ag["visited_cycle_ids"] as Array).is_empty():
		return false
	var st: String = str(ag.get("state", _AGENT_STATE_IDLE))
	if st != "" and st != _AGENT_STATE_IDLE:
		return false
	var goal_s: String = str(ag.get("goal", ""))
	if goal_s != "" and goal_s != "cultivate_diligently":
		return false
	return true


static func _is_tier01_life_beat_subject(p: Dictionary) -> bool:
	if p.is_empty() or not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
		return false
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ag: Dictionary = ag_v as Dictionary
		if int(ag.get("tier", 2)) < 2 or int(ag.get("sticky_tier", 2)) < 2 or str(ag.get("arc_id", "")) != "":
			return true
	if int(p.get("realm_index", 0)) >= 2:
		return true
	if bool(p.get("prior_player", false)) or bool(p.get("evergreen_prodigy", false)):
		return true
	var ck_v: Variant = p.get("cast_key", null)
	if ck_v != null and str(ck_v).strip_edges() != "":
		return true
	var rk_s: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
	if rk_s != "" and _TIER01_SENIOR_RANKS.has(rk_s):
		return true
	var rk_a: String = str(p.get("authored_rank", "")).strip_edges().to_lower()
	return rk_a != "" and _TIER01_SENIOR_RANKS.has(rk_a)


static func _reset_agent_life_beat_rec(db: WorldDB, pv: Variant, pid: String, abs_season: int = -999999) -> void:
	if db == null or pid == "" or not (pv is Dictionary):
		return
	var p: Dictionary = pv as Dictionary
	if not _is_tier01_life_beat_subject(p):
		return
	var ag_v: Variant = p.get("agent", null)
	if ag_v is Dictionary:
		var ag_ro: Dictionary = ag_v as Dictionary
		var has_anc: bool = ag_ro.has("lull_anchor_season")
		if ag_ro.has("seasons_since_life_beat") and int(ag_ro["seasons_since_life_beat"]) == 0:
			if not has_anc or (abs_season > -999999 and int(ag_ro["lull_anchor_season"]) == abs_season):
				return
		ag_ro["seasons_since_life_beat"] = 0
		if has_anc:
			if abs_season > -999999:
				ag_ro["lull_anchor_season"] = abs_season
			else:
				ag_ro.erase("lull_anchor_season")
			_NpcMilestones.note_dirty_anchor_pid(db, pid)
	else:
		db.set_person_agent_raw(pid, {"state": _AGENT_STATE_IDLE, "seasons_since_life_beat": 0}, false, true)


static func _is_notable_memory_subject(p: Dictionary) -> bool:
	if p.is_empty() or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
		return false
	if int(p.get("realm_index", 0)) >= 3 or bool(p.get("prior_player", false)) or bool(p.get("evergreen_prodigy", false)):
		return true
	var ck_v: Variant = p.get("cast_key", null)
	if ck_v != null and str(ck_v).strip_edges() != "":
		return true
	var rk_s: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
	return rk_s == "tong_chu" or rk_s == "thai_thuong"


## Records structured [NpcMemories] and triggers bounded trait evolution (`<= 1 / 15y`) on
## Tier-0/1 cast NPCs across arc climaxes, betrayals, relic claims, bonds, and major duel upsets.
static func _record_arc_memories_and_drift(
	db: WorldDB,
	gd: GameData,
	fam_id: String,
	stage_num: int,
	has_duel: bool,
	is_upset: bool,
	is_lethal: bool,
	winner_id: String,
	loser_id: String,
	lead_a: String,
	lead_b: String,
	pa: Dictionary,
	pb: Dictionary,
	place_id: String,
	event_id: String,
	year: int,
	season: int,
	abs_season: int,
	arc: Dictionary = {},
	item_id: String = "",
	item_name: String = "",
	tied_dao_lu: bool = false
) -> void:
	if db == null or event_id == "":
		return
	var arc_id_m: String = str(arc.get("arc_id", ""))
	var relic_already_rec: bool = bool(arc.get("relic_claim_recorded", false))
	var betrayal_already_rec: bool = bool(arc.get("betrayal_mem_recorded", false))
	var eff_item_id: String = item_id if item_id != "" else str(arc.get("item_id", ""))
	var eff_item_name: String = item_name if item_name != "" else str(arc.get("item_name", ""))
	if (fam_id == "relic_scramble" or fam_id == "hermit_inheritance") and eff_item_name == "":
		var rinfo_m: Dictionary = _resolve_arc_relic(db, arc, arc_id_m if arc_id_m != "" else event_id, fam_id, place_id, lead_a, lead_b)
		eff_item_id = str(rinfo_m.get("item_id", ""))
		eff_item_name = str(rinfo_m.get("item_name", ""))

	var a_alive: bool = (not is_lethal or loser_id != lead_a) and bool(pa.get("alive", false)) and _is_notable_memory_subject(pa)
	var b_alive: bool = (not is_lethal or loser_id != lead_b) and bool(pb.get("alive", false)) and _is_notable_memory_subject(pb)
	if (not a_alive and not b_alive) or (stage_num < 3 and not (has_duel and is_upset)):
		return
	var in_tk_m: bool = not _tick_nat.is_empty()
	if (bool(_tick_nat["nat_ev_ok"]) if in_tk_m else (WorldSimBackend.is_native_available() and not db.has_event_signal_listeners())):
		var np_m: Dictionary = _arc_mem_nat_params
		np_m["mode"] = 1
		np_m["db_id"] = db.get_instance_id() if db.is_agency_native_ready() else 0
		np_m["pslot"] = _tick_nat["pslot"] if in_tk_m else db.person_slots_view()
		np_m["trait_cat"] = _tick_nat["trait_cat"] if in_tk_m else (NpcTraits.catalogue(gd) if (gd != null and gd.registry != null and gd.registry.has_file(NpcTraits.FILE)) else _EMPTY_DICT)
		np_m["events_tbl"] = _tick_nat["events_tbl"] if in_tk_m else db.table_view("events")
		np_m["event_index"] = _tick_nat["ev_idx"] if in_tk_m else db.event_index_view()
		np_m["event_index_ok"] = true if in_tk_m else db.is_event_index_ready()
		np_m["next_id"] = _tick_nat["next_id"] if in_tk_m else db.next_id_view()
		np_m["fam_id"] = fam_id
		np_m["stage_num"] = stage_num
		np_m["has_duel"] = has_duel
		np_m["is_upset"] = is_upset
		np_m["is_lethal"] = is_lethal
		np_m["winner_id"] = winner_id
		np_m["loser_id"] = loser_id
		np_m["lead_a"] = lead_a
		np_m["lead_b"] = lead_b
		np_m["pa"] = pa
		np_m["pb"] = pb
		np_m["event_id"] = event_id
		np_m["year"] = year
		np_m["season"] = season
		np_m["abs_season"] = abs_season
		np_m["arc_id"] = arc_id_m
		np_m["item_id"] = eff_item_id
		np_m["item_name"] = eff_item_name
		np_m["relic_claim_recorded"] = relic_already_rec
		np_m["betrayal_mem_recorded"] = betrayal_already_rec
		np_m["tied_dao_lu"] = tied_dao_lu
		np_m["betrayal_tie_ended"] = bool(arc.get("betrayal_tie_ended", false)) if not arc.is_empty() else false
		var nat_md: Variant = WorldSimBackend.arc_stage_commit_native(np_m)
		if nat_md is Dictionary:
			var md_d: Dictionary = nat_md as Dictionary
			if not arc.is_empty():
				if bool(md_d.get("relic_claim_emitted", false)):
					arc["relic_claim_recorded"] = true
				if bool(md_d.get("betrayal_mem_emitted", false)):
					arc["betrayal_mem_recorded"] = true
			if md_d.has("dirty_ag_pids"):
				for dap in md_d["dirty_ag_pids"] as PackedStringArray:
					db.mark_ag_dirty(dap)
			if md_d.has("dirty_mem_pids"):
				for dmp in md_d["dirty_mem_pids"] as PackedStringArray:
					db.mark_ag_memory_dirty(dmp)
			if md_d.has("fallback_traits"):
				for fbt in md_d["fallback_traits"] as PackedStringArray:
					var sp: PackedStringArray = fbt.split("|")
					if sp.size() == 2:
						_NpcMemories.maybe_evolve_trait(db, sp[0], sp[1], abs_season, gd, year, season)
			return
	var name_a: String = str(pa.get("name", lead_a))
	var name_b: String = str(pb.get("name", lead_b))

	# 1. Major duel win / defeat / upset memories.
	if has_duel and (is_upset or stage_num >= 3):
		if winner_id == lead_a and a_alive:
			_NpcMemories.record_memory(
				db, lead_a, "duel_win", event_id, "mem.duel_win",
				{"target": name_b}, year, season
			)
			if is_upset:
				_NpcMemories.maybe_evolve_trait(db, lead_a, "duel_win", abs_season, gd, year, season)
		elif winner_id == lead_b and b_alive:
			_NpcMemories.record_memory(
				db, lead_b, "duel_win", event_id, "mem.duel_win",
				{"target": name_a}, year, season
			)
			if is_upset:
				_NpcMemories.maybe_evolve_trait(db, lead_b, "duel_win", abs_season, gd, year, season)

		if not is_lethal:
			if loser_id == lead_a and a_alive:
				_NpcMemories.record_memory(
					db, lead_a, "duel_defeat", event_id, "mem.duel_defeat",
					{"target": name_b}, year, season
				)
				_NpcMemories.maybe_evolve_trait(db, lead_a, "duel_defeat", abs_season, gd, year, season)
			elif loser_id == lead_b and b_alive:
				_NpcMemories.record_memory(
					db, lead_b, "duel_defeat", event_id, "mem.duel_defeat",
					{"target": name_a}, year, season
				)
				_NpcMemories.maybe_evolve_trait(db, lead_b, "duel_defeat", abs_season, gd, year, season)

	# 2. Climax & signature family beat memories + bounded trait evolution shocks.
	var is_climax: bool = stage_num >= 4
	var fam_mem_a: String = ""
	var fam_mem_b: String = ""
	var trigger_a: String = ""
	var trigger_b: String = ""

	if fam_id == "mentor_betrayal":
		if (stage_num == 3 or is_climax) and not betrayal_already_rec:
			fam_mem_a = "betrayal"
			fam_mem_b = "betrayal"
			trigger_a = "betrayal"
			trigger_b = "betrayal"
			if not arc.is_empty():
				arc["betrayal_mem_recorded"] = true
		elif is_climax:
			fam_mem_a = "arc_climax"
			fam_mem_b = "arc_climax"
			trigger_a = "arc_climax"
			trigger_b = "arc_climax"
	elif (fam_id == "relic_scramble" or fam_id == "hermit_inheritance") and is_climax:
		# Emit `relic_claim` ONLY ONCE per arc (strictly at climax, never duplicated across stage 3 + 4).
		if not relic_already_rec:
			if has_duel and winner_id == lead_b:
				fam_mem_b = "relic_claim"
				fam_mem_a = "arc_climax"
			else:
				fam_mem_a = "relic_claim"
				fam_mem_b = "arc_climax"
			if not arc.is_empty():
				arc["relic_claim_recorded"] = true
		else:
			fam_mem_a = "arc_climax"
			fam_mem_b = "arc_climax"
		trigger_a = "relic_claim" if fam_mem_a == "relic_claim" else "arc_climax"
		trigger_b = "relic_claim" if fam_mem_b == "relic_claim" else "arc_climax"
	elif fam_id == "forbidden_bond" and is_climax:
		# Record `dao_lu_bond` ONLY at Stage-4 climax AND ONLY when the `dao_lu` tie was actually
		# established between two distinct valid people — never at Stage 3 sparring duels and never
		# for non-person IDs or failed marriage eligibility.
		if tied_dao_lu and lead_a != lead_b and _NpcMemories._is_person_id(lead_a) and _NpcMemories._is_person_id(lead_b):
			fam_mem_a = "dao_lu_bond"
			fam_mem_b = "dao_lu_bond"
			trigger_a = "dao_lu_bond"
			trigger_b = "dao_lu_bond"
		else:
			fam_mem_a = "arc_climax"
			fam_mem_b = "arc_climax"
			trigger_a = "arc_climax"
			trigger_b = "arc_climax"
	elif is_climax:
		fam_mem_a = "arc_climax"
		fam_mem_b = "arc_climax"
		trigger_a = "arc_climax"
		trigger_b = "arc_climax"

	if a_alive and fam_mem_a != "":
		var params_a: Dictionary = {"target": name_b, "other_id": lead_b}
		var ref_a: String = event_id
		if fam_mem_a == "relic_claim":
			if arc_id_m != "":
				params_a["arc_id"] = arc_id_m
			if eff_item_id != "":
				params_a["item_id"] = eff_item_id
				ref_a = eff_item_id
			if eff_item_name != "":
				params_a["item_name"] = eff_item_name
				params_a["item"] = eff_item_name
		elif fam_mem_a == "betrayal" and fam_id == "mentor_betrayal":
			params_a["actor_role"] = "master_betrayed"; params_a["betrayer_id"] = lead_b; params_a["detail"] = "betrayed_by_disciple"
			if bool(arc.get("betrayal_tie_ended", false)): params_a["skip_ledger"] = true
		if fam_mem_a == "betrayal" and not bool(arc.get("betrayal_tie_ended", false)) and (str(pa.get("spouse_id", "")).strip_edges() == lead_b or str(pb.get("spouse_id", "")).strip_edges() == lead_a):
			_AgencyGuards.enqueue_spouse_betrayal_tie(db, lead_b, lead_a, event_id)
		_NpcMemories.record_memory(db, lead_a, fam_mem_a, ref_a, "mem." + fam_mem_a, params_a, year, season)
		if trigger_a != "": _NpcMemories.maybe_evolve_trait(db, lead_a, trigger_a, abs_season, gd, year, season)
	if b_alive and fam_mem_b != "":
		var params_b: Dictionary = {"target": name_a, "other_id": lead_a}; var ref_b: String = event_id
		if fam_mem_b == "relic_claim":
			if arc_id_m != "": params_b["arc_id"] = arc_id_m
			if eff_item_id != "": params_b["item_id"] = eff_item_id; ref_b = eff_item_id
			if eff_item_name != "": params_b["item_name"] = eff_item_name; params_b["item"] = eff_item_name
		elif fam_mem_b == "betrayal" and fam_id == "mentor_betrayal":
			params_b["actor_role"] = "disciple_renounced"; params_b["master_id"] = lead_a; params_b["detail"] = "renounced_master"
			if bool(arc.get("betrayal_tie_ended", false)): params_b["skip_ledger"] = true
		if fam_mem_b == "betrayal" and not bool(arc.get("betrayal_tie_ended", false)) and (str(pa.get("spouse_id", "")).strip_edges() == lead_b or str(pb.get("spouse_id", "")).strip_edges() == lead_a):
			_AgencyGuards.enqueue_spouse_betrayal_tie(db, lead_a, lead_b, event_id)
		_NpcMemories.record_memory(
			db, lead_b, fam_mem_b, ref_b, "mem." + fam_mem_b,
			params_b, year, season
		)
		if trigger_b != "":
			_NpcMemories.maybe_evolve_trait(db, lead_b, trigger_b, abs_season, gd, year, season)


static func _soft_pivot_outcome_tag(fam_id: String) -> String:
	return str(_SOFT_PIVOT_OUTCOMES.get(fam_id, "soft_pivot_envoy"))


static func _parse_variant_idx(variant_id: String) -> int:
	if variant_id == "":
		return 1
	var pos: int = variant_id.rfind("_v")
	if pos >= 0:
		var tail: String = variant_id.substr(pos + 2)
		if tail.is_valid_int():
			return maxi(1, tail.to_int())
	return 1


static func _lead_primary_trait(p: Dictionary) -> String:
	if p.is_empty():
		return "steady"
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		var nt_d: Dictionary = nt_v as Dictionary
		var pers_v: Variant = nt_d.get("personality", null)
		if pers_v is Array and not (pers_v as Array).is_empty():
			var first_p: Variant = (pers_v as Array)[0]
			var tid_p: String = (
				str((first_p as Dictionary).get("id", "")) if first_p is Dictionary else str(first_p)
			).strip_edges().to_lower()
			if tid_p != "":
				return tid_p
		for raw_list in nt_d.values():
			if raw_list is Array and not (raw_list as Array).is_empty():
				var first_v: Variant = (raw_list as Array)[0]
				var tid: String = (
					str((first_v as Dictionary).get("id", "")) if first_v is Dictionary else str(first_v)
				).strip_edges().to_lower()
				if tid != "":
					return tid
	elif nt_v is Array and not (nt_v as Array).is_empty():
		var first_a: Variant = (nt_v as Array)[0]
		var tid_a: String = (
			str((first_a as Dictionary).get("id", "")) if first_a is Dictionary else str(first_a)
		).strip_edges().to_lower()
		if tid_a != "":
			return tid_a
	var tr_v: Variant = p.get("traits", null)
	if tr_v is Array and not (tr_v as Array).is_empty():
		var first_t: Variant = (tr_v as Array)[0]
		var tid_t: String = (
			str((first_t as Dictionary).get("id", "")) if first_t is Dictionary else str(first_t)
		).strip_edges().to_lower()
		if tid_t != "":
			return tid_t
	return "steady"


static func _canonical_fallback_outcome(reason: String) -> String:
	match reason.strip_edges().to_lower():
		"soft_pivot":
			return "soft_pivot"
		"actor_died":
			return "actor_died"
		"timeout":
			return "timeout"
		"actor_possessed", "possessed":
			return "possessed"
		"player_courting", "courting":
			return "courting"
		_:
			return "closure"


static func _stamp_kill_event_cause(
	db: WorldDB, ev_id: String, cause_key: String, arc_id: String, fam_id: String
) -> void:
	if db == null or ev_id == "" or cause_key == "":
		return
	var ev: Dictionary = db.get_record("events", ev_id)
	if ev.is_empty():
		return
	var d: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
	d["cause_key"] = cause_key
	d["cause_kind"] = cause_key
	if arc_id != "":
		d["arc_id"] = arc_id
	if fam_id != "":
		d["arc_family"] = fam_id
	if d.get("prose") is Dictionary and (d["prose"] as Dictionary).get("slots") is Dictionary:
		var sl: Dictionary = (d["prose"] as Dictionary)["slots"] as Dictionary
		sl["cause_key"] = cause_key
		sl["cause_kind"] = cause_key
	ev["data"] = d


static func _build_arc_stage_prose(
	fam_id: String,
	stage_num: int,
	variant_id: String,
	pa: Dictionary,
	pb: Dictionary,
	name_a: String,
	name_b: String,
	place_id: String,
	has_duel: bool,
	lead_a: String = "",
	lead_b: String = "",
	winner_id: String = "",
	item_name: String = "",
	override_actor_id: String = ""
) -> Dictionary:
	# For `mentor_betrayal`, `lead_a` is the master (senior) and `lead_b` is the disciple (junior);
	# normally the prose actor is the disciple (`lead_b`) renouncing the master (`lead_a`), EXCEPT
	# when `override_actor_id` is explicitly supplied (e.g. `reason == "actor_died"` pivot climax
	# where the living survivor MUST be the actor and the fallen lead MUST be the target!).
	var use_b_as_actor: bool
	if override_actor_id != "" and (override_actor_id == lead_a or override_actor_id == lead_b):
		use_b_as_actor = (override_actor_id == lead_b)
	else:
		use_b_as_actor = (
			fam_id == "mentor_betrayal"
			or (has_duel and winner_id != "" and lead_b != "" and winner_id == lead_b and winner_id != lead_a)
		)
	var protag_rec: Dictionary = pb if use_b_as_actor else pa
	var foil_rec: Dictionary = pa if use_b_as_actor else pb
	var protag_name: String = name_b if use_b_as_actor else name_a
	var foil_name: String = name_a if use_b_as_actor else name_b
	var sect_id: String = str(protag_rec.get("sect_id", "")).strip_edges()
	if sect_id == "":
		sect_id = str(foil_rec.get("sect_id", "")).strip_edges()
	var mem_kind: String = ""
	if stage_num >= 4:
		mem_kind = "arc_climax"
	elif has_duel:
		mem_kind = "duel_win"
	elif fam_id == "mentor_betrayal":
		mem_kind = "betrayal"
	elif fam_id == "relic_scramble":
		mem_kind = "relic_claim"
	elif fam_id == "forbidden_bond":
		mem_kind = "bond_formed"
	var slots := {
		"family": fam_id,
		"beat": clampi(stage_num, 1, 4),
		"motive": str(_FAMILY_MOTIVE_TAGS.get(fam_id, "fate")),
		"cause_key": _arc_family_cause_key(fam_id),
		"cause_kind": _arc_family_cause_key(fam_id),
		"trait_tag": _lead_primary_trait(protag_rec),
		"place_id": place_id,
		"sect_id": sect_id,
		"realm": clampi(int(protag_rec.get("realm_index", 0)), 0, 4),
		"mem_kind": mem_kind,
		"actor": protag_name,
		"target": foil_name,
		"variant_idx": _parse_variant_idx(variant_id),
	}
	if override_actor_id != "" and lead_a != "" and lead_b != "":
		slots["actor_id"] = lead_b if use_b_as_actor else lead_a
		slots["target_id"] = lead_a if use_b_as_actor else lead_b
	elif fam_id == "mentor_betrayal":
		slots["actor_id"] = lead_b
		slots["target_id"] = lead_a
	if item_name != "":
		slots["item"] = item_name
		slots["item_name"] = item_name
	return {
		"comp_id": "arc_stage",
		"slots": slots,
	}


static func _build_arc_fallback_prose(
	fam_id: String,
	stage_num: int,
	outcome_tag: String,
	surv_rec: Dictionary,
	fall_rec: Dictionary,
	surv_name: String,
	fall_name: String,
	place_id: String,
	pivot_style: String = ""
) -> Dictionary:
	var sect_id: String = str(surv_rec.get("sect_id", "")).strip_edges()
	if sect_id == "":
		sect_id = str(fall_rec.get("sect_id", "")).strip_edges()
	var actor_s: String = surv_name if surv_name != "" else fall_name
	var target_s: String = fall_name if surv_name != "" else ""
	var slots := {
		"family": fam_id,
		"beat": clampi(stage_num, 1, 4),
		"outcome": outcome_tag,
		"place_id": place_id,
		"sect_id": sect_id,
		"actor": actor_s,
		"target": target_s,
	}
	if pivot_style != "":
		slots["pivot_style"] = pivot_style
	return {
		"comp_id": "arc_fallback",
		"slots": slots,
	}


static func _logical_age_readonly(
	db: WorldDB, p: Dictionary, pid: String, age_soa_dirty: bool, slots_view_ro: Dictionary
) -> float:
	var age_f: float = float(p.get("age", 18.0))
	if age_soa_dirty and pid != "":
		var sl_v: Variant = slots_view_ro.get(pid, null)
		if sl_v != null:
			var s2_a: float = db.get_s2_age_slot(int(sl_v))
			if s2_a > age_f:
				age_f = s2_a
	return age_f


static func _is_historic_arc_legend(p: Dictionary) -> bool:
	if p.is_empty():
		return false
	if int(p.get("realm_index", 0)) >= 3:
		return true
	var rank_norm: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
	if rank_norm == "tong_chu" or rank_norm == "sect_master":
		return true
	var auth_rank: String = str(p.get("authored_rank", "")).strip_edges().to_lower()
	return auth_rank == "tong_chu" or auth_rank == "sect_master"


static func _mark_milestone_if_unset(
	db: WorldDB, p: Dictionary, pid: String, is_upset_win: bool = false
) -> void:
	if pid == "" or p.is_empty():
		return
	if not is_upset_win and not _is_historic_arc_legend(p):
		return
	if not bool(p.get("has_ledger_or_biography_milestone", false)):
		db.set_person_flag_raw(pid, "has_ledger_or_biography_milestone", true)


static func _is_claimed_in_map(claims: Dictionary, pid: String, abs_season: int) -> bool:
	if not claims.has(pid):
		return false
	var ev: Variant = claims[pid]
	if not (ev is Dictionary):
		return false
	var entry: Dictionary = ev as Dictionary
	if int(entry.get("until_season", -1)) < abs_season:
		return false
	var owner_s: String = str(entry.get("owner", ""))
	var ref_s: String = str(entry.get("ref_id", "")).strip_edges()
	return _ACTOR_CLAIM_OWNERS.has(owner_s) and ref_s != ""


static func _release_claims_in_map(claims: Dictionary, owner: String, ref_id: String, pids: Array) -> void:
	var clean_ref: String = ref_id.strip_edges()
	for raw_pid in pids:
		var pid: String = str(raw_pid).strip_edges()
		if pid == "" or not claims.has(pid):
			continue
		var ev: Variant = claims[pid]
		if ev is Dictionary:
			var entry: Dictionary = ev as Dictionary
			if str(entry.get("owner", "")) == owner and str(entry.get("ref_id", "")).strip_edges() == clean_ref:
				claims.erase(pid)


static func _push_recent_closed(recent_closed: Array, arc_id: String, cap: int) -> void:
	if arc_id == "":
		return
	recent_closed.append(arc_id)
	if recent_closed.size() > cap:
		var excess: int = recent_closed.size() - cap
		for _i in excess:
			recent_closed.pop_front()


# --- Pure Data Lookup & Utility Helpers -----------------------------------------------------------


static func _mortality_cfg(cfg: Dictionary) -> Dictionary:
	var m_v: Variant = cfg.get("mortality", null)
	if m_v is Dictionary:
		return m_v as Dictionary
	return cfg


static func _lookup_realm_escape(mcfg: Dictionary, r_idx: int) -> float:
	var re_v: Variant = mcfg.get("realm_escape", null)
	if re_v is Dictionary:
		var rd: Dictionary = re_v as Dictionary
		if rd.has(str(r_idx)):
			return float(rd[str(r_idx)])
		if rd.has(r_idx):
			return float(rd[r_idx])
	elif re_v is Array:
		var ra: Array = re_v as Array
		if not ra.is_empty():
			return float(ra[clampi(r_idx, 0, ra.size() - 1)])
	return float(_DEFAULT_REALM_ESCAPE[clampi(r_idx, 0, _DEFAULT_REALM_ESCAPE.size() - 1)])


static func _extract_trait_ids_lower(p: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid: String = (
						str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
					).strip_edges().to_lower()
					if tid != "":
						out.append(tid)
	elif nt_v is Array:
		for raw_t in nt_v as Array:
			var tid: String = (
				str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
			).strip_edges().to_lower()
			if tid != "":
				out.append(tid)
	var tr_v: Variant = p.get("traits", null)
	if tr_v is Array:
		for raw_t in tr_v as Array:
			var tid: String = (
				str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
			).strip_edges().to_lower()
			if tid != "":
				out.append(tid)
	return out


static func _lookup_stage_float(src: Variant, stage: int, fallback: float) -> float:
	if src is Array:
		var arr: Array = src as Array
		var idx: int = clampi(stage - 1, 0, arr.size() - 1)
		if not arr.is_empty():
			return float(arr[idx])
	elif src is Dictionary:
		var d: Dictionary = src as Dictionary
		var sk: String = str(stage)
		if d.has(sk):
			return float(d[sk])
		if d.has(stage):
			return float(d[stage])
	return fallback


static func _lookup_stage_int(src: Variant, stage: int, fallback: int) -> int:
	if src is Array:
		var arr: Array = src as Array
		var idx: int = clampi(stage - 1, 0, arr.size() - 1)
		if not arr.is_empty():
			return maxi(1, int(arr[idx]))
	elif src is Dictionary:
		var d: Dictionary = src as Dictionary
		var sk: String = str(stage)
		if d.has(sk):
			return maxi(1, int(d[sk]))
		if d.has(stage):
			return maxi(1, int(d[stage]))
	return maxi(1, fallback)


static func _build_stage_cd_lut(cfg: Dictionary, agency_doc: Dictionary = {}) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(5)
	var cds_v: Variant = agency_doc.get("stage_cooldowns", null) if agency_doc.has("stage_cooldowns") else cfg.get("stage_cooldowns", null)
	var has_def: bool = cfg.has("stage_cooldown_default") and not agency_doc.has("stage_cooldowns")
	var def_cd: int = maxi(1, int(cfg.get("stage_cooldown_default", 3)))
	out[0] = def_cd
	for s_i in range(1, 5):
		var sk: String = str(s_i)
		var fallback_cd: int = def_cd if has_def else int(_DEFAULT_STAGE_COOLDOWNS.get(sk, 3))
		out[s_i] = _lookup_stage_int(cds_v, s_i, fallback_cd)
	return out


static func _eval_p_fatal_direct(
	p: Dictionary,
	cause: String,
	has_escape_talisman: bool,
	base_map: Dictionary,
	realm_esc_arr: PackedFloat64Array,
	tal_val: float,
	cautious_b: float,
	reckless_p: float,
	severe_inj_p: float,
	cast_buf_y: float,
	esc_floor: float,
	esc_cap: float,
	fatal_floor: float,
	fatal_cap: float
) -> float:
	var clean_cause: String = cause if cause != "" else "duel"
	var base_f: float = float(base_map.get(clean_cause, _DEFAULT_BASE_FATAL.get(clean_cause, 0.12)))
	var realm_esc: float = realm_esc_arr[clampi(int(p.get("realm_index", 0)), 0, 4)]
	var talisman_bonus: float = tal_val if has_escape_talisman else 0.0

	var has_cautious: bool = false
	var has_reckless: bool = false
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v != null:
		if nt_v is Dictionary:
			var nt_d: Dictionary = nt_v as Dictionary
			for nt_k in nt_d:
				var raw_list: Variant = nt_d[nt_k]
				if raw_list is Array:
					for raw_t in raw_list as Array:
						if raw_t is String:
							var fl_v: Variant = _trait_flag_cache.get(raw_t, null)
							var fl: int
							if fl_v != null:
								fl = int(fl_v)
							else:
								var tid: String = (raw_t as String).strip_edges().to_lower()
								fl = 1 if _CAUTIOUS_TRAITS.has(tid) else (2 if _RECKLESS_TRAITS.has(tid) else 0)
								if _trait_flag_cache.size() < 512:
									_trait_flag_cache[raw_t] = fl
							if fl == 1:
								has_cautious = true
							elif fl == 2:
								has_reckless = true
						elif raw_t is Dictionary:
							var tid_d: String = str((raw_t as Dictionary).get("id", "")).strip_edges().to_lower()
							if _CAUTIOUS_TRAITS.has(tid_d):
								has_cautious = true
							elif _RECKLESS_TRAITS.has(tid_d):
								has_reckless = true
		elif nt_v is Array:
			for raw_t in nt_v as Array:
				var tid: String = (
					str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
				).strip_edges().to_lower()
				if _CAUTIOUS_TRAITS.has(tid):
					has_cautious = true
				elif _RECKLESS_TRAITS.has(tid):
					has_reckless = true
	var tr_v: Variant = p.get("traits", null)
	if tr_v is Array and not (tr_v as Array).is_empty():
		for raw_t in tr_v as Array:
			var tid: String = (
				str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
			).strip_edges().to_lower()
			if _CAUTIOUS_TRAITS.has(tid):
				has_cautious = true
			elif _RECKLESS_TRAITS.has(tid):
				has_reckless = true

	var trait_adj: float = 0.0
	if has_cautious:
		trait_adj += cautious_b
	if has_reckless:
		trait_adj += reckless_p
	if (
		int(p.get("injured_seasons", 0)) > 0
		or bool(p.get("injured_this_season", false))
		or bool(p.get("severe_injury", false))
		or bool(p.get("severely_injured", false))
	):
		trait_adj += severe_inj_p
	var cautious_bonus: float = clampf(trait_adj, -0.30, 0.15)

	var ck_v: Variant = p.get("cast_key", null)
	var cast_buf: float = 0.0
	if ck_v != null and ck_v != "":
		if str(ck_v).strip_edges() != "":
			cast_buf = cast_buf_y
	var escape_mit: float = clampf(realm_esc + talisman_bonus + cautious_bonus + cast_buf, esc_floor, esc_cap)
	return clampf(base_f * (1.0 - escape_mit), fatal_floor, fatal_cap)


static func _build_stage_meta(
	stage_def: Dictionary, stage_num: int, def_lethal: String, stage_cd_arr: PackedInt32Array
) -> Dictionary:
	var lc: String = str(stage_def.get("lethal_cause", "")).strip_edges()
	if lc == "":
		lc = def_lethal
	var cd: int = stage_cd_arr[stage_num] if stage_num < stage_cd_arr.size() else maxi(1, int(stage_def.get("cooldown_seasons", 3)))
	return {
		"ev_type": str(stage_def.get("event_type", "arc_climax" if stage_num >= 4 else "arc_stage_advance")),
		"has_duel": bool(stage_def.get("has_duel", false)),
		"is_nonlethal_spar": bool(stage_def.get("is_nonlethal_spar", false)),
		"lethal_cause": lc,
		"tie_effect": str(stage_def.get("tie_effect", "")).strip_edges(),
		"headline_key": str(stage_def.get("headline_key", "")),
		"beat_label_key": str(stage_def.get("beat_label_key", "")),
		"cooldown": cd,
		"ripple_family": str(stage_def.get("ripple_family", "")).strip_edges(),
		"ripple_chance": float(stage_def.get("ripple_chance", 0.0)),
	}


static func _lookup_variant_fast(variants_by_fam: Dictionary, fam_id: String, variant_id: String) -> Dictionary:
	var vmap_v: Variant = variants_by_fam.get(fam_id, null)
	if not (vmap_v is Dictionary):
		return {}
	var vmap: Dictionary = vmap_v as Dictionary
	if variant_id != "" and vmap.has(variant_id):
		return vmap[variant_id] as Dictionary
	return vmap.get("", {}) as Dictionary


static func _lookup_stage_fast(stages_by_vid: Dictionary, variant: Dictionary, stage_num: int) -> Dictionary:
	var vid_v: Variant = variant.get("id", null)
	if vid_v != null:
		var smap_v: Variant = stages_by_vid.get(vid_v, null)
		if smap_v is Dictionary and (smap_v as Dictionary).has(stage_num):
			return (smap_v as Dictionary)[stage_num] as Dictionary
	return _find_stage_def(variant, stage_num)


static func _index_families(doc: Dictionary, gd: GameData = null) -> Dictionary:
	var agency_doc: Dictionary = (
		gd.npc_agency()
		if (gd != null and gd.registry != null and gd.registry.has_file("npc_agency"))
		else {}
	)
	if (
		is_same(doc, _cached_fam_doc_ref)
		and is_same(agency_doc, _cached_agency_doc_ref)
		and not _cached_fam_idx.is_empty()
	):
		return _cached_fam_idx
	var cfg: Dictionary = doc.get("config", {}) as Dictionary if doc.get("config", null) is Dictionary else {}
	var stage_cd_arr: PackedInt32Array = _build_stage_cd_lut(cfg, agency_doc)
	var ordered: Array[Dictionary] = []
	var by_id: Dictionary = {}
	var variants_by_fam: Dictionary = {}
	var stages_by_vid: Dictionary = {}
	var stage_meta_by_vid: Dictionary = {}
	var variant_meta_by_vid: Dictionary = {}
	var title_fb_by_fam: Dictionary = {}
	var cause_key_by_fam: Dictionary = {}
	var is_romance_by_fam: Dictionary = {}
	var default_lethal_by_fam: Dictionary = {}
	var fams_v: Variant = doc.get("families", null)
	if fams_v is Array:
		for raw_f in fams_v as Array:
			if not (raw_f is Dictionary):
				continue
			var fd: Dictionary = raw_f as Dictionary
			var fid: String = str(fd.get("id", "")).strip_edges()
			if fid == "":
				continue
			by_id[fid] = fd
			ordered.append(fd)
			title_fb_by_fam[fid] = fid.replace("_", " ").capitalize()
			cause_key_by_fam[fid] = _arc_family_cause_key(fid)
			is_romance_by_fam[fid] = bool(fd.get("is_romance", false))
			var def_lethal: String = str(fd.get("default_lethal_cause", "duel"))
			default_lethal_by_fam[fid] = def_lethal
			var vmap: Dictionary = {}
			var vars_v: Variant = fd.get("variants", null)
			if vars_v is Array and not (vars_v as Array).is_empty():
				var vars: Array = vars_v as Array
				if vars[0] is Dictionary:
					vmap[""] = vars[0]
				for rv in vars:
					if not (rv is Dictionary):
						continue
					var vd: Dictionary = rv as Dictionary
					var vid: String = str(vd.get("id", ""))
					if vid != "":
						vmap[vid] = vd
						var smap: Dictionary = {}
						var smeta_map: Dictionary = {}
						for s_num in range(1, 5):
							var sdef: Dictionary = _find_stage_def(vd, s_num)
							smap[s_num] = sdef
							smeta_map[s_num] = _build_stage_meta(sdef, s_num, def_lethal, stage_cd_arr)
						stages_by_vid[vid] = smap
						stage_meta_by_vid[vid] = smeta_map
						var s4m: Dictionary = smeta_map[4] as Dictionary
						variant_meta_by_vid[vid] = {
							"id": vid,
							"title_key": str(vd.get("title_key", "")),
							"s4_headline_key": s4m["headline_key"] as String,
							"s4_ripple_family": s4m["ripple_family"] as String,
							"s4_ripple_chance": s4m["ripple_chance"] as float,
						}
			variants_by_fam[fid] = vmap
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a["id"]) < str(b["id"]))
	var n_ord: int = ordered.size()
	var fam_ids := PackedStringArray()
	var fam_base_w := PackedFloat64Array()
	var fam_target_share := PackedFloat64Array()
	fam_ids.resize(n_ord)
	fam_base_w.resize(n_ord)
	fam_target_share.resize(n_ord)
	for i in n_ord:
		var fd: Dictionary = ordered[i]
		fam_ids[i] = str(fd.get("id", ""))
		fam_base_w[i] = maxf(0.0, float(fd.get("base_weight", 1.0)))
		fam_target_share[i] = maxf(0.01, float(fd.get("target_share", 0.125)))

	var arc_hard_max: int = maxi(0, int(cfg.get("arc_hard_max", 80)))
	var max_new_arcs: int = maxi(0, int(cfg.get("max_new_arcs_per_season", 6)))
	var base_adv_src: Variant = (
		agency_doc.get("base_advance", null)
		if agency_doc.has("base_advance")
		else cfg.get("base_advance", _DEFAULT_BASE_ADVANCE)
	)
	var stage_max_def: int = maxi(
		1,
		int(
			agency_doc.get(
				"stage_max_seasons",
				cfg.get("stage_max_seasons", _DEFAULT_STAGE_MAX_SEASONS)
			)
		)
	)
	var soft_pivot_def: int = maxi(
		1,
		int(
			agency_doc.get(
				"stage_soft_pivot_season",
				cfg.get("stage_soft_pivot_season", _DEFAULT_STAGE_SOFT_PIVOT_SEASON)
			)
		)
	)
	var mcfg: Dictionary = _mortality_cfg(cfg)
	var mort_base_map_v: Variant = mcfg.get("base_fatal", null)
	var mort_base_map: Dictionary = mort_base_map_v as Dictionary if mort_base_map_v is Dictionary else _DEFAULT_BASE_FATAL
	var mort_realm_esc := PackedFloat64Array()
	mort_realm_esc.resize(5)
	for ri in 5:
		mort_realm_esc[ri] = _lookup_realm_escape(mcfg, ri)

	var res := {
		"cfg": cfg,
		"ordered": ordered,
		"by_id": by_id,
		"variants_by_fam": variants_by_fam,
		"stages_by_vid": stages_by_vid,
		"stage_meta_by_vid": stage_meta_by_vid,
		"variant_meta_by_vid": variant_meta_by_vid,
		"title_fb_by_fam": title_fb_by_fam,
		"cause_key_by_fam": cause_key_by_fam,
		"is_romance_by_fam": is_romance_by_fam,
		"default_lethal_by_fam": default_lethal_by_fam,
		"fam_ids": fam_ids,
		"fam_base_w": fam_base_w,
		"fam_target_share": fam_target_share,
		"arc_hard_max": arc_hard_max,
		"arc_target": clampi(int(cfg.get("arc_target", 70)), 0, arc_hard_max),
		"arc_band_min": maxi(0, int(cfg.get("arc_band_min", 60))),
		"max_new_arcs": max_new_arcs,
		"warmup_cap": maxi(max_new_arcs, int(cfg.get("arc_warmup_cap", 10))),
		"stage_max_default": stage_max_def,
		"soft_pivot_season": soft_pivot_def,
		"pair_cd": maxi(1, int(cfg.get("pair_arc_cooldown_seasons", 40))),
		"closed_cap": maxi(1, int(cfg.get("recent_closed_cap", 64))),
		"max_family_share": float(cfg.get("max_family_share", 0.25)),
		"share_floor": maxf(0.001, float(cfg.get("family_share_floor", 0.02))),
		"min_mult": float(cfg.get("family_share_min_mult", 0.5)),
		"max_mult": float(cfg.get("family_share_max_mult", 2.0)),
		"base_adv_1": _lookup_stage_float(base_adv_src, 1, 0.30),
		"base_adv_2": _lookup_stage_float(base_adv_src, 2, 0.30),
		"base_adv_3": _lookup_stage_float(base_adv_src, 3, 0.28),
		"base_adv_4": _lookup_stage_float(base_adv_src, 4, 0.45),
		"urgency_per_s": float(cfg.get("urgency_per_season", 0.10)),
		"adv_floor": float(cfg.get("advance_floor", 0.15)),
		"adv_cap": float(cfg.get("advance_cap", 1.0)),
		"stage_cd_arr": stage_cd_arr,
		"mort_base_map": mort_base_map,
		"mort_realm_esc": mort_realm_esc,
		"mort_tal_val": float(mcfg.get("talisman_bonus", 0.25)),
		"mort_cautious_b": float(mcfg.get("cautious_bonus", 0.15)),
		"mort_reckless_p": float(mcfg.get("reckless_penalty", -0.15)),
		"mort_severe_inj_p": float(mcfg.get("severe_injury_penalty", -0.15)),
		"mort_esc_floor": float(mcfg.get("escape_floor", -0.30)),
		"mort_esc_cap": float(mcfg.get("escape_cap", 0.85)),
		"mort_fatal_floor": float(mcfg.get("fatal_floor", 0.02)),
		"mort_fatal_cap": float(mcfg.get("fatal_cap", 0.65)),
		"mort_buf_max": maxf(0.0, float(mcfg.get("cast_early_buffer_max", 0.30))),
		"mort_end_year": float(mcfg.get("cast_early_buffer_end_year", 1230)),
		"mort_span_years": maxf(1.0, float(mcfg.get("cast_early_buffer_span_years", 30.0))),
	}
	_cached_fam_doc_ref = doc
	_cached_agency_doc_ref = agency_doc
	_cached_fam_idx = res
	return res


static func _is_arc_array_sorted(arr: Array) -> bool:
	var prev: String = ""
	for raw_a in arr:
		if not (raw_a is Dictionary):
			return false
		var cv: Variant = (raw_a as Dictionary).get("arc_id", "")
		var cur: String = cv if cv is String else str(cv)
		if cur < prev:
			return false
		prev = cur
	return true


static func _find_variant_def(fam_by_id: Dictionary, fam_id: String, variant_id: String) -> Dictionary:
	var fd_v: Variant = fam_by_id.get(fam_id, null)
	if not (fd_v is Dictionary):
		return {}
	var vars_v: Variant = (fd_v as Dictionary).get("variants", null)
	if not (vars_v is Array) or (vars_v as Array).is_empty():
		return {}
	var vars: Array = vars_v as Array
	if variant_id != "":
		for rv in vars:
			if rv is Dictionary and str((rv as Dictionary).get("id", "")) == variant_id:
				return rv as Dictionary
	return vars[0] as Dictionary if vars[0] is Dictionary else {}


static func _find_stage_def(variant: Dictionary, stage_num: int) -> Dictionary:
	var stages_v: Variant = variant.get("stages", null)
	if not (stages_v is Array) or (stages_v as Array).is_empty():
		return {"stage": stage_num}
	var stages: Array = stages_v as Array
	for rs in stages:
		if rs is Dictionary and int((rs as Dictionary).get("stage", 0)) == stage_num:
			return rs as Dictionary
	var idx: int = clampi(stage_num - 1, 0, stages.size() - 1)
	return stages[idx] as Dictionary if stages[idx] is Dictionary else {"stage": stage_num}


static func _stage_cooldown(stage_def: Dictionary, stage_num: int, cfg: Dictionary) -> int:
	var cds_v: Variant = cfg.get("stage_cooldowns", null)
	if cds_v != null:
		return _lookup_stage_int(cds_v, stage_num, int(_DEFAULT_STAGE_COOLDOWNS.get(str(stage_num), 3)))
	if stage_def.has("cooldown_seasons"):
		return maxi(1, int(stage_def["cooldown_seasons"]))
	return maxi(1, int(cfg.get("stage_cooldown_default", _DEFAULT_STAGE_COOLDOWNS.get(str(stage_num), 3))))


static func _is_eligible_actor(p: Dictionary, player_id: String) -> bool:
	if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
		return false
	if player_id != "" and str(p.get("id", "")) == player_id:
		return false
	return true


static func _pick_arc_place(
	pa: Dictionary,
	pb: Dictionary,
	places_tbl: Dictionary,
	matrix: _TravelCostMatrix = null,
	max_travel_seasons: int = _DEFAULT_MAX_TRAVEL_SEASONS
) -> String:
	var la: String = str(pa.get("location_id", "")).strip_edges()
	var lb: String = str(pb.get("location_id", "")).strip_edges()
	var la_ok: bool = la != "" and places_tbl.has(la)
	var lb_ok: bool = lb != "" and places_tbl.has(lb)
	if matrix != null and la_ok and lb_ok and la != lb:
		var ra: int = clampi(int(pa.get("realm_index", 0)), 0, 4)
		var rb: int = clampi(int(pb.get("realm_index", 0)), 0, 4)
		var conv_cap: int = mini(max_travel_seasons, 10)
		var la_pl_v: Variant = places_tbl.get(la, null)
		var lb_pl_v: Variant = places_tbl.get(lb, null)
		var la_vis: bool = not (la_pl_v is Dictionary and bool((la_pl_v as Dictionary).get("hidden", false)))
		var lb_vis: bool = not (lb_pl_v is Dictionary and bool((lb_pl_v as Dictionary).get("hidden", false)))
		if la_vis and matrix.eta_seasons(lb, la, rb, conv_cap, 1.0) > 0:
			return la
		if lb_vis and matrix.eta_seasons(la, lb, ra, conv_cap, 1.0) > 0:
			return lb
		# Neither home place is directly reachable within convergence cap -> pick a deterministic
		# midpoint venue near (mx, my) that BOTH leads can reach within `max_travel_seasons`!
		var ia: int = matrix.place_index(la)
		var ib: int = matrix.place_index(lb)
		var pids: PackedStringArray = matrix.place_ids
		var n_pl: int = pids.size()
		var xs_idx: PackedInt32Array = matrix._x_sorted_idx
		var xs_x: PackedFloat32Array = matrix._x_sorted_pos_x
		if ia >= 0 and ib >= 0 and n_pl > 2 and xs_idx.size() == n_pl and xs_x.size() == n_pl:
			var mx: float = 0.5 * (matrix.place_pos_x[ia] + matrix.place_pos_x[ib])
			var my: float = 0.5 * (matrix.place_pos_y[ia] + matrix.place_pos_y[ib])
			var lo: int = 0
			var hi: int = n_pl
			while lo < hi:
				var mid: int = (lo + hi) >> 1
				if xs_x[mid] < mx:
					lo = mid + 1
				else:
					hi = mid
			var win_lo: int = maxi(0, lo - 24)
			var win_hi: int = mini(n_pl - 1, lo + 24)
			var best_mid: String = ""
			var best_d2: float = 1.0e30
			for wi in range(win_lo, win_hi + 1):
				var c_idx: int = xs_idx[wi]
				var cand_id: String = pids[c_idx]
				if cand_id == "" or not places_tbl.has(cand_id):
					continue
				var cpl_v: Variant = places_tbl.get(cand_id, null)
				if cpl_v is Dictionary and bool((cpl_v as Dictionary).get("hidden", false)):
					continue
				var dx: float = matrix.place_pos_x[c_idx] - mx
				var dy: float = matrix.place_pos_y[c_idx] - my
				var d2: float = dx * dx + dy * dy
				if best_mid != "" and d2 >= best_d2:
					continue
				if matrix.eta_seasons(la, cand_id, ra, conv_cap, 1.0) > 0 and matrix.eta_seasons(lb, cand_id, rb, conv_cap, 1.0) > 0:
					best_d2 = d2
					best_mid = cand_id
			if best_mid != "":
				return best_mid
		if la_vis and matrix.eta_seasons(lb, la, rb, max_travel_seasons, 1.0) > 0:
			return la
		if lb_vis and matrix.eta_seasons(la, lb, ra, max_travel_seasons, 1.0) > 0:
			return lb
	if la_ok:
		return la
	if lb_ok:
		return lb
	return la if la != "" else lb


static func _resolve_max_travel_seasons(gd: GameData, ctx: Dictionary) -> int:
	if ctx.has("max_travel_seasons"):
		return maxi(1, int(ctx["max_travel_seasons"]))
	if gd != null and gd.registry != null and gd.registry.has_file("npc_agency"):
		return maxi(1, int(gd.npc_agency().get("max_npc_travel_seasons", _DEFAULT_MAX_TRAVEL_SEASONS)))
	return _DEFAULT_MAX_TRAVEL_SEASONS


static func _has_active_travel(p: Dictionary) -> bool:
	var ag_v: Variant = p.get("agent", null)
	if not (ag_v is Dictionary):
		return false
	var tr_v: Variant = (ag_v as Dictionary).get("travel", null)
	return tr_v is Dictionary and not (tr_v as Dictionary).is_empty()


static func _is_mortal_reloc_protected(
	db: WorldDB,
	p: Dictionary,
	pid: String,
	player_id: String,
	has_ctx_prot: bool,
	is_embodied: bool,
	reveal_att: int,
	mortal_reloc_prot: Dictionary
) -> bool:
	if has_ctx_prot:
		if not is_embodied:
			return false
		if int(p.get("attitude", 0)) >= reveal_att:
			return true
		if pid != "" and mortal_reloc_prot.has(pid):
			return true
		if player_id != "" and db != null:
			var pl_ctx_v: Variant = db.table_view("people").get(player_id, null)
			if pl_ctx_v is Dictionary and bool((pl_ctx_v as Dictionary).get("alive", false)):
				var pl_ctx_loc: String = str((pl_ctx_v as Dictionary).get("location_id", "")).strip_edges()
				if pl_ctx_loc != "" and str(p.get("location_id", "")).strip_edges() == pl_ctx_loc:
					return true
		return false
	if player_id == "" or db == null or pid == "":
		return false
	var pl_v: Variant = db.table_view("people").get(player_id, null)
	if not (pl_v is Dictionary) or not bool((pl_v as Dictionary).get("alive", false)):
		return false
	var pl_loc: String = str((pl_v as Dictionary).get("location_id", "")).strip_edges()
	if pl_loc != "" and str(p.get("location_id", "")).strip_edges() == pl_loc:
		return true
	if int(p.get("attitude", 0)) >= reveal_att:
		return true
	for raw_t in db.ties_of_any(player_id):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		if ta != pid and tb != pid:
			continue
		var fv: Variant = td.get("feud", null)
		if (fv is Dictionary and not (fv as Dictionary).is_empty()) or (fv is bool and bool(fv)):
			return true
		var pin_v: Variant = td.get("pin", null)
		if pin_v is Dictionary and not (pin_v as Dictionary).is_empty():
			var pin: Dictionary = pin_v as Dictionary
			if (
				pin.get("dao_lu") == true
				or pin.get("ket_nghia") == true
				or pin.get("companion") == true
				or pin.get("kin") == true
			):
				return true
			if pin.has("su_do") and str(pin["su_do"]).strip_edges() != "":
				return true
	for raw_q in db.table_view("quests").values():
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q as Dictionary
		var qs: String = str(q.get("state", q.get("status", ""))).strip_edges().to_lower()
		if qs != "active" and qs != "accepted" and qs != "open" and qs != "orphaned":
			continue
		var qpl: String = str(q.get("player_id", "")).strip_edges()
		if qpl != "" and qpl != player_id:
			continue
		if (
			str(q.get("giver_id", "")) == pid
			or str(q.get("npc_id", "")) == pid
			or str(q.get("target_id", "")) == pid
			or str(q.get("target_person_id", "")) == pid
		):
			return true
	for raw_st in db.table_view("event_stories").values():
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		if str(st.get("status", "")).strip_edges().to_lower() != "active":
			continue
		if str(st.get("npc_id", "")) == pid or str(st.get("actor_id", "")) == pid or str(st.get("target_id", "")) == pid:
			return true
		var cast_v: Variant = st.get("cast", null)
		if cast_v is Dictionary and (cast_v as Dictionary).values().has(pid):
			return true
		elif cast_v is Array and (cast_v as Array).has(pid):
			return true
	return false


static func _try_start_arc_lead_travel(
	db: WorldDB,
	gd: GameData,
	places_tbl: Dictionary,
	p: Dictionary,
	pid: String,
	dest_place_id: String,
	arc_id: String,
	matrix: _TravelCostMatrix,
	max_travel_seasons: int,
	player_id: String,
	has_ctx_prot: bool,
	is_embodied: bool,
	reveal_att: int,
	mortal_reloc_prot: Dictionary
) -> bool:
	if db == null or matrix == null or pid == "" or dest_place_id == "" or arc_id == "":
		return false
	if places_tbl.size() <= 1 or not places_tbl.has(dest_place_id):
		return false
	var dest_pl_v: Variant = places_tbl.get(dest_place_id, null)
	if dest_pl_v is Dictionary and bool((dest_pl_v as Dictionary).get("hidden", false)):
		return false
	if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
		return false
	var cur_loc_v: Variant = p.get("location_id", "")
	var cur_loc: String = cur_loc_v as String if cur_loc_v is String else str(cur_loc_v).strip_edges()
	if cur_loc == "" or cur_loc == dest_place_id:
		return false
	if _has_active_travel(p):
		return false
	if _is_mortal_reloc_protected(db, p, pid, player_id, has_ctx_prot, is_embodied, reveal_att, mortal_reloc_prot):
		return false
	var ridx: int = clampi(int(p.get("realm_index", 0)), 0, 4)
	if matrix.eta_seasons(cur_loc, dest_place_id, ridx, max_travel_seasons, 1.0) <= 0:
		return false
	var res: Dictionary = _TravelResolver.start_travel(
		db,
		gd,
		pid,
		dest_place_id,
		_ARC_TRAVEL_GOAL_ID,
		_ARC_TRAVEL_HOOK_KIND,
		arc_id,
		1.0,
		max_travel_seasons,
		matrix,
		true
	)
	return bool(res.get("ok", false))


static func _pick_next_stage_arc_place(
	places_tbl: Dictionary,
	cur_place_id: String,
	ridx_a: int,
	ridx_b: int,
	matrix: _TravelCostMatrix,
	max_reloc_seasons: int,
	rng: RandomNumberGenerator
) -> String:
	if matrix == null or cur_place_id == "" or max_reloc_seasons <= 0:
		return ""
	var pids: PackedStringArray = matrix.place_ids
	var n_pl: int = pids.size()
	if n_pl <= 1:
		return ""
	var min_r: int = mini(clampi(ridx_a, 0, 4), clampi(ridx_b, 0, 4))
	var o_idx: int = matrix.place_index(cur_place_id)
	var xs_idx: PackedInt32Array = matrix._x_sorted_idx
	var xs_x: PackedFloat32Array = matrix._x_sorted_pos_x
	var use_x_win: bool = o_idx >= 0 and xs_idx.size() == n_pl and xs_x.size() == n_pl and n_pl > 32
	var win_lo: int = 0
	var win_hi: int = n_pl - 1
	if use_x_win:
		var ox: float = matrix.place_pos_x[o_idx]
		var lo: int = 0
		var hi: int = n_pl
		while lo < hi:
			var mid: int = (lo + hi) >> 1
			if xs_x[mid] < ox:
				lo = mid + 1
			else:
				hi = mid
		var span: int = 240 if min_r == 0 else 480
		win_lo = maxi(0, lo - span)
		win_hi = mini(n_pl - 1, lo + span)

	var fallback_id: String = ""
	for _probe in 20:
		var cand_idx: int = xs_idx[rng.randi_range(win_lo, win_hi)] if use_x_win else rng.randi_range(0, n_pl - 1)
		var cand_id: String = pids[cand_idx]
		if cand_id == "" or cand_id == cur_place_id or not places_tbl.has(cand_id):
			continue
		var pl_v: Variant = places_tbl.get(cand_id, null)
		if pl_v is Dictionary and bool((pl_v as Dictionary).get("hidden", false)):
			continue
		var eta_slow: int = matrix.eta_seasons(cur_place_id, cand_id, min_r, max_reloc_seasons, 1.0)
		if eta_slow <= 0:
			continue
		if eta_slow >= 3 and eta_slow <= max_reloc_seasons:
			return cand_id
		if fallback_id == "":
			fallback_id = cand_id
	return fallback_id


static func _pair_key(pid_a: String, pid_b: String) -> String:
	return (pid_a + "|" + pid_b) if pid_a < pid_b else (pid_b + "|" + pid_a)


static func _seasons_per_year(gd: GameData) -> int:
	if gd != null and gd.registry != null and gd.registry.has_file("cultivation_realms"):
		return maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	return 4


static func _infer_abs_season(db: WorldDB, spy: int) -> int:
	var world_tbl: Dictionary = db.table_view("world")
	var clock_v: Variant = world_tbl.get("w_clock", null)
	if clock_v is Dictionary and int((clock_v as Dictionary).get("season", 0)) > 0:
		return int((clock_v as Dictionary).get("season", 0))
	var ties_v: Variant = world_tbl.get("w_ties", null)
	if ties_v is Dictionary and int((ties_v as Dictionary).get("now", 0)) > 0:
		return int((ties_v as Dictionary).get("now", 0))
	return 1200 * spy


static func _shuffle_string_array(arr: Array[String], rng: RandomNumberGenerator) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
