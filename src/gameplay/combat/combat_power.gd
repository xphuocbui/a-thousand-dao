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
	var combat_cfg: Dictionary = gd.combat()
	var cfg: Dictionary = combat_cfg.power
	var realm: Dictionary = gd.realm(c.realm_index)
	var stage_mult: float = Ladder.stage_mult(gd, c.stage)
	var base: float = float(realm.power_base) * stage_mult

	var offense: float = base * float(cfg.base_offense_share)
	var defense: float = base * float(cfg.base_defense_share)

	var main: Dictionary = CongPhap.main_entry(c)
	var has_main: bool = not main.is_empty()
	var ngo: float = sheet.effective("ngo_tinh", c)
	var tech_p: float = CongPhap.tech_power(c, gd, ngo)
	if has_main:
		offense += base * float(cfg.cong_phap_share) * tech_p

	var art_atks := PackedFloat64Array()
	var art_defs := PackedFloat64Array()
	var has_overflow: bool = false
	if db != null and not c.equipped.is_empty():
		var control: Dictionary = sheet._cached_control as Dictionary if sheet._cached_control is Dictionary else controlled(c, gd, db, sheet)
		has_overflow = not (control.overflow as Array).is_empty()
		if not (control.used as Array).is_empty():
			for n in artifact_numbers(c, gd, db, sheet, control):
				var atk: float = float(n.attack)
				var dfn: float = float(n.defense)
				if atk > 0.0:
					art_atks.append(atk)
					offense += atk
				if dfn > 0.0:
					art_defs.append(dfn)
					defense += dfn
	if db != null and (not c.beasts.is_empty() or not c.insect_colonies.is_empty()):
		for cs in _companion_offense_shares(c, gd, db, sheet, base, cfg):
			offense += float(cs.power)

	var atk_pct: float = sheet.total("attack_pct")
	var atk_mul: float = (1.0 + atk_pct / 100.0) if not is_zero_approx(atk_pct) else 1.0
	offense *= atk_mul
	var def_pct: float = sheet.total("defense_pct")
	var def_mul: float = (1.0 + def_pct / 100.0) if not is_zero_approx(def_pct) else 1.0
	defense *= def_mul

	var d: Dictionary = gd.attributes().derived
	var eff_cc: float = sheet.effective("can_cot", c)
	var kh_pct_mul: float = sheet.mult("khi_huyet_pct")
	var ll_pct_mul: float = sheet.mult("linh_luc_pct")
	var kh: float = maxf(1.0, eff_cc * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * kh_pct_mul)
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * ll_pct_mul
	var has_cap4: bool = c.has_capability(4)
	if has_cap4:
		ll += float(d.linh_luc_conversion) * kh
	defense += kh * float(cfg.khi_huyet_weight)
	offense += ll * float(cfg.linh_luc_weight)

	var total: float = offense + defense
	if c.vitality < 1.0:
		total *= maxf(c.vitality, float(combat_cfg.duel.injured_power_floor))
	if c.is_beast:
		total *= float(combat_cfg.beast.power_mult)

	var prof: Dictionary = {}
	if not has_overflow and c.beasts.is_empty() and c.insect_colonies.is_empty() and not has_cap4 and not c.has_capability(25) and c.natal_item_id == "":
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
	var combat_cfg: Dictionary = gd.combat()
	var cfg: Dictionary = combat_cfg.power
	var realm: Dictionary = gd.realm(realm_index)
	var stage_mult: float = Ladder.stage_mult(gd, stage)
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
	var d: Dictionary = gd.attributes().derived
	var kh: float = maxf(1.0, float(prof.eff_cc) * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * float(prof.kh_pct_mul))
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * float(prof.ll_pct_mul)
	defense += kh * float(cfg.khi_huyet_weight)
	offense += ll * float(cfg.linh_luc_weight)
	var total: float = offense + defense
	if vitality < 1.0:
		total *= maxf(vitality, float(combat_cfg.duel.injured_power_floor))
	if is_beast:
		total *= float(combat_cfg.beast.power_mult)
	return total


