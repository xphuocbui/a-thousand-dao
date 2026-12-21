class_name DynamicAgesEngine
extends RefCounted
## Dynamic Named Ages (6 archetypes), Great Powers & Hegemony (Top-6 / cap-9 + coalition friction),
## Permanent Ruins & Landmarks (conserved 50/50 shatter/collapse + Formula D delve salvage),
## and Spring `S10b` `annual_accum` / `annual_series` time-series engine (`#52`).
##
## Invariants:
## - ADR-0002 determinism: ZERO `session.rng` draws — keyed `RngUtils.stable_hash` streams only.
## - ADR-0011 persistence (`SAVE_VERSION = 3`): ZERO new WorldDB tables; additive keys inside
##   `world:w_world_ledgers` + `places[id]["status"]` only.
## - Economy conservation (`|gap| < 1e-5`, `pool_min_seasons_cover >= 2.0s`): every ruin sweep and
##   delve payout uses `MoneyLedger.transfer()`, `MoneyLedger.transfer_above_floor()`, or
##   `MoneyLedger.burn(..., "sect_shatter")` — ZERO spirit stones minted.
## - ADR-0010 L10n: ZERO hardcoded English strings persisted into `WorldDB`; emits compact
##   `data["prose"]` payloads (`dynamic_era_shift`, `great_power_shift`, `ruin_formed`).

const _MarketAuctions := preload("res://src/gameplay/economy/market_auctions.gd")

## Canonical 6 Dynamic Age archetype IDs in deterministic evaluation order.
const ARCHETYPE_IDS: PackedStringArray = [
	"warring_sects",
	"immortal_ascendance",
	"golden_trade",
	"demon_tide",
	"waning_qi",
	"great_compact",
]

## Canonical ruin kinds matching the shared `world:w_world_ledgers.ruins` schema.
const VALID_RUIN_KINDS: PackedStringArray = [
	"sect_fall",
	"mega_battle",
	"ht_fall",
	"god_shatter",
]

## Ruin eviction priority (lower is evicted from active map slots first past `ruin_map_cap`).
const _RUIN_PRIORITY := {
	"mega_battle": 1,
	"ht_fall": 2,
	"sect_fall": 3,
	"god_shatter": 3,
}

## Maximum entries retained in `great_powers.history`.
const GREAT_POWER_HISTORY_CAP: int = 128

## Lightweight per-DB cache for `places` scan (`active_sites`, `avg_qi_ratio`) keyed by
## `(db_instance_id, places_version, place_count)` so Spring `S10b` avoids re-scanning 1,500+
## static continent places when no place record was mutated.
static var _places_cache_db_id: int = -1
static var _places_cache_ver: int = -1
static var _places_cache_cnt: int = -1
static var _places_cache_sites: Dictionary = {}
static var _places_cache_qi: float = 1.0
static var _places_cache_site_ids: Array = []
static var _places_cache_dyn_qi_ids: Array = []
static var _places_cache_base_qi_cnt: int = 0

## Built-in fallback configuration matching `assets/data/dynamic_ages.json` 1:1.
const _DEFAULT_CONFIG := {
	"initial_era_id": "great_compact",
	"era_min_years": 30,
	"era_soft_min_years": 40,
	"era_soft_jitter_min": -8,
	"era_soft_jitter_max": 8,
	"era_max_years": 75,
	"era_margin_hi": 0.26,
	"era_margin_lo": 0.03,
	"era_score_floor": 0.45,
	"era_repeat_penalty": 0.65,
	"era_recent_penalty": 0.85,
	"era_fatigue_max": 0.38,
	"era_late_fatigue_start_years": 50,
	"era_late_fatigue_per_year": 0.05,
	"era_modifier_cap": 0.20,
	"gdp_baseline": 950000.0,
	"auc_baseline": 160000.0,
	"great_power_slots": 6,
	"great_sect_global_cap": 9,
	"gp_reentry_cooldown_seasons": 40,
	"gp_entry_hysteresis_margin": 0.12,
	"promote_score_ratio": 0.35,
	"promote_score_floor": 700.0,
	"promote_min_members": 24,
	"promote_sustain_years": 3,
	"promote_sustain_seasons": 8,
	"promote_rank6_beat_mult": 1.10,
	"promotion_shatter_grace_seasons": 40,
	"demote_score_ratio": 0.45,
	"demote_min_members": 45,
	"demote_sustain_years": 5,
	"hegemony_ratio_threshold": 1.50,
	"coalition_friction_slope": 40.0,
	"coalition_friction_cap": 35,
	"coalition_pact_bonus": 15.0,
	"era2_standard_golden_trade_mult": 0.62,
	"era2_standard_primary_bonus": 0.34,
	"drama_floor": {
		"quiet_war_start_years": 10,
		"quiet_war_full_years": 26,
		"min_storyteller_war_mult": 0.85,
		"max_border_tension": 34.0,
		"max_odds_discount": 0.25,
		"readiness_relief_t": 0.35,
		"quiet_shatter_years": 28,
		"quiet_shatter_cp_mult": 1.35,
	},
	"hegemon_overextension": {
		"ratio_threshold": 2.0,
		"region_share_threshold": 0.45,
		"tenure_years_threshold": 40,
		"extra_coalition_friction": 18.0,
		"coalition_friction_cap_overext": 55.0,
		"overreach_upkeep_rate_per_excess_region": 0.008,
		"overreach_upkeep_max_share": 0.04,
		"tenure_upkeep_mult": 1.5,
		"schism_pressure_bonus": 2.2,
		"succession_schism_bonus": 18.0,
	},
	"power_weights": {
		"w_realms": 1.0,
		"w_treasury": 2.0,
		"w_territory": 1.6,
		"w_prestige": 1.25,
		"p_r": [1, 8, 60, 400, 3000],
	},
	"ruin_map_cap": 64,
	"ruin_ledger_cap": 128,
	"ruin_per_place_cap": 2,
	"ruin_megabattle_casualties": 20,
	"ruin_megabattle_high_realm_casualties": 2,
	"ruin_delve_cap": 2500.0,
	"ruin_pool_salvage_cap": 300.0,
	"min_active_markets": 1,
	"annual_series_recent_annual_years": 200,
	"annual_series_max_points": 250,
	"archetypes_by_id": {
		"warring_sects": {
			"id": "warring_sects",
			"modifiers": {
				"war_mult": 1.15,
				"weariness_mult": 0.80,
				"trade_mult": 0.85,
				"bt_mult": 1.0,
				"qi_mult": 1.0,
				"crisis_mult": 1.10,
				"cult_mult": 1.0,
				"peace_mult": 0.85,
				"arc_martial_mult": 1.20,
			},
		},
		"immortal_ascendance": {
			"id": "immortal_ascendance",
			"modifiers": {
				"war_mult": 1.0,
				"weariness_mult": 1.0,
				"trade_mult": 1.0,
				"bt_mult": 1.20,
				"qi_mult": 1.15,
				"crisis_mult": 1.0,
				"cult_mult": 1.15,
				"peace_mult": 1.0,
				"secret_realm_mult": 1.20,
			},
		},
		"golden_trade": {
			"id": "golden_trade",
			"modifiers": {
				"war_mult": 0.85,
				"weariness_mult": 1.05,
				"trade_mult": 1.20,
				"bt_mult": 1.0,
				"qi_mult": 1.0,
				"crisis_mult": 0.90,
				"cult_mult": 1.0,
				"peace_mult": 1.10,
				"auction_mult": 1.20,
			},
		},
		"demon_tide": {
			"id": "demon_tide",
			"modifiers": {
				"war_mult": 1.15,
				"weariness_mult": 0.90,
				"trade_mult": 0.85,
				"bt_mult": 1.0,
				"qi_mult": 0.90,
				"crisis_mult": 1.20,
				"cult_mult": 1.0,
				"peace_mult": 0.85,
				"hazard_mult": 1.20,
			},
		},
		"waning_qi": {
			"id": "waning_qi",
			"modifiers": {
				"war_mult": 1.05,
				"weariness_mult": 1.05,
				"trade_mult": 0.85,
				"bt_mult": 0.82,
				"qi_mult": 0.80,
				"crisis_mult": 1.10,
				"cult_mult": 0.85,
				"peace_mult": 0.95,
				"ruin_pilgrimage_mult": 1.20,
			},
		},
		"great_compact": {
			"id": "great_compact",
			"modifiers": {
				"war_mult": 0.85,
				"weariness_mult": 1.15,
				"trade_mult": 1.10,
				"bt_mult": 1.0,
				"qi_mult": 1.0,
				"crisis_mult": 0.85,
				"cult_mult": 1.0,
				"peace_mult": 1.15,
				"great_project_mult": 1.20,
			},
		},
	},
}


## Returns validated `dynamic_ages.json` config from [param gd] (or safe built-in defaults).
static func config(gd: GameData = null) -> Dictionary:
	if gd != null and gd.registry != null and gd.registry.has_file("dynamic_ages"):
		var raw: Dictionary = gd.dynamic_ages()
		if not raw.is_empty():
			return raw
	return _DEFAULT_CONFIG


## Returns validated `drama_floor` config from `dynamic_ages.json` (or safe built-in defaults).
static func drama_floor_config(gd: GameData = null) -> Dictionary:
	var cfg: Dictionary = config(gd)
	var df_v: Variant = cfg.get("drama_floor", null)
	if df_v is Dictionary and not (df_v as Dictionary).is_empty():
		return df_v as Dictionary
	return _DEFAULT_CONFIG["drama_floor"] as Dictionary


## Returns validated `hegemon_overextension` config from `dynamic_ages.json` (or safe built-in defaults).
static func hegemon_overextension_config(gd: GameData = null) -> Dictionary:
	var cfg: Dictionary = config(gd)
	var ho_v: Variant = cfg.get("hegemon_overextension", null)
	if ho_v is Dictionary and not (ho_v as Dictionary).is_empty():
		return ho_v as Dictionary
	return _DEFAULT_CONFIG["hegemon_overextension"] as Dictionary


## Returns the configured mega-battle casualty threshold (`ruin_megabattle_casualties`, default `30`).
static func megabattle_casualty_threshold(gd: GameData = null) -> int:
	return maxi(1, int(config(gd).get("ruin_megabattle_casualties", 30)))


## Returns the configured mega-battle high-realm casualty threshold (`>= 2` Nascent Soul+ casualties).
static func megabattle_high_realm_threshold(gd: GameData = null) -> int:
	return maxi(1, int(config(gd).get("ruin_megabattle_high_realm_casualties", 2)))


## Pure read-only lookup of the active Dynamic Age's mild bounded modifier for [param key]
## (`war_mult`, `weariness_mult`, `bt_mult`, `trade_mult`, `qi_mult`, `crisis_mult`, `cult_mult`,
## `peace_mult`, etc.), strictly clamped within `[0.80, 1.20]` (`±20%`).
static func active_modifier(db: WorldDB, key: String, gd: GameData = null) -> float:
	if db == null or key == "":
		return 1.0
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec.is_empty():
		return 1.0
	var era_id: String = str(w_rec.get("active_era_id", "")).strip_edges()
	if era_id == "":
		return 1.0
	var cfg: Dictionary = config(gd)
	var cap: float = clampf(float(cfg.get("era_modifier_cap", 0.20)), 0.05, 0.20)
	var by_id_v: Variant = cfg.get("archetypes_by_id", null)
	var mods: Dictionary = {}
	if by_id_v is Dictionary and (by_id_v as Dictionary).has(era_id):
		var ad: Variant = (by_id_v as Dictionary)[era_id]
		if ad is Dictionary and (ad as Dictionary).get("modifiers") is Dictionary:
			mods = (ad as Dictionary)["modifiers"] as Dictionary
	elif _DEFAULT_CONFIG["archetypes_by_id"].has(era_id):
		mods = ((_DEFAULT_CONFIG["archetypes_by_id"] as Dictionary)[era_id] as Dictionary)["modifiers"] as Dictionary
	if not mods.has(key):
		return 1.0
	return clampf(float(mods[key]), 1.0 - cap, 1.0 + cap)


## Deterministic Y1200 bootstrap (idempotent, ZERO `session.rng` draws):
## initializes starting Dynamic Age (`great_compact`), initial Top-6 Great Powers, empty ruins & streaks,
## `annual_accum`, and the initial Y1200 `annual_series` snapshot.
static func bootstrap_y1200(db: WorldDB, gd: GameData = null) -> Dictionary:
	if db == null:
		return {}
	var cfg: Dictionary = config(gd)
	var start_year: int = 1200
	if gd != null and gd.registry != null and gd.registry.has_file("world_history"):
		start_year = int(gd.file("world_history").get("start_year", 1200))
	var rec: Dictionary = WorldLedgers.ensure(db)

	var dyn_eras: Array = rec["dynamic_eras"] as Array
	if dyn_eras.is_empty():
		var init_era: String = str(cfg.get("initial_era_id", "great_compact")).strip_edges()
		if not (init_era in ARCHETYPE_IDS):
			init_era = "great_compact"
		rec["active_era_id"] = init_era
		rec["active_era_start_year"] = start_year
		dyn_eras.append({
			"id": "dyn_era_%d_%s" % [start_year, init_era],
			"archetype_id": init_era,
			"ordinal": 1,
			"start_year": start_year,
			"end_year": -1,
			"trigger_reason": "initial_y1200",
		})
		rec["dynamic_eras"] = dyn_eras

	var snap: Dictionary = _collect_world_snapshot(db, start_year, null, gd)
	var gp: Dictionary = rec["great_powers"] as Dictionary
	var scored: Dictionary = _score_all_active_sects(db, snap, rec, start_year, cfg, gd)
	var gp_slots: int = maxi(1, int(cfg.get("great_power_slots", 6)))
	var ranked: Array = _build_top_ranked(scored["greats"] as Array, gp_slots)
	var heg_thresh: float = float(cfg.get("hegemony_ratio_threshold", 1.50))
	var s1: float = float((ranked[0] as Dictionary)["power_score"]) if ranked.size() >= 1 else 0.0
	var s2: float = float((ranked[1] as Dictionary)["power_score"]) if ranked.size() >= 2 else 0.0
	var ratio: float = s1 / maxf(s2, 1.0) if ranked.size() >= 2 else 1.0
	gp["ranked"] = ranked
	gp["hegemony_ratio"] = snappedf(ratio, 0.0001)
	gp["hegemon_id"] = str((ranked[0] as Dictionary)["sect_id"]) if (ranked.size() >= 2 and ratio > heg_thresh) else ""
	gp["rank1_id"] = str((ranked[0] as Dictionary)["sect_id"]) if ranked.size() >= 1 else ""
	gp["rank1_tenure_years"] = 0
	if not (gp.get("gp_exit_season") is Dictionary):
		gp["gp_exit_season"] = {}
	if not (gp.get("streaks") is Dictionary):
		gp["streaks"] = {}
	if not (gp.get("history") is Array):
		gp["history"] = []
	rec["great_powers"] = gp

	var accum: Dictionary = rec["annual_accum"] as Dictionary
	if int(accum.get("year", 0)) <= 0:
		accum["year"] = start_year
		rec["annual_accum"] = accum

	var series: Dictionary = rec["annual_series"] as Dictionary
	var yrs: Array = series["years"] as Array
	if yrs.is_empty() or int(yrs[-1]) < start_year:
		_append_annual_series_row(
			series,
			start_year,
			snap,
			accum,
			str(rec.get("active_era_id", "great_compact")),
			scored["all_scored"] as Array,
			cfg
		)
		rec["annual_series"] = series

	db.put("world", rec)
	return {
		"active_era_id": str(rec["active_era_id"]),
		"ranked_count": ranked.size(),
		"hegemon_id": str(gp["hegemon_id"]),
		"series_points": (series["years"] as Array).size(),
	}


## Persists incremental seasonal telemetry into `world:w_world_ledgers["annual_accum"]` so 4-season
## aggregates and `min(commons_min_cover)` survive mid-year save/load bit-identically.
static func accumulate_season(db: WorldDB, stats: Dictionary) -> void:
	if db == null or stats.is_empty():
		return
	var rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	var acc_v: Variant = rec.get("annual_accum", null) if not rec.is_empty() else null
	if not (acc_v is Dictionary):
		rec = WorldLedgers.ensure(db)
		acc_v = rec["annual_accum"]
	var acc: Dictionary = acc_v as Dictionary
	if stats.has("year"):
		acc["year"] = int(stats["year"])
	acc["births"] = int(acc.get("births", 0)) + maxi(0, int(stats.get("births", 0)))
	acc["deaths_nat"] = int(acc.get("deaths_nat", 0)) + maxi(0, int(stats.get("deaths_nat", 0)))
	acc["deaths_viol"] = int(acc.get("deaths_viol", 0)) + maxi(0, int(stats.get("deaths_viol", 0)))
	var gdp_add: float = float(stats.get("gdp_turnover", 0.0))
	if is_finite(gdp_add) and gdp_add > 0.0:
		acc["gdp_turnover"] = float(acc.get("gdp_turnover", 0.0)) + gdp_add
	var auc_add: float = float(stats.get("auction_vol", 0.0))
	if is_finite(auc_add) and auc_add > 0.0:
		acc["auction_vol"] = float(acc.get("auction_vol", 0.0)) + auc_add
	acc["high_bt_4s"] = int(acc.get("high_bt_4s", 0)) + maxi(0, int(stats.get("high_bt_4s", 0)))
	if stats.has("commons_min_cover"):
		var cov: float = float(stats.get("commons_min_cover", -1.0))
		if is_finite(cov) and cov >= 0.0:
			var prev_cov: float = float(acc.get("commons_min_cover", -1.0))
			acc["commons_min_cover"] = cov if (prev_cov < 0.0 or not is_finite(prev_cov)) else minf(prev_cov, cov)
	rec["annual_accum"] = acc


## Collects seasonal accumulator stats and stamps violent Soul Formation (`realm_index >= 4`) falls
## into permanent Ruins (`kind = "ht_fall"`). Zero `session.rng` draws, 100% Native <-> GDScript parity.
static func collect_season_stats_and_ht_falls(
	db: WorldDB,
	year: int,
	season: int,
	births: int,
	war_deaths: int,
	war_dead_recs: Array,
	agency_deaths: int,
	season_event_ids: Array,
	last_money: Dictionary,
	money: Variant,
	gd: GameData = null
) -> Dictionary:
	var deaths_nat: int = 0
	var deaths_viol: int = maxi(0, war_deaths)
	var event_duel_kills: int = 0
	var high_bt: int = 0
	var auc_vol: float = 0.0
	var ht_fallen_ids: Dictionary = {}
	var ht_fallen_places: Dictionary = {}

	# Check war casualties for violent Soul Formation (Hóa Thần) falls.
	for raw_dp in war_dead_recs:
		if raw_dp is Dictionary:
			var dp: Dictionary = raw_dp as Dictionary
			if not bool(dp.get("is_beast", false)) and int(dp.get("realm_index", 0)) >= 4:
				var dpid: String = str(dp.get("id", "")).strip_edges()
				if dpid != "":
					ht_fallen_ids[dpid] = true
					ht_fallen_places[dpid] = str(dp.get("location_id", "")).strip_edges()

	var ev_tbl: Dictionary = db.table_view("events")
	var ppl_tbl: Dictionary = db.table_view("people")
	var auc_tbl: Dictionary = db.table_view(_MarketAuctions.TABLE)
	var seen_ev: Dictionary = {}
	for raw_eid in season_event_ids:
		var eid: String = raw_eid as String if raw_eid is String else str(raw_eid)
		if eid == "" or seen_ev.has(eid):
			continue
		seen_ev[eid] = true
		var ev_v: Variant = ev_tbl.get(eid, null)
		if not (ev_v is Dictionary):
			continue
		var ev: Dictionary = ev_v as Dictionary
		var etype_v: Variant = ev.get("type", "")
		var etype: String = etype_v as String if etype_v is String else str(etype_v)
		match etype:
			"tick_death":
				deaths_nat += 1
			"tick_duel_kill", "npc_agency_death":
				event_duel_kills += 1
				var ppl_arr_v: Variant = ev.get("people", null)
				if ppl_arr_v is Array:
					var edata_d: Variant = ev.get("data", null)
					var edata: Dictionary = edata_d as Dictionary if edata_d is Dictionary else {}
					for raw_pid in ppl_arr_v as Array:
						var spid: String = raw_pid as String if raw_pid is String else str(raw_pid)
						var pv: Variant = ppl_tbl.get(spid, null)
						if pv is Dictionary:
							var pd: Dictionary = pv as Dictionary
							if pd.get("alive") != true and pd.get("is_beast") != true and int(pd.get("realm_index", 0)) >= 4:
								ht_fallen_ids[spid] = true
								var pl_d: String = str(edata.get("place", pd.get("location_id", ""))).strip_edges()
								if pl_d == "":
									var ev_pls_v: Variant = ev.get("places", null)
									if ev_pls_v is Array and not (ev_pls_v as Array).is_empty():
										pl_d = str((ev_pls_v as Array)[0]).strip_edges()
								ht_fallen_places[spid] = pl_d
			"tick_breakthrough":
				var edata_b: Variant = ev.get("data", null)
				var edata: Dictionary = edata_b as Dictionary if edata_b is Dictionary else {}
				var rl_v: Variant = edata.get("realm_index", null)
				var rl: int = int(rl_v) if rl_v != null else -1
				if rl < 0:
					var bppl_v: Variant = ev.get("people", null)
					if bppl_v is Array and not (bppl_v as Array).is_empty():
						var bpv: Variant = ppl_tbl.get(str((bppl_v as Array)[0]), null)
						if bpv is Dictionary:
							rl = int((bpv as Dictionary).get("realm_index", 0))
				if rl >= 3:
					high_bt += 1
			"coloc_duel", "arc_stage", "arc_climax", "arc_duel":
				var edata_c: Variant = ev.get("data", null)
				if edata_c is Dictionary and (edata_c as Dictionary).get("lethal") == true:
					var edata: Dictionary = edata_c as Dictionary
					var ppl_c_v: Variant = ev.get("people", null)
					if ppl_c_v is Array:
						for raw_pid2 in ppl_c_v as Array:
							var spid2: String = raw_pid2 as String if raw_pid2 is String else str(raw_pid2)
							var pv2: Variant = ppl_tbl.get(spid2, null)
							if pv2 is Dictionary:
								var pd2: Dictionary = pv2 as Dictionary
								if pd2.get("alive") != true and pd2.get("is_beast") != true and int(pd2.get("realm_index", 0)) >= 4:
									ht_fallen_ids[spid2] = true
									var pl_c: String = str(edata.get("place_id", pd2.get("location_id", ""))).strip_edges()
									if pl_c == "":
										var ev_pls2_v: Variant = ev.get("places", null)
										if ev_pls2_v is Array and not (ev_pls2_v as Array).is_empty():
											pl_c = str((ev_pls2_v as Array)[0]).strip_edges()
									ht_fallen_places[spid2] = pl_c
			"auction_settled":
				var edata_a: Variant = ev.get("data", null)
				if edata_a is Dictionary:
					var aid: String = str((edata_a as Dictionary).get("auction_id", "")).strip_edges()
					if aid != "" and auc_tbl.has(aid) and auc_tbl[aid] is Dictionary:
						var auc: Dictionary = auc_tbl[aid] as Dictionary
						var lots_v: Variant = auc.get("lots", null)
						if lots_v is Array:
							for raw_lot in lots_v as Array:
								if raw_lot is Dictionary and (raw_lot as Dictionary).get("status") == "sold":
									var lot: Dictionary = raw_lot as Dictionary
									auc_vol += maxf(0.0, float(lot.get("hammer", lot.get("winning_bid", lot.get("final_price", 0.0)))))

	# S8.3 agency kills already emit `tick_duel_kill` / `npc_agency_death` events; deduplicate so
	# agency deaths are never double-counted while preserving S5 duel kills & synthetic test calls.
	deaths_viol += maxi(event_duel_kills, maxi(0, agency_deaths))

	# Stamp permanent Ruins for any violent Soul Formation (Hóa Thần) falls in canonical sorted PID order.
	var ht_ruin_events: Array = []
	if not ht_fallen_ids.is_empty():
		var ht_ledger: MoneyLedger = (
			money as MoneyLedger
			if money is MoneyLedger
			else (MoneyLedger.new(db) if (db.count(WorldEconomy.TABLE) > 0 or db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS)) else null)
		)
		var sorted_ht: Array = ht_fallen_ids.keys()
		sorted_ht.sort()
		for hpid_v in sorted_ht:
			var hpid: String = str(hpid_v)
			var hrec_ro: Dictionary = db.peek_record("people", hpid)
			var heirless_est: float = maxf(0.0, float(hrec_ro.get("_ht_heirless_estate", 0.0)))
			if heirless_est <= 0.0 and ht_ledger != null and not hrec_ro.is_empty() and not bool(hrec_ro.get("alive", true)):
				heirless_est = maxf(0.0, ht_ledger.balance("npc:" + hpid))
			var hplace: String = str(ht_fallen_places.get(hpid, "")).strip_edges()
			var formed_ok: bool = false
			if hplace != "" and db.has_record("places", hplace):
				var r_res: Dictionary = form_ruin(
					db,
					hplace,
					"ht_fall",
					year,
					ht_ledger,
					{
						"source_person_id": hpid,
						"season": season,
						"gd": gd,
						"divert_estate": heirless_est,
					}
				)
				formed_ok = bool(r_res.get("ok", false))
				var reid: String = str(r_res.get("event_id", ""))
				if reid != "":
					ht_ruin_events.append(reid)
			if not hrec_ro.is_empty() and (hrec_ro.has("_ht_heirless_estate") or (heirless_est > 0.0 and not formed_ok)):
				var hrec_mut: Dictionary = db.get_record("people", hpid)
				hrec_mut.erase("_ht_heirless_estate")
				db.put("people", hrec_mut)
				if ht_ledger != null and gd != null and ht_ledger.balance("npc:" + hpid) > 1e-6:
					WorldMoney.settle_death(gd, db, ht_ledger, hrec_mut, "", false)

	var gdp_turn: float = (
		maxf(0.0, float(last_money.get("baskets", 0.0)))
		+ maxf(0.0, float(last_money.get("market_income", 0.0)))
		+ maxf(0.0, float(last_money.get("stipends", 0.0)))
		+ maxf(0.0, float(last_money.get("commons_missions", 0.0)))
	)
	var min_cover: float = _compute_live_commons_min_cover(db, money, gd)
	# Hard-cap Dao Lineages <= 128 every season (O(1) fast-path when <= 128).
	DaoLineages.enforce_cap(db, int(config(gd).get("dao_lineage_cap", DaoLineages.MAX_LINEAGES)))

	return {
		"stats": {
			"year": year,
			"births": maxi(0, births),
			"deaths_nat": deaths_nat,
			"deaths_viol": deaths_viol,
			"gdp_turnover": gdp_turn,
			"auction_vol": auc_vol,
			"commons_min_cover": min_cover,
			"high_bt_4s": high_bt,
		},
		"event_ids": ht_ruin_events,
	}


