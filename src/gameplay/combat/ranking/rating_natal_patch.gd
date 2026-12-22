class_name RatingNatalPatch
extends RefCounted
## Exact Natal-Delta fast-patch, split ephemeral-key cache, and streaming C++ pair-seed helpers for [RatingService].
##
## Preserves 100% bit-exact IEEE-754 parity with [FighterCompiler.character_build_file] + [FightCore.compile_build_file]:
## never buckets or approximates `natal_mult`, self-verifies against the freshly compiled build dict at cache fill time,
## and falls back transparently to full compile on any unsupported flag (`no_ward`, `body_as_L3`, `"x"` arts, `WM_RESERVED`).

const _EMPTY_DICT := {}
const _EMPTY_ARR := []
const _DEFAULT_AUX := ["", ""]
const _PROV_LUT_STRIDE := 16
## Sentinel hash for the default empty 2-slot `aux_tech == ["", ""]` (avoids `Array.hash()` for 95%+ of NPCs).
const _HASH_EMPTY_AUX2 := -9223372036854775805

static var _prov_lut_cache: Dictionary = {}


static func _get_prov_base_lut(service: RatingService, max_r: int) -> PackedFloat64Array:
	var sid: int = service.get_instance_id()
	var ver: String = service._data_version
	var cached_v: Variant = _prov_lut_cache.get(sid, null)
	if cached_v is Array:
		var ca: Array = cached_v as Array
		if (ca[0] as WeakRef).get_ref() == service and int(ca[1]) == max_r and str(ca[2]) == ver:
			return ca[3] as PackedFloat64Array
	if _prov_lut_cache.size() >= 16:
		var drop: Array = []
		for k in _prov_lut_cache:
			if ((_prov_lut_cache[k] as Array)[0] as WeakRef).get_ref() == null:
				drop.append(k)
		for k in drop:
			_prov_lut_cache.erase(k)
	var lut := PackedFloat64Array()
	lut.resize((max_r + 1) * _PROV_LUT_STRIDE)
	for r in range(max_r + 1):
		var base_off: int = r * _PROV_LUT_STRIDE
		for st in _PROV_LUT_STRIDE:
			lut[base_off + st] = service._provisional_base(r, st)
	_prov_lut_cache[sid] = [weakref(service), max_r, ver, lut]
	return lut


## Non-self-capturing default combat sheet callable for [RatingService] (avoids closure ref cycle).
static func default_sheet_fn(gd_r: GameData, db_r: WorldDB) -> Callable:
	return func(c: Character) -> StatSheet: return StatSheet.build_combat(c, gd_r, db_r, null)


## Computes non-natal build signature from already-serialized [param json_s] without a second `JSON.stringify`.
static func non_natal_sig_from_json(
	json_s: String, nat_bucket: int, nat_paused: bool, parts: Array, nat_part_idx: int, hash_fn: Callable
) -> String:
	var np_s: String = "true" if nat_paused else "false"
	var nat_tok: String = '["natal",%d,%s]' % [nat_bucket, np_s]
	var nat_pos: int = json_s.rfind(nat_tok)
	if nat_pos >= 0:
		var rep_s: String = json_s.substr(0, nat_pos) + ('["natal",-1,%s]' % np_s) + json_s.substr(nat_pos + nat_tok.length())
		return str(hash_fn.call(rep_s))
	parts[nat_part_idx] = ["natal", -1, nat_paused]
	return str(hash_fn.call(JSON.stringify(parts, "", true)))


## Runs C++17 `WorldSimBackend.scan_rating_refresh_fast` (with `collect_opts`, provisional LUT, and native
## dead-key sweeps) and merges `needs_gd` + `plan_collect` with 100% bit-exact parity.
## Returns `0` to fall back to GDScript, `1` if native scan ran (GDScript dead sweeps still needed), or `2` if
## native scan AND native dead-key sweeps (`_active_ids`, `_compiled`, `_mirror_baseline_cache`) all completed.
static func run_native_refresh_scan(
	service: RatingService,
	liv: Array,
	ratings_tbl: Dictionary,
	max_r: int,
	season_key: int,
	collecting: bool,
	plan_collect: Dictionary
) -> int:
	if service._db == null or liv.is_empty():
		return 0
	var c_nr: int = int(plan_collect.get("nr", service._n_realms)) if collecting else service._n_realms
	var c_region: String = str(plan_collect.get("region", "")) if collecting else ""
	var c_places: Dictionary = (
		plan_collect.get("places_tbl", _EMPTY_DICT) as Dictionary if collecting else _EMPTY_DICT
	)
	var liv_dict: Dictionary = service._db.living_table_view()
	var collect_opts: Dictionary = {
		"collect": collecting,
		"prov_base_lut": _get_prov_base_lut(service, max_r),
		"prov_stride": _PROV_LUT_STRIDE,
		"skip_by_id": true,
		"living_tbl": liv_dict,
		"sweep_active": service._active_ids,
		"sweep_compiled": service._compiled,
		"sweep_mirror": service._mirror_baseline_cache,
	}
	if collecting:
		var top_mask: int = 0
		for tr_i in service._top_realms:
			var ri_t: int = int(tr_i)
			if ri_t >= 0 and ri_t < 62:
				top_mask |= (1 << ri_t)
		collect_opts["region"] = c_region
		collect_opts["places_tbl"] = c_places
		collect_opts["nr"] = c_nr
		collect_opts["top_realms_mask"] = top_mask
		collect_opts["kd_realm"] = RatingService.KD_REALM
	var nat_scan: Dictionary = WorldSimBackend.scan_rating_refresh_fast(
		liv,
		ratings_tbl,
		service._db.table_view("items"),
		service._db.table_view("people"),
		service._data_version,
		max_r,
		season_key,
		service._now_season(),
		service._spy,
		service._natal_sig_step,
		service._native_sig_fp,
		collect_opts
	)
	if nat_scan.is_empty():
		return 0
	if collecting:
		if (
			not nat_scan.has("by_realm")
			or not nat_scan.has("waiting_hi")
			or not nat_scan.has("waiting_lo")
			or not nat_scan.has("top")
			or not nat_scan.has("kd_fighters")
		):
			return 0
		if (
			(nat_scan["by_realm"] as Array).size() != c_nr
			or (nat_scan["waiting_hi"] as Array).size() != c_nr
			or (nat_scan["waiting_lo"] as Array).size() != c_nr
		):
			return 0
	var needs_gd: Array = nat_scan.get("needs_gd", _EMPTY_ARR) as Array
	var miss_fps: Array = nat_scan.get("miss_fps", _EMPTY_ARR) as Array
	service.sig_cache_hits += int(nat_scan.get("rated_skips", 0))
	var c_wh: Array = nat_scan["waiting_hi"] as Array if collecting else _EMPTY_ARR
	var c_wl: Array = nat_scan["waiting_lo"] as Array if collecting else _EMPTY_ARR
	var c_by_realm: Array = nat_scan["by_realm"] as Array if collecting else _EMPTY_ARR
	var c_top: Array = nat_scan["top"] as Array if collecting else _EMPTY_ARR
	var c_kd: Array = nat_scan["kd_fighters"] as Array if collecting else _EMPTY_ARR
	var c_waiting: int = int(nat_scan.get("waiting_total", 0)) if collecting else 0
	for ni in needs_gd.size():
		var p: Dictionary = needs_gd[ni] as Dictionary
		var pid_v: Variant = p.get("id", "")
		var pid_s: String = pid_v as String if pid_v is String else str(pid_v)
		var r_p: Dictionary = service._refresh_person_fast(p, ratings_tbl, max_r)
		if r_p.is_empty() or r_p.get("state") == RatingService.GONE:
			service._active_ids.erase(pid_s)
			service._native_sig_fp.erase(pid_s)
		elif r_p.get("state") == RatingService.RATED and ni < miss_fps.size() and miss_fps[ni] is Array:
			var fp_arr: Array = miss_fps[ni] as Array
			fp_arr[0] = r_p.get("sig", "")
			service._native_sig_fp[pid_s] = fp_arr
		else:
			service._native_sig_fp.erase(pid_s)
		if collecting and p.get("alive", true) == true and not bool(p.get("is_player", false)):
			var st_c: Variant = r_p.get("state", "")
			if st_c == RatingService.STALE or st_c == RatingService.PROVISIONAL:
				var ri: int = int(p.get("realm_index", 0))
				var r_bkt: int = clampi(ri, 0, c_nr - 1)
				var in_reg: bool = false
				if c_region != "":
					var pl_v: Variant = c_places.get(str(p.get("location_id", "")), null)
					in_reg = pl_v is Dictionary and str((pl_v as Dictionary).get("region_id", "")) == c_region
				if in_reg:
					(c_wh[r_bkt] as Array).append(p)
				else:
					(c_wl[r_bkt] as Array).append(p)
				c_waiting += 1
	if collecting:
		plan_collect["waiting_hi"] = c_wh
		plan_collect["waiting_lo"] = c_wl
		plan_collect["by_realm"] = c_by_realm
		plan_collect["by_id"] = service._db.table_view("people")
		plan_collect["top"] = c_top
		plan_collect["kd_fighters"] = c_kd
		plan_collect["waiting_total"] = c_waiting
	if nat_scan.has("dead_active") and nat_scan.has("dead_comp") and nat_scan.has("dead_mir"):
		var dead_act: Array = nat_scan["dead_active"] as Array
		if not dead_act.is_empty():
			var erase_act: Array = []
			for aid_v in dead_act:
				var aid: String = aid_v if aid_v is String else str(aid_v)
				var p_d: Dictionary = service._db.peek_record("people", aid)
				if p_d.is_empty():
					continue
				if season_key >= 0 and int(p_d.get("joined_season", -1)) == season_key:
					continue
				var gone_rec: Dictionary = service._refresh_person_fast(p_d, ratings_tbl, max_r)
				if gone_rec.is_empty() or str(gone_rec.get("state", "")) == RatingService.GONE:
					erase_act.append(aid_v)
			for aid_v in erase_act:
				service._active_ids.erase(aid_v)
				service._native_sig_fp.erase(aid_v)
		var dead_cmp: Array = nat_scan["dead_comp"] as Array
		if not dead_cmp.is_empty():
			var orphan_cmp: Array = []
			var gone_cmp: Array = []
			for cid_v in dead_cmp:
				if not service._compiled.has(cid_v):
					continue
				var p_c: Dictionary = service._db.peek_record("people", cid_v if cid_v is String else str(cid_v))
				if p_c.is_empty():
					orphan_cmp.append(cid_v)
				elif (
					not (season_key >= 0 and int(p_c.get("joined_season", -1)) == season_key)
					and not bool(p_c.get("alive", true))
				):
					gone_cmp.append(p_c)
			for p_c in gone_cmp:
				service._refresh_person_fast(p_c as Dictionary, ratings_tbl, max_r)
			for cid_v in orphan_cmp:
				service._compiled.erase(cid_v)
		for mid_v in nat_scan["dead_mir"] as Array:
			service._mirror_baseline_cache.erase(mid_v)
		return 2
	return 1


