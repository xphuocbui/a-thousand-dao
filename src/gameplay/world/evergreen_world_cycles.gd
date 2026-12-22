class_name EvergreenWorldCycles
extends RefCounted
## Post-1250 / post-1350 deterministic live-state-parameterized evergreen macro-cycles
## (Council Polish Plan Wave 4, Decision D12 Path A).
##
## Cures the Year-1350 silence cliff by running four repeatable continental cycles forever,
## parameterized by live WorldDB state (ruling sects, unclaimed lost relics, active wars,
## low-loyalty frontiers, markets, Great Sect seats, rising living contenders, and prior-cycle
## chronicle memory) with zero perturbation to [WorldTicker]'s tick RNG stream.
##
## Persistent state is stored in `WorldDB` table `"world"` under [constant WORLD_STATE_ID]
## (`"w_evergreen_cycles"`) so every save/load round-trip is 100% deterministic and idempotent.
##
## Cycles:
## 1. `secret_realm` (60-100y, start 1250): Cyclic Secret Realm Openings (`Bí Cảnh Bách Niên Nhất Khai`)
##    rotating across major Secret Domains & fallen-sect ruins.
## 2. `beast_tide` (40-60y, start 1250): Beast Tides (`Thú Triều`) & Demonic Incursions targeting
##    high-tension / war / low-loyalty frontier regions.
## 3. `grand_gathering` (25-40y, start 1250): Alternating Continental Grand Auctions (`Đấu Giá Hội`)
##    across market places and Great Sect Tournaments (`Đại Hội Tông Môn`) across Great Sect seats.
## 4. `prodigy_wave` (15-25y, start 1295): Generational Prodigy & Succession Waves promoting 1-2
##    promising young living non-player cultivators (`age <= 35`).

const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _QueryMarket = preload("res://src/gameplay/session/query_market.gd")
const _MarketAuctionsBidding = preload("res://src/gameplay/economy/market_auctions_bidding.gd")
const _MarketAuctionsPool = preload("res://src/gameplay/economy/market_auctions_pool.gd")

const DEFAULT_TOURNAMENT_CHALLENGE_WINDOW := 4
const DEFAULT_BEAST_TIDE_HAZARD_MULT := 1.5
const DEFAULT_DEMONIC_INCURSION_HAZARD_MULT := 1.65
const DEFAULT_BEAST_TIDE_DANGER_BONUS := 1
const ROGUE_CULTIVATOR_LABEL_VI := "Tán Tu"
const ROGUE_CULTIVATOR_LABEL_EN := "Rogue Cultivator"


## Returns the locale-appropriate rogue cultivator sect fallback label (`"Rogue Cultivator"` in EN,
## `"Tán Tu"` in VI) so tournament champion labels stay clean at the render boundary.
static func rogue_cultivator_label(is_en: bool = false) -> String:
	return ROGUE_CULTIVATOR_LABEL_EN if is_en else ROGUE_CULTIVATOR_LABEL_VI


## Formats a tournament champion / incumbent display label for [param is_en], replacing the
## canonical Vietnamese rogue fallback `(Tán Tu)` with `(Rogue Cultivator)` under English locale.
static func localize_champion_label(label: String, is_en: bool) -> String:
	if not is_en or label.is_empty():
		return label
	var out: String = label
	if out.contains("(Tán Tu)"):
		out = out.replace("(Tán Tu)", "(Rogue Cultivator)")
	if out.contains(", Tán Tu)"):
		out = out.replace(", Tán Tu)", ", Rogue Cultivator)")
	if out.contains("Tán Tu Liên Minh"):
		out = out.replace("Tán Tu Liên Minh", "Rogue Cultivator League")
	if out.strip_edges() == ROGUE_CULTIVATOR_LABEL_VI:
		out = ROGUE_CULTIVATOR_LABEL_EN
	return out

## WorldDB `"world"` record id storing persistent evergreen cycle history and memory.
const WORLD_STATE_ID := "w_evergreen_cycles"
## Canonical `world:w_npc_arcs.actor_claims` reservation owner for `EvergreenWorldCycles` (`ADR-0017` D5.1).
const CLAIM_OWNER := "evergreen"

const CYCLE_SECRET_REALM := "secret_realm"
const CYCLE_BEAST_TIDE := "beast_tide"
const CYCLE_GRAND_GATHERING := "grand_gathering"
const CYCLE_PRODIGY_WAVE := "prodigy_wave"

const CYCLE_ORDER := [
	CYCLE_SECRET_REALM,
	CYCLE_BEAST_TIDE,
	CYCLE_GRAND_GATHERING,
	CYCLE_PRODIGY_WAVE,
]

## Canonical schedule definitions: `{start_year, initial_min, initial_max, min_gap, max_gap}`.
const CYCLE_SCHEDULE := {
	CYCLE_SECRET_REALM: {
		"start_year": 1250,
		"initial_min": 10,
		"initial_max": 50,
		"min_gap": 60,
		"max_gap": 100,
	},
	CYCLE_BEAST_TIDE: {
		"start_year": 1250,
		"initial_min": 5,
		"initial_max": 25,
		"min_gap": 40,
		"max_gap": 60,
	},
	CYCLE_GRAND_GATHERING: {
		"start_year": 1250,
		"initial_min": 5,
		"initial_max": 20,
		"min_gap": 25,
		"max_gap": 40,
	},
	CYCLE_PRODIGY_WAVE: {
		"start_year": 1295,
		"initial_min": 1,
		"initial_max": 11,
		"min_gap": 15,
		"max_gap": 25,
	},
}

const CANON_SECRET_REALM_NAMES := [
	"Thiết Mã Cảnh",
	"Phù Tang Cảnh",
	"Đào Nguyên Cảnh",
]

const PRODIGY_MAX_AGE := 35.0
const PRODIGY_MAX_COUNT := 2


## Returns a deep copy of the persisted `world:w_evergreen_cycles` state record from [param db].
static func state(db: WorldDB) -> Dictionary:
	return _empty_state() if db == null else _load_state(db)


## Pure read query returning live active evergreen cycles for `GameSession` / `MapScreen`
## (Council P0-7, Codex GP16, Codex GP20). When [param current_abs_season] `>= 0`, filters
## out expired entries. Optional [param cycle_filter] matches either `cycle_id` or `kind`.
static func get_active_cycles(
	db: WorldDB, current_abs_season: int = -1, cycle_filter: String = ""
) -> Array:
	if db == null or not db.has_record("world", WORLD_STATE_ID):
		return []
	var raw_ac_v: Variant = db.peek_record("world", WORLD_STATE_ID).get("active_cycles", null)
	var raw_active: Array = raw_ac_v as Array if raw_ac_v is Array else []
	var out: Array = []
	for raw_entry in raw_active:
		if not (raw_entry is Dictionary):
			continue
		var entry: Dictionary = raw_entry as Dictionary
		var exp_s: int = int(entry.get("expires_season", -1))
		if current_abs_season >= 0 and exp_s >= 0 and current_abs_season >= exp_s:
			continue
		if str(entry.get("status", "active")) == "settled" and current_abs_season >= 0 and exp_s >= 0 and current_abs_season >= exp_s:
			continue
		if cycle_filter != "":
			if str(entry.get("cycle_id", "")) != cycle_filter and str(entry.get("kind", "")) != cycle_filter:
				continue
		out.append(entry.duplicate(true))
	return out


## Pure read helper returning active Beast Tide / Demonic Incursion travel & defense modifiers
## for [param region_id] (or `{active: false, hazard_mult: 1.0, danger_bonus: 0, defense_quest_tag: ""}`).
## Requires explicit [param current_abs_season] `>= 0` so expired tides are strictly rejected and never stay permanent.
static func beast_tide_modifiers_for_region(
	db: WorldDB, region_id: String, current_abs_season: int = -1
) -> Dictionary:
	var none := {
		"active": false,
		"kind": "",
		"hazard_mult": 1.0,
		"danger_bonus": 0,
		"defense_quest_tag": "",
		"expires_season": -1,
		"place_id": "",
	}
	if db == null or region_id == "" or current_abs_season < 0:
		return none
	for entry_v in get_active_cycles(db, current_abs_season, CYCLE_BEAST_TIDE):
		var entry: Dictionary = entry_v as Dictionary
		if str(entry.get("region_id", "")) == region_id:
			return {
				"active": true,
				"kind": str(entry.get("crisis_kind", entry.get("kind", "beast_tide"))),
				"hazard_mult": float(entry.get("hazard_mult", DEFAULT_BEAST_TIDE_HAZARD_MULT)),
				"danger_bonus": int(entry.get("danger_bonus", DEFAULT_BEAST_TIDE_DANGER_BONUS)),
				"defense_quest_tag": str(entry.get("defense_quest_tag", "")),
				"expires_season": int(entry.get("expires_season", -1)),
				"place_id": str(entry.get("place_id", "")),
			}
	var reg: Dictionary = db.peek_record("regions", region_id)
	if not reg.is_empty() and reg.get("crisis_pressure") is Dictionary:
		var cp: Dictionary = reg["crisis_pressure"] as Dictionary
		var exp_s: int = int(cp.get("expires_season", -1))
		if exp_s >= 0 and current_abs_season < exp_s:
			return {
				"active": true,
				"kind": str(cp.get("kind", "beast_tide")),
				"hazard_mult": float(cp.get("hazard_mult", DEFAULT_BEAST_TIDE_HAZARD_MULT)),
				"danger_bonus": int(cp.get("danger_bonus", DEFAULT_BEAST_TIDE_DANGER_BONUS)),
				"defense_quest_tag": str(cp.get("defense_quest_tag", "")),
				"expires_season": exp_s,
				"place_id": str(cp.get("place_id", "")),
			}
	return none


static func _cycles_cfg(gd: GameData) -> Dictionary:
	if gd == null:
		return {}
	var wg: Dictionary = gd.world_gen()
	var ec_v: Variant = wg.get("evergreen_cycles", null)
	return ec_v as Dictionary if ec_v is Dictionary else {}


static func _schedule_for(cycle_id: String, gd: GameData = null) -> Dictionary:
	var base: Dictionary = CYCLE_SCHEDULE.get(cycle_id, {}) as Dictionary
	if base.is_empty():
		return {}
	var out: Dictionary = base.duplicate(true)
	var ec: Dictionary = _cycles_cfg(gd)
	var c_v: Variant = ec.get(cycle_id, null)
	if c_v is Dictionary:
		var c_cfg: Dictionary = c_v as Dictionary
		if c_cfg.has("start_year"):
			out["start_year"] = int(c_cfg["start_year"])
		if c_cfg.has("min_years") or c_cfg.has("min_gap"):
			out["min_gap"] = maxi(1, int(c_cfg.get("min_years", c_cfg.get("min_gap", out.min_gap))))
		if c_cfg.has("max_years") or c_cfg.has("max_gap"):
			out["max_gap"] = maxi(int(out.min_gap), int(c_cfg.get("max_years", c_cfg.get("max_gap", out.max_gap))))
		if c_cfg.has("initial_min"):
			out["initial_min"] = maxi(0, int(c_cfg["initial_min"]))
		if c_cfg.has("initial_max"):
			out["initial_max"] = maxi(int(out.initial_min), int(c_cfg["initial_max"]))
	return out


static func _min_start_year(gd: GameData) -> int:
	var best: int = 1250
	for cid in CYCLE_ORDER:
		var cfg: Dictionary = _schedule_for(cid, gd)
		if not cfg.is_empty():
			best = mini(best, int(cfg.start_year))
	return best


static func _parse_season_index(raw_s: Variant) -> int:
	if raw_s is int or raw_s is float:
		return clampi(int(raw_s), 0, 3)
	match str(raw_s).strip_edges().to_lower():
		"spring", "xuan", "xuân", "0":
			return 0
		"summer", "ha", "hạ", "1":
			return 1
		"autumn", "fall", "thu", "2":
			return 2
		"winter", "dong", "đông", "3":
			return 3
	return 0


static func _effective_schedule_gaps(cfg: Dictionary, crisis_freq_mult: float) -> Dictionary:
	var init_lo: int = int(cfg.initial_min)
	var init_hi: int = int(cfg.initial_max)
	var min_gap: int = int(cfg.min_gap)
	var max_gap: int = int(cfg.max_gap)
	if not is_equal_approx(crisis_freq_mult, 1.0):
		var eff_m: float = clampf(crisis_freq_mult, 0.5, 2.5)
		init_lo = maxi(1, roundi(float(init_lo) / eff_m))
		init_hi = maxi(init_lo, roundi(float(init_hi) / eff_m))
		min_gap = maxi(2, roundi(float(min_gap) / eff_m))
		max_gap = maxi(min_gap, roundi(float(max_gap) / eff_m))
	return {
		"init_lo": init_lo,
		"init_span": maxi(1, init_hi - init_lo + 1),
		"min_gap": min_gap,
		"gap_span": maxi(1, max_gap - min_gap + 1),
	}


## Deterministic schedule lookup: returns the scheduled cycle index (`>= 0`) when [param year]
## matches a scheduled fire year for [param cycle_id] under [param seed_str], else `-1`.
## Optional [param crisis_freq_mult] scales cycle cadence inversely when `!= 1.0` (strict no-op at `1.0`).
## Purely hashed; zero RNG draws.
static func cycle_index_for_year(
	seed_str: String,
	cycle_id: String,
	year: int,
	gd: GameData = null,
	crisis_freq_mult: float = 1.0
) -> int:
	if not CYCLE_SCHEDULE.has(cycle_id):
		return -1
	var cfg: Dictionary = _schedule_for(cycle_id, gd)
	var start_y: int = int(cfg.start_year)
	if year < start_y:
		return -1
	var s_key: String = seed_str if seed_str != "" else "default"
	var gaps: Dictionary = _effective_schedule_gaps(cfg, crisis_freq_mult)
	var init_lo: int = int(gaps.init_lo)
	var init_span: int = int(gaps.init_span)
	var min_gap: int = int(gaps.min_gap)
	var gap_span: int = int(gaps.gap_span)
	var cur_y: int = start_y + init_lo + int(RngUtils.stable_hash("%s:eg:%s:0" % [s_key, cycle_id]) % init_span)
	var idx: int = 0
	while cur_y < year:
		idx += 1
		cur_y += min_gap + int(RngUtils.stable_hash("%s:eg:%s:%d" % [s_key, cycle_id, idx]) % gap_span)
	return idx if cur_y == year else -1


## Returns the next scheduled fire year strictly after [param after_year] for [param cycle_id].
## Optional [param crisis_freq_mult] scales cycle cadence inversely when `!= 1.0` (strict no-op at `1.0`).
static func next_cycle_year(
	seed_str: String,
	cycle_id: String,
	after_year: int,
	gd: GameData = null,
	crisis_freq_mult: float = 1.0
) -> int:
	if not CYCLE_SCHEDULE.has(cycle_id):
		return -1
	var cfg: Dictionary = _schedule_for(cycle_id, gd)
	var start_y: int = int(cfg.start_year)
	var s_key: String = seed_str if seed_str != "" else "default"
	var gaps: Dictionary = _effective_schedule_gaps(cfg, crisis_freq_mult)
	var init_lo: int = int(gaps.init_lo)
	var init_span: int = int(gaps.init_span)
	var min_gap: int = int(gaps.min_gap)
	var gap_span: int = int(gaps.gap_span)
	var cur_y: int = start_y + init_lo + int(RngUtils.stable_hash("%s:eg:%s:0" % [s_key, cycle_id]) % init_span)
	var idx: int = 0
	while cur_y <= after_year:
		idx += 1
		cur_y += min_gap + int(RngUtils.stable_hash("%s:eg:%s:%d" % [s_key, cycle_id, idx]) % gap_span)
	return cur_y


