class_name CultivationRules
extends RefCounted
## Cultivation base (tu vi), climbing the level ladder, great breakthroughs and lifespan.


## Curve factor: element_count_curve[n_eff][stage group].
static func curve_factor(c: Character, gd: GameData) -> float:
	var groups: Array = gd.realm(c.realm_index).stage_curve_groups
	var group: String = groups[clampi(c.stage, 0, groups.size() - 1)]
	return float(gd.attributes().element_count_curve.get(str(c.linh_can.n_eff(gd)), {}).get(group, 1.0))


## Formulas I: cultivation per season, computed once at the start of the season.
## Pass [param place_id_override] when previewing a remote place and [param qi_mult_divine] >= 0.0 to override
## the divine land-qi multiplier explicitly (default -1.0 auto-resolves from [param db] when available).
static func rate_per_season(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	density: float,
	closed_door: bool = false,
	qi: Dictionary = {},
	place_id_override: String = "",
	qi_mult_divine: float = -1.0
) -> Breakdown:
	var rules: Dictionary = gd.cultivation_rules()
	var realm: Dictionary = gd.realm(c.realm_index)
	var eff_place_id: String = place_id_override if place_id_override != "" else (c.location_id if c != null else "")
	var b := Breakdown.new("Tu vi / season")
	b.base("%s base rate" % realm.name, float(realm.base_rate))
	b.mul("Root curve (row %d)" % c.linh_can.n_eff(gd), curve_factor(c, gd))
	var cp_factor: Dictionary = CongPhap.speed_factor(c, gd)
	b.mul(cp_factor.label, cp_factor.mult)
	b.mul(
		"Ngộ tính %d" % int(sheet.effective("ngo_tinh", c)),
		1.0 + sheet.effective("ngo_tinh", c) / float(rules.ngo_tinh_divisor)
	)
	if qi.is_empty():
		b.mul("Linh khí density", maxf(density + sheet.total("density_bonus") + sheet.total("home_array_density"), 0.1))
	else:
		var st: Dictionary = LandQi.stacked_density(
			gd,
			c,
			qi,
			density,
			sheet.total("density_bonus"),
			sheet.total("home_array_density"),
			sheet.total("formation_power_pct"),
			db,
			eff_place_id,
			qi_mult_divine
		)
		b.mul(
			(
				"Linh khí density"
				+ ((" (" + ", ".join(PackedStringArray(st.lines)) + ")") if not st.lines.is_empty() else "")
			),
			maxf(float(st.total), 0.1)
		)
	if not qi.is_empty():
		b.mul(
			"Land match (elements of the ground)",
			LandQi.land_match(c, gd, qi, db, eff_place_id).total
		)
	if not sheet.has_flag("dan_doc_no_penalty") and c.dan_doc > 0.0:
		b.mul("Đan độc %d" % int(c.dan_doc), maxf(1.0 - c.dan_doc / float(rules.dan_doc_divisor), 0.0))
	if closed_door:
		b.mul("Bế quan", float(rules.closed_door_efficiency))
	var pct: float = (
		sheet.total("cultivation_speed_pct")
		+ sheet.total("cultivation_speed_per_element_pct") * float(c.linh_can.base_count())
	)
	b.add_pct("cultivation_speed_pct", pct)
	b.clamp_to(0.0, INF)
	return b


## Cost of the next level, or the bottleneck bar at great perfection. 0 when Capped.
static func level_requirement(c: Character, gd: GameData) -> float:
	var hi: int = Ladder.band(gd, c.realm_index)[1]
	if c.level >= hi:
		return Ladder.bar_cost(gd, c.realm_index)
	return Ladder.level_cost(gd, c.level)


## Total cost of the character's current stage (capability #9, event budgets).
static func stage_cost(c: Character, gd: GameData) -> float:
	return Ladder.stage_total_cost(gd, c.realm_index, c.stage)


## Milestone key recorded in [member Character.player_milestones] upon reaching the Lv 110 Hóa Thần cap (FP-61).
const PINNACLE_MILESTONE := "hoa_than_pinnacle_110"


## True at the top of the ladder: level_cap reached, no next realm, the bar stops.
static func is_capped(c: Character, gd: GameData) -> bool:
	return c.level >= int(gd.ladder().level_cap)


## True at great perfection of a realm with a next realm (the bar may still be filling).
static func at_great_perfection(c: Character, gd: GameData) -> bool:
	return c.level >= Ladder.band(gd, c.realm_index)[1] and c.realm_index < gd.realms().size() - 1