## Spring `S10b` annual pass (after S10, strictly before S11; `< 1.0 ms` budget, ZERO `session.rng` draws):
## 1. Evaluates Formula A Dynamic Named Ages (6 archetypes, `30y` min / `35-75y` cadence, repeat penalty `0.65`)
## 2. Evaluates Formula B Great Powers Top-6 + promotion/demotion streaks (cap `<= 9` Great Sects)
## 3. Updates Formula C hegemon & coalition ratio (`#1 > 1.5x #2`)
## 4. Appends compact `annual_series` snapshot (downsampling older segment past 200y to 5y buckets
##    preserving `min()` on `commons_min_cover`) and resets `annual_accum`.
## Returns emitted chronicle event IDs (`dynamic_era_shift`, `great_power_shift`).
static func tick_annual_spring(
	db: WorldDB, year: int, money: Variant = null, gd: GameData = null, precomputed: Dictionary = {}
) -> Array:
	var out_events: Array = []
	if db == null:
		return out_events
	var cfg: Dictionary = config(gd)
	var rec: Dictionary = WorldLedgers.ensure(db)
	var accum: Dictionary = rec["annual_accum"] as Dictionary
	var has_accum_cov: bool = is_finite(float(accum.get("commons_min_cover", -1.0))) and float(accum.get("commons_min_cover", -1.0)) >= 0.0
	var snap: Dictionary = _collect_world_snapshot(db, year, money, gd, precomputed, not has_accum_cov)

	# Ensure `dynamic_eras` has an open era (backward-compatible legacy v3 backfill anchored at `year`).
	var dyn_eras: Array = rec["dynamic_eras"] as Array
	if dyn_eras.is_empty():
		var init_era: String = str(rec.get("active_era_id", cfg.get("initial_era_id", "great_compact"))).strip_edges()
		if not (init_era in ARCHETYPE_IDS):
			init_era = "great_compact"
		var init_sy: int = year
		rec["active_era_id"] = init_era
		rec["active_era_start_year"] = init_sy
		dyn_eras.append({
			"id": "dyn_era_%d_%s" % [init_sy, init_era],
			"archetype_id": init_era,
			"ordinal": 1,
			"start_year": init_sy,
			"end_year": -1,
			"trigger_reason": "legacy_backfill",
		})

	# 1. Formula A: Dynamic Named Age scoring & transition.
	DaoLineages.enforce_cap(db, int(cfg.get("dao_lineage_cap", DaoLineages.MAX_LINEAGES)))
	var era_eid: String = _step_dynamic_age(db, rec, snap, accum, year, cfg, gd)
	if era_eid != "":
		out_events.append(era_eid)

	# 2 & 3. Formula B & C: Great Powers Top-6, promotion/demotion streaks, and Hegemon detection.
	var gp_res: Dictionary = _step_great_powers(db, rec, snap, year, money, cfg, gd)
	var gp_eids: Array = gp_res["events"] as Array
	if not gp_eids.is_empty():
		out_events.append_array(gp_eids)

	# 4. Formula F: Append Spring snapshot to `annual_series` and reset `annual_accum`.
	var series: Dictionary = rec["annual_series"] as Dictionary
	var yrs: Array = series["years"] as Array
	if yrs.is_empty() or int(yrs[-1]) < year:
		_append_annual_series_row(
			series,
			year,
			snap,
			accum,
			str(rec.get("active_era_id", "great_compact")),
			gp_res["all_scored"] as Array,
			cfg
		)
		rec["annual_series"] = series

	rec["annual_accum"] = {
		"year": year,
		"births": 0,
		"deaths_nat": 0,
		"deaths_viol": 0,
		"gdp_turnover": 0.0,
		"auction_vol": 0.0,
		"commons_min_cover": -1.0,
		"high_bt_4s": 0,
	}
	db.put("world", rec)
	return out_events


## Deterministic seed-varied soft era duration (`soft_min_years + [-8..+10]` clamped to `[min_y, max_y - 10]`)
## so different world seeds open their 2nd era across different decades instead of clockwork Y1230.
static func era_soft_duration_for_seed(
	seed_str: String, start_year: int, era_id: String, gd: GameData = null
) -> int:
	var cfg: Dictionary = config(gd)
	var min_y: int = int(cfg.get("era_min_years", 30))
	var soft_y: int = int(cfg.get("era_soft_min_years", 38))
	var max_y: int = maxi(soft_y + 1, int(cfg.get("era_max_years", 75)))
	var j_lo: int = int(cfg.get("era_soft_jitter_min", -8))
	var j_hi: int = int(cfg.get("era_soft_jitter_max", 10))
	var span: int = maxi(1, j_hi - j_lo + 1)
	var h: int = int(RngUtils.stable_hash("era_dur_jitter:%s:%d:%s" % [seed_str, start_year, era_id]) % span)
	return clampi(soft_y + j_lo + h, min_y, maxi(min_y, max_y - 10))


## Formula A pure scorer: evaluates raw, Storyteller-steered, seed-biased, and repeat-damped
## telemetry scores for all 6 Dynamic Age archetypes.
static func evaluate_era_scores(
	telemetry: Dictionary, prev_closed_era: String = "", gd: GameData = null
) -> Dictionary:
	var cfg: Dictionary = config(gd)
	var gdp_base: float = maxf(1.0, float(cfg.get("gdp_baseline", 250000.0)))
	var auc_base: float = maxf(1.0, float(cfg.get("auc_baseline", 50000.0)))
	var heg_thresh: float = float(cfg.get("hegemony_ratio_threshold", 1.50))
	var rep_pen: float = clampf(float(cfg.get("era_repeat_penalty", 0.65)), 0.30, 1.0)

	var active_wars: float = float(maxi(0, int(telemetry.get("active_wars", 0))))
	var recent_wars_5y: float = float(maxi(0, int(telemetry.get("recent_wars_5y", 0))))
	var deaths_viol_4s: float = float(maxi(0, int(telemetry.get("deaths_viol_4s", 0))))
	var hegemony_ratio: float = float(telemetry.get("hegemony_ratio", 1.0))
	var living_ht: float = float(maxi(0, int(telemetry.get("living_ht", 0))))
	var living_na: float = float(maxi(0, int(telemetry.get("living_na", 0))))
	var high_bt_4s: float = float(maxi(0, int(telemetry.get("high_bt_4s", 0))))
	var gdp_turnover: float = maxf(0.0, float(telemetry.get("gdp_turnover", 0.0)))
	var auction_vol: float = maxf(0.0, float(telemetry.get("auction_vol", 0.0)))
	var active_crises: float = float(maxi(0, int(telemetry.get("active_crises", 0))))
	var collapsing_sects: float = float(maxi(0, int(telemetry.get("collapsing_sects", 0))))
	var recent_ruins_10y: float = float(maxi(0, int(telemetry.get("recent_ruins_10y", 0))))
	var total_ruins: float = float(maxi(0, int(telemetry.get("total_ruins", 0))))
	var demon_war_share: float = clampf(float(telemetry.get("demon_war_share", 0.0)), 0.0, 1.0)
	var avg_qi_ratio: float = maxf(0.0, float(telemetry.get("avg_qi_ratio", 1.0)))
	var avg_price_idx: float = maxf(0.0, float(telemetry.get("avg_price_idx", 1.0)))
	var pact_count: float = float(maxi(0, int(telemetry.get("pact_count", 0))))
	var commons_min_cover: float = maxf(0.0, float(telemetry.get("commons_min_cover", 2.0)))
	var qi_tide_ebb: float = maxf(0.0, float(telemetry.get("qi_tide_ebb", 0.0)))
	var qi_tide_surge: float = maxf(0.0, float(telemetry.get("qi_tide_surge", 0.0)))

	var raw_idx := {
		"warring_sects": clampf(
			active_wars / 2.2
			+ 0.45 * clampf(deaths_viol_4s / 35.0, 0.0, 1.3)
			+ 0.25 * clampf(recent_wars_5y / 3.0, 0.0, 1.1)
			+ (0.25 if hegemony_ratio > minf(heg_thresh, 1.28) else 0.0),
			0.0,
			1.65
		),
		"immortal_ascendance": clampf(
			(living_ht / 4.6) * 0.36
			+ (living_na / 56.0) * 0.26
			+ clampf(high_bt_4s / 3.0, 0.0, 1.25) * 0.42
			+ clampf(qi_tide_surge, 0.0, 0.35),
			0.0,
			1.65
		),
		"golden_trade": clampf(
			clampf(gdp_turnover / gdp_base, 0.0, 1.40) * 0.55
			+ clampf(auction_vol / auc_base, 0.0, 1.40) * 0.36
			+ (1.0 - minf(active_wars, 3.0) / 3.0) * 0.28,
			0.0,
			1.45
		),
		"demon_tide": clampf(
			minf(active_crises, 2.0) * 0.28
			+ minf(collapsing_sects, 2.0) * 0.16
			+ minf(recent_ruins_10y, 3.0) * 0.09
			+ demon_war_share * 0.34,
			0.0,
			1.65
		),
		"waning_qi": clampf(
			maxf(0.0, 1.0 - avg_qi_ratio) * 1.65
			+ maxf(0.0, avg_price_idx - 1.02) * 2.6
			+ maxf(0.0, (4.0 - living_ht) / 4.0) * 0.44
			+ (0.22 if living_ht <= 3.0 else 0.0)
			+ clampf(total_ruins / 9.0, 0.0, 0.55)
			+ clampf(qi_tide_ebb, 0.0, 0.65),
			0.0,
			1.65
		),
		"great_compact": clampf(
			(1.0 - minf(active_wars, 3.0) / 3.0) * 0.48
			+ clampf(pact_count / 5.5, 0.0, 1.0) * 0.40
			+ clampf((commons_min_cover - 2.0) / 3.0, 0.0, 1.0) * 0.28,
			0.0,
			1.65
		),
	}

	# Read Storyteller dial state once so Era #2 diversity tuning applies strictly at standard 1.0x dials.
	var st_v: Variant = telemetry.get("storyteller_rules", null)
	var st: Dictionary = st_v as Dictionary if st_v is Dictionary else {}
	var st_war: float = float(st.get("war_mult", telemetry.get("war_mult", 1.0)))
	var st_crisis: float = float(st.get("crisis_freq_mult", telemetry.get("crisis_freq_mult", 1.0)))
	var st_qi: float = float(st.get("qi_mult", telemetry.get("qi_mult", 1.0)))
	var st_bt: float = float(st.get("breakthrough_mult", telemetry.get("breakthrough_mult", 1.0)))
	var is_standard_st: bool = (
		is_equal_approx(st_war, 1.0)
		and is_equal_approx(st_crisis, 1.0)
		and is_equal_approx(st_qi, 1.0)
		and is_equal_approx(st_bt, 1.0)
	)

	# Post-great_compact dampening on golden_trade so peaceful early-century turnover does not
	# force every standard seed into golden_trade as Era #2 (standard 1.0x uses 0.62 vs 0.78).
	var cur_era_in: String = str(telemetry.get("cur_era_id", "")).strip_edges()
	var exiting_compact: bool = (cur_era_in == "great_compact")
	if exiting_compact:
		var gt_mult: float = clampf(float(cfg.get("era2_standard_golden_trade_mult", 0.62)), 0.40, 1.0) if is_standard_st else 0.78
		raw_idx["golden_trade"] = float(raw_idx["golden_trade"]) * gt_mult

	# Gentle deterministic seed tie-breaker (ZERO session.rng draws):
	# real world-state telemetry & Storyteller presets dominate over seed hash.
	var world_seed: String = str(telemetry.get("world_seed", "")).strip_edges()
	if world_seed != "":
		var epoch_b: int = int(telemetry.get("epoch_bucket", 0))
		var non_init := ["warring_sects", "immortal_ascendance", "golden_trade", "demon_tide", "waning_qi"]
		var primary_idx: int = int(RngUtils.stable_hash("era_seed_primary:%s:%d" % [world_seed, epoch_b]) % non_init.size())
		var sec_off: int = 1 + int(RngUtils.stable_hash("era_seed_secondary:%s:%d" % [world_seed, epoch_b]) % (non_init.size() - 1))
		var secondary_idx: int = (primary_idx + sec_off) % non_init.size()
		var primary_era: String = non_init[primary_idx]
		var secondary_era: String = non_init[secondary_idx]
		var std_pri_bonus: float = clampf(float(cfg.get("era2_standard_primary_bonus", 0.34)), 0.18, 0.50)
		var pri_bonus: float = (std_pri_bonus if is_standard_st else 0.28) if exiting_compact else 0.18
		for aid in ARCHETYPE_IDS:
			var bias: float = 0.0
			if aid == primary_era:
				bias += pri_bonus
			elif aid == secondary_era:
				bias += 0.12
			var fine_h: int = int(RngUtils.stable_hash("era_seed_fine:%s:%d:%s" % [world_seed, epoch_b, aid]) % 1000)
			bias += (float(fine_h) / 999.0 - 0.5) * 0.12
			raw_idx[aid] = clampf(float(raw_idx[aid]) + bias, 0.0, 1.75)

	# StorytellerRules preset steering (identity at standard 1.0x across all dials):
	# uses soft thematic boosts + deterministic seed-hash variance across >= 3 eligible Era #2
	# candidates per preset so neither `peaceful_dao` nor `cataclysmic_chaos` locks onto one
	# repeating cycle across seeds while preserving clear thematic tone.
	if not is_standard_st:
		var is_cataclysmic_st: bool = (st_crisis >= 1.85 or st_war >= 1.75)
		var is_turbulent_st: bool = (not is_cataclysmic_st and (st_war >= 1.25 or st_crisis >= 1.25))
		var is_peaceful_st: bool = (not is_cataclysmic_st and not is_turbulent_st and st_war <= 0.75 and st_crisis <= 0.75)
		raw_idx["warring_sects"] = clampf(
			float(raw_idx["warring_sects"]) * (0.95 if is_cataclysmic_st else (0.45 + 0.55 * st_war))
			+ maxf(0.0, st_war - 1.0) * (0.85 if is_turbulent_st else 0.36)
			- maxf(0.0, 1.0 - st_war) * 0.45,
			0.0,
			1.75
		)
		raw_idx["demon_tide"] = clampf(
			float(raw_idx["demon_tide"]) * (1.15 if is_cataclysmic_st else (0.40 + 0.60 * st_crisis))
			+ (0.46 if is_cataclysmic_st else (maxf(0.0, st_crisis - 1.0) * 0.28))
			- maxf(0.0, 1.0 - st_crisis) * 0.48,
			0.0,
			1.95
		)
		raw_idx["golden_trade"] = clampf(
			float(raw_idx["golden_trade"]) * (0.95 if is_peaceful_st else (1.0 + 0.55 * (1.0 - st_war)))
			+ (0.28 if is_peaceful_st else maxf(0.0, 1.0 - st_war) * 0.45)
			+ (0.12 if is_peaceful_st else maxf(0.0, 1.0 - st_crisis) * 0.24)
			- maxf(0.0, st_war - 1.0) * 0.45,
			0.0,
			1.75
		)
		raw_idx["immortal_ascendance"] = clampf(
			float(raw_idx["immortal_ascendance"]) * (0.65 + 0.20 * st_qi + 0.15 * st_bt)
			+ ((st_qi - 1.0) + (st_bt - 1.0)) * 0.42
			+ (0.28 if is_peaceful_st else maxf(0.0, 1.0 - st_war) * 0.36)
			- maxf(0.0, st_crisis - 1.0) * 0.32,
			0.0,
			1.75
		)
		raw_idx["great_compact"] = clampf(
			float(raw_idx["great_compact"]) * (1.0 + 0.30 * (1.0 - st_war) + 0.20 * (1.0 - st_crisis))
			+ maxf(0.0, 1.0 - st_war) * 0.26
			+ maxf(0.0, 1.0 - st_crisis) * 0.16
			- maxf(0.0, st_war - 1.0) * 0.45,
			0.0,
			1.75
		)
		var wqi_base: float = float(raw_idx["waning_qi"])
		if is_peaceful_st:
			# Allow waning_qi as a valid soft Era #2/mid-run candidate on peaceful seeds via seed variance.
			wqi_base = maxf(wqi_base, 0.42)
		elif is_cataclysmic_st:
			# Cataclysms can destabilize spirit veins into a Waning Qi era alongside Demon Tide / Warring Sects.
			wqi_base += 0.22
		elif st_qi >= 1.10 and avg_qi_ratio >= 0.90:
			wqi_base = maxf(0.0, wqi_base - qi_tide_ebb * 0.45 - 0.15)
		raw_idx["waning_qi"] = clampf(
			wqi_base * (1.0 if is_peaceful_st else (1.0 + 0.40 * (1.0 - st_qi)))
			+ (0.08 if is_peaceful_st else maxf(0.0, 1.0 - st_qi) * 0.42)
			- (0.0 if (is_peaceful_st or is_cataclysmic_st) else maxf(0.0, st_qi - 1.0) * 0.45),
			0.0,
			1.75
		)
		# Preset-scoped deterministic seed variance across >= 3 thematic Era #2+ candidates
		# so different seeds diverge cleanly instead of locking onto one preset sequence.
		if world_seed != "":
			var epoch_p: int = int(telemetry.get("epoch_bucket", 0))
			var preset_pool: Array = (
				["golden_trade", "immortal_ascendance", "waning_qi"]
				if is_peaceful_st
				else (["demon_tide", "warring_sects", "waning_qi"] if is_cataclysmic_st else [])
			)
			if not preset_pool.is_empty():
				var p_pick: String = str(preset_pool[int(RngUtils.stable_hash("era_preset_pri:%s:%d:%s" % [world_seed, epoch_p, cur_era_in]) % preset_pool.size())])
				var p_boost: float = 0.42 if exiting_compact else 0.38
				raw_idx[p_pick] = clampf(float(raw_idx[p_pick]) + p_boost, 0.0, 2.25)
				for cand_p in preset_pool:
					var cj: int = int(RngUtils.stable_hash("era_preset_jit:%s:%d:%s" % [world_seed, epoch_p, str(cand_p)]) % 1000)
					raw_idx[cand_p] = clampf(float(raw_idx[cand_p]) + (float(cj) / 999.0 - 0.5) * 0.24, 0.0, 2.25)

	var scores: Dictionary = {}
	for aid in ARCHETYPE_IDS:
		var mult: float = rep_pen if (prev_closed_era != "" and aid == prev_closed_era) else 1.0
		scores[aid] = float(raw_idx[aid]) * mult
	return scores