## Advances all four evergreen macro-cycles for ([param year], [param season]).
## Evaluates due natural macro-cycles in Spring (`season == 0`) starting at configured `start_year` (default 1250),
## and ALWAYS ticks, settles, and prunes active forced cycles, deferred pending auctions, and open Sect Tournaments
## regardless of `year < _min_start_year(gd)` (`ADR-0017` §2.3, `AC-OG-21`). Consumes zero draws from caller RNG.
## Appends logged WorldDB event ids to [param news] (when non-null) and returns logged ids.
static func tick_season(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	seed_str: String = "",
	news: Variant = null,
	builds: BuildGenerator = null,
	player_id: String = ""
) -> Array:
	if db == null or gd == null or season < 0 or season > 3:
		return []
	var allow_natural: bool = year >= _min_start_year(gd)
	var has_existing_state: bool = db.has_record("world", WORLD_STATE_ID)
	if not allow_natural and not has_existing_state:
		return []
	var resolved_seed: String = seed_str
	if resolved_seed == "" and db.has_record("world", "w_meta"):
		resolved_seed = str(db.peek_record("world", "w_meta").get("seed", ""))
	var s_key: String = resolved_seed if resolved_seed != "" else "default"

	# Non-Spring seasons fire persisted pending Grand Auctions, settle expired open Sect Tournaments,
	# and unconditionally prune expired active_cycles (including forced pre-1250 cycles).
	if season != 0:
		if not has_existing_state:
			return []
		var st_ns: Dictionary = _load_state(db)
		var cmap_ns: Dictionary = st_ns.cycles as Dictionary
		var gg_ns: Dictionary = _ensure_cycle_state(cmap_ns, CYCLE_GRAND_GATHERING)
		var abs_s_ns: int = MapChange.abs_season(year, season, gd)
		var logged_ns: Array = []
		var dirty_ns: bool = false

		# Auto-settle expired open Sect Tournaments (natural and forced).
		var trn_res_ns: Dictionary = _tick_expired_tournaments(db, gd, year, season, abs_s_ns, st_ns, gg_ns)
		for trn_eid_ns in Array(trn_res_ns.eids):
			logged_ns.append(trn_eid_ns)
			if news is Array:
				(news as Array).append(trn_eid_ns)
		if bool(trn_res_ns.dirty):
			dirty_ns = true

		# Fire due pending Grand Auctions (natural and forced).
		var pa_res_ns: Dictionary = _tick_pending_auctions(db, gd, year, season, abs_s_ns, s_key, st_ns, gg_ns)
		for pa_eid_ns in Array(pa_res_ns.eids):
			logged_ns.append(pa_eid_ns)
			if news is Array:
				(news as Array).append(pa_eid_ns)
		if bool(pa_res_ns.dirty):
			dirty_ns = true

		if not Array(st_ns.get("active_cycles", [])).is_empty():
			if _prune_expired_active_cycles(st_ns, abs_s_ns, db):
				dirty_ns = true

		if dirty_ns:
			cmap_ns[CYCLE_GRAND_GATHERING] = gg_ns
			_persist_state(db, st_ns, cmap_ns)
		return logged_ns

	var abs_season: int = MapChange.abs_season(year, season, gd)
	var eff_player_id_pre: String = player_id if player_id != "" else db.player_id()
	var omen_eids: Array = _tick_jittered_era_omens(db, year, season, s_key, eff_player_id_pre, news)
	var base_crisis_mult: float = StorytellerRules.mult(db, "crisis_freq_mult", gd)
	var era_crisis_mult: float = DynamicAgesEngine.active_modifier(db, "crisis_mult", gd)
	var era_sr_mult: float = DynamicAgesEngine.active_modifier(db, "secret_realm_mult", gd)
	var due_cycles: Array = []
	if allow_natural:
		for cid in CYCLE_ORDER:
			var cid_mult: float = base_crisis_mult * (
				era_sr_mult if cid == CYCLE_SECRET_REALM else era_crisis_mult
			)
			var cidx: int = cycle_index_for_year(s_key, cid, year, gd, cid_mult)
			if cidx >= 0:
				due_cycles.append({"id": cid, "idx": cidx})
	if due_cycles.is_empty():
		if not has_existing_state:
			return omen_eids
		var st_idle: Dictionary = _load_state(db)
		var cmap_idle: Dictionary = st_idle.cycles as Dictionary
		var gg_idle: Dictionary = _ensure_cycle_state(cmap_idle, CYCLE_GRAND_GATHERING)
		var logged_idle: Array = omen_eids.duplicate()
		var dirty_idle: bool = false

		var trn_res_idle: Dictionary = _tick_expired_tournaments(db, gd, year, season, abs_season, st_idle, gg_idle)
		for trn_eid_idle in Array(trn_res_idle.eids):
			logged_idle.append(trn_eid_idle)
			if news is Array:
				(news as Array).append(trn_eid_idle)
		if bool(trn_res_idle.dirty):
			dirty_idle = true

		var pa_res_idle: Dictionary = _tick_pending_auctions(db, gd, year, season, abs_season, s_key, st_idle, gg_idle)
		for pa_eid_idle in Array(pa_res_idle.eids):
			logged_idle.append(pa_eid_idle)
			if news is Array:
				(news as Array).append(pa_eid_idle)
		if bool(pa_res_idle.dirty):
			dirty_idle = true

		if not Array(st_idle.get("active_cycles", [])).is_empty():
			if _prune_expired_active_cycles(st_idle, abs_season, db):
				dirty_idle = true

		if dirty_idle:
			cmap_idle[CYCLE_GRAND_GATHERING] = gg_idle
			_persist_state(db, st_idle, cmap_idle)
		return logged_idle
	if db.has_dirty_ages():
		db.flush_all_ages()

	var st: Dictionary = _load_state(db)
	var cycles_map: Dictionary = st.cycles as Dictionary
	var eff_player_id: String = eff_player_id_pre
	var logged: Array = omen_eids.duplicate()
	var dirty: bool = false

	# Settle any previously open Sect Tournaments & fire due pending auctions before firing new cycles.
	if cycles_map.has(CYCLE_GRAND_GATHERING) or not Array(st.get("forced_tournaments", [])).is_empty() or not Array(st.get("forced_pending_auctions", [])).is_empty():
		var gg_pre: Dictionary = _ensure_cycle_state(cycles_map, CYCLE_GRAND_GATHERING)
		var trn_res_pre: Dictionary = _tick_expired_tournaments(db, gd, year, season, abs_season, st, gg_pre)
		for pre_trn_eid in Array(trn_res_pre.eids):
			logged.append(pre_trn_eid)
			if news is Array:
				(news as Array).append(pre_trn_eid)
		if bool(trn_res_pre.dirty):
			cycles_map[CYCLE_GRAND_GATHERING] = gg_pre
			dirty = true
		var pa_res_pre: Dictionary = _tick_pending_auctions(db, gd, year, season, abs_season, s_key, st, gg_pre)
		for pre_pa_eid in Array(pa_res_pre.eids):
			logged.append(pre_pa_eid)
			if news is Array:
				(news as Array).append(pre_pa_eid)
		if bool(pa_res_pre.dirty):
			cycles_map[CYCLE_GRAND_GATHERING] = gg_pre
			dirty = true

	for entry in due_cycles:
		var cid: String = str((entry as Dictionary).id)
		var cidx: int = int((entry as Dictionary).idx)
		var cstate: Dictionary = _ensure_cycle_state(cycles_map, cid)
		var fired: Dictionary = cstate.fired as Dictionary
		var yr_k: String = str(year)
		if fired.has(yr_k):
			continue
		var last_fired_y: int = int(cstate.get("last_year", -1))
		if last_fired_y >= 0 and year <= last_fired_y:
			continue

		if cid == CYCLE_GRAND_GATHERING:
			var existing_pa: Variant = cstate.get("pending_auction", null)
			if existing_pa is Dictionary and not (existing_pa as Dictionary).is_empty():
				if int((existing_pa as Dictionary).get("year", -1)) == year:
					continue
				cstate.erase("pending_auction")
				dirty = true

		var eid: String = ""
		match cid:
			CYCLE_SECRET_REALM:
				eid = _fire_secret_realm(db, gd, year, season, abs_season, s_key, cidx, st, cstate, eff_player_id)
			CYCLE_BEAST_TIDE:
				eid = _fire_beast_tide(db, gd, year, season, abs_season, s_key, cidx, st, cstate)
			CYCLE_GRAND_GATHERING:
				var gg_res: Dictionary = _fire_grand_gathering(db, gd, year, season, abs_season, s_key, cidx, st, cstate, eff_player_id)
				eid = str(gg_res.get("eid", ""))
				if bool(gg_res.get("deferred", false)):
					cycles_map[cid] = cstate
					dirty = true
			CYCLE_PRODIGY_WAVE:
				eid = _fire_prodigy_wave(db, gd, year, season, abs_season, s_key, cidx, st, cstate, builds, eff_player_id)

		if eid != "":
			fired[yr_k] = eid
			cstate["count"] = int(cstate.get("count", 0)) + 1
			cstate["last_year"] = year
			cstate["last_idx"] = cidx
			cycles_map[cid] = cstate
			logged.append(eid)
			if news is Array:
				(news as Array).append(eid)
			dirty = true

	if not Array(st.get("active_cycles", [])).is_empty():
		if _prune_expired_active_cycles(st, abs_season, db):
			dirty = true

	if dirty:
		_persist_state(db, st, cycles_map)

	return logged


## Canonical public sandbox mutator (`ADR-0017` §2.3, `AC-OG-21`): immediately forces an evergreen world
## cycle (`secret_realm`, `beast_tide`, `demonic_incursion`, `grand_gathering`, `grand_auction`,
## `sect_tournament`, or `prodigy_wave`) targeting [param region_id] (when non-empty) at [param abs_season].
## Writes a persisted forced-override entry into `world:w_evergreen_cycles` with a distinct forced entry id
## so seed-scheduled `next_cycle_year()` / natural triggers never overwrite or fight it, and works cleanly
## both before and after Year 1250.
static func force_cycle(
	db: WorldDB,
	gd: GameData,
	cycle_id: String,
	region_id: String,
	abs_season: int,
	opts: Dictionary = {}
) -> Dictionary:
	if db == null or gd == null:
		return {"ok": false, "reason": "invalid_args"}
	var raw_id: String = cycle_id.strip_edges().to_lower()
	var canonical_id: String = ""
	var subkind: String = str(opts.get("subkind", "")).strip_edges().to_lower()
	match raw_id:
		CYCLE_SECRET_REALM:
			canonical_id = CYCLE_SECRET_REALM
			subkind = CYCLE_SECRET_REALM
		CYCLE_BEAST_TIDE:
			canonical_id = CYCLE_BEAST_TIDE
			if subkind == "":
				subkind = "beast_tide"
		"demonic_incursion":
			canonical_id = CYCLE_BEAST_TIDE
			subkind = "demonic_incursion"
		CYCLE_GRAND_GATHERING:
			canonical_id = CYCLE_GRAND_GATHERING
		"grand_auction":
			canonical_id = CYCLE_GRAND_GATHERING
			subkind = "grand_auction"
		"sect_tournament":
			canonical_id = CYCLE_GRAND_GATHERING
			subkind = "sect_tournament"
		CYCLE_PRODIGY_WAVE:
			canonical_id = CYCLE_PRODIGY_WAVE
			subkind = CYCLE_PRODIGY_WAVE
		_:
			return {"ok": false, "reason": "unknown_cycle_id", "cycle_id": cycle_id}

	var clean_reg: String = region_id.strip_edges()
	if clean_reg != "" and not db.has_record("regions", clean_reg):
		return {"ok": false, "reason": "unknown_region", "region_id": region_id}

	if db.has_dirty_ages():
		db.flush_all_ages()

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var eff_abs: int = maxi(0, abs_season)
	@warning_ignore("integer_division")
	var year: int = int(eff_abs / spy)
	var season: int = posmod(eff_abs, spy)
	var resolved_seed: String = str(opts.get("seed_str", ""))
	if resolved_seed == "" and db.has_record("world", "w_meta"):
		resolved_seed = str(db.peek_record("world", "w_meta").get("seed", ""))
	var s_key: String = resolved_seed if resolved_seed != "" else "default"
	var eff_player_id: String = str(opts.get("player_id", ""))
	if eff_player_id == "":
		eff_player_id = db.player_id()
	var cause_ref: String = str(opts.get("cause_ref", "")).strip_edges()
	var builds: BuildGenerator = opts.get("builds", null) as BuildGenerator if opts.get("builds") is BuildGenerator else null

	var st: Dictionary = _load_state(db)
	var cycles_map: Dictionary = st.cycles as Dictionary
	var cstate: Dictionary = _ensure_cycle_state(cycles_map, canonical_id)
	var forced_seq: int = int(st.get("forced_seq", 0)) + 1
	st["forced_seq"] = forced_seq
	var forced_idx: int = -forced_seq
	var prefix_map := {
		CYCLE_SECRET_REALM: "sr",
		CYCLE_BEAST_TIDE: "bt",
		CYCLE_GRAND_GATHERING: "gg",
		CYCLE_PRODIGY_WAVE: "pw",
	}
	var entry_id: String = "forced_%s_%d" % [str(prefix_map.get(canonical_id, "cy")), forced_seq]
	if canonical_id == CYCLE_GRAND_GATHERING:
		if subkind == "sect_tournament":
			entry_id = "forced_trn_%d" % forced_seq
		elif subkind == "grand_auction":
			entry_id = "forced_ga_%d" % forced_seq

	var fopts := {
		"forced": true,
		"entry_id": entry_id,
		"region_id": clean_reg,
		"cause_ref": cause_ref,
		"mode": subkind,
		"duration_seasons": int(opts.get("duration_seasons", 0)),
	}

	var eid: String = ""
	var is_deferred: bool = false
	var resolved_kind: String = subkind
	match canonical_id:
		CYCLE_SECRET_REALM:
			resolved_kind = "secret_realm"
			eid = _fire_secret_realm(db, gd, year, season, eff_abs, s_key, forced_idx, st, cstate, eff_player_id, fopts)
		CYCLE_BEAST_TIDE:
			resolved_kind = "demonic_incursion" if subkind == "demonic_incursion" else "beast_tide"
			eid = _fire_beast_tide(db, gd, year, season, eff_abs, s_key, forced_idx, st, cstate, fopts)
		CYCLE_GRAND_GATHERING:
			var want_trn: bool = (
				subkind == "sect_tournament"
				or (subkind == "" and (int(cstate.get("count", 0)) % 2) == 1)
			)
			if want_trn:
				resolved_kind = "sect_tournament"
				entry_id = "forced_trn_%d" % forced_seq
				fopts["entry_id"] = entry_id
				eid = _fire_sect_tournament(db, gd, year, season, eff_abs, s_key, forced_idx, st, cstate, eff_player_id, fopts)
			else:
				resolved_kind = "grand_auction"
				entry_id = "forced_ga_%d" % forced_seq
				fopts["entry_id"] = entry_id
				var defer_s: int = int(opts.get("defer_to_season", -1))
				var mk_place: Dictionary = _pick_forced_auction_place(db, gd, clean_reg, s_key, forced_seq)
				if mk_place.is_empty():
					return {"ok": false, "reason": "no_valid_target", "cycle_id": canonical_id}
				var pa_rec := {
					"year": year if (defer_s < 0 or defer_s >= season) else year + 1,
					"season": clampi(defer_s, 0, spy - 1) if defer_s >= 0 else season,
					"cycle_index": forced_idx,
					"place_id": str(mk_place.get("id", "")),
					"place_continent_id": int(mk_place.get("continent_id", -1)),
					"place_name": str(mk_place.get("name", "")),
					"forced": true,
					"entry_id": entry_id,
					"cause_ref": cause_ref,
				}
				if defer_s >= 0 and (int(pa_rec["year"]) != year or int(pa_rec["season"]) != season):
					var fpa_arr: Array = Array(st.get("forced_pending_auctions", []))
					fpa_arr.append(pa_rec)
					st["forced_pending_auctions"] = fpa_arr
					is_deferred = true
				else:
					eid = _emit_grand_auction(db, gd, year, season, eff_abs, s_key, forced_idx, st, cstate, pa_rec, fopts)
		CYCLE_PRODIGY_WAVE:
			resolved_kind = "prodigy_wave"
			eid = _fire_prodigy_wave(db, gd, year, season, eff_abs, s_key, forced_idx, st, cstate, builds, eff_player_id, fopts)

	if eid == "" and not is_deferred:
		return {"ok": false, "reason": "no_valid_target", "cycle_id": canonical_id, "region_id": clean_reg}

	# Record persisted forced override without clobbering natural schedule cstate.fired[year] / last_idx.
	var ov_arr: Array = Array(st.get("forced_overrides", []))
	ov_arr.append({
		"id": entry_id,
		"cycle_id": canonical_id,
		"kind": resolved_kind,
		"region_id": clean_reg,
		"abs_season": eff_abs,
		"year": year,
		"season": season,
		"event_id": eid,
		"cause_ref": cause_ref,
		"deferred": is_deferred,
		"forced": true,
	})
	if ov_arr.size() > 64:
		ov_arr = ov_arr.slice(ov_arr.size() - 64)
	st["forced_overrides"] = ov_arr
	cycles_map[canonical_id] = cstate
	_persist_state(db, st, cycles_map)

	return {
		"ok": true,
		"cycle_id": canonical_id,
		"kind": resolved_kind,
		"entry_id": entry_id,
		"region_id": clean_reg,
		"year": year,
		"season": season,
		"abs_season": eff_abs,
		"event_id": eid,
		"deferred": is_deferred,
		"forced": true,
	}


static func _tick_expired_tournaments(
	db: WorldDB, gd: GameData, year: int, season: int, abs_season: int, st: Dictionary, gg: Dictionary
) -> Dictionary:
	var eids: Array = []
	var dirty: bool = false
	var had_primary: bool = gg.get("open_tournament") is Dictionary and not (gg["open_tournament"] as Dictionary).is_empty()
	var trn_eid: String = _maybe_settle_expired_tournament(db, gd, year, season, abs_season, st, gg)
	if trn_eid != "":
		eids.append(trn_eid)
		dirty = true
	elif had_primary and not gg.has("open_tournament"):
		dirty = true

	var ft_arr: Array = Array(st.get("forced_tournaments", []))
	if not ft_arr.is_empty():
		var kept_ft: Array = []
		for raw_t in ft_arr:
			if not (raw_t is Dictionary) or (raw_t as Dictionary).is_empty():
				dirty = true
				continue
			var tmp_gg := {"open_tournament": (raw_t as Dictionary).duplicate(true)}
			var ft_eid: String = _maybe_settle_expired_tournament(db, gd, year, season, abs_season, st, tmp_gg)
			if ft_eid != "":
				eids.append(ft_eid)
				if tmp_gg.has("previous_winner"):
					gg["previous_winner"] = tmp_gg["previous_winner"]
				dirty = true
			elif not tmp_gg.has("open_tournament"):
				dirty = true
			else:
				kept_ft.append(tmp_gg["open_tournament"])
		st["forced_tournaments"] = kept_ft
	return {"eids": eids, "dirty": dirty}


static func _tick_pending_auctions(
	db: WorldDB, gd: GameData, year: int, season: int, abs_season: int, s_key: String, st: Dictionary, gg: Dictionary
) -> Dictionary:
	var eids: Array = []
	var dirty: bool = false
	var pa_v: Variant = gg.get("pending_auction", null)
	if pa_v is Dictionary and not (pa_v as Dictionary).is_empty():
		var pa: Dictionary = pa_v as Dictionary
		if int(pa.get("year", -1)) == year and int(pa.get("season", -1)) == season:
			var fired_ns: Dictionary = gg.fired as Dictionary
			var yr_k_ns: String = str(year)
			var is_forced_pa: bool = bool(pa.get("forced", false))
			if not is_forced_pa and fired_ns.has(yr_k_ns):
				gg.erase("pending_auction")
				dirty = true
			else:
				var pa_cidx: int = int(pa.get("cycle_index", 0))
				var pa_fopts: Dictionary = {
					"forced": is_forced_pa,
					"entry_id": str(pa.get("entry_id", "")),
					"cause_ref": str(pa.get("cause_ref", "")),
				} if is_forced_pa else {}
				var pa_eid: String = _emit_grand_auction(db, gd, year, season, abs_season, s_key, pa_cidx, st, gg, pa, pa_fopts)
				gg.erase("pending_auction")
				if pa_eid != "":
					if not is_forced_pa:
						fired_ns[yr_k_ns] = pa_eid
						gg["count"] = int(gg.get("count", 0)) + 1
						gg["last_year"] = year
						gg["last_idx"] = pa_cidx
					eids.append(pa_eid)
				dirty = true

	var fpa_arr: Array = Array(st.get("forced_pending_auctions", []))
	if not fpa_arr.is_empty():
		var kept_fpa: Array = []
		for raw_fpa in fpa_arr:
			if not (raw_fpa is Dictionary) or (raw_fpa as Dictionary).is_empty():
				dirty = true
				continue
			var fpa: Dictionary = raw_fpa as Dictionary
			var fy: int = int(fpa.get("year", -1))
			var fs: int = int(fpa.get("season", -1))
			if fy < year or (fy == year and fs <= season):
				var f_cidx: int = int(fpa.get("cycle_index", -1))
				var fopts := {
					"forced": true,
					"entry_id": str(fpa.get("entry_id", "")),
					"cause_ref": str(fpa.get("cause_ref", "")),
				}
				var feid: String = _emit_grand_auction(db, gd, year, season, abs_season, s_key, f_cidx, st, gg, fpa, fopts)
				if feid != "":
					eids.append(feid)
				dirty = true
			else:
				kept_fpa.append(fpa)
		st["forced_pending_auctions"] = kept_fpa
	return {"eids": eids, "dirty": dirty}


