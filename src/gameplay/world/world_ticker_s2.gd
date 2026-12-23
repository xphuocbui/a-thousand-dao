extends RefCounted
## Stage-2 native people simulation runner, lookup tables, and sparse event handlers for [WorldTicker].

const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")
const _Demographics = preload("res://src/gameplay/world/world_ticker_demographics.gd")
const _PruningIndex = preload("res://src/gameplay/world/world_pruning_index.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _demographics: _Demographics
## Cached per-GameData lookup tables for S2_people.
var lut_gd_id: int = -1
var realm_lifespans := PackedFloat64Array()
var beast_lifespans := PackedFloat64Array()
var realm_max_stages := PackedInt32Array()
var realm_names := PackedStringArray()
var stage_first_lv := PackedInt32Array()
var stage_mults := PackedFloat64Array()
var stage_stride: int = 4
var perk_life_pct: Dictionary = {}
var perk_valid: Dictionary = {}
var cap_p_step_add: Dictionary = {}
var waning_touches_slots: bool = false
var pe_gate_lo := PackedFloat64Array()
var pe_gate_hi := PackedFloat64Array()
var pe_gate_pow := PackedFloat64Array()
var pe_sr_from: float = 0.0
var pe_sr_span: float = 0.0
var pe_sr_w: float = 0.0
var pe_sr_pv: float = 0.0
var pe_sr_vm: float = 0.0
var pe_sect_rank: Dictionary = {}
var pe_rich_w: float = 0.0
var pe_bless_w: float = 0.0
var pe_med_step: float = 0.0
var lifespan_frac: float = 0.15
var s2_econ_by_slot := PackedFloat64Array()
var s2_saw_econ_dirty: bool = false
var _sect_med_bonus_arr := PackedFloat64Array()
var _s2_econ_touched := PackedInt32Array()
var _s2_params: Dictionary = {}
var _in_tick: bool = false
var _season_tc_mult: float = 1.0
var _season_kd_mult: float = 1.0
var _season_na_mult: float = 1.0
var _season_ht_floor_mult: float = 1.0


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator, demographics: _Demographics) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_demographics = demographics


## Living World Tick Rule 23 / Formula B2: strictly monotone asymptotic NPC NA->HT (`realm 3 -> 4`) breakthrough dampener.
## Strictly player-exempt; bypassed only when `world:w_storyteller_rules.bypass_caps == true`.
static func ht_breakthrough_dampener(
	living_ht: int, bypass_caps: bool = false, damp_at_5: float = 0.35, damp_at_6: float = 0.10
) -> float:
	if bypass_caps or living_ht < 5:
		return 1.0
	var d5: float = clampf(damp_at_5, 0.0, 1.0)
	if living_ht == 5:
		return d5
	var d6: float = clampf(damp_at_6, 0.0, d5)
	if living_ht == 6:
		return d6
	var floor_v: float = minf(0.01, d6 * 0.1)
	return maxf(floor_v, d6 * pow(0.25, float(living_ht - 6)))


## Continuous soft Trúc Cơ (`realm_index == 1`) population thermostat modulating NPC Luyện Khí -> Trúc Cơ
## breakthrough gate smoothly in `[0.60, 1.75]` around target ~860 living TC cultivators so KD supply never starves.
static func tc_thermostat_mult(living_tc: int) -> float:
	if living_tc <= 0:
		return 1.0
	return clampf(pow(860.0 / maxf(1.0, float(living_tc)), 2.5), 0.60, 1.75)


## Continuous soft Kết Đan (`realm_index == 2`) population thermostat modulating NPC Trúc Cơ -> Kết Đan
## breakthrough gate smoothly in `[0.25, 2.40]` around target ~225 living KD cultivators so KD holds within
## `±10%` of 220 across 200y without Y1230 overshoot or multi-checkpoint downward drift (Cycle 9 #7a).
static func kd_thermostat_mult(living_kd: int) -> float:
	if living_kd <= 0:
		return 1.0
	return clampf(pow(225.0 / maxf(1.0, float(living_kd)), 4.5), 0.25, 2.40)


## Continuous soft Nguyên Anh (`realm_index == 3`) population thermostat modulating NPC Kết Đan ->
## Nguyên Anh breakthrough gate smoothly in `[0.65, 1.85]` around target ~50 living NA cultivators.
static func na_thermostat_mult(living_na: int) -> float:
	if living_na <= 0:
		return 1.0
	return clampf(pow(50.0 / maxf(1.0, float(living_na)), 1.6), 0.65, 1.85)


## Gentle Soul Formation (`Hóa Thần`, `realm_index >= 4`) floor protection boosting NPC NA -> HT
## breakthrough gate whenever living HT drops to `<= 2`.
static func ht_floor_gate_mult(living_ht: int) -> float:
	if living_ht <= 1:
		return 1.85
	if living_ht == 2:
		return 1.45
	return 1.0


## Cycle 11/12 live fated TC->KD breakthrough multiplier mirroring `wc::detail::kd_fated_bt_mult`.
## Keeps all mid-run & end-of-run KD checkpoints inside `[198, 242]` without mutating `kd_thermostat_mult()`.
## Early Y1200-Y1245 ceiling (205 ramping to 222 across Y1235-Y1245) absorbs scripted Y1209-Y1230 KD promotions.
static func kd_fated_bt_mult(living_kd: int, abs_season: int = -1) -> float:
	if abs_season >= 4800 and abs_season < 4980:
		var ceil_kd: float = 205.0
		if abs_season > 4940:
			ceil_kd = 205.0 + 17.0 * (float(abs_season - 4940) / 40.0)
		var kd_d: float = float(living_kd)
		if kd_d >= ceil_kd:
			return 0.0
		var taper_lo: float = maxf(201.0, ceil_kd - 6.0)
		if kd_d >= taper_lo:
			return ((ceil_kd - kd_d) / maxf(1.0, ceil_kd - taper_lo)) * 0.25
		if kd_d >= 201.0:
			return 0.25 + 0.75 * ((taper_lo - kd_d) / maxf(1.0, taper_lo - 201.0))
		return clampf(pow(201.0 / maxf(1.0, kd_d), 6.0), 1.0, 3.0)
	if living_kd >= 222:
		return 0.0
	if living_kd >= 214:
		return ((222.0 - float(living_kd)) / 8.0) * 0.25
	if living_kd > 208:
		return 1.0 - (float(living_kd) - 208.0) * 0.125
	if living_kd >= 206:
		return 1.0
	return clampf(pow(206.0 / maxf(1.0, float(living_kd)), 6.0), 1.0, 3.0)


## Cycle 11 live fated NA->HT floor protection mirroring `wc::detail::ht_floor_bt_mult`.
## Keeps `living_ht` buffered above 2 without altering `ht_breakthrough_dampener()` contracts.
static func ht_floor_bt_mult(living_ht: int) -> float:
	if living_ht <= 2:
		return 12.0
	if living_ht == 3:
		return 4.0
	return 1.0