## Formula A hysteresis margin at era age [param age_years].
static func era_transition_margin(age_years: int, gd: GameData = null, soft_years_override: int = -1) -> float:
	var cfg: Dictionary = config(gd)
	var soft_y: int = soft_years_override if soft_years_override > 0 else int(cfg.get("era_soft_min_years", 38))
	var max_y: int = maxi(soft_y + 1, int(cfg.get("era_max_years", 75)))
	var m_hi: float = float(cfg.get("era_margin_hi", 0.30))
	var m_lo: float = float(cfg.get("era_margin_lo", 0.05))
	var t: float = clampf(float(age_years - soft_y) / float(max_y - soft_y), 0.0, 1.0)
	return m_hi - (m_hi - m_lo) * t


## Formula B composite Great Power Score (`power_score`) for one active sect [param sect].
static func compute_power_score(
	db: WorldDB, sect: Dictionary, ctx: Dictionary = {}, gd: GameData = null
) -> Dictionary:
	var w_realms: float
	var w_treasury: float
	var w_territory: float
	var w_prestige: float
	var p_r_arr: Array
	if ctx.has("_w_realms"):
		w_realms = float(ctx["_w_realms"])
		w_treasury = float(ctx["_w_treasury"])
		w_territory = float(ctx["_w_territory"])
		w_prestige = float(ctx["_w_prestige"])
		p_r_arr = ctx["_p_r"] as Array
	else:
		var cfg: Dictionary = config(gd)
		var pw: Dictionary = cfg.get("power_weights", _DEFAULT_CONFIG["power_weights"]) as Dictionary
		w_realms = float(pw.get("w_realms", 1.0))
		w_treasury = float(pw.get("w_treasury", 2.0))
		w_territory = float(pw.get("w_territory", 1.6))
		w_prestige = float(pw.get("w_prestige", 1.25))
		p_r_arr = Array(pw.get("p_r", [1, 8, 60, 400, 3000]))

	var sid: String = str(sect.get("id", ""))
	var own_by_sect: Dictionary = ctx.get("own_realm_score", {}) as Dictionary
	var mem_by_sect: Dictionary = ctx.get("member_counts", {}) as Dictionary
	var reg_by_sect: Dictionary = ctx.get("regions_held", {}) as Dictionary
	var sites_by_sect: Dictionary = ctx.get("active_sites", {}) as Dictionary
	var gp_by_sect: Dictionary = ctx.get("completed_gp", {}) as Dictionary
	var wins_by_sect: Dictionary = ctx.get("recent_war_wins", {}) as Dictionary
	var renown_by_sect: Dictionary = ctx.get("dynasty_renown", {}) as Dictionary
	var loyal_vassals_by_lord: Dictionary = ctx.get("loyal_vassals", {}) as Dictionary

	var r_own: float = 0.0
	var mem_cnt: int = 0
	if not own_by_sect.is_empty() or ctx.has("own_realm_score"):
		r_own = float(own_by_sect.get(sid, 0.0))
		mem_cnt = int(mem_by_sect.get(sid, 0))
	elif db != null:
		for raw_p in db.living_raw():
			if raw_p is Dictionary:
				var p: Dictionary = raw_p as Dictionary
				if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)) and str(p.get("sect_id", "")) == sid:
					var rl: int = clampi(int(p.get("realm_index", 0)), 0, p_r_arr.size() - 1)
					r_own += float(p_r_arr[rl])
					mem_cnt += 1

	var r_s: float = r_own
	if sect.get("kind") == "great":
		var lv_v: Variant = loyal_vassals_by_lord.get(sid, null)
		if lv_v is Array:
			for vid in lv_v as Array:
				r_s += 0.25 * float(own_by_sect.get(vid, 0.0))

	var treasury: float = maxf(0.0, float(sect.get("treasury", 0.0)))
	var t_s: float = 100.0 * log(1.0 + treasury / 10000.0)

	var regions_held: int = int(reg_by_sect.get(sid, 0))
	if not ctx.has("regions_held") and db != null:
		for raw_r in db.table_view("regions").values():
			if raw_r is Dictionary and (raw_r as Dictionary).get("holder") == sid:
				regions_held += 1
	var active_sites: int = int(sites_by_sect.get(sid, 0))
	var completed_gp: int = int(gp_by_sect.get(sid, 0))
	var g_s: float = 350.0 * float(regions_held) + 45.0 * float(active_sites) + 180.0 * float(completed_gp)

	var lv: Dictionary = sect.get("levels", {}) as Dictionary if sect.get("levels") is Dictionary else {}
	var track_sum: float = (
		float(lv.get("holdings", 0))
		+ float(lv.get("institutions", 0))
		+ float(lv.get("military", 0))
		+ float(lv.get("trade", 0))
	)
	var pacts: int = 0
	var rel_v: Variant = sect.get("relation", null)
	if rel_v is Dictionary:
		var rel_d: Dictionary = rel_v as Dictionary
		for rk in rel_d:
			if rel_d[rk] == "pact":
				pacts += 1
	var war_wins: int = int(wins_by_sect.get(sid, 0))
	var dyn_renown: float = float(renown_by_sect.get(sid, 0.0))
	var p_s: float = 30.0 * track_sum + 80.0 * float(pacts) + 50.0 * float(war_wins) + 0.5 * dyn_renown

	var score: float = w_realms * r_s + w_treasury * t_s + w_territory * g_s + w_prestige * p_s
	return {
		"sect_id": sid,
		"power_score": snappedf(score, 0.01),
		"realms_score": r_s,
		"treasury_score": t_s,
		"territory_score": g_s,
		"prestige_score": p_s,
		"regions": regions_held,
		"members": mem_cnt,
		"treasury": snappedf(treasury, 0.01),
	}


## Formula C pure calculator: computes hegemony coalition friction & mutual pact bonus from
## ranked `#1` and `#2` Power Scores (`#1 > 1.5x #2`).
static func compute_coalition_friction(
	score_1: float, score_2: float, gd: GameData = null
) -> Dictionary:
	var cfg: Dictionary = config(gd)
	var thresh: float = float(cfg.get("hegemony_ratio_threshold", 1.50))
	var slope: float = float(cfg.get("coalition_friction_slope", 40.0))
	var cap_v: int = int(cfg.get("coalition_friction_cap", 35))
	var pact_b: float = float(cfg.get("coalition_pact_bonus", 15.0))
	var rho: float = score_1 / maxf(score_2, 1.0)
	if rho <= thresh:
		return {
			"active": false,
			"rho": rho,
			"coalition_friction": 0.0,
			"coalition_pact_bonus": 0.0,
		}
	var cf: float = float(mini(cap_v, roundi(slope * (rho - thresh))))
	return {
		"active": cf > 0.0 or pact_b > 0.0,
		"rho": rho,
		"coalition_friction": maxf(0.0, cf),
		"coalition_pact_bonus": maxf(0.0, pact_b),
	}


## Pure read-only Formula C lookup from persisted `world:w_world_ledgers.great_powers` for `SectPolitics`.
static func coalition_terms(db: WorldDB, gd: GameData = null) -> Dictionary:
	var empty := {
		"active": false,
		"hegemon_id": "",
		"rho": 1.0,
		"coalition_friction": 0.0,
		"coalition_pact_bonus": 0.0,
		"overext_active": false,
		"overext_tenure_years": 0,
		"rank1_region_share": 0.0,
		"rank1_regions": 0,
		"total_regions": 0,
		"top6_set": {},
	}
	if db == null:
		return empty
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec.is_empty() or not (w_rec.get("great_powers") is Dictionary):
		return empty
	var gp: Dictionary = w_rec["great_powers"] as Dictionary
	var ranked: Array = Array(gp.get("ranked", []))
	if ranked.size() < 2:
		return empty
	var r0: Dictionary = ranked[0] as Dictionary
	var r1: Dictionary = ranked[1] as Dictionary
	var s1: float = float(r0.get("power_score", 0.0))
	var s2: float = float(r1.get("power_score", 0.0))
	var cfg: Dictionary = config(gd)
	var ho: Dictionary = hegemon_overextension_config(gd)
	var st_war: float = StorytellerRules.mult(db, "war_mult", gd)
	var calc: Dictionary = compute_coalition_friction(s1, s2, gd)
	var active_coal: bool = bool(calc["active"])
	var cf_val: float = float(calc["coalition_friction"])
	var pact_val: float = float(calc["coalition_pact_bonus"])
	var rho_val: float = float(calc["rho"])
	var tot_regs: int = maxi(1, int(gp.get("total_regions", db.count("regions"))))
	var r1_regs: int = int(r0.get("regions", gp.get("rank1_regions", 0)))
	var r1_share: float = float(gp.get("rank1_region_share", float(r1_regs) / float(tot_regs)))
	var overext_ten: int = maxi(0, int(gp.get("overext_tenure_years", 0)))
	var r1_ten: int = maxi(0, int(gp.get("rank1_tenure_years", 0)))
	var ho_ratio_thr: float = float(ho.get("ratio_threshold", 2.0))
	var ho_share_thr: float = float(ho.get("region_share_threshold", 0.45))
	var ho_ten_thr: int = maxi(1, int(ho.get("tenure_years_threshold", 40)))
	var overext_active: bool = (
		rho_val >= ho_ratio_thr
		or (r1_share > ho_share_thr and (overext_ten >= ho_ten_thr or r1_ten >= ho_ten_thr))
	)
	var base_pact_b: float = float(cfg.get("coalition_pact_bonus", 15.0))
	if overext_active:
		var extra_cf: float = float(ho.get("extra_coalition_friction", 18.0))
		var cf_cap_oe: float = float(ho.get("coalition_friction_cap_overext", 55.0))
		var ten_mult: float = 1.25 if overext_ten >= ho_ten_thr else (1.0 + clampf(float(overext_ten) / float(ho_ten_thr), 0.0, 1.0) * 0.25)
		var share_excess: float = maxf(0.0, r1_share - ho_share_thr)
		cf_val = minf(cf_cap_oe, cf_val + (extra_cf + share_excess * 40.0) * ten_mult)
		pact_val = maxf(pact_val, base_pact_b) * 1.25
		active_coal = true
	# Stronger anti-monopoly coalition pressure in turbulent/cataclysmic presets (`war_mult > 1.3`)
	# so a dominant #1 hegemon cannot stay locked uncontested for centuries.
	if st_war > 1.3 and rho_val > 1.25:
		var slope: float = float(cfg.get("coalition_friction_slope", 40.0))
		var boost: float = 1.0 + clampf((st_war - 1.3) * 1.25, 0.0, 0.90)
		var base_cf: float = maxf(cf_val, float(roundi(slope * (rho_val - 1.25))))
		cf_val = minf(float(ho.get("coalition_friction_cap_overext", 55.0)), maxf(12.0, base_cf * boost))
		pact_val = maxf(pact_val, base_pact_b * 1.40)
		active_coal = true
	if not active_coal:
		return empty
	var top6: Dictionary = {}
	for entry_v in ranked:
		if entry_v is Dictionary:
			var esid: String = str((entry_v as Dictionary).get("sect_id", "")).strip_edges()
			if esid != "":
				top6[esid] = true
	return {
		"active": true,
		"hegemon_id": str(r0.get("sect_id", "")),
		"rho": rho_val,
		"coalition_friction": cf_val,
		"coalition_pact_bonus": pact_val,
		"overext_active": overext_active,
		"overext_tenure_years": overext_ten,
		"rank1_region_share": r1_share,
		"rank1_regions": r1_regs,
		"total_regions": tot_regs,
		"top6_set": top6,
	}


## Pure read-only lookup of the current Rank-#1 Great Power, its continuous tenure in years,
## overextension share/tenure, and Top-6 membership (`SectPolitics` overextension pressure).
static func rank1_info(db: WorldDB) -> Dictionary:
	var out := {
		"rank1_id": "",
		"tenure_years": 0,
		"ratio": 1.0,
		"overext_tenure_years": 0,
		"rank1_region_share": 0.0,
		"rank1_regions": 0,
		"total_regions": 0,
		"top6_set": {},
	}
	if db == null:
		return out
	var w_rec: Dictionary = db.peek_record("world", WorldLedgers.WORLD_ID)
	if w_rec.is_empty() or not (w_rec.get("great_powers") is Dictionary):
		return out
	var gp: Dictionary = w_rec["great_powers"] as Dictionary
	var ranked: Array = Array(gp.get("ranked", []))
	var top6: Dictionary = {}
	for entry_v in ranked:
		if entry_v is Dictionary:
			var esid: String = str((entry_v as Dictionary).get("sect_id", "")).strip_edges()
			if esid != "":
				top6[esid] = true
	var r1: String = str(gp.get("rank1_id", "")).strip_edges()
	if r1 == "" and not ranked.is_empty() and ranked[0] is Dictionary:
		r1 = str((ranked[0] as Dictionary).get("sect_id", "")).strip_edges()
	var tot_regs: int = maxi(1, int(gp.get("total_regions", db.count("regions"))))
	var r1_regs: int = int(gp.get("rank1_regions", (ranked[0] as Dictionary).get("regions", 0) if (not ranked.is_empty() and ranked[0] is Dictionary) else 0))
	var r1_share: float = float(gp.get("rank1_region_share", float(r1_regs) / float(tot_regs)))
	out["rank1_id"] = r1
	out["tenure_years"] = maxi(0, int(gp.get("rank1_tenure_years", 0)))
	out["ratio"] = float(gp.get("hegemony_ratio", 1.0))
	out["overext_tenure_years"] = maxi(0, int(gp.get("overext_tenure_years", 0)))
	out["rank1_region_share"] = r1_share
	out["rank1_regions"] = r1_regs
	out["total_regions"] = tot_regs
	out["top6_set"] = top6
	return out


## Records an organic Great Schism event in `great_powers.history` and emits a canonical
## `great_power_shift` chronicle event (`kind = "sect_schism"`, `is_major = true`) with explicit
## parent sect, splinter sect, and concrete cause slots.
static func record_sect_schism(
	db: WorldDB,
	parent_sect_id: String,
	splinter_sect_id: String,
	year: int,
	season_i: int = 0,
	cause: String = ""
) -> String:
	if db == null or parent_sect_id == "":
		return ""
	var rec: Dictionary = WorldLedgers.ensure(db)
	var gp: Dictionary = rec["great_powers"] as Dictionary
	var ranked: Array = Array(gp.get("ranked", []))
	var was_t6: bool = _is_in_ranked(ranked, parent_sect_id)
	var was_r1: bool = (
		str(gp.get("hegemon_id", "")) == parent_sect_id
		or str(gp.get("rank1_id", "")) == parent_sect_id
		or (not ranked.is_empty() and ranked[0] is Dictionary and str((ranked[0] as Dictionary).get("sect_id", "")) == parent_sect_id)
	)
	var eff_cause: String = cause.strip_edges()
	if eff_cause == "":
		eff_cause = "hegemon_overextension" if was_r1 else "doctrinal_rift"
	var hist: Array = Array(gp.get("history", [])).duplicate()
	hist.append({
		"year": year,
		"kind": "sect_schism",
		"sect_id": parent_sect_id,
		"prev_sect_id": splinter_sect_id,
		"cause": eff_cause,
		"rank": 1 if was_r1 else (2 if was_t6 else 0),
	})
	if hist.size() > GREAT_POWER_HISTORY_CAP:
		hist = hist.slice(hist.size() - GREAT_POWER_HISTORY_CAP)
	gp["history"] = hist
	rec["great_powers"] = gp
	db.put("world", rec)
	return _emit_great_power_shift_event(
		db, year, season_i, "sect_schism", parent_sect_id, splinter_sect_id, 1 if was_r1 else 0, was_t6, was_t6, was_r1, eff_cause
	)


