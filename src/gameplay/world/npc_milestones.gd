class_name NpcMilestones
extends RefCounted
## Lull-Breaker 2-Beat Personal Milestones inside `S8.3` (`Intent -> Outcome`, `3–6` seasons,
## zero `w_npc_arcs` slot contention; `design/gdd/npc-agency-and-arcs.md` #51 Rule 10, Formula M).
##
## Guarantees:
## - Runs strictly on living Tier-0 and Tier-1 non-beast, non-player cultivators.
## - NEVER reads `observer_watched` or `memorials` (100% Read-Only Observer parity).
## - ZERO `session.rng` draws (`ADR-0002`): deterministic keyed RNG via `RngUtils.stable_hash`.
## - Strict economy conservation (`|gap| < 1e-5`): all forging/clan-founding costs burn via
##   `MoneyLedger.burn("npc:" + pid, cost_lt, "milestone_forge")`, zero cash minted.
## - Hard caps: `<= 1` forged art/relic per NPC, `<= 1` founded branch clan per NPC,
##   `<= 128` global dynamic forged techniques (`w_world_ledgers["dynamic_techniques_count"]`),
##   and `<= +8%` (`0.08`) personal cultivation bonus ceiling.

const _NpcMemories := preload("res://src/gameplay/world/npc_memories.gd")
const _DaoLineages := preload("res://src/gameplay/world/dao_lineages.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")

## Quiet threshold before 2-beat lull-breakers begin ramping (`12` seasons = `3` years).
const LULL_START_SEASONS: int = 12
## Quiet ceiling reaching near-certainty (`28` seasons = `7` years).
const LULL_CEILING_SEASONS: int = 28
## Maximum trigger probability ceiling (`0.95`, GDD `#51` Formula M).
const PROB_CEILING: float = 0.95
## Inclusive `Intent -> Outcome` duration range in seasons (`3..6`).
const DUR_MIN: int = 3
const DUR_MAX: int = 6

## Hard caps & power ceilings (`#51` Rule 10 & Formula M defaults; overridden by `npc_agency.json`).
const MAX_FORGED_PER_NPC: int = 1
const MAX_FOUNDED_CLANS_PER_NPC: int = 1
const MAX_DYNAMIC_TECHNIQUES_GLOBAL: int = 128
const CULT_BONUS_CAP: float = 0.08
const _NAME_PREFIX_MOD: int = 12
const _NAME_CORE_MOD: int = 12
const _NAME_SUFFIX_MOD: int = 8
const _LINEAGE_STYLE_MOD: int = 4

## Canonical 6 personal milestone kinds.
const KIND_FORGE_ART_OR_RELIC := "forge_signature_art_or_relic"
const KIND_TAKE_PROTEGE := "take_protege"
const KIND_USURP_ELDER := "usurp_elder_seat"
const KIND_FOUND_BRANCH_CLAN := "found_branch_clan"
const KIND_SECLUSION_TRIAL := "seclusion_trial"
const KIND_RUIN_PILGRIMAGE := "ruin_pilgrimage"

const ALL_KINDS: PackedStringArray = [
	KIND_FORGE_ART_OR_RELIC,
	KIND_TAKE_PROTEGE,
	KIND_USURP_ELDER,
	KIND_FOUND_BRANCH_CLAN,
	KIND_SECLUSION_TRIAL,
	KIND_RUIN_PILGRIMAGE,
]

const _ELDER_USURP_PROMOTION := {
	"ngoai_mon": "noi_mon",
	"noi_mon": "chap_su",
	"chap_su": "truong_lao",
	"chan_truyen": "truong_lao",
}

const _ELDER_RIVAL_RANKS := {
	"chap_su": true,
	"truong_lao": true,
	"khach_khanh": true,
}

const _HIGH_LEADERSHIP_RANKS := {
	"tong_chu": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
}

