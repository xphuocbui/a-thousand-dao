class_name WorldTicker
extends RefCounted
## The seasonal living-world tick: NPCs age, cultivate, break through, die of old age
## and fight, whether or not the player is there. Abstract by design (no per-tick
## simulation of bodies, economy or pathing). Design: game-concept.md § Core Mechanics 7
## and the granular-simulation anti-pillar. Data: world_generation.json (tick, history.texts).
##
## Usage:
## [codeblock]
## var ticker := WorldTicker.new(gd, db, builds)
## var news: Array = ticker.tick(rng, year, season)   # event ids logged this season
## [/codeblock]

const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")
const _MarketAuctions = preload("res://src/gameplay/economy/market_auctions.gd")
const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
## Live player Character wired by GameSession so MoneyLedger can route player inheritance cleanly.
var player: Character = null
## Power Rankings (rule 11): when set and enabled, a duel is Formulas F's roll on the two ratings instead of chiến lực.
var ratings: RatingService
## Event Engine (#23, Rules 19-20): when set, runs the off-screen NPC seasonal event step after S8b.
var event_engine: _EventEngine:
	set(v):
		event_engine = v
		if event_engine != null and _db != null and _gd != null:
			_warm_event_engine_caches()
## The last season's money flows by kind (WorldMoney.season), for the harness and the economy probe.
var last_money: Dictionary = {}
## Optional per-step timing sink (Dictionary of step_key -> microseconds). When null (default), zero timing calls run.
var profile_us: Variant = null
## Optional Array to record the exact step execution order (populated only when non-null, for testing).
var trace_steps: Variant = null
## Number of old non-news events pruned during the most recent Spring S11 pass.
var last_pruned_events: int = 0
## Number of dead strangers compacted to minimal stubs during the most recent Spring S11 pass.
var last_compacted_people: int = 0
## Number of settled/cancelled historical auctions pruned during the most recent Spring S11 pass.
var last_pruned_auctions: int = 0
## Optional Rule 19 exemption list mirroring GameSession.past_ties (each entry: person id String or Dictionary).
var past_ties: Array = []
## Optional Rule 19 exemption set of protected person ids (e.g. Codex prior player lives / last_death).
var protected_person_ids: Dictionary = {}
## Cached player id and known-person set for the active tick (cleared after tick).
var _tick_player_id: String = ""
var _tick_met_set: Dictionary = {}
## Per-instance geography/sect SoA lookup cache keyed on (db_id, places, sects, regions) — zero WeakRef leaks.
var _geo_db_id: int = -1
var _geo_n_places: int = -1
var _geo_n_sects: int = -1
var _geo_n_regions: int = -1
var _geo_place_region: Dictionary = {}
var _geo_sect_ids := PackedStringArray()
var _geo_sid_to_idx: Dictionary = {}
var _geo_reg_ids := PackedStringArray()
var _geo_rid_to_idx: Dictionary = {}
var _geo_place_ridx: Dictionary = {}
const _EMPTY_DICT := {}
## Cached per-GameData lookup tables for S2_people (lifespans, ladder, perks, progression edges).
var _lut_gd_id: int = -1
var _realm_lifespans := PackedFloat64Array()
var _beast_lifespans := PackedFloat64Array()
var _realm_max_stages := PackedInt32Array()
var _realm_names := PackedStringArray()
var _stage_first_lv := PackedInt32Array()
var _perk_life_pct: Dictionary = {}
var _perk_valid: Dictionary = {}
var _cap_p_step_add: Dictionary = {}
var _waning_touches_slots: bool = false
var _pe_gate_lo := PackedFloat64Array()
var _pe_gate_hi := PackedFloat64Array()
var _pe_gate_pow := PackedFloat64Array()
var _pe_sr_from: float = 0.0
var _pe_sr_span: float = 0.0
var _pe_sr_w: float = 0.0
var _pe_sr_pv: float = 0.0
var _pe_sr_vm: float = 0.0
var _pe_sect_rank: Dictionary = {}
var _pe_rich_w: float = 0.0
var _pe_bless_w: float = 0.0
var _pe_med_step: float = 0.0
var _lifespan_frac: float = 0.15
var _s2_econ_by_slot := PackedFloat64Array()
var _s2_saw_econ_dirty: bool = false
var _in_tick: bool = false
var _tick_active_consignors: Variant = null
static var _settled_cache: Dictionary = {}   # db_id -> [count_places, {places, weights}]


## Evicts all cached per-WorldDB entries for [param db_id].
static func evict_db_cache(db_id: int) -> void:
	_settled_cache.erase(db_id)


func _ensure_s2_luts() -> void:
	var gid: int = _gd.get_instance_id()
	if _lut_gd_id == gid and _gd.is_frozen():
		return
	var r_cnt: int = _gd.realms().size()
	_realm_lifespans.resize(r_cnt)
	_beast_lifespans.resize(r_cnt)
	_realm_max_stages.resize(r_cnt)
	_realm_names.resize(r_cnt)
	_stage_first_lv.resize(r_cnt * 4)
	for ri in r_cnt:
		var rdef: Dictionary = _gd.realm(ri)
		_realm_lifespans[ri] = float(rdef.lifespan)
		_beast_lifespans[ri] = BeastKeeper.beast_lifespan_for(_gd, ri)
		_realm_max_stages[ri] = _gd.stage_count(ri) - 1
		_realm_names[ri] = str(rdef.name)
		for st in 4:
			_stage_first_lv[ri * 4 + st] = Ladder.stage_first_level(_gd, ri, st)
	_perk_life_pct = {}
	_perk_valid = {}
	var pe_cfg: Dictionary = ProgressionEdges.config(_gd)
	for pk in Array(pe_cfg.get("perks", [])):
		if pk is Dictionary:
			var pkd: Dictionary = pk as Dictionary
			var pkid: String = str(pkd.get("id", ""))
			if pkid != "":
				_perk_valid[pkid] = true
				var lpct: float = 0.0
				for fx in Array(pkd.get("effects", [])):
					if fx is Dictionary and str((fx as Dictionary).get("stat", "")) == "lifespan_pct":
						lpct += float((fx as Dictionary).get("value", 0.0))
				if lpct != 0.0:
					_perk_life_pct[pkid] = lpct
	var npc_cfg: Dictionary = pe_cfg.npc
	var steps: Array = npc_cfg.gate_steps
	_pe_gate_lo.resize(steps.size())
	_pe_gate_hi.resize(steps.size())
	_pe_gate_pow.resize(steps.size())
	for i in steps.size():
		var g: Dictionary = steps[i] as Dictionary
		_pe_gate_lo[i] = float(g.base)
		_pe_gate_hi[i] = float(g.max)
		_pe_gate_pow[i] = float(g.edge_power)
	var sr: Dictionary = npc_cfg.strong_root
	_pe_sr_from = float(sr.purity_from)
	_pe_sr_span = float(sr.purity_to) - _pe_sr_from
	_pe_sr_w = float(sr.weight)
	_pe_sr_pv = float(sr.per_variant)
	_pe_sr_vm = float(sr.variant_max)
	_pe_sect_rank = npc_cfg.sect_rank
	_pe_rich_w = float(npc_cfg.rich_family.weight)
	_pe_bless_w = float(npc_cfg.blessing.weight)
	_pe_med_step = float(ProvinceBuildings.kind(_gd, "meditation_chamber").get("step_per_level", 0.0))
	_cap_p_step_add = {}
	for cap_v in Array(_gd.file("dao_do_capabilities").get("capabilities", [])):
		if cap_v is Dictionary:
			var cd: Dictionary = cap_v as Dictionary
			var fx_v: Variant = cd.get("npc_effect")
			if fx_v is Dictionary and str((fx_v as Dictionary).get("type", "")) == "p_step_add":
				_cap_p_step_add[int(cd.get("id", 0))] = float((fx_v as Dictionary).value)
	_waning_touches_slots = NpcTraits.trait_touches_artifact_slots(_gd, "waning_years") if _gd.registry.has_file(NpcTraits.FILE) else false
	_lifespan_frac = float(_gd.attributes().get("bonus_curves", {}).get("lifespan_frac", 0.15))
	_lut_gd_id = gid


func _npc_step_chance_total(p: Dictionary, realm_index: int, sid_p: String, sect_med_bonus: Dictionary) -> float:
	var score_total: float = 0.0
	var lc_v: Variant = p.get("linh_can")
	if lc_v is Dictionary:
		var lc: Dictionary = lc_v as Dictionary
		var els_v: Variant = lc.get("elements")
		if els_v is Dictionary and not (els_v as Dictionary).is_empty():
			var els: Dictionary = els_v as Dictionary
			var avg: float = 0.0
			for e in els:
				avg += float(els[e])
			avg /= float(els.size())
			if _pe_sr_span > 0.0:
				var frac: float = clampf((avg - _pe_sr_from) / _pe_sr_span, 0.0, 1.0)
				if frac > 0.0:
					score_total += frac * _pe_sr_w
			var vars_v: Variant = lc.get("variants")
			if vars_v is Dictionary:
				var bd: int = (vars_v as Dictionary).size()
				if bd > 0:
					score_total += minf(float(bd) * _pe_sr_pv, _pe_sr_vm)
	var rank_v: Variant = p.get("sect_rank")
	if rank_v != null:
		var rk_s: String = rank_v if rank_v is String else str(rank_v)
		var rw: Variant = _pe_sect_rank.get(rk_s)
		if rw != null:
			score_total += float(rw)
	if p.get("background") == "rich_family":
		score_total += _pe_rich_w
	var pks_v: Variant = p.get("perks")
	if pks_v is Array and not (pks_v as Array).is_empty():
		for raw_pk in pks_v as Array:
			var pks: String = raw_pk if raw_pk is String else str(raw_pk)
			if _perk_valid.has(pks):
				score_total += _pe_bless_w
	var gi: int = clampi(realm_index, 0, _pe_gate_lo.size() - 1)
	var lo: float = _pe_gate_lo[gi]
	var hi: float = _pe_gate_hi[gi]
	var total: float = lo
	var e_clamped: float = minf(score_total, 1.0)
	if e_clamped > 0.0:
		total += pow(e_clamped, _pe_gate_pow[gi]) * (hi - lo)
	var caps_v: Variant = p.get("capabilities")
	if caps_v is Array and not (caps_v as Array).is_empty() and not _cap_p_step_add.is_empty():
		for raw_c in caps_v as Array:
			var cv: Variant = _cap_p_step_add.get(int(raw_c))
			if cv != null:
				total += float(cv)
	if sid_p != "" and _pe_med_step != 0.0:
		var mb: Variant = sect_med_bonus.get(sid_p)
		if mb == null:
			var ch: int = ProvinceBuildings.sect_hall(_db, sid_p, "meditation_chamber")
			var mb_f: float = _pe_med_step * float(ch) if ch > 0 else 0.0
			sect_med_bonus[sid_p] = mb_f
			if mb_f != 0.0:
				total += mb_f
		else:
			var mb_f2: float = float(mb)
			if mb_f2 != 0.0:
				total += mb_f2
	return clampf(total, lo, hi)


func _needs_auction_death_cleanup(pid_s: String) -> bool:
	if _db.has_claim_items(pid_s):
		return true
	if _db.count("auctions") == 0:
		return false
	if not _in_tick:
		return true
	if _tick_active_consignors == null:
		var cons := {}
		for raw_auc in _MarketAuctions._active_auctions(_db):
			if not (raw_auc is Dictionary):
				continue
			var auc: Dictionary = raw_auc as Dictionary
			var st: String = str(auc.get("status", ""))
			if st != "announced" and st != "open":
				continue
			var lots_v: Variant = auc.get("lots")
			if lots_v is Array:
				for raw_l in lots_v as Array:
					if raw_l is Dictionary:
						var lot: Dictionary = raw_l as Dictionary
						if str(lot.get("status", "pending")) == "pending":
							var cid: String = str(lot.get("consignor_id", ""))
							if cid != "":
								cons[cid] = true
		_tick_active_consignors = cons
	return (_tick_active_consignors as Dictionary).has(pid_s)


## Pre-warms pure read-only WorldDB indices, People Sim SoA, baked native geography,
## and static economy/province lookup caches for ([param gd], [param db]) so Season 0
## (and Turn 1 after loading a save) avoids cold-start spikes without mutating any
## simulation record or consuming any RNG stream. Safe and idempotent to call repeatedly.
static func warm_world_caches(gd: GameData, db: WorldDB) -> void:
	if gd == null or db == null:
		return
	var has_reg: bool = gd.registry != null
	var n_people: int = db.count("people")
	var n_places: int = db.count("places")
	var n_items: int = db.count("items")
	if n_items > 0:
		if not db._lost_on:
			db.lost_items()
		if not db._ix_on:
			db.items_of("__warm__")
	if n_people > 0:
		if not db._kids_on:
			db.children_of("__warm__")
		if not db._dead_ix_on:
			db.ensure_dead_index()
		if not db._inh_on:
			db.inheritance_index()
	if _WorldSimBackend.is_native_available() and n_people > 0 and has_reg and not gd.realms().is_empty():
		var cur_pl_id: String = db.player_id()
		if not db._s2_soa_ready or db._s2_gd_id != gd.get_instance_id() \
				or db._s2_player_id != cur_pl_id \
				or db._s2_age.size() != db._slot_recs.size() \
				or db._s2_last_counts[0] != n_places \
				or db._s2_last_counts[1] != db.count("sects") \
				or db._s2_last_counts[2] != db.count("regions"):
			db.ensure_people_soa({"gd": gd, "player_id": cur_pl_id})
		if n_places > 0 and gd.registry.has_file("world_generation") and gd.registry.has_file("character_attributes"):
			var tp_ctx: Dictionary = TalentPlace.season_ctx(gd, db, {})
			TalentPlace.place_q_packed(gd, db, tp_ctx.q_cache)
	if _WorldSimBackend.is_native_available() and db.count(Provinces.TABLE) > 0 and db.has_record("world", "w_meta") \
			and has_reg and gd.registry.has_file(MapProduction.DATA_FILE) and gd.registry.has_file(Provinces.FILE):
		var geo_bundle: Dictionary = _WorldSimBackend.pack_world_geo_cached(gd, db)
		if not geo_bundle.is_empty():
			MapProduction._prepare_native_geo_meta(gd, geo_bundle)
	if db.count(Provinces.TABLE) > 0 and has_reg \
			and gd.registry.has_file(ProvinceBuildings.FILE) and gd.registry.has_file(MapProduction.DATA_FILE):
		ProvinceBuildings.cached_bldg_stats(gd, db)
		ProvinceBuildings.cached_world_totals(gd, db)
	if has_reg and gd.registry.has_file(GreatProjects.DATA_FILE) and gd.registry.has_file(ContinentData.DATA_FILE):
		GreatProjects._geo_index(gd)
	if n_places > 0:
		_MarketAuctions._ensure_place_cache(db)
		if db.count("regions") > 0 and has_reg and gd.registry.has_file(MapProduction.DATA_FILE):
			WorldMoney._mine_places(db)
			WorldMoney._site_places_soa(gd, db)
	if has_reg and gd.registry.has_file("items_recipes") and gd.registry.has_file("crafting_refining") \
			and gd.registry.has_file(Talismans.CONFIG_FILE):
		CraftEconomy._recipe_meta(gd)


func _ensure_geo_cache() -> void:
	var cur_db_id: int = _db.get_instance_id()
	var cur_n_places: int = _db.count("places")
	var cur_n_sects: int = _db.count("sects")
	var cur_n_regions: int = _db.count("regions")
	if _geo_db_id == cur_db_id and _geo_n_places == cur_n_places \
			and _geo_n_sects == cur_n_sects and _geo_n_regions == cur_n_regions:
		return
	_geo_place_region = WorldEconomy.place_region_map(_db)
	_geo_sect_ids = PackedStringArray()
	_geo_sid_to_idx = {}
	for s_rec in _db.all("sects"):
		var sid_k: String = str(s_rec.id)
		_geo_sid_to_idx[sid_k] = _geo_sect_ids.size()
		_geo_sect_ids.append(sid_k)
	_geo_reg_ids = PackedStringArray()
	_geo_rid_to_idx = {}
	for r_rec in _db.all("regions"):
		var rid_k: String = str(r_rec.id)
		_geo_rid_to_idx[rid_k] = _geo_reg_ids.size()
		_geo_reg_ids.append(rid_k)
	_geo_place_ridx = {}
	for pl_k in _geo_place_region:
		_geo_place_ridx[pl_k] = int(_geo_rid_to_idx.get(_geo_place_region[pl_k], -1))
	_geo_db_id = cur_db_id
	_geo_n_places = cur_n_places
	_geo_n_sects = cur_n_sects
	_geo_n_regions = cur_n_regions


func _warm_event_engine_caches() -> void:
	if event_engine == null or _db == null or _gd == null or _db.count("people") <= 256:
		return
	event_engine._sync_npc_people_index()
	if event_engine._templates != null and _gd.registry != null \
			and _gd.registry.has_file("events_templates") and _gd.registry.has_file("events_hooks"):
		event_engine._templates.npc_capable_templates()
	if _gd.registry != null and _gd.registry.has_file(NpcTraits.FILE) and _gd.registry.has_file("character_edges"):
		_EventEngine._ensure_co_duyen_cache(_gd)


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator) -> void:
	_gd = gd
	_db = db
	_builds = builds
	if _gd != null and _db != null and _db.count("people") > 256:
		warm_world_caches(_gd, _db)
		var has_reg: bool = _gd.registry != null
		if has_reg and _gd.registry.has_file("world_generation") and _gd.registry.has_file("character_edges") \
				and _gd.registry.has_file("dao_do_capabilities") and _gd.registry.has_file(ProvinceBuildings.FILE):
			_ensure_s2_luts()
		if _db.count("places") > 0:
			_ensure_geo_cache()
			if has_reg and _gd.registry.has_file("world_generation"):
				_settled_places()