## Order-independent, int-normalized 64-bit hash of a sect/region `halls` Dictionary (`_HASH_EMPTY` when absent/empty).
## When [param combat_hall_kinds] is non-empty, only combat-relevant halls are hashed (mode 2 only when [param uses_formation_power]).
static func halls_hash_tag(
	halls: Variant, combat_hall_kinds: Dictionary = _EMPTY_DICT, uses_formation_power: bool = true
) -> int:
	if not (halls is Dictionary):
		return RatingService._HASH_EMPTY
	var hd: Dictionary = halls as Dictionary
	if hd.is_empty():
		return RatingService._HASH_EMPTY
	var filter_halls: bool = not combat_hall_kinds.is_empty()
	var acc_sum: int = 0
	var acc_xor: int = 0
	var sz: int = 0
	for k in hd:
		var ks: String = k if k is String else str(k)
		if filter_halls:
			var mode: int = int(combat_hall_kinds.get(ks, 0))
			if mode == 0 or (mode == 2 and not uses_formation_power):
				continue
		var kh: int = (ks.hash() * 1000003) ^ (int(hd[k]) * 2654435761)
		acc_sum += kh
		acc_xor ^= kh
		sz += 1
	if sz == 0:
		return RatingService._HASH_EMPTY
	return ((acc_sum & 0xFFFFFFFF) << 32) ^ (acc_xor & 0xFFFFFFFF) ^ (sz << 1)


## Hashes `tie_rows` after excluding non-combat stats from [member RatingService._NON_COMBAT_EPHEMERAL_STATS].
static func _tie_rows_hash_tag(raw_v: Variant) -> int:
	if not (raw_v is Array):
		return RatingService._eph_val_hash_tag(raw_v)
	var a: Array = raw_v as Array
	if a.is_empty():
		return RatingService._HASH_EMPTY
	var combat_rows: Array = []
	for tr_v in a:
		if tr_v is Dictionary and not RatingService._NON_COMBAT_EPHEMERAL_STATS.has(str((tr_v as Dictionary).get("stat", ""))):
			combat_rows.append(tr_v)
	if combat_rows.is_empty():
		return RatingService._HASH_EMPTY
	return RatingService._eph_val_hash_tag(combat_rows)


## Fast structural hash tag for `aux_tech` without calling `Array.hash()` on the common `["", ""]` case.
static func aux_hash_tag(raw_v: Variant) -> int:
	if not (raw_v is Array):
		return RatingService._HASH_EMPTY
	var a: Array = raw_v as Array
	var sz: int = a.size()
	if sz == 0:
		return RatingService._HASH_EMPTY
	if sz == 2 and a[0] is String and a[1] is String:
		var s0: String = a[0] as String
		var s1: String = a[1] as String
		if s0 == "" and s1 == "":
			return _HASH_EMPTY_AUX2
		return ((s0.hash() * 1000003) ^ s1.hash()) << 16 ^ 2
	return (a.hash() << 16) ^ sz


