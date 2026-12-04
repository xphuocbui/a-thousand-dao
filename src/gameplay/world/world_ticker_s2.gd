extends RefCounted
## Stage-2 native people simulation runner, lookup tables, and sparse event handlers
## for [WorldTicker].

const _WorldSimBackend = preload("res://src/gameplay/world/world_sim_backend.gd")
const _Demographics = preload("res://src/gameplay/world/world_ticker_demographics.gd")

var _gd: GameData
var _db: WorldDB
var _builds: BuildGenerator
var _demographics: _Demographics
## Cached per-GameData lookup tables for S2_people (lifespans, ladder, perks, progression edges).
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
	waning_touches_slots = NpcTraits.trait_touches_artifact_slots(_gd, "waning_years") if _gd.registry.has_file(NpcTraits.FILE) else false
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
			if vars_v is Dictionary:
				var bd: int = (vars_v as Dictionary).size()
				if bd > 0:
					score_total += minf(float(bd) * pe_sr_pv, pe_sr_vm)
	var rank_v: Variant = p.get("sect_rank")
	if rank_v != null:
		var rk_s: String = rank_v if rank_v is String else str(rank_v)
		var rw: Variant = pe_sect_rank.get(rk_s)
		if rw != null:
			score_total += float(rw)
	if p.get("background") == "rich_family":
		score_total += pe_rich_w
	var pks_v: Variant = p.get("perks")
	if pks_v is Array and not (pks_v as Array).is_empty():
		for raw_pk in pks_v as Array:
			var pks: String = raw_pk if raw_pk is String else str(raw_pk)
			if perk_valid.has(pks):
				score_total += pe_bless_w
	var gi: int = clampi(realm_index, 0, pe_gate_lo.size() - 1)
	var lo: float = pe_gate_lo[gi]
	var hi: float = pe_gate_hi[gi]
	var total: float = lo
	var e_clamped: float = minf(score_total, 1.0)
	if e_clamped > 0.0:
		total += pow(e_clamped, pe_gate_pow[gi]) * (hi - lo)
	var caps_v: Variant = p.get("capabilities")
	if caps_v is Array and not (caps_v as Array).is_empty() and not cap_p_step_add.is_empty():
		for raw_c in caps_v as Array:
			var cv: Variant = cap_p_step_add.get(int(raw_c))
			if cv != null:
				total += float(cv)
	if sid_p != "" and pe_med_step != 0.0:
		var mb: Variant = sect_med_bonus.get(sid_p)
		if mb == null:
			var ch: int = ProvinceBuildings.sect_hall(_db, sid_p, "meditation_chamber")
			var mb_f: float = pe_med_step * float(ch) if ch > 0 else 0.0
			sect_med_bonus[sid_p] = mb_f
			if mb_f != 0.0:
				total += mb_f
		else:
			var mb_f2: float = float(mb)
			if mb_f2 != 0.0:
				total += mb_f2
	return clampf(total, lo, hi)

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
	news.append_array(_demographics.old_age_death(p, year, season, null, inh_box[0], money))

func _s2_apply_waning(sl: int, lifespan: float, slot_recs: Array, waning_touches_slots: bool, tree_ref_s2: DaoDoTree, abs_season: int) -> void:
	_db.sync_age_slot(sl)
	var p: Dictionary = slot_recs[sl]
	var new_age: float = _db.get_s2_age_slot(sl)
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
	var st_stride: int = stage_stride
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", stage_first_lv[rl_s * st_stride + clampi(old_stage, 0, st_stride - 1)]))
	var next_st: int = old_stage + 1
	p["stage"] = next_st
	p["level"] = stage_first_lv[rl_s * st_stride + clampi(next_st, 0, st_stride - 1)]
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
	var st_stride: int = stage_stride
	if not p.has("level_peak"):
		p["level_peak"] = int(p.get("level", stage_first_lv[old_rl * st_stride + clampi(old_st, 0, st_stride - 1)]))
	var new_rl: int = old_rl + 1
	p["realm_index"] = new_rl
	_db.mark_hook_dirty(pid_s)
	p["stage"] = 0
	p["level"] = stage_first_lv[new_rl * st_stride]
	if is_b:
		_builds.refresh_power(pid_s)
	else:
		_builds.on_breakthrough(pid_s, seed_str, abs_season, update_power)
	news.append(_demographics.log_event(year, season, "tick_breakthrough", texts, {"a": pid_s, "realm": realm_names[new_rl], "realm_index": new_rl}))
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
	tree_ref_s2: DaoDoTree,
	batch_runner: Callable = Callable()
) -> Dictionary:
	# 1. Sync WorldDB persistent People Sim SoA in O(dirty) (or O(N) once on cold start / geo change).
	if _db.is_people_soa_current(_gd, player_id):
		_db.ensure_people_soa()
	else:
		_db.ensure_people_soa({"gd": _gd, "player_id": player_id})

	# If to_dict() / flush_econ_fields() flushed deferred prov/stone_boost onto dicts between ticks, refresh prov_sb_mult.
	if s2_saw_econ_dirty and not _db.is_econ_dirty():
		s2_saw_econ_dirty = false
		_db.refresh_s2_prov_sb_from_econ()

	var place_q_arr: PackedFloat64Array = tp_ctx["place_q_arr"] as PackedFloat64Array if tp_ctx.has("place_q_arr") else TalentPlace.place_q_packed(_gd, _db, tp_q_cache)
	var sect_seat_q_arr: PackedFloat64Array = tp_ctx["sect_seat_q_arr"] as PackedFloat64Array if tp_ctx.has("sect_seat_q_arr") else TalentPlace.sect_seat_q_packed(_db, place_q_arr)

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
		if s2_econ_by_slot.size() != n_slots:
			s2_econ_by_slot.resize(n_slots)
		s2_econ_by_slot.fill(-1.0)
		var econ_slots: PackedInt32Array = _db.econ_slots_view()
		if econ_slots.size() == econ_n:
			for ei in econ_n:
				var esl: int = econ_slots[ei]
				if esl >= 0 and esl < n_slots and is_same(slot_recs[esl], econ_recs[ei]):
					s2_econ_by_slot[esl] = econ_mults[ei]
		else:
			for ei in econ_n:
				var erec: Dictionary = econ_recs[ei]
				var esl: int = int(pslot_map.get(erec.id, -1))
				if esl >= 0 and esl < n_slots and is_same(slot_recs[esl], erec):
					s2_econ_by_slot[esl] = econ_mults[ei]
		econ_by_slot = s2_econ_by_slot

	# Snapshot _living_slots once before checkpoint loop so resume_idx stays valid even as old_age_death marks people dead.
	var living_slots_snap: PackedInt32Array = _db.living_slots_view().duplicate()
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
		var res_valid: bool = not res.is_empty() and res.has("resume_idx") and res.has("age") and res.has("soa_slot")
		if not res_valid:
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
			}

		var resume_idx: int = int(res.resume_idx)
		var seg_end_excl: int = resume_idx if resume_idx >= 0 else n_living
		var single_fast: bool = (seg_count == 0 and resume_idx < 0)

		var seg_soa_slot: PackedInt32Array = res.soa_slot as PackedInt32Array
		var seg_beast_slots: PackedInt32Array = res.beast_slots as PackedInt32Array
		# Commit Kernel 5 SoA updates back to WorldDB and mark _s2_age_dirty BEFORE sparse handlers.
		_db.commit_s2_step_result(res, living_slots_snap, seg_start, seg_end_excl, single_fast, soa_recs)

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