## Advances the world by one season in canonical ADR-0014 S1-S11 order on the single caller thread.
## Returns the ids of events logged.
func tick(rng: RandomNumberGenerator, year: int, season: int) -> Array:
	var do_prof: bool = profile_us is Dictionary
	var prof: Dictionary = profile_us if do_prof else {}
	var do_trace: bool = trace_steps is Array
	var trace: Array = trace_steps if do_trace else []
	var t_total0: int = Time.get_ticks_usec() if do_prof else 0
	var t0: int = t_total0

	# --- S1: Clock & MoneyLedger open ---------------------------------------------------------------
	var cfg: Dictionary = _gd.world_gen().tick
	var texts: Dictionary = _gd.world_gen().history.texts
	var season_years: float = 1.0 / float(_gd.cultivation_rules().seasons_per_year)
	var news: Array = []
	var abs_season: int = MapChange.abs_season(year, season)
	Ties.set_now(_db, abs_season)   # NPC Relationships: the clock tie fades read
	var money: MoneyLedger = null
	if _db.count(WorldEconomy.TABLE) > 0:   # the season's money books (Regional Economy & Trade Formula H, AC-RE-07)
		money = MoneyLedger.new(_db, player)
		money.open_season()
	var has_meta: bool = _db.has_record("world", "w_meta")
	var seed_str: String = str(_db.get_record("world", "w_meta").get("seed", "")) if has_meta else ""
	# Hoist player_id in O(1) via WorldDB.player_id() (ADR-0014 / living-world-tick.md Rule 2).
	var player_id: String = _db.player_id()
	var met_set: Dictionary = {}
	if player_id != "":
		var lp: Dictionary = _db.get_record("people", player_id)
		if not lp.is_empty():
			var ml_v: Variant = lp.get("met_list", null)
			if ml_v is Array:
				for mid in ml_v as Array:
					met_set[str(mid)] = true
	_tick_player_id = player_id
	_tick_met_set = met_set
	_in_tick = true
	_tick_active_consignors = null
	if do_trace: trace.append("S1")
	if do_prof:
		prof["S1"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S2: Spring lost-item decay & TalentPlace recompute, then People pass -----------------------
	var use_native_s2: bool = _WorldSimBackend.is_native_available()
	var living_list: Array = [] if use_native_s2 else _db.living_raw()
	if season == 0:   # Lost items left untouched long enough decay (item-database.md rule 14)
		for item in ItemRarity.decay_lost(_gd, _db, year):
			news.append(_log(year, season, "tick_item_decay", texts, {"item": str(item.get("name", item.id)), "place": str(item.owner_id)}))
	var q_cache: Dictionary = {}   # Living World Tick Formulas H: each place's stacked density, once this season
	var tp_ctx: Dictionary = {}
	if season == 0:   # Formulas H: the talent means are recomputed in Spring, before the people step
		tp_ctx = TalentPlace.season_ctx(_gd, _db, q_cache)
		if use_native_s2:
			tp_ctx["use_soa_living"] = true
			TalentPlace.recompute(_gd, _db, q_cache, null, tp_ctx)
		else:
			TalentPlace.recompute(_gd, _db, q_cache, living_list, tp_ctx)
	if do_trace: trace.append("S2_spring")
	if do_prof:
		prof["S2_spring"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	_ensure_s2_luts()
	var cultivators: int = 0
	var has_traits_file: bool = _gd.registry.has_file(NpcTraits.FILE)
	var waning_share: float = float(NpcTraits.catalogue(_gd).file.get("roll_v2", {}).get("waning_share", 0.10)) if has_traits_file else 0.10
	var realm_count: int = _realm_lifespans.size()
	var r_count: int = maxi(1, realm_count)
	var stage_chance_by_realm := PackedFloat64Array()
	stage_chance_by_realm.resize(r_count)
	var raw_ns: Variant = cfg.get("npc_cultivation_seasons_per_stage", 14)
	if raw_ns == null:
		raw_ns = 14
	if raw_ns is Array:
		var ns_arr: Array = raw_ns as Array
		if ns_arr.is_empty():
			stage_chance_by_realm.fill(1.0 / 14.0)
		else:
			var last_ns_i: int = ns_arr.size() - 1
			for rl in r_count:
				stage_chance_by_realm[rl] = 1.0 / maxf(1.0, float(ns_arr[mini(rl, last_ns_i)]))
	else:
		stage_chance_by_realm.fill(1.0 / maxf(1.0, float(raw_ns)))
	var stage_chance: float = stage_chance_by_realm[0]
	var realm_lifespans: PackedFloat64Array = _realm_lifespans
	var beast_lifespans: PackedFloat64Array = _beast_lifespans
	var realm_max_stages: PackedInt32Array = _realm_max_stages
	var realm_names: PackedStringArray = _realm_names
	var stage_first_lv: PackedInt32Array = _stage_first_lv
	var perk_life_pct: Dictionary = _perk_life_pct
	var has_perk_life: bool = not perk_life_pct.is_empty()
	var waning_touches_slots: bool = _waning_touches_slots
	var fated_bt_p: float = float(ProgressionEdges.config(_gd).npc.fated_breakthrough_per_season)
	var update_power: bool = ratings == null or not ratings.enabled()
	if tp_ctx.is_empty():
		tp_ctx = TalentPlace.season_ctx(_gd, _db, q_cache)
	if not bool(tp_ctx.has_means):
		if use_native_s2:
			tp_ctx["use_soa_living"] = true
			TalentPlace.recompute(_gd, _db, tp_ctx.q_cache, null, tp_ctx)
		else:
			TalentPlace.recompute(_gd, _db, tp_ctx.q_cache, living_list, tp_ctx)
	var tp_gamma: float = float(tp_ctx.gamma)
	var tp_mean_raw: float = float(tp_ctx.mean_raw)
	var tp_inv_mean_raw: float = float(tp_ctx.inv_mean_raw)
	var tp_inv_mean_s: float = float(tp_ctx.inv_mean_s)
	var tp_is_sqrt: bool = bool(tp_ctx.is_sqrt)
	var tp_m_lo: float = float(tp_ctx.m_lo)
	var tp_m_hi: float = float(tp_ctx.m_hi)
	var tp_curve_lut: PackedFloat64Array = tp_ctx.curve_lut
	var tp_r_count: int = int(tp_ctx.r_count)
	var tp_n_cap: int = int(tp_ctx.n_cap)
	var tp_innate_vars: Dictionary = tp_ctx.innate_vars
	var tp_n_eff_slots: PackedInt32Array = tp_ctx.n_eff_slots
	var tp_n_eff_sz: int = tp_n_eff_slots.size()
	var tp_ne_dirty: bool = false
	var tp_q_cache: Dictionary = tp_ctx.q_cache
	var tp_use_formula: bool = tp_gamma > 0.0 and tp_mean_raw > 0.0

	_ensure_geo_cache()
	var cur_n_places: int = _geo_n_places
	var cur_n_sects: int = _geo_n_sects
	var cur_n_regions: int = _geo_n_regions
	var place_region: Dictionary = _geo_place_region
	var soa_sect_ids: PackedStringArray = _geo_sect_ids
	var soa_sid_to_idx: Dictionary = _geo_sid_to_idx
	var soa_reg_ids: PackedStringArray = _geo_reg_ids
	var soa_rid_to_idx: Dictionary = _geo_rid_to_idx
	var place_ridx: Dictionary = _geo_place_ridx
	var heads_by_region: Dictionary = {}
	var nonplayer_heads_by_region: Dictionary = {}
	var region_pop_count: Dictionary = {}
	var sect_realm_counts: Dictionary = {}
	var n_regs: int = soa_reg_ids.size()
	var n_sects: int = soa_sect_ids.size()
	var reg_heads_flat := PackedInt32Array()
	var reg_np_heads_flat := PackedInt32Array()
	var reg_pop_flat := PackedInt32Array()
	var sect_heads_flat := PackedInt32Array()

	_db.ensure_person_slots()
	var pslot_map: Dictionary = _db._person_slot
	var soa_recs: Array = []
	var soa_rl := PackedInt32Array()
	var soa_sect := PackedInt32Array()
	var soa_reg := PackedInt32Array()
	var soa_s5 := PackedInt32Array()
	var soa_r5 := PackedInt32Array()
	var soa_slot := PackedInt32Array()
	var soa_loose_recs: Array = []
	var s6_npc_beasts: Array = []
	var fam_cfg_s2: Dictionary = Families.cfg(_gd)
	var fam_share_s2: float = float(fam_cfg_s2.get("birth_share", 0.0))
	var fam_min_age_s2: float = 16.0 + float(fam_cfg_s2.get("parent_age_gap", 18))
	var fam_cap_s2: int = int(fam_cfg_s2.get("children_max", 3))
	var s4_fam_kids: Dictionary = {}
	var s4_fam_eligible: Array = []
	var inh_idx: Variant = null
	var econ_recs: Array = _db._econ_recs if _db._econ_dirty else []
	var econ_mults: PackedFloat64Array = _db._econ_mult if _db._econ_dirty else PackedFloat64Array()
	var econ_n: int = mini(econ_recs.size(), econ_mults.size())
	var has_econ_soa: bool = _db._econ_dirty and econ_n > 0 and econ_recs.size() == econ_mults.size()
	var tree_ref_s2: DaoDoTree = _builds._tree if _builds != null else null

	var ran_native_s2: bool = false
	if use_native_s2:
		var nat_s2: Dictionary = _run_s2_people_native(
			rng, year, season, abs_season, season_years, stage_chance, stage_chance_by_realm, waning_share, fated_bt_p,
			tp_ctx, tp_use_formula, tp_gamma, tp_inv_mean_raw, tp_inv_mean_s, tp_m_lo, tp_m_hi,
			tp_curve_lut, tp_q_cache, has_traits_file, waning_touches_slots, update_power,
			seed_str, player_id, texts, news, money,
			cur_n_places, cur_n_sects, cur_n_regions, n_sects, n_regs, soa_sect_ids,
			has_econ_soa, econ_recs, econ_mults, econ_n, pslot_map,
			fam_share_s2, fam_min_age_s2, tree_ref_s2
		)
		if bool(nat_s2.get("ok", false)):
			ran_native_s2 = true
			cultivators = int(nat_s2.cultivators)
			soa_recs = nat_s2.soa_recs as Array
			soa_rl = nat_s2.soa_rl as PackedInt32Array
			soa_sect = nat_s2.soa_sect as PackedInt32Array
			soa_reg = nat_s2.soa_reg as PackedInt32Array
			soa_s5 = nat_s2.soa_s5 as PackedInt32Array
			soa_r5 = nat_s2.soa_r5 as PackedInt32Array
			soa_slot = nat_s2.soa_slot as PackedInt32Array
			soa_loose_recs = nat_s2.soa_loose_recs as Array
			s6_npc_beasts = nat_s2.s6_npc_beasts as Array
			s4_fam_kids = nat_s2.s4_fam_kids as Dictionary
			s4_fam_eligible = nat_s2.s4_fam_eligible as Array
			reg_heads_flat = nat_s2.reg_heads_flat as PackedInt32Array
			reg_np_heads_flat = nat_s2.reg_np_heads_flat as PackedInt32Array
			reg_pop_flat = nat_s2.reg_pop_flat as PackedInt32Array
			sect_heads_flat = nat_s2.sect_heads_flat as PackedInt32Array
			inh_idx = nat_s2.inh_idx

	if not ran_native_s2:
		if use_native_s2:
			living_list = _db.living_raw()
		var sect_seat_q: Dictionary
		if tp_ctx.has("sect_seat_q"):
			sect_seat_q = tp_ctx.sect_seat_q as Dictionary
		else:
			sect_seat_q = {}
			var tp_sect_seat: Dictionary = tp_ctx.sect_seat
			for sid_ss in tp_sect_seat:
				var seat_pid: String = str(tp_sect_seat[sid_ss])
				var qv: Variant = tp_q_cache.get(seat_pid)
				var qf: float
				if qv != null:
					qf = float(qv)
				else:
					qf = 1.0
					if seat_pid != "" and _db.has_record("places", seat_pid):
						var spl: Dictionary = _db.get_record("places", seat_pid)
						var d4: float = float(spl.get("density", 1.0))
						var qi_v: Variant = spl.get("qi", null)
						qf = float(LandQi.stacked_density(_gd, null, qi_v as Dictionary, d4, 0.0).total) if (qi_v is Dictionary and not (qi_v as Dictionary).is_empty()) else d4
					tp_q_cache[seat_pid] = qf
				sect_seat_q[sid_ss] = qf if qf > 0.1 else 0.1
		reg_heads_flat.resize(n_regs * 5)
		reg_np_heads_flat.resize(n_regs * 5)
		reg_pop_flat.resize(n_regs)
		sect_heads_flat.resize(n_sects * 5)
		var max_liv: int = living_list.size()
		soa_recs.resize(max_liv)
		soa_rl.resize(max_liv)
		soa_sect.resize(max_liv)
		soa_reg.resize(max_liv)
		soa_s5.resize(max_liv)
		soa_r5.resize(max_liv)
		soa_slot.resize(max_liv)
		var soa_n: int = 0
		var econ_i: int = 0
		var sect_seat_q_arr := PackedFloat64Array()
		sect_seat_q_arr.resize(n_sects)
		sect_seat_q_arr.fill(-1.0)
		for si_q in n_sects:
			var qv_s: Variant = sect_seat_q.get(soa_sect_ids[si_q])
			if qv_s != null:
				sect_seat_q_arr[si_q] = float(qv_s)
		var sect_med_bonus := {}
		for raw_p in living_list:
			var p: Dictionary = raw_p as Dictionary
			if not p.get("alive", false):
				continue
			var is_beast: bool = p.get("is_beast", false)
			if p.get("is_player", false):
				if not is_beast:
					var p_ridx: int = int(place_ridx.get(str(p.get("location_id", "")), -1))
					if p_ridx >= 0:
						var p_rl: int = clampi(int(p.get("realm_index", 0)), 0, 4)
						reg_heads_flat[p_ridx * 5 + p_rl] += 1
						reg_pop_flat[p_ridx] += 1
				continue
			# ADR-0014 / Spirit Beasts #19 (AC-SB-03, AC-SB-23): skip player-owned beasts strictly
			# BEFORE aging/growth so GameSession._pass_season Step 13b is the sole owner of player beasts.
			if is_beast and player_id != "" and str(p.get("owner_id", "")) == player_id:
				continue
			var econ_mult: float = 1.0
			if has_econ_soa and not is_beast:
				while econ_i < econ_n and not (econ_recs[econ_i] as Dictionary)["alive"]:
					econ_i += 1
				if econ_i < econ_n and is_same(econ_recs[econ_i], p):
					var em_v: float = econ_mults[econ_i]
					econ_mult = em_v if em_v >= 0.0 else (1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0)))
					econ_i += 1
				else:
					econ_mult = (1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0)))
			var new_age: float = float(p["age"]) + season_years
			p["age"] = new_age
			var nt_v: Variant = p.get("npc_traits")
			var has_nt: bool = nt_v is Dictionary and not (nt_v as Dictionary).is_empty()
			var nt: Dictionary = nt_v as Dictionary if has_nt else _EMPTY_DICT
			if has_nt:
				var need_fade: bool = false
				var gained_v: Variant = nt.get("gained")
				if gained_v is Array and not (gained_v as Array).is_empty():
					for ge in gained_v as Array:
						if int((ge as Dictionary).get("expires", 0)) <= abs_season:
							need_fade = true
							break
				if not need_fade:
					var cop: Variant = nt.get("coping")
					if cop is Dictionary and not (cop as Dictionary).is_empty():
						var cd: Dictionary = cop as Dictionary
						if not cd.get("hardened", false) and cd.has("expires") and int(cd["expires"]) <= abs_season:
							need_fade = true
				if need_fade:   # NPC Traits rules 12 & F6b: gained and coping traits fade
					NpcTraits.fade(p, abs_season, _gd, _db)
			var pid_v: Variant = p["id"]
			var pid_s: String = pid_v if pid_v is String else str(pid_v)
			var realm_index: int = int(p["realm_index"])
			var stage: int = int(p.get("stage", 0))
			var base_life: float = beast_lifespans[realm_index] if is_beast else realm_lifespans[realm_index]
			var lb_v: Variant = p.get("lifespan_bonus")
			var lifespan: float = base_life if (lb_v == null or float(lb_v) == 0.0) else (base_life + CultivationRules.lifespan_bonus_curved(_gd, realm_index, float(lb_v)))
			if has_perk_life and not is_beast:
				var pk_v: Variant = p.get("perks")
				if pk_v is Array and not (pk_v as Array).is_empty():
					var life_pct: float = 0.0
					for raw_pk in pk_v as Array:
						var lpv: Variant = perk_life_pct.get(raw_pk)
						if lpv != null:
							life_pct += float(lpv)
					if life_pct != 0.0:
						lifespan *= maxf(0.0, 1.0 + life_pct / 100.0)
			if new_age >= lifespan:
				if inh_idx == null:
					inh_idx = _db.inheritance_index(living_list)
				news.append_array(old_age_death(p, year, season, living_list, inh_idx, money))
				continue
			if not is_beast and has_traits_file:
				var should_wane: bool = (lifespan - new_age) <= waning_share * lifespan + 1e-6
				var raw_h: Variant = nt.get("health")
				var has_waning: bool = false
				if raw_h is Array:
					if not (raw_h as Array).is_empty():
						has_waning = (raw_h as Array).has("waning_years")
				elif raw_h is String:
					has_waning = (raw_h as String) == "waning_years"
				if should_wane != has_waning:
					if NpcTraits.update_waning(_gd, p, new_age, lifespan) and waning_touches_slots and realm_index >= 2 and str(p.get("natal_item_id", "")) != "":
						BuildGenerator.sync_natal_pause(_db, _gd, tree_ref_s2, pid_s, abs_season)
			var beast_owner_rec: Dictionary = _EMPTY_DICT
			if not is_beast:
				cultivators += 1
			else:
				var b_oid: String = str(p.get("owner_id", ""))
				if b_oid == "":
					continue
				beast_owner_rec = _db.get_record("people", b_oid)
				if beast_owner_rec.is_empty() or not bool(beast_owner_rec.get("alive", false)):
					p["owner_id"] = ""
					p["is_natal"] = false
					p["bond_years"] = 0.0
					_db.put("people", p)
					continue
			var sid_v: Variant = p.get("sect_id")
			var sid_p: String = sid_v if sid_v is String else ("" if sid_v == null else str(sid_v))
			var loc_v: Variant = p.get("location_id")
			var loc_id: String = loc_v if loc_v is String else ("" if loc_v == null else str(loc_v))
			var s_idx: int = int(soa_sid_to_idx.get(sid_p, -1)) if sid_p != "" else -1
			var p_slot: int = int(pslot_map.get(pid_s, -1))
			if stage < realm_max_stages[realm_index]:
				var tie_pct: float = 0.0
				var tr_v: Variant = p.get("tie_rows")
				if tr_v is Array and not (tr_v as Array).is_empty():
					for r in tr_v as Array:
						if (r as Dictionary).get("stat") == "cultivation_speed_pct":
							tie_pct += float((r as Dictionary).get("value", 0.0))
				var tp_mult: float = 1.0
				if not is_beast:
					if not tp_use_formula:
						tp_mult = tp_inv_mean_s
					else:
						var n_eff: int = tp_n_eff_slots[p_slot] if (p_slot >= 0 and p_slot < tp_n_eff_sz) else -1
						if n_eff < 0:
							n_eff = 0
							var lc_v: Variant = p.get("linh_can")
							if lc_v is Dictionary:
								var els_v: Variant = (lc_v as Dictionary).get("elements")
								if els_v is Dictionary:
									n_eff = (els_v as Dictionary).size()
								var vars_v: Variant = (lc_v as Dictionary).get("variants")
								if vars_v is Dictionary and not (vars_v as Dictionary).is_empty():
									for vv in (vars_v as Dictionary):
										if tp_innate_vars.has(str(vv)):
											n_eff += 1
							if n_eff > tp_n_cap:
								n_eff = tp_n_cap
							if p_slot >= 0 and p_slot < tp_n_eff_sz:
								tp_n_eff_slots[p_slot] = n_eff
								tp_ne_dirty = true
						var root_f: float = tp_curve_lut[(n_eff * tp_r_count + realm_index) * 4 + clampi(stage, 0, 3)]
						var q_clamped: float
						var ssq_f: float = sect_seat_q_arr[s_idx] if s_idx >= 0 else -1.0
						if ssq_f >= 0.0:
							q_clamped = ssq_f
						else:
							var q_hit: Variant = tp_q_cache.get(loc_id)
							var qf: float
							if q_hit != null:
								qf = float(q_hit)
							else:
								qf = 1.0
								if loc_id != "" and _db.has_record("places", loc_id):
									var pl_r: Dictionary = _db.get_record("places", loc_id)
									var d4_r: float = float(pl_r.get("density", 1.0))
									var qi_r: Variant = pl_r.get("qi")
									qf = float(LandQi.stacked_density(_gd, null, qi_r as Dictionary, d4_r, 0.0).total) if (qi_r is Dictionary and not (qi_r as Dictionary).is_empty()) else d4_r
								tp_q_cache[loc_id] = qf
							q_clamped = qf if qf > 0.1 else 0.1
						var ratio_tp: float = maxf(root_f * q_clamped, 1e-9) * tp_inv_mean_raw
						tp_mult = clampf(sqrt(ratio_tp) if tp_is_sqrt else pow(ratio_tp, tp_gamma), tp_m_lo, tp_m_hi) * tp_inv_mean_s
				var sc_base: float = stage_chance_by_realm[clampi(realm_index, 0, r_count - 1)]
				var p_stage: float = minf(sc_base * tp_mult, 1.0)
				var em_v: float = econ_mult if (has_econ_soa and not is_beast) else ((1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0))))
				if rng.randf() < p_stage * em_v * (1.0 + tie_pct * 0.01):
					if not p.has("level_peak"):
						p["level_peak"] = int(p.get("level", stage_first_lv[realm_index * 4 + clampi(stage, 0, 3)]))
					var next_st: int = stage + 1
					p["stage"] = next_st
					p["level"] = stage_first_lv[realm_index * 4 + clampi(next_st, 0, 3)]
					if is_beast:
						_builds.refresh_power(pid_s)
					else:
						_builds.on_stage_up(pid_s, seed_str, abs_season, update_power, NAN, p)
			elif realm_index < realm_count - 1:
				var max_r_allowed: int = mini(realm_count - 1, int(beast_owner_rec.get("realm_index", 0)) + 1) if is_beast else (realm_count - 1)
				if realm_index < max_r_allowed:
					var fate_v: Variant = p.get("bt_fate")
					var fate: Dictionary
					if fate_v is Dictionary and int((fate_v as Dictionary).get("realm", -1)) == realm_index:
						fate = fate_v as Dictionary
					else:
						var authored: Variant = null if is_beast else ProgressionEdges.authored_fate(p, realm_index)
						if authored != null:
							fate = {"realm": realm_index, "ok": bool(authored), "authored": true}
						else:
							fate = {"realm": realm_index, "ok": rng.randf() < _npc_step_chance_total(p, realm_index, sid_p, sect_med_bonus)}
						p["bt_fate"] = fate
					if bool(fate.ok) and rng.randf() < fated_bt_p:
						if not p.has("level_peak"):
							p["level_peak"] = int(p.get("level", stage_first_lv[realm_index * 4 + clampi(stage, 0, 3)]))
						realm_index += 1
						p["realm_index"] = realm_index
						_db.mark_hook_dirty(pid_s)
						p["stage"] = 0
						p["level"] = stage_first_lv[realm_index * 4]
						if is_beast:
							_builds.refresh_power(pid_s)
						else:
							_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power)
						news.append(_log(year, season, "tick_breakthrough", texts, {"a": pid_s, "realm": realm_names[realm_index], "realm_index": realm_index}))
			if is_beast:
				s6_npc_beasts.append(p)
			else:
				var final_rl: int = clampi(realm_index, 0, 4)
				var r_idx: int = int(place_ridx.get(loc_id, -1))
				var r5_v: int = -1
				if r_idx >= 0:
					r5_v = r_idx * 5 + final_rl
					reg_heads_flat[r5_v] += 1
					reg_np_heads_flat[r5_v] += 1
					reg_pop_flat[r_idx] += 1
				var s5_v: int = 0
				if s_idx >= 0:
					var sb_i: int = s_idx * 5 + final_rl
					sect_heads_flat[sb_i] += 1
					s5_v = sb_i + 1
				else:
					soa_loose_recs.append(p)
				soa_recs[soa_n] = p
				soa_rl[soa_n] = final_rl
				soa_sect[soa_n] = s_idx
				soa_reg[soa_n] = r_idx
				soa_s5[soa_n] = s5_v
				soa_r5[soa_n] = r5_v
				soa_slot[soa_n] = p_slot
				soa_n += 1
				if fam_share_s2 > 0.0:
					var par_v_s2: Variant = p.get("parent_id")
					if par_v_s2 is String and not (par_v_s2 as String).is_empty():
						var par_s2: String = par_v_s2 as String
						var klist_s2: Variant = s4_fam_kids.get(par_s2)
						if klist_s2 == null:
							s4_fam_kids[par_s2] = [pid_s]
						else:
							(klist_s2 as Array).append(pid_s)
					if new_age >= fam_min_age_s2 and not p.has("cast_key"):
						s4_fam_eligible.append(p)
		if tp_ne_dirty:
			TalentPlace.commit_n_eff_slots(_db, tp_n_eff_slots)
		soa_recs.resize(soa_n)
		soa_rl.resize(soa_n)
		soa_sect.resize(soa_n)
		soa_reg.resize(soa_n)
		soa_s5.resize(soa_n)
		soa_r5.resize(soa_n)
		soa_slot.resize(soa_n)
	for ri in n_regs:
		var rp_cnt: int = reg_pop_flat[ri]
		if rp_cnt > 0:
			var rid_s: String = soa_reg_ids[ri]
			var b5: int = ri * 5
			region_pop_count[rid_s] = rp_cnt
			heads_by_region[rid_s] = [reg_heads_flat[b5], reg_heads_flat[b5 + 1], reg_heads_flat[b5 + 2], reg_heads_flat[b5 + 3], reg_heads_flat[b5 + 4]]
			var np0: int = reg_np_heads_flat[b5]
			var np1: int = reg_np_heads_flat[b5 + 1]
			var np2: int = reg_np_heads_flat[b5 + 2]
			var np3: int = reg_np_heads_flat[b5 + 3]
			var np4: int = reg_np_heads_flat[b5 + 4]
			if (np0 + np1 + np2 + np3 + np4) > 0:
				nonplayer_heads_by_region[rid_s] = [np0, np1, np2, np3, np4]
	for si in n_sects:
		var b5: int = si * 5
		var c0: int = sect_heads_flat[b5]
		var c1: int = sect_heads_flat[b5 + 1]
		var c2: int = sect_heads_flat[b5 + 2]
		var c3: int = sect_heads_flat[b5 + 3]
		var c4: int = sect_heads_flat[b5 + 4]
		if (c0 + c1 + c2 + c3 + c4) > 0:
			sect_realm_counts[soa_sect_ids[si]] = [c0, c1, c2, c3, c4]
	if do_trace: trace.append("S2_people")
	if do_prof:
		prof["S2_people"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S3: Sects season tick (politics, wars, states, dials — before S4 admission) ----------------
	var soa_has_deaths: bool = false
	if has_meta and money != null:
		news.append_array(SectPolitics.season(_gd, _db, money, year, season, seed_str, sect_realm_counts))
		cultivators = maxi(0, cultivators - SectPolitics.last_war_deaths)
		if SectPolitics.last_war_deaths > 0:
			soa_has_deaths = true
		for dp in SectPolitics.last_war_dead_recs:
			_release_npc_beasts(dp)
			var drl: int = clampi(int(dp.get("realm_index", 0)), 0, 4)
			var drid: String = str(place_region.get(str(dp.get("location_id", "")), ""))
			if drid != "":
				var dhr: Variant = heads_by_region.get(drid)
				if dhr is Array:
					(dhr as Array)[drl] = maxi(0, int((dhr as Array)[drl]) - 1)
				var dnhr: Variant = nonplayer_heads_by_region.get(drid)
				if dnhr is Array:
					(dnhr as Array)[drl] = maxi(0, int((dnhr as Array)[drl]) - 1)
				region_pop_count[drid] = maxi(0, int(region_pop_count.get(drid, 0)) - 1)
			var dsid: String = str(dp.get("sect_id", ""))
			if dsid != "":
				var dsc: Variant = sect_realm_counts.get(dsid)
				if dsc is Array:
					(dsc as Array)[drl] = maxi(0, int((dsc as Array)[drl]) - 1)
		if not SectPolitics.last_founded_founders.is_empty():
			# New sects founded during S3 mutate sect maps; clone for this tick and invalidate cached geo counts.
			soa_sect_ids = soa_sect_ids.duplicate()
			soa_sid_to_idx = soa_sid_to_idx.duplicate()
			_geo_n_sects = -1
		for fp in SectPolitics.last_founded_founders:
			_db.note_inh_sect(fp)
			var fsid: String = str(fp.get("sect_id", ""))
			if fsid != "":
				var fsi: int = int(soa_sid_to_idx.get(fsid, -1))
				if fsi < 0:
					fsi = soa_sect_ids.size()
					soa_sid_to_idx[fsid] = fsi
					soa_sect_ids.append(fsid)
				for idx_i in soa_recs.size():
					if is_same(soa_recs[idx_i], fp):
						soa_sect[idx_i] = fsi
						soa_s5[idx_i] = fsi * 5 + soa_rl[idx_i] + 1
						break
				var frl: int = clampi(int(fp.get("realm_index", 0)), 0, 4)
				var fsc: Variant = sect_realm_counts.get(fsid)
				if fsc == null:
					fsc = [0, 0, 0, 0, 0]
					sect_realm_counts[fsid] = fsc
				(fsc as Array)[frl] = int((fsc as Array)[frl]) + 1
	if do_trace: trace.append("S3_sects")
	if do_prof:
		prof["S3_sects"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S4: Intake & Sect Admission ----------------------------------------------------------------
	var prebuilt_fam: Dictionary = {}
	if fam_share_s2 > 0.0 and not soa_has_deaths:
		var player_has_par: bool = player_id != "" and str(_db.get_record("people", player_id).get("parent_id", "")) != ""
		if not player_has_par:
			prebuilt_fam = {"kids": s4_fam_kids, "eligible": s4_fam_eligible, "min_age": fam_min_age_s2, "cap": fam_cap_s2}
	if fam_share_s2 > 0.0 and prebuilt_fam.is_empty() and _db._any_age_dirty:
		_db.flush_all_ages()
	var s4_born: Array = _intake(rng, cultivators, place_region, heads_by_region, nonplayer_heads_by_region, region_pop_count, sect_realm_counts, soa_recs, prebuilt_fam)
	for rec_b in s4_born:
		var brl: int = clampi(int(rec_b.get("realm_index", 0)), 0, 4)
		var brid: String = str(place_region.get(str(rec_b.get("location_id", "")), ""))
		var bsid: String = str(rec_b.get("sect_id", ""))
		var bsi: int = int(soa_sid_to_idx.get(bsid, -1)) if bsid != "" else -1
		var bri: int = int(soa_rid_to_idx.get(brid, -1)) if brid != "" else -1
		soa_recs.append(rec_b)
		soa_rl.append(brl)
		soa_sect.append(bsi)
		soa_reg.append(bri)
		soa_s5.append((bsi * 5 + brl + 1) if bsi >= 0 else 0)
		soa_r5.append((bri * 5 + brl) if bri >= 0 else -1)
		soa_slot.append(int(pslot_map.get(rec_b.id, -1)))
		if bsi < 0:
			soa_loose_recs.append(rec_b)
	if do_trace: trace.append("S4_admission")
	if do_prof:
		prof["S4_admission"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S4b: Wild beast refill (reserved per ADR-0014 / Spirit Beasts #19) -------------------------
	if do_trace: trace.append("S4b_beasts")
	if do_prof:
		prof["S4b_beasts"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S5: Rare world duel (O(1) RatingService.world_fight when ratings enabled; 1 session draw) --
	if rng.randf() < float(cfg.event_chance_per_season):
		var fighters: Array
		if not soa_has_deaths:
			fighters = soa_recs
		else:
			fighters = []
			for x in _db.living_raw():
				if bool(x.get("alive", false)) and not bool(x.get("is_player", false)) and not bool(x.get("is_beast", false)):
					fighters.append(x)
		if fighters.size() >= 2:
			var ia: int = rng.randi_range(0, fighters.size() - 1)
			var ib: int = rng.randi_range(0, fighters.size() - 2)
			if ib >= ia:
				ib += 1
			var a: Dictionary = fighters[ia]
			var b: Dictionary = fighters[ib]
			var duel: Dictionary
			var gap: float = INF
			if ratings != null and ratings.enabled():
				# Call world_fight FIRST so provisional ratings are initialized before reading rating_of() (ADR-0014 S5).
				duel = ratings.world_fight(a, b, rng)   # O(1), 1 session draw, never CombatService.resolve()
				gap = absf(ratings.rating_of(str(a.id)) - ratings.rating_of(str(b.id)))
			else:
				duel = CombatPower.duel(float(a.get("power", 1.0)), float(b.get("power", 1.0)), float(a.thien_phu.get("khi_van", 50)), float(b.thien_phu.get("khi_van", 50)), _gd, rng)
			var winner: Dictionary = a if duel.win else b
			var loser: Dictionary = b if duel.win else a
			if duel_is_underdog(winner, loser):   # NPC Traits: defeated_by_lesser (npc-builds.md Rule 11a / F7)
				_grant(loser, "humbled", year, season)
			var place: String = str(a.location_id) if str(a.location_id) != "" else str(RngUtils.pick(rng, _db.all("places")).id)
			news.append(_log(year, season, "tick_duel", texts, {"a": a.id, "b": b.id, "winner": winner.id, "place": place}))
			# NPC Relationships decision 2 (user, 2026-11-21): a duel can kill, naming the winner, so world feuds form
			var kp: float = duel_kill_chance(winner, loser, cfg)
			if kp > 0.0 and not bool(loser.get("is_player", false)) and rng.randf() < kp:
				soa_has_deaths = true
				news.append_array(npc_death(loser, year, season, "Tử trận", "duel", str(winner.id), "tick_duel_kill", {"a": winner.id, "b": loser.id, "place": place}, null, inh_idx))
				var lrl: int = clampi(int(loser.get("realm_index", 0)), 0, 4)
				var lrid: String = str(place_region.get(str(loser.get("location_id", "")), ""))
				if lrid != "":
					var lhr: Variant = heads_by_region.get(lrid)
					if lhr is Array:
						(lhr as Array)[lrl] = maxi(0, int((lhr as Array)[lrl]) - 1)
					var lnhr: Variant = nonplayer_heads_by_region.get(lrid)
					if lnhr is Array:
						(lnhr as Array)[lrl] = maxi(0, int((lnhr as Array)[lrl]) - 1)
					region_pop_count[lrid] = maxi(0, int(region_pop_count.get(lrid, 0)) - 1)
				var lsid: String = str(loser.get("sect_id", ""))
				if lsid != "":
					var lsc: Variant = sect_realm_counts.get(lsid)
					if lsc is Array:
						(lsc as Array)[lrl] = maxi(0, int((lsc as Array)[lrl]) - 1)
			if gap == INF:   # Rankings off (the sims): close by power, the weaker at rival_power_ratio of the stronger (user, 2026-11-21)
				var pa: float = float(a.get("power", 1.0))
				var pb: float = float(b.get("power", 1.0))
				gap = 0.0 if minf(pa, pb) >= float(Ties.cfg(_gd).get("rival_power_ratio", 2.0)) * maxf(pa, pb) else INF
			if Ties.enabled(_gd) and gap <= float(Ties.cfg(_gd).rival_gap):   # NPC Relationships rule 8: a close world fight
				TieTick.enqueue(_db, {"kind": "soft", "holder": str(a.id), "other": str(b.id), "sk": "rival",
					"delta": int(Ties.cfg(_gd).delta.close_fight_rival), "cause": {"kind": "fight", "event": str(news[-1])}})
	if do_trace: trace.append("S5_duels")
	if do_prof:
		prof["S5_duels"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S6: MapProduction -> Provinces -> CaveAbode -> BeastKeeper -> MapChange (ADR-0008 D1) ------
	if has_meta:
		MapProduction.season(_gd, _db, season == 0, true, region_pop_count, true)
		if do_trace: trace.append("S6_map_prod")
		if do_prof:
			prof["S6_map_prod"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		Provinces.season(_gd, _db, season, year, true)   # ADR-0008 D1: strictly before S7 WorldEconomy
		if do_trace: trace.append("S6_provinces")
		if do_prof:
			prof["S6_provinces"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		if money != null:
			# Cave Abode rule 12, F5: loose cultivators' abodes, one burn_abode aggregate
			CaveAbode.npc_season(_gd, _db, money, seed_str, abs_season, soa_loose_recs)
		if do_trace: trace.append("S6_abode")
		if do_prof:
			prof["S6_abode"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		# S6_beasts: conserved BeastKeeper.npc_season slot (strictly after S2 deaths and CaveAbode.npc_season, ADR-0014)
		if money != null:
			BeastKeeper.npc_season(_gd, _db, money, s6_npc_beasts)
		if do_trace: trace.append("S6_beasts")
		if do_prof:
			prof["S6_beasts"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		news.append_array(MapChange.season(_db, year, season, seed_str))
		if do_trace: trace.append("S6_map_change")
		if do_prof:
			prof["S6_map_change"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
	else:
		if do_trace:
			trace.append_array(["S6_map_prod", "S6_provinces", "S6_abode"])
		if do_prof:
			prof["S6_map_prod"] = 0
			prof["S6_provinces"] = 0
			prof["S6_abode"] = 0
			t0 = Time.get_ticks_usec()
		if money != null:
			BeastKeeper.npc_season(_gd, _db, money, s6_npc_beasts)
		if do_trace:
			trace.append_array(["S6_beasts", "S6_map_change"])
		if do_prof:
			prof["S6_beasts"] = Time.get_ticks_usec() - t0
			prof["S6_map_change"] = 0
			t0 = Time.get_ticks_usec()

	# --- S7: Regional Economy & Money (strictly after S6 Provinces per ADR-0008 D1) -----------------
	if has_meta and money != null:
		WorldEconomy._sync_regions(_db)
		var shared_econ_idx: Dictionary = WorldEconomy.build_market_index(_db, heads_by_region, sect_realm_counts)
		shared_econ_idx["regions_synced"] = true
		shared_econ_idx["nonplayer_heads_by_region"] = nonplayer_heads_by_region
		shared_econ_idx["soa_recs"] = soa_recs
		shared_econ_idx["soa_rl"] = soa_rl
		shared_econ_idx["soa_sect"] = soa_sect
		shared_econ_idx["soa_reg"] = soa_reg
		shared_econ_idx["soa_s5"] = soa_s5
		shared_econ_idx["soa_r5"] = soa_r5
		shared_econ_idx["soa_slot"] = soa_slot
		shared_econ_idx["soa_sect_ids"] = soa_sect_ids
		shared_econ_idx["soa_reg_ids"] = soa_reg_ids
		shared_econ_idx["soa_sid_to_idx"] = soa_sid_to_idx
		shared_econ_idx["soa_has_deaths"] = soa_has_deaths
		shared_econ_idx["use_econ_soa"] = true
		shared_econ_idx["prov_econ_cache"] = Provinces.last_econ_cache(_db)
		WorldEconomy.season(_gd, _db, money, shared_econ_idx)
		if do_trace: trace.append("S7_economy")
		if do_prof:
			prof["S7_economy"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
		last_money = WorldMoney.season(_gd, _db, money, year, season, shared_econ_idx)
		if _db._s2_soa_ready:
			if _db._econ_dirty:
				_s2_saw_econ_dirty = true
			else:
				_s2_saw_econ_dirty = false
				var psb_u: PackedFloat64Array = _db._s2_prov_sb_mult
				var n_psb: int = psb_u.size()
				for k in soa_slot.size():
					var usl: int = soa_slot[k]
					if usl >= 0 and usl < n_psb:
						var up: Dictionary = soa_recs[k]
						psb_u[usl] = (1.0 + float(up.get("prov", 0.0))) * (1.0 + float(up.get("stone_boost", 0.0)))
				_db._s2_prov_sb_mult = psb_u
			if bool(shared_econ_idx.get("has_deserted", false)):
				var des_sects: Dictionary = shared_econ_idx.get("deserted_sects", {})
				var des_si: Dictionary = {}
				for sid_d in des_sects:
					var si_d: int = int(soa_sid_to_idx.get(str(sid_d), -1))
					if si_d >= 0:
						des_si[si_d] = true
				for k in soa_slot.size():
					if soa_rl[k] == 0 and des_si.has(soa_sect[k]):
						if str((soa_recs[k] as Dictionary).get("sect_id", "")) == "":
							_db.mark_s2_dirty_slot(soa_slot[k])
		var auc_seed: int = int(seed_str) if seed_str.is_valid_int() else int(RngUtils.stable_hash(seed_str))
		news.append_array(_MarketAuctions.tick_world_season(_gd, _db, money, year, season, auc_seed, player_id, _builds, shared_econ_idx))
		if do_trace: trace.append("S7_money")
		if do_prof:
			prof["S7_money"] = Time.get_ticks_usec() - t0
			t0 = Time.get_ticks_usec()
	else:
		if do_trace:
			trace.append_array(["S7_economy", "S7_money"])
		if do_prof:
			prof["S7_economy"] = 0
			prof["S7_money"] = 0
			t0 = Time.get_ticks_usec()

	# --- S8: NPC Interaction housekeeping & EventEngine off-screen NPC season -----------------------
	var s8_events: Array = InteractionService.tick_world_season(_gd, _db, abs_season, year, season, player_id)
	news.append_array(s8_events)
	if event_engine != null:
		var seed_for_ev: String = seed_str if seed_str != "" else "0"
		var game_seed: int = int(seed_for_ev) if seed_for_ev.is_valid_int() else int(RngUtils.stable_hash(seed_for_ev))
		var ev_ids: Array = event_engine.run_npc_season(rng, year, season, game_seed, player_id)
		news.append_array(ev_ids)
		s8_events.append_array(ev_ids)
	if not s8_events.is_empty():
		var s8_seen := {}
		var tree_ref: DaoDoTree = _builds._tree if _builds != null else null
		for raw_eid in s8_events:
			var ev_rec: Dictionary = _db.get_record("events", raw_eid if raw_eid is String else str(raw_eid))
			var ev_ppl_v: Variant = ev_rec.get("people")
			if ev_ppl_v is Array:
				for raw_pid in ev_ppl_v as Array:
					var spid: String = raw_pid if raw_pid is String else str(raw_pid)
					if spid == "" or s8_seen.has(spid):
						continue
					s8_seen[spid] = true
					var prec: Dictionary = _db.get_record("people", spid)
					if int(prec.get("realm_index", 0)) >= 2 and str(prec.get("natal_item_id", "")) != "":
						BuildGenerator.sync_natal_pause(_db, _gd, tree_ref, spid, abs_season)
	if do_trace: trace.append("S8_interact_events")
	if do_prof:
		prof["S8_interact_events"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S8b: NPC Relationships (TieTick.run strictly AFTER S8, ADR-0014 / Rule 20) -----------------
	news.append_array(TieTick.run(_gd, _db, abs_season))
	if do_trace: trace.append("S8b_ties")
	if do_prof:
		prof["S8b_ties"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S9: NPC Traits seasonal pass ---------------------------------------------------------------
	# Core fades and waning_years run in S2 without extra living() sweeps; S9 stays reserved for post-S8b hooks.
	if do_trace: trace.append("S9_traits")
	if do_prof:
		prof["S9_traits"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S10: News hand-off -------------------------------------------------------------------------
	if do_trace: trace.append("S10_news")
	if do_prof:
		prof["S10_news"] = Time.get_ticks_usec() - t0
		t0 = Time.get_ticks_usec()

	# --- S11: Spring-only dead-stranger compaction, log/auction pruning, and _kids_ix sweep (ADR-0014 / Rule 19) ---
	last_pruned_events = 0
	last_compacted_people = 0
	last_pruned_auctions = 0
	if season == 0:
		var s11_ctx := {}
		last_compacted_people = _compact_dead_strangers(year, player_id, int(cfg.get("retain_full_years", 10)), s11_ctx)
		last_pruned_events = _prune_old_events(year, player_id, int(cfg.get("news_keep_years", 50)), s11_ctx)
		last_pruned_auctions = _prune_old_auctions(abs_season)
		_db.sweep_dead_kids_index()
	if do_trace: trace.append("S11_prune")
	if do_prof:
		prof["S11_prune"] = Time.get_ticks_usec() - t0
		prof["TOTAL"] = Time.get_ticks_usec() - t_total0

	_tick_player_id = ""
	_tick_met_set = {}
	_in_tick = false
	_tick_active_consignors = null
	return news


static func _find_positions_monotone(living_slots: PackedInt32Array, sparse: PackedInt32Array, start_from: int) -> PackedInt32Array:
	var n: int = sparse.size()
	var out := PackedInt32Array()
	if n == 0:
		return out
	out.resize(n)
	var cur: int = start_from
	for i in n:
		var pos: int = living_slots.find(sparse[i], cur)
		out[i] = pos
		cur = pos + 1
	return out


func _s2_apply_fade(sl: int, slot_recs: Array, abs_season: int) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	NpcTraits.fade(p, abs_season, _gd, _db)
	_db.mark_s2_dirty_slot(sl)


func _s2_apply_death(sl: int, slot_recs: Array, year: int, season: int, money: MoneyLedger, news: Array, inh_box: Array) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	if inh_box[0] == null:
		inh_box[0] = _db.inheritance_index()
	news.append_array(old_age_death(p, year, season, null, inh_box[0], money))


func _s2_apply_waning(sl: int, lifespan: float, slot_recs: Array, waning_touches_slots: bool, tree_ref_s2: DaoDoTree, abs_season: int) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	var new_age: float = _db._s2_age[sl]
	var rl_pre: int = int(p.get("realm_index", 0))
	if NpcTraits.update_waning(_gd, p, new_age, lifespan) and waning_touches_slots and rl_pre >= 2 and str(p.get("natal_item_id", "")) != "":
		BuildGenerator.sync_natal_pause(_db, _gd, tree_ref_s2, str(p["id"]), abs_season)
	_db.mark_s2_dirty_slot(sl)


func _s2_apply_beast_orphan(sl: int, slot_recs: Array) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	if str(p.get("owner_id", "")) != "":
		p["owner_id"] = ""
		p["is_natal"] = false
		p["bond_years"] = 0.0
		_db.put("people", p)


func _s2_apply_new_bt_fate(sl: int, f_realm: int, f_ok: bool, f_auth: bool, slot_recs: Array) -> void:
	var p: Dictionary = slot_recs[sl]
	if f_auth:
		p["bt_fate"] = {"realm": f_realm, "ok": f_ok, "authored": true}
	else:
		p["bt_fate"] = {"realm": f_realm, "ok": f_ok}


func _s2_apply_stage_up(sl: int, slot_recs: Array, seed_str: String, abs_season: int, update_power: bool) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	var pid_s: String = str(p["id"])
	var rl_s: int = int(p["realm_index"])
	var old_stage: int = int(p.get("stage", 0))
	var is_b: bool = bool(p.get("is_beast", false))
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", _stage_first_lv[rl_s * 4 + clampi(old_stage, 0, 3)]))
	var next_st: int = old_stage + 1
	p["stage"] = next_st
	p["level"] = _stage_first_lv[rl_s * 4 + clampi(next_st, 0, 3)]
	if is_b:
		_builds.refresh_power(pid_s)
	else:
		_builds.on_stage_up(pid_s, seed_str, abs_season, update_power, NAN, p)
	_db.mark_s2_dirty_slot(sl)


func _s2_apply_breakthrough(sl: int, slot_recs: Array, year: int, season: int, seed_str: String, abs_season: int, update_power: bool, texts: Dictionary, news: Array) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	var pid_s: String = str(p["id"])
	var old_rl: int = int(p["realm_index"])
	var old_st: int = int(p.get("stage", 0))
	var is_b: bool = bool(p.get("is_beast", false))
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", _stage_first_lv[old_rl * 4 + clampi(old_st, 0, 3)]))
	var new_rl: int = old_rl + 1
	p["realm_index"] = new_rl
	_db.mark_hook_dirty(pid_s)
	p["stage"] = 0
	p["level"] = _stage_first_lv[new_rl * 4]
	if is_b:
		_builds.refresh_power(pid_s)
	else:
		_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power)
	news.append(_log(year, season, "tick_breakthrough", texts, {"a": pid_s, "realm": _realm_names[new_rl], "realm_index": new_rl}))
	_db.mark_s2_dirty_slot(sl)


func _s2_process_sparse_events(
	res: Dictionary,
	living_slots_snap: PackedInt32Array,
	seg_start: int,
	slot_recs: Array,
	year: int,
	season: int,
	abs_season: int,
	seed_str: String,
	update_power: bool,
	waning_touches_slots: bool,
	tree_ref_s2: DaoDoTree,
	texts: Dictionary,
	news: Array,
	money: MoneyLedger,
	inh_box: Array
) -> void:
	var seg_fade: PackedInt32Array = res.fade_slots as PackedInt32Array
	var seg_death: PackedInt32Array = res.death_slots as PackedInt32Array
	var seg_waning: PackedInt32Array = res.waning_slots as PackedInt32Array
	var seg_waning_life: PackedFloat64Array = res.waning_lifespan as PackedFloat64Array
	var seg_orphan: PackedInt32Array = res.beast_orphan_slots as PackedInt32Array
	var seg_new_bt: PackedInt32Array = res.new_bt_fate_slots as PackedInt32Array
	var seg_new_bt_r: PackedInt32Array = res.new_bt_fate_realm as PackedInt32Array
	var seg_new_bt_ok: PackedByteArray = res.new_bt_fate_ok as PackedByteArray
	var seg_new_bt_auth: PackedByteArray = res.new_bt_fate_authored as PackedByteArray
	var seg_stage: PackedInt32Array = res.stage_up_slots as PackedInt32Array
	var seg_bt: PackedInt32Array = res.breakthrough_slots as PackedInt32Array

	if seg_death.is_empty() and (seg_stage.is_empty() or seg_bt.is_empty()):
		for sl in seg_fade:
			_s2_apply_fade(sl, slot_recs, abs_season)
		for wi in seg_waning.size():
			_s2_apply_waning(seg_waning[wi], seg_waning_life[wi], slot_recs, waning_touches_slots, tree_ref_s2, abs_season)
		for sl in seg_orphan:
			_s2_apply_beast_orphan(sl, slot_recs)
		for fi in seg_new_bt.size():
			_s2_apply_new_bt_fate(seg_new_bt[fi], seg_new_bt_r[fi], seg_new_bt_ok[fi] != 0, seg_new_bt_auth[fi] != 0, slot_recs)
		for sl in seg_stage:
			_s2_apply_stage_up(sl, slot_recs, seed_str, abs_season, update_power)
		for sl in seg_bt:
			_s2_apply_breakthrough(sl, slot_recs, year, season, seed_str, abs_season, update_power, texts, news)
		return

	# Exact living_slots_snap visitation-order 7-way merge so death/succession/Inheritance/bereave/event-ID order
	# matches the GDScript linear scan 100% identically.
	var p0: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_fade, seg_start)
	var p1: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_death, seg_start)
	var p2: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_waning, seg_start)
	var p3: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_orphan, seg_start)
	var p4: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_new_bt, seg_start)
	var p5: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_stage, seg_start)
	var p6: PackedInt32Array = _find_positions_monotone(living_slots_snap, seg_bt, seg_start)

	var n0: int = p0.size()
	var n1: int = p1.size()
	var n2: int = p2.size()
	var n3: int = p3.size()
	var n4: int = p4.size()
	var n5: int = p5.size()
	var n6: int = p6.size()
	var i0: int = 0
	var i1: int = 0
	var i2: int = 0
	var i3: int = 0
	var i4: int = 0
	var i5: int = 0
	var i6: int = 0
	const INF_POS: int = 0x7FFFFFFF

	while true:
		var best_pos: int = INF_POS
		var best_kind: int = -1
		if i0 < n0 and p0[i0] < best_pos:
			best_pos = p0[i0]
			best_kind = 0
		if i1 < n1 and p1[i1] < best_pos:
			best_pos = p1[i1]
			best_kind = 1
		if i2 < n2 and p2[i2] < best_pos:
			best_pos = p2[i2]
			best_kind = 2
		if i3 < n3 and p3[i3] < best_pos:
			best_pos = p3[i3]
			best_kind = 3
		if i4 < n4 and p4[i4] < best_pos:
			best_pos = p4[i4]
			best_kind = 4
		if i5 < n5 and p5[i5] < best_pos:
			best_pos = p5[i5]
			best_kind = 5
		if i6 < n6 and p6[i6] < best_pos:
			best_pos = p6[i6]
			best_kind = 6
		if best_kind < 0:
			break
		match best_kind:
			0:
				_s2_apply_fade(seg_fade[i0], slot_recs, abs_season)
				i0 += 1
			1:
				_s2_apply_death(seg_death[i1], slot_recs, year, season, money, news, inh_box)
				i1 += 1
			2:
				_s2_apply_waning(seg_waning[i2], seg_waning_life[i2], slot_recs, waning_touches_slots, tree_ref_s2, abs_season)
				i2 += 1
			3:
				_s2_apply_beast_orphan(seg_orphan[i3], slot_recs)
				i3 += 1
			4:
				_s2_apply_new_bt_fate(seg_new_bt[i4], seg_new_bt_r[i4], seg_new_bt_ok[i4] != 0, seg_new_bt_auth[i4] != 0, slot_recs)
				i4 += 1
			5:
				_s2_apply_stage_up(seg_stage[i5], slot_recs, seed_str, abs_season, update_power)
				i5 += 1
			6:
				_s2_apply_breakthrough(seg_bt[i6], slot_recs, year, season, seed_str, abs_season, update_power, texts, news)
				i6 += 1


func _run_s2_people_native(
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	abs_season: int,
	season_years: float,
	stage_chance: float,
	stage_chance_by_realm: PackedFloat64Array,
	waning_share: float,
	fated_bt_p: float,
	tp_ctx: Dictionary,
	tp_use_formula: bool,
	tp_gamma: float,
	tp_inv_mean_raw: float,
	tp_inv_mean_s: float,
	tp_m_lo: float,
	tp_m_hi: float,
	tp_curve_lut: PackedFloat64Array,
	tp_q_cache: Dictionary,
	has_traits_file: bool,
	waning_touches_slots: bool,
	update_power: bool,
	seed_str: String,
	player_id: String,
	texts: Dictionary,
	news: Array,
	money: MoneyLedger,
	cur_n_places: int,
	cur_n_sects: int,
	cur_n_regions: int,
	n_sects: int,
	n_regs: int,
	soa_sect_ids: PackedStringArray,
	has_econ_soa: bool,
	econ_recs: Array,
	econ_mults: PackedFloat64Array,
	econ_n: int,
	pslot_map: Dictionary,
	fam_share_s2: float,
	fam_min_age_s2: float,
	tree_ref_s2: DaoDoTree
) -> Dictionary:
	# 1. Sync WorldDB persistent People Sim SoA in O(dirty) (or O(N) once on cold start / geo change).
	if _db._s2_soa_ready and _db._s2_gd_id == _gd.get_instance_id() \
			and _db._s2_player_id == player_id \
			and _db._s2_age.size() == _db._slot_recs.size() \
			and _db._s2_last_counts[0] == cur_n_places \
			and _db._s2_last_counts[1] == cur_n_sects \
			and _db._s2_last_counts[2] == cur_n_regions:
		_db.ensure_people_soa()
	else:
		_db.ensure_people_soa({"gd": _gd, "player_id": player_id})

	# If to_dict() / flush_econ_fields() flushed deferred prov/stone_boost onto dicts between ticks, refresh prov_sb_mult.
	if _s2_saw_econ_dirty and not _db._econ_dirty:
		_s2_saw_econ_dirty = false
		var fl_recs: Array = _db._econ_recs
		var fl_slots: PackedInt32Array = _db._econ_slots
		var fl_n: int = fl_recs.size()
		var p_sb_arr: PackedFloat64Array = _db._s2_prov_sb_mult
		var n_sl_chk: int = p_sb_arr.size()
		if fl_slots.size() == fl_n:
			for fi in fl_n:
				var fsl: int = fl_slots[fi]
				if fsl >= 0 and fsl < n_sl_chk:
					var fp: Dictionary = fl_recs[fi]
					p_sb_arr[fsl] = (1.0 + float(fp.get("prov", 0.0))) * (1.0 + float(fp.get("stone_boost", 0.0)))
		else:
			for fi in fl_n:
				var fp: Dictionary = fl_recs[fi]
				var fsl: int = int(pslot_map.get(fp.id, -1))
				if fsl >= 0 and fsl < n_sl_chk:
					p_sb_arr[fsl] = (1.0 + float(fp.get("prov", 0.0))) * (1.0 + float(fp.get("stone_boost", 0.0)))
		_db._s2_prov_sb_mult = p_sb_arr

	var place_q_arr: PackedFloat64Array = tp_ctx["place_q_arr"] as PackedFloat64Array if tp_ctx.has("place_q_arr") else TalentPlace.place_q_packed(_gd, _db, tp_q_cache)
	var sect_seat_q_arr: PackedFloat64Array = tp_ctx["sect_seat_q_arr"] as PackedFloat64Array if tp_ctx.has("sect_seat_q_arr") else TalentPlace.sect_seat_q_packed(_db, place_q_arr)

	var sect_med_bonus_arr := PackedFloat64Array()
	if _pe_med_step != 0.0 and n_sects > 0:
		sect_med_bonus_arr.resize(n_sects)
		for si in n_sects:
			var ch: int = ProvinceBuildings.sect_hall(_db, soa_sect_ids[si], "meditation_chamber")
			sect_med_bonus_arr[si] = _pe_med_step * float(ch) if ch > 0 else 0.0

	var slot_recs: Array = _db._slot_recs
	var n_slots: int = slot_recs.size()
	var econ_by_slot := PackedFloat64Array()
	if has_econ_soa and n_slots > 0:
		if _s2_econ_by_slot.size() != n_slots:
			_s2_econ_by_slot.resize(n_slots)
		_s2_econ_by_slot.fill(-1.0)
		var econ_slots: PackedInt32Array = _db._econ_slots
		if econ_slots.size() == econ_n:
			for ei in econ_n:
				var esl: int = econ_slots[ei]
				if esl >= 0 and esl < n_slots and is_same(slot_recs[esl], econ_recs[ei]):
					_s2_econ_by_slot[esl] = econ_mults[ei]
		else:
			for ei in econ_n:
				var erec: Dictionary = econ_recs[ei]
				var esl: int = int(pslot_map.get(erec.id, -1))
				if esl >= 0 and esl < n_slots and is_same(slot_recs[esl], erec):
					_s2_econ_by_slot[esl] = econ_mults[ei]
		econ_by_slot = _s2_econ_by_slot

	# Snapshot _living_slots once before checkpoint loop so resume_idx stays valid even as old_age_death marks people dead.
	var living_slots_snap: PackedInt32Array = _db._living_slots.duplicate()
	var n_living: int = living_slots_snap.size()
	var track_families: bool = fam_share_s2 > 0.0
	var seg_start: int = 0
	var seg_count: int = 0
	var multi_seg: bool = false

	var cultivators: int = 0
	var soa_recs: Array = []
	var soa_slot := PackedInt32Array()
	var soa_rl := PackedInt32Array()
	var soa_sect := PackedInt32Array()
	var soa_reg := PackedInt32Array()
	var soa_s5 := PackedInt32Array()
	var soa_r5 := PackedInt32Array()
	var acc_loose_slots := PackedInt32Array()
	var acc_beast_slots := PackedInt32Array()
	var acc_fam_elig := PackedInt32Array()
	var acc_fam_child := PackedInt32Array()
	var acc_fam_parent := PackedInt32Array()
	var reg_heads_flat := PackedInt32Array()
	var reg_np_heads_flat := PackedInt32Array()
	var reg_pop_flat := PackedInt32Array()
	var sect_heads_flat := PackedInt32Array()
	var inh_box: Array = [null]

	while true:
		var res: Dictionary = _WorldSimBackend.step_s2_people_batch({
			"living_slots": living_slots_snap,
			"age": _db._s2_age,
			"flags": _db._s2_flags,
			"realm": _db._s2_realm,
			"stage": _db._s2_stage,
			"n_eff": _db._s2_n_eff,
			"sect_idx": _db._s2_sect_idx,
			"place_idx": _db._s2_place_idx,
			"reg_idx": _db._s2_reg_idx,
			"owner_slot": _db._s2_owner_slot,
			"parent_slot": _db._s2_parent_slot,
			"lifespan_bonus": _db._s2_lifespan_bonus,
			"perk_life_mult": _db._s2_perk_life_mult,
			"min_trait_expire": _db._s2_min_trait_expire,
			"tie_cult_pct": _db._s2_tie_cult_pct,
			"prov_sb_mult": _db._s2_prov_sb_mult,
			"bt_fate_realm": _db._s2_bt_fate_realm,
			"bt_fate_ok": _db._s2_bt_fate_ok,
			"authored_fate": _db._s2_authored_fate,
			"edge_score_base": _db._s2_edge_score_base,
			"cap_p_step_add": _db._s2_cap_p_step_add,
			"econ_mult_by_slot": econ_by_slot,
			"curve_lut": tp_curve_lut,
			"sect_seat_q": sect_seat_q_arr,
			"place_q": place_q_arr,
			"sect_med_bonus": sect_med_bonus_arr,
			"realm_lifespans": _realm_lifespans,
			"beast_lifespans": _beast_lifespans,
			"realm_max_stages": _realm_max_stages,
			"pe_gate_lo": _pe_gate_lo,
			"pe_gate_hi": _pe_gate_hi,
			"pe_gate_pow": _pe_gate_pow,
			"rng": rng,
			"n_sects": n_sects,
			"n_regs": n_regs,
			"season_years": season_years,
			"abs_season": abs_season,
			"stage_chance": stage_chance,
			"stage_chance_by_realm": stage_chance_by_realm,
			"waning_share": waning_share,
			"fated_bt_p": fated_bt_p,
			"lifespan_frac": _lifespan_frac,
			"tp_gamma": tp_gamma,
			"tp_inv_mean_raw": tp_inv_mean_raw,
			"tp_inv_mean_s": tp_inv_mean_s,
			"tp_m_lo": tp_m_lo,
			"tp_m_hi": tp_m_hi,
			"tp_use_formula": tp_use_formula,
			"fam_min_age": fam_min_age_s2,
			"start_idx": seg_start,
			"has_traits_file": has_traits_file,
			"track_families": track_families,
		})
		if res.is_empty():
			if seg_count == 0:
				return {"ok": false}
			break

		var resume_idx: int = int(res.resume_idx)
		var seg_end_excl: int = resume_idx if resume_idx >= 0 else n_living
		var single_fast: bool = (seg_count == 0 and resume_idx < 0)

		# Commit Kernel 5 SoA updates back to WorldDB (deferred ages — zero 5,000-dict age writes).
		_db._s2_age = res.age as PackedFloat64Array
		_db._s2_flags = res.flags as PackedByteArray
		_db._s2_realm = res.realm as PackedInt32Array
		_db._s2_stage = res.stage as PackedInt32Array
		_db._s2_bt_fate_realm = res.bt_fate_realm as PackedInt32Array
		_db._s2_bt_fate_ok = res.bt_fate_ok as PackedByteArray

		var seg_soa_slot: PackedInt32Array = res.soa_slot as PackedInt32Array
		var seg_beast_slots: PackedInt32Array = res.beast_slots as PackedInt32Array
		var seg_death_slots: PackedInt32Array = res.death_slots as PackedInt32Array
		var seg_orphan_slots: PackedInt32Array = res.beast_orphan_slots as PackedInt32Array

		# Mark _s2_age_dirty BEFORE sparse handlers so get_record/mark_dead/put inside handlers observe exact new ages.
		var age_dirty: PackedByteArray = _db._s2_age_dirty
		var any_aged: bool = false
		if single_fast:
			var sn: int = seg_soa_slot.size()
			soa_recs.resize(sn)
			for k in sn:
				var sl: int = seg_soa_slot[k]
				soa_recs[k] = slot_recs[sl]
				age_dirty[sl] = 1
			if sn > 0:
				any_aged = true
		else:
			for sl in seg_soa_slot:
				age_dirty[sl] = 1
			if not seg_soa_slot.is_empty():
				any_aged = true
		for sl in seg_beast_slots:
			age_dirty[sl] = 1
			any_aged = true
		for sl in seg_death_slots:
			age_dirty[sl] = 1
			any_aged = true
		for sl in seg_orphan_slots:
			age_dirty[sl] = 1
			any_aged = true
		var seg_len: int = seg_end_excl - seg_start
		var aged_known: int = seg_soa_slot.size() + seg_beast_slots.size() + seg_death_slots.size() + seg_orphan_slots.size()
		if aged_known < seg_len:
			var flags_cur: PackedByteArray = _db._s2_flags
			var owner_cur: PackedInt32Array = _db._s2_owner_slot
			for li in range(seg_start, seg_end_excl):
				var sl_w: int = living_slots_snap[li]
				if age_dirty[sl_w] == 0:
					var fl_w: int = flags_cur[sl_w]
					if (fl_w & WorldDB.S2_FLAG_ALIVE) != 0 and (fl_w & WorldDB.S2_FLAG_IS_PLAYER) == 0:
						if (fl_w & WorldDB.S2_FLAG_IS_BEAST) != 0 and owner_cur[sl_w] == -1:
							age_dirty[sl_w] = 1
							any_aged = true
		_db._s2_age_dirty = age_dirty
		if any_aged:
			_db._any_age_dirty = true

		# Process sparse events for this segment in exact living_slots_snap visitation order.
		_s2_process_sparse_events(
			res, living_slots_snap, seg_start, slot_recs,
			year, season, abs_season, seed_str, update_power, waning_touches_slots,
			tree_ref_s2, texts, news, money, inh_box
		)

		if single_fast:
			cultivators = int(res.cultivators)
			soa_slot = seg_soa_slot
			soa_rl = res.soa_rl as PackedInt32Array
			soa_sect = res.soa_sect as PackedInt32Array
			soa_reg = res.soa_reg as PackedInt32Array
			soa_s5 = res.soa_s5 as PackedInt32Array
			soa_r5 = res.soa_r5 as PackedInt32Array
			acc_loose_slots = res.loose_slots as PackedInt32Array
			acc_beast_slots = seg_beast_slots
			acc_fam_elig = res.fam_eligible_slots as PackedInt32Array
			acc_fam_child = res.fam_child_slots as PackedInt32Array
			acc_fam_parent = res.fam_parent_slots as PackedInt32Array
			reg_heads_flat = res.reg_heads_flat as PackedInt32Array
			reg_np_heads_flat = res.reg_np_heads_flat as PackedInt32Array
			reg_pop_flat = res.reg_pop_flat as PackedInt32Array
			sect_heads_flat = res.sect_heads_flat as PackedInt32Array
			break

		multi_seg = true
		cultivators += int(res.cultivators)
		soa_slot.append_array(seg_soa_slot)
		soa_rl.append_array(res.soa_rl as PackedInt32Array)
		soa_sect.append_array(res.soa_sect as PackedInt32Array)
		soa_reg.append_array(res.soa_reg as PackedInt32Array)
		soa_s5.append_array(res.soa_s5 as PackedInt32Array)
		soa_r5.append_array(res.soa_r5 as PackedInt32Array)
		acc_loose_slots.append_array(res.loose_slots as PackedInt32Array)
		acc_beast_slots.append_array(seg_beast_slots)
		acc_fam_elig.append_array(res.fam_eligible_slots as PackedInt32Array)
		acc_fam_child.append_array(res.fam_child_slots as PackedInt32Array)
		acc_fam_parent.append_array(res.fam_parent_slots as PackedInt32Array)

		var seg_rh: PackedInt32Array = res.reg_heads_flat as PackedInt32Array
		var seg_rnh: PackedInt32Array = res.reg_np_heads_flat as PackedInt32Array
		var seg_rp: PackedInt32Array = res.reg_pop_flat as PackedInt32Array
		var seg_sh: PackedInt32Array = res.sect_heads_flat as PackedInt32Array
		if seg_count == 0:
			reg_heads_flat = seg_rh
			reg_np_heads_flat = seg_rnh
			reg_pop_flat = seg_rp
			sect_heads_flat = seg_sh
		else:
			for k in seg_rh.size():
				reg_heads_flat[k] += seg_rh[k]
			for k in seg_rnh.size():
				reg_np_heads_flat[k] += seg_rnh[k]
			for k in seg_rp.size():
				reg_pop_flat[k] += seg_rp[k]
			for k in seg_sh.size():
				sect_heads_flat[k] += seg_sh[k]

		if resume_idx < 0 or resume_idx >= n_living:
			break
		# Resync newly promoted sect leader & any dirty slots before resuming at resume_idx.
		_db.ensure_people_soa()
		seg_start = resume_idx
		seg_count += 1

	if multi_seg:
		var sn_m: int = soa_slot.size()
		soa_recs.resize(sn_m)
		for k in sn_m:
			soa_recs[k] = slot_recs[soa_slot[k]]

	var soa_loose_recs: Array = []
	var n_loose: int = acc_loose_slots.size()
	if n_loose > 0:
		soa_loose_recs.resize(n_loose)
		for k in n_loose:
			soa_loose_recs[k] = slot_recs[acc_loose_slots[k]]

	var s6_npc_beasts: Array = []
	var n_beasts: int = acc_beast_slots.size()
	if n_beasts > 0:
		s6_npc_beasts.resize(n_beasts)
		for k in n_beasts:
			s6_npc_beasts[k] = slot_recs[acc_beast_slots[k]]

	var s4_fam_kids: Dictionary = {}
	var s4_fam_eligible: Array = []
	if track_families:
		var n_elig: int = acc_fam_elig.size()
		if n_elig > 0:
			s4_fam_eligible.resize(n_elig)
			for k in n_elig:
				s4_fam_eligible[k] = slot_recs[acc_fam_elig[k]]
		var n_fc: int = acc_fam_child.size()
		for k in n_fc:
			var c_rec: Variant = slot_recs[acc_fam_child[k]]
			var p_rec: Variant = slot_recs[acc_fam_parent[k]]
			if c_rec is Dictionary and p_rec is Dictionary:
				var par_id: String = str((p_rec as Dictionary)["id"])
				var child_id: String = str((c_rec as Dictionary)["id"])
				var klist: Variant = s4_fam_kids.get(par_id)
				if klist == null:
					s4_fam_kids[par_id] = [child_id]
				else:
					(klist as Array).append(child_id)

	return {
		"ok": true,
		"cultivators": cultivators,
		"soa_recs": soa_recs,
		"soa_rl": soa_rl,
		"soa_sect": soa_sect,
		"soa_reg": soa_reg,
		"soa_s5": soa_s5,
		"soa_r5": soa_r5,
		"soa_slot": soa_slot,
		"soa_loose_recs": soa_loose_recs,
		"s6_npc_beasts": s6_npc_beasts,
		"s4_fam_kids": s4_fam_kids,
		"s4_fam_eligible": s4_fam_eligible,
		"reg_heads_flat": reg_heads_flat,
		"reg_np_heads_flat": reg_np_heads_flat,
		"reg_pop_flat": reg_pop_flat,
		"sect_heads_flat": sect_heads_flat,
		"inh_idx": inh_box[0],
	}


## Returns true if [param winner] is weaker than [param loser] (`defeated_by_lesser` -> `"humbled"` trait;
## npc-builds.md Rule 11a, Formula F7, AC-NB-12). Uses [member ratings] exclusively when enabled; falls back
## verbatim to legacy `power` when ratings are off.
func duel_is_underdog(winner: Dictionary, loser: Dictionary) -> bool:
	if ratings != null and ratings.enabled():
		return ratings.rating_of(str(winner.id)) < ratings.rating_of(str(loser.id))
	return float(winner.get("power", 0.0)) < float(loser.get("power", 0.0))


## Computes the world-duel kill probability for [param winner] defeating [param loser]
## (npc-builds.md Rule 11a, Formula F7, AC-NB-12). When [member ratings] is enabled, computes
## `ratio_eff = pow(10.0, clampf((R_win - R_lose) / elo_kill_scale, -2.0, 2.0))`,
## `kp = min(duel_kill_p * ratio_eff, duel_kill_p_max)` (safe for negative/zero ratings);
## when ratings are off, falls back verbatim to `min(duel_kill_p * winner.power / max(loser.power, 1.0), duel_kill_p_max)`.
func duel_kill_chance(winner: Dictionary, loser: Dictionary, cfg: Dictionary = {}) -> float:
	var tick_cfg: Dictionary = cfg if not cfg.is_empty() else _gd.world_gen().tick
	var base_p: float = float(tick_cfg.get("duel_kill_p", 0.0))
	var max_p: float = float(tick_cfg.get("duel_kill_p_max", 0.25))
	if base_p <= 0.0:
		return 0.0
	if ratings != null and ratings.enabled():
		var scale: float = maxf(float(tick_cfg.get("elo_kill_scale", 800.0)), 1e-6)
		var delta_r: float = ratings.rating_of(str(winner.id)) - ratings.rating_of(str(loser.id))
		var ratio_eff: float = pow(10.0, clampf(delta_r / scale, -2.0, 2.0))
		return minf(base_p * ratio_eff, max_p)
	return minf(base_p * float(winner.get("power", 1.0)) / maxf(float(loser.get("power", 1.0)), 1.0), max_p)


## The cultivation_speed_pct an NPC record's tie rows give (TieTick.hook_pass writes them; 0 for most people).
static func tie_cult_pct(p: Dictionary) -> float:
	var v: float = 0.0
	for r in p.get("tie_rows", []):
		if str(r.get("stat", "")) == "cultivation_speed_pct":
			v += float(r.get("value", 0.0))
	return v


## An NPC dies of old age: the record is marked dead, and with no killer a close relationship or the sect successor
## inherits, else the items are Lost where the NPC died (item-database.md rule 14); a dead sect leader's successor
## takes the leadership. Returns the ids of the events logged.
func old_age_death(p: Dictionary, year: int, season: int, living_list: Variant = null, inh_idx: Variant = null, money_opt: MoneyLedger = null) -> Array:
	return npc_death(p, year, season, "Thọ nguyên cạn kiệt", "old_age", "", "tick_death", {"a": p.id, "realm": _gd.realm(int(p.realm_index)).name, "realm_index": int(p.realm_index)}, living_list, inh_idx, money_opt)


## An NPC dies of [param cause_key] (shown as [param cause]). With [param killer] "" a close relationship or the sect
## successor inherits; with a killer (a world duel), the killer takes the purse and the unbound items and the death is a
## known kill for NPC Relationships rule 13. Logs [param text_id] with [param args]. Returns the ids of the events.
func npc_death(p: Dictionary, year: int, season: int, cause: String, cause_key: String, killer: String, text_id: String, args: Dictionary, living_list: Variant = null, inh_idx: Variant = null, money_opt: MoneyLedger = null) -> Array:
	var texts: Dictionary = _gd.world_gen().history.texts
	var news: Array = []
	var pid_s: String = str(p.id)
	var is_beast_rec: bool = bool(p.get("is_beast", false))
	var heir: String = ""
	# Market Auctions (#20 Rule 10 Ch. 2C, AC-MK-13e, R3-B3): cancel pending lots across announced/open
	# auctions, refund escrowed deposits, and sweep Claim Box items strictly BEFORE estate_at_death & settle_death.
	if not is_beast_rec and _needs_auction_death_cleanup(pid_s):
		_MarketAuctions.on_person_death(_db, pid_s, null)
	# Quests (#31, Rule 10, AC-QS-53..54): snapshot purse before settlement so orphaned quests can check estate solvency
	_db.sync_purse(pid_s)
	p["estate_at_death"] = float(p.get("linh_thach", 0.0))
	if not is_beast_rec or float(p.get("linh_thach", 0.0)) > 0.0:
		heir = killer if killer != "" else Inheritance.heir_of(_db, _gd, p, living_list, inh_idx)
		if _db.count(WorldEconomy.TABLE) > 0:   # the purse goes to the killer, the heir, the sect or the lost stash (Formula H)
			var m_ledger: MoneyLedger = money_opt if money_opt != null else MoneyLedger.new(_db, player)
			WorldMoney.settle_death(_gd, _db, m_ledger, p, heir)
	p["alive"] = false
	_db.mark_dead(pid_s)
	p["death_cause"] = cause
	p["death_year"] = year
	# Spirit Beasts (#19, Rule 6, AC-SB-23):
	# (1) Dead owned beast: erase its ID from owner's `beasts` array and clear `owner_id`/`is_natal`.
	# (2) Dead NPC owner: release every surviving owned beast to the wilds (`owner_id = ""`, `is_natal = false`).
	if is_beast_rec:
		var owner_id: String = str(p.get("owner_id", ""))
		if owner_id != "":
			var owner_rec: Dictionary = _db.get_record("people", owner_id)
			if not owner_rec.is_empty():
				var ob: Array = Array(owner_rec.get("beasts", []))
				if ob.has(pid_s):
					ob.erase(pid_s)
					owner_rec["beasts"] = ob
					_db.sync_purse(owner_id)
					_db.put("people", owner_rec)
		p["owner_id"] = ""
		p["is_natal"] = false
		p["bond_years"] = 0.0
	else:
		_release_npc_beasts(p)
		BuildGenerator.clear_natal_bond(p)
	_db.put("people", p)
	_bereave(p, year, season)
	InteractionService.on_npc_death(_db, pid_s, year, season)
	news.append(_log(year, season, text_id, texts, args))
	TieTick.enqueue(_db, {"kind": "death", "dead": pid_s, "killer": killer, "known": killer != "", "cause": cause_key,
		"place": str(p.get("location_id", "")), "event": str(news[-1])})   # NPC Relationships rule 13 at S8b
	if not is_beast_rec:
		_db.items_on_death(p.id, str(p.get("location_id", "")), killer, heir)
		var succ: String = _succeed_leader(p, living_list, inh_idx)
		if succ != "":
			news.append(_log(year, season, "tick_succession", texts, {"a": succ, "b": p.id}))
	return news


# Releases every surviving Spirit Beast listed under a dying NPC's `beasts` array back to the wilds
# (`owner_id = ""`, `is_natal = false`, `bond_years = 0.0`) via `WorldDB.put`.
func _release_npc_beasts(dead_npc: Dictionary) -> void:
	_db.release_npc_beasts(dead_npc)


# NPC Traits rule 11 with the catalogue's trigger `bereaved`: the dead person's living close ties (NPC Relationships
# rule 13's set: master, disciples, kin, đạo lữ, kết nghĩa; user decision 2026-11-21) become Grieving. Read before S8b
# removes the dead's records.
func _bereave(dead: Dictionary, year: int, season: int) -> void:
	for pid in TieTick.close_ties(_db, str(dead.id)).all:
		var p: Dictionary = _db.get_record("people", str(pid))
		if bool(p.get("alive", false)):
			_grant(p, "grieving", year, season)


# Grants gained trait [param id] to [param p] (NPC Traits rule 11), when the catalogue is loaded.
func _grant(p: Dictionary, id: String, year: int, season: int) -> void:
	if _gd.registry.has_file(NpcTraits.FILE) and not bool(p.get("is_player", false)):
		NpcTraits.grant(_gd, p, id, MapChange.abs_season(year, season), "", _db)
		_db.mark_s2_dirty(str(p.get("id", "")))


## Advances the living world by [param count] seasons without a player (used during Continue-mode
## rebirth gaps, Codex & Karmic Carryover #12 Rule 4, AC-CK-06). Returns `{year, season, news}`.
func advance_seasons(rng: RandomNumberGenerator, start_year: int, start_season: int, count: int) -> Dictionary:
	var spy: int = maxi(1, int(_gd.cultivation_rules().seasons_per_year))
	var y: int = start_year
	var s: int = start_season
	var news: Array = []
	for _i in maxi(0, count):
		s += 1
		if s >= spy:
			s = 0
			y += 1
		news.append_array(tick(rng, y, s))
	return {"year": y, "season": s, "news": news}


## Public entry for sect leader succession when a player or NPC sect leader dies (Tick rule 9).
func settle_sect_leader(dead: Dictionary) -> String:
	return _succeed_leader(dead)


## Public entry for bereaving close living ties of [param dead] before S8b removes the dead's ties.
func bereave_close_ties(dead: Dictionary, year: int, season: int) -> void:
	_bereave(dead, year, season)


## When [param dead] led a sect, its successor (Inheritance.sect_successor) becomes the leader. Returns the new
## leader's id, or "".
func _succeed_leader(dead: Dictionary, living_list: Variant = null, inh_idx: Variant = null) -> String:
	return Inheritance.settle_sect_leader(_gd, _db, dead, living_list, inh_idx)


## New cultivators (canh-gioi.md rule 12; Living World Tick rule 5 & Formulas D; Sects F21): each season the world
## replaces that season's dead back up to max(world_cultivators, world_cultivators_min). Parent births roll their root
## from the parent's province and join the parent's sect only if they pass its outer admission test; failing births,
## loose-parent births, and random newcomers enter the seasonal pool and are allocated across active sects by Formulas D
## claims and Sects F21 admission/scoring.
func _intake(rng: RandomNumberGenerator, cultivators: int, place_region: Dictionary = {}, heads_by_region: Dictionary = {}, nonplayer_heads_by_region: Dictionary = {}, region_pop_count: Dictionary = {}, sect_realm_counts: Dictionary = {}, living_opt: Array = [], prebuilt_fam: Dictionary = {}) -> Array:
	var people: Dictionary = _gd.world_gen().people
	var n: int = maxi(maxi(int(people.world_cultivators), int(people.world_cultivators_min)) - cultivators, 0)
	if n <= 0:
		return []
	var track_counts: bool = not place_region.is_empty()
	var skip_pow: bool = ratings != null and ratings.enabled()
	var share: float = float(Families.cfg(_gd).get("birth_share", 0.0))
	var idx: Dictionary = {}
	if share > 0.0:
		if not prebuilt_fam.is_empty():
			idx = Families.index_from_prebuilt(prebuilt_fam.kids, prebuilt_fam.eligible, float(prebuilt_fam.min_age), int(prebuilt_fam.cap))
		else:
			var fam_src: Array = living_opt
			if not fam_src.is_empty() and _tick_player_id != "":
				var pr_f: Dictionary = _db.get_record("people", _tick_player_id)
				if str(pr_f.get("parent_id", "")) != "":
					fam_src = []
			idx = Families.index_star(_gd, _db, 16.0, fam_src)
	var settled_info: Dictionary = _settled_places()
	var settled: Array = settled_info.places
	var settled_cum: PackedFloat64Array = settled_info.cum
	var settled_tot: float = float(settled_info.total)
	var master_cache: Dictionary = {}
	var pool: Array = []
	var all_born: Array = []
	for i in n:
		var parent: Dictionary = {}
		if not idx.is_empty() and rng.randf() < share:   # Living World Tick rule 5, Births (user, 2026-11-21)
			parent = Families.pick_parent(_gd, idx, "*", 16.0, "birth:%d:%d" % [Ties.now(_db), i])
		if not parent.is_empty():
			var bp_id: String = str(parent.get("location_id", ""))
			var parent_place: Dictionary = _db.get_record("places", bp_id) if bp_id != "" else {}
			var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, parent_place))
			var psect: Dictionary = _db.get_record("sects", str(parent.get("sect_id", ""))) if str(parent.get("sect_id", "")) != "" else {}
			if not psect.is_empty() and str(psect.get("status", "active")) != "active":
				psect = {}
			if not psect.is_empty() and SectAdmission.admits_outer(_gd, psect, lc):
				# Parent's active sect admits child directly: single-pass build with final sect_id and master_id.
				var mid_p: String = SectEconomy.pick_master(_gd, _db, psect, 0, rng, master_cache)
				var opts_p := {
					"realm_index": 0, "stage": 0, "age": 16.0,
					"sect_id": str(psect.id), "sect_rank": "ngoai_mon",
					"location_id": str(psect.hq_place_id), "birthplace": bp_id,
					"linh_can": lc, "take_linh_can": true, "skip_power": skip_pow,
					"master_id": mid_p,
					"parent_traits": [parent.get("npc_traits", {})],
				}
				var pid_p: String = _builds.create_person(rng, opts_p)
				psect.members.append(pid_p)
				var rec_p: Dictionary = _db.get_record("people", pid_p)
				Families.link(_gd, _db, rec_p, parent, Ties.now(_db), false, idx)
				all_born.append(rec_p)
			else:
				# Pre-stub candidate (npc-builds.md Rule 8): resolve sect admission before single create_person().
				var tp_p: Dictionary = CharacterFactory.roll_thien_phu(_gd, rng)
				pool.append({
					"id": "stub_%06d" % i,
					"birthplace": bp_id,
					"location_id": bp_id,
					"linh_can": lc,
					"thien_phu": tp_p,
					"parent_id": str(parent.get("id", "")),
					"parent_rec": parent,
				})
		else:
			var bp_rec: Dictionary = _weighted_place_cum(rng, settled, settled_cum, settled_tot)
			var bp_id: String = str(bp_rec.get("id", ""))
			var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, bp_rec))
			var tp_r: Dictionary = CharacterFactory.roll_thien_phu(_gd, rng)
			pool.append({
				"id": "stub_%06d" % i,
				"birthplace": bp_id,
				"location_id": bp_id,
				"linh_can": lc,
				"thien_phu": tp_r,
				"parent_id": "",
				"parent_rec": {},
			})
	if not pool.is_empty():
		var active_sects: Array = []
		for s in _db.all("sects"):
			if str(s.get("status", "active")) == "active":
				active_sects.append(s)
		if not active_sects.is_empty():
			var sects_in_order: Array = active_sects
			sects_in_order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				var ga: int = 0 if str(a.get("kind", "")) == "great" else 1
				var gb: int = 0 if str(b.get("kind", "")) == "great" else 1
				if ga != gb:
					return ga < gb
				return str(a.id) < str(b.id))
			var claims: Dictionary = {}
			var has_inv: bool = false
			for s in sects_in_order:
				if s.has("invested"):
					has_inv = true
					break
			if has_inv:
				var living_count: Dictionary = {}
				if track_counts:
					for sid_k in sect_realm_counts:
						var sc_a: Array = sect_realm_counts[sid_k]
						living_count[sid_k] = int(sc_a[0]) + int(sc_a[1]) + int(sc_a[2]) + int(sc_a[3]) + int(sc_a[4])
					for rec_b in all_born:
						var bsid: String = str(rec_b.get("sect_id", ""))
						if bsid != "":
							living_count[bsid] = int(living_count.get(bsid, 0)) + 1
				else:
					for p in _db.living_raw():
						if bool(p.get("alive", false)) and not bool(p.get("is_beast", false)):
							var sid: String = str(p.get("sect_id", ""))
							if sid != "":
								living_count[sid] = int(living_count.get(sid, 0)) + 1
				var demands: Dictionary = {}
				for s in sects_in_order:
					var sid: String = str(s.id)
					var st: String = str(s.get("state", "steady"))
					if st == "strained" or st == "collapsing":
						demands[sid] = 0
					else:
						demands[sid] = SectEconomy.intake(_gd, _db, s, int(living_count.get(sid, 0)))
				claims = allocate_claims(sects_in_order, demands, pool.size())
			else:
				# Legacy non-continent WorldGenerator worlds lack invested tracks; preserve compatible intake share.
				var share_sect: float = float(ProgressionEdges.config(_gd).npc.get("intake_sect_share", 0.9))
				var target_total: int = clampi(int(round(float(pool.size()) * share_sect)), 0, pool.size())
				var demands: Dictionary = {}
				for s in sects_in_order:
					demands[str(s.id)] = maxi(target_total, 1)
				claims = allocate_claims(sects_in_order, demands, target_total)
			# Pre-resolve per-candidate birthplace & kin sects and per-sect HQ provinces once (zero DB lookups inside fill_claims)
			var cand_bp := {}
			var cand_kin := {}
			for cp in pool:
				var cpid: String = str(cp.id)
				var bp_id_c: String = str(cp.get("birthplace", cp.get("location_id", "")))
				if bp_id_c != "":
					var bp_r: Dictionary = _db.get_record("places", bp_id_c)
					if not bp_r.is_empty():
						cand_bp[cpid] = bp_r
				var par_id_c: String = str(cp.get("parent_id", ""))
				if par_id_c != "":
					var par_r: Dictionary = _db.get_record("people", par_id_c)
					if not par_r.is_empty():
						var ps1: String = str(par_r.get("sect_id", "")) if bool(par_r.get("alive", false)) else ""
						var ps2: String = ""
						var gp_id_c: String = str(par_r.get("parent_id", ""))
						if gp_id_c != "":
							var gp_r: Dictionary = _db.get_record("people", gp_id_c)
							if not gp_r.is_empty() and bool(gp_r.get("alive", false)):
								ps2 = str(gp_r.get("sect_id", ""))
						if ps1 != "" or ps2 != "":
							cand_kin[cpid] = [ps1, ps2]
			var sect_hq_prov := {}
			var sect_reg_set := {}
			for s in sects_in_order:
				var sid_s: String = str(s.id)
				if str(s.get("kind", "")) == "great":
					var rset := {}
					for r_id in Array(s.get("regions", [])):
						rset[str(r_id)] = true
					sect_reg_set[sid_s] = rset
				else:
					var hq_id_s: String = str(s.get("hq_place_id", ""))
					var hq_r: Dictionary = _db.get_record("places", hq_id_s) if hq_id_s != "" else {}
					sect_hq_prov[sid_s] = str(hq_r.get("province_id", "")) if not hq_r.is_empty() else ""
			var home_fn := func(sect: Dictionary, person: Dictionary) -> bool:
				var bp_v: Variant = cand_bp.get(str(person.id))
				if bp_v == null:
					return false
				var bp: Dictionary = bp_v as Dictionary
				var sid: String = str(sect.id)
				if str(sect.get("kind", "")) == "great":
					return str(bp.get("territory", "")) == sid or (sect_reg_set[sid] as Dictionary).has(str(bp.get("region_id", "")))
				if str(bp.get("holder", "")) == sid or str(bp.get("sect_id", "")) == sid or str(bp.get("territory", "")) == sid:
					return true
				var hq_prov: String = str(sect_hq_prov.get(sid, ""))
				if hq_prov != "":
					return str(bp.get("province_id", "")) == hq_prov
				var lord_id: String = str(sect.get("lord_id", ""))
				if lord_id != "" and str(bp.get("territory", "")) == lord_id and str(bp.get("region_id", "")) == str(sect.get("region_id", "")):
					return true
				var s_reg: String = str(sect.get("region_id", ""))
				return s_reg != "" and str(bp.get("region_id", "")) == s_reg
			var kin_fn := func(sect: Dictionary, person: Dictionary) -> bool:
				var kv: Variant = cand_kin.get(str(person.id))
				if kv == null:
					return false
				var sid: String = str(sect.id)
				var ka: Array = kv as Array
				return ka[0] == sid or ka[1] == sid
			var res: Dictionary = SectAdmission.fill_claims(_gd, sects_in_order, claims, pool, home_fn, kin_fn)
			for s in sects_in_order:
				var sid: String = str(s.id)
				for stub in res.admitted.get(sid, []):
					var mid: String = SectEconomy.pick_master(_gd, _db, s, 0, rng, master_cache)
					var opts_a := {
						"realm_index": 0, "stage": 0, "age": 16.0,
						"sect_id": sid, "sect_rank": "ngoai_mon",
						"location_id": str(s.get("hq_place_id", "")),
						"birthplace": str(stub.birthplace),
						"linh_can": stub.linh_can, "take_linh_can": true, "skip_power": skip_pow,
						"thien_phu": stub.thien_phu,
						"master_id": mid,
					}
					var par_rec: Dictionary = stub.parent_rec as Dictionary
					if not par_rec.is_empty():
						opts_a["parent_traits"] = [par_rec.get("npc_traits", {})]
					var pid_a: String = _builds.create_person(rng, opts_a)
					s.members.append(pid_a)
					var rec_a: Dictionary = _db.get_record("people", pid_a)
					if not par_rec.is_empty():
						Families.link(_gd, _db, rec_a, par_rec, Ties.now(_db), false, idx)
					all_born.append(rec_a)
			for stub in res.loose:
				var opts_l := {
					"realm_index": 0, "stage": 0, "age": 16.0,
					"sect_id": "", "sect_rank": "",
					"location_id": str(stub.location_id),
					"birthplace": str(stub.birthplace),
					"linh_can": stub.linh_can, "take_linh_can": true, "skip_power": skip_pow,
					"thien_phu": stub.thien_phu,
				}
				var par_rec_l: Dictionary = stub.parent_rec as Dictionary
				if not par_rec_l.is_empty():
					opts_l["parent_traits"] = [par_rec_l.get("npc_traits", {})]
				var pid_l: String = _builds.create_person(rng, opts_l)
				var rec_l: Dictionary = _db.get_record("people", pid_l)
				if not par_rec_l.is_empty():
					Families.link(_gd, _db, rec_l, par_rec_l, Ties.now(_db), false, idx)
				all_born.append(rec_l)
		else:
			for stub in pool:
				var opts_f := {
					"realm_index": 0, "stage": 0, "age": 16.0,
					"sect_id": "", "sect_rank": "",
					"location_id": str(stub.location_id),
					"birthplace": str(stub.birthplace),
					"linh_can": stub.linh_can, "take_linh_can": true, "skip_power": skip_pow,
					"thien_phu": stub.thien_phu,
				}
				var par_rec_f: Dictionary = stub.parent_rec as Dictionary
				if not par_rec_f.is_empty():
					opts_f["parent_traits"] = [par_rec_f.get("npc_traits", {})]
				var pid_f: String = _builds.create_person(rng, opts_f)
				var rec_f: Dictionary = _db.get_record("people", pid_f)
				if not par_rec_f.is_empty():
					Families.link(_gd, _db, rec_f, par_rec_f, Ties.now(_db), false, idx)
				all_born.append(rec_f)
	if track_counts:
		for rec_b in all_born:
			var brl: int = clampi(int(rec_b.get("realm_index", 0)), 0, 4)
			var brid: String = str(place_region.get(str(rec_b.get("location_id", "")), ""))
			if brid != "":
				var bhr: Variant = heads_by_region.get(brid)
				if bhr == null:
					bhr = [0, 0, 0, 0, 0]
					heads_by_region[brid] = bhr
				(bhr as Array)[brl] = int((bhr as Array)[brl]) + 1
				var bnhr: Variant = nonplayer_heads_by_region.get(brid)
				if bnhr == null:
					bnhr = [0, 0, 0, 0, 0]
					nonplayer_heads_by_region[brid] = bnhr
				(bnhr as Array)[brl] = int((bnhr as Array)[brl]) + 1
				region_pop_count[brid] = int(region_pop_count.get(brid, 0)) + 1
			var bsid: String = str(rec_b.get("sect_id", ""))
			if bsid != "":
				var bsc: Variant = sect_realm_counts.get(bsid)
				if bsc == null:
					bsc = [0, 0, 0, 0, 0]
					sect_realm_counts[bsid] = bsc
				(bsc as Array)[brl] = int((bsc as Array)[brl]) + 1
	return all_born


## Living World Tick Formulas D: splits [param pool_size] across [param sects] given per-sect demands
## `{sect_id: d_s}` via largest remainder (ties to lower `str(sect.id)`). Returns `{sect_id: claim_s}`.
static func allocate_claims(sects: Array, demands: Dictionary, pool_size: int) -> Dictionary:
	var claims: Dictionary = {}
	var total_d: int = 0
	for s in sects:
		var sid: String = str(s.id)
		var d_s: int = maxi(0, int(demands.get(sid, 0)))
		claims[sid] = 0
		total_d += d_s
	if pool_size <= 0 or total_d <= 0:
		return claims
	if total_d <= pool_size:
		for s in sects:
			var sid: String = str(s.id)
			claims[sid] = maxi(0, int(demands.get(sid, 0)))
		return claims
	var rems: Array = []
	var used: int = 0
	for s in sects:
		var sid: String = str(s.id)
		var d_s: int = maxi(0, int(demands.get(sid, 0)))
		var exact: float = float(pool_size) * float(d_s) / float(total_d)
		var fl: int = int(floor(exact))
		claims[sid] = fl
		used += fl
		rems.append({"id": sid, "rem": exact - float(fl)})
	rems.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: float = float(a.rem)
		var rb: float = float(b.rem)
		if not is_equal_approx(ra, rb):
			return ra > rb
		return str(a.id) < str(b.id))
	var left: int = pool_size - used
	for k in mini(left, rems.size()):
		var sid: String = str(rems[k].id)
		claims[sid] = int(claims[sid]) + 1
	return claims


## One new Qi Refining cultivator, age 16. When [param parent] is non-empty, rolls the child's root from the parent's
## location province and joins the parent's active sect only if the root passes outer admission (sects.md F21); else
## starts loose at the parent's location.
func new_cultivator(rng: RandomNumberGenerator, parent: Dictionary = {}, idx: Dictionary = {}) -> void:
	if not parent.is_empty():
		_birth_to_parent(rng, parent, idx)
		return
	var settled_info: Dictionary = _settled_places()
	var bp_rec: Dictionary = _weighted_place(rng, settled_info.places, settled_info.weights)
	var bp_id: String = str(bp_rec.get("id", ""))
	var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, bp_rec))
	var npc: Dictionary = ProgressionEdges.config(_gd).npc
	var opts := {"realm_index": 0, "stage": 0, "age": 16.0, "location_id": bp_id, "birthplace": bp_id, "linh_can": lc}
	var sects: Array = _db.all("sects").filter(func(s): return str(s.get("status", "active")) == "active")
	var sect: Dictionary = {}
	if not sects.is_empty() and rng.randf() < float(npc.intake_sect_share):
		var cand: Dictionary = _intake_sect(rng, sects)
		if not cand.is_empty() and SectAdmission.admits_outer(_gd, cand, lc):
			sect = cand
			opts["sect_id"] = str(sect.id)
			opts["location_id"] = str(sect.hq_place_id)
			opts["sect_rank"] = "ngoai_mon"
			opts["master_id"] = SectEconomy.pick_master(_gd, _db, sect, 0, rng)
	var pid: String = _builds.create_person(rng, opts)
	if not sect.is_empty():
		sect.members.append(pid)


