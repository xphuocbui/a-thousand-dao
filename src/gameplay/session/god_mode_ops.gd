class_name GodModeOps
extends RefCounted
## Headless sandbox deity intervention kernel (`ADR-0017` Decision 2, Story 2.1).
##
## Invoked exclusively through `GameSession.god_mode_op(op, params)` (ADR-0006).
## Enforces explicit `sandbox_latched` consent, `expected_state_revision` staleness checks,
## `pending_blocker()` guards in `POSSESSED_SANDBOX`, mandatory pre-write `WorldDB.sync_purse()` /
## `sync_age()` flushes, zero `session.rng` draws (domain-prefixed `RngUtils.stable_hash` streams),
## `MoneyLedger` delta intervention conservation windows (`|gap_w| < 1e-5`), immediate `TieTick.run()`
## after between-tick NPC deaths, and `intervention_id`/`cause_ref`/`divine_touched` audit ripples.

const OBSERVER_STATE_ID := "w_observer_state"
const MODE_POSSESSED_SANDBOX := "POSSESSED_SANDBOX"
const DEFAULT_MAX_STONES: int = 1000000
const DEFAULT_QI_MIN: float = 0.25
const DEFAULT_QI_MAX: float = 5.0
const DEFAULT_QI_DEFAULT: float = 1.0
const DEFAULT_LIFESPAN_MIN: float = -500.0
const DEFAULT_LIFESPAN_MAX: float = 2000.0
const DEFAULT_LIFESPAN_FLOOR: float = 1.0
const DEFAULT_MAX_NPC_ITEMS: int = 64
const DEFAULT_INTERVENTION_LOG_CAP: int = 128
const DEFAULT_REPLAY_RING_CAP: int = 32
const DEFAULT_MAX_GOD_CREATED: int = 32
const DEFAULT_MAX_UNOWNED_MAP_RELICS: int = 64
const DEFAULT_BLOODLINE_CULT_CAP: float = 0.08
const DEFAULT_BLOODLINE_BT_CAP: float = 0.03
const DEFAULT_BLOODLINE_RENOWN_BONUS: float = 25.0
const DEFAULT_FOUND_SECT_TREASURY: float = 50000.0

const _SUPPORTED_OPS: PackedStringArray = [
	# Sculpt NPC (10)
	"grant_stones",
	"drain_stones",
	"spawn_item",
	"transfer_artifact",
	"advance_realm",
	"grant_technique",
	"restore_vitality",
	"adjust_lifespan",
	"edit_trait",
	"trigger_tribulation",
	# Weave Fate (5)
	"trigger_event",
	"trigger_arc",
	"edit_tie",
	"relocate_npc",
	"force_duel",
	# World & Sects (4)
	"trigger_world_cycle",
	"shift_land_qi",
	"edit_sect_politics",
	"edit_sect_treasury",
	# Rules & Creative Forge (6 — Grand-Sim v2, ADR-0017 Addendum)
	"set_storyteller_rules",
	"create_cultivator",
	"drop_relic_lure",
	"found_sect",
	"shatter_sect",
	"bless_bloodline",
]

const _SUPPORTED_STORY_SEEDS: PackedStringArray = [
	"anoint_underdog",
	"spark_great_war",
	"awaken_rival_prodigies",
	"ancient_relic_awakening",
	"heavenly_tribulation_storm",
	"spark_coalition",
	"rise_of_new_dynasty",
	"shatter_the_hegemon",
	"relic_bloodbath",
	"age_of_cataclysm",
]

const _VALID_TIE_KINDS: PackedStringArray = [
	"dao_lu",
	"ket_nghia",
	"su_do",
	"feud",
	"enmity",
	"rival",
	"friend",
	"clear",
]

const _VALID_CYCLE_IDS: PackedStringArray = [
	"secret_realm",
	"beast_tide",
	"demonic_incursion",
	"grand_gathering",
	"grand_auction",
	"sect_tournament",
	"prodigy_wave",
]

const _VALID_SECT_POLITICS_ACTIONS: PackedStringArray = [
	"set_relation",
	"force_succession",
	"force_rebellion",
	"set_vassal_loyalty",
]

const _VALID_SECT_RELATIONS: PackedStringArray = [
	"war",
	"peace",
	"pact",
	"feud",
	"truce",
]

const _NPC_AGENCY_SCRIPT_PATH := "res://src/gameplay/world/npc_agency_engine.gd"
const _NpcArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _NpcAgencyEngine := preload("res://src/gameplay/world/npc_agency_engine.gd")
const _MarketAuctionsPool := preload("res://src/gameplay/economy/market_auctions_pool.gd")


## Returns all 25 supported sandbox deity operation identifiers.
static func supported_ops() -> PackedStringArray:
	return _SUPPORTED_OPS.duplicate()


## Returns all 10 supported curated Story Seed identifiers.
static func supported_story_seeds() -> PackedStringArray:
	return _SUPPORTED_STORY_SEEDS.duplicate()


## Pure read-only pre-commit preview of operation [param op] with [param params] on [param s].
## Performs ZERO mutations to `WorldDB`, `Character`, `MoneyLedger`, `session.rng`,
## `state_revision`, or `sandbox_latched`.
static func preview(s: GameSession, op: String, params: Dictionary = {}) -> Dictionary:
	if s == null or s.db == null:
		return _err("no_session", "No active session.")
	var op_id: String = op.strip_edges()
	if not _SUPPORTED_OPS.has(op_id):
		return _err("unsupported_op", "Unsupported divine operation '%s'." % op, {"op": op})
	match op_id:
		"grant_stones", "drain_stones":
			return _preview_stones(s, op_id, params)
		"spawn_item":
			return _preview_spawn_item(s, params)
		"transfer_artifact":
			return _preview_transfer_artifact(s, params)
		"advance_realm":
			return _preview_advance_realm(s, params)
		"grant_technique":
			return _preview_grant_technique(s, params)
		"restore_vitality":
			return _preview_restore_vitality(s, params)
		"adjust_lifespan":
			return _preview_adjust_lifespan(s, params)
		"edit_trait":
			return _preview_edit_trait(s, params)
		"trigger_tribulation":
			return _preview_trigger_tribulation(s, params)
		"trigger_event":
			return _preview_trigger_event(s, params)
		"trigger_arc":
			return _preview_trigger_arc(s, params)
		"edit_tie":
			return _preview_edit_tie(s, params)
		"relocate_npc":
			return _preview_relocate_npc(s, params)
		"force_duel":
			return _preview_force_duel(s, params)
		"trigger_world_cycle":
			return _preview_trigger_world_cycle(s, params)
		"shift_land_qi":
			return _preview_shift_land_qi(s, params)
		"edit_sect_politics":
			return _preview_edit_sect_politics(s, params)
		"edit_sect_treasury":
			return _preview_edit_sect_treasury(s, params)
		"set_storyteller_rules":
			return _preview_set_storyteller_rules(s, params)
		"create_cultivator":
			return _preview_create_cultivator(s, params)
		"drop_relic_lure":
			return _preview_drop_relic_lure(s, params)
		"found_sect":
			return _preview_found_sect(s, params)
		"shatter_sect":
			return _preview_shatter_sect(s, params)
		"bless_bloodline":
			return _preview_bless_bloodline(s, params)
	return _err("unsupported_op", "Unsupported divine operation '%s'." % op, {"op": op})


## Validates and applies sandbox deity operation [param op] with [param params] on [param s].
## Rejects with `{ok: false, reason: "needs_sandbox_consent"}` whenever `sandbox_latched == false`,
## and produces zero taint, zero audit log entries, and zero `state_revision` bump on rejection or no-op.
static func apply(s: GameSession, op: String, params: Dictionary = {}) -> Dictionary:
	if s == null or s.db == null:
		return _err("no_session", "No active session.")
	if not s.is_sandbox_mode():
		return _err(
			"needs_sandbox_consent",
			"Sandbox mode must be explicitly enabled before performing divine interventions."
		)
	if params.has("expected_state_revision"):
		var expected_rev: int = int(params["expected_state_revision"])
		if expected_rev != s.state_revision:
			return _err(
				"stale_target",
				"Session state changed before intervention could apply.",
				{"expected_state_revision": expected_rev, "actual_state_revision": s.state_revision}
			)
	if s.get_session_mode() == MODE_POSSESSED_SANDBOX:
		var blocker: Dictionary = s.pending_blocker()
		if str(blocker.get("kind", "none")) != "none":
			return _err(
				"pending_blocker",
				str(blocker.get("reason", "Resolve pending decisions before intervening.")),
				{"blocker": blocker}
			)
	var op_id: String = op.strip_edges()
	if not _SUPPORTED_OPS.has(op_id):
		return _err("unsupported_op", "Unsupported divine operation '%s'." % op, {"op": op})
	match op_id:
		"grant_stones", "drain_stones":
			return _apply_stones(s, op_id, params)
		"spawn_item":
			return _apply_spawn_item(s, params)
		"transfer_artifact":
			return _apply_transfer_artifact(s, params)
		"advance_realm":
			return _apply_advance_realm(s, params)
		"grant_technique":
			return _apply_grant_technique(s, params)
		"restore_vitality":
			return _apply_restore_vitality(s, params)
		"adjust_lifespan":
			return _apply_adjust_lifespan(s, params)
		"edit_trait":
			return _apply_edit_trait(s, params)
		"trigger_tribulation":
			return _apply_trigger_tribulation(s, params)
		"trigger_event":
			return _apply_trigger_event(s, params)
		"trigger_arc":
			return _apply_trigger_arc(s, params)
		"edit_tie":
			return _apply_edit_tie(s, params)
		"relocate_npc":
			return _apply_relocate_npc(s, params)
		"force_duel":
			return _apply_force_duel(s, params)
		"trigger_world_cycle":
			return _apply_trigger_world_cycle(s, params)
		"shift_land_qi":
			return _apply_shift_land_qi(s, params)
		"edit_sect_politics":
			return _apply_edit_sect_politics(s, params)
		"edit_sect_treasury":
			return _apply_edit_sect_treasury(s, params)
		"set_storyteller_rules":
			return _apply_set_storyteller_rules(s, params)
		"create_cultivator":
			return _apply_create_cultivator(s, params)
		"drop_relic_lure":
			return _apply_drop_relic_lure(s, params)
		"found_sect":
			return _apply_found_sect(s, params)
		"shatter_sect":
			return _apply_shatter_sect(s, params)
		"bless_bloodline":
			return _apply_bless_bloodline(s, params)
	return _err("unsupported_op", "Unsupported divine operation '%s'." % op, {"op": op})


# --- Shared Config, Read-Only Peek, Validation & Audit Helpers --------------------


static func _err(reason: String, message: String = "", extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "reason": reason, "error": reason, "message": message}
	for k in extra:
		out[k] = extra[k]
	return out


static func _noop(op_id: String, before_v: Variant, after_v: Variant, extra: Dictionary = {}) -> Dictionary:
	var out := {
		"ok": true,
		"op": op_id,
		"noop": true,
		"realized_delta": 0,
		"before": before_v,
		"after": after_v,
		"events": [],
	}
	for k in extra:
		out[k] = extra[k]
	return out


static func _obs_cfg(s: GameSession) -> Dictionary:
	if s != null and s.gd != null:
		return s.gd.observer_mode()
	return {}


static func _interventions_cfg(s: GameSession) -> Dictionary:
	var cfg: Dictionary = _obs_cfg(s)
	return cfg.get("interventions", {}) as Dictionary if cfg.get("interventions") is Dictionary else {}


static func _caps_cfg(s: GameSession) -> Dictionary:
	var cfg: Dictionary = _obs_cfg(s)
	return cfg.get("caps", {}) as Dictionary if cfg.get("caps") is Dictionary else {}


static func _max_stones(s: GameSession) -> int:
	return maxi(1, int(_interventions_cfg(s).get("max_divine_stones_per_op", DEFAULT_MAX_STONES)))


static func _qi_bounds(s: GameSession) -> Vector2:
	var ic: Dictionary = _interventions_cfg(s)
	var lo: float = float(ic.get("qi_mult_min", DEFAULT_QI_MIN))
	var hi: float = float(ic.get("qi_mult_max", DEFAULT_QI_MAX))
	return Vector2(lo, hi)


static func _lifespan_bounds(s: GameSession) -> Vector3:
	var ic: Dictionary = _interventions_cfg(s)
	return Vector3(
		float(ic.get("lifespan_bonus_min", DEFAULT_LIFESPAN_MIN)),
		float(ic.get("lifespan_bonus_max", DEFAULT_LIFESPAN_MAX)),
		maxf(0.1, float(ic.get("lifespan_floor", DEFAULT_LIFESPAN_FLOOR)))
	)


static func _max_npc_items(s: GameSession) -> int:
	return maxi(1, int(_interventions_cfg(s).get("max_npc_items", DEFAULT_MAX_NPC_ITEMS)))


static func _log_cap(s: GameSession) -> int:
	return maxi(1, int(_caps_cfg(s).get("intervention_log", DEFAULT_INTERVENTION_LOG_CAP)))


static func _replay_ring_cap(s: GameSession) -> int:
	return maxi(1, int(_caps_cfg(s).get("replay_ring", DEFAULT_REPLAY_RING_CAP)))


static func _max_god_created(s: GameSession) -> int:
	return maxi(1, int(_caps_cfg(s).get("max_god_created_cultivators", DEFAULT_MAX_GOD_CREATED)))


static func _max_unowned_map_relics(s: GameSession) -> int:
	return maxi(1, int(_caps_cfg(s).get("max_unowned_map_relics", DEFAULT_MAX_UNOWNED_MAP_RELICS)))


static func _bloodline_cult_cap(s: GameSession) -> float:
	return clampf(float(_interventions_cfg(s).get("bloodline_cult_bonus_cap", DEFAULT_BLOODLINE_CULT_CAP)), 0.0, DaoLineages.CULT_BONUS_CAP)


static func _bloodline_bt_cap(s: GameSession) -> float:
	return clampf(float(_interventions_cfg(s).get("bloodline_bt_bonus_cap", DEFAULT_BLOODLINE_BT_CAP)), 0.0, DaoLineages.BT_BONUS_CAP)


static func _bloodline_default_renown_bonus(s: GameSession) -> float:
	return maxf(0.0, float(_interventions_cfg(s).get("bloodline_blessing_renown_bonus", DEFAULT_BLOODLINE_RENOWN_BONUS)))


static func _found_sect_default_treasury(s: GameSession) -> float:
	return clampf(float(_interventions_cfg(s).get("found_sect_default_treasury", DEFAULT_FOUND_SECT_TREASURY)), 0.0, float(_max_stones(s)))


static func _is_embodied_player(s: GameSession, pid: String) -> bool:
	return s != null and s.player != null and pid != "" and s.player.id == pid


## Pure read-only table lookup using `table_view` (NEVER mutates dirty flags or flushes SoA).
static func _peek_pure(db: WorldDB, table: String, rid: String) -> Dictionary:
	if db == null or rid == "":
		return {}
	var tbl: Dictionary = db.table_view(table)
	var v: Variant = tbl.get(rid, null)
	return v as Dictionary if v is Dictionary else {}


## Pure read-only canonical age lookup without mutating `_s2_age_dirty`.
static func _peek_canonical_age(s: GameSession, pid: String) -> float:
	if _is_embodied_player(s, pid):
		return float(s.player.age)
	var rec: Dictionary = _peek_pure(s.db, "people", pid)
	var age_v: float = float(rec.get("age", 16.0))
	if s.db != null and s.db.has_dirty_ages():
		var sl_v: Variant = s.db.person_slots_view().get(pid, null)
		if sl_v != null:
			var s2_a: float = s.db.get_s2_age_slot(int(sl_v))
			if s2_a > age_v:
				age_v = s2_a
	return age_v


## Pure read-only purse balance lookup without mutating `_purse_dirty`.
static func _peek_balance(s: GameSession, pid: String) -> float:
	if _is_embodied_player(s, pid):
		return float(s.player.linh_thach)
	return s.db.peek_purse(pid)


static func _validate_living_person_pure(s: GameSession, pid: String) -> Dictionary:
	var clean: String = pid.strip_edges()
	if clean == "":
		return _err("missing_target", "Missing target person ID.")
	var rec: Dictionary = _peek_pure(s.db, "people", clean)
	if rec.is_empty():
		return _err("unknown_person", "Unknown person '%s'." % clean, {"target_id": clean})
	var is_alive: bool = s.player.alive if _is_embodied_player(s, clean) else bool(rec.get("alive", false))
	if not is_alive:
		return _err("dead_target", "Target '%s' is deceased." % clean, {"target_id": clean})
	if bool(rec.get("is_beast", false)):
		return _err("beast_target", "Target '%s' is a Spirit Beast." % clean, {"target_id": clean})
	return {"ok": true, "id": clean, "rec": rec}


static func _pre_intervention_count(db: WorldDB) -> int:
	if db == null:
		return 0
	var obs: Dictionary = _peek_pure(db, "world", OBSERVER_STATE_ID)
	return maxi(0, int(obs.get("intervention_count", 0)))


static func _next_intervention_id(s: GameSession, pre_count: int) -> String:
	return "div:%d:%d" % [s.season_index(), pre_count + 1]


static func _make_rng(s: GameSession, pre_count: int, op_id: String, salt: String = "") -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	var key := "divine:%s:%d:%d:%s" % [str(s.seed_value), s.season_index(), pre_count, op_id]
	if salt != "":
		key += ":" + salt
	r.seed = RngUtils.stable_hash(key)
	return r


static func _parse_finite_float(raw: Variant) -> Dictionary:
	if raw is int or raw is float:
		var v: float = float(raw)
		if is_nan(v) or is_inf(v):
			return {"ok": false, "value": 0.0}
		return {"ok": true, "value": v}
	return {"ok": false, "value": 0.0}


static func _format_stones_display(val: float, signed: bool = false) -> String:
	var neg: bool = val < 0.0
	var mag: float = absf(val)
	var rounded_i: int = int(round(mag))
	var is_whole: bool = absf(mag - float(rounded_i)) < 0.005
	var int_str: String = str(rounded_i)
	var frac_str: String = ""
	if not is_whole:
		var raw_f: String = "%.2f" % mag
		var dot_idx: int = raw_f.find(".")
		if dot_idx >= 0:
			int_str = raw_f.substr(0, dot_idx)
			frac_str = raw_f.substr(dot_idx)
		else:
			int_str = raw_f
	var with_commas: String = ""
	var n: int = int_str.length()
	for i in n:
		if i > 0 and (n - i) % 3 == 0:
			with_commas += ","
		with_commas += int_str[i]
	var body: String = with_commas + frac_str
	if neg:
		return "-" + body
	if signed and mag > 0.0:
		return "+" + body
	return body


static func _sync_person_before_write(db: WorldDB, pid: String, need_age: bool = false) -> void:
	if db == null or pid == "":
		return
	db.sync_purse(pid)
	if need_age:
		db.sync_age(pid)