## True with the bottleneck bar full, when a great breakthrough may be attempted.
static func at_bottleneck(c: Character, gd: GameData) -> bool:
	return at_great_perfection(c, gd) and c.tu_vi >= Ladder.bar_cost(gd, c.realm_index) - 1e-6


## Adds cultivation base, climbing levels; surplus carries over, and anything past a full bar
static func add_tu_vi(c: Character, gd: GameData, amount: float) -> Dictionary:
	var was_capped: bool = is_capped(c, gd)
	var out := {
		"gained": amount,
		"levels": 0,
		"stages": 0,
		"tree_points": 0,
		"bottleneck": false,
		"capped": was_capped,
		"reached_pinnacle": false,
		"wasted": 0.0,
		"levels_gained": [],
		"stages_reached": []
	}
	if was_capped:
		if not bool(c.player_milestones.get(PINNACLE_MILESTONE, false)):
			c.player_milestones[PINNACLE_MILESTONE] = true
		out.wasted = maxf(amount, 0.0)
		return out
	c.tu_vi += maxf(amount, 0.0)
	var hi: int = Ladder.band(gd, c.realm_index)[1]
	while true:
		if c.level >= hi:
			if at_great_perfection(c, gd):
				var bar: float = Ladder.bar_cost(gd, c.realm_index)
				if c.tu_vi > bar:
					out.wasted = c.tu_vi - bar
					c.tu_vi = bar
			else:
				out.wasted = c.tu_vi
				c.tu_vi = 0.0
			break
		var cost: float = Ladder.level_cost(gd, c.level)
		if c.tu_vi < cost:
			break
		c.tu_vi -= cost
		_climb(c, gd, c.level + 1, out)
	var now_capped: bool = is_capped(c, gd)
	out.bottleneck = at_bottleneck(c, gd)
	out.capped = now_capped
	if now_capped:
		if not bool(c.player_milestones.get(PINNACLE_MILESTONE, false)):
			c.player_milestones[PINNACLE_MILESTONE] = true
		out.reached_pinnacle = not was_capped
	return out


## Moves to [param level], paying points for a new peak and noting stages entered.
static func _climb(c: Character, gd: GameData, level: int, out: Dictionary) -> void:
	var before: int = c.stage
	c.level = level
	c.stage = Ladder.stage_of_level(gd, level)
	out.levels += 1
	if c.stage != before:
		out.stages += 1
		out.stages_reached.append(c.stage)
	if level > c.level_peak:
		var points: int = Ladder.points_total(gd, level) - Ladder.points_total(gd, c.level_peak)
		c.level_peak = level
		c.tree_points += points
		out.tree_points += points
		out.levels_gained.append(level)
	if is_capped(c, gd):
		c.player_milestones[PINNACLE_MILESTONE] = true


## The lifespan bonus on its curve (Character Stats Formulas I; the curve replaced the ceiling 2026-11-10):
static func lifespan_bonus_curved(gd: GameData, realm_index: int, positive: float) -> float:
	if positive <= 0.0:
		return 0.0
	var k: float = (
		float(gd.attributes().get("bonus_curves", {}).get("lifespan_frac", 0.15))
		* float(gd.realm(realm_index).lifespan)
	)
	return k * log(1.0 + positive / k) if k > 0.0 else positive


## The lifespan cap (Realms rule 14, Character Stats Formulas I). Pill years and positive
static func lifespan(c: Character, gd: GameData, sheet: StatSheet) -> Breakdown:
	var b := Breakdown.new("Thọ nguyên")
	var base_life: float = float(gd.realm(c.realm_index).lifespan)
	b.base("%s lifespan" % gd.realm(c.realm_index).name, base_life)
	var positive: float = c.lifespan_bonus + sheet.positive("lifespan_years")
	if positive > 0.0:
		var curved: float = lifespan_bonus_curved(gd, c.realm_index, positive)
		b.add("Lifespan bonus (%.1f, curved to %.1f)" % [positive, curved], curved)
	if sheet.negative("lifespan_years") != 0.0:
		b.add("lifespan_years penalties", sheet.negative("lifespan_years"))
	b.add_pct("lifespan_pct", sheet.total("lifespan_pct"))
	return b