# Spawns a child born to [param parent] at age 16 Qi Refining with root rolled from the parent's location province.
# Joins the parent's active sect at ngoai_mon iff the root passes SectAdmission.admits_outer; else stays loose.
func _birth_to_parent(rng: RandomNumberGenerator, parent: Dictionary, idx: Dictionary, master_cache: Variant = null, defer_pool_tp: bool = false) -> Dictionary:
	var bp_id: String = str(parent.get("location_id", ""))
	var parent_place: Dictionary = _db.get_record("places", bp_id) if bp_id != "" else {}
	var lc: LinhCan = LinhCan.roll(_gd, rng, LinhCan.province_land(_gd, parent_place))
	var opts := {
		"realm_index": 0, "stage": 0, "age": 16.0,
		"location_id": bp_id, "birthplace": bp_id, "linh_can": lc,
		"parent_traits": [parent.get("npc_traits", {})],
	}
	var psect: Dictionary = _db.get_record("sects", str(parent.get("sect_id", ""))) if str(parent.get("sect_id", "")) != "" else {}
	if not psect.is_empty() and str(psect.get("status", "active")) != "active":
		psect = {}
	var joined: Dictionary = {}
	if not psect.is_empty() and SectAdmission.admits_outer(_gd, psect, lc):
		joined = psect
		opts["sect_id"] = str(psect.id)
		opts["sect_rank"] = "ngoai_mon"
		opts["location_id"] = str(psect.hq_place_id)
		opts["master_id"] = SectEconomy.pick_master(_gd, _db, psect, 0, rng, master_cache)
	else:
		opts["sect_id"] = ""
		opts["sect_rank"] = ""
		if defer_pool_tp:
			opts["defer_traits_and_power"] = true
	var pid: String = _builds.create_person(rng, opts)
	if not joined.is_empty():
		joined.members.append(pid)
	var rec: Dictionary = _db.get_record("people", pid)
	Families.link(_gd, _db, rec, parent, Ties.now(_db), false, idx)
	return rec


