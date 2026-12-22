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


func _init(gd: GameData, db: WorldDB, builds: BuildGenerator, demographics: _Demographics) -> void:
	_gd = gd
	_db = db
	_builds = builds
	_demographics = demographics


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
	pe_gate_lo.resize(steps.size())
	pe_gate_hi.resize(steps.size())
	pe_gate_pow.resize(steps.size())
	for i in steps.size():
		var g: Dictionary = steps[i] as Dictionary
		pe_gate_lo[i] = float(g.base)
		pe_gate_hi[i] = float(g.max)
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
	if sid_p != "" and pe_med_step != 0.0:
		var mb: Variant = sect_med_bonus.get(sid_p)
		if mb == null:
			var ch: int = ProvinceBuildings.sect_hall(_db, sid_p, "meditation_chamber")
			mb = pe_med_step * float(ch) if ch > 0 else 0.0
			sect_med_bonus[sid_p] = mb
		if float(mb) != 0.0:
			total += float(mb)
	return clampf(total, lo, hi)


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
	var st_stride: int = stage_stride
	var old_cl: int = clampi(old_stage, 0, st_stride - 1)
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", stage_first_lv[rl_s * st_stride + old_cl]))
	var next_st: int = old_stage + 1
	var next_cl: int = clampi(next_st, 0, st_stride - 1)
	var new_level: int = stage_first_lv[rl_s * st_stride + next_cl]
	p["stage"] = next_st
	p["level"] = new_level
	if sync_slot >= 0:
		_db.sync_age_slot(sync_slot)
	if bool(p.get("is_beast", false)):
		_builds.refresh_power(pid_s)
		return false
	var old_cap_v: Variant = p.get("capabilities")
	var old_cap_len: int = (old_cap_v as Array).size() if old_cap_v is Array else 0
	var old_lc_v: Variant = p.get("linh_can")
	var old_road_len: int = ((old_lc_v as Dictionary).get("road") as Dictionary).size() if (old_lc_v is Dictionary and (old_lc_v as Dictionary).get("road") is Dictionary) else 0
	var old_ways_v: Variant = p.get("ways_unlocked")
	var old_ways_len: int = (old_ways_v as Array).size() if old_ways_v is Array else 0
	_builds.on_stage_up(pid_s, seed_str, abs_season, update_power, NAN, p)
	var new_cap_v: Variant = p.get("capabilities")
	var new_cap_len: int = (new_cap_v as Array).size() if new_cap_v is Array else 0
	var new_lc_v: Variant = p.get("linh_can")
	var new_road_len: int = ((new_lc_v as Dictionary).get("road") as Dictionary).size() if (new_lc_v is Dictionary and (new_lc_v as Dictionary).get("road") is Dictionary) else 0
	var new_ways_v: Variant = p.get("ways_unlocked")
	var new_ways_len: int = (new_ways_v as Array).size() if new_ways_v is Array else 0
	return new_cap_len == old_cap_len and new_road_len == old_road_len and new_ways_len == old_ways_len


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
	news.append(
		_demographics.log_event(
			year, season, "tick_breakthrough", texts, {"a": pid_s, "realm": realm_names[new_rl], "realm_index": new_rl}
		)
	)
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
	if seg_death.is_empty() and (seg_stage.is_empty() or seg_bt.is_empty()):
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
		var econ_slots: PackedInt32Array = _db.econ_slots_view()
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
	var n_living: int = living_slots_snap.size()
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
		s2_params["pe_gate_lo"] = pe_gate_lo
		s2_params["pe_gate_hi"] = pe_gate_hi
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
		s2_params["has_traits_file"] = has_traits_file
		s2_params["track_families"] = track_families
		_db.fill_people_tick_soa_params(s2_params)
		var res: Dictionary
		if use_custom_runner:
			var br_v: Variant = batch_runner.call(s2_params)
			res = br_v as Dictionary if br_v is Dictionary else {}
		elif use_cached_s2:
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
			for tk in ["rng", "slot_recs", "econ_recs", "person_slot"]:
				s2_params.erase(tk)
		else:
			res = _WorldSimBackend.step_s2_people_batch(s2_params)
			s2_params.erase("rng")
		if res.is_empty() or not res.has("resume_idx") or not res.has("age") or not res.has("soa_slot"):
			if seg_count == 0:
				return {"ok": false}
			push_error("WorldTicker._run_s2_people_native: native segment %d failed at resume_idx=%d/%d" % [seg_count, seg_start, n_living])
			return {
				"ok": false, "error": "s2_native_segment_failed", "resume_idx": seg_start, "cultivators": cultivators,
				"soa_slot": soa_slot, "soa_rl": soa_rl, "soa_sect": soa_sect, "soa_reg": soa_reg,
				"soa_s5": soa_s5, "soa_r5": soa_r5, "acc_loose_slots": acc_loose_slots,
				"acc_beast_slots": acc_beast_slots, "acc_fam_elig": acc_fam_elig, "acc_fam_child": acc_fam_child,
				"acc_fam_parent": acc_fam_parent, "reg_heads_flat": reg_heads_flat,
				"reg_np_heads_flat": reg_np_heads_flat, "reg_pop_flat": reg_pop_flat,
				"sect_heads_flat": sect_heads_flat, "inh_idx": inh_box[0], "living_slots_snap": living_slots_snap,
			}
		var resume_idx: int = int(res.resume_idx)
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
	if multi_seg:
		soa_recs = _PruningIndex.gather_slots(slot_recs, soa_slot)
	var s4_fam_kids: Dictionary = {}
	var s4_fam_eligible: Array = []
	if track_families:
		s4_fam_eligible = fam_elig_recs if has_native_gathered else _PruningIndex.gather_slots(slot_recs, acc_fam_elig)
		if has_native_fam_kids:
			s4_fam_kids = native_fam_kids
		else:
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
		"soa_loose_recs": loose_recs if has_native_gathered else _PruningIndex.gather_slots(slot_recs, acc_loose_slots),
		"s6_npc_beasts": beast_recs if has_native_gathered else _PruningIndex.gather_slots(slot_recs, acc_beast_slots),
		"s4_fam_kids": s4_fam_kids,
		"s4_fam_eligible": s4_fam_eligible,
		"reg_heads_flat": reg_heads_flat,
		"reg_np_heads_flat": reg_np_heads_flat,
		"reg_pop_flat": reg_pop_flat,
		"sect_heads_flat": sect_heads_flat,
		"inh_idx": inh_box[0],
	}