const _SENIOR_RANK_SET_FALLBACK := {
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

## Resolves data-driven milestone knobs from `GameData.npc_agency()` with safe defaults.
static func _milestone_cfg(gd: GameData = null) -> Dictionary:
	var ag: Dictionary = {}
	if gd != null and gd.registry != null and gd.registry.has_file("npc_agency"):
		var raw_ag: Variant = gd.npc_agency()
		if raw_ag is Dictionary:
			ag = raw_ag as Dictionary
	var start_s: int = maxi(1, int(ag.get("milestone_lull_start_seasons", LULL_START_SEASONS)))
	var ceil_s: int = maxi(start_s, int(ag.get("milestone_lull_ceiling_seasons", LULL_CEILING_SEASONS)))
	var dur_min: int = maxi(1, int(ag.get("milestone_dur_min", DUR_MIN)))
	var dur_max: int = maxi(dur_min, int(ag.get("milestone_dur_max", DUR_MAX)))
	var max_forged: int = maxi(1, int(ag.get("max_forged_per_npc", MAX_FORGED_PER_NPC)))
	var max_dyn: int = maxi(0, int(ag.get("max_dynamic_techniques_global", MAX_DYNAMIC_TECHNIQUES_GLOBAL)))
	var cult_cap: float = clampf(float(ag.get("milestone_cult_bonus_cap", CULT_BONUS_CAP)), 0.0, 0.5)
	return {
		"lull_start": start_s,
		"lull_ceiling": ceil_s,
		"dur_min": dur_min,
		"dur_max": dur_max,
		"max_forged_per_npc": max_forged,
		"max_dynamic_techniques_global": max_dyn,
		"cult_bonus_cap": cult_cap,
	}


## Formula M (`design/gdd/npc-agency-and-arcs.md` #51): returns deterministic lull-breaker trigger
## probability in `[0.0, 0.95]`, reading `milestone_lull_start_seasons` (`12`) and
## `milestone_lull_ceiling_seasons` (`28`) from `GameData.npc_agency()` when supplied.
static func milestone_trigger_prob(
	seasons_since_life_beat: int, arc_tempo_mult: float = 1.0, gd: GameData = null
) -> float:
	var cfg: Dictionary = _milestone_cfg(gd)
	var start_s: int = int(cfg["lull_start"])
	var ceil_s: int = maxi(start_s, int(cfg["lull_ceiling"]))
	if seasons_since_life_beat < start_s:
		return 0.0
	var denom: float = float(maxi(1, ceil_s - start_s + 1))
	var base_p: float = minf(
		PROB_CEILING, (float(seasons_since_life_beat - start_s + 1) / denom) * PROB_CEILING
	)
	return clampf(base_p * clampf(arc_tempo_mult, 0.5, 2.5), 0.0, PROB_CEILING)


## Advances one season of Lull-Breaker 2-Beat Personal Milestones across living Tier-0 and Tier-1
## agents inside `S8.3` (`< 1.5 ms` budget; zero `session.rng` draws; zero `observer_watched` reads).
##
## Returns `{started: int, resolved: int, yielded: int, event_ids: Array[String]}`.
static func step_season(
	db: WorldDB,
	tier_ctx: Dictionary,
	season_abs: int,
	year: int,
	s_idx: int,
	money: Variant = null,
	gd: GameData = null,
	recent_beat_pids: Dictionary = {}
) -> Dictionary:
	var out_events: Array[String] = []
	var started_n: int = 0
	var resolved_n: int = 0
	var yielded_n: int = 0
	if db == null:
		return {"started": 0, "resolved": 0, "yielded": 0, "event_ids": out_events}

	var ms_cfg: Dictionary = _milestone_cfg(gd)
	var lull_start: int = int(ms_cfg["lull_start"])
	var max_forged_npc: int = int(ms_cfg["max_forged_per_npc"])
	var tempo_mult: float = _storyteller_arc_tempo_mult(db)
	var people_tbl: Dictionary = db.table_view("people")
	if people_tbl.is_empty():
		return {"started": 0, "resolved": 0, "yielded": 0, "event_ids": out_events}

	# Read-only notable Tier-0/1 context sets (NEVER consulting observer_watched, memorials, or
	# `strong_tie_pids` so eligibility is 100% identical between Native and Forced-GDScript
	# and avoids bloating ~2,500 ordinary Tier-2 cultivators into personal milestones).
	var featured_cast_set: Dictionary = tier_ctx.get("featured_cast_set", {}) as Dictionary if tier_ctx.get("featured_cast_set") is Dictionary else {}
	var active_arc_pids: Dictionary = tier_ctx.get("active_arc_pids", {}) as Dictionary if tier_ctx.get("active_arc_pids") is Dictionary else {}
	var active_prodigy_pids: Dictionary = tier_ctx.get("active_prodigy_pids", {}) as Dictionary if tier_ctx.get("active_prodigy_pids") is Dictionary else {}
	var top50_pids: Dictionary = tier_ctx.get("top50_rating_pids", {}) as Dictionary if tier_ctx.get("top50_rating_pids") is Dictionary else {}
	var relic_holders: Dictionary = tier_ctx.get("unique_relic_holders", {}) as Dictionary if tier_ctx.get("unique_relic_holders") is Dictionary else {}
	var senior_ranks: Dictionary = tier_ctx.get("senior_rank_set", _SENIOR_RANK_SET_FALLBACK) as Dictionary if tier_ctx.get("senior_rank_set") is Dictionary else _SENIOR_RANK_SET_FALLBACK
	var has_active_arcs: bool = not active_arc_pids.is_empty()
	var has_recent_beats: bool = not recent_beat_pids.is_empty()
	var has_tier01_override: bool = tier_ctx.get("tier01_pids", null) is Array

	# Collect candidate Tier-0/1 living PIDs (iterating cached/precomputed IDs when supplied,
	# or scanning living_raw in a single fast pass).
	var to_resolve: Array[String] = []
	var to_launch: Array[String] = []

	var src_list: Array
	var tier01_override: Variant = tier_ctx.get("tier01_pids", null)
	if tier01_override is Array:
		src_list = tier01_override as Array
	else:
		src_list = db.living_raw() if db.is_living_index_ready() else people_tbl.values()

	for raw_item in src_list:
		var p: Dictionary
		var pid: String
		if raw_item is String:
			pid = raw_item as String
			var pv: Variant = people_tbl.get(pid, null)
			if not (pv is Dictionary):
				continue
			p = pv as Dictionary
		elif raw_item is Dictionary:
			p = raw_item as Dictionary
			var pid_v: Variant = p.get("id", null)
			if not (pid_v is String):
				continue
			pid = pid_v as String
		else:
			continue

		if pid == "" or p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
			continue

		var ag_v: Variant = p.get("agent", null)
		var has_ag: bool = ag_v is Dictionary
		var ag: Dictionary = ag_v as Dictionary if has_ag else {}

		# Deterministic notable Tier-0 / Tier-1 membership test (identical on Native & Forced-GDScript;
		# NEVER reads observer_watched or strong_tie_pids, and excludes transient non-cast sticky_tier
		# duelists so S8.3 native offload and Y1400 dead-stranger compaction stay lean).
		var eff_tier: int = 2
		if has_ag and has_tier01_override and int(ag.get("tier", 2)) <= 1:
			eff_tier = int(ag.get("tier", 2))
		if eff_tier > 1:
			var r_idx: int = int(p.get("realm_index", 0))
			if r_idx >= 3 or p.get("prior_player") == true or p.get("evergreen_prodigy") == true:
				eff_tier = 0
			elif has_active_arcs and active_arc_pids.has(pid):
				eff_tier = 0
			elif not active_prodigy_pids.is_empty() and active_prodigy_pids.has(pid):
				eff_tier = 0
			else:
				var ck_v: Variant = p.get("cast_key", "")
				var ck: String = ck_v as String if ck_v is String else ""
				if ck != "" and featured_cast_set.has(ck):
					eff_tier = 0
				elif ck != "":
					eff_tier = 1
				else:
					var sr_v: Variant = p.get("sect_rank", "")
					var sr: String = sr_v as String if sr_v is String else ""
					if sr != "" and _HIGH_LEADERSHIP_RANKS.has(sr):
						eff_tier = 0 if sr == "tong_chu" else 1
					elif (
						(not top50_pids.is_empty() and top50_pids.has(pid))
						or (not relic_holders.is_empty() and relic_holders.has(pid))
					):
						eff_tier = 1

		if eff_tier > 1:
			continue

		var in_arc: bool = (
			(has_active_arcs and active_arc_pids.has(pid))
			or (has_ag and str(ag.get("arc_id", "")) != "")
		)
		var has_ms: bool = has_ag and ag.get("milestone", null) is Dictionary and not (ag["milestone"] as Dictionary).is_empty()

		# Yield cleanly if an emergent arc took over (ONLY erase active milestone; do NOT reset
		# lull counter just for being in an arc — actual arc stage beats reset it via recent_beat_pids!).
		if in_arc:
			if has_ms:
				var ag_arc: Dictionary = ag.duplicate(false)
				ag_arc.erase("milestone")
				yielded_n += 1
				db.set_person_agent_raw(pid, ag_arc, false, false)
			continue

		# Active 2-beat milestone: check whether Outcome resolves this season.
		if has_ms:
			var ms: Dictionary = ag["milestone"] as Dictionary
			if season_abs >= int(ms.get("resolve_season", season_abs)):
				to_resolve.append(pid)
			continue

		# Ensure `agent` dict exists on Tier-0/1 agents for `lull_anchor_season` tracking.
		if not has_ag:
			ag = {
				"state": "IDLE_CULTIVATING",
				"tier": eff_tier,
				"sticky_tier": 2,
				"seasons_since_life_beat": 0,
				"lull_anchor_season": season_abs,
			}
			db.set_person_agent_raw(pid, ag, false, true)
			has_ag = true
			continue

		# Major life beat this season resets the lull anchor to season_abs.
		if has_recent_beats and recent_beat_pids.has(pid):
			if int(ag.get("lull_anchor_season", -999999)) != season_abs or int(ag.get("seasons_since_life_beat", 0)) != 0:
				var ag_rst: Dictionary = ag.duplicate(false)
				ag_rst["seasons_since_life_beat"] = 0
				ag_rst["lull_anchor_season"] = season_abs
				db.set_person_agent_raw(pid, ag_rst, false, false)
			continue

		# Zero-write O(1) lull evaluation on quiet seasons via `lull_anchor_season`.
		var anchor: int = int(ag.get("lull_anchor_season", -999999))
		var lull: int
		if anchor <= -999999:
			lull = int(ag.get("seasons_since_life_beat", 0)) + 1
			var ag_init: Dictionary = ag.duplicate(false)
			ag_init["lull_anchor_season"] = season_abs - lull
			db.set_person_agent_raw(pid, ag_init, false, false)
		else:
			lull = maxi(1, season_abs - anchor)
		if lull >= lull_start:
			var p_trig: float = milestone_trigger_prob(lull, tempo_mult, gd)
			if p_trig > 0.0:
				var rng := RandomNumberGenerator.new()
				rng.seed = RngUtils.stable_hash("milestone:" + pid + ":" + str(season_abs))
				if rng.randf() < p_trig:
					to_launch.append(pid)

	# Process resolutions and launches in canonical sorted PID order using a lazy per-kind
	# seasonal candidate cache (scans living/places ONLY when a milestone actually needs them).
	var chosen_launch_kinds: Dictionary = {}
	var need_protege_sects: Dictionary = {}
	var need_protege_locs: Dictionary = {}
	var need_elder_sects: Dictionary = {}
	var need_ruin: bool = false
	if not to_resolve.is_empty():
		to_resolve.sort()
		for rpid_c in to_resolve:
			var pr_v: Variant = people_tbl.get(rpid_c, null)
			if pr_v is Dictionary:
				var pr_d: Dictionary = pr_v as Dictionary
				var ag_c: Variant = pr_d.get("agent", null)
				if ag_c is Dictionary and (ag_c as Dictionary).get("milestone") is Dictionary:
					var rk_c: String = str(((ag_c as Dictionary)["milestone"] as Dictionary).get("kind", ""))
					if rk_c == KIND_TAKE_PROTEGE:
						var ps_r: String = str(pr_d.get("sect_id", "")).strip_edges()
						var pl_r: String = str(pr_d.get("location_id", "")).strip_edges()
						if ps_r != "":
							need_protege_sects[ps_r] = true
						if pl_r != "":
							need_protege_locs[pl_r] = true
					elif rk_c == KIND_USURP_ELDER:
						var es_r: String = str(pr_d.get("sect_id", "")).strip_edges()
						if es_r != "":
							need_elder_sects[es_r] = true
	if not to_launch.is_empty():
		to_launch.sort()
		for lpid_c in to_launch:
			var pl_v: Variant = people_tbl.get(lpid_c, null)
			if pl_v is Dictionary:
				var pl_d: Dictionary = pl_v as Dictionary
				var ck_l: String = _pick_milestone_kind(db, pl_d, lpid_c, season_abs, max_forged_npc, gd)
				chosen_launch_kinds[lpid_c] = ck_l
				if ck_l == KIND_TAKE_PROTEGE:
					var ps_l: String = str(pl_d.get("sect_id", "")).strip_edges()
					var pl_l: String = str(pl_d.get("location_id", "")).strip_edges()
					if ps_l != "":
						need_protege_sects[ps_l] = true
					if pl_l != "":
						need_protege_locs[pl_l] = true
				elif ck_l == KIND_USURP_ELDER:
					var es_l: String = str(pl_d.get("sect_id", "")).strip_edges()
					if es_l != "":
						need_elder_sects[es_l] = true
				elif ck_l == KIND_RUIN_PILGRIMAGE:
					need_ruin = true

	var season_cache: Dictionary = {}
	if not need_protege_sects.is_empty() or not need_protege_locs.is_empty() or not need_elder_sects.is_empty() or need_ruin:
		season_cache = _build_season_lookup_cache(db, need_protege_sects, need_protege_locs, need_elder_sects, need_ruin)

	if not to_resolve.is_empty():
		for rpid in to_resolve:
			var res: Dictionary = resolve_milestone(db, rpid, season_abs, year, s_idx, money, gd, season_cache)
			if bool(res.get("resolved", false)):
				resolved_n += 1
				var reid: String = str(res.get("event_id", ""))
				if reid != "":
					out_events.append(reid)

	if not to_launch.is_empty():
		for lpid in to_launch:
			if not chosen_launch_kinds.has(lpid):
				continue
			var chosen_kind: String = str(chosen_launch_kinds[lpid])
			var st_res: Dictionary = start_milestone(db, lpid, chosen_kind, season_abs, year, s_idx, -1, season_cache, gd)
			if bool(st_res.get("started", false)):
				started_n += 1
				var seid: String = str(st_res.get("event_id", ""))
				if seid != "":
					out_events.append(seid)

	return {
		"started": started_n,
		"resolved": resolved_n,
		"yielded": yielded_n,
		"event_ids": out_events,
	}


## Starts Beat 1 (`Intent`) of a lightweight 2-beat personal milestone on [param pid].
## Does NOT reset `seasons_since_life_beat` (reset occurs strictly on Beat 2 `Outcome`).
## Emits a lightweight `"milestone_intent"` event carrying the shared `ProseComposer` payload.
static func start_milestone(
	db: WorldDB,
	pid: String,
	kind: String,
	season_abs: int,
	year: int,
	s_idx: int,
	dur_override: int = -1,
	season_cache: Dictionary = {},
	gd: GameData = null
) -> Dictionary:
	if db == null or pid == "":
		return {"started": false, "reason": "invalid_args"}
	var people_tbl: Dictionary = db.table_view("people")
	var pv: Variant = people_tbl.get(pid, null)
	if not (pv is Dictionary):
		return {"started": false, "reason": "missing_person"}
	var p: Dictionary = pv as Dictionary
	if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
		return {"started": false, "reason": "ineligible_person"}

	var ms_cfg: Dictionary = _milestone_cfg(gd)
	var dur_min: int = int(ms_cfg["dur_min"])
	var dur_max: int = int(ms_cfg["dur_max"])
	var max_dyn_tech: int = int(ms_cfg["max_dynamic_techniques_global"])

	var eff_kind: String = kind if kind in ALL_KINDS else KIND_SECLUSION_TRIAL
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("milestone_intent:" + pid + ":" + str(season_abs) + ":" + eff_kind)

	var dur: int = (
		clampi(dur_override, 1, 12)
		if dur_override > 0
		else (dur_min + (int(rng.randi()) % maxi(1, dur_max - dur_min + 1)))
	)
	var place_id: String = str(p.get("location_id", ""))
	var sect_id: String = str(p.get("sect_id", ""))
	var realm_idx: int = int(p.get("realm_index", 0))
	var actor_name: String = str(p.get("name", pid))
	var target_id: String = ""
	var ruin_id: String = ""
	if eff_kind == KIND_RUIN_PILGRIMAGE:
		var rinfo: Dictionary = _pick_ruin_or_landmark_info(db, p, rng, season_cache)
		target_id = str(rinfo.get("place_id", ""))
		ruin_id = str(rinfo.get("ruin_id", ""))
	else:
		target_id = _pick_intent_target(db, p, pid, eff_kind, rng, season_cache)
	var target_name: String = _entity_name(db, target_id)
	var creation_kind: String = ""
	var name_parts: Dictionary = {}
	var lineage_parts: Dictionary = {}
	if eff_kind == KIND_FORGE_ART_OR_RELIC:
		var w_led_ro: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
		var dyn_cnt_ro: int = int(w_led_ro.get("dynamic_techniques_count", 0))
		creation_kind = "art" if (dyn_cnt_ro < max_dyn_tech and rng.randf() < 0.55) else "relic"
		name_parts = _build_name_parts(p, creation_kind, rng)
	elif eff_kind == KIND_FOUND_BRANCH_CLAN:
		lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_BLOOD, rng)
	elif eff_kind == KIND_TAKE_PROTEGE:
		lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_SU_MON, rng)
	var cost_lt: float = _planned_cost_lt(db, pid, realm_idx, eff_kind)

	var ag_v: Variant = p.get("agent", null)
	var ag: Dictionary = (ag_v as Dictionary).duplicate(false) if ag_v is Dictionary else {"state": "IDLE_CULTIVATING", "tier": 1, "sticky_tier": 2}
	var ms_payload := {
		"kind": eff_kind,
		"stage": 1,
		"started_season": season_abs,
		"resolve_season": season_abs + dur,
		"place_id": place_id,
		"target_id": target_id,
		"cost_lt": cost_lt,
	}
	if ruin_id != "":
		ms_payload["ruin_id"] = ruin_id
	if creation_kind != "":
		ms_payload["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		ms_payload["name_parts"] = name_parts.duplicate(true)
	if not lineage_parts.is_empty():
		ms_payload["lineage_parts"] = lineage_parts.duplicate(true)
	ag["milestone"] = ms_payload
	# Explicitly preserve `seasons_since_life_beat` on Intent (reset ONLY on Outcome!).
	db.set_person_agent_raw(pid, ag, false, not (ag_v is Dictionary))

	var trait_tag: String = _primary_trait(p)
	var mem_kind: String = _NpcMemories.latest_memory_kind(p)
	var ev_places: Array = [place_id] if place_id != "" else []
	var ev_sects: Array = [sect_id] if sect_id != "" else []
	var intent_slots := {
		"kind": eff_kind,
		"trait_tag": trait_tag,
		"realm": realm_idx,
		"actor": actor_name,
	}
	if place_id != "":
		intent_slots["place_id"] = place_id
	if sect_id != "":
		intent_slots["sect_id"] = sect_id
	if mem_kind != "":
		intent_slots["mem_kind"] = mem_kind
	if target_name != "":
		intent_slots["target"] = target_name
	if creation_kind != "":
		intent_slots["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		intent_slots["name_parts"] = name_parts.duplicate(true)
	if not lineage_parts.is_empty():
		intent_slots["lineage_parts"] = lineage_parts.duplicate(true)
	var ev_data := {
		"person_id": pid,
		"kind": eff_kind,
		"stage": 1,
		"resolve_season": season_abs + dur,
		"prose": {
			"comp_id": "milestone_intent",
			"slots": intent_slots,
		},
	}
	if creation_kind != "":
		ev_data["creation_kind"] = creation_kind
	var eid: String = db.log_event_owned(
		year,
		s_idx,
		"milestone_intent",
		"",
		[pid],
		ev_places,
		ev_sects,
		ev_data
	)
	return {
		"started": true,
		"kind": eff_kind,
		"creation_kind": creation_kind,
		"name_parts": name_parts.duplicate(true),
		"lineage_parts": lineage_parts.duplicate(true),
		"duration": dur,
		"resolve_season": season_abs + dur,
		"event_id": eid,
	}


## Resolves Beat 2 (`Outcome`) of an active personal milestone on [param pid].
## Executes kind-specific effects (honoring all caps and `MoneyLedger.burn(..., "milestone_forge")`),
## records structured memory via [NpcMemories], resets `seasons_since_life_beat = 0`, marks
## `has_ledger_or_biography_milestone = true`, clears `agent["milestone"]`, and emits a
## `"milestone_outcome"` chronicle event with the shared `ProseComposer` payload.
static func resolve_milestone(
	db: WorldDB,
	pid: String,
	season_abs: int,
	year: int,
	s_idx: int,
	money: Variant = null,
	gd: GameData = null,
	season_cache: Dictionary = {}
) -> Dictionary:
	if db == null or pid == "":
		return {"resolved": false, "reason": "invalid_args"}
	var people_tbl: Dictionary = db.table_view("people")
	var pv: Variant = people_tbl.get(pid, null)
	if not (pv is Dictionary):
		return {"resolved": false, "reason": "missing_person"}
	var p: Dictionary = pv as Dictionary
	if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
		return {"resolved": false, "reason": "ineligible_person"}

	var ag_v: Variant = p.get("agent", null)
	if not (ag_v is Dictionary):
		return {"resolved": false, "reason": "no_agent"}
	var ag: Dictionary = (ag_v as Dictionary).duplicate(false)
	var ms_v: Variant = ag.get("milestone", null)
	if not (ms_v is Dictionary) or (ms_v as Dictionary).is_empty():
		return {"resolved": false, "reason": "no_active_milestone"}
	var ms: Dictionary = ms_v as Dictionary

	var ms_cfg: Dictionary = _milestone_cfg(gd)
	var max_forged_npc: int = int(ms_cfg["max_forged_per_npc"])
	var max_dyn_tech: int = int(ms_cfg["max_dynamic_techniques_global"])
	var cult_cap: float = float(ms_cfg["cult_bonus_cap"])

	var kind: String = str(ms.get("kind", KIND_SECLUSION_TRIAL))
	var place_id: String = str(ms.get("place_id", p.get("location_id", "")))
	var target_id: String = str(ms.get("target_id", ""))
	var creation_kind: String = str(ms.get("creation_kind", "")).strip_edges().to_lower()
	var name_parts_v: Variant = ms.get("name_parts", null)
	var name_parts: Dictionary = (name_parts_v as Dictionary).duplicate(true) if name_parts_v is Dictionary else {}
	var lin_parts_v: Variant = ms.get("lineage_parts", null)
	var lineage_parts: Dictionary = (lin_parts_v as Dictionary).duplicate(true) if lin_parts_v is Dictionary else {}
	var planned_cost: float = maxf(0.0, float(ms.get("cost_lt", 0.0)))
	var sect_id: String = str(p.get("sect_id", ""))
	var realm_idx: int = int(p.get("realm_index", 0))
	var actor_name: String = str(p.get("name", pid))

	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("milestone_outcome:" + pid + ":" + str(season_abs) + ":" + kind)

	var prev_cult_bonus: float = float(p.get("milestone_cult_bonus", 0.0))
	var burned_lt: float = 0.0
	var delve_lt: float = 0.0
	var mem_kind_recorded: String = ""
	var outcome_tag: String = "seclusion_insight"
	var lineage_id: String = ""
	var target_name: String = _entity_name(db, target_id)

	match kind:
		KIND_FORGE_ART_OR_RELIC:
			var forged_cnt: int = int(p.get("milestone_forged_count", 1 if bool(p.get("milestone_forged", false)) else 0))
			if forged_cnt >= max_forged_npc:
				# Per-NPC cap already reached: fall back cleanly to seclusion insight.
				kind = KIND_SECLUSION_TRIAL
				creation_kind = ""
				name_parts = {}
				var bonus_fb: float = minf(cult_cap, float(p.get("milestone_cult_bonus", 0.0)) + 0.02)
				p["milestone_cult_bonus"] = bonus_fb
				mem_kind_recorded = "seclusion_insight"
				outcome_tag = "seclusion_insight"
			else:
				var ledgers: Dictionary = WorldLedgers.ensure(db)
				var dyn_cnt: int = int(ledgers.get("dynamic_techniques_count", 0))
				if creation_kind != "art" and creation_kind != "relic":
					creation_kind = "art" if (dyn_cnt < max_dyn_tech and rng.randf() < 0.55) else "relic"
				if creation_kind == "art" and dyn_cnt >= max_dyn_tech:
					creation_kind = "relic"
				if name_parts.is_empty():
					name_parts = _build_name_parts(p, creation_kind, rng)
				else:
					name_parts["k"] = creation_kind
				burned_lt = _burn_milestone_cost(db, pid, planned_cost, money)
				if creation_kind == "art":
					ledgers["dynamic_techniques_count"] = mini(max_dyn_tech, dyn_cnt + 1)
					db.put("world", ledgers)
					mem_kind_recorded = "forged_art"
					outcome_tag = "forged_art"
				else:
					mem_kind_recorded = "forged_relic"
					outcome_tag = "forged_relic"
				var add_bonus: float = 0.04 + float(mini(4, realm_idx)) * 0.01
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + add_bonus, 0.0, cult_cap)
				p["milestone_forged"] = true
				p["milestone_forged_count"] = forged_cnt + 1
				p["milestone_forged_parts"] = name_parts.duplicate(true)
				var own_lin: String = str(p.get("dao_lineage_id", "")).strip_edges()
				if own_lin != "":
					_DaoLineages.add_renown(db, own_lin, 15.0)

		KIND_TAKE_PROTEGE:
			var protege_id: String = target_id
			if protege_id == "" or not _is_valid_protege_candidate(db, pid, p, protege_id):
				protege_id = _find_protege_candidate(db, pid, p, rng, season_cache)
			if protege_id != "":
				target_id = protege_id
				target_name = _entity_name(db, protege_id)
				if gd != null and Ties.enabled(gd):
					Ties.set_master(gd, db, protege_id, pid, season_abs)
				else:
					var disc_rec: Dictionary = db.get_record("people", protege_id)
					if not disc_rec.is_empty():
						disc_rec["master_id"] = pid
						db.put("people", disc_rec)
				if lineage_parts.is_empty():
					lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_SU_MON, rng)
				var sm_lin_id: String = str(p.get("su_mon_lineage_id", "")).strip_edges()
				if sm_lin_id == "":
					var created_sm: Dictionary = _DaoLineages.register_lineage(
						db, pid, _DaoLineages.KIND_SU_MON, "", year, sect_id, 20.0, true, s_idx, lineage_parts
					)
					sm_lin_id = str(created_sm.get("id", ""))
					if created_sm.get("lineage_parts") is Dictionary:
						lineage_parts = (created_sm["lineage_parts"] as Dictionary).duplicate(true)
				if sm_lin_id != "":
					_DaoLineages.enroll_member(db, sm_lin_id, protege_id)
					_DaoLineages.add_renown(db, sm_lin_id, 10.0)
					lineage_id = sm_lin_id
				mem_kind_recorded = "took_protege"
				outcome_tag = "took_protege"
			else:
				# No eligible protégé available: resolve honestly as sought_protege (never took_protege!).
				lineage_parts = {}
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)
				mem_kind_recorded = "sought_protege"
				outcome_tag = "sought_protege"

		KIND_USURP_ELDER:
			var cur_rank: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
			var next_rank: String = str(_ELDER_USURP_PROMOTION.get(cur_rank, ""))
			if sect_id != "" and next_rank != "":
				var rival_id: String = target_id
				if rival_id == "" or not _is_valid_elder_rival(db, pid, sect_id, rival_id):
					rival_id = _find_elder_rival(db, pid, sect_id, rng, season_cache)
				target_id = rival_id
				target_name = _entity_name(db, rival_id)
				var my_pow: float = maxf(1.0, float(p.get("power", float(realm_idx + 1) * 100.0)))
				var riv_pow: float = my_pow
				if rival_id != "":
					var rv: Dictionary = people_tbl.get(rival_id, {}) as Dictionary
					riv_pow = maxf(1.0, float(rv.get("power", float(int(rv.get("realm_index", 1)) + 1) * 100.0)))
				var win_p: float = clampf(my_pow / (my_pow + riv_pow) + 0.10, 0.20, 0.85)
				if rng.randf() < win_p:
					var p_mut: Dictionary = db.get_record("people", pid)
					p_mut["sect_rank"] = next_rank
					db.put("people", p_mut)
					p = db.table_view("people")[pid] as Dictionary
					if rival_id != "" and next_rank == "truong_lao":
						var riv_mut: Dictionary = db.get_record("people", rival_id)
						if not riv_mut.is_empty() and str(riv_mut.get("sect_rank", "")) == "truong_lao":
							riv_mut["sect_rank"] = "chap_su"
							db.put("people", riv_mut)
					mem_kind_recorded = "usurped_elder"
					outcome_tag = "usurped_elder"
				else:
					mem_kind_recorded = "duel_defeat"
					outcome_tag = "repelled"
					_NpcMemories.maybe_evolve_trait(db, pid, "duel_defeat", season_abs, gd, year, s_idx)
			else:
				mem_kind_recorded = "prestige_gain"
				outcome_tag = "prestige_gain"
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)

		KIND_FOUND_BRANCH_CLAN:
			if bool(p.get("milestone_founded_clan", false)):
				# Per-NPC cap <= 1 already reached: fall back cleanly to seclusion insight.
				kind = KIND_SECLUSION_TRIAL
				lineage_parts = {}
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.02, 0.0, cult_cap)
				mem_kind_recorded = "seclusion_insight"
				outcome_tag = "seclusion_insight"
			else:
				burned_lt = _burn_milestone_cost(db, pid, planned_cost, money)
				if lineage_parts.is_empty():
					lineage_parts = _build_lineage_parts(p, pid, _DaoLineages.KIND_BLOOD, rng)
				var clan_res: Dictionary = _DaoLineages.register_lineage(
					db, pid, _DaoLineages.KIND_BLOOD, "", year, sect_id, 25.0, true, s_idx, lineage_parts
				)
				lineage_id = str(clan_res.get("id", ""))
				if clan_res.get("lineage_parts") is Dictionary:
					lineage_parts = (clan_res["lineage_parts"] as Dictionary).duplicate(true)
				p["milestone_founded_clan"] = true
				mem_kind_recorded = "founded_clan"
				outcome_tag = "founded_clan"

		KIND_SECLUSION_TRIAL:
			if rng.randf() < 0.72:
				p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.03, 0.0, cult_cap)
				mem_kind_recorded = "seclusion_insight"
				outcome_tag = "seclusion_insight"
				_NpcMemories.maybe_evolve_trait(db, pid, "seclusion_trial", season_abs, gd, year, s_idx)
			else:
				mem_kind_recorded = "tribulation_scar"
				outcome_tag = "scarred"
				_NpcMemories.maybe_evolve_trait(db, pid, "tribulation_scar", season_abs, gd, year, s_idx)

		KIND_RUIN_PILGRIMAGE:
			# Strictly conserved delve against real `w_world_ledgers["ruins"]` (zero cash minted!) + bounded bonus.
			p["milestone_cult_bonus"] = clampf(float(p.get("milestone_cult_bonus", 0.0)) + 0.025, 0.0, cult_cap)
			var ms_ruin_id: String = str(ms.get("ruin_id", "")).strip_edges()
			var ruin_target: String = (
				ms_ruin_id if ms_ruin_id != "" else (target_id if target_id != "" else place_id)
			)
			if ruin_target != "" and money != null:
				var delve_res: Dictionary = _DynamicAges.resolve_ruin_delve(
					db, ruin_target, pid, money, season_abs, gd
				)
				if bool(delve_res.get("ok", false)):
					delve_lt = float(delve_res.get("total_paid", 0.0))
			mem_kind_recorded = "ruin_pilgrimage"
			outcome_tag = "ruin_pilgrimage"

		_:
			mem_kind_recorded = "seclusion_insight"
			outcome_tag = "seclusion_insight"

	# Refresh person reference in case db.put ran above, sync PeopleSoA if milestone_cult_bonus changed,
	# then commit cleared milestone & reset lull counter to 0.
	p = db.table_view("people").get(pid, p) as Dictionary
	if not is_equal_approx(float(p.get("milestone_cult_bonus", 0.0)), prev_cult_bonus):
		db.mark_s2_dirty(pid)
	var ag_cur_v: Variant = p.get("agent", null)
	var ag_final: Dictionary = (ag_cur_v as Dictionary).duplicate(false) if ag_cur_v is Dictionary else ag
	ag_final.erase("milestone")
	ag_final["seasons_since_life_beat"] = 0
	ag_final["lull_anchor_season"] = season_abs
	ag_final["last_notable_season"] = season_abs
	db.set_person_agent_raw(pid, ag_final, true, true)

	var trait_tag: String = _primary_trait(p)
	var ev_places: Array = [place_id] if place_id != "" else []
	var ev_sects: Array = [sect_id] if sect_id != "" else []
	var ev_people: Array = [pid]
	if target_id != "" and target_id != pid and people_tbl.has(target_id):
		ev_people.append(target_id)

	var out_slots := {
		"kind": kind,
		"outcome": outcome_tag,
		"trait_tag": trait_tag,
		"realm": realm_idx,
		"actor": actor_name,
	}
	if place_id != "":
		out_slots["place_id"] = place_id
	if sect_id != "":
		out_slots["sect_id"] = sect_id
	if mem_kind_recorded != "":
		out_slots["mem_kind"] = mem_kind_recorded
	if target_name != "":
		out_slots["target"] = target_name
	if creation_kind != "":
		out_slots["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		out_slots["name_parts"] = name_parts.duplicate(true)
	if not lineage_parts.is_empty():
		out_slots["lineage_parts"] = lineage_parts.duplicate(true)
	var ev_data := {
		"person_id": pid,
		"kind": kind,
		"stage": 2,
		"outcome": outcome_tag,
		"prose": {
			"comp_id": "milestone_outcome",
			"slots": out_slots,
		},
	}
	if creation_kind != "":
		ev_data["creation_kind"] = creation_kind
	if not name_parts.is_empty():
		ev_data["name_parts"] = name_parts.duplicate(true)
	if not lineage_parts.is_empty():
		ev_data["lineage_parts"] = lineage_parts.duplicate(true)
	if burned_lt > 0.0:
		ev_data["cost_lt"] = burned_lt
	if delve_lt > 0.0:
		ev_data["delve_lt"] = delve_lt
	if lineage_id != "":
		ev_data["lineage_id"] = lineage_id
	var eid: String = db.log_event_owned(
		year,
		s_idx,
		"milestone_outcome",
		"",
		ev_people,
		ev_places,
		ev_sects,
		ev_data
	)

	if mem_kind_recorded != "":
		var mem_params: Dictionary = {}
		if target_name != "":
			mem_params["target"] = target_name
		if not name_parts.is_empty():
			mem_params["name_parts"] = name_parts.duplicate(true)
		if not lineage_parts.is_empty():
			mem_params["lineage_parts"] = lineage_parts.duplicate(true)
		_NpcMemories.record_memory(
			db,
			pid,
			mem_kind_recorded,
			eid,
			"mem." + mem_kind_recorded,
			mem_params,
			year,
			s_idx
		)

	return {
		"resolved": true,
		"kind": kind,
		"outcome": outcome_tag,
		"creation_kind": creation_kind,
		"name_parts": name_parts.duplicate(true),
		"lineage_parts": lineage_parts.duplicate(true),
		"burned_lt": burned_lt,
		"memory_kind": mem_kind_recorded,
		"lineage_id": lineage_id,
		"event_id": eid,
	}


# --- Internal Selection, Conservation & Target Helpers --------------------------------------------


static func _storyteller_arc_tempo_mult(db: WorldDB) -> float:
	var rules_v: Variant = db.table_view("world").get("w_storyteller_rules", null)
	if rules_v is Dictionary:
		return clampf(float((rules_v as Dictionary).get("arc_tempo_mult", 1.0)), 0.5, 2.5)
	return 1.0


static func _burn_milestone_cost(db: WorldDB, pid: String, nominal_cost: float, money: Variant) -> float:
	if db == null or pid == "" or not is_finite(nominal_cost) or nominal_cost <= 0.0:
		return 0.0
	var avail: float = maxf(0.0, db.peek_purse(pid))
	var cost: float = floorf(minf(nominal_cost, avail * 0.5))
	if cost <= 0.0:
		return 0.0
	var ledger: MoneyLedger = null
	if money is MoneyLedger:
		ledger = money as MoneyLedger
	elif db.count(WorldEconomy.TABLE) > 0 or db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		ledger = MoneyLedger.new(db)
	if ledger == null:
		return 0.0
	return ledger.burn("npc:" + pid, cost, "milestone_forge")


static func _planned_cost_lt(db: WorldDB, pid: String, realm_idx: int, kind: String) -> float:
	if kind != KIND_FORGE_ART_OR_RELIC and kind != KIND_FOUND_BRANCH_CLAN:
		return 0.0
	var nominal: float = (
		120.0 + 180.0 * float(maxi(0, realm_idx))
		if kind == KIND_FORGE_ART_OR_RELIC
		else 200.0 + 150.0 * float(maxi(0, realm_idx))
	)
	var avail: float = maxf(0.0, db.peek_purse(pid))
	return floorf(minf(nominal, avail * 0.5))


static func _pick_milestone_kind(
	db: WorldDB, p: Dictionary, pid: String, season_abs: int, max_forged_npc: int = MAX_FORGED_PER_NPC, gd: GameData = null
) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = RngUtils.stable_hash("milestone_kind:" + pid + ":" + str(season_abs))
	var realm_idx: int = int(p.get("realm_index", 0))
	var sect_id: String = str(p.get("sect_id", "")).strip_edges()
	var sect_rank: String = str(p.get("sect_rank", "")).strip_edges().to_lower()
	var forged_cnt: int = int(p.get("milestone_forged_count", 1 if bool(p.get("milestone_forged", false)) else 0))
	var can_forge: bool = forged_cnt < max_forged_npc
	var can_clan: bool = not bool(p.get("milestone_founded_clan", false)) and realm_idx >= 1
	var can_usurp: bool = sect_id != "" and realm_idx >= 1 and _ELDER_USURP_PROMOTION.has(sect_rank)
	var can_protege: bool = realm_idx >= 1

	var weighted: Array = []
	if can_forge:
		weighted.append([KIND_FORGE_ART_OR_RELIC, 2.2])
	if can_protege:
		weighted.append([KIND_TAKE_PROTEGE, 0.5])
	if can_usurp:
		weighted.append([KIND_USURP_ELDER, 1.5])
	if can_clan:
		weighted.append([KIND_FOUND_BRANCH_CLAN, 1.4])
	weighted.append([KIND_SECLUSION_TRIAL, 2.2])
	var ruin_pilg_w: float = 2.0 * _DynamicAges.active_modifier(db, "ruin_pilgrimage_mult", gd)
	weighted.append([KIND_RUIN_PILGRIMAGE, ruin_pilg_w])

	var total_w: float = 0.0
	for item in weighted:
		total_w += float(item[1])
	var roll: float = rng.randf() * total_w
	var acc: float = 0.0
	for item in weighted:
		acc += float(item[1])
		if roll < acc:
			return str(item[0])
	return KIND_SECLUSION_TRIAL


static func _build_season_lookup_cache(
	db: WorldDB,
	need_protege_sects: Dictionary = {},
	need_protege_locs: Dictionary = {},
	need_elder_sects: Dictionary = {},
	need_ruin: bool = true
) -> Dictionary:
	var need_protege: bool = not need_protege_sects.is_empty() or not need_protege_locs.is_empty()
	var need_elder: bool = not need_elder_sects.is_empty()
	var has_dirty_age: bool = need_protege and db.has_dirty_ages()
	var s2_ages: PackedFloat64Array = db.s2_age_view() if has_dirty_age else PackedFloat64Array()
	var s2_dirty: PackedByteArray = (db.get("_s2_age_dirty") as PackedByteArray) if has_dirty_age else PackedByteArray()
	var pslot: Dictionary = db.person_slots_view() if has_dirty_age else {}
	var protege_by_sect: Dictionary = {}
	var protege_by_loc: Dictionary = {}
	var elder_rivals_by_sect: Dictionary = {}
	if need_protege or need_elder:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var c: Dictionary = raw_p as Dictionary
			if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
				continue
			var c_sect_v: Variant = c.get("sect_id", "")
			var c_sect: String = c_sect_v as String if c_sect_v is String else ""
			var want_elder: bool = need_elder and c_sect != "" and need_elder_sects.has(c_sect)
			var want_p_sect: bool = need_protege and c_sect != "" and need_protege_sects.has(c_sect)
			var c_loc: String = ""
			var want_p_loc: bool = false
			if need_protege and not need_protege_locs.is_empty():
				var c_loc_v: Variant = c.get("location_id", "")
				c_loc = c_loc_v as String if c_loc_v is String else ""
				want_p_loc = c_loc != "" and need_protege_locs.has(c_loc)
			if not want_elder and not want_p_sect and not want_p_loc:
				continue
			var cid_v: Variant = c.get("id", null)
			if not (cid_v is String) or (cid_v as String) == "":
				continue
			var cid: String = cid_v as String
			if want_elder:
				var rk_v: Variant = c.get("sect_rank", "")
				var rk_s: String = (rk_v as String if rk_v is String else str(rk_v)).strip_edges().to_lower()
				if _ELDER_RIVAL_RANKS.has(rk_s):
					if not elder_rivals_by_sect.has(c_sect):
						elder_rivals_by_sect[c_sect] = []
					(elder_rivals_by_sect[c_sect] as Array).append(cid)
			if not want_p_sect and not want_p_loc:
				continue
			var m_v: Variant = c.get("master_id", "")
			if m_v is String and (m_v as String) != "":
				continue
			elif not (m_v is String) and m_v != null and str(m_v).strip_edges() != "":
				continue
			if want_p_sect:
				if not protege_by_sect.has(c_sect):
					protege_by_sect[c_sect] = []
				(protege_by_sect[c_sect] as Array).append(c)
			if want_p_loc:
				if not protege_by_loc.has(c_loc):
					protege_by_loc[c_loc] = []
				(protege_by_loc[c_loc] as Array).append(c)
	var ruin_places: Array[String] = []
	var ruin_entries: Array = []
	if need_ruin:
		var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
		var ruins_v: Variant = w_rec.get("ruins", null) if not w_rec.is_empty() else null
		if ruins_v is Array:
			for raw_r in ruins_v as Array:
				if raw_r is Dictionary and bool((raw_r as Dictionary).get("map_active", true)):
					var rd: Dictionary = raw_r as Dictionary
					var pl_id: String = str(rd.get("place_id", "")).strip_edges()
					var r_id: String = str(rd.get("id", "")).strip_edges()
					if pl_id != "":
						ruin_places.append(pl_id)
						ruin_entries.append({"ruin_id": r_id, "place_id": pl_id})
		if ruin_places.is_empty():
			for raw_pl in db.table_view("places").values():
				if raw_pl is Dictionary:
					var pl: Dictionary = raw_pl as Dictionary
					var st: String = str(pl.get("status", "")).strip_edges().to_lower()
					if st == "ruined" or st == "scarred_landmark" or bool(pl.get("ancient", false)):
						var pl_id2: String = str(pl.get("id", ""))
						if pl_id2 != "":
							ruin_places.append(pl_id2)
							ruin_entries.append({"ruin_id": "", "place_id": pl_id2})
		ruin_places.sort()
		ruin_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var pa: String = str(a["place_id"])
			var pb: String = str(b["place_id"])
			if pa != pb:
				return pa < pb
			return str(a["ruin_id"]) < str(b["ruin_id"])
		)
	return {
		"protege_by_sect": protege_by_sect,
		"protege_by_loc": protege_by_loc,
		"elder_rivals_by_sect": elder_rivals_by_sect,
		"ruin_places": ruin_places,
		"ruin_entries": ruin_entries,
		"has_dirty_age": has_dirty_age,
		"s2_ages": s2_ages,
		"s2_dirty": s2_dirty,
		"pslot": pslot,
	}