func _settled_places() -> Dictionary:
	var db_id: int = _db.get_instance_id()
	var n_pl: int = _db.count("places")
	var hit: Variant = _settled_cache.get(db_id)
	if hit is Array and int((hit as Array)[0]) == n_pl:
		return (hit as Array)[1] as Dictionary
	var cont_cfg: Dictionary = _gd.world_gen().get("continent", {})
	var settled_kinds: Array = Array(cont_cfg.get("settled_kinds", []))
	var settle_w_cfg: Dictionary = Dictionary(cont_cfg.get("settle_weight", {}))
	var places: Array = []
	for p in _db.all("places"):
		if str(p.get("kind", "")) in settled_kinds and not bool(p.get("hidden", false)):
			places.append(p)
	if places.is_empty():
		places = _db.all("places").duplicate()
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("continent_id", 0))
		var cb: int = int(b.get("continent_id", 0))
		if ca != cb:
			return ca < cb
		return str(a.id) < str(b.id))
	var weights: Array = []
	var cum := PackedFloat64Array()
	cum.resize(places.size())
	var total: float = 0.0
	for i in places.size():
		var wv: float = maxf(float(settle_w_cfg.get(str(places[i].get("kind", "")), 1.0)), 0.0)
		weights.append(wv)
		total += wv
		cum[i] = total
	var out := {"places": places, "weights": weights, "cum": cum, "total": total}
	_settled_cache[db_id] = [n_pl, out]
	return out