## Creates a permanent Ruin or Scarred Landmark (`#52` Rules 7–9, `sects.md` Rule 36 / F23):
## - Enforces `min_active_markets = 1`: `god_shatter` rejects with ZERO mutation on the last active
##   market; organic `sect_fall` falls back to `status = "scarred_landmark"` keeping the market alive.
## - Cancels active auctions & refunds escrows before treasury sweep.
## - Splits `sect:<id>` strictly 50/50 (conqueror or nearest active `pool:` else burn `"sect_shatter"`;
##   `stash:ruin:<id>` when `"ruined"`, or surviving market `pool:` when `"scarred_landmark"`), and
##   sweeps detached `pool:`/`stash:` cleanly — ZERO stones minted (`|gap| < 1e-5`).
## - Enforces `<= 64` active map ruins and `<= 128` ledger ruins.
## - Persists ZERO hardcoded English prose; emits `"ruin_formed"` event with `data["prose"]`.
static func form_ruin(
	db: WorldDB,
	place_id: String,
	kind: String,
	year: int,
	money: Variant = null,
	meta: Dictionary = {}
) -> Dictionary:
	if db == null or place_id.strip_edges() == "":
		return {"ok": false, "reason": "invalid_args"}
	var pl_id: String = place_id.strip_edges()
	if not db.has_record("places", pl_id):
		return {"ok": false, "reason": "missing_place"}

	var norm_kind: String = _normalize_ruin_kind(kind)
	if norm_kind == "":
		return {"ok": false, "reason": "invalid_kind"}

	var gd: GameData = meta.get("gd", null) as GameData if meta.get("gd") is GameData else null
	var player_ref: Character = meta.get("player", null) as Character if meta.get("player") is Character else null
	var cfg: Dictionary = config(gd)
	var min_active_mk: int = maxi(1, int(cfg.get("min_active_markets", 1)))
	var map_cap: int = maxi(1, int(cfg.get("ruin_map_cap", 64)))
	var ledger_cap: int = maxi(map_cap, int(cfg.get("ruin_ledger_cap", 128)))

	var source_sect_id: String = str(meta.get("source_sect_id", meta.get("sect_id", ""))).strip_edges()
	var source_person_id: String = str(meta.get("source_person_id", meta.get("person_id", ""))).strip_edges()
	var conqueror_id: String = str(meta.get("conqueror_id", "")).strip_edges()
	var season_i: int = int(meta.get("season", 0))
	var is_sect_collapse: bool = norm_kind == "sect_fall" or norm_kind == "god_shatter"

	# Determine active continental markets & whether this ruin anchors an active market.
	var active_markets: Array = _active_market_records(db)
	var anchored_mid: String = ""
	var anchored_sect_id: String = ""
	if is_sect_collapse:
		for m_v in active_markets:
			var m: Dictionary = m_v as Dictionary
			var mid_s: String = str(m.get("id", ""))
			var msid: String = str(m.get("sect_id", ""))
			if (
				(source_sect_id != "" and msid == source_sect_id)
				or str(m.get("hub_place_id", "")) == pl_id
				or str(m.get("primary_market_place_id", "")) == pl_id
			):
				anchored_mid = mid_s
				anchored_sect_id = msid
				break

	var ruin_status: String = "ruined"
	var detach_market: bool = false
	if is_sect_collapse:
		if anchored_mid != "":
			if active_markets.size() <= min_active_mk:
				if norm_kind == "god_shatter":
					return {"ok": false, "rejected": true, "reason": "last_active_market"}
				# Organic collapse fallback: preserve continent's last active market!
				ruin_status = "scarred_landmark"
				detach_market = false
			else:
				ruin_status = "ruined"
				detach_market = true
	else:
		# Protect active sect HQs, vassal HQs, and active market hubs from becoming "ruined"
		# on `ht_fall` or `mega_battle`: redirect to a nearby non-HQ/non-market place in the
		# same region when available, else stamp `"scarred_landmark"` keeping the hub/market intact.
		if _is_protected_active_hub(db, pl_id, active_markets):
			var alt_pl: String = _nearest_non_protected_place_in_region(db, pl_id, active_markets)
			if alt_pl != "":
				pl_id = alt_pl
				ruin_status = "ruined"
			else:
				ruin_status = "scarred_landmark"
			detach_market = false

	var rec: Dictionary = WorldLedgers.ensure(db)
	var ruins: Array = rec["ruins"] as Array

	# Idempotency guard for identical same-year ruin stamp.
	for raw_ex in ruins:
		if raw_ex is Dictionary:
			var ex: Dictionary = raw_ex as Dictionary
			if (
				str(ex.get("place_id", "")) == pl_id
				and str(ex.get("kind", "")) == norm_kind
				and int(ex.get("year", -1)) == year
				and str(ex.get("source_sect_id", "")) == source_sect_id
				and str(ex.get("source_person_id", "")) == source_person_id
			):
				return {"ok": true, "duplicate": true, "ruin": ex.duplicate(true), "event_id": ""}

	# Per-place active ruin cap (<= 2 per place, Backlog #6):
	# - If incoming ruin has strictly higher priority than an existing active ruin at `pl_id`,
	#   archive the oldest lowest-priority active ruin at `pl_id` so active ruins at `pl_id` stay <= cap.
	# - Otherwise merge/deepen the existing active ruin at `pl_id` (increment `battle_count` / `scars`
	#   / `salvage_bonus`, conserve any swept stash via MoneyLedger, and emit battle-deepened chronicle).
	var per_place_cap: int = maxi(1, int(cfg.get("ruin_per_place_cap", 2)))
	var active_here: Array[int] = []
	for ri_h in ruins.size():
		if ruins[ri_h] is Dictionary:
			var rh: Dictionary = ruins[ri_h] as Dictionary
			if bool(rh.get("map_active", true)) and str(rh.get("place_id", "")) == pl_id:
				active_here.append(ri_h)
	var merge_idx: int = -1
	if active_here.size() >= per_place_cap:
		var incoming_prio: int = int(_RUIN_PRIORITY.get(norm_kind, 1))
		var lowest_idx: int = -1
		var lowest_prio: int = 999
		var lowest_yr: int = 99999999
		for a_idx in active_here:
			var ra: Dictionary = ruins[a_idx] as Dictionary
			var rp: int = int(_RUIN_PRIORITY.get(str(ra.get("kind", "mega_battle")), 1))
			var ry: int = int(ra.get("year", 0))
			if lowest_idx < 0 or rp < lowest_prio or (rp == lowest_prio and ry < lowest_yr):
				lowest_idx = a_idx
				lowest_prio = rp
				lowest_yr = ry
		if incoming_prio > lowest_prio and lowest_idx >= 0:
			var arch_r: Dictionary = ruins[lowest_idx] as Dictionary
			arch_r["map_active"] = false
			ruins[lowest_idx] = arch_r
		else:
			# Pick matching-kind active ruin at `pl_id`, else newest active ruin at `pl_id`, to deepen!
			var best_m_yr: int = -99999999
			for a_idx2 in active_here:
				var ra2: Dictionary = ruins[a_idx2] as Dictionary
				var same_k: bool = str(ra2.get("kind", "")) == norm_kind
				var cur_same: bool = merge_idx >= 0 and str((ruins[merge_idx] as Dictionary).get("kind", "")) == norm_kind
				var ry2: int = int(ra2.get("year", 0))
				if merge_idx < 0 or (same_k and not cur_same) or (same_k == cur_same and ry2 >= best_m_yr):
					merge_idx = a_idx2
					best_m_yr = ry2

	var seq: int = 0
	var ruin_id: String = ""
	var divert_req: float = maxf(0.0, float(meta.get("divert_estate", 0.0)))
	var wants_stash: bool = ruin_status == "ruined" or (norm_kind == "ht_fall" and divert_req > 0.0)
	var stash_acct: String = ""
	if merge_idx >= 0:
		var existing_m: Dictionary = ruins[merge_idx] as Dictionary
		ruin_id = str(existing_m.get("id", ""))
		stash_acct = str(existing_m.get("stash_acct", "")).strip_edges()
		if stash_acct == "" and wants_stash and ruin_id != "":
			stash_acct = "stash:ruin:" + ruin_id
			existing_m["stash_acct"] = stash_acct
			ruins[merge_idx] = existing_m
	else:
		seq = WorldLedgers.alloc_seq(rec)
		ruin_id = "ruin_%d_%s_%d" % [year, norm_kind, seq]
		stash_acct = ("stash:ruin:" + ruin_id) if wants_stash else ""

	# Resolve MoneyLedger handle when market/money table is active.
	var ledger: MoneyLedger = null
	if money is MoneyLedger:
		ledger = money as MoneyLedger
	elif db.count(WorldEconomy.TABLE) > 0 or db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		ledger = MoneyLedger.new(db, player_ref)

	# Step 1 & 2: Escrow cancellation and conserved 50/50 treasury/pool/stash sweep.
	var swept_to_conq: float = 0.0
	var swept_to_stash: float = 0.0
	var swept_to_pool: float = 0.0
	var burned_amt: float = 0.0

	if is_sect_collapse:
		_cancel_sect_and_place_auctions(db, source_sect_id, pl_id, player_ref)

	if ledger != null:
		if stash_acct != "" and not db.has_record(MoneyLedger.TABLE, stash_acct):
			db.put(MoneyLedger.TABLE, {"id": stash_acct, "balance": 0.0})

		if is_sect_collapse and source_sect_id != "":
			var exclude_sid: String = anchored_sect_id if detach_market else ""
			if exclude_sid == "":
				exclude_sid = source_sect_id
			var nearest_pool_sid: String = _nearest_active_market_sect(db, pl_id, exclude_sid, active_markets)
			var nearest_pool_acct: String = ("pool:" + nearest_pool_sid) if nearest_pool_sid != "" else ""
			var has_active_conq: bool = (
				conqueror_id != ""
				and conqueror_id != source_sect_id
				and db.has_record("sects", conqueror_id)
				and str(db.peek_record("sects", conqueror_id).get("status", "")) == "active"
			)

			var sect_acct: String = "sect:" + source_sect_id
			var bal_s: float = maxf(0.0, ledger.balance(sect_acct))
			if bal_s > 0.0:
				var half1: float = bal_s * 0.5
				if has_active_conq:
					swept_to_conq += ledger.transfer(sect_acct, "sect:" + conqueror_id, half1, "sect_shatter")
				elif nearest_pool_acct != "":
					swept_to_pool += ledger.transfer(sect_acct, nearest_pool_acct, half1, "sect_shatter")
				else:
					burned_amt += ledger.burn(sect_acct, half1, "sect_shatter")

				var rem_s: float = maxf(0.0, ledger.balance(sect_acct))
				if rem_s > 0.0:
					if ruin_status == "ruined" and stash_acct != "":
						swept_to_stash += ledger.transfer(sect_acct, stash_acct, rem_s, "sect_shatter")
					elif ruin_status == "scarred_landmark" and anchored_sect_id != "":
						var own_pool: String = "pool:" + anchored_sect_id
						swept_to_pool += ledger.transfer(sect_acct, own_pool, rem_s, "sect_shatter")
					elif nearest_pool_acct != "":
						swept_to_pool += ledger.transfer(sect_acct, nearest_pool_acct, rem_s, "sect_shatter")
					else:
						burned_amt += ledger.burn(sect_acct, rem_s, "sect_shatter")

			# Sweep orphaned pool/stash of a detached market before removing it.
			if detach_market and anchored_sect_id != "":
				for orphan_acct in ["pool:" + anchored_sect_id, "stash:" + anchored_sect_id]:
					var obal: float = maxf(0.0, ledger.balance(orphan_acct))
					if obal <= 0.0:
						continue
					if has_active_conq:
						swept_to_conq += ledger.transfer(orphan_acct, "sect:" + conqueror_id, obal, "sect_shatter")
					elif nearest_pool_acct != "":
						swept_to_pool += ledger.transfer(orphan_acct, nearest_pool_acct, obal, "sect_shatter")
					else:
						burned_amt += ledger.burn(orphan_acct, obal, "sect_shatter")

		elif norm_kind == "ht_fall" and source_person_id != "" and stash_acct != "":
			var divert_amt: float = maxf(0.0, float(meta.get("divert_estate", 0.0)))
			var npc_acct: String = "npc:" + source_person_id
			var npc_bal: float = maxf(0.0, ledger.balance(npc_acct))
			var move_amt: float = minf(divert_amt, npc_bal) if divert_amt > 0.0 else 0.0
			if move_amt > 0.0:
				swept_to_stash += ledger.transfer(npc_acct, stash_acct, move_amt, "ht_estate_ruin")

	# Step 3: Detach ruined market & prune incident `mk_links` when `detach_market == true`.
	if detach_market and anchored_mid != "":
		_detach_market_and_links(db, anchored_mid)

	var place_rec: Dictionary = db.get_record("places", pl_id)
	place_rec["status"] = ruin_status
	if detach_market:
		place_rec["market"] = false
	db.put("places", place_rec)

	var ruin_entry: Dictionary = {}
	var was_merged: bool = merge_idx >= 0
	if was_merged:
		ruin_entry = ruins[merge_idx] as Dictionary
		ruin_entry["battle_count"] = int(ruin_entry.get("battle_count", 1)) + 1
		ruin_entry["scars"] = int(ruin_entry.get("scars", 1)) + 1
		ruin_entry["salvage_bonus"] = snappedf(minf(0.50, float(ruin_entry.get("salvage_bonus", 0.0)) + 0.10), 0.01)
		ruin_entry["last_year"] = year
		if stash_acct != "":
			ruin_entry["stash_acct"] = stash_acct
		ruins[merge_idx] = ruin_entry
	else:
		# Step 4: Enforce two-tier cap (`<= 64` active map ruins, `<= 128` ledger ruins).
		_enforce_map_ruin_cap(db, ruins, map_cap)
		var title_parts := {
			"kind": norm_kind,
			"place_id": pl_id,
			"year": year,
		}
		if source_sect_id != "":
			title_parts["sect_id"] = source_sect_id
		if source_person_id != "":
			title_parts["person_id"] = source_person_id

		ruin_entry = {
			"id": ruin_id,
			"place_id": pl_id,
			"kind": norm_kind,
			"status": ruin_status,
			"year": year,
			"last_year": year,
			"battle_count": 1,
			"scars": 1,
			"salvage_bonus": 0.0,
			"source_sect_id": source_sect_id,
			"source_person_id": source_person_id,
			"stash_acct": stash_acct,
			"salvage_eligible": true,
			"delve_count": 0,
			"title_parts": title_parts,
			"map_active": true,
			"market_detached": detach_market,
		}
		ruins.append(ruin_entry)
		_enforce_ledger_ruin_cap(db, ruins, ledger_cap, ledger)
	rec["ruins"] = ruins

	# Record `sect_shattered` shift in `great_powers.history` on Great Sect collapse/shatter.
	var gp_ev_id: String = ""
	if is_sect_collapse and source_sect_id != "":
		var gp: Dictionary = rec["great_powers"] as Dictionary
		var hist: Array = gp["history"] as Array
		var was_t6_shatter: bool = _is_in_ranked(Array(gp.get("ranked", [])), source_sect_id)
		var was_heg_shatter: bool = str(gp.get("hegemon_id", "")) == source_sect_id
		hist.append({
			"year": year,
			"kind": "sect_shattered",
			"sect_id": source_sect_id,
			"prev_sect_id": conqueror_id,
			"rank": 0,
		})
		if hist.size() > GREAT_POWER_HISTORY_CAP:
			hist = hist.slice(hist.size() - GREAT_POWER_HISTORY_CAP)
		gp["history"] = hist
		rec["great_powers"] = gp
		gp_ev_id = _emit_great_power_shift_event(
			db, year, season_i, "sect_shattered", source_sect_id, conqueror_id, 0, was_t6_shatter, false, was_heg_shatter
		)

	db.put("world", rec)

	var prose_kind: String = (
		"fallen_great_sect"
		if is_sect_collapse
		else ("hoa_than_fall" if norm_kind == "ht_fall" else "mega_battle")
	)
	var prose_slots := {
		"kind": prose_kind,
		"place_id": pl_id,
	}
	var ev_people: Array = []
	var ev_sects: Array = []
	if source_sect_id != "":
		prose_slots["sect_id"] = source_sect_id
		ev_sects.append(source_sect_id)
	if source_person_id != "":
		prose_slots["actor_id"] = source_person_id
		ev_people.append(source_person_id)
		db.set_person_flag_raw(source_person_id, "has_ledger_or_biography_milestone", true)

	var eid: String = db.log_event_owned(
		year,
		season_i,
		"ruin_formed",
		"",
		ev_people,
		[pl_id],
		ev_sects,
		{
			"news": true,
			"newsworthy": true,
			"chronicle": true,
			"ruin_id": ruin_id,
			"ruin_kind": norm_kind,
			"status": ruin_status,
			"place_id": pl_id,
			"sect_id": source_sect_id,
			"person_id": source_person_id,
			"market_detached": detach_market,
			"deepened": was_merged,
			"battle_count": int(ruin_entry.get("battle_count", 1)),
			"scars": int(ruin_entry.get("scars", 1)),
			"prose": {
				"comp_id": "ruin_formed",
				"slots": prose_slots,
			},
		}
	)

	return {
		"ok": true,
		"merged": was_merged,
		"deepened": was_merged,
		"ruin": ruin_entry.duplicate(true),
		"status": ruin_status,
		"market_detached": detach_market,
		"swept_to_conqueror": swept_to_conq,
		"swept_to_stash": swept_to_stash,
		"swept_to_pool": swept_to_pool,
		"burned": burned_amt,
		"event_id": eid,
		"gp_event_id": gp_ev_id,
	}


## Formula D conserved Ruin Delve payout (`#52` Rule 9 & Formula D):
## 1. Draws first from `stash:ruin:<id>` via `MoneyLedger.transfer(..., "ruin_delve")` (cap `2500.0`).
## 2. If remainder `> 0` and `salvage_eligible == true`, draws strictly above `pool_reserve_floor` from
##    the enclosing active market's `pool:` via `MoneyLedger.transfer_above_floor(..., "ruin_delve_salvage")`
##    (cap `300.0`).
## ZERO spirit stones minted (`|gap| == 0.0`).
static func resolve_ruin_delve(
	db: WorldDB,
	ruin_id: String,
	person_id: String,
	money: Variant,
	season_abs: int,
	gd: GameData = null,
	req_override: float = -1.0
) -> Dictionary:
	if db == null or ruin_id.strip_edges() == "" or person_id.strip_edges() == "":
		return {"ok": false, "reason": "invalid_args", "total_paid": 0.0, "minted": 0.0}

	var rec: Dictionary = WorldLedgers.ensure(db)
	var ruins: Array = rec["ruins"] as Array
	var target_idx: int = -1
	var clean_rid: String = ruin_id.strip_edges()
	for i in ruins.size():
		if ruins[i] is Dictionary:
			var r: Dictionary = ruins[i] as Dictionary
			if str(r.get("id", "")) == clean_rid:
				target_idx = i
				break
	if target_idx < 0:
		# Fallback lookup by `place_id`: prioritize active (`map_active == true`) with non-empty stash,
		# then newest active ruin, then archived with non-empty stash, then newest archived ruin.
		var best_tier: int = -1
		var best_year: int = -99999999
		var best_id: String = ""
		for i in ruins.size():
			if not (ruins[i] is Dictionary):
				continue
			var r_fb: Dictionary = ruins[i] as Dictionary
			if str(r_fb.get("place_id", "")) != clean_rid:
				continue
			var is_act: bool = bool(r_fb.get("map_active", true))
			var st_acct_fb: String = str(r_fb.get("stash_acct", "")).strip_edges()
			var has_stash: bool = false
			if st_acct_fb != "":
				var srec_fb: Dictionary = db.peek_record(MoneyLedger.TABLE, st_acct_fb)
				has_stash = float(srec_fb.get("balance", 0.0)) > 1e-6
			var tier_v: int = (3 if has_stash else 2) if is_act else (1 if has_stash else 0)
			var yr_v: int = int(r_fb.get("year", 0))
			var id_v: String = str(r_fb.get("id", ""))
			if (
				tier_v > best_tier
				or (tier_v == best_tier and (yr_v > best_year or (yr_v == best_year and id_v > best_id)))
			):
				best_tier = tier_v
				best_year = yr_v
				best_id = id_v
				target_idx = i
	if target_idx < 0:
		return {"ok": false, "reason": "ruin_not_found", "total_paid": 0.0, "minted": 0.0}

	var u: Dictionary = ruins[target_idx] as Dictionary
	var clean_pid: String = person_id.strip_edges()
	var actor_acct: String = ""
	if clean_pid == MoneyLedger.PLAYER:
		actor_acct = MoneyLedger.PLAYER
	else:
		var p_rec: Dictionary = db.peek_record("people", clean_pid)
		if p_rec.is_empty() or not bool(p_rec.get("alive", false)):
			return {"ok": false, "reason": "invalid_actor", "total_paid": 0.0, "minted": 0.0}
		actor_acct = MoneyLedger.PLAYER if bool(p_rec.get("is_player", false)) else ("npc:" + clean_pid)

	var cfg: Dictionary = config(gd)
	var delve_cap: float = maxf(0.0, float(cfg.get("ruin_delve_cap", 2500.0)))
	var salvage_bonus: float = clampf(float(u.get("salvage_bonus", 0.0)), 0.0, 0.50)
	var salvage_cap: float = maxf(0.0, float(cfg.get("ruin_pool_salvage_cap", 300.0))) * (1.0 + salvage_bonus)
	var req_amt: float
	if req_override >= 0.0 and is_finite(req_override):
		req_amt = req_override
	else:
		var h: int = int(RngUtils.stable_hash("ruin_delve:%s:%s:%d" % [str(u["id"]), clean_pid, season_abs]) % 1000)
		req_amt = 150.0 + (float(h) / 999.0) * minf(delve_cap - 150.0, 750.0)
	var capped_req: float = minf(maxf(0.0, req_amt), delve_cap)

	var ledger: MoneyLedger = null
	if money is MoneyLedger:
		ledger = money as MoneyLedger
	elif db.count(WorldEconomy.TABLE) > 0 or db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS):
		ledger = MoneyLedger.new(db)

	var from_stash: float = 0.0
	var from_pool: float = 0.0
	if ledger != null and capped_req > 0.0:
		var stash_acct: String = str(u.get("stash_acct", "")).strip_edges()
		if stash_acct != "" and db.has_record(MoneyLedger.TABLE, stash_acct):
			from_stash = ledger.transfer(stash_acct, actor_acct, capped_req, "ruin_delve")
		var rem: float = maxf(0.0, capped_req - from_stash)
		if rem > 0.0 and bool(u.get("salvage_eligible", false)):
			var s_enc: String = MoneyLedger.market_sect_of(db, str(u.get("place_id", "")))
			if s_enc == "" or not db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id(s_enc)):
				s_enc = _nearest_active_market_sect(db, str(u.get("place_id", "")), "", _active_market_records(db))
			if s_enc != "":
				var floor_bal: float = MoneyLedger.pool_reserve_floor_of(db, s_enc)
				from_pool = ledger.transfer_above_floor(
					"pool:" + s_enc,
					actor_acct,
					minf(rem, salvage_cap),
					floor_bal,
					"ruin_delve_salvage"
				)

	u["delve_count"] = int(u.get("delve_count", 0)) + 1
	ruins[target_idx] = u
	rec["ruins"] = ruins
	db.put("world", rec)

	return {
		"ok": true,
		"ruin_id": str(u["id"]),
		"from_stash": from_stash,
		"from_pool": from_pool,
		"total_paid": from_stash + from_pool,
		"minted": 0.0,
		"delve_count": int(u["delve_count"]),
	}


## Formula F deterministic 5-year downsampling on [param series] (`annual_series`):
## retains the most recent [param recent_annual] (`200`) years at 1-year granularity, folding older
## 5-year spans into 1 bucket (preserving exact `min()` on `commons_min_cover`), and keeping total
## points `<= max_points` (`250`).
static func downsample_annual_series(
	series: Dictionary, recent_annual: int = 200, max_points: int = 250
) -> void:
	var yrs: Array = series["years"] as Array
	var res_arr: Array = series["resolution_years"] as Array
	while res_arr.size() < yrs.size():
		res_arr.append(1)

	# 1. Fold oldest consecutive 5 single-year rows ahead of the recent `recent_annual` window.
	while true:
		var annual_indices: Array[int] = []
		for i in res_arr.size():
			if int(res_arr[i]) == 1:
				annual_indices.append(i)
		if annual_indices.size() < recent_annual + 5:
			break
		var start_idx: int = annual_indices[0]
		if start_idx + 4 >= yrs.size():
			break
		var all_one: bool = true
		for k in 5:
			if int(res_arr[start_idx + k]) != 1:
				all_one = false
				break
		if not all_one:
			break
		_fold_series_slice(series, start_idx, 5)

	# 2. Secondary hard ceiling (`<= max_points`, e.g., 500y+ soaks): fold oldest pair of downsampled
	#    buckets while strictly preserving `min()` on `commons_min_cover`.
	while (series["years"] as Array).size() > max_points:
		var n: int = (series["years"] as Array).size()
		if n < 2:
			break
		var folded_annual: bool = false
		for i in range(0, n - 4):
			if (
				int(res_arr[i]) == 1
				and int(res_arr[i + 1]) == 1
				and int(res_arr[i + 2]) == 1
				and int(res_arr[i + 3]) == 1
				and int(res_arr[i + 4]) == 1
			):
				_fold_series_slice(series, i, 5)
				folded_annual = true
				break
		if not folded_annual:
			_fold_series_slice(series, 0, 2)


# --- Internal Step & Telemetry Helpers -----------------------------------------------------------