## Resolves a deterministic, Read-Only Observer-safe context tag (`preset` + optional `:mortal`)
## so authored era omens diverge cleanly across Storyteller presets and Mortal vs Observer runs
## without ever consulting `observer_watched` or `memorials`.
static func resolve_omen_context_tag(db: WorldDB, player_id: String = "") -> String:
	var preset: String = "standard"
	if db != null and db.has_record("world", "w_storyteller_rules"):
		var raw_p: String = str(db.peek_record("world", "w_storyteller_rules").get("preset", "standard")).strip_edges().to_lower()
		if raw_p != "":
			preset = raw_p
	var eff_pid: String = player_id.strip_edges()
	if eff_pid == "" and db != null:
		eff_pid = db.player_id()
	return "%s:mortal" % preset if eff_pid != "" else preset


## Deterministically jitters an authored era-omen trigger year by `±8..16` years keyed by
## `RngUtils.stable_hash(seed, preset_id, omen_id)` so different presets and seeds experience
## varied omen timing instead of identical fixed years.
static func jitter_era_omen_schedule(
	seed_str: String, preset_id: String, omen_id: String, base_year: int
) -> int:
	var s_key: String = seed_str if seed_str != "" else "default"
	var p_key: String = preset_id.strip_edges().to_lower()
	if p_key == "":
		p_key = "standard"
	var h: int = int(RngUtils.stable_hash("%s:%s:%s:omen_year" % [s_key, p_key, omen_id]))
	var mag: int = 8 + (h % 9) # [8..16]
	var sign_dir: int = -1 if (((h >> 4) & 1) == 0) else 1
	return maxi(1340, base_year + sign_dir * mag)


## Deterministically picks a jittered host region & visible place for an authored era omen keyed by
## `RngUtils.stable_hash(seed, preset_id, omen_id)` so different presets and seeds never repeat
## the same host location.
static func pick_jittered_omen_place(
	db: WorldDB, seed_str: String, preset_id: String, omen_id: String
) -> Dictionary:
	if db == null:
		return {}
	var regs: Array = db.all("regions")
	if regs.is_empty():
		return {}
	regs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var s_key: String = seed_str if seed_str != "" else "default"
	var p_key: String = preset_id.strip_edges().to_lower()
	if p_key == "":
		p_key = "standard"
	var reg: Dictionary = regs[int(RngUtils.stable_hash("%s:%s:%s:omen_reg" % [s_key, p_key, omen_id]) % regs.size())] as Dictionary
	var reg_id: String = str(reg.get("id", ""))
	var reg_name: String = str(reg.get("name", reg_id))
	var reg_places: Array = []
	for pl in db.all("places"):
		var pd: Dictionary = pl as Dictionary
		if not bool(pd.get("hidden", false)) and str(pd.get("region_id", "")) == reg_id:
			reg_places.append(pd)
	var pl_id: String = ""
	var pl_name: String = reg_name
	if not reg_places.is_empty():
		reg_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		var pl_pick: Dictionary = reg_places[int(RngUtils.stable_hash("%s:%s:%s:omen_pl" % [s_key, p_key, omen_id]) % reg_places.size())] as Dictionary
		pl_id = str(pl_pick.get("id", ""))
		pl_name = str(pl_pick.get("name", pl_id))
	return {
		"region_id": reg_id,
		"region_name": reg_name,
		"place_id": pl_id,
		"place_name": pl_name,
	}


static func _tick_jittered_era_omens(
	db: WorldDB, year: int, season: int, s_key: String, player_id: String, news: Variant
) -> Array:
	if db == null or season != 0 or year < 1330:
		return []
	var preset_tag: String = resolve_omen_context_tag(db, player_id)
	var emitted: Array = []
	var search_after: int = maxi(1349, year - 20)
	var cand_y: int = WorldTicker.next_living_era_year(s_key, search_after)
	var start_kind_base: int = int(RngUtils.stable_hash("%s:era_offset" % s_key) % 4)
	var guard_iters: int = 0
	while cand_y > 0 and cand_y <= year + 20 and guard_iters < 4:
		guard_iters += 1
		var ei: int = WorldTicker.living_era_index_for_year(s_key, cand_y)
		if ei >= 0 and ((start_kind_base + ei) % 4) == 3:
			var omen_id: String = "era_frontier_omen_%d" % ei
			var target_y: int = jitter_era_omen_schedule(s_key, preset_tag, omen_id, cand_y)
			var state_rec: Dictionary = db.peek_record("world", WorldTicker.LIVING_ERA_STATE_ID)
			var fired: Dictionary = Dictionary(state_rec.get("fired", {})).duplicate(true) if not state_rec.is_empty() else {}
			var base_k: String = str(cand_y)
			var tgt_k: String = str(target_y)
			if target_y > cand_y and year == cand_y - 1:
				if not fired.has(base_k):
					# Pre-suppress the unjittered base year with "" so WorldTicker skips it and
					# QueryChronicle ignores the empty-type tombstone.
					fired[base_k] = ""
					db.put("world", {"id": WorldTicker.LIVING_ERA_STATE_ID, "fired": fired})
			elif year == target_y:
				if not (fired.has(tgt_k) and str(fired.get(tgt_k, "")) != ""):
					var loc: Dictionary = pick_jittered_omen_place(db, s_key, preset_tag, omen_id)
					if not loc.is_empty():
						var reg_id: String = str(loc["region_id"])
						var reg_name: String = str(loc["region_name"])
						var pl_id: String = str(loc["place_id"])
						var pl_name: String = str(loc["place_name"])
						var tkey: String = "history.era_frontier_omen"
						var tparams := {
							"year": year,
							"season": season,
							"region": reg_name,
							"region_id": reg_id,
							"place": pl_name,
							"place_id": pl_id,
						}
						var txt: String = "Năm %d, dị tượng hư không rung chuyển biên cảnh %s quanh %s, dấy lên lời đồn về một hồi biên cương kiếp nạn sắp giáng lâm." % [year, reg_name, pl_name]
						var eid: String = db.log_event(
							year,
							season,
							"era_frontier_omen",
							txt,
							[],
							[pl_id] if pl_id != "" else [],
							[],
							{
								"news": true,
								"newsworthy": true,
								"era_index": ei,
								"omen_id": omen_id,
								"preset_tag": preset_tag,
								"text_key": tkey,
								"text_params": tparams,
							}
						)
						if target_y != cand_y:
							fired[base_k] = ""
						fired[tgt_k] = "era_frontier_omen"
						db.put("world", {"id": WorldTicker.LIVING_ERA_STATE_ID, "fired": fired})
						WorldLedgers.record_era(db, {
							"source_id": "w_living_eras:%d:era_frontier_omen" % year,
							"era_id": "era_frontier_omen_%d" % year,
							"kind": "era_frontier_omen",
							"year": year,
							"season": season,
							"start_year": year,
							"end_year": year,
							"people": [],
							"places": [pl_id] if pl_id != "" else [],
							"event_id": eid,
							"tier": "living_era",
							"title": txt,
							"text": txt,
							"text_vi": txt,
							"text_en": txt,
						})
						emitted.append(eid)
						if news is Array:
							(news as Array).append(eid)
		cand_y = WorldTicker.next_living_era_year(s_key, cand_y)
	return emitted


static func _pick_forced_auction_place(
	db: WorldDB, gd: GameData, region_id: String, s_key: String, forced_seq: int
) -> Dictionary:
	var ga_idx: Dictionary = _grand_auction_venues_index(gd)
	var by_pid: Dictionary = ga_idx.by_pid as Dictionary
	var by_name: Dictionary = ga_idx.by_name as Dictionary
	var reg_markets: Array = []
	var reg_places: Array = []
	var all_markets: Array = []
	var visible_places: Array = []
	for raw_p in db.all("places"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("hidden", false)):
			continue
		visible_places.append(p)
		var is_mk: bool = str(p.get("kind", "")) == "market" or not _venue_for_market(p, by_pid, by_name).is_empty()
		if is_mk:
			all_markets.append(p)
		if region_id != "" and str(p.get("region_id", "")) == region_id:
			reg_places.append(p)
			if is_mk:
				reg_markets.append(p)
	var pool: Array = (
		reg_markets
		if not reg_markets.is_empty()
		else (
			reg_places
			if not reg_places.is_empty()
			else (all_markets if not all_markets.is_empty() else visible_places)
		)
	)
	if pool.is_empty():
		return {}
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	var idx: int = int(RngUtils.stable_hash("%s:eg_forced_auc:%d" % [s_key, forced_seq]) % pool.size())
	return pool[idx] as Dictionary


static func _persist_state(db: WorldDB, st: Dictionary, cycles_map: Dictionary) -> void:
	st["cycles"] = cycles_map
	db.put("world", st)
	# Mirror compact summary onto w_meta when present for quick inspection without bloating save files.
	if db.has_record("world", "w_meta"):
		var meta: Dictionary = db.get_record("world", "w_meta")
		var summary := {}
		for cid in CYCLE_ORDER:
			if cycles_map.has(cid):
				var cs: Dictionary = cycles_map[cid] as Dictionary
				summary[cid] = {
					"count": int(cs.get("count", 0)),
					"last_year": int(cs.get("last_year", 0)),
					"previous_winner": str(cs.get("previous_winner", "")),
				}
		meta["evergreen_cycles"] = summary
		db.put("world", meta)


# --- Cycle 1: 60-100y Cyclic Secret Realm Openings ------------------------------------------------


static func _fire_secret_realm(
	db: WorldDB,
	_gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary,
	player_id: String,
	forced_opts: Dictionary = {}
) -> String:
	var sites: Array = _secret_realm_candidates(db, abs_season, s_key)
	var target_reg: String = str(forced_opts.get("region_id", "")).strip_edges()
	if target_reg != "":
		var reg_sites: Array = sites.filter(func(x): return str((x as Dictionary).get("region_id", "")) == target_reg)
		if not reg_sites.is_empty():
			sites = reg_sites
	if sites.is_empty():
		return ""
	var prev_site_id: String = str(cstate.get("previous_site_id", ""))
	var count_i: int = int(cstate.get("count", 0))
	var offset: int = int(RngUtils.stable_hash("%s:eg_sr_off" % s_key) % sites.size())
	var pick_i: int = (offset + count_i) % sites.size()
	var site: Dictionary = sites[pick_i] as Dictionary
	if sites.size() > 1 and str(site.get("id", "")) == prev_site_id:
		pick_i = (pick_i + 1) % sites.size()
		site = sites[pick_i] as Dictionary

	var site_id: String = str(site.get("id", ""))
	var site_name: String = str(site.get("name", site_id))
	var reg_id: String = str(site.get("region_id", ""))
	var reg_rec: Dictionary = db.peek_record("regions", reg_id) if reg_id != "" else {}
	var reg_name: String = str(reg_rec.get("name", reg_id)) if not reg_rec.is_empty() else "Thiên Nguyên"
	var fallen_origin_name: String = str(site.get("_fallen_sect_name", ""))
	var schedule_state: Dictionary = MapChange.realm_state(site, abs_season, s_key)
	var schedule_open: bool = bool(schedule_state.get("open", true))

	var ruling_sect: Dictionary = _ruling_sect_for_place(db, site, reg_rec)
	var ruling_sid: String = str(ruling_sect.get("id", ""))
	var ruling_name: String = str(ruling_sect.get("name", "Tán Tu Liên Minh")) if not ruling_sect.is_empty() else "Tán Tu Liên Minh"

	# Codex GP16: ONLY claim a local relic inside this site when its current owner_id matches site_id;
	# otherwise fall back to a traceable same-region rumor (never an impossible cross-site pilgrimage).
	var local_relic: Dictionary = _pick_local_site_relic(db, site_id)
	var relic_id: String = str(local_relic.get("id", ""))
	var relic_name: String = str(local_relic.get("name", "")) if not local_relic.is_empty() else ""
	var relic_local: bool = relic_name != ""
	var rumor_relic: Dictionary = {} if relic_local else _pick_regional_relic_rumor(db, reg_id, site_id)
	var rumor_relic_id: String = str(rumor_relic.get("id", ""))
	var rumor_relic_name: String = str(rumor_relic.get("name", "")) if not rumor_relic.is_empty() else ""
	var relic_scope: String = "local" if relic_local else ("regional_rumor" if rumor_relic_name != "" else "none")

	var prev_winner: String = str(cstate.get("previous_winner", ""))
	var prev_site_name: String = str(cstate.get("previous_site_name", ""))
	var champion: Dictionary = _pick_sect_or_world_champion(db, ruling_sid, player_id, abs_season)
	var champ_id: String = str(champion.get("id", ""))
	var champ_name: String = str(champion.get("name", ""))
	var new_winner: String = (
		"%s (%s)" % [champ_name, ruling_name]
		if (champ_name != "" and not ruling_sect.is_empty())
		else (champ_name if champ_name != "" else ruling_name)
	)

	var text_parts: PackedStringArray = PackedStringArray()
	if fallen_origin_name != "":
		text_parts.append(
			"Năm %d, di chỉ cổ tông %s tại %s (%s) bỗng mở cấm chế trăm năm, do %s trấn giữ lối vào."
			% [year, fallen_origin_name, site_name, reg_name, ruling_name]
		)
	else:
		text_parts.append(
			"Năm %d, Bí Cảnh %s thuộc %s ứng kỳ bách niên nhất khai, %s lập trận chủ trì đại hội thám hiểm."
			% [year, site_name, reg_name, ruling_name]
		)
	if relic_local:
		text_parts.append("Lời đồn cổ bảo thất truyền [%s] đang hiển lộ khí tức trong bí cảnh." % relic_name)
	elif rumor_relic_name != "":
		text_parts.append(
			"Khắp %s cũng rộ tin cổ bảo [%s] từng lộ dấu tích quanh vùng, chờ người lần theo manh mối."
			% [reg_name, rumor_relic_name]
		)
	if prev_winner != "":
		var prev_ref: String = "tại %s" % prev_site_name if prev_site_name != "" else "kỳ trước"
		text_parts.append("Khắp châu vẫn nhắc chiến tích đoạt cơ duyên %s của %s, nay hào kiệt lại tranh phong." % [prev_ref, prev_winner])
	elif champ_name != "":
		text_parts.append("Lần mở cảnh này, %s được xem là gương mặt sáng giá nhất dẫn đầu đội tiên phong." % champ_name)

	var people_refs: Array = []
	if champ_id != "":
		people_refs.append(champ_id)
	if ruling_sid != "":
		people_refs.append(ruling_sid)

	var tparams := {
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"site": site_name,
		"site_id": site_id,
		"region": reg_name,
		"region_id": reg_id,
		"ruling_sect": ruling_name,
		"ruling_sect_id": ruling_sid,
		"relic": relic_name,
		"relic_id": relic_id,
		"relic_local": relic_local,
		"relic_scope": relic_scope,
		"relic_rumor": rumor_relic_name,
		"relic_rumor_id": rumor_relic_id,
		"relic_rumor_region_id": reg_id if rumor_relic_name != "" else "",
		"schedule_open": schedule_open,
		"previous_winner": prev_winner,
		"winner": new_winner,
		"fallen_sect": fallen_origin_name,
	}
	var sr_text_key: String = (
		"history.evergreen_secret_realm_ruin" if fallen_origin_name != "" else "history.evergreen_secret_realm"
	)
	var sr_suffixes: Array = []
	if relic_local:
		sr_suffixes.append({"key": "history.evergreen_relic_rumour", "params": {"relic": relic_name}})
	elif rumor_relic_name != "":
		sr_suffixes.append(
			{
				"key": "history.evergreen_regional_relic_rumour",
				"params": {"relic": rumor_relic_name, "region": reg_name},
			}
		)
	if prev_winner != "":
		sr_suffixes.append({"key": "history.evergreen_previous_winner", "params": {"previous_winner": prev_winner}})
	var is_forced: bool = bool(forced_opts.get("forced", false))
	var sr_extra := {}
	if is_forced:
		sr_extra["forced"] = true
	var sr_cref: String = str(forced_opts.get("cause_ref", "")).strip_edges()
	if sr_cref != "":
		sr_extra["cause_ref"] = sr_cref
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_secret_realm",
		sr_text_key,
		" ".join(text_parts),
		people_refs,
		[site_id] if site_id != "" else [],
		tparams,
		cycle_idx,
		sr_suffixes,
		sr_extra
	)
	var dur_sr: int = int(forced_opts.get("duration_seasons", 0))
	var exp_s: int = abs_season + (dur_sr if dur_sr > 0 else 8)
	_EventStore.set_flag(db, "world", "evergreen_secret_realm_active", exp_s, site_id)
	_EventStore.set_flag(
		db,
		"world",
		"evergreen_secret_realm_cycle_%d" % cycle_idx,
		-1,
		{
			"year": year,
			"site_id": site_id,
			"site_name": site_name,
			"ruling_sect_id": ruling_sid,
			"relic_id": relic_id,
			"relic_local": relic_local,
			"relic_scope": relic_scope,
			"relic_rumor_id": rumor_relic_id,
			"winner": new_winner,
		}
	)
	var sr_entry_id: String = str(forced_opts.get("entry_id", ""))
	if sr_entry_id == "":
		sr_entry_id = "sr_%d" % cycle_idx
	if champ_id != "" and db.has_record("world", WorldDB.NPC_ARCS_RECORD_ID):
		WorldTicker.try_claim_actors(db, [champ_id], CLAIM_OWNER, "secret_realm:" + sr_entry_id, abs_season, abs_season)
	_upsert_active_cycle(
		st,
		{
			"id": sr_entry_id,
			"cycle_id": CYCLE_SECRET_REALM,
			"kind": "secret_realm",
			"status": "active",
			"forced": is_forced,
			"year": year,
			"season": season,
			"cycle_index": cycle_idx,
			"start_abs_season": abs_season,
			"expires_season": exp_s,
			"site_id": site_id,
			"place_id": site_id,
			"place_name": site_name,
			"region_id": reg_id,
			"region_name": reg_name,
			"host_sect_id": ruling_sid,
			"host_sect_name": ruling_name,
			"relic_id": relic_id,
			"relic_name": relic_name,
			"relic_local": relic_local,
			"relic_scope": relic_scope,
			"relic_rumor": rumor_relic_name,
			"relic_rumor_id": rumor_relic_id,
			"schedule_open": schedule_open,
			"event_id": eid,
		}
	)
	cstate["previous_site_id"] = site_id
	cstate["previous_site_name"] = site_name
	cstate["previous_winner"] = new_winner
	return eid