## Builds or refreshes a zero-deep-copy read-only [Character] compile view from a raw `people` record [param d].
## Falls back to [method Character.from_dict] for player records; for NPCs, avoids all `.duplicate(true)` copies
## of `techniques` (including nested `def`), `tie_rows`, `npc_traits`, `equipped`, `equip_slots`, etc.
static func shallow_character_for_compile(d: Dictionary, dst: Character = null) -> Character:
	if bool(d.get("is_player", false)):
		return Character.from_dict(d)
	var c: Character = dst if dst != null else Character.new()
	var lc: LinhCan = c.linh_can
	if lc == null:
		lc = LinhCan.new()
		c.linh_can = lc
	var id_v: Variant = d.get("id", "")
	c.id = id_v if id_v is String else str(id_v)
	var name_v: Variant = d.get("name", "")
	c.name = name_v if name_v is String else str(name_v)
	var gen_v: Variant = d.get("gender", "male")
	c.gender = gen_v if gen_v is String else str(gen_v)
	c.age = float(d.get("age", 16.0))
	var ao_v: Variant = d.get("aged_old", false)
	c.aged_old = ao_v is bool and (ao_v as bool)
	c.alive = bool(d.get("alive", true))
	c.is_player = false
	c.is_beast = bool(d.get("is_beast", false))
	var arch_v: Variant = d.get("archetype", "tan_tu")
	c.archetype = arch_v if arch_v is String else str(arch_v)
	var orig_v: Variant = d.get("origin", "")
	c.origin = orig_v if orig_v is String else str(orig_v)
	var bg_v: Variant = d.get("background", "")
	c.background = bg_v if bg_v is String else str(bg_v)
	c.realm_index = int(d.get("realm_index", 0))
	c.stage = int(d.get("stage", 0))
	c.level = int(d.get("level", 1))
	c.level_peak = int(d.get("level_peak", c.level))
	c.vitality = float(d.get("vitality", 1.0))
	c.dan_doc = clampf(float(d.get("dan_doc", 0.0)), 0.0, 100.0)
	c.tam_ma = clampf(float(d.get("tam_ma", 0.0)), 0.0, 100.0)
	c.has_edge = bool(d.get("has_edge", false))
	c.sealing_exhaustion_seasons = maxi(0, int(d.get("sealing_exhaustion_seasons", 0)))
	c.hoa_than_root_tier = clampi(int(d.get("hoa_than_root_tier", 0)), 0, 5)
	c.sun_dao_tam_realm_gained = maxi(0, int(d.get("sun_dao_tam_realm_gained", 0)))
	var sid_v: Variant = d.get("sect_id", "")
	c.sect_id = sid_v if sid_v is String else str(sid_v)
	var sr_v: Variant = d.get("sect_rank", "")
	c.sect_rank = sr_v if sr_v is String else str(sr_v)
	var loc_v: Variant = d.get("location_id", "")
	c.location_id = loc_v if loc_v is String else str(loc_v)
	var home_v: Variant = d.get("home_id", "")
	c.home_id = home_v if home_v is String else str(home_v)
	var own_v: Variant = d.get("owner_id", "")
	c.owner_id = own_v if own_v is String else str(own_v)
	c.loyalty = int(d.get("loyalty", 0))
	var mt_v: Variant = d.get("main_tech", "")
	c.main_tech = mt_v if mt_v is String else str(mt_v)
	var st_v: Variant = d.get("second_tech", "")
	c.second_tech = st_v if st_v is String else str(st_v)
	var aux_v: Variant = d.get("aux_tech", null)
	c.aux_tech = aux_v as Array if aux_v is Array else _DEFAULT_AUX
	if d.has("natal_item_id") or d.has("natal_seasons") or d.has("natal_paused"):
		var nid_v: Variant = d.get("natal_item_id", "")
		c.natal_item_id = nid_v if nid_v is String else str(nid_v)
		c.natal_seasons = maxi(0, int(d.get("natal_seasons", 0)))
		c.natal_paused = bool(d.get("natal_paused", false))
	elif str(d.get("nurtured_id", "")) != "":
		c.natal_item_id = str(d.get("nurtured_id", ""))
		c.natal_seasons = maxi(0, int(d.get("nurture_years", 0)) * 4)
		c.natal_paused = false
	else:
		c.natal_item_id = ""
		c.natal_seasons = 0
		c.natal_paused = false
	c.natal_base_seasons = maxi(0, int(d.get("natal_base_seasons", 0)))
	c.natal_anchor_season = int(d.get("natal_anchor_season", -1))
	c.natal_attuned_this_season = false
	var tp_v: Variant = d.get("thien_phu", null)
	c.thien_phu = tp_v as Dictionary if tp_v is Dictionary else _EMPTY_DICT
	var lc_v: Variant = d.get("linh_can", null)
	if lc_v is Dictionary:
		var lcd: Dictionary = lc_v as Dictionary
		var el_v: Variant = lcd.get("elements", null)
		lc.elements = el_v as Dictionary if el_v is Dictionary else _EMPTY_DICT
		var va_v: Variant = lcd.get("variants", null)
		lc.variants = va_v as Dictionary if va_v is Dictionary else _EMPTY_DICT
		var rd_v: Variant = lcd.get("road", null)
		lc.road = rd_v as Dictionary if rd_v is Dictionary else _EMPTY_DICT
	else:
		lc.elements = _EMPTY_DICT
		lc.variants = _EMPTY_DICT
		lc.road = _EMPTY_DICT
	lc.rolled = _EMPTY_ARR
	lc.declined = _EMPTY_ARR
	var tech_v: Variant = d.get("techniques", null)
	c.techniques = tech_v as Dictionary if tech_v is Dictionary else _EMPTY_DICT
	var eq_v: Variant = d.get("equipped", null)
	c.equipped = eq_v as Array if eq_v is Array else _EMPTY_ARR
	var sl_v: Variant = d.get("equip_slots", null)
	c.equip_slots = sl_v as Dictionary if sl_v is Dictionary else _EMPTY_DICT
	var tn_v: Variant = d.get("tree_nodes", null)
	if tn_v is Array:
		var tna: Array = tn_v as Array
		if tna.is_empty() or typeof(tna[0]) == TYPE_INT:
			c.tree_nodes = tna
		else:
			var tnc: Array = []
			tnc.resize(tna.size())
			for i in tna.size():
				tnc[i] = int(tna[i])
			c.tree_nodes = tnc
	else:
		c.tree_nodes = _EMPTY_ARR
	var cap_v: Variant = d.get("capabilities", null)
	if cap_v is Array:
		var capa: Array = cap_v as Array
		if capa.is_empty() or typeof(capa[0]) == TYPE_INT:
			c.capabilities = capa
		else:
			var capc: Array = []
			capc.resize(capa.size())
			for i in capa.size():
				capc[i] = int(capa[i])
			c.capabilities = capc
	else:
		c.capabilities = _EMPTY_ARR
	var str_v: Variant = d.get("side_tree_ranks", null)
	c.side_tree_ranks = str_v as Dictionary if str_v is Dictionary else _EMPTY_DICT
	var ddm_v: Variant = d.get("dao_do_masteries", null)
	c.dao_do_masteries = ddm_v as Dictionary if ddm_v is Dictionary else _EMPTY_DICT
	var wu_v: Variant = d.get("ways_unlocked", null)
	c.ways_unlocked = wu_v as Array if wu_v is Array else _EMPTY_ARR
	var wn_v: Variant = d.get("way_nodes_open", null)
	c.way_nodes_open = wn_v as Dictionary if wn_v is Dictionary else _EMPTY_DICT
	var aw_v: Variant = d.get("avatar_way_id", "")
	c.avatar_way_id = (aw_v as String).strip_edges() if aw_v is String else str(aw_v).strip_edges()
	var pcp_v: Variant = d.get("prep_choice_presets", null)
	c.prep_choice_presets = pcp_v as Dictionary if pcp_v is Dictionary else _EMPTY_DICT
	var sja_v: Variant = d.get("stored_jade_art", "")
	c.stored_jade_art = (sja_v as String).strip_edges() if sja_v is String else str(sja_v).strip_edges()
	var sct_v: Variant = d.get("si_chosen_tag", "")
	c.si_chosen_tag = (sct_v as String).strip_edges() if sct_v is String else str(sct_v).strip_edges()
	var cd_v: Variant = d.get("canonical_dao", "")
	c.canonical_dao = (cd_v as String).strip_edges() if cd_v is String else str(cd_v).strip_edges()
	var df_v: Variant = d.get("dao_facet", "")
	c.dao_facet = (df_v as String).strip_edges() if df_v is String else str(df_v).strip_edges()
	var sd_v: Variant = d.get("scripted_dao", null)
	c.scripted_dao = sd_v as Dictionary if sd_v is Dictionary else _EMPTY_DICT
	var pk_v: Variant = d.get("perks", null)
	c.perks = pk_v as Array if pk_v is Array else _EMPTY_ARR
	var trt_v: Variant = d.get("traits", null)
	c.traits = trt_v as Array if trt_v is Array else _EMPTY_ARR
	var nt_v: Variant = d.get("npc_traits", null)
	c.npc_traits = nt_v as Dictionary if nt_v is Dictionary else _EMPTY_DICT
	var tr_v: Variant = d.get("tie_rows", null)
	c.tie_rows = tr_v as Array if tr_v is Array else _EMPTY_ARR
	var tb_v: Variant = d.get("tribulation_buffs", null)
	c.tribulation_buffs = tb_v as Array if tb_v is Array else _EMPTY_ARR
	var qb_v: Variant = d.get("quest_boons", null)
	c.quest_boons = qb_v as Array if qb_v is Array else _EMPTY_ARR
	var ib_v: Variant = d.get("interaction_buffs", null)
	if ib_v == null:
		ib_v = d.get("season_buffs", null)
	c.interaction_buffs = ib_v as Array if ib_v is Array else _EMPTY_ARR
	var fm_v: Variant = d.get("formations", null)
	c.formations = fm_v as Dictionary if fm_v is Dictionary else _EMPTY_DICT
	var sk_v: Variant = d.get("skills", null)
	c.skills = sk_v as Dictionary if sk_v is Dictionary else _EMPTY_DICT
	var bs_v: Variant = d.get("beasts", null)
	c.beasts = bs_v as Array if bs_v is Array else _EMPTY_ARR
	var ic_v: Variant = d.get("insect_colonies", null)
	if ic_v is Array and not (ic_v as Array).is_empty():
		var cols: Array = []
		for raw_col in ic_v as Array:
			if raw_col is Dictionary:
				cols.append(Character.normalize_insect_colony(raw_col as Dictionary))
		c.insect_colonies = cols
	else:
		c.insect_colonies = _EMPTY_ARR
	var fmet_v: Variant = d.get("fight_meters", null)
	c.fight_meters = fmet_v as Dictionary if fmet_v is Dictionary else _EMPTY_DICT
	var if_v: Variant = d.get("interaction_flags", null)
	if if_v == null:
		if_v = d.get("flags", null)
	c.interaction_flags = if_v as Dictionary if if_v is Dictionary else _EMPTY_DICT
	var dg_v: Variant = d.get("diagram", null)
	c._diagram = dg_v as Dictionary if dg_v is Dictionary else _EMPTY_DICT
	c.diagram_preset_foreseen = c._diagram
	c.diagram_preset_ambush = _EMPTY_DICT
	var kd_v: Variant = d.get("known_diagrams", null)
	c.known_diagrams = kd_v as Array if kd_v is Array else _EMPTY_ARR
	c.slotted_talismans = _EMPTY_ARR
	c.slotted_phu_bao = _EMPTY_DICT
	c.talisman_pouch = _EMPTY_ARR
	return c


## Releases all shallow references held by a scratch [Character] compile view at end of `plan_season`.
static func clear_shallow_character(c: Character) -> void:
	if c == null:
		return
	c.thien_phu = _EMPTY_DICT
	if c.linh_can != null:
		c.linh_can.elements = _EMPTY_DICT
		c.linh_can.variants = _EMPTY_DICT
		c.linh_can.road = _EMPTY_DICT
		c.linh_can.rolled = _EMPTY_ARR
		c.linh_can.declined = _EMPTY_ARR
	c.techniques = _EMPTY_DICT
	c.aux_tech = _DEFAULT_AUX
	c.equipped = _EMPTY_ARR
	c.equip_slots = _EMPTY_DICT
	c.tree_nodes = _EMPTY_ARR
	c.capabilities = _EMPTY_ARR
	c.side_tree_ranks = _EMPTY_DICT
	c.dao_do_masteries = _EMPTY_DICT
	c.ways_unlocked = _EMPTY_ARR
	c.way_nodes_open = _EMPTY_DICT
	c.prep_choice_presets = _EMPTY_DICT
	c.scripted_dao = _EMPTY_DICT
	c.perks = _EMPTY_ARR
	c.traits = _EMPTY_ARR
	c.npc_traits = _EMPTY_DICT
	c.tie_rows = _EMPTY_ARR
	c.tribulation_buffs = _EMPTY_ARR
	c.quest_boons = _EMPTY_ARR
	c.interaction_buffs = _EMPTY_ARR
	c.formations = _EMPTY_DICT
	c.skills = _EMPTY_DICT
	c.beasts = _EMPTY_ARR
	c.insect_colonies = _EMPTY_ARR
	c.fight_meters = _EMPTY_DICT
	c.interaction_flags = _EMPTY_DICT
	c._diagram = _EMPTY_DICT
	c.diagram_preset_foreseen = _EMPTY_DICT
	c.diagram_preset_ambush = _EMPTY_DICT
	c.known_diagrams = _EMPTY_ARR