static func _weighted_place_cum(rng: RandomNumberGenerator, places: Array, cum: PackedFloat64Array, total: float) -> Dictionary:
	var n: int = places.size()
	if n == 0:
		return {}
	if total <= 0.0:
		return places[rng.randi_range(0, n - 1)]
	var target: float = rng.randf() * total
	var lo: int = 0
	var hi: int = n - 1
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if cum[mid] > target:
			hi = mid
		else:
			lo = mid + 1
	return places[lo]


static func _weighted_place(rng: RandomNumberGenerator, places: Array, weights: Array) -> Dictionary:
	if places.is_empty():
		return {}
	var total: float = 0.0
	for w in weights:
		total += maxf(float(w), 0.0)
	if total <= 0.0:
		return places[rng.randi_range(0, places.size() - 1)]
	var x: float = rng.randf() * total
	for i in places.size():
		x -= maxf(float(weights[i]), 0.0)
		if x < 0.0:
			return places[i]
	return places[-1]


# Sects F21 `home`: birthplace in a great sect's territory/regions, or a minor sect's seat province / held sites.
func _is_home_ground(sect: Dictionary, person: Dictionary) -> bool:
	var bp_id: String = str(person.get("birthplace", person.get("location_id", "")))
	if bp_id == "":
		return false
	var bp: Dictionary = _db.get_record("places", bp_id)
	if bp.is_empty():
		return false
	var sid: String = str(sect.id)
	if str(sect.get("kind", "")) == "great":
		return str(bp.get("territory", "")) == sid or Array(sect.get("regions", [])).has(str(bp.get("region_id", "")))
	if str(bp.get("holder", "")) == sid or str(bp.get("sect_id", "")) == sid or str(bp.get("territory", "")) == sid:
		return true
	var hq: Dictionary = _db.get_record("places", str(sect.get("hq_place_id", "")))
	var hq_prov: String = str(hq.get("province_id", "")) if not hq.is_empty() else ""
	if hq_prov != "":
		return str(bp.get("province_id", "")) == hq_prov
	var lord_id: String = str(sect.get("lord_id", ""))
	if lord_id != "" and str(bp.get("territory", "")) == lord_id and str(bp.get("region_id", "")) == str(sect.get("region_id", "")):
		return true
	return str(sect.get("region_id", "")) != "" and str(bp.get("region_id", "")) == str(sect.get("region_id", ""))


