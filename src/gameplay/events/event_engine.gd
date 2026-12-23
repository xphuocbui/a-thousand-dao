class_name EventEngine
extends RefCounted
## Master Event Engine runtime orchestrator (design/gdd/event-engine.md Rules 1-23,

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _EventBudget = preload("res://src/gameplay/events/event_budget.gd")
const _EventTemplateSource = preload("res://src/gameplay/events/event_template_source.gd")
const _EventValidator = preload("res://src/gameplay/events/event_validator.gd")
const _EventResolver = preload("res://src/gameplay/events/event_resolver.gd")
const _S8FastCache = preload("res://src/gameplay/world/s8_fast_cache.gd")
const _WorldSimBackendExt = preload("res://src/gameplay/world/world_sim_backend_ext.gd")
const _NpcEventFastPath = preload("res://src/gameplay/events/npc_event_fast_path.gd")

const PRIO_FOLLOWUP := 0
const PRIO_HOOK := 1
const PRIO_PULSE := 2
const _META_REALM_MILESTONES_ID := "realm_milestones"
const _NPC_NORM_OPTS_NO_ENV := {"npc_mode": true}
## Council P1-9: realm-matched pulse templates (Trúc Cơ / Kết Đan / Nguyên Anh / Hóa Thần) are weighted 3×
## over generic realm-0 templates during seasonal pulse draws.
const REALM_MATCHED_PULSE_WEIGHT_MULT := 3.0
## Council P1-9: minimum seclusion duration (12 seasons = 3 years) and default cooldown before firing a
## curated post-seclusion emergence beat.
const POST_SECLUSION_MIN_SEASONS := 12
const POST_SECLUSION_COOLDOWN_SEASONS := 12
const _FLAG_SECT_LEAVE_HOSTILE := "sect_leave_hostile"
const _VAR_POST_SECLUSION_LAST := "post_seclusion_emergence_last_season"
## Hooks whose legacy [code]events_templates.json[/code] records are dispatched by dedicated generators (on_talk by
## [method EventTemplateSource.generate_on_talk] with cast-key/once/NPC-flag gating; interaction by forced
## template ids such as provoke_duel), so [method raise_hook] draws only [code]events_hooks.json[/code] for them (FP-01).
const LEGACY_DEDICATED_HOOKS: Array[String] = ["on_talk", "interaction"]

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _templates: _EventTemplateSource
var _validator: _EventValidator
var _resolver: _EventResolver

## True while an event is actively resolving or pending so hooks enqueue rather than nest (AC-EV-43).
var busy: bool = false
## Optional RatingService used for off-screen NPC combat checks (Power Rankings rule 12).
var ratings: RatingService
## Warnings collected during the most recent engine step (empty pools, story refusals, etc.).
var last_warnings: Array = []
## Number of off-screen NPC events resolved during the most recent [method run_npc_season] call.
var last_npc_fired: int = 0
var _fy_idxs: PackedInt32Array = PackedInt32Array()
var _fy_swaps: PackedInt32Array = PackedInt32Array()
var _npc_rb_scratch: Dictionary = {}
var _npc_rb_base_lt: Dictionary = {}
var _npc_rb_base_tv: Dictionary = {}
var _npc_ctx_scratch: Dictionary = {}
var _npc_env_scratch: Dictionary = {}
var _npc_filter_params: Dictionary = {}
var _npc_w_metas: Array = []
var _npc_w_vals: Array = []
var _npc_idx_db_id: int = 0
var _npc_idx_tbl_ref: Variant = null
var _npc_idx_people_total: int = -1
var _npc_ord: Dictionary = {}
var _npc_ord_next: int = 0
var _npc_cast_pids: Array[String] = []
var _npc_other_pids: Array[String] = []
var _npc_non_cand_recs: Array = []
var _npc_had_met_att_at_build: bool = false
var _npc_removed_dead: Dictionary = {}
var _r_sample: RandomNumberGenerator = null; var _r_pick: RandomNumberGenerator = null; var _r_pulse: RandomNumberGenerator = null
var _h_seed: int = -1; var _h_seed_ok: bool = false; var _h_pulse_pref: int = 0; var _h_pick_pref: int = 0
var _cfg_gd_id: int = 0; var _cfg_gd_wr: WeakRef = null; var _cfg_frozen: bool = false
var _cfg_p_npc0: float = 0.10; var _cfg_sample_n: int = 200; var _cfg_cap_n: int = 40; var _cfg_spy: int = 4
var _cfg_kv_base: float = 0.75; var _cfg_kv_per_pt: float = 0.005

static var _cd_gd_id: int = 0
static var _cd_trait_plain: Dictionary = {}
static var _cd_plain_nt_keys: PackedStringArray = PackedStringArray()
static var _cd_trait_talent: Dictionary = {}
static var _cd_perk_val: Dictionary = {}


func _init(
	gd: GameData,
	db: WorldDB,
	builds: BuildGenerator,
	templates: _EventTemplateSource = null,
	validator: _EventValidator = null,
	resolver: _EventResolver = null
) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_templates = templates if templates != null else _EventTemplateSource.new(gd, db, builds)
	_validator = validator if validator != null else _EventValidator.new(gd, db, builds)
	_resolver = resolver if resolver != null else _EventResolver.new(gd, db, builds, ItemFactory.new(gd))


## Computes the player's season pulse probability (Formulas A, AC-EV-06): [code]clamp(p_base + p_danger * d + explore_bonus + b_cd, 0.0, 1.0)[/code].
func pulse_chance(
	c: Character, sheet: StatSheet, place: Dictionary, explore_bonus: float, edge_on: bool, co_duyen_left: int
) -> float:
	var cfg: Dictionary = _gd.event_templates().get("random_event_chance", {"base": 0.12, "per_danger": 0.06})
	var p_base: float = float(cfg.get("base", 0.12))
	var p_danger: float = float(cfg.get("per_danger", 0.06))
	var d: int = int(place.get("danger", 1))
	var b_cd: float = 0.0
	if edge_on and co_duyen_left > 0 and CultivationRules.at_bottleneck(c, _gd):
		var b_cd0: float = float(ProgressionEdges.config(_gd).player.co_duyen_bottleneck_event_bonus)
		var cd_pct: float = sheet.total("co_duyen_pct") if sheet != null else 0.0
		b_cd = b_cd0 * maxf(0.0, 1.0 + cd_pct / 100.0)
	return clampf(p_base + p_danger * float(d) + explore_bonus + b_cd, 0.0, 1.0)


## Rolls the season pulse for [param c] in [param mode] (e.g. "cultivate", "explore", "closed_door").
func roll_pulse(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	mode: String,
	explore_bonus: float,
	extras: Dictionary = {}
) -> Dictionary:
	last_warnings = []
	if mode == "closed_door" or mode == "be_quan":
		return {"ok": false, "rolled": false, "hit": false, "skipped": "closed_door", "event": {}, "warnings": []}
	var year: int = int(extras.get("year", 0))
	var season: int = int(extras.get("season", 0))
	var now_season: int = _abs_season(year, season, extras)
	var cap: int = int(_gd.budgets().get("pacing", {}).get("player_events_per_season_max", 2))
	if _EventStore.season_events_count(_db, now_season) >= cap:
		return {"ok": false, "rolled": false, "hit": false, "skipped": "season_cap", "event": {}, "warnings": []}
	var place: Dictionary = _db.peek_record("places", c.location_id)
	var edge_on: bool = bool(extras.get("edge", false))
	var co_duyen_left: int = int(extras.get("co_duyen_left", 0))
	var chance: float = pulse_chance(c, sheet, place, explore_bonus, edge_on, co_duyen_left)
	if rng.randf() >= chance:
		return {"ok": false, "rolled": true, "hit": false, "event": {}, "warnings": []}
	if busy or bool(extras.get("has_pending", false)):
		_enqueue_item(
			{
				"priority": PRIO_PULSE,
				"kind": "pulse",
				"event_id": "",
				"scheduled_at": now_season,
				"year": year,
				"season": season,
				"extras": _safe_extras(extras)
			}
		)
		return {"ok": true, "rolled": true, "hit": true, "queued": true, "event": {}, "warnings": []}
	return _draw_pulse_now(c, sheet, rng, year, season, now_season, extras)


## Raises game-moment hook [param hook_id] for [param root].
func raise_hook(
	hook_id: String, root: Character, sheet: StatSheet, rng: RandomNumberGenerator, payload: Dictionary = {}
) -> Dictionary:
	last_warnings = []
	var queue_only: bool = bool(payload.get("queue_only", false))
	var is_blocked: bool = busy or bool(payload.get("has_pending", false))
	var year: int = int(payload.get("year", 0))
	var season: int = int(payload.get("season", 0))
	var now_season: int = _abs_season(year, season, payload)
	# Non-nesting / pending-slot guard BEFORE starting any story or consuming a one-shot hook/stage (P1-5, AC-EV-43)
	if is_blocked:
		var clean_payload: Dictionary = _safe_extras(payload)
		clean_payload.erase("queue_only")
		clean_payload.erase("has_pending")
		_enqueue_item(
			{
				"priority": PRIO_HOOK,
				"kind": "hook",
				"hook_id": hook_id,
				"event_id": str(payload.get("template_id", hook_id)),
				"scheduled_at": now_season,
				"year": year,
				"season": season,
				"payload": clean_payload,
			}
		)
		return {"ok": true, "queued": true, "event": {}, "warnings": last_warnings}
	return _dispatch_hook_now(hook_id, root, sheet, rng, year, season, now_season, payload, queue_only)


func _dispatch_hook_now(
	hook_id: String,
	root: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	now_season: int,
	payload: Dictionary,
	queue_only: bool = false
) -> Dictionary:
	if hook_id == "on_leave_sect" and root != null and _db != null:
		_sync_leave_sect_hostility_flag(root, payload, now_season)
	var ctx: Dictionary = _build_ctx(root, sheet, year, season, payload)
	var bound_other_id: String = str(payload.get("other_id", payload.get("npc_id", "")))
	var bound_other: Dictionary = _db.peek_record("people", bound_other_id) if bound_other_id != "" else {}
	var env: Dictionary = _templates.env_from_ctx(ctx, bound_other)
	var forced_tid: String = str(payload.get("template_id", ""))
	var cap: int = int(_gd.budgets().get("pacing", {}).get("player_events_per_season_max", 2))
	if forced_tid == "":
		# 1. Hook-keyed follow-ups (Rule 11, AC-EV-17)
		var triggered_fu: Dictionary = _check_hook_followups(hook_id, root, ctx, env, now_season, year, season)
		if not triggered_fu.is_empty():
			if queue_only or busy or bool(payload.get("has_pending", false)):
				return {"ok": true, "queued": true, "followup": true, "event": {}, "warnings": last_warnings}
			var drained: Dictionary = drain_queue(root, sheet, rng, year, season, payload)
			if not drained.is_empty():
				return {"ok": true, "fired": true, "followup": true, "event": drained, "warnings": last_warnings}
		# 2. Check hook-started stories (Rule 12; Tier 3B-E deterministic anti-starvation scheduler)
		if not queue_only and _EventStore.season_events_count(_db, now_season) >= cap:
			return {"ok": false, "skipped": "season_cap", "event": {}, "warnings": last_warnings}
		for st_def_v in _ordered_hook_story_candidates(hook_id, root, rng, now_season, payload, env):
			var st_def: Dictionary = st_def_v as Dictionary
			var sres: Dictionary = start_story(str(st_def.id), root.id, {}, year, season, false, -1, root, sheet)
			if bool(sres.get("ok", false)):
				var srec: Dictionary = sres.story
				var stage0: Dictionary = _stage_def(st_def, str(srec.stage))
				if not stage0.is_empty():
					var st_extras: Dictionary = _safe_extras(payload)
					st_extras.erase("queue_only")
					st_extras.erase("has_pending")
					if not queue_only and not busy and not bool(payload.get("has_pending", false)):
						var ev_st: Dictionary = _materialize_story_stage(
							srec, str(stage0.get("event_id", "")), root, sheet, rng, year, season, now_season, st_extras
						)
						if not ev_st.is_empty():
							srec["stage_fired"] = str(srec.get("stage", ""))
							_EventStore.put_story(_db, srec)
							return {
								"ok": true,
								"fired": true,
								"story_started": str(st_def.id),
								"event": ev_st,
								"warnings": last_warnings
							}
					_enqueue_item(
						{
							"priority": PRIO_FOLLOWUP,
							"kind": "story",
							"event_id": str(stage0.get("event_id", "")),
							"story_instance_id": str(srec.id),
							"scheduled_at": now_season,
							"year": year,
							"season": season,
							"extras": st_extras,
						}
					)
					return {
						"ok": true, "queued": true, "story_started": str(st_def.id), "event": {}, "warnings": last_warnings
					}
			else:
				var s_reason: String = str(sres.get("reason", ""))
				if s_reason == "all_priority" or (s_reason == "story_cap_full" and not bool(st_def.get("priority", false))):
					break
	# 3. Queue-only guard (Rule 10, AC-EV-43)
	if queue_only or busy or bool(payload.get("has_pending", false)):
		var clean_payload2: Dictionary = _safe_extras(payload)
		clean_payload2.erase("queue_only")
		clean_payload2.erase("has_pending")
		_enqueue_item(
			{
				"priority": PRIO_HOOK,
				"kind": "hook",
				"hook_id": hook_id,
				"event_id": str(payload.get("template_id", hook_id)),
				"scheduled_at": now_season,
				"year": year,
				"season": season,
				"payload": clean_payload2,
			}
		)
		return {"ok": true, "queued": true, "event": {}, "warnings": last_warnings}
	# 4. Fire at most one eligible event for this hook (Rule 6, AC-EV-09)
	return _fire_hook_now(hook_id, root, sheet, rng, year, season, now_season, payload)


## Council P1-9: Fires 1 curated world/story emergence beat when [param player] exits a long seclusion
## ([param seasons_secluded] >= 12 seasons / 3 years), respecting cooldowns and pending-event guards so it
## never spams. Priority: eligible non-travel story ([code]on_year_start[/code]/[code]on_breakthrough[/code])
## -> [code]on_year_start[/code] hook -> realm-matched seasonal pulse.
func trigger_post_seclusion_emergence(
	player: Character,
	seasons_secluded: int,
	opts: Dictionary = {}
) -> Dictionary:
	last_warnings = []
	if player == null or _db == null or _gd == null:
		return {"ok": false, "fired": false, "skipped": "missing_context", "event": {}, "warnings": []}
	var min_seasons: int = maxi(1, int(opts.get("min_seasons", POST_SECLUSION_MIN_SEASONS)))
	if seasons_secluded < min_seasons:
		return {
			"ok": false,
			"fired": false,
			"skipped": "too_short",
			"seasons_secluded": seasons_secluded,
			"event": {},
			"warnings": [],
		}
	if busy or bool(opts.get("has_pending", false)):
		return {"ok": false, "fired": false, "skipped": "busy", "event": {}, "warnings": []}
	var year: int = int(opts.get("year", 0))
	var season: int = int(opts.get("season", 0))
	var now_season: int = _abs_season(year, season, opts)
	var cd_seasons: int = maxi(0, int(opts.get("cooldown_seasons", POST_SECLUSION_COOLDOWN_SEASONS)))
	var last_emerge: int = _EventStore.get_var(_db, player.id, _VAR_POST_SECLUSION_LAST, -999999)
	if cd_seasons > 0 and last_emerge > -999999 and (now_season - last_emerge) < cd_seasons:
		return {
			"ok": false,
			"fired": false,
			"skipped": "cooldown",
			"seasons_secluded": seasons_secluded,
			"event": {},
			"warnings": [],
		}
	var cap: int = int(_gd.budgets().get("pacing", {}).get("player_events_per_season_max", 2))
	if _EventStore.season_events_count(_db, now_season) >= cap:
		return {"ok": false, "fired": false, "skipped": "season_cap", "event": {}, "warnings": []}
	var sheet: StatSheet = opts.get("sheet", null) as StatSheet
	if sheet == null:
		sheet = StatSheet.build(player, _gd, _db, null)
	var rng: RandomNumberGenerator = opts.get("rng", null) as RandomNumberGenerator
	if rng == null:
		rng = RngUtils.keyed_rng("post_seclusion:%s:%d:%d" % [player.id, now_season, seasons_secluded])
	var payload: Dictionary = _safe_extras(opts)
	payload.erase("queue_only")
	payload.erase("has_pending")
	payload["year"] = year
	payload["season"] = season
	payload["now_season"] = now_season
	payload["seasons_secluded"] = seasons_secluded
	payload["post_seclusion_emergence"] = true
	payload["chance_override"] = 1.0
	var ctx: Dictionary = _build_ctx(player, sheet, year, season, payload)
	var env: Dictionary = _templates.env_from_ctx(ctx)
	# 1. Try 1 eligible story reachable via non-travel triggers (on_breakthrough/on_realm_enter/on_rank_change/on_year_start).
	var story_hooks: Array[String] = ["on_breakthrough", "on_realm_enter", "on_year_start", "on_rank_change"]
	if not bool(opts.get("broke_through", false)):
		story_hooks = ["on_year_start", "on_rank_change", "on_breakthrough", "on_realm_enter"]
	for shk in story_hooks:
		for st_def_v in _ordered_hook_story_candidates(shk, player, rng, now_season, payload, env):
			var st_def: Dictionary = st_def_v as Dictionary
			var sres: Dictionary = start_story(str(st_def.id), player.id, {}, year, season, false, -1, player, sheet)
			if bool(sres.get("ok", false)):
				var srec: Dictionary = sres.story
				var stage0: Dictionary = _stage_def(st_def, str(srec.stage))
				if not stage0.is_empty():
					var ev_st: Dictionary = _materialize_story_stage(
						srec, str(stage0.get("event_id", "")), player, sheet, rng, year, season, now_season, payload
					)
					if not ev_st.is_empty():
						srec["stage_fired"] = str(srec.get("stage", ""))
						_EventStore.put_story(_db, srec)
						ev_st["post_seclusion_emergence"] = true
						ev_st["seasons_secluded"] = seasons_secluded
						_EventStore.set_var(_db, player.id, _VAR_POST_SECLUSION_LAST, now_season, -999999, 999999999)
						return {
							"ok": true,
							"fired": true,
							"kind": "story",
							"story_started": str(st_def.id),
							"seasons_secluded": seasons_secluded,
							"event": ev_st,
							"warnings": last_warnings,
						}
	# 2. Try 1 curated on_year_start hook event.
	var hres: Dictionary = _fire_hook_now("on_year_start", player, sheet, rng, year, season, now_season, payload)
	var hev: Dictionary = Dictionary(hres.get("event", {}))
	if bool(hres.get("ok", false)) and not hev.is_empty():
		hev["post_seclusion_emergence"] = true
		hev["seasons_secluded"] = seasons_secluded
		_EventStore.set_var(_db, player.id, _VAR_POST_SECLUSION_LAST, now_season, -999999, 999999999)
		return {
			"ok": true,
			"fired": true,
			"kind": "hook",
			"seasons_secluded": seasons_secluded,
			"event": hev,
			"warnings": Array(hres.get("warnings", [])),
		}
	# 3. Fall back to 1 realm-matched seasonal world pulse beat.
	var pres: Dictionary = _draw_pulse_now(player, sheet, rng, year, season, now_season, payload)
	var pev: Dictionary = Dictionary(pres.get("event", {}))
	if bool(pres.get("ok", false)) and not pev.is_empty():
		pev["post_seclusion_emergence"] = true
		pev["seasons_secluded"] = seasons_secluded
		_EventStore.set_var(_db, player.id, _VAR_POST_SECLUSION_LAST, now_season, -999999, 999999999)
		return {
			"ok": true,
			"fired": true,
			"kind": "pulse",
			"seasons_secluded": seasons_secluded,
			"event": pev,
			"warnings": Array(pres.get("warnings", [])),
		}
	return {
		"ok": false,
		"fired": false,
		"skipped": "empty_pool",
		"seasons_secluded": seasons_secluded,
		"event": {},
		"warnings": last_warnings,
	}