## Whether the realm condition of the next great breakthrough holds: {met, text}. No condition
static func breakthrough_condition(c: Character, gd: GameData, density: float) -> Dictionary:
	if c.realm_index >= gd.realms().size() - 1:
		return {"met": true, "text": ""}
	var next: Dictionary = gd.realm(c.realm_index + 1)
	var req: Variant = next.get("entry_requirement")
	if req == null or req.get("condition") == null:
		return {"met": true, "text": ""}
	var cond: Dictionary = req.condition
	match str(cond.type):
		"density_min":
			return {
				"met": density >= float(cond.value) - 1e-6,
				"text": "spiritual qi %.2f, needs %.2f" % [density, float(cond.value)]
			}
		"tam_ma_max":
			return {
				"met": c.tam_ma <= float(cond.value),
				"text": "heart demon %.2f, at most %.0f" % [c.tam_ma, float(cond.value)]
			}
		"insight":
			return {
				"met": c.has_insight, "text": "breakthrough insight %s" % ("held" if c.has_insight else "not gained")
			}
	return {"met": true, "text": ""}


## The step's failure insight as a fraction, after [param failed] failed pill attempts.
static func failure_insight(gd: GameData, failed: int) -> float:
	var rules: Dictionary = gd.breakthrough_rules()
	return minf(float(failed) * float(rules.failure_insight_pp), float(rules.failure_insight_cap)) / 100.0


## Heavenly suppression (gate_factor) on the character's next great breakthrough: 1 at the first
static func gate_factor(c: Character, gd: GameData) -> float:
	if c.realm_index >= gd.realms().size() - 1:
		return 1.0
	var req: Variant = gd.realm(c.realm_index + 1).get("entry_requirement")
	return 1.0 if req == null else float(req.get("gate_factor", 1.0))


## Default diminishing-returns knee (percentage points of overflow above q_extras_ceiling_pp) when absent from data.
const OVERFLOW_MITIGATION_K := 10.0
## Default fraction of q_extras_ceiling_pp where the smooth C^1 soft-knee log curve begins when absent from data.
const EXTRAS_SOFT_KNEE_FRAC := 0.6


## Smooth, uncapped C^1 soft-knee log diminishing curve for breakthrough [code]q_extras[/code] (in pp),
## anchored on [param ceiling_pp] ([code]knee = knee_frac * ceiling_pp[/code], default [code]0.6 * ceiling_pp[/code]):
## exact 1:1 for [code]raw_pp <= knee[/code], and
## [code]knee + knee * ln(1 + (raw_pp - knee) / knee)[/code] above [code]knee[/code] (never hits a flat wall).
## Guards [code]is_nan(raw_pp)[/code], [code]is_nan(ceiling_pp)[/code], and [code]ceiling_pp <= 0.0[/code] (returns [code]0.0[/code]).
static func soft_knee_extras_pp(
	raw_pp: float, ceiling_pp: float, knee_frac: float = EXTRAS_SOFT_KNEE_FRAC
) -> float:
	if is_nan(raw_pp) or is_nan(ceiling_pp) or is_nan(knee_frac) or ceiling_pp <= 0.0:
		return 0.0
	var eff_frac: float = knee_frac if knee_frac > 0.0 else EXTRAS_SOFT_KNEE_FRAC
	var knee: float = eff_frac * ceiling_pp
	if knee <= 0.0:
		return 0.0
	if raw_pp <= knee:
		return raw_pp
	return knee + knee * log(1.0 + (raw_pp - knee) / knee)


## Smooth uncapped diminishing-returns backlash mitigation from [param overflow_pp] above
## [code]q_extras_ceiling_pp[/code]: [code]overflow / (overflow + k)[/code] (asymptotic to 1.0, no hard cap).
static func overflow_backlash_mitigation(overflow_pp: float, k: float = OVERFLOW_MITIGATION_K) -> float:
	if is_nan(overflow_pp) or is_nan(k):
		return 0.0
	var ov: float = maxf(0.0, overflow_pp)
	if ov <= 0.0:
		return 0.0
	var eff_k: float = k if k > 0.0 else OVERFLOW_MITIGATION_K
	return ov / (ov + eff_k)