# Sects F21 `kin`: true when a parent or grandparent in WorldDB is a living member of [param sect].
func _is_sect_kin(sect: Dictionary, person: Dictionary) -> bool:
	var sid: String = str(sect.id)
	var par_id: String = str(person.get("parent_id", ""))
	if par_id == "":
		return false
	var par: Dictionary = _db.get_record("people", par_id)
	if par.is_empty():
		return false
	if bool(par.get("alive", false)) and str(par.get("sect_id", "")) == sid:
		return true
	var gp_id: String = str(par.get("parent_id", ""))
	if gp_id == "":
		return false
	var gp: Dictionary = _db.get_record("people", gp_id)
	return not gp.is_empty() and bool(gp.get("alive", false)) and str(gp.get("sect_id", "")) == sid


# Sects F17: the sect a new cultivator joins, weighted by each sect's intake this season (a sect at or over its target
# takes none); any sect when none has room (as before the economy).
func _intake_sect(rng: RandomNumberGenerator, sects: Array) -> Dictionary:
	if not sects.any(func(s): return s.has("invested")):
		return RngUtils.pick(rng, sects)
	var counts := {}
	for p in _db.living():
		if bool(p.get("alive", false)) and str(p.get("sect_id", "")) != "":
			counts[str(p.sect_id)] = int(counts.get(str(p.sect_id), 0)) + 1
	var w: Array = []
	for s in sects:
		var k: int = SectEconomy.intake(_gd, _db, s, int(counts.get(str(s.id), 0)))
		if k > 0:
			w.append({"id": str(s.id), "weight": float(k)})
	if w.is_empty():
		return RngUtils.pick(rng, sects)
	return _db.get_record("sects", str(RngUtils.weighted_pick(rng, w).id))