static func _step_dynamic_age(
	db: WorldDB,
	rec: Dictionary,
	snap: Dictionary,
	accum: Dictionary,
	year: int,
	cfg: Dictionary,
	gd: GameData
) -> String:
	var cur_era: String = str(rec.get("active_era_id", "great_compact")).strip_edges()
	var start_yr: int = int(rec.get("active_era_start_year", year))
	var age_years: int = year - start_yr
	var min_y: int = int(cfg.get("era_min_years", 30))
	var max_y: int = int(cfg.get("era_max_years", 75))
	var score_floor: float = float(cfg.get("era_score_floor", 0.45))
	var dyn_eras: Array = rec["dynamic_eras"] as Array

	# Strictly respect `era_min_years` (>= 30y) across ALL presets so `pass_dynamic_eras_cadence`
	# (`short_lt_30y == 0`) holds on 9/9 runs; under turbulent/cataclysmic Storyteller presets,
	# scale opening `great_compact` soft duration cleanly to `30..34y` so chaotic worlds erupt
	# dramatically right at Y1230-1234 without violating the 30y cadence floor.
	var st_rules_era: Dictionary = StorytellerRules.get_rules(db, gd)
	var chaos_idx: float = 0.5 * float(st_rules_era.get("war_mult", 1.0)) + 0.5 * float(st_rules_era.get("crisis_freq_mult", 1.0))
	var chaotic_opening: bool = (cur_era == "great_compact" and dyn_eras.size() <= 1 and chaos_idx >= 1.25)

	if age_years < min_y:
		return ""
	var prev_closed: String = ""
	for idx in range(dyn_eras.size() - 1, -1, -1):
		if dyn_eras[idx] is Dictionary:
			var de: Dictionary = dyn_eras[idx] as Dictionary
			if int(de.get("end_year", -1)) >= 0:
				prev_closed = str(de.get("archetype_id", "")).strip_edges()
				break

	var gp: Dictionary = rec["great_powers"] as Dictionary
	var cov_val: float = float(accum.get("commons_min_cover", -1.0))
	if cov_val < 0.0 or not is_finite(cov_val):
		cov_val = float(snap.get("live_commons_min_cover", 2.0))
	var seed_str: String = str(snap.get("seed_str", "0"))
	var recent_wars_5y: int = _count_recent_wars(Array(rec.get("wars", [])), year, 5)
	var ruins_arr: Array = rec["ruins"] as Array
	# Deterministic Continental Spirit Tide & seed-sensitive macro catalyst (ZERO session.rng draws):
	# varies opening trajectory across seeds and models multi-decade Heaven-Earth Qi ebb & surge.
	var qi_phase: float = float(RngUtils.stable_hash("qi_tide_phase:" + seed_str) % 360) * PI / 180.0
	var qi_wave: float = sin(2.0 * PI * float(year - 1200) / 92.0 + qi_phase)
	var qi_tide_ebb: float = maxf(0.0, -qi_wave) * 0.45
	var qi_tide_surge: float = maxf(0.0, qi_wave) * 0.34
	var epoch_bucket: int = int(floorf(float(maxi(0, year - 1200)) / 36.0))
	var telemetry := {
		"active_wars": int(snap["active_wars"]),
		"recent_wars_5y": recent_wars_5y,
		"deaths_viol_4s": int(accum.get("deaths_viol", 0)),
		"hegemony_ratio": float(gp.get("hegemony_ratio", 1.0)),
		"living_ht": int((snap["realm_counts"] as Array)[4]),
		"living_na": int((snap["realm_counts"] as Array)[3]),
		"high_bt_4s": int(accum.get("high_bt_4s", 0)),
		"gdp_turnover": float(accum.get("gdp_turnover", 0.0)),
		"auction_vol": float(accum.get("auction_vol", 0.0)),
		"active_crises": int(snap["active_crises"]),
		"collapsing_sects": int(snap["collapsing_sects"]),
		"recent_ruins_10y": _count_recent_ruins(ruins_arr, year, 10),
		"total_ruins": ruins_arr.size(),
		"demon_war_share": float(snap["demon_war_share"]),
		"avg_qi_ratio": float(snap["avg_qi_ratio"]),
		"avg_price_idx": float(snap["avg_price_idx"]),
		"pact_count": int(snap["pact_count"]),
		"commons_min_cover": cov_val,
		"qi_tide_ebb": qi_tide_ebb,
		"qi_tide_surge": qi_tide_surge,
		"world_seed": seed_str,
		"epoch_bucket": epoch_bucket,
		"cur_era_id": cur_era,
		"storyteller_rules": st_rules_era,
	}

	var scores: Dictionary = evaluate_era_scores(telemetry, prev_closed, gd)
	# Stronger recency-weighted history decay across the last 3 closed eras + occurrence-count
	# damping so `400y` runs and extreme presets cannot loop the same 2–4 eras back-to-back.
	var recent_pen: float = clampf(float(cfg.get("era_recent_penalty", 0.85)), 0.50, 1.0)
	var closed_seq: Array[String] = []
	var occ_counts: Dictionary = {}
	for raw_re in dyn_eras:
		if raw_re is Dictionary:
			var rd: Dictionary = raw_re as Dictionary
			var re_end: int = int(rd.get("end_year", -1))
			if re_end >= 0:
				var raid: String = str(rd.get("archetype_id", ""))
				if raid != "":
					closed_seq.append(raid)
					occ_counts[raid] = int(occ_counts.get(raid, 0)) + 1
	var rec_mult_by_aid: Dictionary = {}
	var n_cl: int = closed_seq.size()
	if n_cl >= 2:
		rec_mult_by_aid[closed_seq[n_cl - 2]] = minf(recent_pen, 0.72)
	if n_cl >= 3:
		var aid_3: String = closed_seq[n_cl - 3]
		rec_mult_by_aid[aid_3] = minf(float(rec_mult_by_aid.get(aid_3, 1.0)), minf(recent_pen, 0.82))
	if n_cl >= 4:
		var aid_4: String = closed_seq[n_cl - 4]
		rec_mult_by_aid[aid_4] = minf(float(rec_mult_by_aid.get(aid_4, 1.0)), 0.90)
	var best_aid: String = ""
	var best_score: float = -INF
	var best_tie: int = 0
	for aid in ARCHETYPE_IDS:
		if aid == cur_era:
			continue
		var sc: float = float(scores.get(aid, 0.0))
		if rec_mult_by_aid.has(aid) and aid != prev_closed:
			sc *= float(rec_mult_by_aid[aid])
		var occ_n: int = int(occ_counts.get(aid, 0))
		if occ_n > 0:
			sc *= pow(0.84, float(occ_n))
		var tie_h: int = int(RngUtils.stable_hash("era_tie:%s:%d:%s" % [seed_str, year, aid]) & 0x7FFFFFFFFFFFFFFF)
		if best_aid == "" or sc > best_score + 1e-6 or (absf(sc - best_score) <= 1e-6 and tie_h > best_tie):
			best_aid = aid
			best_score = sc
			best_tie = tie_h

	if best_aid == "":
		return ""

	var trigger_reason: String = ""
	if age_years >= max_y:
		trigger_reason = "forced_max_years"
	else:
		var cur_score: float = float(scores.get(cur_era, 0.0))
		var eff_soft_y: int = era_soft_duration_for_seed(seed_str, start_yr, cur_era, gd)
		if chaotic_opening:
			var chaos_span: int = 7 if chaos_idx >= 1.80 else 7
			var chaos_off: int = int(RngUtils.stable_hash("era_chaos_open:%s:%s" % [seed_str, str(st_rules_era.get("preset", ""))]) % chaos_span)
			eff_soft_y = clampi(min_y + 2 + chaos_off, min_y + 2, min_y + 8)
		var fatigue_max: float = clampf(float(cfg.get("era_fatigue_max", 0.38)), 0.0, 0.70)
		var fatigue_t: float = clampf(float(age_years - eff_soft_y) / float(maxi(1, max_y - eff_soft_y)), 0.0, 1.0)
		var eff_cur_score: float = cur_score * (1.0 - fatigue_max * fatigue_t)
		if chaotic_opening:
			eff_cur_score *= 0.55
		# Progressive late-era fatigue past `42` years (`168` seasons): `-0.08/yr` smooth penalty
		# so NO era (even during `cataclysmic_chaos`) can stall 60+ years without shifting post-1350.
		var late_fat_start: int = maxi(min_y, int(cfg.get("era_late_fatigue_start_years", 42)))
		var late_fat_rate: float = maxf(0.0, float(cfg.get("era_late_fatigue_per_year", 0.08)))
		if age_years > late_fat_start and late_fat_rate > 0.0:
			eff_cur_score = maxf(0.0, eff_cur_score - late_fat_rate * float(age_years - late_fat_start))
		var margin: float = era_transition_margin(age_years, gd, eff_soft_y)
		var early_inertia: float = (
			0.65 * float(eff_soft_y - age_years) / 10.0 if age_years < eff_soft_y else 0.0
		)
		if best_score >= maxf(score_floor, eff_cur_score + margin + early_inertia):
			trigger_reason = "telemetry_shift"

	if trigger_reason == "":
		return ""

	# Close currently open dynamic era.
	for idx in range(dyn_eras.size() - 1, -1, -1):
		if dyn_eras[idx] is Dictionary and int((dyn_eras[idx] as Dictionary).get("end_year", -1)) < 0:
			(dyn_eras[idx] as Dictionary)["end_year"] = year
			break

	var prior_ord: int = 0
	for raw_e in dyn_eras:
		if raw_e is Dictionary and str((raw_e as Dictionary).get("archetype_id", "")) == best_aid:
			prior_ord += 1
	var ordinal: int = prior_ord + 1

	dyn_eras.append({
		"id": "dyn_era_%d_%s" % [year, best_aid],
		"archetype_id": best_aid,
		"ordinal": ordinal,
		"start_year": year,
		"end_year": -1,
		"trigger_reason": trigger_reason,
	})
	rec["dynamic_eras"] = dyn_eras
	rec["active_era_id"] = best_aid
	rec["active_era_start_year"] = year

	return db.log_event_owned(
		year,
		0,
		"dynamic_era_shift",
		"",
		[],
		[],
		[],
		{
			"news": true,
			"newsworthy": true,
			"chronicle": true,
			"era_id": best_aid,
			"prev_era_id": cur_era,
			"ordinal": ordinal,
			"trigger_reason": trigger_reason,
			"prose": {
				"comp_id": "dynamic_era_shift",
				"slots": {
					"archetype": best_aid,
					"era_id": best_aid,
					"prev_era_id": cur_era,
					"ordinal": ordinal,
				},
			},
		}
	)


static func _step_great_powers(
	db: WorldDB,
	rec: Dictionary,
	snap: Dictionary,
	year: int,
	money: Variant,
	cfg: Dictionary,
	gd: GameData
) -> Dictionary:
	var out_events: Array = []
	var gp: Dictionary = rec["great_powers"] as Dictionary
	var prev_ranked: Array = Array(gp.get("ranked", []))
	var prev_hegemon: String = str(gp.get("hegemon_id", ""))
	var prev_rank1: String = str(gp.get("rank1_id", "")).strip_edges()
	if prev_rank1 == "" and not prev_ranked.is_empty() and prev_ranked[0] is Dictionary:
		prev_rank1 = str((prev_ranked[0] as Dictionary).get("sect_id", "")).strip_edges()
	var prev_rank1_tenure: int = maxi(0, int(gp.get("rank1_tenure_years", 0)))
	var prev_rank1_change_season: int = int(gp.get("rank1_change_season", -99999))
	var gp_exit_season: Dictionary = (
		(gp.get("gp_exit_season", {}) as Dictionary).duplicate()
		if gp.get("gp_exit_season") is Dictionary
		else {}
	)
	var cur_abs_season: int = year * 4
	var prev_top6: Dictionary = {}
	for raw_r in prev_ranked:
		if raw_r is Dictionary:
			var rsid: String = str((raw_r as Dictionary).get("sect_id", "")).strip_edges()
			if rsid != "":
				prev_top6[rsid] = int((raw_r as Dictionary).get("rank", 0))

	var streaks: Dictionary = (gp.get("streaks", {}) as Dictionary).duplicate() if gp.get("streaks") is Dictionary else {}
	var history: Array = Array(gp.get("history", [])).duplicate()

	var gp_slots: int = maxi(1, int(cfg.get("great_power_slots", 6)))
	var great_cap: int = maxi(1, int(cfg.get("great_sect_global_cap", 9)))
	var reentry_cd: int = maxi(0, int(cfg.get("gp_reentry_cooldown_seasons", 40)))
	var entry_hyst: float = maxf(0.0, float(cfg.get("gp_entry_hysteresis_margin", 0.12)))
	var prom_ratio: float = float(cfg.get("promote_score_ratio", 0.35))
	var prom_floor: float = float(cfg.get("promote_score_floor", 700.0))
	var prom_min_mems: int = maxi(1, int(cfg.get("promote_min_members", 24)))
	var prom_years: int = maxi(1, int(cfg.get("promote_sustain_years", 3)))
	var prom_sustain_seasons: int = int(cfg.get("promote_sustain_seasons", 8))
	var fast_prom_years: int = mini(prom_years, maxi(1, int(ceilf(float(maxi(1, prom_sustain_seasons)) / 4.0))))
	var prom_rank6_mult: float = maxf(1.0, float(cfg.get("promote_rank6_beat_mult", 1.10)))
	var prom_grace_seasons: int = maxi(0, int(cfg.get("promotion_shatter_grace_seasons", 40)))
	var dem_ratio: float = float(cfg.get("demote_score_ratio", 0.45))
	var dem_min_mems: int = maxi(1, int(cfg.get("demote_min_members", 45)))
	var dem_years: int = maxi(1, int(cfg.get("demote_sustain_years", 5)))
	var heg_thresh: float = float(cfg.get("hegemony_ratio_threshold", 1.50))

	var scored: Dictionary = _score_all_active_sects(db, snap, rec, year, cfg, gd)
	var pre_greats: Array = scored["greats"] as Array
	var pre_minors: Array = scored["minors"] as Array
	var pre_ranked: Array = _build_top_ranked(pre_greats, gp_slots)
	var lowest_gp_score: float = (
		float((pre_ranked[-1] as Dictionary)["power_score"])
		if pre_ranked.size() >= gp_slots
		else (float((pre_ranked[-1] as Dictionary)["power_score"]) if not pre_ranked.is_empty() else 0.0)
	)
	var prom_thresh: float = maxf(prom_floor, prom_ratio * (lowest_gp_score if pre_ranked.size() >= gp_slots else 0.0))
	var dem_thresh: float = dem_ratio * lowest_gp_score
	var active_great_count: int = pre_greats.size()
	var high_elders_by_sect: Dictionary = snap["high_elders_by_sect"] as Dictionary
	var regions_held: Dictionary = (snap["regions_held"] as Dictionary).duplicate()
	var people_tbl: Dictionary = db.table_view("people")
	var sects_tbl: Dictionary = db.table_view("sects")
	var changed_membership: bool = false
	var pending_shift_events: Array = []

	# 2a. Minor-to-Great Sect promotion streaks (respecting global cap <= 9 & minimum active members >= 24).
	# Collect only sects reaching promotion threshold and sort that tiny subset (0-2 sects)
	# by sect_id instead of sorting all ~70 minor sects every Spring.
	var recent_gp_fall: bool = _has_recent_gp_fall_or_demote(history, year, 25)
	var promotable_minors: Array = []
	for m_entry in pre_minors:
		var msid: String = m_entry["sect_id"] as String
		var srec_v: Variant = sects_tbl.get(msid, null)
		if not (srec_v is Dictionary):
			continue
		var srec: Dictionary = srec_v as Dictionary
		var score_m: float = float(m_entry["power_score"])
		var mems_m: int = int(m_entry.get("members", 0))
		var qualified_m: bool = false
		var req_prom_years: int = prom_years
		if score_m >= prom_floor and mems_m >= prom_min_mems:
			var lid_v: Variant = srec.get("leader_id", "")
			var lid: String = lid_v as String if lid_v is String else ""
			if lid != "":
				var lrec_v: Variant = people_tbl.get(lid, null)
				if lrec_v is Dictionary:
					var lrec: Dictionary = lrec_v as Dictionary
					if lrec.get("alive") == true:
						var l_rl: int = int(lrec.get("realm_index", 0))
						var has_open_gp_slot: bool = active_great_count < gp_slots
						var gp_vacancy: bool = has_open_gp_slot or (recent_gp_fall and active_great_count < great_cap)
						var beats_rank6: bool = lowest_gp_score > 0.0 and score_m >= lowest_gp_score * prom_rank6_mult
						var lstate_m: String = str(srec.get("loyalty_state", "")).strip_edges().to_lower()
						var not_loyal_vassal: bool = lstate_m != "loyal"
						var is_splinter: bool = (
							str(srec.get("schism_parent_id", "")).strip_edges() != ""
							or str(srec.get("origin", "")).strip_edges().to_lower() == "schism"
						)
						var seat_ok: bool = _minor_seat_eligible_for_promotion(db, srec)
						if gp_vacancy or is_splinter:
							req_prom_years = fast_prom_years
						if l_rl >= 3:
							var l_is_ht: bool = l_rl >= 4
							var eff_prom_thresh: float = prom_floor if (l_is_ht or gp_vacancy or is_splinter) else prom_thresh
							if score_m >= eff_prom_thresh:
								if seat_ok or (not_loyal_vassal and (gp_vacancy or beats_rank6 or l_is_ht or is_splinter)):
									qualified_m = true
						elif l_rl >= 2:
							var eff_kd_thresh: float = prom_floor if (gp_vacancy or is_splinter) else maxf(prom_floor, prom_thresh)
							if (seat_ok or (not_loyal_vassal and (gp_vacancy or beats_rank6 or is_splinter))) and score_m >= eff_kd_thresh:
								qualified_m = true
		if qualified_m:
			var prev_st_v: Variant = streaks.get(msid, null)
			var prev_p: int = int((prev_st_v as Dictionary).get("promote", 0)) if prev_st_v is Dictionary else 0
			var next_p: int = mini(req_prom_years, prev_p + 1)
			if next_p >= req_prom_years and active_great_count < great_cap:
				promotable_minors.append(msid)
			else:
				streaks[msid] = {"promote": next_p, "demote": 0}
		elif streaks.has(msid):
			streaks.erase(msid)
	if not promotable_minors.is_empty():
		promotable_minors.sort()
		for msid_v in promotable_minors:
			var msid: String = msid_v as String
			if active_great_count < great_cap:
				_promote_minor_to_great_sect(db, msid, regions_held, year, gd)
				streaks.erase(msid)
				active_great_count += 1
				changed_membership = true
				history.append({
					"year": year,
					"kind": "sect_promoted",
					"sect_id": msid,
					"prev_sect_id": "",
					"rank": 0,
				})
				pending_shift_events.append({"kind": "sect_promoted", "sect_id": msid, "prev_sect_id": ""})
			else:
				streaks[msid] = {"promote": prom_years, "demote": 0}

	# 2b. Great Sect demotion streaks (never demote last remaining Great Sect; respect post-promotion grace).
	var demotable_greats: Array = []
	for g_entry in pre_greats:
		var gsid: String = g_entry["sect_id"] as String
		var score_g: float = float(g_entry["power_score"])
		var n_high_elders: int = int(high_elders_by_sect.get(gsid, 0))
		var n_regs_g: int = int(g_entry.get("regions", 0))
		var n_mems_g: int = int(g_entry.get("members", 0))
		var gsrec_v: Variant = sects_tbl.get(gsid, null)
		var prom_abs_g: int = -1
		if gsrec_v is Dictionary:
			var gsd: Dictionary = gsrec_v as Dictionary
			if gsd.has("promoted_abs_season"):
				prom_abs_g = int(gsd.get("promoted_abs_season", -1))
			elif gsd.has("promoted_year"):
				prom_abs_g = int(gsd.get("promoted_year", -1)) * 4
		var in_prom_grace: bool = prom_abs_g >= 0 and (cur_abs_season - prom_abs_g) < prom_grace_seasons
		var weak_for_demote: bool = (
			not in_prom_grace
			and active_great_count > 1
			and lowest_gp_score > 0.0
			and score_g < dem_thresh
			and (
				n_high_elders == 0
				or n_regs_g == 0
				or (n_mems_g < dem_min_mems and n_high_elders <= 1)
				or (n_regs_g <= 1 and score_g < dem_thresh * 0.80)
			)
		)
		if weak_for_demote:
			var prev_g_v: Variant = streaks.get(gsid, null)
			var prev_d: int = int((prev_g_v as Dictionary).get("demote", 0)) if prev_g_v is Dictionary else 0
			var next_d: int = prev_d + 1
			if next_d >= dem_years and active_great_count > 1:
				demotable_greats.append(gsid)
			else:
				streaks[gsid] = {"promote": 0, "demote": next_d}
		elif streaks.has(gsid):
			streaks.erase(gsid)
	if not demotable_greats.is_empty():
		demotable_greats.sort()
		for gsid_v in demotable_greats:
			var gsid: String = gsid_v as String
			if active_great_count > 1:
				var new_lord: String = _demote_great_to_minor_sect(db, gsid, year, money, cfg, gd)
				streaks.erase(gsid)
				active_great_count -= 1
				changed_membership = true
				history.append({
					"year": year,
					"kind": "sect_demoted",
					"sect_id": gsid,
					"prev_sect_id": new_lord,
					"rank": 0,
				})
				pending_shift_events.append({"kind": "sect_demoted", "sect_id": gsid, "prev_sect_id": new_lord})
			else:
				streaks.erase(gsid)

	# Clean any stale/fallen sect keys out of `streaks`.
	for sk_raw in streaks.keys():
		var sk: String = str(sk_raw)
		var sv: Variant = sects_tbl.get(sk, null)
		if not (sv is Dictionary) or str((sv as Dictionary).get("status", "")) != "active":
			streaks.erase(sk_raw)

	# Re-score after promotions/demotions so `ranked` & `hegemon_id` reflect current Spring state
	# without rescanning the full world people/places tables.
	var final_scored: Dictionary = scored
	if changed_membership:
		var updated_reg: Dictionary = {}
		for raw_r2 in db.table_view("regions").values():
			if raw_r2 is Dictionary:
				var h2_v: Variant = (raw_r2 as Dictionary).get("holder", "")
				var h2: String = h2_v as String if h2_v is String else ""
				if h2 != "":
					updated_reg[h2] = int(updated_reg.get(h2, 0)) + 1
		var updated_vassals: Dictionary = {}
		for raw_s2 in sects_tbl.values():
			if raw_s2 is Dictionary:
				var s2_d: Dictionary = raw_s2 as Dictionary
				if s2_d.get("status") == "active" and s2_d.get("kind") == "minor" and s2_d.get("loyalty_state") == "loyal":
					var lid2: String = str(s2_d.get("lord_id", "")).strip_edges()
					if lid2 != "":
						if not updated_vassals.has(lid2):
							updated_vassals[lid2] = []
						(updated_vassals[lid2] as Array).append(str(s2_d.get("id", "")))
		snap["regions_held"] = updated_reg
		snap["loyal_vassals"] = updated_vassals
		final_scored = _score_all_active_sects(db, snap, rec, year, cfg, gd)
	var ranked: Array = _build_top_ranked_with_hysteresis(
		final_scored["greats"] as Array, gp_slots, prev_top6, gp_exit_season, cur_abs_season, reentry_cd, entry_hyst
	)
	var new_top6: Dictionary = {}
	for entry_v in ranked:
		var ed_t: Dictionary = entry_v as Dictionary
		new_top6[str(ed_t["sect_id"])] = int(ed_t["rank"])
	var s1: float = float((ranked[0] as Dictionary)["power_score"]) if ranked.size() >= 1 else 0.0
	var s2: float = float((ranked[1] as Dictionary)["power_score"]) if ranked.size() >= 2 else 0.0
	var ratio: float = s1 / maxf(s2, 1.0) if ranked.size() >= 2 else 1.0
	var new_hegemon: String = (
		str((ranked[0] as Dictionary)["sect_id"]) if (ranked.size() >= 2 and ratio > heg_thresh) else ""
	)
	var raw_rank1: String = str((ranked[0] as Dictionary)["sect_id"]) if ranked.size() >= 1 else ""
	var new_rank1: String = raw_rank1
	var rank1_changed: bool = false
	if prev_rank1 != "" and raw_rank1 != "" and raw_rank1 != prev_rank1:
		var prev_r1_score: float = -1.0
		for entry_r1 in final_scored["greats"] as Array:
			if str((entry_r1 as Dictionary)["sect_id"]) == prev_rank1:
				prev_r1_score = float((entry_r1 as Dictionary)["power_score"])
				break
		var old_r1_gone: bool = prev_r1_score < 0.0
		var cleared_r1_cd: bool = (cur_abs_season - prev_rank1_change_season) >= reentry_cd
		if old_r1_gone or (cleared_r1_cd and s1 >= prev_r1_score * 1.03):
			rank1_changed = true
			new_rank1 = raw_rank1
		else:
			# Mild rank-1 hysteresis prevents year-to-year flapping at #1.
			new_rank1 = prev_rank1
	var new_rank1_tenure: int = 0
	var new_rank1_change_season: int = prev_rank1_change_season
	var prev_overext_tenure: int = maxi(0, int(gp.get("overext_tenure_years", 0)))
	var total_regions_now: int = maxi(1, db.count("regions"))
	var r1_regions_now: int = int((ranked[0] as Dictionary).get("regions", 0)) if not ranked.is_empty() else 0
	var r1_share_now: float = float(r1_regions_now) / float(total_regions_now)
	var ho_cfg: Dictionary = hegemon_overextension_config(gd)
	var overext_now: bool = (
		ratio >= float(ho_cfg.get("ratio_threshold", 2.0))
		or r1_share_now > float(ho_cfg.get("region_share_threshold", 0.45))
	)
	var new_overext_tenure: int = 0
	if new_rank1 != "":
		if rank1_changed:
			new_rank1_tenure = 0
			new_rank1_change_season = cur_abs_season
			new_overext_tenure = 1 if overext_now else 0
		elif new_rank1 == prev_rank1:
			new_rank1_tenure = prev_rank1_tenure + 1
			new_overext_tenure = (prev_overext_tenure + 1) if overext_now else maxi(0, prev_overext_tenure - 1)

	# Emit deferred `sect_promoted` / `sect_demoted` events with exact `was_top6`, `is_top6`, `is_hegemon_change`.
	for pse_v in pending_shift_events:
		var pse: Dictionary = pse_v as Dictionary
		var pkind: String = str(pse["kind"])
		var psid_e: String = str(pse["sect_id"])
		var prev_e: String = str(pse["prev_sect_id"])
		var was_t6: bool = prev_top6.has(psid_e)
		var is_t6: bool = new_top6.has(psid_e)
		var rank_e: int = int(new_top6.get(psid_e, 0))
		var is_heg_e: bool = (
			pkind == "sect_demoted"
			and ((prev_hegemon != "" and psid_e == prev_hegemon) or (prev_rank1 != "" and psid_e == prev_rank1))
		)
		var se_id: String = _emit_great_power_shift_event(
			db, year, 0, pkind, psid_e, prev_e, rank_e, was_t6, is_t6, is_heg_e
		)
		if se_id != "":
			out_events.append(se_id)

	# Emit `hegemon_change` and `top6_enter` / `top6_exit` shifts (only after initial ranking exists).
	if not prev_top6.is_empty():
		var heg_shifted: bool = (new_hegemon != "" and new_hegemon != prev_hegemon) or rank1_changed
		if heg_shifted:
			var heg_winner: String = new_hegemon if (new_hegemon != "" and new_hegemon != prev_hegemon) else new_rank1
			var heg_prev: String = prev_hegemon if prev_hegemon != "" else prev_rank1
			if heg_winner != "" and heg_winner != heg_prev:
				history.append({
					"year": year,
					"kind": "hegemon_change",
					"sect_id": heg_winner,
					"prev_sect_id": heg_prev,
					"rank": 1,
				})
				var heid: String = _emit_great_power_shift_event(
					db, year, 0, "hegemon_change", heg_winner, heg_prev, 1, prev_top6.has(heg_winner), true, true
				)
				if heid != "":
					out_events.append(heid)

		for entry_v in ranked:
			var ed: Dictionary = entry_v as Dictionary
			var esid: String = str(ed["sect_id"])
			var erank: int = int(ed["rank"])
			if not prev_top6.has(esid):
				history.append({
					"year": year,
					"kind": "top6_enter",
					"sect_id": esid,
					"prev_sect_id": "",
					"rank": erank,
				})
				var eeid: String = _emit_great_power_shift_event(
					db, year, 0, "top6_enter", esid, "", erank, false, true, false
				)
				if eeid != "":
					out_events.append(eeid)

		var prev_keys: Array = prev_top6.keys()
		prev_keys.sort()
		for psid_v in prev_keys:
			var psid: String = str(psid_v)
			if not new_top6.has(psid):
				gp_exit_season[psid] = cur_abs_season
				history.append({
					"year": year,
					"kind": "top6_exit",
					"sect_id": psid,
					"prev_sect_id": "",
					"rank": int(prev_top6[psid]),
				})
				var ex_eid: String = _emit_great_power_shift_event(
					db, year, 0, "top6_exit", psid, "", int(prev_top6[psid]), true, false, false
				)
				if ex_eid != "":
					out_events.append(ex_eid)

	if history.size() > GREAT_POWER_HISTORY_CAP:
		history = history.slice(history.size() - GREAT_POWER_HISTORY_CAP)

	gp["ranked"] = ranked
	gp["streaks"] = streaks
	gp["hegemon_id"] = new_hegemon
	gp["hegemony_ratio"] = snappedf(ratio, 0.0001)
	gp["rank1_id"] = new_rank1
	gp["rank1_tenure_years"] = new_rank1_tenure
	gp["rank1_change_season"] = new_rank1_change_season
	gp["overext_tenure_years"] = new_overext_tenure
	gp["rank1_regions"] = r1_regions_now
	gp["rank1_region_share"] = snappedf(r1_share_now, 0.0001)
	gp["total_regions"] = total_regions_now
	gp["gp_exit_season"] = gp_exit_season
	gp["history"] = history
	rec["great_powers"] = gp
	return {"events": out_events, "all_scored": final_scored["all_scored"] as Array}


