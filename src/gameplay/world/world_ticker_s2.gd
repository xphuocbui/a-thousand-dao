extends RefCounted
## Stage-2 native people simulation runner, lookup tables, and sparse event handlers for [WorldTicker].

const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")
const _Demographics = preload("res://src/gameplay/world/world_ticker_demographics.gd")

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
var _in_tick: bool = false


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
## (`0.0` whenever `mort_mult <= 1.0`).
static func organic_mortality_hazard_prob(mort_mult: float, is_waning: bool) -> float:
	if mort_mult <= 1.0:
		return 0.0
	var base_rate: float = 0.015 if is_waning else 0.0025
	return clampf((mort_mult - 1.0) * base_rate, 0.0, 0.25)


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


static func _find_positions_monotone(
	living_slots: PackedInt32Array, sparse: PackedInt32Array, start_from: int
) -> PackedInt32Array:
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


func _s2_apply_stage_up(sl: int, slot_recs: Array, seed_str: String, abs_season: int, update_power: bool) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	var pid_s: String = str(p["id"])
	var rl_s: int = int(p["realm_index"])
	var old_stage: int = int(p.get("stage", 0))
	var st_stride: int = stage_stride
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", stage_first_lv[rl_s * st_stride + clampi(old_stage, 0, st_stride - 1)]))
	var next_st: int = old_stage + 1
	p["stage"] = next_st
	p["level"] = stage_first_lv[rl_s * st_stride + clampi(next_st, 0, st_stride - 1)]
	if bool(p.get("is_beast", false)):
		_builds.refresh_power(pid_s)
	else:
		_builds.on_stage_up(pid_s, seed_str, abs_season, update_power, NAN, p)
	_db.mark_s2_stage_up_slot(sl, next_st)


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
		_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power)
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
		for sl in seg_stage:
			_s2_apply_stage_up(sl, slot_recs, seed_str, abs_season, update_power)
		for sl in seg_bt:
			_s2_apply_breakthrough(sl, slot_recs, year, season, seed_str, abs_season, update_power, texts, news)
		return
	if res.has("sparse_ops"):
		var sparse_ops: PackedInt32Array = res.sparse_ops
		for op in sparse_ops:
			var op_kind: int = op & 7
			var op_idx: int = op >> 3
			match op_kind:
				0:
					_s2_apply_fade(seg_fade[op_idx], slot_recs, abs_season)
				1:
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
					_s2_apply_stage_up(seg_stage[op_idx], slot_recs, seed_str, abs_season, update_power)
				6:
					_s2_apply_breakthrough(
						seg_bt[op_idx], slot_recs, year, season, seed_str, abs_season, update_power, texts, news
					)
		return
	var pos_lists: Array = [
		_find_positions_monotone(living_slots_snap, seg_fade, seg_start),
		_find_positions_monotone(living_slots_snap, seg_death, seg_start),
		_find_positions_monotone(living_slots_snap, seg_waning, seg_start),
		_find_positions_monotone(living_slots_snap, seg_orphan, seg_start),
		_find_positions_monotone(living_slots_snap, seg_new_bt, seg_start),
		_find_positions_monotone(living_slots_snap, seg_stage, seg_start),
		_find_positions_monotone(living_slots_snap, seg_bt, seg_start),
	]
	var curs := PackedInt32Array([0, 0, 0, 0, 0, 0, 0])
	while true:
		var best_pos: int = 0x7FFFFFFF
		var best_kind: int = -1
		for k in 7:
			var pl: PackedInt32Array = pos_lists[k]
			var ci: int = curs[k]
			if ci < pl.size() and pl[ci] < best_pos:
				best_pos = pl[ci]
				best_kind = k
		if best_kind < 0:
			break
		var idx: int = curs[best_kind]
		curs[best_kind] = idx + 1
		match best_kind:
			0:
				_s2_apply_fade(seg_fade[idx], slot_recs, abs_season)
			1:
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
				_s2_apply_stage_up(seg_stage[idx], slot_recs, seed_str, abs_season, update_power)
			6:
				_s2_apply_breakthrough(
					seg_bt[idx], slot_recs, year, season, seed_str, abs_season, update_power, texts, news
				)