## Council P1-9: Returns the seasonal pulse weight multiplier for [param tpl] given [param player_realm].
## Realm-matched templates (requiring realm >= 1, up to [param player_realm]) are weighted 3× over generic
## realm-0 templates for Trúc Cơ / Kết Đan / Nguyên Anh / Hóa Thần cultivators.
func pulse_realm_weight_multiplier(tpl: Dictionary, player_realm: int) -> float:
	if player_realm <= 0 or tpl.is_empty():
		return 1.0
	var tpl_rmin: int = _template_realm_min(tpl)
	if tpl_rmin >= 1 and tpl_rmin <= player_realm:
		var mult: float = REALM_MATCHED_PULSE_WEIGHT_MULT
		if _gd != null:
			var ecfg: Variant = _gd.session().get("events", null)
			if ecfg is Dictionary and (ecfg as Dictionary).has("realm_matched_pulse_weight_mult"):
				mult = float((ecfg as Dictionary).get("realm_matched_pulse_weight_mult", REALM_MATCHED_PULSE_WEIGHT_MULT))
		return mult
	return 1.0


func _template_realm_min(tpl: Dictionary) -> int:
	var rmin: int = int(tpl.get("requires_realm_min", 0))
	var cond_v: Variant = tpl.get("conditions", null)
	if cond_v is Dictionary and not (cond_v as Dictionary).is_empty():
		var cond_rmin: int = _scan_cond_realm_min(cond_v as Dictionary, false)
		if cond_rmin > rmin:
			rmin = cond_rmin
	return rmin


func _scan_cond_realm_min(cond: Dictionary, in_any: bool) -> int:
	var ctype: String = str(cond.get("type", ""))
	match ctype:
		"all":
			var best: int = 0
			for sub in Array(cond.get("items", [])):
				if sub is Dictionary:
					var v: int = _scan_cond_realm_min(sub as Dictionary, in_any)
					if v > best:
						best = v
			return best
		"any":
			var items: Array = Array(cond.get("items", []))
			if items.is_empty():
				return 0
			var lo: int = 999
			for sub in items:
				if sub is Dictionary:
					var v: int = _scan_cond_realm_min(sub as Dictionary, true)
					if v < lo:
						lo = v
			return 0 if lo == 999 else lo
		"not":
			return 0
		"realm_min":
			var sc: String = str(cond.get("scope", "root"))
			if sc == "root" or sc == "player":
				return _EventConditions._realm_idx(_gd, cond.get("value", 0))
	return 0


func _is_hostile_sect_leave(root: Character, payload: Dictionary) -> bool:
	if bool(payload.get("desert", payload.get("deserted", false))):
		return true
	if payload.has("sect_standing"):
		return float(payload.get("sect_standing", 0.0)) < 0.0
	var sid: String = str(payload.get("sect_id", ""))
	if sid != "" and _db != null and root != null and root.id != "":
		return SectMembers.new(_gd, _db).standing(sid, root.id) < 0.0
	return false


func _sync_leave_sect_hostility_flag(root: Character, payload: Dictionary, now_season: int) -> void:
	if _db == null or root == null or root.id == "":
		return
	if _is_hostile_sect_leave(root, payload):
		_EventStore.set_flag(_db, root.id, _FLAG_SECT_LEAVE_HOSTILE, now_season + 1, true)
	else:
		_EventStore.clear_flag(_db, root.id, _FLAG_SECT_LEAVE_HOSTILE)


## Records a realm-transition milestone ([code]on_tribulation_end[/code], [code]on_breakthrough[/code],
## or [code]on_realm_enter[/code]) in persistent WorldDB [code]event_meta[/code] so it survives
## pending-event collisions, seasonal queue resets, pacing caps, and save/load round-trips (P1-5).
func queue_realm_milestone(
	hook_id: String, realm_index: int, year: int, season: int, result: Dictionary = {}
) -> void:
	if _db == null or hook_id == "":
		return
	var items: Array = _get_realm_milestones_raw()
	for raw_e in items:
		if raw_e is Dictionary:
			var ed: Dictionary = raw_e as Dictionary
			if (
				str(ed.get("hook", "")) == hook_id
				and int(ed.get("realm_index", -1)) == realm_index
				and int(ed.get("year", -1)) == year
				and int(ed.get("season", -1)) == season
			):
				return
	items.append(
		{
			"hook": hook_id,
			"realm_index": realm_index,
			"year": year,
			"season": season,
			"result": result.duplicate(true),
		}
	)
	_set_realm_milestones_raw(items)


## Returns a copy of all unconsumed persisted realm-transition milestones.
func pending_realm_milestones() -> Array:
	return _get_realm_milestones_raw().duplicate(true)


func _get_realm_milestones_raw() -> Array:
	if _db == null:
		return []
	var rec: Dictionary = _db.peek_record(_EventStore.TABLE_META, _META_REALM_MILESTONES_ID)
	if rec.is_empty():
		return []
	var raw_items: Variant = rec.get("items", [])
	return (raw_items as Array).duplicate(true) if raw_items is Array else []


func _set_realm_milestones_raw(items: Array) -> void:
	if _db == null:
		return
	_db.put(_EventStore.TABLE_META, {"id": _META_REALM_MILESTONES_ID, "items": items.duplicate(true)})


## Drains the next persisted realm-transition milestone when the pending-event slot is free and
## seasonal pacing allows. Marks a milestone consumed ONLY when an event is actually delivered or
## genuinely has no eligible follow-ups, stories, or hook templates (never when blocked by pending
## state or seasonal cap) (P1-5).
func drain_next_realm_milestone(
	player: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	cur_year: int,
	cur_season: int,
	extras: Dictionary = {}
) -> Dictionary:
	if busy or bool(extras.get("has_pending", false)) or _db == null or player == null:
		return {}
	var items: Array = _get_realm_milestones_raw()
	if items.is_empty():
		return {}
	var now_season: int = _abs_season(cur_year, cur_season, extras)
	var cap: int = int(_gd.budgets().get("pacing", {}).get("player_events_per_season_max", 2))
	if _EventStore.season_events_count(_db, now_season) >= cap:
		return {}
	var idx: int = 0
	while idx < items.size():
		if not (items[idx] is Dictionary):
			items.remove_at(idx)
			_set_realm_milestones_raw(items)
			continue
		var entry: Dictionary = items[idx] as Dictionary
		var hk: String = str(entry.get("hook", ""))
		if hk == "":
			items.remove_at(idx)
			_set_realm_milestones_raw(items)
			continue
		var m_payload: Dictionary = _safe_extras(extras)
		m_payload.erase("queue_only")
		m_payload.erase("has_pending")
		var res_dict: Variant = entry.get("result", {})
		if res_dict is Dictionary:
			for rk in (res_dict as Dictionary).keys():
				m_payload[rk] = (res_dict as Dictionary)[rk]
		m_payload["year"] = cur_year
		m_payload["season"] = cur_season
		m_payload["realm_index"] = int(entry.get("realm_index", player.realm_index))
		m_payload["milestone_year"] = int(entry.get("year", cur_year))
		m_payload["milestone_season"] = int(entry.get("season", cur_season))
		var hres: Dictionary = _dispatch_hook_now(hk, player, sheet, rng, cur_year, cur_season, now_season, m_payload, false)
		var ev: Dictionary = Dictionary(hres.get("event", {}))
		if bool(hres.get("ok", false)) and not ev.is_empty():
			items.remove_at(idx)
			_set_realm_milestones_raw(items)
			hres["hook"] = hk
			return hres
		if str(hres.get("skipped", "")) == "season_cap":
			return {}
		if bool(hres.get("queued", false)):
			idx += 1
			continue
		# Genuinely no eligible follow-ups, stories, or hook templates for this milestone -> consume & advance.
		items.remove_at(idx)
		_set_realm_milestones_raw(items)
	return {}


## True when [param ev] does not propose a Dao Companion oath, OR [param player] and its bound
## [code]npc_id[/code] still satisfy [method EventTemplateSource.is_dao_lu_eligible_for_template] (P0-1).
func is_event_dao_lu_eligible(ev: Dictionary, player: Character) -> bool:
	if ev.is_empty():
		return true
	var tid: String = str(ev.get("template_id", ""))
	var tpl: Dictionary = _templates.get_template(tid) if (tid != "" and _templates != null) else {}
	var ref_t: Dictionary = tpl if not tpl.is_empty() else ev
	if not _EventTemplateSource.template_offers_dao_lu(ref_t) and not _EventTemplateSource.template_offers_dao_lu(ev):
		return true
	if player == null or _db == null or _templates == null:
		return false
	var npc_id: String = str(ev.get("npc_id", ""))
	if npc_id == "":
		return false
	var npc_rec: Dictionary = _db.peek_record("people", npc_id)
	return _templates.is_dao_lu_eligible_for_template(ref_t, player, npc_rec)


## Runs the start-of-season Event Engine heartbeat for [param player]: expires timed flags, checks due/waiting follow-ups, evaluates active non-quest stories
func on_season_start(
	player: Character, sheet: StatSheet, _rng: RandomNumberGenerator, year: int, season: int, extras: Dictionary = {}
) -> Array:
	last_warnings = []
	var now_season: int = _abs_season(year, season, extras)
	_EventStore.expire_flags(_db, now_season)
	var lines: Array = []
	var ctx: Dictionary = _build_ctx(player, sheet, year, season, extras)
	# 1. Process due / waiting non-hook follow-ups (Rule 11, AC-EV-16)
	for fu in _EventStore.followups_for(_db, player.id):
		if str(fu.get("hook", "")) != "":
			continue
		var due_s: int = int(fu.get("due_season", 0))
		if now_season < due_s:
			continue
		var wait_s: int = int(fu.get("wait_seasons", _gd.budgets().get("pacing", {}).get("default_wait_seasons", 4)))
		if (now_season - due_s) >= wait_s:
			_EventStore.remove_followup(_db, str(fu.id))
			lines.append("Follow-up '%s' expired after waiting %d seasons." % [str(fu.get("event_id", "")), wait_s])
			continue
		var t: Dictionary = _templates.get_template(str(fu.get("event_id", "")))
		if t.is_empty():
			_EventStore.remove_followup(_db, str(fu.id))
			continue
		if _is_followup_other_dead(fu, t):
			_EventStore.remove_followup(_db, str(fu.id))
			lines.append("Follow-up '%s' cancelled because the bound character died." % str(fu.get("event_id", "")))
			continue
		var other_id: String = _followup_other_id(fu)
		var other_rec: Dictionary = _db.peek_record("people", other_id) if other_id != "" else {}
		var env: Dictionary = _templates.env_from_ctx(ctx, other_rec)
		var cond: Dictionary = Dictionary(t.get("conditions", {}))
		if not cond.is_empty() and not _EventConditions.evaluate(cond, env, _gd, _db):
			continue  # stays in Waiting state until wait_seasons runs out
		_enqueue_item(
			{
				"priority": PRIO_FOLLOWUP,
				"kind": "followup",
				"followup_id": str(fu.id),
				"event_id": str(fu.get("event_id", "")),
				"scheduled_at": int(fu.get("scheduled_at", due_s)),
				"year": year,
				"season": season,
				"extras": _safe_extras(extras),
			}
		)
	# 2. Heartbeat active non-quest stories (Rule 12, AC-EV-18)
	for srec in _EventStore.active_stories(_db, player.id, false):
		var st_def: Dictionary = _templates.get_story(str(srec.get("story_id", "")))
		if st_def.is_empty():
			continue
		# Check fail_flags
		var failed_flag: bool = false
		for ff in Array(st_def.get("fail_flags", [])):
			if (
				_EventStore.has_flag(_db, player.id, str(ff), now_season)
				or _EventStore.has_flag(_db, str(srec.id), str(ff), now_season)
				or _EventStore.has_flag(_db, "world", str(ff), now_season)
			):
				failed_flag = true
				break
		if failed_flag:
			end_story(str(srec.id), "failed", year, season, true)
			lines.append("Story '%s' failed." % str(srec.get("name", "")))
			continue
		# Check required living scopes
		var scope_dead: bool = false
		var s_scopes: Dictionary = Dictionary(srec.get("scopes", {}))
		for req_sc in Array(st_def.get("required_living_scopes", [])):
			var sc_pid: String = str(s_scopes.get(str(req_sc), ""))
			if sc_pid != "":
				var p_rec: Dictionary = _db.peek_record("people", sc_pid)
				if p_rec.is_empty() or not bool(p_rec.get("alive", false)):
					var death_stage: String = str(Dictionary(st_def.get("on_scope_death", {})).get(str(req_sc), ""))
					if death_stage != "":
						advance_story(str(srec.id), death_stage, year, season)
					else:
						end_story(str(srec.id), "failed", year, season, true)
						lines.append("Story '%s' failed after scope death." % str(srec.get("name", "")))
						scope_dead = true
					break
		if scope_dead:
			continue
		# Check timeout
		var timeout_s: int = int(srec.get("timeout_seasons", st_def.get("timeout_seasons", 24)))
		if timeout_s > 0 and (now_season - int(srec.get("started_season", now_season))) >= timeout_s:
			end_story(str(srec.id), "timed_out", year, season, true)
			lines.append("Story '%s' timed out." % str(srec.get("name", "")))
			continue
		# Check current stage event conditions
		var cur_stage_id: String = str(srec.get("stage", ""))
		if cur_stage_id == "" or str(srec.get("stage_fired", "")) == cur_stage_id:
			continue
		var stg: Dictionary = _stage_def(st_def, cur_stage_id)
		if stg.is_empty():
			continue
		var other_id_s: String = str(s_scopes.get("other", ""))
		var other_rec_s: Dictionary = _db.peek_record("people", other_id_s) if other_id_s != "" else {}
		var env_s: Dictionary = _templates.env_from_ctx(ctx, other_rec_s, srec)
		var stg_cond: Dictionary = Dictionary(stg.get("conditions", {}))
		if not stg_cond.is_empty() and not _EventConditions.evaluate(stg_cond, env_s, _gd, _db):
			continue
		_enqueue_item(
			{
				"priority": PRIO_FOLLOWUP,
				"kind": "story",
				"story_instance_id": str(srec.id),
				"event_id": str(stg.get("event_id", "")),
				"scheduled_at": int(srec.get("started_season", now_season)),
				"year": year,
				"season": season,
				"extras": _safe_extras(extras),
			}
		)
	return lines