static func _has_recent_gp_fall_or_demote(history: Array, year: int, window_years: int = 25) -> bool:
	for idx in range(history.size() - 1, -1, -1):
		var hv: Variant = history[idx]
		if not (hv is Dictionary):
			continue
		var hd: Dictionary = hv as Dictionary
		var hy: int = int(hd.get("year", -99999))
		if year - hy > window_years:
			break
		var hk: String = str(hd.get("kind", "")).strip_edges()
		if hk == "sect_shattered" or hk == "sect_demoted" or hk == "sect_schism":
			return true
	return false


static func _minor_seat_eligible_for_promotion(db: WorldDB, srec: Dictionary) -> bool:
	var lstate: String = str(srec.get("loyalty_state", "")).strip_edges().to_lower()
	var lord_id: String = str(srec.get("lord_id", "")).strip_edges()
	if lstate == "independent" or lord_id == "":
		return true
	if float(srec.get("loyalty", 60.0)) < 30.0:
		return true
	var lord: Dictionary = db.peek_record("sects", lord_id)
	if lord.is_empty() or str(lord.get("status", "")) != "active":
		return true
	var lord_st: String = str(lord.get("state", "steady")).strip_edges().to_lower()
	return lord_st == "strained" or lord_st == "collapsing" or lord_st == "fallen"


static func _promote_minor_to_great_sect(
	db: WorldDB, sid: String, regions_held: Dictionary, year: int = 1200, gd: GameData = null
) -> void:
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty():
		return
	srec["kind"] = "great"
	srec["tier"] = maxi(2, int(srec.get("tier", 2)))
	srec["lord_id"] = ""
	srec["loyalty_state"] = "independent"
	srec["promoted_year"] = year
	srec["promoted_abs_season"] = year * 4
	srec["collapse_pressure"] = 0.0
	for fk in ["attitude", "grudge", "relation", "truce"]:
		if not (srec.get(fk) is Dictionary):
			srec[fk] = {}
	if not (srec.get("wars") is Array):
		srec["wars"] = []
	var s_regions: Array = Array(srec.get("regions", [])).duplicate()
	db.put("sects", srec)

	var seat_rid: String = str(srec.get("region_id", "")).strip_edges()
	if seat_rid != "" and db.has_record("regions", seat_rid):
		var reg: Dictionary = db.peek_record("regions", seat_rid)
		var prev_holder: String = str(reg.get("holder", "")).strip_edges()
		if prev_holder != sid:
			var prev_cnt: int = int(regions_held.get(prev_holder, 0))
			var prev_fallen: bool = prev_holder == "" or str(db.peek_record("sects", prev_holder).get("status", "")) != "active"
			if prev_fallen or prev_cnt > 1:
				MapChange.transfer(db, seat_rid, sid, year, 0, "sect_promoted", gd)
				if prev_holder != "" and db.has_record("sects", prev_holder):
					var ph_rec: Dictionary = db.get_record("sects", prev_holder)
					var ph_regs: Array = Array(ph_rec.get("regions", [])).duplicate()
					ph_regs.erase(seat_rid)
					ph_rec["regions"] = ph_regs
					db.put("sects", ph_rec)
					regions_held[prev_holder] = maxi(0, prev_cnt - 1)
				if not s_regions.has(seat_rid):
					s_regions.append(seat_rid)
				regions_held[sid] = int(regions_held.get(sid, 0)) + 1
	srec = db.get_record("sects", sid)
	srec["regions"] = s_regions
	db.put("sects", srec)
	# Ensure zero-balance ledger accounts exist (ZERO stones minted).
	if db.count(WorldEconomy.TABLE) > 0:
		for prefix in ["pool:", "stash:"]:
			var aid: String = prefix + sid
			if not db.has_record(MoneyLedger.TABLE, aid):
				db.put(MoneyLedger.TABLE, {"id": aid, "balance": 0.0})
	SectPolitics.invalidate_site_v(db)
	WorldEconomy.evict_db_cache(db.get_instance_id())


static func _demote_great_to_minor_sect(
	db: WorldDB, sid: String, year: int = 1200, money: Variant = null, cfg: Dictionary = {}, gd: GameData = null
) -> String:
	var srec: Dictionary = db.get_record("sects", sid)
	if srec.is_empty():
		return ""
	var att: Dictionary = srec.get("attitude", {}) as Dictionary if srec.get("attitude") is Dictionary else {}
	var bordering_set: Dictionary = _bordering_great_sects(db, sid, gd)
	var best_border_lord: String = ""
	var best_border_att: float = -INF
	var best_any_lord: String = ""
	var best_any_att: float = -INF
	var sects_sorted: Array = db.all("sects")
	sects_sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	for other_v in sects_sorted:
		var other: Dictionary = other_v as Dictionary
		var oid: String = str(other.get("id", ""))
		if oid == "" or oid == sid:
			continue
		if str(other.get("status", "")) != "active" or str(other.get("kind", "")) != "great":
			continue
		var av: float = float(att.get(oid, 0.0))
		if bordering_set.has(oid):
			if best_border_lord == "" or av > best_border_att + 1e-9:
				best_border_att = av
				best_border_lord = oid
		if best_any_lord == "" or av > best_any_att + 1e-9:
			best_any_att = av
			best_any_lord = oid
	var best_lord: String = best_border_lord if best_border_lord != "" else best_any_lord

	# 1. Cleanly settle any active wars involving the demoted sect.
	_settle_demoted_sect_wars(db, sid, year)

	# 2. Reassign vassal minor sects to the absorbing lord (or make independent if none).
	for v_raw in sects_sorted:
		var v: Dictionary = v_raw as Dictionary
		var vid: String = str(v.get("id", ""))
		if vid == "" or vid == sid or str(v.get("status", "")) != "active":
			continue
		if str(v.get("lord_id", "")) == sid:
			var v_mut: Dictionary = db.get_record("sects", vid)
			if best_lord != "":
				v_mut["lord_id"] = best_lord
			else:
				v_mut["lord_id"] = ""
				v_mut["loyalty_state"] = "independent"
			db.put("sects", v_mut)

	# 3. Transfer all held regions (and any stray places) via MapChange.transfer() so places,
	#    province bills, geo cache, Great Projects, and territory_change stay 100% consistent.
	var held_rids: Array[String] = []
	for raw_r in db.table_view("regions").values():
		if raw_r is Dictionary and str((raw_r as Dictionary).get("holder", "")) == sid:
			var rid_s: String = str((raw_r as Dictionary).get("id", ""))
			if rid_s != "":
				held_rids.append(rid_s)
	held_rids.sort()
	if best_lord != "":
		var lord_rec: Dictionary = db.get_record("sects", best_lord)
		var l_regs: Array = Array(lord_rec.get("regions", [])).duplicate()
		for rid_s in held_rids:
			MapChange.transfer(db, rid_s, best_lord, year, 0, "sect_demoted", gd)
			if not l_regs.has(rid_s):
				l_regs.append(rid_s)
		# Transfer any stray places still held directly by `sid`.
		var stray_pids: Array[String] = []
		for raw_pl in db.table_view("places").values():
			if raw_pl is Dictionary and str((raw_pl as Dictionary).get("holder", "")) == sid:
				var pid_s: String = str((raw_pl as Dictionary).get("id", ""))
				if pid_s != "":
					stray_pids.append(pid_s)
		stray_pids.sort()
		for pid_s in stray_pids:
			MapChange.transfer(db, pid_s, best_lord, year, 0, "sect_demoted", gd)
		lord_rec = db.get_record("sects", best_lord)
		lord_rec["regions"] = l_regs
		db.put("sects", lord_rec)

	# 4. Sweep `pool:<sid>` and `stash:<sid>` & detach `mk:<sid>` while respecting >=1 active market guard.
	var own_mid: String = WorldEconomy.market_id(sid)
	if db.has_record(WorldEconomy.TABLE, own_mid):
		var min_active_mk: int = maxi(1, int(cfg.get("min_active_markets", 1)))
		var active_markets: Array = _active_market_records(db)
		if active_markets.size() > min_active_mk:
			var hq_id: String = str(srec.get("hq_place_id", "")).strip_edges()
			_cancel_sect_and_place_auctions(db, sid, hq_id, null)
			var ledger: MoneyLedger = (
				money as MoneyLedger
				if money is MoneyLedger
				else (MoneyLedger.new(db) if db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS) or db.count(WorldEconomy.TABLE) > 0 else null)
			)
			if ledger != null:
				var dest_pool_sid: String = ""
				if best_lord != "" and db.has_record(WorldEconomy.TABLE, WorldEconomy.market_id(best_lord)):
					dest_pool_sid = best_lord
				else:
					dest_pool_sid = _nearest_active_market_sect(db, hq_id, sid, active_markets)
				var dest_pool_acct: String = ("pool:" + dest_pool_sid) if dest_pool_sid != "" else ""
				for orphan_acct in ["pool:" + sid, "stash:" + sid]:
					var obal: float = maxf(0.0, ledger.balance(orphan_acct))
					if obal <= 0.0:
						continue
					if dest_pool_acct != "":
						ledger.transfer(orphan_acct, dest_pool_acct, obal, "sect_shatter")
					else:
						ledger.burn(orphan_acct, obal, "sect_shatter")
			_detach_market_and_links(db, own_mid)

	srec = db.get_record("sects", sid)
	srec["kind"] = "minor"
	srec["lord_id"] = best_lord
	srec["loyalty"] = 50.0
	srec["loyalty_state"] = "independent" if best_lord == "" else "restless"
	srec["regions"] = []
	srec["wars"] = []
	db.put("sects", srec)
	ProvinceBuildings.invalidate_bills(db)
	SectPolitics.invalidate_site_v(db)
	WorldEconomy.evict_db_cache(db.get_instance_id())
	return best_lord


static func _emit_great_power_shift_event(
	db: WorldDB,
	year: int,
	season_i: int,
	kind: String,
	sect_id: String,
	prev_sect_id: String,
	rank: int,
	was_top6: bool = false,
	is_top6: bool = false,
	is_hegemon_change: bool = false,
	cause: String = ""
) -> String:
	var canonical_kind: String = kind
	var prose_kind: String = kind
	var is_major: bool = true
	match kind:
		"hegemon_change", "hegemon_changed":
			canonical_kind = "hegemon_changed"
			prose_kind = "hegemon_change"
			is_major = true
		"top6_enter", "entered_top6":
			canonical_kind = "entered_top6"
			prose_kind = "top6_enter"
			is_major = true
		"top6_exit", "exited_top6":
			canonical_kind = "exited_top6"
			prose_kind = "top6_exit"
			is_major = false
		"sect_shattered":
			canonical_kind = "sect_shattered"
			prose_kind = "sect_shattered"
			is_major = true
		"sect_schism":
			canonical_kind = "sect_schism"
			prose_kind = "sect_schism"
			is_major = true
		"sect_promoted":
			canonical_kind = "sect_promoted"
			prose_kind = "sect_promoted"
			is_major = true
		"sect_demoted":
			canonical_kind = "sect_demoted"
			prose_kind = "sect_demoted"
			is_major = true
		_:
			is_major = false
	var slots := {
		"kind": prose_kind,
		"shift_kind": kind,
		"sect_id": sect_id,
	}
	var ev_sects: Array = []
	if sect_id != "":
		ev_sects.append(sect_id)
	if prev_sect_id != "":
		slots["other_sect_id"] = prev_sect_id
		if not ev_sects.has(prev_sect_id):
			ev_sects.append(prev_sect_id)
	var ev_data := {
		"news": true,
		"newsworthy": true,
		"chronicle": true,
		"kind": canonical_kind,
		"shift_kind": kind,
		"is_major": is_major,
		"sect_id": sect_id,
		"prev_sect_id": prev_sect_id,
		"rank": rank,
		"was_top6": was_top6,
		"is_top6": is_top6,
		"is_hegemon_change": is_hegemon_change,
	}
	if kind == "sect_schism":
		var parent_name: String = str(db.peek_record("sects", sect_id).get("name", sect_id)).strip_edges()
		var splinter_name: String = str(db.peek_record("sects", prev_sect_id).get("name", prev_sect_id)).strip_edges()
		var eff_cause: String = cause.strip_edges()
		if eff_cause == "":
			eff_cause = "hegemon_overextension" if is_hegemon_change else "doctrinal_rift"
		ev_data["parent_sect_id"] = sect_id
		ev_data["splinter_sect_id"] = prev_sect_id
		ev_data["parent_sect_name"] = parent_name
		ev_data["splinter_sect_name"] = splinter_name
		ev_data["sect_name"] = parent_name
		ev_data["other_sect_name"] = splinter_name
		ev_data["cause"] = eff_cause
		ev_data["cause_kind"] = "sect_schism"
		slots["parent_sect_name"] = parent_name
		slots["splinter_sect_name"] = splinter_name
		slots["sect_name"] = parent_name
		slots["other_sect_name"] = splinter_name
		slots["cause"] = eff_cause
		slots["cause_kind"] = "sect_schism"
	ev_data["prose"] = {
		"comp_id": "great_power_shift",
		"slots": slots,
	}
	return db.log_event_owned(
		year,
		season_i,
		"great_power_shift",
		"",
		[],
		[],
		ev_sects,
		ev_data
	)