func _log(year: int, season: int, type: String, texts: Dictionary, refs: Dictionary) -> String:
	var text: String = str(texts.get(type, type))
	var people: Array = []
	var places: Array = []
	var text_params: Dictionary = {"year": year, "season": season}
	for key in refs.keys():
		var raw_v: Variant = refs[key]
		if raw_v is int or raw_v is float or raw_v is bool:
			text_params[key] = raw_v
			continue
		var v: String = str(raw_v)
		text_params[key] = v
		var tname: String = _db.table_of(v)
		var rec: Dictionary = {} if tname == "" else _db.get_record(tname, v)
		var disp: String = str(rec.get("name", v)) if not rec.is_empty() else v
		text = text.replace("{%s}" % key, disp)
		if not rec.is_empty() and disp != v:
			text_params["%s_name" % str(key)] = disp
		if tname == "people":
			if not people.has(v):
				people.append(v)
		elif tname == "places":
			places.append(v)
	var is_news: bool = _is_newsworthy(type, people, refs)
	var text_key: String = "history." + type
	var eid: String = _db.log_event(year, season, type, text, people, places, [], {
		"refs": refs,
		"news": is_news,
		"text_key": text_key,
		"text_params": text_params,
	})
	var ev_rec: Dictionary = _db.get_record("events", eid)
	if not ev_rec.is_empty():
		ev_rec["text_key"] = text_key
		ev_rec["text_params"] = text_params.duplicate(true)
	return eid


## Living World Tick Rule 12: determines whether a tick event reaches the player as tin đồn (`news: true`).
func _is_newsworthy(type: String, people: Array, refs: Dictionary) -> bool:
	for pid in people:
		var spid: String = str(pid)
		if spid == "":
			continue
		if spid == _tick_player_id or _tick_met_set.has(spid):
			return true
		var rec: Dictionary = _db.get_record("people", spid)
		if rec.is_empty():
			continue
		if bool(rec.get("met_player", false)) or int(rec.get("attitude", 0)) != 0:
			return true
	match type:
		"tick_breakthrough":
			var p: Dictionary = _db.get_record("people", str(refs.get("a", "")))
			return int(p.get("realm_index", 0)) >= 3 or str(p.get("cast_key", "")) != ""
		"tick_death", "tick_duel_kill":
			var vid: String = str(refs.get("b", refs.get("a", "")))
			var p: Dictionary = _db.get_record("people", vid)
			if p.is_empty():
				return false
			if int(p.get("realm_index", 0)) >= 2 or str(p.get("cast_key", "")) != "":
				return true
			var sid: String = str(p.get("sect_id", ""))
			if sid != "":
				var s: Dictionary = _db.get_record("sects", sid)
				if str(s.get("leader_id", "")) == vid:
					return true
			return false
		"tick_succession":
			var succ: Dictionary = _db.get_record("people", str(refs.get("a", "")))
			var sid: String = str(succ.get("sect_id", ""))
			var s: Dictionary = _db.get_record("sects", sid) if sid != "" else {}
			return str(s.get("kind", "")) == "great"
		"tick_duel":
			for k in ["a", "b"]:
				var p: Dictionary = _db.get_record("people", str(refs.get(k, "")))
				if int(p.get("realm_index", 0)) >= 3 or str(p.get("cast_key", "")) != "":
					return true
			return false
	return false


const _STUB_KEEP_KEYS: PackedStringArray = [
	"id", "name", "alive", "gender", "is_beast", "nickname", "species", "family_id",
	"realm_index", "stage", "sect_id", "sect_rank", "age", "born_year", "birthplace",
	"death_year", "died_year", "death_season", "died_season", "death_cause",
	"killer_id", "killer", "heir_id", "heir", "location_id", "death_place_id",
	"created_by", "parent_id", "master_id",
	"breakthrough_ages", "hoa_than_root_tier", "ever_joined_sect", "player_milestones",
]