## Pops and returns the highest-priority pending event from the season queue if under
func drain_queue(
	player: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	year: int = -1,
	season: int = -1,
	extras: Dictionary = {}
) -> Dictionary:
	if busy or bool(extras.get("has_pending", false)):
		return {}
	var items: Array = _EventStore.get_queue(_db)
	var milestones: Array = _get_realm_milestones_raw()
	var has_milestones: bool = not milestones.is_empty()
	if items.is_empty() and not has_milestones:
		return {}
	items.sort_custom(_queue_less)
	var fb_year: int = (
		int(items[0].get("year", 0))
		if not items.is_empty()
		else int(Dictionary(milestones[0]).get("year", extras.get("year", 0)))
	)
	var fb_season: int = (
		int(items[0].get("season", 0))
		if not items.is_empty()
		else int(Dictionary(milestones[0]).get("season", extras.get("season", 0)))
	)
	var eff_year: int = year if year >= 0 else fb_year
	var eff_season: int = season if season >= 0 else fb_season
	var now_season: int = _abs_season(eff_year, eff_season, extras)
	var cap: int = int(_gd.budgets().get("pacing", {}).get("player_events_per_season_max", 2))
	if _EventStore.season_events_count(_db, now_season) >= cap:
		# Cap full: drop hook & pulse items; leave follow-ups and realm milestones to wait next season (Rule 10, AC-EV-12, P1-5).
		_EventStore.set_queue(_db, [])
		return {}
	# Phase 1: PRIO_FOLLOWUP items (due follow-ups & queued story stages)
	while not items.is_empty() and int(Dictionary(items[0]).get("priority", PRIO_PULSE)) <= PRIO_FOLLOWUP:
		var entry: Dictionary = items.pop_front()
		_EventStore.set_queue(_db, items)
		var ey: int = int(entry.get("year", eff_year))
		var es: int = int(entry.get("season", eff_season))
		var ens: int = _abs_season(ey, es, extras)
		var merged_ex: Dictionary = Dictionary(entry.get("extras", entry.get("payload", {}))).merged(extras, true)
		var kind: String = str(entry.get("kind", ""))
		match kind:
			"followup":
				var fid: String = str(entry.get("followup_id", ""))
				var fu: Dictionary = _EventStore.get_followup(_db, fid)
				if fu.is_empty():
					continue
				var ev: Dictionary = _materialize_followup(fu, player, sheet, rng, ey, es, ens, merged_ex)
				if not ev.is_empty():
					_EventStore.remove_followup(_db, fid)
					return ev
				# Drop deferred Dao Companion oath follow-ups that became ineligible while waiting (P0-1)
				# or follow-ups whose bound `other` NPC is no longer alive.
				var fu_t: Dictionary = _templates.get_template(str(fu.get("event_id", "")))
				if _EventTemplateSource.template_offers_dao_lu(fu_t) or _is_followup_other_dead(fu, fu_t):
					_EventStore.remove_followup(_db, fid)
			"story":
				var sinst: String = str(entry.get("story_instance_id", ""))
				var srec: Dictionary = _EventStore.get_story(_db, sinst)
				if srec.is_empty() or str(srec.get("status", "")) != "active":
					continue
				var ev_st: Dictionary = _materialize_story_stage(
					srec, str(entry.get("event_id", "")), player, sheet, rng, ey, es, ens, merged_ex
				)
				if not ev_st.is_empty():
					srec["stage_fired"] = str(srec.get("stage", ""))
					_EventStore.put_story(_db, srec)
					return ev_st
	# Phase 2: Persisted realm-transition milestones (on_tribulation_end -> on_breakthrough -> on_realm_enter) (P1-5)
	if has_milestones:
		var mres: Dictionary = drain_next_realm_milestone(player, sheet, rng, eff_year, eff_season, extras)
		if bool(mres.get("ok", false)) and not Dictionary(mres.get("event", {})).is_empty():
			return Dictionary(mres.get("event", {}))
	# Phase 3: Remaining PRIO_HOOK and PRIO_PULSE items
	while not items.is_empty():
		var entry2: Dictionary = items.pop_front()
		_EventStore.set_queue(_db, items)
		var ey2: int = int(entry2.get("year", eff_year))
		var es2: int = int(entry2.get("season", eff_season))
		var ens2: int = _abs_season(ey2, es2, extras)
		var merged_ex2: Dictionary = Dictionary(entry2.get("extras", entry2.get("payload", {}))).merged(extras, true)
		merged_ex2.erase("has_pending")
		merged_ex2.erase("queue_only")
		var kind2: String = str(entry2.get("kind", ""))
		match kind2:
			"hook":
				var hres: Dictionary = _dispatch_hook_now(
					str(entry2.get("hook_id", "")), player, sheet, rng, ey2, es2, ens2, merged_ex2, false
				)
				if bool(hres.get("ok", false)) and not Dictionary(hres.get("event", {})).is_empty():
					return Dictionary(hres.event)
			"pulse":
				var pres: Dictionary = _draw_pulse_now(player, sheet, rng, ey2, es2, ens2, merged_ex2)
				if bool(pres.get("ok", false)) and not Dictionary(pres.get("event", {})).is_empty():
					return Dictionary(pres.event)
	return {}


## Clears unpopped hook/pulse queue entries at season end (waiting follow-ups remain in [code]event_followups[/code]).
func end_of_season_cleanup(_year: int, _season: int) -> void:
	_EventStore.set_queue(_db, [])


## Resolves [param event] choice [param choice_index] under the non-nesting [member busy] guard,
func resolve_event(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	event: Dictionary,
	choice_index: int,
	year: int,
	season: int,
	opts: Dictionary = {}
) -> Dictionary:
	var ev_choices: Array = Array(event.get("choices", []))
	if (
		choice_index < 0
		or choice_index >= ev_choices.size()
		or not (ev_choices[choice_index] is Dictionary)
		or bool((ev_choices[choice_index] as Dictionary).get("locked", false))
	):
		return _resolver.resolve(c, sheet, rng, event, choice_index, opts)
	# Revalidate Dao Companion oath eligibility before committing a choice; suppress oath, rewards, flags & log together (P0-1)
	if (
		_EventTemplateSource.choice_offers_dao_lu(ev_choices[choice_index] as Dictionary)
		and not is_event_dao_lu_eligible(event, c)
	):
		return {
			"ok": false,
			"success": false,
			"blocked": true,
			"reason": "dao_lu_ineligible",
			"text": "",
			"lines": [],
			"items": [],
			"paid": 0,
			"died": false,
		}
	busy = true
	var merged_opts: Dictionary = opts.duplicate()
	merged_opts["year"] = year
	merged_opts["season"] = season
	merged_opts["story_start_fn"] = _cb_start_story
	merged_opts["story_stage_fn"] = _cb_advance_story
	merged_opts["story_end_fn"] = _cb_end_story
	var res: Dictionary = _resolver.resolve(c, sheet, rng, event, choice_index, merged_opts)
	# Write Rule 22 WorldDB log line (AC-EV-40)
	var people: Array = [c.id]
	if str(event.get("npc_id", "")) != "":
		people.append(str(event.npc_id))
	var places: Array = (
		[str(event.get("place_id", c.location_id))] if str(event.get("place_id", c.location_id)) != "" else []
	)
	var log_line: String = str(event.get("log", "")).strip_edges()
	var tid_log: String = str(event.get("template_id", ""))
	var l10n_dom: String = str(event.get("source_domain", ""))
	if l10n_dom == "" and tid_log != "" and _templates != null:
		l10n_dom = _templates.get_template_domain(tid_log)
	if l10n_dom == "" and tid_log != "":
		if str(event.get("story_id", "")) != "":
			l10n_dom = "events_stories"
		elif str(event.get("hook", "")) != "":
			l10n_dom = "events_hooks"
		else:
			l10n_dom = "events_templates"
	var l10n_subs: Dictionary = Dictionary(event.get("subs", {})).duplicate(true)
	if l10n_subs.is_empty():
		var p_nm_l: String = c.name if c != null else ""
		var pl_id_l: String = str(event.get("place_id", c.location_id if c != null else ""))
		var pl_rec_l: Dictionary = _db.peek_record("places", pl_id_l) if (_db != null and pl_id_l != "") else {}
		var s_id_l: String = str(event.get("sect_id", c.sect_id if c != null else ""))
		var s_rec_l: Dictionary = _db.peek_record("sects", s_id_l) if (_db != null and s_id_l != "") else {}
		var npc_id_l: String = str(event.get("npc_id", ""))
		var npc_rec_l: Dictionary = _db.peek_record("people", npc_id_l) if (_db != null and npc_id_l != "") else {}
		l10n_subs = {
			"root": p_nm_l,
			"player": p_nm_l,
			"other": str(npc_rec_l.get("name", "")),
			"npc": str(npc_rec_l.get("name", "")),
			"place": str(pl_rec_l.get("name", "")),
			"sect": str(s_rec_l.get("name", "")),
		}
	var chosen_ch: Dictionary = ev_choices[choice_index] as Dictionary
	var orig_ch_idx: int = int(chosen_ch.get("orig_idx", choice_index))
	var l10n_outcome: String = "success" if bool(res.success) else "failure"
	var ev_log_data: Dictionary = {
		"template_id": tid_log,
		"source": str(event.get("source", "")),
		"effects": res.lines,
		"success": bool(res.success),
		"paid": int(res.get("paid", 0)),
	}
	if l10n_dom != "" and tid_log != "":
		ev_log_data["l10n_domain"] = l10n_dom
		ev_log_data["l10n_id"] = tid_log
		ev_log_data["l10n_subs"] = l10n_subs
		ev_log_data["l10n_choice_idx"] = orig_ch_idx
		ev_log_data["l10n_outcome"] = l10n_outcome
		if log_line != "":
			ev_log_data["l10n_field"] = "log"
			var log_var_i: int = int(event.get("log_variant_idx", -1))
			if log_var_i >= 0:
				ev_log_data["l10n_variant"] = log_var_i
	if log_line == "":
		var ev_title: String = str(event.get("title", ""))
		var ch_label: String = str(chosen_ch.label)
		log_line = (
			"%s — %s: %s"
			% [ev_title, ch_label, "thành công" if bool(res.success) else "thất bại"]
		)
		ev_log_data["text_key"] = (
			"history.story_choice_success" if bool(res.success) else "history.story_choice_failure"
		)
		ev_log_data["text_params"] = {
			"template_id": tid_log,
			"title": ev_title,
			"choice": ch_label,
		}
	var log_id: String = (
		_db
		. log_event(
			year,
			season,
			"story",
			log_line,
			people,
			places,
			Array(res.get("items", [])),
			ev_log_data
		)
	)
	res["event_log_id"] = log_id
	# Auto-close story if an end stage just finished without an explicit story_end effect (AC-EV-18)
	var sinst: String = str(event.get("story_instance_id", ""))
	if sinst != "":
		var srec: Dictionary = _EventStore.get_story(_db, sinst)
		if not srec.is_empty() and str(srec.get("status", "")) == "active" and not bool(srec.get("is_quest", false)):
			var st_def: Dictionary = _templates.get_story(str(srec.get("story_id", "")))
			var stg: Dictionary = _stage_def(st_def, str(event.get("story_stage", srec.get("stage", ""))))
			var end_st: String = str(stg.get("end", ""))
			if end_st != "":
				end_story(sinst, end_st, year, season, true)
	# Raise on_fight_end hook while busy == true so it queues cleanly after resolution (AC-EV-43)
	var chk: Dictionary = Dictionary(event.choices[choice_index].get("check", {}))
	if str(chk.get("type", "")) == "combat" and bool(opts.get("emit_fight_end_hook", false)):
		raise_hook(
			"on_fight_end",
			c,
			sheet,
			rng,
			{"year": year, "season": season, "other_id": str(chk.get("enemy", "")), "won": bool(res.success)}
		)
	_S8FastCache.mark_event_met_att_dirty(_db.get_instance_id())
	busy = false
	return res


## Starts a new story instance for [param root_id] (or a Quest story bridge when [param is_quest] == true).
func start_story(
	story_id: String,
	root_id: String,
	scopes: Dictionary,
	year: int,
	season: int,
	is_quest: bool = false,
	quest_b: int = -1,
	c_opt: Character = null,
	sheet_opt: StatSheet = null
) -> Dictionary:
	var st_def: Dictionary = {} if is_quest else _templates.get_story(story_id)
	if not is_quest and st_def.is_empty():
		var w_u: String = "unknown story '%s'" % story_id
		last_warnings.append(w_u)
		return {"ok": false, "reason": "unknown_story", "warning": w_u}
	if (
		not is_quest
		and bool(st_def.get("once_per_world", false))
		and _EventStore.has_world_story_started(_db, story_id)
	):
		var w_o: String = "story '%s' already started in this world" % story_id
		last_warnings.append(w_o)
		return {"ok": false, "reason": "once_per_world", "warning": w_o}
	var root_rec: Dictionary = _db.peek_record("people", root_id)
	var is_player: bool = bool(root_rec.get("is_player", c_opt != null))
	var pacing_cfg: Dictionary = _gd.budgets().get("pacing", {})
	var max_st: int = (
		int(pacing_cfg.get("stories_active_max_player", 3))
		if is_player
		else int(pacing_cfg.get("stories_active_max_npc", 1))
	)
	if not is_quest:
		var active: Array = _EventStore.active_stories(_db, root_id, false)
		if active.size() >= max_st:
			if not bool(st_def.get("priority", false)):
				var w_cap: String = "story '%s' refused: active story cap (%d) reached" % [story_id, max_st]
				last_warnings.append(w_cap)
				return {"ok": false, "reason": "story_cap_full", "warning": w_cap}
			var displaced: bool = false
			for old_st in active:
				if not bool(old_st.get("priority", false)):
					end_story(str(old_st.id), "timed_out", year, season, true)
					displaced = true
					break
			if not displaced:
				var w_pr: String = "priority story '%s' refused: all active stories are priority" % story_id
				last_warnings.append(w_pr)
				return {"ok": false, "reason": "all_priority", "warning": w_pr}
	var ch: Character = (
		c_opt if c_opt != null else (Character.from_dict(root_rec) if not root_rec.is_empty() else Character.new())
	)
	if ch.id == "":
		ch.id = root_id
	var mult: float = float(st_def.get("budget_mult", 1.5)) if not is_quest else 1.0
	var imax: int = int(st_def.get("items_max", 2)) if not is_quest else 4
	var chain_id: String = _EventBudget.create_chain(_db, _gd, ch, sheet_opt, mult, imax, quest_b if is_quest else -1)
	var resolved_scopes: Dictionary = _resolve_story_scopes(st_def, scopes, root_rec)
	var stages: Array = Array(st_def.get("stages", []))
	var first_stage: String = str(stages[0].get("id", "")) if not stages.is_empty() else "stage_0"
	var init_vars := {}
	for vk in Dictionary(st_def.get("variables", {})):
		var vd: Dictionary = Dictionary(st_def.variables[vk])
		init_vars[str(vk)] = int(vd.get("init", 0))
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	var abs_s: int = year * spy + season
	var rec := {
		"story_id": story_id,
		"name": str(st_def.get("name", scopes.get("name", story_id))),
		"root_id": root_id,
		"status": "active",
		"is_quest": is_quest,
		"priority": bool(st_def.get("priority", false)),
		"stage": first_stage,
		"stage_fired": "",
		"started_season": abs_s,
		"timeout_seasons": int(st_def.get("timeout_seasons", 24)) if not is_quest else 0,
		"chain_id": chain_id,
		"scopes": resolved_scopes,
		"variables": init_vars,
	}
	var inst_id: String = _EventStore.add_story(_db, rec)
	for vk in init_vars:
		var vd: Dictionary = Dictionary(st_def.variables[vk])
		_EventStore.set_var(
			_db, inst_id, str(vk), int(init_vars[vk]), int(vd.get("min", -2147483648)), int(vd.get("max", 2147483647))
		)
	return {"ok": true, "story": rec}


## Moves active story [param story_instance_id] to [param next_stage] (Rule 12, AC-EV-18).
func advance_story(story_instance_id: String, next_stage: String, _year: int, _season: int) -> Dictionary:
	var rec: Dictionary = _EventStore.get_story(_db, story_instance_id)
	if rec.is_empty() or str(rec.get("status", "")) != "active":
		return {"ok": false, "story": rec}
	rec["stage"] = next_stage
	rec["stage_fired"] = ""
	_EventStore.put_story(_db, rec)
	return {"ok": true, "story": rec}


## Ends story [param story_instance_id] with [param status] ([code]"done"[/code], [code]"failed"[/code],
func end_story(story_instance_id: String, status: String, year: int, season: int, write_log: bool = true) -> Dictionary:
	var rec: Dictionary = _EventStore.get_story(_db, story_instance_id)
	if rec.is_empty():
		return {"ok": false, "story": {}, "event_id": ""}
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	rec["status"] = status
	rec["ended_season"] = year * spy + season
	_EventStore.put_story(_db, rec)
	var log_id: String = ""
	if write_log:
		var st_def: Dictionary = _templates.get_story(str(rec.get("story_id", "")))
		var lk: String = "log_done" if status == "done" else ("log_timeout" if status == "timed_out" else "log_failed")
		var raw_log_v: Variant = st_def.get(lk, "") if st_def.has(lk) else ""
		var has_authored_log: bool = false
		var story_var_idx: int = -1
		if raw_log_v is Array:
			var arr_l: Array = raw_log_v as Array
			if not arr_l.is_empty():
				has_authored_log = true
				story_var_idx = 0
		elif raw_log_v is String and not (raw_log_v as String).strip_edges().is_empty():
			has_authored_log = true
		var raw_log: String = (
			(str((raw_log_v as Array)[story_var_idx]) if raw_log_v is Array else str(raw_log_v))
			if has_authored_log
			else ("Câu chuyện '%s' kết thúc (%s)." % [str(rec.get("name", "")), status])
		)
		var root_rec: Dictionary = _db.peek_record("people", str(rec.get("root_id", "")))
		var story_subs: Dictionary = {
			"player": str(root_rec.get("name", "")),
			"root": str(root_rec.get("name", "")),
			"story_name": str(rec.get("name", ""))
		}
		var rendered: String = _EventConditions.render_text(raw_log, story_subs)
		var people: Array = [str(rec.get("root_id", ""))] if str(rec.get("root_id", "")) != "" else []
		var end_data: Dictionary = {
			"story_id": str(rec.get("story_id", "")),
			"story_instance_id": story_instance_id,
			"status": status,
		}
		if has_authored_log:
			end_data["l10n_domain"] = "events_stories"
			end_data["l10n_id"] = str(rec.get("story_id", ""))
			end_data["l10n_field"] = lk
			end_data["l10n_subs"] = story_subs
			if story_var_idx >= 0:
				end_data["l10n_variant"] = story_var_idx
		else:
			end_data["text_key"] = (
				"history.story_end_done"
				if status == "done"
				else ("history.story_end_timed_out" if status == "timed_out" else "history.story_end_failed")
			)
			end_data["text_params"] = {
				"story_id": str(rec.get("story_id", "")),
				"story_name": str(rec.get("name", "")),
			}
		log_id = _db.log_event(
			year,
			season,
			"story_end",
			rendered,
			people,
			[],
			[],
			end_data
		)
	return {"ok": true, "story": rec, "event_id": log_id}