## Populates equipped item ID/hash/size cache arrays for `_compute_build_sig`, reusing `_plan_item_h` during a plan.
static func cache_eq_item_hashes(
	service: RatingService,
	eq_arr: Array,
	items_tbl: Dictionary,
	eq_ids_cache: PackedStringArray,
	eq_hashes_cache: PackedInt64Array,
	eq_sizes_cache: PackedInt32Array
) -> void:
	var eq_n: int = eq_arr.size()
	eq_ids_cache.resize(eq_n)
	eq_hashes_cache.resize(eq_n)
	eq_sizes_cache.resize(eq_n)
	var planning: bool = service._planning
	var plan_item_h: Dictionary = service._plan_item_h
	for i in eq_n:
		var eid: String = eq_arr[i] if eq_arr[i] is String else str(eq_arr[i])
		eq_ids_cache[i] = eid
		if planning and plan_item_h.has(eid):
			var cached_tag: int = int(plan_item_h[eid])
			eq_sizes_cache[i] = cached_tag & 0xFFFFF
			eq_hashes_cache[i] = cached_tag >> 20
			continue
		var it_v: Variant = items_tbl.get(eid, null)
		if it_v is Dictionary:
			var itd: Dictionary = it_v as Dictionary
			var cur_h: int = itd.hash()
			var cur_sz: int = itd.size()
			eq_hashes_cache[i] = cur_h
			eq_sizes_cache[i] = cur_sz
			if planning:
				plan_item_h[eid] = (cur_h << 20) ^ (cur_sz & 0xFFFFF)
		else:
			eq_hashes_cache[i] = 0
			eq_sizes_cache[i] = 0
			if planning:
				plan_item_h[eid] = 0


## Computes `[full_mirror_sig, non_natal_mirror_sig, nat_eff]` for [param person] so mirror baseline
## caches survive seasonal Natal nurture increments without rebuilding [method FighterCompiler.build_swap_baseline].
static func mirror_sig_parts(service: RatingService, person: Dictionary) -> Array:
	var pid_v: Variant = person.get("id", "")
	var pid: String = pid_v if pid_v is String else str(pid_v)
	var sig: String = service.build_sig(person)
	var nn_sig: String = service._non_natal_build_sig(pid, sig)
	var ep: Array = service._compile_ephemeral_parts(person)
	var full_eph: String = str(ep[0])
	var nn_eph: String = str(ep[1])
	var nat_eff: int = int(ep[2])
	return [sig + "|" + full_eph, nn_sig + "|" + nn_eph, nat_eff]


static func _refresh_character_natal(c: Character, d: Dictionary) -> void:
	if d.has("natal_item_id") or d.has("natal_seasons") or d.has("natal_paused"):
		var nid_v: Variant = d.get("natal_item_id", "")
		c.natal_item_id = nid_v if nid_v is String else str(nid_v)
		c.natal_seasons = maxi(0, int(d.get("natal_seasons", 0)))
		c.natal_paused = bool(d.get("natal_paused", false))
	elif str(d.get("nurtured_id", "")) != "":
		c.natal_item_id = str(d.get("nurtured_id", ""))
		c.natal_seasons = maxi(0, int(d.get("nurture_years", 0)) * 4)
		c.natal_paused = false
	else:
		c.natal_item_id = ""
		c.natal_seasons = 0
		c.natal_paused = false
	c.natal_base_seasons = maxi(0, int(d.get("natal_base_seasons", 0)))
	c.natal_anchor_season = int(d.get("natal_anchor_season", -1))
	c.age = float(d.get("age", c.age))
	c.vitality = float(d.get("vitality", c.vitality))
	var loc_v: Variant = d.get("location_id", "")
	c.location_id = loc_v if loc_v is String else str(loc_v)


## Read-only peek of a freshly valid (or exact Natal-fast-patched) cached
## `[code]{profile, build, sig, eph, nn_sig, nat_eff, natal_meta}[/code]` entry for mirror planning,
## returning `{}` when absent, dead, or non-natal-invalidated against the current `people` record in `_db`.
static func peek_compiled_for_mirror(
	service: RatingService, id: String, person_override: Dictionary = _EMPTY_DICT, nat_h: Dictionary = _EMPTY_DICT
) -> Dictionary:
	if service == null or id == "" or not service._compiled.has(id):
		return _EMPTY_DICT
	var hit: Dictionary = service._compiled[id] as Dictionary
	if hit.is_empty() or hit.get("profile", null) == null or not (hit.get("build", null) is Dictionary):
		return _EMPTY_DICT
	var person: Dictionary = person_override
	if person.is_empty() and service._db != null:
		person = service._db.peek_record("people", id)
	if not person.is_empty():
		if not bool(person.get("alive", true)):
			return _EMPTY_DICT
		var cur_sig: String = service.build_sig(person)
		var ep: Array = service._compile_ephemeral_parts(person)
		var cur_eph: String = str(ep[0])
		var cur_nn_eph: String = str(ep[1])
		var cur_nat_eff: int = int(ep[2])
		var cur_nn_sig: String = service._non_natal_build_sig(id, cur_sig)
		if cur_sig == str(hit.get("sig", "")) and cur_eph == str(hit.get("eph", "")):
			return {
				"profile": hit["profile"], "build": hit["build"], "sig": cur_sig, "eph": cur_eph,
				"nn_sig": cur_nn_sig + "|" + cur_nn_eph, "nat_eff": cur_nat_eff,
				"natal_meta": hit.get("natal_meta", _EMPTY_DICT),
			}
		if (
			str(hit.get("non_natal_sig", "")) == cur_nn_sig
			and str(hit.get("non_natal_eph", "")) == cur_nn_eph
			and int(hit.get("nat_eff", -1)) != cur_nat_eff
		):
			var nh: Dictionary = nat_h if not nat_h.is_empty() else plan_native_handles(service)
			if not nh.is_empty():
				var patched: Dictionary = try_fast_patch(nh["core"], nh["nk"], nh["nlib"], hit, cur_nat_eff)
				if bool(patched.get("ok", false)):
					return {
						"profile": patched["profile"], "build": patched["build"], "sig": cur_sig, "eph": cur_eph,
						"nn_sig": cur_nn_sig + "|" + cur_nn_eph, "nat_eff": cur_nat_eff,
						"natal_meta": patched.get("meta", _EMPTY_DICT),
					}
		return _EMPTY_DICT
	elif service._db != null:
		return _EMPTY_DICT
	return {"profile": hit["profile"], "build": hit["build"], "sig": str(hit.get("sig", "")), "eph": str(hit.get("eph", ""))}


## Resolves or updates a cached mirror swap baseline (`{baseline, build_a, prof_a}`) for [param npc],
## preserving 100% bit-exactness while reusing [param baseline]'s item-independent `pre_sheet` across
## seasonal Natal nurture increments (`non_natal_sig + "|" + non_natal_eph` unchanged).
static func resolve_mirror_baseline(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	tree: DaoDoTree,
	baseline_cache: Variant,
	sig_fn: Callable,
	nat_h: Dictionary,
	pre_sig_info: Variant,
	compile_fn: Callable,
	evict_fn: Callable
) -> Dictionary:
	var npc_id: String = str(npc.get("id", ""))
	var has_cache: bool = baseline_cache is Dictionary and npc_id != ""
	var rs_peek: RatingService = sig_fn.get_object() as RatingService if (sig_fn.is_valid() and sig_fn.get_object() is RatingService) else null
	var cur_sig: String = ""
	var cur_nn_sig: String = ""
	var cur_nat_eff: int = 0
	var use_sig: bool = false
	if has_cache:
		if pre_sig_info is Array and (pre_sig_info as Array).size() >= 3:
			var pa: Array = pre_sig_info as Array
			cur_sig = str(pa[0])
			cur_nn_sig = str(pa[1])
			cur_nat_eff = int(pa[2])
			use_sig = cur_sig != ""
		elif pre_sig_info is String and (pre_sig_info as String) != "":
			cur_sig = pre_sig_info as String
			use_sig = true
		elif rs_peek != null:
			var mp: Array = mirror_sig_parts(rs_peek, npc)
			cur_sig = str(mp[0])
			cur_nn_sig = str(mp[1])
			cur_nat_eff = int(mp[2])
			use_sig = true
		elif sig_fn.is_valid():
			cur_sig = str(sig_fn.call(npc))
			use_sig = true
	if has_cache and (baseline_cache as Dictionary).has(npc_id):
		var cached: Dictionary = (baseline_cache as Dictionary)[npc_id] as Dictionary
		var exact_sig: bool = not use_sig or not cached.has("_sig") or str(cached.get("_sig", "")) == cur_sig
		if exact_sig:
			var c_base: Variant = cached.get("baseline", null)
			var c_ba: Variant = cached.get("build_a", cached.get("build", null))
			var c_pa: Variant = cached.get("prof_a", cached.get("profile", null))
			if c_base is Dictionary and c_ba is Dictionary and not (c_ba as Dictionary).is_empty() and c_pa is RefCounted:
				return {"baseline": c_base, "build_a": c_ba, "prof_a": c_pa}
			if c_ba is Dictionary and not (c_ba as Dictionary).is_empty() and c_pa is RefCounted:
				var bl_f: Dictionary = FighterCompiler.build_swap_baseline(npc, gd, db, tree, {"for_ranking": true, "include_diagram": true})
				cached["baseline"] = bl_f
				if use_sig:
					cached["_sig"] = cur_sig
					if cur_nn_sig != "":
						cached["_nn_sig"] = cur_nn_sig
						cached["_nat_eff"] = cur_nat_eff
				return {"baseline": bl_f, "build_a": c_ba, "prof_a": c_pa}
		elif cur_nn_sig != "" and str(cached.get("_nn_sig", "")) == cur_nn_sig and cached.get("baseline", null) is Dictionary:
			var bl_n: Dictionary = cached["baseline"] as Dictionary
			var cb_n: Character = bl_n.get("c_base", null) as Character
			if cb_n != null and cb_n.name == str(npc.get("name", "")):
				_refresh_character_natal(cb_n, npc)
				var build_n: Dictionary = {}
				var prof_n: RefCounted = null
				var meta_n: Dictionary = cached.get("_natal_meta", _EMPTY_DICT) as Dictionary
				if not meta_n.is_empty() and not nat_h.is_empty():
					var patched: Dictionary = try_fast_patch(
						nat_h["core"], nat_h["nk"], nat_h["nlib"],
						{"profile": cached.get("prof_a"), "build": cached.get("build_a"), "natal_meta": meta_n},
						cur_nat_eff
					)
					if bool(patched.get("ok", false)):
						build_n = patched["build"] as Dictionary
						prof_n = patched["profile"] as RefCounted
						meta_n = patched.get("meta", _EMPTY_DICT) as Dictionary
				if prof_n == null and rs_peek != null:
					var rp_n: Dictionary = peek_compiled_for_mirror(rs_peek, npc_id, npc, nat_h)
					if not rp_n.is_empty() and rp_n.get("build") is Dictionary and rp_n.get("profile") is RefCounted:
						build_n = rp_n["build"] as Dictionary
						prof_n = rp_n["profile"] as RefCounted
						meta_n = rp_n.get("natal_meta", _EMPTY_DICT) as Dictionary
				if prof_n == null:
					build_n = FighterCompiler.character_build_file_with_item_swap(
						bl_n, "", "", "", {"for_ranking": true, "include_diagram": true}
					)
					prof_n = compile_fn.call(gd, build_n, nat_h) as RefCounted
				if prof_n != null:
					bl_n["build_a"] = build_n
					cached["build_a"] = build_n
					cached["prof_a"] = prof_n
					cached["_sig"] = cur_sig
					cached["_nat_eff"] = cur_nat_eff
					if not meta_n.is_empty():
						cached["_natal_meta"] = meta_n
					return {"baseline": bl_n, "build_a": build_n, "prof_a": prof_n}
	var baseline: Dictionary = FighterCompiler.build_swap_baseline(npc, gd, db, tree, {"for_ranking": true, "include_diagram": true})
	var build_a: Dictionary = baseline.build_a
	var prof_a: RefCounted = null
	var meta_c: Dictionary = _EMPTY_DICT
	if rs_peek != null:
		var rp_c: Dictionary = peek_compiled_for_mirror(rs_peek, npc_id, npc, nat_h)
		if not rp_c.is_empty() and rp_c.get("profile") is RefCounted:
			prof_a = rp_c["profile"] as RefCounted
			meta_c = rp_c.get("natal_meta", _EMPTY_DICT) as Dictionary
	if prof_a == null:
		prof_a = compile_fn.call(gd, build_a, nat_h) as RefCounted
	if has_cache and prof_a != null:
		var bc_d: Dictionary = baseline_cache as Dictionary
		if use_sig and bc_d.size() >= 512 and not bc_d.has(npc_id):
			evict_fn.call(bc_d, db)
		var ent_c: Dictionary = {"baseline": baseline, "build_a": build_a, "prof_a": prof_a}
		if use_sig:
			ent_c["_sig"] = cur_sig
			if cur_nn_sig != "":
				ent_c["_nn_sig"] = cur_nn_sig
				ent_c["_nat_eff"] = cur_nat_eff
			if not meta_c.is_empty():
				ent_c["_natal_meta"] = meta_c
		bc_d[npc_id] = ent_c
	return {} if prof_a == null else {"baseline": baseline, "build_a": build_a, "prof_a": prof_a}