static func _gather_slots(slot_recs: Array, slots: PackedInt32Array) -> Array:
	var n: int = slots.size()
	var out: Array = []
	if n > 0:
		out.resize(n)
		for k in n:
			out[k] = slot_recs[slots[k]]
	return out


static func _add_i32(dst: PackedInt32Array, src: PackedInt32Array) -> void:
	for k in src.size():
		dst[k] += src[k]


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
	var sect_med_bonus_arr := PackedFloat64Array()
	if pe_med_step != 0.0 and n_sects > 0:
		sect_med_bonus_arr.resize(n_sects)
		for si in n_sects:
			var ch: int = ProvinceBuildings.sect_hall(_db, soa_sect_ids[si], "meditation_chamber")
			sect_med_bonus_arr[si] = pe_med_step * float(ch) if ch > 0 else 0.0
	var slot_recs: Array = _db.slot_records_view()
	var n_slots: int = slot_recs.size()
	var econ_by_slot := PackedFloat64Array()
	if has_econ_soa and n_slots > 0:
		var econ_slots: PackedInt32Array = _db.econ_slots_view()
		var tmp_ebs: PackedFloat64Array = s2_econ_by_slot
		s2_econ_by_slot = PackedFloat64Array()
		var nat_ebs: Variant = WorldSimBackend.scatter_econ_mults_to_slots(
			slot_recs, econ_recs, econ_slots, econ_mults, pslot_map, tmp_ebs
		)
		if nat_ebs is PackedFloat64Array:
			s2_econ_by_slot = nat_ebs as PackedFloat64Array
		else:
			s2_econ_by_slot = tmp_ebs
			if s2_econ_by_slot.size() != n_slots:
				s2_econ_by_slot.resize(n_slots)
			s2_econ_by_slot.fill(-1.0)
			var use_es: bool = econ_slots.size() == econ_n
			for ei in econ_n:
				var erec: Dictionary = econ_recs[ei]
				var esl: int = econ_slots[ei] if use_es else int(pslot_map.get(erec.id, -1))
				if esl >= 0 and esl < n_slots and is_same(slot_recs[esl], erec):
					s2_econ_by_slot[esl] = econ_mults[ei]
		econ_by_slot = s2_econ_by_slot
	var living_slots_snap: PackedInt32Array = _db.living_slots_view().duplicate()
	var mort_mult: float = StorytellerRules.mult(_db, "mortality_mult", _gd)
	var bt_mult: float = (
		StorytellerRules.mult(_db, "breakthrough_mult", _gd) * DynamicAgesEngine.active_modifier(_db, "bt_mult", _gd)
	)
	if not batch_runner.is_valid() and (not is_equal_approx(mort_mult, 1.0) or not is_equal_approx(bt_mult, 1.0)):
		return _run_s2_people_storyteller_gd(
			rng,
			year,
			season,
			abs_season,
			season_years,
			stage_chance_by_realm,
			waning_share,
			fated_bt_p,
			tp_use_formula,
			tp_gamma,
			tp_inv_mean_raw,
			tp_inv_mean_s,
			tp_m_lo,
			tp_m_hi,
			tp_curve_lut,
			place_q_arr,
			sect_seat_q_arr,
			has_traits_file,
			waning_touches_slots,
			update_power,
			seed_str,
			player_id,
			texts,
			news,
			money,
			n_sects,
			n_regs,
			has_econ_soa,
			econ_by_slot,
			slot_recs,
			living_slots_snap,
			fam_share_s2,
			fam_min_age_s2,
			tree_ref_s2,
			mort_mult,
			bt_mult
		)
	var n_living: int = living_slots_snap.size()
	var track_families: bool = fam_share_s2 > 0.0
	var seg_start: int = 0
	var seg_count: int = 0
	var multi_seg: bool = false
	var cultivators: int = 0
	var soa_recs: Array = []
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
	while true:
		var s2_params := {
			"living_slots": living_slots_snap,
			"econ_mult_by_slot": econ_by_slot,
			"curve_lut": tp_curve_lut,
			"sect_seat_q": sect_seat_q_arr,
			"place_q": place_q_arr,
			"sect_med_bonus": sect_med_bonus_arr,
			"realm_lifespans": realm_lifespans,
			"beast_lifespans": beast_lifespans,
			"realm_max_stages": realm_max_stages,
			"pe_gate_lo": pe_gate_lo,
			"pe_gate_hi": pe_gate_hi,
			"pe_gate_pow": pe_gate_pow,
			"rng": rng,
			"n_realms": realm_lifespans.size(),
			"n_sects": n_sects,
			"n_regs": n_regs,
			"season_years": season_years,
			"abs_season": abs_season,
			"stage_chance": stage_chance,
			"stage_chance_by_realm": stage_chance_by_realm,
			"waning_share": waning_share,
			"fated_bt_p": fated_bt_p,
			"lifespan_frac": lifespan_frac,
			"tp_gamma": tp_gamma,
			"tp_inv_mean_raw": tp_inv_mean_raw,
			"tp_inv_mean_s": tp_inv_mean_s,
			"tp_m_lo": tp_m_lo,
			"tp_m_hi": tp_m_hi,
			"tp_use_formula": tp_use_formula,
			"fam_min_age": fam_min_age_s2,
			"start_idx": seg_start,
			"living_ht": cur_living_ht,
			"ht_damp_at_5": ht_damp_at_5,
			"ht_damp_at_6": ht_damp_at_6,
			"ht_bypass_caps": ht_bypass_caps,
			"has_traits_file": has_traits_file,
			"track_families": track_families,
		}
		_db.fill_people_tick_soa_params(s2_params)
		var res: Dictionary
		if batch_runner.is_valid():
			var br_v: Variant = batch_runner.call(s2_params)
			res = br_v as Dictionary if br_v is Dictionary else {}
		else:
			res = _WorldSimBackend.step_s2_people_batch(s2_params)
		if res.is_empty() or not res.has("resume_idx") or not res.has("age") or not res.has("soa_slot"):
			if seg_count == 0:
				return {"ok": false}
			push_error(
				(
					"WorldTicker._run_s2_people_native: native segment %d failed at resume_idx=%d/%d"
					% [seg_count, seg_start, n_living]
				)
			)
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
			res,
			living_slots_snap,
			seg_start,
			slot_recs,
			year,
			season,
			abs_season,
			seed_str,
			update_power,
			waning_touches_slots,
			tree_ref_s2,
			texts,
			news,
			money,
			inh_box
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
			_add_i32(reg_heads_flat, res.reg_heads_flat)
			_add_i32(reg_np_heads_flat, res.reg_np_heads_flat)
			_add_i32(reg_pop_flat, res.reg_pop_flat)
			_add_i32(sect_heads_flat, res.sect_heads_flat)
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
			soa_recs = _gather_slots(slot_recs, soa_slot)
		soa_loose_recs = _gather_slots(slot_recs, acc_loose_slots)
		s6_npc_beasts = _gather_slots(slot_recs, acc_beast_slots)
		if track_families:
			s4_fam_eligible = _gather_slots(slot_recs, acc_fam_elig)
			for k in acc_fam_child.size():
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