static func _collect_world_snapshot(
	db: WorldDB, year: int, money: Variant, gd: GameData, precomputed: Dictionary = {}, need_live_cover: bool = true
) -> Dictionary:
	var living_pop: int = 0
	var realm_counts: Array = [0, 0, 0, 0, 0]
	var own_realm_score: Dictionary = {}
	var member_counts: Dictionary = {}
	var high_elders_by_sect: Dictionary = {}

	var cfg: Dictionary = config(gd)
	var pw: Dictionary = cfg.get("power_weights", _DEFAULT_CONFIG["power_weights"]) as Dictionary
	var p_r: Array = Array(pw.get("p_r", [1, 8, 60, 400, 3000]))
	var pr_max: int = p_r.size() - 1

	var pre_heads: Variant = precomputed.get("heads_by_region", null)
	var pre_sects: Variant = precomputed.get("sect_realm_counts", null)
	if pre_heads is Dictionary and pre_sects is Dictionary and not (pre_heads as Dictionary).is_empty():
		for h_arr_v in (pre_heads as Dictionary).values():
			if h_arr_v is Array:
				var h_arr: Array = h_arr_v as Array
				var lim_r: int = mini(5, h_arr.size())
				for rl_i in lim_r:
					var cnt_r: int = int(h_arr[rl_i])
					living_pop += cnt_r
					realm_counts[rl_i] = int(realm_counts[rl_i]) + cnt_r
		for sid_raw in pre_sects as Dictionary:
			var sc_arr_v: Variant = (pre_sects as Dictionary)[sid_raw]
			if sc_arr_v is Array:
				var sc_arr: Array = sc_arr_v as Array
				var lim_s: int = mini(5, sc_arr.size())
				var sid_s: String = sid_raw as String if sid_raw is String else str(sid_raw)
				var r_sum: float = 0.0
				var m_sum: int = 0
				var hi_sum: int = 0
				for rl_i in lim_s:
					var cnt_s: int = int(sc_arr[rl_i])
					if cnt_s > 0:
						r_sum += float(cnt_s) * float(p_r[mini(rl_i, pr_max)])
						m_sum += cnt_s
						if rl_i >= 3:
							hi_sum += cnt_s
				if m_sum > 0:
					own_realm_score[sid_s] = r_sum
					member_counts[sid_s] = m_sum
					if hi_sum > 0:
						high_elders_by_sect[sid_s] = hi_sum
		# Subtract any S8 / S8.3 deaths from this Spring season (typically 0-5 records).
		var s8_evs_v: Variant = precomputed.get("s8_events", null)
		if s8_evs_v is Array and not (s8_evs_v as Array).is_empty():
			var ev_tbl_s: Dictionary = db.table_view("events")
			var ppl_tbl_s: Dictionary = db.table_view("people")
			var seen_dead: Dictionary = {}
			for raw_eid in s8_evs_v as Array:
				var ev_v: Variant = ev_tbl_s.get(raw_eid, null)
				if not (ev_v is Dictionary):
					continue
				var ev_d: Dictionary = ev_v as Dictionary
				var et_v: Variant = ev_d.get("type", "")
				var et_s: String = et_v as String if et_v is String else ""
				if not (et_s in ["tick_duel_kill", "npc_agency_death", "tick_death", "coloc_duel", "arc_stage", "arc_climax", "arc_duel"]):
					continue
				var eppl_v: Variant = ev_d.get("people", null)
				if not (eppl_v is Array):
					continue
				for raw_pid in eppl_v as Array:
					var pid_s: String = raw_pid as String if raw_pid is String else str(raw_pid)
					if pid_s == "" or seen_dead.has(pid_s):
						continue
					var pv: Variant = ppl_tbl_s.get(pid_s, null)
					if pv is Dictionary:
						var pd: Dictionary = pv as Dictionary
						if pd.get("alive") != true and pd.get("is_beast") != true:
							seen_dead[pid_s] = true
							var rl_d: int = clampi(int(pd.get("realm_index", 0)), 0, 4)
							living_pop = maxi(0, living_pop - 1)
							realm_counts[rl_d] = maxi(0, int(realm_counts[rl_d]) - 1)
							var sid_d_v: Variant = pd.get("sect_id", "")
							var sid_d: String = sid_d_v as String if sid_d_v is String else ""
							if sid_d != "" and member_counts.has(sid_d):
								member_counts[sid_d] = maxi(0, int(member_counts[sid_d]) - 1)
								own_realm_score[sid_d] = maxf(0.0, float(own_realm_score[sid_d]) - float(p_r[mini(rl_d, pr_max)]))
								if rl_d >= 3 and high_elders_by_sect.has(sid_d):
									high_elders_by_sect[sid_d] = maxi(0, int(high_elders_by_sect[sid_d]) - 1)
	else:
		var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
		for raw_p in living_src:
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if p.get("alive") != true or p.get("is_beast") == true:
				continue
			living_pop += 1
			var rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
			realm_counts[rl] = int(realm_counts[rl]) + 1
			var sid_v: Variant = p.get("sect_id", "")
			var sid: String = sid_v as String if sid_v is String else ""
			if sid != "":
				own_realm_score[sid] = float(own_realm_score.get(sid, 0.0)) + float(p_r[mini(rl, pr_max)])
				member_counts[sid] = int(member_counts.get(sid, 0)) + 1
				if rl >= 3:
					high_elders_by_sect[sid] = int(high_elders_by_sect.get(sid, 0)) + 1

	var regions_held: Dictionary = {}
	for raw_r in db.table_view("regions").values():
		if raw_r is Dictionary:
			var h_v: Variant = (raw_r as Dictionary).get("holder", "")
			var h: String = h_v as String if h_v is String else ""
			if h != "":
				regions_held[h] = int(regions_held.get(h, 0)) + 1

	var active_sites: Dictionary = {}
	var avg_qi_ratio: float = 1.0
	var places_tbl: Dictionary = db.table_view("places")
	var pl_cnt: int = places_tbl.size()
	var pl_db_id: int = db.get_instance_id()
	var pl_ver: int = db.places_version()
	if (
		pl_cnt >= 200
		and _places_cache_db_id == pl_db_id
		and _places_cache_ver == pl_ver
		and _places_cache_cnt == pl_cnt
	):
		active_sites = _places_cache_sites
		avg_qi_ratio = _places_cache_qi
	elif (
		pl_cnt >= 200
		and _places_cache_db_id == pl_db_id
		and _places_cache_cnt == pl_cnt
		and not _places_cache_site_ids.is_empty()
	):
		# Fast incremental refresh: only re-check the ~222 site places + dynamic-qi places (~0.25 ms).
		for pid_s in _places_cache_site_ids:
			var pl_v: Variant = places_tbl.get(pid_s, null)
			if pl_v is Dictionary:
				var pl: Dictionary = pl_v as Dictionary
				if pl.get("hidden") != true and pl.get("status") != "ruined":
					var ph_v: Variant = pl.get("holder", "")
					if ph_v is String and (ph_v as String) != "":
						active_sites[ph_v] = int(active_sites.get(ph_v, 0)) + 1
		if _places_cache_dyn_qi_ids.is_empty():
			avg_qi_ratio = _places_cache_qi
		else:
			var qi_sum_inc: float = float(_places_cache_base_qi_cnt)
			var qi_cnt_inc: int = _places_cache_base_qi_cnt
			for qid_s in _places_cache_dyn_qi_ids:
				var qpl_v: Variant = places_tbl.get(qid_s, null)
				if qpl_v is Dictionary:
					var qpl: Dictionary = qpl_v as Dictionary
					if qpl.get("hidden") == true:
						continue
					var qi_v2: Variant = qpl.get("qi", null)
					if qi_v2 is Dictionary and not (qi_v2 as Dictionary).is_empty():
						var qd2: Dictionary = qi_v2 as Dictionary
						var dens2: float = float(qpl.get("density", 0.0))
						if dens2 > 0.0:
							var base2: float = maxf(0.1, float(qd2["base"])) if qd2.has("base") else dens2
							var cur2: float = float(qd2["current"]) if qd2.has("current") else float(qd2.get("density", base2))
							qi_sum_inc += clampf(cur2 / maxf(base2, 0.1), 0.1, 2.0)
							qi_cnt_inc += 1
			avg_qi_ratio = (qi_sum_inc / float(qi_cnt_inc)) if qi_cnt_inc > 0 else 1.0
		_places_cache_ver = pl_ver
		_places_cache_sites = active_sites
		_places_cache_qi = avg_qi_ratio
	else:
		var qi_ratio_sum: float = 0.0
		var qi_ratio_cnt: int = 0
		var site_ids_new: Array = []
		var dyn_qi_ids_new: Array = []
		var base_qi_cnt_new: int = 0
		for raw_pl in places_tbl.values():
			if not (raw_pl is Dictionary):
				continue
			var pl: Dictionary = raw_pl as Dictionary
			if pl.get("hidden") == true:
				continue
			if pl.has("site"):
				var site_v: Variant = pl["site"]
				if site_v is Dictionary and not (site_v as Dictionary).is_empty():
					site_ids_new.append(pl.get("id", ""))
					if pl.get("status") != "ruined":
						var ph_v: Variant = pl.get("holder", "")
						if ph_v is String and (ph_v as String) != "":
							active_sites[ph_v] = int(active_sites.get(ph_v, 0)) + 1
			if pl.has("qi"):
				var qi_v: Variant = pl["qi"]
				if qi_v is Dictionary and not (qi_v as Dictionary).is_empty():
					var qd: Dictionary = qi_v as Dictionary
					var has_cur: bool = qd.has("current")
					var has_dens: bool = qd.has("density")
					if has_cur or has_dens:
						dyn_qi_ids_new.append(pl.get("id", ""))
						var dens: float = LandQi.effective_base_density(pl, false, db)
						if dens > 0.0:
							var base_d: float = maxf(0.1, float(qd["base"])) if qd.has("base") else dens
							var cur_d: float = float(qd["current"]) if has_cur else float(qd["density"])
							qi_ratio_sum += clampf(cur_d / maxf(base_d, 0.1), 0.1, 2.0)
							qi_ratio_cnt += 1
					elif LandQi.effective_base_density(pl, false, db) > 0.0:
						base_qi_cnt_new += 1
						qi_ratio_sum += 1.0
						qi_ratio_cnt += 1
		avg_qi_ratio = (qi_ratio_sum / float(qi_ratio_cnt)) if qi_ratio_cnt > 0 else 1.0
		if pl_cnt >= 200:
			_places_cache_db_id = pl_db_id
			_places_cache_ver = pl_ver
			_places_cache_cnt = pl_cnt
			_places_cache_sites = active_sites
			_places_cache_qi = avg_qi_ratio
			_places_cache_site_ids = site_ids_new
			_places_cache_dyn_qi_ids = dyn_qi_ids_new
			_places_cache_base_qi_cnt = base_qi_cnt_new

	var completed_gp: Dictionary = {}
	for raw_gp in db.table_view("great_projects").values():
		if not (raw_gp is Dictionary):
			continue
		var gpd: Dictionary = raw_gp as Dictionary
		var is_done: bool = false
		if gd != null and gd.registry != null and gd.registry.has_file(GreatProjects.DATA_FILE):
			is_done = GreatProjects.is_complete_active(gd, gpd)
		else:
			is_done = str(gpd.get("state", gpd.get("status", ""))) in ["intact", "completed", "complete"]
		if is_done:
			var gph: String = str(gpd.get("holder", gpd.get("owner_sect_id", ""))).strip_edges()
			if gph == "":
				var gpl: Dictionary = db.peek_record("places", str(gpd.get("place_id", "")))
				gph = str(gpl.get("holder", "")).strip_edges()
			if gph != "" and not gph.begins_with("player:"):
				completed_gp[gph] = int(completed_gp.get(gph, 0)) + 1

	var collapsing_sects: int = 0
	var pact_pairs: Dictionary = {}
	var pacts_by_sect: Dictionary = {}
	var loyal_vassals: Dictionary = {}
	var sect_align: Dictionary = {}
	for raw_s in db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		if s.get("status") != "active":
			continue
		var sid_v: Variant = s.get("id", "")
		var sid: String = sid_v as String if sid_v is String else str(sid_v)
		sect_align[sid] = s.get("alignment", "")
		if s.get("state") == "collapsing":
			collapsing_sects += 1
		if s.get("kind") == "minor" and s.get("loyalty_state") == "loyal":
			var lid_v: Variant = s.get("lord_id", "")
			var lid: String = lid_v as String if lid_v is String else ""
			if lid != "":
				if not loyal_vassals.has(lid):
					loyal_vassals[lid] = []
				(loyal_vassals[lid] as Array).append(sid)
		var rel_v: Variant = s.get("relation", null)
		if rel_v is Dictionary:
			var rel_d: Dictionary = rel_v as Dictionary
			var p_cnt_s: int = 0
			for oid_v in rel_d:
				if rel_d[oid_v] == "pact":
					p_cnt_s += 1
					var oid: String = oid_v as String if oid_v is String else str(oid_v)
					var pk: String = "%s|%s" % ([sid, oid] if sid < oid else [oid, sid])
					pact_pairs[pk] = true
			if p_cnt_s > 0:
				pacts_by_sect[sid] = p_cnt_s

	var active_wars: int = 0
	var demon_wars: int = 0
	var w_wars: Dictionary = db.peek_record("world", WorldLedgers.WARS_WORLD_ID)
	for raw_w in Array(w_wars.get("wars", [])):
		if raw_w is Dictionary:
			active_wars += 1
			var wa: String = str((raw_w as Dictionary).get("a", ""))
			var wd: String = str((raw_w as Dictionary).get("d", ""))
			if str(sect_align.get(wa, "")) == "ma" or str(sect_align.get(wd, "")) == "ma":
				demon_wars += 1
	var demon_war_share: float = float(demon_wars) / float(active_wars) if active_wars > 0 else 0.0

	var active_arcs: int = 0
	var w_arcs: Dictionary = db.peek_record("world", WorldDB.NPC_ARCS_RECORD_ID)
	if w_arcs.get("active") is Dictionary:
		active_arcs = (w_arcs["active"] as Dictionary).size()
	elif w_arcs.get("active") is Array:
		active_arcs = (w_arcs["active"] as Array).size()

	var active_crises: int = 0
	var w_eg: Dictionary = db.peek_record("world", EvergreenWorldCycles.WORLD_STATE_ID)
	var cur_abs_s: int = year * 4
	if w_eg.get("active") is Array:
		for raw_c in w_eg["active"] as Array:
			if raw_c is Dictionary:
				var cd: Dictionary = raw_c as Dictionary
				var ckind: String = str(cd.get("cycle_id", cd.get("kind", "")))
				if ckind in ["beast_tide", "demonic_incursion"] and int(cd.get("expires_abs_season", cur_abs_s + 1)) >= cur_abs_s:
					active_crises += 1

	# Average market basket price index & live commons min cover.
	var p_sum: float = 0.0
	var p_cnt: int = 0
	for m_v in _active_market_records(db):
		var m: Dictionary = m_v as Dictionary
		var cls_v: Variant = m.get("classes", null)
		if cls_v is Dictionary:
			for c_v in (cls_v as Dictionary).values():
				if c_v is Dictionary and (c_v as Dictionary).has("p"):
					var pv_f: float = float((c_v as Dictionary)["p"])
					if is_finite(pv_f) and pv_f > 0.0:
						p_sum += pv_f
						p_cnt += 1
	var avg_price_idx: float = (p_sum / float(p_cnt)) if p_cnt > 0 else 1.0

	var money_supply: float = 0.0
	var ledger: MoneyLedger = money as MoneyLedger if money is MoneyLedger else (
		MoneyLedger.new(db) if db.count(WorldEconomy.TABLE) > 0 else null
	)
	if ledger != null:
		money_supply = ledger.expected_money_in_world()

	var w_meta: Dictionary = db.peek_record("world", "w_meta")
	var seed_str: String = str(w_meta.get("seed", "0")) if not w_meta.is_empty() else "0"

	return {
		"living_pop": living_pop,
		"realm_counts": realm_counts,
		"own_realm_score": own_realm_score,
		"member_counts": member_counts,
		"high_elders_by_sect": high_elders_by_sect,
		"regions_held": regions_held,
		"active_sites": active_sites,
		"completed_gp": completed_gp,
		"loyal_vassals": loyal_vassals,
		"collapsing_sects": collapsing_sects,
		"pact_count": pact_pairs.size(),
		"pacts_by_sect": pacts_by_sect,
		"active_wars": active_wars,
		"demon_war_share": demon_war_share,
		"active_arcs": active_arcs,
		"active_crises": active_crises,
		"avg_qi_ratio": avg_qi_ratio,
		"avg_price_idx": avg_price_idx,
		"money_supply": money_supply,
		"live_commons_min_cover": _compute_live_commons_min_cover(db, ledger, gd) if need_live_cover else -1.0,
		"seed_str": seed_str,
	}


static func _score_all_active_sects(
	db: WorldDB,
	snap: Dictionary,
	ledgers_rec: Dictionary,
	year: int,
	_cfg: Dictionary,
	gd: GameData
) -> Dictionary:
	var recent_wins: Dictionary = {}
	var wars_v: Variant = ledgers_rec.get("wars", null)
	if wars_v is Array:
		var wars_arr: Array = wars_v as Array
		for wi in range(wars_arr.size() - 1, -1, -1):
			var raw_w: Variant = wars_arr[wi]
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var ey: int = int(w.get("end_year", -1))
			if ey < 0:
				continue
			if year - ey > 20:
				if year - ey > 40:
					break
				continue
			var oc_v: Variant = w.get("outcome", "")
			if oc_v == "attacker_won":
				var aid_v: Variant = w.get("attacker_id", "")
				if aid_v is String and (aid_v as String) != "":
					recent_wins[aid_v] = int(recent_wins.get(aid_v, 0)) + 1
			elif oc_v == "defender_won":
				var did_v: Variant = w.get("defender_id", "")
				if did_v is String and (did_v as String) != "":
					recent_wins[did_v] = int(recent_wins.get(did_v, 0)) + 1

	var dyn_renown: Dictionary = {}
	var lins_v: Variant = ledgers_rec.get("dao_lineages", null)
	if lins_v is Dictionary:
		for lv in (lins_v as Dictionary).values():
			if lv is Dictionary:
				var ld: Dictionary = lv as Dictionary
				var lsid: String = str(ld.get("sect_id", "")).strip_edges()
				if lsid != "":
					dyn_renown[lsid] = float(dyn_renown.get(lsid, 0.0)) + maxf(0.0, float(ld.get("renown_points", 0.0)))

	var pw_cfg: Dictionary = _cfg.get("power_weights", _DEFAULT_CONFIG["power_weights"]) as Dictionary
	var w_realms: float = float(pw_cfg.get("w_realms", 1.0))
	var w_treasury: float = float(pw_cfg.get("w_treasury", 2.0))
	var w_territory: float = float(pw_cfg.get("w_territory", 1.6))
	var w_prestige: float = float(pw_cfg.get("w_prestige", 1.25))

	var own_by_sect: Dictionary = snap["own_realm_score"] as Dictionary
	var mem_by_sect: Dictionary = snap["member_counts"] as Dictionary
	var reg_by_sect: Dictionary = snap["regions_held"] as Dictionary
	var sites_by_sect: Dictionary = snap["active_sites"] as Dictionary
	var gp_by_sect: Dictionary = snap["completed_gp"] as Dictionary
	var loyal_vassals_by_lord: Dictionary = snap["loyal_vassals"] as Dictionary

	var pacts_by_sect_v: Variant = snap.get("pacts_by_sect", null)
	var has_pacts_map: bool = pacts_by_sect_v is Dictionary
	var pacts_by_sect_d: Dictionary = pacts_by_sect_v as Dictionary if has_pacts_map else {}
	var greats: Array = []
	var minors: Array = []
	var all_scored: Array = []
	for raw_s in db.table_view("sects").values():
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		if s.get("status") != "active":
			continue
		var sid_v: Variant = s.get("id", "")
		var sid: String = sid_v as String if sid_v is String else str(sid_v)
		var is_great: bool = s.get("kind") == "great"
		var r_s: float = float(own_by_sect.get(sid, 0.0))
		var mem_cnt: int = int(mem_by_sect.get(sid, 0))
		if is_great:
			var lv_v: Variant = loyal_vassals_by_lord.get(sid, null)
			if lv_v is Array:
				for vid in lv_v as Array:
					r_s += 0.25 * float(own_by_sect.get(vid, 0.0))
		var treasury: float = maxf(0.0, float(s.get("treasury", 0.0)))
		var t_s: float = 100.0 * log(1.0 + treasury / 10000.0)
		var regions_held: int = int(reg_by_sect.get(sid, 0))
		var g_s: float = (
			350.0 * float(regions_held)
			+ 45.0 * float(int(sites_by_sect.get(sid, 0)))
			+ 180.0 * float(int(gp_by_sect.get(sid, 0)))
		)
		var track_sum: float = 0.0
		var lv_d_v: Variant = s.get("levels", null)
		if lv_d_v is Dictionary:
			var lv_d: Dictionary = lv_d_v as Dictionary
			track_sum = (
				float(lv_d.get("holdings", 0))
				+ float(lv_d.get("institutions", 0))
				+ float(lv_d.get("military", 0))
				+ float(lv_d.get("trade", 0))
			)
		var pacts: int = 0
		if has_pacts_map:
			pacts = int(pacts_by_sect_d.get(sid, 0))
		else:
			var rel_v: Variant = s.get("relation", null)
			if rel_v is Dictionary:
				var rel_d: Dictionary = rel_v as Dictionary
				for rk in rel_d:
					if rel_d[rk] == "pact":
						pacts += 1
		var p_s: float = (
			30.0 * track_sum
			+ 80.0 * float(pacts)
			+ 50.0 * float(int(recent_wins.get(sid, 0)))
			+ 0.5 * float(dyn_renown.get(sid, 0.0))
		)
		var score: float = w_realms * r_s + w_treasury * t_s + w_territory * g_s + w_prestige * p_s
		var sc := {
			"sect_id": sid,
			"power_score": snappedf(score, 0.01),
			"regions": regions_held,
			"members": mem_cnt,
			"treasury": snappedf(treasury, 0.01),
		}
		all_scored.append(sc)
		if is_great:
			greats.append(sc)
		else:
			minors.append(sc)

	var sort_fn := func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["power_score"])
		var sb: float = float(b["power_score"])
		if absf(sa - sb) > 1e-6:
			return sa > sb
		var ra: int = int(a["regions"])
		var rb: int = int(b["regions"])
		if ra != rb:
			return ra > rb
		return (a["sect_id"] as String) < (b["sect_id"] as String)

	greats.sort_custom(sort_fn)
	# Annual series only records top 8 sects; avoid sorting all ~70 low-scoring minors every Spring.
	var top_candidates: Array = greats.duplicate()
	var cutoff_8: float = float((greats[7] as Dictionary)["power_score"]) if greats.size() >= 8 else -1.0
	if greats.size() < 8:
		for m_sc in minors:
			top_candidates.append(m_sc)
	else:
		for m_sc in minors:
			if float((m_sc as Dictionary)["power_score"]) >= cutoff_8 - 1e-6:
				top_candidates.append(m_sc)
	top_candidates.sort_custom(sort_fn)
	return {"greats": greats, "minors": minors, "all_scored": top_candidates}


static func _build_top_ranked(sorted_greats: Array, slots: int) -> Array:
	var out: Array = []
	var lim: int = mini(slots, sorted_greats.size())
	for i in lim:
		var g: Dictionary = sorted_greats[i] as Dictionary
		out.append({
			"sect_id": str(g["sect_id"]),
			"rank": i + 1,
			"power_score": float(g["power_score"]),
			"regions": int(g["regions"]),
			"members": int(g["members"]),
			"treasury": float(g["treasury"]),
		})
	return out


## Builds Top-6 Great Powers enforcing 10-year (`40`-season) re-entry cooldown (`gp_exit_season`)
## AND `+12%` entry hysteresis margin above the lowest surviving incumbent score so sects cannot
## oscillate in and out of Rank 6 (`Backlog #1`).
static func _build_top_ranked_with_hysteresis(
	sorted_greats: Array,
	slots: int,
	prev_top6: Dictionary,
	gp_exit_season: Dictionary,
	cur_abs_season: int,
	reentry_cd: int,
	entry_hyst: float
) -> Array:
	if prev_top6.is_empty():
		return _build_top_ranked(sorted_greats, slots)
	var by_sid: Dictionary = {}
	for raw_g in sorted_greats:
		var g: Dictionary = raw_g as Dictionary
		by_sid[str(g["sect_id"])] = g

	var incumbents: Array = []
	var outsiders: Array = []
	for raw_g2 in sorted_greats:
		var g2: Dictionary = raw_g2 as Dictionary
		var sid2: String = str(g2["sect_id"])
		if prev_top6.has(sid2):
			incumbents.append(g2)
		else:
			outsiders.append(g2)

	# 1. Fill any vacant slots (from shattered/demoted former Top-6 sects) strictly with outsiders
	#    who have cleared the 10-year (40-season) re-entry cooldown — NEVER bypass cooldown.
	var selected: Array = incumbents.duplicate()
	var used_outsiders: Dictionary = {}
	if selected.size() < slots:
		for o_v in outsiders:
			if selected.size() >= slots:
				break
			var o: Dictionary = o_v as Dictionary
			var osid: String = str(o["sect_id"])
			var on_cd: bool = gp_exit_season.has(osid) and (cur_abs_season - int(gp_exit_season[osid])) < reentry_cd
			if not on_cd:
				selected.append(o)
				used_outsiders[osid] = true

	# 2. Displace weakest surviving incumbent(s) ONLY when an eligible outsider (cleared cooldown)
	#    exceeds the incumbent's score by at least `+entry_hyst` (+12%).
	var sort_desc := func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = float(a["power_score"])
		var sb: float = float(b["power_score"])
		if absf(sa - sb) > 1e-6:
			return sa > sb
		var ra: int = int(a["regions"])
		var rb: int = int(b["regions"])
		if ra != rb:
			return ra > rb
		return str(a["sect_id"]) < str(b["sect_id"])

	selected.sort_custom(sort_desc)
	for o_v3 in outsiders:
		var o3: Dictionary = o_v3 as Dictionary
		var osid3: String = str(o3["sect_id"])
		if used_outsiders.has(osid3):
			continue
		if gp_exit_season.has(osid3) and (cur_abs_season - int(gp_exit_season[osid3])) < reentry_cd:
			continue
		if selected.size() < slots:
			selected.append(o3)
			used_outsiders[osid3] = true
			selected.sort_custom(sort_desc)
			continue
		var weakest: Dictionary = selected[selected.size() - 1] as Dictionary
		var w_score: float = float(weakest["power_score"])
		var o_score: float = float(o3["power_score"])
		if o_score >= w_score * (1.0 + entry_hyst):
			selected[selected.size() - 1] = o3
			used_outsiders[osid3] = true
			selected.sort_custom(sort_desc)
		else:
			break

	selected.sort_custom(sort_desc)
	return _build_top_ranked(selected, slots)


static func _append_annual_series_row(
	series: Dictionary,
	year: int,
	snap: Dictionary,
	accum: Dictionary,
	era_id: String,
	sorted_all_sects: Array,
	cfg: Dictionary
) -> void:
	var cov_v: float = float(accum.get("commons_min_cover", -1.0))
	if cov_v < 0.0 or not is_finite(cov_v):
		cov_v = maxf(0.0, float(snap.get("live_commons_min_cover", 0.0)))

	var top_tuples: Array = []
	var lim_s: int = mini(8, sorted_all_sects.size())
	for i in lim_s:
		var sc: Dictionary = sorted_all_sects[i] as Dictionary
		var tr_q100: int = int(roundf(maxf(0.0, float(sc["treasury"])) / 100.0)) * 100
		top_tuples.append([
			str(sc["sect_id"]),
			tr_q100,
			int(sc["members"]),
			int(roundf(float(sc["power_score"]))),
			int(sc["regions"]),
		])

	(series["years"] as Array).append(year)
	(series["living_pop"] as Array).append(int(snap["living_pop"]))
	(series["realm_counts"] as Array).append((snap["realm_counts"] as Array).duplicate())
	(series["births"] as Array).append(int(accum.get("births", 0)))
	(series["deaths_nat"] as Array).append(int(accum.get("deaths_nat", 0)))
	(series["deaths_viol"] as Array).append(int(accum.get("deaths_viol", 0)))
	(series["money_supply"] as Array).append(int(roundf(float(snap["money_supply"]))))
	(series["gdp_turnover"] as Array).append(int(roundf(float(accum.get("gdp_turnover", 0.0)))))
	(series["avg_price_idx"] as Array).append(snappedf(float(snap["avg_price_idx"]), 0.001))
	(series["commons_min_cover"] as Array).append(snappedf(cov_v, 0.001))
	(series["auction_vol"] as Array).append(int(roundf(float(accum.get("auction_vol", 0.0)))))
	(series["active_wars"] as Array).append(int(snap["active_wars"]))
	(series["active_arcs"] as Array).append(int(snap["active_arcs"]))
	(series["era_ids"] as Array).append(era_id)
	(series["top_sects"] as Array).append(top_tuples)
	(series["resolution_years"] as Array).append(1)

	var recent_y: int = maxi(10, int(cfg.get("annual_series_recent_annual_years", 200)))
	var max_pts: int = maxi(recent_y, int(cfg.get("annual_series_max_points", 250)))
	downsample_annual_series(series, recent_y, max_pts)