## Returns cached native FightCore handles (`{core, nk, nlib}`) for reuse by mirror planners, or `{}` if unavailable.
static func plan_native_handles(service: RatingService) -> Dictionary:
	if service == null:
		return _EMPTY_DICT
	if service._plan_native_core != null and service._plan_native_k != null and service._plan_native_lib != null:
		return {"core": service._plan_native_core, "nk": service._plan_native_k, "nlib": service._plan_native_lib}
	if not FightBackend.is_native_available():
		return _EMPTY_DICT
	var core: Object = FightBackend.get_core()
	var nk: RefCounted = NativeFightPack.pack_constants_cached(core, service._k) if core != null else null
	var nlib: RefCounted = NativeFightPack.pack_library_cached(core, nk, service._gd) if nk != null else null
	return {"core": core, "nk": nk, "nlib": nlib} if nlib != null else _EMPTY_DICT


## Extracts exact per-item attack/defense coefficients for [param c]'s Natal treasure from the already-computed
## [param sh] and [param build] after a full compile, self-verifying exact reconstruction before enabling fast-patch.
## Returns an empty Dictionary if fast-patch is ineligible or self-verification fails.
static func build_meta(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sh: StatSheet,
	build: Dictionary,
	nat_eff: int,
	spy: float,
	items_tbl_override: Dictionary = _EMPTY_DICT
) -> Dictionary:
	if c == null or c.is_beast or c.natal_item_id == "" or c.natal_paused or gd == null or db == null:
		return _EMPTY_DICT
	if bool(build.get("no_ward", false)):
		return _EMPTY_DICT
	var natal_k: float = float(gd.file("crafting_refining").get("natal_k", 0.0))
	if natal_k <= 0.0:
		return {"can_patch": true, "noop": true}
	var control: Dictionary = (
		sh.cached_control() as Dictionary
		if (sh != null and sh.has_valid_cached_control(c))
		else CombatPower.controlled(c, gd, db, sh)
	)
	var used_ids: Array = control.get("used", []) as Array
	var n_items: int = used_ids.size()
	var natal_id: String = c.natal_item_id
	var natal_idx: int = -1
	for i in n_items:
		if str(used_ids[i]) == natal_id:
			natal_idx = i
			break
	if natal_idx < 0:
		return {"can_patch": true, "noop": true}

	var ccfg: Dictionary = CombatPower._cp_cfg(gd)
	var art_cfg: Dictionary = ccfg.art_f
	var art_eq: Dictionary = ccfg.art_equip
	var el_match_pct: float = float(art_cfg.element_match_bonus_pct)
	var single_mult: float = float(art_eq.single_artifact_keystone_mult)
	var single: bool = sh.has_flag("single_artifact")
	var base_mult: float = 1.0 + sh.total("artifact_power_pct") / 100.0
	var has_cap1: bool = not c.capabilities.is_empty() and c.has_capability(1)
	var cap1_atk_pct: float = float(ccfg.cap1_attack_pct) if has_cap1 else 0.0
	var items_tbl: Dictionary = items_tbl_override if not items_tbl_override.is_empty() else db.table_view("items")
	var used_arts: Array = sh.cached_control_arts() if (sh != null and sh.has_valid_cached_control(c)) else _EMPTY_ARR
	var has_cached_arts: bool = used_arts.size() == n_items
	var base_counts: Dictionary = {}
	if has_cap1:
		for eq_id in c.equipped:
			var it_bc: Variant = items_tbl.get(eq_id, null)
			var b_str: String = str((it_bc as Dictionary).get("base", "")) if it_bc is Dictionary else ""
			if b_str != "":
				base_counts[b_str] = int(base_counts.get(b_str, 0)) + 1
	var lc: LinhCan = c.linh_can
	var slot_of: Dictionary = control.slot_of
	var active_natal_mult: float = Refinery.natal_mult_for_seasons(gd, nat_eff)

	var item_atks := PackedFloat64Array()
	var item_defs := PackedFloat64Array()
	var item_is_body := PackedByteArray()
	item_atks.resize(n_items)
	item_defs.resize(n_items)
	item_is_body.resize(n_items)

	var raw_atk: float = 0.0
	var raw_def: float = 0.0
	var atk_pct_f: float = 1.0
	var def_pct_f: float = 1.0
	var item_mult: float = 1.0
	var natal_is_body: bool = false

	for idx in n_items:
		var iid: Variant = used_ids[idx]
		var art: Dictionary
		if has_cached_arts:
			art = used_arts[idx] as Dictionary
		else:
			var it_v: Variant = items_tbl.get(iid, null)
			art = it_v as Dictionary if it_v is Dictionary else _EMPTY_DICT
		var is_nat: bool = (idx == natal_idx)
		var n_mult: float = active_natal_mult if is_nat else 1.0
		var el_aff: float = 0.0
		var art_atk_pct: float = 0.0
		var art_def_pct: float = 0.0
		var aff_v: Variant = art.get("affixes")
		if aff_v is Array and not (aff_v as Array).is_empty():
			for a in aff_v as Array:
				var ad: Dictionary = a as Dictionary
				var sc: Variant = ad.get("scope")
				if sc == null or (sc is Array and (sc as Array).is_empty()):
					var st_v: Variant = ad.get("stat", "")
					var st: String = st_v if st_v is String else str(st_v)
					if st == "artifact_attack_pct":
						art_atk_pct += float(ad.get("value", 0.0))
					elif st == "artifact_defense_pct":
						art_def_pct += float(ad.get("value", 0.0))
					elif st == "element_affinity_pct":
						el_aff += float(ad.get("value", 0.0))
		var mod_v: Variant = art.get("modifiers")
		if mod_v is Array and not (mod_v as Array).is_empty():
			for m in mod_v as Array:
				var md: Dictionary = m as Dictionary
				var sc: Variant = md.get("scope")
				if sc == null or (sc is Array and (sc as Array).is_empty()):
					var st_v: Variant = md.get("key", "")
					var st: String = st_v if st_v is String else str(st_v)
					if st == "artifact_attack_pct":
						art_atk_pct += float(md.get("value", 0.0))
					elif st == "artifact_defense_pct":
						art_def_pct += float(md.get("value", 0.0))
					elif st == "element_affinity_pct":
						el_aff += float(md.get("value", 0.0))
		var mult: float = base_mult
		var el: String = str(art.get("element", ""))
		if el != "" and lc.has(el):
			mult += (el_match_pct + el_aff) / 100.0
		if single and str(slot_of.get(iid, "")) == EquipSlots.EXTRA:
			mult *= single_mult
		var art_base: String = str(art.get("base", ""))
		if has_cap1 and art_base != "" and int(base_counts.get(art_base, 0)) >= 2:
			mult += cap1_atk_pct / 100.0
		var r_atk: float = float(art.get("attack", 0.0))
		var r_def: float = float(art.get("defense", 0.0))
		var ap_f: float = 1.0 + art_atk_pct / 100.0
		var dp_f: float = 1.0 + art_def_pct / 100.0
		item_atks[idx] = r_atk * n_mult * ap_f * mult
		item_defs[idx] = r_def * n_mult * dp_f * mult
		var roles: Array = (
			EquipSlots.roles(gd, art) if not art.is_empty() else gd.artifact_base(art_base).get("roles", [])
		)
		var is_b: bool = roles.has("body_gear")
		item_is_body[idx] = 1 if is_b else 0
		if is_nat:
			raw_atk = r_atk
			raw_def = r_def
			atk_pct_f = ap_f
			def_pct_f = dp_f
			item_mult = mult
			natal_is_body = is_b

	var cfg: Dictionary = gd.combat().fighter_gear
	var unit: float = (
		float(gd.realm(c.realm_index).power_base) * sqrt(maxf(1e-9, Ladder.stage_mult(gd, c.stage)))
	)
	var typical: Array = gd.file(FighterCompiler.LIBRARY_FILE).get("typical", [])
	var r: int = clampi(c.realm_index, 0, maxi(0, typical.size() - 1))
	var pools: Dictionary = FighterCompiler.pool_sizes(c, gd, sh, r)
	var flesh_block_term: float = float(cfg.flesh_block) * (float(pools.n_body) * sh.mult("khi_huyet_pct"))
	var had_body_dict: bool = build.has("body") and build["body"] is Dictionary and not (build["body"] as Dictionary).is_empty()

	var meta := {
		"can_patch": true,
		"noop": false,
		"natal_idx": natal_idx,
		"natal_is_body": natal_is_body,
		"had_body_dict": had_body_dict,
		"natal_k": natal_k,
		"spy": maxf(1.0, spy),
		"raw_atk": raw_atk,
		"raw_def": raw_def,
		"atk_pct_f": atk_pct_f,
		"def_pct_f": def_pct_f,
		"item_mult": item_mult,
		"item_atks": item_atks,
		"item_defs": item_defs,
		"item_is_body": item_is_body,
		"unit": unit,
		"layer_gear_scale": float(cfg.layer_gear_scale),
		"ward_gear_scale": float(cfg.ward_gear_scale),
		"gear_block": float(cfg.gear_block),
		"flesh_block_term": flesh_block_term,
	}

	# Self-verify exact reconstruction against the freshly compiled build dict (0 drift guard).
	var chk: Dictionary = compute_patched_values(meta, nat_eff)
	var b_layers: Array = build.get("layers", []) as Array
	if b_layers.size() < 3 or float(b_layers[2]) != float(chk.l3):
		return _EMPTY_DICT
	if natal_is_body:
		if had_body_dict:
			var bd: Dictionary = build["body"] as Dictionary
			var bl: Array = bd.get("layers", []) as Array
			if bl.size() < 2 or float(bl[1]) != float(chk.b_l1):
				return _EMPTY_DICT
			if float(bd.get("block", 0.0)) != float(chk.b_block):
				return _EMPTY_DICT
	else:
		var wd_v: Variant = build.get("ward", null)
		if not (wd_v is Dictionary):
			return _EMPTY_DICT
		var wd: Dictionary = wd_v as Dictionary
		var wl: Array = wd.get("layers", []) as Array
		if wl.size() < 2 or float(wl[1]) != float(chk.w_l1):
			return _EMPTY_DICT
		if (
			float(wd.get("ws_base", 0.0)) != float(chk.ws)
			or float(wd.get("we", 0.0)) != float(chk.ws)
			or float(wd.get("block", 0.0)) != float(chk.w_block)
		):
			return _EMPTY_DICT
	return meta