func _run_s2_people_storyteller_gd(
	rng: RandomNumberGenerator,
	year: int,
	season: int,
	abs_season: int,
	season_years: float,
	stage_chance_by_realm: PackedFloat64Array,
	waning_share: float,
	fated_bt_p: float,
	tp_use_formula: bool,
	tp_gamma: float,
	tp_inv_mean_raw: float,
	tp_inv_mean_s: float,
	tp_m_lo: float,
	tp_m_hi: float,
	tp_curve_lut: PackedFloat64Array,
	place_q_arr: PackedFloat64Array,
	sect_seat_q_arr: PackedFloat64Array,
	has_traits_file: bool,
	waning_touches_slots: bool,
	update_power: bool,
	seed_str: String,
	player_id: String,
	texts: Dictionary,
	news: Array,
	money: MoneyLedger,
	n_sects: int,
	n_regs: int,
	has_econ_soa: bool,
	econ_by_slot: PackedFloat64Array,
	slot_recs: Array,
	living_slots_snap: PackedInt32Array,
	fam_share_s2: float,
	fam_min_age_s2: float,
	tree_ref_s2: DaoDoTree,
	mort_mult: float,
	bt_mult: float
) -> Dictionary:
	_db.flush_all_ages()
	var soa_cols: Dictionary = {}
	_db.fill_people_tick_soa_params(soa_cols)
	var reg_idx_arr: PackedInt32Array = soa_cols["reg_idx"] as PackedInt32Array
	var sect_idx_arr: PackedInt32Array = soa_cols["sect_idx"] as PackedInt32Array
	var place_idx_arr: PackedInt32Array = soa_cols["place_idx"] as PackedInt32Array
	var n_eff_arr: PackedInt32Array = soa_cols["n_eff"] as PackedInt32Array
	var parent_slot_arr: PackedInt32Array = soa_cols["parent_slot"] as PackedInt32Array

	var realm_count: int = realm_lifespans.size()
	var r_count: int = maxi(1, realm_count)
	var max_realm_idx: int = r_count - 1
	var tp_is_sqrt: bool = is_equal_approx(tp_gamma, 0.5)
	var has_perk_life: bool = not perk_life_pct.is_empty()
	var track_families: bool = fam_share_s2 > 0.0
	var ht_cfg: Dictionary = ht_dampener_config()
	var ht_bypass: bool = bool(ht_cfg["bypass_caps"])
	var ht_damp5: float = float(ht_cfg["damp_at_5"])
	var ht_damp6: float = float(ht_cfg["damp_at_6"])
	var eff_fated_bt_p: float = effective_fated_bt_prob(fated_bt_p, bt_mult)

	var living_ht: int = 0
	for sl in living_slots_snap:
		var pv_ht: Variant = slot_recs[sl]
		if pv_ht is Dictionary:
			var p_ht: Dictionary = pv_ht as Dictionary
			if (
				bool(p_ht.get("alive", false))
				and not bool(p_ht.get("is_player", false))
				and not bool(p_ht.get("is_beast", false))
				and int(p_ht.get("realm_index", 0)) >= 4
			):
				living_ht += 1

	var reg_heads_flat := PackedInt32Array()
	reg_heads_flat.resize(n_regs * r_count)
	var reg_np_heads_flat := PackedInt32Array()
	reg_np_heads_flat.resize(n_regs * r_count)
	var reg_pop_flat := PackedInt32Array()
	reg_pop_flat.resize(n_regs)
	var sect_heads_flat := PackedInt32Array()
	sect_heads_flat.resize(n_sects * r_count)

	var cultivators: int = 0
	var soa_recs: Array = []
	var soa_rl := PackedInt32Array()
	var soa_sect := PackedInt32Array()
	var soa_reg := PackedInt32Array()
	var soa_s5 := PackedInt32Array()
	var soa_r5 := PackedInt32Array()
	var soa_slot := PackedInt32Array()
	var soa_loose_recs: Array = []
	var s6_npc_beasts: Array = []
	var s4_fam_kids: Dictionary = {}
	var s4_fam_eligible: Array = []
	var sect_med_bonus: Dictionary = {}
	var inh_box: Array = [null]
	var mort_rng := RandomNumberGenerator.new()
	var mort_pfx_h: int = RngUtils.stable_hash("s2_mort:%s:%d:" % [seed_str, abs_season]) if mort_mult > 1.0 else 0

	for sl in living_slots_snap:
		var pv: Variant = slot_recs[sl]
		if not (pv is Dictionary):
			continue
		var p: Dictionary = pv as Dictionary
		if not bool(p.get("alive", false)):
			continue
		var is_beast: bool = bool(p.get("is_beast", false))
		var r_idx: int = reg_idx_arr[sl] if sl < reg_idx_arr.size() else -1
		var s_idx: int = sect_idx_arr[sl] if sl < sect_idx_arr.size() else -1
		var pl_idx: int = place_idx_arr[sl] if sl < place_idx_arr.size() else -1
		if bool(p.get("is_player", false)):
			if not is_beast and r_idx >= 0 and r_idx < n_regs:
				reg_heads_flat[r_idx * r_count + clampi(int(p.get("realm_index", 0)), 0, max_realm_idx)] += 1
				reg_pop_flat[r_idx] += 1
			continue
		if is_beast and player_id != "" and str(p.get("owner_id", "")) == player_id:
			continue

		var new_age: float = float(p.get("age", 0.0)) + season_years
		p["age"] = new_age

		var nt_v: Variant = p.get("npc_traits")
		var has_nt: bool = nt_v is Dictionary and not (nt_v as Dictionary).is_empty()
		var nt: Dictionary = nt_v as Dictionary if has_nt else {}
		if has_nt:
			var need_fade: bool = false
			var gained_v: Variant = nt.get("gained")
			if gained_v is Array:
				for ge in gained_v as Array:
					if int((ge as Dictionary).get("expires", 0)) <= abs_season:
						need_fade = true
						break
			if not need_fade:
				var cop: Variant = nt.get("coping")
				if cop is Dictionary and not (cop as Dictionary).is_empty():
					var cd: Dictionary = cop as Dictionary
					if not bool(cd.get("hardened", false)) and cd.has("expires") and int(cd["expires"]) <= abs_season:
						need_fade = true
			if need_fade:
				NpcTraits.fade(p, abs_season, _gd, _db)

		var pid_s: String = str(p["id"])
		var realm_index: int = clampi(int(p.get("realm_index", 0)), 0, max_realm_idx)
		var stage: int = int(p.get("stage", 0))
		var base_life: float = beast_lifespans[realm_index] if is_beast else realm_lifespans[realm_index]
		if not is_beast and new_age >= 0.92 * maxf(1.0, base_life):
			p["aged_old"] = true
		var lb_v: Variant = p.get("lifespan_bonus")
		var lifespan: float = (
			base_life
			if (lb_v == null or float(lb_v) == 0.0)
			else (base_life + CultivationRules.lifespan_bonus_curved(_gd, realm_index, float(lb_v)))
		)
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

		var eff_lifespan: float = effective_lifespan_for_mortality(lifespan, mort_mult)
		var should_die: bool = new_age >= eff_lifespan
		var is_waning: bool = (eff_lifespan - new_age) <= waning_share * eff_lifespan + 1e-6
		if not should_die and not is_beast and mort_mult > 1.0:
			var haz_p: float = organic_mortality_hazard_prob(mort_mult, is_waning)
			if haz_p > 0.0:
				mort_rng.seed = RngUtils.stable_hash_continue(mort_pfx_h, pid_s)
				if mort_rng.randf() < haz_p:
					should_die = true
		if should_die:
			if not is_beast and realm_index >= 4 and living_ht > 0:
				living_ht -= 1
			if inh_box[0] == null:
				inh_box[0] = _db.inheritance_index()
			news.append_array(_demographics.old_age_death(p, year, season, null, inh_box[0], money))
			continue

		if not is_beast and has_traits_file:
			var raw_h: Variant = nt.get("health")
			var has_waning: bool = (
				(raw_h as Array).has("waning_years")
				if raw_h is Array
				else ((raw_h as String) == "waning_years" if raw_h is String else false)
			)
			if (
				is_waning != has_waning
				and NpcTraits.update_waning(_gd, p, new_age, eff_lifespan)
				and waning_touches_slots
				and realm_index >= 2
				and str(p.get("natal_item_id", "")) != ""
			):
				BuildGenerator.sync_natal_pause(_db, _gd, tree_ref_s2, pid_s, abs_season)

		var beast_owner_rec: Dictionary = {}
		if not is_beast:
			cultivators += 1
		else:
			var b_oid: String = str(p.get("owner_id", ""))
			if b_oid == "":
				continue
			beast_owner_rec = _db.peek_record("people", b_oid)
			if beast_owner_rec.is_empty() or not bool(beast_owner_rec.get("alive", false)):
				p["owner_id"] = ""
				p["is_natal"] = false
				p["bond_years"] = 0.0
				_db.put("people", p)
				continue

		var sid_v: Variant = p.get("sect_id")
		var sid_p: String = sid_v if sid_v is String else ("" if sid_v == null else str(sid_v))
		if stage < realm_max_stages[realm_index]:
			var tie_pct: float = 0.0
			var tr_v: Variant = p.get("tie_rows")
			if tr_v is Array:
				for r in tr_v as Array:
					if (r as Dictionary).get("stat") == "cultivation_speed_pct":
						tie_pct += float((r as Dictionary).get("value", 0.0))
			if not is_beast:
				tie_pct += _db.s2_extra_cult_pct(p)
			var tp_mult: float = 1.0
			if not is_beast:
				if not tp_use_formula:
					tp_mult = tp_inv_mean_s
				else:
					var n_eff: int = n_eff_arr[sl] if sl < n_eff_arr.size() else 0
					var lut_idx: int = (n_eff * r_count + realm_index) * stage_stride + clampi(stage, 0, stage_stride - 1)
					var root_f: float = tp_curve_lut[lut_idx] if (lut_idx >= 0 and lut_idx < tp_curve_lut.size()) else 1.0
					var ssq_f: float = sect_seat_q_arr[s_idx] if (s_idx >= 0 and s_idx < sect_seat_q_arr.size()) else -1.0
					var pq_f: float = place_q_arr[pl_idx] if (pl_idx >= 0 and pl_idx < place_q_arr.size()) else 1.0
					var q_clamped: float = ssq_f if ssq_f >= 0.0 else maxf(pq_f, 0.1)
					var ratio_tp: float = maxf(root_f * q_clamped, 1e-9) * tp_inv_mean_raw
					tp_mult = (
						clampf(sqrt(ratio_tp) if tp_is_sqrt else pow(ratio_tp, tp_gamma), tp_m_lo, tp_m_hi)
						* tp_inv_mean_s
					)
			var p_stage: float = minf(stage_chance_by_realm[clampi(realm_index, 0, r_count - 1)] * tp_mult, 1.0)
			var em_v: float = (
				econ_by_slot[sl]
				if (has_econ_soa and not is_beast and sl < econ_by_slot.size() and econ_by_slot[sl] >= 0.0)
				else ((1.0 + float(p.get("prov", 0.0))) * (1.0 + float(p.get("stone_boost", 0.0))))
			)
			if rng.randf() < p_stage * em_v * (1.0 + tie_pct * 0.01):
				if not p.has("level_peak"):
					p["level_peak"] = int(
						p.get("level", stage_first_lv[realm_index * stage_stride + clampi(stage, 0, stage_stride - 1)])
					)
				var next_st: int = stage + 1
				p["stage"] = next_st
				p["level"] = stage_first_lv[realm_index * stage_stride + clampi(next_st, 0, stage_stride - 1)]
				if is_beast:
					_builds.refresh_power(pid_s)
				else:
					_builds.on_stage_up(pid_s, seed_str, abs_season, update_power, NAN, p)
		elif (
			realm_index
			< (
				mini(realm_count - 1, int(beast_owner_rec.get("realm_index", 0)) + 1)
				if is_beast
				else (realm_count - 1)
			)
		):
			var fate_v: Variant = p.get("bt_fate")
			var fate: Dictionary
			if fate_v is Dictionary and int((fate_v as Dictionary).get("realm", -1)) == realm_index:
				fate = fate_v as Dictionary
			else:
				var authored: Variant = null if is_beast else ProgressionEdges.authored_fate(p, realm_index)
				fate = (
					{"realm": realm_index, "ok": bool(authored), "authored": true}
					if authored != null
					else {
						"realm": realm_index,
						"ok": rng.randf() < npc_step_chance_total(p, realm_index, sid_p, sect_med_bonus),
					}
				)
				p["bt_fate"] = fate
			var eff_bt_p_cur: float = (
				eff_fated_bt_p * ht_breakthrough_dampener(living_ht, ht_bypass, ht_damp5, ht_damp6)
				if (not is_beast and realm_index == 3)
				else eff_fated_bt_p
			)
			if bool(fate.ok) and rng.randf() < eff_bt_p_cur:
				if not p.has("level_peak"):
					p["level_peak"] = int(
						p.get("level", stage_first_lv[realm_index * stage_stride + clampi(stage, 0, stage_stride - 1)])
					)
				realm_index += 1
				if not is_beast and realm_index == 4:
					living_ht += 1
				p["realm_index"] = realm_index
				_db.mark_hook_dirty(pid_s)
				p["stage"] = 0
				p["level"] = stage_first_lv[realm_index * stage_stride]
				if is_beast:
					_builds.refresh_power(pid_s)
				else:
					_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power)
				var bt_eid_st: String = _demographics.log_event(
					year,
					season,
					"tick_breakthrough",
					texts,
					{"a": pid_s, "realm": realm_names[realm_index], "realm_index": realm_index}
				)
				news.append(bt_eid_st)
				record_breakthrough_memory(p, pid_s, realm_index, bt_eid_st, year, season)

		if is_beast:
			s6_npc_beasts.append(p)
		else:
			var final_rl: int = clampi(realm_index, 0, max_realm_idx)
			var r5_v: int = -1
			if r_idx >= 0 and r_idx < n_regs:
				r5_v = r_idx * r_count + final_rl
				reg_heads_flat[r5_v] += 1
				reg_np_heads_flat[r5_v] += 1
				reg_pop_flat[r_idx] += 1
			var s5_v: int = 0
			if s_idx >= 0 and s_idx < n_sects:
				var sb_i: int = s_idx * r_count + final_rl
				sect_heads_flat[sb_i] += 1
				s5_v = sb_i + 1
			else:
				soa_loose_recs.append(p)
			soa_recs.append(p)
			soa_rl.append(final_rl)
			soa_sect.append(s_idx)
			soa_reg.append(r_idx)
			soa_s5.append(s5_v)
			soa_r5.append(r5_v)
			soa_slot.append(sl)
			if track_families:
				if new_age >= fam_min_age_s2 and not p.has("cast_key"):
					s4_fam_eligible.append(p)
				var par_sl: int = parent_slot_arr[sl] if sl < parent_slot_arr.size() else -1
				if par_sl >= 0 and par_sl < slot_recs.size() and slot_recs[par_sl] is Dictionary:
					var par_id: String = str((slot_recs[par_sl] as Dictionary)["id"])
					var klist: Variant = s4_fam_kids.get(par_id)
					if klist == null:
						s4_fam_kids[par_id] = [pid_s]
					else:
						(klist as Array).append(pid_s)

	_db.invalidate_people_soa()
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