## Handles death of [param dead_id] (Edge Cases, AC-EV-44): drops all follow-ups rooted on [param dead_id] (keeping other roots' follow-ups intact),
func on_root_death(dead_id: String, year: int, season: int) -> Array:
	var logged: Array = []
	if dead_id == "":
		return logged
	for fu in _EventStore.followups_for(_db, dead_id):
		_EventStore.remove_followup(_db, str(fu.id))
	for srec in _EventStore.active_stories(_db, dead_id, false):
		var eres: Dictionary = end_story(str(srec.id), "failed", year, season, true)
		if str(eres.get("event_id", "")) != "":
			logged.append(str(eres.event_id))
	# Check stories of OTHER living roots that require dead_id alive
	for srec in _EventStore.active_stories(_db, "", false):
		if str(srec.get("root_id", "")) == dead_id:
			continue
		var st_def: Dictionary = _templates.get_story(str(srec.get("story_id", "")))
		var s_scopes: Dictionary = Dictionary(srec.get("scopes", {}))
		for req_sc in Array(st_def.get("required_living_scopes", [])):
			if str(s_scopes.get(str(req_sc), "")) == dead_id:
				var death_stage: String = str(Dictionary(st_def.get("on_scope_death", {})).get(str(req_sc), ""))
				if death_stage != "":
					advance_story(str(srec.id), death_stage, year, season)
				else:
					var eres2: Dictionary = end_story(str(srec.id), "failed", year, season, true)
					if str(eres2.get("event_id", "")) != "":
						logged.append(str(eres2.event_id))
				break
	return logged


## Uncovers hidden chronicle entry [param chronicle_id] in [param db] (idempotent, AC-WG-56).
static func uncover_chronicle(db: WorldDB, chronicle_id: String) -> Dictionary:
	return _EventResolver.uncover_chronicle_in_db(db, chronicle_id)


## True when a chronicle/event record is currently hidden/secret and must be excluded from public readers.
static func is_hidden_chronicle(event_rec: Dictionary) -> bool:
	return (
		str(event_rec.get("type", "")) == "hidden" or bool(Dictionary(event_rec.get("data", {})).get("secret", false))
	)


## True when an NPC event record should reach the player's news (Rule 20, AC-EV-36).
static func is_news_for_player(db: WorldDB, event_rec: Dictionary, player_id: String) -> bool:
	if is_hidden_chronicle(event_rec):
		return false
	var data: Dictionary = Dictionary(event_rec.get("data", {}))
	if bool(data.get("newsworthy", false)):
		return true
	var pl: Dictionary = db.peek_record("people", player_id) if (db != null and player_id != "") else {}
	var met_list: Array = Array(pl.get("met_list", []))
	for pid_v in Array(event_rec.get("people", [])):
		var pid: String = str(pid_v)
		if pid == "" or pid == player_id:
			continue
		if met_list.has(pid):
			return true
		var rec: Dictionary = db.peek_record("people", pid)
		if bool(rec.get("met_player", false)) or int(rec.get("attitude", 0)) != 0:
			return true
	return false


func _sync_npc_gd_cfg() -> void:
	var gid: int = _gd.get_instance_id()
	if _cfg_frozen and gid == _cfg_gd_id and _cfg_gd_wr != null and is_same(_cfg_gd_wr.get_ref(), _gd): return
	var b_doc: Dictionary = _gd.budgets(); var c_doc: Dictionary = _gd.file("cultivation_realms")
	var npc_cfg: Dictionary = b_doc.get("npc_events", {}) as Dictionary if b_doc.get("npc_events") is Dictionary else {}
	var kv_cfg: Dictionary = b_doc.get("khi_van_ceiling", {}) as Dictionary if b_doc.get("khi_van_ceiling") is Dictionary else {}
	var cul_cfg: Dictionary = c_doc.get("cultivation", {}) as Dictionary if c_doc.get("cultivation") is Dictionary else {}
	_cfg_p_npc0 = float(npc_cfg.get("p_npc0", 0.10)); _cfg_sample_n = int(npc_cfg.get("npc_sample_per_season", 200)); _cfg_cap_n = int(npc_cfg.get("npc_events_per_season_max", 40))
	_cfg_kv_base = float(kv_cfg.get("base", 0.75)); _cfg_kv_per_pt = float(kv_cfg.get("per_point", 0.005)); _cfg_spy = int(cul_cfg.get("seasons_per_year", 4))
	_cfg_gd_id = gid; _cfg_gd_wr = weakref(_gd); _cfg_frozen = _gd.is_frozen()


## Runs one seasonal off-screen NPC event step (Rules 19-20, Formulas D).
func run_npc_season(
	_rng: RandomNumberGenerator, year: int, season: int, game_seed: int, player_id: String = ""
) -> Array:
	var news: Array = []
	_sync_npc_gd_cfg()
	var p_npc0: float = _cfg_p_npc0; var sample_n: int = _cfg_sample_n; var cap_n: int = _cfg_cap_n; var spy: int = _cfg_spy
	var abs_season: int = year * spy + season
	var pool_templates: Array = _templates.npc_capable_templates()
	if pool_templates.is_empty() or cap_n <= 0:
		return news
	var met_list_arr: Array = []
	var met_set := {}
	if player_id != "":
		var pl_rec: Dictionary = _db.peek_record("people", player_id)
		if not pl_rec.is_empty():
			met_list_arr = Array(pl_rec.get("met_list", []))
			for mid in met_list_arr: met_set[str(mid)] = true
	var exact_dead_synced: bool = _sync_npc_people_index()
	var ppl_tbl: Dictionary = _db.table_view("people"); var places_tbl: Dictionary = _db.table_view("places"); var sects_tbl: Dictionary = _db.table_view("sects")
	var ma_prep: Array = _S8FastCache.event_prepare_met_att(
		_db, ppl_tbl, _npc_cast_pids, _npc_other_pids, exact_dead_synced,
		_npc_idx_people_total, _db.player_id(), met_list_arr, met_set
	)
	var c_pids: Array[String] = _npc_cast_pids
	var met_att_recs: Array = ma_prep[0] as Array
	var extra_must: Array[String] = ma_prep[1] as Array
	var other_pool: Array[String] = ma_prep[2] as Array[String]
	var sampled_ids: Array[String] = extra_must
	if sample_n > 0 and not other_pool.is_empty():
		var n_o: int = other_pool.size()
		var take: int = mini(sample_n, n_o)
		if take == n_o:
			sampled_ids.append_array(other_pool)
		else:
			if _r_sample == null: _r_sample = RandomNumberGenerator.new()
			var r_s: RandomNumberGenerator = _r_sample
			r_s.seed = RngUtils.stable_hash("npc_sample:%d:%d" % [game_seed, abs_season])
			var old_n: int = _fy_idxs.size()
			if n_o > old_n:
				_fy_idxs.resize(n_o)
				for k_i in range(old_n, n_o):
					_fy_idxs[k_i] = k_i
			if take > _fy_swaps.size():
				_fy_swaps.resize(take)
			for i in take:
				var j: int = r_s.randi_range(i, n_o - 1)
				_fy_swaps[i] = j
				var tmp: int = _fy_idxs[i]
				_fy_idxs[i] = _fy_idxs[j]
				_fy_idxs[j] = tmp
				sampled_ids.append(other_pool[_fy_idxs[i]])
			for i in range(take - 1, -1, -1):
				var j_r: int = _fy_swaps[i]
				var tmp_r: int = _fy_idxs[i]
				_fy_idxs[i] = _fy_idxs[j_r]
				_fy_idxs[j_r] = tmp_r
	if sampled_ids.size() > 1:
		sampled_ids.sort()
	var pacing_ctx: Dictionary = _EventStore.fetch_pacing_context(_db, _gd)
	var wb: Vector2 = _EventConditions.weight_bounds(_gd)
	var w_unit: float = clampf(1.0, wb.x, wb.y)
	var kv_base: float = _cfg_kv_base; var kv_per_pt: float = _cfg_kv_per_pt
	var fired: int = 0
	if _r_pick == null: _r_pick = RandomNumberGenerator.new()
	var r_pick: RandomNumberGenerator = _r_pick
	if not _h_seed_ok or _h_seed != game_seed:
		_h_seed = game_seed; _h_seed_ok = true
		_h_pulse_pref = RngUtils.stable_hash("npc_pulse:%d:" % game_seed); _h_pick_pref = RngUtils.stable_hash("npc_pick:%d:" % game_seed)
	var h_pulse_pref: int = _h_pulse_pref; var h_pick_pref: int = _h_pick_pref
	var pulse_suf_bytes: PackedByteArray = (":%d" % abs_season).to_utf8_buffer()
	_templates.set_npc_season_ord_cache(_npc_ord, _npc_ord_next, met_att_recs)
	var handled_native_pulse: bool = false
	if WorldSimBackend.has_event_prefilter_kernels():
		var pres: Dictionary = WorldSimBackend.event_pulse_prefilter({
			"c_pids": c_pids, "sampled_ids": sampled_ids, "pulse_suf_bytes": pulse_suf_bytes,
			"h_pulse_pref": h_pulse_pref, "h_pick_pref": h_pick_pref, "p_npc0": p_npc0,
		})
		if not pres.is_empty() and pres.has("hit_pids"):
			handled_native_pulse = true
			var hit_pids: PackedStringArray = pres["hit_pids"] as PackedStringArray
			var hit_seeds: PackedInt64Array = pres["hit_pick_seeds"] as PackedInt64Array
			var total_h: int = hit_pids.size()
			var chunk_sz: int = mini(maxi(cap_n + 16, 16), total_h)
			var c_start: int = 0
			while c_start < total_h and fired < cap_n:
				var c_end: int = mini(c_start + chunk_sz, total_h)
				var ch_pids: PackedStringArray = hit_pids if (c_start == 0 and c_end == total_h) else hit_pids.slice(c_start, c_end)
				var bfilt: Dictionary = _WorldSimBackendExt.prepare_npc_event_filter_batch(ch_pids, ppl_tbl, _db, _gd, _templates, pacing_ctx, abs_season, w_unit)
				var pf_moved_seq: int = _templates.npc_moved_seq()
				var use_bf: bool = not bfilt.is_empty()
				var bf_off: PackedInt32Array = bfilt["offsets"] as PackedInt32Array if use_bf else PackedInt32Array()
				var bf_idx: PackedInt32Array = bfilt["idxs"] as PackedInt32Array if use_bf else PackedInt32Array()
				var bf_ws: PackedFloat64Array = bfilt["weights"] as PackedFloat64Array if use_bf else PackedFloat64Array()
				var bf_tm: PackedFloat64Array = bfilt["tms"] as PackedFloat64Array if use_bf else PackedFloat64Array()
				var bf_ok: PackedByteArray = bfilt["valid"] as PackedByteArray if use_bf else PackedByteArray()
				var bf_bp: Array = bfilt["bpacks"] as Array if use_bf else []
				var pre_f: Array = [null, 0.0, bf_idx, bf_ws, 0, 0, int(bfilt["fw_sz"]) if use_bf else -1]
				for li in ch_pids.size():
					if fired >= cap_n: break
					var pid_li: String = ch_pids[li]
					var npc_v: Variant = ppl_tbl.get(pid_li)
					if not (npc_v is Dictionary): continue
					var pf_arg: Array = []; var pf_seq_ok: bool = false
					if use_bf and bf_ok[li] != 0 and _templates.npc_moved_seq() == pf_moved_seq:
						if fired == 0 and bf_off[li] == bf_off[li + 1]: continue
						pre_f[0] = bf_bp[li]; pre_f[1] = bf_tm[li]; pre_f[4] = bf_off[li]; pre_f[5] = bf_off[li + 1]
						pf_arg = pre_f; pf_seq_ok = true
					var ev_res: Dictionary = _run_single_npc_event(npc_v as Dictionary, pool_templates, year, season, abs_season, game_seed, player_id, r_pick, met_set, pacing_ctx, h_pick_pref, pulse_suf_bytes, true, w_unit, kv_base, kv_per_pt, hit_seeds[c_start + li], pf_arg, places_tbl, sects_tbl, ppl_tbl, pf_seq_ok, pid_li)
					if bool(ev_res.get("ok", false)):
						fired += 1
						var log_id: String = str(ev_res.get("event_log_id", ""))
						if bool(ev_res.get("reaches_news", false)) and log_id != "": news.append(log_id)
				c_start = c_end
	if not handled_native_pulse:
		# Fast C++17 2-pointer merge + FNV-1a/PCG32 pulse filter (falls back cleanly to GDScript when forced).
		var nat_pulses_v: Variant = WorldSimBackend.filter_npc_event_pulses(
			PackedStringArray(c_pids), PackedStringArray(sampled_ids), h_pulse_pref, abs_season, p_npc0
		)
		if nat_pulses_v is PackedStringArray:
			var pulse_pids: PackedStringArray = nat_pulses_v as PackedStringArray
			for pi_np in pulse_pids.size():
				if fired >= cap_n: break
				var pid: String = pulse_pids[pi_np]
				var npc_v: Variant = ppl_tbl.get(pid)
				if not (npc_v is Dictionary): continue
				var ev_res: Dictionary = _run_single_npc_event(npc_v as Dictionary, pool_templates, year, season, abs_season, game_seed, player_id, r_pick, met_set, pacing_ctx, h_pick_pref, pulse_suf_bytes, true, w_unit, kv_base, kv_per_pt, -1, [], places_tbl, sects_tbl, ppl_tbl, false, pid)
				if bool(ev_res.get("ok", false)):
					fired += 1
					var log_id: String = str(ev_res.get("event_log_id", ""))
					if bool(ev_res.get("reaches_news", false)) and log_id != "": news.append(log_id)
		else:
			if _r_pulse == null: _r_pulse = RandomNumberGenerator.new()
			var r_pulse: RandomNumberGenerator = _r_pulse
			var i_c: int = 0; var i_s: int = 0; var len_c: int = c_pids.size(); var len_s: int = sampled_ids.size()
			while i_c < len_c or i_s < len_s:
				if fired >= cap_n: break
				var pid: String
				if i_s >= len_s: pid = c_pids[i_c]; i_c += 1
				elif i_c >= len_c: pid = sampled_ids[i_s]; i_s += 1
				elif c_pids[i_c] < sampled_ids[i_s]: pid = c_pids[i_c]; i_c += 1
				else: pid = sampled_ids[i_s]; i_s += 1
				r_pulse.seed = RngUtils.stable_hash_bytes(RngUtils.stable_hash_continue(h_pulse_pref, pid), pulse_suf_bytes)
				if r_pulse.randf() >= p_npc0: continue
				var npc_v: Variant = ppl_tbl.get(pid)
				if not (npc_v is Dictionary): continue
				var ev_res: Dictionary = _run_single_npc_event(npc_v as Dictionary, pool_templates, year, season, abs_season, game_seed, player_id, r_pick, met_set, pacing_ctx, h_pick_pref, pulse_suf_bytes, true, w_unit, kv_base, kv_per_pt, -1, [], places_tbl, sects_tbl, ppl_tbl, false, pid)
				if bool(ev_res.get("ok", false)):
					fired += 1
					var log_id: String = str(ev_res.get("event_log_id", ""))
					if bool(ev_res.get("reaches_news", false)) and log_id != "": news.append(log_id)
	_templates.end_npc_season_cache()
	last_npc_fired = fired
	return news


## Clears cached NPC people-index pools so the next season tick rebuilds from [member _db].
func invalidate_npc_people_index() -> void:
	_npc_idx_db_id = 0; _npc_idx_tbl_ref = null; _npc_idx_people_total = -1
	_npc_ord = {}; _npc_ord_next = 0; _npc_removed_dead = {}
	_npc_cast_pids = []; _npc_other_pids = []; _npc_non_cand_recs = []
	_npc_had_met_att_at_build = false
	if _db != null: _S8FastCache.mark_event_met_att_dirty(_db.get_instance_id())