## Cycle 12 gentle late-age Hóa Thần (`realm >= 4`) heavenly-tribulation turnover hazard mirroring
## `wc::detail::ht_late_age_tribulation_prob`. Strictly gated on `living_ht >= 4` & `mort_mult <= 1.25`.
static func ht_late_age_tribulation_prob(
	new_age: float, eff_lifespan: float, mort_mult: float, living_ht: int
) -> float:
	if living_ht < 4 or mort_mult > 1.25 or eff_lifespan <= 1.0:
		return 0.0
	var age_frac: float = new_age / eff_lifespan
	if age_frac < 0.62:
		return 0.0
	var ramp: float = clampf((age_frac - 0.62) / 0.25, 0.0, 1.5)
	var m_scale: float = clampf(0.55 + 0.45 * mort_mult, 0.55, 1.15)
	var pop_boost: float = 1.25 if living_ht >= 5 else 1.0
	return clampf(0.0040 * ramp * m_scale * pop_boost, 0.0, 0.04)


## Cycle 12 gentle twilight-age Kết Đan (`realm == 2`, `age_frac >= 0.72`) overcrowding tribulation valve
## mirroring `wc::detail::kd_overcrowd_late_age_prob`. Strictly gated on `living_kd >= 230`.
static func kd_overcrowd_late_age_prob(new_age: float, eff_lifespan: float, living_kd: int) -> float:
	if living_kd < 230 or eff_lifespan <= 1.0:
		return 0.0
	var age_frac: float = new_age / eff_lifespan
	if age_frac < 0.72:
		return 0.0
	var age_ramp: float = clampf((age_frac - 0.72) / 0.20, 0.25, 1.5)
	var excess: float = float(living_kd - 229)
	return clampf(0.0025 * excess * age_ramp, 0.0, 0.08)


## Evaluates S2 organic mortality hazard, late-age Hóa Thần tribulation, and twilight-age Kết Đan
## overcrowding hazard for GDScript fallback with exact bit-identical RNG parity against `wc::solve_s2_people_batch`.
static func check_s2_mortality_hazard(
	mort_rng: RandomNumberGenerator,
	mort_pfx_h: int,
	pid_s: String,
	mort_mult: float,
	should_wane: bool,
	lifespan: float,
	new_age: float,
	eff_lifespan: float,
	realm_index: int,
	apply_live_macro_band: bool,
	living_ht: int,
	living_kd: int = 0,
	_p_rec: Dictionary = {}
) -> bool:
	if mort_mult > 1.0:
		var haz_p: float = organic_mortality_hazard_prob(mort_mult, should_wane, lifespan)
		if haz_p > 0.0:
			mort_rng.seed = RngUtils.stable_hash_continue(mort_pfx_h, pid_s)
			if mort_rng.randf() < haz_p:
				return true
	if realm_index >= 4 and apply_live_macro_band and mort_pfx_h != 0:
		var ht_trib_p: float = ht_late_age_tribulation_prob(new_age, eff_lifespan, mort_mult, living_ht)
		if ht_trib_p > 0.0:
			var ht_pfx_h: int = RngUtils.stable_hash_continue(mort_pfx_h, "ht:")
			mort_rng.seed = RngUtils.stable_hash_continue(ht_pfx_h, pid_s)
			if mort_rng.randf() < ht_trib_p:
				return true
	if realm_index == 2 and apply_live_macro_band and mort_pfx_h != 0:
		var kd_trib_p: float = kd_overcrowd_late_age_prob(new_age, eff_lifespan, living_kd)
		if kd_trib_p > 0.0:
			var kd_pfx_h: int = RngUtils.stable_hash_continue(mort_pfx_h, "kd:")
			mort_rng.seed = RngUtils.stable_hash_continue(kd_pfx_h, pid_s)
			if mort_rng.randf() < kd_trib_p:
				return true
	return false


## Refreshes the seasonal TC/KD/NA/HT soft breakthrough thermostats (shared by both native & GDScript S2 paths).
func refresh_season_thermostat() -> void:
	_refresh_season_thermostat()


func _refresh_season_thermostat() -> void:
	_season_tc_mult = 1.0
	_season_kd_mult = 1.0
	_season_na_mult = 1.0
	_season_ht_floor_mult = 1.0
	if _db == null:
		return
	var living_total: int = 0
	var living_tc: int = 0
	var living_kd: int = 0
	var living_na: int = 0
	var living_ht: int = 0
	var nat_counts: PackedInt32Array = _db.count_s2_living_realms()
	if nat_counts.size() >= 6:
		living_total = nat_counts[0]
		living_tc = nat_counts[2]
		living_kd = nat_counts[3]
		living_na = nat_counts[4]
		living_ht = nat_counts[5]
	else:
		for raw_p in _db.living_raw():
			if not (raw_p is Dictionary):
				continue
			var p: Dictionary = raw_p as Dictionary
			if p.get("alive") != true or p.get("is_beast") == true or p.get("is_player") == true:
				continue
			living_total += 1
			var rl: int = int(p.get("realm_index", 0))
			if rl == 1:
				living_tc += 1
			elif rl == 2:
				living_kd += 1
			elif rl == 3:
				living_na += 1
			elif rl >= 4:
				living_ht += 1
	if living_total < 2000:
		return
	_season_tc_mult = tc_thermostat_mult(living_tc)
	_season_kd_mult = kd_thermostat_mult(living_kd)
	_season_na_mult = na_thermostat_mult(living_na)
	_season_ht_floor_mult = ht_floor_gate_mult(living_ht)


## Counts living non-player, non-beast Soul Formation (`realm_index >= 4`) cultivators in [param living_list].
static func count_living_ht(living_list: Array) -> int:
	var n: int = 0
	for raw_p in living_list:
		var p: Dictionary = raw_p as Dictionary
		if (
			bool(p.get("alive", false))
			and not bool(p.get("is_player", false))
			and not bool(p.get("is_beast", false))
			and int(p.get("realm_index", 0)) >= 4
		):
			n += 1
	return n


## Reads Formula B2 HT dampener knobs (`bypass_caps`, `damp_at_5`, `damp_at_6`) for the current tick.
func ht_dampener_config() -> Dictionary:
	var tick_cfg: Dictionary = _gd.world_gen().get("tick", {}) as Dictionary if _gd != null else {}
	return {
		"bypass_caps": StorytellerRules.is_bypass_caps(_db),
		"damp_at_5": float(tick_cfg.get("ht_damp_at_5", 0.35)),
		"damp_at_6": float(tick_cfg.get("ht_damp_at_6", 0.10)),
	}


## Scales [param base_p] by Storyteller `breakthrough_mult`, returning [param base_p] verbatim at `1.0x`.
static func effective_fated_bt_prob(base_p: float, bt_mult: float) -> float:
	if is_equal_approx(bt_mult, 1.0):
		return base_p
	return clampf(base_p * maxf(0.0, bt_mult), 0.0, 1.0)


## Scales [param base_lifespan] gently by Storyteller `mortality_mult` (`+6%` at `0.5x`, `0%` at `1.0x`,
## `-12%` at `2.0x`), returning [param base_lifespan] verbatim at `1.0x`.
static func effective_lifespan_for_mortality(base_lifespan: float, mort_mult: float) -> float:
	if is_equal_approx(mort_mult, 1.0):
		return base_lifespan
	var factor: float = clampf(1.0 - 0.12 * (mort_mult - 1.0), 0.75, 1.25)
	return maxf(1.0, base_lifespan * factor)


## Extra seasonal organic mortality hazard probability when Storyteller `mortality_mult > 1.0`
## (`0.0` whenever `mort_mult <= 1.0`), scaled inversely by realm `base_lifespan` when non-waning.
static func organic_mortality_hazard_prob(mort_mult: float, is_waning: bool, base_lifespan: float = 150.0) -> float:
	if mort_mult <= 1.0:
		return 0.0
	var base_rate: float = 0.015 if is_waning else 0.0025
	var life_scale: float = 1.0 if is_waning else clampf(150.0 / maxf(120.0, base_lifespan), 0.06, 1.0)
	return clampf((mort_mult - 1.0) * base_rate * life_scale, 0.0, 0.25)