## Fast numeric-only chiến lực computation with identical arithmetic to [method compute]
## (no Breakdown objects or formatted lines). Used by BuildGenerator.power_of during world ticks.
static func compute_total(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> float:
	var combat_cfg: Dictionary = gd.combat()
	var cfg: Dictionary = combat_cfg.power
	var realm: Dictionary = gd.realm(c.realm_index)
	var stage_mult: float = Ladder.stage_mult(gd, c.stage)
	var base: float = float(realm.power_base) * stage_mult

	var offense: float = base * float(cfg.base_offense_share)
	var defense: float = base * float(cfg.base_defense_share)

	var main: Dictionary = CongPhap.main_entry(c)
	var ngo: float = sheet.effective("ngo_tinh", c)
	var tech_p: float = CongPhap.tech_power(c, gd, ngo)
	if not main.is_empty():
		offense += base * float(cfg.cong_phap_share) * tech_p

	if db != null and not c.equipped.is_empty():
		var control: Dictionary = sheet._cached_control as Dictionary if sheet._cached_control is Dictionary else controlled(c, gd, db, sheet)
		if not control.used.is_empty():
			for n in artifact_numbers(c, gd, db, sheet, control):
				var atk: float = float(n.attack)
				var dfn: float = float(n.defense)
				if atk > 0.0:
					offense += atk
				if dfn > 0.0:
					defense += dfn
	if db != null and (not c.beasts.is_empty() or not c.insect_colonies.is_empty()):
		for cs in _companion_offense_shares(c, gd, db, sheet, base, cfg):
			offense += float(cs.power)

	var atk_pct: float = sheet.total("attack_pct")
	if not is_zero_approx(atk_pct):
		offense *= 1.0 + atk_pct / 100.0
	var def_pct: float = sheet.total("defense_pct")
	if not is_zero_approx(def_pct):
		defense *= 1.0 + def_pct / 100.0

	var d: Dictionary = gd.attributes().derived
	var kh: float = maxf(1.0, sheet.effective("can_cot", c) * float(d.khi_huyet_per_can_cot) * float(realm.khi_huyet_mult) * stage_mult * sheet.mult("khi_huyet_pct"))
	var ll: float = float(realm.linh_luc_base) * stage_mult * tech_p * sheet.mult("linh_luc_pct")
	if c.has_capability(4):
		ll += float(d.linh_luc_conversion) * kh
	defense += kh * float(cfg.khi_huyet_weight)
	offense += ll * float(cfg.linh_luc_weight)

	var total: float = offense + defense
	if c.vitality < 1.0:
		total *= maxf(c.vitality, float(combat_cfg.duel.injured_power_floor))
	if c.is_beast:
		total *= float(combat_cfg.beast.power_mult)
	return total


## Splits the equipped pieces into those that count and those that do not (item-database.md rule 11). No piece costs
## thần thức: every piece in a base slot counts, and extra pieces count up to the extra-slot count
## (thần thức adds slots); a piece past it adds nothing. Under the one-treasure keystone (`single_artifact`) the base
## slots count as usual and only `slots.extra[0]` counts (prioritizing [member Character.natal_item_id] when in the
## extra-slot pool, Artifact Refining rule 9).
## Returns {used, overflow, slot_of, limit, extra_used}.
static func controlled(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet) -> Dictionary:
	var used: Array = []
	var overflow: Array = []
	var single: bool = sheet.has_flag("single_artifact")
	var slots: Dictionary = EquipSlots.assign(c, gd, db, sheet)
	var single_extra_id: String = str(slots.extra[0]) if (single and not (slots.extra as Array).is_empty()) else ""
	var extra_used: int = 0
	for item_id in c.equipped:
		if not slots.slot_of.has(item_id):
			continue
		var extra: bool = slots.slot_of[item_id] == EquipSlots.EXTRA
		if slots.unslotted.has(item_id) or (single and extra and str(item_id) != single_extra_id):
			overflow.append(item_id)
			continue
		if extra:
			extra_used += 1
		used.append(item_id)
	return {"used": used, "overflow": overflow, "slot_of": slots.slot_of, "limit": slots.limit,
		"extra_used": extra_used}


## The attack and defence of each artifact [param c] controls, as built: the piece's numbers times uncapped
## [method Refinery.natal_mult] (when attuned and not paused; Artifact Refining F7), times its own
## artifact_attack_pct / artifact_defense_pct, times artifact_power_pct, element affinity, the single-artifact keystone,
## and pairing (#1). Returns [{id, name, base, attack, defense}] in equip order; chiến lực and the fight
## compiler's gear layer (Combat Formulas B, L3) both read it. [param control] is [method controlled]'s result, or {}.
static func artifact_numbers(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, control: Dictionary = {}) -> Array:
	if control.is_empty():
		control = controlled(c, gd, db, sheet)
	var single: bool = sheet.has_flag("single_artifact")
	var art_cfg: Dictionary = gd.artifacts_file()
	var now_s: int = Ties.now(db) if db != null else 0
	var active_natal_mult: float = BuildGenerator.natal_mult(gd, c, now_s)
	var out: Array = []
	for item_id in control.used:
		var art: Dictionary = db.get_record("items", item_id)
		var is_natal: bool = c.natal_item_id != "" and str(item_id) == c.natal_item_id and not c.natal_paused
		var n_mult: float = active_natal_mult if is_natal else 1.0
		var mult: float = 1.0 + sheet.total("artifact_power_pct") / 100.0
		if art.element != "" and c.linh_can.has(art.element):
			mult += (float(art_cfg.element_match_bonus_pct) + _affix(art, "element_affinity_pct")) / 100.0
		if single and control.slot_of.get(item_id, "") == EquipSlots.EXTRA:   # the one bonded treasure (rule 11)
			mult *= float(art_cfg.equip.single_artifact_keystone_mult)
		if c.has_capability(1) and _pair_count(c, db, str(art.get("base", ""))) >= 2:
			mult += float(gd.capability(1).params.attack_pct) / 100.0
		out.append({"id": item_id, "name": str(art.name), "base": str(art.get("base", "")),
			"attack": float(art.attack) * n_mult * (1.0 + _affix(art, "artifact_attack_pct") / 100.0) * mult,
			"defense": float(art.defense) * n_mult * (1.0 + _affix(art, "artifact_defense_pct") / 100.0) * mult})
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