static func _is_site_accessible_and_open(p: Dictionary, abs_season: int, s_key: String) -> bool:
	if bool(p.get("hidden", false)):
		return false
	if abs_season >= 0 and p.get("cycle") is Dictionary and not (p["cycle"] as Dictionary).is_empty():
		var rs: Dictionary = MapChange.realm_state(p, abs_season, s_key)
		if not bool(rs.get("open", false)):
			return false
	return true


static func _secret_realm_candidates(db: WorldDB, abs_season: int = -1, s_key: String = "") -> Array:
	var by_id := {}
	var open_sr: Array = []
	var open_ruins: Array = []
	var fallback_open: Array = []
	# 1. Major Secret Domains (Thiết Mã Cảnh, Phù Tang Cảnh, Đào Nguyên Cảnh, or kind == "secret_realm")
	#    strictly filtered to accessible (non-hidden) sites open on their actual MapChange schedule.
	for raw_p in db.all("places"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var pid: String = str(p.get("id", ""))
		if pid == "" or by_id.has(pid):
			continue
		var kind: String = str(p.get("kind", "")).strip_edges().to_lower()
		var pname: String = str(p.get("name", ""))
		if kind == "secret_realm" or pname in CANON_SECRET_REALM_NAMES:
			if _is_site_accessible_and_open(p, abs_season, s_key):
				by_id[pid] = true
				open_sr.append(p)
	# 2. Living fallen-sect ruins (including any minor sects that collapsed emergently!), accessible & open.
	var fallen_sects: Array = db.find("sects", func(s): return str(s.get("status", "")) == "fallen")
	fallen_sects.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	for fs in fallen_sects:
		var hq_id: String = str((fs as Dictionary).get("hq_place_id", ""))
		if hq_id == "" or by_id.has(hq_id):
			continue
		var pl: Dictionary = db.peek_record("places", hq_id)
		if pl.is_empty() or not _is_site_accessible_and_open(pl, abs_season, s_key):
			continue
		by_id[hq_id] = true
		var entry: Dictionary = pl.duplicate(false)
		entry["_fallen_sect_name"] = str((fs as Dictionary).get("name", ""))
		open_ruins.append(entry)
	var out: Array = open_sr + open_ruins
	# 3. Fallback for minimal test DBs or seasons where every cycled secret realm is closed.
	if out.is_empty():
		for raw_p in db.all("places"):
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if not _is_site_accessible_and_open(p, abs_season, s_key):
				continue
			var kind: String = str(p.get("kind", "")).strip_edges().to_lower()
			if kind == "ruin" or bool(p.get("famous", false)):
				fallback_open.append(p)
		out = fallback_open
	if out.is_empty():
		for raw_p in db.all("places"):
			if raw_p is Dictionary and _is_site_accessible_and_open(raw_p as Dictionary, abs_season, s_key):
				out.append(raw_p)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	return out


static func _is_legendary_relic(it: Dictionary) -> bool:
	return (
		bool(it.get("legendary", false))
		or str(it.get("named_id", "")) != ""
		or str(it.get("rarity", "")) in ["legendary", "mythic", "celestial", "tien_pham", "cuc_pham"]
	)


## Picks an unclaimed lost relic strictly located at [param site_id] (`owner_id == site_id`).
## Never returns a relic located at another site (Codex GP16).
static func _pick_local_site_relic(db: WorldDB, site_id: String) -> Dictionary:
	if db == null or site_id == "":
		return {}
	var lost_list: Array = db.lost_items()
	if lost_list.is_empty():
		return {}
	var best: Dictionary = {}
	var best_score: int = -1
	var best_id: String = ""
	for raw_it in lost_list:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		if iid == "" or str(it.get("owner_id", "")) != site_id:
			continue
		var sc: int = (30 if _is_legendary_relic(it) else 0) + int(it.get("tier", 0))
		if sc > best_score or (sc == best_score and (best_id == "" or iid < best_id)):
			best_score = sc
			best_id = iid
			best = it
	return best


## Picks an unclaimed lost relic in the same region [param reg_id] (at a distinct place from [param site_id])
## for framing as a traceable regional rumor rather than a local site claim (Codex GP16).
static func _pick_regional_relic_rumor(db: WorldDB, reg_id: String, site_id: String) -> Dictionary:
	if db == null or reg_id == "":
		return {}
	var lost_list: Array = db.lost_items()
	if lost_list.is_empty():
		return {}
	var best: Dictionary = {}
	var best_score: int = -1
	var best_id: String = ""
	for raw_it in lost_list:
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		if iid == "":
			continue
		var owner_pl_id: String = str(it.get("owner_id", ""))
		if owner_pl_id == "" or owner_pl_id == site_id or not db.has_record("places", owner_pl_id):
			continue
		var owner_pl: Dictionary = db.peek_record("places", owner_pl_id)
		if str(owner_pl.get("region_id", "")) != reg_id:
			continue
		var sc: int = (30 if _is_legendary_relic(it) else 0) + int(it.get("tier", 0))
		if sc > best_score or (sc == best_score and (best_id == "" or iid < best_id)):
			best_score = sc
			best_id = iid
			best = it
	return best


static func _pick_unclaimed_lost_relic(db: WorldDB, reg_id: String, site_id: String) -> Dictionary:
	var local_it: Dictionary = _pick_local_site_relic(db, site_id)
	if not local_it.is_empty():
		return local_it
	return _pick_regional_relic_rumor(db, reg_id, site_id)


# --- Cycle 2: 40-60y Beast Tides & Demonic Incursions ---------------------------------------------


static func _fire_beast_tide(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary,
	forced_opts: Dictionary = {}
) -> String:
	var regs: Array = db.all("regions")
	if regs.is_empty():
		return ""
	regs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	var prev_reg_id: String = str(cstate.get("previous_region_id", ""))
	var prev_reg_name: String = str(cstate.get("previous_region_name", ""))

	# Count restless/defiant minors & ma sects per region.
	var low_loy_by_reg := {}
	var low_loy_vassals_by_reg := {}
	var ma_by_reg := {}
	for raw_s in db.all("sects"):
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		if str(s.get("status", "active")) != "active":
			continue
		var srid: String = str(s.get("region_id", ""))
		if srid == "":
			continue
		if str(s.get("alignment", "")) == "ma":
			ma_by_reg[srid] = int(ma_by_reg.get(srid, 0)) + 1
		if str(s.get("kind", "")) == "minor":
			var loy: float = float(s.get("loyalty", 60.0))
			if loy <= 35.0 or str(s.get("loyalty_state", "")) in ["restless", "defiant", "rebelling"]:
				low_loy_by_reg[srid] = int(low_loy_by_reg.get(srid, 0)) + 1
				if not low_loy_vassals_by_reg.has(srid):
					low_loy_vassals_by_reg[srid] = []
				(low_loy_vassals_by_reg[srid] as Array).append(s)

	# Count wild beasts per region.
	var place_reg := WorldEconomy.place_region_map(db)
	var beasts_by_reg := {}
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("alive", false)) and bool(p.get("is_beast", false)) and str(p.get("owner_id", "")) == "":
			var brid: String = str(place_reg.get(str(p.get("location_id", "")), ""))
			if brid != "":
				beasts_by_reg[brid] = int(beasts_by_reg.get(brid, 0)) + 1

	var best_reg: Dictionary = {}
	var best_score: int = -999999
	var best_tie: int = -1
	var best_at_war: bool = false
	var best_low_loy: int = 0
	var best_ma: int = 0

	var target_reg_id: String = str(forced_opts.get("region_id", "")).strip_edges()
	if target_reg_id != "" and db.has_record("regions", target_reg_id):
		best_reg = db.get_record("regions", target_reg_id)
		var tholder: String = str(best_reg.get("holder", ""))
		best_at_war = tholder != "" and SectPolitics.is_sect_at_war(db, tholder)
		best_low_loy = int(low_loy_by_reg.get(target_reg_id, 0))
		best_ma = int(ma_by_reg.get(target_reg_id, 0))
	else:
		for r_v in regs:
			var r: Dictionary = r_v as Dictionary
			var rid: String = str(r.get("id", ""))
			var holder_id_r: String = str(r.get("holder", ""))
			var at_war: bool = holder_id_r != "" and SectPolitics.is_sect_at_war(db, holder_id_r)
			var low_loy_n: int = int(low_loy_by_reg.get(rid, 0))
			var ma_n: int = int(ma_by_reg.get(rid, 0))
			var beast_n: int = int(beasts_by_reg.get(rid, 0))
			var sc: int = (40 if at_war else 0) + low_loy_n * 25 + ma_n * 15 + mini(beast_n * 3, 18)
			if regs.size() > 1 and rid == prev_reg_id:
				sc -= 35
			var tie_h: int = int(RngUtils.stable_hash("%s:eg_bt:%d:%s" % [s_key, cycle_idx, rid]) & 0x3fffffff)
			if sc > best_score or (sc == best_score and tie_h > best_tie):
				best_score = sc
				best_tie = tie_h
				best_reg = r
				best_at_war = at_war
				best_low_loy = low_loy_n
				best_ma = ma_n

	if best_reg.is_empty():
		return ""

	var reg_id: String = str(best_reg.get("id", ""))
	var reg_name: String = str(best_reg.get("name", reg_id))
	var holder_id: String = str(best_reg.get("holder", ""))
	var holder_rec: Dictionary = db.peek_record("sects", holder_id) if holder_id != "" else {}
	var holder_name: String = str(holder_rec.get("name", "Tán Tu Liên Minh")) if not holder_rec.is_empty() else "Tán Tu Liên Minh"
	var forced_mode_s: String = str(forced_opts.get("mode", "")).strip_edges().to_lower()
	var mode: String = (
		forced_mode_s
		if forced_mode_s in ["beast_tide", "demonic_incursion"]
		else ("demonic_incursion" if (best_ma > 0 and (best_at_war or (cycle_idx % 2) == 1)) else "beast_tide")
	)
	var mode_label: String = "Ma Kiếp xâm nhiễu" if mode == "demonic_incursion" else "Thú Triều bạo phát"

	# Pick a visible place in that region for chronicle anchor.
	var anchor_pl_id: String = ""
	var anchor_pl_name: String = reg_name
	var reg_places: Array = []
	for raw_pl in db.all("places"):
		if raw_pl is Dictionary and not bool((raw_pl as Dictionary).get("hidden", false)) and str((raw_pl as Dictionary).get("region_id", "")) == reg_id:
			reg_places.append(raw_pl)
	if not reg_places.is_empty():
		reg_places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		var pl_pick: Dictionary = reg_places[int(RngUtils.stable_hash("%s:eg_bt_pl:%d" % [s_key, cycle_idx]) % reg_places.size())] as Dictionary
		anchor_pl_id = str(pl_pick.get("id", ""))
		anchor_pl_name = str(pl_pick.get("name", anchor_pl_id))

	# Apply timed regional & province hazard modifiers + defense-quest trigger tag + gentle vassal pressure (zero money delta).
	var bt_cfg: Dictionary = _cycles_cfg(gd).get(CYCLE_BEAST_TIDE, {}) as Dictionary if _cycles_cfg(gd).get(CYCLE_BEAST_TIDE) is Dictionary else {}
	var dur_bt: int = int(forced_opts.get("duration_seasons", 0))
	var crisis_dur: int = dur_bt if dur_bt > 0 else maxi(1, int(bt_cfg.get("crisis_duration_seasons", 8)))
	var loy_pen: float = absf(float(bt_cfg.get("vassal_loyalty_penalty", 4.0)))
	var hazard_mult: float = float(
		bt_cfg.get(
			"hazard_mult",
			DEFAULT_DEMONIC_INCURSION_HAZARD_MULT if mode == "demonic_incursion" else DEFAULT_BEAST_TIDE_HAZARD_MULT
		)
	)
	var danger_bonus: int = maxi(0, int(bt_cfg.get("danger_bonus", DEFAULT_BEAST_TIDE_DANGER_BONUS)))
	var defense_tag: String = "evergreen_defense_%s_%d" % [mode, cycle_idx]
	var exp_s: int = abs_season + crisis_dur
	var hazard_payload := {
		"kind": mode,
		"year": year,
		"region_id": reg_id,
		"place_id": anchor_pl_id,
		"hazard_mult": hazard_mult,
		"danger_bonus": danger_bonus,
		"defense_quest_tag": defense_tag,
		"defense_quest_active": true,
		"expires_season": exp_s,
		"cycle_index": cycle_idx,
	}
	best_reg["crisis_pressure"] = hazard_payload.duplicate(true)
	db.put("regions", best_reg)
	var affected_provs: Array = []
	if WorldDB.TABLES.has("provinces"):
		for raw_prov in db.all("provinces"):
			if raw_prov is Dictionary and str((raw_prov as Dictionary).get("region_id", "")) == reg_id:
				var prov: Dictionary = raw_prov as Dictionary
				prov["beast_tide_hazard"] = hazard_payload.duplicate(true)
				db.put("provinces", prov)
				affected_provs.append(str(prov.get("id", "")))
	if low_loy_vassals_by_reg.has(reg_id):
		var vlist: Array = low_loy_vassals_by_reg[reg_id] as Array
		vlist.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
		var target_v: Dictionary = vlist[0] as Dictionary
		var new_loy: float = maxf(0.0, float(target_v.get("loyalty", 30.0)) - loy_pen)
		target_v["loyalty"] = new_loy
		target_v["loyalty_state"] = SectPolitics.loyalty_state(gd, new_loy)
		db.put("sects", target_v)

	var context_clause: String = ""
	if best_at_war:
		context_clause = "nhân lúc %s đang phân binh giao chiến" % holder_name
	elif best_low_loy > 0:
		context_clause = "khi biên giới %s vốn đang rạn nứt lòng người" % reg_name
	else:
		context_clause = "buộc %s khẩn cấp phát lệnh hộ cảnh" % holder_name

	var text: String = (
		"Năm %d, %s tại %s quanh %s, %s."
		% [year, mode_label, reg_name, anchor_pl_name, context_clause]
	)
	var bt_suffixes: Array = []
	if prev_reg_name != "" and prev_reg_name != reg_name:
		text += " Dư âm kiếp nạn năm xưa tại %s nay lại tái hiện nơi biên cảnh mới." % prev_reg_name
		bt_suffixes.append({"key": "history.evergreen_previous_region", "params": {"previous_region": prev_reg_name}})

	var tparams := {
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"mode": mode,
		"region": reg_name,
		"region_id": reg_id,
		"place": anchor_pl_name,
		"place_id": anchor_pl_id,
		"ruling_sect": holder_name,
		"ruling_sect_id": holder_id,
		"at_war": best_at_war,
		"previous_region": prev_reg_name,
	}
	var bt_text_key: String = (
		"history.evergreen_demonic_incursion" if mode == "demonic_incursion" else "history.evergreen_beast_tide"
	)
	var is_forced_bt: bool = bool(forced_opts.get("forced", false))
	var bt_extra := {}
	if is_forced_bt:
		bt_extra["forced"] = true
	var bt_cref: String = str(forced_opts.get("cause_ref", "")).strip_edges()
	if bt_cref != "":
		bt_extra["cause_ref"] = bt_cref
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_beast_tide",
		bt_text_key,
		text,
		[holder_id] if holder_id != "" else [],
		[anchor_pl_id] if anchor_pl_id != "" else [],
		tparams,
		cycle_idx,
		bt_suffixes,
		bt_extra
	)
	_EventStore.set_flag(db, "world", "evergreen_beast_tide_active", exp_s, reg_id)
	_EventStore.set_flag(db, "world", "evergreen_beast_tide_region_%s" % reg_id, exp_s, mode)
	_EventStore.set_flag(
		db,
		"world",
		"evergreen_defense_quest_region_%s" % reg_id,
		exp_s,
		{
			"region_id": reg_id,
			"place_id": anchor_pl_id,
			"kind": mode,
			"tag": defense_tag,
			"hazard_mult": hazard_mult,
			"danger_bonus": danger_bonus,
		}
	)
	var bt_entry_id: String = str(forced_opts.get("entry_id", ""))
	if bt_entry_id == "":
		bt_entry_id = "bt_%d" % cycle_idx
	_upsert_active_cycle(
		st,
		{
			"id": bt_entry_id,
			"cycle_id": CYCLE_BEAST_TIDE,
			"kind": mode,
			"crisis_kind": mode,
			"status": "active",
			"forced": is_forced_bt,
			"year": year,
			"season": season,
			"cycle_index": cycle_idx,
			"start_abs_season": abs_season,
			"expires_season": exp_s,
			"place_id": anchor_pl_id,
			"place_name": anchor_pl_name,
			"region_id": reg_id,
			"region_name": reg_name,
			"host_sect_id": holder_id,
			"host_sect_name": holder_name,
			"hazard_mult": hazard_mult,
			"danger_bonus": danger_bonus,
			"defense_quest_tag": defense_tag,
			"province_ids": affected_provs,
			"event_id": eid,
		}
	)
	cstate["previous_region_id"] = reg_id
	cstate["previous_region_name"] = reg_name
	cstate["previous_winner"] = holder_name
	return eid


# --- Cycle 3: 25-40y Continental Grand Auctions & Great Sect Tournaments --------------------------


static func _fire_grand_gathering(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary,
	player_id: String
) -> Dictionary:
	var count_i: int = int(cstate.get("count", 0))
	if (count_i % 2) == 0:
		return _schedule_or_fire_grand_auction(db, gd, year, season, abs_season, s_key, cycle_idx, st, cstate)
	return {
		"eid": _fire_sect_tournament(db, gd, year, season, abs_season, s_key, cycle_idx, st, cstate, player_id),
		"deferred": false,
	}