static func _pick_intent_target(
	db: WorldDB, p: Dictionary, pid: String, kind: String, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	match kind:
		KIND_TAKE_PROTEGE:
			return _find_protege_candidate(db, pid, p, rng, season_cache)
		KIND_USURP_ELDER:
			return _find_elder_rival(db, pid, str(p.get("sect_id", "")), rng, season_cache)
		KIND_RUIN_PILGRIMAGE:
			return _pick_ruin_or_landmark(db, p, rng, season_cache)
		_:
			return ""


static func _is_valid_protege_candidate(db: WorldDB, master_id: String, master: Dictionary, cand_id: String) -> bool:
	if cand_id == "" or cand_id == master_id:
		return false
	var cv: Variant = db.table_view("people").get(cand_id, null)
	if not (cv is Dictionary):
		return false
	var c: Dictionary = cv as Dictionary
	if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
		return false
	if str(c.get("master_id", "")).strip_edges() != "":
		return false
	if str(c.get("parent_id", "")) == master_id or str(master.get("parent_id", "")) == cand_id:
		return false
	return int(c.get("realm_index", 0)) <= int(master.get("realm_index", 0))


static func _find_protege_candidate(
	db: WorldDB, master_id: String, master: Dictionary, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	var sect_id: String = str(master.get("sect_id", "")).strip_edges()
	var loc_id: String = str(master.get("location_id", "")).strip_edges()
	var m_realm: int = int(master.get("realm_index", 0))
	var m_par: String = str(master.get("parent_id", ""))
	var has_dirty_age: bool = bool(season_cache.get("has_dirty_age", false)) if not season_cache.is_empty() else db.has_dirty_ages()
	var s2_ages: PackedFloat64Array = (season_cache["s2_ages"] as PackedFloat64Array) if not season_cache.is_empty() else (db.s2_age_view() if has_dirty_age else PackedFloat64Array())
	var s2_dirty: PackedByteArray = (season_cache["s2_dirty"] as PackedByteArray) if not season_cache.is_empty() else ((db.get("_s2_age_dirty") as PackedByteArray) if has_dirty_age else PackedByteArray())
	var pslot: Dictionary = (season_cache["pslot"] as Dictionary) if not season_cache.is_empty() else (db.person_slots_view() if has_dirty_age else {})
	var m_age: float = float(master.get("age", 30.0))
	if has_dirty_age:
		var m_sl_v: Variant = pslot.get(master_id, null)
		if m_sl_v != null:
			var m_sl: int = int(m_sl_v)
			if m_sl >= 0 and m_sl < s2_dirty.size() and s2_dirty[m_sl] == 1 and m_sl < s2_ages.size():
				m_age = s2_ages[m_sl]
	var sect_junior: Array[String] = []
	var sect_lower: Array[String] = []
	var sect_peer: Array[String] = []
	var loc_junior: Array[String] = []
	var loc_other: Array[String] = []
	if not season_cache.is_empty():
		if sect_id != "":
			var s_list: Array = (season_cache["protege_by_sect"] as Dictionary).get(sect_id, []) as Array
			for item in s_list:
				var c_s: Dictionary = item as Dictionary
				var cid: String = str(c_s.get("id", ""))
				if cid == master_id or int(c_s.get("realm_index", 0)) > m_realm or str(c_s.get("parent_id", "")) == master_id or m_par == cid:
					continue
				if str(c_s.get("master_id", "")).strip_edges() != "":
					continue
				var c_realm: int = int(c_s.get("realm_index", 0))
				var c_age: float = float(c_s.get("age", 30.0))
				if has_dirty_age:
					var c_sl_v: Variant = pslot.get(cid, null)
					if c_sl_v != null:
						var c_sl: int = int(c_sl_v)
						if c_sl >= 0 and c_sl < s2_dirty.size() and s2_dirty[c_sl] == 1 and c_sl < s2_ages.size():
							c_age = s2_ages[c_sl]
				var is_younger: bool = c_age < m_age
				if c_realm < m_realm and is_younger:
					sect_junior.append(cid)
				elif c_realm < m_realm:
					sect_lower.append(cid)
				else:
					sect_peer.append(cid)
		if sect_junior.is_empty() and sect_lower.is_empty() and loc_id != "":
			var l_list: Array = (season_cache["protege_by_loc"] as Dictionary).get(loc_id, []) as Array
			for item2 in l_list:
				var c_l: Dictionary = item2 as Dictionary
				var cid2: String = str(c_l.get("id", ""))
				if cid2 == master_id or int(c_l.get("realm_index", 0)) > m_realm or str(c_l.get("parent_id", "")) == master_id or m_par == cid2:
					continue
				if sect_id != "" and str(c_l.get("sect_id", "")) == sect_id:
					continue
				if str(c_l.get("master_id", "")).strip_edges() != "":
					continue
				var c_realm2: int = int(c_l.get("realm_index", 0))
				var c_age2: float = float(c_l.get("age", 30.0))
				if has_dirty_age:
					var c_sl_v2: Variant = pslot.get(cid2, null)
					if c_sl_v2 != null:
						var c_sl2: int = int(c_sl_v2)
						if c_sl2 >= 0 and c_sl2 < s2_dirty.size() and s2_dirty[c_sl2] == 1 and c_sl2 < s2_ages.size():
							c_age2 = s2_ages[c_sl2]
				if c_realm2 < m_realm and c_age2 < m_age:
					loc_junior.append(cid2)
				else:
					loc_other.append(cid2)
	else:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var c: Dictionary = raw_p as Dictionary
			if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
				continue
			var cid_v: Variant = c.get("id", null)
			if not (cid_v is String):
				continue
			var cid: String = cid_v as String
			if cid == "" or cid == master_id:
				continue
			var c_realm: int = int(c.get("realm_index", 0))
			if c_realm > m_realm:
				continue
			if str(c.get("master_id", "")).strip_edges() != "":
				continue
			if str(c.get("parent_id", "")) == master_id or m_par == cid:
				continue
			var c_age: float = float(c.get("age", 30.0))
			if has_dirty_age:
				var c_sl_v: Variant = pslot.get(cid, null)
				if c_sl_v != null:
					var c_sl: int = int(c_sl_v)
					if c_sl >= 0 and c_sl < s2_dirty.size() and s2_dirty[c_sl] == 1 and c_sl < s2_ages.size():
						c_age = s2_ages[c_sl]
			var is_younger: bool = c_age < m_age
			if sect_id != "" and str(c.get("sect_id", "")) == sect_id:
				if c_realm < m_realm and is_younger:
					sect_junior.append(cid)
				elif c_realm < m_realm:
					sect_lower.append(cid)
				else:
					sect_peer.append(cid)
			elif loc_id != "" and str(c.get("location_id", "")) == loc_id:
				if c_realm < m_realm and is_younger:
					loc_junior.append(cid)
				else:
					loc_other.append(cid)
	var pool: Array[String] = sect_junior
	if pool.is_empty():
		pool = sect_lower
	if pool.is_empty():
		pool = loc_junior
	if pool.is_empty():
		pool = sect_peer
	if pool.is_empty():
		pool = loc_other
	if pool.is_empty():
		return ""
	pool.sort()
	return pool[0] if pool.size() == 1 else pool[rng.randi_range(0, pool.size() - 1)]


static func _is_valid_elder_rival(db: WorldDB, pid: String, sect_id: String, cand_id: String) -> bool:
	if cand_id == "" or cand_id == pid or sect_id == "":
		return false
	var cv: Variant = db.table_view("people").get(cand_id, null)
	if not (cv is Dictionary):
		return false
	var c: Dictionary = cv as Dictionary
	if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
		return false
	if str(c.get("sect_id", "")) != sect_id:
		return false
	return _ELDER_RIVAL_RANKS.has(str(c.get("sect_rank", "")).strip_edges().to_lower())


static func _find_elder_rival(
	db: WorldDB, pid: String, sect_id: String, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	if sect_id == "":
		return ""
	var cands: Array[String] = []
	if not season_cache.is_empty():
		var raw_list: Array = (season_cache["elder_rivals_by_sect"] as Dictionary).get(sect_id, []) as Array
		for raw_cid in raw_list:
			var cid: String = str(raw_cid)
			if cid != "" and cid != pid:
				cands.append(cid)
	else:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var c: Dictionary = raw_p as Dictionary
			if c.get("alive") != true or c.get("is_beast") == true or c.get("is_player") == true:
				continue
			if str(c.get("sect_id", "")) != sect_id:
				continue
			var cid: String = str(c.get("id", ""))
			if cid == "" or cid == pid:
				continue
			if _ELDER_RIVAL_RANKS.has(str(c.get("sect_rank", "")).strip_edges().to_lower()):
				cands.append(cid)
	if cands.is_empty():
		return ""
	cands.sort()
	return cands[0] if cands.size() == 1 else cands[rng.randi_range(0, cands.size() - 1)]


static func _pick_ruin_or_landmark_info(
	db: WorldDB, p: Dictionary, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> Dictionary:
	if not season_cache.is_empty() and season_cache.has("ruin_entries"):
		var cached_e: Array = season_cache.get("ruin_entries", []) as Array
		if cached_e.is_empty():
			return {"ruin_id": "", "place_id": str(p.get("location_id", ""))}
		var picked_c: Dictionary = (
			cached_e[0] as Dictionary if cached_e.size() == 1 else cached_e[rng.randi_range(0, cached_e.size() - 1)] as Dictionary
		)
		return {"ruin_id": str(picked_c.get("ruin_id", "")), "place_id": str(picked_c.get("place_id", ""))}
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var ruins_v: Variant = w_rec.get("ruins", null) if not w_rec.is_empty() else null
	var cands: Array = []
	if ruins_v is Array:
		for raw_r in ruins_v as Array:
			if raw_r is Dictionary and bool((raw_r as Dictionary).get("map_active", true)):
				var rd: Dictionary = raw_r as Dictionary
				var pl_id: String = str(rd.get("place_id", "")).strip_edges()
				var r_id: String = str(rd.get("id", "")).strip_edges()
				if pl_id != "":
					cands.append({"ruin_id": r_id, "place_id": pl_id})
	if cands.is_empty():
		for raw_pl in db.table_view("places").values():
			if raw_pl is Dictionary:
				var pl: Dictionary = raw_pl as Dictionary
				var st: String = str(pl.get("status", "")).strip_edges().to_lower()
				if st == "ruined" or st == "scarred_landmark" or bool(pl.get("ancient", false)):
					var pl_id: String = str(pl.get("id", ""))
					if pl_id != "":
						cands.append({"ruin_id": "", "place_id": pl_id})
	if cands.is_empty():
		return {"ruin_id": "", "place_id": str(p.get("location_id", ""))}
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var pa: String = str(a["place_id"])
		var pb: String = str(b["place_id"])
		if pa != pb:
			return pa < pb
		return str(a["ruin_id"]) < str(b["ruin_id"])
	)
	var picked: Dictionary = cands[0] as Dictionary if cands.size() == 1 else cands[rng.randi_range(0, cands.size() - 1)] as Dictionary
	return {"ruin_id": str(picked.get("ruin_id", "")), "place_id": str(picked.get("place_id", ""))}


static func _pick_ruin_or_landmark(
	db: WorldDB, p: Dictionary, rng: RandomNumberGenerator, season_cache: Dictionary = {}
) -> String:
	return str(_pick_ruin_or_landmark_info(db, p, rng, season_cache).get("place_id", ""))


static func _extract_surname(actor_name: String) -> String:
	var clean: String = actor_name.strip_edges()
	var parts: PackedStringArray = clean.split(" ", false)
	return parts[0] if not parts.is_empty() else clean


static func _build_name_parts(p: Dictionary, creation_kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var ck: String = "art" if creation_kind == "art" else "relic"
	return {
		"p": int(rng.randi()) % _NAME_PREFIX_MOD,
		"c": int(rng.randi()) % _NAME_CORE_MOD,
		"s": int(rng.randi()) % _NAME_SUFFIX_MOD,
		"k": ck,
		"surname": _extract_surname(str(p.get("name", ""))),
	}


static func _build_lineage_parts(
	p: Dictionary, pid: String, lin_kind: String, rng: RandomNumberGenerator
) -> Dictionary:
	var clean_kind: String = _DaoLineages.KIND_BLOOD if lin_kind == _DaoLineages.KIND_BLOOD else _DaoLineages.KIND_SU_MON
	var actor_name: String = str(p.get("name", pid)).strip_edges()
	var founder_tok: String = _extract_surname(actor_name) if clean_kind == _DaoLineages.KIND_BLOOD else actor_name
	return {
		"founder": founder_tok,
		"kind": clean_kind,
		"style": int(rng.randi()) % _LINEAGE_STYLE_MOD,
	}


static func _primary_trait(p: Dictionary) -> String:
	var nt_v: Variant = p.get("npc_traits", null)
	if nt_v is Dictionary:
		var pers_v: Variant = (nt_v as Dictionary).get("personality", null)
		if pers_v is Array and not (pers_v as Array).is_empty():
			var first: Variant = (pers_v as Array)[0]
			return str((first as Dictionary).get("id", "")) if first is Dictionary else str(first)
	return ""


static func _entity_name(db: WorldDB, eid: String) -> String:
	if db == null or eid == "":
		return ""
	var pv: Variant = db.table_view("people").get(eid, null)
	if pv is Dictionary:
		return str((pv as Dictionary).get("name", eid))
	var plv: Variant = db.table_view("places").get(eid, null)
	if plv is Dictionary:
		return str((plv as Dictionary).get("name", eid))
	return eid