## S2 simulation helper `ensure_s2_luts` for [WorldTicker].
func ensure_s2_luts() -> void:
	var gid: int = _gd.get_instance_id()
	if lut_gd_id == gid and _gd.is_frozen():
		return
	var r_cnt: int = _gd.realms().size()
	var st_stride: int = 4
	for ri_s in r_cnt:
		st_stride = maxi(st_stride, _gd.stage_count(ri_s))
	stage_stride = st_stride
	realm_lifespans.resize(r_cnt)
	beast_lifespans.resize(r_cnt)
	realm_max_stages.resize(r_cnt)
	realm_names.resize(r_cnt)
	stage_first_lv.resize(r_cnt * st_stride)
	stage_mults.resize(st_stride)
	for st_m in st_stride:
		stage_mults[st_m] = Ladder.stage_mult(_gd, st_m)
	for ri in r_cnt:
		var rdef: Dictionary = _gd.realm(ri)
		realm_lifespans[ri] = float(rdef.lifespan)
		beast_lifespans[ri] = BeastKeeper.beast_lifespan_for(_gd, ri)
		realm_max_stages[ri] = _gd.stage_count(ri) - 1
		realm_names[ri] = str(rdef.name)
		for st in st_stride:
			stage_first_lv[ri * st_stride + st] = Ladder.stage_first_level(_gd, ri, st)
	perk_life_pct = {}
	perk_valid = {}
	var pe_cfg: Dictionary = ProgressionEdges.config(_gd)
	for pk in Array(pe_cfg.get("perks", [])):
		if pk is Dictionary:
			var pkd: Dictionary = pk as Dictionary
			var pkid: String = str(pkd.get("id", ""))
			if pkid != "":
				perk_valid[pkid] = true
				var lpct: float = 0.0
				for fx in Array(pkd.get("effects", [])):
					if fx is Dictionary and str((fx as Dictionary).get("stat", "")) == "lifespan_pct":
						lpct += float((fx as Dictionary).get("value", 0.0))
				if lpct != 0.0:
					perk_life_pct[pkid] = lpct
	var npc_cfg: Dictionary = pe_cfg.npc
	var steps: Array = npc_cfg.gate_steps
	var gate_base_mults: Array = []
	if _gd != null and _gd.registry != null and _gd.registry.has_file("dynamic_ages"):
		var da_v: Variant = _gd.dynamic_ages().get("npc_gate_base_mult", null)
		if da_v is Array:
			gate_base_mults = da_v as Array
	pe_gate_lo.resize(steps.size())
	pe_gate_hi.resize(steps.size())
	pe_gate_pow.resize(steps.size())
	for i in steps.size():
		var g: Dictionary = steps[i] as Dictionary
		var bm: float = float(gate_base_mults[i]) if i < gate_base_mults.size() else 1.0
		var hi_v: float = float(g.max)
		pe_gate_lo[i] = clampf(float(g.base) * maxf(0.1, bm), 0.001, hi_v)
		pe_gate_hi[i] = hi_v
		pe_gate_pow[i] = float(g.edge_power)
	var sr: Dictionary = npc_cfg.strong_root
	pe_sr_from = float(sr.purity_from)
	pe_sr_span = float(sr.purity_to) - pe_sr_from
	pe_sr_w = float(sr.weight)
	pe_sr_pv = float(sr.per_variant)
	pe_sr_vm = float(sr.variant_max)
	pe_sect_rank = npc_cfg.sect_rank
	pe_rich_w = float(npc_cfg.rich_family.weight)
	pe_bless_w = float(npc_cfg.blessing.weight)
	pe_med_step = float(ProvinceBuildings.kind(_gd, "meditation_chamber").get("step_per_level", 0.0))
	cap_p_step_add = {}
	for cap_v in Array(_gd.file("dao_do_capabilities").get("capabilities", [])):
		if cap_v is Dictionary:
			var cd: Dictionary = cap_v as Dictionary
			var fx_v: Variant = cd.get("npc_effect")
			if fx_v is Dictionary and str((fx_v as Dictionary).get("type", "")) == "p_step_add":
				cap_p_step_add[int(cd.get("id", 0))] = float((fx_v as Dictionary).value)
	waning_touches_slots = (
		NpcTraits.trait_touches_artifact_slots(_gd, "waning_years") if _gd.registry.has_file(NpcTraits.FILE) else false
	)
	lifespan_frac = float(_gd.attributes().get("bonus_curves", {}).get("lifespan_frac", 0.15))
	lut_gd_id = gid


## S2 simulation helper `npc_step_chance_total` for [WorldTicker].
func npc_step_chance_total(p: Dictionary, realm_index: int, sid_p: String, sect_med_bonus: Dictionary) -> float:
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
			if pe_sr_span > 0.0:
				var frac: float = clampf((avg - pe_sr_from) / pe_sr_span, 0.0, 1.0)
				if frac > 0.0:
					score_total += frac * pe_sr_w
			var vars_v: Variant = lc.get("variants")
			if vars_v is Dictionary and not (vars_v as Dictionary).is_empty():
				score_total += minf(float((vars_v as Dictionary).size()) * pe_sr_pv, pe_sr_vm)
	var rank_v: Variant = p.get("sect_rank")
	if rank_v != null:
		var rw: Variant = pe_sect_rank.get(rank_v if rank_v is String else str(rank_v))
		if rw != null:
			score_total += float(rw)
	if p.get("background") == "rich_family":
		score_total += pe_rich_w
	var pks_v: Variant = p.get("perks")
	if pks_v is Array:
		for raw_pk in pks_v as Array:
			if perk_valid.has(raw_pk if raw_pk is String else str(raw_pk)):
				score_total += pe_bless_w
	var gi: int = clampi(realm_index, 0, pe_gate_lo.size() - 1)
	var lo: float = pe_gate_lo[gi]
	var hi: float = pe_gate_hi[gi]
	if gi == 0 and not is_equal_approx(_season_tc_mult, 1.0):
		lo = clampf(lo * _season_tc_mult, 0.001, 1.0)
		hi = clampf(hi * _season_tc_mult, lo, 1.0)
	elif gi == 1 and not is_equal_approx(_season_kd_mult, 1.0):
		lo = clampf(lo * _season_kd_mult, 0.001, 1.0)
		hi = clampf(hi * _season_kd_mult, lo, 1.0)
	elif gi == 2 and not is_equal_approx(_season_na_mult, 1.0):
		lo = clampf(lo * _season_na_mult, 0.001, 1.0)
		hi = clampf(hi * _season_na_mult, lo, 1.0)
	elif gi == 3 and not is_equal_approx(_season_ht_floor_mult, 1.0):
		lo = clampf(lo * _season_ht_floor_mult, 0.001, 1.0)
		hi = clampf(hi * _season_ht_floor_mult, lo, 1.0)
	var total: float = lo
	var e_clamped: float = minf(score_total, 1.0)
	if e_clamped > 0.0:
		total += pow(e_clamped, pe_gate_pow[gi]) * (hi - lo)
	var caps_v: Variant = p.get("capabilities")
	if caps_v is Array and not cap_p_step_add.is_empty():
		for raw_c in caps_v as Array:
			var cv: Variant = cap_p_step_add.get(int(raw_c))
			if cv != null:
				total += float(cv)
	if not bool(p.get("is_beast", false)):
		total += _db.s2_lineage_bt_bonus(p)
	if sid_p != "" and pe_med_step != 0.0:
		var mb: Variant = sect_med_bonus.get(sid_p)
		if mb == null:
			var ch: int = ProvinceBuildings.sect_hall(_db, sid_p, "meditation_chamber")
			mb = pe_med_step * float(ch) if ch > 0 else 0.0
			sect_med_bonus[sid_p] = mb
		if float(mb) != 0.0:
			total += float(mb)
	var clamped: float = clampf(total, lo, hi)
	var bt_mult: float = (
		StorytellerRules.mult(_db, "breakthrough_mult", _gd) * DynamicAgesEngine.active_modifier(_db, "bt_mult", _gd)
	)
	if is_equal_approx(bt_mult, 1.0):
		return clamped
	return clampf(clamped * bt_mult, 0.0, 1.0)