static func _grand_auction_venues_index(gd: GameData) -> Dictionary:
	var by_pid := {}
	var by_name := {}
	var order: Array = []
	var sig_name: String = "Thiên Bảo Trai"
	var sig_sect_key: String = "thien_bao"
	var period_years: int = 4
	if gd != null:
		var econ: Dictionary = gd.file("economy")
		var ga_v: Variant = econ.get("grand_auctions", null)
		if ga_v is Dictionary:
			var ga: Dictionary = ga_v as Dictionary
			period_years = maxi(1, int(ga.get("circuit_period_years", 4)))
			var sh_v: Variant = ga.get("signature_house", null)
			if sh_v is Dictionary:
				var sh_d: Dictionary = sh_v as Dictionary
				var sn: String = str(sh_d.get("name_vi", "")).strip_edges()
				if sn != "":
					sig_name = sn
				var sk: String = str(sh_d.get("sect_key", "")).strip_edges()
				if sk != "":
					sig_sect_key = sk
			for raw_v in Array(ga.get("venues", [])):
				if not (raw_v is Dictionary):
					continue
				var v: Dictionary = raw_v as Dictionary
				var vpid: int = int(v.get("place_id", -1))
				var vname: String = str(v.get("place_name", "")).strip_edges()
				if vpid >= 0:
					by_pid[vpid] = v
				if vname != "":
					by_name[vname.to_lower()] = v
				order.append(v)
	return {
		"by_pid": by_pid,
		"by_name": by_name,
		"order": order,
		"signature_house": sig_name,
		"signature_sect_key": sig_sect_key,
		"circuit_period_years": period_years,
	}


static func _active_sect_by_key(db: WorldDB, sect_key: String) -> Dictionary:
	if db == null or sect_key == "":
		return {}
	for raw_s in db.all("sects"):
		if raw_s is Dictionary:
			var s: Dictionary = raw_s as Dictionary
			if str(s.get("key", "")) == sect_key and str(s.get("status", "active")) == "active":
				return s
	return {}


static func _venue_for_market(market: Dictionary, by_pid: Dictionary, by_name: Dictionary) -> Dictionary:
	var mk_cid: int = int(market.get("continent_id", -1))
	if mk_cid >= 0 and by_pid.has(mk_cid):
		return by_pid[mk_cid] as Dictionary
	var mk_name_l: String = str(market.get("name", "")).strip_edges().to_lower()
	if mk_name_l != "" and by_name.has(mk_name_l):
		return by_name[mk_name_l] as Dictionary
	return {}


static func _schedule_or_fire_grand_auction(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary
) -> Dictionary:
	var ga_idx: Dictionary = _grand_auction_venues_index(gd)
	var by_pid: Dictionary = ga_idx.by_pid as Dictionary
	var by_name: Dictionary = ga_idx.by_name as Dictionary
	var period_years: int = maxi(1, int(ga_idx.circuit_period_years))

	var circuit_markets: Array = []
	var all_markets: Array = []
	var visible_places: Array = []
	for raw_p in db.all("places"):
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if bool(p.get("hidden", false)):
			continue
		visible_places.append(p)
		if not _venue_for_market(p, by_pid, by_name).is_empty():
			circuit_markets.append(p)
		if str(p.get("kind", "")) == "market":
			all_markets.append(p)

	var markets: Array = circuit_markets if not circuit_markets.is_empty() else (all_markets if not all_markets.is_empty() else visible_places)
	if markets.is_empty():
		return {"eid": "", "deferred": false}

	# Honor circuit_period_years / year_offset when matching venues exist, breaking ties by flagship then rotation.
	var want_offset: int = posmod(year, period_years)
	var offset_matches: Array = []
	for raw_m in markets:
		var m: Dictionary = raw_m as Dictionary
		var v: Dictionary = _venue_for_market(m, by_pid, by_name)
		if not v.is_empty() and int(v.get("year_offset", -1)) == want_offset:
			offset_matches.append(m)
	var pool: Array = offset_matches if not offset_matches.is_empty() else markets
	var flagship_matches: Array = []
	for raw_m in pool:
		var m: Dictionary = raw_m as Dictionary
		var v: Dictionary = _venue_for_market(m, by_pid, by_name)
		if not v.is_empty() and bool(v.get("flagship", false)):
			flagship_matches.append(m)
	if not flagship_matches.is_empty():
		pool = flagship_matches
	pool.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	var auction_rot: int = int(cstate.get("auction_rot", 0))
	var offset: int = int(RngUtils.stable_hash("%s:eg_auc_off" % s_key) % pool.size())
	var market: Dictionary = pool[(offset + auction_rot) % pool.size()] as Dictionary
	var venue: Dictionary = _venue_for_market(market, by_pid, by_name)
	var target_season: int = _parse_season_index(venue.get("season", "spring")) if not venue.is_empty() else 0
	var mk_id: String = str(market.get("id", ""))
	var mk_cid: int = int(market.get("continent_id", -1))
	var mk_name: String = str(market.get("name", mk_id))

	if target_season > 0 and target_season != season:
		cstate["pending_auction"] = {
			"year": year,
			"season": target_season,
			"cycle_index": cycle_idx,
			"place_id": mk_id,
			"place_continent_id": mk_cid,
			"place_name": mk_name,
		}
		return {"eid": "", "deferred": true}

	var pa_now := {
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"place_id": mk_id,
		"place_continent_id": mk_cid,
		"place_name": mk_name,
	}
	return {
		"eid": _emit_grand_auction(db, gd, year, season, abs_season, s_key, cycle_idx, st, cstate, pa_now),
		"deferred": false,
	}


static func _schedule_live_grand_auction(
	db: WorldDB,
	gd: GameData,
	market: Dictionary,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	venue_name_vi: String,
	venue_name_en: String,
	host_sid: String
) -> Dictionary:
	var out := {"auction_id": "", "fire_season": abs_season + 4, "lot_count": 0, "featured_lot_id": "", "featured_lot_name": ""}
	if db == null or gd == null or market.is_empty() or not WorldDB.TABLES.has(MarketAuctions.TABLE):
		return out
	var mk_id: String = str(market.get("id", ""))
	if mk_id == "" or _MarketAuctionsPool.is_venue_closed(db, mk_id):
		return out

	var auc_cfg: Dictionary = MarketAuctions.config(gd)
	var announce_lead: int = maxi(1, int(auc_cfg.get("auction_announce_seasons", 4)))
	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4)))
	var auc_id: String = ""
	var auc: Dictionary = {}

	# Reuse an existing upcoming announced auction at this venue if one is already scheduled.
	for raw_a in db.all(MarketAuctions.TABLE):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		if str(a.get("place_id", "")) == mk_id and str(a.get("status", "")) == "announced" and int(a.get("fire_season", -1)) >= abs_season:
			auc = a
			auc_id = str(a.get("id", ""))
			break

	var seed_hash: int = int(RngUtils.stable_hash("%s:eg_ga_lots:%d:%s" % [s_key, cycle_idx, mk_id]))
	if auc_id == "":
		var fire_s: int = abs_season + announce_lead
		auc_id = _MarketAuctionsBidding.create_announced_auction(
			gd, db, market, abs_season, fire_s, spy, seed_hash, null, null
		)
		if auc_id == "":
			return out
		auc = db.get_record(MarketAuctions.TABLE, auc_id)
	else:
		# Inject up to 2 prestige Evergreen House lots into the existing announced auction (0 MoneyLedger delta).
		var arng := RandomNumberGenerator.new()
		arng.seed = seed_hash
		var items := ItemFactory.new(gd)
		var house_pools: Dictionary = _MarketAuctionsPool.house_pool_for(gd, items)
		var auc_owner_id: String = MarketAuctions.auction_owner(auc_id)
		var lots: Array = Array(auc.get("lots", []))
		var lot_seq: int = int(auc.get("_next_lot_seq", lots.size()))
		var added: int = 0
		var guard: int = 0
		while added < 2 and guard < 8:
			guard += 1
			var hit: Dictionary = MarketAuctions.spawn_house_lot_item_for_place(gd, items, arng, true, market, house_pools)
			if hit.is_empty():
				continue
			hit["owner_id"] = auc_owner_id
			hit["consigned"] = true
			hit["consignor_id"] = ""
			hit["consigned_auction_id"] = auc_id
			hit["evergreen_grand_lot"] = true
			var hid: String = db.add("items", hit)
			var v_app_h: int = _MarketAuctionsPool.v_appraised_fast(gd, items, db.peek_record("items", hid))
			lot_seq += 1
			lots.append(
				{
					"lot_id": "lot_%d" % lot_seq,
					"item_id": hid,
					"consignor_id": "",
					"consignor_sect_id": "",
					"source": "house",
					"v_appraised": v_app_h,
					"reserve": MarketAuctions.house_reserve_of(gd, v_app_h),
					"listing_fee": 0,
					"reserved_listing_fee": 0,
					"hammer": 0,
					"winner_id": "",
					"status": "pending",
					"evergreen_grand_lot": true,
				}
			)
			added += 1
		auc["lots"] = lots
		auc["_next_lot_seq"] = lot_seq

	if auc.is_empty():
		return out
	auc["evergreen_grand_auction"] = true
	auc["evergreen_cycle_index"] = cycle_idx
	auc["venue_name_vi"] = venue_name_vi
	auc["venue_name_en"] = venue_name_en
	if host_sid != "":
		auc["evergreen_host_sect_id"] = host_sid
	db.put(MarketAuctions.TABLE, auc)

	# Pick the highest-appraised lot from the real announced auction as the featured headline lot.
	var lots_arr: Array = Array(auc.get("lots", []))
	var best_v: int = -1
	var feat_id: String = ""
	var feat_name: String = ""
	for raw_l in lots_arr:
		if not (raw_l is Dictionary):
			continue
		var ld: Dictionary = raw_l as Dictionary
		var v_a: int = int(ld.get("v_appraised", 0))
		var iid: String = str(ld.get("item_id", ""))
		if v_a > best_v and iid != "":
			var irec: Dictionary = db.peek_record("items", iid)
			if not irec.is_empty():
				best_v = v_a
				feat_id = iid
				feat_name = str(irec.get("name", ""))
	out["auction_id"] = auc_id
	out["fire_season"] = int(auc.get("fire_season", abs_season + announce_lead))
	out["lot_count"] = lots_arr.size()
	out["featured_lot_id"] = feat_id
	out["featured_lot_name"] = feat_name
	return out


static func _emit_grand_auction(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary,
	pending: Dictionary,
	forced_opts: Dictionary = {}
) -> String:
	var ga_idx: Dictionary = _grand_auction_venues_index(gd)
	var by_pid: Dictionary = ga_idx.by_pid as Dictionary
	var by_name: Dictionary = ga_idx.by_name as Dictionary
	var sig_sect_key: String = str(ga_idx.signature_sect_key)

	var mk_id: String = str(pending.get("place_id", ""))
	var market: Dictionary = db.peek_record("places", mk_id) if mk_id != "" else {}
	if market.is_empty():
		var want_cid: int = int(pending.get("place_continent_id", -1))
		var want_nm: String = str(pending.get("place_name", "")).strip_edges().to_lower()
		for raw_p in db.all("places"):
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if (want_cid >= 0 and int(p.get("continent_id", -1)) == want_cid) or (want_nm != "" and str(p.get("name", "")).strip_edges().to_lower() == want_nm):
				market = p
				mk_id = str(p.get("id", ""))
				break
	if market.is_empty():
		return ""

	var mk_name: String = str(market.get("name", mk_id))
	var venue: Dictionary = _venue_for_market(market, by_pid, by_name)
	var venue_pid: int = int(venue.get("place_id", market.get("continent_id", -1)))
	var venue_info: Dictionary = _QueryMarket.grand_auction_venue_info(venue) if not venue.is_empty() else {}

	var reg_id: String = str(market.get("region_id", ""))
	var reg_rec: Dictionary = db.peek_record("regions", reg_id) if reg_id != "" else {}
	var reg_name: String = str(reg_rec.get("name", reg_id)) if not reg_rec.is_empty() else "Thiên Nguyên"

	# Use venue host_sect ONLY when active, falling back to _ruling_sect_for_place.
	var venue_host_key: String = str(venue.get("host_sect", "")).strip_edges()
	var host_sect: Dictionary = _active_sect_by_key(db, venue_host_key)
	if host_sect.is_empty():
		host_sect = _ruling_sect_for_place(db, market, reg_rec)
	var host_sid: String = str(host_sect.get("id", ""))
	var host_key: String = str(host_sect.get("key", "")).strip_edges()
	var host_name: String = str(host_sect.get("name", ""))
	if host_name == "":
		var sig_active: Dictionary = _active_sect_by_key(db, sig_sect_key)
		if not sig_active.is_empty():
			host_sect = sig_active
			host_sid = str(sig_active.get("id", ""))
			host_key = str(sig_active.get("key", "")).strip_edges()
			host_name = str(sig_active.get("name", "Tán Tu Liên Minh"))
		else:
			host_name = "Tán Tu Liên Minh"

	# Validate co_host_sect and signature fallback house (must be active AND distinct from host).
	var venue_co_key: String = str(venue.get("co_host_sect", "")).strip_edges()
	var co_sect: Dictionary = _active_sect_by_key(db, venue_co_key)
	if not co_sect.is_empty() and (str(co_sect.get("id", "")) == host_sid or (host_key != "" and str(co_sect.get("key", "")) == host_key)):
		co_sect = {}
	if co_sect.is_empty() and sig_sect_key != "" and sig_sect_key != venue_co_key:
		var fb_co: Dictionary = _active_sect_by_key(db, sig_sect_key)
		if not fb_co.is_empty() and str(fb_co.get("id", "")) != host_sid and (host_key == "" or str(fb_co.get("key", "")) != host_key):
			co_sect = fb_co
	var co_host_sid: String = str(co_sect.get("id", ""))
	var co_host_key: String = str(co_sect.get("key", "")).strip_edges()
	var co_host_name: String = str(co_sect.get("name", "")).strip_edges()

	var venue_name_vi: String = str(venue_info.get("name_vi", venue.get("name_vi", ""))).strip_edges()
	if venue_name_vi == "":
		venue_name_vi = "%s Đấu Giá Hội" % mk_name
	var venue_name_en: String = str(venue_info.get("name_en", venue.get("name_en", ""))).strip_edges()
	if venue_name_en == "":
		venue_name_en = "%s Grand Auction" % mk_name
	var venue_display: String = (
		"%s (%s)" % [venue_name_en, venue_name_vi]
		if (venue_name_en != "" and venue_name_vi != "" and venue_name_en != venue_name_vi and not venue_name_en.contains(venue_name_vi))
		else (venue_name_en if venue_name_en != "" else venue_name_vi)
	)
	var theme_vi: String = str(venue_info.get("theme_vi", venue.get("theme_vi", ""))).strip_edges()
	var theme_en: String = str(venue_info.get("theme_en", venue.get("theme_en", ""))).strip_edges()

	# Council P0-7: inject real announced auction & lots into MarketAuctions (zero MoneyLedger leak).
	var live_auc: Dictionary = _schedule_live_grand_auction(
		db, gd, market, abs_season, s_key, cycle_idx, venue_name_vi, venue_name_en, host_sid
	)
	var live_auc_id: String = str(live_auc.get("auction_id", ""))
	var live_fire_s: int = int(live_auc.get("fire_season", abs_season + 4))
	var live_lot_count: int = int(live_auc.get("lot_count", 0))
	var live_feat_id: String = str(live_auc.get("featured_lot_id", ""))
	var live_feat_name: String = str(live_auc.get("featured_lot_name", ""))

	var local_relic: Dictionary = _pick_local_site_relic(db, mk_id)
	var local_relic_name: String = str(local_relic.get("name", "")) if not local_relic.is_empty() else ""
	var lot_name: String = local_relic_name if local_relic_name != "" else live_feat_name
	var lot_vi: String = lot_name if lot_name != "" else "dị bảo thượng cổ"
	var prev_mk: String = str(cstate.get("previous_auction_market", ""))

	var text: String = ""
	if co_host_name != "":
		text = (
			"Năm %d, %s khai mạc tại %s (%s) dưới sự bảo chứng của %s cùng %s, quy tụ danh bảo %s cùng kỳ trân khắp thiên hạ."
			% [year, venue_name_vi, mk_name, reg_name, host_name, co_host_name, lot_vi]
		)
	else:
		text = (
			"Năm %d, %s khai mạc tại %s (%s) dưới sự bảo chứng của %s, quy tụ danh bảo %s cùng kỳ trân khắp thiên hạ."
			% [year, venue_name_vi, mk_name, reg_name, host_name, lot_vi]
		)
	if prev_mk != "" and prev_mk != mk_name:
		text += " Quy mô kỳ hội năm nay được ví vượt xa phiên đấu giá trước tại %s." % prev_mk

	var auc_suffixes: Array = []
	if lot_name != "":
		auc_suffixes.append({"key": "history.evergreen_relic_rumour", "params": {"relic": lot_name}})

	var tparams := {
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"place": mk_name,
		"place_id": mk_id,
		"region": reg_name,
		"region_id": reg_id,
		"host_sect": host_name,
		"host_sect_id": host_sid,
		"co_host_sect": co_host_name,
		"co_host_sect_key": co_host_key,
		"auction_id": live_auc_id,
		"auction_fire_season": live_fire_s,
		"auction_lot_count": live_lot_count,
		"auction_venue": venue_name_vi,
		"auction_venue_en": venue_name_en,
		"auction_venue_display": venue_display,
		"auction_venue_place_id": venue_pid,
		"theme": theme_vi,
		"theme_en": theme_en,
		"featured_lot": lot_name,
		"featured_lot_id": live_feat_id,
		"previous_market": prev_mk,
	}
	var auc_people: Array = []
	if host_sid != "":
		auc_people.append(host_sid)
	if co_host_sid != "" and co_host_sid != host_sid:
		auc_people.append(co_host_sid)
	var auc_text_key: String = (
		"history.evergreen_grand_auction" if co_host_name != "" else "history.evergreen_grand_auction_solo"
	)
	var is_forced_ga: bool = bool(forced_opts.get("forced", false))
	var ga_extra := {}
	if is_forced_ga:
		ga_extra["forced"] = true
	var ga_cref: String = str(forced_opts.get("cause_ref", "")).strip_edges()
	if ga_cref != "":
		ga_extra["cause_ref"] = ga_cref
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_grand_auction",
		auc_text_key,
		text,
		auc_people,
		[mk_id],
		tparams,
		cycle_idx,
		auc_suffixes,
		ga_extra
	)
	var exp_s: int = maxi(abs_season + 4, live_fire_s + 1)
	var dur_ga: int = int(forced_opts.get("duration_seasons", 0))
	if dur_ga > 0:
		exp_s = abs_season + dur_ga
	_EventStore.set_flag(db, "world", "evergreen_grand_auction_active", exp_s, mk_id)
	var ga_entry_id: String = str(forced_opts.get("entry_id", ""))
	if ga_entry_id == "":
		ga_entry_id = "ga_%d" % cycle_idx
	_upsert_active_cycle(
		st,
		{
			"id": ga_entry_id,
			"cycle_id": CYCLE_GRAND_GATHERING,
			"kind": "grand_auction",
			"status": "announced",
			"forced": is_forced_ga,
			"year": year,
			"season": season,
			"cycle_index": cycle_idx,
			"start_abs_season": abs_season,
			"fire_season": live_fire_s,
			"expires_season": exp_s,
			"place_id": mk_id,
			"place_name": mk_name,
			"region_id": reg_id,
			"region_name": reg_name,
			"host_sect_id": host_sid,
			"host_sect_name": host_name,
			"co_host_sect_id": co_host_sid,
			"co_host_sect_name": co_host_name,
			"auction_id": live_auc_id,
			"lot_count": live_lot_count,
			"venue_name_vi": venue_name_vi,
			"venue_name_en": venue_name_en,
			"featured_lot_id": live_feat_id,
			"featured_lot_name": lot_name,
			"event_id": eid,
		}
	)
	cstate["auction_rot"] = int(cstate.get("auction_rot", 0)) + 1
	cstate["previous_auction_market"] = mk_name
	return eid