## Structured breakdown of breakthrough [code]q_extras[/code] components (in percentage points),
## smooth C^1 soft-knee [code]effective_extras_pp[/code], and overflow backlash mitigation telemetry.
## Pure read-only; returns zeros for bare attempts ([param pill_rank] < 0) or when no next realm bottleneck exists.
static func breakthrough_extras_breakdown(
	c: Character,
	gd: GameData,
	sheet: StatSheet,
	pill_rank: int,
	db: WorldDB = null,
	place_id: String = ""
) -> Dictionary:
	var rules: Dictionary = gd.breakthrough_rules()
	var ceiling_pp: float = float(rules.get("q_extras_ceiling_pp", 10.0))
	var knee_frac: float = float(rules.get("q_extras_soft_knee_frac", EXTRAS_SOFT_KNEE_FRAC))
	var mitigation_k: float = float(rules.get("overflow_mitigation_k", OVERFLOW_MITIGATION_K))
	var knee_pp: float = knee_frac * ceiling_pp if ceiling_pp > 0.0 else 0.0
	var empty := {
		"is_pill": false,
		"ceiling_pp": ceiling_pp,
		"soft_knee_pp": knee_pp,
		"pill_pp": 0.0,
		"ngo_tinh_pp": 0.0,
		"dao_tam_pp": 0.0,
		"tree_pp": 0.0,
		"tinh_that_pp": 0.0,
		"tinh_that_label": "",
		"other_pp": 0.0,
		"raw_extras_pp": 0.0,
		"effective_extras_pp": 0.0,
		"capped_extras_pp": 0.0,
		"overflow_pp": 0.0,
		"backlash_mitigation_frac": 0.0,
		"backlash_mult": 1.0,
		"summary_line": "Extras: 0.0 raw -> +0.0pp (soft knee %.0fpp)" % knee_pp,
	}
	if c == null or c.realm_index >= gd.realms().size() - 1 or pill_rank < 0:
		return empty
	var next: Dictionary = gd.realm(c.realm_index + 1)
	var req: Variant = next.get("entry_requirement")
	if req == null:
		return empty
	var ngo: float = sheet.effective("ngo_tinh", c) if sheet != null else float(c.thien_phu.get("ngo_tinh", 0.0))
	var dao: float = sheet.effective("dao_tam", c) if sheet != null else float(c.thien_phu.get("dao_tam", 0.0))
	var pill_pp: float = float(pill_rank) * float(rules.pill_quality_bonus_per_grade) * 100.0
	var ngo_tinh_pp: float = ngo * float(rules.ngo_tinh_bonus_per_point) * 100.0
	var dao_tam_pp: float = dao * float(rules.dao_tam_bonus_per_point) * 100.0
	var tree_pp: float = sheet.tree_breakthrough() if sheet != null else 0.0
	var other_pp: float = sheet.other_breakthrough() if sheet != null else 0.0
	var tinh_that_pp: float = 0.0
	var tinh_that_label: String = ""
	if db != null and db.count(GreatProjects.TABLE) > 0:
		var gp_pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
		var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, c, gp_pid)
		if bool(gp_bt.active) and float(gp_bt.q_extras_pp) > 0.0:
			tinh_that_pp = float(gp_bt.q_extras_pp)
			tinh_that_label = str(gp_bt.label)
	var raw_extras_pp: float = pill_pp + ngo_tinh_pp + dao_tam_pp + tree_pp + other_pp + tinh_that_pp
	var effective_extras_pp: float = soft_knee_extras_pp(raw_extras_pp, ceiling_pp, knee_frac)
	var overflow_pp: float = maxf(0.0, raw_extras_pp - ceiling_pp)
	var mitigation_frac: float = overflow_backlash_mitigation(overflow_pp, mitigation_k)
	var summary_line: String = (
		"Extras: %.1f raw -> +%.1fpp (soft knee %.0fpp; +%.1f overflow -> -%.1f%% backlash)"
		% [raw_extras_pp, effective_extras_pp, knee_pp, overflow_pp, mitigation_frac * 100.0]
		if overflow_pp > 0.0
		else "Extras: %.1f raw -> +%.1fpp (soft knee %.0fpp)" % [raw_extras_pp, effective_extras_pp, knee_pp]
	)
	return {
		"is_pill": true,
		"ceiling_pp": ceiling_pp,
		"soft_knee_pp": knee_pp,
		"pill_pp": pill_pp,
		"ngo_tinh_pp": ngo_tinh_pp,
		"dao_tam_pp": dao_tam_pp,
		"tree_pp": tree_pp,
		"tinh_that_pp": tinh_that_pp,
		"tinh_that_label": tinh_that_label,
		"other_pp": other_pp,
		"raw_extras_pp": raw_extras_pp,
		"effective_extras_pp": effective_extras_pp,
		"capped_extras_pp": effective_extras_pp,
		"overflow_pp": overflow_pp,
		"backlash_mitigation_frac": mitigation_frac,
		"backlash_mult": 1.0 - mitigation_frac,
		"summary_line": summary_line,
	}


