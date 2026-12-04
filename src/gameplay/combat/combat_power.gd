class_name CombatPower
extends RefCounted
## Chiến lực (combat power) — never raised directly; always computed from realm,
## công pháp, equipped pháp bảo (limited by thần thức), Đạo Đồ and biến dị,
## and always shown as a breakdown (pillar: Power Is Built, Not Given).
## Duels compare powers with a ratio curve so vượt cấp is possible only through
## what you built. Data: combat_rules.json, items_artifacts.json.
##
## Usage:
## [codeblock]
## var p: Dictionary = CombatPower.compute(c, gd, db, sheet)
## print(p.total); print("\n".join(p.lines))
## var duel: Dictionary = CombatPower.duel(p.total, enemy_power, 50.0, 40.0, gd, rng)
## [/codeblock]

static var _cp_mutex: Mutex = Mutex.new()
static var _cp_cache: Dictionary = {}
static var _last_gd_id: int = 0
static var _last_cfg: Dictionary = {}
static var _last_frozen: bool = false


static func _cp_cfg(gd: GameData) -> Dictionary:
	var gid: int = gd.get_instance_id()
	var is_frz: bool = gd.is_frozen()
	_cp_mutex.lock()
	if gid == _last_gd_id and is_instance_id_valid(gid) and is_same(instance_from_id(gid), gd) and not _last_cfg.is_empty():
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

	var out := {
		"reg": gd.registry,
		"combat_f": combat_f,
		"art_f": art_f,
		"power": combat_f.get("power", {}),
		"duel": combat_f.get("duel", {}),
		"beast": combat_f.get("beast", {}),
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


## Computes chiến lực. Returns {total, offense, defense, lines, used_artifacts, overflow}.
static func compute(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	var cfg: Dictionary = gd.combat().power
	var realm: Dictionary = gd.realm(c.realm_index)
	var base: float = float(realm.power_base) * Ladder.stage_mult(gd, c.stage)
	var lines := PackedStringArray()
	lines.append("Realm %s: base %.0f" % [gd.realm_label(c.realm_index, c.stage), base])

	var offense := Breakdown.new("Offense")
	offense.base("Realm share", base * float(cfg.base_offense_share))
	var defense := Breakdown.new("Defense")
	defense.base("Realm share", base * float(cfg.base_defense_share))

	var main: Dictionary = CongPhap.main_entry(c)
	if not main.is_empty():
		offense.add("Công pháp %s" % main.def.name, base * float(cfg.cong_phap_share) * CongPhap.tech_power(c, gd, sheet.effective("ngo_tinh", c)))

	# Artifacts, limited by the item slots (thần thức adds extra slots) and the single-artifact keystone.
	var control: Dictionary = controlled(c, gd, db, sheet)
	var overflow: Array = control.overflow
	for n in artifact_numbers(c, gd, db, sheet, control):
		if float(n.attack) > 0.0:
			offense.add(str(n.name), float(n.attack))
		if float(n.defense) > 0.0:
			defense.add(str(n.name), float(n.defense))
	for cs in _companion_offense_shares(c, gd, db, sheet, base, cfg):
		offense.add(str(cs.label), float(cs.power))
	offense.add_pct("attack_pct", sheet.total("attack_pct"))
	defense.add_pct("defense_pct", sheet.total("defense_pct"))

	var kh: float = CharacterRules.khi_huyet_max(c, gd, sheet).total
	var ll: float = CharacterRules.linh_luc(c, gd, sheet).total
	defense.add("Khí huyết %.0f x %s" % [kh, str(cfg.khi_huyet_weight)], kh * float(cfg.khi_huyet_weight))
	offense.add("Linh lực %.0f x %s" % [ll, str(cfg.linh_luc_weight)], ll * float(cfg.linh_luc_weight))

	var total := Breakdown.new("Chiến lực")
	total.base("Offense", offense.total)
	total.add("Defense", defense.total)
	var floor_v: float = float(gd.combat().duel.injured_power_floor)
	if c.vitality < 1.0:
		total.mul("Injured (khí huyết %d%%)" % int(c.vitality * 100.0), maxf(c.vitality, floor_v))
	if c.is_beast:
		total.mul("Yêu thú", float(gd.combat().beast.power_mult))

	lines.append_array(offense.lines())
	lines.append_array(defense.lines())
	lines.append_array(total.lines())
	lines.append("Extra slots %d / %d, the next at thần thức %.0f%s" % [control.extra_used, control.limit, EquipSlots.next_slot_than_thuc(c, gd, sheet), ("  (past the count: %s)" % ", ".join(overflow)) if not overflow.is_empty() else ""])
	return {"total": total.total, "offense": offense.total, "defense": defense.total, "lines": lines, "used_artifacts": control.used, "overflow": overflow, "extra_used": control.extra_used, "extra_limit": control.limit}


## Computes both chiến lực and a stage/realm-invariant power profile for [BuildGenerator] fast stage-up refreshes.
## Returns `{total, profile}` where `profile` is empty when the build has dynamic terms (overflow artifacts, beasts, cap 4/25).
static func compute_total_with_profile(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	var ccfg: Dictionary = _cp_cfg(gd)
	var cfg: Dictionary = ccfg.power
	var realms_arr: Array = ccfg.realms
	var realm: Dictionary = realms_arr[clampi(c.realm_index, 0, realms_arr.size() - 1)]
	var stage_mult: float = 1.0 + float(ccfg.ladder.stage_power_step) * float(clampi(c.stage, 0, Ladder.GREAT_PERFECTION))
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
	var want_prof: bool = c.beasts.is_empty() and c.insect_colonies.is_empty() and not has_cap4 and not (has_caps and c.has_capability(25)) and c.natal_item_id == ""
	var art_atks := PackedFloat64Array()
	var art_defs := PackedFloat64Array()
	var has_overflow: bool = false
	if db != null and not c.equipped.is_empty():
		var control: Dictionary
		var cached_arts: Array = []
		if sheet.has_valid_cached_control(c):
			control = sheet._cached_control as Dictionary
			cached_arts = sheet._cached_control_arts
		else:
			var cp_pair: Array = _controlled_with_arts(c, gd, db, sheet)
			control = cp_pair[0] as Dictionary
			cached_arts = cp_pair[1] as Array
		has_overflow = not (control.overflow as Array).is_empty()
		if has_overflow:
			want_prof = false
		var used: Array = control.used
		if not used.is_empty():
			var art_res: Array = _sum_artifacts_numeric(c, gd, db, sheet, control, ccfg, want_prof, cached_arts)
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

	var d: Dictionary = ccfg.derived
	var eff_cc: float = sheet.effective("can_cot", c)
	var kh_pct_mul: float = sheet.mult("khi_huyet_pct")
	var ll_pct_mul: float = sheet.mult("linh_luc_pct")
	var kh: float = maxf(1.0, eff_cc * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * kh_pct_mul)
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * ll_pct_mul
	if has_cap4:
		ll += float(d.linh_luc_conversion) * kh
	defense += kh * float(cfg.khi_huyet_weight)
	offense += ll * float(cfg.linh_luc_weight)

	var total: float = offense + defense
	if c.vitality < 1.0:
		total *= maxf(c.vitality, float(ccfg.duel.injured_power_floor))
	if c.is_beast:
		total *= float(ccfg.beast.power_mult)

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


## Exact arithmetic evaluation of a cached stage/realm-invariant power profile at [param realm_index], [param stage], [param vitality].
static func eval_profile(prof: Dictionary, realm_index: int, stage: int, vitality: float, is_beast: bool, gd: GameData) -> float:
	var ccfg: Dictionary = _cp_cfg(gd)
	var cfg: Dictionary = ccfg.power
	var realms_arr: Array = ccfg.realms
	var realm: Dictionary = realms_arr[clampi(realm_index, 0, realms_arr.size() - 1)]
	var stage_mult: float = 1.0 + float(ccfg.ladder.stage_power_step) * float(clampi(stage, 0, Ladder.GREAT_PERFECTION))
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
	var d: Dictionary = ccfg.derived
	var kh: float = maxf(1.0, float(prof.eff_cc) * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * float(prof.kh_pct_mul))
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * float(prof.ll_pct_mul)
	defense += kh * float(cfg.khi_huyet_weight)
	offense += ll * float(cfg.linh_luc_weight)
	var total: float = offense + defense
	if vitality < 1.0:
		total *= maxf(vitality, float(ccfg.duel.injured_power_floor))
	if is_beast:
		total *= float(ccfg.beast.power_mult)
	return total


## Fast numeric-only chiến lực computation with identical arithmetic to [method compute]
## (no Breakdown objects or formatted lines). Used by BuildGenerator.power_of during world ticks.
static func compute_total(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> float:
	var ccfg: Dictionary = _cp_cfg(gd)
	var cfg: Dictionary = ccfg.power
	var realms_arr: Array = ccfg.realms
	var realm: Dictionary = realms_arr[clampi(c.realm_index, 0, realms_arr.size() - 1)]
	var stage_mult: float = 1.0 + float(ccfg.ladder.stage_power_step) * float(clampi(c.stage, 0, Ladder.GREAT_PERFECTION))
	var base: float = float(realm.power_base) * stage_mult

	var base_off_share: float = float(cfg.base_offense_share)
	var offense: float = base * base_off_share
	var defense: float = base * float(cfg.base_defense_share)

	var main: Dictionary = CongPhap.main_entry(c)
	var tech_p: float = float(ccfg.no_tech_power)
	if not main.is_empty():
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

	if db != null and not c.equipped.is_empty():
		var control: Dictionary
		var cached_arts: Array = []
		if sheet.has_valid_cached_control(c):
			control = sheet._cached_control as Dictionary
			cached_arts = sheet._cached_control_arts
		else:
			var cp_pair: Array = _controlled_with_arts(c, gd, db, sheet)
			control = cp_pair[0] as Dictionary
			cached_arts = cp_pair[1] as Array
		if not (control.used as Array).is_empty():
			var art_res: Array = _sum_artifacts_numeric(c, gd, db, sheet, control, ccfg, false, cached_arts)
			offense += float(art_res[0])
			defense += float(art_res[1])
	if db != null and (not c.beasts.is_empty() or not c.insect_colonies.is_empty()):
		offense += _companion_offense_total(c, gd, db, sheet, base, base_off_share)

	var atk_pct: float = sheet.total("attack_pct")
	if not is_zero_approx(atk_pct):
		offense *= 1.0 + atk_pct / 100.0
	var def_pct: float = sheet.total("defense_pct")
	if not is_zero_approx(def_pct):
		defense *= 1.0 + def_pct / 100.0

	var d: Dictionary = ccfg.derived
	var kh: float = maxf(1.0, sheet.effective("can_cot", c) * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * sheet.mult("khi_huyet_pct"))
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * sheet.mult("linh_luc_pct")
	if not c.capabilities.is_empty() and c.has_capability(4):
		ll += float(d.linh_luc_conversion) * kh
	defense += kh * float(cfg.khi_huyet_weight)
	offense += ll * float(cfg.linh_luc_weight)

	var total: float = offense + defense
	if c.vitality < 1.0:
		total *= maxf(c.vitality, float(ccfg.duel.injured_power_floor))
	if c.is_beast:
		total *= float(ccfg.beast.power_mult)
	return total


## Splits the equipped pieces into those that count and those that do not (item-database.md rule 11). No piece costs
## thần thức: every piece in a base slot counts, and extra pieces count up to the extra-slot count
## (thần thức adds slots); a piece past it adds nothing. Under the one-treasure keystone (`single_artifact`) the base
## slots count as usual and only `slots.extra[0]` counts (prioritizing [member Character.natal_item_id] when in the
## extra-slot pool, Artifact Refining rule 9).
## Returns {used, overflow, slot_of, limit, extra_used}.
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
	return {"used": used, "overflow": overflow, "slot_of": slot_of, "limit": slots.limit,
		"extra_used": extra_used}


## Internal fast path returning `[control_dict, used_arts_array]` so `StatSheet.build_numeric` and
## `CombatPower.compute_total` share the already-fetched item records with zero redundant DB lookups.
static func _controlled_with_arts(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Array:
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
	return [{"used": used, "overflow": overflow, "slot_of": slot_of, "limit": slots.limit,
		"extra_used": extra_used}, used_arts]


## Numeric-only sum of controlled artifact attack and defense (avoids `{id, name, base}` dicts and `ItemStats.lines()`).
## Returns `[sum_atk, sum_def]` when [param collect_arrays] is false, or `[sum_atk, sum_def, art_atks, art_defs]`.
static func _sum_artifacts_numeric(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, control: Dictionary,
		ccfg: Dictionary, collect_arrays: bool, used_arts: Array = []) -> Array:
	var single: bool = sheet.has_flag("single_artifact")
	var art_cfg: Dictionary = ccfg.art_f
	var art_eq: Dictionary = ccfg.art_equip
	var el_match_pct: float = float(art_cfg.element_match_bonus_pct)
	var single_mult: float = float(art_eq.single_artifact_keystone_mult)
	var base_mult: float = 1.0 + sheet.total("artifact_power_pct") / 100.0
	var natal_id: String = c.natal_item_id if not c.natal_paused else ""
	var active_natal_mult: float = BuildGenerator.natal_mult(gd, c, Ties.now(db) if db != null else 0) if natal_id != "" else 1.0
	var has_cap1: bool = not c.capabilities.is_empty() and c.has_capability(1)
	var cap1_atk_pct: float = float(ccfg.cap1_attack_pct) if has_cap1 else 0.0
	var base_counts: Dictionary = {}
	if has_cap1:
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
					var st: String = ad.stat if ad.stat is String else str(ad.stat)
					if st == "artifact_attack_pct":
						art_atk_pct += float(ad.value)
					elif st == "artifact_defense_pct":
						art_def_pct += float(ad.value)
					elif st == "element_affinity_pct":
						el_aff += float(ad.value)
		var mod_v: Variant = art.get("modifiers")
		if mod_v is Array and not (mod_v as Array).is_empty():
			for m in mod_v as Array:
				var md: Dictionary = m as Dictionary
				var sc: Variant = md.get("scope")
				if sc == null or (sc is Array and (sc as Array).is_empty()):
					var st: String = md.key if md.key is String else str(md.key)
					if st == "artifact_attack_pct":
						art_atk_pct += float(md.value)
					elif st == "artifact_defense_pct":
						art_def_pct += float(md.value)
					elif st == "element_affinity_pct":
						el_aff += float(md.value)
		var mult: float = base_mult
		var el: String = str(art.element)
		if el != "" and lc.has(el):
			mult += (el_match_pct + el_aff) / 100.0
		if single and str(slot_of.get(item_id, "")) == EquipSlots.EXTRA:
			mult *= single_mult
		if has_cap1:
			var ab: String = str(art.get("base", ""))
			if ab != "" and int(base_counts.get(ab, 0)) >= 2:
				mult += cap1_atk_pct / 100.0
		var atk: float = float(art.attack) * n_mult * (1.0 + art_atk_pct / 100.0) * mult
		var dfn: float = float(art.defense) * n_mult * (1.0 + art_def_pct / 100.0) * mult
		if atk > 0.0:
			sum_atk += atk
			if collect_arrays:
				art_atks.append(atk)
		if dfn > 0.0:
			sum_def += dfn
			if collect_arrays:
				art_defs.append(dfn)
	if collect_arrays:
		return [sum_atk, sum_def, art_atks, art_defs]
	return [sum_atk, sum_def]


## The attack and defence of each artifact [param c] controls, as built: the piece's numbers times uncapped
## [method Refinery.natal_mult] (when attuned and not paused; Artifact Refining F7), times its own
## artifact_attack_pct / artifact_defense_pct, times artifact_power_pct, element affinity, the single-artifact keystone,
## and pairing (#1). Returns [{id, name, base, attack, defense}] in equip order; chiến lực and the fight
## compiler's gear layer (Combat Formulas B, L3) both read it. [param control] is [method controlled]'s result, or {}.
static func artifact_numbers(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, control: Dictionary = {}) -> Array:
	if control.is_empty():
		control = controlled(c, gd, db, sheet)
	var ccfg: Dictionary = _cp_cfg(gd)
	var single: bool = sheet.has_flag("single_artifact")
	var art_cfg: Dictionary = ccfg.art_f
	var art_eq: Dictionary = ccfg.art_equip
	var el_match_pct: float = float(art_cfg.element_match_bonus_pct)
	var single_mult: float = float(art_eq.single_artifact_keystone_mult)
	var base_mult: float = 1.0 + sheet.total("artifact_power_pct") / 100.0
	var natal_id: String = c.natal_item_id if not c.natal_paused else ""
	var active_natal_mult: float = BuildGenerator.natal_mult(gd, c, Ties.now(db) if db != null else 0) if natal_id != "" else 1.0
	var has_cap1: bool = c.has_capability(1)
	var cap1_atk_pct: float = float(ccfg.cap1_attack_pct) if has_cap1 else 0.0
	var base_counts: Dictionary = {}
	if has_cap1 and db != null:
		for eq_id in c.equipped:
			var b_str: String = str(db.get_record("items", eq_id).get("base", ""))
			if b_str != "":
				base_counts[b_str] = int(base_counts.get(b_str, 0)) + 1
	var lc: LinhCan = c.linh_can
	var slot_of: Dictionary = control.slot_of
	var out: Array = []
	for item_id in control.used:
		var art: Dictionary = db.get_record("items", item_id)
		var n_mult: float = active_natal_mult if (natal_id != "" and str(item_id) == natal_id) else 1.0
		var el_aff: float = 0.0
		var art_atk_pct: float = 0.0
		var art_def_pct: float = 0.0
		var aff_v: Variant = art.get("affixes")
		if aff_v is Array:
			for a in aff_v as Array:
				var ad: Dictionary = a as Dictionary
				var sc: Variant = ad.get("scope")
				if sc == null or (sc is Array and (sc as Array).is_empty()):
					var st: String = ad.stat if ad.stat is String else str(ad.stat)
					if st == "artifact_attack_pct":
						art_atk_pct += float(ad.value)
					elif st == "artifact_defense_pct":
						art_def_pct += float(ad.value)
					elif st == "element_affinity_pct":
						el_aff += float(ad.value)
		var mod_v: Variant = art.get("modifiers")
		if mod_v is Array:
			for m in mod_v as Array:
				var md: Dictionary = m as Dictionary
				var sc: Variant = md.get("scope")
				if sc == null or (sc is Array and (sc as Array).is_empty()):
					var st: String = md.key if md.key is String else str(md.key)
					if st == "artifact_attack_pct":
						art_atk_pct += float(md.value)
					elif st == "artifact_defense_pct":
						art_def_pct += float(md.value)
					elif st == "element_affinity_pct":
						el_aff += float(md.value)
		var mult: float = base_mult
		var el: String = str(art.element)
		if el != "" and lc.has(el):
			mult += (el_match_pct + el_aff) / 100.0
		if single and str(slot_of.get(item_id, "")) == EquipSlots.EXTRA:   # the one bonded treasure (rule 11)
			mult *= single_mult
		var art_base: String = str(art.get("base", ""))
		if has_cap1 and art_base != "" and int(base_counts.get(art_base, 0)) >= 2:
			mult += cap1_atk_pct / 100.0
		out.append({"id": item_id, "name": str(art.name), "base": art_base,
			"attack": float(art.attack) * n_mult * (1.0 + art_atk_pct / 100.0) * mult,
			"defense": float(art.defense) * n_mult * (1.0 + art_def_pct / 100.0) * mult})
	return out


## Resolves a duel. Win chance = A^k / (A^k + B^k) + (Khí vận A - Khí vận B) x k2, clamped.
## Returns {win, chance, roll}.
static func duel(power_a: float, power_b: float, khi_van_a: float, khi_van_b: float, gd: GameData, rng: RandomNumberGenerator) -> Dictionary:
	var cfg: Dictionary = gd.combat().duel
	var k: float = float(cfg.ratio_exponent)
	var a: float = pow(maxf(power_a, 1.0), k)
	var b: float = pow(maxf(power_b, 1.0), k)
	var chance: float = a / (a + b) + (khi_van_a - khi_van_b) * float(cfg.khi_van_per_point)
	chance = clampf(chance, float(cfg.min_win_chance), float(cfg.max_win_chance))
	var roll: float = rng.randf()
	return {"win": roll < chance, "chance": chance, "roll": roll}


## Companion offense shares derived from v2 [method FighterCompiler.compile_companions] (replaces legacy BeastKeeper.power_shares).
static func _companion_offense_total(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, base: float, base_off_share: float) -> float:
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


static func _companion_offense_shares(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, base: float, cfg: Dictionary) -> Array:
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


## How many equipped treasures share a base (capability #1).
static func _pair_count(c: Character, db: WorldDB, base: String) -> int:
	if db == null or base == "":
		return 0
	var n: int = 0
	for id in c.equipped:
		if str(db.get_record("items", id).get("base", "")) == base:
			n += 1
	return n


## A stat summed over a piece's affixes and unscoped named modifiers.
static func _affix(art: Dictionary, stat: String) -> float:
	return ItemStats.total(art, stat)