static func _fire_sect_tournament(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary,
	player_id: String,
	forced_opts: Dictionary = {}
) -> String:
	var hosts: Array = db.find("sects", func(s): return str(s.get("status", "active")) == "active" and str(s.get("kind", "")) == "great")
	if hosts.is_empty():
		hosts = db.find("sects", func(s): return str(s.get("status", "active")) == "active")
	var target_reg_t: String = str(forced_opts.get("region_id", "")).strip_edges()
	if target_reg_t != "":
		var reg_hosts: Array = hosts.filter(func(s): return str((s as Dictionary).get("region_id", "")) == target_reg_t)
		if reg_hosts.is_empty():
			reg_hosts = db.find(
				"sects",
				func(s): return str(s.get("status", "active")) == "active" and str(s.get("region_id", "")) == target_reg_t
			)
		if not reg_hosts.is_empty():
			hosts = reg_hosts
	if hosts.is_empty():
		return ""
	hosts.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))

	var tourn_rot: int = int(cstate.get("tournament_rot", 0))
	var offset: int = int(RngUtils.stable_hash("%s:eg_trn_off" % s_key) % hosts.size())
	var host: Dictionary = hosts[(offset + tourn_rot) % hosts.size()] as Dictionary
	var host_id: String = str(host.get("id", ""))
	var host_name: String = str(host.get("name", host_id))
	var hq_id: String = str(host.get("hq_place_id", ""))
	var hq_rec: Dictionary = db.peek_record("places", hq_id) if hq_id != "" else {}
	var hq_name: String = str(hq_rec.get("name", host_name)) if not hq_rec.is_empty() else host_name
	var reg_id: String = str(hq_rec.get("region_id", host.get("region_id", "")))
	var reg_rec: Dictionary = db.peek_record("regions", reg_id) if reg_id != "" else {}
	var reg_name: String = str(reg_rec.get("name", reg_id)) if not reg_rec.is_empty() else "Thiên Nguyên"

	var trn_entry_id: String = str(forced_opts.get("entry_id", ""))
	if trn_entry_id == "":
		trn_entry_id = "trn_%d" % cycle_idx
	var trn_claim_ref: String = "tournament:" + trn_entry_id

	# Spotlight top 2-3 living rising non-player contenders; contenders[0] stands as incumbent champion
	# during the open challenge window (Council P0-7, Codex GP20) before autonomous settlement.
	var contenders: Array = _pick_tournament_contenders(db, player_id, 3, abs_season, trn_claim_ref)
	var contender_ids: Array = []
	var contender_names: PackedStringArray = PackedStringArray()
	for c_rec in contenders:
		var cd: Dictionary = c_rec as Dictionary
		contender_ids.append(str(cd.get("id", "")))
		contender_names.append(str(cd.get("name", str(cd.get("id", "")))))

	var prev_champ: String = str(cstate.get("previous_winner", ""))
	var inc_id: String = ""
	var inc_name: String = ""
	var inc_sid: String = ""
	var inc_sect_name: String = ""
	var inc_realm: int = 0
	var new_champ_label: String = host_name
	var gg_cfg: Dictionary = _cycles_cfg(gd).get(CYCLE_GRAND_GATHERING, {}) as Dictionary if _cycles_cfg(gd).get(CYCLE_GRAND_GATHERING) is Dictionary else {}
	var dur_trn: int = int(forced_opts.get("duration_seasons", 0))
	var challenge_win: int = dur_trn if dur_trn > 0 else maxi(1, int(gg_cfg.get("tournament_challenge_seasons", DEFAULT_TOURNAMENT_CHALLENGE_WINDOW)))
	var deadline_s: int = abs_season + challenge_win

	var text: String = ""
	if not contenders.is_empty():
		var incumbent: Dictionary = contenders[0] as Dictionary
		inc_id = str(incumbent.get("id", ""))
		inc_name = str(incumbent.get("name", inc_id))
		inc_realm = int(incumbent.get("realm_index", 0))
		var v_realm: String = gd.realm_label(inc_realm, int(incumbent.get("stage", 0)))
		inc_sid = str(incumbent.get("sect_id", ""))
		inc_sect_name = str(db.peek_record("sects", inc_sid).get("name", "")).strip_edges() if inc_sid != "" else ""
		if inc_sect_name == "":
			inc_sect_name = ROGUE_CULTIVATOR_LABEL_VI
		new_champ_label = "%s (%s)" % [inc_name, inc_sect_name]
		var others_str: String = ", ".join(contender_names.slice(1)) if contender_names.size() > 1 else ""
		if others_str != "":
			text = (
				"Năm %d, %s đăng đàn mở Đại Hội Tông Môn tại %s; đương kim thủ lôi %s (%s, %s) tiếp chiêu quần hùng cùng %s, mở kỳ khiêu chiến %d mùa."
				% [year, host_name, hq_name, inc_name, v_realm, inc_sect_name, others_str, challenge_win]
			)
		else:
			text = (
				"Năm %d, %s đăng đàn mở Đại Hội Tông Môn tại %s; đương kim thủ lôi %s (%s, %s) trấn đàn chờ khách luận kiếm trong %d mùa."
				% [year, host_name, hq_name, inc_name, v_realm, inc_sect_name, challenge_win]
			)
	else:
		text = "Năm %d, %s đăng đàn mở Đại Hội Tông Môn tại %s, các đại tông cử đệ tử tinh anh luận kiếm tỷ thí trong %d mùa." % [year, host_name, hq_name, challenge_win]

	var trn_suffixes: Array = []
	if prev_champ != "":
		text += " Khôi thủ kỳ trước là %s tiếp tục trở thành thước đo của thế hệ mới." % prev_champ
		trn_suffixes.append({"key": "history.evergreen_previous_winner", "params": {"previous_winner": prev_champ}})

	var people_refs: Array = contender_ids.duplicate()
	if host_id != "":
		people_refs.append(host_id)
	var tparams := {
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"host_sect": host_name,
		"host_sect_id": host_id,
		"place": hq_name,
		"place_id": hq_id,
		"contenders": Array(contender_names),
		"incumbent": inc_name,
		"incumbent_id": inc_id,
		"winner": new_champ_label,
		"previous_winner": prev_champ,
		"challenge_open": true,
		"challenge_deadline_season": deadline_s,
	}
	var is_forced_trn: bool = bool(forced_opts.get("forced", false))
	var trn_extra := {}
	if is_forced_trn:
		trn_extra["forced"] = true
	var trn_cref: String = str(forced_opts.get("cause_ref", "")).strip_edges()
	if trn_cref != "":
		trn_extra["cause_ref"] = trn_cref
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_sect_tournament",
		"history.evergreen_sect_tournament",
		text,
		people_refs,
		[hq_id] if hq_id != "" else [],
		tparams,
		cycle_idx,
		trn_suffixes,
		trn_extra
	)
	_EventStore.set_flag(db, "world", "evergreen_sect_tournament_active", deadline_s, host_id)
	for cid_v in contender_ids:
		var cpid: String = str(cid_v)
		if cpid != "":
			WorldTicker.try_claim_actors(db, [cpid], CLAIM_OWNER, trn_claim_ref, deadline_s, abs_season)
	var trn_rec := {
		"id": trn_entry_id,
		"claim_ref": trn_claim_ref,
		"cycle_id": CYCLE_GRAND_GATHERING,
		"kind": "sect_tournament",
		"status": "announced",
		"forced": is_forced_trn,
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"start_abs_season": abs_season,
		"challenge_deadline_season": deadline_s,
		"expires_season": deadline_s,
		"host_sect_id": host_id,
		"host_sect_name": host_name,
		"place_id": hq_id,
		"place_name": hq_name,
		"region_id": reg_id,
		"region_name": reg_name,
		"incumbent_id": inc_id,
		"incumbent_name": inc_name,
		"incumbent_sect_id": inc_sid,
		"incumbent_sect_name": inc_sect_name,
		"incumbent_realm_index": inc_realm,
		"incumbent_label": new_champ_label,
		"contender_ids": contender_ids,
		"contender_names": Array(contender_names),
		"previous_winner": prev_champ,
		"player_challenged": false,
		"player_won": false,
		"winner_id": inc_id,
		"winner_name": new_champ_label,
		"event_id": eid,
	}
	var existing_open: Variant = cstate.get("open_tournament", null)
	if is_forced_trn and existing_open is Dictionary and not (existing_open as Dictionary).is_empty():
		var ft_arr: Array = Array(st.get("forced_tournaments", []))
		ft_arr.append(trn_rec.duplicate(true))
		st["forced_tournaments"] = ft_arr
	else:
		cstate["open_tournament"] = trn_rec.duplicate(true)
	cstate["tournament_rot"] = tourn_rot + 1
	_upsert_active_cycle(st, trn_rec)
	return eid


static func _resolve_living_tournament_incumbent(db: WorldDB, trn: Dictionary) -> Dictionary:
	var orig_id: String = str(trn.get("incumbent_id", ""))
	var cand_ids: Array = []
	if orig_id != "":
		cand_ids.append(orig_id)
	for cid_v in Array(trn.get("contender_ids", [])):
		var cid_s: String = str(cid_v)
		if cid_s != "" and not cand_ids.has(cid_s):
			cand_ids.append(cid_s)
	for cid in cand_ids:
		var rec: Dictionary = db.peek_record("people", str(cid))
		if rec.is_empty() or not bool(rec.get("alive", false)) or bool(rec.get("is_player", false)) or bool(rec.get("is_beast", false)):
			continue
		var cname: String = str(rec.get("name", str(cid)))
		var csid: String = str(rec.get("sect_id", ""))
		var csname: String = str(db.peek_record("sects", csid).get("name", "")).strip_edges() if csid != "" else ""
		if csname == "":
			csname = ROGUE_CULTIVATOR_LABEL_VI
		var clabel: String = (
			str(trn.get("incumbent_label", "%s (%s)" % [cname, csname]))
			if str(cid) == orig_id and str(trn.get("incumbent_label", "")) != ""
			else "%s (%s)" % [cname, csname]
		)
		return {
			"found": true,
			"id": str(cid),
			"name": cname,
			"sect_id": csid,
			"sect_name": csname,
			"realm_index": int(rec.get("realm_index", 0)),
			"label": clabel,
			"rec": rec,
		}
	return {"found": false, "id": "", "name": "", "sect_id": "", "sect_name": "", "realm_index": -1, "label": "", "rec": {}}


static func _parse_tournament_fight_result(
	fight_result: Variant, trn: Dictionary, player: Character, inc_rec: Dictionary
) -> Dictionary:
	var raw_r: Variant = fight_result
	if raw_r is Callable:
		var cb: Callable = raw_r as Callable
		if not cb.is_valid():
			return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}
		raw_r = cb.call(trn.duplicate(true), player, inc_rec.duplicate(true))
	if raw_r == null:
		return {"valid": false, "player_won": false, "code": "", "reason": "missing_fight_result"}
	if raw_r is FightResult:
		var fr: FightResult = raw_r as FightResult
		var wc: String = fr.win_code()
		if wc == "A":
			return {"valid": true, "player_won": true, "code": "win", "reason": ""}
		if wc == "B":
			return {"valid": true, "player_won": false, "code": "loss", "reason": ""}
		if wc in ["draw", "time", "flight"]:
			return {"valid": true, "player_won": false, "code": wc, "reason": ""}
		return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}
	if raw_r is Dictionary:
		var rd: Dictionary = raw_r as Dictionary
		if rd.is_empty():
			return {"valid": false, "player_won": false, "code": "", "reason": "missing_fight_result"}
		if rd.has("fight_result") and rd["fight_result"] is FightResult:
			return _parse_tournament_fight_result(rd["fight_result"], trn, player, inc_rec)
		if rd.has("win") and rd["win"] is bool:
			var won_b: bool = bool(rd["win"])
			return {"valid": true, "player_won": won_b, "code": "win" if won_b else "loss", "reason": ""}
		if rd.has("winner"):
			var wv: Variant = rd["winner"]
			if wv is int:
				var wi: int = int(wv)
				if wi == FightResult.Winner.A:
					return {"valid": true, "player_won": true, "code": "win", "reason": ""}
				if wi == FightResult.Winner.B:
					return {"valid": true, "player_won": false, "code": "loss", "reason": ""}
				if wi == FightResult.Winner.DRAW:
					return {"valid": true, "player_won": false, "code": "draw", "reason": ""}
				return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}
			if wv is String:
				var ws_raw: String = str(wv).strip_edges()
				var ws: String = ws_raw.to_lower()
				var pid: String = player.id if player != null else ""
				var iid: String = str(inc_rec.get("id", ""))
				if ws in ["a", "player", "win", "victory", "knockout", "a_win"] or (pid != "" and ws_raw == pid):
					return {"valid": true, "player_won": true, "code": "win", "reason": ""}
				if ws in ["b", "opponent", "incumbent", "npc", "loss", "lose", "down", "defeat", "b_win"] or (iid != "" and ws_raw == iid):
					return {"valid": true, "player_won": false, "code": "loss", "reason": ""}
				if ws in ["draw", "tie", "time", "flight", "flee"]:
					return {"valid": true, "player_won": false, "code": ws, "reason": ""}
				return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}
		if rd.has("result") or rd.has("code"):
			var rv: Variant = rd.get("result", rd.get("code", null))
			if rv is FightResult:
				return _parse_tournament_fight_result(rv, trn, player, inc_rec)
			if rv is String:
				return _parse_tournament_fight_result(rv, trn, player, inc_rec)
		return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}
	if raw_r is String:
		var rs: String = str(raw_r).strip_edges().to_lower()
		if rs in ["win", "knockout", "victory", "a_win", "a"]:
			return {"valid": true, "player_won": true, "code": rs, "reason": ""}
		if rs in ["loss", "lose", "down", "defeat", "b_win", "b", "draw", "tie", "time", "flight", "flee"]:
			return {"valid": true, "player_won": false, "code": rs, "reason": ""}
		return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}
	return {"valid": false, "player_won": false, "code": "", "reason": "invalid_fight_result"}


## Pure eligibility check for the opt-in Great Sect Tournament 1v1 nonlethal challenge
## (Council P0-7, Codex GP20). Never mutates WorldDB or draws RNG.
static func can_enter_tournament(
	db: WorldDB, player: Character, current_abs_season: int = -1
) -> Dictionary:
	var base := {
		"ok": false,
		"reason": "no_open_tournament",
		"at_venue": false,
		"tournament": {},
		"place_id": "",
		"host_sect_id": "",
		"incumbent_id": "",
		"incumbent_name": "",
		"seasons_left": 0,
	}
	if db == null or not db.has_record("world", WORLD_STATE_ID):
		return base
	var st: Dictionary = _load_state(db)
	var gg: Dictionary = _ensure_cycle_state(st.cycles as Dictionary, CYCLE_GRAND_GATHERING)
	var trn_v: Variant = gg.get("open_tournament", null)
	if not (trn_v is Dictionary) or (trn_v as Dictionary).is_empty():
		return base
	var trn: Dictionary = (trn_v as Dictionary).duplicate(true)
	if str(trn.get("status", "")) != "announced" or bool(trn.get("player_challenged", false)):
		base["reason"] = "tournament_already_settled"
		base["tournament"] = trn
		return base
	var deadline_s: int = int(trn.get("challenge_deadline_season", -1))
	var seasons_left: int = maxi(0, deadline_s - current_abs_season) if (current_abs_season >= 0 and deadline_s >= 0) else DEFAULT_TOURNAMENT_CHALLENGE_WINDOW
	var place_id: String = str(trn.get("place_id", ""))
	var host_sid: String = str(trn.get("host_sect_id", ""))
	var inc_info: Dictionary = _resolve_living_tournament_incumbent(db, trn)
	var inc_id: String = str(inc_info.id)
	var inc_name: String = str(inc_info.name)
	if bool(inc_info.found):
		trn["incumbent_id"] = inc_id
		trn["incumbent_name"] = inc_name
		trn["incumbent_sect_id"] = str(inc_info.sect_id)
		trn["incumbent_sect_name"] = str(inc_info.sect_name)
		trn["incumbent_realm_index"] = int(inc_info.realm_index)
		trn["incumbent_label"] = str(inc_info.label)
	base["tournament"] = trn
	base["place_id"] = place_id
	base["host_sect_id"] = host_sid
	base["incumbent_id"] = inc_id
	base["incumbent_name"] = inc_name
	base["seasons_left"] = seasons_left

	if current_abs_season >= 0 and deadline_s >= 0 and current_abs_season >= deadline_s:
		base["reason"] = "window_expired"
		return base
	if player == null or not player.alive:
		base["reason"] = "player_unavailable"
		return base
	if not bool(inc_info.found):
		base["reason"] = "no_incumbent"
		return base
	if host_sid != "":
		var hrec: Dictionary = db.peek_record("sects", host_sid)
		if hrec.is_empty() or str(hrec.get("status", "active")) != "active":
			base["reason"] = "host_sect_fallen"
			return base
		var st_rec: Dictionary = db.peek_record(SectMembers.TABLE, "%s:%s" % [host_sid, player.id])
		if bool(st_rec.get("expelled_from_sect", false)) or float(st_rec.get("standing", 0.0)) <= -30.0:
			base["reason"] = "hostile_to_host_sect"
			return base
	var at_venue: bool = place_id == "" or player.location_id == place_id
	base["at_venue"] = at_venue
	if not at_venue:
		base["reason"] = "not_at_venue"
		return base
	base["ok"] = true
	base["reason"] = ""
	return base