static func _fold_series_slice(series: Dictionary, start_idx: int, count: int) -> void:
	if count <= 1:
		return
	var end_idx: int = start_idx + count - 1
	var mid_idx: int = start_idx + int(count / 2)

	var births_sum: float = 0.0
	var dnat_sum: float = 0.0
	var dviol_sum: float = 0.0
	var gdp_sum: float = 0.0
	var auc_sum: float = 0.0
	var min_cov: float = INF
	var res_sum: int = 0

	var b_arr: Array = series["births"] as Array
	var dn_arr: Array = series["deaths_nat"] as Array
	var dv_arr: Array = series["deaths_viol"] as Array
	var gdp_arr: Array = series["gdp_turnover"] as Array
	var auc_arr: Array = series["auction_vol"] as Array
	var cov_arr: Array = series["commons_min_cover"] as Array
	var res_arr: Array = series["resolution_years"] as Array

	for i in range(start_idx, start_idx + count):
		births_sum += float(b_arr[i])
		dnat_sum += float(dn_arr[i])
		dviol_sum += float(dv_arr[i])
		gdp_sum += float(gdp_arr[i])
		auc_sum += float(auc_arr[i])
		var cv: float = float(cov_arr[i])
		if is_finite(cv):
			min_cov = minf(min_cov, cv)
		res_sum += maxi(1, int(res_arr[i]))

	var inv_c: float = 1.0 / float(count)
	var yrs: Array = series["years"] as Array
	var lp: Array = series["living_pop"] as Array
	var rc: Array = series["realm_counts"] as Array
	var ms: Array = series["money_supply"] as Array
	var api: Array = series["avg_price_idx"] as Array
	var aw: Array = series["active_wars"] as Array
	var aa: Array = series["active_arcs"] as Array
	var eids: Array = series["era_ids"] as Array
	var ts: Array = series["top_sects"] as Array

	yrs[start_idx] = int(yrs[mid_idx])
	lp[start_idx] = int(lp[end_idx])
	rc[start_idx] = (rc[end_idx] as Array).duplicate()
	b_arr[start_idx] = int(roundf(births_sum * inv_c))
	dn_arr[start_idx] = int(roundf(dnat_sum * inv_c))
	dv_arr[start_idx] = int(roundf(dviol_sum * inv_c))
	ms[start_idx] = int(ms[end_idx])
	gdp_arr[start_idx] = int(roundf(gdp_sum * inv_c))
	api[start_idx] = float(api[end_idx])
	cov_arr[start_idx] = snappedf(0.0 if min_cov == INF else min_cov, 0.001)
	auc_arr[start_idx] = int(roundf(auc_sum * inv_c))
	aw[start_idx] = int(aw[end_idx])
	aa[start_idx] = int(aa[end_idx])
	eids[start_idx] = str(eids[end_idx])
	ts[start_idx] = (ts[end_idx] as Array).duplicate(true)
	res_arr[start_idx] = res_sum

	for _k in range(count - 1):
		var rm: int = start_idx + 1
		yrs.remove_at(rm)
		lp.remove_at(rm)
		rc.remove_at(rm)
		b_arr.remove_at(rm)
		dn_arr.remove_at(rm)
		dv_arr.remove_at(rm)
		ms.remove_at(rm)
		gdp_arr.remove_at(rm)
		api.remove_at(rm)
		cov_arr.remove_at(rm)
		auc_arr.remove_at(rm)
		aw.remove_at(rm)
		aa.remove_at(rm)
		eids.remove_at(rm)
		ts.remove_at(rm)
		res_arr.remove_at(rm)


static func _compute_live_commons_min_cover(db: WorldDB, money: Variant, gd: GameData = null) -> float:
	if db == null or db.count(WorldEconomy.TABLE) <= 0:
		return -1.0
	var min_cov: float = INF
	var ledger: MoneyLedger = money as MoneyLedger if money is MoneyLedger else MoneyLedger.new(db)
	var mid_band: float = 4.0
	var m_base: float = 10.0
	var m_scale: Array = [1, 8, 60, 400, 3000]
	if gd != null and gd.registry != null and gd.registry.has_file(WorldEconomy.FILE):
		var m_cfg: Dictionary = gd.file(WorldEconomy.FILE).get("money", {}) as Dictionary
		var band_v: Variant = m_cfg.get("pool_band", null)
		if band_v is Array and (band_v as Array).size() >= 2:
			mid_band = maxf(1.0, (float((band_v as Array)[0]) + float((band_v as Array)[1])) * 0.5)
		m_base = maxf(0.1, float(m_cfg.get("mission_base", 10.0)))
		var sc_v: Variant = m_cfg.get("mission_scale", null)
		if sc_v is Array and not (sc_v as Array).is_empty():
			m_scale = sc_v as Array
	var m_scale_max: int = maxi(0, m_scale.size() - 1)
	var heads_by_reg: Dictionary = {}
	var heads_built: bool = false
	for raw_m in db.table_view(WorldEconomy.TABLE).values():
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var mid_v: Variant = m.get("id", "")
		if not (mid_v is String):
			continue
		var mid_s: String = mid_v as String
		if not mid_s.begins_with("mk:") or mid_s == "mk_links" or m.get("detached") == true:
			continue
		var bal: float = maxf(0.0, ledger.balance("pool:" + str(m.get("sect_id", ""))))
		var comm: float = float(m.get("last_comm_paid", 0.0))
		if comm <= 1e-6:
			var fl: float = float(m.get("pool_reserve_floor", 0.0))
			if fl > 1e-6:
				comm = fl / 2.06
		if comm <= 1e-6 and bal > 1e-6:
			# Y1200 bootstrap before first WorldMoney.season(): compute real starting pool cover
			# from the market's regional cultivator demand vs starting pool band (`>= 2.0` when funded).
			if not heads_built:
				heads_built = true
				var place_reg: Dictionary = WorldEconomy.place_region_map(db)
				var living_src: Array = db.living_raw() if db.is_living_index_ready() else db.table_view("people").values()
				for raw_p in living_src:
					if raw_p is Dictionary:
						var pd: Dictionary = raw_p as Dictionary
						if pd.get("alive") == true and pd.get("is_beast") != true and pd.get("is_player") != true:
							var rid_p: String = str(place_reg.get(str(pd.get("location_id", "")), ""))
							if rid_p != "":
								var rl_p: int = clampi(int(pd.get("realm_index", 0)), 0, m_scale_max)
								heads_by_reg[rid_p] = float(heads_by_reg.get(rid_p, 0.0)) + m_base * float(m_scale[rl_p])
			var want_m: float = 0.0
			var m_regs: Variant = m.get("regions", null)
			if m_regs is Dictionary:
				for rid_m in m_regs as Dictionary:
					want_m += float(heads_by_reg.get(str(rid_m), 0.0))
			comm = minf(bal / mid_band, want_m) if want_m > 1e-6 else (bal / mid_band)
		if comm > 1e-6:
			min_cov = minf(min_cov, bal / comm)
	return -1.0 if min_cov == INF else snappedf(min_cov, 0.001)


static func _active_market_records(db: WorldDB) -> Array:
	var out: Array = []
	if db == null:
		return out
	for raw_m in db.table_view(WorldEconomy.TABLE).values():
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var mid: String = str(m.get("id", ""))
		if mid.begins_with("mk:") and mid != "mk_links" and not bool(m.get("detached", false)):
			out.append(m)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	return out


static func _nearest_active_market_sect(
	db: WorldDB, place_id: String, exclude_sect_id: String, active_markets: Array
) -> String:
	var pl: Dictionary = db.peek_record("places", place_id) if place_id != "" else {}
	var ptile: Array = Array(pl.get("tile", [0, 0]))
	var px: float = float(ptile[0]) if ptile.size() >= 1 else 0.0
	var py: float = float(ptile[1]) if ptile.size() >= 2 else 0.0

	var best_sid: String = ""
	var best_dist: float = INF
	for m_v in active_markets:
		var m: Dictionary = m_v as Dictionary
		var msid: String = str(m.get("sect_id", "")).strip_edges()
		if msid == "" or msid == exclude_sect_id:
			continue
		var htile: Array = Array(m.get("hub_tile", [0, 0]))
		var hx: float = float(htile[0]) if htile.size() >= 1 else 0.0
		var hy: float = float(htile[1]) if htile.size() >= 2 else 0.0
		var d: float = (px - hx) * (px - hx) + (py - hy) * (py - hy)
		if best_sid == "" or d < best_dist - 1e-6 or (absf(d - best_dist) <= 1e-6 and msid < best_sid):
			best_dist = d
			best_sid = msid
	return best_sid


static func _cancel_sect_and_place_auctions(
	db: WorldDB, sect_id: String, place_id: String, player_ref: Character
) -> void:
	var to_cancel: Array[String] = []
	for raw_a in db.table_view(_MarketAuctions.TABLE).values():
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var st: String = str(a.get("status", ""))
		if st != "announced" and st != "open":
			continue
		if (
			(sect_id != "" and (str(a.get("sect_id", "")) == sect_id or str(a.get("market_sect_id", "")) == sect_id))
			or (place_id != "" and str(a.get("place_id", "")) == place_id)
		):
			to_cancel.append(str(a.get("id", "")))
	to_cancel.sort()
	for aid in to_cancel:
		if aid != "":
			_MarketAuctions.cancel_auction(db, aid, player_ref, "sect_fallen")


static func _detach_market_and_links(db: WorldDB, mid: String) -> void:
	if mid == "" or not db.has_record(WorldEconomy.TABLE, mid):
		return
	db.remove(WorldEconomy.TABLE, mid)
	if db.has_record(WorldEconomy.TABLE, "mk_links"):
		var lk_rec: Dictionary = db.get_record(WorldEconomy.TABLE, "mk_links")
		var kept: Array = []
		for raw_l in Array(lk_rec.get("links", [])):
			if raw_l is Dictionary:
				var ld: Dictionary = raw_l as Dictionary
				if str(ld.get("a", "")) != mid and str(ld.get("b", "")) != mid:
					kept.append(ld)
		lk_rec["links"] = kept
		db.put(WorldEconomy.TABLE, lk_rec)
	WorldEconomy.invalidate_wset(db)


static func _enforce_map_ruin_cap(db: WorldDB, ruins: Array, map_cap: int) -> void:
	while true:
		var active_indices: Array[int] = []
		for i in ruins.size():
			if ruins[i] is Dictionary and bool((ruins[i] as Dictionary).get("map_active", true)):
				active_indices.append(i)
		if active_indices.size() < map_cap:
			break
		var evict_idx: int = -1
		var evict_prio: int = 999
		var evict_year: int = 99999999
		for idx in active_indices:
			var r: Dictionary = ruins[idx] as Dictionary
			var pr: int = int(_RUIN_PRIORITY.get(str(r.get("kind", "mega_battle")), 1))
			var yr: int = int(r.get("year", 0))
			if evict_idx < 0 or pr < evict_prio or (pr == evict_prio and yr < evict_year):
				evict_idx = idx
				evict_prio = pr
				evict_year = yr
		if evict_idx < 0:
			break
		var ev: Dictionary = ruins[evict_idx] as Dictionary
		ev["map_active"] = false
		ruins[evict_idx] = ev
		_maybe_restore_evicted_place(db, ruins, str(ev.get("place_id", "")))


static func _enforce_ledger_ruin_cap(
	db: WorldDB, ruins: Array, ledger_cap: int, money: Variant = null
) -> void:
	var ledger: MoneyLedger = null
	if money is MoneyLedger:
		ledger = money as MoneyLedger
	elif db != null and (db.count(WorldEconomy.TABLE) > 0 or db.has_record(MoneyLedger.TABLE, MoneyLedger.BOOKS)):
		ledger = MoneyLedger.new(db)
	while ruins.size() > ledger_cap:
		var drop_idx: int = -1
		var drop_prio: int = 999
		# Prefer dropping archived (`map_active == false`) lowest-priority oldest ruins first.
		for i in ruins.size():
			if ruins[i] is Dictionary:
				var r: Dictionary = ruins[i] as Dictionary
				if not bool(r.get("map_active", true)):
					var pr: int = int(_RUIN_PRIORITY.get(str(r.get("kind", "mega_battle")), 1))
					if drop_idx < 0 or pr < drop_prio:
						drop_idx = i
						drop_prio = pr
		if drop_idx < 0:
			drop_idx = 0
		var dropped: Dictionary = ruins[drop_idx] as Dictionary
		if ledger != null:
			var drop_stash: String = str(dropped.get("stash_acct", "")).strip_edges()
			if drop_stash != "":
				var sbal: float = maxf(0.0, ledger.balance(drop_stash))
				if sbal > 0.0:
					var active_mk: Array = _active_market_records(db)
					var nearest_sid: String = _nearest_active_market_sect(
						db, str(dropped.get("place_id", "")), "", active_mk
					)
					if nearest_sid != "":
						ledger.transfer(drop_stash, "pool:" + nearest_sid, sbal, "ruin_evict")
					else:
						ledger.burn(drop_stash, sbal, "ruin_evict")
		ruins.remove_at(drop_idx)
		if bool(dropped.get("map_active", true)):
			_maybe_restore_evicted_place(db, ruins, str(dropped.get("place_id", "")))


static func _is_in_ranked(ranked: Array, sect_id: String) -> bool:
	if sect_id == "":
		return false
	for entry_v in ranked:
		if entry_v is Dictionary and str((entry_v as Dictionary).get("sect_id", "")) == sect_id:
			return true
	return false


static func _is_protected_active_hub(db: WorldDB, pl_id: String, active_markets: Array) -> bool:
	if db == null or pl_id == "":
		return false
	var pl: Dictionary = db.peek_record("places", pl_id)
	if bool(pl.get("market", false)):
		return true
	for raw_s in db.table_view("sects").values():
		if raw_s is Dictionary:
			var s: Dictionary = raw_s as Dictionary
			if str(s.get("status", "")) == "active" and str(s.get("hq_place_id", "")) == pl_id:
				return true
	for m_v in active_markets:
		if m_v is Dictionary:
			var m: Dictionary = m_v as Dictionary
			if str(m.get("hub_place_id", "")) == pl_id or str(m.get("primary_market_place_id", "")) == pl_id:
				return true
	return false


static func _nearest_non_protected_place_in_region(
	db: WorldDB, origin_pl_id: String, active_markets: Array
) -> String:
	var origin: Dictionary = db.peek_record("places", origin_pl_id)
	if origin.is_empty():
		return ""
	var rid: String = str(origin.get("region_id", "")).strip_edges()
	var otile: Array = Array(origin.get("tile", [0, 0]))
	var ox: float = float(otile[0]) if otile.size() >= 1 else 0.0
	var oy: float = float(otile[1]) if otile.size() >= 2 else 0.0
	var best_pid: String = ""
	var best_dist: float = INF
	for raw_pl in db.table_view("places").values():
		if not (raw_pl is Dictionary):
			continue
		var pl: Dictionary = raw_pl as Dictionary
		var pid: String = str(pl.get("id", ""))
		if pid == "" or pid == origin_pl_id or bool(pl.get("hidden", false)):
			continue
		if rid != "" and str(pl.get("region_id", "")) != rid:
			continue
		if _is_protected_active_hub(db, pid, active_markets):
			continue
		var ptile: Array = Array(pl.get("tile", [0, 0]))
		var px: float = float(ptile[0]) if ptile.size() >= 1 else 0.0
		var py: float = float(ptile[1]) if ptile.size() >= 2 else 0.0
		var d: float = (px - ox) * (px - ox) + (py - oy) * (py - oy)
		if best_pid == "" or d < best_dist - 1e-6 or (absf(d - best_dist) <= 1e-6 and pid < best_pid):
			best_dist = d
			best_pid = pid
	return best_pid


static func _bordering_great_sects(db: WorldDB, sid: String, gd: GameData = null) -> Dictionary:
	var out: Dictionary = {}
	if db == null or sid == "":
		return out
	var my_rids: Dictionary = {}
	var my_cids: Dictionary = {}
	var holder_by_cid: Dictionary = {}
	var holder_by_rid: Dictionary = {}
	for raw_r in db.table_view("regions").values():
		if not (raw_r is Dictionary):
			continue
		var r: Dictionary = raw_r as Dictionary
		var rid: String = str(r.get("id", ""))
		var h: String = str(r.get("holder", "")).strip_edges()
		var cid: int = int(r.get("continent_id", -1))
		if rid != "":
			holder_by_rid[rid] = h
		if cid >= 0:
			holder_by_cid[cid] = h
		if h == sid:
			if rid != "":
				my_rids[rid] = true
			if cid >= 0:
				my_cids[cid] = true
	# 1. ContinentData region neighbour graph.
	if gd != null and gd.registry != null and gd.registry.has_file(ContinentData.DATA_FILE) and not my_cids.is_empty():
		for cr in Array(gd.file(ContinentData.DATA_FILE).get("regions", [])):
			if not (cr is Dictionary):
				continue
			var cr_id: int = int((cr as Dictionary).get("id", -1))
			if not my_cids.has(cr_id):
				continue
			for nb in Array((cr as Dictionary).get("neighbours", [])):
				var nb_cid: int = int((nb as Dictionary).get("region", -1)) if nb is Dictionary else int(nb)
				var nb_h: String = str(holder_by_cid.get(nb_cid, ""))
				if nb_h != "" and nb_h != sid:
					out[nb_h] = true
	# 2. Cross-region place links (also covers synthetic unit-test fixtures).
	if not my_rids.is_empty():
		var places_tbl: Dictionary = db.table_view("places")
		for raw_pl in places_tbl.values():
			if not (raw_pl is Dictionary):
				continue
			var pl: Dictionary = raw_pl as Dictionary
			var pr: String = str(pl.get("region_id", ""))
			if not my_rids.has(pr):
				continue
			for raw_lk in Array(pl.get("links", [])):
				var to_pid: String = str((raw_lk as Dictionary).get("to", "")) if raw_lk is Dictionary else str(raw_lk)
				var to_pl_v: Variant = places_tbl.get(to_pid, null)
				if to_pl_v is Dictionary:
					var to_rid: String = str((to_pl_v as Dictionary).get("region_id", ""))
					var to_h: String = str(holder_by_rid.get(to_rid, ""))
					if to_h != "" and to_h != sid:
						out[to_h] = true
	return out


static func _settle_demoted_sect_wars(db: WorldDB, sid: String, year: int) -> void:
	if db == null or sid == "":
		return
	var w_rec: Dictionary = db.get_record("world", WorldLedgers.WARS_WORLD_ID)
	if not w_rec.is_empty() and w_rec.get("wars") is Array:
		var kept: Array = []
		var changed: bool = false
		for raw_w in w_rec["wars"] as Array:
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var wa: String = str(w.get("a", ""))
			var wd: String = str(w.get("d", ""))
			if wa == sid or wd == sid:
				changed = true
				var opp_id: String = wd if wa == sid else wa
				if opp_id != "" and db.has_record("sects", opp_id):
					var opp: Dictionary = db.get_record("sects", opp_id)
					var owars: Array = Array(opp.get("wars", [])).duplicate()
					owars.erase(sid)
					opp["wars"] = owars
					var orel: Dictionary = (opp.get("relation", {}) as Dictionary).duplicate() if opp.get("relation") is Dictionary else {}
					orel[sid] = "peace"
					opp["relation"] = orel
					var otr: Dictionary = (opp.get("truce", {}) as Dictionary).duplicate() if opp.get("truce") is Dictionary else {}
					otr[sid] = 0
					opp["truce"] = otr
					db.put("sects", opp)
				var wid: String = str(w.get("id", "")).strip_edges()
				if wid != "":
					WorldLedgers.record_war(db, {
						"war_id": wid,
						"source_id": "w_wars:" + wid,
						"status": "ended",
						"end_year": year,
						"end_season": 0,
						"outcome": "dissolved",
						"treaty_kind": "sect_demoted",
					})
			else:
				kept.append(w)
		if changed:
			w_rec["wars"] = kept
			db.put("world", w_rec)
	# Also clear any stray war back-references on active sects.
	for raw_s in db.all("sects"):
		if raw_s is Dictionary:
			var s: Dictionary = raw_s as Dictionary
			var osid: String = str(s.get("id", ""))
			if osid == "" or osid == sid:
				continue
			var swars: Array = Array(s.get("wars", []))
			if swars.has(sid):
				var s_mut: Dictionary = db.get_record("sects", osid)
				var sw2: Array = Array(s_mut.get("wars", [])).duplicate()
				sw2.erase(sid)
				s_mut["wars"] = sw2
				var srel: Dictionary = (s_mut.get("relation", {}) as Dictionary).duplicate() if s_mut.get("relation") is Dictionary else {}
				srel[sid] = "peace"
				s_mut["relation"] = srel
				db.put("sects", s_mut)


static func _maybe_restore_evicted_place(db: WorldDB, ruins: Array, pl_id: String) -> void:
	if pl_id == "" or not db.has_record("places", pl_id):
		return
	for raw_r in ruins:
		if raw_r is Dictionary:
			var r: Dictionary = raw_r as Dictionary
			if bool(r.get("map_active", true)) and str(r.get("place_id", "")) == pl_id:
				return
	var pl: Dictionary = db.get_record("places", pl_id)
	var st: String = str(pl.get("status", ""))
	if st == "ruined" or st == "scarred_landmark":
		pl["status"] = "wild"
		db.put("places", pl)


static func _normalize_ruin_kind(kind: String) -> String:
	var k: String = kind.strip_edges().to_lower()
	match k:
		"sect_fall", "fallen_great_sect":
			return "sect_fall"
		"mega_battle":
			return "mega_battle"
		"ht_fall", "hoa_than_fall":
			return "ht_fall"
		"god_shatter":
			return "god_shatter"
	return ""


static func _count_recent_ruins(ruins: Array, year: int, window_years: int) -> int:
	var cnt: int = 0
	for raw_r in ruins:
		if raw_r is Dictionary and year - int((raw_r as Dictionary).get("year", -9999)) <= window_years:
			cnt += 1
	return cnt


static func _count_recent_wars(wars: Array, year: int, window_years: int) -> int:
	var cnt: int = 0
	for raw_w in wars:
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var ey: int = int(w.get("end_year", -1))
		if ey < 0 or year - ey <= window_years:
			cnt += 1
	return cnt