## Combined breakthrough preview dictionary exposing success chance, serialized [Breakdown], and explicit
## [code]q_extras[/code] soft-knee & overflow backlash mitigation telemetry for Advisor, GameQuery, and UI screens.
static func breakthrough_preview(
	c: Character,
	gd: GameData,
	sheet: StatSheet,
	pill_rank: int,
	talisman: bool = false,
	db: WorldDB = null,
	place_id: String = ""
) -> Dictionary:
	var rules: Dictionary = gd.breakthrough_rules()
	var bd: Breakdown = breakthrough_chance(c, gd, sheet, pill_rank, talisman, db, place_id)
	var eb: Dictionary = breakthrough_extras_breakdown(c, gd, sheet, pill_rank, db, place_id)
	var ov_mult: float = float(eb.backlash_mult)
	return {
		"chance": bd.total,
		"breakdown": bd.to_dict(),
		"extras": eb,
		"is_pill": bool(eb.is_pill),
		"ceiling_pp": float(eb.ceiling_pp),
		"soft_knee_pp": float(eb.soft_knee_pp),
		"pill_pp": float(eb.pill_pp),
		"ngo_tinh_pp": float(eb.ngo_tinh_pp),
		"dao_tam_pp": float(eb.dao_tam_pp),
		"tree_pp": float(eb.tree_pp),
		"tinh_that_pp": float(eb.tinh_that_pp),
		"other_pp": float(eb.other_pp),
		"raw_extras_pp": float(eb.raw_extras_pp),
		"effective_extras_pp": float(eb.effective_extras_pp),
		"capped_extras_pp": float(eb.effective_extras_pp),
		"overflow_pp": float(eb.overflow_pp),
		"backlash_mitigation_frac": float(eb.backlash_mitigation_frac),
		"backlash_mult": ov_mult,
		"summary_line": str(eb.summary_line),
		"effective_failure_tu_vi_loss_pct": float(rules.failure_tu_vi_loss_pct) * ov_mult,
		"effective_failure_tam_ma_gain": float(rules.failure_tam_ma_gain) * ov_mult,
	}


## Formulas C: the attempt chance as a breakdown. [param pill_rank] is the pill's quality, or
static func breakthrough_chance(
	c: Character,
	gd: GameData,
	sheet: StatSheet,
	pill_rank: int,
	talisman: bool = false,
	db: WorldDB = null,
	place_id: String = ""
) -> Breakdown:
	if c.realm_index >= gd.realms().size() - 1:
		var b_top := Breakdown.new("Breakthrough chance")
		b_top.base("No bottleneck", 1.0)
		return b_top
	var rules: Dictionary = gd.breakthrough_rules()
	var next: Dictionary = gd.realm(c.realm_index + 1)
	var req: Variant = next.get("entry_requirement")
	var b := Breakdown.new("Breakthrough chance")
	if req == null:
		b.base("No bottleneck", 1.0)
		return b
	if pill_rank < 0:
		b.base("Bare attempt, no %s" % req.item_tag, float(req.base_chance))
		_suppress(b, c, gd)
		return b
	b.base("Pill attempt, %s" % req.item_tag, float(req.pill_chance))
	var ngo: float = sheet.effective("ngo_tinh", c)
	var dao: float = sheet.effective("dao_tam", c)
	var eb: Dictionary = breakthrough_extras_breakdown(c, gd, sheet, pill_rank, db, place_id)
	var extras: Array = [
		["Pill quality %d" % pill_rank, float(eb.pill_pp) / 100.0],
		["Ngộ tính %d" % int(ngo), float(eb.ngo_tinh_pp) / 100.0],
		["Đạo tâm %d" % int(dao), float(eb.dao_tam_pp) / 100.0],
	]
	var q_tree: float = float(eb.tree_pp) / 100.0
	if q_tree != 0.0:
		extras.append(["Đạo Đồ breakthrough chance", q_tree])
	var q_event: float = float(eb.other_pp) / 100.0
	if q_event != 0.0:
		extras.append(["Item and event bonuses", q_event])
	if float(eb.tinh_that_pp) > 0.0:
		extras.append(["%s (Tĩnh Thất)" % str(eb.tinh_that_label), float(eb.tinh_that_pp) / 100.0])
	var sum: float = 0.0
	for e in extras:
		b.add(e[0], e[1])
		sum += float(e[1])
	var eff_sum: float = float(eb.effective_extras_pp) / 100.0
	var knee_frac: float = float(eb.soft_knee_pp) / 100.0
	if sum > knee_frac + 1e-12:
		var curve_lbl: String = (
			"q extras soft-knee %.1f -> +%.1fpp (knee %.0fpp; +%.1fpp overflow -> -%.1f%% backlash)"
			% [
				float(eb.raw_extras_pp),
				float(eb.effective_extras_pp),
				float(eb.soft_knee_pp),
				float(eb.overflow_pp),
				float(eb.backlash_mitigation_frac) * 100.0,
			]
			if float(eb.overflow_pp) > 0.0
			else "q extras soft-knee %.1f -> +%.1fpp (knee %.0fpp)"
			% [float(eb.raw_extras_pp), float(eb.effective_extras_pp), float(eb.soft_knee_pp)]
		)
		b.add(curve_lbl, eff_sum - sum)
		var curve_step: Dictionary = b.steps[b.steps.size() - 1]
		curve_step["raw_extras_pp"] = float(eb.raw_extras_pp)
		curve_step["soft_knee_pp"] = float(eb.soft_knee_pp)
		curve_step["effective_extras_pp"] = float(eb.effective_extras_pp)
		curve_step["capped_extras_pp"] = float(eb.effective_extras_pp)
		curve_step["overflow_pp"] = float(eb.overflow_pp)
		curve_step["backlash_mitigation_frac"] = float(eb.backlash_mitigation_frac)
	for m in sheet.sources("breakthrough_chance"):
		if str(m.get("kind", "")) == StatSheet.KIND_PERK:
			var v: float = float(m.get("value", 0.0)) / 100.0
			if v != 0.0:
				b.add(str(m.get("source", "Thiên mệnh")), v)
	var insight: float = failure_insight(gd, c.failed_pills)
	if insight > 0.0:
		b.add(
			"Failure insight (%d failed pill attempt%s)" % [c.failed_pills, "" if c.failed_pills == 1 else "s"], insight
		)
	if talisman:
		b.add("Phá Cảnh Phù", talisman_value(gd))
	_suppress(b, c, gd)
	b.clamp_to(float(rules.chance_min), float(rules.chance_max))
	return b


