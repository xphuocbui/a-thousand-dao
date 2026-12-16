class_name CombatPower
extends RefCounted
## Chiến lực (combat power) — never raised directly; always computed from realm, công pháp, equipped pháp bảo (limited by thần thức), Đạo Đồ and biến dị,

static var _cp_mutex: Mutex = Mutex.new()
static var _cp_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_cfg: Dictionary = {}
static var _last_frozen: bool = false


static func _cp_cfg(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_cp_mutex.lock()
	if (
		gid == _last_gd_id
		and is_instance_id_valid(gid)
		and is_same(instance_from_id(gid), gd)
		and not _last_cfg.is_empty()
	):
		if _last_frozen and is_frz:
			var fast_frz: Dictionary = _last_cfg
			_cp_mutex.unlock()
			return fast_frz
		if is_same(_last_cfg.reg, gd.registry) and is_same(_last_cfg.combat_f, gd.combat()):
			_last_frozen = is_frz
			var fast: Dictionary = _last_cfg
			_cp_mutex.unlock()
			return fast
	var combat_f: Dictionary = gd.combat()
	var hit: Variant = _cp_cache.get(gid)
	if hit is Dictionary and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd):
		var hd: Dictionary = hit as Dictionary
		if is_same(hd.reg, gd.registry) and is_same(hd.combat_f, combat_f):
			_last_gd_id = gid
			_last_cfg = hd
			_last_frozen = is_frz
			_cp_mutex.unlock()
			return hd
	_cp_mutex.unlock()
	var art_f: Dictionary = gd.artifacts_file()
	var attr_f: Dictionary = gd.attributes()
	var realms_f: Dictionary = gd.file("cultivation_realms")
	var cap_f: Dictionary = gd.file("dao_do_capabilities")
	var cp_f: Dictionary = gd.cong_phap_file()
	var cap1_atk_pct: float = 0.0
	for c_raw in Array(cap_f.get("capabilities", [])):
		if c_raw is Dictionary and int((c_raw as Dictionary).get("id", -1)) == 1:
			cap1_atk_pct = float(Dictionary((c_raw as Dictionary).get("params", {})).get("attack_pct", 0.0))
			break
	var tiers_raw: Array = Array(cp_f.get("tiers", []))
	var tier_power_mult := PackedFloat64Array()
	tier_power_mult.resize(tiers_raw.size())
	for ti in tiers_raw.size():
		tier_power_mult[ti] = float((tiers_raw[ti] as Dictionary).get("power_mult", 1.0))
	var beast_f: Dictionary = combat_f.get("beast", {}) if combat_f.get("beast") is Dictionary else {}
	var beast_pm_raw: Variant = beast_f.get("power_mult_by_realm", null)
	var beast_pm_by_realm := PackedFloat64Array()
	if beast_pm_raw is Array:
		var b_arr: Array = beast_pm_raw as Array
		beast_pm_by_realm.resize(b_arr.size())
		for bi in b_arr.size():
			beast_pm_by_realm[bi] = float(b_arr[bi])
	var out := {
		"reg": gd.registry,
		"combat_f": combat_f,
		"art_f": art_f,
		"power": combat_f.get("power", {}),
		"duel": combat_f.get("duel", {}),
		"beast": beast_f,
		"beast_power_mult": float(beast_f.get("power_mult", 1.1)),
		"beast_power_mult_by_realm": beast_pm_by_realm,
		"derived": attr_f.get("derived", {}),
		"art_equip": art_f.get("equip", {}),
		"realms": Array(realms_f.get("realms", [])),
		"ladder": realms_f.get("ladder", {}),
		"cap1_attack_pct": cap1_atk_pct,
		"no_tech_power": float(cp_f.get("no_tech_power", 0.5)),
		"power_layer_floor": float(cp_f.get("power_layer_floor", 0.5)),
		"tier_power_mult": tier_power_mult,
		"strength_comp_mean": float(cp_f.get("strength_comp_mean", 50.0)),
		"strength_comp_divisor": float(cp_f.get("strength_comp_divisor", 100.0)),
	}
	_cp_mutex.lock()
	if _cp_cache.size() >= 16:
		var dead: Array = []
		for k_old in _cp_cache:
			if not is_instance_id_valid(int(k_old)) or instance_from_id(int(k_old)) == null:
				dead.append(k_old)
		for k_old in dead:
			_cp_cache.erase(k_old)
		if _cp_cache.size() >= 16:
			_cp_cache.clear()
	_cp_cache[gid] = out
	_last_gd_id = gid
	_last_cfg = out
	_last_frozen = is_frz
	_cp_mutex.unlock()
	return out