## Replays the exact IEEE-754 summation order of [method FighterCompiler.gear_layer] and
## [method FighterCompiler.gear_defence] for a new unbucketed [param nat_eff].
static func compute_patched_values(meta: Dictionary, nat_eff: int) -> Dictionary:
	var n_mult: float = (
		1.0 + (float(meta.natal_k) * sqrt(float(nat_eff) / float(meta.spy))) / 100.0 if nat_eff > 0 else 1.0
	)
	var nat_atk: float = float(meta.raw_atk) * n_mult * float(meta.atk_pct_f) * float(meta.item_mult)
	var nat_def: float = float(meta.raw_def) * n_mult * float(meta.def_pct_f) * float(meta.item_mult)
	var item_atks: PackedFloat64Array = meta.item_atks as PackedFloat64Array
	var item_defs: PackedFloat64Array = meta.item_defs as PackedFloat64Array
	var item_is_body: PackedByteArray = meta.item_is_body as PackedByteArray
	var natal_idx: int = int(meta.natal_idx)
	var unit: float = float(meta.unit)
	var n_items: int = item_atks.size()
	var atk_sum: float = 0.0
	var a_w: float = 0.0
	var a_b: float = 0.0
	for i in n_items:
		var ai: float = nat_atk if i == natal_idx else item_atks[i]
		var di: float = nat_def if i == natal_idx else item_defs[i]
		atk_sum += ai
		if item_is_body[i] != 0:
			a_b += di / unit
		else:
			a_w += di / unit
	var lgs: float = float(meta.layer_gear_scale)
	var wgs: float = float(meta.ward_gear_scale)
	var gblk: float = float(meta.gear_block)
	var ws: float = 100.0 * wgs * a_w
	return {
		"l3": 100.0 * atk_sum / unit,
		"a_w": a_w,
		"a_b": a_b,
		"w_l1": 100.0 * lgs * a_w,
		"ws": ws,
		"w_block": float(meta.flesh_block_term) + gblk * minf(a_w, 1.0),
		"b_l1": 100.0 * lgs * a_b,
		"b_block": gblk * a_b,
	}


## Attempts to fast-patch [param hit]'s cached [code]NativeProfile[/code] and build dict for a new [param nat_eff].
## Returns [code]{ok: true, profile, build, meta}[/code] on success, or an empty Dictionary when a full recompile
## is required (fallback on `no_ward`, `body_as_L3`, `"x"` arts, `WM_RESERVED`, body presence transition, etc.).
static func try_fast_patch(
	core: Object, nk: RefCounted, nlib: RefCounted, hit: Dictionary, nat_eff: int
) -> Dictionary:
	if core == null or nk == null or nlib == null or not core.has_method(&"patch_natal_profile"):
		return _EMPTY_DICT
	var meta_v: Variant = hit.get("natal_meta", null)
	if not (meta_v is Dictionary) or (meta_v as Dictionary).is_empty():
		return _EMPTY_DICT
	var meta: Dictionary = meta_v as Dictionary
	if not bool(meta.get("can_patch", false)):
		return _EMPTY_DICT
	var base_prof: Variant = hit.get("profile", null)
	if not NativeFightPack.is_native_profile(base_prof):
		return _EMPTY_DICT
	if bool(meta.get("noop", false)):
		return {"ok": true, "profile": base_prof as RefCounted, "build": hit["build"], "meta": meta}
	var vals: Dictionary = compute_patched_values(meta, nat_eff)
	var natal_is_body: bool = bool(meta.natal_is_body)
	var had_body: bool = bool(meta.had_body_dict)
	if natal_is_body and (float(vals.a_b) > 0.0) != had_body:
		return _EMPTY_DICT
	var patch_ward: bool = not natal_is_body
	var patch_body: bool = natal_is_body and had_body
	var np_v: Variant = core.call(
		&"patch_natal_profile",
		nk,
		nlib,
		base_prof,
		float(vals.l3),
		patch_ward,
		float(vals.w_l1),
		float(vals.ws),
		float(vals.ws),
		float(vals.w_block),
		patch_body,
		float(vals.b_l1),
		float(vals.b_block)
	)
	if not (np_v is RefCounted):
		return _EMPTY_DICT
	var np: RefCounted = np_v as RefCounted
	if str(np.call(&"get_error")) != "":
		return _EMPTY_DICT
	var old_build: Dictionary = hit["build"] as Dictionary
	var new_build: Dictionary = old_build.duplicate(false)
	var new_layers: Array = (old_build["layers"] as Array).duplicate(false)
	new_layers[2] = float(vals.l3)
	new_build["layers"] = new_layers
	if patch_ward:
		var old_w: Dictionary = old_build["ward"] as Dictionary
		var new_w: Dictionary = old_w.duplicate(false)
		var new_wl: Array = (old_w["layers"] as Array).duplicate(false)
		new_wl[1] = float(vals.w_l1)
		new_w["layers"] = new_wl
		new_w["ws_base"] = float(vals.ws)
		new_w["we"] = float(vals.ws)
		new_w["block"] = float(vals.w_block)
		new_build["ward"] = new_w
	if patch_body:
		var old_b: Dictionary = old_build["body"] as Dictionary
		var new_b: Dictionary = old_b.duplicate(false)
		var new_bl: Array = (old_b["layers"] as Array).duplicate(false)
		new_bl[1] = float(vals.b_l1)
		new_b["layers"] = new_bl
		new_b["block"] = float(vals.b_block)
		new_build["body"] = new_b
	return {"ok": true, "profile": np, "build": new_build, "meta": meta}