func _s2_apply_fade(sl: int, slot_recs: Array, abs_season: int) -> void:
	_db.sync_age_slot(sl)
	NpcTraits.fade(slot_recs[sl], abs_season, _gd, _db)
	_db.mark_s2_dirty_slot(sl)


func _s2_apply_death(
	sl: int, slot_recs: Array, year: int, season: int, money: MoneyLedger, news: Array, inh_box: Array
) -> void:
	_db.sync_age_slot(sl)
	if inh_box[0] == null:
		inh_box[0] = _db.inheritance_index()
	news.append_array(_demographics.old_age_death(slot_recs[sl], year, season, null, inh_box[0], money))


func _s2_apply_waning(
	sl: int, lifespan: float, slot_recs: Array, waning_touches_slots: bool, tree_ref_s2: DaoDoTree, abs_season: int
) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	if (
		NpcTraits.update_waning(_gd, p, _db.get_s2_age_slot(sl), lifespan)
		and waning_touches_slots
		and int(p.get("realm_index", 0)) >= 2
		and str(p.get("natal_item_id", "")) != ""
	):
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
	(slot_recs[sl] as Dictionary)["bt_fate"] = (
		{"realm": f_realm, "ok": f_ok, "authored": true} if f_auth else {"realm": f_realm, "ok": f_ok}
	)


func _s2_stage_up_prep(p: Dictionary, rl_s: int, old_stage: int, sync_slot: int) -> void:
	var st_stride: int = stage_stride
	var old_cl: int = clampi(old_stage, 0, st_stride - 1)
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", stage_first_lv[rl_s * st_stride + old_cl]))
	var next_st: int = old_stage + 1
	var next_cl: int = clampi(next_st, 0, st_stride - 1)
	p["stage"] = next_st
	p["level"] = stage_first_lv[rl_s * st_stride + next_cl]
	if sync_slot >= 0:
		_db.sync_age_slot(sync_slot)


func _s2_stage_up_lens(p: Dictionary) -> Vector3i:
	var cap_v: Variant = p.get("capabilities")
	var cap_len: int = (cap_v as Array).size() if cap_v is Array else 0
	var lc_v: Variant = p.get("linh_can")
	var road_len: int = (
		((lc_v as Dictionary).get("road") as Dictionary).size()
		if (lc_v is Dictionary and (lc_v as Dictionary).get("road") is Dictionary)
		else 0
	)
	var ways_v: Variant = p.get("ways_unlocked")
	var ways_len: int = (ways_v as Array).size() if ways_v is Array else 0
	return Vector3i(cap_len, road_len, ways_len)


## Applies a within-realm stage-up (`old_stage -> old_stage + 1`) to person record [param p],
## shared identically by both Native S2 and Forced-GDScript S2 to preserve bit-identical parity.
## Non-beast NPCs route through [method BuildGenerator.on_stage_up] so incremental Đạo Đồ points
## are allocated immediately per `AC-NB-10` without bypassing `BuildGenerator`'s public API.
## Returns `true` when S2 SoA columns other than already-committed `_s2_stage` were unchanged.
func apply_stage_up_record(
	p: Dictionary,
	pid_s: String,
	rl_s: int,
	old_stage: int,
	seed_str: String,
	abs_season: int,
	update_power: bool,
	sync_slot: int = -1
) -> bool:
	_s2_stage_up_prep(p, rl_s, old_stage, sync_slot)
	if bool(p.get("is_beast", false)):
		_builds.refresh_power(pid_s)
		return false
	var old_lens: Vector3i = _s2_stage_up_lens(p)
	_builds.on_stage_up(pid_s, seed_str, abs_season, update_power, 0.0, p)
	return _s2_stage_up_lens(p) == old_lens


func _s2_apply_stage_up(sl: int, slot_recs: Array, seed_str: String, abs_season: int, update_power: bool) -> void:
	var p: Dictionary = slot_recs[sl]
	var pid_s: String = str(p["id"])
	var rl_s: int = int(p["realm_index"])
	var old_stage: int = int(p.get("stage", 0))
	if apply_stage_up_record(p, pid_s, rl_s, old_stage, seed_str, abs_season, update_power, sl):
		# Stage-up did not change any S2 SoA column beyond already-committed `_s2_stage[sl]`;
		# only mark Agency SoA/native dirty so S2 skips redundant `_sync_s2_slot` calls.
		_db.mark_ag_dirty_slot(sl)
	else:
		_db.mark_s2_dirty_slot(sl)


func _s2_flush_stage_up_batch(
	b_recs: Array,
	b_slots: PackedInt32Array,
	b_old_lens: Array,
	seed_str: String,
	abs_season: int,
	update_power: bool
) -> void:
	var count: int = b_recs.size()
	if count == 0:
		return
	if count == 1:
		var p0: Dictionary = b_recs[0] as Dictionary
		_builds.on_stage_up(str(p0["id"]), seed_str, abs_season, update_power, 0.0, p0)
	else:
		_builds.on_stage_up_batch(b_recs, seed_str, abs_season, update_power, 0.0)
	for i in count:
		if _s2_stage_up_lens(b_recs[i] as Dictionary) == (b_old_lens[i] as Vector3i):
			_db.mark_ag_dirty_slot(b_slots[i])
		else:
			_db.mark_s2_dirty_slot(b_slots[i])
	b_recs.clear()
	b_slots.resize(0)
	b_old_lens.clear()


func _s2_apply_stage_ups_batch(
	stage_slots: PackedInt32Array,
	slot_recs: Array,
	seed_str: String,
	abs_season: int,
	update_power: bool
) -> void:
	if (
		stage_slots.size() < 2
		or BuildGenerator.force_gdscript_allocator
		or NativeDaoDoAllocator.force_gdscript
	):
		for sl in stage_slots:
			_s2_apply_stage_up(sl, slot_recs, seed_str, abs_season, update_power)
		return
	var b_recs: Array = []
	var b_slots := PackedInt32Array()
	var b_old_lens: Array = []
	for sl in stage_slots:
		var p: Dictionary = slot_recs[sl]
		var pid_s: String = str(p["id"])
		var rl_s: int = int(p["realm_index"])
		var old_stage: int = int(p.get("stage", 0))
		if bool(p.get("is_beast", false)):
			_s2_flush_stage_up_batch(b_recs, b_slots, b_old_lens, seed_str, abs_season, update_power)
			_s2_stage_up_prep(p, rl_s, old_stage, sl)
			_builds.refresh_power(pid_s)
			_db.mark_s2_dirty_slot(sl)
			continue
		_s2_stage_up_prep(p, rl_s, old_stage, sl)
		b_recs.append(p)
		b_slots.append(sl)
		b_old_lens.append(_s2_stage_up_lens(p))
	_s2_flush_stage_up_batch(b_recs, b_slots, b_old_lens, seed_str, abs_season, update_power)