func _sync_npc_people_index() -> bool:
	var db_id: int = _db.get_instance_id()
	var ppl_tbl: Dictionary = _db.table_view("people")
	var cur_total: int = ppl_tbl.size()
	var living_was_ok: bool = _db.is_living_index_ready()
	if not living_was_ok: _db.living_raw()
	_db.ensure_dead_index()
	if not living_was_ok or cur_total <= 256 or _npc_idx_db_id != db_id or not is_same(_npc_idx_tbl_ref, ppl_tbl) or cur_total < _npc_idx_people_total or _npc_idx_people_total < 0:
		_npc_idx_db_id = db_id; _npc_idx_tbl_ref = ppl_tbl; _npc_idx_people_total = cur_total
		_npc_ord = {}; _npc_removed_dead = {}
		var cast_pids: Array[String] = []; var other_pids: Array[String] = []; var non_cands: Array = []
		var had_met_att: bool = false; var ord_i: int = 0
		for raw_k in ppl_tbl:
			var pid: String = raw_k if raw_k is String else str(raw_k)
			_npc_ord[pid] = ord_i
			ord_i += 1
			var p: Dictionary = ppl_tbl[raw_k]
			if p.get("alive"):
				if p.get("attitude") or p.get("met_player"):
					had_met_att = true
				if p.get("is_beast") or p.get("is_player"):
					non_cands.append(p)
				else:
					var ck_v: Variant = p.get("cast_key")
					if ck_v != null and ck_v != "": cast_pids.append(pid)
					else: other_pids.append(pid)
		_npc_ord_next = ord_i; cast_pids.sort(); other_pids.sort()
		_npc_cast_pids = cast_pids; _npc_other_pids = other_pids
		_npc_non_cand_recs = non_cands; _npc_had_met_att_at_build = had_met_att
		var ma_b: Dictionary = _S8FastCache.event_met_att_state(_db, ppl_tbl)
		ma_b["dirty"] = true; ma_b["synced"] = false
		return (cast_pids.size() + other_pids.size() + non_cands.size()) == _db.living_count()
	# Incremental births from ppl_tbl tail.
	if cur_total > _npc_idx_people_total:
		var ma_t: Dictionary = _S8FastCache.event_met_att_state(_db, ppl_tbl)
		var ma_t_pids: Dictionary = ma_t["met_att_pids"] as Dictionary
		var s_recs: Array = _db.slot_records_view()
		var use_srecs: bool = s_recs.size() == cur_total
		var pkeys: Array = [] if use_srecs else ppl_tbl.keys()
		for i in range(_npc_idx_people_total, cur_total):
			var p: Dictionary = (s_recs[i] as Dictionary) if use_srecs else (ppl_tbl[pkeys[i]] as Dictionary)
			var pid_v: Variant = p["id"] if use_srecs else pkeys[i]
			var pid: String = pid_v as String if pid_v is String else str(pid_v)
			_npc_ord[pid] = i
			if p.get("alive"):
				if p.get("attitude") or p.get("met_player"):
					_npc_had_met_att_at_build = true
					if not p.get("is_beast") and not p.get("is_player"):
						ma_t_pids[pid] = true
				if p.get("is_beast") or p.get("is_player"):
					_npc_non_cand_recs.append(p)
				else:
					var ck_v: Variant = p.get("cast_key")
					if ck_v != null and ck_v != "":
						_insert_sorted_pid(_npc_cast_pids, pid)
					else:
						_insert_sorted_pid(_npc_other_pids, pid)
		_npc_idx_people_total = cur_total
		_npc_ord_next = cur_total
	# Incremental O(D_new_dead) deaths via WorldDB.dead_uncompacted_view() (skip already-removed IDs in O(1)).
	var dead_u: Dictionary = _db.dead_uncompacted_view()
	if not dead_u.is_empty():
		var c_pids_d: Array[String] = _npc_cast_pids
		var o_pids_d: Array[String] = _npc_other_pids
		var rem_d: Dictionary = _npc_removed_dead
		for dk in dead_u:
			if rem_d.has(dk):
				continue
			rem_d[dk] = true
			var dks: String = dk if dk is String else str(dk)
			if not _remove_sorted_pid(c_pids_d, dks):
				_remove_sorted_pid(o_pids_d, dks)
		if rem_d.size() > dead_u.size() + 512:
			for old_dk in rem_d.keys():
				if not dead_u.has(old_dk):
					rem_d.erase(old_dk)
	# Compact tiny non-candidate list (beasts + player, ~22 entries).
	var nc: Array = _npc_non_cand_recs
	var w_nc: int = 0
	var n_nc: int = nc.size()
	for i in n_nc:
		var p_nc: Dictionary = nc[i]
		if p_nc["alive"]:
			if w_nc != i:
				nc[w_nc] = p_nc
			w_nc += 1
	if w_nc != n_nc:
		nc.resize(w_nc)
	return (_npc_cast_pids.size() + _npc_other_pids.size() + w_nc) == _db.living_count()


static func _remove_sorted_pid(pids: Array[String], pid: String) -> bool:
	var lo: int = 0
	var hi: int = pids.size() - 1
	while lo <= hi:
		var mid: int = (lo + hi) >> 1
		var cur: String = pids[mid]
		if cur == pid:
			pids.remove_at(mid)
			return true
		elif cur < pid:
			lo = mid + 1
		else:
			hi = mid - 1
	return false


static func _insert_sorted_pid(pids: Array[String], pid: String) -> void:
	var n: int = pids.size()
	if n == 0 or pid > pids[n - 1]:
		pids.append(pid)
		return
	var lo: int = 0
	var hi: int = n
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if pids[mid] < pid:
			lo = mid + 1
		else:
			hi = mid
	pids.insert(lo, pid)


## Deterministically selects the season's NPC event candidates: living fixed cast + living player-known (deduped) + keyed sample of [param sample_n] others,
func select_npc_candidates(game_seed: int, abs_season: int, sample_n: int, player_id: String = "") -> Array:
	var pl_rec: Dictionary = _db.peek_record("people", player_id) if player_id != "" else {}
	var met_set := {}
	for mid in Array(pl_rec.get("met_list", [])):
		met_set[str(mid)] = true
	return _select_npc_candidates_and_index(game_seed, abs_season, sample_n, met_set, null, null, null)


func _select_npc_candidates_and_index(
	game_seed: int,
	abs_season: int,
	sample_n: int,
	met_set: Dictionary,
	out_by_sect: Variant,
	out_known: Variant,
	out_cast: Variant
) -> Array:
	var chosen_ids: Array[String] = _select_npc_candidate_ids_and_index(
		game_seed, abs_season, sample_n, met_set, out_by_sect, out_known, null, out_cast, _db.living_raw()
	)
	var chosen: Array = []
	chosen.resize(chosen_ids.size())
	for i in chosen_ids.size():
		chosen[i] = _db.get_record("people", chosen_ids[i])
	return chosen


func _select_npc_candidate_ids_and_index(
	game_seed: int,
	abs_season: int,
	sample_n: int,
	met_set: Dictionary,
	out_by_sect: Variant,
	out_known: Variant,
	out_known_ords: Variant,
	out_cast: Variant,
	living_snap: Array
) -> Array[String]:
	var build_sect: bool = out_by_sect is Dictionary
	var build_known: bool = out_known is Array
	var track_known_ord: bool = build_known and out_known_ords is Array
	var build_cast: bool = out_cast is Dictionary
	var by_sect: Dictionary = out_by_sect as Dictionary if build_sect else {}
	var known_arr: Array = out_known as Array if build_known else []
	var known_ords: Array = out_known_ords as Array if track_known_ord else []
	var cast_map: Dictionary = out_cast as Dictionary if build_cast else {}
	var has_met: bool = not met_set.is_empty()
	var ev_idx: Dictionary = _db.event_index_view() if build_known else {}
	var must_ids: Array[String] = []
	var other_ids: Array[String] = []
	var idx_l: int = 0
	for p: Dictionary in living_snap:
		if p.get("alive", false) and not p.get("is_beast", false):
			var pid: String = p["id"]
			var ck_v: Variant = p.get("cast_key", "")
			var has_ck: bool = ck_v != "" and ck_v != null
			var met_or_att: bool = p.get("attitude", 0) != 0 or p.get("met_player", false)
			if build_sect:
				var sid_v: Variant = p.get("sect_id", "")
				if sid_v != "" and sid_v != null:
					var slist: Variant = by_sect.get(sid_v)
					if slist == null:
						by_sect[sid_v] = [p]
					else:
						(slist as Array).append(p)
			if build_known:
				var is_kn: bool = met_or_att
				if not is_kn and ev_idx.has(pid):
					var eb: Variant = ev_idx[pid]
					is_kn = eb is Array and not (eb as Array).is_empty()
				if is_kn:
					known_arr.append(p)
					if track_known_ord:
						known_ords.append(idx_l)
			if build_cast and has_ck:
				cast_map[str(ck_v)] = p
			if not p.get("is_player", false):
				if has_ck or met_or_att or (has_met and met_set.has(pid)):
					must_ids.append(pid)
				else:
					other_ids.append(pid)
		idx_l += 1
	other_ids.sort()
	var chosen_ids: Array[String] = must_ids
	if sample_n > 0 and not other_ids.is_empty():
		var n_o: int = other_ids.size()
		var take: int = mini(sample_n, n_o)
		if take == n_o:
			chosen_ids.append_array(other_ids)
		else:
			var r_s := RandomNumberGenerator.new()
			r_s.seed = RngUtils.stable_hash("npc_sample:%d:%d" % [game_seed, abs_season])
			var old_n: int = _fy_idxs.size()
			if n_o > old_n:
				_fy_idxs.resize(n_o)
				for k_i in range(old_n, n_o):
					_fy_idxs[k_i] = k_i
			if take > _fy_swaps.size():
				_fy_swaps.resize(take)
			for i in take:
				var j: int = r_s.randi_range(i, n_o - 1)
				_fy_swaps[i] = j
				var tmp: int = _fy_idxs[i]
				_fy_idxs[i] = _fy_idxs[j]
				_fy_idxs[j] = tmp
				chosen_ids.append(other_ids[_fy_idxs[i]])
			for i in range(take - 1, -1, -1):
				var j_r: int = _fy_swaps[i]
				var tmp_r: int = _fy_idxs[i]
				_fy_idxs[i] = _fy_idxs[j_r]
				_fy_idxs[j_r] = tmp_r
	chosen_ids.sort()
	return chosen_ids


func _draw_pulse_now(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	now_season: int,
	extras: Dictionary
) -> Dictionary:
	var ctx: Dictionary = _build_ctx(c, sheet, year, season, extras)
	var env: Dictionary = _templates.env_from_ctx(ctx)
	var ptype: String = str(Dictionary(ctx.get("place", {})).get("type", ""))
	var pkind: String = _EventConditions.place_kind_of(env.place, _gd)
	var pool: Array = _templates.pulse_templates(true).filter(
		func(t):
			if not _EventStore.can_fire_pacing(_db, _gd, t, c.id, now_season, true):
				return false
			return _templates.is_template_eligible(t, ctx, env, ptype, pkind)
	)
	if pool.is_empty():
		last_warnings.append("pulse pool empty at %s" % str(ctx.place.id))
		return {"ok": false, "rolled": true, "hit": true, "empty_pool": true, "event": {}, "warnings": last_warnings}
	var preweighted: Array = []
	for t in pool:
		var td: Dictionary = t as Dictionary
		var w: float = _EventConditions.effective_weight(td, env, _gd, _db) * pulse_realm_weight_multiplier(td, c.realm_index)
		if w > 0.0:
			preweighted.append({"rec": td, "weight": w})
	var raw_ev: Dictionary = _pick_and_fill_from_pool(
		pool, ctx, env, rng, str(extras.get("bound_npc_id", "")), preweighted, false
	)
	if raw_ev.is_empty():
		last_warnings.append("pulse pool exhausted after scope/show_conditions binding")
		return {"ok": false, "rolled": true, "hit": true, "empty_pool": true, "event": {}, "warnings": last_warnings}
	var norm: Dictionary = _validator.normalize(
		raw_ev, ctx, rng, str(raw_ev.source), {"env": _env_with_bound_npc(ctx, env, raw_ev)}
	)
	if not bool(norm.ok):
		last_warnings.append("pulse event rejected: %s" % str(norm.error))
		return {"ok": false, "rolled": true, "hit": true, "event": {}, "warnings": last_warnings}
	var ev: Dictionary = norm.event
	_copy_event_l10n_meta(ev, raw_ev)
	_attach_build_piece_effects(ev, raw_ev)
	if not is_event_dao_lu_eligible(ev, c):
		return {"ok": false, "rolled": true, "hit": true, "event": {}, "warnings": last_warnings}
	# Capability #20: hostile event may pass the player by without consuming pacing cap or cooldown (Edge Cases).
	# Suppressed while Sun That Never Sets (#8995) is held (design/gdd/effects.md).
	if bool(extras.get("check_cap20", true)) and DaoDoTree.can_capability_act(c, _gd, 20, sheet):
		if Array(ev.choices).any(func(ch): return not bool(ch.get("locked", false)) and str(ch.check.type) == "combat"):
			if rng.randf() >= float(_gd.capability(20).params.hostile_mult):
				return {"ok": false, "rolled": true, "hit": true, "passed_by": true, "event": {}, "warnings": []}
	_mark_player_event_fired(ev, c.id, now_season)
	return {"ok": true, "rolled": true, "hit": true, "event": ev, "warnings": norm.warnings, "source": ev.source}


func _fire_hook_now(
	hook_id: String,
	root: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	now_season: int,
	payload: Dictionary
) -> Dictionary:
	var cap: int = int(_gd.budgets().get("pacing", {}).get("player_events_per_season_max", 2))
	if _EventStore.season_events_count(_db, now_season) >= cap:
		return {"ok": false, "skipped": "season_cap", "event": {}, "warnings": []}
	var hcfg: Dictionary = _templates.hook_config(hook_id)
	var chance: float = float(payload.get("chance_override", hcfg.get("chance", 1.0)))
	if chance < 1.0 and rng.randf() >= chance:
		return {"ok": false, "missed": true, "event": {}, "warnings": []}
	var ctx: Dictionary = _build_ctx(root, sheet, year, season, payload)
	var bound_other_id: String = str(payload.get("other_id", payload.get("npc_id", "")))
	var bound_other: Dictionary = _db.peek_record("people", bound_other_id) if bound_other_id != "" else {}
	var env: Dictionary = _templates.env_from_ctx(ctx, bound_other)
	var ptype: String = str(Dictionary(ctx.get("place", {})).get("type", ""))
	var pkind: String = _EventConditions.place_kind_of(env.place, _gd)
	var forced_tid: String = str(payload.get("template_id", ""))
	var sr_phase: String = str(payload.get("secret_realm_phase", ""))
	var sr_name: String = str(payload.get("secret_realm_name", ""))
	var sr_slot: String = str(payload.get("secret_realm_slot", ""))
	var hostile_leave: bool = _is_hostile_sect_leave(root, payload) if hook_id == "on_leave_sect" else false
	var pool: Array = _templates.hook_templates(hook_id, not LEGACY_DEDICATED_HOOKS.has(hook_id)).filter(
		func(t):
			if forced_tid != "" and str(t.get("id", "")) != forced_tid:
				return false
			if hook_id == "on_leave_sect" and bool(t.get("requires_deserted_or_hostile", false)) and not hostile_leave:
				return false
			if sr_phase != "" and str(t.get("secret_realm_phase", "")) != sr_phase:
				return false
			if (
				sr_name != ""
				and str(t.get("secret_realm_name", "")) != ""
				and str(t.get("secret_realm_name", "")) != sr_name
			):
				return false
			if (
				sr_slot != ""
				and str(t.get("secret_realm_slot", "")) != ""
				and str(t.get("secret_realm_slot", "")) != sr_slot
			):
				return false
			if not _EventStore.can_fire_pacing(_db, _gd, t, root.id, now_season, true):
				return false
			return _templates.is_template_eligible(t, ctx, env, ptype, pkind)
	)
	if pool.is_empty():
		var msg: String = "hook '%s' pool empty" % hook_id
		if hook_id == "on_travel_stretch":
			msg = (
				"content warning: no on_travel_stretch event fits biome '%s' mode '%s'"
				% [str(env.biome), str(env.travel_mode)]
			)
		last_warnings.append(msg)
		return {"ok": false, "empty_pool": true, "event": {}, "warnings": last_warnings}
	var raw_ev: Dictionary = _pick_and_fill_from_pool(pool, ctx, env, rng, bound_other_id)
	if raw_ev.is_empty():
		return {"ok": false, "empty_pool": true, "event": {}, "warnings": last_warnings}
	var norm: Dictionary = _validator.normalize(
		raw_ev, ctx, rng, str(raw_ev.source), {"env": _env_with_bound_npc(ctx, env, raw_ev)}
	)
	if not bool(norm.ok):
		last_warnings.append("hook event rejected: %s" % str(norm.error))
		return {"ok": false, "event": {}, "warnings": last_warnings}
	_copy_event_l10n_meta(norm.event, raw_ev)
	_attach_build_piece_effects(norm.event, raw_ev)
	if not is_event_dao_lu_eligible(norm.event, root):
		return {"ok": false, "event": {}, "warnings": last_warnings}
	_mark_player_event_fired(norm.event, root.id, now_season)
	return {"ok": true, "fired": true, "event": norm.event, "warnings": norm.warnings, "source": norm.event.source}