static func _ensure_observer_state_for_write(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.get_record("world", OBSERVER_STATE_ID)
	if rec.is_empty():
		rec = {
			"id": OBSERVER_STATE_ID,
			"session_mode": "OBSERVER_GOD",
			"detached_origin": "",
			"sandbox_latched": true,
			"watchlist_npcs": [],
			"watchlist_sects": [],
			"watchlist_arcs": [],
			"memorials": [],
			"spotlight_npcs": [],
			"replay_descriptors": [],
			"pinned_replays": [],
			"intervention_log": [],
			"intervention_count": 0,
			"god_created_count": 0,
			"divine_checkpoints": [],
			"rating_cursor": {
				"observer_rating_anchor": -1,
				"planned_season": -1,
				"pending_season": -1,
				"applied_season": -1,
			},
		}
	rec["id"] = OBSERVER_STATE_ID
	if not (rec.get("intervention_log") is Array):
		rec["intervention_log"] = []
	if not (rec.get("replay_descriptors") is Array):
		rec["replay_descriptors"] = []
	return rec


static func _stamp_events_cause_ref(db: WorldDB, event_ids: Array, intervention_id: String) -> void:
	if db == null or intervention_id == "":
		return
	for raw_eid in event_ids:
		var eid: String = str(raw_eid).strip_edges()
		if eid == "":
			continue
		var ev: Dictionary = db.get_record("events", eid)
		if ev.is_empty():
			continue
		var data: Dictionary = ev.get("data", {}) as Dictionary if ev.get("data") is Dictionary else {}
		data["cause_ref"] = intervention_id
		data["divine"] = true
		ev["data"] = data
		db.put("events", ev)


static func _get_ticker(s: GameSession) -> WorldTicker:
	if s.ticker != null:
		return s.ticker
	var t := WorldTicker.new(s.gd, s.db, s.builds)
	t.player = s.player
	t.ratings = s.ratings
	return t


static func _open_conservation_window(s: GameSession, always_ledger: bool = false) -> Dictionary:
	var has_econ: bool = s != null and s.db != null and s.db.count(WorldEconomy.TABLE) > 0
	if not has_econ and not always_ledger:
		return {"ledger": null, "win": {"market_enabled": false}}
	var ledger := MoneyLedger.new(s.db, s.player)
	var win: Dictionary = ledger.begin_intervention_window()
	return {"ledger": ledger, "win": win}


static func _check_conservation_window(ctx: Dictionary) -> Dictionary:
	var ledger_v: Variant = ctx.get("ledger", null)
	if ledger_v is MoneyLedger:
		return (ledger_v as MoneyLedger).check_intervention_window(ctx.get("win", {}) as Dictionary)
	return {"ok": true, "market_enabled": false, "gap_w": 0.0}


static func _derive_audit_target_meta(
	s: GameSession,
	op_id: String,
	targets: Array,
	extra_ev_data: Dictionary,
	ev_places: Array,
	summary_params: Dictionary
) -> Dictionary:
	var target_id: String = str(targets[0]).strip_edges() if not targets.is_empty() else ""
	var target_kind: String = ""
	var target_name: String = ""
	var place_id: String = str(ev_places[0]).strip_edges() if not ev_places.is_empty() else str(extra_ev_data.get("place_id", "")).strip_edges()
	var place_name: String = ""
	var sect_id: String = str(extra_ev_data.get("sect_id", "")).strip_edges()
	var sect_name: String = ""

	if op_id == "shift_land_qi" or op_id == "drop_relic_lure":
		target_kind = "place"
		if target_id == "":
			target_id = place_id
		if place_id == "":
			place_id = target_id
	elif op_id == "edit_sect_politics" or op_id == "edit_sect_treasury" or op_id == "found_sect" or op_id == "shatter_sect":
		target_kind = "sect"
		if target_id == "":
			target_id = sect_id
		if sect_id == "":
			sect_id = target_id
	elif op_id == "trigger_world_cycle" or op_id == "set_storyteller_rules":
		target_kind = "world"
		if target_id == "":
			target_id = str(extra_ev_data.get("cycle_id", extra_ev_data.get("preset", ""))).strip_edges()
	elif op_id == "bless_bloodline":
		target_kind = "lineage"
		if target_id == "":
			target_id = str(extra_ev_data.get("lineage_id", "")).strip_edges()
	else:
		target_kind = "npc"

	if s != null and s.db != null:
		var ppl_v: Dictionary = s.db.table_view("people")
		var sec_v: Dictionary = s.db.table_view("sects")
		var pl_v: Dictionary = s.db.table_view("places")
		if target_kind == "npc" and target_id != "" and ppl_v.has(target_id):
			var prec: Dictionary = ppl_v[target_id] as Dictionary
			target_name = str(prec.get("name", target_id))
			if place_id == "":
				place_id = str(prec.get("location_id", "")).strip_edges()
			if sect_id == "":
				sect_id = str(prec.get("sect_id", "")).strip_edges()
		elif target_kind == "sect" and target_id != "" and sec_v.has(target_id):
			target_name = str((sec_v[target_id] as Dictionary).get("name", target_id))
		elif target_kind == "place" and target_id != "" and pl_v.has(target_id):
			target_name = str((pl_v[target_id] as Dictionary).get("name", target_id))
		for raw_t in targets:
			var ts: String = str(raw_t).strip_edges()
			if ts == "":
				continue
			if place_id == "" and pl_v.has(ts):
				place_id = ts
			if sect_id == "" and sec_v.has(ts):
				sect_id = ts
		if place_id != "" and pl_v.has(place_id):
			place_name = str((pl_v[place_id] as Dictionary).get("name", place_id))
		if sect_id != "" and sec_v.has(sect_id):
			sect_name = str((sec_v[sect_id] as Dictionary).get("name", sect_id))

	if target_name == "":
		target_name = str(
			summary_params.get("name", summary_params.get("person", summary_params.get("sect", summary_params.get("place", target_id))))
		).strip_edges()
	return {
		"target_id": target_id,
		"target_kind": target_kind,
		"target_name": target_name,
		"place_id": place_id,
		"place_name": place_name,
		"sect_id": sect_id,
		"sect_name": sect_name,
	}


static func _active_l10n_provider_ro() -> Object:
	if not Engine.has_meta(&"_game_query_l10n_provider"):
		return null
	var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
	if ref_v is WeakRef:
		var inst: Variant = (ref_v as WeakRef).get_ref()
		if inst != null and inst is Object:
			return inst as Object
	return null


static func _is_en_locale_ro(provider: Object) -> bool:
	if provider != null and provider.has_method(&"active_locale"):
		var aloc: String = str(provider.call(&"active_locale")).strip_edges().to_lower()
		if aloc != "":
			return aloc.begins_with("en")
	var ts_loc: String = TranslationServer.get_locale().strip_edges().to_lower()
	if ts_loc.begins_with("vi"):
		return false
	return true


static func _resolve_l10n_key_ro(provider: Object, key: String, params: Dictionary = {}) -> String:
	if provider == null or key == "":
		return ""
	if provider.has_method(&"has_key") and not bool(provider.call(&"has_key", key)):
		return ""
	if provider.has_method(&"t"):
		var hit: String = str(provider.call(&"t", key, params))
		if hit != "" and hit != key and not hit.begins_with("[MISSING:"):
			return hit
	return ""


static func _localized_sect_politics_action(action: String, provider: Object, is_en: bool) -> String:
	var norm: String = action.strip_edges().to_lower()
	var key: String = "ui.god_mode.action." + norm
	var hit: String = _resolve_l10n_key_ro(provider, key, {})
	if hit != "":
		return hit
	const FALLBACKS := {
		"set_relation": {"en": "Diplomatic Shift", "vi": "Đổi Quan Hệ"},
		"force_succession": {"en": "Forced Succession", "vi": "Thay Đổi Chưởng Môn"},
		"force_rebellion": {"en": "Incited Rebellion", "vi": "Khơi Mào Phản Loạn"},
		"set_vassal_loyalty": {"en": "Vassal Loyalty Decree", "vi": "Điều Chỉnh Trung Thành"},
	}
	var entry: Variant = FALLBACKS.get(norm, null)
	if entry is Dictionary:
		return str((entry as Dictionary).get("en" if is_en else "vi", norm))
	return norm.replace("_", " ").capitalize()


static func _commit_audit(
	s: GameSession,
	op_id: String,
	pre_count: int,
	targets: Array,
	touched_people: Array,
	summary_key: String,
	summary_params: Dictionary,
	summary_text: String,
	before_v: Variant,
	after_v: Variant,
	realized_v: Variant,
	extra_ev_data: Dictionary = {},
	extra_session_events: Array = [],
	already_bumped_rev: bool = false,
	ev_places: Array = []
) -> Dictionary:
	var next_count: int = pre_count + 1
	var intervention_id: String = "div:%d:%d" % [s.season_index(), next_count]
	var meta: Dictionary = _derive_audit_target_meta(s, op_id, targets, extra_ev_data, ev_places, summary_params)
	var canon_key: String = summary_key if summary_key != "" else ("history.divine_" + op_id)
	var enriched_params: Dictionary = summary_params.duplicate(true)
	if str(meta.target_name) != "" and not enriched_params.has("name"):
		enriched_params["name"] = str(meta.target_name)
	if str(meta.place_name) != "" and not enriched_params.has("place"):
		enriched_params["place"] = str(meta.place_name)
	if str(meta.sect_name) != "" and not enriched_params.has("sect"):
		enriched_params["sect"] = str(meta.sect_name)

	var obs: Dictionary = _ensure_observer_state_for_write(s.db)
	obs["intervention_count"] = next_count
	var log_arr: Array = (obs.get("intervention_log", []) as Array).duplicate()
	var log_entry := {
		"intervention_id": intervention_id,
		"op": op_id,
		"year": s.year,
		"season": s.season,
		"abs_season": s.season_index(),
		"targets": targets.duplicate(),
		"target_id": str(meta.target_id),
		"target_kind": str(meta.target_kind),
		"target_name": str(meta.target_name),
		"place_id": str(meta.place_id),
		"place_name": str(meta.place_name),
		"sect_id": str(meta.sect_id),
		"sect_name": str(meta.sect_name),
		"summary_key": canon_key,
		"summary_params": enriched_params.duplicate(true),
		"before": before_v,
		"after": after_v,
		"realized": realized_v,
	}
	log_arr.append(log_entry)
	var cap: int = _log_cap(s)
	if log_arr.size() > cap:
		log_arr = log_arr.slice(log_arr.size() - cap)
	obs["intervention_log"] = log_arr
	s.db.put("world", obs)

	var ev_people: Array = []
	for raw_pid in touched_people:
		var tid: String = str(raw_pid).strip_edges()
		if tid == "":
			continue
		if not ev_people.has(tid):
			ev_people.append(tid)
		if s.db.has_record("people", tid):
			s.db.sync_purse(tid)
			s.db.set_person_flag_raw(tid, "divine_touched", true)

	var ev_data := {
		"divine": true,
		"news": true,
		"newsworthy": true,
		"category": "divine",
		"op": op_id,
		"intervention_id": intervention_id,
		"cause_ref": intervention_id,
		"targets": targets.duplicate(),
		"target_id": str(meta.target_id),
		"target_kind": str(meta.target_kind),
		"target_name": str(meta.target_name),
		"text_id": canon_key,
		"text_key": canon_key,
		"text_params": enriched_params.duplicate(true),
	}
	for ek in extra_ev_data:
		ev_data[ek] = extra_ev_data[ek]
	var provider_au: Object = _active_l10n_provider_ro()
	var resolved_ev_text: String = _resolve_l10n_key_ro(provider_au, canon_key, enriched_params)
	var final_ev_text: String = resolved_ev_text if resolved_ev_text != "" else summary_text
	var ev_id: String = s.db.log_event(
		s.year,
		s.season,
		"divine_intervention",
		final_ev_text,
		ev_people,
		ev_places,
		[],
		ev_data
	)
	if not already_bumped_rev:
		s._bump_state_revision()

	var events: Array = [
		{
			"kind": "divine_intervention",
			"op": op_id,
			"intervention_id": intervention_id,
			"event_id": ev_id,
			"targets": targets.duplicate(),
			"target_id": str(meta.target_id),
			"target_kind": str(meta.target_kind),
			"target_name": str(meta.target_name),
			"summary_key": canon_key,
			"summary_params": enriched_params.duplicate(true),
		}
	]
	for se in extra_session_events:
		if se is Dictionary:
			events.append((se as Dictionary).duplicate(true))
	return {
		"intervention_id": intervention_id,
		"intervention_count": next_count,
		"event_id": ev_id,
		"events": events,
	}


# --- Ops 1 & 2: grant_stones / drain_stones --------------------------------------


static func _preview_stones(s: GameSession, op_id: String, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var amt_chk: Dictionary = _parse_finite_float(params.get("amount", NAN))
	if not bool(amt_chk.ok) or float(amt_chk.value) < 0.0:
		return _err("invalid_amount", "Amount must be a finite non-negative number.")
	var max_s: float = float(_max_stones(s))
	var raw_amt: float = float(amt_chk.value)
	var clamped_req: float = clampf(raw_amt, 0.0, max_s)
	var is_pl: bool = _is_embodied_player(s, pid)
	var avail: float = _peek_balance(s, pid)
	var realized: float = 0.0
	var after_bal: float = avail
	var warnings: Array = []
	if raw_amt > max_s:
		warnings.append("clamped_to_max_divine_stones")
	if op_id == "grant_stones":
		realized = floorf(clamped_req) if is_pl else clamped_req
		after_bal = avail + realized
	else:
		realized = minf(maxf(0.0, avail), clamped_req)
		if is_pl:
			realized = floorf(realized)
		if clamped_req > avail:
			warnings.append("clamped_to_available_balance")
		after_bal = maxf(0.0, avail - realized)
	var signed_delta: float = realized if op_id == "grant_stones" else -realized
	return {
		"ok": true,
		"op": op_id,
		"target_id": pid,
		"is_player": is_pl,
		"before": avail,
		"after": after_bal,
		"delta": signed_delta,
		"realized": realized,
		"noop": realized <= 0.0,
		"warnings": warnings,
		"irreversible": false,
	}


static func _apply_stones(s: GameSession, op_id: String, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_stones(s, op_id, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var is_pl: bool = bool(pv.is_player)
	var before_bal: float = float(pv.before)
	if bool(pv.noop):
		return _noop(op_id, before_bal, before_bal, {"target_id": pid, "realized": 0.0})

	var pre_count: int = _pre_intervention_count(s.db)
	var max_s: float = float(_max_stones(s))
	var clamped_req: float = clampf(float(params.get("amount", 0.0)), 0.0, max_s)
	if not is_pl:
		_sync_person_before_write(s.db, pid, false)
	var has_econ: bool = s.db.count(WorldEconomy.TABLE) > 0
	var realized: float = 0.0
	var win_check: Dictionary = {"ok": true, "market_enabled": false, "gap_w": 0.0}
	if has_econ:
		var holder: String = MoneyLedger.PLAYER if is_pl else ("npc:" + pid)
		var ledger := MoneyLedger.new(s.db, s.player)
		var win: Dictionary = ledger.begin_intervention_window()
		realized = (
			ledger.mint(holder, clamped_req, "divine")
			if op_id == "grant_stones"
			else ledger.burn(holder, clamped_req, "divine")
		)
		win_check = ledger.check_intervention_window(win)
	else:
		if is_pl:
			var cur_p: int = maxi(0, s.player.linh_thach)
			var req_i: int = int(floorf(clamped_req))
			if op_id == "grant_stones":
				realized = float(req_i)
				s.player.linh_thach = cur_p + req_i
			else:
				var take_i: int = mini(cur_p, req_i)
				realized = float(take_i)
				s.player.linh_thach = cur_p - take_i
		else:
			var rec_m: Dictionary = s.db.get_record("people", pid)
			var cur_n: float = maxf(0.0, float(rec_m.get("linh_thach", 0.0)))
			if op_id == "grant_stones":
				realized = clamped_req
				rec_m["linh_thach"] = cur_n + realized
			else:
				realized = minf(cur_n, clamped_req)
				rec_m["linh_thach"] = maxf(0.0, cur_n - realized)
			s.db.put("people", rec_m)
	if realized <= 0.0:
		return _noop(op_id, before_bal, before_bal, {"target_id": pid, "realized": 0.0, "conservation": win_check})

	var bumped_rev: bool = false
	if is_pl:
		s.sync_player(true)
		bumped_rev = true
	var after_bal: float = float(s.player.linh_thach) if is_pl else s.db.peek_purse(pid)
	var pname: String = str(_peek_pure(s.db, "people", pid).get("name", pid))
	var signed_delta: float = realized if op_id == "grant_stones" else -realized
	var sum_key: String = "history.divine_grant_stones" if op_id == "grant_stones" else "history.divine_drain_stones"
	var amt_disp: String = _format_stones_display(realized, false)
	var sum_txt: String = (
		"Thiên đạo ban %s linh thạch cho %s." % [amt_disp, pname]
		if op_id == "grant_stones"
		else "Thiên đạo thu hồi %s linh thạch từ %s." % [amt_disp, pname]
	)
	var audit: Dictionary = _commit_audit(
		s,
		op_id,
		pre_count,
		[pid],
		[pid],
		sum_key,
		{"person": pname, "amount": amt_disp},
		sum_txt,
		before_bal,
		after_bal,
		realized,
		{"amount": realized, "realized_delta": signed_delta},
		[],
		bumped_rev
	)
	return {
		"ok": true,
		"op": op_id,
		"target_id": pid,
		"before": before_bal,
		"after": after_bal,
		"realized": realized,
		"realized_delta": signed_delta,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Ops 3 & 4: spawn_item / transfer_artifact -----------------------------------


static func _count_items_pure(db: WorldDB, owner_id: String) -> int:
	var n: int = 0
	var items_tbl: Dictionary = db.table_view("items")
	for raw_it in items_tbl.values():
		if raw_it is Dictionary and str((raw_it as Dictionary).get("owner_id", "")) == owner_id:
			n += 1
	return n


static func _find_active_auction_lot_pure(db: WorldDB, item_id: String) -> Dictionary:
	if db == null or item_id == "":
		return {}
	var auc_tbl: Dictionary = db.table_view("auctions")
	for raw_a in auc_tbl.values():
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "announced" and st != "open":
			continue
		for raw_l in Array(auc.get("lots", [])):
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			if str(lot.get("item_id", "")) == item_id and str(lot.get("status", "pending")) == "pending":
				return {
					"auction_id": str(auc.get("id", "")),
					"lot_id": str(lot.get("lot_id", lot.get("id", ""))),
					"consignor_id": str(lot.get("consignor_id", "")),
					"reserved_listing_fee": int(lot.get("reserved_listing_fee", 0)),
				}
	return {}


static func _describe_item_holder_pure(db: WorldDB, item: Dictionary) -> Dictionary:
	var iid: String = str(item.get("id", ""))
	var owner_id: String = str(item.get("owner_id", "")).strip_edges()
	var lot_info: Dictionary = _find_active_auction_lot_pure(db, iid)
	if not lot_info.is_empty():
		var cid: String = str(lot_info.get("consignor_id", ""))
		var cname: String = str(_peek_pure(db, "people", cid).get("name", cid)) if cid != "" else ""
		return {
			"location_kind": "auction",
			"holder_id": cid if cid != "" else str(lot_info.get("auction_id", "")),
			"holder_name": cname if cname != "" else str(lot_info.get("auction_id", "")),
			"owner_id": owner_id,
			"auction_id": str(lot_info.get("auction_id", "")),
			"consignor_id": cid,
		}
	if owner_id.begins_with("claim:"):
		var lc: int = owner_id.rfind(":")
		var cpid: String = owner_id.substr(lc + 1) if lc >= 0 else ""
		var pname_c: String = str(_peek_pure(db, "people", cpid).get("name", cpid)) if cpid != "" else owner_id
		return {
			"location_kind": "claim_box",
			"holder_id": cpid,
			"holder_name": pname_c,
			"owner_id": owner_id,
		}
	if owner_id.begins_with("escrow:") or bool(item.get("escrowed", false)):
		return {
			"location_kind": "escrow",
			"holder_id": owner_id,
			"holder_name": owner_id,
			"owner_id": owner_id,
		}
	if owner_id != "":
		var p_rec: Dictionary = _peek_pure(db, "people", owner_id)
		if not p_rec.is_empty():
			var eq_arr: Array = Array(p_rec.get("equipped", []))
			var eq_slots: Dictionary = p_rec.get("equip_slots", {}) as Dictionary if p_rec.get("equip_slots") is Dictionary else {}
			var is_eq: bool = eq_arr.has(iid) or eq_slots.has(iid)
			var loc_k: String = (
				"equipped"
				if is_eq
				else ("living_holder" if bool(p_rec.get("alive", false)) else "dead_holder")
			)
			return {
				"location_kind": loc_k,
				"holder_id": owner_id,
				"holder_name": str(p_rec.get("name", owner_id)),
				"owner_id": owner_id,
			}
		var pl_rec: Dictionary = _peek_pure(db, "places", owner_id)
		if not pl_rec.is_empty():
			return {
				"location_kind": "lost",
				"holder_id": owner_id,
				"holder_name": str(pl_rec.get("name", owner_id)),
				"owner_id": owner_id,
			}
		var s_rec: Dictionary = _peek_pure(db, "sects", owner_id)
		if not s_rec.is_empty():
			return {
				"location_kind": "sect_vault",
				"holder_id": owner_id,
				"holder_name": str(s_rec.get("name", owner_id)),
				"owner_id": owner_id,
			}
	return {
		"location_kind": "lost",
		"holder_id": owner_id,
		"holder_name": owner_id,
		"owner_id": owner_id,
	}


static func _is_template_unique(s: GameSession, template_id: String) -> bool:
	if s == null or s.gd == null or template_id == "":
		return false
	var named_def: Dictionary = s.gd.named_item(template_id)
	if not named_def.is_empty():
		var fac: ItemFactory = s.items if s.items != null else ItemFactory.new(s.gd)
		if fac.is_unique(template_id) or bool(named_def.get("legendary", false)):
			return true
	var treas_def: Dictionary = s.gd.treasure(template_id)
	if not treas_def.is_empty() and (bool(treas_def.get("unique", false)) or bool(treas_def.get("legendary", false))):
		return true
	return false


static func _find_existing_unique_pure(s: GameSession, template_id: String) -> Dictionary:
	if s == null or s.db == null or template_id == "":
		return {}
	var items_tbl: Dictionary = s.db.table_view("items")
	var wait_years: int = 0
	if s.gd != null and s.gd.registry != null and s.gd.registry.has_file("items_artifacts"):
		wait_years = int(Dictionary(s.gd.artifacts_file().get("named", {})).get("unique_return_years", 0))
	var template_is_unique: bool = _is_template_unique(s, template_id)
	var keys: Array = items_tbl.keys()
	keys.sort()
	for k in keys:
		var raw_it: Variant = items_tbl[k]
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var match_named: bool = str(it.get("named", "")) == template_id
		var match_tpl: bool = (
			str(it.get("template", "")) == template_id
			and (bool(it.get("unique", false)) or bool(it.get("legendary", false)) or template_is_unique)
		)
		if not match_named and not match_tpl:
			continue
		if not template_is_unique and not bool(it.get("unique", false)) and not bool(it.get("legendary", false)):
			continue
		if it.has("destroyed_year") and wait_years > 0 and (s.year - int(it.get("destroyed_year", 0))) >= wait_years:
			continue
		return it
	return {}


static func _resolve_catalog_template_kind(s: GameSession, template_id: String, kind_hint: String = "") -> Dictionary:
	if s == null or s.gd == null or template_id == "":
		return {"ok": false}
	var kh: String = kind_hint.strip_edges().to_lower()
	if kh == "storage":
		return {"ok": true, "resolved_kind": "storage", "name": template_id}
	if kh == "" or kh == "named" or kh == "artifact":
		var nd: Dictionary = s.gd.named_item(template_id)
		if not nd.is_empty():
			return {"ok": true, "resolved_kind": "named", "def": nd, "name": str(nd.get("name", template_id))}
	if kh == "" or kh == "herb":
		var hd: Dictionary = s.gd.herb(template_id)
		if not hd.is_empty():
			return {"ok": true, "resolved_kind": "herb", "def": hd, "name": str(hd.get("name", template_id))}
	if kh == "" or kh == "pill":
		var pd: Dictionary = s.gd.recipe(template_id)
		if not pd.is_empty():
			return {"ok": true, "resolved_kind": "pill", "def": pd, "name": str(pd.get("name", template_id))}
	if kh == "" or kh == "material":
		var md: Dictionary = s.gd.material(template_id)
		if not md.is_empty():
			return {"ok": true, "resolved_kind": "material", "def": md, "name": str(md.get("name", template_id))}
	if kh == "" or kh == "treasure":
		var td: Dictionary = s.gd.treasure(template_id)
		if not td.is_empty():
			return {"ok": true, "resolved_kind": "treasure", "def": td, "name": str(td.get("name", template_id))}
	if kh == "" or kh == "talisman":
		var tal_d: Dictionary = Talismans.def_of(s.gd, template_id)
		if not tal_d.is_empty():
			return {"ok": true, "resolved_kind": "talisman", "def": tal_d, "name": str(tal_d.get("name", template_id))}
	if kh == "" or kh == "cong_phap":
		var cp_tpl: Dictionary = _find_cong_phap_template(s.gd, template_id)
		if not cp_tpl.is_empty():
			return {"ok": true, "resolved_kind": "cong_phap", "def": cp_tpl, "name": str(cp_tpl.get("name", template_id))}
	if kh == "" or kh == "artifact":
		var ab: Dictionary = s.gd.artifact_base(template_id)
		if not ab.is_empty():
			return {"ok": true, "resolved_kind": "artifact_base", "def": ab, "name": str(ab.get("name", template_id))}
	return {"ok": false}


static func _is_item_destroyed_pure(item_rec: Dictionary) -> bool:
	if item_rec.is_empty():
		return false
	if bool(item_rec.get("destroyed", false)):
		return true
	if str(item_rec.get("status", "")).strip_edges().to_lower() == "destroyed":
		return true
	if item_rec.has("destroyed_year") and item_rec.get("destroyed_year", null) != null:
		return true
	return false


static func _is_item_in_active_live_auction_lot_pure(db: WorldDB, item_id: String) -> bool:
	if db == null or item_id == "":
		return false
	var auc_tbl: Dictionary = db.table_view("auctions")
	for raw_a in auc_tbl.values():
		if not (raw_a is Dictionary):
			continue
		var auc: Dictionary = raw_a as Dictionary
		var ls_v: Variant = auc.get("live_state", null)
		if not (ls_v is Dictionary):
			continue
		var ls: Dictionary = ls_v as Dictionary
		if not bool(ls.get("active", false)):
			continue
		var lots: Array = Array(auc.get("lots", []))
		var idx: int = int(ls.get("lot_idx", ls.get("lot_index", -1)))
		if idx >= 0 and idx < lots.size() and lots[idx] is Dictionary:
			if str((lots[idx] as Dictionary).get("item_id", "")) == item_id:
				return true
	return false


static func _is_item_reserved_in_sealing_job_pure(s: GameSession, item_rec: Dictionary, item_id: String) -> bool:
	if str(item_rec.get("reserved_reason", "")).strip_edges() == "talisman_sealing":
		return true
	if s != null and s.player != null and s.player.sealing_job is Dictionary:
		var sj: Dictionary = s.player.sealing_job as Dictionary
		if not sj.is_empty():
			for raw_rid in Array(sj.get("reserved_items", [])):
				if str(raw_rid) == item_id:
					return true
	return false


static func _guard_transferable_item_pure(s: GameSession, item_rec: Dictionary, item_id: String) -> Dictionary:
	if _is_item_destroyed_pure(item_rec):
		return _err("artifact_destroyed", "Cannot transfer a destroyed artifact.", {"item_id": item_id})
	if _is_item_in_active_live_auction_lot_pure(s.db, item_id):
		return _err(
			"lot_active_in_live_auction",
			"Cannot transfer an artifact while its lot is actively on the live auction block.",
			{"item_id": item_id}
		)
	if _is_item_reserved_in_sealing_job_pure(s, item_rec, item_id):
		return _err(
			"item_reserved_in_sealing_job",
			"Cannot transfer an item reserved by an active Talisman Sealing job.",
			{"item_id": item_id}
		)
	return {"ok": true}


static func _preview_spawn_item(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var template_id: String = str(params.get("template_id", "")).strip_edges()
	var item_id_param: String = str(params.get("item_id", "")).strip_edges()
	if template_id == "" and item_id_param != "":
		return _preview_transfer_artifact(s, params)
	if template_id == "":
		return _err("missing_template", "Missing template_id for spawn_item.")
	var cur_count: int = _count_items_pure(s.db, pid)
	var cap: int = _max_npc_items(s)
	var override_cap: bool = bool(params.get("override_cap", false))
	if cur_count >= cap and not override_cap:
		return _err(
			"inventory_cap_exceeded",
			"Target inventory reached limit (%d/%d)." % [cur_count, cap],
			{"current_items": cur_count, "max_items": cap}
		)
	var existing_u: Dictionary = _find_existing_unique_pure(s, template_id)
	if not existing_u.is_empty():
		var existing_id: String = str(existing_u.get("id", ""))
		var xfer_guard: Dictionary = _guard_transferable_item_pure(s, existing_u, existing_id)
		if not bool(xfer_guard.ok):
			return xfer_guard
		var holder: Dictionary = _describe_item_holder_pure(s.db, existing_u)
		var already_held_by_target: bool = (
			str(holder.get("holder_id", "")) == pid
			and str(holder.get("location_kind", "")) in ["living_holder", "equipped"]
		)
		return {
			"ok": true,
			"op": "spawn_item",
			"target_id": pid,
			"template_id": template_id,
			"existing_item_id": existing_id,
			"needs_transfer_confirm": not already_held_by_target,
			"current_holder": holder,
			"before": holder,
			"after": {"holder_id": pid, "location_kind": "living_holder"},
			"delta": 0 if already_held_by_target else 1,
			"noop": already_held_by_target,
			"warnings": [] if already_held_by_target else ["unique_artifact_will_transfer"],
			"irreversible": false,
		}
	var cat: Dictionary = _resolve_catalog_template_kind(s, template_id, str(params.get("kind", "")))
	if not bool(cat.ok):
		return _err("unknown_template", "Unknown item template '%s'." % template_id, {"template_id": template_id})
	return {
		"ok": true,
		"op": "spawn_item",
		"target_id": pid,
		"template_id": template_id,
		"resolved_kind": str(cat.resolved_kind),
		"item_name": str(cat.name),
		"needs_transfer_confirm": false,
		"current_holder": {},
		"before": cur_count,
		"after": cur_count + 1,
		"delta": 1,
		"warnings": [],
		"irreversible": false,
	}


static func _preview_transfer_artifact(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var iid: String = str(params.get("item_id", "")).strip_edges()
	var tpl: String = str(params.get("template_id", "")).strip_edges()
	var item_rec: Dictionary = _peek_pure(s.db, "items", iid) if iid != "" else _find_existing_unique_pure(s, tpl)
	if item_rec.is_empty():
		return _err("unknown_item", "Item not found.", {"item_id": iid, "template_id": tpl})
	var resolved_iid: String = str(item_rec.get("id", ""))
	var xfer_guard: Dictionary = _guard_transferable_item_pure(s, item_rec, resolved_iid)
	if not bool(xfer_guard.ok):
		return xfer_guard
	var cur_count: int = _count_items_pure(s.db, pid)
	var cap: int = _max_npc_items(s)
	var override_cap: bool = bool(params.get("override_cap", false))
	var holder: Dictionary = _describe_item_holder_pure(s.db, item_rec)
	var already_target: bool = (
		str(holder.get("holder_id", "")) == pid
		and str(holder.get("location_kind", "")) in ["living_holder", "equipped"]
	)
	if not already_target and cur_count >= cap and not override_cap:
		return _err(
			"inventory_cap_exceeded",
			"Target inventory reached limit (%d/%d)." % [cur_count, cap],
			{"current_items": cur_count, "max_items": cap}
		)
	var warnings: Array = []
	if str(holder.get("location_kind", "")) == "auction":
		warnings.append("cancels_active_auction_lot")
	elif str(holder.get("location_kind", "")) == "equipped":
		warnings.append("unequips_previous_holder")
	return {
		"ok": true,
		"op": "transfer_artifact",
		"target_id": pid,
		"item_id": resolved_iid,
		"item_name": str(item_rec.get("name", resolved_iid)),
		"needs_transfer_confirm": false,
		"current_holder": holder,
		"before": holder,
		"after": {"holder_id": pid, "location_kind": "living_holder"},
		"delta": 0 if already_target else 1,
		"noop": already_target,
		"warnings": warnings,
		"irreversible": false,
	}


static func _apply_spawn_item(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_spawn_item(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var template_id: String = str(params.get("template_id", "")).strip_edges()
	var item_id_param: String = str(params.get("item_id", "")).strip_edges()
	if template_id == "" and item_id_param != "":
		return _apply_transfer_artifact(s, params)
	if bool(pv.get("noop", false)):
		return _noop("spawn_item", pv.before, pv.after, {"target_id": pid, "item_id": str(pv.get("existing_item_id", ""))})

	var existing_iid: String = str(pv.get("existing_item_id", ""))
	if existing_iid != "":
		var holder: Dictionary = pv.get("current_holder", {}) as Dictionary
		if not bool(params.get("confirm_transfer", false)):
			return _err(
				"unique_exists_confirm_transfer",
				"Unique artifact '%s' already exists; confirm transfer to relocate ownership." % template_id,
				{
					"needs_transfer_confirm": true,
					"existing_item_id": existing_iid,
					"current_holder_id": str(holder.get("holder_id", "")),
					"current_holder_name": str(holder.get("holder_name", "")),
					"location_kind": str(holder.get("location_kind", "lost")),
				}
			)
		var xfer_params: Dictionary = params.duplicate(true)
		xfer_params["item_id"] = existing_iid
		return _execute_item_transfer(s, "spawn_item", pid, existing_iid, xfer_params)

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "spawn_item", "%s:%s" % [pid, template_id])
	var fac: ItemFactory = s.items if s.items != null else ItemFactory.new(s.gd)
	var prec_peek: Dictionary = _peek_pure(s.db, "people", pid)
	var target_realm: int = int(params.get("realm_tier", params.get("tier", int(prec_peek.get("realm_index", 0)))))
	var qty: int = maxi(1, int(params.get("qty", 1)))
	var item: Dictionary = {}
	var rkind: String = str(pv.get("resolved_kind", ""))
	match rkind:
		"named":
			item = fac.named_artifact(template_id, clampi(target_realm, 0, 4), s.db, s.year)
		"herb":
			var age_h: float = maxf(1.0, float(params.get("age", 100.0)))
			item = fac.herb(template_id, age_h)
		"pill":
			var qual: int = clampi(int(params.get("quality", 1)), 0, 4)
			item = fac.pill(template_id, qual, qty)
		"material":
			item = fac.material(template_id, qty)
		"treasure":
			item = fac.treasure(template_id)
		"talisman":
			var t_tier: int = clampi(int(params.get("tier", target_realm)), 0, 4)
			item = fac.talisman(template_id, t_tier, qty)
		"cong_phap":
			var cp_tpl: Dictionary = _find_cong_phap_template(s.gd, template_id)
			if not cp_tpl.is_empty():
				item = fac.manual_from_template(cp_tpl)
		"artifact_base":
			var grade: int = clampi(int(params.get("grade", 2)), 0, 4)
			var elem: String = str(params.get("element", ""))
			item = fac.artifact(local_rng, clampi(target_realm, 0, 4), grade, elem, template_id)
		"storage":
			var rarity: int = clampi(int(params.get("rarity", 2)), 1, 6)
			item = fac.storage(rarity)

	if item.is_empty():
		return _err("spawn_failed", "Could not instantiate item template '%s'." % template_id, {"template_id": template_id})

	item["owner_id"] = pid
	var new_iid: String = s.db.add("items", item)
	var bumped_rev: bool = false
	if _is_embodied_player(s, pid):
		s.sync_player(true)
		bumped_rev = true
	else:
		_sync_person_before_write(s.db, pid, false)

	var extra_events: Array = []
	var prov_eid: String = ""
	if ItemFactory.is_legendary_or_unique(item):
		var prov: Dictionary = ItemFactory.record_provenance(
			s.db,
			new_iid,
			"forged",
			s.year,
			s.season,
			{"person_id": pid, "cause_ref": intervention_id, "force": true},
			true,
			s.gd
		)
		prov_eid = str(prov.get("event_id", ""))
		extra_events.append({
			"kind": "artifact_forged",
			"item_id": new_iid,
			"person_id": pid,
			"event_id": prov_eid,
			"cause_ref": intervention_id,
		})

	var pname: String = str(_peek_pure(s.db, "people", pid).get("name", pid))
	var iname: String = str(item.get("name", template_id))
	var audit: Dictionary = _commit_audit(
		s,
		"spawn_item",
		pre_count,
		[pid, new_iid],
		[pid],
		"history.divine_spawn_item",
		{"person": pname, "item": iname},
		"Thiên đạo ban bảo vật %s cho %s." % [iname, pname],
		int(pv.before),
		int(pv.before) + 1,
		1,
		{"item_id": new_iid, "template_id": template_id},
		extra_events,
		bumped_rev
	)
	return {
		"ok": true,
		"op": "spawn_item",
		"target_id": pid,
		"item_id": new_iid,
		"template_id": template_id,
		"item_name": iname,
		"transferred": false,
		"provenance_event_id": prov_eid,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


static func _apply_transfer_artifact(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_transfer_artifact(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var iid: String = str(pv.item_id)
	if bool(pv.get("noop", false)):
		return _noop("transfer_artifact", pv.before, pv.after, {"target_id": pid, "item_id": iid})
	return _execute_item_transfer(s, "transfer_artifact", pid, iid, params)


static func _execute_item_transfer(
	s: GameSession, op_id: String, target_id: String, item_id: String, _params: Dictionary
) -> Dictionary:
	var item_rec: Dictionary = s.db.get_record("items", item_id)
	if item_rec.is_empty():
		return _err("unknown_item", "Item '%s' no longer exists." % item_id, {"item_id": item_id})
	var xfer_guard: Dictionary = _guard_transferable_item_pure(s, item_rec, item_id)
	if not bool(xfer_guard.ok):
		return xfer_guard
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var prev_holder: Dictionary = _describe_item_holder_pure(s.db, item_rec)
	var prev_owner_id: String = str(item_rec.get("owner_id", "")).strip_edges()
	var prev_person_id: String = ""
	if str(prev_holder.get("location_kind", "")) in ["living_holder", "dead_holder", "equipped", "claim_box", "auction"]:
		var cand_p: String = str(prev_holder.get("holder_id", ""))
		if cand_p != "" and s.db.has_record("people", cand_p):
			prev_person_id = cand_p

	var wctx: Dictionary = _open_conservation_window(s, false)
	var ledger: MoneyLedger = wctx.get("ledger", null) as MoneyLedger

	# 1. Cancel any active auction lot cleanly if this item was consigned.
	var auc_tbl: Dictionary = s.db.table_view("auctions")
	for auc_id in auc_tbl.keys():
		var auc_peek: Dictionary = auc_tbl[auc_id] as Dictionary
		var st: String = str(auc_peek.get("status", ""))
		if st != "announced" and st != "open":
			continue
		var touched_auc: bool = false
		var auc_live: Dictionary = s.db.get_record("auctions", str(auc_id))
		for raw_l in Array(auc_live.get("lots", [])):
			if not (raw_l is Dictionary):
				continue
			var lot: Dictionary = raw_l as Dictionary
			if str(lot.get("item_id", "")) == item_id and str(lot.get("status", "pending")) == "pending":
				var rfee: int = int(lot.get("reserved_listing_fee", 0))
				var cid: String = str(lot.get("consignor_id", ""))
				if rfee > 0 and cid != "":
					if _is_embodied_player(s, cid):
						_MarketAuctionsPool.refund_person_deposit(s.db, cid, rfee, s.player)
					elif s.db.has_record("people", cid):
						_sync_person_before_write(s.db, cid, false)
						if ledger != null:
							ledger.mint("npc:" + cid, float(rfee), "divine")
						else:
							var crec: Dictionary = s.db.get_record("people", cid)
							crec["linh_thach"] = float(crec.get("linh_thach", 0.0)) + float(rfee)
							s.db.put("people", crec)
					lot["reserved_listing_fee"] = 0
				lot["status"] = "cancelled"
				touched_auc = true
		if touched_auc:
			s.db.put("auctions", auc_live)

	# 2. Clear consigned/escrow/reserved flags on item.
	for fk in ["consigned", "consignor_id", "consigned_auction_id", "consigned_lot_id", "reserved", "reserved_reason", "escrowed"]:
		item_rec.erase(fk)

	# 3. Unequip & clear natal bond on previous person holder if any.
	var bumped_rev: bool = false
	if prev_owner_id != "" and s.db.has_record("people", prev_owner_id):
		_sync_person_before_write(s.db, prev_owner_id, false)
		var prev_rec: Dictionary = s.db.get_record("people", prev_owner_id)
		var eq_arr: Array = Array(prev_rec.get("equipped", [])).duplicate()
		eq_arr.erase(item_id)
		prev_rec["equipped"] = eq_arr
		if prev_rec.get("equip_slots") is Dictionary:
			var es: Dictionary = (prev_rec["equip_slots"] as Dictionary).duplicate()
			es.erase(item_id)
			prev_rec["equip_slots"] = es
		if str(prev_rec.get("natal_item_id", "")) == item_id:
			BuildGenerator.clear_natal_bond(prev_rec)
		s.db.put("people", prev_rec)
		s.db.mark_s2_dirty(prev_owner_id)
		s.db.mark_hook_dirty(prev_owner_id)
		if _is_embodied_player(s, prev_owner_id):
			s.player.equipped.erase(item_id)
			s.player.equip_slots.erase(item_id)
			if s.player.natal_item_id == item_id:
				s.player.natal_item_id = ""
				s.player.natal_seasons = 0
			s.sync_player(true)
			bumped_rev = true
		elif s.builds != null and bool(prev_rec.get("alive", false)):
			s.builds.refresh_power(prev_owner_id)

	# 4. Transfer ownership atomically.
	s.db.set_owner(item_rec, target_id)
	s.db.put("items", item_rec)
	if _is_embodied_player(s, target_id):
		s.sync_player(not bumped_rev)
		bumped_rev = true
	else:
		_sync_person_before_write(s.db, target_id, false)
		s.db.mark_s2_dirty(target_id)
		s.db.mark_hook_dirty(target_id)

	var win_check: Dictionary = _check_conservation_window(wctx)

	# 5. Log provenance ONCE via WorldLedgers + emit artifact_transferred.
	var prov: Dictionary = ItemFactory.record_provenance(
		s.db,
		item_id,
		"transferred",
		s.year,
		s.season,
		{
			"person_id": target_id,
			"from_person_id": prev_person_id,
			"cause_ref": intervention_id,
			"force": true,
		},
		true,
		s.gd
	)
	var prov_eid: String = str(prov.get("event_id", ""))
	var extra_events: Array = [
		{
			"kind": "artifact_transferred",
			"item_id": item_id,
			"person_id": target_id,
			"from_person_id": prev_person_id,
			"event_id": prov_eid,
			"cause_ref": intervention_id,
		}
	]
	var touched_ppl: Array = [target_id]
	if prev_person_id != "" and prev_person_id != target_id:
		touched_ppl.append(prev_person_id)
	var tname: String = str(_peek_pure(s.db, "people", target_id).get("name", target_id))
	var iname: String = str(item_rec.get("name", item_id))
	var audit: Dictionary = _commit_audit(
		s,
		op_id,
		pre_count,
		[target_id, item_id],
		touched_ppl,
		"history.divine_transfer_artifact",
		{"person": tname, "item": iname, "from": str(prev_holder.get("holder_name", ""))},
		"Thiên đạo chuyển giao trọng bảo %s cho %s." % [iname, tname],
		prev_holder,
		{"holder_id": target_id, "location_kind": "living_holder"},
		1,
		{"item_id": item_id, "from_person_id": prev_person_id},
		extra_events,
		bumped_rev
	)
	return {
		"ok": true,
		"op": op_id,
		"target_id": target_id,
		"item_id": item_id,
		"item_name": iname,
		"transferred": true,
		"from_holder": prev_holder,
		"provenance_event_id": prov_eid,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 5: advance_realm ---------------------------------------------------------


static func _preview_advance_realm(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var max_r: int = maxi(0, s.gd.realms().size() - 1) if (s.gd != null and not s.gd.realms().is_empty()) else 4
	if not params.has("realm_index"):
		return _err("missing_realm_index", "Missing realm_index parameter.")
	var new_r: int = int(params["realm_index"])
	if new_r < 0 or new_r > max_r:
		return _err("invalid_realm", "Realm index %d out of range [0..%d]." % [new_r, max_r])
	var max_st: int = maxi(0, s.gd.stage_count(new_r) - 1) if s.gd != null else 3
	var new_st: int = int(params.get("stage", 0))
	if new_st < 0 or new_st > max_st:
		return _err("invalid_stage", "Stage %d out of range [0..%d]." % [new_st, max_st])

	var cur_r: int = s.player.realm_index if _is_embodied_player(s, pid) else int(rec.get("realm_index", 0))
	var cur_st: int = s.player.stage if _is_embodied_player(s, pid) else int(rec.get("stage", 0))
	var allow_down: bool = bool(params.get("allow_downgrade", false))
	if not allow_down and (new_r < cur_r or (new_r == cur_r and new_st < cur_st)):
		return _err(
			"realm_downgrade_not_allowed",
			"Cannot downgrade realm from (%d,%d) to (%d,%d) without allow_downgrade." % [cur_r, cur_st, new_r, new_st]
		)
	var noop: bool = new_r == cur_r and new_st == cur_st
	return {
		"ok": true,
		"op": "advance_realm",
		"target_id": pid,
		"before": {"realm_index": cur_r, "stage": cur_st},
		"after": {"realm_index": new_r, "stage": new_st},
		"delta": {"realm_delta": new_r - cur_r, "stage_delta": new_st - cur_st},
		"noop": noop,
		"warnings": [],
		"irreversible": false,
	}


static func _ensure_basic_cong_phap_on_char(s: GameSession, c: Character, local_rng: RandomNumberGenerator) -> void:
	if c == null or not c.techniques.is_empty() or s.gd == null:
		return
	var fac: ItemFactory = s.items if s.items != null else ItemFactory.new(s.gd)
	var names: Array = []
	if c.linh_can != null and not c.linh_can.elements.is_empty():
		names.append(str(c.linh_can.elements[0]))
	var tier_r: int = clampi(c.realm_index, 0, 3)
	var manual: Dictionary = fac.cong_phap(local_rng, tier_r, names)
	if not manual.is_empty() and manual.has("tech_id"):
		CongPhap.learn(c, manual)
		if c.main_tech == "":
			c.main_tech = str(manual.tech_id)


static func _apply_advance_realm(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_advance_realm(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	if bool(pv.get("noop", false)):
		return _noop("advance_realm", pv.before, pv.after, {"target_id": pid})

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "advance_realm", pid)
	var cur_r: int = int((pv.before as Dictionary).realm_index)
	var new_r: int = int((pv.after as Dictionary).realm_index)
	var new_st: int = int((pv.after as Dictionary).stage)
	var new_lvl: int = Ladder.stage_first_level(s.gd, new_r, new_st) if s.gd != null else 1
	var is_pl: bool = _is_embodied_player(s, pid)
	var bumped_rev: bool = false

	if is_pl:
		s.player.realm_index = new_r
		s.player.stage = new_st
		s.player.level = new_lvl
		s.player.level_peak = maxi(s.player.level_peak, new_lvl)
		s.player.tu_vi = 0.0
		_ensure_basic_cong_phap_on_char(s, s.player, local_rng)
		s._sync_and_rate()
		bumped_rev = true
	else:
		_sync_person_before_write(s.db, pid, true)
		var rec: Dictionary = s.db.get_record("people", pid)
		rec["realm_index"] = new_r
		rec["stage"] = new_st
		rec["level"] = new_lvl
		rec["level_peak"] = maxi(int(rec.get("level_peak", new_lvl)), new_lvl)
		var techs_v: Variant = rec.get("techniques", null)
		if not (techs_v is Dictionary) or (techs_v as Dictionary).is_empty():
			var c_tmp := Character.from_dict(rec)
			_ensure_basic_cong_phap_on_char(s, c_tmp, local_rng)
			rec["techniques"] = c_tmp.techniques.duplicate(true)
			if str(rec.get("main_tech", "")) == "" and c_tmp.main_tech != "":
				rec["main_tech"] = c_tmp.main_tech
		s.db.put("people", rec)
		s.db.mark_hook_dirty(pid)
		s.db.mark_s2_dirty(pid)
		if s.builds != null:
			if new_r > cur_r:
				for r_step in range(cur_r + 1, new_r + 1):
					_sync_person_before_write(s.db, pid, false)
					var rec_step: Dictionary = s.db.get_record("people", pid)
					var step_lvl: int = Ladder.stage_first_level(s.gd, r_step, 0) if s.gd != null else new_lvl
					rec_step["realm_index"] = r_step
					rec_step["stage"] = 0
					rec_step["level"] = step_lvl
					rec_step["level_peak"] = maxi(int(rec_step.get("level_peak", step_lvl)), step_lvl)
					s.db.put("people", rec_step)
					s.builds.on_breakthrough(pid, str(s.seed_value), s.season_index(), r_step == new_r and new_st == 0)
				if new_st > 0:
					_sync_person_before_write(s.db, pid, false)
					var rec_post: Dictionary = s.db.get_record("people", pid)
					rec_post["realm_index"] = new_r
					rec_post["stage"] = new_st
					rec_post["level"] = new_lvl
					rec_post["level_peak"] = maxi(int(rec_post.get("level_peak", new_lvl)), new_lvl)
					s.db.put("people", rec_post)
					s.builds.refresh_power(pid)
			else:
				s.builds.refresh_power(pid)

	if new_r >= 4:
		s.db.set_person_flag_raw(pid, "has_ledger_or_biography_milestone", true)

	var prec_after: Dictionary = _peek_pure(s.db, "people", pid)
	var pname: String = str(prec_after.get("name", pid))
	var loc_id: String = str(prec_after.get("location_id", ""))
	var r_label: String = s.gd.realm_label(new_r, new_st) if s.gd != null else ("Realm %d" % new_r)
	var bt_eid: String = s.db.log_event(
		s.year,
		s.season,
		"tick_breakthrough",
		"%s đột phá cảnh giới %s." % [pname, r_label],
		[pid],
		[loc_id] if loc_id != "" else [],
		[],
		{
			"news": true,
			"newsworthy": true,
			"divine": true,
			"category": "cultivation",
			"person_id": pid,
			"realm_index": new_r,
			"stage": new_st,
			"from_realm_index": cur_r,
			"cause_ref": intervention_id,
			"text_key": "history.tick_breakthrough",
			"text_params": {"a": pid, "a_name": pname, "realm": r_label, "realm_index": new_r},
		}
	)
	var audit: Dictionary = _commit_audit(
		s,
		"advance_realm",
		pre_count,
		[pid],
		[pid],
		"history.divine_advance_realm",
		{"person": pname, "realm": r_label, "realm_index": new_r},
		"Thiên đạo điểm hóa %s tiến nhập %s." % [pname, r_label],
		pv.before,
		pv.after,
		{"realm_index": new_r, "stage": new_st},
		{"realm_index": new_r, "stage": new_st, "from_realm_index": cur_r},
		[{"kind": "tick_breakthrough", "person_id": pid, "realm_index": new_r, "stage": new_st, "event_id": bt_eid, "cause_ref": intervention_id}],
		bumped_rev,
		[loc_id] if loc_id != "" else []
	)
	return {
		"ok": true,
		"op": "advance_realm",
		"target_id": pid,
		"before": pv.before,
		"after": pv.after,
		"breakthrough_event_id": bt_eid,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 6: grant_technique -------------------------------------------------------


static func _find_cong_phap_template(gd: GameData, technique_id: String) -> Dictionary:
	if gd == null or technique_id == "":
		return {}
	var cfg: Dictionary = gd.cong_phap_file()
	for raw_t in Array(cfg.get("templates", [])):
		if raw_t is Dictionary and str((raw_t as Dictionary).get("id", "")) == technique_id:
			return raw_t as Dictionary
	return {}


static func _preview_grant_technique(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var tech_id: String = str(params.get("technique_id", "")).strip_edges()
	if tech_id == "":
		return _err("missing_technique_id", "Missing technique_id.")
	var tpl: Dictionary = _find_cong_phap_template(s.gd, tech_id)
	if tpl.is_empty():
		return _err("unknown_technique", "Unknown technique '%s'." % tech_id, {"technique_id": tech_id})
	var cur_techs: Dictionary = (
		s.player.techniques
		if _is_embodied_player(s, pid)
		else (rec.get("techniques", {}) as Dictionary if rec.get("techniques") is Dictionary else {})
	)
	var already: bool = cur_techs.has(tech_id)
	return {
		"ok": true,
		"op": "grant_technique",
		"target_id": pid,
		"technique_id": tech_id,
		"technique_name": str(tpl.get("name", tech_id)),
		"before": cur_techs.size(),
		"after": cur_techs.size() if already else cur_techs.size() + 1,
		"delta": 0 if already else 1,
		"noop": already,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_grant_technique(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_grant_technique(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var tech_id: String = str(pv.technique_id)
	if bool(pv.get("noop", false)):
		return _noop("grant_technique", pv.before, pv.after, {"target_id": pid, "technique_id": tech_id})

	var pre_count: int = _pre_intervention_count(s.db)
	var tpl: Dictionary = _find_cong_phap_template(s.gd, tech_id)
	var fac: ItemFactory = s.items if s.items != null else ItemFactory.new(s.gd)
	var manual: Dictionary = fac.manual_from_template(tpl)
	if bool(params.get("adapted_copy", false)):
		manual["adapted_copy"] = true
	var equip_main: bool = bool(params.get("equip_main", false))
	var bumped_rev: bool = false

	if _is_embodied_player(s, pid):
		CongPhap.learn(s.player, manual)
		if s.player.main_tech == "" or equip_main:
			s.player.main_tech = tech_id
		s._sync_and_rate()
		bumped_rev = true
	else:
		_sync_person_before_write(s.db, pid, false)
		var rec: Dictionary = s.db.get_record("people", pid)
		var c_tmp := Character.from_dict(rec)
		CongPhap.learn(c_tmp, manual)
		rec["techniques"] = c_tmp.techniques.duplicate(true)
		if str(rec.get("main_tech", "")) == "" or equip_main:
			rec["main_tech"] = tech_id
		s.db.put("people", rec)
		s.db.mark_s2_dirty(pid)
		s.db.mark_hook_dirty(pid)
		if s.builds != null:
			s.builds.refresh_power(pid)

	var pname: String = str(_peek_pure(s.db, "people", pid).get("name", pid))
	var tname: String = str(tpl.get("name", tech_id))
	var audit: Dictionary = _commit_audit(
		s,
		"grant_technique",
		pre_count,
		[pid],
		[pid],
		"history.divine_grant_technique",
		{"person": pname, "technique": tname},
		"Thiên đạo truyền thụ công pháp %s cho %s." % [tname, pname],
		pv.before,
		pv.after,
		tech_id,
		{"technique_id": tech_id},
		[],
		bumped_rev
	)
	return {
		"ok": true,
		"op": "grant_technique",
		"target_id": pid,
		"technique_id": tech_id,
		"technique_name": tname,
		"before": pv.before,
		"after": pv.after,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 7: restore_vitality ------------------------------------------------------


static func _removable_health_traits_pure(rec: Dictionary) -> Array:
	var out: Array = []
	var nt_v: Variant = rec.get("npc_traits", null)
	if nt_v is Dictionary:
		var hv: Variant = (nt_v as Dictionary).get("health", null)
		if hv is Array:
			for h in hv as Array:
				var hs: String = str(h).strip_edges()
				if hs != "" and hs != "waning_years":
					out.append(hs)
		elif hv is String:
			var hs2: String = (hv as String).strip_edges()
			if hs2 != "" and hs2 != "waning_years":
				out.append(hs2)
	return out


static func _has_ailment_fields_pure(rec: Dictionary) -> bool:
	for k in ["injuries", "ailments", "trauma", "poison"]:
		if not rec.has(k):
			continue
		var v: Variant = rec[k]
		if v is Array and not (v as Array).is_empty():
			return true
		if v is Dictionary and not (v as Dictionary).is_empty():
			return true
		if (v is int or v is float) and float(v) > 0.0:
			return true
		if v is String and (v as String).strip_edges() != "":
			return true
		if v is bool and bool(v):
			return true
	return false


static func _preview_restore_vitality(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var is_pl: bool = _is_embodied_player(s, pid)
	var cur_vit: float = s.player.vitality if is_pl else float(rec.get("vitality", 1.0))
	var cur_dd: float = s.player.dan_doc if is_pl else float(rec.get("dan_doc", 0.0))
	var cur_tm: float = s.player.tam_ma if is_pl else float(rec.get("tam_ma", 0.0))
	var h_traits: Array = _removable_health_traits_pure(
		{"npc_traits": s.player.npc_traits} if is_pl else rec
	)
	var has_ail: bool = _has_ailment_fields_pure(rec)
	var noop: bool = (
		cur_vit >= 1.0 - 1e-6
		and cur_dd <= 1e-6
		and cur_tm <= 1e-6
		and h_traits.is_empty()
		and not has_ail
	)
	return {
		"ok": true,
		"op": "restore_vitality",
		"target_id": pid,
		"before": {"vitality": cur_vit, "dan_doc": cur_dd, "tam_ma": cur_tm, "health_traits": h_traits},
		"after": {"vitality": 1.0, "dan_doc": 0.0, "tam_ma": 0.0, "health_traits": []},
		"delta": 1.0 - cur_vit,
		"noop": noop,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_restore_vitality(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_restore_vitality(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	if bool(pv.get("noop", false)):
		return _noop("restore_vitality", pv.before, pv.after, {"target_id": pid})

	var pre_count: int = _pre_intervention_count(s.db)
	var is_pl: bool = _is_embodied_player(s, pid)
	var bumped_rev: bool = false
	_sync_person_before_write(s.db, pid, false)
	var rec: Dictionary = s.db.get_record("people", pid)
	rec["vitality"] = 1.0
	rec["dan_doc"] = 0.0
	rec["tam_ma"] = 0.0
	for k in ["injuries", "ailments", "trauma", "poison"]:
		rec.erase(k)
	for hid in _removable_health_traits_pure(rec):
		NpcTraits.remove_v2(s.gd, rec, str(hid), s.season_index(), s.db)
	if is_pl:
		s.player.vitality = 1.0
		s.player.dan_doc = 0.0
		s.player.tam_ma = 0.0
		var tmp_p := {"npc_traits": s.player.npc_traits.duplicate(true)}
		for hid_p in _removable_health_traits_pure(tmp_p):
			NpcTraits.remove_v2(s.gd, tmp_p, str(hid_p), s.season_index(), s.db)
		s.player.npc_traits = (tmp_p.get("npc_traits", {}) as Dictionary).duplicate(true)
		for k_pl in ["injuries", "ailments", "trauma", "poison"]:
			rec.erase(k_pl)
			if s.player.has_meta(StringName(k_pl)):
				s.player.remove_meta(StringName(k_pl))
		s.db.put("people", rec)
		s._sync_and_rate()
		bumped_rev = true
	else:
		s.db.put("people", rec)
		s.db.mark_s2_dirty(pid)
		s.db.mark_hook_dirty(pid)
		if s.builds != null:
			s.builds.refresh_power(pid)

	var pname: String = str(_peek_pure(s.db, "people", pid).get("name", pid))
	var audit: Dictionary = _commit_audit(
		s,
		"restore_vitality",
		pre_count,
		[pid],
		[pid],
		"history.divine_restore_vitality",
		{"person": pname},
		"Thiên đạo chữa lành thương thế và phục hồi khí huyết cho %s." % pname,
		pv.before,
		pv.after,
		float(pv.delta),
		{},
		[],
		bumped_rev
	)
	return {
		"ok": true,
		"op": "restore_vitality",
		"target_id": pid,
		"before": pv.before,
		"after": pv.after,
		"realized_delta": float(pv.delta),
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 8: adjust_lifespan -------------------------------------------------------


static func _base_lifespan_for_person(gd: GameData, rec: Dictionary, realm_idx: int) -> float:
	var base_l: float = float(gd.realm(realm_idx).get("lifespan", 120.0)) if gd != null else 120.0
	var life_pct: float = ProgressionEdges.npc_perk_lifespan_pct(rec, gd) if gd != null else 0.0
	if life_pct != 0.0:
		base_l *= maxf(0.0, 1.0 + life_pct / 100.0)
	return maxf(1.0, base_l)


static func _effective_lifespan(
	gd: GameData, rec: Dictionary, realm_idx: int, bonus: float, life_floor: float
) -> float:
	var base_l: float = _base_lifespan_for_person(gd, rec, realm_idx)
	if bonus >= 0.0:
		var curved: float = (
			CultivationRules.lifespan_bonus_curved(gd, realm_idx, bonus) if gd != null else bonus
		)
		return maxf(life_floor, base_l + curved)
	return maxf(life_floor, base_l + bonus)


static func _preview_adjust_lifespan(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var d_chk: Dictionary = _parse_finite_float(params.get("delta_years", NAN))
	if not bool(d_chk.ok):
		return _err("invalid_amount", "delta_years must be a finite number.")
	var bounds: Vector3 = _lifespan_bounds(s)
	var raw_delta: float = float(d_chk.value)
	var clamped_delta: float = clampf(raw_delta, bounds.x, bounds.y)
	var life_floor: float = bounds.z
	var is_pl: bool = _is_embodied_player(s, pid)
	var realm_idx: int = s.player.realm_index if is_pl else int(rec.get("realm_index", 0))
	var cur_age: float = _peek_canonical_age(s, pid)
	var cur_bonus: float = s.player.lifespan_bonus if is_pl else float(rec.get("lifespan_bonus", 0.0))
	var base_l: float = _base_lifespan_for_person(s.gd, rec, realm_idx)
	var before_life: float = _effective_lifespan(s.gd, rec, realm_idx, cur_bonus, life_floor)
	var raw_new_bonus: float = cur_bonus + clamped_delta
	var new_bonus: float = maxf(raw_new_bonus, life_floor - base_l) if raw_new_bonus < 0.0 else raw_new_bonus
	var after_life: float = _effective_lifespan(s.gd, rec, realm_idx, new_bonus, life_floor)
	var fatal: bool = after_life <= cur_age
	var noop: bool = is_zero_approx(clamped_delta) or (is_zero_approx(new_bonus - cur_bonus) and not fatal)
	var warnings: Array = []
	if not is_equal_approx(raw_delta, clamped_delta):
		warnings.append("clamped_to_lifespan_bounds")
	if fatal:
		warnings.append("fatal_lifespan_exhaustion")
	return {
		"ok": true,
		"op": "adjust_lifespan",
		"target_id": pid,
		"is_player": is_pl,
		"age": cur_age,
		"before": before_life,
		"after": after_life,
		"before_bonus": cur_bonus,
		"after_bonus": new_bonus,
		"delta": after_life - before_life,
		"clamped_delta_years": clamped_delta,
		"fatal": fatal,
		"noop": noop,
		"warnings": warnings,
		"irreversible": fatal,
	}


static func _apply_adjust_lifespan(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_adjust_lifespan(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	if bool(pv.get("noop", false)):
		return _noop("adjust_lifespan", pv.before, pv.after, {"target_id": pid, "fatal": false})

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var is_pl: bool = bool(pv.is_player)
	var bounds: Vector3 = _lifespan_bounds(s)
	var life_floor: float = bounds.z

	# Sync age & purse strictly before reading canonical age / writing people record.
	_sync_person_before_write(s.db, pid, true)
	var rec: Dictionary = s.db.get_record("people", pid)
	var realm_idx: int = s.player.realm_index if is_pl else int(rec.get("realm_index", 0))
	var cur_age: float = s.player.age if is_pl else float(rec.get("age", 16.0))
	var cur_bonus: float = s.player.lifespan_bonus if is_pl else float(rec.get("lifespan_bonus", 0.0))
	var clamped_delta: float = float(pv.clamped_delta_years)
	var base_l: float = _base_lifespan_for_person(s.gd, rec, realm_idx)
	var before_life: float = _effective_lifespan(s.gd, rec, realm_idx, cur_bonus, life_floor)
	var raw_new_bonus: float = cur_bonus + clamped_delta
	var new_bonus: float = maxf(raw_new_bonus, life_floor - base_l) if raw_new_bonus < 0.0 else raw_new_bonus
	var after_life: float = _effective_lifespan(s.gd, rec, realm_idx, new_bonus, life_floor)
	var fatal: bool = after_life <= cur_age

	var wctx: Dictionary = _open_conservation_window(s, false)
	var ledger: MoneyLedger = wctx.get("ledger", null) as MoneyLedger
	var pname: String = str(rec.get("name", pid))

	if is_pl:
		s.player.lifespan_bonus = new_bonus
		if fatal:
			# CRITICAL SELF-TARGET RULE: NEVER call WorldTicker.npc_death() on is_player == true!
			s.sync_player(false)
			var audit_self: Dictionary = _commit_audit(
				s,
				"adjust_lifespan",
				pre_count,
				[pid],
				[pid],
				"history.divine_adjust_lifespan",
				{"person": pname, "delta": clamped_delta},
				"Thiên đạo đoạt thọ %s, thọ nguyên cạn kiệt." % pname,
				before_life,
				after_life,
				after_life - before_life,
				{"fatal": true, "self_target": true},
				[{"kind": "divine_death", "person_id": pid, "cause_ref": intervention_id}],
				true
			)
			SessionSuccession.end_life(s, "Thiên đạo đoạt thọ", "", "divine_lifespan")
			var finalized: bool = false
			var fin_res: Dictionary = {}
			if bool(params.get("auto_finalize", true)):
				fin_res = s.finalize_sandbox_death()
				finalized = bool(fin_res.get("ok", false))
			else:
				s._bump_state_revision()
			var win_self: Dictionary = _check_conservation_window(wctx)
			return {
				"ok": true,
				"op": "adjust_lifespan",
				"target_id": pid,
				"self_target": true,
				"fatal": true,
				"finalized": finalized,
				"sandbox_death": finalized,
				"needs_finalize_sandbox_death": not finalized,
				"session_mode": s.get_session_mode(),
				"playthrough_status": s.playthrough_status,
				"before": before_life,
				"after": after_life,
				"before_bonus": cur_bonus,
				"after_bonus": new_bonus,
				"realized_delta": after_life - before_life,
				"intervention_id": audit_self.intervention_id,
				"event_id": audit_self.event_id,
				"conservation": win_self,
				"events": audit_self.events,
			}
		s._sync_and_rate()
		var win_pl_ok: Dictionary = _check_conservation_window(wctx)
		var audit_pl: Dictionary = _commit_audit(
			s,
			"adjust_lifespan",
			pre_count,
			[pid],
			[pid],
			"history.divine_adjust_lifespan",
			{"person": pname, "delta": clamped_delta},
			"Thiên đạo điều chỉnh thọ nguyên %s (%+.0f năm)." % [pname, clamped_delta],
			before_life,
			after_life,
			after_life - before_life,
			{"fatal": false, "self_target": true},
			[],
			true
		)
		return {
			"ok": true,
			"op": "adjust_lifespan",
			"target_id": pid,
			"self_target": true,
			"fatal": false,
			"before": before_life,
			"after": after_life,
			"before_bonus": cur_bonus,
			"after_bonus": new_bonus,
			"realized_delta": after_life - before_life,
			"intervention_id": audit_pl.intervention_id,
			"event_id": audit_pl.event_id,
			"conservation": win_pl_ok,
			"events": audit_pl.events,
		}

	# Non-player NPC target
	rec["lifespan_bonus"] = new_bonus
	s.db.put("people", rec)
	s.db.mark_s2_dirty(pid)
	var death_eids: Array = []
	var extra_events: Array = []
	if fatal:
		var tkr: WorldTicker = _get_ticker(s)
		var rname: String = str(s.gd.realm(realm_idx).get("name", "")) if s.gd != null else ""
		death_eids = tkr.npc_death(
			rec,
			s.year,
			s.season,
			"Thiên đạo đoạt thọ",
			"divine",
			"",
			"divine_death",
			{"a": pid, "person": pname, "realm": rname, "realm_index": realm_idx, "cause_ref": intervention_id},
			null,
			null,
			ledger
		)
		if not death_eids.is_empty():
			var dev0: Dictionary = s.db.get_record("events", str(death_eids[0]))
			if not dev0.is_empty():
				dev0["text"] = "%s (%s) thọ nguyên cạn kiệt dưới thiên mệnh." % [pname, rname]
				var dd0: Dictionary = dev0.get("data", {}) as Dictionary if dev0.get("data") is Dictionary else {}
				dd0["text_id"] = "history.divine_death"
				dd0["text_key"] = "history.divine_death"
				dev0["data"] = dd0
				s.db.put("events", dev0)
		_stamp_events_cause_ref(s.db, death_eids, intervention_id)
		# Immediately run TieTick so dead ties resolve synchronously between ticks.
		TieTick.run(s.gd, s.db, s.season_index())
		extra_events.append({
			"kind": "divine_death",
			"person_id": pid,
			"event_id": str(death_eids[0]) if not death_eids.is_empty() else "",
			"event_ids": death_eids.duplicate(),
			"cause_ref": intervention_id,
		})
	var win_check: Dictionary = _check_conservation_window(wctx)
	var audit: Dictionary = _commit_audit(
		s,
		"adjust_lifespan",
		pre_count,
		[pid],
		[pid],
		"history.divine_adjust_lifespan",
		{"person": pname, "delta": clamped_delta},
		(
			"Thiên đạo đoạt thọ %s, thọ nguyên cạn kiệt." % pname
			if fatal
			else "Thiên đạo điều chỉnh thọ nguyên %s (%+.0f năm)." % [pname, clamped_delta]
		),
		before_life,
		after_life,
		after_life - before_life,
		{"fatal": fatal, "death_event_ids": death_eids.duplicate()},
		extra_events,
		false
	)
	return {
		"ok": true,
		"op": "adjust_lifespan",
		"target_id": pid,
		"fatal": fatal,
		"before": before_life,
		"after": after_life,
		"before_bonus": cur_bonus,
		"after_bonus": new_bonus,
		"realized_delta": after_life - before_life,
		"death_event_ids": death_eids,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 9: edit_trait ------------------------------------------------------------


static func _person_has_trait_pure(nt: Dictionary, cat: Dictionary, tid: String) -> bool:
	var k: String = str(cat.kind.get(tid, ""))
	match k:
		"gained":
			for e in Array(nt.get("gained", [])):
				var eid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
				if eid == tid:
					return true
		"talent":
			for e in Array(nt.get("talent", [])):
				var eid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
				if eid == tid:
					return true
		"coping":
			var cop: Variant = nt.get("coping", {})
			if cop is Dictionary:
				return str((cop as Dictionary).get("id", "")) == tid
			return str(cop) == tid
		"lifestyle", "upbringing":
			return str(nt.get(k, "")) == tid
		_:
			var v: Variant = nt.get(k, [])
			if v is Array:
				return (v as Array).has(tid)
			if v is String:
				return str(v) == tid
	return false


static func _preview_edit_trait(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var add_id: String = str(params.get("add_trait", "")).strip_edges()
	var rem_id: String = str(params.get("remove_trait", "")).strip_edges()
	if add_id == "" and rem_id == "":
		return _err("missing_trait", "Specify add_trait and/or remove_trait.")
	var cat: Dictionary = NpcTraits.catalogue(s.gd)
	if add_id != "" and not (cat.by_id as Dictionary).has(add_id):
		return _err("unknown_trait", "Unknown trait '%s'." % add_id, {"trait_id": add_id})
	if rem_id != "" and not (cat.by_id as Dictionary).has(rem_id):
		return _err("unknown_trait", "Unknown trait '%s'." % rem_id, {"trait_id": rem_id})
	var nt: Dictionary = (
		s.player.npc_traits
		if _is_embodied_player(s, pid)
		else (rec.get("npc_traits", {}) as Dictionary if rec.get("npc_traits") is Dictionary else {})
	)
	var has_add: bool = add_id != "" and _person_has_trait_pure(nt, cat, add_id)
	var has_rem: bool = rem_id != "" and _person_has_trait_pure(nt, cat, rem_id)
	var noop: bool = (add_id == "" or has_add) and (rem_id == "" or not has_rem)
	return {
		"ok": true,
		"op": "edit_trait",
		"target_id": pid,
		"add_trait": add_id,
		"remove_trait": rem_id,
		"before": {"has_add": has_add, "has_remove": has_rem},
		"after": {"has_add": add_id != "", "has_remove": false},
		"delta": (1 if (add_id != "" and not has_add) else 0) - (1 if has_rem else 0),
		"noop": noop,
		"warnings": [],
		"irreversible": false,
	}


static func _remove_any_trait(gd: GameData, db: WorldDB, rec: Dictionary, cat: Dictionary, tid: String, now_s: int) -> bool:
	var k: String = str(cat.kind.get(tid, ""))
	if k in ["path", "lifestyle", "health", "coping"]:
		return NpcTraits.remove_v2(gd, rec, tid, now_s, db)
	if not (rec.get("npc_traits") is Dictionary):
		return false
	var nt: Dictionary = rec["npc_traits"] as Dictionary
	match k:
		"gained":
			var kept: Array = []
			var found: bool = false
			for e in Array(nt.get("gained", [])):
				var eid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
				if eid == tid:
					found = true
				else:
					kept.append(e)
			if found:
				nt["gained"] = kept
			return found
		"talent":
			var kept_t: Array = []
			var found_t: bool = false
			for e in Array(nt.get("talent", [])):
				var eid: String = str((e as Dictionary).get("id", "")) if e is Dictionary else str(e)
				if eid == tid:
					found_t = true
				else:
					kept_t.append(e)
			if found_t:
				nt["talent"] = kept_t
			return found_t
		"upbringing":
			if str(nt.get("upbringing", "")) == tid:
				nt["upbringing"] = ""
				return true
			return false
		"personality", "callings", "fate":
			var arr: Array = Array(nt.get(k, [])).duplicate()
			if arr.has(tid):
				arr.erase(tid)
				nt[k] = arr
				return true
			return false
	return false


static func _add_any_trait(
	gd: GameData, db: WorldDB, rec: Dictionary, cat: Dictionary, tid: String, now_s: int, tier: int = 1
) -> String:
	var k: String = str(cat.kind.get(tid, ""))
	if k == "gained":
		return NpcTraits.grant(gd, rec, tid, now_s, "", db)
	if k in ["path", "lifestyle", "health", "coping"]:
		return NpcTraits.grant_v2(gd, rec, tid, now_s, db)
	if k == "talent":
		return NpcTraits.add_talent(gd, rec, tid, clampi(tier, 1, 3), 3)
	if not (rec.get("npc_traits") is Dictionary):
		rec["npc_traits"] = {}
	var nt: Dictionary = rec["npc_traits"] as Dictionary
	var tdef: Dictionary = (cat.by_id as Dictionary).get(tid, {}) as Dictionary
	var opp: String = str(tdef.get("opposed", ""))
	if k == "upbringing":
		if str(nt.get("upbringing", "")) == tid:
			return "refreshed"
		nt["upbringing"] = tid
		return "granted"
	if k in ["personality", "callings", "fate"]:
		var arr: Array = Array(nt.get(k, [])).duplicate()
		if arr.has(tid):
			return "refreshed"
		# Enforce opposed-trait hygiene.
		var replaced: bool = false
		for i in arr.size():
			var ex: String = str(arr[i])
			var ex_opp: String = str(((cat.by_id as Dictionary).get(ex, {}) as Dictionary).get("opposed", ""))
			if (opp != "" and ex == opp) or (ex_opp != "" and ex_opp == tid):
				arr[i] = tid
				replaced = true
				break
		if not replaced:
			if arr.size() >= 2:
				arr.remove_at(0)
			arr.append(tid)
		nt[k] = arr
		return "replaced" if replaced else "granted"
	return "refused"


static func _apply_edit_trait(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_edit_trait(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var add_id: String = str(pv.add_trait)
	var rem_id: String = str(pv.remove_trait)
	if bool(pv.get("noop", false)):
		return _noop("edit_trait", pv.before, pv.after, {"target_id": pid, "add_trait": add_id, "remove_trait": rem_id})

	var pre_count: int = _pre_intervention_count(s.db)
	var cat: Dictionary = NpcTraits.catalogue(s.gd)
	var is_pl: bool = _is_embodied_player(s, pid)
	_sync_person_before_write(s.db, pid, false)
	var rec: Dictionary = s.db.get_record("people", pid)
	if is_pl:
		rec["npc_traits"] = s.player.npc_traits.duplicate(true)

	var removed_ok: bool = false
	if rem_id != "":
		removed_ok = _remove_any_trait(s.gd, s.db, rec, cat, rem_id, s.season_index())
	var add_status: String = ""
	if add_id != "":
		add_status = _add_any_trait(
			s.gd, s.db, rec, cat, add_id, s.season_index(), int(params.get("tier", 1))
		)
		if add_status == "refused" and not removed_ok:
			return _err("trait_refused", "Trait '%s' could not be applied due to slot or conflict rules." % add_id)

	var changed: bool = removed_ok or (add_status in ["granted", "replaced", "coping_fallback"])
	if not changed:
		return _noop("edit_trait", pv.before, pv.after, {"target_id": pid, "add_trait": add_id, "remove_trait": rem_id})

	var bumped_rev: bool = false
	if is_pl:
		s.player.npc_traits = (rec.get("npc_traits", {}) as Dictionary).duplicate(true)
		s.db.put("people", rec)
		s._sync_and_rate()
		bumped_rev = true
	else:
		s.db.put("people", rec)
		s.db.mark_s2_dirty(pid)
		s.db.mark_hook_dirty(pid)
		if s.builds != null:
			s.builds.refresh_power(pid)

	var pname: String = str(rec.get("name", pid))
	var audit: Dictionary = _commit_audit(
		s,
		"edit_trait",
		pre_count,
		[pid],
		[pid],
		"history.divine_edit_trait",
		{"person": pname, "add_trait": add_id, "remove_trait": rem_id},
		"Thiên đạo cải biến mệnh cách của %s." % pname,
		pv.before,
		{"added": add_id if add_status in ["granted", "replaced", "coping_fallback"] else "", "removed": rem_id if removed_ok else ""},
		add_status if add_id != "" else "removed",
		{"add_trait": add_id, "remove_trait": rem_id},
		[],
		bumped_rev
	)
	return {
		"ok": true,
		"op": "edit_trait",
		"target_id": pid,
		"add_trait": add_id,
		"remove_trait": rem_id,
		"add_status": add_status,
		"removed": removed_ok,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 10: trigger_tribulation --------------------------------------------------


static func _estimate_tribulation_odds_pure(s: GameSession, pid: String, step_id: String) -> Dictionary:
	return TribulationRunner.estimate_npc_odds(s.db, s.gd, pid, step_id, s.tree)


static func _preview_trigger_tribulation(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	if _is_embodied_player(s, pid):
		return _err(
			"cannot_target_embodied_player",
			"Detach to Observer Mode first or undergo Heavenly Tribulation directly in mortal play.",
			{"target_id": pid}
		)
	var step_id: String = str(params.get("step_id", "")).strip_edges()
	var odds: Dictionary = _estimate_tribulation_odds_pure(s, pid, step_id)
	if not bool(odds.get("ok", false)):
		return _err(str(odds.get("reason", "no_tribulation_step")), "Target cannot undergo this tribulation.", odds)
	return {
		"ok": true,
		"op": "trigger_tribulation",
		"target_id": pid,
		"before": {"realm_index": int(odds.get("current_realm", 0)), "alive": true},
		"after": {"target_realm": int(odds.get("target_realm", 0)), "survival_chance": float(odds.get("survival_chance", 0.5))},
		"delta": 1,
		"odds": odds,
		"warnings": ["lethal_on_failure"],
		"irreversible": true,
	}


static func _apply_trigger_tribulation(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_trigger_tribulation(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var step_id: String = str(params.get("step_id", "")).strip_edges()
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "trigger_tribulation", pid)

	_sync_person_before_write(s.db, pid, true)
	var wctx: Dictionary = _open_conservation_window(s, false)
	var ledger: MoneyLedger = wctx.get("ledger", null) as MoneyLedger
	var run_opts := {
		"step_id": step_id,
		"abs_season": s.season_index(),
		"year": s.year,
		"season": s.season,
		"builds": s.builds,
		"tree": s.tree,
		"seed_str": str(s.seed_value),
		"cause_ref": intervention_id,
		"defer_death_event": true,
	}
	if params.has("use_odds_roll"):
		run_opts["use_odds_roll"] = bool(params["use_odds_roll"])
	var res: Dictionary = TribulationRunner.npc_run(s.db, s.gd, pid, local_rng, run_opts)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("reason", "tribulation_failed")), "Tribulation could not be executed.", res)

	var survived: bool = bool(res.get("survived", false))
	var fatal: bool = bool(res.get("fatal", false))
	var death_eids: Array = []
	var extra_events: Array = []
	if fatal:
		_sync_person_before_write(s.db, pid, true)
		var rec: Dictionary = s.db.get_record("people", pid)
		var r_idx: int = int(rec.get("realm_index", 0))
		var r_name: String = str(s.gd.realm(r_idx).get("name", "")) if s.gd != null else ""
		var pname_d: String = str(rec.get("name", pid))
		var step_disp: String = str(res.get("step_name", step_id))
		var fw_n: int = maxi(1, int(res.get("fatal_wave", 1)))
		var d_params: Dictionary = (
			(res.get("death_event_params") as Dictionary).duplicate(true)
			if res.get("death_event_params") is Dictionary
			else {}
		)
		d_params["a"] = pid
		d_params["person"] = pname_d
		d_params["realm"] = r_name
		d_params["realm_index"] = r_idx
		d_params["step"] = step_disp
		d_params["fatal_wave"] = fw_n
		d_params["cause_ref"] = intervention_id
		var tkr: WorldTicker = _get_ticker(s)
		death_eids = tkr.npc_death(
			rec,
			s.year,
			s.season,
			"Độ kiếp thất bại",
			"tribulation",
			"",
			"tribulation_death",
			d_params,
			null,
			null,
			ledger
		)
		if not death_eids.is_empty():
			var d_ev: Dictionary = s.db.get_record("events", str(death_eids[0]))
			if not d_ev.is_empty():
				d_ev["text"] = "%s vẫn lạc dưới %s (kiếp thứ %d)." % [pname_d, step_disp, fw_n]
				d_ev["text_key"] = "history.tribulation_death"
				var d_data: Dictionary = d_ev.get("data", {}) as Dictionary if d_ev.get("data") is Dictionary else {}
				d_data["text_id"] = "history.tribulation_death"
				d_data["text_key"] = "history.tribulation_death"
				d_data["text_params"] = d_params.duplicate(true)
				d_data["step_id"] = str(res.get("step_id", step_id))
				d_data["fatal_wave"] = fw_n
				d_ev["data"] = d_data
				s.db.put("events", d_ev)
		_stamp_events_cause_ref(s.db, death_eids, intervention_id)
		TieTick.run(s.gd, s.db, s.season_index())
		extra_events.append({
			"kind": "tribulation_death",
			"person_id": pid,
			"event_id": str(death_eids[0]) if not death_eids.is_empty() else "",
			"death_event_ids": death_eids.duplicate(),
			"cause_ref": intervention_id,
		})
	else:
		extra_events.append({
			"kind": "tribulation_breakthrough",
			"person_id": pid,
			"realm_index": int(res.get("new_realm", 0)),
			"event_id": str(res.get("event_id", "")),
			"cause_ref": intervention_id,
		})

	var win_check: Dictionary = _check_conservation_window(wctx)
	var pname: String = str(_peek_pure(s.db, "people", pid).get("name", pid))
	var new_r: int = int(res.get("new_realm", int(res.get("current_realm", 0))))
	var audit: Dictionary = _commit_audit(
		s,
		"trigger_tribulation",
		pre_count,
		[pid],
		[pid],
		"history.divine_trigger_tribulation",
		{"person": pname, "survived": survived, "step": str(res.get("step_name", step_id))},
		(
			"Thiên đạo giáng thiên kiếp xuống %s — vượt kiếp thành công." % pname
			if survived
			else "Thiên đạo giáng thiên kiếp xuống %s — vẫn lạc dưới lôi kiếp." % pname
		),
		pv.before,
		{"survived": survived, "fatal": fatal, "new_realm": new_r},
		"survived" if survived else "fatal",
		{"survived": survived, "fatal": fatal, "realm_index": new_r},
		extra_events,
		false
	)
	return {
		"ok": true,
		"op": "trigger_tribulation",
		"target_id": pid,
		"survived": survived,
		"fatal": fatal,
		"result": res,
		"death_event_ids": death_eids,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 11: trigger_event --------------------------------------------------------


static func _lookup_event_template_pure(s: GameSession, event_id: String) -> Dictionary:
	if s == null or event_id == "":
		return {}
	if s.event_engine != null and s.event_engine._templates != null:
		var hit: Dictionary = s.event_engine._templates.get_template(event_id)
		if not hit.is_empty():
			return hit
	if s.gd == null or s.gd.registry == null:
		return {}
	for fname in ["events_templates", "events_hooks", "events_stories"]:
		if not s.gd.registry.has_file(fname):
			continue
		var doc: Dictionary = s.gd.file(fname)
		for raw_t in Array(doc.get("templates", [])):
			if raw_t is Dictionary and str((raw_t as Dictionary).get("id", "")) == event_id:
				return raw_t as Dictionary
	return {}


static func _is_template_npc_capable(tpl: Dictionary) -> bool:
	if tpl.is_empty():
		return false
	return bool(tpl.get("npc_capable", false)) or (typeof(tpl.get("npc")) == TYPE_BOOL and bool(tpl.get("npc")))


static func _build_event_eligibility_pack_pure(s: GameSession, rec: Dictionary, pid: String) -> Dictionary:
	var place_id: String = str(rec.get("location_id", "")).strip_edges()
	var place: Dictionary = _peek_pure(s.db, "places", place_id) if place_id != "" else {}
	var sect_id: String = str(rec.get("sect_id", "")).strip_edges()
	var sect: Dictionary = _peek_pure(s.db, "sects", sect_id) if sect_id != "" else {}
	var realm_idx: int = int(rec.get("realm_index", 0))
	var ptype: String = str(place.get("type", ""))
	var pkind: String = str(place.get("kind", ""))
	if pkind == "" and s.gd != null:
		pkind = EventConditions.place_kind_of(place, s.gd)
	var biome_v: String = str(place.get("biome", ""))
	if biome_v == "" and place.get("qi") is Dictionary:
		biome_v = str((place["qi"] as Dictionary).get("part_biome", ""))
	var cd_pct: float = (
		s.event_engine.npc_co_duyen_pct(s.gd, rec)
		if (s.event_engine != null and s.gd != null)
		else 0.0
	)
	var env := {
		"root": rec,
		"other": {},
		"place": place,
		"sect": sect,
		"story": {},
		"now_season": s.season_index(),
		"year": s.year,
		"season": s.season,
		"edge": false,
		"co_duyen_left": 0,
		"co_duyen_pct": cd_pct,
		"biome": biome_v,
		"travel_mode": "",
		"extra": {
			"at_bottleneck": false,
			"talisman_used": bool(rec.get("talisman_used", false)),
			"has_insight": bool(rec.get("has_insight", false)),
		},
	}
	var tmp_ctx := {
		"year": s.year,
		"season": s.season,
		"now_season": s.season_index(),
		"edge": false,
		"co_duyen_left": 0,
		"co_duyen_pct": cd_pct,
		"player": {
			"id": pid,
			"realm_index": realm_idx,
			"at_bottleneck": false,
			"tam_ma": float(rec.get("tam_ma", 0.0)),
		},
		"place": {"id": place_id, "type": ptype},
		"sect": {"id": sect_id},
	}
	return {"env": env, "ctx": tmp_ctx, "ptype": ptype, "pkind": pkind}


static func _is_template_eligible_for_person_pure(s: GameSession, tpl: Dictionary, rec: Dictionary, pid: String) -> bool:
	if s == null or s.db == null or tpl.is_empty():
		return false
	if not EventStore.can_fire_pacing(s.db, s.gd, tpl, pid, s.season_index(), false):
		return false
	if s.event_engine == null or s.event_engine._templates == null:
		return false
	var pack: Dictionary = _build_event_eligibility_pack_pure(s, rec, pid)
	var w: float = s.event_engine._templates.eligible_weight(
		tpl, pack.ctx as Dictionary, pack.env as Dictionary, str(pack.ptype), str(pack.pkind)
	)
	return w > 0.0


## Pure read-only catalog of real NPC-capable event templates (optionally filtered for eligibility
## against [param target_id]). Reads strictly via [method WorldDB.table_view] with zero mutation.
static func list_npc_eligible_events(s: GameSession, target_id: String = "") -> Array:
	var out: Array = []
	if s == null or s.gd == null:
		return out
	var templates: Array = []
	if s.event_engine != null and s.event_engine._templates != null:
		templates = s.event_engine._templates.npc_capable_templates()
	elif s.gd.registry != null:
		for fname in ["events_templates", "events_hooks"]:
			if not s.gd.registry.has_file(fname):
				continue
			for raw_t in Array(s.gd.file(fname).get("templates", [])):
				if raw_t is Dictionary and _is_template_npc_capable(raw_t as Dictionary):
					templates.append(raw_t)
	var clean_pid: String = target_id.strip_edges()
	var rec: Dictionary = {}
	var filter_by_target: bool = false
	var pack: Dictionary = {}
	if clean_pid != "" and s.db != null:
		rec = _peek_pure(s.db, "people", clean_pid)
		if not rec.is_empty() and bool(rec.get("alive", false)) and not bool(rec.get("is_beast", false)):
			filter_by_target = true
			pack = _build_event_eligibility_pack_pure(s, rec, clean_pid)
	var seen: Dictionary = {}
	for raw_t in templates:
		if not (raw_t is Dictionary):
			continue
		var tpl: Dictionary = raw_t as Dictionary
		var tid: String = str(tpl.get("id", "")).strip_edges()
		if tid == "" or seen.has(tid):
			continue
		seen[tid] = true
		if filter_by_target:
			if not EventStore.can_fire_pacing(s.db, s.gd, tpl, clean_pid, s.season_index(), false):
				continue
			if s.event_engine != null and s.event_engine._templates != null:
				var w: float = s.event_engine._templates.eligible_weight(
					tpl, pack.ctx as Dictionary, pack.env as Dictionary, str(pack.ptype), str(pack.pkind)
				)
				if w <= 0.0:
					continue
		out.append({
			"id": tid,
			"title": str(tpl.get("title", tid)),
			"category": str(tpl.get("category", "")),
			"npc_capable": true,
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta: String = TextNorm.fold(str(a.get("title", "")))
		var tb: String = TextNorm.fold(str(b.get("title", "")))
		if ta != tb:
			return ta < tb
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return out


static func _preview_trigger_event(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var ev_id: String = str(params.get("event_id", "")).strip_edges()
	if ev_id == "":
		return _err("missing_event_id", "Missing event_id.")
	var tpl: Dictionary = _lookup_event_template_pure(s, ev_id)
	if tpl.is_empty():
		return _err("unknown_event_template", "Unknown event template '%s'." % ev_id, {"event_id": ev_id})
	var is_pl: bool = _is_embodied_player(s, pid)
	if not is_pl and not _is_template_npc_capable(tpl):
		return _err(
			"player_only_template",
			"Event template '%s' is player-only and cannot be triggered on an NPC." % ev_id,
			{"event_id": ev_id, "target_id": pid}
		)
	if s.event_engine == null or s.event_engine._templates == null:
		return _err(
			"event_ineligible",
			"Event engine is unavailable for triggering '%s'." % ev_id,
			{"event_id": ev_id, "target_id": pid}
		)
	if not _is_template_eligible_for_person_pure(s, tpl, rec, pid):
		return _err(
			"event_ineligible",
			"Event template '%s' is not eligible for this cultivator right now." % ev_id,
			{"event_id": ev_id, "target_id": pid}
		)
	return {
		"ok": true,
		"op": "trigger_event",
		"target_id": pid,
		"event_id": ev_id,
		"title": str(tpl.get("title", ev_id)),
		"npc_capable": _is_template_npc_capable(tpl),
		"before": {},
		"after": {"event_id": ev_id},
		"delta": 1,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_trigger_event(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_trigger_event(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var tpl_id: String = str(pv.event_id)
	var tpl: Dictionary = _lookup_event_template_pure(s, tpl_id)
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "trigger_event", "%s:%s" % [pid, tpl_id])
	var is_pl: bool = _is_embodied_player(s, pid)

	_sync_person_before_write(s.db, pid, true)
	var rec: Dictionary = s.db.get_record("people", pid)
	var wctx: Dictionary = _open_conservation_window(s, false)

	var engine_fired: bool = false
	var engine_res: Dictionary = {}
	var logged_eid: String = ""
	if is_pl:
		if s.event_engine != null and s.event_engine._templates != null and s.event_engine._validator != null:
			var sheet: StatSheet = s.sheet()
			var pack: Dictionary = _build_event_eligibility_pack_pure(s, rec, pid)
			var ctx_pl: Dictionary = s.event_engine._build_ctx(s.player, sheet, s.year, s.season, {})
			var npc_spec: Dictionary = tpl.get("npc", {}) as Dictionary if tpl.get("npc") is Dictionary else {}
			var bound_npc: String = (
				"" if npc_spec.is_empty() else s.event_engine._templates._bind_npc(npc_spec, ctx_pl, local_rng, "")
			)
			if bound_npc != "!":
				var env_pl: Dictionary = (pack.env as Dictionary).duplicate(false)
				if bound_npc != "":
					env_pl["other"] = s.db.peek_record("people", bound_npc)
				var filled: Dictionary = s.event_engine._templates.fill_template(
					tpl, ctx_pl, bound_npc, local_rng, {}, {}, env_pl, false
				)
				if not filled.is_empty():
					var norm: Dictionary = s.event_engine._validator.normalize(
						filled, ctx_pl, local_rng, str(filled.get("source", "template")), {"env": env_pl}
					)
					if bool(norm.get("ok", false)) and s.event_engine.is_event_dao_lu_eligible(norm.event, s.player):
						var ev_out: Dictionary = (norm.event as Dictionary).duplicate(true)
						ev_out["cause_ref"] = intervention_id
						s.pending_event = ev_out
						s.event_engine._mark_player_event_fired(ev_out, pid, s.season_index())
						engine_fired = true
						engine_res = {"ok": true, "pending_event": true, "template_id": tpl_id}
	elif s.event_engine != null:
		engine_res = s.event_engine._run_single_npc_event(
			rec,
			[tpl],
			s.year,
			s.season,
			s.season_index(),
			s.seed_value,
			s.player.id if s.player != null else "",
			local_rng
		)
		engine_fired = bool(engine_res.get("ok", false))
		logged_eid = str(engine_res.get("event_log_id", engine_res.get("event_id", ""))).strip_edges()
		if logged_eid != "":
			_stamp_events_cause_ref(s.db, [logged_eid], intervention_id)

	if not engine_fired:
		return _err(
			"event_ineligible",
			"Event template '%s' could not execute for this cultivator." % tpl_id,
			{"event_id": tpl_id, "target_id": pid, "engine_result": engine_res}
		)

	var pname: String = str(rec.get("name", pid))
	var loc_id: String = str(rec.get("location_id", ""))
	var bumped_rev: bool = false
	if is_pl:
		s.sync_player(true)
		bumped_rev = true
	var win_check: Dictionary = _check_conservation_window(wctx)
	var audit: Dictionary = _commit_audit(
		s,
		"trigger_event",
		pre_count,
		[pid],
		[pid],
		"history.divine_trigger_event",
		{"person": pname, "event_id": tpl_id, "title": str(tpl.get("title", tpl_id))},
		"Thiên đạo giáng cơ duyên %s cho %s." % [str(tpl.get("title", tpl_id)), pname],
		{},
		{"template_id": tpl_id, "logged_event_id": logged_eid, "engine_fired": engine_fired},
		tpl_id,
		{"template_id": tpl_id, "logged_event_id": logged_eid},
		[],
		bumped_rev,
		[loc_id] if loc_id != "" else []
	)
	return {
		"ok": true,
		"op": "trigger_event",
		"target_id": pid,
		"event_id_template": tpl_id,
		"logged_event_id": logged_eid,
		"engine_fired": engine_fired,
		"engine_result": engine_res,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 12: trigger_arc (Phase 4 seam) -------------------------------------------


static func _load_npc_agency_script() -> Script:
	if not ResourceLoader.exists(_NPC_AGENCY_SCRIPT_PATH):
		return null
	var res: Resource = ResourceLoader.load(_NPC_AGENCY_SCRIPT_PATH)
	return res as Script if res is Script else null


static func _preview_trigger_arc(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var raw_family: String = str(params.get("family", params.get("family_id", ""))).strip_edges()
	if raw_family == "":
		return _err("missing_arc_family", "Missing arc family.")
	var agency_script: Script = _load_npc_agency_script()
	if (
		agency_script == null
		or not agency_script.has_method("seed_arc_for")
		or not ResourceLoader.exists("res://src/gameplay/world/npc_arc_engine.gd")
	):
		return _err(
			"arcs_phase4_pending",
			"Emergent NPC arcs (System #51) are not yet enabled in this build.",
			{"op": "trigger_arc", "target_id": pid, "family": raw_family}
		)
	var arc_params: Dictionary = params.duplicate(true)
	arc_params["target_id"] = pid
	arc_params["family"] = raw_family
	arc_params["family_id"] = raw_family
	var seed_v: int = s.seed_value
	var plan: Dictionary = _NpcArcEngine.preview_seed_arc(s.db, s.gd, s.season_index(), arc_params, seed_v)
	if not bool(plan.get("ok", false)):
		var rsn: String = str(plan.get("reason", "arc_seed_failed"))
		return _err(rsn, "Cannot seed emergent arc (%s)." % rsn, {"op": "trigger_arc", "target_id": pid, "family": raw_family})
	var canon_family: String = str(plan.get("family", raw_family))
	var roles: Dictionary = plan.get("roles", {"lead_a": pid}) as Dictionary
	var place_id: String = str(plan.get("place_id", ""))
	return {
		"ok": true,
		"op": "trigger_arc",
		"target_id": pid,
		"family": canon_family,
		"variant_id": str(plan.get("variant_id", "")),
		"roles": roles,
		"place_id": place_id,
		"opening_beat_key": str(plan.get("opening_beat_key", "")),
		"opening_headline_key": str(plan.get("opening_headline_key", "")),
		"before": {},
		"after": {
			"family": canon_family,
			"variant_id": str(plan.get("variant_id", "")),
			"target_id": pid,
			"roles": roles,
			"place_id": place_id,
			"stage": 1,
		},
		"delta": 1,
		"warnings": [],
		"irreversible": false,
	}


const _ARC_FAMILY_KEYS := {
	"blood_vendetta": "ui.arcs.family_blood_vendetta",
	"forbidden_bond": "ui.arcs.family_forbidden_bond",
	"relic_scramble": "ui.arcs.family_relic_scramble",
	"mentor_betrayal": "ui.arcs.family_mentor_betrayal",
	"prodigy_rivalry": "ui.arcs.family_prodigy_rivalry",
	"sect_schism": "ui.arcs.family_sect_schism",
	"fallen_sect_revival": "ui.arcs.family_fallen_sect_revival",
	"hermit_inheritance": "ui.arcs.family_hermit_inheritance",
}

const _ARC_FAMILY_FALLBACKS := {
	"blood_vendetta": "Blood Vendetta",
	"forbidden_bond": "Forbidden Bond",
	"relic_scramble": "Relic Scramble",
	"mentor_betrayal": "Mentor Betrayal",
	"prodigy_rivalry": "Prodigy Rivalry",
	"sect_schism": "Sect Schism",
	"fallen_sect_revival": "Fallen Sect Revival",
	"hermit_inheritance": "Hermit Inheritance",
}


static func _arc_family_display_label(family_id: String) -> String:
	var fam: String = family_id.strip_edges().to_lower()
	if fam == "":
		return ""
	var key: String = str(_ARC_FAMILY_KEYS.get(fam, ""))
	var fb: String = str(_ARC_FAMILY_FALLBACKS.get(fam, fam.replace("_", " ").capitalize()))
	if key != "":
		if Engine.has_meta(&"_game_query_l10n_provider"):
			var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
			if ref_v is WeakRef:
				var prov: Variant = (ref_v as WeakRef).get_ref()
				if prov != null and prov is Object and (prov as Object).has_method(&"t"):
					var hit: String = str((prov as Object).call(&"t", key, {})).strip_edges()
					if hit != "" and hit != key and not hit.begins_with("[MISSING:"):
						return hit
		var ts_hit: String = str(TranslationServer.translate(key)).strip_edges()
		if ts_hit != "" and ts_hit != key:
			return ts_hit
	return fb


static func _apply_trigger_arc(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_trigger_arc(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var family: String = str(pv.family)
	var agency_script: Script = _load_npc_agency_script()
	if (
		agency_script == null
		or not agency_script.has_method("seed_arc_for")
		or not ResourceLoader.exists("res://src/gameplay/world/npc_arc_engine.gd")
	):
		return _err(
			"arcs_phase4_pending",
			"Emergent NPC arcs (System #51) are not yet enabled in this build.",
			{"op": "trigger_arc", "target_id": pid, "family": family}
		)
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	_sync_person_before_write(s.db, pid, false)
	var arc_params: Dictionary = params.duplicate(true)
	arc_params["family"] = family
	arc_params["family_id"] = family
	arc_params["target_id"] = pid
	arc_params["cause_ref"] = intervention_id
	if not arc_params.has("secondary_id") and not arc_params.has("role_map"):
		var pv_roles: Dictionary = pv.get("roles", {}) as Dictionary
		var pv_b: String = str(pv_roles.get("lead_b", "")).strip_edges()
		if pv_b != "" and pv_b != pid:
			arc_params["secondary_id"] = pv_b
	var res_v: Variant = agency_script.call("seed_arc_for", s.db, s.gd, s.season_index(), s.seed_value, arc_params)
	var res: Dictionary = res_v as Dictionary if res_v is Dictionary else {"ok": false, "reason": "arc_seed_failed"}
	if not bool(res.get("ok", false)):
		return _err(str(res.get("reason", "arc_seed_failed")), "Failed to seed emergent arc.", res)
	var pname: String = str(_peek_pure(s.db, "people", pid).get("name", pid))
	var res_roles: Dictionary = res.get("roles", {}) as Dictionary if res.get("roles", null) is Dictionary else {}
	var ev_people: Array = [pid]
	var lead_b: String = str(res_roles.get("lead_b", "")).strip_edges()
	if lead_b != "" and lead_b != pid:
		ev_people.append(lead_b)
	var fam_label: String = _arc_family_display_label(family)
	var audit: Dictionary = _commit_audit(
		s,
		"trigger_arc",
		pre_count,
		ev_people,
		[pid],
		"history.divine_trigger_arc",
		{"person": pname, "family": fam_label, "family_id": family},
		"Thiên đạo dệt nên nhân quả %s quanh %s." % [fam_label, pname],
		{},
		res,
		str(res.get("arc_id", family)),
		{
			"family": family,
			"family_label": fam_label,
			"arc_id": str(res.get("arc_id", "")),
			"variant_id": str(res.get("variant_id", "")),
		},
		[],
		false
	)
	return {
		"ok": true,
		"op": "trigger_arc",
		"target_id": pid,
		"family": family,
		"result": res,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 13: edit_tie -------------------------------------------------------------


static func _tie_between_pure(db: WorldDB, a_id: String, b_id: String) -> Dictionary:
	var tbl: Dictionary = db.table_view(Ties.TABLE)
	for raw_t in tbl.values():
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		if (ta == a_id and tb == b_id) or (ta == b_id and tb == a_id):
			return td
	return {}


static func _validate_dao_lu_pure(
	s: GameSession, a_id: String, b_id: String, override_vows: bool, override_taboo: bool
) -> Dictionary:
	var age_a: float = _peek_canonical_age(s, a_id)
	var age_b: float = _peek_canonical_age(s, b_id)
	if age_a < Ties.DAO_LU_MIN_AGE or age_b < Ties.DAO_LU_MIN_AGE:
		return _err("underage", "Both cultivators must be at least 18 to form a Dao Companion bond.")
	var pa: Dictionary = _peek_pure(s.db, "people", a_id)
	var pb: Dictionary = _peek_pure(s.db, "people", b_id)
	var existing: Dictionary = _tie_between_pure(s.db, a_id, b_id)
	var existing_pin: Dictionary = existing.get("pin", {}) as Dictionary if existing.get("pin") is Dictionary else {}
	if not override_taboo:
		if (
			existing_pin.has("kin")
			or str(pa.get("parent_id", "")) == b_id
			or str(pb.get("parent_id", "")) == a_id
		):
			return _err("kin", "Kin cannot become Dao Companions.")
		if (
			existing_pin.has("su_do")
			or str(pa.get("master_id", "")) == b_id
			or str(pb.get("master_id", "")) == a_id
		):
			return _err("su_do", "Master and disciple cannot become Dao Companions.")
	if existing_pin.has("dao_lu"):
		return {"ok": true, "already_spouses": true}
	var tbl: Dictionary = s.db.table_view(Ties.TABLE)
	for raw_t in tbl.values():
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		var pin_d: Dictionary = td.get("pin", {}) as Dictionary if td.get("pin") is Dictionary else {}
		if not pin_d.has("dao_lu"):
			continue
		var ta: String = str(td.get("a", ""))
		var tb: String = str(td.get("b", ""))
		for who in [a_id, b_id]:
			if ta != who and tb != who:
				continue
			var other: String = tb if ta == who else ta
			if other != (b_id if who == a_id else a_id) and bool(_peek_pure(s.db, "people", other).get("alive", false)):
				return _err("married", "One of the cultivators already has a living Dao Companion.")
	if not override_vows:
		for p_chk in [pa, pb]:
			var nt_v: Variant = p_chk.get("npc_traits", null)
			if nt_v is Dictionary:
				var nt: Dictionary = nt_v as Dictionary
				for tk in ["path", "fate", "personality", "gained"]:
					var tv: Variant = nt.get(tk, null)
					if tv is Array:
						for entry in tv as Array:
							var tid: String = str((entry as Dictionary).get("id", "")) if entry is Dictionary else str(entry)
							if Ties.DAO_LU_VOW_BLOCKS.has(tid):
								return _err("vow_blocked", "Blocked by celibacy/vow trait '%s' (enable override_vows to bypass)." % tid)
			var sid: String = str(p_chk.get("sect_id", ""))
			if sid != "":
				var s_rec: Dictionary = _peek_pure(s.db, "sects", sid)
				var mp: String = str(s_rec.get("marriage_policy", "")).strip_edges().to_lower()
				if mp == "celibate":
					return _err("sect_celibate", "Blocked by celibate sect policy (enable override_vows to bypass).")
				if mp == "celibate_elders":
					var rnk: String = str(p_chk.get("sect_rank", ""))
					if Ties.DAO_LU_CELIBATE_ELDER_RANKS.has(rnk):
						return _err("sect_celibate", "Blocked by elder celibacy rule (enable override_vows to bypass).")
	return {"ok": true, "already_spouses": false}


static func _preview_edit_tie(s: GameSession, params: Dictionary) -> Dictionary:
	var a_id: String = str(params.get("a_id", "")).strip_edges()
	var b_id: String = str(params.get("b_id", "")).strip_edges()
	if a_id == "" or b_id == "" or a_id == b_id:
		return _err("invalid_pair", "Two distinct living cultivators are required.")
	var chk_a: Dictionary = _validate_living_person_pure(s, a_id)
	if not bool(chk_a.ok):
		return chk_a
	var chk_b: Dictionary = _validate_living_person_pure(s, b_id)
	if not bool(chk_b.ok):
		return chk_b
	var tie_kind: String = str(params.get("tie_kind", "")).strip_edges().to_lower()
	if not _VALID_TIE_KINDS.has(tie_kind):
		return _err("invalid_tie_kind", "Invalid tie_kind '%s'." % tie_kind, {"tie_kind": tie_kind})

	var existing: Dictionary = _tie_between_pure(s.db, a_id, b_id)
	var existing_pin: Dictionary = existing.get("pin", {}) as Dictionary if existing.get("pin") is Dictionary else {}
	var override_vows: bool = bool(params.get("override_vows", false))
	var override_taboo: bool = bool(params.get("override_taboo", false))
	var noop: bool = false
	var warnings: Array = []

	if tie_kind == "dao_lu":
		var dl_chk: Dictionary = _validate_dao_lu_pure(s, a_id, b_id, override_vows, override_taboo)
		if not bool(dl_chk.ok):
			return dl_chk
		noop = bool(dl_chk.get("already_spouses", false))
		if override_vows:
			warnings.append("vow_override_active")
	elif tie_kind == "ket_nghia":
		noop = existing_pin.has("ket_nghia")
	elif tie_kind == "su_do":
		var cur_m: String = str((chk_b.rec as Dictionary).get("master_id", ""))
		if cur_m == a_id and str(existing_pin.get("su_do", "")) == a_id:
			noop = true
		elif cur_m != "" and cur_m != a_id and bool(_peek_pure(s.db, "people", cur_m).get("alive", false)):
			return _err("has_living_master", "Disciple already has a living master.")
	elif tie_kind == "clear":
		noop = existing.is_empty()

	return {
		"ok": true,
		"op": "edit_tie",
		"a_id": a_id,
		"b_id": b_id,
		"tie_kind": tie_kind,
		"before": existing.duplicate(true) if not existing.is_empty() else {},
		"after": {"tie_kind": tie_kind},
		"delta": 0 if noop else 1,
		"noop": noop,
		"warnings": warnings,
		"irreversible": false,
	}


static func _apply_edit_tie(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_edit_tie(s, params)
	if not bool(pv.ok):
		return pv
	var a_id: String = str(pv.a_id)
	var b_id: String = str(pv.b_id)
	var tie_kind: String = str(pv.tie_kind)
	if bool(pv.get("noop", false)):
		return _noop("edit_tie", pv.before, pv.after, {"a_id": a_id, "b_id": b_id, "tie_kind": tie_kind})

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var abs_s: int = s.season_index()
	var override_vows: bool = bool(params.get("override_vows", false))
	var override_taboo: bool = bool(params.get("override_taboo", false))
	var att_delta: float = float(params.get("attitude_delta", 0.0))

	# Mandatory pre-write purse & age flush on both endpoints.
	_sync_person_before_write(s.db, a_id, true)
	_sync_person_before_write(s.db, b_id, true)

	match tie_kind:
		"su_do":
			var r_sm: Dictionary = Ties.set_master(s.gd, s.db, b_id, a_id, abs_s)
			if not bool(r_sm.get("ok", false)):
				return _err(str(r_sm.get("reason", "set_master_failed")), "Failed to form master-disciple tie.", r_sm)
			if _is_embodied_player(s, b_id):
				s.player.master_id = a_id
		"dao_lu":
			var r_dl: Dictionary = Ties.pin_dao_lu(
				s.gd,
				s.db,
				a_id,
				b_id,
				abs_s,
				true,
				{"allow_vow_override": override_vows, "allow_taboo": override_taboo}
			)
			if not bool(r_dl.get("ok", false)):
				return _err(str(r_dl.get("code", r_dl.get("reason", "dao_lu_failed"))), str(r_dl.get("reason", "")), r_dl)
			if bool(r_dl.get("already_spouses", false)):
				return _noop("edit_tie", pv.before, pv.after, {"a_id": a_id, "b_id": b_id, "tie_kind": tie_kind})
		"ket_nghia":
			var r_kn: Dictionary = Ties.add_pinned(s.gd, s.db, a_id, b_id, "ket_nghia", abs_s, true)
			if not bool(r_kn.get("ok", false)):
				return _err(str(r_kn.get("reason", "ket_nghia_failed")), "Failed to form sworn bond.", r_kn)
		"feud":
			Ties.set_feud(s.gd, s.db, a_id, b_id, abs_s, {"cause": {"kind": "divine", "cause_ref": intervention_id}})
		"enmity", "rival", "friend":
			var pts: int = maxi(1, int(roundf(absf(att_delta)))) if not is_zero_approx(att_delta) else 3
			var r_ws: Dictionary = Ties.write_soft(
				s.gd,
				s.db,
				a_id,
				b_id,
				tie_kind,
				pts,
				abs_s,
				{"deed": true, "cause": {"kind": "divine", "cause_ref": intervention_id}}
			)
			if not bool(r_ws.get("ok", false)):
				return _err(str(r_ws.get("reason", "write_soft_failed")), "Failed to write relationship.", r_ws)
		"clear":
			var trec: Dictionary = s.db.tie_between(a_id, b_id)
			if trec.is_empty():
				return _noop("edit_tie", pv.before, pv.after, {"a_id": a_id, "b_id": b_id, "tie_kind": tie_kind})
			Ties.end_record(s.gd, s.db, trec, "divine_clear", abs_s)
			var ra: Dictionary = s.db.get_record("people", a_id)
			if str(ra.get("master_id", "")) == b_id:
				_sync_person_before_write(s.db, a_id, false)
				ra["master_id"] = ""
				s.db.put("people", ra)
			if _is_embodied_player(s, a_id) and s.player.master_id == b_id:
				s.player.master_id = ""
			var rb: Dictionary = s.db.get_record("people", b_id)
			if str(rb.get("master_id", "")) == a_id:
				_sync_person_before_write(s.db, b_id, false)
				rb["master_id"] = ""
				s.db.put("people", rb)
			if _is_embodied_player(s, b_id) and s.player.master_id == a_id:
				s.player.master_id = ""

	s.db.mark_hook_dirty(a_id)
	s.db.mark_hook_dirty(b_id)
	TieTick.hook_pass(s.gd, s.db, abs_s)

	var bumped_rev: bool = false
	if _is_embodied_player(s, a_id) or _is_embodied_player(s, b_id):
		s._sync_and_rate()
		bumped_rev = true

	var name_a: String = str(_peek_pure(s.db, "people", a_id).get("name", a_id))
	var name_b: String = str(_peek_pure(s.db, "people", b_id).get("name", b_id))
	var tie_eid: String = ""
	var extra_events: Array = []
	if tie_kind != "clear":
		tie_eid = s.db.log_event(
			s.year,
			s.season,
			"tie_formed",
			"%s và %s kết thành nhân duyên (%s)." % [name_a, name_b, tie_kind],
			[a_id, b_id],
			[],
			[],
			{
				"news": true,
				"newsworthy": true,
				"divine": true,
				"category": "relationships",
				"tie_kind": tie_kind,
				"a_id": a_id,
				"b_id": b_id,
				"cause_ref": intervention_id,
				"text_id": "history.tie_formed",
				"text_key": "history.tie_formed",
				"text_params": {"a": name_a, "b": name_b, "tie_kind": tie_kind},
			}
		)
		extra_events.append({
			"kind": "tie_formed",
			"tie_kind": tie_kind,
			"a_id": a_id,
			"b_id": b_id,
			"event_id": tie_eid,
			"cause_ref": intervention_id,
		})

	var audit: Dictionary = _commit_audit(
		s,
		"edit_tie",
		pre_count,
		[a_id, b_id],
		[a_id, b_id],
		"history.divine_edit_tie",
		{"a": name_a, "b": name_b, "tie_kind": tie_kind},
		"Thiên đạo dệt nhân duyên (%s) giữa %s và %s." % [tie_kind, name_a, name_b],
		pv.before,
		{"tie_kind": tie_kind},
		tie_kind,
		{"tie_kind": tie_kind, "a_id": a_id, "b_id": b_id},
		extra_events,
		bumped_rev
	)
	return {
		"ok": true,
		"op": "edit_tie",
		"a_id": a_id,
		"b_id": b_id,
		"tie_kind": tie_kind,
		"tie_event_id": tie_eid,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 14: relocate_npc ---------------------------------------------------------


static func _preview_relocate_npc(s: GameSession, params: Dictionary) -> Dictionary:
	var chk: Dictionary = _validate_living_person_pure(s, str(params.get("target_id", "")))
	if not bool(chk.ok):
		return chk
	var pid: String = str(chk.id)
	var rec: Dictionary = chk.rec as Dictionary
	var place_id: String = str(params.get("place_id", "")).strip_edges()
	if place_id == "":
		return _err("missing_place_id", "Missing destination place_id.")
	var place: Dictionary = _peek_pure(s.db, "places", place_id)
	if place.is_empty():
		return _err("unknown_place", "Unknown place '%s'." % place_id, {"place_id": place_id})
	var ptype: String = str(place.get("type", "")).strip_edges().to_lower()
	if ptype == "sea" or bool(place.get("impassable", false)):
		return _err("impassable_place", "Cannot relocate to impassable sea tile '%s'." % place_id, {"place_id": place_id})
	var cur_loc: String = s.player.location_id if _is_embodied_player(s, pid) else str(rec.get("location_id", ""))
	var has_travel: bool = (
		rec.get("agent") is Dictionary and (rec["agent"] as Dictionary).has("travel")
	)
	var noop: bool = cur_loc == place_id and not has_travel
	return {
		"ok": true,
		"op": "relocate_npc",
		"target_id": pid,
		"place_id": place_id,
		"place_name": str(place.get("name", place_id)),
		"before": cur_loc,
		"after": place_id,
		"delta": 0 if noop else 1,
		"noop": noop,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_relocate_npc(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_relocate_npc(s, params)
	if not bool(pv.ok):
		return pv
	var pid: String = str(pv.target_id)
	var place_id: String = str(pv.place_id)
	if bool(pv.get("noop", false)):
		return _noop("relocate_npc", pv.before, pv.after, {"target_id": pid, "place_id": place_id})

	var pre_count: int = _pre_intervention_count(s.db)
	var is_pl: bool = _is_embodied_player(s, pid)
	var bumped_rev: bool = false

	_sync_person_before_write(s.db, pid, false)
	_NpcAgencyEngine.clear_travel(s.db, pid)
	var rec: Dictionary = s.db.get_record("people", pid)
	if rec.get("agent") is Dictionary:
		var ag: Dictionary = (rec["agent"] as Dictionary).duplicate(true)
		if ag.has("travel"):
			ag.erase("travel")
			rec["agent"] = ag
	rec["location_id"] = place_id
	if is_pl:
		s.player.location_id = place_id
		if not s.player.visited.has(place_id):
			s.player.visited.append(place_id)
		s.db.put("people", rec)
		s.sync_player(false)
		if s.knowledge != null:
			s.knowledge.places[place_id] = true
			s.knowledge.signposts(s.db, place_id)
			var pl_rec_k: Dictionary = _peek_pure(s.db, "places", place_id)
			var tile_v: Variant = pl_rec_k.get("tile", null)
			if tile_v is Array and (tile_v as Array).size() >= 2:
				var sight_r: int = (
					MapKnowledge.sight_radius(
						s.gd, float(CharacterRules.than_thuc(s.player, s.gd, s.sheet()).total)
					)
					if s.gd != null
					else 2
				)
				s.knowledge.reveal_path(s.db, [Vector2i(int((tile_v as Array)[0]), int((tile_v as Array)[1]))], sight_r)
		if s.market != null:
			s._ensure_market_and_pavilion(place_id)
		s._sync_and_rate()
		bumped_rev = true
	else:
		s.db.put("people", rec)
		s.db.mark_hook_dirty(pid)
		s.db.mark_s2_dirty(pid)

	var pname: String = str(rec.get("name", pid))
	var pl_name: String = str(pv.place_name)
	var audit: Dictionary = _commit_audit(
		s,
		"relocate_npc",
		pre_count,
		[pid, place_id],
		[pid],
		"history.divine_relocate_npc",
		{"person": pname, "place": pl_name},
		"Thiên đạo na di %s tới %s." % [pname, pl_name],
		pv.before,
		place_id,
		place_id,
		{"from_place_id": str(pv.before), "place_id": place_id},
		[],
		bumped_rev,
		[place_id]
	)
	return {
		"ok": true,
		"op": "relocate_npc",
		"target_id": pid,
		"from_place_id": str(pv.before),
		"place_id": place_id,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 15: force_duel -----------------------------------------------------------


static func _estimate_duel_odds_pure(s: GameSession, a_id: String, b_id: String) -> Dictionary:
	var gq: Dictionary = GameQuery.preview_duel_odds(s, a_id, b_id)
	if bool(gq.get("ok", false)):
		var a_d: Dictionary = gq.get("a", {}) as Dictionary if gq.get("a") is Dictionary else {}
		var b_d: Dictionary = gq.get("b", {}) as Dictionary if gq.get("b") is Dictionary else {}
		return {
			"a_win_chance": float(gq.get("a_win_chance", 0.5)),
			"b_win_chance": float(gq.get("b_win_chance", 0.5)),
			"rating_a": float(a_d.get("rating", 0.0)),
			"rating_b": float(b_d.get("rating", 0.0)),
			"lethal_risk_key": str(gq.get("lethal_risk_key", "")),
			"lethal_risk_note": str(gq.get("lethal_risk_note", "")),
			"rating_backed": bool(gq.get("rating_backed", false)),
		}
	return {
		"a_win_chance": 0.5,
		"b_win_chance": 0.5,
		"rating_a": 0.0,
		"rating_b": 0.0,
	}


static func _compile_fighter_build_snapshot(s: GameSession, rec: Dictionary) -> Dictionary:
	var c := Character.from_dict(rec.duplicate(true))
	var tree_ref: DaoDoTree = s.tree if s.tree != null else (s.builds.dao_do_tree() if s.builds != null else null)
	var sh: StatSheet = StatSheet.build_combat(c, s.gd, s.db, tree_ref)
	var bf: Dictionary = FighterCompiler.character_build_file(c, s.gd, s.db, sh, [], {"for_ranking": true})
	var pay: Dictionary = Diagrams.panel_payload(s.gd, c, sh)
	if not pay.is_empty():
		bf["diagram"] = pay
	return bf.duplicate(true)


static func _sha256_hex(payload: String) -> String:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(payload.to_utf8_buffer())
	return hc.finish().hex_encode()


static func _preview_force_duel(s: GameSession, params: Dictionary) -> Dictionary:
	var a_id: String = str(params.get("a_id", "")).strip_edges()
	var b_id: String = str(params.get("b_id", "")).strip_edges()
	if a_id == "" or b_id == "" or a_id == b_id:
		return _err("invalid_pair", "Two distinct living cultivators are required for a forced duel.")
	var chk_a: Dictionary = _validate_living_person_pure(s, a_id)
	if not bool(chk_a.ok):
		return chk_a
	var chk_b: Dictionary = _validate_living_person_pure(s, b_id)
	if not bool(chk_b.ok):
		return chk_b
	if _is_embodied_player(s, a_id) or _is_embodied_player(s, b_id):
		return _err(
			"cannot_target_embodied_player",
			"Detach to Observer Mode first or fight directly in mortal play.",
			{"a_id": a_id, "b_id": b_id}
		)
	var lethal: bool = bool(params.get("lethal", false))
	var odds: Dictionary = _estimate_duel_odds_pure(s, a_id, b_id)
	odds["lethal"] = lethal
	var warnings: Array = []
	if lethal:
		warnings.append("loser_will_die_and_settle_estate")
		for pid_c in [a_id, b_id]:
			var p_c: Dictionary = _peek_pure(s.db, "people", pid_c)
			var sid_c: String = str(p_c.get("sect_id", ""))
			if sid_c != "" and str(_peek_pure(s.db, "sects", sid_c).get("leader_id", "")) == pid_c:
				warnings.append("sect_master_at_risk:" + sid_c)
	return {
		"ok": true,
		"op": "force_duel",
		"a_id": a_id,
		"b_id": b_id,
		"lethal": lethal,
		"before": {"a_alive": true, "b_alive": true},
		"after": {"lethal": lethal},
		"delta": 1,
		"odds": odds,
		"warnings": warnings,
		"irreversible": lethal,
	}


static func _apply_force_duel(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_force_duel(s, params)
	if not bool(pv.ok):
		return pv
	var a_id: String = str(pv.a_id)
	var b_id: String = str(pv.b_id)
	var lethal: bool = bool(pv.lethal)
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)

	# Mandatory pre-write flush on both combatants BEFORE compiling & settlement.
	_sync_person_before_write(s.db, a_id, true)
	_sync_person_before_write(s.db, b_id, true)
	var rec_a: Dictionary = s.db.get_record("people", a_id)
	var rec_b: Dictionary = s.db.get_record("people", b_id)

	# Capture pre-settlement fighter builds & compile FighterProfiles BEFORE resolution/settlement.
	var build_a: Dictionary = _compile_fighter_build_snapshot(s, rec_a)
	var build_b: Dictionary = _compile_fighter_build_snapshot(s, rec_b)
	var build_fp_a: String = _sha256_hex(JSON.stringify(build_a, "", true, true))
	var build_fp_b: String = _sha256_hex(JSON.stringify(build_b, "", true, true))
	var errs_a: Array = []
	var errs_b: Array = []
	var prof_a: FighterProfile = FighterCompiler.from_build_file(build_a, s.gd, [], errs_a)
	var prof_b: FighterProfile = FighterCompiler.from_build_file(build_b, s.gd, [], errs_b)
	if prof_a == null or prof_b == null:
		return _err(
			"combat_compile_failed",
			"Failed to compile combatants for forced duel.",
			{"errors": errs_a + errs_b}
		)

	var fight_seed: int = int(
		RngUtils.stable_hash("divine_duel:%s:%d:%d:%s:%s" % [str(s.seed_value), s.season_index(), pre_count, a_id, b_id])
	)
	var svc := CombatService.new(CombatConstants.from_game_data(s.gd))
	var req := FightRequest.new()
	req.a = prof_a
	req.b = prof_b
	req.fight_seed = fight_seed
	req.log_enabled = true
	var res: FightResult = svc.resolve(req)
	if res == null:
		return _err("combat_resolve_failed", "Forced duel combat resolution failed.", {"errors": Array(svc.errors)})

	var winner_id: String = ""
	var loser_id: String = ""
	if res.winner == FightResult.Winner.A:
		winner_id = a_id
		loser_id = b_id
	elif res.winner == FightResult.Winner.B:
		winner_id = b_id
		loser_id = a_id

	var place_id: String = str(rec_a.get("location_id", rec_b.get("location_id", "")))
	var odds_d: Dictionary = pv.get("odds", {}) as Dictionary
	var est_chance: float = float(odds_d.get("a_win_chance", 0.5))
	var replay_id: String = "rep_%d_%d_%s" % [
		s.year,
		s.season,
		str(RngUtils.stable_hash("divine_rep:%s:%s" % [intervention_id, str(fight_seed)])),
	]
	var desc := {
		"replay_id": replay_id,
		"replay_kind": "authoritative",
		"situation": "forced_lethal" if lethal else "forced_spar",
		"a_id": a_id,
		"b_id": b_id,
		"place_id": place_id,
		"year": s.year,
		"season": s.season,
		"winner_id": winner_id,
		"lethal": lethal,
		"chance": est_chance,
		"roll": 0.0,
		"fight_seed": fight_seed,
		"build_a": build_a,
		"build_b": build_b,
		"build_fp_a": build_fp_a,
		"build_fp_b": build_fp_b,
		"cause_ref": intervention_id,
	}
	var obs_r: Dictionary = _ensure_observer_state_for_write(s.db)
	var ring: Array = (obs_r.get("replay_descriptors", []) as Array).duplicate()
	ring.append(desc)
	var ring_cap: int = _replay_ring_cap(s)
	if ring.size() > ring_cap:
		ring = ring.slice(ring.size() - ring_cap)
	obs_r["replay_descriptors"] = ring
	s.db.put("world", obs_r)

	var name_a: String = str(rec_a.get("name", a_id))
	var name_b: String = str(rec_b.get("name", b_id))
	var winner_name: String = name_a if winner_id == a_id else (name_b if winner_id == b_id else "")
	var duel_eid: String = s.db.log_event(
		s.year,
		s.season,
		"forced_duel",
		(
			"%s và %s quyết đấu sinh tử — %s thắng." % [name_a, name_b, winner_name]
			if (lethal and winner_name != "")
			else (
				"%s và %s tỷ thí — %s thắng." % [name_a, name_b, winner_name]
				if winner_name != ""
				else "%s và %s giao đấu bất phân thắng bại." % [name_a, name_b]
			)
		),
		[a_id, b_id],
		[place_id] if place_id != "" else [],
		[],
		{
			"news": true,
			"newsworthy": true,
			"divine": true,
			"category": "combat",
			"a_id": a_id,
			"b_id": b_id,
			"winner_id": winner_id,
			"loser_id": loser_id,
			"lethal": lethal,
			"replay_id": replay_id,
			"cause_ref": intervention_id,
			"text_id": "history.forced_duel",
			"text_key": "history.forced_duel",
			"text_params": {"a": name_a, "b": name_b, "winner": winner_name, "lethal": lethal},
		}
	)

	var wctx: Dictionary = _open_conservation_window(s, false)
	var ledger: MoneyLedger = wctx.get("ledger", null) as MoneyLedger
	var death_eids: Array = []
	var extra_events: Array = [
		{
			"kind": "forced_duel",
			"a_id": a_id,
			"b_id": b_id,
			"winner_id": winner_id,
			"loser_id": loser_id,
			"lethal": lethal,
			"replay_id": replay_id,
			"event_id": duel_eid,
			"cause_ref": intervention_id,
		}
	]
	if lethal and loser_id != "":
		_sync_person_before_write(s.db, loser_id, true)
		var loser_rec: Dictionary = s.db.get_record("people", loser_id)
		var tkr: WorldTicker = _get_ticker(s)
		death_eids = tkr.npc_death(
			loser_rec,
			s.year,
			s.season,
			"Tử trận",
			"duel",
			winner_id,
			"tick_duel_kill",
			{"a": winner_id, "b": loser_id, "place": place_id, "cause_ref": intervention_id},
			null,
			null,
			ledger
		)
		_stamp_events_cause_ref(s.db, death_eids, intervention_id)
		# Immediately invoke TieTick.run so dead ties clear synchronously between ticks.
		TieTick.run(s.gd, s.db, s.season_index())
		extra_events.append({
			"kind": "divine_death",
			"person_id": loser_id,
			"killer_id": winner_id,
			"event_ids": death_eids.duplicate(),
			"cause_ref": intervention_id,
		})
	var win_check: Dictionary = _check_conservation_window(wctx)

	var audit: Dictionary = _commit_audit(
		s,
		"force_duel",
		pre_count,
		[a_id, b_id],
		[a_id, b_id],
		"history.divine_force_duel",
		{"a": name_a, "b": name_b, "winner": winner_name, "lethal": lethal},
		"Thiên đạo định đoạt cuộc chiến giữa %s và %s." % [name_a, name_b],
		pv.before,
		{"winner_id": winner_id, "loser_id": loser_id, "lethal": lethal, "replay_id": replay_id},
		winner_id,
		{"a_id": a_id, "b_id": b_id, "winner_id": winner_id, "loser_id": loser_id, "lethal": lethal, "replay_id": replay_id},
		extra_events,
		false,
		[place_id] if place_id != "" else []
	)
	return {
		"ok": true,
		"op": "force_duel",
		"a_id": a_id,
		"b_id": b_id,
		"lethal": lethal,
		"winner_id": winner_id,
		"loser_id": loser_id,
		"replay_id": replay_id,
		"fight_seed": fight_seed,
		"log_count": res.log_rows.size(),
		"duel_event_id": duel_eid,
		"death_event_ids": death_eids,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 16: trigger_world_cycle --------------------------------------------------


static func _preview_trigger_world_cycle(s: GameSession, params: Dictionary) -> Dictionary:
	var cycle_id: String = str(params.get("cycle_id", "")).strip_edges().to_lower()
	if not _VALID_CYCLE_IDS.has(cycle_id):
		return _err("unknown_cycle_id", "Unknown world cycle '%s'." % cycle_id, {"cycle_id": cycle_id})
	var region_id: String = str(params.get("region_id", "")).strip_edges()
	if region_id != "" and _peek_pure(s.db, "regions", region_id).is_empty():
		return _err("unknown_region", "Unknown region '%s'." % region_id, {"region_id": region_id})
	return {
		"ok": true,
		"op": "trigger_world_cycle",
		"cycle_id": cycle_id,
		"region_id": region_id,
		"before": {},
		"after": {"cycle_id": cycle_id, "region_id": region_id},
		"delta": 1,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_trigger_world_cycle(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_trigger_world_cycle(s, params)
	if not bool(pv.ok):
		return pv
	var cycle_id: String = str(pv.cycle_id)
	var region_id: String = str(pv.region_id)
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var opts := {
		"cause_ref": intervention_id,
		"seed_str": str(s.seed_value),
		"player_id": s.player.id if s.player != null else "",
		"builds": s.builds,
		"subkind": str(params.get("subkind", "")),
		"duration_seasons": int(params.get("duration_seasons", 0)),
		"defer_to_season": int(params.get("defer_to_season", -1)),
	}
	var res: Dictionary = EvergreenWorldCycles.force_cycle(
		s.db, s.gd, cycle_id, region_id, s.season_index(), opts
	)
	if not bool(res.get("ok", false)):
		return _err(str(res.get("reason", "force_cycle_failed")), "Could not trigger world cycle.", res)
	var targets: Array = [cycle_id]
	if region_id != "":
		targets.append(region_id)
	var audit: Dictionary = _commit_audit(
		s,
		"trigger_world_cycle",
		pre_count,
		targets,
		[],
		"history.divine_trigger_world_cycle",
		{"cycle_id": cycle_id, "region_id": region_id},
		"Thiên đạo giáng thiên cơ %s." % cycle_id,
		{},
		res,
		cycle_id,
		{"cycle_id": cycle_id, "region_id": region_id},
		[],
		false
	)
	return {
		"ok": true,
		"op": "trigger_world_cycle",
		"cycle_id": cycle_id,
		"region_id": region_id,
		"result": res,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 17: shift_land_qi --------------------------------------------------------


static func _preview_shift_land_qi(s: GameSession, params: Dictionary) -> Dictionary:
	var place_id: String = str(params.get("place_id", "")).strip_edges()
	if place_id == "":
		return _err("missing_place_id", "Missing place_id.")
	var place: Dictionary = _peek_pure(s.db, "places", place_id)
	if place.is_empty():
		return _err("unknown_place", "Unknown place '%s'." % place_id, {"place_id": place_id})
	var req_reset: bool = bool(params.get("reset", false))
	var raw_v: Variant = params.get(
		"qi_mult_divine",
		params.get("qi_mult", params.get("target_mult", params.get("mult", 1.0 if req_reset else NAN)))
	)
	var m_chk: Dictionary = _parse_finite_float(raw_v)
	if not bool(m_chk.ok) or float(m_chk.value) < 0.0:
		return _err("invalid_qi_mult", "qi_mult_divine must be a finite non-negative float.")
	var bounds: Vector2 = _qi_bounds(s)
	var raw_mult: float = 1.0 if req_reset else float(m_chk.value)
	var clamped_mult: float = clampf(raw_mult, bounds.x, bounds.y)
	var is_reset: bool = req_reset or absf(clamped_mult - 1.0) < 1e-4
	var eff_target: float = 1.0 if is_reset else clamped_mult
	var cur_mult: float = LandQi.divine_mult(place, bounds.x, bounds.y)
	var has_existing: bool = place.has("qi_mult_divine")
	var noop: bool = (is_reset and not has_existing) or (not is_reset and has_existing and absf(cur_mult - eff_target) < 1e-4)

	var before_d: float = LandQi.effective_base_density(place)
	var sim_place: Dictionary = place.duplicate(false)
	if is_reset:
		sim_place.erase("qi_mult_divine")
	else:
		sim_place["qi_mult_divine"] = eff_target
	var after_d: float = LandQi.effective_base_density(sim_place)
	var qi_d: Dictionary = place.get("qi", {}) as Dictionary if place.get("qi") is Dictionary else {}
	var is_settled: bool = bool(qi_d.get("settled", false))
	var base_cap: float = float(MapWorks.cfg(s.gd).get("settled_density_cap", 1.8)) if s.gd != null else 1.8
	var before_stacked: float = before_d
	var after_stacked: float = after_d
	var after_cap: float = INF
	if s.gd != null and not qi_d.is_empty():
		var b_res: Dictionary = LandQi.stacked_density(s.gd, null, qi_d, before_d, 0.0, 0.0, 0.0, s.db, place_id, cur_mult)
		var a_res: Dictionary = LandQi.stacked_density(s.gd, null, qi_d, after_d, 0.0, 0.0, 0.0, s.db, place_id, eff_target)
		before_stacked = float(b_res.total)
		after_stacked = float(a_res.total)
		after_cap = float(a_res.get("cap", INF))
	var cap_lifted: bool = is_settled and (eff_target > LandQi.QI_MULT_DEFAULT) and (after_d > base_cap or (is_finite(after_cap) and after_cap > base_cap))
	var cap_note_key: String = (
		"ui.god.qi_cap_lifted"
		if cap_lifted
		else ("ui.god.qi_cap_default" if is_reset else "")
	)
	var warnings: Array = []
	if not is_equal_approx(raw_mult, clamped_mult):
		warnings.append("clamped_to_qi_mult_bounds")
	return {
		"ok": true,
		"op": "shift_land_qi",
		"place_id": place_id,
		"place_name": str(place.get("name", place_id)),
		"before": cur_mult,
		"after": eff_target,
		"mult": eff_target,
		"delta": eff_target - cur_mult,
		"before_base": before_d,
		"after_base": after_d,
		"before_density": before_d,
		"after_density": after_d,
		"before_eff": before_stacked,
		"after_eff": after_stacked,
		"before_stacked_density": before_stacked,
		"after_stacked_density": after_stacked,
		"settled": is_settled,
		"cap_lifted": cap_lifted,
		"settled_cap_lifted": cap_lifted,
		"cap_note_key": cap_note_key,
		"reset": is_reset,
		"noop": noop,
		"warnings": warnings,
		"irreversible": false,
	}


static func _apply_shift_land_qi(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_shift_land_qi(s, params)
	if not bool(pv.ok):
		return pv
	var place_id: String = str(pv.place_id)
	if bool(pv.get("noop", false)):
		return _noop("shift_land_qi", pv.before, pv.after, {"place_id": place_id, "before_density": pv.before_density, "after_density": pv.after_density})

	var pre_count: int = _pre_intervention_count(s.db)
	var place: Dictionary = s.db.get_record("places", place_id)
	var is_reset: bool = bool(pv.reset)
	var eff_target: float = float(pv.after)
	if is_reset:
		place.erase("qi_mult_divine")
	else:
		place["qi_mult_divine"] = eff_target
	s.db.put("places", place)

	# Mandatory invalidation of ALL THREE caches so scalar, packed q, and native production refresh.
	TalentPlace.invalidate_place_q(s.db, place_id)
	WorldSimBackend.invalidate_geo_bundle_cache(s.db)
	MapProduction.invalidate_prod_places_cache(s.db)

	var pl_name: String = str(place.get("name", place_id))
	var audit: Dictionary = _commit_audit(
		s,
		"shift_land_qi",
		pre_count,
		[place_id],
		[],
		"history.divine_shift_land_qi",
		{"place": pl_name, "mult": eff_target},
		(
			"Thiên đạo khôi phục linh mạch tại %s về nguyên trạng (1.0x)." % pl_name
			if is_reset
			else "Thiên đạo cải biến linh mạch tại %s (%.2fx)." % [pl_name, eff_target]
		),
		pv.before,
		eff_target,
		eff_target - float(pv.before),
		{"place_id": place_id, "qi_mult_divine": eff_target, "reset": is_reset},
		[],
		false,
		[place_id]
	)
	return {
		"ok": true,
		"op": "shift_land_qi",
		"place_id": place_id,
		"before": pv.before,
		"after": eff_target,
		"before_density": pv.before_density,
		"after_density": pv.after_density,
		"reset": is_reset,
		"realized_delta": eff_target - float(pv.before),
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 18: edit_sect_politics ---------------------------------------------------


static func _preview_edit_sect_politics(s: GameSession, params: Dictionary) -> Dictionary:
	var action: String = str(params.get("action", "")).strip_edges().to_lower()
	if not _VALID_SECT_POLITICS_ACTIONS.has(action):
		return _err("invalid_action", "Unknown sect politics action '%s'." % action, {"action": action})
	var sid: String = str(params.get("sect_id", "")).strip_edges()
	var srec: Dictionary = _peek_pure(s.db, "sects", sid)
	if sid == "" or srec.is_empty():
		return _err("unknown_sect", "Unknown sect '%s'." % sid, {"sect_id": sid})
	if str(srec.get("status", "active")) == "fallen":
		return _err("sect_fallen", "Sect '%s' has already fallen." % sid, {"sect_id": sid})

	match action:
		"set_relation":
			var oid: String = str(params.get("other_sect_id", "")).strip_edges()
			var rel: String = str(params.get("relation", "")).strip_edges().to_lower()
			if oid == "" or oid == sid:
				return _err("invalid_args", "Two distinct sects are required.")
			if not _VALID_SECT_RELATIONS.has(rel):
				return _err("invalid_relation", "Invalid relation '%s'." % rel)
			var orec: Dictionary = _peek_pure(s.db, "sects", oid)
			if orec.is_empty():
				return _err("unknown_sect", "Unknown sect '%s'." % oid, {"other_sect_id": oid})
			if str(orec.get("status", "active")) == "fallen":
				return _err("sect_fallen", "Sect '%s' has already fallen." % oid, {"other_sect_id": oid})
			var rel_map: Dictionary = srec.get("relation", {}) as Dictionary if srec.get("relation") is Dictionary else {}
			var cur_rel: String = str(rel_map.get(oid, "peace"))
			var noop_r: bool = (
				cur_rel == rel
				and is_zero_approx(float(params.get("attitude_delta", 0.0)))
				and is_zero_approx(float(params.get("grudge_delta", 0.0)))
			)
			return {
				"ok": true,
				"op": "edit_sect_politics",
				"action": action,
				"sect_id": sid,
				"other_sect_id": oid,
				"relation": rel,
				"before": cur_rel,
				"after": rel,
				"delta": 0 if noop_r else 1,
				"noop": noop_r,
				"warnings": ["opens_sect_war"] if rel == "war" else [],
				"irreversible": rel == "war",
			}
		"force_succession":
			var succ_id: String = str(params.get("successor_id", "")).strip_edges()
			var prev_leader: String = str(srec.get("leader_id", "")).strip_edges()
			if succ_id != "":
				if succ_id == prev_leader:
					return _err("already_leader", "Cultivator is already the leader of this sect.")
				var sp: Dictionary = _peek_pure(s.db, "people", succ_id)
				if sp.is_empty():
					return _err("unknown_successor", "Unknown successor '%s'." % succ_id)
				if not bool(sp.get("alive", false)):
					return _err("dead_successor", "Successor is deceased.")
				if bool(sp.get("is_beast", false)):
					return _err("beast_successor", "Spirit Beast cannot lead a sect.")
				if str(sp.get("sect_id", "")).strip_edges() != sid:
					return _err("not_sect_member", "Successor is not a member of this sect.")
			return {
				"ok": true,
				"op": "edit_sect_politics",
				"action": action,
				"sect_id": sid,
				"successor_id": succ_id,
				"before": prev_leader,
				"after": succ_id if succ_id != "" else "(auto)",
				"delta": 1,
				"warnings": [],
				"irreversible": false,
			}
		"force_rebellion":
			var lord_id: String = str(srec.get("lord_id", "")).strip_edges()
			if lord_id == "":
				return _err("not_a_vassal", "Sect '%s' is not a vassal." % sid)
			var lrec: Dictionary = _peek_pure(s.db, "sects", lord_id)
			if lrec.is_empty() or str(lrec.get("status", "active")) == "fallen":
				return _err("unknown_lord", "Suzerain sect is missing or fallen.")
			var wars_v: Array = Array(srec.get("wars", []))
			var rel_v: Dictionary = srec.get("relation", {}) as Dictionary if srec.get("relation") is Dictionary else {}
			if wars_v.has(lord_id) or str(rel_v.get(lord_id, "")) == "war":
				return _err("already_rebelling", "Vassal is already at war with its suzerain.")
			return {
				"ok": true,
				"op": "edit_sect_politics",
				"action": action,
				"sect_id": sid,
				"lord_id": lord_id,
				"before": str(srec.get("loyalty_state", "loyal")),
				"after": "rebelling",
				"delta": 1,
				"warnings": ["opens_rebellion_war"],
				"irreversible": true,
			}
		"set_vassal_loyalty":
			var lord_id2: String = str(srec.get("lord_id", "")).strip_edges()
			if lord_id2 == "":
				return _err("not_a_vassal", "Sect '%s' is not a vassal." % sid)
			var l_chk: Dictionary = _parse_finite_float(params.get("loyalty", NAN))
			if not bool(l_chk.ok):
				return _err("invalid_args", "loyalty must be a finite number.")
			var ic: Dictionary = _interventions_cfg(s)
			var lo: float = float(ic.get("vassal_loyalty_min", 0.0))
			var hi: float = float(ic.get("vassal_loyalty_max", 100.0))
			var before_l: float = float(srec.get("loyalty", 50.0))
			var after_l: float = clampf(float(l_chk.value), lo, hi)
			return {
				"ok": true,
				"op": "edit_sect_politics",
				"action": action,
				"sect_id": sid,
				"lord_id": lord_id2,
				"before": before_l,
				"after": after_l,
				"delta": after_l - before_l,
				"noop": is_zero_approx(after_l - before_l),
				"warnings": [],
				"irreversible": false,
			}
	return _err("invalid_action", "Unknown sect politics action '%s'." % action)


static func _apply_edit_sect_politics(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_edit_sect_politics(s, params)
	if not bool(pv.ok):
		return pv
	var action: String = str(pv.action)
	var sid: String = str(pv.sect_id)
	if bool(pv.get("noop", false)):
		return _noop("edit_sect_politics", pv.before, pv.after, {"action": action, "sect_id": sid})

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var abs_s: int = s.season_index()
	var wctx: Dictionary = _open_conservation_window(s, false)
	var res: Dictionary = {}
	var targets: Array = [sid]
	var touched_ppl: Array = []

	match action:
		"set_relation":
			var oid: String = str(pv.other_sect_id)
			var rel: String = str(pv.relation)
			targets.append(oid)
			res = SectPolitics.set_relation(
				s.db,
				s.gd,
				sid,
				oid,
				rel,
				abs_s,
				{
					"cause_ref": intervention_id,
					"truce_seasons": int(params.get("truce_seasons", 16 if rel == "truce" else 0)),
					"attitude_delta": float(params.get("attitude_delta", 0.0)),
					"grudge_delta": float(params.get("grudge_delta", 0.0)),
				}
			)
			if not bool(res.get("ok", false)):
				return _err(str(res.get("reason", "set_relation_failed")), "Sect relation change failed.", res)
			if not bool(res.get("changed", true)):
				return _noop("edit_sect_politics", pv.before, pv.after, {"action": action, "sect_id": sid, "other_sect_id": oid})
			_stamp_events_cause_ref(s.db, Array(res.get("event_ids", [])), intervention_id)
		"force_succession":
			var succ_id: String = str(pv.successor_id)
			res = SectPolitics.force_succession(s.db, s.gd, sid, succ_id, abs_s, intervention_id)
			if not bool(res.get("ok", false)):
				return _err(str(res.get("reason", "force_succession_failed")), "Forced succession failed.", res)
			var new_lid: String = str(res.get("leader_id", ""))
			var old_lid: String = str(res.get("prev_leader_id", ""))
			if new_lid != "":
				touched_ppl.append(new_lid)
			if old_lid != "" and old_lid != new_lid:
				touched_ppl.append(old_lid)
			_stamp_events_cause_ref(s.db, Array(res.get("event_ids", [])), intervention_id)
		"force_rebellion":
			res = SectPolitics.force_rebellion(s.db, s.gd, sid, abs_s, {"cause_ref": intervention_id})
			if not bool(res.get("ok", false)):
				return _err(str(res.get("reason", "force_rebellion_failed")), "Forced rebellion failed.", res)
			var lid_v: String = str(res.get("lord_id", ""))
			if lid_v != "":
				targets.append(lid_v)
			var reb_eid: String = str(res.get("event_id", ""))
			if reb_eid != "":
				_stamp_events_cause_ref(s.db, [reb_eid], intervention_id)
			var reb_war_id: String = str(Dictionary(res.get("war", {})).get("id", ""))
			if reb_war_id != "":
				var w_rec_reb: Dictionary = s.db.get_record("world", SectPolitics.WARS)
				if not w_rec_reb.is_empty():
					for raw_rw in Array(w_rec_reb.get("wars", [])):
						if raw_rw is Dictionary and str((raw_rw as Dictionary).get("id", "")) == reb_war_id:
							(raw_rw as Dictionary)["cause_ref"] = intervention_id
							break
					s.db.put("world", w_rec_reb)
				WorldLedgers.record_war(s.db, {"war_id": reb_war_id, "cause_ref": intervention_id})
		"set_vassal_loyalty":
			var loy: float = float(params.get("loyalty", 50.0))
			res = SectPolitics.set_vassal_loyalty(s.db, s.gd, sid, loy, abs_s)
			if not bool(res.get("ok", false)):
				return _err(str(res.get("reason", "set_vassal_loyalty_failed")), "Loyalty edit failed.", res)
			if is_zero_approx(float(res.get("after", 0.0)) - float(res.get("before", 0.0))):
				return _noop("edit_sect_politics", pv.before, pv.after, {"action": action, "sect_id": sid})

	var win_check: Dictionary = _check_conservation_window(wctx)
	var sname: String = str(_peek_pure(s.db, "sects", sid).get("name", sid))
	var provider_pol: Object = _active_l10n_provider_ro()
	var is_en_pol: bool = _is_en_locale_ro(provider_pol)
	var action_label: String = _localized_sect_politics_action(action, provider_pol, is_en_pol)
	var action_key: String = "ui.god_mode.action." + action
	var pol_params := {"sect": sname, "action": action_label, "action_id": action, "action_key": action_key}
	var pol_summary: String = _resolve_l10n_key_ro(provider_pol, "history.divine_edit_sect_politics", pol_params)
	if pol_summary == "":
		pol_summary = (
			"The unseen hand of Thiên Đạo reshaped the politics of %s (%s)." % [sname, action_label]
			if is_en_pol
			else "Thiên đạo can thiệp chính sự tông môn %s (%s)." % [sname, action_label]
		)
	var audit: Dictionary = _commit_audit(
		s,
		"edit_sect_politics",
		pre_count,
		targets,
		touched_ppl,
		"history.divine_edit_sect_politics",
		pol_params,
		pol_summary,
		pv.before,
		pv.after,
		action,
		{"action": action, "action_key": action_key, "sect_id": sid},
		[],
		false
	)
	return {
		"ok": true,
		"op": "edit_sect_politics",
		"action": action,
		"sect_id": sid,
		"result": res,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 19: edit_sect_treasury ---------------------------------------------------


static func _parse_sect_treasury_request(s: GameSession, params: Dictionary) -> Dictionary:
	var sid: String = str(params.get("sect_id", "")).strip_edges()
	var srec: Dictionary = _peek_pure(s.db, "sects", sid)
	if sid == "" or srec.is_empty():
		return _err("unknown_sect", "Unknown sect '%s'." % sid, {"sect_id": sid})
	if str(srec.get("status", "active")) == "fallen":
		return _err("sect_fallen", "Sect '%s' has already fallen." % sid, {"sect_id": sid})
	var max_s: float = float(_max_stones(s))
	var signed_raw: float = 0.0
	if params.has("mode"):
		var mode_s: String = str(params.get("mode", "")).strip_edges().to_lower()
		if mode_s != "grant" and mode_s != "drain":
			return _err("invalid_mode", "mode must be 'grant' or 'drain'.")
		var a_chk: Dictionary = _parse_finite_float(params.get("amount", NAN))
		if not bool(a_chk.ok) or float(a_chk.value) < 0.0:
			return _err("invalid_amount", "amount must be a finite non-negative number.")
		signed_raw = float(a_chk.value) if mode_s == "grant" else -float(a_chk.value)
	else:
		var d_chk: Dictionary = _parse_finite_float(params.get("delta_stones", NAN))
		if not bool(d_chk.ok):
			return _err("invalid_amount", "delta_stones must be a finite number.")
		signed_raw = float(d_chk.value)
	var clamped_mag: float = clampf(absf(signed_raw), 0.0, max_s)
	var is_grant: bool = signed_raw >= 0.0
	return {
		"ok": true,
		"sect_id": sid,
		"srec": srec,
		"is_grant": is_grant,
		"raw_mag": absf(signed_raw),
		"clamped_mag": clamped_mag,
		"max_stones": max_s,
	}


static func _preview_edit_sect_treasury(s: GameSession, params: Dictionary) -> Dictionary:
	var req: Dictionary = _parse_sect_treasury_request(s, params)
	if not bool(req.ok):
		return req
	var sid: String = str(req.sect_id)
	var srec: Dictionary = req.srec as Dictionary
	var before_t: float = float(srec.get("treasury", 0.0))
	var is_grant: bool = bool(req.is_grant)
	var clamped_mag: float = float(req.clamped_mag)
	var realized: float = clamped_mag if is_grant else minf(maxf(0.0, before_t), clamped_mag)
	var after_t: float = (before_t + realized) if is_grant else maxf(0.0, before_t - realized)
	var warnings: Array = []
	if float(req.raw_mag) > float(req.max_stones):
		warnings.append("clamped_to_max_divine_stones")
	if not is_grant and clamped_mag > before_t:
		warnings.append("clamped_to_available_treasury")
	return {
		"ok": true,
		"op": "edit_sect_treasury",
		"sect_id": sid,
		"is_grant": is_grant,
		"before": before_t,
		"after": after_t,
		"delta": realized if is_grant else -realized,
		"realized": realized,
		"noop": realized <= 0.0,
		"warnings": warnings,
		"irreversible": false,
	}


static func _apply_edit_sect_treasury(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_edit_sect_treasury(s, params)
	if not bool(pv.ok):
		return pv
	var sid: String = str(pv.sect_id)
	var before_t: float = float(pv.before)
	if bool(pv.get("noop", false)):
		return _noop("edit_sect_treasury", before_t, before_t, {"sect_id": sid, "realized": 0.0})

	var pre_count: int = _pre_intervention_count(s.db)
	var is_grant: bool = bool(pv.is_grant)
	var req_mag: float = float(pv.realized)
	var has_econ: bool = s.db.count(WorldEconomy.TABLE) > 0
	var realized: float = 0.0
	var win_check: Dictionary = {"ok": true, "market_enabled": false, "gap_w": 0.0}
	if has_econ:
		var holder: String = "sect:" + sid
		var ledger := MoneyLedger.new(s.db, s.player)
		var win: Dictionary = ledger.begin_intervention_window()
		realized = (
			ledger.mint(holder, req_mag, "divine")
			if is_grant
			else ledger.burn(holder, req_mag, "divine")
		)
		win_check = ledger.check_intervention_window(win)
	else:
		var srec_m: Dictionary = s.db.get_record("sects", sid)
		var cur_t: float = maxf(0.0, float(srec_m.get("treasury", 0.0)))
		if is_grant:
			realized = req_mag
			srec_m["treasury"] = cur_t + realized
		else:
			realized = minf(cur_t, req_mag)
			srec_m["treasury"] = maxf(0.0, cur_t - realized)
		s.db.put("sects", srec_m)
	if realized <= 0.0:
		return _noop("edit_sect_treasury", before_t, before_t, {"sect_id": sid, "realized": 0.0, "conservation": win_check})

	var after_t: float = float(_peek_pure(s.db, "sects", sid).get("treasury", before_t))
	var signed_delta: float = realized if is_grant else -realized
	var sname: String = str(_peek_pure(s.db, "sects", sid).get("name", sid))
	var amt_disp: String = _format_stones_display(realized, false)
	var delta_disp: String = _format_stones_display(signed_delta, true)
	var audit: Dictionary = _commit_audit(
		s,
		"edit_sect_treasury",
		pre_count,
		[sid],
		[],
		"history.divine_edit_sect_treasury",
		{"sect": sname, "delta": delta_disp, "amount": amt_disp},
		(
			"Thiên đạo ban %s linh thạch vào tông khố %s." % [amt_disp, sname]
			if is_grant
			else "Thiên đạo thu hồi %s linh thạch từ tông khố %s." % [amt_disp, sname]
		),
		before_t,
		after_t,
		realized,
		{"sect_id": sid, "realized_delta": signed_delta},
		[],
		false
	)
	return {
		"ok": true,
		"op": "edit_sect_treasury",
		"sect_id": sid,
		"before": before_t,
		"after": after_t,
		"realized": realized,
		"realized_delta": signed_delta,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"conservation": win_check,
		"events": audit.events,
	}


# --- Op 20: set_storyteller_rules (Grand-Sim v2, ADR-0017 Addendum) --------------


static func _parse_storyteller_request_pure(s: GameSession, params: Dictionary) -> Dictionary:
	var before: Dictionary = StorytellerRules.get_rules(s.db, s.gd)
	var req_preset_raw: Variant = params.get("preset", params.get("preset_id", null))
	var req_preset: String = ""
	if req_preset_raw != null:
		req_preset = str(req_preset_raw).strip_edges().to_lower()
		if req_preset != "" and req_preset != StorytellerRules.CUSTOM_PRESET and not StorytellerRules.has_preset(req_preset, s.gd):
			return _err(
				"invalid_preset",
				"Unknown Storyteller preset '%s'." % str(req_preset_raw),
				{"preset": str(req_preset_raw)}
			)

	var merged: Dictionary
	var applied_named_preset: bool = false
	if req_preset != "" and StorytellerRules.has_preset(req_preset, s.gd):
		merged = StorytellerRules.preset_rules(req_preset, s.gd)
		merged["bypass_caps"] = bool(before.get("bypass_caps", false))
		applied_named_preset = true
	else:
		merged = before.duplicate(true)
		if req_preset == StorytellerRules.CUSTOM_PRESET:
			merged["preset"] = StorytellerRules.CUSTOM_PRESET

	var clean_updates: Dictionary = {}
	if req_preset != "":
		clean_updates["preset"] = req_preset

	var warnings: Array = []
	var any_dial_override: bool = false
	for dial_k in StorytellerRules.DIAL_KEYS:
		if not params.has(dial_k):
			continue
		var chk: Dictionary = _parse_finite_float(params[dial_k])
		if not bool(chk.ok):
			return _err(
				"invalid_dial_value",
				"Storyteller dial '%s' must be a finite number." % dial_k,
				{"dial": dial_k}
			)
		var raw_f: float = float(chk.value)
		var b: Vector2 = StorytellerRules.bounds_for(dial_k, s.gd)
		var clamped_f: float = clampf(raw_f, b.x, b.y)
		if not is_equal_approx(raw_f, clamped_f):
			warnings.append("clamped_" + dial_k)
		merged[dial_k] = clamped_f
		clean_updates[dial_k] = clamped_f
		any_dial_override = true

	var bypass_toggled_on: bool = false
	if params.has("bypass_caps"):
		var bp: bool = bool(params["bypass_caps"])
		merged["bypass_caps"] = bp
		clean_updates["bypass_caps"] = bp
		if bp:
			bypass_toggled_on = true
			warnings.append("bypass_caps_enabled")

	if any_dial_override:
		if not applied_named_preset and req_preset == "":
			merged["preset"] = StorytellerRules.CUSTOM_PRESET
			clean_updates["preset"] = StorytellerRules.CUSTOM_PRESET
		elif applied_named_preset:
			var ref_p: Dictionary = StorytellerRules.preset_rules(req_preset, s.gd)
			var diverges: bool = false
			for dk in StorytellerRules.DIAL_KEYS:
				if not is_equal_approx(float(merged.get(dk, 1.0)), float(ref_p.get(dk, 1.0))):
					diverges = true
					break
			if diverges:
				merged["preset"] = StorytellerRules.CUSTOM_PRESET
				clean_updates["preset"] = StorytellerRules.CUSTOM_PRESET

	var after: Dictionary = StorytellerRules.clamp_rules(merged, s.gd)
	var changed: bool = false
	if str(before.get("preset", "")) != str(after.get("preset", "")):
		changed = true
	if bool(before.get("bypass_caps", false)) != bool(after.get("bypass_caps", false)):
		changed = true
	for dk2 in StorytellerRules.DIAL_KEYS:
		if not is_equal_approx(float(before.get(dk2, 1.0)), float(after.get(dk2, 1.0))):
			changed = true
			break

	return {
		"ok": true,
		"before": before,
		"after": after,
		"updates": clean_updates,
		"noop": not changed,
		"warnings": warnings,
		"bypass_toggled_on": bypass_toggled_on,
	}


static func _preview_set_storyteller_rules(s: GameSession, params: Dictionary) -> Dictionary:
	var parsed: Dictionary = _parse_storyteller_request_pure(s, params)
	if not bool(parsed.ok):
		return parsed
	var after: Dictionary = parsed.after as Dictionary
	return {
		"ok": true,
		"op": "set_storyteller_rules",
		"preset": str(after.get("preset", StorytellerRules.DEFAULT_PRESET)),
		"before": parsed.before,
		"after": after,
		"delta": 0 if bool(parsed.noop) else 1,
		"noop": bool(parsed.noop),
		"warnings": parsed.warnings,
		"irreversible": bool(parsed.bypass_toggled_on),
	}


static func _apply_set_storyteller_rules(s: GameSession, params: Dictionary) -> Dictionary:
	var parsed: Dictionary = _parse_storyteller_request_pure(s, params)
	if not bool(parsed.ok):
		return parsed
	var before: Dictionary = parsed.before as Dictionary
	var after_plan: Dictionary = parsed.after as Dictionary
	if bool(parsed.noop):
		return _noop("set_storyteller_rules", before, after_plan, {"preset": str(after_plan.get("preset", ""))})

	var pre_count: int = _pre_intervention_count(s.db)
	var stored: Dictionary = StorytellerRules.apply_rules(s.db, parsed.updates as Dictionary, s.gd)

	# Monotonically ensure sandbox_latched remains latched (especially on bypass_caps = true).
	if bool(stored.get("bypass_caps", false)):
		var obs_b: Dictionary = _ensure_observer_state_for_write(s.db)
		obs_b["sandbox_latched"] = true
		s.db.put("world", obs_b)
		s.cheated = true

	# Refresh Qi caches if continental qi_mult changed.
	if not is_equal_approx(float(before.get("qi_mult", 1.0)), float(stored.get("qi_mult", 1.0))):
		WorldSimBackend.invalidate_geo_bundle_cache(s.db)
		MapProduction.invalidate_prod_places_cache(s.db)

	var preset_s: String = str(stored.get("preset", StorytellerRules.CUSTOM_PRESET))
	var audit: Dictionary = _commit_audit(
		s,
		"set_storyteller_rules",
		pre_count,
		[StorytellerRules.RECORD_ID],
		[],
		"history.divine_set_storyteller_rules",
		{
			"preset": preset_s,
			"bypass_caps": bool(stored.get("bypass_caps", false)),
		},
		"Thiên đạo điều chỉnh quy luật thiên địa (%s)." % preset_s,
		before,
		stored,
		preset_s,
		{
			"preset": preset_s,
			"rules": stored.duplicate(true),
			"bypass_caps": bool(stored.get("bypass_caps", false)),
		},
		[],
		false
	)
	return {
		"ok": true,
		"op": "set_storyteller_rules",
		"preset": preset_s,
		"rules": stored.duplicate(true),
		"before": before,
		"after": stored.duplicate(true),
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 21: create_cultivator (Grand-Sim v2, ADR-0017 Addendum) ------------------


static func _count_god_created_pure(db: WorldDB) -> int:
	if db == null:
		return 0
	var obs: Dictionary = _peek_pure(db, "world", OBSERVER_STATE_ID)
	var tracked: int = maxi(0, int(obs.get("god_created_count", 0)))
	var scanned: int = 0
	var ppl_v: Dictionary = db.table_view("people")
	for raw_p in ppl_v.values():
		if raw_p is Dictionary and str((raw_p as Dictionary).get("created_by", "")) == "god_spawn":
			scanned += 1
	return maxi(tracked, scanned)


static func _parse_linh_can_param_pure(raw: Variant) -> Variant:
	if raw == null:
		return null
	if raw is LinhCan:
		return raw
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if d.is_empty():
			return null
		if d.has("elements") and d["elements"] is Dictionary:
			return LinhCan.from_dict(d)
		var elem_map: Dictionary = {}
		for k in d:
			var fv: Dictionary = _parse_finite_float(d[k])
			if bool(fv.ok) and float(fv.value) > 0.0:
				elem_map[str(k).strip_edges().to_lower()] = float(fv.value)
		if not elem_map.is_empty():
			return LinhCan.from_dict({"elements": elem_map})
		return null
	if raw is Array:
		var arr: Array = raw as Array
		var clean_elems: Array[String] = []
		for item in arr:
			var es: String = str(item).strip_edges().to_lower()
			if es != "" and not clean_elems.has(es):
				clean_elems.append(es)
		if clean_elems.is_empty():
			return null
		var share: float = 100.0 / float(clean_elems.size())
		var elem_d: Dictionary = {}
		for es2 in clean_elems:
			elem_d[es2] = share
		return LinhCan.from_dict({"elements": elem_d})
	if raw is String:
		var s_in: String = (raw as String).strip_edges()
		if s_in == "":
			return null
		var parts: PackedStringArray = s_in.split(",", false)
		var clean_p: Array[String] = []
		for p in parts:
			var ps: String = p.strip_edges().to_lower()
			if ps != "" and not clean_p.has(ps):
				clean_p.append(ps)
		if clean_p.is_empty():
			return null
		var share2: float = 100.0 / float(clean_p.size())
		var elem_d2: Dictionary = {}
		for ps2 in clean_p:
			elem_d2[ps2] = share2
		return LinhCan.from_dict({"elements": elem_d2})
	return null


static func _validate_passable_place_pure(s: GameSession, place_id: String, reject_ruined: bool = false) -> Dictionary:
	var pid: String = place_id.strip_edges()
	if pid == "":
		return _err("missing_place_id", "Missing target place_id.")
	var pl: Dictionary = _peek_pure(s.db, "places", pid)
	if pl.is_empty():
		return _err("unknown_place", "Unknown place '%s'." % pid, {"place_id": pid})
	var ptype: String = str(pl.get("type", "")).strip_edges().to_lower()
	if ptype == "sea" or bool(pl.get("impassable", false)):
		return _err("impassable_place", "Place '%s' is impassable." % pid, {"place_id": pid})
	if reject_ruined and str(pl.get("status", "")).strip_edges().to_lower() == "ruined":
		return _err("place_ruined", "Place '%s' is a permanent ruin." % pid, {"place_id": pid})
	return {"ok": true, "place_id": pid, "place": pl}


static func _preview_create_cultivator(s: GameSession, params: Dictionary) -> Dictionary:
	var cur_count: int = _count_god_created_pure(s.db)
	var cap: int = _max_god_created(s)
	if cur_count >= cap:
		return _err(
			"god_created_cap_exceeded",
			"Maximum god-created cultivators reached (%d/%d)." % [cur_count, cap],
			{"current_count": cur_count, "max_god_created_cultivators": cap}
		)
	var place_chk: Dictionary = _validate_passable_place_pure(
		s, str(params.get("place_id", params.get("location_id", ""))), false
	)
	if not bool(place_chk.ok):
		return place_chk
	var place_id: String = str(place_chk.place_id)
	var place: Dictionary = place_chk.place as Dictionary

	var max_r: int = maxi(0, s.gd.realms().size() - 1) if (s.gd != null and not s.gd.realms().is_empty()) else 4
	var realm_idx: int = int(params.get("realm_index", 0))
	if realm_idx < 0 or realm_idx > max_r:
		return _err("invalid_realm", "Realm index %d out of range [0..%d]." % [realm_idx, max_r])
	var max_st: int = maxi(0, s.gd.stage_count(realm_idx) - 1) if s.gd != null else 3
	var stage_i: int = int(params.get("stage", 0))
	if stage_i < 0 or stage_i > max_st:
		return _err("invalid_stage", "Stage %d out of range [0..%d]." % [stage_i, max_st])

	if params.has("age") and params["age"] != null:
		var a_chk: Dictionary = _parse_finite_float(params["age"])
		if not bool(a_chk.ok) or float(a_chk.value) < 12.0:
			return _err("invalid_age", "age must be a finite number >= 12.0.")

	var raw_stones_v: Variant = params.get(
		"starting_stones", params.get("purse_lt", params.get("linh_thach", params.get("stones", 0.0)))
	)
	var st_chk: Dictionary = _parse_finite_float(raw_stones_v)
	if not bool(st_chk.ok) or float(st_chk.value) < 0.0:
		return _err("invalid_amount", "starting_stones must be a finite non-negative number.")
	var max_s: float = float(_max_stones(s))
	var raw_stones: float = float(st_chk.value)
	var clamped_stones: float = clampf(raw_stones, 0.0, max_s)
	var warnings: Array = []
	if raw_stones > max_s:
		warnings.append("clamped_to_max_divine_stones")

	var sect_id: String = str(params.get("sect_id", "")).strip_edges()
	if sect_id != "":
		var srec: Dictionary = _peek_pure(s.db, "sects", sect_id)
		if srec.is_empty():
			return _err("unknown_sect", "Unknown sect '%s'." % sect_id, {"sect_id": sect_id})
		if str(srec.get("status", "active")) == "fallen":
			return _err("sect_fallen", "Sect '%s' has already fallen." % sect_id, {"sect_id": sect_id})

	var lineage_id: String = str(params.get("dao_lineage_id", "")).strip_edges()
	if lineage_id != "":
		var w_led: Dictionary = _peek_pure(s.db, "world", WorldLedgers.WORLD_ID)
		var lins_v: Variant = w_led.get("dao_lineages", null)
		if not (lins_v is Dictionary) or not (lins_v as Dictionary).has(lineage_id):
			return _err("unknown_lineage", "Unknown Dao lineage '%s'." % lineage_id, {"dao_lineage_id": lineage_id})

	var traits_clean: Array[String] = []
	if params.has("traits") and params["traits"] is Array:
		var cat: Dictionary = NpcTraits.catalogue(s.gd) if s.gd != null else {}
		var by_id: Dictionary = cat.get("by_id", {}) as Dictionary
		for raw_t in params["traits"] as Array:
			var tid: String = str(raw_t).strip_edges()
			if tid == "":
				continue
			if not by_id.is_empty() and not by_id.has(tid):
				return _err("unknown_trait", "Unknown trait '%s'." % tid, {"trait_id": tid})
			if not traits_clean.has(tid):
				traits_clean.append(tid)

	var gender_s: String = str(params.get("gender", "")).strip_edges().to_lower()
	if gender_s != "" and gender_s != "male" and gender_s != "female":
		return _err("invalid_gender", "gender must be 'male' or 'female'.")

	return {
		"ok": true,
		"op": "create_cultivator",
		"place_id": place_id,
		"place_name": str(place.get("name", place_id)),
		"name": str(params.get("name", "")).strip_edges(),
		"gender": gender_s,
		"realm_index": realm_idx,
		"stage": stage_i,
		"sect_id": sect_id,
		"dao_lineage_id": lineage_id,
		"traits": traits_clean,
		"starting_stones": clamped_stones,
		"before": cur_count,
		"after": cur_count + 1,
		"delta": 1,
		"cap": cap,
		"warnings": warnings,
		"irreversible": false,
	}


static func _apply_create_cultivator(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_create_cultivator(s, params)
	if not bool(pv.ok):
		return pv

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var place_id: String = str(pv.place_id)
	var place: Dictionary = _peek_pure(s.db, "places", place_id)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "create_cultivator", place_id)
	var builds: BuildGenerator = s.builds if s.builds != null else BuildGenerator.new(s.gd, s.tree, s.db)

	var sect_id: String = str(pv.sect_id)
	var sect_rank: String = ""
	if sect_id != "":
		sect_rank = str(params.get("sect_rank", "")).strip_edges()
		if sect_rank == "":
			sect_rank = "noi_mon" if int(pv.realm_index) >= 1 else "ngoai_mon"
		if sect_rank == "tong_chu":
			sect_rank = "truong_lao"

	var opts := {
		"realm_index": int(pv.realm_index),
		"stage": int(pv.stage),
		"location_id": place_id,
		"birthplace": place_id,
		"sect_id": sect_id,
		"sect_rank": sect_rank,
		"created_by": "god_spawn",
		"game_seed": str(s.seed_value),
		"skip_power": false,
		"land": LinhCan.province_land(s.gd, place) if s.gd != null else {},
	}
	if str(pv.gender) != "":
		opts["gender"] = str(pv.gender)
	if str(pv.name) != "":
		opts["name"] = str(pv.name)
	if params.has("age") and params["age"] != null:
		opts["age"] = float(params["age"])
	var arch_s: String = str(params.get("archetype", "")).strip_edges()
	if arch_s != "":
		opts["archetype"] = arch_s
	var parsed_lc: Variant = _parse_linh_can_param_pure(params.get("linh_can", params.get("element", null)))
	if parsed_lc is LinhCan:
		opts["linh_can"] = parsed_lc
		opts["take_linh_can"] = true

	var wctx: Dictionary = _open_conservation_window(s, false)
	var pid: String = builds.create_person(local_rng, opts)
	if pid == "":
		return _err("create_cultivator_failed", "Failed to create cultivator.")

	_sync_person_before_write(s.db, pid, true)
	var rec: Dictionary = s.db.get_record("people", pid)
	var age_f: float = maxf(12.0, float(rec.get("age", 16.0)))
	rec["born_year"] = s.year - int(floor(age_f))
	rec["created_by"] = "god_spawn"
	rec["divine_touched"] = true
	rec["has_ledger_or_biography_milestone"] = true
	rec["cause_ref"] = intervention_id
	rec["linh_thach"] = 0.0

	var req_traits: Array = pv.traits as Array
	if not req_traits.is_empty() and s.gd != null:
		var cat: Dictionary = NpcTraits.catalogue(s.gd)
		for raw_tid in req_traits:
			_add_any_trait(s.gd, s.db, rec, cat, str(raw_tid), s.season_index(), 1)

	s.db.put("people", rec)
	s.db.mark_hook_dirty(pid)
	s.db.mark_s2_dirty(pid)

	if sect_id != "":
		var srec: Dictionary = s.db.get_record("sects", sect_id)
		if not srec.is_empty():
			var mems: Array = Array(srec.get("members", [])).duplicate()
			if not mems.has(pid):
				mems.append(pid)
				srec["members"] = mems
				s.db.put("sects", srec)

	var lineage_id: String = str(pv.dao_lineage_id)
	if lineage_id != "":
		DaoLineages.enroll_member(s.db, lineage_id, pid)

	var req_stones: float = float(pv.starting_stones)
	var minted_stones: float = 0.0
	if req_stones > 0.0:
		var ledger_v: Variant = wctx.get("ledger", null)
		if ledger_v is MoneyLedger:
			minted_stones = (ledger_v as MoneyLedger).mint("npc:" + pid, req_stones, "god_spawn")
		else:
			_sync_person_before_write(s.db, pid, false)
			var rec_m: Dictionary = s.db.get_record("people", pid)
			rec_m["linh_thach"] = req_stones
			s.db.put("people", rec_m)
			minted_stones = req_stones

	builds.refresh_power(pid)
	if s.ratings != null and s.ratings.enabled():
		var c_reg: Character = Character.from_dict(s.db.peek_record("people", pid))
		s.ratings.ensure(c_reg)

	var obs_w: Dictionary = _ensure_observer_state_for_write(s.db)
	var next_god_count: int = int(pv.before) + 1
	obs_w["god_created_count"] = next_god_count
	s.db.put("world", obs_w)

	var win_check: Dictionary = _check_conservation_window(wctx)
	var final_rec: Dictionary = _peek_pure(s.db, "people", pid)
	var pname: String = str(final_rec.get("name", pid))
	var pl_name: String = str(place.get("name", place_id))
	var audit: Dictionary = _commit_audit(
		s,
		"create_cultivator",
		pre_count,
		[pid, place_id],
		[pid],
		"history.divine_create_cultivator",
		{"person": pname, "place": pl_name},
		"Thiên đạo giáng hóa tu sĩ %s tại %s." % [pname, pl_name],
		int(pv.before),
		next_god_count,
		pid,
		{
			"person_id": pid,
			"place_id": place_id,
			"sect_id": sect_id,
			"realm_index": int(final_rec.get("realm_index", pv.realm_index)),
			"starting_stones": minted_stones,
		},
		[],
		false,
		[place_id]
	)
	return {
		"ok": true,
		"op": "create_cultivator",
		"person_id": pid,
		"target_id": pid,
		"name": pname,
		"place_id": place_id,
		"sect_id": sect_id,
		"born_year": int(final_rec.get("born_year", s.year)),
		"starting_stones": minted_stones,
		"god_created_count": next_god_count,
		"conservation": win_check,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 22: drop_relic_lure (Grand-Sim v2, ADR-0017 Addendum) --------------------


static func _count_unowned_map_relics_pure(db: WorldDB) -> int:
	if db == null:
		return 0
	var places_tbl: Dictionary = db.table_view("places")
	var items_tbl: Dictionary = db.table_view("items")
	var n: int = 0
	for raw_it in items_tbl.values():
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		if _is_item_destroyed_pure(it):
			continue
		var owner_id: String = str(it.get("owner_id", "")).strip_edges()
		var pl_id: String = str(it.get("place_id", it.get("location_id", ""))).strip_edges()
		var is_on_map_unowned: bool = owner_id == "" and pl_id != "" and places_tbl.has(pl_id)
		if not is_on_map_unowned:
			continue
		var is_relic: bool = (
			bool(it.get("lure", false))
			or bool(it.get("divine_touched", false))
			or bool(it.get("legendary", false))
			or bool(it.get("unique", false))
			or str(it.get("named", "")).strip_edges() != ""
		)
		if is_relic:
			n += 1
	return n


static func _preview_drop_relic_lure(s: GameSession, params: Dictionary) -> Dictionary:
	var cur_count: int = _count_unowned_map_relics_pure(s.db)
	var cap: int = _max_unowned_map_relics(s)
	if cur_count >= cap:
		return _err(
			"relic_lure_cap_exceeded",
			"Maximum unowned map relics reached (%d/%d)." % [cur_count, cap],
			{"current_count": cur_count, "max_unowned_map_relics": cap}
		)
	var place_chk: Dictionary = _validate_passable_place_pure(
		s, str(params.get("place_id", params.get("target_id", ""))), false
	)
	if not bool(place_chk.ok):
		return place_chk
	var place_id: String = str(place_chk.place_id)
	var place: Dictionary = place_chk.place as Dictionary

	var template_id: String = str(params.get("template_id", "")).strip_edges()
	var resolved_kind: String = "auto_relic"
	var preview_name: String = str(params.get("name", "")).strip_edges()
	var req_elem: String = str(params.get("element", "")).strip_edges().to_lower()
	if req_elem == "any":
		req_elem = ""
	if template_id != "":
		var existing_u: Dictionary = _find_existing_unique_pure(s, template_id)
		if not existing_u.is_empty():
			return _err(
				"unique_artifact_already_exists",
				"Unique artifact '%s' already exists in the world." % template_id,
				{"template_id": template_id, "existing_item_id": str(existing_u.get("id", ""))}
			)
		var cat: Dictionary = _resolve_catalog_template_kind(s, template_id, str(params.get("kind", "")))
		if not bool(cat.ok):
			return _err("unknown_template", "Unknown relic template '%s'." % template_id, {"template_id": template_id})
		resolved_kind = str(cat.resolved_kind)
		if resolved_kind == "named" and req_elem != "" and s.gd != null:
			var nt: Dictionary = s.gd.named_item(template_id)
			var nt_elem: String = str(nt.get("element", "")).strip_edges().to_lower()
			if nt_elem != req_elem:
				return _err(
					"no_matching_relic_element",
					"Named relic template '%s' does not match element '%s'." % [template_id, req_elem],
					{"template_id": template_id, "element": req_elem}
				)
		if preview_name == "":
			preview_name = str(cat.name)
	elif req_elem != "" and s.gd != null and not s.gd.named_items().is_empty():
		var matched_any: bool = false
		for raw_ni_p in s.gd.named_items():
			if not (raw_ni_p is Dictionary):
				continue
			var nid_p: String = str((raw_ni_p as Dictionary).get("id", "")).strip_edges()
			var nelem_p: String = str((raw_ni_p as Dictionary).get("element", "")).strip_edges().to_lower()
			if nid_p != "" and nelem_p == req_elem and _find_existing_unique_pure(s, nid_p).is_empty():
				matched_any = true
				break
		if not matched_any:
			return _err(
				"no_matching_relic_element",
				"No unspawned relic template matches element '%s'." % req_elem,
				{"element": req_elem}
			)

	var tier: int = clampi(int(params.get("realm_tier", params.get("tier", 3))), 0, 4)
	var grade: int = clampi(int(params.get("grade", 3)), 0, 4)
	return {
		"ok": true,
		"op": "drop_relic_lure",
		"place_id": place_id,
		"place_name": str(place.get("name", place_id)),
		"template_id": template_id,
		"resolved_kind": resolved_kind,
		"item_name": preview_name,
		"element": req_elem,
		"realm_tier": tier,
		"grade": grade,
		"before": cur_count,
		"after": cur_count + 1,
		"delta": 1,
		"cap": cap,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_drop_relic_lure(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_drop_relic_lure(s, params)
	if not bool(pv.ok):
		return pv

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var place_id: String = str(pv.place_id)
	var place: Dictionary = _peek_pure(s.db, "places", place_id)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "drop_relic_lure", place_id)
	var fac: ItemFactory = s.items if s.items != null else ItemFactory.new(s.gd)
	var wctx: Dictionary = _open_conservation_window(s, false)

	var template_id: String = str(pv.template_id)
	var rkind: String = str(pv.resolved_kind)
	var tier: int = int(pv.realm_tier)
	var grade: int = int(pv.grade)
	var elem: String = str(pv.get("element", "")).strip_edges().to_lower()
	var item: Dictionary = {}

	if template_id != "":
		match rkind:
			"named":
				item = fac.named_artifact(template_id, tier, s.db, s.year)
			"treasure":
				item = fac.treasure(template_id)
			"artifact_base":
				item = fac.artifact(local_rng, tier, grade, elem, template_id)
			"herb":
				item = fac.herb(template_id, maxf(100.0, float(params.get("age", 1000.0))))
			"pill":
				item = fac.pill(template_id, clampi(int(params.get("quality", 3)), 0, 4), 1)
			"material":
				item = fac.material(template_id, 1)
			"talisman":
				item = fac.talisman(template_id, tier, 1)
			"cong_phap":
				var cp_tpl: Dictionary = _find_cong_phap_template(s.gd, template_id)
				if not cp_tpl.is_empty():
					item = fac.manual_from_template(cp_tpl)
			"storage":
				item = fac.storage(clampi(int(params.get("rarity", 5)), 1, 6))
	else:
		# Deterministically pick an unspawned named relic matching requested element (when specified),
		# or synthesize an artifact when named catalog is absent.
		var chosen_named: String = ""
		if s.gd != null and not s.gd.named_items().is_empty():
			var unspawned: Array[String] = []
			for raw_ni in s.gd.named_items():
				if not (raw_ni is Dictionary):
					continue
				var ni_d: Dictionary = raw_ni as Dictionary
				var nid: String = str(ni_d.get("id", "")).strip_edges()
				if nid == "":
					continue
				if elem != "":
					var ni_elem: String = str(ni_d.get("element", "")).strip_edges().to_lower()
					if ni_elem != elem:
						continue
				if _find_existing_unique_pure(s, nid).is_empty():
					unspawned.append(nid)
			unspawned.sort()
			if elem != "" and unspawned.is_empty():
				return _err(
					"no_matching_relic_element",
					"No unspawned relic template matches element '%s'." % elem,
					{"element": elem}
				)
			if not unspawned.is_empty():
				chosen_named = unspawned[local_rng.randi() % unspawned.size()]
		if chosen_named != "":
			item = fac.named_artifact(chosen_named, tier, s.db, s.year)
			template_id = chosen_named
		if item.is_empty():
			if elem != "" and s.gd != null and not s.gd.named_items().is_empty():
				return _err(
					"no_matching_relic_element",
					"No unspawned relic template matches element '%s'." % elem,
					{"element": elem}
				)
			item = fac.artifact(local_rng, tier, grade, elem)

	if item.is_empty():
		return _err("drop_relic_failed", "Failed to instantiate relic lure.")

	var custom_name: String = str(params.get("name", "")).strip_edges()
	if custom_name != "":
		item["name"] = custom_name
	item["owner_id"] = ""
	item["place_id"] = place_id
	item["location_id"] = place_id
	item["divine_touched"] = true
	item["lure"] = true
	item["legendary"] = true
	item["market_basket_excluded"] = true
	item["rarity"] = maxi(5, int(item.get("rarity", 5)))
	item["dropped_year"] = s.year
	item["dropped_season"] = s.season
	item["cause_ref"] = intervention_id

	var new_iid: String = s.db.add("items", item)
	var iname: String = str(item.get("name", new_iid))
	var pl_name: String = str(place.get("name", place_id))

	WorldLedgers.record_artifact_event(
		s.db,
		new_iid,
		{
			"kind": "lost",
			"year": s.year,
			"season": s.season,
			"place_id": place_id,
			"place_name": pl_name,
			"item_name": iname,
			"item_kind": str(item.get("kind", "artifact")),
			"named_key": str(item.get("named", "")),
			"cause_ref": intervention_id,
		}
	)

	var win_check: Dictionary = _check_conservation_window(wctx)
	var after_count: int = _count_unowned_map_relics_pure(s.db)
	var audit: Dictionary = _commit_audit(
		s,
		"drop_relic_lure",
		pre_count,
		[place_id, new_iid],
		[],
		"history.divine_drop_relic_lure",
		{"item": iname, "place": pl_name},
		"Thiên đạo giáng di bảo %s xuống %s." % [iname, pl_name],
		int(pv.before),
		after_count,
		new_iid,
		{
			"item_id": new_iid,
			"place_id": place_id,
			"template_id": template_id,
			"lure": true,
			"market_basket_excluded": true,
		},
		[],
		false,
		[place_id]
	)
	return {
		"ok": true,
		"op": "drop_relic_lure",
		"item_id": new_iid,
		"item_name": iname,
		"element": str(item.get("element", "")),
		"tier": int(item.get("tier", tier)),
		"place_id": place_id,
		"unowned_map_relic_count": after_count,
		"conservation": win_check,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 23: found_sect (Grand-Sim v2, ADR-0017 Addendum) -------------------------


static func _place_has_active_sect_pure(db: WorldDB, place_id: String) -> String:
	if db == null or place_id == "":
		return ""
	var pl: Dictionary = _peek_pure(db, "places", place_id)
	var p_sid: String = str(pl.get("sect_id", "")).strip_edges()
	if p_sid != "":
		var ps: Dictionary = _peek_pure(db, "sects", p_sid)
		if not ps.is_empty() and str(ps.get("status", "active")) != "fallen":
			return p_sid
	for raw_s in db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var sr: Dictionary = raw_s as Dictionary
		if str(sr.get("status", "active")) == "fallen":
			continue
		if str(sr.get("hq_place_id", "")).strip_edges() == place_id:
			return str(sr.get("id", ""))
	return ""


static func _active_sect_led_by_pure(db: WorldDB, pid: String) -> String:
	if db == null or pid == "":
		return ""
	for raw_s in db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var sr: Dictionary = raw_s as Dictionary
		if str(sr.get("status", "active")) == "fallen":
			continue
		if str(sr.get("leader_id", "")).strip_edges() == pid:
			return str(sr.get("id", ""))
	return ""


static func _preview_found_sect(s: GameSession, params: Dictionary) -> Dictionary:
	var place_chk: Dictionary = _validate_passable_place_pure(
		s, str(params.get("place_id", "")), true
	)
	if not bool(place_chk.ok):
		return place_chk
	var place_id: String = str(place_chk.place_id)
	var place: Dictionary = place_chk.place as Dictionary
	var occ_sid: String = _place_has_active_sect_pure(s.db, place_id)
	if occ_sid != "":
		return _err(
			"place_occupied_by_sect",
			"Place '%s' already hosts active sect '%s'." % [place_id, occ_sid],
			{"place_id": place_id, "existing_sect_id": occ_sid}
		)

	var founder_id: String = str(params.get("founder_id", params.get("target_id", ""))).strip_edges()
	var f_chk: Dictionary = _validate_living_person_pure(s, founder_id)
	if not bool(f_chk.ok):
		return f_chk
	founder_id = str(f_chk.id)
	if _is_embodied_player(s, founder_id):
		return _err("player_cannot_found_sect", "Detach from embodied host before founding a sect via God Mode.")
	var led_sid: String = _active_sect_led_by_pure(s.db, founder_id)
	if led_sid != "":
		return _err(
			"founder_already_sect_leader",
			"Cultivator '%s' already leads active sect '%s'." % [founder_id, led_sid],
			{"founder_id": founder_id, "sect_id": led_sid}
		)

	var kind_s: String = str(params.get("kind", "minor")).strip_edges().to_lower()
	if kind_s != "minor" and kind_s != "great":
		return _err("invalid_sect_kind", "Sect kind must be 'minor' or 'great'.")
	if kind_s == "great":
		var great_cnt: int = 0
		for raw_s in s.db.table_view("sects").values():
			if (
				raw_s is Dictionary
				and str((raw_s as Dictionary).get("status", "active")) != "fallen"
				and str((raw_s as Dictionary).get("kind", "")) == "great"
			):
				great_cnt += 1
		if great_cnt >= 9:
			return _err("great_sect_cap_exceeded", "Active Great Sect global cap (9) reached.")

	var raw_align: String = str(params.get("alignment", "trung")).strip_edges().to_lower()
	var align_s: String = raw_align if raw_align != "" else "trung"
	if not (align_s in ["chinh", "trung", "ma"]):
		return _err(
			"invalid_alignment",
			"Sect alignment must be 'chinh', 'trung', or 'ma'.",
			{"alignment": align_s}
		)

	var funding_mode: String = str(params.get("funding_mode", "mint")).strip_edges().to_lower()
	if funding_mode != "mint" and funding_mode != "transfer":
		return _err("invalid_funding_mode", "funding_mode must be 'mint' or 'transfer'.")

	var default_tr: float = _found_sect_default_treasury(s)
	var raw_tr_v: Variant = params.get(
		"treasury", params.get("treasury_lt", params.get("starting_treasury", params.get("amount", default_tr)))
	)
	var tr_chk: Dictionary = _parse_finite_float(raw_tr_v)
	if not bool(tr_chk.ok) or float(tr_chk.value) < 0.0:
		return _err("invalid_amount", "treasury must be a finite non-negative number.")
	var max_s: float = float(_max_stones(s))
	var raw_tr: float = float(tr_chk.value)
	var clamped_tr: float = clampf(raw_tr, 0.0, max_s)
	var warnings: Array = []
	if raw_tr > max_s:
		warnings.append("clamped_to_max_divine_stones")
	if funding_mode == "transfer":
		var f_avail: float = _peek_balance(s, founder_id)
		if clamped_tr > f_avail:
			warnings.append("clamped_to_founder_balance")
			clamped_tr = maxf(0.0, f_avail)

	var lord_id: String = str(params.get("lord_id", "")).strip_edges()
	if lord_id != "":
		var lrec: Dictionary = _peek_pure(s.db, "sects", lord_id)
		if lrec.is_empty() or str(lrec.get("status", "active")) == "fallen":
			return _err("unknown_lord", "Specified suzerain sect '%s' is missing or fallen." % lord_id)

	return {
		"ok": true,
		"op": "found_sect",
		"place_id": place_id,
		"place_name": str(place.get("name", place_id)),
		"founder_id": founder_id,
		"founder_name": str((f_chk.rec as Dictionary).get("name", founder_id)),
		"name": str(params.get("name", "")).strip_edges(),
		"kind": kind_s,
		"alignment": align_s,
		"lord_id": lord_id,
		"funding_mode": funding_mode,
		"treasury": clamped_tr,
		"before": 0,
		"after": 1,
		"delta": 1,
		"warnings": warnings,
		"irreversible": false,
	}


static func _attach_region_to_active_market(s: GameSession, region_id: String, preferred_sect_id: String = "") -> String:
	if s == null or s.db == null or region_id == "" or s.db.count(WorldEconomy.TABLE) <= 0:
		return ""
	var reg: Dictionary = s.db.get_record("regions", region_id)
	if reg.is_empty():
		return ""
	var active_markets: Array = DynamicAgesEngine._active_market_records(s.db)
	if active_markets.is_empty():
		return ""

	var target_mid: String = ""
	if preferred_sect_id != "":
		var pref_mid: String = WorldEconomy.market_id(preferred_sect_id)
		if s.db.has_record(WorldEconomy.TABLE, pref_mid):
			target_mid = pref_mid

	if target_mid == "":
		var existing_mid: String = WorldEconomy.market_of_region(s.db, reg)
		if existing_mid != "" and s.db.has_record(WorldEconomy.TABLE, existing_mid):
			target_mid = existing_mid

	if target_mid == "":
		var r_tile: Array = Array(reg.get("centre_tile", [0, 0]))
		var rx: float = float(r_tile[0]) if r_tile.size() >= 1 else 0.0
		var ry: float = float(r_tile[1]) if r_tile.size() >= 2 else 0.0
		var best_d: float = INF
		for raw_m in active_markets:
			var m: Dictionary = raw_m as Dictionary
			var ht: Array = Array(m.get("hub_tile", [0, 0]))
			var hx: float = float(ht[0]) if ht.size() >= 1 else 0.0
			var hy: float = float(ht[1]) if ht.size() >= 2 else 0.0
			var d2: float = (rx - hx) * (rx - hx) + (ry - hy) * (ry - hy)
			if target_mid == "" or d2 < best_d:
				best_d = d2
				target_mid = str(m.get("id", ""))

	if target_mid == "":
		return ""

	var changed_any: bool = false
	for raw_m2 in active_markets:
		var m2: Dictionary = s.db.get_record(WorldEconomy.TABLE, str((raw_m2 as Dictionary).get("id", "")))
		var m2_id: String = str(m2.get("id", ""))
		var regs_d: Dictionary = m2.get("regions", {}) as Dictionary if m2.get("regions") is Dictionary else {}
		if m2_id == target_mid:
			if not regs_d.has(region_id):
				regs_d[region_id] = {"d": WorldEconomy._hub_distance(reg, m2, null), "p_loc": {}}
				m2["regions"] = regs_d
				s.db.put(WorldEconomy.TABLE, m2)
				changed_any = true
		else:
			if regs_d.has(region_id):
				regs_d.erase(region_id)
				m2["regions"] = regs_d
				s.db.put(WorldEconomy.TABLE, m2)
				changed_any = true

	if changed_any and s.gd != null:
		WorldEconomy._build_links(s.gd, s.db, null)
		WorldEconomy.invalidate_wset(s.db)
	return target_mid


static func _apply_found_sect(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_found_sect(s, params)
	if not bool(pv.ok):
		return pv

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var place_id: String = str(pv.place_id)
	var founder_id: String = str(pv.founder_id)
	var local_rng: RandomNumberGenerator = _make_rng(s, pre_count, "found_sect", "%s:%s" % [place_id, founder_id])
	var wctx: Dictionary = _open_conservation_window(s, false)

	var place: Dictionary = s.db.get_record("places", place_id)
	var reg_id: String = str(place.get("region_id", "")).strip_edges()
	var reg_rec: Dictionary = s.db.peek_record("regions", reg_id) if reg_id != "" else {}

	var kind_s: String = str(pv.kind)
	var lord_id: String = str(pv.lord_id)
	if lord_id == "" and kind_s == "minor" and not reg_rec.is_empty():
		var reg_holder: String = str(reg_rec.get("holder", "")).strip_edges()
		if reg_holder != "":
			var hrec: Dictionary = _peek_pure(s.db, "sects", reg_holder)
			if not hrec.is_empty() and str(hrec.get("status", "active")) != "fallen" and str(hrec.get("kind", "")) == "great":
				lord_id = reg_holder

	var sect_name: String = str(pv.name)
	if sect_name == "":
		var taken := {}
		for raw_ex in s.db.table_view("sects").values():
			if raw_ex is Dictionary:
				taken[str((raw_ex as Dictionary).get("name", ""))] = true
		var names_d: Dictionary = s.gd.file("world_names") if (s.gd != null and s.gd.registry != null and s.gd.registry.has_file("world_names")) else {}
		var first_arr: Array = Array(names_d.get("sect_first", ["Thiên", "Huyền", "Thanh", "Linh"]))
		var suff_arr: Array = Array(names_d.get("sect_suffix", ["Tông", "Môn", "Các", "Phái"]))
		for _attempt in 24:
			sect_name = "%s %s" % [str(RngUtils.pick(local_rng, first_arr)), str(RngUtils.pick(local_rng, suff_arr))]
			if not taken.has(sect_name):
				break
		if sect_name == "" or taken.has(sect_name):
			sect_name = "Tân Tông %d" % (s.db.count("sects") + 1)

	var pol_cfg: Dictionary = s.gd.file("sects_members") if (s.gd != null and s.gd.registry != null and s.gd.registry.has_file("sects_members")) else {}
	var found_levels: Dictionary = Dictionary(pol_cfg.get("found_levels", {"trade": 1, "military": 1, "holdings": 1, "institutions": 1})).duplicate(true)
	var inv := {}
	var spend := {}
	for tr in SectEconomy.TRACKS:
		inv[tr] = SectEconomy.total_cost(s.gd, tr, float(found_levels.get(tr, 0))) if s.gd != null else 0.0
		spend[tr] = 0.0
	var default_dials: Dictionary = Dictionary(pol_cfg.get("default_dials", {"openness": 2, "tax": 2})).duplicate(true)

	var srec := {
		"name": sect_name,
		"key": "god_founded_%d_%d_%d" % [s.year, s.season, pre_count + 1],
		"kind": kind_s,
		"alignment": str(pv.alignment),
		"specialty": "",
		"hq_place_id": place_id,
		"region_id": reg_id,
		"leader_id": founder_id,
		"members": [founder_id],
		"status": "active",
		"state": "active",
		"founded_year": s.year,
		"levels": found_levels,
		"invested": inv,
		"spend": spend,
		"treasury": 0.0,
		"lord_id": lord_id,
		"loyalty": 60.0 if lord_id != "" else 100.0,
		"loyalty_state": "loyal" if lord_id != "" else "independent",
		"attitude": {},
		"grudge": {},
		"relation": {},
		"truce": {},
		"wars": [],
		"dials": default_dials,
		"divine_touched": true,
		"created_by": "god_spawn",
		"cause_ref": intervention_id,
	}
	var sid: String = s.db.add("sects", srec)

	# Move founder out of any previous sect and install as Sect Master (`tong_chu`).
	_sync_person_before_write(s.db, founder_id, false)
	var f_rec: Dictionary = s.db.get_record("people", founder_id)
	var old_sid: String = str(f_rec.get("sect_id", "")).strip_edges()
	if old_sid != "" and old_sid != sid and s.db.has_record("sects", old_sid):
		var old_s: Dictionary = s.db.get_record("sects", old_sid)
		var old_mems: Array = Array(old_s.get("members", [])).duplicate()
		old_mems.erase(founder_id)
		old_s["members"] = old_mems
		s.db.put("sects", old_s)

	var top_rank: String = "tong_chu"
	if s.gd != null:
		var rl_arr: Array = Array(Dictionary(s.gd.world_gen().get("sects", {})).get("rank_ladder", []))
		if not rl_arr.is_empty():
			top_rank = str(rl_arr[-1])
	f_rec["sect_id"] = sid
	f_rec["sect_rank"] = top_rank
	f_rec["location_id"] = place_id
	f_rec["divine_touched"] = true
	f_rec["has_ledger_or_biography_milestone"] = true
	var ag_v: Variant = f_rec.get("agent", null)
	if ag_v is Dictionary and (ag_v as Dictionary).has("travel"):
		var ag_d: Dictionary = (ag_v as Dictionary).duplicate(true)
		ag_d.erase("travel")
		f_rec["agent"] = ag_d
	s.db.put("people", f_rec)
	s.db.mark_hook_dirty(founder_id)
	s.db.mark_s2_dirty(founder_id)

	# Ensure SectMembers standing record exists for founder.
	if s.gd != null:
		var sm := SectMembers.new(s.gd, s.db)
		sm.record(sid, founder_id)

	# Fund starting treasury strictly through MoneyLedger.
	var req_tr: float = float(pv.treasury)
	var funding_mode: String = str(pv.funding_mode)
	var funded_amt: float = 0.0
	if req_tr > 0.0:
		var ledger_v: Variant = wctx.get("ledger", null)
		if ledger_v is MoneyLedger:
			var ldg: MoneyLedger = ledger_v as MoneyLedger
			if funding_mode == "transfer":
				funded_amt = ldg.transfer("npc:" + founder_id, "sect:" + sid, req_tr, "sect_founding")
			else:
				funded_amt = ldg.mint("sect:" + sid, req_tr, "divine")
		else:
			var sm_rec: Dictionary = s.db.get_record("sects", sid)
			if funding_mode == "transfer":
				_sync_person_before_write(s.db, founder_id, false)
				var fm: Dictionary = s.db.get_record("people", founder_id)
				var avail_m: float = maxf(0.0, float(fm.get("linh_thach", 0.0)))
				funded_amt = minf(avail_m, req_tr)
				fm["linh_thach"] = maxf(0.0, avail_m - funded_amt)
				s.db.put("people", fm)
			else:
				funded_amt = req_tr
			sm_rec["treasury"] = float(sm_rec.get("treasury", 0.0)) + funded_amt
			s.db.put("sects", sm_rec)

	# Anchor seat place & ensure regional market attachment / mk_links connectivity.
	place["sect_id"] = sid
	place["holder"] = sid
	s.db.put("places", place)
	var attached_mid: String = _attach_region_to_active_market(s, reg_id, lord_id)
	if s.db.count(WorldEconomy.TABLE) > 0 and s.gd != null:
		WorldEconomy._build_links(s.gd, s.db, null)
		WorldEconomy.invalidate_wset(s.db)
	ProvinceBuildings.invalidate_bills(s.db)

	var f_name: String = str(f_rec.get("name", founder_id))
	var pl_name: String = str(place.get("name", place_id))
	WorldLedgers.record_succession(
		s.db,
		sid,
		{
			"sect_name": sect_name,
			"leader_id": founder_id,
			"leader_name": f_name,
			"start_year": s.year,
			"start_season": s.season,
			"role": "founder",
			"reign_cause_ref": intervention_id,
			"skip_close_prev": true,
		}
	)
	var lord_name: String = str(_peek_pure(s.db, "sects", lord_id).get("name", "")) if lord_id != "" else ""
	var founded_eid: String = s.db.log_event(
		s.year,
		s.season,
		"sect_founded_new",
		"%s khai sơn lập %s tại %s." % [f_name, sect_name, pl_name],
		[founder_id, sid],
		[place_id],
		[sid],
		{
			"newsworthy": true,
			"news": true,
			"divine": true,
			"category": "sects",
			"sect_id": sid,
			"cause_ref": intervention_id,
			"text_key": "history.sect_founded_new",
			"text_params": {
				"founder": f_name,
				"sect": sect_name,
				"place": pl_name,
				"lord": lord_name,
			},
		}
	)

	var win_check: Dictionary = _check_conservation_window(wctx)
	var audit: Dictionary = _commit_audit(
		s,
		"found_sect",
		pre_count,
		[sid, founder_id, place_id],
		[founder_id],
		"history.divine_found_sect",
		{"sect": sect_name, "founder": f_name, "place": pl_name},
		"Thiên đạo giáng chiếu lập %s do %s chấp chưởng tại %s." % [sect_name, f_name, pl_name],
		"",
		sid,
		funded_amt,
		{
			"sect_id": sid,
			"founder_id": founder_id,
			"place_id": place_id,
			"treasury": funded_amt,
			"funding_mode": funding_mode,
			"attached_market_id": attached_mid,
			"founded_event_id": founded_eid,
		},
		[],
		false,
		[place_id]
	)
	return {
		"ok": true,
		"op": "found_sect",
		"sect_id": sid,
		"sect_name": sect_name,
		"founder_id": founder_id,
		"place_id": place_id,
		"lord_id": lord_id,
		"treasury": funded_amt,
		"attached_market_id": attached_mid,
		"conservation": win_check,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 24: shatter_sect (Grand-Sim v2, ADR-0017 Addendum) -----------------------


static func _sect_seat_place_id_pure(db: WorldDB, srec: Dictionary, sid: String) -> String:
	var hq: String = str(srec.get("hq_place_id", "")).strip_edges()
	if hq != "" and db.has_record("places", hq):
		return hq
	for raw_pl in db.table_view("places").values():
		if raw_pl is Dictionary:
			var pl: Dictionary = raw_pl as Dictionary
			if str(pl.get("sect_id", "")).strip_edges() == sid:
				return str(pl.get("id", ""))
	return ""


static func _shatter_anchored_market_pure(db: WorldDB, sid: String, hq_id: String, active_markets: Array) -> Dictionary:
	for m_v in active_markets:
		var m: Dictionary = m_v as Dictionary
		var msid: String = str(m.get("sect_id", "")).strip_edges()
		if (
			(sid != "" and msid == sid)
			or (hq_id != "" and (str(m.get("hub_place_id", "")) == hq_id or str(m.get("primary_market_place_id", "")) == hq_id))
		):
			return m
	return {}


static func _preview_shatter_sect(s: GameSession, params: Dictionary) -> Dictionary:
	var sid: String = str(params.get("sect_id", params.get("target_id", ""))).strip_edges()
	if sid == "":
		return _err("missing_sect_id", "Missing target sect_id.")
	var srec: Dictionary = _peek_pure(s.db, "sects", sid)
	if srec.is_empty():
		return _err("unknown_sect", "Unknown sect '%s'." % sid, {"sect_id": sid})
	if str(srec.get("status", "active")) == "fallen":
		return _err("sect_fallen", "Sect '%s' has already fallen." % sid, {"sect_id": sid})

	var conqueror_id: String = str(params.get("conqueror_id", params.get("conqueror_sect_id", ""))).strip_edges()
	if conqueror_id != "":
		if conqueror_id == sid:
			return _err("invalid_conqueror", "Conqueror sect must differ from target sect.")
		var crec: Dictionary = _peek_pure(s.db, "sects", conqueror_id)
		if crec.is_empty() or str(crec.get("status", "active")) == "fallen":
			return _err("invalid_conqueror", "Conqueror sect '%s' is missing or fallen." % conqueror_id)

	var hq_id: String = _sect_seat_place_id_pure(s.db, srec, sid)
	var active_markets: Array = DynamicAgesEngine._active_market_records(s.db)
	var anchored_m: Dictionary = _shatter_anchored_market_pure(s.db, sid, hq_id, active_markets)
	var detaches_market: bool = not anchored_m.is_empty()
	if detaches_market and active_markets.size() <= 1:
		return _err(
			"last_active_market",
			"Cannot shatter '%s': it owns the continent's last active market." % str(srec.get("name", sid)),
			{
				"sect_id": sid,
				"active_markets": active_markets.size(),
				"market_id": str(anchored_m.get("id", "")),
			}
		)

	var warnings: Array = ["irreversible_sect_shatter", "creates_permanent_ruin"]
	if detaches_market:
		warnings.append("detaches_regional_market")
	return {
		"ok": true,
		"op": "shatter_sect",
		"sect_id": sid,
		"sect_name": str(srec.get("name", sid)),
		"hq_place_id": hq_id,
		"conqueror_id": conqueror_id,
		"detaches_market": detaches_market,
		"active_markets_before": active_markets.size(),
		"active_markets_after": active_markets.size() - (1 if detaches_market else 0),
		"treasury": float(srec.get("treasury", 0.0)),
		"before": "active",
		"after": "fallen",
		"delta": -1,
		"warnings": warnings,
		"irreversible": true,
	}


static func _close_wars_for_shattered_sect(s: GameSession, sid: String, intervention_id: String) -> void:
	var w_rec: Dictionary = s.db.get_record("world", SectPolitics.WARS)
	var kept_wars: Array = []
	var closed_war_ids: Array[String] = []
	var opp_sids: Array[String] = []
	if not w_rec.is_empty():
		for raw_w in Array(w_rec.get("wars", [])):
			if not (raw_w is Dictionary):
				continue
			var wd: Dictionary = raw_w as Dictionary
			var wa: String = str(wd.get("a", ""))
			var wdef: String = str(wd.get("d", ""))
			if wa == sid or wdef == sid:
				var wid: String = str(wd.get("id", ""))
				if wid != "":
					closed_war_ids.append(wid)
				var opp: String = wdef if wa == sid else wa
				if opp != "" and not opp_sids.has(opp):
					opp_sids.append(opp)
			else:
				kept_wars.append(wd)
		w_rec["wars"] = kept_wars
		s.db.put("world", w_rec)

	for wid in closed_war_ids:
		WorldLedgers.record_war(
			s.db,
			{
				"war_id": wid,
				"end_year": s.year,
				"end_season": s.season,
				"outcome": "sect_shattered",
				"cause_ref": intervention_id,
			}
		)

	for raw_os in s.db.table_view("sects").keys():
		var osid: String = str(raw_os)
		if osid == sid:
			continue
		var os_peek: Dictionary = _peek_pure(s.db, "sects", osid)
		var owars: Array = Array(os_peek.get("wars", []))
		var orel: Dictionary = os_peek.get("relation", {}) as Dictionary if os_peek.get("relation") is Dictionary else {}
		if owars.has(sid) or str(orel.get(sid, "")) == "war" or opp_sids.has(osid):
			var os_rec: Dictionary = s.db.get_record("sects", osid)
			var nw: Array = Array(os_rec.get("wars", [])).duplicate()
			nw.erase(sid)
			os_rec["wars"] = nw
			if os_rec.get("relation") is Dictionary:
				var rel_d: Dictionary = (os_rec["relation"] as Dictionary).duplicate()
				if str(rel_d.get(sid, "")) == "war":
					rel_d[sid] = "peace"
				os_rec["relation"] = rel_d
			s.db.put("sects", os_rec)


static func _sect_lord_chain_contains_pure(db: WorldDB, start_sid: String, needle_sid: String) -> bool:
	if db == null or start_sid == "" or needle_sid == "":
		return false
	var cur: String = start_sid.strip_edges()
	var visited: Dictionary = {}
	var hops: int = 0
	while cur != "" and hops < 64 and not visited.has(cur):
		if cur == needle_sid:
			return true
		visited[cur] = true
		var crec: Dictionary = _peek_pure(db, "sects", cur)
		if crec.is_empty():
			break
		cur = str(crec.get("lord_id", "")).strip_edges()
		hops += 1
	return false


static func _apply_shatter_sect(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_shatter_sect(s, params)
	if not bool(pv.ok):
		return pv

	var sid: String = str(pv.sect_id)
	var hq_id: String = str(pv.hq_place_id)
	var conqueror_id: String = str(pv.conqueror_id)
	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var wctx: Dictionary = _open_conservation_window(s, false)
	var ledger: MoneyLedger = wctx.get("ledger", null) as MoneyLedger if wctx.get("ledger") is MoneyLedger else null

	# 1. Determine surviving destination sect for migrated regions/vassals.
	var active_markets_pre: Array = DynamicAgesEngine._active_market_records(s.db)
	var anchored_m: Dictionary = _shatter_anchored_market_pure(s.db, sid, hq_id, active_markets_pre)
	var exclude_sid: String = str(anchored_m.get("sect_id", sid))
	if exclude_sid == "":
		exclude_sid = sid
	var dest_sid: String = conqueror_id
	if dest_sid == "":
		dest_sid = DynamicAgesEngine._nearest_active_market_sect(s.db, hq_id, exclude_sid, active_markets_pre)
	if dest_sid == "":
		var border_map: Dictionary = DynamicAgesEngine._bordering_great_sects(s.db, sid, s.gd)
		var bkeys: Array = border_map.keys()
		bkeys.sort()
		for bk in bkeys:
			var bsid: String = str(bk)
			if bsid != "" and bsid != sid:
				dest_sid = bsid
				break

	# 2. Delegate escrow settlement, 50/50 sect: sweep, detached pool:/stash: sweep,
	#    market detachment, and permanent Ruin stamping to DynamicAgesEngine.form_ruin()
	#    BEFORE mutating war state so any rejection leaves ZERO mutated wars!
	var ruin_res: Dictionary = {}
	var ruin_handled: bool = false
	if hq_id != "" and s.db.has_record("places", hq_id):
		ruin_res = DynamicAgesEngine.form_ruin(
			s.db,
			hq_id,
			"god_shatter",
			s.year,
			ledger,
			{
				"source_sect_id": sid,
				"conqueror_id": conqueror_id,
				"season": s.season,
				"gd": s.gd,
				"player": s.player,
			}
		)
		if bool(ruin_res.get("rejected", false)) or not bool(ruin_res.get("ok", false)):
			return _err(
				str(ruin_res.get("reason", "shatter_rejected")),
				"Cannot shatter sect '%s'." % sid,
				ruin_res
			)
		ruin_handled = true
		var hq_rec: Dictionary = s.db.get_record("places", hq_id)
		if str(hq_rec.get("sect_id", "")) == sid:
			hq_rec["sect_id"] = ""
			s.db.put("places", hq_rec)
	else:
		# Fallback when minimal fixture sect has no valid hq_place_id.
		DynamicAgesEngine._cancel_sect_and_place_auctions(s.db, sid, "", s.player)
		if ledger != null:
			var bal_fb: float = maxf(0.0, ledger.balance("sect:" + sid))
			if bal_fb > 0.0:
				var dst_acct: String = ("sect:" + dest_sid) if dest_sid != "" else ""
				if dst_acct != "":
					ledger.transfer("sect:" + sid, dst_acct, bal_fb, "sect_shatter")
				else:
					ledger.burn("sect:" + sid, bal_fb, "sect_shatter")

	# 3. Close active wars referencing this sect (strictly after form_ruin succeeded).
	_close_wars_for_shattered_sect(s, sid, intervention_id)

	# 4. Migrate controlled regions, residual places, and vassal sects cleanly.
	var migrated_regions: Array[String] = []
	var reg_ids: Array = s.db.table_view("regions").keys()
	reg_ids.sort()
	for raw_rid in reg_ids:
		var rid: String = str(raw_rid)
		var rpeek: Dictionary = _peek_pure(s.db, "regions", rid)
		if str(rpeek.get("holder", "")) != sid:
			continue
		if dest_sid != "":
			MapChange.transfer(s.db, rid, dest_sid, s.year, s.season, MapChange.CAUSE_GOD_SHATTER, s.gd)
			migrated_regions.append(rid)
		else:
			var rrec: Dictionary = s.db.get_record("regions", rid)
			rrec["holder"] = ""
			s.db.put("regions", rrec)

	var pl_ids: Array = s.db.table_view("places").keys()
	pl_ids.sort()
	for raw_plid in pl_ids:
		var plid: String = str(raw_plid)
		var pl_peek: Dictionary = _peek_pure(s.db, "places", plid)
		if str(pl_peek.get("holder", "")) == sid or str(pl_peek.get("territory", "")) == sid or str(pl_peek.get("sect_id", "")) == sid:
			if plid != hq_id and dest_sid != "" and str(pl_peek.get("holder", "")) == sid:
				MapChange.transfer(s.db, plid, dest_sid, s.year, s.season, MapChange.CAUSE_GOD_SHATTER, s.gd)
			var pl_rec: Dictionary = s.db.get_record("places", plid)
			if str(pl_rec.get("sect_id", "")) == sid:
				pl_rec["sect_id"] = ""
			if str(pl_rec.get("holder", "")) == sid:
				pl_rec["holder"] = dest_sid
			if str(pl_rec.get("territory", "")) == sid:
				pl_rec["territory"] = dest_sid
			s.db.put("places", pl_rec)

	# Re-attach migrated regions to surviving active markets & rebuild mk_links cleanly.
	if s.db.count(WorldEconomy.TABLE) > 0:
		for m_rid in migrated_regions:
			_attach_region_to_active_market(s, m_rid, dest_sid)
		if s.gd != null:
			WorldEconomy._build_links(s.gd, s.db, null)
		WorldEconomy.invalidate_wset(s.db)

	var all_sect_ids: Array = s.db.table_view("sects").keys()
	all_sect_ids.sort()
	for raw_vsid in all_sect_ids:
		var vsid: String = str(raw_vsid)
		if vsid == sid:
			continue
		var vpeek: Dictionary = _peek_pure(s.db, "sects", vsid)
		if str(vpeek.get("lord_id", "")) == sid and str(vpeek.get("status", "active")) != "fallen":
			var vrec: Dictionary = s.db.get_record("sects", vsid)
			var creates_cycle: bool = (
				dest_sid == ""
				or vsid == dest_sid
				or _sect_lord_chain_contains_pure(s.db, dest_sid, vsid)
			)
			if creates_cycle:
				vrec["lord_id"] = ""
				vrec["loyalty_state"] = "independent"
			else:
				vrec["lord_id"] = dest_sid
			s.db.put("sects", vrec)

	# 5. Disperse surviving members cleanly (mandatory sync_purse before put!).
	var srec: Dictionary = s.db.get_record("sects", sid)
	var prev_leader_id: String = str(srec.get("leader_id", "")).strip_edges()
	var sname: String = str(srec.get("name", sid))
	var member_set: Dictionary = {}
	for raw_mp in Array(srec.get("members", [])):
		var mpid: String = str(raw_mp).strip_edges()
		if mpid != "":
			member_set[mpid] = true
	for raw_pid in s.db.table_view("people").keys():
		var p_peek: Dictionary = _peek_pure(s.db, "people", str(raw_pid))
		if str(p_peek.get("sect_id", "")) == sid:
			member_set[str(raw_pid)] = true

	var member_ids: Array = member_set.keys()
	member_ids.sort()
	var bumped_rev: bool = false
	var dispersed_count: int = 0
	for raw_mpid in member_ids:
		var mpid: String = str(raw_mpid)
		if not s.db.has_record("people", mpid):
			continue
		if _is_embodied_player(s, mpid):
			s.player.former_sect_id = sid
			s.player.sect_id = ""
			s.player.sect_rank = ""
			s.sync_player(true)
			bumped_rev = true
			dispersed_count += 1
		else:
			_sync_person_before_write(s.db, mpid, false)
			var prec: Dictionary = s.db.get_record("people", mpid)
			if str(prec.get("sect_id", "")) == sid:
				prec["former_sect_id"] = sid
				prec["sect_id"] = ""
				prec["sect_rank"] = ""
				s.db.put("people", prec)
				s.db.mark_hook_dirty(mpid)
				s.db.mark_s2_dirty(mpid)
				dispersed_count += 1

	# 6. Mark sect fallen & close dynasty leadership reign.
	srec["status"] = "fallen"
	srec["state"] = "fallen"
	srec["fell_year"] = s.year
	srec["fell_season"] = s.season
	srec["fell_abs_season"] = s.season_index()
	srec["conquered_by"] = conqueror_id
	srec["leader_id"] = ""
	srec["members"] = []
	srec["wars"] = []
	srec["divine_touched"] = true
	srec["cause_ref"] = intervention_id
	s.db.put("sects", srec)
	ProvinceBuildings.invalidate_bills(s.db)

	var ripple_eids: Array = []
	if ruin_handled:
		var r_eid: String = str(ruin_res.get("event_id", ""))
		if r_eid != "":
			ripple_eids.append(r_eid)
		var gp_eid: String = str(ruin_res.get("gp_event_id", ""))
		if gp_eid != "":
			ripple_eids.append(gp_eid)
	var succ_eid: String = SectPolitics.record_sect_succession_change(
		s.db, sid, prev_leader_id, "", "sect_dissolution", s.year, s.season, true, intervention_id
	)
	if succ_eid != "":
		ripple_eids.append(succ_eid)
	var fallen_eid: String = s.db.log_event(
		s.year,
		s.season,
		"sect_fallen",
		"%s bị thiên đạo phá diệt." % sname,
		[sid] + ([conqueror_id] if conqueror_id != "" else []),
		[hq_id] if hq_id != "" else [],
		[sid],
		{
			"newsworthy": true,
			"news": true,
			"divine": true,
			"category": "sects",
			"sect_id": sid,
			"cause_ref": intervention_id,
			"text_key": "history.sect_fallen",
			"text_params": {"s1": sname},
		}
	)
	if fallen_eid != "":
		ripple_eids.append(fallen_eid)
	_stamp_events_cause_ref(s.db, ripple_eids, intervention_id)

	var win_check: Dictionary = _check_conservation_window(wctx)
	var touched_ppl: Array = [prev_leader_id] if prev_leader_id != "" else []
	var audit: Dictionary = _commit_audit(
		s,
		"shatter_sect",
		pre_count,
		[sid] + ([hq_id] if hq_id != "" else []),
		touched_ppl,
		"history.divine_shatter_sect",
		{"sect": sname},
		"Thiên đạo giáng kiếp phá diệt %s." % sname,
		"active",
		"fallen",
		str(Dictionary(ruin_res.get("ruin", {})).get("id", sid)),
		{
			"sect_id": sid,
			"place_id": hq_id,
			"conqueror_id": conqueror_id,
			"dest_sect_id": dest_sid,
			"ruin_id": str(Dictionary(ruin_res.get("ruin", {})).get("id", "")),
			"market_detached": bool(ruin_res.get("market_detached", false)),
			"dispersed_members": dispersed_count,
		},
		[],
		bumped_rev,
		[hq_id] if hq_id != "" else []
	)
	return {
		"ok": true,
		"op": "shatter_sect",
		"sect_id": sid,
		"sect_name": sname,
		"hq_place_id": hq_id,
		"dest_sect_id": dest_sid,
		"ruin": ruin_res.get("ruin", {}),
		"market_detached": bool(ruin_res.get("market_detached", false)),
		"dispersed_members": dispersed_count,
		"migrated_regions": migrated_regions,
		"conservation": win_check,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Op 25: bless_bloodline (Grand-Sim v2, ADR-0017 Addendum) --------------------


static func _preview_bless_bloodline(s: GameSession, params: Dictionary) -> Dictionary:
	var lin_id: String = str(params.get("lineage_id", "")).strip_edges()
	var target_id: String = str(params.get("target_id", params.get("person_id", params.get("founder_id", "")))).strip_edges()
	var kind_s: String = str(params.get("kind", DaoLineages.KIND_BLOOD)).strip_edges().to_lower()
	if kind_s != DaoLineages.KIND_BLOOD and kind_s != DaoLineages.KIND_SU_MON:
		return _err("invalid_lineage_kind", "Lineage kind must be 'blood' or 'su_mon'.")

	var default_rb: float = _bloodline_default_renown_bonus(s)
	var rb_chk: Dictionary = _parse_finite_float(params.get("renown_bonus", default_rb))
	if not bool(rb_chk.ok) or float(rb_chk.value) < 0.0:
		return _err("invalid_renown_bonus", "renown_bonus must be a finite non-negative number.")
	var renown_bonus: float = clampf(float(rb_chk.value), 0.0, 250.0)

	var w_led: Dictionary = _peek_pure(s.db, "world", WorldLedgers.WORLD_ID)
	var lineages: Dictionary = w_led.get("dao_lineages", {}) as Dictionary if w_led.get("dao_lineages") is Dictionary else {}
	var existing: Dictionary = {}
	var creating_new: bool = false

	if lin_id != "":
		if not lineages.has(lin_id) or not (lineages[lin_id] is Dictionary):
			return _err("unknown_lineage", "Unknown Dao lineage '%s'." % lin_id, {"lineage_id": lin_id})
		existing = lineages[lin_id] as Dictionary
		kind_s = str(existing.get("kind", kind_s))
	else:
		var p_chk: Dictionary = _validate_living_person_pure(s, target_id)
		if not bool(p_chk.ok):
			return p_chk
		target_id = str(p_chk.id)
		var prec: Dictionary = p_chk.rec as Dictionary
		var field_k: String = "dao_lineage_id" if kind_s == DaoLineages.KIND_BLOOD else "su_mon_lineage_id"
		var bound_lid: String = str(prec.get(field_k, "")).strip_edges()
		if bound_lid != "" and lineages.has(bound_lid) and lineages[bound_lid] is Dictionary:
			lin_id = bound_lid
			existing = lineages[bound_lid] as Dictionary
		else:
			var guess_lid: String = "lin_%s_%s" % [kind_s, target_id]
			if lineages.has(guess_lid) and lineages[guess_lid] is Dictionary:
				lin_id = guess_lid
				existing = lineages[guess_lid] as Dictionary
			else:
				creating_new = true
				var cap_l: int = preload("res://src/gameplay/session/god_mode_lineage_cap.gd").configured_cap(s)
				if lineages.size() >= cap_l and preload("res://src/gameplay/session/god_mode_lineage_cap.gd").pick_evictable_id(s.db, lineages) == "":
					return _err("dao_lineage_cap_exceeded", "Maximum Dao lineages reached (%d/%d)." % [lineages.size(), cap_l], {"current_count": lineages.size(), "max_lineages": cap_l})

	var cult_cap: float = _bloodline_cult_cap(s)
	var bt_cap: float = _bloodline_bt_cap(s)
	var prev_blessed: bool = bool(existing.get("blessed", false)) if not creating_new else false
	var prev_pts: float = (
		float(existing.get("renown_points", DaoLineages.TIER_THRESHOLDS[clampi(int(existing.get("renown", 0)), 0, 3)]))
		if not creating_new
		else 0.0
	)
	var next_pts: float = (maxf(15.0, renown_bonus) if creating_new else (prev_pts + renown_bonus))
	var next_tier: int = DaoLineages.renown_tier_for_points(next_pts)
	var next_b: Dictionary = DaoLineages.bonuses_for_tier(next_tier, true)
	var next_cult: float = minf(float(next_b["cult_bonus"]), cult_cap)
	var next_bt: float = minf(float(next_b["bt_bonus"]), bt_cap)
	var prev_cult: float = float(existing.get("cult_bonus", 0.0)) if not creating_new else 0.0
	var prev_bt: float = float(existing.get("bt_bonus", 0.0)) if not creating_new else 0.0
	var noop_v: bool = (
		not creating_new
		and prev_blessed
		and is_zero_approx(renown_bonus)
		and is_equal_approx(prev_cult, next_cult)
		and is_equal_approx(prev_bt, next_bt)
	)
	return {
		"ok": true,
		"op": "bless_bloodline",
		"lineage_id": lin_id,
		"target_id": target_id if target_id != "" else str(existing.get("founder_id", "")),
		"kind": kind_s,
		"creating_new": creating_new,
		"renown_bonus": renown_bonus,
		"before": {"blessed": prev_blessed, "cult_bonus": prev_cult, "bt_bonus": prev_bt, "renown_points": prev_pts},
		"after": {"blessed": true, "cult_bonus": next_cult, "bt_bonus": next_bt, "renown_points": next_pts, "renown": next_tier},
		"delta": 0 if noop_v else 1,
		"noop": noop_v,
		"warnings": [],
		"irreversible": false,
	}


static func _apply_bless_bloodline(s: GameSession, params: Dictionary) -> Dictionary:
	var pv: Dictionary = _preview_bless_bloodline(s, params)
	if not bool(pv.ok):
		return pv
	if bool(pv.get("noop", false)):
		return _noop("bless_bloodline", pv.before, pv.after, {"lineage_id": str(pv.lineage_id)})

	var pre_count: int = _pre_intervention_count(s.db)
	var intervention_id: String = _next_intervention_id(s, pre_count)
	var wctx: Dictionary = _open_conservation_window(s, false)
	var lin_id: String = str(pv.lineage_id)
	var target_id: String = str(pv.target_id)
	var kind_s: String = str(pv.kind)
	var renown_bonus: float = float(pv.renown_bonus)
	var created_new: bool = bool(pv.creating_new)

	if created_new:
		var _lc := preload("res://src/gameplay/session/god_mode_lineage_cap.gd")
		_lc.evict_to_fit(s.db, _lc.configured_cap(s))
		var custom_lname: String = str(params.get("lineage_name", params.get("name", ""))).strip_edges()
		var reg_res: Dictionary = DaoLineages.register_lineage(
			s.db,
			target_id,
			kind_s,
			custom_lname,
			s.year,
			"",
			maxf(15.0, renown_bonus),
			true,
			s.season
		)
		if reg_res.is_empty():
			return _err("dao_lineage_create_failed", "Failed to register Dao lineage for target.")
		lin_id = str(reg_res.get("id", ""))
	elif renown_bonus > 0.0:
		DaoLineages.add_renown(s.db, lin_id, renown_bonus)

	DaoLineages.set_blessed(s.db, lin_id, true)

	# Strictly enforce hard caps + divine metadata + S2 dirty marking on all holders.
	var cult_cap: float = _bloodline_cult_cap(s)
	var bt_cap: float = _bloodline_bt_cap(s)
	var led_rec: Dictionary = WorldLedgers.ensure(s.db)
	var lins: Dictionary = led_rec["dao_lineages"] as Dictionary
	var lin_entry: Dictionary = lins.get(lin_id, {}) as Dictionary
	if lin_entry.is_empty():
		return _err("unknown_lineage", "Lineage '%s' missing after bless." % lin_id)
	lin_entry["blessed"] = true
	lin_entry["cult_bonus"] = clampf(float(lin_entry.get("cult_bonus", 0.0)), 0.0, cult_cap)
	lin_entry["bt_bonus"] = clampf(float(lin_entry.get("bt_bonus", 0.0)), 0.0, bt_cap)
	lin_entry["divine_touched"] = true
	lin_entry["cause_ref"] = intervention_id
	lins[lin_id] = lin_entry
	led_rec["dao_lineages"] = lins
	s.db.put("world", led_rec)

	DaoLineages._mark_all_lineage_holders_s2_dirty(s.db, lin_id, Array(lin_entry.get("member_ids", [])))

	var win_check: Dictionary = _check_conservation_window(wctx)
	var lname: String = str(lin_entry.get("name", lin_id))
	var founder_id: String = str(lin_entry.get("founder_id", target_id))
	var touched_ppl: Array = [founder_id] if founder_id != "" else []
	if target_id != "" and not touched_ppl.has(target_id):
		touched_ppl.append(target_id)
	var audit: Dictionary = _commit_audit(
		s,
		"bless_bloodline",
		pre_count,
		[lin_id] + touched_ppl,
		touched_ppl,
		"history.divine_bless_bloodline",
		{"lineage": lname, "name": lname},
		"Thiên đạo gia trì huyết mạch %s." % lname,
		pv.before,
		{
			"blessed": true,
			"cult_bonus": float(lin_entry["cult_bonus"]),
			"bt_bonus": float(lin_entry["bt_bonus"]),
			"renown": int(lin_entry.get("renown", 0)),
			"renown_points": float(lin_entry.get("renown_points", 0.0)),
		},
		lin_id,
		{
			"lineage_id": lin_id,
			"lineage_name": lname,
			"kind": kind_s,
			"cult_bonus": float(lin_entry["cult_bonus"]),
			"bt_bonus": float(lin_entry["bt_bonus"]),
			"created_new": created_new,
		},
		[],
		false
	)
	return {
		"ok": true,
		"op": "bless_bloodline",
		"lineage_id": lin_id,
		"lineage": lin_entry.duplicate(true),
		"created_new": created_new,
		"cult_bonus": float(lin_entry["cult_bonus"]),
		"bt_bonus": float(lin_entry["bt_bonus"]),
		"conservation": win_check,
		"intervention_id": audit.intervention_id,
		"event_id": audit.event_id,
		"events": audit.events,
	}


# --- Curated Story Seeds (10 Presets: 5 Classic + 5 Grand-Sim v2) ----------------


## Returns all curated Story Seed definitions from `observer_mode.json` (10 seeds).
static func story_seed_catalog(s: GameSession) -> Array:
	var cfg: Dictionary = _obs_cfg(s)
	var raw_v: Variant = cfg.get("story_seeds", null)
	var out: Array = []
	if raw_v is Array:
		for item in raw_v as Array:
			if item is Dictionary:
				out.append((item as Dictionary).duplicate(true))
	return out


static func _story_seed_def_pure(s: GameSession, seed_id: String) -> Dictionary:
	var clean: String = seed_id.strip_edges().to_lower()
	for raw_sd in story_seed_catalog(s):
		if raw_sd is Dictionary and str((raw_sd as Dictionary).get("id", "")).strip_edges().to_lower() == clean:
			return (raw_sd as Dictionary).duplicate(true)
	return {}


static func _pick_hegemon_and_rivals_pure(s: GameSession, require_shatterable: bool = false) -> Dictionary:
	var active_markets: Array = DynamicAgesEngine._active_market_records(s.db)
	var ranked_ids: Array[String] = []
	var w_led: Dictionary = _peek_pure(s.db, "world", WorldLedgers.WORLD_ID)
	var gp_v: Variant = w_led.get("great_powers", null)
	if gp_v is Dictionary:
		var gp: Dictionary = gp_v as Dictionary
		var heg_id: String = str(gp.get("hegemon_id", "")).strip_edges()
		if heg_id != "":
			var hrec: Dictionary = _peek_pure(s.db, "sects", heg_id)
			if not hrec.is_empty() and str(hrec.get("status", "active")) != "fallen":
				ranked_ids.append(heg_id)
		for raw_r in Array(gp.get("ranked", [])):
			if raw_r is Dictionary:
				var rsid: String = str((raw_r as Dictionary).get("sect_id", "")).strip_edges()
				if rsid != "" and not ranked_ids.has(rsid):
					var rr: Dictionary = _peek_pure(s.db, "sects", rsid)
					if not rr.is_empty() and str(rr.get("status", "active")) != "fallen":
						ranked_ids.append(rsid)

	var all_active: Array[Dictionary] = []
	for raw_s in s.db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var sr: Dictionary = raw_s as Dictionary
		var sid: String = str(sr.get("id", "")).strip_edges()
		if sid == "" or str(sr.get("status", "active")) == "fallen":
			continue
		var score: float = (
			(10000.0 if str(sr.get("kind", "")) == "great" else 0.0)
			+ float(Array(sr.get("members", [])).size()) * 10.0
			+ float(sr.get("treasury", 0.0)) * 0.001
		)
		all_active.append({"id": sid, "score": score, "kind": str(sr.get("kind", ""))})
	all_active.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["score"])
		var sb: float = float(b["score"])
		if not is_equal_approx(sa, sb):
			return sa > sb
		return str(a["id"]) < str(b["id"])
	)
	for entry in all_active:
		var esid: String = str(entry["id"])
		if not ranked_ids.has(esid):
			ranked_ids.append(esid)

	var hegemon_id: String = ""
	for cand in ranked_ids:
		if require_shatterable:
			var crec: Dictionary = _peek_pure(s.db, "sects", cand)
			var hq_c: String = _sect_seat_place_id_pure(s.db, crec, cand)
			var anch: Dictionary = _shatter_anchored_market_pure(s.db, cand, hq_c, active_markets)
			if not anch.is_empty() and active_markets.size() <= 1:
				continue
		hegemon_id = cand
		break

	var rivals: Array[String] = []
	for cand2 in ranked_ids:
		if cand2 != hegemon_id:
			rivals.append(cand2)
	var heg_seat: String = ""
	if hegemon_id != "":
		heg_seat = _sect_seat_place_id_pure(s.db, _peek_pure(s.db, "sects", hegemon_id), hegemon_id)
	return {
		"hegemon_sect": hegemon_id,
		"hegemon_seat_place": heg_seat,
		"coalition_sect_a": rivals[0] if rivals.size() >= 1 else "",
		"coalition_sect_b": rivals[1] if rivals.size() >= 2 else "",
		"coalition_sect_c": rivals[2] if rivals.size() >= 3 else "",
	}


static func _pick_unclaimed_npcs_pure(s: GameSession, max_n: int = 4) -> Array[String]:
	var claimed: Dictionary = {}
	var arcs_rec: Dictionary = _peek_pure(s.db, "world", "w_npc_arcs")
	if arcs_rec.get("actor_claims") is Dictionary:
		claimed = arcs_rec["actor_claims"] as Dictionary
	var cands: Array = picker_candidates(s, "npc", "", 200)
	var out: Array[String] = []
	for raw_c in cands:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		if bool(cd.get("is_player", false)):
			continue
		var pid: String = str(cd.get("id", "")).strip_edges()
		if pid == "" or claimed.has(pid):
			continue
		out.append(pid)
		if out.size() >= max_n:
			break
	if out.size() < max_n:
		for raw_c2 in cands:
			if not (raw_c2 is Dictionary):
				continue
			var cd2: Dictionary = raw_c2 as Dictionary
			if bool(cd2.get("is_player", false)):
				continue
			var pid2: String = str(cd2.get("id", "")).strip_edges()
			if pid2 != "" and not out.has(pid2):
				out.append(pid2)
				if out.size() >= max_n:
					break
	return out


static func _pick_seed_places_pure(s: GameSession) -> Dictionary:
	var frontier_place: String = ""
	var contested_place: String = ""
	var primary_place: String = ""
	var primary_region: String = ""
	var secondary_region: String = ""
	var pl_ids: Array = s.db.table_view("places").keys()
	pl_ids.sort()
	for raw_pid in pl_ids:
		var plid: String = str(raw_pid)
		var pl: Dictionary = _peek_pure(s.db, "places", plid)
		var ptype: String = str(pl.get("type", "")).strip_edges().to_lower()
		if ptype == "sea" or bool(pl.get("impassable", false)):
			continue
		var rid: String = str(pl.get("region_id", "")).strip_edges()
		if primary_place == "":
			primary_place = plid
			primary_region = rid
		elif secondary_region == "" and rid != "" and rid != primary_region:
			secondary_region = rid
		var is_ruined: bool = str(pl.get("status", "")).strip_edges().to_lower() == "ruined"
		var has_sect: bool = _place_has_active_sect_pure(s.db, plid) != ""
		if frontier_place == "" and not is_ruined and not has_sect and not bool(pl.get("market", false)):
			frontier_place = plid
		if contested_place == "" and not is_ruined and not has_sect:
			contested_place = plid
	if frontier_place == "":
		frontier_place = contested_place if contested_place != "" else primary_place
	if contested_place == "":
		contested_place = primary_place
	if secondary_region == "":
		secondary_region = primary_region
	return {
		"primary_place": primary_place,
		"frontier_place": frontier_place,
		"contested_place": contested_place,
		"primary_place_region": primary_region,
		"secondary_place_region": secondary_region,
	}


static func _pick_auto_tier_technique_pure(s: GameSession, target_realm: int) -> String:
	if s == null or s.gd == null:
		return ""
	var cfg: Dictionary = s.gd.cong_phap_file()
	if cfg.is_empty():
		return ""
	var want_tier: int = clampi(target_realm, 0, 3)
	var fallback_id: String = ""
	var best_diff: int = 999
	for raw_cp in Array(cfg.get("templates", [])):
		if not (raw_cp is Dictionary):
			continue
		var cpd: Dictionary = raw_cp as Dictionary
		var tid_c: String = str(cpd.get("id", "")).strip_edges()
		if tid_c == "":
			continue
		var t_tier: int = int(cpd.get("tier", -1))
		if t_tier == want_tier:
			return tid_c
		var diff: int = absi(t_tier - want_tier)
		if fallback_id == "" or diff < best_diff:
			fallback_id = tid_c
			best_diff = diff
	return fallback_id


static func _pick_seed_underdog_npc_pure(s: GameSession, max_r: int) -> String:
	var cands: Array = picker_candidates(s, "npc", "", 200)
	var best_id: String = ""
	var best_r: int = 999
	var best_st: int = 999
	for raw_c in cands:
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		if bool(cd.get("is_player", false)):
			continue
		var pid: String = str(cd.get("id", "")).strip_edges()
		if pid == "":
			continue
		var rv: int = int(cd.get("realm_index", 0))
		if rv >= max_r:
			continue
		var stv: int = int(cd.get("stage", 0))
		if best_id == "" or rv < best_r or (rv == best_r and stv < best_st):
			best_id = pid
			best_r = rv
			best_st = stv
	return best_id


static func _pick_seed_tribulation_npc_pure(s: GameSession) -> String:
	var cands: Array = picker_candidates(s, "npc", "", 120)
	var checked: int = 0
	for raw_c in cands:
		if checked >= 64:
			break
		if not (raw_c is Dictionary):
			continue
		var cd: Dictionary = raw_c as Dictionary
		if bool(cd.get("is_player", false)):
			continue
		var pid: String = str(cd.get("id", "")).strip_edges()
		if pid == "":
			continue
		checked += 1
		var pv: Dictionary = _preview_trigger_tribulation(s, {"target_id": pid})
		if bool(pv.get("ok", false)):
			return pid
	return ""


static func _pick_seed_arc_npcs_pure(
	s: GameSession, family_id: String, place_id: String, need_two: bool
) -> Array[String]:
	var pool: Array[String] = _pick_unclaimed_npcs_pure(s, 20)
	if pool.is_empty():
		return []
	if not need_two:
		for cand_a in pool:
			var pv_a: Dictionary = _preview_trigger_arc(
				s, {"family": family_id, "target_id": cand_a, "place_id": place_id}
			)
			if bool(pv_a.get("ok", false)):
				return [cand_a]
		return [pool[0]]
	var lim: int = mini(pool.size(), 12)
	for i in lim:
		for j in range(i + 1, lim):
			var pv_pair: Dictionary = _preview_trigger_arc(
				s,
				{
					"family": family_id,
					"target_id": pool[i],
					"secondary_id": pool[j],
					"place_id": place_id,
				}
			)
			if bool(pv_pair.get("ok", false)):
				return [pool[i], pool[j]]
	return [pool[0], pool[1]] if pool.size() >= 2 else [pool[0]]


static func _preflight_found_sect_for_created_npc_pure(s: GameSession, params: Dictionary) -> Dictionary:
	var place_chk: Dictionary = _validate_passable_place_pure(
		s, str(params.get("place_id", "")), true
	)
	if not bool(place_chk.ok):
		return place_chk
	var place_id: String = str(place_chk.place_id)
	var occ_sid: String = _place_has_active_sect_pure(s.db, place_id)
	if occ_sid != "":
		return _err(
			"place_occupied_by_sect",
			"Place '%s' already hosts active sect '%s'." % [place_id, occ_sid],
			{"place_id": place_id, "existing_sect_id": occ_sid}
		)
	var kind_s: String = str(params.get("kind", "minor")).strip_edges().to_lower()
	if kind_s != "minor" and kind_s != "great":
		return _err("invalid_sect_kind", "Sect kind must be 'minor' or 'great'.")
	if kind_s == "great":
		var great_cnt: int = 0
		for raw_s in s.db.table_view("sects").values():
			if (
				raw_s is Dictionary
				and str((raw_s as Dictionary).get("status", "active")) != "fallen"
				and str((raw_s as Dictionary).get("kind", "")) == "great"
			):
				great_cnt += 1
		if great_cnt >= 9:
			return _err("great_sect_cap_exceeded", "Active Great Sect global cap (9) reached.")
	var raw_align: String = str(params.get("alignment", "trung")).strip_edges().to_lower()
	var align_s: String = raw_align if raw_align != "" else "trung"
	if not (align_s in ["chinh", "trung", "ma"]):
		return _err("invalid_alignment", "Sect alignment must be 'chinh', 'trung', or 'ma'.", {"alignment": align_s})
	var funding_mode: String = str(params.get("funding_mode", "mint")).strip_edges().to_lower()
	if funding_mode != "mint" and funding_mode != "transfer":
		return _err("invalid_funding_mode", "funding_mode must be 'mint' or 'transfer'.")
	var default_tr: float = _found_sect_default_treasury(s)
	var raw_tr_v: Variant = params.get(
		"treasury", params.get("treasury_lt", params.get("starting_treasury", params.get("amount", default_tr)))
	)
	var tr_chk: Dictionary = _parse_finite_float(raw_tr_v)
	if not bool(tr_chk.ok) or float(tr_chk.value) < 0.0:
		return _err("invalid_amount", "treasury must be a finite non-negative number.")
	var lord_id: String = str(params.get("lord_id", "")).strip_edges()
	if lord_id != "":
		var lrec: Dictionary = _peek_pure(s.db, "sects", lord_id)
		if lrec.is_empty() or str(lrec.get("status", "active")) == "fallen":
			return _err("unknown_lord", "Specified suzerain sect '%s' is missing or fallen." % lord_id)
	return {"ok": true, "op": "found_sect", "place_id": place_id}


static func _preflight_bless_bloodline_for_created_npc_pure(s: GameSession, params: Dictionary) -> Dictionary:
	var kind_s: String = str(params.get("kind", DaoLineages.KIND_BLOOD)).strip_edges().to_lower()
	if kind_s != DaoLineages.KIND_BLOOD and kind_s != DaoLineages.KIND_SU_MON:
		return _err("invalid_lineage_kind", "Lineage kind must be 'blood' or 'su_mon'.")
	var default_rb: float = _bloodline_default_renown_bonus(s)
	var rb_chk: Dictionary = _parse_finite_float(params.get("renown_bonus", default_rb))
	if not bool(rb_chk.ok) or float(rb_chk.value) < 0.0:
		return _err("invalid_renown_bonus", "renown_bonus must be a finite non-negative number.")
	var w_led: Dictionary = _peek_pure(s.db, "world", WorldLedgers.WORLD_ID)
	var lineages: Dictionary = w_led.get("dao_lineages", {}) as Dictionary if w_led.get("dao_lineages") is Dictionary else {}
	var _lc2 := preload("res://src/gameplay/session/god_mode_lineage_cap.gd")
	var cap_p: int = _lc2.configured_cap(s)
	if lineages.size() >= cap_p and _lc2.pick_evictable_id(s.db, lineages) == "":
		return _err("dao_lineage_cap_exceeded", "Maximum Dao lineages reached (%d/%d)." % [lineages.size(), cap_p], {"current_count": lineages.size(), "max_lineages": cap_p})
	return {"ok": true, "op": "bless_bloodline"}


static func _preflight_story_seed_step_pure(
	s: GameSession, op_id: String, st_params: Dictionary, sim_state: Dictionary
) -> Dictionary:
	var has_created_npc_ref: bool = false
	for pv_v in st_params.values():
		if pv_v is String and str(pv_v).strip_edges() == "$created_npc":
			has_created_npc_ref = true
			break
	if has_created_npc_ref:
		if not bool(sim_state.get("has_created_npc", false)):
			return _err("missing_target", "Dynamic founder '$created_npc' has no preceding create_cultivator step.")
		if op_id == "found_sect":
			return _preflight_found_sect_for_created_npc_pure(s, st_params)
		if op_id == "bless_bloodline":
			return _preflight_bless_bloodline_for_created_npc_pure(s, st_params)
		return {"ok": true, "op": op_id}
	if op_id == "shatter_sect" and str(st_params.get("sect_id", "")).strip_edges() == "":
		var active_mk: Array = DynamicAgesEngine._active_market_records(s.db)
		if active_mk.size() <= 1 and s.db.count("sects") > 0:
			return _err(
				"last_active_market",
				"Cannot shatter any sect: only one active market remains on the continent.",
				{"active_markets": active_mk.size()}
			)
	var pv: Dictionary = preview(s, op_id, st_params)
	return pv


## Pure read-only Story Seed resolver: expands [param seed_id] from `observer_mode.json` into
## concrete `{op, params}` steps using deterministic world candidates plus any [param overrides],
## and preflights EVERY step so occupied places, already-claimed actors, or cap limits fail cleanly
## with zero partial execution.
static func compose_story_seed(s: GameSession, seed_id: String, overrides: Dictionary = {}) -> Dictionary:
	if s == null or s.db == null:
		return _err("no_session", "No active session.")
	var sd: Dictionary = _story_seed_def_pure(s, seed_id)
	if sd.is_empty():
		return _err("unknown_story_seed", "Unknown Story Seed '%s'." % seed_id, {"seed_id": seed_id})
	var clean_sid: String = str(sd.get("id", seed_id))
	var max_r: int = maxi(0, s.gd.realms().size() - 1) if (s.gd != null and not s.gd.realms().is_empty()) else 4

	var pol_pick: Dictionary = _pick_hegemon_and_rivals_pure(s, clean_sid == "shatter_the_hegemon")
	var hegemon_sect: String = str(overrides.get("hegemon_sect", pol_pick["hegemon_sect"])).strip_edges()
	var coal_a: String = str(overrides.get("coalition_sect_a", pol_pick["coalition_sect_a"])).strip_edges()
	var coal_b: String = str(overrides.get("coalition_sect_b", pol_pick["coalition_sect_b"])).strip_edges()
	var primary_sect: String = str(overrides.get("primary_sect", hegemon_sect)).strip_edges()
	var secondary_sect: String = str(overrides.get("secondary_sect", coal_a)).strip_edges()
	var hegemon_seat_place: String = str(overrides.get("hegemon_seat_place", pol_pick["hegemon_seat_place"])).strip_edges()
	if hegemon_seat_place == "" and hegemon_sect != "":
		hegemon_seat_place = _sect_seat_place_id_pure(s.db, _peek_pure(s.db, "sects", hegemon_sect), hegemon_sect)

	var pl_pick: Dictionary = _pick_seed_places_pure(s)
	var primary_place: String = str(overrides.get("primary_place", pl_pick["primary_place"])).strip_edges()
	var frontier_place: String = str(overrides.get("frontier_place", pl_pick["frontier_place"])).strip_edges()
	var contested_place: String = str(overrides.get("contested_place", pl_pick["contested_place"])).strip_edges()
	var primary_place_region: String = str(overrides.get("primary_place_region", pl_pick["primary_place_region"])).strip_edges()
	var secondary_place_region: String = str(overrides.get("secondary_place_region", pl_pick["secondary_place_region"])).strip_edges()

	var npcs: Array[String] = _pick_unclaimed_npcs_pure(s, 8)
	var primary_npc: String = str(overrides.get("primary_npc", "")).strip_edges()
	var secondary_npc: String = str(overrides.get("secondary_npc", "")).strip_edges()
	if primary_npc == "":
		if clean_sid == "anoint_underdog":
			primary_npc = _pick_seed_underdog_npc_pure(s, max_r)
		elif clean_sid == "heavenly_tribulation_storm":
			primary_npc = _pick_seed_tribulation_npc_pure(s)
		elif clean_sid == "shatter_the_hegemon":
			var arc_pair_sh: Array[String] = _pick_seed_arc_npcs_pure(s, "relic_scramble", hegemon_seat_place, false)
			if not arc_pair_sh.is_empty():
				primary_npc = arc_pair_sh[0]
		elif clean_sid == "relic_bloodbath" and secondary_npc == "":
			var arc_pair_rb: Array[String] = _pick_seed_arc_npcs_pure(s, "relic_scramble", contested_place, true)
			if arc_pair_rb.size() >= 1:
				primary_npc = arc_pair_rb[0]
			if arc_pair_rb.size() >= 2:
				secondary_npc = arc_pair_rb[1]
		if primary_npc == "" and npcs.size() >= 1:
			primary_npc = npcs[0]
	if secondary_npc == "" or secondary_npc == primary_npc:
		for n_cand in npcs:
			if n_cand != primary_npc:
				secondary_npc = n_cand
				break

	var primary_npc_loc: String = str(_peek_pure(s.db, "people", primary_npc).get("location_id", primary_place)).strip_edges()
	if primary_npc_loc == "":
		primary_npc_loc = primary_place

	var p_rec: Dictionary = _peek_pure(s.db, "people", primary_npc)
	var p_r: int = int(p_rec.get("realm_index", 0))
	var p_st: int = int(p_rec.get("stage", 0))
	var next_r: int = mini(max_r, p_r + 1)
	var max_st_cur: int = maxi(0, s.gd.stage_count(p_r) - 1) if s.gd != null else 3
	var next_st_r: int = p_r if p_st < max_st_cur else mini(max_r, p_r + 1)
	var next_st_v: int = (p_st + 1) if p_st < max_st_cur else 0
	var auto_tech: String = _pick_auto_tier_technique_pure(s, p_r)

	var bindings := {
		"$primary_npc": primary_npc,
		"$secondary_npc": secondary_npc,
		"$primary_sect": primary_sect,
		"$secondary_sect": secondary_sect,
		"$hegemon_sect": hegemon_sect,
		"$hegemon_seat_place": hegemon_seat_place,
		"$coalition_sect_a": coal_a,
		"$coalition_sect_b": coal_b,
		"$primary_place": primary_place,
		"$frontier_place": frontier_place,
		"$contested_place": contested_place,
		"$primary_place_region": primary_place_region,
		"$secondary_place_region": secondary_place_region,
		"$primary_npc_location": primary_npc_loc,
		"$next_realm": next_r,
		"$next_stage_realm": next_st_r,
		"$next_stage": next_st_v,
		"$auto_tier_technique": auto_tech,
	}

	var eff_realm_by_npc: Dictionary = {}
	var eff_stage_by_npc: Dictionary = {}
	var steps: Array = []
	for raw_st in Array(sd.get("ops_template", [])):
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var op_id: String = str(st.get("op", "")).strip_edges()
		if op_id == "":
			continue

		# Compute per-step NPC realm/stage progression based on the step's resolved target_id.
		var step_npc_id: String = primary_npc
		if st.has("target_id"):
			var raw_tid_s: String = str(st.get("target_id", "")).strip_edges()
			if bindings.has(raw_tid_s):
				step_npc_id = str(bindings[raw_tid_s])
			elif not raw_tid_s.begins_with("$"):
				step_npc_id = raw_tid_s
		var sn_rec: Dictionary = _peek_pure(s.db, "people", step_npc_id) if step_npc_id != "" else {}
		var cur_r: int = int(eff_realm_by_npc.get(step_npc_id, int(sn_rec.get("realm_index", 0))))
		var cur_st: int = int(eff_stage_by_npc.get(step_npc_id, int(sn_rec.get("stage", 0))))
		var step_next_r: int = mini(max_r, cur_r + 1)
		var step_max_st: int = maxi(0, s.gd.stage_count(cur_r) - 1) if s.gd != null else 3
		var step_next_st_r: int = cur_r if cur_st < step_max_st else mini(max_r, cur_r + 1)
		var step_next_st_v: int = (cur_st + 1) if cur_st < step_max_st else (0 if cur_r < max_r else step_max_st)
		var step_auto_tech: String = _pick_auto_tier_technique_pure(s, cur_r)

		var p_out: Dictionary = {}
		for raw_k in st:
			var k: String = str(raw_k)
			if k == "op":
				continue
			var rv: Variant = st[raw_k]
			if rv is String and (rv as String).begins_with("$"):
				var ph: String = (rv as String).strip_edges()
				match ph:
					"$next_realm":
						p_out[k] = step_next_r
					"$next_stage_realm":
						p_out[k] = step_next_st_r
					"$next_stage":
						p_out[k] = step_next_st_v
					"$auto_tier_technique":
						p_out[k] = step_auto_tech
					_:
						if bindings.has(ph):
							p_out[k] = bindings[ph]
						else:
							p_out[k] = ph
			else:
				p_out[k] = rv
		if op_id == "advance_realm" and step_npc_id != "":
			eff_realm_by_npc[step_npc_id] = int(p_out.get("realm_index", cur_r))
			eff_stage_by_npc[step_npc_id] = int(p_out.get("stage", cur_st))
		steps.append({"op": op_id, "params": p_out})

	if steps.is_empty():
		return _err("empty_story_seed", "Story Seed '%s' has no executable steps." % clean_sid, {"seed_id": clean_sid})

	# Preflight EVERY step before marking the seed ready so occupied places, claimed actors,
	# or cap limits disable the card & block run_story_seed() with ZERO partial execution!
	var sim_state := {"has_created_npc": false, "has_created_sect": false, "has_dropped_relic": false}
	for si in steps.size():
		var st_d: Dictionary = steps[si] as Dictionary
		var st_op: String = str(st_d.get("op", ""))
		var st_p: Dictionary = st_d.get("params", {}) as Dictionary
		var pv_step: Dictionary = _preflight_story_seed_step_pure(s, st_op, st_p, sim_state)
		if not bool(pv_step.get("ok", false)):
			var err_out := {
				"ok": false,
				"preflight_ok": false,
				"seed_id": clean_sid,
				"is_cinnabar": bool(sd.get("is_cinnabar", false)),
				"title_key": str(sd.get("title_key", "")),
				"desc_key": str(sd.get("desc_key", "")),
				"steps": steps,
				"bindings": bindings,
				"reason": str(pv_step.get("reason", "step_invalid")),
				"message": str(pv_step.get("message", "Story Seed step preflight failed.")),
				"failed_step_index": si,
				"failed_step_op": st_op,
				"failed_preview": pv_step.duplicate(true),
				"completed": 0,
				"failed": 1,
				"total": steps.size(),
			}
			for ctx_k in [
				"place_id",
				"existing_sect_id",
				"founder_id",
				"sect_id",
				"target_id",
				"current_count",
				"cap",
				"max_god_created_cultivators",
				"max_unowned_map_relics",
				"max_lineages",
				"element",
				"alignment",
			]:
				if pv_step.has(ctx_k) and not err_out.has(ctx_k):
					err_out[ctx_k] = pv_step[ctx_k]
			return err_out
		if st_op == "create_cultivator":
			sim_state["has_created_npc"] = true
		elif st_op == "found_sect":
			sim_state["has_created_sect"] = true
		elif st_op == "drop_relic_lure":
			sim_state["has_dropped_relic"] = true

	return {
		"ok": true,
		"preflight_ok": true,
		"seed_id": clean_sid,
		"is_cinnabar": bool(sd.get("is_cinnabar", false)),
		"title_key": str(sd.get("title_key", "")),
		"desc_key": str(sd.get("desc_key", "")),
		"steps": steps,
		"bindings": bindings,
	}


## Executes curated Story Seed [param seed_id] through canonical `GodModeOps.apply()` steps,
## enforcing explicit sandbox consent, `expected_state_revision`, and full step preflight before
## step 1, then chaining dynamic step outputs (`$created_npc`, `$created_sect`, `$dropped_relic`).
static func run_story_seed(s: GameSession, seed_id: String, params: Dictionary = {}) -> Dictionary:
	if s == null or s.db == null:
		return _err("no_session", "No active session.")
	if not s.is_sandbox_mode():
		return _err(
			"needs_sandbox_consent",
			"Sandbox mode must be explicitly enabled before running a Story Seed."
		)
	if params.has("expected_state_revision"):
		var exp_rev: int = int(params["expected_state_revision"])
		if exp_rev != s.state_revision:
			return _err(
				"stale_target",
				"Session state changed before Story Seed could execute.",
				{"expected_state_revision": exp_rev, "actual_state_revision": s.state_revision}
			)

	var composed: Dictionary = compose_story_seed(s, seed_id, params)
	if not bool(composed.get("ok", false)):
		return composed

	var dyn_bindings: Dictionary = {}
	var step_results: Array = []
	var executed_ops: Array = []
	var all_events: Array = []
	var all_lines: Array = []
	var replay_id: String = ""
	var sandbox_death: bool = false
	var completed: int = 0
	var failed: int = 0
	var last_err: Dictionary = {}

	for raw_step in Array(composed.get("steps", [])):
		if not (raw_step is Dictionary):
			continue
		var st: Dictionary = raw_step as Dictionary
		var op_id: String = str(st.get("op", "")).strip_edges()
		var st_params: Dictionary = (st.get("params", {}) as Dictionary).duplicate(true)
		for k in st_params.keys():
			var v: Variant = st_params[k]
			if v is String and (v as String).begins_with("$"):
				var ph: String = (v as String).strip_edges()
				if dyn_bindings.has(ph):
					st_params[k] = dyn_bindings[ph]
		st_params["expected_state_revision"] = s.state_revision

		var r: Dictionary = apply(s, op_id, st_params)
		step_results.append(r)
		if bool(r.get("ok", false)):
			completed += 1
			if not bool(r.get("noop", false)):
				executed_ops.append(op_id)
			if op_id == "create_cultivator" and str(r.get("person_id", "")) != "":
				dyn_bindings["$created_npc"] = str(r["person_id"])
			elif op_id == "found_sect" and str(r.get("sect_id", "")) != "":
				dyn_bindings["$created_sect"] = str(r["sect_id"])
			elif op_id == "drop_relic_lure" and str(r.get("item_id", "")) != "":
				dyn_bindings["$dropped_relic"] = str(r["item_id"])
			var rid: String = str(r.get("replay_id", "")).strip_edges()
			if rid != "":
				replay_id = rid
			if bool(r.get("sandbox_death", false)) or (bool(r.get("fatal", false)) and bool(r.get("finalized", false))):
				sandbox_death = true
			for ln in Array(r.get("lines", [])):
				all_lines.append(str(ln))
			for raw_ev in Array(r.get("events", [])):
				if raw_ev is Dictionary:
					all_events.append((raw_ev as Dictionary).duplicate(true))
		else:
			failed += 1
			last_err = r

	var res_out := {
		"ok": failed == 0 and completed > 0,
		"partial": failed > 0 and completed > 0,
		"seed_id": str(composed.get("seed_id", seed_id)),
		"completed": completed,
		"failed": failed,
		"total": completed + failed,
		"executed_ops": executed_ops,
		"results": step_results,
		"dynamic_bindings": dyn_bindings,
		"replay_id": replay_id,
		"sandbox_death": sandbox_death,
		"reason": str(last_err.get("reason", "")) if failed > 0 else "",
		"message": str(last_err.get("message", "")) if failed > 0 else "",
		"lines": all_lines if (failed == 0 and not all_lines.is_empty()) else Array(last_err.get("lines", all_lines)),
		"events": all_events,
	}
	if failed > 0:
		for ctx_k in ["place_id", "existing_sect_id", "founder_id", "sect_id", "target_id", "cap", "element", "alignment"]:
			if last_err.has(ctx_k) and not res_out.has(ctx_k):
				res_out[ctx_k] = last_err[ctx_k]
	return res_out


# --- Pure Read-Only Entity Picker Helpers (lifts 48-NPC cap) ---------------------


## Pure read-only searchable candidate list for God Mode pickers (`npc`, `sect`, `place`, `event`).
## Scans ALL living non-beast cultivators (no 48-NPC cap), ALL active sects, ALL passable places,
## or ALL NPC-capable events via [method WorldDB.table_view] with zero mutations and zero RNG draws.
static func picker_candidates(
	s: GameSession, kind: String, query: String = "", limit: int = 300
) -> Array:
	if s == null or s.db == null:
		return []
	var k: String = kind.strip_edges().to_lower()
	var k_norm: String = "npc" if (k == "npc" or k == "person" or k == "character") else k
	var q_fold: String = TextNorm.fold(query.strip_edges())
	var cap: int = limit if limit > 0 else 1000000
	var cache_key: String = ""
	if q_fold == "":
		cache_key = "god_picker:%d:%s:%d" % [s.state_revision, k_norm, cap]
		var cached: Variant = s.cache_get(cache_key, null)
		if cached is Array:
			return (cached as Array).duplicate(true)
	var out: Array = []

	if k_norm == "npc":
		var sec_v: Dictionary = s.db.table_view("sects")
		var pl_v: Dictionary = s.db.table_view("places")
		var obs_v: Dictionary = _peek_pure(s.db, "world", OBSERVER_STATE_ID)
		var watch_set: Dictionary = {}
		for raw_w in Array(obs_v.get("watchlist_npcs", [])):
			watch_set[str(raw_w)] = true
		var pl_id: String = s.player.id if s.player != null else ""
		var realm_lbl_cache: Dictionary = {}
		var fold_by_id: Dictionary = {}
		for raw_p in s.db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var rec: Dictionary = raw_p as Dictionary
			var pid: String = str(rec.get("id", "")).strip_edges()
			if pid == "":
				continue
			var is_pl: bool = (pid == pl_id) or bool(rec.get("is_player", false))
			var alive_v: bool = s.player.alive if (is_pl and s.player != null) else bool(rec.get("alive", false))
			if not alive_v or bool(rec.get("is_beast", false)) or bool(rec.get("compacted", false)):
				continue
			var pname: String = s.player.name if (is_pl and s.player != null) else str(rec.get("name", pid))
			if pname.strip_edges() == "":
				continue
			var r_idx: int = s.player.realm_index if (is_pl and s.player != null) else int(rec.get("realm_index", 0))
			var stg: int = s.player.stage if (is_pl and s.player != null) else int(rec.get("stage", 0))
			var rl_k: int = r_idx * 16 + stg
			var r_name: String
			if realm_lbl_cache.has(rl_k):
				r_name = str(realm_lbl_cache[rl_k])
			else:
				r_name = s.gd.realm_label(r_idx, stg) if s.gd != null else ("Realm %d" % r_idx)
				realm_lbl_cache[rl_k] = r_name
			var sid: String = s.player.sect_id if (is_pl and s.player != null) else str(rec.get("sect_id", ""))
			var sname: String = str((sec_v.get(sid, {}) as Dictionary).get("name", "")) if (sid != "" and sec_v.get(sid) is Dictionary) else ""
			var loc_id: String = s.player.location_id if (is_pl and s.player != null) else str(rec.get("location_id", ""))
			var pl_name: String = str((pl_v.get(loc_id, {}) as Dictionary).get("name", "")) if (loc_id != "" and pl_v.get(loc_id) is Dictionary) else ""
			if q_fold != "":
				var hay: String = TextNorm.fold("%s %s %s %s %s" % [pname, pid, sname, pl_name, r_name])
				if not hay.contains(q_fold):
					continue
			var watched: bool = watch_set.has(pid) or bool(rec.get("observer_watched", false))
			fold_by_id[pid] = TextNorm.fold(pname)
			out.append({
				"id": pid,
				"name": pname,
				"realm_index": r_idx,
				"stage": stg,
				"realm_name": r_name,
				"power": float(rec.get("power", 0.0)),
				"sect_id": sid,
				"sect_name": sname,
				"place_id": loc_id,
				"place_name": pl_name,
				"is_player": is_pl,
				"watched": watched,
				"alive": true,
			})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var wa: int = 1 if bool(a.get("watched", false)) else 0
			var wb: int = 1 if bool(b.get("watched", false)) else 0
			if wa != wb:
				return wa > wb
			var ra: int = int(a.get("realm_index", 0))
			var rb: int = int(b.get("realm_index", 0))
			if ra != rb:
				return ra > rb
			var sa: int = int(a.get("stage", 0))
			var sb: int = int(b.get("stage", 0))
			if sa != sb:
				return sa > sb
			var pa: float = float(a.get("power", 0.0))
			var pb: float = float(b.get("power", 0.0))
			if not is_equal_approx(pa, pb):
				return pa > pb
			var ida: String = str(a.get("id", ""))
			var idb: String = str(b.get("id", ""))
			var na: String = str(fold_by_id.get(ida, ""))
			var nb: String = str(fold_by_id.get(idb, ""))
			if na != nb:
				return na < nb
			return ida < idb
		)
		var res_npc: Array = out.slice(0, cap) if out.size() > cap else out
		if cache_key != "":
			s.cache_put(cache_key, res_npc.duplicate(true))
		return res_npc

	if k_norm == "sect":
		var sec_v2: Dictionary = s.db.table_view("sects")
		var fold_by_sid: Dictionary = {}
		for raw_s in sec_v2.values():
			if not (raw_s is Dictionary):
				continue
			var sr: Dictionary = raw_s as Dictionary
			var sid2: String = str(sr.get("id", "")).strip_edges()
			if sid2 == "" or str(sr.get("status", "active")) == "fallen":
				continue
			var sname2: String = str(sr.get("name", sid2))
			if q_fold != "":
				var hay_s: String = TextNorm.fold("%s %s %s" % [sname2, sid2, str(sr.get("kind", ""))])
				if not hay_s.contains(q_fold):
					continue
			fold_by_sid[sid2] = TextNorm.fold(sname2)
			out.append({
				"id": sid2,
				"name": sname2,
				"kind": str(sr.get("kind", "")),
				"tier": int(sr.get("tier", 0)),
				"status": str(sr.get("status", "active")),
				"leader_id": str(sr.get("leader_id", "")),
				"lord_id": str(sr.get("lord_id", "")),
				"member_count": Array(sr.get("members", [])).size(),
			})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ta: int = int(a.get("tier", 0))
			var tb: int = int(b.get("tier", 0))
			if ta != tb:
				return ta > tb
			var ida: String = str(a.get("id", ""))
			var idb: String = str(b.get("id", ""))
			var na: String = str(fold_by_sid.get(ida, ""))
			var nb: String = str(fold_by_sid.get(idb, ""))
			if na != nb:
				return na < nb
			return ida < idb
		)
		var res_sect: Array = out.slice(0, cap) if out.size() > cap else out
		if cache_key != "":
			s.cache_put(cache_key, res_sect.duplicate(true))
		return res_sect

	if k_norm == "place":
		var pl_v2: Dictionary = s.db.table_view("places")
		var fold_by_plid: Dictionary = {}
		for raw_pl in pl_v2.values():
			if not (raw_pl is Dictionary):
				continue
			var pr: Dictionary = raw_pl as Dictionary
			var plid: String = str(pr.get("id", "")).strip_edges()
			if plid == "":
				continue
			var ptype: String = str(pr.get("type", "")).strip_edges().to_lower()
			if ptype == "sea" or bool(pr.get("impassable", false)):
				continue
			var plname: String = str(pr.get("name", plid))
			if q_fold != "":
				var hay_pl: String = TextNorm.fold("%s %s %s %s" % [plname, plid, str(pr.get("kind", "")), ptype])
				if not hay_pl.contains(q_fold):
					continue
			fold_by_plid[plid] = TextNorm.fold(plname)
			out.append({
				"id": plid,
				"name": plname,
				"kind": str(pr.get("kind", "")),
				"type": ptype,
				"region_id": str(pr.get("region_id", "")),
				"density": LandQi.effective_base_density(pr),
				"qi_mult_divine": LandQi.divine_mult(pr),
			})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ida: String = str(a.get("id", ""))
			var idb: String = str(b.get("id", ""))
			var na: String = str(fold_by_plid.get(ida, ""))
			var nb: String = str(fold_by_plid.get(idb, ""))
			if na != nb:
				return na < nb
			return ida < idb
		)
		var res_place: Array = out.slice(0, cap) if out.size() > cap else out
		if cache_key != "":
			s.cache_put(cache_key, res_place.duplicate(true))
		return res_place

	if k_norm == "lineage" or k_norm == "bloodline" or k_norm == "dao_lineage":
		var w_led: Dictionary = _peek_pure(s.db, "world", WorldLedgers.WORLD_ID)
		var lins_v: Variant = w_led.get("dao_lineages", null)
		if lins_v is Dictionary:
			for raw_lid in (lins_v as Dictionary):
				var lv: Variant = (lins_v as Dictionary)[raw_lid]
				if not (lv is Dictionary):
					continue
				var ld: Dictionary = lv as Dictionary
				var lid: String = str(ld.get("id", raw_lid)).strip_edges()
				var lname: String = str(ld.get("name", lid))
				if q_fold != "":
					var hay_l: String = TextNorm.fold("%s %s %s" % [lname, lid, str(ld.get("kind", ""))])
					if not hay_l.contains(q_fold):
						continue
				out.append({
					"id": lid,
					"name": lname,
					"kind": str(ld.get("kind", "blood")),
					"founder_id": str(ld.get("founder_id", "")),
					"renown": int(ld.get("renown", 0)),
					"renown_points": float(ld.get("renown_points", 0.0)),
					"blessed": bool(ld.get("blessed", false)),
					"cult_bonus": float(ld.get("cult_bonus", 0.0)),
					"bt_bonus": float(ld.get("bt_bonus", 0.0)),
				})
		out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ra: float = float(a.get("renown_points", 0.0))
			var rb: float = float(b.get("renown_points", 0.0))
			if not is_equal_approx(ra, rb):
				return ra > rb
			return str(a.get("id", "")) < str(b.get("id", ""))
		)
		var res_lin: Array = out.slice(0, cap) if out.size() > cap else out
		if cache_key != "":
			s.cache_put(cache_key, res_lin.duplicate(true))
		return res_lin

	if k_norm == "event":
		var evs: Array = list_npc_eligible_events(s, "")
		for raw_e in evs:
			if not (raw_e is Dictionary):
				continue
			var ed: Dictionary = raw_e as Dictionary
			if q_fold != "":
				var hay_e: String = TextNorm.fold("%s %s %s" % [str(ed.get("title", "")), str(ed.get("id", "")), str(ed.get("category", ""))])
				if not hay_e.contains(q_fold):
					continue
			out.append(ed)
		var res_ev: Array = out.slice(0, cap) if out.size() > cap else out
		if cache_key != "":
			s.cache_put(cache_key, res_ev.duplicate(true))
		return res_ev

	return out