func _s2_apply_breakthrough(
	sl: int,
	slot_recs: Array,
	year: int,
	season: int,
	seed_str: String,
	abs_season: int,
	update_power: bool,
	texts: Dictionary,
	news: Array
) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	var pid_s: String = str(p["id"])
	var old_rl: int = int(p["realm_index"])
	var old_st: int = int(p.get("stage", 0))
	if not bool(p.get("is_beast", false)) and old_rl >= 0 and old_rl < realm_lifespans.size():
		if float(p.get("age", 0.0)) >= 0.92 * maxf(1.0, realm_lifespans[old_rl]):
			p["aged_old"] = true
	var st_stride: int = stage_stride
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", stage_first_lv[old_rl * st_stride + clampi(old_st, 0, st_stride - 1)]))
	var new_rl: int = old_rl + 1
	p["realm_index"] = new_rl
	_db.mark_hook_dirty(pid_s)
	p["stage"] = 0
	p["level"] = stage_first_lv[new_rl * st_stride]
	if bool(p.get("is_beast", false)):
		_builds.refresh_power(pid_s)
	else:
		_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power, 0.0)
	var bt_eid: String = _demographics.log_event(
		year, season, "tick_breakthrough", texts, {"a": pid_s, "realm": realm_names[new_rl], "realm_index": new_rl}
	)
	news.append(bt_eid)
	record_breakthrough_memory(p, pid_s, new_rl, bt_eid, year, season)
	_db.mark_s2_dirty_slot(sl)


## Records a `"realm_breakthrough"` structured memory on Tier-0/1 (`realm >= 2`) NPC breakthroughs
## and awards lineage renown (identical across Native, Forced-GDScript, and Storyteller S2 paths).
func record_breakthrough_memory(
	p: Dictionary, pid_s: String, new_rl: int, ev_id: String, year: int, season: int
) -> void:
	if new_rl < 2 or bool(p.get("is_beast", false)) or bool(p.get("is_player", false)):
		return
	var is_cast_or_titan: bool = new_rl >= 3 or str(p.get("cast_key", "")).strip_edges() != ""
	if is_cast_or_titan:
		var realm_lbl: String = realm_names[new_rl] if new_rl >= 0 and new_rl < realm_names.size() else str(new_rl)
		NpcMemories.record_memory(
			_db,
			pid_s,
			"realm_breakthrough",
			ev_id,
			"mem.realm_breakthrough",
			{"realm": realm_lbl},
			year,
			season
		)
	var ren_delta: float = 10.0 if new_rl == 2 else (25.0 if new_rl == 3 else 50.0)
	var d_lin: String = str(p.get("dao_lineage_id", "")).strip_edges()
	if d_lin != "":
		DaoLineages.add_renown(_db, d_lin, ren_delta)
	var sm_lin: String = str(p.get("su_mon_lineage_id", "")).strip_edges()
	if sm_lin != "" and sm_lin != d_lin:
		DaoLineages.add_renown(_db, sm_lin, ren_delta)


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
	var seg_fade: PackedInt32Array = res.fade_slots
	var seg_death: PackedInt32Array = res.death_slots
	var seg_waning: PackedInt32Array = res.waning_slots
	var seg_waning_life: PackedFloat64Array = res.waning_lifespan
	var seg_orphan: PackedInt32Array = res.beast_orphan_slots
	var seg_new_bt: PackedInt32Array = res.new_bt_fate_slots
	var seg_new_bt_r: PackedInt32Array = res.new_bt_fate_realm
	var seg_new_bt_ok: PackedByteArray = res.new_bt_fate_ok
	var seg_new_bt_auth: PackedByteArray = res.new_bt_fate_authored
	var seg_stage: PackedInt32Array = res.stage_up_slots
	var seg_bt: PackedInt32Array = res.breakthrough_slots
	if seg_death.is_empty():
		for sl in seg_fade:
			_s2_apply_fade(sl, slot_recs, abs_season)
		for wi in seg_waning.size():
			_s2_apply_waning(
				seg_waning[wi], seg_waning_life[wi], slot_recs, waning_touches_slots, tree_ref_s2, abs_season
			)
		for sl in seg_orphan:
			_s2_apply_beast_orphan(sl, slot_recs)
		for fi in seg_new_bt.size():
			_s2_apply_new_bt_fate(
				seg_new_bt[fi], seg_new_bt_r[fi], seg_new_bt_ok[fi] != 0, seg_new_bt_auth[fi] != 0, slot_recs
			)
		if seg_stage.size() >= 2:
			_s2_apply_stage_ups_batch(seg_stage, slot_recs, seed_str, abs_season, update_power)
		else:
			for sl in seg_stage:
				_s2_apply_stage_up(sl, slot_recs, seed_str, abs_season, update_power)
		for sl in seg_bt:
			_s2_apply_breakthrough(sl, slot_recs, year, season, seed_str, abs_season, update_power, texts, news)
		return
	var batch_stages: bool = seg_stage.size() >= 2
	if res.has("sparse_ops"):
		var sparse_ops: PackedInt32Array = res.sparse_ops
		var pending_stage := PackedInt32Array()
		for op in sparse_ops:
			var op_kind: int = op & 7
			var op_idx: int = op >> 3
			match op_kind:
				0:
					_s2_apply_fade(seg_fade[op_idx], slot_recs, abs_season)
				1:
					if not pending_stage.is_empty():
						_s2_apply_stage_ups_batch(pending_stage, slot_recs, seed_str, abs_season, update_power)
						pending_stage.resize(0)
					_s2_apply_death(seg_death[op_idx], slot_recs, year, season, money, news, inh_box)
				2:
					_s2_apply_waning(
						seg_waning[op_idx],
						seg_waning_life[op_idx],
						slot_recs,
						waning_touches_slots,
						tree_ref_s2,
						abs_season
					)
				3:
					_s2_apply_beast_orphan(seg_orphan[op_idx], slot_recs)
				4:
					_s2_apply_new_bt_fate(
						seg_new_bt[op_idx],
						seg_new_bt_r[op_idx],
						seg_new_bt_ok[op_idx] != 0,
						seg_new_bt_auth[op_idx] != 0,
						slot_recs
					)
				5:
					if batch_stages:
						pending_stage.append(seg_stage[op_idx])
					else:
						_s2_apply_stage_up(seg_stage[op_idx], slot_recs, seed_str, abs_season, update_power)
				6:
					if not pending_stage.is_empty():
						_s2_apply_stage_ups_batch(pending_stage, slot_recs, seed_str, abs_season, update_power)
						pending_stage.resize(0)
					_s2_apply_breakthrough(
						seg_bt[op_idx], slot_recs, year, season, seed_str, abs_season, update_power, texts, news
					)
		if not pending_stage.is_empty():
			_s2_apply_stage_ups_batch(pending_stage, slot_recs, seed_str, abs_season, update_power)
		return
	var raw_lists: Array = [seg_fade, seg_death, seg_waning, seg_orphan, seg_new_bt, seg_stage, seg_bt]
	var active_kinds := PackedInt32Array()
	var pos_lists: Array = []
	for k in 7:
		var sp: PackedInt32Array = raw_lists[k]
		if not sp.is_empty():
			active_kinds.append(k)
			pos_lists.append(_PruningIndex.find_positions_monotone(living_slots_snap, sp, seg_start))
	var n_active: int = active_kinds.size()
	var curs := PackedInt32Array()
	curs.resize(n_active)
	var pending_merge_stage := PackedInt32Array()
	while true:
		var best_pos: int = 0x7FFFFFFF
		var best_ai: int = -1
		for ai in n_active:
			var pl: PackedInt32Array = pos_lists[ai]
			var ci: int = curs[ai]
			if ci < pl.size() and pl[ci] < best_pos:
				best_pos = pl[ci]
				best_ai = ai
		if best_ai < 0:
			break
		var idx: int = curs[best_ai]
		curs[best_ai] = idx + 1
		match active_kinds[best_ai]:
			0:
				_s2_apply_fade(seg_fade[idx], slot_recs, abs_season)
			1:
				if not pending_merge_stage.is_empty():
					_s2_apply_stage_ups_batch(pending_merge_stage, slot_recs, seed_str, abs_season, update_power)
					pending_merge_stage.resize(0)
				_s2_apply_death(seg_death[idx], slot_recs, year, season, money, news, inh_box)
			2:
				_s2_apply_waning(
					seg_waning[idx], seg_waning_life[idx], slot_recs, waning_touches_slots, tree_ref_s2, abs_season
				)
			3:
				_s2_apply_beast_orphan(seg_orphan[idx], slot_recs)
			4:
				_s2_apply_new_bt_fate(
					seg_new_bt[idx], seg_new_bt_r[idx], seg_new_bt_ok[idx] != 0, seg_new_bt_auth[idx] != 0, slot_recs
				)
			5:
				if batch_stages:
					pending_merge_stage.append(seg_stage[idx])
				else:
					_s2_apply_stage_up(seg_stage[idx], slot_recs, seed_str, abs_season, update_power)
			6:
				if not pending_merge_stage.is_empty():
					_s2_apply_stage_ups_batch(pending_merge_stage, slot_recs, seed_str, abs_season, update_power)
					pending_merge_stage.resize(0)
				_s2_apply_breakthrough(
					seg_bt[idx], slot_recs, year, season, seed_str, abs_season, update_power, texts, news
				)
	if not pending_merge_stage.is_empty():
		_s2_apply_stage_ups_batch(pending_merge_stage, slot_recs, seed_str, abs_season, update_power)