## Adds the heavenly suppression line at the gates that have one.
static func _suppress(b: Breakdown, c: Character, gd: GameData) -> void:
	var f: float = gate_factor(c, gd)
	if f != 1.0:
		b.mul("Heavenly suppression (thiên đạo áp chế)", f)


## τ: the breakthrough talisman's bonus as a fraction (unscaled by talisman_power_pct; Talismans Rule 5c).
static func talisman_value(gd: GameData) -> float:
	if gd == null or not gd.registry.has_file("crafting_talismans"):
		return 0.0
	for t in gd.file("crafting_talismans").get("talismans", []):
		if str(t.get("use", "")) == "breakthrough":
			var us: Variant = t.get("utility_spec", null)
			if us is Dictionary and (us as Dictionary).has("tau"):
				return float((us as Dictionary).tau)
			return float(t.get("value", 0.0)) / 100.0
	return 0.0


## Formulas E: qi deviation chance in percent, as a breakdown.
static func backlash_chance(
	c: Character, gd: GameData, sheet: StatSheet, db: WorldDB = null, place_id: String = ""
) -> Breakdown:
	var rules: Dictionary = gd.breakthrough_rules()
	var b := Breakdown.new("Qi deviation chance (%)")
	b.base("Tâm ma", c.tam_ma)
	b.add(
		"Đạo tâm / %s" % str(rules.tam_ma_backlash_divisor),
		-sheet.effective("dao_tam", c) / float(rules.tam_ma_backlash_divisor)
	)
	b.clamp_to(0.0, 100.0)
	b.mul("qi_deviation_pct", maxf(0.0, 1.0 + sheet.total("qi_deviation_pct") / 100.0))
	if db != null and db.count(GreatProjects.TABLE) > 0:
		var gp_pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
		var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, c, gp_pid)
		if bool(gp_bt.active) and float(gp_bt.backlash_mult) < 1.0:
			b.mul("%s (Tĩnh Thất)" % str(gp_bt.label), float(gp_bt.backlash_mult))
	b.clamp_to(0.0, 100.0)
	return b


## Formulas H: S_guard, the lower bound on crossing this realm, from the pill attempts made
static func guard_success(c: Character, gd: GameData, held_pills: int, q_held: float) -> float:
	var fail: float = 1.0
	for q in c.attempt_log:
		fail *= 1.0 - float(q)
	for i in held_pills:
		fail *= 1.0 - q_held
	return minf(1.0 - fail, float(gd.file("cultivation_realms").guard.s_max))


## Đạo Đồ E2: #22's chance for an attempt, without τ. [param s] is S_guard. The attempt
static func q_desperate(gd: GameData, q: float, tau: float, s: float) -> float:
	var p: Dictionary = gd.capability(22).params
	var q_max: float = float(gd.breakthrough_rules().chance_max)
	if s >= 1.0:
		return q
	return minf(
		minf(2.0 * q, q + float(p.delta_desp)), minf(q_max - tau, q + float(p.delta_max) * (1.0 - q - tau) / (1.0 - s))
	)