## Resolves the player's optional nonlethal 1v1 Sect Tournament challenge against the incumbent champion
## (Council P0-7, Codex GP20). Accepts a [FightResult], a native combat result dict (`win`/`winner`/`result`),
## a `"win"`/`"loss"`/`"knockout"`/`"down"` string, or a `Callable(tournament, player, incumbent_rec)`.
## Refuses missing or invalid fight results without mutating or closing the challenge window.
static func resolve_player_tournament_challenge(
	db: WorldDB,
	gd: GameData,
	player: Character,
	year: int,
	season: int,
	fight_result: Variant = null,
	opts: Dictionary = {}
) -> Dictionary:
	if db == null or gd == null or player == null:
		return {"ok": false, "reason": "missing_context"}
	var abs_s: int = MapChange.abs_season(year, season, gd)
	var check: Dictionary = can_enter_tournament(db, player, abs_s)
	if not bool(check.ok):
		if not (str(check.reason) == "not_at_venue" and bool(opts.get("ignore_location", false))):
			return check

	var st: Dictionary = _load_state(db)
	var cmap: Dictionary = st.cycles as Dictionary
	var gg: Dictionary = _ensure_cycle_state(cmap, CYCLE_GRAND_GATHERING)
	var trn: Dictionary = (gg.get("open_tournament", {}) as Dictionary).duplicate(true)
	var inc_info: Dictionary = _resolve_living_tournament_incumbent(db, trn)
	if not bool(inc_info.found):
		return {"ok": false, "reason": "no_incumbent", "nonlethal": true, "tournament": trn}
	var inc_id: String = str(inc_info.id)
	var inc_rec: Dictionary = db.peek_record("people", inc_id)
	var inc_name: String = str(inc_info.name)
	var inc_label: String = str(inc_info.label)
	trn["incumbent_id"] = inc_id
	trn["incumbent_name"] = inc_name
	trn["incumbent_sect_id"] = str(inc_info.sect_id)
	trn["incumbent_sect_name"] = str(inc_info.sect_name)
	trn["incumbent_realm_index"] = int(inc_info.realm_index)
	trn["incumbent_label"] = inc_label

	var parsed: Dictionary = _parse_tournament_fight_result(fight_result, trn, player, inc_rec)
	if not bool(parsed.valid):
		return {"ok": false, "reason": str(parsed.reason), "nonlethal": true, "tournament": trn}

	var host_id: String = str(trn.get("host_sect_id", ""))
	var host_name: String = str(trn.get("host_sect_name", host_id))
	var hq_id: String = str(trn.get("place_id", ""))
	var hq_name: String = str(trn.get("place_name", host_name))
	var cycle_idx: int = int(trn.get("cycle_index", 0))
	var outcome_code: String = str(parsed.code)
	var player_won: bool = bool(parsed.player_won)
	var p_sect_name: String = (
		str(db.peek_record("sects", player.sect_id).get("name", "")).strip_edges()
		if player.sect_id != ""
		else ""
	)
	if p_sect_name == "":
		p_sect_name = ROGUE_CULTIVATOR_LABEL_VI
	var winner_id: String = player.id if player_won else inc_id
	var winner_label: String = (
		"%s (%s)" % [player.name, p_sect_name]
		if player_won
		else inc_label
	)

	# Strictly nonlethal: neither fighter dies; victor earns durable host sect standing, contribution,
	# conserved treasury prize purse, commemorative champion relic, player renown/reputation, and chronicle record.
	var renown_gained: int = 0
	var host_standing_delta: float = 0.0
	var host_contrib_gained: int = 0
	var prize_lt_gained: int = 0
	var prize_relic_id: String = ""
	var champion_title: String = ""
	var champion_title_key: String = ""
	var champion_title_params: Dictionary = {}
	if player_won:
		renown_gained = 35
		var wins_now: int = int(player.interaction_flags.get("tournament_wins", 0)) + 1
		champion_title_key = "ui.evergreen.tournament_champion_title"
		champion_title_params = {"host": host_name}
		champion_title = "Grand Tournament Champion (%s)" % host_name
		player.interaction_flags["tournament_renown"] = int(player.interaction_flags.get("tournament_renown", 0)) + renown_gained
		player.interaction_flags["tournament_wins"] = wins_now
		player.interaction_flags["tournament_champion"] = true
		player.interaction_flags["tournament_champion_title"] = champion_title
		player.interaction_flags["tournament_champion_title_key"] = champion_title_key
		player.interaction_flags["tournament_champion_title_params"] = champion_title_params.duplicate(true)
		player.interaction_flags["last_tournament_year"] = year
		player.interaction_flags["last_tournament_host_sect_id"] = host_id
		player.player_milestones["evergreen_tournament_champion"] = true
		player.player_milestones["evergreen_tournament_win_%d" % cycle_idx] = true
		var prec: Dictionary = db.get_record("people", player.id)
		if not prec.is_empty():
			prec["reputation"] = float(prec.get("reputation", 0.0)) + float(renown_gained)
			prec["tournament_renown"] = int(player.interaction_flags["tournament_renown"])
			prec["tournament_wins"] = wins_now
			prec["tournament_champion"] = true
			prec["tournament_champion_title"] = champion_title
			prec["tournament_champion_title_key"] = champion_title_key
			prec["tournament_champion_title_params"] = champion_title_params.duplicate(true)
			var p_flags: Dictionary = Dictionary(prec.get("interaction_flags", {})).duplicate(true)
			p_flags["tournament_renown"] = int(player.interaction_flags["tournament_renown"])
			p_flags["tournament_wins"] = wins_now
			p_flags["tournament_champion"] = true
			p_flags["tournament_champion_title"] = champion_title
			p_flags["tournament_champion_title_key"] = champion_title_key
			p_flags["tournament_champion_title_params"] = champion_title_params.duplicate(true)
			p_flags["last_tournament_year"] = year
			p_flags["last_tournament_host_sect_id"] = host_id
			prec["interaction_flags"] = p_flags
			var p_miles: Dictionary = Dictionary(prec.get("player_milestones", {})).duplicate(true)
			p_miles["evergreen_tournament_champion"] = true
			p_miles["evergreen_tournament_win_%d" % cycle_idx] = true
			db.sync_purse(str(prec.get("id", "")))
			prec["player_milestones"] = p_miles
			db.put("people", prec)
		if host_id != "" and db.has_record("sects", host_id):
			var sm := SectMembers.new(gd, db)
			var is_host_member: bool = player.sect_id == host_id
			host_standing_delta = sm.change_standing(host_id, player.id, 12.0 if is_host_member else 10.0)
			host_contrib_gained = 80
			var mrec: Dictionary = sm.record(host_id, player.id)
			mrec["contribution"] = int(mrec.get("contribution", 0)) + host_contrib_gained
			db.put(SectMembers.TABLE, mrec)
			# Conserved treasury prize purse (strictly MoneyLedger-conserved, <= 5% of host treasury).
			var hsect: Dictionary = db.peek_record("sects", host_id)
			var h_treasury: float = maxf(0.0, float(hsect.get("treasury", 0.0)))
			var prize_caps := [40.0, 160.0, 600.0, 2400.0, 9000.0]
			var cap_v: float = float(prize_caps[clampi(player.realm_index, 0, prize_caps.size() - 1)])
			var want_prize: float = floorf(minf(cap_v, h_treasury * 0.05))
			if want_prize >= 1.0:
				prize_lt_gained = int(
					MoneyLedger.new(db, player).transfer("sect:%s" % host_id, "player", want_prize, "tournament_prize")
				)
		# Commemorative Champion Relic / Medallion (zero MoneyLedger minting; value 0 trophy or realm artifact).
		var trophy_name: String = "Champion Medallion — %s" % host_name
		var relic: Dictionary = {}
		if gd != null:
			var trng := RngUtils.keyed_rng("eg_trn_relic:%s:%d:%d" % [player.id, cycle_idx, year])
			var item_f := ItemFactory.new(gd)
			relic = item_f.artifact(trng, clampi(player.realm_index, 0, 4), mini(2, 1 + int(player.realm_index / 2)), "", "", trophy_name)
		else:
			relic = {"kind": "artifact", "name": trophy_name, "tier": clampi(player.realm_index, 0, 4), "grade": 1}
		relic["tournament_relic"] = true
		relic["tournament_cycle_index"] = cycle_idx
		relic["tournament_year"] = year
		relic["tournament_host_sect_id"] = host_id
		relic["name_key"] = "ui.evergreen.tournament_relic_name"
		relic["name_params"] = {"host": host_name}
		relic["provenance"] = "Awarded to %s as Champion of the %s Great Sect Tournament (Year %d)." % [player.name, host_name, year]
		relic["provenance_key"] = "ui.evergreen.tournament_relic_provenance"
		relic["provenance_params"] = {"actor": player.name, "host": host_name, "year": year}
		relic["text_key"] = "ui.evergreen.tournament_relic_provenance"
		relic["text_params"] = {"actor": player.name, "host": host_name, "year": year}
		relic["owner_id"] = player.id
		prize_relic_id = db.add("items", relic)
		player.interaction_flags["last_tournament_relic_id"] = prize_relic_id
		var prec2: Dictionary = db.get_record("people", player.id)
		if not prec2.is_empty():
			var pf2: Dictionary = Dictionary(prec2.get("interaction_flags", {})).duplicate(true)
			pf2["last_tournament_relic_id"] = prize_relic_id
			db.sync_purse(str(prec2.get("id", "")))
			prec2["interaction_flags"] = pf2
			db.put("people", prec2)
		_EventStore.set_flag(
			db,
			"world",
			"evergreen_tournament_champion_player",
			-1,
			{"player_id": player.id, "year": year, "host_sect_id": host_id, "title": champion_title}
		)

	trn["status"] = "settled"
	trn["player_challenged"] = true
	trn["player_won"] = player_won
	trn["challenge_result"] = outcome_code
	trn["winner_id"] = winner_id
	trn["winner_name"] = winner_label
	trn["settled_year"] = year
	trn["settled_season"] = season
	trn["settled_reason"] = "player_challenge"

	var settle_text: String = (
		"Năm %d, tại Đại Hội Tông Môn %s (%s), %s đăng đài luận kiếm hạ gục thủ lôi %s, đoạt danh hiệu khôi thủ!"
		% [year, host_name, hq_name, player.name, inc_name]
		if player_won
		else "Năm %d, tại Đại Hội Tông Môn %s (%s), %s đăng đài khiêu chiến nhưng thủ lôi %s vẫn vững ngôi khôi thủ."
		% [year, host_name, hq_name, player.name, inc_name]
	)
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_sect_tournament_settled",
		"history.evergreen_sect_tournament_settled",
		settle_text,
		[player.id, inc_id, host_id] if host_id != "" else [player.id, inc_id],
		[hq_id] if hq_id != "" else [],
		{
			"year": year,
			"season": season,
			"cycle_index": cycle_idx,
			"host_sect": host_name,
			"host_sect_id": host_id,
			"place": hq_name,
			"place_id": hq_id,
			"player_challenged": true,
			"player_won": player_won,
			"nonlethal": true,
			"incumbent": inc_name,
			"incumbent_id": inc_id,
			"winner": winner_label,
			"winner_id": winner_id,
		},
		cycle_idx
	)
	trn["settled_event_id"] = eid
	gg["previous_winner"] = winner_label
	_release_tournament_claims(db, trn)
	gg.erase("open_tournament")
	_upsert_active_cycle(st, trn)
	cmap[CYCLE_GRAND_GATHERING] = gg
	_persist_state(db, st, cmap)

	return {
		"ok": true,
		"nonlethal": true,
		"result": outcome_code,
		"player_won": player_won,
		"renown_gained": renown_gained,
		"host_standing_delta": host_standing_delta,
		"host_contrib_gained": host_contrib_gained,
		"prize_lt_gained": prize_lt_gained,
		"prize_relic_id": prize_relic_id,
		"champion_title": champion_title,
		"winner_id": winner_id,
		"winner_name": winner_label,
		"incumbent_id": inc_id,
		"incumbent_name": inc_name,
		"event_id": eid,
		"tournament": trn,
	}


## Pure read helper for Rankings/Dialogue/GameQuery: returns durable Tournament Champion summary for [param person_id].
static func tournament_champion_summary(db: WorldDB, person_id: String) -> Dictionary:
	var out := {
		"is_champion": false,
		"renown": 0,
		"wins": 0,
		"title": "",
		"last_year": 0,
		"host_sect_id": "",
		"relic_id": "",
	}
	if db == null or person_id == "":
		return out
	var prec: Dictionary = db.peek_record("people", person_id)
	if prec.is_empty():
		return out
	var flags: Dictionary = Dictionary(prec.get("interaction_flags", {}))
	var miles: Dictionary = Dictionary(prec.get("player_milestones", {}))
	var renown: int = maxi(int(prec.get("tournament_renown", 0)), int(flags.get("tournament_renown", 0)))
	var wins: int = maxi(int(prec.get("tournament_wins", 0)), int(flags.get("tournament_wins", 0)))
	var is_champ: bool = (
		bool(prec.get("tournament_champion", false))
		or bool(flags.get("tournament_champion", false))
		or bool(miles.get("evergreen_tournament_champion", false))
		or wins > 0
	)
	out["is_champion"] = is_champ
	out["renown"] = renown
	out["wins"] = wins
	out["title"] = str(prec.get("tournament_champion_title", flags.get("tournament_champion_title", "")))
	out["last_year"] = int(flags.get("last_tournament_year", 0))
	out["host_sect_id"] = str(flags.get("last_tournament_host_sect_id", ""))
	out["relic_id"] = str(flags.get("last_tournament_relic_id", ""))
	return out


## Records completion of a Beast Tide / Demonic Incursion Defense Bounty in [param region_id],
## trimming the active crisis's remaining duration by 1 season (floor `current_abs_season + 1`)
## and updating regional/province hazard expiry and world defense flags.
static func record_defense_bounty_completed(
	db: WorldDB, _gd: GameData, region_id: String, current_abs_season: int
) -> Dictionary:
	if db == null or region_id == "" or current_abs_season < 0:
		return {"ok": false, "reason": "missing_context"}
	var reg: Dictionary = db.get_record("regions", region_id)
	if reg.is_empty():
		return {"ok": false, "reason": "unknown_region"}
	var cp_v: Variant = reg.get("crisis_pressure", null)
	if not (cp_v is Dictionary):
		return {"ok": false, "reason": "no_active_crisis"}
	var cp: Dictionary = (cp_v as Dictionary).duplicate(true)
	var old_exp: int = int(cp.get("expires_season", -1))
	if old_exp <= current_abs_season:
		return {"ok": false, "reason": "crisis_expired"}
	var new_exp: int = maxi(current_abs_season + 1, old_exp - 1)
	cp["expires_season"] = new_exp
	cp["defense_bounties_completed"] = int(cp.get("defense_bounties_completed", 0)) + 1
	reg["crisis_pressure"] = cp
	db.put("regions", reg)
	if WorldDB.TABLES.has("provinces"):
		for raw_prov in db.all("provinces"):
			if raw_prov is Dictionary and str((raw_prov as Dictionary).get("region_id", "")) == region_id:
				var prov: Dictionary = raw_prov as Dictionary
				var h_v: Variant = prov.get("beast_tide_hazard", null)
				if h_v is Dictionary:
					var h: Dictionary = (h_v as Dictionary).duplicate(true)
					h["expires_season"] = new_exp
					prov["beast_tide_hazard"] = h
					db.put("provinces", prov)
	var def_flag_key: String = "evergreen_defense_quest_region_%s" % region_id
	var cur_flag: Variant = _EventStore.get_flag(db, "world", def_flag_key, current_abs_season, null)
	if cur_flag is Dictionary:
		var fd: Dictionary = (cur_flag as Dictionary).duplicate(true)
		fd["defense_bounties_completed"] = int(cp["defense_bounties_completed"])
		_EventStore.set_flag(db, "world", def_flag_key, new_exp, fd)
	var bt_mode: String = str(cp.get("kind", "beast_tide"))
	_EventStore.set_flag(db, "world", "evergreen_beast_tide_region_%s" % region_id, new_exp, bt_mode)
	var st: Dictionary = _load_state(db)
	var cmap: Dictionary = Dictionary(st.get("cycles", {}))
	var cycles_arr: Array = Array(st.get("active_cycles", []))
	var changed_cycle: bool = false
	for i in cycles_arr.size():
		if not (cycles_arr[i] is Dictionary):
			continue
		var entry: Dictionary = (cycles_arr[i] as Dictionary).duplicate(true)
		if (
			str(entry.get("cycle_id", "")) == CYCLE_BEAST_TIDE
			and str(entry.get("region_id", "")) == region_id
			and int(entry.get("expires_season", -1)) > current_abs_season
		):
			entry["expires_season"] = new_exp
			entry["defense_bounties_completed"] = int(cp["defense_bounties_completed"])
			cycles_arr[i] = entry
			changed_cycle = true
	if changed_cycle:
		st["active_cycles"] = cycles_arr
		_persist_state(db, st, cmap)
	return {
		"ok": true,
		"region_id": region_id,
		"old_expires_season": old_exp,
		"new_expires_season": new_exp,
		"defense_bounties_completed": int(cp["defense_bounties_completed"]),
	}