## Resolves standalone Spirit Beast combat power multiplier for [param realm_index] from `combat_rules.json:beast`:
## uses `power_mult_by_realm[clampi(realm_index, 0, arr.size() - 1)]` when `power_mult_by_realm` is a non-empty Array,
## else falls back to scalar `power_mult` (default [param fallback]).
static func beast_power_mult(beast_d: Dictionary, realm_index: int, fallback: float = 1.1) -> float:
	var arr_v: Variant = beast_d.get("power_mult_by_realm", null)
	if arr_v is Array and not (arr_v as Array).is_empty():
		var arr: Array = arr_v as Array
		return float(arr[clampi(realm_index, 0, arr.size() - 1)])
	return float(beast_d.get("power_mult", fallback))


## Computes chiến lực. Returns {total, offense, defense, lines, used_artifacts, overflow}.
static func compute(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	var combat_d: Dictionary = gd.combat()
	var cfg: Dictionary = combat_d.get("power", {}) if combat_d.get("power") is Dictionary else {}
	var realm: Dictionary = gd.realm(c.realm_index)
	var base: float = float(realm.get("power_base", 0.0)) * Ladder.stage_mult(gd, c.stage)
	var lines := PackedStringArray()
	lines.append("Realm %s: base %.0f" % [gd.realm_label(c.realm_index, c.stage), base])
	var offense := Breakdown.new("Offense")
	offense.base("Realm share", base * float(cfg.get("base_offense_share", 0.0)))
	var defense := Breakdown.new("Defense")
	defense.base("Realm share", base * float(cfg.get("base_defense_share", 0.0)))
	var main: Dictionary = CongPhap.main_entry(c)
	if not main.is_empty():
		var main_def: Dictionary = main.get("def", {}) if main.get("def") is Dictionary else {}
		offense.add(
			"Công pháp %s" % str(main_def.get("name", "")),
			base * float(cfg.get("cong_phap_share", 0.0)) * CongPhap.tech_power(c, gd, sheet.effective("ngo_tinh", c))
		)
	# Artifacts, limited by the item slots (thần thức adds extra slots) and the single-artifact keystone.
	var control: Dictionary = controlled(c, gd, db, sheet)
	var overflow: Array = Array(control.get("overflow", []))
	for n in artifact_numbers(c, gd, db, sheet, control):
		if not (n is Dictionary):
			continue
		var nd: Dictionary = n as Dictionary
		var n_atk: float = float(nd.get("attack", 0.0))
		var n_def: float = float(nd.get("defense", 0.0))
		if n_atk > 0.0:
			offense.add(str(nd.get("name", "")), n_atk)
		if n_def > 0.0:
			defense.add(str(nd.get("name", "")), n_def)
	for cs in _companion_offense_shares(c, gd, db, sheet, base, cfg):
		if not (cs is Dictionary):
			continue
		var csd: Dictionary = cs as Dictionary
		offense.add(str(csd.get("label", "")), float(csd.get("power", 0.0)))
	offense.add_pct("attack_pct", sheet.total("attack_pct"))
	defense.add_pct("defense_pct", sheet.total("defense_pct"))
	var kh: float = CharacterRules.khi_huyet_max(c, gd, sheet).total
	var ll: float = CharacterRules.linh_luc(c, gd, sheet).total
	var kh_w: float = float(cfg.get("khi_huyet_weight", 0.0))
	var ll_w: float = float(cfg.get("linh_luc_weight", 0.0))
	defense.add("Khí huyết %.0f x %s" % [kh, str(kh_w)], kh * kh_w)
	offense.add("Linh lực %.0f x %s" % [ll, str(ll_w)], ll * ll_w)
	var total := Breakdown.new("Chiến lực")
	total.base("Offense", offense.total)
	total.add("Defense", defense.total)
	var duel_d: Dictionary = combat_d.get("duel", {}) if combat_d.get("duel") is Dictionary else {}
	var floor_v: float = float(duel_d.get("injured_power_floor", 0.0))
	if c.vitality < 1.0:
		total.mul("Injured (khí huyết %d%%)" % int(c.vitality * 100.0), maxf(c.vitality, floor_v))
	if c.is_beast:
		var beast_d: Dictionary = combat_d.get("beast", {}) if combat_d.get("beast") is Dictionary else {}
		total.mul("Yêu thú", maxf(0.01, beast_power_mult(beast_d, c.realm_index, 1.1)))
	lines.append_array(offense.lines())
	lines.append_array(defense.lines())
	lines.append_array(total.lines())
	lines.append(
		(
			"Extra slots %d / %d, the next at thần thức %.0f%s"
			% [
				int(control.get("extra_used", 0)),
				int(control.get("limit", 0)),
				EquipSlots.next_slot_than_thuc(c, gd, sheet),
				("  (past the count: %s)" % ", ".join(overflow)) if not overflow.is_empty() else ""
			]
		)
	)
	return {
		"total": total.total,
		"offense": offense.total,
		"defense": defense.total,
		"lines": lines,
		"used_artifacts": control.get("used", []),
		"overflow": overflow,
		"extra_used": int(control.get("extra_used", 0)),
		"extra_limit": int(control.get("limit", 0))
	}


static func _eval_final_power(
	offense: float,
	defense: float,
	tech_p: float,
	eff_cc: float,
	kh_pct_mul: float,
	ll_pct_mul: float,
	has_cap4: bool,
	realm: Dictionary,
	realm_index: int,
	stage_mult: float,
	vitality: float,
	is_beast: bool,
	cfg: Dictionary,
	ccfg: Dictionary
) -> float:
	var d: Dictionary = ccfg.derived
	var kh: float = maxf(
		1.0, eff_cc * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * kh_pct_mul
	)
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * ll_pct_mul
	if has_cap4:
		ll += float(d.linh_luc_conversion) * kh
	var out_def: float = defense + kh * float(cfg.khi_huyet_weight)
	var out_off: float = offense + ll * float(cfg.linh_luc_weight)
	var total: float = out_off + out_def
	if vitality < 1.0:
		total *= maxf(vitality, float(ccfg.duel.injured_power_floor))
	if is_beast:
		var bpm_arr: PackedFloat64Array = ccfg.beast_power_mult_by_realm
		var bpm: float = (
			bpm_arr[clampi(realm_index, 0, bpm_arr.size() - 1)]
			if not bpm_arr.is_empty()
			else float(ccfg.beast_power_mult)
		)
		total *= maxf(0.01, bpm)
	return total


static func _compute_power_core(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, build_profile: bool
) -> Dictionary:
	var ccfg: Dictionary = _cp_cfg(gd)
	var cfg: Dictionary = ccfg.power
	var realms_arr: Array = ccfg.realms
	var realm: Dictionary = realms_arr[clampi(c.realm_index, 0, realms_arr.size() - 1)]
	var stage_mult: float = pow(
		1.0 + float(ccfg.ladder.stage_power_step), float(clampi(c.stage, 0, Ladder.GREAT_PERFECTION))
	)
	var base: float = float(realm.power_base) * stage_mult
	var base_off_share: float = float(cfg.base_offense_share)
	var offense: float = base * base_off_share
	var defense: float = base * float(cfg.base_defense_share)
	var main: Dictionary = CongPhap.main_entry(c)
	var has_main: bool = not main.is_empty()
	var tech_p: float = float(ccfg.no_tech_power)
	if has_main:
		var ngo: float = sheet.effective("ngo_tinh", c)
		var mdef: Dictionary = main.def
		var t_mults: PackedFloat64Array = ccfg.tier_power_mult
		var t_mult: float = t_mults[clampi(int(mdef.tier), 0, t_mults.size() - 1)] if not t_mults.is_empty() else 1.0
		var p_floor: float = float(ccfg.power_layer_floor)
		var layers_i: int = int(mdef.layers)
		var depth: float = 1.0 if layers_i <= 1 else float(int(main.layer) - 1) / float(layers_i - 1)
		var c_str: float = 1.0 + (ngo - float(ccfg.strength_comp_mean)) / float(ccfg.strength_comp_divisor)
		tech_p = maxf(tech_p, t_mult * (p_floor + (1.0 - p_floor) * depth) * c_str)
		offense += base * float(cfg.cong_phap_share) * tech_p
	var has_caps: bool = not c.capabilities.is_empty()
	var has_cap4: bool = has_caps and c.has_capability(4)
	var want_prof: bool = (
		build_profile
		and c.beasts.is_empty()
		and c.insect_colonies.is_empty()
		and not has_cap4
		and not (has_caps and c.has_capability(25))
		and c.natal_item_id == ""
	)
	var art_atks := PackedFloat64Array()
	var art_defs := PackedFloat64Array()
	if db != null and not c.equipped.is_empty():
		var control: Dictionary
		var cached_arts: Array = []
		if sheet.has_valid_cached_control(c):
			control = sheet.cached_control() as Dictionary
			cached_arts = sheet.cached_control_arts()
		else:
			var cp_pair: Array = controlled_with_arts(c, gd, db, sheet)
			control = cp_pair[0] as Dictionary
			cached_arts = cp_pair[1] as Array
		if want_prof and not (control.overflow as Array).is_empty():
			want_prof = false
		if not (control.used as Array).is_empty():
			var art_res: Array = _collect_artifact_numbers(
				c, gd, db, sheet, control, ccfg, cached_arts, false, want_prof
			)
			offense += float(art_res[0])
			defense += float(art_res[1])
			if want_prof:
				art_atks = art_res[2] as PackedFloat64Array
				art_defs = art_res[3] as PackedFloat64Array
	if db != null and (not c.beasts.is_empty() or not c.insect_colonies.is_empty()):
		offense += _companion_offense_total(c, gd, db, sheet, base, base_off_share)
	var atk_pct: float = sheet.total("attack_pct")
	var atk_mul: float = (1.0 + atk_pct / 100.0) if not is_zero_approx(atk_pct) else 1.0
	offense *= atk_mul
	var def_pct: float = sheet.total("defense_pct")
	var def_mul: float = (1.0 + def_pct / 100.0) if not is_zero_approx(def_pct) else 1.0
	defense *= def_mul
	var eff_cc: float = sheet.effective("can_cot", c)
	var kh_pct_mul: float = sheet.mult("khi_huyet_pct")
	var ll_pct_mul: float = sheet.mult("linh_luc_pct")
	var total: float = _eval_final_power(
		offense,
		defense,
		tech_p,
		eff_cc,
		kh_pct_mul,
		ll_pct_mul,
		has_cap4,
		realm,
		c.realm_index,
		stage_mult,
		c.vitality,
		c.is_beast,
		cfg,
		ccfg
	)
	if not build_profile:
		return {"total": total}
	var prof: Dictionary = {}
	if want_prof:
		prof = {
			"has_main": has_main,
			"tech_p": tech_p,
			"art_atks": art_atks,
			"art_defs": art_defs,
			"atk_mul": atk_mul,
			"def_mul": def_mul,
			"eff_cc": eff_cc,
			"kh_pct_mul": kh_pct_mul,
			"ll_pct_mul": ll_pct_mul,
		}
	return {"total": total, "profile": prof}


## Computes both chiến lực and a stage/realm-invariant power profile for [BuildGenerator] fast stage-up refreshes.
static func compute_total_with_profile(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	return _compute_power_core(c, gd, db, sheet, true)


## Exact arithmetic evaluation of a cached stage/realm-invariant power profile at [param realm_index], [param stage], [param vitality].
static func eval_profile(
	prof: Dictionary, realm_index: int, stage: int, vitality: float, is_beast: bool, gd: GameData
) -> float:
	var ccfg: Dictionary = _cp_cfg(gd)
	var cfg: Dictionary = ccfg.power
	var realms_arr: Array = ccfg.realms
	var realm: Dictionary = realms_arr[clampi(realm_index, 0, realms_arr.size() - 1)]
	var stage_mult: float = pow(1.0 + float(ccfg.ladder.stage_power_step), float(clampi(stage, 0, Ladder.GREAT_PERFECTION)))
	var base: float = float(realm.power_base) * stage_mult
	var offense: float = base * float(cfg.base_offense_share)
	var defense: float = base * float(cfg.base_defense_share)
	var tech_p: float = float(prof.tech_p)
	if bool(prof.has_main):
		offense += base * float(cfg.cong_phap_share) * tech_p
	for a_v in prof.art_atks as PackedFloat64Array:
		offense += a_v
	for d_v in prof.art_defs as PackedFloat64Array:
		defense += d_v
	offense *= float(prof.atk_mul)
	defense *= float(prof.def_mul)
	return _eval_final_power(
		offense,
		defense,
		tech_p,
		float(prof.eff_cc),
		float(prof.kh_pct_mul),
		float(prof.ll_pct_mul),
		false,
		realm,
		realm_index,
		stage_mult,
		vitality,
		is_beast,
		cfg,
		ccfg
	)


## Fast numeric-only chiến lực computation with identical arithmetic to [method compute]
static func compute_total(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> float:
	return float(_compute_power_core(c, gd, db, sheet, false).total)


## Splits the equipped pieces into those that count and those that do not (item-database.md rule 11). No piece costs
static func controlled(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	var single: bool = sheet.has_flag("single_artifact")
	var slots: Dictionary = EquipSlots.assign_numeric(c, gd, db, sheet)
	var used: Array = []
	var overflow: Array = []
	var slot_of: Dictionary = slots.slot_of
	var extra_arr: Array = slots.extra
	var unslotted_arr: Array = slots.unslotted
	var single_extra_id: String = str(extra_arr[0]) if (single and not extra_arr.is_empty()) else ""
	var has_unslotted: bool = not unslotted_arr.is_empty()
	var extra_used: int = 0
	for item_id in c.equipped:
		var sv: Variant = slot_of.get(item_id)
		if sv == null:
			continue
		var is_extra: bool = (sv as String) == EquipSlots.EXTRA
		if (has_unslotted and unslotted_arr.has(item_id)) or (single and is_extra and str(item_id) != single_extra_id):
			overflow.append(item_id)
			continue
		if is_extra:
			extra_used += 1
		used.append(item_id)
	return {"used": used, "overflow": overflow, "slot_of": slot_of, "limit": slots.limit, "extra_used": extra_used}


## Public fast path returning `[control_dict, used_arts_array]` so `StatSheet.build_numeric` and
static func controlled_with_arts(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Array:
	var single: bool = sheet.has_flag("single_artifact")
	var arts_by_id: Dictionary = {}
	var slots: Dictionary = EquipSlots.assign_numeric_with_arts(c, gd, db, sheet, arts_by_id)
	var used: Array = []
	var used_arts: Array = []
	var overflow: Array = []
	var slot_of: Dictionary = slots.slot_of
	var extra_arr: Array = slots.extra
	var unslotted_arr: Array = slots.unslotted
	var single_extra_id: String = str(extra_arr[0]) if (single and not extra_arr.is_empty()) else ""
	var has_unslotted: bool = not unslotted_arr.is_empty()
	var extra_used: int = 0
	for item_id in c.equipped:
		var sv: Variant = slot_of.get(item_id)
		if sv == null:
			continue
		var is_extra: bool = (sv as String) == EquipSlots.EXTRA
		if (has_unslotted and unslotted_arr.has(item_id)) or (single and is_extra and str(item_id) != single_extra_id):
			overflow.append(item_id)
			continue
		if is_extra:
			extra_used += 1
		used.append(item_id)
		used_arts.append(arts_by_id[item_id])
	return [
		{"used": used, "overflow": overflow, "slot_of": slot_of, "limit": slots.limit, "extra_used": extra_used},
		used_arts
	]


static func _collect_artifact_numbers(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	control: Dictionary,
	ccfg: Dictionary,
	used_arts: Array,
	want_records: bool,
	collect_arrays: bool,
	for_ranking: bool = false
) -> Array:
	var single: bool = sheet.has_flag("single_artifact")
	var art_cfg: Dictionary = ccfg.art_f
	var art_eq: Dictionary = ccfg.art_equip
	var el_match_pct: float = float(art_cfg.element_match_bonus_pct)
	var single_mult: float = float(art_eq.single_artifact_keystone_mult)
	var base_mult: float = 1.0 + sheet.total("artifact_power_pct") / 100.0
	var natal_id: String = c.natal_item_id if not c.natal_paused else ""
	var active_natal_mult: float = 1.0
	if natal_id != "":
		var now_s: int = Ties.now(db) if db != null else 0
		active_natal_mult = (
			BuildGenerator.natal_mult_for_ranking(gd, c, now_s)
			if for_ranking
			else BuildGenerator.natal_mult(gd, c, now_s)
		)
	var has_cap1: bool = not c.capabilities.is_empty() and c.has_capability(1)
	var cap1_atk_pct: float = float(ccfg.cap1_attack_pct) if has_cap1 else 0.0
	var base_counts: Dictionary = {}
	if has_cap1 and db != null:
		for eq_id in c.equipped:
			var b_str: String = str(db.get_record("items", eq_id).get("base", ""))
			if b_str != "":
				base_counts[b_str] = int(base_counts.get(b_str, 0)) + 1
	var lc: LinhCan = c.linh_can
	var slot_of: Dictionary = control.slot_of
	var used_ids: Array = control.used
	var has_cached_arts: bool = used_arts.size() == used_ids.size()
	var sum_atk: float = 0.0
	var sum_def: float = 0.0
	var art_atks := PackedFloat64Array()
	var art_defs := PackedFloat64Array()
	var records: Array = []
	for idx in used_ids.size():
		var item_id: Variant = used_ids[idx]
		var art: Dictionary = used_arts[idx] as Dictionary if has_cached_arts else db.get_record("items", item_id)
		var n_mult: float = active_natal_mult if (natal_id != "" and str(item_id) == natal_id) else 1.0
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
		if single and str(slot_of.get(item_id, "")) == EquipSlots.EXTRA:
			mult *= single_mult
		var art_base: String = str(art.get("base", ""))
		if has_cap1 and art_base != "" and int(base_counts.get(art_base, 0)) >= 2:
			mult += cap1_atk_pct / 100.0
		var atk: float = float(art.get("attack", 0.0)) * n_mult * (1.0 + art_atk_pct / 100.0) * mult
		var dfn: float = float(art.get("defense", 0.0)) * n_mult * (1.0 + art_def_pct / 100.0) * mult
		if want_records:
			records.append(
				{"id": item_id, "name": str(art.get("name", "")), "base": art_base, "attack": atk, "defense": dfn}
			)
		else:
			if atk > 0.0:
				sum_atk += atk
				if collect_arrays:
					art_atks.append(atk)
			if dfn > 0.0:
				sum_def += dfn
				if collect_arrays:
					art_defs.append(dfn)
	if want_records:
		return records
	if collect_arrays:
		return [sum_atk, sum_def, art_atks, art_defs]
	return [sum_atk, sum_def]


## The attack and defence of each artifact [param c] controls, as built: the piece's numbers times uncapped
static func artifact_numbers(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, control: Dictionary = {}, for_ranking: bool = false
) -> Array:
	if control.is_empty():
		control = controlled(c, gd, db, sheet)
	return _collect_artifact_numbers(c, gd, db, sheet, control, _cp_cfg(gd), [], true, false, for_ranking)


## Resolves a duel. Win chance = A^k / (A^k + B^k) + (Khí vận A - Khí vận B) x k2, clamped.
static func duel(
	power_a: float, power_b: float, khi_van_a: float, khi_van_b: float, gd: GameData, rng: RandomNumberGenerator
) -> Dictionary:
	var cfg: Dictionary = gd.combat().duel
	var k: float = float(cfg.ratio_exponent)
	var a: float = pow(maxf(power_a, 1.0), k)
	var b: float = pow(maxf(power_b, 1.0), k)
	var chance: float = a / (a + b) + (khi_van_a - khi_van_b) * float(cfg.khi_van_per_point)
	chance = clampf(chance, float(cfg.min_win_chance), float(cfg.max_win_chance))
	var roll: float = rng.randf()
	return {"win": roll < chance, "chance": chance, "roll": roll}


## Companion offense shares derived from v2 [method FighterCompiler.compile_companions] (replaces legacy BeastKeeper.power_shares).
static func _companion_offense_total(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, base: float, base_off_share: float
) -> float:
	if db == null or (c.beasts.is_empty() and c.insect_colonies.is_empty()):
		return 0.0
	var cc: Dictionary = FighterCompiler.compile_companions(c, gd, db, sheet)
	var cp_mult: float = maxf(0.0, 1.0 + sheet.total("companion_power_pct") / 100.0)
	var unit: float = base * base_off_share
	var total: float = 0.0
	for raw_comp in cc.get("companions", []):
		if not (raw_comp is Dictionary):
			continue
		var c_eff: float = float((raw_comp as Dictionary).get("c", 0.0)) * cp_mult
		if c_eff > 0.0:
			total += unit * c_eff
	return total


static func _companion_offense_shares(
	c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, base: float, cfg: Dictionary
) -> Array:
	if db == null or (c.beasts.is_empty() and c.insect_colonies.is_empty()):
		return []
	var cc: Dictionary = FighterCompiler.compile_companions(c, gd, db, sheet)
	var cp_mult: float = maxf(0.0, 1.0 + sheet.total("companion_power_pct") / 100.0)
	var unit: float = base * float(cfg.base_offense_share)
	var out: Array = []
	for raw_comp in cc.get("companions", []):
		if not (raw_comp is Dictionary):
			continue
		var comp: Dictionary = raw_comp as Dictionary
		var c_eff: float = float(comp.get("c", 0.0)) * cp_mult
		if c_eff <= 0.0:
			continue
		var prefix: String = "Linh trùng" if str(comp.get("comp_kind", "")) == "swarm" else "Linh thú"
		var cname: String = str(comp.get("comp_name", comp.get("comp_id", "")))
		out.append({"label": "%s %s" % [prefix, cname], "power": unit * c_eff})
	return out