func _get_s11_protected_entities(player_id: String, s11_ctx: Dictionary) -> Dictionary:
	if s11_ctx.has("protected_entities"):
		return s11_ctx["protected_entities"] as Dictionary
	var pe: Dictionary = _collect_protected_entities(player_id)
	s11_ctx["protected_entities"] = pe
	return pe


static func _has_durable_milestones(p: Dictionary) -> bool:
	var pm: Variant = p.get("player_milestones", null)
	if pm is Dictionary and not (pm as Dictionary).is_empty():
		return true
	var ba: Variant = p.get("breakthrough_ages", null)
	if ba is Dictionary and not (ba as Dictionary).is_empty():
		return true
	if int(p.get("hoa_than_root_tier", 0)) > 0:
		return true
	if bool(p.get("ever_joined_sect", false)):
		return true
	return false


func _has_chronicle_or_biography_event(pid: String, player_id: String) -> bool:
	if not _db.has_events(pid):
		return false
	for ev in _db.events_of(pid):
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "chronicle" or ev_type == "hidden" or ev_type == "biography":
			return true
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v as Dictionary if data_v is Dictionary else {}
		if _is_truthy(data.get("chronicle", false)) or _is_truthy(data.get("authored", false)) \
				or _is_truthy(data.get("secret", false)) or _is_truthy(data.get("biography", false)) \
				or data.has("tier") or data.has("id"):
			return true
		if player_id != "":
			var ev_people: Variant = ev.get("people", null)
			if ev_people is Array and (ev_people as Array).has(player_id):
				return true
	return false


## S11 Spring-only dead-stranger compaction (ADR-0014 / living-world-tick.md Rule 19, AC-LW-37 & AC-LW-39):
## reduces non-protected people dead strictly more than [param retain_full_years] (`year - death_year > retain_full_years`)
## to minimal stubs (`compacted: true`), stripping heavy build payloads (`tree_nodes`, `techniques`, `skills`, `diagram`,
## `equipped`, `equip_slots`, `aux_tech`, `npc_traits`, `linh_can`, etc.) and dropping ratings.
## Strictly honors every Rule 19 exemption: fixed cast (`cast_key`/`fixed`), player/prior lives, `met_list`/known people,
## `past_ties`, chronicle/biography event refs, open quests/stories, held flags, active `ties` endpoints, and `#32` milestones.
func _compact_dead_strangers(year: int, player_id: String, retain_full_years: int, s11_ctx: Dictionary = {}) -> int:
	if retain_full_years <= 0:
		return 0
	_db.ensure_dead_index()
	if _db._dead_uncompacted.is_empty():
		return 0
	var people_tbl: Dictionary = _db._tables.people
	var candidates: Array = []
	var stale_dead: Array = []
	var prior_player_recs: Array = []
	for raw_pid in _db._dead_uncompacted:
		var rec_v: Variant = people_tbl.get(raw_pid, null)
		if not (rec_v is Dictionary):
			stale_dead.append(raw_pid)
			continue
		var p: Dictionary = rec_v as Dictionary
		if bool(p.get("alive", true)) or bool(p.get("compacted", false)) or bool(p.get("is_player", false)):
			stale_dead.append(raw_pid)
			continue
		if bool(p.get("prior_player", false)) or bool(p.get("prior_life", false)) or bool(p.get("was_player", false)):
			prior_player_recs.append(p)
			continue
		var dy_v: Variant = p.get("death_year", p.get("died_year", null))
		if dy_v == null or not (dy_v is int or dy_v is float):
			continue
		if year - int(dy_v) <= retain_full_years:
			continue
		# Fast header exemptions (Rule 19): fixed cast, prior life, known by player, #32 milestones.
		if str(p.get("cast_key", "")) != "" or bool(p.get("fixed", false)) \
				or str(p.get("created_by", "")) in ["cast", "history"]:
			continue
		if bool(p.get("met_player", false)) or int(p.get("attitude", 0)) != 0:
			continue
		if _has_durable_milestones(p):
			continue
		candidates.append(p)
	for sp in stale_dead:
		_db._dead_uncompacted.erase(sp)
	if candidates.is_empty():
		return 0

	var protected_entities: Dictionary = _get_s11_protected_entities(player_id, s11_ctx)
	for pl_id in _db._dead_players:
		var spl: String = str(pl_id)
		protected_entities[spl] = true
		var prec_v: Variant = people_tbl.get(spl, null)
		if prec_v is Dictionary:
			var ml_v: Variant = (prec_v as Dictionary).get("met_list", null)
			if ml_v is Array:
				for mid in ml_v as Array:
					var sm: String = str(mid)
					if sm != "":
						protected_entities[sm] = true
	for pp in prior_player_recs:
		var ppid: String = str((pp as Dictionary).get("id", ""))
		if ppid != "":
			protected_entities[ppid] = true
		var pml_v: Variant = (pp as Dictionary).get("met_list", null)
		if pml_v is Array:
			for mid in pml_v as Array:
				var sm: String = str(mid)
				if sm != "":
					protected_entities[sm] = true
	var db_id_c: int = _db.get_instance_id()
	var pcache_v: Variant = BuildGenerator._power_cache_by_db.get(db_id_c)
	var pcache: Dictionary = pcache_v as Dictionary if pcache_v is Dictionary else {}
	var neff_v: Variant = TalentPlace._n_eff_cache.get(db_id_c)
	var neff_cache: Dictionary = neff_v as Dictionary if neff_v is Dictionary else {}
	var mtags_v: Variant = MarketEval._npc_tags_by_db.get(db_id_c)
	var mtags_cache: Dictionary = mtags_v as Dictionary if mtags_v is Dictionary else {}
	var mbase_v: Variant = MarketEval._base_assign_by_db.get(db_id_c)
	var mbase_cache: Dictionary = mbase_v as Dictionary if mbase_v is Dictionary else {}
	var compacted: int = 0
	for p in candidates:
		var pid: String = str(p.get("id", ""))
		if pid == "" or protected_entities.has(pid):
			continue
		if not _db.ties_of_any(pid).is_empty():
			continue
		if _has_chronicle_or_biography_event(pid, player_id):
			continue
		var stub: Dictionary = {"id": pid, "alive": false, "compacted": true}
		for k in _STUB_KEEP_KEYS:
			if p.has(k):
				stub[k] = p[k]
		stub["alive"] = false
		stub["compacted"] = true
		_db.put("people", stub)
		if _db.has_record("ratings", pid):
			_db.remove("ratings", pid)
		if not pcache.is_empty():
			pcache.erase(pid)
		if not neff_cache.is_empty():
			neff_cache.erase(pid)
		if not mtags_cache.is_empty():
			mtags_cache.erase(pid)
		if not mbase_cache.is_empty():
			mbase_cache.erase(pid)
		compacted += 1
	return compacted


## S11 Spring-only settled/cancelled auction pruning: removes historical `"settled"` / `"cancelled"`
## auction records strictly past the 8-season retention window (`abs_season > settled_season + 8`)
## unless any pending Claim Box bucket references the auction's venue or any of its lots' items.
func _prune_old_auctions(abs_season: int) -> int:
	if _db.count("auctions") == 0:
		return 0
	var claim_places: Dictionary = {}
	var claim_items: Dictionary = {}
	if not _db._ix_on and _db.count("items") > 0:
		_db.has_claim_items("__prune_probe__")
	if not _db._claim_by_person.is_empty():
		var prefix_len: int = _MarketAuctions.CLAIM_OWNER_PREFIX.length()
		for cpid_v in _db._claim_by_person:
			var buckets_v: Variant = _db._claim_by_person[cpid_v]
			if not (buckets_v is Dictionary):
				continue
			for owner_k_v in (buckets_v as Dictionary):
				var owner_k: String = str(owner_k_v)
				var last_col: int = owner_k.rfind(":")
				if last_col > prefix_len:
					var c_place: String = owner_k.substr(prefix_len, last_col - prefix_len)
					if c_place != "":
						claim_places[c_place] = true
				var owned_map: Variant = _db._owner_ix.get(owner_k)
				if owned_map is Dictionary:
					for ci_id in (owned_map as Dictionary):
						claim_items[str(ci_id)] = true
	var to_remove: Array[String] = []
	for raw_auc in _db.all("auctions"):
		if not (raw_auc is Dictionary):
			continue
		var auc: Dictionary = raw_auc as Dictionary
		var st: String = str(auc.get("status", ""))
		if st != "settled" and st != "cancelled":
			continue
		var ref_s: int = int(auc.get("settled_season", auc.get("fire_season", -1)))
		if ref_s < 0 or abs_season <= ref_s + 8:
			continue
		var aid: String = str(auc.get("id", ""))
		if aid == "":
			continue
		var pid_v: String = str(auc.get("place_id", ""))
		if pid_v != "" and claim_places.has(pid_v):
			continue
		var has_claimed_lot: bool = false
		if not claim_items.is_empty():
			var lots_v: Variant = auc.get("lots", null)
			if lots_v is Array:
				for raw_l in lots_v as Array:
					if raw_l is Dictionary:
						var lid: String = str((raw_l as Dictionary).get("item_id", ""))
						if lid != "" and claim_items.has(lid):
							has_claimed_lot = true
							break
		if has_claimed_lot:
			continue
		to_remove.append(aid)
	for aid in to_remove:
		_db.remove("auctions", aid)
	if not to_remove.is_empty():
		_MarketAuctions.evict_db_cache(_db.get_instance_id())
	return to_remove.size()


## S11 Spring-only log pruning (ADR-0014 / living-world-tick.md Rule 19):
## deletes non-news events strictly older than [param keep_years] (`event.year < year - keep_years`) via
## [method WorldDB.prune_events], preserving all Rule 19 exemptions: `news: true`, chronicles/hidden annals,
## player-referencing events, durable milestones, active tie-cause events, open quest/story/flag references,
## and events naming fixed-cast or player-known people.
func _prune_old_events(year: int, player_id: String, keep_years: int, s11_ctx: Dictionary = {}) -> int:
	if keep_years <= 0:
		return 0
	var cutoff_year: int = year - keep_years
	var all_events: Array = _db.all("events")
	if all_events.is_empty():
		return 0

	# Fast-path: check if ANY event is even eligible by age & non-news before building exemption sets.
	var candidates: Array = []
	for raw_ev in all_events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev
		if int(ev.get("year", year)) >= cutoff_year:
			continue
		var data_v: Variant = ev.get("data", null)
		var data: Dictionary = data_v if data_v is Dictionary else {}
		if _is_truthy(data.get("news", false)):
			continue
		if _is_protected_event_header(ev, data, player_id):
			continue
		candidates.append(ev)
	if candidates.is_empty():
		return 0

	# Build Rule 19 exemption sets only when there is actually something old to prune.
	var protected_events: Dictionary = _collect_tie_cause_events()
	var protected_entities: Dictionary = _get_s11_protected_entities(player_id, s11_ctx)
	var to_prune: Array = []
	for ev in candidates:
		var eid: String = str(ev.get("id", ""))
		if eid == "" or protected_events.has(eid):
			continue
		var exempt: bool = false
		var ev_people: Variant = ev.get("people", null)
		if ev_people is Array:
			for raw_pid in (ev_people as Array):
				var spid: String = str(raw_pid)
				if spid == "":
					continue
				if protected_entities.has(spid):
					exempt = true
					break
				var prec: Dictionary = _db.get_record("people", spid)
				if not prec.is_empty():
					if bool(prec.get("is_player", false)) or bool(prec.get("prior_player", false)) \
							or bool(prec.get("prior_life", false)) or bool(prec.get("was_player", false)) \
							or str(prec.get("cast_key", "")) != "" \
							or bool(prec.get("fixed", false)) \
							or bool(prec.get("met_player", false)) or int(prec.get("attitude", 0)) != 0:
						exempt = true
						break
		if not exempt:
			to_prune.append(eid)
	if to_prune.is_empty():
		return 0
	return _db.prune_events(to_prune)


static func _is_truthy(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v as bool
	if v is int:
		return (v as int) != 0
	if v is float:
		return (v as float) != 0.0
	if v is String:
		return not (v as String).is_empty()
	if v is Array:
		return not (v as Array).is_empty()
	if v is Dictionary:
		return not (v as Dictionary).is_empty()
	return true


static func _is_protected_event_header(ev: Dictionary, data: Dictionary, player_id: String) -> bool:
	var ev_type: String = str(ev.get("type", ""))
	# Chronicles, hidden annals, and authored history entries (Rule 13 & Rule 19).
	if ev_type == "chronicle" or ev_type == "hidden" or _is_truthy(data.get("chronicle", false)) \
			or _is_truthy(data.get("secret", false)) or data.has("tier") or data.has("id"):
		return true
	# Durable milestones (#32 / Rule 19) & The Way (#39) WorldDB facts/events (AC-DAO-14, AC-DAO-25).
	if _is_truthy(data.get("milestone", false)) or data.has("milestone_id") or _is_truthy(data.get("fact", false)) \
			or ev_type in ["realm_breakthrough", "tribulation", "codex_milestone", "sect_founded", "sect_fallen",
				"npc_dao_way", "dao_glimpse", "dao_capstone"]:
		return true
	# Any event referencing the player directly.
	if player_id != "":
		var ev_people: Variant = ev.get("people", null)
		if ev_people is Array and (ev_people as Array).has(player_id):
			return true
	return false


func _collect_tie_cause_events() -> Dictionary:
	var out: Dictionary = {}
	for raw_t in _db.all("ties"):
		if not (raw_t is Dictionary):
			continue
		var t: Dictionary = raw_t
		_mark_cause_event(out, t.get("soft", null))
		_mark_cause_event(out, t.get("debt", null))
		var feud_v: Variant = t.get("feud", null)
		if feud_v is Dictionary:
			for fk in (feud_v as Dictionary):
				_mark_cause_event(out, (feud_v as Dictionary)[fk])
		var hist_v: Variant = t.get("history", null)
		if hist_v is Array:
			for h in (hist_v as Array):
				_mark_cause_event(out, h)
	return out


static func _mark_cause_event(out: Dictionary, node: Variant) -> void:
	if not (node is Dictionary):
		return
	var d: Dictionary = node
	if d.has("event"):
		var ev_id: String = str(d.event)
		if ev_id != "":
			out[ev_id] = true
	if d.has("cause"):
		_mark_cause_event(out, d.cause)
	if d.has("death"):
		_mark_cause_event(out, d.death)
	if d.has("origin"):
		_mark_cause_event(out, d.origin)
	var dir_v: Variant = d.get("dir", null)
	if dir_v is Dictionary:
		for dk in (dir_v as Dictionary):
			_mark_cause_event(out, (dir_v as Dictionary)[dk])


func _collect_protected_entities(player_id: String) -> Dictionary:
	var out: Dictionary = {}
	if player_id != "":
		out[player_id] = true
	for mid in _tick_met_set:
		out[str(mid)] = true
	for pid in protected_person_ids:
		var spid: String = str(pid)
		if spid != "":
			out[spid] = true
	for pt in past_ties:
		_mark_past_tie_entity(out, pt)
	# World-table persisted prior lives / past_ties (Codex & Karmic Carryover #12 / Rule 19).
	var prior_ids_for_met: Dictionary = {}
	for wk in ["w_meta", "w_codex", "w_lives", "codex"]:
		var wrec: Dictionary = _db.get_record("world", wk)
		if wrec.is_empty():
			continue
		var ld_id: String = str(wrec.get("last_death_player_id", ""))
		if ld_id != "":
			out[ld_id] = true
			prior_ids_for_met[ld_id] = true
		for pk in ["prior_player_ids", "prior_lives", "lives"]:
			var pl_v: Variant = wrec.get(pk, null)
			if pl_v is Array:
				for entry in pl_v as Array:
					_mark_past_tie_entity(out, entry)
					_mark_past_tie_entity(prior_ids_for_met, entry)
		var pt_v: Variant = wrec.get("past_ties", null)
		if pt_v is Array:
			for entry in pt_v as Array:
				_mark_past_tie_entity(out, entry)
	if not prior_ids_for_met.is_empty():
		var ptbl: Dictionary = _db._tables.people
		for ppid in prior_ids_for_met:
			var prec_v: Variant = ptbl.get(ppid, null)
			if prec_v is Dictionary:
				var ml_v: Variant = (prec_v as Dictionary).get("met_list", null)
				if ml_v is Array:
					for mid in ml_v as Array:
						var sm: String = str(mid)
						if sm != "":
							out[sm] = true
	# Open quests (offerer, target, scopes).
	for raw_q in _db.all("quests"):
		if not (raw_q is Dictionary):
			continue
		var q: Dictionary = raw_q
		var st: String = str(q.get("status", ""))
		if st in ["completed", "failed", "expired", "abandoned", "cancelled"]:
			continue
		for fk in ["offerer_id", "target_id", "npc_id", "root_id"]:
			var fv: String = str(q.get(fk, ""))
			if fv != "":
				out[fv] = true
		var sc: Variant = q.get("scopes", null)
		if sc is Dictionary:
			for sk in (sc as Dictionary):
				var sv: String = str((sc as Dictionary)[sk])
				if sv != "":
					out[sv] = true
	# Active stories.
	for raw_st in _db.all("event_stories"):
		if not (raw_st is Dictionary):
			continue
		var srec: Dictionary = raw_st
		if str(srec.get("status", "")) != "active":
			continue
		var rid: String = str(srec.get("root_id", ""))
		if rid != "":
			out[rid] = true
		var sc: Variant = srec.get("scopes", null)
		if sc is Dictionary:
			for sk in (sc as Dictionary):
				var sv: String = str((sc as Dictionary)[sk])
				if sv != "":
					out[sv] = true
	# Held flags.
	for raw_fl in _db.all("event_flags"):
		if not (raw_fl is Dictionary):
			continue
		var sc_id: String = str((raw_fl as Dictionary).get("scope_id", ""))
		if sc_id != "" and sc_id != "world":
			out[sc_id] = true
	return out


static func _mark_past_tie_entity(out: Dictionary, entry: Variant) -> void:
	if entry == null:
		return
	if entry is String or entry is StringName:
		var s: String = str(entry)
		if s != "":
			out[s] = true
	elif entry is Dictionary:
		var d: Dictionary = entry as Dictionary
		for fk in ["id", "person_id", "npc_id", "other", "player_id", "other_id"]:
			var fv: String = str(d.get(fk, ""))
			if fv != "":
				out[fv] = true