## Collects eligible hook-started stories partitioned into Tier 0 ([code]priority: true[/code])
## and Tier 1+ ([code]priority: false[/code] grouped by specificity/realm tier).
func _collect_eligible_hook_stories(hook_id: String, env: Dictionary) -> Dictionary:
	var priority_list: Array = []
	var normal_by_tier: Dictionary = {}
	for st_def_v in _templates.all_stories():
		if not (st_def_v is Dictionary):
			continue
		var st_def: Dictionary = st_def_v as Dictionary
		var st_start: Dictionary = Dictionary(st_def.get("start", {}))
		if str(st_start.get("mode", "")) != "hook":
			continue
		var primary_hk: String = str(st_start.get("hook", ""))
		var sec_hks_v: Variant = st_start.get("secondary_hooks", null)
		var matched_secondary: bool = sec_hks_v is Array and (sec_hks_v as Array).has(hook_id)
		if primary_hk != hook_id and not matched_secondary:
			continue
		if bool(st_def.get("once_per_world", false)) and _EventStore.has_world_story_started(_db, str(st_def.id)):
			continue
		# FP-01: on_talk stories whose scopes.other names a cast_key (e.g. story_chronicle_van_hac_03 -> ha_thinh_tung)
		# must match the greeted NPC's cast_key so greeting a random townsperson never hijacks a cast story.
		if hook_id == "on_talk":
			var sc_other_v: Variant = Dictionary(st_def.get("scopes", {})).get("other", null)
			if sc_other_v is Dictionary and str((sc_other_v as Dictionary).get("mode", "")) == "cast_key":
				var need_ck: String = str((sc_other_v as Dictionary).get("key", ""))
				if need_ck != "" and str(Dictionary(env.get("other", {})).get("cast_key", "")) != need_ck:
					continue
		elif matched_secondary and _db != null:
			var sc_other_sec: Variant = Dictionary(st_def.get("scopes", {})).get("other", null)
			if sc_other_sec is Dictionary and str((sc_other_sec as Dictionary).get("mode", "")) == "cast_key":
				var need_ck2: String = str((sc_other_sec as Dictionary).get("key", ""))
				if need_ck2 != "":
					var cp2: Dictionary = _EventConditions._person_by_cast_key(_db, need_ck2)
					if cp2.is_empty() or not bool(cp2.get("alive", false)):
						continue
		var scond: Dictionary = Dictionary(st_start.get("conditions", {}))
		if not scond.is_empty() and not _EventConditions.evaluate(scond, env, _gd, _db):
			continue
		if bool(st_def.get("priority", false)):
			priority_list.append(st_def)
		else:
			var prof: Dictionary = _story_start_profile(scond)
			var tier_key: int = int(prof["realm_min"]) + (100 if bool(prof["has_cast_key"]) else 0)
			if not normal_by_tier.has(tier_key):
				normal_by_tier[tier_key] = []
			(normal_by_tier[tier_key] as Array).append({"def": st_def, "weight": float(prof["weight"])})
	return {"priority": priority_list, "normal_by_tier": normal_by_tier}


## Extracts scheduling tier metadata ([code]realm_min[/code], [code]has_cast_key[/code],
## and soft specificity [code]weight[/code]) from a story's start conditions.
func _story_start_profile(scond: Dictionary) -> Dictionary:
	var acc := {
		"realm_min": 0,
		"has_cast_key": false,
		"has_origin": false,
		"has_place_kind": false,
		"has_followup_gate": false,
	}
	if not scond.is_empty():
		_scan_story_start_cond(scond, acc, false)
	var w: float = 1.0
	if bool(acc["has_origin"]):
		w += 0.5
	if bool(acc["has_place_kind"]):
		w += 0.25
	if bool(acc["has_followup_gate"]):
		w += 0.5
	acc["weight"] = w
	return acc


func _scan_story_start_cond(cond: Dictionary, acc: Dictionary, in_any: bool) -> void:
	var ctype: String = str(cond.get("type", ""))
	match ctype:
		"all":
			for sub in Array(cond.get("items", [])):
				if sub is Dictionary:
					_scan_story_start_cond(sub as Dictionary, acc, in_any)
		"any":
			for sub in Array(cond.get("items", [])):
				if sub is Dictionary:
					_scan_story_start_cond(sub as Dictionary, acc, true)
		"not":
			return
		"realm_min":
			var scope_s: String = str(cond.get("scope", "root"))
			if not in_any and (scope_s == "root" or scope_s == "player"):
				var rv: int = _EventConditions._realm_idx(_gd, cond.get("value", 0))
				if rv > int(acc["realm_min"]):
					acc["realm_min"] = rv
		"cast_key":
			acc["has_cast_key"] = true
		"origin":
			acc["has_origin"] = true
		"place_kind":
			acc["has_place_kind"] = true
		"has_flag", "attitude_min", "tie_kind":
			acc["has_followup_gate"] = true


## Returns eligible hook-started story definitions in deterministic scheduling order:
## Tier 0 = [code]priority: true[/code] (preserved order), followed by [code]priority: false[/code]
## tiers ordered highest specificity/realm tier first with deterministic local-RNG weighted draws
## within multi-candidate tiers so later-indexed stories never starve without drawing from [param rng].
func _ordered_hook_story_candidates(
	hook_id: String,
	root: Character,
	rng: RandomNumberGenerator,
	now_season: int,
	payload: Dictionary,
	env: Dictionary
) -> Array:
	var buckets: Dictionary = _collect_eligible_hook_stories(hook_id, env)
	var ordered: Array = []
	for p_def in Array(buckets["priority"]):
		ordered.append(p_def)
	var normal_by_tier: Dictionary = Dictionary(buckets["normal_by_tier"])
	if normal_by_tier.is_empty():
		return ordered
	var tier_keys: Array = normal_by_tier.keys()
	tier_keys.sort()
	tier_keys.reverse()
	var local_rng: RandomNumberGenerator = null
	for tk in tier_keys:
		var tier_entries: Array = Array(normal_by_tier[tk])
		if tier_entries.size() == 1:
			ordered.append((tier_entries[0] as Dictionary)["def"])
			continue
		if local_rng == null:
			var w_meta: Dictionary = _db.peek_record("world", "w_meta")
			var world_seed_str: String = str(payload.get("world_seed", w_meta.get("seed", "")))
			var rng_tag: String = "%d:%d" % [rng.seed, rng.state] if rng != null else "0:0"
			var key: String = "hook_story:%s:%s:%d:%s:%s:%s" % [
				world_seed_str,
				rng_tag,
				now_season,
				str(root.location_id),
				hook_id,
				str(root.id),
			]
			local_rng = RngUtils.keyed_rng(key)
		var remaining: Array = tier_entries.duplicate()
		var weights: Array = []
		weights.resize(remaining.size())
		for i in remaining.size():
			weights[i] = float((remaining[i] as Dictionary)["weight"])
		while not remaining.is_empty():
			var pick_i: int = RngUtils.weighted_index(local_rng, weights)
			if pick_i < 0:
				pick_i = 0
			ordered.append((remaining[pick_i] as Dictionary)["def"])
			remaining.remove_at(pick_i)
			weights.remove_at(pick_i)
	return ordered


func _followup_other_id(fu: Dictionary) -> String:
	var scopes: Dictionary = Dictionary(fu.get("scopes", {}))
	var oid: String = str(scopes.get("other", ""))
	if oid == "":
		oid = str(fu.get("other_id", ""))
	if oid == "" and fu.get("bound_ids", null) is Dictionary:
		oid = str((fu.get("bound_ids") as Dictionary).get("other", ""))
	return oid


func _is_followup_other_dead(fu: Dictionary, t: Dictionary) -> bool:
	if bool(t.get("allow_dead_other", false)) or bool(fu.get("allow_dead_other", false)):
		return false
	var other_id: String = _followup_other_id(fu)
	if other_id == "":
		return false
	var other_rec: Dictionary = _db.peek_record("people", other_id)
	return other_rec.is_empty() or not bool(other_rec.get("alive", false))


func _check_hook_followups(
	hook_id: String, root: Character, _ctx: Dictionary, env: Dictionary, now_season: int, year: int, season: int
) -> Dictionary:
	var first_queued: Dictionary = {}
	for fu in _EventStore.followups_for(_db, root.id):
		if str(fu.get("hook", "")) != hook_id:
			continue
		var req_pl: String = str(fu.get("hook_place_id", ""))
		if req_pl != "" and req_pl != root.location_id:
			continue
		var t: Dictionary = _templates.get_template(str(fu.get("event_id", "")))
		if t.is_empty():
			_EventStore.remove_followup(_db, str(fu.id))
			continue
		if _is_followup_other_dead(fu, t):
			_EventStore.remove_followup(_db, str(fu.id))
			continue
		var cond: Dictionary = Dictionary(t.get("conditions", {}))
		if not cond.is_empty() and not _EventConditions.evaluate(cond, env, _gd, _db):
			continue
		var q_item := {
			"priority": PRIO_FOLLOWUP,
			"kind": "followup",
			"followup_id": str(fu.id),
			"event_id": str(fu.get("event_id", "")),
			"scheduled_at": int(fu.get("scheduled_at", now_season)),
			"year": year,
			"season": season,
		}
		_enqueue_item(q_item)
		if first_queued.is_empty():
			first_queued = q_item
	return first_queued


func _materialize_followup(
	fu: Dictionary,
	player: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	now_season: int,
	extras: Dictionary
) -> Dictionary:
	var t: Dictionary = _templates.get_template(str(fu.get("event_id", "")))
	if t.is_empty():
		return {}
	if _is_followup_other_dead(fu, t):
		return {}
	var ex: Dictionary = extras.duplicate(true)
	ex["chain_id"] = str(fu.get("chain_id", ""))
	ex["followup_of"] = str(fu.get("followup_of", ""))
	var other_id: String = _followup_other_id(fu)
	var ctx: Dictionary = _build_ctx(player, sheet, year, season, ex)
	ctx["chain_id"] = str(fu.get("chain_id", ""))
	ctx["followup_of"] = str(fu.get("followup_of", ""))
	var npc_id: String = other_id
	if npc_id == "":
		npc_id = _templates.bind_other_scope(t, ctx, rng, "")
		if npc_id == "!":
			return {}
	var other_rec: Dictionary = _db.peek_record("people", npc_id) if npc_id != "" else {}
	if _EventTemplateSource.template_offers_dao_lu(t) and not _templates.is_dao_lu_eligible_for_template(t, player, other_rec):
		return {}
	var env: Dictionary = _templates.env_from_ctx(ctx, other_rec)
	var raw_ev: Dictionary = _templates.fill_template(t, ctx, npc_id, rng)
	if raw_ev.is_empty():
		return {}
	raw_ev["chain_id"] = str(fu.get("chain_id", ""))
	raw_ev["followup_of"] = str(fu.get("followup_of", ""))
	raw_ev["story_instance_id"] = str(fu.get("story_instance_id", ""))
	var norm: Dictionary = _validator.normalize(
		raw_ev, ctx, rng, str(raw_ev.source), {"chain_id": str(fu.get("chain_id", "")), "env": env}
	)
	if not bool(norm.ok):
		return {}
	_copy_event_l10n_meta(norm.event, raw_ev)
	_attach_build_piece_effects(norm.event, raw_ev)
	if not is_event_dao_lu_eligible(norm.event, player):
		return {}
	_mark_player_event_fired(norm.event, player.id, now_season)
	return norm.event


func _materialize_story_stage(
	srec: Dictionary,
	event_id: String,
	player: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	now_season: int,
	extras: Dictionary
) -> Dictionary:
	var t: Dictionary = _templates.get_template(event_id)
	if t.is_empty():
		return {}
	var ctx: Dictionary = _build_ctx(player, sheet, year, season, extras)
	var scopes: Dictionary = Dictionary(srec.get("scopes", {}))
	var story_anchor_id: String = str(scopes.get("other", ""))
	var npc_id: String = story_anchor_id
	if _templates.has_explicit_npc_spec(t):
		var stage_npc_id: String = _templates.bind_other_scope(t, ctx, rng, story_anchor_id)
		if stage_npc_id == "!":
			return {}
		if stage_npc_id != "":
			npc_id = stage_npc_id
	elif npc_id == "":
		npc_id = _templates.bind_other_scope(t, ctx, rng, "")
		if npc_id == "!":
			return {}
	var anchor_rec: Dictionary = _db.peek_record("people", story_anchor_id) if story_anchor_id != "" else {}
	var npc_rec: Dictionary = _db.peek_record("people", npc_id) if npc_id != "" else {}
	if _EventTemplateSource.template_offers_dao_lu(t) and not _templates.is_dao_lu_eligible_for_template(t, player, npc_rec):
		return {}
	var env: Dictionary = _templates.env_from_ctx(ctx, anchor_rec if not anchor_rec.is_empty() else npc_rec, srec)
	if not npc_rec.is_empty():
		env["npc"] = npc_rec
	var raw_ev: Dictionary = _templates.fill_template(t, ctx, npc_id, rng, {}, srec, env)
	if raw_ev.is_empty():
		return {}
	var norm: Dictionary = _validator.normalize(
		raw_ev, ctx, rng, str(raw_ev.source), {"chain_id": str(srec.get("chain_id", "")), "env": env}
	)
	if not bool(norm.ok):
		return {}
	_copy_event_l10n_meta(norm.event, raw_ev)
	_attach_build_piece_effects(norm.event, raw_ev)
	if not is_event_dao_lu_eligible(norm.event, player):
		return {}
	_mark_player_event_fired(norm.event, player.id, now_season)
	return norm.event


static func _copy_event_l10n_meta(ev: Dictionary, raw_ev: Dictionary) -> void:
	if raw_ev.has("log_variant_idx") and int(raw_ev.get("log_variant_idx", -1)) >= 0:
		ev["log_variant_idx"] = int(raw_ev.get("log_variant_idx", -1))


## Opus GP-07 / Q5C & Codex #21: attaches player-only [code]build_piece[/code] reward effects from authored templates
## onto normalized player events without tripping [EventDataValidator], leaking into NPC mode, or exceeding
## [code]events_budgets.json[/code] [code]max_effects_per_outcome[/code].
func _attach_build_piece_effects(ev: Dictionary, raw_ev: Dictionary) -> void:
	if ev.is_empty() or _templates == null:
		return
	var tid: String = str(ev.get("template_id", raw_ev.get("template_id", "")))
	if tid == "":
		return
	var tpl: Dictionary = _templates.get_template(tid)
	if tpl.is_empty():
		return
	var tpl_choices: Array = Array(tpl.get("choices", []))
	if tpl_choices.is_empty():
		return
	var max_fx: int = int(_gd.budgets().get("max_effects_per_outcome", 3)) if _gd != null else 3
	if max_fx <= 0:
		return
	var ev_choices: Array = Array(ev.get("choices", []))
	for ci in ev_choices.size():
		if not (ev_choices[ci] is Dictionary):
			continue
		var ev_ch: Dictionary = ev_choices[ci] as Dictionary
		var orig_idx: int = int(ev_ch.get("orig_idx", ci))
		if orig_idx < 0 or orig_idx >= tpl_choices.size() or not (tpl_choices[orig_idx] is Dictionary):
			continue
		var tpl_ch: Dictionary = tpl_choices[orig_idx] as Dictionary
		for out_key in ["success", "failure"]:
			var tpl_out_v: Variant = tpl_ch.get(out_key, null)
			if not (tpl_out_v is Dictionary):
				continue
			var bp_v: Variant = (tpl_out_v as Dictionary).get("build_piece", null)
			if not (bp_v is Dictionary):
				continue
			var ev_out_v: Variant = ev_ch.get(out_key, null)
			if not (ev_out_v is Dictionary):
				continue
			var ev_out: Dictionary = ev_out_v as Dictionary
			var fxs: Array = Array(ev_out.get("effects", [])).duplicate()
			var already: bool = false
			for ex_fx in fxs:
				if ex_fx is Dictionary and str((ex_fx as Dictionary).get("type", "")) == "build_piece":
					already = true
					break
			if not already:
				if fxs.size() >= max_fx:
					last_warnings.append(
						"%s choice %d.%s: trimmed effects to fit build_piece within max_effects_per_outcome=%d"
						% [tid, orig_idx, out_key, max_fx]
					)
					fxs = fxs.slice(0, max_fx - 1)
				fxs.append(_EventResolver._normalize_build_piece_fx(bp_v as Dictionary))
				ev_out["effects"] = fxs


## Returns [param env] with [code]other[/code] rebound to the NPC the filled event resolved
## ([code]raw_ev.npc.id_resolved[/code]); the pre-binding env has an empty [code]other[/code], which
## would mis-evaluate [code]other[/code]-scoped show_conditions in normalize.
func _env_with_bound_npc(ctx: Dictionary, env: Dictionary, raw_ev: Dictionary) -> Dictionary:
	return _templates.env_for_filled(ctx, raw_ev, env)


func _pick_and_fill_from_pool(
	pool: Array,
	ctx: Dictionary,
	env: Dictionary,
	rng: RandomNumberGenerator,
	bound_npc_id: String,
	preweighted: Variant = null,
	npc_mode: bool = false
) -> Dictionary:
	var weighted: Array = []
	if preweighted is Array:
		weighted = (preweighted as Array) if npc_mode else (preweighted as Array).duplicate()
	else:
		for t in pool:
			var w: float = _EventConditions.effective_weight(t, env, _gd, _db)
			if w > 0.0:
				weighted.append({"rec": t, "weight": w})
	var tries: int = mini(maxi(weighted.size(), 1), 16)
	for _i in tries:
		if weighted.is_empty():
			return {}
		var entry: Dictionary = RngUtils.weighted_pick(rng, weighted)
		var chosen: Dictionary = entry.rec
		var npc_id: String
		if npc_mode and entry.has("meta"):
			var em: Dictionary = entry.meta as Dictionary
			npc_id = (
				"" if bool(em.npc_none) else _templates._bind_npc(em.npc_spec as Dictionary, ctx, rng, bound_npc_id)
			)
		else:
			npc_id = _templates.bind_other_scope(chosen, ctx, rng, bound_npc_id)
		if npc_id == "!":
			_erase_by_identity(weighted, entry)
			continue
		var fill_env: Dictionary = env
		var swapped_other: bool = false
		if npc_id != "":
			if npc_mode:
				env["other"] = _db.peek_record("people", npc_id)
				swapped_other = true
			else:
				fill_env = {}
		var filled: Dictionary = _templates.fill_template(chosen, ctx, npc_id, rng, {}, {}, fill_env, npc_mode)
		if swapped_other:
			env["other"] = {}
		if filled.is_empty():
			_erase_by_identity(weighted, entry)
			continue
		return filled
	return {}