## Đạo Đồ E2: #23's extra roll, at most q. [param insight] is the step's current insight
static func q_retry(gd: GameData, q: float, insight: float, s: float, f: float = 1.0) -> float:
	var rules: Dictionary = gd.breakthrough_rules()
	var cap: float = float(rules.failure_insight_cap) / 100.0
	var iota: float = 0.0 if insight >= cap else f * minf(float(rules.failure_insight_pp) / 100.0, cap - insight)
	if s >= 1.0:
		return 0.0
	return minf(q, (float(gd.capability(23).params.delta_max) - iota) / (1.0 - s))


## #23's cost: the greater of its flat years and its share of the realm's lifespan.
static func burn_cost(c: Character, gd: GameData) -> float:
	var p: Dictionary = gd.capability(23).params
	return maxf(float(p.burn_years), float(p.burn_frac) * float(gd.realm(c.realm_index).lifespan))


## Edge Cases: loses one stage. The level drops to the previous stage's first level, or the
static func lose_stage(c: Character, gd: GameData) -> void:
	c.stage = maxi(c.stage - 1, 0)
	c.level = Ladder.stage_first_level(gd, c.realm_index, c.stage)
	c.tu_vi = 0.0


## True if a bare attempt may still be made in this realm step.
static func bare_attempt_left(c: Character, gd: GameData) -> bool:
	return c.bare_attempts < int(gd.ladder().bare_attempt_cap)