## Computes `[full_eph, non_natal_eph, nat_eff]` with `non_natal_eph` cached independently of `nat_eff`
## (so steady CF+ NPCs whose only delta is `nat_eff` hit fast-patch cleanly), caches order-independent sect
## `halls` hashes per sect across a plan, eliminates `JSON.stringify` / `_norm_dict` allocations on misses,
## and excludes combat-inert `sealing_exhaustion_seasons` (proven to affect only `cultivation_speed_pct`).
static func compile_ephemeral_parts(
	service: RatingService, person: Dictionary, pid: String, now_s: int, sects_tbl: Dictionary
) -> Array:
	var nat_id_v: Variant = person.get("natal_item_id", "")
	var nat_id: String = nat_id_v if nat_id_v is String else str(nat_id_v)
	var nat_eff: int = BuildGenerator.natal_seasons_eff(person, now_s) if (nat_id != "" and service._db != null) else 0
	var sid_v: Variant = person.get("sect_id", "")
	var sid: String = sid_v if sid_v is String else str(sid_v)
	var fm_raw: Variant = person.get("formations", null)
	var is_pl: bool = bool(person.get("is_player", false))
	var dg_eph_v: Variant = (
		person.get("diagram_preset_foreseen", person.get("diagram", null))
		if is_pl
		else person.get("diagram", null)
	)
	var uses_formation_power: bool = (
		(fm_raw is Dictionary and not (fm_raw as Dictionary).is_empty())
		or (dg_eph_v is Dictionary and not (dg_eph_v as Dictionary).is_empty())
	)
	var h_halls: int = RatingService._HASH_EMPTY
	if sid != "" and not sects_tbl.is_empty() and not service._combat_hall_kinds.is_empty():
		var h_idx: int = 1 if uses_formation_power else 0
		if service._planning and service._plan_sect_halls_h.has(sid):
			var cached_pair: Array = service._plan_sect_halls_h[sid] as Array
			h_halls = int(cached_pair[h_idx])
		else:
			var s_v: Variant = sects_tbl.get(sid, null)
			var h0: int = RatingService._HASH_EMPTY
			var h1: int = RatingService._HASH_EMPTY
			if s_v is Dictionary:
				var halls_v: Variant = (s_v as Dictionary).get("halls", null)
				h0 = halls_hash_tag(halls_v, service._combat_hall_kinds, false)
				h1 = halls_hash_tag(halls_v, service._combat_hall_kinds, true)
			if service._planning:
				service._plan_sect_halls_h[sid] = [h0, h1]
			h_halls = h1 if uses_formation_power else h0
	var has_edge: bool = bool(person.get("has_edge", false))
	var tp_lv: int = 0
	var sk_v: Variant = person.get("skills", null)
	if sk_v is Dictionary:
		var tp_v: Variant = (sk_v as Dictionary).get("tran_phap", null)
		if tp_v is Dictionary:
			tp_lv = int((tp_v as Dictionary).get("level", 0))
		elif tp_v is int or tp_v is float:
			tp_lv = int(tp_v)
	var h_nt: int = RatingService._eph_val_hash_tag(person.get("npc_traits", null))
	var h_tr: int = _tie_rows_hash_tag(person.get("tie_rows", null))
	var h_tb: int = RatingService._eph_val_hash_tag(person.get("tribulation_buffs", null))
	var h_qb: int = RatingService._eph_val_hash_tag(person.get("quest_boons", null))
	var h_ib: int = RatingService._eph_val_hash_tag(person.get("interaction_buffs", null))
	var h_fm: int = RatingService._eph_val_hash_tag(fm_raw)
	var h_st: int = RatingService._eph_val_hash_tag(person.get("side_tree_ranks", null))
	if pid != "":
		var ce_v: Variant = service._eph_cache.get(pid, null)
		if ce_v != null:
			var ce: Array = ce_v as Array
			if (
				sid == str(ce[1])
				and has_edge == bool(ce[2])
				and tp_lv == int(ce[3])
				and h_halls == int(ce[4])
				and h_nt == int(ce[5])
				and h_tr == int(ce[6])
				and h_tb == int(ce[7])
				and h_qb == int(ce[8])
				and h_ib == int(ce[9])
				and h_fm == int(ce[10])
				and h_st == int(ce[11])
			):
				var hit_nn: String = str(ce[0])
				var hit_full: String = hit_nn if nat_eff == 0 else (hit_nn + ":" + str(nat_eff))
				return [hit_full, hit_nn, nat_eff]
	var non_natal_eph: String = "%s|%d|%d|%d|%d|%d|%d|%d|%d|%d|%d" % [
		sid, 1 if has_edge else 0, tp_lv, h_halls, h_nt, h_tr, h_tb, h_qb, h_ib, h_fm, h_st
	]
	if pid != "":
		service._eph_cache[pid] = [
			non_natal_eph, sid, has_edge, tp_lv, h_halls, h_nt, h_tr, h_tb, h_qb, h_ib, h_fm, h_st
		]
	var full_eph: String = non_natal_eph if nat_eff == 0 else (non_natal_eph + ":" + str(nat_eff))
	return [full_eph, non_natal_eph, nat_eff]


## Fills deferred pair fight seeds (`seed < 0`) on [param b] in a single native C++ streaming FNV-1a batch call,
## preserving 100% bit-exact parity with `RngUtils.stable_hash(SeasonBatch.PAIR_KEY % [...])`.
static func fill_pair_seeds(hash_core: Object, b: SeasonBatch) -> void:
	var n: int = b.pairs.size()
	if n == 0:
		return
	if hash_core != null and hash_core.has_method(&"pair_seeds_batch"):
		var a_ids := PackedStringArray()
		var b_ids := PackedStringArray()
		var indices := PackedInt32Array()
		a_ids.resize(n)
		b_ids.resize(n)
		indices.resize(n)
		var any_deferred: bool = false
		for i in n:
			var f: SeasonBatch.PairFight = b.pairs[i]
			if f.seed < 0:
				any_deferred = true
			a_ids[i] = f.a
			b_ids[i] = f.b
			indices[i] = f.index
		if not any_deferred:
			return
		var seeds: PackedInt64Array = hash_core.call(&"pair_seeds_batch", b.game_seed, b.season, a_ids, b_ids, indices)
		if seeds.size() == n:
			for i in n:
				var f2: SeasonBatch.PairFight = b.pairs[i]
				if f2.seed < 0:
					f2.seed = seeds[i]
			return
	for f in b.pairs:
		if f.seed < 0:
			f.seed = RngUtils.stable_hash(SeasonBatch.PAIR_KEY % [b.game_seed, b.season, f.a, f.b, f.index])