static func _erase_by_identity(arr: Array, target: Dictionary) -> void:
	for i in arr.size():
		if is_same(arr[i], target):
			arr.remove_at(i)
			return


static func _ensure_co_duyen_cache(gd: GameData) -> void:
	var gid: int = gd.get_instance_id()
	if _cd_gd_id == gid:
		return
	_cd_gd_id = gid
	_cd_trait_plain = {}
	_cd_trait_talent = {}
	_cd_perk_val = {}
	var kind_set := {}
	if gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		var cat: Dictionary = NpcTraits.catalogue(gd)
		var f: Dictionary = cat.file
		for kind_name in NpcTraits.ALL_KINDS:
			if kind_name == "talent":
				for fam_v in Array(f.get("talent", [])):
					if not (fam_v is Dictionary):
						continue
					var fam: Dictionary = fam_v as Dictionary
					var fid: String = str(fam.get("id", ""))
					var tiers: Array = Array(fam.get("tiers", []))
					if fid == "" or tiers.is_empty():
						continue
					var vals := PackedFloat64Array()
					vals.resize(tiers.size())
					var any_nz: bool = false
					for ti in tiers.size():
						var td: Dictionary = tiers[ti]
						var s_val: float = 0.0
						var t_adds: Dictionary = Dictionary(td.get("talent", {}))
						if t_adds.has("co_duyen_pct"):
							s_val += float(t_adds["co_duyen_pct"])
						for row in Array(td.get("rows", [])):
							if (
								row is Dictionary
								and str((row as Dictionary).get("stat", "")) == "co_duyen_pct"
								and Array((row as Dictionary).get("scope", [])).is_empty()
							):
								s_val += float((row as Dictionary).get("value", 0.0))
						vals[ti] = s_val
						if not is_zero_approx(s_val):
							any_nz = true
					if any_nz:
						_cd_trait_talent[fid] = vals
				continue
			var nt_key: String = "calling" if kind_name == "callings" else str(kind_name)
			for t_v in Array(f.get(kind_name, [])):
				if not (t_v is Dictionary):
					continue
				var t: Dictionary = t_v as Dictionary
				var tid: String = str(t.get("id", ""))
				if tid == "":
					continue
				var sum_v: float = 0.0
				for blk in ["boon", "cost", "rows"]:
					if not t.has(blk):
						continue
					for row in Array(t[blk]):
						if (
							row is Dictionary
							and str((row as Dictionary).get("stat", "")) == "co_duyen_pct"
							and Array((row as Dictionary).get("scope", [])).is_empty()
						):
							sum_v += float((row as Dictionary).get("value", 0.0))
				if not is_zero_approx(sum_v):
					_cd_trait_plain[tid] = sum_v
					kind_set[nt_key] = true
	var pk_arr := PackedStringArray()
	for k in kind_set:
		pk_arr.append(str(k))
	_cd_plain_nt_keys = pk_arr
	if gd.registry != null and gd.registry.has_file("character_edges"):
		for pdef_v in ProgressionEdges.perks(gd):
			if not (pdef_v is Dictionary):
				continue
			var pdef: Dictionary = pdef_v as Dictionary
			var pid_k: String = str(pdef.get("id", ""))
			if pid_k == "":
				continue
			var psum: float = 0.0
			for fx in Array(pdef.get("effects", [])):
				if fx is Dictionary and str((fx as Dictionary).get("stat", "")) == "co_duyen_pct":
					psum += float((fx as Dictionary).get("value", 0.0))
			if not is_zero_approx(psum):
				_cd_perk_val[pid_k] = psum


## Allocation-free lightweight sum of an NPC's [code]co_duyen_pct[/code] from [NpcTraits]
static func npc_co_duyen_pct(gd: GameData, npc_rec: Dictionary) -> float:
	if gd == null or npc_rec.is_empty():
		return 0.0
	_ensure_co_duyen_cache(gd)
	var total: float = 0.0
	var nt_v: Variant = npc_rec.get("npc_traits", null)
	if nt_v is Dictionary and not (nt_v as Dictionary).is_empty():
		var nt: Dictionary = nt_v as Dictionary
		if not _cd_plain_nt_keys.is_empty():
			for nt_key in _cd_plain_nt_keys:
				if not nt.has(nt_key):
					continue
				var slot_v: Variant = nt[nt_key]
				if slot_v is String:
					if not (slot_v as String).is_empty():
						total += float(_cd_trait_plain.get(slot_v as String, 0.0))
				elif slot_v is Dictionary:
					var cid: String = str((slot_v as Dictionary).get("id", ""))
					if cid != "":
						total += float(_cd_trait_plain.get(cid, 0.0))
				elif slot_v is Array:
					for item in slot_v as Array:
						var iid: String = str((item as Dictionary).get("id", "")) if item is Dictionary else str(item)
						if iid != "":
							total += float(_cd_trait_plain.get(iid, 0.0))
		if not _cd_trait_talent.is_empty() and nt.has("talent"):
			var tal_v: Variant = nt["talent"]
			if tal_v is Array:
				for entry in tal_v as Array:
					if not (entry is Dictionary):
						continue
					var tid: String = str((entry as Dictionary).get("id", ""))
					var vals_v: Variant = _cd_trait_talent.get(tid, null)
					if vals_v is PackedFloat64Array:
						var vals: PackedFloat64Array = vals_v as PackedFloat64Array
						var idx: int = clampi(int((entry as Dictionary).get("tier", 1)), 1, vals.size()) - 1
						total += vals[idx]
	if not _cd_perk_val.is_empty() and npc_rec.has("perks"):
		var perks_v: Variant = npc_rec["perks"]
		if perks_v is Array:
			for pid in perks_v as Array:
				total += float(_cd_perk_val.get(str(pid), 0.0))
	return total