## Rolls an attempt at [param chance]. Success enters the next realm's early stage unless
## [param defer_advance] is true. On a failed pill attempt ([param is_pill] == true), any
## [code]q_extras[/code] overflow above [code]q_extras_ceiling_pp[/code] smoothly mitigates
## [code]failure_tu_vi_loss_pct[/code] and [code]failure_tam_ma_gain[/code] by
## [code]1 - overflow / (overflow + 10.0)[/code]. Callers may pass [param pill_rank] (or an
## explicit [param overflow_pp] >= 0) to include pill-grade overflow; defaults remain 100% compatible.
static func resolve_attempt(
	c: Character,
	gd: GameData,
	sheet: StatSheet,
	rng: Variant,
	chance: float,
	is_pill: bool,
	defer_advance: bool = false,
	db: WorldDB = null,
	place_id: String = "",
	pill_rank: int = -1,
	overflow_pp: float = -1.0,
	protector_mitigation: Dictionary = {}
) -> Dictionary:
	var rules: Dictionary = gd.breakthrough_rules()
	var roll: float = rng.randf()
	var out := {
		"success": false,
		"deferred": false,
		"chance": chance,
		"roll": roll,
		"backlash": false,
		"died": false,
		"tu_vi_lost": 0.0,
		"tam_ma_gained": 0.0,
		"points": 0,
		"overflow_pp": 0.0,
		"backlash_mitigation_frac": 0.0,
		"protector_mitigation_applied": false,
		"protector_tu_vi_saved": 0.0,
		"protector_tam_ma_saved": 0.0,
	}
	if is_pill:
		c.attempt_log.append(chance)
	else:
		c.bare_attempts += 1
	if roll < chance:
		if defer_advance:
			out.success = true
			out.deferred = true
			return out
		_enter_next_realm(c, gd, out)
		return out
	if is_pill:
		c.failed_pills += 1
	var eff_overflow_pp: float = 0.0
	var mitigation_frac: float = 0.0
	var mitigation_k: float = float(rules.get("overflow_mitigation_k", OVERFLOW_MITIGATION_K))
	if is_pill:
		if overflow_pp >= 0.0:
			eff_overflow_pp = overflow_pp
			mitigation_frac = overflow_backlash_mitigation(eff_overflow_pp, mitigation_k)
		else:
			var eb: Dictionary = breakthrough_extras_breakdown(c, gd, sheet, maxi(0, pill_rank), db, place_id)
			eff_overflow_pp = float(eb.overflow_pp)
			mitigation_frac = float(eb.backlash_mitigation_frac)
	var ov_mult: float = 1.0 - mitigation_frac
	out.overflow_pp = eff_overflow_pp
	out.backlash_mitigation_frac = mitigation_frac
	var prot_active: bool = bool(protector_mitigation.get("active", false))
	var prot_tv_mult: float = 1.0
	var prot_tm_mult: float = 1.0
	if prot_active:
		if protector_mitigation.has("tu_vi_loss_reduction"):
			prot_tv_mult = clampf(1.0 - float(protector_mitigation.get("tu_vi_loss_reduction", 0.0)), 0.0, 1.0)
		elif protector_mitigation.has("tu_vi_loss_mult"):
			prot_tv_mult = clampf(float(protector_mitigation.get("tu_vi_loss_mult", 1.0)), 0.0, 1.0)
		if protector_mitigation.has("tam_ma_gain_reduction"):
			prot_tm_mult = clampf(1.0 - float(protector_mitigation.get("tam_ma_gain_reduction", 0.0)), 0.0, 1.0)
		elif protector_mitigation.has("tam_ma_gain_mult"):
			prot_tm_mult = clampf(float(protector_mitigation.get("tam_ma_gain_mult", 1.0)), 0.0, 1.0)
	var safe: bool = sheet.has_flag("safe_failure")
	var full_lost: float = 0.0 if safe else c.tu_vi * float(rules.failure_tu_vi_loss_pct) * ov_mult
	var lost: float = full_lost * prot_tv_mult
	c.tu_vi = maxf(0.0, c.tu_vi - lost)
	out.tu_vi_lost = lost
	out["protector_tu_vi_saved"] = maxf(0.0, full_lost - lost) if prot_active else 0.0
	var safe_mult: float = 1.0
	if safe:
		safe_mult = maxf(0.0, float(ProgressionEdges.config(gd).get("player", {}).get("safe_failure_tam_ma_mult", 0.5)))
	var gp_bl_mult: float = 1.0
	if db != null and db.count(GreatProjects.TABLE) > 0:
		var gp_pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
		var gp_bt: Dictionary = GreatProjects.breakthrough_pavilion_bonus(gd, db, c, gp_pid)
		if bool(gp_bt.active):
			gp_bl_mult = float(gp_bt.backlash_mult)
	var raw_tm_input: float = float(rules.failure_tam_ma_gain) * safe_mult * gp_bl_mult * ov_mult
	var mit_tm_input: float = raw_tm_input * prot_tm_mult
	var tm_before: float = c.tam_ma
	var actual_tm_gained: float = CharacterRules.add_tam_ma(c, gd, sheet, mit_tm_input)
	out.tam_ma_gained = actual_tm_gained
	if prot_active:
		var unmit_c: Character = Character.from_dict(c.to_dict())
		unmit_c.tam_ma = tm_before
		var unmit_gained: float = CharacterRules.add_tam_ma(unmit_c, gd, sheet, raw_tm_input)
		out["protector_tam_ma_saved"] = maxf(0.0, unmit_gained - actual_tm_gained)
		out["protector_mitigation_applied"] = true
	var floor_v: float = float(rules.vitality_floor)
	c.vitality = maxf(c.vitality - float(rules.failure_khi_huyet_loss_frac), floor_v)
	var p_back: float = backlash_chance(c, gd, sheet, db, place_id).total / 100.0
	out["backlash_chance"] = p_back
	var hit_back: bool = (
		RngUtils.chance(rng as RandomNumberGenerator, p_back)
		if rng is RandomNumberGenerator
		else (not is_nan(p_back) and p_back > 0.0 and (p_back >= 1.0 or rng.randf() < p_back))
	)
	if hit_back:
		out.backlash = true
		if c.tam_ma >= float(rules.backlash_death_tam_ma_threshold):
			out.died = true
			c.alive = false
			c.death_cause = "Tẩu hỏa nhập ma khi đột phá"
		else:
			c.vitality = floor_v
	return out


## Enters the next realm's early stage (level +1, bar 0, full vitality, points paid, step state cleared).
static func enter_next_realm(c: Character, gd: GameData) -> int:
	var out := {"success": false, "points": 0}
	_enter_next_realm(c, gd, out)
	return int(out.points)


## Moves to the next realm: level +1, bar 0, full vitality, points paid, step state cleared.
static func _enter_next_realm(c: Character, gd: GameData, out: Dictionary) -> void:
	var points_before: int = c.tree_points
	c.realm_index += 1
	c.tu_vi = 0.0
	c.vitality = 1.0
	var res := {"levels": 0, "stages": 0, "tree_points": 0, "levels_gained": [], "stages_reached": []}
	_climb(c, gd, Ladder.band(gd, c.realm_index)[0], res)
	c.bare_attempts = 0
	c.failed_pills = 0
	c.talisman_used = false
	c.attempt_log = []
	c.cap_used = {}
	c.sun_dao_tam_realm_gained = 0
	out.success = true
	out.points = c.tree_points - points_before