## Fast structural fingerprint lookup for [method RatingService.build_sig], using C++ raw-hash short-circuits
## for `techniques` and `thien_phu` before falling back to mastery/khi_van-exempt key loops.
static func try_cached_build_sig(service: RatingService, person: Dictionary, pid: String) -> String:
	var entry_v: Variant = service._sig_cache.get(pid, null)
	if entry_v == null:
		return ""
	var c: Array = entry_v as Array
	if int(person.get("realm_index", 0)) != int(c[RatingService._SC_REALM]):
		return ""
	if int(person.get("stage", 0)) != int(c[RatingService._SC_STAGE]):
		return ""
	if int(person.get("level", 0)) != int(c[RatingService._SC_LEVEL]):
		return ""
	var mt: Variant = person.get("main_tech", "")
	var c_mt: Variant = c[RatingService._SC_MT]
	if typeof(mt) != typeof(c_mt) or mt != c_mt:
		return ""
	var st: Variant = person.get("second_tech", "")
	var c_st: Variant = c[RatingService._SC_ST]
	if typeof(st) != typeof(c_st) or st != c_st:
		return ""
	var nat_id_v: Variant = person.get("natal_item_id", "")
	var nat_id: String = nat_id_v if nat_id_v is String else str(nat_id_v)
	if nat_id != str(c[RatingService._SC_NAT_ID]):
		return ""
	if nat_id != "":
		if bool(person.get("natal_paused", false)) != bool(c[RatingService._SC_NAT_PAUSED]):
			return ""
		var now_s: int = service._plan_now_s if service._planning else (Ties.now(service._db) if service._db != null else 0)
		if service._natal_sig_bucket_fast(person, now_s) != int(c[RatingService._SC_NAT_BUCKET]):
			return ""
	# techniques: direct layer-only check (avoids recursively hashing huge nested `def` dicts + mastery churn)
	var techs_v: Variant = person.get("techniques", null)
	var c_layers: Dictionary = c[RatingService._SC_LAYERS] as Dictionary
	if techs_v is Dictionary:
		var techs: Dictionary = techs_v as Dictionary
		if techs.size() != c_layers.size():
			return ""
		for tk in techs:
			var cl_v: Variant = c_layers.get(tk, null)
			if cl_v == null:
				var ks: String = tk if tk is String else str(tk)
				cl_v = c_layers.get(ks, null)
				if cl_v == null:
					return ""
			var tv: Variant = techs[tk]
			var lv: int = int((tv as Dictionary).get("layer", 0)) if tv is Dictionary else 0
			if lv != int(cl_v):
				return ""
	elif not c_layers.is_empty():
		return ""
	# equipped: verify item IDs and C++ recursive hash+size of each item record (reusing per-plan item hash cache)
	var raw_eq: Variant = person.get("equipped", null)
	var c_eq_ids: PackedStringArray = c[RatingService._SC_EQ_IDS] as PackedStringArray
	if raw_eq is Array:
		var eq_arr: Array = raw_eq as Array
		var eq_n: int = eq_arr.size()
		if eq_n != c_eq_ids.size():
			return ""
		if eq_n > 0:
			var planning: bool = service._planning
			var items_tbl: Dictionary = (
				service._plan_items_tbl
				if planning
				else (service._db.table_view("items") if service._db != null else _EMPTY_DICT)
			)
			var plan_item_h: Dictionary = service._plan_item_h
			var c_eq_h: PackedInt64Array = c[RatingService._SC_EQ_HASHES] as PackedInt64Array
			var c_eq_sz: PackedInt32Array = c[RatingService._SC_EQ_SIZES] as PackedInt32Array
			for i in eq_n:
				var eid_v: Variant = eq_arr[i]
				var eid: String = eid_v if eid_v is String else str(eid_v)
				if eid != c_eq_ids[i]:
					return ""
				var exp_sz: int = c_eq_sz[i]
				var exp_h: int = c_eq_h[i]
				if planning and plan_item_h.has(eid):
					var cached_tag: int = int(plan_item_h[eid])
					if cached_tag != ((exp_h << 20) ^ (exp_sz & 0xFFFFF)):
						return ""
					continue
				var it_v: Variant = items_tbl.get(eid, null)
				if it_v is Dictionary:
					var itd: Dictionary = it_v as Dictionary
					var cur_sz: int = itd.size()
					var cur_h: int = itd.hash()
					if planning:
						plan_item_h[eid] = (cur_h << 20) ^ (cur_sz & 0xFFFFF)
					if cur_sz != exp_sz or cur_h != exp_h:
						return ""
				else:
					if planning:
						plan_item_h[eid] = 0
					if exp_sz != 0:
						return ""
	elif not c_eq_ids.is_empty():
		return ""
	# thien_phu: fast C++ raw-hash short-circuit, falling back to non-khi_van compare when khi_van changed
	var raw_tp: Variant = person.get("thien_phu", null)
	var c_tal: Dictionary = c[RatingService._SC_TALENTS] as Dictionary
	if raw_tp is Dictionary:
		var td: Dictionary = raw_tp as Dictionary
		var tp_raw_h: int = td.hash()
		if tp_raw_h != int(c[RatingService._SC_TP_RAW_H]):
			var exp_n: int = td.size() - (1 if td.has("khi_van") else 0)
			if exp_n != c_tal.size():
				return ""
			for tk in td:
				var tks: String = tk if tk is String else str(tk)
				if tks == "khi_van":
					continue
				if not c_tal.has(tks):
					return ""
				var tv2: Variant = td[tk]
				var cv2: Variant = c_tal[tks]
				if typeof(tv2) == TYPE_FLOAT:
					var tf: float = tv2
					var nv: Variant = int(tf) if (is_finite(tf) and tf == floorf(tf) and absf(tf) < 1e15) else tf
					if typeof(nv) != typeof(cv2) or nv != cv2:
						return ""
				elif typeof(tv2) != typeof(cv2) or tv2 != cv2:
					return ""
			c[RatingService._SC_TP_RAW_H] = tp_raw_h
	elif not c_tal.is_empty():
		return ""
	# container hash+size checks (zero allocations, C++ recursive hash)
	var h_empty: int = RatingService._HASH_EMPTY
	var v_lc: Variant = person.get("linh_can", null)
	var h_lc: int = ((v_lc as Dictionary).hash() << 16) ^ (v_lc as Dictionary).size() if (v_lc is Dictionary and not (v_lc as Dictionary).is_empty()) else h_empty
	if h_lc != int(c[RatingService._SC_LC_H]):
		return ""
	var h_aux: int = aux_hash_tag(person.get("aux_tech", null))
	if h_aux != int(c[RatingService._SC_AUX_H]):
		return ""
	var v_sl: Variant = person.get("equip_slots", null)
	var h_sl: int = ((v_sl as Dictionary).hash() << 16) ^ (v_sl as Dictionary).size() if (v_sl is Dictionary and not (v_sl as Dictionary).is_empty()) else h_empty
	if h_sl != int(c[RatingService._SC_SLOTS_H]):
		return ""
	var v_tr: Variant = person.get("tree_nodes", null)
	var h_tr: int = ((v_tr as Array).hash() << 16) ^ (v_tr as Array).size() if (v_tr is Array and not (v_tr as Array).is_empty()) else h_empty
	if h_tr != int(c[RatingService._SC_TREE_H]):
		return ""
	var v_cp: Variant = person.get("capabilities", null)
	var h_cp: int = ((v_cp as Array).hash() << 16) ^ (v_cp as Array).size() if (v_cp is Array and not (v_cp as Array).is_empty()) else h_empty
	if h_cp != int(c[RatingService._SC_CAPS_H]):
		return ""
	var v_pk: Variant = person.get("perks", null)
	var h_pk: int = ((v_pk as Array).hash() << 16) ^ (v_pk as Array).size() if (v_pk is Array and not (v_pk as Array).is_empty()) else h_empty
	if h_pk != int(c[RatingService._SC_PERKS_H]):
		return ""
	var dg_v: Variant = (
		person.get("diagram_preset_foreseen", null)
		if (bool(person.get("is_player", false)) and person.has("diagram_preset_foreseen"))
		else person.get("diagram", null)
	)
	var h_dg: int = ((dg_v as Dictionary).hash() << 16) ^ (dg_v as Dictionary).size() if (dg_v is Dictionary and not (dg_v as Dictionary).is_empty()) else h_empty
	if h_dg != int(c[RatingService._SC_DG_H]):
		return ""
	var skills_v: Variant = person.get("skills", null)
	var ngu_thu_lv: int = 0
	if skills_v is Dictionary:
		var nt_v: Variant = (skills_v as Dictionary).get("ngu_thu", null)
		if nt_v is Dictionary:
			ngu_thu_lv = int((nt_v as Dictionary).get("level", 0))
		elif nt_v is int or nt_v is float:
			ngu_thu_lv = int(nt_v)
	if ngu_thu_lv != int(c[RatingService._SC_NGU_THU]):
		return ""
	var raw_beasts_v: Variant = person.get("beasts", null)
	var has_beasts: bool = raw_beasts_v is Array and not (raw_beasts_v as Array).is_empty()
	var raw_cols_v: Variant = person.get("insect_colonies", null)
	var has_cols: bool = raw_cols_v is Array and not (raw_cols_v as Array).is_empty()
	if not has_beasts and not has_cols:
		if not bool(c[RatingService._SC_NO_COMP]):
			return ""
	else:
		if bool(c[RatingService._SC_NO_COMP]):
			return ""
		if service._companion_sig(person) != (c[RatingService._SC_COMP_SIG] as Array):
			return ""
	var v_wu: Variant = person.get("ways_unlocked", null)
	var h_wu: int = ((v_wu as Array).hash() << 16) ^ (v_wu as Array).size() if (v_wu is Array and not (v_wu as Array).is_empty()) else h_empty
	if h_wu != int(c[RatingService._SC_WAYS_U_H]):
		return ""
	var v_wn: Variant = person.get("way_nodes_open", null)
	var h_wn: int = ((v_wn as Dictionary).hash() << 16) ^ (v_wn as Dictionary).size() if (v_wn is Dictionary and not (v_wn as Dictionary).is_empty()) else h_empty
	if h_wn != int(c[RatingService._SC_WAY_N_H]):
		return ""
	var raw_aw: Variant = person.get("avatar_way_id", "")
	var aw_s: String = ""
	if raw_aw is String:
		if (raw_aw as String) != "":
			aw_s = (raw_aw as String).strip_edges()
	elif raw_aw != null:
		aw_s = str(raw_aw).strip_edges()
	if aw_s != str(c[RatingService._SC_AVATAR]):
		return ""
	var v_ms: Variant = person.get("dao_do_masteries", null)
	var h_ms: int = ((v_ms as Dictionary).hash() << 16) ^ (v_ms as Dictionary).size() if (v_ms is Dictionary and not (v_ms as Dictionary).is_empty()) else h_empty
	if h_ms != int(c[RatingService._SC_MAST_H]):
		return ""
	var raw_if: Variant = person.get("interaction_flags", null)
	if raw_if is Dictionary and not (raw_if as Dictionary).is_empty():
		var ifd: Dictionary = raw_if as Dictionary
		var v_ag: Variant = ifd.get("art_guards", null)
		var h_ag: int = ((v_ag as Dictionary).hash() << 16) ^ (v_ag as Dictionary).size() if (v_ag is Dictionary and not (v_ag as Dictionary).is_empty()) else h_empty
		if h_ag != int(c[RatingService._SC_AG_H]):
			return ""
		var v_po: Variant = ifd.get("plain_order", null)
		var h_po: int = ((v_po as Array).hash() << 16) ^ (v_po as Array).size() if (v_po is Array and not (v_po as Array).is_empty()) else h_empty
		if h_po != int(c[RatingService._SC_PO_H]):
			return ""
	elif int(c[RatingService._SC_AG_H]) != h_empty or int(c[RatingService._SC_PO_H]) != h_empty:
		return ""
	return str(c[RatingService._SC_SIG])