func _run_single_npc_event(
	npc_rec: Dictionary,
	pool_templates: Array,
	year: int,
	season: int,
	abs_season: int,
	game_seed: int,
	player_id: String,
	r_pick_opt: RandomNumberGenerator = null,
	met_set_opt: Variant = null,
	pacing_ctx: Dictionary = {},
	h_pick_pref: int = -1,
	pick_suf_bytes: PackedByteArray = PackedByteArray(),
	known_use_bucket: bool = false,
	w_unit_opt: float = -1.0,
	kv_base_opt: float = -1.0,
	kv_per_pt_opt: float = 0.0,
	pre_pick_seed: int = -1,
	pre_filter: Array = [],
	places_tbl_opt: Dictionary = {},
	sects_tbl_opt: Dictionary = {},
	ppl_tbl_opt: Dictionary = {},
	pf_seq_ok: bool = false,
	pid_opt: String = ""
) -> Dictionary:
	var pid: String = pid_opt
	if pid == "":
		var pid_v: Variant = npc_rec["id"]
		pid = pid_v as String if pid_v is String else str(pid_v)
	var loc_v: Variant = npc_rec.get("location_id")
	var place_id: String = loc_v as String if loc_v is String else ("" if loc_v == null else str(loc_v))
	var pl_v: Variant = (places_tbl_opt.get(place_id) if not places_tbl_opt.is_empty() else _db.peek_record("places", place_id)) if place_id != "" else null
	var place: Dictionary = pl_v as Dictionary if pl_v is Dictionary else {}
	var sec_v: Variant = npc_rec.get("sect_id")
	var sect_id: String = sec_v as String if sec_v is String else ("" if sec_v == null else str(sec_v))
	var sc_v: Variant = (sects_tbl_opt.get(sect_id) if not sects_tbl_opt.is_empty() else _db.peek_record("sects", sect_id)) if sect_id != "" else null
	var sect: Dictionary = sc_v as Dictionary if sc_v is Dictionary else {}
	var realm_idx: int = int(npc_rec.get("realm_index", 0))
	var has_pctx: bool = not pacing_ctx.is_empty()
	var use_bucket: bool = true if known_use_bucket else is_same(pool_templates, _templates.npc_capable_templates())
	var use_pre_batch: bool = (
		use_bucket and has_pctx and not pre_filter.is_empty()
		and float(npc_rec.get("tam_ma", 0.0)) == float(pre_filter[1])
	)
	var ptype: String = ""; var pkind: String = ""; var pt_ready: bool = false
	var bpack: Dictionary = {}; var cand_meta: Array = []; var need_cd_pct: bool = true; var needs_env: bool = true
	if use_bucket:
		if use_pre_batch and pf_seq_ok and pre_filter[0] is Dictionary:
			bpack = pre_filter[0] as Dictionary
		else:
			var pt_v: Variant = place.get("type"); ptype = pt_v as String if pt_v is String else ("" if pt_v == null else str(pt_v))
			var pk_v: Variant = place.get("kind")
			pkind = pk_v as String if (pk_v is String and not (pk_v as String).is_empty()) else _EventConditions.place_kind_of(place, _gd)
			pt_ready = true
			bpack = _templates.npc_capable_bucket_meta(pkind, ptype, sect_id != "", realm_idx, known_use_bucket)
			if use_pre_batch and not is_same(bpack, pre_filter[0]):
				use_pre_batch = false
		cand_meta = bpack["items"] as Array
		if cand_meta.is_empty(): return {"ok": false}
		need_cd_pct = bool(bpack["has_co_duyen"]); needs_env = bool(bpack["needs_env"])
	elif pool_templates.is_empty(): return {"ok": false}
	var p_fw: Dictionary = pacing_ctx["fired_world"] as Dictionary if has_pctx else {}
	var p_fl: Dictionary = pacing_ctx["fired_life"] as Dictionary if has_pctx else {}
	var p_lf: Dictionary = pacing_ctx["last_fired"] as Dictionary if has_pctx else {}
	var w_unit: float = w_unit_opt
	if use_bucket and w_unit < 0.0:
		var wb: Vector2 = _EventConditions.weight_bounds(_gd)
		w_unit = clampf(1.0, wb.x, wb.y)
	var nat_fres: Dictionary = {}
	var used_native_filter: bool = false
	if use_pre_batch:
		used_native_filter = true
		if int(pre_filter[4]) == int(pre_filter[5]): return {"ok": false}
	elif use_bucket and has_pctx and WorldSimBackend.has_event_prefilter_kernels():
		_WorldSimBackendExt.ensure_bpack_packed(bpack, cand_meta)
		var ck_m: int = int(bpack["_p_ck_mask"])
		var hw_i: int = (1 if _EventConditions.has_cast_field(npc_rec, "wants", _gd) else 0) if (ck_m & 1) != 0 else -1
		var hs_i: int = (1 if _EventConditions.has_cast_field(npc_rec, "secret", _gd) else 0) if (ck_m & 2) != 0 else -1
		var fp: Dictionary = _npc_filter_params
		fp["pid"] = pid; fp["abs_season"] = abs_season; fp["npc_tm"] = float(npc_rec.get("tam_ma", 0.0))
		fp["has_want"] = hw_i; fp["has_secret"] = hs_i; fp["w_unit"] = w_unit
		fp["p_fw"] = p_fw; fp["p_fl"] = p_fl; fp["p_lf"] = p_lf
		fp["tids"] = bpack["_p_tids"]; fp["flags"] = bpack["_p_flags"]; fp["cds"] = bpack["_p_cds"]
		fp["req_tm"] = bpack["_p_rtm"]; fp["cond_kind"] = bpack["_p_ck"]; fp["w_base"] = bpack["_p_wb"]
		nat_fres = WorldSimBackend.event_filter_cand_meta(fp)
		if not nat_fres.is_empty() and nat_fres.has("idxs"):
			used_native_filter = true
			if (nat_fres["idxs"] as PackedInt32Array).is_empty(): return {"ok": false}
	if _db.has_dirty_purses(): _db.sync_purse(pid)
	var cd_pct: float = npc_co_duyen_pct(_gd, npc_rec) if need_cd_pct else 0.0
	var env: Dictionary = {}
	if needs_env:
		var biome_v: String = str(place.get("biome", ""))
		if biome_v == "" and place.has("qi") and place.qi is Dictionary:
			biome_v = str((place.qi as Dictionary).get("part_biome", ""))
		env = _npc_env_scratch
		if env.is_empty():
			env = {
				"root": npc_rec, "other": {}, "place": place, "sect": sect, "story": {},
				"now_season": abs_season, "year": year, "season": season, "edge": false,
				"co_duyen_left": 0, "co_duyen_pct": cd_pct, "biome": biome_v, "travel_mode": "",
				"extra": {"at_bottleneck": false, "talisman_used": bool(npc_rec.get("talisman_used", false)), "has_insight": bool(npc_rec.get("has_insight", false))},
			}
			_npc_env_scratch = env
		else:
			env["root"] = npc_rec; env["other"] = {}; env["place"] = place; env["sect"] = sect
			env["now_season"] = abs_season; env["year"] = year; env["season"] = season
			env["co_duyen_pct"] = cd_pct; env["biome"] = biome_v
			var env_ex: Dictionary = env["extra"]
			env_ex["talisman_used"] = bool(npc_rec.get("talisman_used", false)); env_ex["has_insight"] = bool(npc_rec.get("has_insight", false))
	var w_metas: Array = _npc_w_metas; var w_vals: Array = _npc_w_vals
	var fast_pf_fi: int = -3; var f_idxs_ref := PackedInt32Array(); var f_ws_ref := PackedFloat64Array(); var f_s0: int = 0; var f_s1: int = 0
	var weighted: Array = []
	var r_pick: RandomNumberGenerator = r_pick_opt if r_pick_opt != null else RandomNumberGenerator.new()
	if pre_pick_seed >= 0: r_pick.seed = pre_pick_seed
	elif h_pick_pref >= 0 and not pick_suf_bytes.is_empty(): r_pick.seed = RngUtils.stable_hash_bytes(RngUtils.stable_hash_continue(h_pick_pref, pid), pick_suf_bytes)
	else: r_pick.seed = RngUtils.stable_hash("npc_pick:%d:%s:%d" % [game_seed, pid, abs_season])
	if use_bucket and used_native_filter:
		var f_idxs: PackedInt32Array = pre_filter[2] as PackedInt32Array if use_pre_batch else nat_fres["idxs"] as PackedInt32Array
		var f_ws: PackedFloat64Array = pre_filter[3] as PackedFloat64Array if use_pre_batch else nat_fres["weights"] as PackedFloat64Array
		var s0: int = int(pre_filter[4]) if use_pre_batch else 0
		var s1: int = int(pre_filter[5]) if use_pre_batch else f_idxs.size()
		var fw_dirty: bool = use_pre_batch and p_fw.size() != int(pre_filter[6])
		if not fw_dirty:
			fast_pf_fi = _NpcEventFastPath.pick_prefiltered_fast(f_ws, s0, s1, r_pick)
			if fast_pf_fi == -1: return {"ok": false}
			if fast_pf_fi >= 0:
				f_idxs_ref = f_idxs; f_ws_ref = f_ws; f_s0 = s0; f_s1 = s1
		if fast_pf_fi < 0:
			w_metas.clear(); w_vals.clear()
			for fi in range(s0, s1):
				var m: Dictionary = cand_meta[f_idxs[fi]] as Dictionary
				if fw_dirty and bool(m.once_world) and bool(p_fw.get(m.id as String, false)): continue
				var fw_v: float = f_ws[fi]
				if fw_v < 0.0:
					if int(m.cond_kind) == 3 and not _EventConditions.evaluate(m.cond as Dictionary, env, _gd, _db): continue
					fw_v = _EventConditions.effective_weight(m.rec as Dictionary, env, _gd, _db)
				if fw_v > 0.0: w_metas.append(m); w_vals.append(fw_v)
			if w_metas.is_empty(): return {"ok": false}
	elif use_bucket:
		w_metas.clear(); w_vals.clear()
		var nat_cand: Dictionary = WorldSimBackend.filter_npc_event_candidates(
			cand_meta, pid, abs_season, float(npc_rec.get("tam_ma", 0.0)), w_unit, has_pctx, p_fw, p_fl, p_lf
		)
		if not nat_cand.is_empty():
			if not bool(nat_cand["has_complex"]):
				w_metas = nat_cand["w_metas"] as Array
				w_vals = nat_cand["w_vals"] as Array
			else:
				var k_idxs: PackedInt32Array = nat_cand["kept_idx"] as PackedInt32Array
				var f_ws: PackedFloat64Array = nat_cand["fast_w"] as PackedFloat64Array
				for ci in k_idxs.size():
					var m: Dictionary = cand_meta[k_idxs[ci]] as Dictionary
					var fw_v: float = f_ws[ci]
					if fw_v >= 0.0:
						w_metas.append(m)
						w_vals.append(fw_v)
						continue
					var ck_i: int = int(m.cond_kind)
					if ck_i == 1:
						if _EventConditions.has_cast_field(npc_rec, "wants", _gd) != bool(m.cond_want):
							continue
					elif ck_i == 2:
						if _EventConditions.has_cast_field(npc_rec, "secret", _gd) != bool(m.cond_want):
							continue
					elif ck_i == 3:
						if not _EventConditions.evaluate(m.cond as Dictionary, env, _gd, _db):
							continue
					var w: float
					if not bool(m.has_wmods) and not bool(m.is_co_duyen):
						var wb_v: float = float(m.w_base)
						w = (wb_v * w_unit) if wb_v > 0.0 else 0.0
					else:
						w = _EventConditions.effective_weight(m.rec as Dictionary, env, _gd, _db)
					if w > 0.0:
						w_metas.append(m)
						w_vals.append(w)
		else:
			var pid_pipe_fb: String = pid + "|"
			var npc_tm: float = -1.0
			for m_v in cand_meta:
				var m: Dictionary = m_v as Dictionary
				var t: Dictionary = m.rec as Dictionary
				if has_pctx:
					var tid_m: String = m.id as String
					if tid_m != "":
						if bool(m.once_world) and bool(p_fw.get(tid_m, false)):
							continue
						var need_l: bool = bool(m.once_life)
						var cd_m: int = int(m.cd)
						if need_l or cd_m > 0:
							var rk_m: String = pid_pipe_fb + tid_m
							if need_l and bool(p_fl.get(rk_m, false)):
								continue
							if cd_m > 0:
								var lf_v: Variant = p_lf.get(rk_m)
								if lf_v != null and (abs_season - int(lf_v)) < cd_m:
									continue
				else:
					if not _EventStore.can_fire_pacing(_db, _gd, t, pid, abs_season, false, pacing_ctx):
						continue
				var req_tm: float = float(m.req_tam_ma)
				if req_tm >= 0.0:
					if npc_tm < 0.0:
						npc_tm = float(npc_rec.get("tam_ma", 0.0))
					if req_tm > npc_tm:
						continue
				var ck_i: int = int(m.cond_kind)
				if ck_i == 1:
					if _EventConditions.has_cast_field(npc_rec, "wants", _gd) != bool(m.cond_want):
						continue
				elif ck_i == 2:
					if _EventConditions.has_cast_field(npc_rec, "secret", _gd) != bool(m.cond_want):
						continue
				elif ck_i == 3:
					if not _EventConditions.evaluate(m.cond as Dictionary, env, _gd, _db):
						continue
				var w: float
				if not bool(m.has_wmods) and not bool(m.is_co_duyen):
					var wb_v: float = float(m.w_base)
					w = (wb_v * w_unit) if wb_v > 0.0 else 0.0
				else:
					w = _EventConditions.effective_weight(t, env, _gd, _db)
				if w > 0.0:
					w_metas.append(m)
					w_vals.append(w)
		if w_metas.is_empty():
			return {"ok": false}
	else:
		var tmp_ctx := {
			"year": year,
			"season": season,
			"now_season": abs_season,
			"edge": false,
			"co_duyen_left": 0,
			"co_duyen_pct": cd_pct,
			"player":
			{"id": pid, "realm_index": realm_idx, "at_bottleneck": false, "tam_ma": float(npc_rec.get("tam_ma", 0.0))},
			"place": {"id": place_id, "type": ptype},
			"sect": {"id": sect_id},
		}
		for t in pool_templates:
			if not _EventStore.can_fire_pacing(_db, _gd, t, pid, abs_season, false, pacing_ctx):
				continue
			var w2: float = _templates.eligible_weight(t, tmp_ctx, env, ptype, pkind)
			if w2 > 0.0:
				weighted.append({"rec": t, "weight": w2})
		if weighted.is_empty():
			return {"ok": false}
	var rb: Dictionary
	if _npc_rb_scratch.has(realm_idx):
		rb = _npc_rb_scratch[realm_idx]
	else:
		var base_rb: Dictionary = _gd.realm_budget(realm_idx)
		rb = base_rb.duplicate()
		_npc_rb_scratch[realm_idx] = rb
		_npc_rb_base_lt[realm_idx] = float(base_rb.get("linh_thach_max", 80))
		_npc_rb_base_tv[realm_idx] = float(base_rb.get("tu_vi_pct_max", 0.5)) * 100.0
	var tp_v: Variant = npc_rec.get("thien_phu", null)
	var kv: float = float((tp_v as Dictionary).get("khi_van", 50.0)) if tp_v is Dictionary else 50.0
	var c_kv: float = (
		(kv_base_opt + kv_per_pt_opt * kv) if kv_base_opt >= 0.0 else _EventBudget.fortune_multiplier(_gd, kv)
	)
	rb["ceiling"] = c_kv
	rb["linh_thach_max"] = int(float(_npc_rb_base_lt[realm_idx]) * c_kv)
	rb["tu_vi_max"] = int(float(_npc_rb_base_tv[realm_idx]) * c_kv)
	var nm_v: Variant = npc_rec.get("name"); var pl_nm_v: Variant = place.get("name"); var sc_nm_v: Variant = sect.get("name")
	var npc_name_s: String = nm_v as String if nm_v is String else (pid if nm_v == null else str(nm_v))
	var place_name_s: String = pl_nm_v as String if pl_nm_v is String else ("" if pl_nm_v == null else str(pl_nm_v))
	var sect_name_s: String = sc_nm_v as String if sc_nm_v is String else ("" if sc_nm_v == null else str(sc_nm_v))
	var ctx: Dictionary = _npc_ctx_scratch; var ctx_full: bool = false
	if ctx.is_empty():
		ctx = {
			"year": year, "season": season, "now_season": abs_season, "language": "vi",
			"edge": false, "co_duyen_left": 0, "co_duyen_pct": cd_pct,
			"player": {"id": pid, "name": npc_name_s, "realm_index": realm_idx, "stage": 0, "at_bottleneck": false, "tam_ma": 0.0, "linh_thach": 0.0},
			"place": {"id": place_id, "name": place_name_s, "type": ptype, "danger": 1, "region_id": ""},
			"sect": {"id": sect_id, "name": sect_name_s, "alignment": ""},
			"budget": rb,
		}
		_npc_ctx_scratch = ctx
	else:
		ctx["year"] = year; ctx["season"] = season; ctx["now_season"] = abs_season
		ctx["co_duyen_pct"] = cd_pct; ctx["budget"] = rb
		var c_pl: Dictionary = ctx["player"]; c_pl["id"] = pid; c_pl["name"] = npc_name_s; c_pl["realm_index"] = realm_idx
		var c_loc: Dictionary = ctx["place"]; c_loc["id"] = place_id; c_loc["name"] = place_name_s
		var c_sec: Dictionary = ctx["sect"]; c_sec["id"] = sect_id; c_sec["name"] = sect_name_s
	var raw_ev: Dictionary = {}; var chosen_tpl: Dictionary = {}; var ev: Dictionary = {}
	if use_bucket:
		var tries: int = 16; var step_i: int = 0
		while step_i < tries:
			var em: Dictionary; var wi: int = -1
			if step_i == 0 and fast_pf_fi >= 0:
				em = cand_meta[f_idxs_ref[fast_pf_fi]] as Dictionary
			else:
				if step_i == 0: tries = mini(maxi(w_metas.size(), 1), 16)
				if w_metas.is_empty(): break
				wi = RngUtils.weighted_index(r_pick, w_vals)
				if wi < 0: break
				em = w_metas[wi] as Dictionary
			var npc_id: String = "" if bool(em.npc_none) else _templates._bind_npc(em.npc_spec as Dictionary, ctx, r_pick, "")
			if npc_id != "!":
				var tpl_rec: Dictionary = em.rec as Dictionary
				ev = _NpcEventFastPath.try_build_npc_event(tpl_rec, ctx, npc_id, r_pick, _gd, _db, ppl_tbl_opt)
				if not ev.is_empty(): chosen_tpl = tpl_rec; break
				if not ctx_full:
					if not pt_ready:
						var pt_f: Variant = place.get("type"); ptype = pt_f as String if pt_f is String else ("" if pt_f == null else str(pt_f)); pt_ready = true
					var c_pl2: Dictionary = ctx["player"]; c_pl2["stage"] = int(npc_rec.get("stage", 0)); c_pl2["tam_ma"] = float(npc_rec.get("tam_ma", 0.0)); c_pl2["linh_thach"] = float(npc_rec.get("linh_thach", 0.0))
					var c_loc2: Dictionary = ctx["place"]; c_loc2["type"] = ptype; c_loc2["danger"] = int(place.get("danger", 1)); c_loc2["region_id"] = str(place.get("region_id", ""))
					(ctx["sect"] as Dictionary)["alignment"] = str(sect.get("alignment", "")); ctx_full = true
				var swapped_other: bool = false
				if needs_env and npc_id != "":
					env["other"] = _db.peek_record("people", npc_id); swapped_other = true
				var filled: Dictionary = _templates.fill_template(tpl_rec, ctx, npc_id, r_pick, {}, {}, env, true)
				if swapped_other: env["other"] = {}
				if not filled.is_empty(): raw_ev = filled; chosen_tpl = tpl_rec; break
			if step_i == 0 and fast_pf_fi >= 0:
				w_metas.clear(); w_vals.clear()
				for fi in range(f_s0, f_s1):
					if fi != fast_pf_fi and f_ws_ref[fi] > 0.0: w_metas.append(cand_meta[f_idxs_ref[fi]]); w_vals.append(f_ws_ref[fi])
				tries = mini(maxi(w_metas.size() + 1, 1), 16)
			elif wi >= 0:
				w_metas.remove_at(wi); w_vals.remove_at(wi)
			step_i += 1
	else:
		if not pt_ready:
			var pt_u: Variant = place.get("type"); ptype = pt_u as String if pt_u is String else ("" if pt_u == null else str(pt_u))
		var c_pl3: Dictionary = ctx["player"]; c_pl3["stage"] = int(npc_rec.get("stage", 0)); c_pl3["tam_ma"] = float(npc_rec.get("tam_ma", 0.0)); c_pl3["linh_thach"] = float(npc_rec.get("linh_thach", 0.0))
		var c_loc3: Dictionary = ctx["place"]; c_loc3["type"] = ptype; c_loc3["danger"] = int(place.get("danger", 1)); c_loc3["region_id"] = str(place.get("region_id", ""))
		(ctx["sect"] as Dictionary)["alignment"] = str(sect.get("alignment", ""))
		raw_ev = _pick_and_fill_from_pool([], ctx, env, r_pick, "", weighted, true)
	if ev.is_empty():
		if raw_ev.is_empty(): return {"ok": false}
		ev = _NpcEventFastPath.try_normalize_npc_event(raw_ev, chosen_tpl, ctx, _gd, _db, str(raw_ev.source)) if not chosen_tpl.is_empty() else {}
		if ev.is_empty():
			var norm: Dictionary = _validator.normalize(raw_ev, ctx, r_pick, str(raw_ev.source), {"env": env, "npc_mode": true} if needs_env else _NPC_NORM_OPTS_NO_ENV)
			if not bool(norm.ok): return {"ok": false}
			ev = norm.event
	if has_pctx:
		var ev_tid_v: Variant = ev.get("template_id")
		var ev_tid: String = ev_tid_v as String if ev_tid_v is String else ("" if ev_tid_v == null else str(ev_tid_v))
		if ev_tid != "":
			var rk_f: String = pid + "|" + ev_tid
			p_lf[rk_f] = abs_season
			if bool(ev.get("once_per_life", false)):
				p_fl[rk_f] = true
			if bool(ev.get("once_per_world", false)):
				p_fw[ev_tid] = true
	else:
		_EventStore.mark_fired(
			_db,
			str(ev.get("template_id", "")),
			pid,
			abs_season,
			bool(ev.get("once_per_life", false)),
			bool(ev.get("once_per_world", false)),
			pacing_ctx
		)
	return _resolver.resolve_npc(npc_rec, ev, year, season, game_seed, ratings, player_id, met_set_opt)


func _build_ctx(c: Character, sheet: StatSheet, year: int, season: int, extras: Dictionary) -> Dictionary:
	var ctx: Dictionary = EventContext.build(c, _gd, _db, sheet, year, season, "vi", extras)
	if extras.has("biome"):
		ctx["biome"] = str(extras.biome)
	if extras.has("travel_mode"):
		ctx["travel_mode"] = str(extras.travel_mode)
	if extras.has("bound_npc_id"):
		ctx["bound_npc_id"] = str(extras.bound_npc_id)
	if extras.has("subject_other_id"):
		ctx["subject_other_id"] = str(extras.subject_other_id)
	return ctx


func _mark_player_event_fired(ev: Dictionary, root_id: String, now_season: int) -> void:
	var tid: String = str(ev.get("template_id", ""))
	if tid != "":
		_EventStore.mark_fired(
			_db, tid, root_id, now_season, bool(ev.get("once_per_life", false)), bool(ev.get("once_per_world", false))
		)
	_EventStore.increment_season_events(_db, now_season)


func _resolve_story_scopes(st_def: Dictionary, overrides: Dictionary, root_rec: Dictionary) -> Dictionary:
	var out: Dictionary = overrides.duplicate(true)
	var def_scopes: Dictionary = Dictionary(st_def.get("scopes", {}))
	for sk in def_scopes:
		if out.has(str(sk)):
			continue
		var spec: Variant = def_scopes[sk]
		if not (spec is Dictionary):
			out[str(sk)] = str(spec)
			continue
		var sd: Dictionary = spec as Dictionary
		var mode: String = str(sd.get("mode", ""))
		match mode:
			"cast_key":
				var ck: String = str(sd.get("key", ""))
				var cp: Dictionary = _EventConditions._person_by_cast_key(_db, ck)
				if not cp.is_empty():
					out[str(sk)] = str(cp.id)
			"named_key":
				var skey: String = str(sd.get("key", ""))
				for s in _db.all("sects"):
					if str(s.get("key", "")) == skey:
						out[str(sk)] = str(s.id)
						break
			"named_continent_id":
				var cid: int = int(sd.get("id", -1))
				for pl in _db.all("places"):
					if int(pl.get("continent_id", -999)) == cid:
						out[str(sk)] = str(pl.id)
						break
			"current":
				out[str(sk)] = str(root_rec.get("location_id", ""))
			"root_sect":
				out[str(sk)] = str(root_rec.get("sect_id", ""))
	return out


static func _stage_def(st_def: Dictionary, stage_id: String) -> Dictionary:
	for stg in Array(st_def.get("stages", [])):
		if stg is Dictionary and str((stg as Dictionary).get("id", "")) == stage_id:
			return stg as Dictionary
	return {}


func _enqueue_item(item: Dictionary) -> void:
	var q: Array = _EventStore.get_queue(_db)
	# Avoid duplicating identical followup, story stage, or hook entry already queued
	var f_id: String = str(item.get("followup_id", ""))
	var st_id: String = str(item.get("story_instance_id", ""))
	var kind: String = str(item.get("kind", ""))
	for ex in q:
		if f_id != "" and str(ex.get("followup_id", "")) == f_id:
			return
		if (
			st_id != ""
			and str(ex.get("story_instance_id", "")) == st_id
			and str(ex.get("event_id", "")) == str(item.get("event_id", ""))
		):
			return
		if kind == "hook" and str(ex.get("kind", "")) == "hook":
			if (
				str(ex.get("hook_id", "")) == str(item.get("hook_id", ""))
				and str(ex.get("event_id", "")) == str(item.get("event_id", ""))
			):
				var p1: Dictionary = Dictionary(ex.get("payload", {}))
				var p2: Dictionary = Dictionary(item.get("payload", {}))
				if (
					str(p1.get("secret_realm_phase", "")) == str(p2.get("secret_realm_phase", ""))
					and str(p1.get("secret_realm_id", "")) == str(p2.get("secret_realm_id", ""))
					and str(p1.get("subject_other_id", "")) == str(p2.get("subject_other_id", ""))
				):
					return
	q.append(item)
	q.sort_custom(_queue_less)
	_EventStore.set_queue(_db, q)


static func _queue_less(a: Dictionary, b: Dictionary) -> bool:
	var pa: int = int(a.get("priority", 99))
	var pb: int = int(b.get("priority", 99))
	if pa != pb:
		return pa < pb
	var sa: int = int(a.get("scheduled_at", 0))
	var sb: int = int(b.get("scheduled_at", 0))
	if sa != sb:
		return sa < sb
	return str(a.get("event_id", "")) < str(b.get("event_id", ""))


func _abs_season(year: int, season: int, extras: Dictionary) -> int:
	if extras.has("now_season"):
		return int(extras.now_season)
	var spy: int = int(_gd.cultivation_rules().get("seasons_per_year", 4))
	return year * spy + season


static func _safe_extras(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		var v: Variant = d[k]
		if typeof(v) in [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING, TYPE_ARRAY, TYPE_DICTIONARY]:
			out[str(k)] = v
	return out


func _cb_start_story(
	story_id: String, root_id: String, scopes: Dictionary, year: int, season: int, c: Character, sheet: StatSheet
) -> Dictionary:
	return start_story(story_id, root_id, scopes, year, season, false, -1, c, sheet)


func _cb_advance_story(story_instance_id: String, next_stage: String, year: int, season: int) -> Dictionary:
	return advance_story(story_instance_id, next_stage, year, season)


func _cb_end_story(story_instance_id: String, status: String, year: int, season: int, write_log: bool) -> Dictionary:
	return end_story(story_instance_id, status, year, season, write_log)