## S2 simulation helper `run_s2_people_native` for [WorldTicker].
func run_s2_people_native(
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
	_cur_n_places: int,
	_cur_n_sects: int,
	_cur_n_regions: int,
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
	tree_ref_s2: DaoDoTree,
	batch_runner: Callable = Callable()
) -> Dictionary:
	if _db.is_people_soa_current(_gd, player_id):
		_db.ensure_people_soa()
	else:
		_db.ensure_people_soa({"gd": _gd, "player_id": player_id})
	if s2_saw_econ_dirty and not _db.is_econ_dirty():
		s2_saw_econ_dirty = false
		_db.refresh_s2_prov_sb_from_econ()
	var place_q_arr: PackedFloat64Array = (
		tp_ctx["place_q_arr"] as PackedFloat64Array
		if tp_ctx.has("place_q_arr")
		else TalentPlace.place_q_packed(_gd, _db, tp_q_cache)
	)
	var sect_seat_q_arr: PackedFloat64Array = (
		tp_ctx["sect_seat_q_arr"] as PackedFloat64Array
		if tp_ctx.has("sect_seat_q_arr")
		else TalentPlace.sect_seat_q_packed(_db, place_q_arr)
	)
	var sect_med_bonus_arr: PackedFloat64Array = _sect_med_bonus_arr
	if pe_med_step != 0.0 and n_sects > 0:
		if sect_med_bonus_arr.size() != n_sects:
			sect_med_bonus_arr.resize(n_sects)
		for si in n_sects:
			var ch: int = ProvinceBuildings.sect_hall(_db, soa_sect_ids[si], "meditation_chamber")
			sect_med_bonus_arr[si] = pe_med_step * float(ch) if ch > 0 else 0.0
	elif not sect_med_bonus_arr.is_empty():
		sect_med_bonus_arr.resize(0)
	var slot_recs: Array = _db.slot_records_view()
	var n_slots: int = slot_recs.size()
	var use_custom_runner: bool = batch_runner.is_valid()
	var use_cached_s2: bool = not use_custom_runner and _WorldSimBackend.has_s2_cached_kernel()
	var econ_by_slot := PackedFloat64Array()
	if has_econ_soa and n_slots > 0 and not use_cached_s2:
		var econ_slots: PackedInt32Array = _db.econ_slots_view()
		var tmp_ebs: PackedFloat64Array = s2_econ_by_slot
		s2_econ_by_slot = PackedFloat64Array()
		var nat_ebs: Variant = _WorldSimBackend.scatter_econ_mults_to_slots(
			slot_recs, econ_recs, econ_slots, econ_mults, pslot_map, tmp_ebs
		)
		if nat_ebs is PackedFloat64Array:
			s2_econ_by_slot = nat_ebs as PackedFloat64Array
		else:
			s2_econ_by_slot = tmp_ebs
			if s2_econ_by_slot.size() != n_slots:
				s2_econ_by_slot.resize(n_slots)
				s2_econ_by_slot.fill(-1.0)
				_s2_econ_touched.resize(0)
			elif _s2_econ_touched.size() > 0 and _s2_econ_touched.size() < (n_slots >> 2):
				for tsl in _s2_econ_touched:
					s2_econ_by_slot[tsl] = -1.0
				_s2_econ_touched.resize(0)
			else:
				s2_econ_by_slot.fill(-1.0)
				_s2_econ_touched.resize(0)
			var use_es: bool = econ_slots.size() == econ_n
			var track_t: bool = econ_n < (n_slots >> 2)
			if track_t:
				_s2_econ_touched.resize(econ_n)
			var tw: int = 0
			for ei in econ_n:
				var erec: Dictionary = econ_recs[ei]
				var esl: int = econ_slots[ei] if use_es else int(pslot_map.get(erec.id, -1))
				if esl >= 0 and esl < n_slots and is_same(slot_recs[esl], erec):
					s2_econ_by_slot[esl] = econ_mults[ei]
					if track_t:
						_s2_econ_touched[tw] = esl
						tw += 1
			if track_t and tw < econ_n:
				_s2_econ_touched.resize(tw)
		econ_by_slot = s2_econ_by_slot
	var living_slots_snap: PackedInt32Array = _db.living_slots_view().duplicate()
	var mort_mult: float = StorytellerRules.mult(_db, "mortality_mult", _gd)
	var bt_mult: float = (
		StorytellerRules.mult(_db, "breakthrough_mult", _gd) * DynamicAgesEngine.active_modifier(_db, "bt_mult", _gd)
	)
	var n_living: int = living_slots_snap.size()
	var mort_pfx_h: int = RngUtils.stable_hash("s2_mort:%s:%d:" % [seed_str, abs_season]) if (mort_mult > 1.0 or n_living >= 2000) else 0
	var track_families: bool = fam_share_s2 > 0.0
	var seg_start: int = 0
	var seg_count: int = 0
	var multi_seg: bool = false
	var cultivators: int = 0
	var soa_recs: Array = []
	var loose_recs: Array = []
	var beast_recs: Array = []
	var fam_elig_recs: Array = []
	var has_native_gathered: bool = false
	var native_fam_kids: Dictionary = {}
	var has_native_fam_kids: bool = false
	var inh_box: Array = [null]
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
	var ht_cfg: Dictionary = ht_dampener_config()
	var ht_bypass_caps: bool = bool(ht_cfg["bypass_caps"])
	var ht_damp_at_5: float = float(ht_cfg["damp_at_5"])
	var ht_damp_at_6: float = float(ht_cfg["damp_at_6"])
	var cur_living_ht: int = -1
	_refresh_season_thermostat()
	var eff_pe_gate_lo: PackedFloat64Array = pe_gate_lo
	var eff_pe_gate_hi: PackedFloat64Array = pe_gate_hi
	if (
		(not is_equal_approx(_season_tc_mult, 1.0) and pe_gate_lo.size() > 0)
		or (not is_equal_approx(_season_kd_mult, 1.0) and pe_gate_lo.size() > 1)
		or (not is_equal_approx(_season_na_mult, 1.0) and pe_gate_lo.size() > 2)
		or (not is_equal_approx(_season_ht_floor_mult, 1.0) and pe_gate_lo.size() > 3)
	):
		eff_pe_gate_lo = pe_gate_lo.duplicate()
		eff_pe_gate_hi = pe_gate_hi.duplicate()
		if not is_equal_approx(_season_tc_mult, 1.0) and eff_pe_gate_lo.size() > 0:
			eff_pe_gate_lo[0] = clampf(eff_pe_gate_lo[0] * _season_tc_mult, 0.001, 1.0)
			eff_pe_gate_hi[0] = clampf(eff_pe_gate_hi[0] * _season_tc_mult, eff_pe_gate_lo[0], 1.0)
		if not is_equal_approx(_season_kd_mult, 1.0) and eff_pe_gate_lo.size() > 1:
			eff_pe_gate_lo[1] = clampf(eff_pe_gate_lo[1] * _season_kd_mult, 0.001, 1.0)
			eff_pe_gate_hi[1] = clampf(eff_pe_gate_hi[1] * _season_kd_mult, eff_pe_gate_lo[1], 1.0)
		if not is_equal_approx(_season_na_mult, 1.0) and eff_pe_gate_lo.size() > 2:
			eff_pe_gate_lo[2] = clampf(eff_pe_gate_lo[2] * _season_na_mult, 0.001, 1.0)
			eff_pe_gate_hi[2] = clampf(eff_pe_gate_hi[2] * _season_na_mult, eff_pe_gate_lo[2], 1.0)
		if not is_equal_approx(_season_ht_floor_mult, 1.0) and eff_pe_gate_lo.size() > 3:
			eff_pe_gate_lo[3] = clampf(eff_pe_gate_lo[3] * _season_ht_floor_mult, 0.001, 1.0)
			eff_pe_gate_hi[3] = clampf(eff_pe_gate_hi[3] * _season_ht_floor_mult, eff_pe_gate_lo[3], 1.0)
	while true:
		var s2_params: Dictionary = {} if use_custom_runner else _s2_params
		s2_params["living_slots"] = living_slots_snap
		s2_params["econ_mult_by_slot"] = econ_by_slot
		s2_params["curve_lut"] = tp_curve_lut
		s2_params["sect_seat_q"] = sect_seat_q_arr
		s2_params["place_q"] = place_q_arr
		s2_params["sect_med_bonus"] = sect_med_bonus_arr
		s2_params["realm_lifespans"] = realm_lifespans
		s2_params["beast_lifespans"] = beast_lifespans
		s2_params["realm_max_stages"] = realm_max_stages
		s2_params["pe_gate_lo"] = eff_pe_gate_lo
		s2_params["pe_gate_hi"] = eff_pe_gate_hi
		s2_params["pe_gate_pow"] = pe_gate_pow
		s2_params["rng"] = rng
		s2_params["n_realms"] = realm_lifespans.size()
		s2_params["n_sects"] = n_sects
		s2_params["n_regs"] = n_regs
		s2_params["season_years"] = season_years
		s2_params["abs_season"] = abs_season
		s2_params["stage_chance"] = stage_chance
		s2_params["stage_chance_by_realm"] = stage_chance_by_realm
		s2_params["waning_share"] = waning_share
		s2_params["fated_bt_p"] = fated_bt_p
		s2_params["lifespan_frac"] = lifespan_frac
		s2_params["tp_gamma"] = tp_gamma
		s2_params["tp_inv_mean_raw"] = tp_inv_mean_raw
		s2_params["tp_inv_mean_s"] = tp_inv_mean_s
		s2_params["tp_m_lo"] = tp_m_lo
		s2_params["tp_m_hi"] = tp_m_hi
		s2_params["tp_use_formula"] = tp_use_formula
		s2_params["fam_min_age"] = fam_min_age_s2
		s2_params["start_idx"] = seg_start
		s2_params["living_ht"] = cur_living_ht
		s2_params["ht_damp_at_5"] = ht_damp_at_5
		s2_params["ht_damp_at_6"] = ht_damp_at_6
		s2_params["ht_bypass_caps"] = ht_bypass_caps
		s2_params["has_traits_file"] = has_traits_file
		s2_params["track_families"] = track_families
		s2_params["mort_mult"] = mort_mult
		s2_params["bt_mult"] = bt_mult
		s2_params["mort_pfx_h"] = mort_pfx_h
		if mort_pfx_h != 0:
			s2_params["slot_ids"] = _db.slot_ids_view()
		var res: Dictionary
		if use_custom_runner:
			_db.fill_people_tick_soa_params(s2_params)
			var br_v: Variant = batch_runner.call(s2_params)
			res = br_v as Dictionary if br_v is Dictionary else {}
		elif use_cached_s2:
			_db.fill_people_tick_soa_params(s2_params)
			s2_params["db_id"] = _db.get_instance_id()
			s2_params["slot_recs"] = slot_recs
			s2_params["slot_ids"] = _db.slot_ids_view()
			s2_params["slot_rec_ver"] = _db.slot_rec_version()
			s2_params["age_dirty"] = _db.s2_age_dirty_view()
			if has_econ_soa and n_slots > 0:
				s2_params["econ_mults"] = econ_mults
				s2_params["econ_slots"] = _db.econ_slots_view()
				s2_params["econ_recs"] = econ_recs
				s2_params["person_slot"] = pslot_map
			else:
				s2_params.erase("econ_mults")
				s2_params.erase("econ_recs")
			res = _WorldSimBackend.step_s2_people_cached(s2_params)
			s2_params.clear()
		else:
			res = _db.run_s2_step_inplace(s2_params)
			s2_params.clear()
		if res.is_empty() or not res.has("resume_idx") or not res.has("age") or not res.has("soa_slot"):
			if seg_count == 0:
				return {"ok": false}
			push_error("WorldTicker._run_s2_people_native: native segment %d failed at resume_idx=%d/%d" % [seg_count, seg_start, n_living])
			return {
				"ok": false,
				"error": "s2_native_segment_failed",
				"resume_idx": seg_start,
				"cultivators": cultivators,
				"soa_slot": soa_slot,
				"soa_rl": soa_rl,
				"soa_sect": soa_sect,
				"soa_reg": soa_reg,
				"soa_s5": soa_s5,
				"soa_r5": soa_r5,
				"acc_loose_slots": acc_loose_slots,
				"acc_beast_slots": acc_beast_slots,
				"acc_fam_elig": acc_fam_elig,
				"acc_fam_child": acc_fam_child,
				"acc_fam_parent": acc_fam_parent,
				"reg_heads_flat": reg_heads_flat,
				"reg_np_heads_flat": reg_np_heads_flat,
				"reg_pop_flat": reg_pop_flat,
				"sect_heads_flat": sect_heads_flat,
				"inh_idx": inh_box[0],
				"living_slots_snap": living_slots_snap,
				"living_ht": cur_living_ht,
			}
		var resume_idx: int = int(res.resume_idx)
		if res.has("living_ht"):
			cur_living_ht = int(res.living_ht)
		var seg_end_excl: int = resume_idx if resume_idx >= 0 else n_living
		var single_fast: bool = seg_count == 0 and resume_idx < 0
		var seg_soa_slot: PackedInt32Array = res.soa_slot
		var seg_beast_slots: PackedInt32Array = res.beast_slots
		_db.commit_s2_step_result(res, living_slots_snap, seg_start, seg_end_excl, single_fast, soa_recs)
		_s2_process_sparse_events(
			res, living_slots_snap, seg_start, slot_recs, year, season, abs_season, seed_str,
			update_power, waning_touches_slots, tree_ref_s2, texts, news, money, inh_box
		)
		if single_fast:
			cultivators = int(res.cultivators)
			soa_slot = seg_soa_slot
			soa_rl = res.soa_rl
			soa_sect = res.soa_sect
			soa_reg = res.soa_reg
			soa_s5 = res.soa_s5
			soa_r5 = res.soa_r5
			acc_loose_slots = res.loose_slots
			acc_beast_slots = seg_beast_slots
			acc_fam_elig = res.fam_eligible_slots
			acc_fam_child = res.fam_child_slots
			acc_fam_parent = res.fam_parent_slots
			reg_heads_flat = res.reg_heads_flat
			reg_np_heads_flat = res.reg_np_heads_flat
			reg_pop_flat = res.reg_pop_flat
			sect_heads_flat = res.sect_heads_flat
			if res.has("soa_recs"):
				soa_recs = res.soa_recs as Array
				loose_recs = res.loose_recs as Array
				beast_recs = res.beast_recs as Array
				fam_elig_recs = res.get("fam_eligible_recs", []) as Array
				has_native_gathered = true
				if res.has("s4_fam_kids"):
					native_fam_kids = res["s4_fam_kids"] as Dictionary
					has_native_fam_kids = true
			break
		multi_seg = true
		cultivators += int(res.cultivators)
		soa_slot.append_array(seg_soa_slot)
		soa_rl.append_array(res.soa_rl)
		soa_sect.append_array(res.soa_sect)
		soa_reg.append_array(res.soa_reg)
		soa_s5.append_array(res.soa_s5)
		soa_r5.append_array(res.soa_r5)
		acc_loose_slots.append_array(res.loose_slots)
		acc_beast_slots.append_array(seg_beast_slots)
		acc_fam_elig.append_array(res.fam_eligible_slots)
		acc_fam_child.append_array(res.fam_child_slots)
		acc_fam_parent.append_array(res.fam_parent_slots)
		if seg_count == 0:
			reg_heads_flat = res.reg_heads_flat
			reg_np_heads_flat = res.reg_np_heads_flat
			reg_pop_flat = res.reg_pop_flat
			sect_heads_flat = res.sect_heads_flat
		else:
			_PruningIndex.add_i32(reg_heads_flat, res.reg_heads_flat)
			_PruningIndex.add_i32(reg_np_heads_flat, res.reg_np_heads_flat)
			_PruningIndex.add_i32(reg_pop_flat, res.reg_pop_flat)
			_PruningIndex.add_i32(sect_heads_flat, res.sect_heads_flat)
		if resume_idx < 0 or resume_idx >= n_living:
			break
		if not _db.flush_s2_dirty_queue(player_id):
			slot_recs = _db.slot_records_view()
		seg_start = resume_idx
		seg_count += 1
	var s4_fam_kids: Dictionary = {}
	var s4_fam_eligible: Array = []
	var soa_loose_recs: Array = []
	var s6_npc_beasts: Array = []
	if has_native_gathered:
		soa_loose_recs = loose_recs
		s6_npc_beasts = beast_recs
		if track_families:
			s4_fam_eligible = fam_elig_recs
			if has_native_fam_kids:
				s4_fam_kids = native_fam_kids
			else:
				var slot_ids_f: PackedStringArray = _db.slot_ids_view()
				var sids_sz_f: int = slot_ids_f.size()
				for k in acc_fam_child.size():
					var c_sl: int = acc_fam_child[k]
					var p_sl: int = acc_fam_parent[k]
					var c_rec: Variant = slot_recs[c_sl]
					var p_rec: Variant = slot_recs[p_sl]
					if c_rec is Dictionary and p_rec is Dictionary:
						var par_id: String = slot_ids_f[p_sl] if p_sl < sids_sz_f and slot_ids_f[p_sl] != "" else str((p_rec as Dictionary)["id"])
						var child_id: String = slot_ids_f[c_sl] if c_sl < sids_sz_f and slot_ids_f[c_sl] != "" else str((c_rec as Dictionary)["id"])
						var klist_f: Variant = s4_fam_kids.get(par_id)
						if klist_f == null:
							s4_fam_kids[par_id] = [child_id]
						else:
							(klist_f as Array).append(child_id)
	else:
		var nat_post: Dictionary = _WorldSimBackend.gather_s2_post_arrays(
			slot_recs, soa_slot, multi_seg, acc_loose_slots, acc_beast_slots, acc_fam_elig, acc_fam_child, acc_fam_parent, track_families
		)
		if not nat_post.is_empty():
			if multi_seg:
				soa_recs = nat_post["soa_recs"] as Array
			soa_loose_recs = nat_post["soa_loose_recs"] as Array
			s6_npc_beasts = nat_post["s6_npc_beasts"] as Array
			s4_fam_kids = nat_post["s4_fam_kids"] as Dictionary
			s4_fam_eligible = nat_post["s4_fam_eligible"] as Array
		else:
			if multi_seg:
				soa_recs = _PruningIndex.gather_slots(slot_recs, soa_slot)
			soa_loose_recs = _PruningIndex.gather_slots(slot_recs, acc_loose_slots)
			s6_npc_beasts = _PruningIndex.gather_slots(slot_recs, acc_beast_slots)
			if track_families:
				s4_fam_eligible = _PruningIndex.gather_slots(slot_recs, acc_fam_elig)
				var slot_ids: PackedStringArray = _db.slot_ids_view()
				var sids_sz: int = slot_ids.size()
				for k in acc_fam_child.size():
					var c_sl: int = acc_fam_child[k]
					var p_sl: int = acc_fam_parent[k]
					var c_rec: Variant = slot_recs[c_sl]
					var p_rec: Variant = slot_recs[p_sl]
					if c_rec is Dictionary and p_rec is Dictionary:
						var par_id: String = slot_ids[p_sl] if p_sl < sids_sz and slot_ids[p_sl] != "" else str((p_rec as Dictionary)["id"])
						var child_id: String = slot_ids[c_sl] if c_sl < sids_sz and slot_ids[c_sl] != "" else str((c_rec as Dictionary)["id"])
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