static func _maybe_settle_expired_tournament(
	db: WorldDB,
	_gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	st: Dictionary,
	gg: Dictionary
) -> String:
	var trn_v: Variant = gg.get("open_tournament", null)
	if not (trn_v is Dictionary) or (trn_v as Dictionary).is_empty():
		return ""
	var trn: Dictionary = (trn_v as Dictionary).duplicate(true)
	if str(trn.get("status", "")) != "announced":
		_release_tournament_claims(db, trn)
		gg.erase("open_tournament")
		return ""
	var deadline_s: int = int(trn.get("challenge_deadline_season", -1))
	if deadline_s < 0 or abs_season < deadline_s:
		return ""
	var inc_info: Dictionary = _resolve_living_tournament_incumbent(db, trn)
	if not bool(inc_info.found):
		trn["status"] = "cancelled"
		trn["settled_year"] = year
		trn["settled_season"] = season
		trn["settled_reason"] = "no_living_contender"
		trn["winner_id"] = ""
		trn["winner_name"] = ""
		_release_tournament_claims(db, trn)
		gg.erase("open_tournament")
		_upsert_active_cycle(st, trn)
		return ""
	var host_id: String = str(trn.get("host_sect_id", ""))
	var host_name: String = str(trn.get("host_sect_name", host_id))
	var hq_id: String = str(trn.get("place_id", ""))
	var hq_name: String = str(trn.get("place_name", host_name))
	var inc_id: String = str(inc_info.id)
	var inc_name: String = str(inc_info.name)
	var winner_label: String = str(inc_info.label)
	var cycle_idx: int = int(trn.get("cycle_index", 0))

	trn["incumbent_id"] = inc_id
	trn["incumbent_name"] = inc_name
	trn["incumbent_sect_id"] = str(inc_info.sect_id)
	trn["incumbent_sect_name"] = str(inc_info.sect_name)
	trn["incumbent_realm_index"] = int(inc_info.realm_index)
	trn["incumbent_label"] = winner_label
	trn["status"] = "settled"
	trn["settled_year"] = year
	trn["settled_season"] = season
	trn["settled_reason"] = "autonomous"
	trn["winner_id"] = inc_id
	trn["winner_name"] = winner_label

	var people_refs: Array = []
	if inc_id != "":
		people_refs.append(inc_id)
	if host_id != "":
		people_refs.append(host_id)
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_sect_tournament_settled",
		"history.evergreen_sect_tournament_settled",
		"Năm %d, Đại Hội Tông Môn %s tại %s khép màn; %s giữ vững ngôi khôi thủ." % [year, host_name, hq_name, winner_label],
		people_refs,
		[hq_id] if hq_id != "" else [],
		{
			"year": year,
			"season": season,
			"cycle_index": cycle_idx,
			"host_sect": host_name,
			"host_sect_id": host_id,
			"place": hq_name,
			"place_id": hq_id,
			"player_challenged": false,
			"player_won": false,
			"nonlethal": true,
			"incumbent": inc_name,
			"incumbent_id": inc_id,
			"winner": winner_label,
			"winner_id": inc_id,
		},
		cycle_idx
	)
	trn["settled_event_id"] = eid
	gg["previous_winner"] = winner_label
	_release_tournament_claims(db, trn)
	gg.erase("open_tournament")
	_upsert_active_cycle(st, trn)
	return eid


static func _release_tournament_claims(db: WorldDB, trn: Dictionary) -> void:
	if db == null or trn.is_empty():
		return
	var claim_ref: String = str(trn.get("claim_ref", "")).strip_edges()
	if claim_ref == "":
		var tid: String = str(trn.get("id", "")).strip_edges()
		if tid != "":
			claim_ref = "tournament:" + tid
	if claim_ref != "":
		WorldTicker.release_actor_claims(db, CLAIM_OWNER, claim_ref)


static func _pick_tournament_contenders(
	db: WorldDB, player_id: String, limit: int, abs_season: int = -1, ignore_ref: String = ""
) -> Array:
	var rising: Array = []
	var fallback: Array = []
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == player_id:
			continue
		if abs_season >= 0 and WorldTicker.is_actor_claimed(db, pid, abs_season, CLAIM_OWNER, ignore_ref):
			continue
		var age_v: float = float(p.get("age", 30.0))
		if age_v <= 90.0:
			rising.append(p)
		else:
			fallback.append(p)
	var src: Array = rising if rising.size() >= limit else (rising + fallback)
	src.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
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
			return str(a.get("id", "")) < str(b.get("id", ""))
	)
	return src.slice(0, mini(limit, src.size()))


# --- Cycle 4: 15-25y Generational Prodigy & Succession Waves --------------------------------------


static func _fire_prodigy_wave(
	db: WorldDB,
	gd: GameData,
	year: int,
	season: int,
	abs_season: int,
	s_key: String,
	cycle_idx: int,
	st: Dictionary,
	cstate: Dictionary,
	builds: BuildGenerator,
	player_id: String,
	forced_opts: Dictionary = {}
) -> String:
	var pw_cfg: Dictionary = _cycles_cfg(gd).get(CYCLE_PRODIGY_WAVE, {}) as Dictionary if _cycles_cfg(gd).get(CYCLE_PRODIGY_WAVE) is Dictionary else {}
	var max_age: float = float(pw_cfg.get("max_age", PRODIGY_MAX_AGE))
	var max_count: int = maxi(1, int(pw_cfg.get("count", PRODIGY_MAX_COUNT)))
	var rep_bonus: float = float(pw_cfg.get("reputation_bonus", 25.0))
	var realm_cnt: int = maxi(1, gd.realms().size())
	var max_bt_realm: int = mini(2, realm_cnt - 1)

	var candidates: Array = []
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == player_id:
			continue
		if float(p.get("age", 99.0)) > max_age:
			continue
		if bool(p.get("evergreen_prodigy", false)):
			continue
		if WorldTicker.is_actor_claimed(db, pid, abs_season, CLAIM_OWNER):
			continue
		# Filter out candidates already at the realm/stage cap BEFORE sorting and taking top prodigies.
		var rl_c: int = clampi(int(p.get("realm_index", 0)), 0, realm_cnt - 1)
		var st_c: int = int(p.get("stage", 0))
		var max_st_c: int = maxi(0, gd.stage_count(rl_c) - 1)
		if st_c >= max_st_c and rl_c >= max_bt_realm:
			continue
		candidates.append(p)
	if candidates.is_empty():
		return ""
	var target_reg_pw: String = str(forced_opts.get("region_id", "")).strip_edges()
	if target_reg_pw != "":
		var pl_reg_pw := WorldEconomy.place_region_map(db)
		var reg_cands: Array = candidates.filter(
			func(x): return str(pl_reg_pw.get(str((x as Dictionary).get("location_id", "")), "")) == target_reg_pw
		)
		if not reg_cands.is_empty():
			candidates = reg_cands

	var scored: Array = []
	for raw_c in candidates:
		var p: Dictionary = raw_c as Dictionary
		var pid: String = str(p.get("id", ""))
		var tp: Dictionary = p.get("thien_phu", {}) if p.get("thien_phu") is Dictionary else {}
		var kv: float = float(tp.get("khi_van", 50.0))
		var cc: float = float(tp.get("can_cot", 50.0))
		var sc: float = kv + cc + float(int(p.get("realm_index", 0))) * 25.0 + float(int(p.get("stage", 0))) * 6.0
		var tie: int = int(RngUtils.stable_hash("%s:eg_prod:%d:%s" % [s_key, cycle_idx, pid]) & 0x3fffffff)
		scored.append({"p": p, "sc": sc, "tie": tie, "id": pid})
	scored.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if not is_equal_approx(float(a.sc), float(b.sc)):
				return float(a.sc) > float(b.sc)
			if int(a.tie) != int(b.tie):
				return int(a.tie) > int(b.tie)
			return str(a.id) < str(b.id)
	)

	var want: int = mini(max_count, scored.size())
	var promoted_ids: Array = []
	var promoted_names: PackedStringArray = PackedStringArray()
	var promoted_labels: PackedStringArray = PackedStringArray()
	var place_refs: Array = []
	var seed_for_build: String = s_key

	for i in want:
		var p: Dictionary = (scored[i] as Dictionary).p as Dictionary
		var pid: String = str(p.get("id", ""))
		var rl: int = clampi(int(p.get("realm_index", 0)), 0, realm_cnt - 1)
		var st_i: int = int(p.get("stage", 0))
		var max_st: int = maxi(0, gd.stage_count(rl) - 1)
		var did_bt: bool = false
		if st_i < max_st:
			st_i += 1
			p["stage"] = st_i
			p["level"] = Ladder.stage_first_level(gd, rl, st_i)
			if builds != null:
				builds.on_stage_up(pid, seed_for_build, abs_season, true, 0.0, p)
		elif rl < max_bt_realm:
			rl += 1
			st_i = 0
			p["realm_index"] = rl
			p["stage"] = 0
			p["level"] = Ladder.stage_first_level(gd, rl, 0)
			did_bt = true
			if builds != null:
				builds.on_breakthrough(pid, seed_for_build, abs_season, true, 0.0)
		else:
			continue
		db.sync_purse(pid)
		p["evergreen_prodigy"] = true
		p["prodigy_wave_year"] = year
		p["reputation"] = float(p.get("reputation", 0.0)) + rep_bonus
		db.put("people", p)
		db.mark_s2_dirty(pid)
		if did_bt:
			db.mark_hook_dirty(pid)

		var pname: String = str(p.get("name", pid))
		var rlbl: String = gd.realm_label(rl, st_i)
		var sid: String = str(p.get("sect_id", ""))
		var sname: String = str(db.peek_record("sects", sid).get("name", "")).strip_edges() if sid != "" else ""
		if sname == "":
			sname = ROGUE_CULTIVATOR_LABEL_VI
		promoted_ids.append(pid)
		promoted_names.append(pname)
		promoted_labels.append("%s (%s, %s)" % [pname, rlbl, sname])
		var loc_id: String = str(p.get("location_id", ""))
		if loc_id != "" and not place_refs.has(loc_id):
			place_refs.append(loc_id)

	if promoted_ids.is_empty():
		return ""

	var prev_prod: String = str(cstate.get("previous_winner", ""))
	var lead_label: String = str(promoted_labels[0]) if not promoted_labels.is_empty() else ""
	var text: String = (
		"Năm %d, thế hệ thiên kiêu mới quật khởi khắp Thiên Nguyên: %s đồng loạt tinh tiến tu vi, danh chấn đương thời."
		% [year, " và ".join(promoted_labels)]
	)
	var pw_suffixes: Array = []
	if prev_prod != "":
		text += " Tu sĩ thiên hạ đem lứa hậu bối này sánh cùng kỳ tài khóa trước là %s." % prev_prod
		pw_suffixes.append({"key": "history.evergreen_previous_prodigy", "params": {"previous_prodigy": prev_prod}})

	var tparams := {
		"year": year,
		"season": season,
		"cycle_index": cycle_idx,
		"prodigy_names": ", ".join(promoted_names),
		"prodigies": Array(promoted_labels),
		"prodigy_ids": promoted_ids,
		"previous_prodigy": prev_prod,
	}
	var is_forced_pw: bool = bool(forced_opts.get("forced", false))
	var pw_extra := {}
	if is_forced_pw:
		pw_extra["forced"] = true
	var pw_cref: String = str(forced_opts.get("cause_ref", "")).strip_edges()
	if pw_cref != "":
		pw_extra["cause_ref"] = pw_cref
	var eid: String = _log_evergreen_event(
		db,
		year,
		season,
		"evergreen_prodigy_wave",
		"history.evergreen_prodigy_wave",
		text,
		promoted_ids,
		place_refs,
		tparams,
		cycle_idx,
		pw_suffixes,
		pw_extra
	)
	var dur_pw: int = int(forced_opts.get("duration_seasons", 0))
	var exp_s: int = abs_season + (dur_pw if dur_pw > 0 else 8)
	_EventStore.set_flag(db, "world", "evergreen_prodigy_wave_active", exp_s, promoted_ids)
	var pw_entry_id: String = str(forced_opts.get("entry_id", ""))
	if pw_entry_id == "":
		pw_entry_id = "pw_%d" % cycle_idx
	if db.has_record("world", WorldDB.NPC_ARCS_RECORD_ID):
		var pw_claim_ref: String = "prodigy:" + pw_entry_id
		for ppid_v in promoted_ids:
			var ppid: String = str(ppid_v)
			if ppid != "":
				WorldTicker.try_claim_actors(db, [ppid], CLAIM_OWNER, pw_claim_ref, abs_season, abs_season)
	_upsert_active_cycle(
		st,
		{
			"id": pw_entry_id,
			"cycle_id": CYCLE_PRODIGY_WAVE,
			"kind": "prodigy_wave",
			"status": "active",
			"forced": is_forced_pw,
			"year": year,
			"season": season,
			"cycle_index": cycle_idx,
			"start_abs_season": abs_season,
			"expires_season": exp_s,
			"prodigy_ids": promoted_ids,
			"prodigies": Array(promoted_labels),
			"place_id": str(place_refs[0]) if not place_refs.is_empty() else "",
			"event_id": eid,
		}
	)
	cstate["previous_winner"] = lead_label
	return eid


# --- Shared Helpers -------------------------------------------------------------------------------


static func _empty_state() -> Dictionary:
	return {
		"id": WORLD_STATE_ID,
		"cycles": {},
		"active_cycles": [],
		"forced_seq": 0,
		"forced_overrides": [],
		"forced_tournaments": [],
		"forced_pending_auctions": [],
	}


static func _load_state(db: WorldDB) -> Dictionary:
	var rec: Dictionary = db.peek_record("world", WORLD_STATE_ID)
	if rec.is_empty():
		return _empty_state()
	var c_v: Variant = rec.get("cycles", null)
	var ac_v: Variant = rec.get("active_cycles", null)
	var fo_v: Variant = rec.get("forced_overrides", null)
	var ft_v: Variant = rec.get("forced_tournaments", null)
	var fpa_v: Variant = rec.get("forced_pending_auctions", null)
	return {
		"id": WORLD_STATE_ID,
		"cycles": (c_v as Dictionary).duplicate(true) if c_v is Dictionary else {},
		"active_cycles": (ac_v as Array).duplicate(true) if ac_v is Array else [],
		"forced_seq": maxi(0, int(rec.get("forced_seq", 0))),
		"forced_overrides": (fo_v as Array).duplicate(true) if fo_v is Array else [],
		"forced_tournaments": (ft_v as Array).duplicate(true) if ft_v is Array else [],
		"forced_pending_auctions": (fpa_v as Array).duplicate(true) if fpa_v is Array else [],
	}


static func _upsert_active_cycle(st: Dictionary, entry: Dictionary) -> void:
	var arr: Array = Array(st.get("active_cycles", []))
	var eid: String = str(entry.get("id", ""))
	for i in arr.size():
		if arr[i] is Dictionary and str((arr[i] as Dictionary).get("id", "")) == eid:
			arr[i] = entry.duplicate(true)
			st["active_cycles"] = arr
			return
	arr.append(entry.duplicate(true))
	st["active_cycles"] = arr


static func _prune_expired_active_cycles(st: Dictionary, current_abs_season: int, db: WorldDB = null) -> bool:
	var raw_arr: Array = Array(st.get("active_cycles", []))
	if raw_arr.is_empty():
		return false
	var kept: Array = []
	for raw_e in raw_arr:
		if not (raw_e is Dictionary):
			continue
		var e: Dictionary = raw_e as Dictionary
		var exp_s: int = int(e.get("expires_season", -1))
		if exp_s >= 0 and current_abs_season >= exp_s:
			if db != null:
				var cref: String = str(e.get("claim_ref", "")).strip_edges()
				if cref != "":
					WorldTicker.release_actor_claims(db, CLAIM_OWNER, cref)
			continue
		kept.append(e)
	var changed: bool = kept.size() != raw_arr.size()
	st["active_cycles"] = kept
	return changed


static func _ensure_cycle_state(cycles_map: Dictionary, cid: String) -> Dictionary:
	var raw: Variant = cycles_map.get(cid, null)
	var cs: Dictionary = (raw as Dictionary).duplicate(true) if raw is Dictionary else {}
	if not (cs.get("fired") is Dictionary):
		cs["fired"] = {}
	return cs


static func _ruling_sect_for_place(db: WorldDB, place: Dictionary, reg_rec: Dictionary) -> Dictionary:
	for raw_sid in [
		str(reg_rec.get("holder", "")),
		str(place.get("territory", "")),
		str(place.get("holder", "")),
		str(place.get("sect_id", "")),
	]:
		if raw_sid != "":
			var srec: Dictionary = db.peek_record("sects", raw_sid)
			if not srec.is_empty() and str(srec.get("status", "active")) == "active":
				return srec
	var greats: Array = db.find("sects", func(s): return str(s.get("status", "active")) == "active" and str(s.get("kind", "")) == "great")
	if greats.is_empty():
		greats = db.find("sects", func(s): return str(s.get("status", "active")) == "active")
	if greats.is_empty():
		return {}
	greats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("id", "")) < str(b.get("id", "")))
	return greats[0] as Dictionary


static func _pick_sect_or_world_champion(
	db: WorldDB, sect_id: String, player_id: String, abs_season: int = -1
) -> Dictionary:
	var best_sect: Dictionary = {}
	var best_world: Dictionary = {}
	for raw_p in db.living_raw():
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		if not bool(p.get("alive", false)) or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
			continue
		var pid: String = str(p.get("id", ""))
		if pid == "" or pid == player_id:
			continue
		if abs_season >= 0 and WorldTicker.is_actor_claimed(db, pid, abs_season, CLAIM_OWNER):
			continue
		if best_world.is_empty() or _is_stronger_contender(p, best_world):
			best_world = p
		if sect_id != "" and str(p.get("sect_id", "")) == sect_id:
			if best_sect.is_empty() or _is_stronger_contender(p, best_sect):
				best_sect = p
	return best_sect if not best_sect.is_empty() else best_world


static func _is_stronger_contender(a: Dictionary, b: Dictionary) -> bool:
	var ra: int = int(a.get("realm_index", 0))
	var rb: int = int(b.get("realm_index", 0))
	if ra != rb:
		return ra > rb
	var pa: float = float(a.get("power", 0.0))
	var pb: float = float(b.get("power", 0.0))
	if not is_equal_approx(pa, pb):
		return pa > pb
	return str(a.get("id", "")) < str(b.get("id", ""))


static func _log_evergreen_event(
	db: WorldDB,
	year: int,
	season: int,
	ev_type: String,
	text_key: String,
	text: String,
	people: Array,
	places: Array,
	text_params: Dictionary,
	cycle_idx: int,
	text_suffixes: Array = [],
	extra_data: Dictionary = {}
) -> String:
	var ev_data: Dictionary = {
		"news": true,
		"newsworthy": true,
		"evergreen": true,
		"cycle_index": cycle_idx,
		"text_key": text_key,
		"text_params": text_params,
	}
	if not text_suffixes.is_empty():
		ev_data["text_suffixes"] = text_suffixes.duplicate(true)
	for ek in extra_data:
		ev_data[ek] = extra_data[ek]
	return db.log_event(
		year,
		season,
		ev_type,
		text,
		people,
		places,
		[],
		ev_data
	)
