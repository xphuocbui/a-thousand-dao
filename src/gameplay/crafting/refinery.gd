class_name Refinery
extends RefCounted
## Artifact Refining (Luyện Chế Pháp Bảo / Khí Đạo): F1 failure-divider success odds,
## F2 asymptotic Fire + Earth-Fire Furnace fuel cuts, Unbound vs. Personal Soul-Imprint fuel,
## F3 universal grade_cap / heat / forge_scarred clamp / Khí vận crit, F4 material-driven affix
## weight bias & variant convergence, Rule 4 Cave Abode furnace pre-guards, Rule 6 repeatable
## blueprints & Bind-on-Forge Named-Item Forging, decoupled rarity >= 1 catalyst validation,
## decoupled pre-flight refusal gates (4a)-(4g), and two-stage minimal-overshoot knapsack auto-fill.
##
## Spec: design/gdd/artifact-refining.md (Rules 2-8, 10-11, Formulas F1-F6, F8).
## Data: crafting_refining.json (schema_version 2), items_artifacts.json, items_named.json,
## items_materials.json, map_resources.json, map_works.json, province_buildings.json, sects_members.json.
##
## Usage:
## [codeblock]
## var refinery := Refinery.new(gd, db, items)
## var ck: Dictionary = refinery.check(c, "phi_kiem", 1, sheet)
## var chance: Breakdown = refinery.success_chance(c, sheet, 1)
## var r: Dictionary = refinery.refine(c, sheet, rng, "phi_kiem", 1)
## var nr: Dictionary = refinery.named_forge(c, sheet, rng, "blade-whetted-ring", 1)
## [/codeblock]

const OP_CUSTOM := "custom"
const OP_NAMED := "named"
const OP_TIER_RAISE := "tier_raise"
const OP_COMMISSION := "commission"
const OP_TEMPER_A := "temper_a"
const OP_TEMPER_B := "temper_b"
const OP_REATTUNE_ART := "reattune_art"
const EFFECT_HEAVENS_CRAFTSMANSHIP := "Heaven's Craftsmanship"
const FORBIDDEN_MATERIAL_ID := "linh_thach_khoang"
const FURNACE_WORK_ID := "earth_fire_furnace"
const FURNACE_KEY := "w:earth_fire_furnace"
const ARTIFACT_FORGE_KIND := "artifact_forge"
const FOCUS_TIME_REQUIRED := 0.50

## Canonical deterministic base-element tie-break order (artifact-refining.md Rule 5 / AC-AR-07).
const ELEMENT_TIE_ORDER: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]
## Variant elements eligible for Custom Forging convergence opt-in (artifact-refining.md Rule 5).
const FORGEABLE_VARIANTS: Array[String] = ["loi", "am", "hon_don", "bang", "quang", "phong"]

const _RHO_BONUS_OPS := [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION, OP_TEMPER_B]
const _CATALYST_OPS := [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION]
const _COMMISSION_REFUSAL_MSGS := {
	"no_artifact_forge": "no active artifact forge here",
	"seat_closed": "seat forge is closed to all cultivators",
	"sect_hostile": "holding sect is hostile and refuses commission",
	"seat_embargoed": "seat is embargoed to non-members",
}

var _gd: GameData
var _db: WorldDB
var _items: ItemFactory


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


static func _fail(code: String, reason: String, extra: Dictionary = {}) -> Dictionary:
	var out := {"ok": false, "code": code, "reason": reason}
	for k in extra:
		out[k] = extra[k]
	return out


static func _refuse_ck(ck: Dictionary, prefix: String) -> Dictionary:
	return {
		"ok": false,
		"code": str(ck.get("code", "")),
		"reason": str(ck.reason),
		"message": "%s: %s." % [prefix, str(ck.reason)]
	}


static func _check_event_focus(c: Character, opts: Dictionary) -> Dictionary:
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return _fail("event_waiting", "event_waiting")
	var stu: float = float(opts.get("season_time_used", c.season_time_used if c != null else 1.0))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return _fail(
			"insufficient_focus_time",
			"not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0]
		)
	return {}


static func _check_fuel(c: Character, fuel: int, extra: Dictionary = {}, label: String = "fuel") -> Dictionary:
	if c.linh_thach < fuel:
		var d := {"fuel": fuel}
		for k in extra:
			d[k] = extra[k]
		return _fail(
			"insufficient_fuel",
			"needs %d more linh thạch (%s %d, you have %d)" % [fuel - c.linh_thach, label, fuel, c.linh_thach],
			d
		)
	return {}


func _finish_xp(c: Character, cfg: Dictionary, fuel: int, msg: String, xp: float, succeeded: bool) -> Dictionary:
	var final_xp: float = xp if succeeded else xp * float(cfg.fail_xp_fraction)
	var levels: int = c.add_skill_xp(skill(), final_xp, float(cfg.xp_per_level), int(cfg.max_level))
	if levels > 0:
		msg += " Khí Đạo rises to level %d." % c.skill_level(skill())
	return {"levels": levels, "xp": final_xp, "message": "Fuel %d linh thạch. " % fuel + msg}


## Returns crafting_refining.json content from GameData.
func config() -> Dictionary:
	return _gd.file("crafting_refining")


## Returns the Khí Đạo skill id (luyen_khi).
func skill() -> String:
	return str(config().skill)


## IEEE-754 epsilon-safe ceiling (minimum 1) used by all refining fuel and V_req formulas (F2/F5/F6).
static func ceil_pos(x: float) -> int:
	return 1 if (is_nan(x) or x <= 0.0) else maxi(1, int(ceil(x - 1e-6)))


## Resolves the character's effective active Earth-Fire Furnace (Địa Hỏa Lò) level at their home (Rule 4).
## Enforces all three caller pre-guards (at home, not left, level > 0) strictly before calling
## uncapped [method CaveAbode.eff_level]. Capability #14 (Portable Cave Abode) never applies.
static func furnace_level_eff(gd: GameData, db: WorldDB, c: Character) -> int:
	if gd == null or db == null or c == null or c.home_id == "" or c.location_id != c.home_id:
		return 0
	var qi: Dictionary = db.get_record("places", c.home_id).get("qi", {})
	if qi.is_empty():
		return 0
	var mine: Variant = qi.get("layer1", {}).get(c.id, {})
	if not (mine is Dictionary):
		return 0
	var entry: Variant = (mine as Dictionary).get(FURNACE_WORK_ID, {})
	if not (entry is Dictionary) or (entry as Dictionary).is_empty():
		return 0
	var ed: Dictionary = entry as Dictionary
	var level: int = int(ed.get("level", 0))
	if bool(ed.get("left", false)) or level <= 0:
		return 0
	return CaveAbode.eff_level(gd, qi, c.id, FURNACE_KEY, level, 0)


## True when [param c] holds the [code]craft:refining[/code] trait edge (forge_scarred).
func has_forge_scarred(c: Character) -> bool:
	return (
		c != null
		and not c.npc_traits.is_empty()
		and _gd.registry.has_file(NpcTraits.FILE)
		and NpcTraits.opened_hooks(_gd, {"npc_traits": c.npc_traits}).has("craft:refining")
	)


# --- F1: Failure-divider success probability & Breakdown ---------------------------------------


## Computes effective difficulty [code]diff_eff[/code] in percentage points for [param op] at [param tier].
func effective_difficulty(tier: int, op: String = OP_CUSTOM, grade: int = 0) -> float:
	var cfg: Dictionary = config()
	var diffs: Array = cfg.difficulty
	var base_d: float = float(diffs[clampi(tier, 0, diffs.size() - 1)])
	match op:
		OP_NAMED:
			var offsets: Array = cfg.named_diff_offset
			return base_d + float(offsets[clampi(grade, 0, offsets.size() - 1)])
		OP_TEMPER_A:
			return base_d - float(cfg.temper_diff_relief)
		OP_REATTUNE_ART:
			return base_d - float(cfg.get("reattune_art_diff_relief", cfg.temper_diff_relief))
		OP_TEMPER_B:
			return base_d + float(cfg.elevate_diff_step) * float(maxi(0, grade) + 1)
		_:
			return base_d


## Computes surplus structural mass success bonus [code]rho_bonus_pp[/code] (F1).
## Returns 0.0 on Custom Forging and Affix Tempering Mode A; applies on Named, Tier Raise, Commission, Mode B.
func rho_bonus_pp(op: String, rho: float) -> float:
	if not _RHO_BONUS_OPS.has(op) or is_nan(rho) or rho <= 1.0:
		return 0.0
	var cfg: Dictionary = config()
	return minf(float(cfg.rho_bonus_cap), float(cfg.rho_bonus_k) * log(rho))


## Pure F1 success-chance evaluator from explicit numeric inputs, returning a structured [Breakdown]
## in percentage points ([code]min_success..max_success[/code], i.e. 5.0..95.0) with unpolluted step labels.
func success_chance_from_inputs(
	diff_eff: float,
	skill_lv: int,
	comprehension: float,
	kim: float,
	hoa: float,
	rs_total: float,
	rho: float = 1.0,
	op: String = OP_CUSTOM
) -> Breakdown:
	var cfg: Dictionary = config()
	var b := Breakdown.new("Luyện bảo success %")
	b.base("difficulty", 100.0 - (0.0 if is_nan(diff_eff) else diff_eff))
	b.add("khi_dao", float(maxi(0, skill_lv)) * float(cfg.success_per_level))
	b.add("ngo_tinh", (0.0 if is_nan(comprehension) else maxf(0.0, comprehension)) * float(cfg.ngo_tinh_per_point))
	b.add("kim_purity", (0.0 if is_nan(kim) else maxf(0.0, kim)) * float(cfg.kim_success_per_purity))
	b.add("hoa_purity", (0.0 if is_nan(hoa) else maxf(0.0, hoa)) * float(cfg.hoa_success_per_purity))
	var rb: float = rho_bonus_pp(op, rho)
	if rb > 0.0:
		b.add("rho_bonus", rb)
	var rs_eff: float = 0.0 if is_nan(rs_total) else maxf(0.0, rs_total)
	if rs_eff > 0.0:
		var fail_pp: float = maxf(0.0, 100.0 - b.total)
		b.add("refining_success", fail_pp - fail_pp / (1.0 + rs_eff / 100.0))
	b.clamp_to(float(cfg.min_success), float(cfg.max_success))
	return b


## Computes F1 refining success chance (percentage points 5.0..95.0) as a structured [Breakdown].
## Optional [param opts]: [code]{op, grade, rho, diff_eff, furnace_level_eff, refining_success_total}[/code].
func success_chance(c: Character, sheet: StatSheet, tier: int, opts: Dictionary = {}) -> Breakdown:
	var cfg: Dictionary = config()
	var op: String = str(opts.get("op", OP_CUSTOM))
	var diff_eff: float = (
		float(opts["diff_eff"]) if opts.has("diff_eff") else effective_difficulty(tier, op, int(opts.get("grade", 0)))
	)
	var furn_lv: int = (
		int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	)
	var rs_total: float
	if opts.has("refining_success_total"):
		rs_total = float(opts["refining_success_total"])
	else:
		var gp_div: float = (
			float(
				GreatProjects.seat_craft_bonus(_gd, _db, c, str(opts.get("place_id", c.location_id)), false).get(
					"craft_divider_pts", 0.0
				)
			)
			if (
				_db != null
				and c != null
				and _db.count(GreatProjects.TABLE) > 0
				and not bool(opts.get("ignore_great_project", false))
			)
			else 0.0
		)
		rs_total = (
			(sheet.total("refining_success") if sheet != null else 0.0)
			+ float(maxi(0, furn_lv)) * float(cfg.furnace_success_per_level)
			+ gp_div
		)
	var comp: float = sheet.effective("ngo_tinh", c) if sheet != null else float(c.base_stat("ngo_tinh"))
	return success_chance_from_inputs(
		diff_eff,
		c.skill_level(skill()),
		comp,
		c.linh_can.purity("kim"),
		c.linh_can.purity("hoa"),
		rs_total,
		float(opts.get("rho", 1.0)),
		op
	)


## Computes F1 refining success probability [code]p_refine[/code] in [code][0.05, 0.95][/code].
func success_prob(c: Character, sheet: StatSheet, tier: int, opts: Dictionary = {}) -> float:
	return success_chance(c, sheet, tier, opts).total / 100.0


# --- F2 / F3: Asymptotic fuel cut, pre-crit grade expectations, & forging fuel -----------------


## Computes raw Fire purity + home Earth-Fire Furnace (+ optional `dan_lo` Unbound bonus) fuel cut input [code]fuel_cut_raw[/code] (F2).
func fuel_cut_raw(hoa_purity: float, furn_lv: int, gp_unbound_raw_bonus: float = 0.0) -> float:
	var cfg: Dictionary = config()
	return (
		(0.0 if is_nan(hoa_purity) else maxf(0.0, hoa_purity)) * float(cfg.hoa_fuel_cut_per_purity)
		+ float(maxi(0, furn_lv)) * float(cfg.furnace_fuel_cut_per_level)
		+ maxf(0.0, gp_unbound_raw_bonus)
	)


## Computes F2 asymptotic fuel cut strictly below [code]fuel_cut_asym[/code] (0.40), including `dan_lo` Unbound bonus.
func fuel_cut(hoa_purity: float, furn_lv: int, gp_unbound_raw_bonus: float = 0.0) -> float:
	var cfg: Dictionary = config()
	var raw: float = fuel_cut_raw(hoa_purity, furn_lv, gp_unbound_raw_bonus)
	var half: float = float(cfg.fuel_cut_half)
	return 0.0 if (raw <= 0.0 or half <= 0.0) else float(cfg.fuel_cut_asym) * (raw / (raw + half))


## Computes F3 universal [code]grade_cap[/code] clamped to [code][0, min(max_grade, tier + 2)][/code].
func grade_cap(tier: int, skill_lv: int, avg_rarity: float, refine_grade_chance: float = 0.0) -> int:
	var cfg: Dictionary = config()
	var grades_max: int = maxi(0, _gd.artifacts_file().get("grades", []).size() - 1)
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var rgc: float = 0.0 if is_nan(refine_grade_chance) else maxf(0.0, refine_grade_chance)
	var cap: int = (
		1
		+ (maxi(0, skill_lv) / maxi(1, int(cfg.levels_per_grade)))
		+ int(floor(avg_rarity - float(cfg.min_rarity[t]) + 0.5))
		+ int(floor(rgc / maxf(1.0, float(cfg.points_per_grade_cap))))
	)
	return clampi(cap, 0, mini(grades_max, t + 2))


## Computes F3 continuous grade heat [code]s >= 1.0[/code] for Custom Forging (including optional `dan_lo` Master Kiln `grade_heat` bonus).
func grade_heat(
	tier: int,
	rho: float,
	avg_rarity: float,
	refine_grade_chance: float = 0.0,
	furn_lv: int = 0,
	gp_heat_bonus: float = 0.0
) -> float:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var rgc: float = 0.0 if is_nan(refine_grade_chance) else maxf(0.0, refine_grade_chance)
	var safe_rho: float = 1.0 if is_nan(rho) else maxf(1.0, rho)
	return (
		1.0
		+ float(cfg.rho_grade_k) * log(safe_rho)
		+ float(cfg.rarity_heat_k) * maxf(0.0, avg_rarity - float(cfg.min_rarity[t]))
		+ float(cfg.grade_mod_k) * rgc
		+ float(maxi(0, furn_lv)) * float(cfg.furnace_grade_heat)
		+ maxf(0.0, gp_heat_bonus)
	)


## Computes F3 pre-crit grade probability distribution [code]P_pre_crit(0..cap)[/code] dynamically
## from [code]gd.artifacts_file()["grades"][/code], applying [code]forge_scarred[/code] clamp-upward.
func grade_probs_pre_crit(cap: int, heat_s: float, forge_scarred: bool = false) -> PackedFloat64Array:
	var grades: Array = _gd.artifacts_file().get("grades", [])
	var n: int = clampi(cap + 1, 1, grades.size())
	var weights := PackedFloat64Array()
	weights.resize(n)
	var w_sum: float = 0.0
	var s_eff: float = maxf(heat_s, 1e-9)
	for g in n:
		var w: float = float(grades[g].get("weight", 0.0)) * pow(s_eff, float(g))
		weights[g] = w
		w_sum += w
	var probs := PackedFloat64Array()
	probs.resize(n)
	if w_sum <= 0.0:
		probs[0] = 1.0
		return probs
	for g in n:
		probs[g] = weights[g] / w_sum
	if forge_scarred and n >= 2:
		probs[1] += probs[0]
		probs[0] = 0.0
	return probs


## Computes dynamic pre-crit expected [code]value_mult[/code] and [code]power_mult[/code] from
## [code]gd.artifacts_file()["grades"][/code] (F2/F3).
func expected_grade_mults(cap: int, heat_s: float, forge_scarred: bool = false) -> Dictionary:
	var grades: Array = _gd.artifacts_file().get("grades", [])
	var probs: PackedFloat64Array = grade_probs_pre_crit(cap, heat_s, forge_scarred)
	var e_val: float = 0.0
	var e_pow: float = 0.0
	for g in probs.size():
		e_val += probs[g] * float(grades[g].get("value_mult", 1.0))
		e_pow += probs[g] * float(grades[g].get("power_mult", 1.0))
	return {"e_mult_pre_crit": e_val, "e_power_pre_crit": e_pow, "probs": probs}


## Returns the Unbound Custom Forging base fuel rate for [param tier] (`0.58` for T0–T2, `0.85` for T3–T4;
## Council D2 smoothing via `base_fuel_rate_by_tier`, falling back to `base_fuel_rate`).
func unbound_fuel_rate(tier: int) -> float:
	var cfg: Dictionary = config()
	var by_t: Array = Array(cfg.get("base_fuel_rate_by_tier", []))
	if not by_t.is_empty():
		return float(by_t[clampi(tier, 0, by_t.size() - 1)])
	return float(cfg.base_fuel_rate)


## Pure F2 Custom Forging fuel evaluator from explicit inputs (Unbound Tradeable vs. Personal Soul-Imprint).
## For Unbound Custom Forging (`bound == false`), `dan_lo` adds ONLY [param gp_unbound_raw_bonus] inside `fuel_cut_asym = 0.40`
## (never applying [param gp_fuel_mult]); for Personal Bound Forging (`bound == true`), multiplies by [param gp_fuel_mult] (`>= 0.70`, `AC-GP-10`).
func custom_fuel_from_inputs(
	base_id: String,
	tier: int,
	bound: bool,
	skill_lv: int,
	avg_rarity: float,
	rho: float,
	hoa_purity: float,
	furn_lv: int,
	refine_grade_chance: float = 0.0,
	forge_scarred: bool = false,
	gp_fuel_mult: float = 1.0,
	gp_unbound_raw_bonus: float = 0.0,
	gp_heat_bonus: float = 0.0
) -> int:
	var cfg: Dictionary = config()
	var base_val: float = float(_gd.artifact_base(base_id).get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var ex: Dictionary = expected_grade_mults(
		grade_cap(tier, skill_lv, avg_rarity, refine_grade_chance),
		grade_heat(tier, rho, avg_rarity, refine_grade_chance, furn_lv, gp_heat_bonus),
		forge_scarred
	)
	if bound:
		return ceil_pos(
			(
				base_val
				* t_scale
				* float(ex.e_power_pre_crit)
				* float(cfg.personal_fuel_rate)
				* (1.0 - fuel_cut(hoa_purity, furn_lv))
				* gp_fuel_mult
			)
		)
	return ceil_pos(
		(
			base_val
			* t_scale
			* float(ex.e_mult_pre_crit)
			* unbound_fuel_rate(tier)
			* (1.0 - fuel_cut(hoa_purity, furn_lv, gp_unbound_raw_bonus))
		)
	)


## Pure F2 Named-Item Forging fuel evaluator from explicit inputs (Bind-on-Forge, power_mult scaled).
func named_fuel_from_inputs(
	base_id: String, tier: int, grade: int, hoa_purity: float, furn_lv: int, gp_fuel_mult: float = 1.0
) -> int:
	var cfg: Dictionary = config()
	return ceil_pos(
		(
			float(_gd.artifact_base(base_id).get("base_value", 0))
			* float(_gd.artifact_tier(tier).get("value_scale", 1.0))
			* float(_gd.artifact_grade(grade).get("power_mult", 1.0))
			* float(cfg.named_fuel_mult)
			* (1.0 - fuel_cut(hoa_purity, furn_lv))
			* gp_fuel_mult
		)
	)


## Pure F5 base Tier Raising fuel ([code]fuel_raise_base[/code], evaluated at [code]fuel_cut = 0[/code])
## for raising [param base_id] at [param grade] from [param from_tier] to [code]from_tier + 1[/code].
func tier_raise_fuel_base(base_id: String, from_tier: int, grade: int) -> int:
	var base_val: float = float(_gd.artifact_base(base_id).get("base_value", 0))
	var delta_base: float = maxf(
		1.0,
		(
			base_val
			* (
				float(_gd.artifact_tier(from_tier + 1).get("value_scale", 1.0))
				- float(_gd.artifact_tier(from_tier).get("value_scale", 1.0))
			)
		)
	)
	return ceil_pos(
		float(config().raise_fuel_mult) * delta_base * float(_gd.artifact_grade(grade).get("power_mult", 1.0))
	)


## Pure F5 Personal Tier Raising fuel evaluator from explicit inputs (honors [code]rho_fuel_k[/code] and
## preserves exact telescoping parity `T2 Named + T2->T3 + T3->T4 == Direct T4 Named` under `dan_lo` `gp_fuel_mult`, `AC-GP-10`).
func tier_raise_fuel_from_inputs(
	base_id: String,
	from_tier: int,
	grade: int,
	hoa_purity: float,
	furn_lv: int,
	rho: float = 1.0,
	gp_fuel_mult: float = 1.0
) -> int:
	var cfg: Dictionary = config()
	var rho_mult: float = 1.0 + float(cfg.get("rho_fuel_k", 0.0)) * maxf(0.0, rho - 1.0)
	if (
		gp_fuel_mult < 1.0 - 1e-12
		and absf(rho_mult - 1.0) < 1e-9
		and absf(float(cfg.raise_fuel_mult) - float(cfg.named_fuel_mult)) < 1e-9
	):
		return maxi(
			1,
			(
				named_fuel_from_inputs(base_id, from_tier + 1, grade, hoa_purity, furn_lv, gp_fuel_mult)
				- named_fuel_from_inputs(base_id, from_tier, grade, hoa_purity, furn_lv, gp_fuel_mult)
			)
		)
	return ceil_pos(
		(
			float(tier_raise_fuel_base(base_id, from_tier, grade))
			* rho_mult
			* (1.0 - fuel_cut(hoa_purity, furn_lv))
			* gp_fuel_mult
		)
	)


## Pure F5 Option A Master Refiner Commission fuel split ([code]{total, base, fee}[/code], at [code]fuel_cut = 0[/code]).
func commission_fuel_breakdown(base_id: String, from_tier: int, grade: int) -> Dictionary:
	var base_fuel: int = tier_raise_fuel_base(base_id, from_tier, grade)
	var total: int = ceil_pos(float(base_fuel) * float(config().commission_fuel_mult))
	return {"total": total, "base": base_fuel, "fee": maxi(0, total - base_fuel)}


## Pure F6 Affix Tempering Mode A (Re-temper) fuel evaluator from explicit inputs.
func temper_a_fuel_from_inputs(
	base_id: String,
	tier: int,
	grade: int,
	locked: bool,
	forge_scarred: bool,
	hoa_purity: float,
	furn_lv: int,
	gp_fuel_mult: float = 1.0
) -> int:
	var cfg: Dictionary = config()
	var lock_mult: float = 1.0 if (not locked or forge_scarred) else float(cfg.lock_fuel_mult)
	return ceil_pos(
		(
			float(cfg.temper_fuel_mult)
			* float(_gd.artifact_base(base_id).get("base_value", 0))
			* float(_gd.artifact_tier(tier).get("value_scale", 1.0))
			* float(_gd.artifact_grade(grade).get("power_mult", 1.0))
			* lock_mult
			* (1.0 - fuel_cut(hoa_purity, furn_lv))
			* gp_fuel_mult
		)
	)


## Pure Mode-A Masterwork Art Re-Attunement fuel evaluator (`T1-06`).
func reattune_art_fuel_from_inputs(
	base_id: String,
	tier: int,
	grade: int,
	hoa_purity: float,
	furn_lv: int,
	gp_fuel_mult: float = 1.0
) -> int:
	var cfg: Dictionary = config()
	return ceil_pos(
		(
			float(cfg.get("reattune_art_fuel_mult", cfg.temper_fuel_mult))
			* float(_gd.artifact_base(base_id).get("base_value", 0))
			* float(_gd.artifact_tier(tier).get("value_scale", 1.0))
			* float(_gd.artifact_grade(grade).get("power_mult", 1.0))
			* (1.0 - fuel_cut(hoa_purity, furn_lv))
			* gp_fuel_mult
		)
	)


## Pure F6 Affix Tempering Mode B (Elevate Grade [code]from_grade -> from_grade + 1[/code]) fuel evaluator.
func temper_b_fuel_from_inputs(
	base_id: String,
	tier: int,
	from_grade: int,
	hoa_purity: float,
	furn_lv: int,
	rho: float = 1.0,
	gp_fuel_mult: float = 1.0
) -> int:
	var cfg: Dictionary = config()
	var delta_pow: float = maxf(
		0.0,
		(
			float(_gd.artifact_grade(from_grade + 1).get("power_mult", 1.0))
			- float(_gd.artifact_grade(from_grade).get("power_mult", 1.0))
		)
	)
	var rho_mult: float = 1.0 + float(cfg.get("rho_fuel_k", 0.0)) * maxf(0.0, rho - 1.0)
	return ceil_pos(
		(
			float(cfg.elevate_fuel_mult)
			* float(_gd.artifact_base(base_id).get("base_value", 0))
			* float(_gd.artifact_tier(tier).get("value_scale", 1.0))
			* delta_pow
			* rho_mult
			* (1.0 - fuel_cut(hoa_purity, furn_lv))
			* gp_fuel_mult
		)
	)


## Pure expected post-crit market value [code]E[V_out][/code] for Custom Forging (Formula J verification).
func expected_custom_value_post_crit(
	base_id: String, tier: int, cap: int, heat_s: float, p_crit: float, forge_scarred: bool = false
) -> float:
	var grades: Array = _gd.artifacts_file().get("grades", [])
	var max_g: int = maxi(0, grades.size() - 1)
	var probs: PackedFloat64Array = grade_probs_pre_crit(cap, heat_s, forge_scarred)
	var pc: float = clampf(p_crit, 0.0, 1.0)
	var e_mult: float = 0.0
	for g in probs.size():
		e_mult += (
			probs[g]
			* (
				(1.0 - pc) * float(grades[g].get("value_mult", 1.0))
				+ pc * float(grades[mini(max_g, g + 1)].get("value_mult", 1.0))
			)
		)
	return (
		float(_gd.artifact_base(base_id).get("base_value", 0))
		* float(_gd.artifact_tier(tier).get("value_scale", 1.0))
		* e_mult
	)


func _gp_kiln_terms(c: Character, is_unbound: bool, opts: Dictionary = {}) -> Dictionary:
	if _db == null or c == null or _db.count(GreatProjects.TABLE) == 0 or bool(opts.get("ignore_great_project", false)):
		return {
			"active": false,
			"perk_active": false,
			"fuel_mult_gp": 1.0,
			"unbound_fuel_cut_bonus": 0.0,
			"grade_heat_bonus": 0.0,
			"fee": 0,
			"holder_id": ""
		}
	return GreatProjects.seat_craft_bonus(_gd, _db, c, str(opts.get("place_id", c.location_id)), is_unbound)


## Quotes Great Project `dan_lo` Master Kiln usage against `c.linh_thach`, mirroring [method Alchemy.quote_attempt]:
## if `gp_fee > 0` and `purse < fuel_with_gp + gp_fee`, falls back cleanly to non-kiln crafting (`use_gp_kiln = false`,
## `gp_fee = 0`, undiscounted `fuel_no_gp`, zero kiln bonuses) so pre-check and action stay 100% consistent.
func _quote_gp_kiln(c: Character, gp_terms: Dictionary, fuel_with_gp: int, fuel_no_gp: int) -> Dictionary:
	var gp_active: bool = bool(gp_terms.get("active", false))
	var gp_fee: int = int(gp_terms.get("fee", 0)) if gp_active else 0
	var purse: int = c.linh_thach if c != null else 0
	var use_gp_kiln: bool = gp_active and (gp_fee <= 0 or purse >= fuel_with_gp + gp_fee)
	var eff_fuel: int = fuel_with_gp if use_gp_kiln else fuel_no_gp
	var eff_fee: int = gp_fee if use_gp_kiln else 0
	return {
		"use_gp_kiln": use_gp_kiln,
		"fuel": eff_fuel,
		"gp_fee": eff_fee,
		"total_lt": eff_fuel + eff_fee,
		"grade_heat_bonus": float(gp_terms.get("grade_heat_bonus", 0.0)) if use_gp_kiln else 0.0,
	}


## Computes F2/F5/F6 linh thạch fuel for one refining attempt.
## Supports both legacy 2-arg preview calls [code]fuel_cost(base_id, tier)[/code] and full character-aware calls.
## Optional [param opts]: [code]{op, bound, grade, from_tier, locked, rho, avg_rarity, furnace_level_eff, refine_grade_chance, forge_scarred}[/code].
func fuel_cost(base_id: String, tier: int, c: Character = null, sheet: StatSheet = null, opts: Dictionary = {}) -> int:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var op: String = str(opts.get("op", OP_CUSTOM))
	var furn_lv: int = (
		int(opts["furnace_level_eff"])
		if opts.has("furnace_level_eff")
		else (furnace_level_eff(_gd, _db, c) if c != null else 0)
	)
	var hoa: float = c.linh_can.purity("hoa") if c != null else 0.0
	var rho: float = float(opts.get("rho", 1.0))
	match op:
		OP_NAMED:
			return named_fuel_from_inputs(
				base_id, t, int(opts.get("grade", 1)), hoa, furn_lv, float(_gp_kiln_terms(c, false, opts).fuel_mult_gp)
			)
		OP_TIER_RAISE:
			return tier_raise_fuel_from_inputs(
				base_id,
				int(opts.get("from_tier", maxi(0, t - 1))),
				int(opts.get("grade", 0)),
				hoa,
				furn_lv,
				rho,
				float(_gp_kiln_terms(c, false, opts).fuel_mult_gp)
			)
		OP_COMMISSION:
			return int(
				(
					commission_fuel_breakdown(
						base_id, int(opts.get("from_tier", maxi(0, t - 1))), int(opts.get("grade", 0))
					)
					. total
				)
			)
		OP_TEMPER_A:
			var scarred_ta: bool = (
				bool(opts["forge_scarred"])
				if opts.has("forge_scarred")
				else (has_forge_scarred(c) if c != null else false)
			)
			return temper_a_fuel_from_inputs(
				base_id,
				t,
				int(opts.get("grade", 1)),
				bool(opts.get("locked", false)),
				scarred_ta,
				hoa,
				furn_lv,
				float(_gp_kiln_terms(c, false, opts).fuel_mult_gp)
			)
		OP_TEMPER_B:
			return temper_b_fuel_from_inputs(
				base_id,
				t,
				int(opts.get("grade", 0)),
				hoa,
				furn_lv,
				rho,
				float(_gp_kiln_terms(c, false, opts).fuel_mult_gp)
			)
		OP_REATTUNE_ART:
			return reattune_art_fuel_from_inputs(
				base_id,
				t,
				int(opts.get("grade", 3)),
				hoa,
				furn_lv,
				float(_gp_kiln_terms(c, false, opts).fuel_mult_gp)
			)
	var bound: bool = bool(opts.get("bound", false))
	var skill_lv: int = c.skill_level(skill()) if c != null else int(cfg.min_level[t])
	var rgc: float = (
		float(opts["refine_grade_chance"])
		if opts.has("refine_grade_chance")
		else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	)
	var scarred: bool = (
		bool(opts["forge_scarred"]) if opts.has("forge_scarred") else (has_forge_scarred(c) if c != null else false)
	)
	var gp_c: Dictionary = _gp_kiln_terms(c, not bound, opts)
	return custom_fuel_from_inputs(
		base_id,
		t,
		bound,
		skill_lv,
		float(opts.get("avg_rarity", float(cfg.min_rarity[t]))),
		rho,
		hoa,
		furn_lv,
		rgc,
		scarred,
		float(gp_c.fuel_mult_gp),
		float(gp_c.unbound_fuel_cut_bonus),
		float(gp_c.grade_heat_bonus)
	)


# --- Requirement helpers -----------------------------------------------------------------------


## Computes required structural material value [code]V_req[/code] for [param op] at [param tier] / [param grade].
func required_v_struct(tier: int, op: String = OP_CUSTOM, grade: int = 0) -> int:
	var cfg: Dictionary = config()
	var v_mats: Array = cfg.v_mat
	var t: int = clampi(tier, 0, v_mats.size() - 1)
	var base_v: float = float(v_mats[t])
	match op:
		OP_NAMED:
			var mults: Array = cfg.named_mat_mult
			return ceil_pos(base_v * float(mults[clampi(grade, 0, mults.size() - 1)]))
		OP_TIER_RAISE, OP_COMMISSION:
			return ceil_pos(base_v * float(cfg.raise_mat_mult))
		OP_TEMPER_A:
			return ceil_pos(base_v * float(cfg.temper_mat_frac))
		OP_REATTUNE_ART:
			return ceil_pos(base_v * float(cfg.get("reattune_art_mat_frac", cfg.temper_mat_frac)))
		OP_TEMPER_B:
			return ceil_pos(base_v * float(cfg.elevate_mat_mult))
		_:
			return int(v_mats[t])


## Computes nominal Khí Đạo level requirement for [param op] at [param tier] / [param grade].
## Personal refining permits stretch attempts at [code]max(0, req_level - 1)[/code] (Rule 5).
func required_min_level(tier: int, op: String = OP_CUSTOM, grade: int = 0) -> int:
	var cfg: Dictionary = config()
	var mins: Array = cfg.min_level
	var req: int = int(mins[clampi(tier, 0, mins.size() - 1)])
	if op == OP_NAMED:
		var bp_mins: Array = cfg.blueprint_min_level
		req = maxi(req, int(bp_mins[clampi(grade, 0, bp_mins.size() - 1)]))
	return req


# --- AC-4: Two-stage minimal-overshoot knapsack picker -----------------------------------------


static func _gcd(a: int, b: int) -> int:
	var x: int = absi(a)
	var y: int = absi(b)
	while y != 0:
		var tmp: int = x % y
		x = y
		y = tmp
	return maxi(1, x)


## Solves two-stage minimal-overshoot structural material selection over [param c]'s qualifying stacks
## ([code]rarity >= min_rarity[tier][/code], excluding [code]linh_thach_khoang[/code]):
## Stage 1 minimizes max rarity tier drawn first, then minimizes overshoot [code]V_struct - V_req >= 0[/code]
## (breaking template ties deterministically by [code](rarity, base_value, template_id)[/code]);
## Stage 2 allocates units across matching stacks in ascending
## [code](rarity, base_value, template_id, origin_market, item_id)[/code], exhausting earlier stacks first.
## Pure (zero WorldDB writes, zero RNG draws).
## Returns [code]{ok, units: [{id, take}], v_struct, v_req, overshoot, max_rarity, missing}[/code].
func pick_materials(c: Character, tier: int, v_req_override: int = -1, min_rarity_override: int = -1) -> Dictionary:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var min_r: int = min_rarity_override if min_rarity_override >= 0 else int(cfg.min_rarity[t])
	var v_req: int = v_req_override if v_req_override >= 0 else int(cfg.v_mat[t])
	if v_req <= 0:
		return {"ok": true, "units": [], "v_struct": 0, "v_req": 0, "overshoot": 0, "max_rarity": 0, "missing": ""}

	var by_tpl: Dictionary = {}
	var rejected_tpl: Dictionary = {}
	var total_avail: int = 0
	for raw in _db.items_of(c.id):
		var it: Dictionary = raw
		if it.get("kind", "") != "material":
			continue
		var tpl: String = str(it.get("template", ""))
		var qty: int = int(it.get("qty", 1))
		if tpl == "" or tpl == FORBIDDEN_MATERIAL_ID or rejected_tpl.has(tpl) or qty <= 0:
			continue
		if by_tpl.has(tpl):
			var grp: Dictionary = by_tpl[tpl]
			total_avail += qty * int(grp["base_value"])
			grp["total_qty"] = int(grp["total_qty"]) + qty
			(grp["stacks"] as Array).append(it)
			continue
		var mdef: Dictionary = _gd.material(tpl)
		var r: int = int(mdef.get("rarity", 0))
		if mdef.is_empty() or r < min_r:
			rejected_tpl[tpl] = true
			continue
		var val: int = maxi(1, int(mdef.get("base_value", 1)))
		total_avail += qty * val
		by_tpl[tpl] = {"template": tpl, "rarity": r, "base_value": val, "total_qty": qty, "stacks": [it]}

	if total_avail < v_req:
		return {
			"ok": false,
			"units": [],
			"v_struct": 0,
			"v_req": v_req,
			"overshoot": 0,
			"max_rarity": 0,
			"missing": "%d more structural material value of rarity >= %d" % [v_req - total_avail, min_r]
		}

	var templates: Array = by_tpl.values()
	templates.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a["rarity"]) != int(b["rarity"]):
				return int(a["rarity"]) < int(b["rarity"])
			if int(a["base_value"]) != int(b["base_value"]):
				return int(a["base_value"]) < int(b["base_value"])
			return str(a["template"]) < str(b["template"])
	)

	var max_r: int = 0
	var cum_val: int = 0
	var idx: int = 0
	var t_count: int = templates.size()
	while idx < t_count:
		var cur_r: int = int(templates[idx]["rarity"])
		while idx < t_count and int(templates[idx]["rarity"]) == cur_r:
			cum_val += int(templates[idx]["total_qty"]) * int(templates[idx]["base_value"])
			idx += 1
		if cum_val >= v_req:
			max_r = cur_r
			break

	var cands: Array = []
	for g in templates:
		if int(g["rarity"]) <= max_r:
			cands.append(g)

	var m: int = cands.size()
	var g_div: int = int(cands[0]["base_value"])
	for k in range(1, m):
		g_div = _gcd(g_div, int(cands[k]["base_value"]))
	var req_s: int = (v_req + g_div - 1) / g_div
	var vals := PackedInt32Array()
	vals.resize(m)
	var caps := PackedInt32Array()
	caps.resize(m)
	var max_v_s: int = 0
	for k in m:
		var vs: int = int(cands[k]["base_value"]) / g_div
		vals[k] = vs
		max_v_s = maxi(max_v_s, vs)
		caps[k] = mini(int(cands[k]["total_qty"]), (req_s + vs - 1) / vs)

	var limit: int = req_s + max_v_s - 1
	var reached := PackedByteArray()
	reached.resize(limit + 1)
	reached.fill(0)
	reached[0] = 1
	var parent_tpl := PackedInt32Array()
	parent_tpl.resize(limit + 1)
	parent_tpl.fill(-1)
	var count_k := PackedInt32Array()
	count_k.resize(limit + 1)
	var best_sum: int = limit + 1
	for k in m:
		var v: int = vals[k]
		var cap: int = caps[k]
		var upper: int = mini(limit, mini(best_sum - 1, req_s - 1 + v))
		if upper < v:
			continue
		var sentinel: int = cap + 1
		for i in upper + 1:
			count_k[i] = 0 if reached[i] == 1 else sentinel
		for s in range(v, upper + 1):
			if reached[s] == 1:
				continue
			var prev_c: int = count_k[s - v]
			if prev_c < cap:
				reached[s] = 1
				count_k[s] = prev_c + 1
				parent_tpl[s] = k
				if s >= req_s:
					best_sum = s
					break
		if best_sum == req_s:
			break

	var counts := PackedInt32Array()
	counts.resize(m)
	counts.fill(0)
	var cur: int = best_sum
	while cur > 0:
		var tk: int = parent_tpl[cur]
		counts[tk] += 1
		cur -= vals[tk]

	var units: Array = []
	for k in m:
		var need_u: int = counts[k]
		if need_u <= 0:
			continue
		var stacks: Array = cands[k]["stacks"]
		stacks.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				var oa: String = str(a.get("origin_market", ""))
				var ob: String = str(b.get("origin_market", ""))
				return oa < ob if oa != ob else str(a.get("id", "")) < str(b.get("id", ""))
		)
		for st in stacks:
			if need_u <= 0:
				break
			var take: int = mini(int(st.get("qty", 1)), need_u)
			if take > 0:
				units.append({"id": str(st.get("id", "")), "take": take})
				need_u -= take

	var v_struct: int = best_sum * g_div
	return {
		"ok": true,
		"units": units,
		"v_struct": v_struct,
		"v_req": v_req,
		"overshoot": v_struct - v_req,
		"max_rarity": max_r,
		"missing": ""
	}


# --- AC-3: Pure material & pre-flight gate validation ------------------------------------------


## Validates an explicit material submission [param submitted] ([code][{id, take}][/code] or
## [code][{id, qty}][/code]) against gates (4d) forbidden ore, (4f) stack quantity / duplicate-ID
## over-allocation, and (4c) structural rarity & value [code]V_struct >= v_req[/code].
## Pure (zero WorldDB writes, zero RNG draws).
func validate_materials(
	c: Character, submitted: Array, v_req: int, min_r: int, allow_catalysts: bool = false
) -> Dictionary:
	var taken_by_id: Dictionary = {}
	var v_struct: int = 0
	var v_cat: int = 0
	var rarity_val_sum: float = 0.0
	var normalized: Array = []
	for raw in submitted:
		if not (raw is Dictionary):
			return _fail("invalid_material", "material entry must be a Dictionary")
		var entry: Dictionary = raw
		var iid: String = str(entry.get("id", ""))
		var take: int = int(entry.get("take", entry.get("qty", 0)))
		if take <= 0:
			return _fail("invalid_qty", "material quantity must be positive (got %d for '%s')" % [take, iid])
		if iid == "":
			return _fail("invalid_material", "material entry missing item id")
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty() or str(it.get("owner_id", "")) != c.id or str(it.get("kind", "")) != "material":
			return _fail("invalid_material", "material stack '%s' is not an owned material" % iid)
		var tpl: String = str(it.get("template", ""))
		if tpl == FORBIDDEN_MATERIAL_ID:
			return _fail("forbidden_material", "linh_thach_khoang cannot be used as a refining material")
		var stack_qty: int = int(it.get("qty", 1))
		var accum: int = int(taken_by_id.get(iid, 0)) + take
		if accum > stack_qty:
			return _fail(
				"qty_exceeds_stack", "requested %d of '%s' exceeds owned stack quantity %d" % [accum, iid, stack_qty]
			)
		taken_by_id[iid] = accum
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty():
			return _fail("unknown_material", "unknown material template '%s'" % tpl)
		var r: int = int(mdef.get("rarity", 0))
		var unit_v: int = maxi(1, int(mdef.get("base_value", 1)))
		if r < min_r:
			if not allow_catalysts or r < 1:
				return _fail(
					"low_rarity_material", "materials for this tier require rarity >= %d (got rarity %d)" % [min_r, r]
				)
			v_cat += take * unit_v
		else:
			v_struct += take * unit_v
			rarity_val_sum += float(take * unit_v) * float(r)
		normalized.append({"id": iid, "take": take})
	if v_struct < v_req:
		return _fail(
			"insufficient_materials",
			"needs %d more structural material value of rarity >= %d" % [v_req - v_struct, min_r],
			{"v_struct": v_struct, "v_cat": v_cat, "v_req": v_req}
		)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"units": normalized,
		"v_struct": v_struct,
		"v_cat": v_cat,
		"v_req": v_req,
		"avg_rarity": rarity_val_sum / float(maxi(1, v_struct)),
		"rho": float(v_struct) / float(maxi(1, v_req))
	}


## Computes F3 Khí vận crit probability [code]p_crit = clamp(eff(khi_van) * crit_per_khi_van, 0, crit_cap)[/code].
## Custom Forging only (disabled on Named Forging, Tier Raising, and Mode B).
func crit_chance(c: Character, sheet: StatSheet = null, opts: Dictionary = {}) -> float:
	var cfg: Dictionary = config()
	var kv: float = (
		float(opts["khi_van"])
		if opts.has("khi_van")
		else (
			sheet.effective("khi_van", c)
			if (sheet != null and c != null)
			else (float(c.base_stat("khi_van")) if c != null else 0.0)
		)
	)
	return clampf(maxf(0.0, 0.0 if is_nan(kv) else kv) * float(cfg.crit_per_khi_van), 0.0, float(cfg.crit_cap))


## Rolls Custom Forging grade and Khí vận crit in strict ADR-0002 draw order:
## (1) [code]roll_grade = rng.randf()[/code] over normalized [code]0..cap[/code] CDF with optional
## [code]forge_scarred[/code] clamp-upward [code]max(min(1, cap), rolled)[/code];
## (2) [code]roll_crit = rng.randf()[/code] (always drawn on Custom Forging success;
## [code]< p_crit[/code] steps [code]final_grade = min(max_grade, grade_pre_crit + 1)[/code]).
## Returns [code]{grade_pre_crit, grade, crit, roll_grade, roll_crit}[/code].
func roll_custom_grade(
	rng: RandomNumberGenerator, cap: int, heat_s: float, p_crit: float, forge_scarred: bool = false
) -> Dictionary:
	var max_g: int = maxi(0, _gd.artifacts_file().get("grades", []).size() - 1)
	var safe_cap: int = clampi(cap, 0, max_g)
	var probs: PackedFloat64Array = grade_probs_pre_crit(safe_cap, heat_s, forge_scarred)
	var u_grade: float = rng.randf()
	var g_pre: int = safe_cap
	var cum: float = 0.0
	var last_pos: int = 0
	for g in probs.size():
		if probs[g] > 0.0:
			last_pos = g
		cum += probs[g]
		if u_grade < cum:
			g_pre = g
			break
	if g_pre >= probs.size() or probs[g_pre] <= 0.0:
		g_pre = last_pos
	if forge_scarred and g_pre == 0:
		g_pre = mini(1, safe_cap)
	var u_crit: float = rng.randf()
	var is_crit: bool = p_crit > 0.0 and u_crit < p_crit
	return {
		"grade_pre_crit": g_pre,
		"grade": mini(max_g, g_pre + 1) if is_crit else g_pre,
		"crit": is_crit,
		"roll_grade": u_grade,
		"roll_crit": u_crit
	}


# --- F4: Material resource kind, element resolution, variant convergence, & affix bias --------


## Resolves live [code]resource_kind[/code] for material [param template_id] from
## [code]map_resources.json:resource_kind[/code] (falling back to [code]items_materials.json[/code]
## and default [code]"ore"[/code]; never hardcoded material IDs).
func material_resource_kind(template_id: String) -> String:
	if _gd.registry != null and _gd.registry.has_file(MapProduction.DATA_FILE):
		var rk_map: Dictionary = _gd.file(MapProduction.DATA_FILE).get("resource_kind", {})
		if rk_map.has(template_id):
			return str(rk_map[template_id])
	return str(_gd.material(template_id).get("resource_kind", "ore"))


## Pure structural-material analyzer over entries with [code]rarity >= min_r[/code].
## Excludes low-rarity catalysts completely; zero WorldDB writes, zero RNG draws.
func analyze_structural_materials(units: Array, min_r: int) -> Dictionary:
	var v_struct: int = 0
	var elem_values: Dictionary = {}
	var kind_values: Dictionary = {}
	var entries: Array = []
	for raw in units:
		if not (raw is Dictionary):
			continue
		var iid: String = str((raw as Dictionary).get("id", ""))
		var take: int = int((raw as Dictionary).get("take", (raw as Dictionary).get("qty", 0)))
		if iid == "" or take <= 0:
			continue
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty():
			continue
		var tpl: String = str(it.get("template", ""))
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty() or int(mdef.get("rarity", 0)) < min_r:
			continue
		var val: int = take * maxi(1, int(mdef.get("base_value", 1)))
		var el: String = str(mdef.get("element", ""))
		var rk: String = material_resource_kind(tpl)
		v_struct += val
		if el != "":
			elem_values[el] = int(elem_values.get(el, 0)) + val
		kind_values[rk] = int(kind_values.get(rk, 0)) + val
		entries.append(
			{
				"id": iid,
				"template": tpl,
				"element": el,
				"resource_kind": rk,
				"value": val,
				"origin_market": str(it.get("origin_market", ""))
			}
		)
	var elem_shares: Dictionary = {}
	var kind_shares: Dictionary = {}
	if v_struct > 0:
		var denom: float = float(v_struct)
		for el in elem_values:
			elem_shares[str(el)] = float(elem_values[el]) / denom
		for rk in kind_values:
			kind_shares[str(rk)] = float(kind_values[rk]) / denom
	return {
		"v_struct": v_struct,
		"elem_values": elem_values,
		"elem_shares": elem_shares,
		"kind_values": kind_values,
		"kind_shares": kind_shares,
		"entries": entries
	}


## True iff [param c] holds variant root [param variant_id] and submitted structural shares
## [param elem_shares] satisfy its Custom Forging convergence requirement (Rule 5).
func can_converge_variant(c: Character, variant_id: String, elem_shares: Dictionary) -> bool:
	if c == null or not FORGEABLE_VARIANTS.has(variant_id) or not c.linh_can.has(variant_id):
		return false
	match variant_id:
		"loi":
			return (
				float(elem_shares.get("hoa", 0.0)) >= 0.25 - 1e-9 and float(elem_shares.get("kim", 0.0)) >= 0.25 - 1e-9
			)
		"am":
			return (
				float(elem_shares.get("tho", 0.0)) >= 0.25 - 1e-9 and float(elem_shares.get("thuy", 0.0)) >= 0.25 - 1e-9
			)
		"bang":
			return float(elem_shares.get("thuy", 0.0)) >= 0.50 - 1e-9
		"quang":
			return float(elem_shares.get("hoa", 0.0)) >= 0.50 - 1e-9
		"phong":
			return true
		"hon_don":
			var count: int = 0
			for e in ELEMENT_TIE_ORDER:
				if float(elem_shares.get(e, 0.0)) >= 0.20 - 1e-9:
					count += 1
			return count >= 3
	return false


## Returns all forgeable variant elements eligible for Custom Forging opt-in given [param c] and
## structural element shares [param elem_shares]. Pure, deterministic order.
func eligible_variant_elements(c: Character, elem_shares: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for vid in FORGEABLE_VARIANTS:
		if can_converge_variant(c, vid, elem_shares):
			out.append(vid)
	return out


## Resolves Custom Forging element from structural element values/shares (Rule 5):
## largest base-element share wins; exact ties resolve via [code]opts.tie_break_elem[/code] or
## deterministic headless order [code]kim -> moc -> thuy -> hoa -> tho[/code]; elementless materials
## yield [code]""[/code]; optional [code]opts.variant_elem[/code] validates variant-root convergence.
func resolve_custom_element(
	c: Character, elem_values: Dictionary, elem_shares: Dictionary, opts: Dictionary = {}
) -> Dictionary:
	var max_val: int = 0
	for e in ELEMENT_TIE_ORDER:
		max_val = maxi(max_val, int(elem_values.get(e, 0)))
	var tied: Array[String] = []
	if max_val > 0:
		for e in ELEMENT_TIE_ORDER:
			if int(elem_values.get(e, 0)) == max_val:
				tied.append(e)
	var base_elem: String = ""
	if not tied.is_empty():
		var tb: String = str(opts.get("tie_break_elem", ""))
		base_elem = tb if (tied.size() > 1 and tb != "" and tied.has(tb)) else tied[0]
	var elig_variants: Array[String] = eligible_variant_elements(c, elem_shares)
	var variant_opt: String = str(opts.get("variant_elem", ""))
	if variant_opt != "":
		if not can_converge_variant(c, variant_opt, elem_shares):
			return _fail(
				"invalid_variant_convergence",
				"cannot converge variant element '%s' with current root and structural materials" % variant_opt,
				{"element": base_elem, "tied_elements": tied, "eligible_variants": elig_variants}
			)
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"element": variant_opt,
			"tied_elements": tied,
			"eligible_variants": elig_variants
		}
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"element": base_elem,
		"tied_elements": tied,
		"eligible_variants": elig_variants
	}


## Returns constituent element IDs matching [code]nguyen_to[/code] in F4 for [param chosen_element].
## Innate Wind ([code]phong[/code]) matches only [code]element == "phong"[/code] materials (giving
## [code]match_share = 0.0[/code] / 1.0x weight on the 5-element table while remaining eligible).
func nguyen_to_constituents(chosen_element: String) -> Array[String]:
	if chosen_element == "":
		return []
	if chosen_element == "phong" or ELEMENT_TIE_ORDER.has(chosen_element):
		return [chosen_element]
	return catalyst_elements_for(chosen_element)


## Computes F4 material-driven effective affix weight map [code]{affix_id: w_eff}[/code] over
## qualifying structural materials ([code]rarity >= min_r[/code]):
## [code]w_eff(a) = a.weight * (1 + affix_bias_k * match_share(a))[/code], gated at
## [code]>= affix_elem_share_min[/code] (0.25) per element and live [code]resource_kind[/code],
## counting each material entry at most once per affix. Ineligible affixes ([code]exclude_roles[/code],
## [code]element_bound[/code] when elementless, or [param excluded_affix_ids]) return [code]0.0[/code].
## Pure (zero WorldDB writes, zero RNG draws).
func compute_affix_weights(
	base_id: String, chosen_element: String, units: Array, min_r: int, excluded_affix_ids: Array = []
) -> Dictionary:
	var cfg: Dictionary = config()
	var bias_k: float = float(cfg.affix_bias_k)
	var share_min: float = float(cfg.affix_elem_share_min)
	var analysis: Dictionary = analyze_structural_materials(units, min_r)
	var v_struct: int = int(analysis.v_struct)
	var entries: Array = analysis.entries
	var active_elems: Dictionary = {}
	for el in analysis.elem_shares:
		if float(analysis.elem_shares[el]) >= share_min - 1e-9:
			active_elems[str(el)] = true
	var active_kinds: Dictionary = {}
	for rk in analysis.kind_shares:
		if float(analysis.kind_shares[rk]) >= share_min - 1e-9:
			active_kinds[str(rk)] = true
	var base_roles: Array = _gd.artifact_base(base_id).get("roles", [])
	var nt_elems: Array[String] = nguyen_to_constituents(chosen_element)
	var el_aff: Dictionary = (
		cfg.get("f4_element_affixes", {}) as Dictionary if cfg.get("f4_element_affixes") is Dictionary else {}
	)
	var kind_aff: Dictionary = (
		cfg.get("f4_kind_affixes", {}) as Dictionary if cfg.get("f4_kind_affixes") is Dictionary else {}
	)

	var weights: Dictionary = {}
	for raw_a in _gd.artifacts_file().get("affixes", []):
		var a: Dictionary = raw_a
		var aid: String = str(a.id)
		if (
			excluded_affix_ids.has(aid)
			or Array(a.get("exclude_roles", [])).any(func(r): return base_roles.has(r))
			or (bool(a.get("element_bound", false)) and chosen_element == "")
		):
			weights[aid] = 0.0
			continue
		var match_val: int = 0
		if v_struct > 0:
			for raw_en in entries:
				var en: Dictionary = raw_en
				var matched: bool = false
				if aid == "nguyen_to":
					matched = str(en.element) != "" and nt_elems.has(str(en.element))
				else:
					var el_s: String = str(en.element)
					if el_s != "" and active_elems.has(el_s) and Array(el_aff.get(el_s, [])).has(aid):
						matched = true
					elif (
						active_kinds.has(str(en.resource_kind))
						and Array(kind_aff.get(str(en.resource_kind), [])).has(aid)
					):
						matched = true
				if matched:
					match_val += int(en.value)
		var match_share: float = clampf(float(match_val) / float(maxi(1, v_struct)), 0.0, 1.0) if v_struct > 0 else 0.0
		weights[aid] = float(a.weight) * (1.0 + bias_k * match_share)
	return weights


# --- Formula I origin_market & decoupled element catalyst validation --------------------------


## Computes Trade Goods Formula I [code]origin_market[/code] strictly over submitted structural
## materials ([code]rarity >= min_r[/code], excluding catalysts [code]V_cat[/code]).
## Tie rule: shared non-empty origin among max-value structural stacks -> that origin;
## different origins or untagged -> crafter's current market; no local market -> lowest
## non-empty [code]origin_market[/code] lexicographically (or [code]""[/code] if all untagged).
func origin_market_of_structural(
	c: Character, units: Array, min_r: int, current_market_override: String = ""
) -> String:
	var take_by_id: Dictionary = {}
	for raw in units:
		if raw is Dictionary:
			var iid: String = str((raw as Dictionary).get("id", ""))
			var take: int = int((raw as Dictionary).get("take", (raw as Dictionary).get("qty", 0)))
			if iid != "" and take > 0:
				take_by_id[iid] = int(take_by_id.get(iid, 0)) + take
	var max_val: int = 0
	var stacks: Array = []
	for iid in take_by_id:
		var it: Dictionary = _db.get_record("items", str(iid))
		if it.is_empty():
			continue
		var mdef: Dictionary = _gd.material(str(it.get("template", "")))
		if mdef.is_empty() or int(mdef.get("rarity", 0)) < min_r:
			continue
		var val: int = int(take_by_id[iid]) * maxi(1, int(mdef.get("base_value", 1)))
		max_val = maxi(max_val, val)
		stacks.append({"val": val, "origin": str(it.get("origin_market", ""))})
	if max_val <= 0 or stacks.is_empty():
		return _current_market_id(c, current_market_override)
	var tied_origins: Array[String] = []
	var has_untagged: bool = false
	for st in stacks:
		if int(st.val) != max_val:
			continue
		var om: String = str(st.origin)
		if om == "":
			has_untagged = true
		elif not tied_origins.has(om):
			tied_origins.append(om)
	if not has_untagged and tied_origins.size() == 1:
		return tied_origins[0]
	var local_mkt: String = _current_market_id(c, current_market_override)
	if local_mkt != "":
		return local_mkt
	if not tied_origins.is_empty():
		tied_origins.sort()
		return tied_origins[0]
	return ""


func _current_market_id(c: Character, override: String = "") -> String:
	if override != "":
		return override
	if c == null or c.location_id == "" or _db == null:
		return ""
	var rid: String = str(_db.get_record("places", c.location_id).get("region_id", ""))
	if rid == "":
		return ""
	var reg: Dictionary = _db.get_record("regions", rid)
	return WorldEconomy.market_of_region(_db, reg) if not reg.is_empty() else ""


## Returns the list of base element IDs satisfying an element catalyst check for [param element]
## on Named Forging and Tier Raising (empty array for elementless [code]""[/code] or [code]"phong"[/code]).
func catalyst_elements_for(element: String) -> Array[String]:
	var out: Array[String] = []
	if element == "" or element == "phong":
		return out
	if ELEMENT_TIE_ORDER.has(element):
		out.append(element)
		return out
	for req in Array(_gd.variant(element).get("requires", [])):
		var rs: String = str(req)
		if rs != "" and not out.has(rs):
			out.append(rs)
	return out


## Shared decoupled [code]rarity >= 1[/code] element-catalyst validator for Named Forging and
## Tier Raising (Rules 6-7, AC-AR-09). Pure (zero WorldDB writes, zero RNG draws).
func validate_element_catalyst(target_element: String, units: Array) -> Dictionary:
	var req_elems: Array[String] = catalyst_elements_for(target_element)
	if req_elems.is_empty():
		return {"ok": true, "code": "", "reason": "", "matched_element": ""}
	for raw in units:
		if not (raw is Dictionary):
			continue
		var iid: String = str((raw as Dictionary).get("id", ""))
		if iid == "" or int((raw as Dictionary).get("take", (raw as Dictionary).get("qty", 0))) <= 0:
			continue
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty():
			continue
		var mdef: Dictionary = _gd.material(str(it.get("template", "")))
		if mdef.is_empty() or int(mdef.get("rarity", 0)) < 1:
			continue
		var el: String = str(mdef.get("element", ""))
		if el != "" and (el == target_element or req_elems.has(el)):
			return {"ok": true, "code": "", "reason": "", "matched_element": el}
	return _fail(
		"missing_element_catalyst",
		"requires at least one material (rarity >= 1) of element %s" % "/".join(req_elems),
		{"matched_element": ""}
	)


## Shared operation-aware material & catalyst validator (reused by Custom Forging, Named Forging,
## Tier Raising, and Affix Tempering). Enforces [code]V_cat == 0[/code] on Custom Forging and
## Affix Tempering, and decoupled [code]rarity >= 1[/code] catalysts strictly on Named Forging and
## Tier Raising without padding [code]V_struct[/code], [code]rho[/code], [code]avg_rarity[/code],
## or Formula I [code]origin_market[/code]. Pure (zero WorldDB writes, zero RNG draws).
func validate_operation_materials(
	c: Character, op: String, tier: int, submitted: Array, target_element: String = "", opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[t])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(t, op, int(opts.get("grade", 0)))
	var allow_catalysts: bool = _CATALYST_OPS.has(op)
	var mat_check: Dictionary = validate_materials(c, submitted, v_req, min_r, allow_catalysts)
	if not bool(mat_check.ok):
		return mat_check
	if allow_catalysts and target_element != "":
		var cat_check: Dictionary = validate_element_catalyst(target_element, mat_check.units)
		if not bool(cat_check.ok):
			return _fail(
				str(cat_check.code),
				str(cat_check.reason),
				{"v_struct": int(mat_check.v_struct), "v_cat": int(mat_check.v_cat), "v_req": v_req}
			)
	var out: Dictionary = mat_check.duplicate()
	out["origin_market"] = origin_market_of_structural(c, mat_check.units, min_r, str(opts.get("current_market", "")))
	return out


func _resolve_submitted_units(
	c: Character, tier: int, v_req: int, min_r: int, opts: Dictionary, target_elem: String = ""
) -> Dictionary:
	var submitted_opt: Variant = opts.get("materials", opts.get("mats", null))
	if submitted_opt == null:
		var picked: Dictionary = pick_materials(c, tier, v_req, min_r)
		if not bool(picked.ok):
			return _fail("insufficient_materials", "needs %s" % str(picked.missing))
		var units: Array = Array(picked.units).duplicate(true)
		if target_elem != "" and not bool(validate_element_catalyst(target_elem, units).ok):
			var cat_id: String = _pick_catalyst_stack(c, target_elem, units)
			if cat_id != "":
				units.append({"id": cat_id, "take": 1})
		return {"ok": true, "units": units, "auto": true}
	if not (submitted_opt is Array):
		return _fail("invalid_material", "materials must be an Array")
	var norm_units: Array = []
	for raw_u in submitted_opt as Array:
		if raw_u is Dictionary:
			var ud: Dictionary = raw_u as Dictionary
			var uid: String = str(ud.get("id", ud.get("item_id", "")))
			var utake: int = int(ud.get("take", ud.get("qty", 0)))
			norm_units.append({"id": uid, "take": utake})
		else:
			norm_units.append(raw_u)
	return {"ok": true, "units": norm_units, "auto": false}


## Pure pre-flight gate evaluator covering all decoupled gates (4a)-(4g) in precedence order.
## Never mutates WorldDB, character state, or RNG.
## Optional [param opts]: [code]{op, bound, grade, materials, event_waiting, pending_mercy, season_time_used, v_req, min_rarity, tie_break_elem, variant_elem, current_market, grade_cap_override, refine_grade_chance, forge_scarred, furnace_level_eff, khi_van}[/code].
## Returns [code]{ok, code, reason, fuel, materials, v_struct, v_cat, v_req, rho, avg_rarity, element, tied_elements, eligible_variants, affix_weights, grade_cap, grade_heat, grade_probs, crit_chance, origin_market}[/code].
func check(c: Character, base_id: String, tier: int, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var op: String = str(opts.get("op", OP_CUSTOM))
	var grade: int = int(opts.get("grade", 0))
	var bound: bool = bool(opts.get("bound", op in [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION, OP_TEMPER_B]))
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	if _gd.artifact_base(base_id).is_empty():
		return _fail(
			"unknown_base",
			(
				"unknown pháp bảo design '%s' (%s)"
				% [base_id, ", ".join(_gd.artifacts_file().bases.map(func(b): return b.id))]
			)
		)
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return _fail("invalid_tier", "tier must be 0..%d" % max_tier)
	if tier > c.realm_index:
		return _fail("realm_too_low", "a %s needs a %s refiner" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name])
	if op != OP_COMMISSION:
		var req_lv: int = required_min_level(tier, op, grade)
		var min_allowed: int = maxi(0, req_lv - 1)
		if c.skill_level(skill()) < min_allowed:
			return _fail(
				"skill_too_low",
				(
					"%s needs Khí Đạo level %d (stretch min %d; you have %d)"
					% [_gd.artifact_tier(tier).name, req_lv, min_allowed, c.skill_level(skill())]
				)
			)

	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, op, grade)
	var sub: Dictionary = _resolve_submitted_units(c, tier, v_req, min_r, opts)
	if not bool(sub.ok):
		return sub
	var mat_check: Dictionary = validate_materials(
		c, sub.units, v_req, min_r, false if bool(sub.auto) else _CATALYST_OPS.has(op)
	)
	if not bool(mat_check.ok):
		return _fail(str(mat_check.get("code", "invalid_material")), str(mat_check.reason))

	var resolved_elem: String = ""
	var tied_elems: Array[String] = []
	var elig_variants: Array[String] = []
	var affix_weights: Dictionary = {}
	if op == OP_CUSTOM:
		var analysis: Dictionary = analyze_structural_materials(mat_check.units, min_r)
		var el_res: Dictionary = resolve_custom_element(c, analysis.elem_values, analysis.elem_shares, opts)
		if not bool(el_res.ok):
			return _fail(str(el_res.code), str(el_res.reason))
		resolved_elem = str(el_res.element)
		tied_elems = el_res.tied_elements
		elig_variants = el_res.eligible_variants
		affix_weights = compute_affix_weights(base_id, resolved_elem, mat_check.units, min_r)

	var fuel_opts: Dictionary = opts.duplicate()
	fuel_opts["op"] = op
	fuel_opts["bound"] = bound
	fuel_opts["grade"] = grade
	fuel_opts["rho"] = float(mat_check.rho)
	fuel_opts["avg_rarity"] = float(mat_check.avg_rarity)
	var gp_k_chk: Dictionary = _gp_kiln_terms(c, not bound, opts)
	var fuel_gp: int = fuel_cost(base_id, tier, c, sheet, fuel_opts)
	var fuel_no_gp: int = fuel_gp
	if bool(gp_k_chk.active) and int(gp_k_chk.fee) > 0:
		var no_gp_opts: Dictionary = fuel_opts.duplicate()
		no_gp_opts["ignore_great_project"] = true
		fuel_no_gp = fuel_cost(base_id, tier, c, sheet, no_gp_opts)
	var gp_q: Dictionary = _quote_gp_kiln(c, gp_k_chk, fuel_gp, fuel_no_gp)
	var fuel: int = int(gp_q.fuel)
	var f_fail: Dictionary = _check_fuel(
		c, int(gp_q.total_lt), {"gp_fee": int(gp_q.gp_fee), "use_gp_kiln": bool(gp_q.use_gp_kiln)}
	)
	if not f_fail.is_empty():
		return f_fail

	var furn_lv: int = (
		int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	)
	var rgc: float = (
		float(opts["refine_grade_chance"])
		if opts.has("refine_grade_chance")
		else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	)
	var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else has_forge_scarred(c)
	var cap: int = (
		int(opts["grade_cap_override"])
		if opts.has("grade_cap_override")
		else grade_cap(tier, c.skill_level(skill()), float(mat_check.avg_rarity), rgc)
	)
	var heat_s: float = grade_heat(
		tier, float(mat_check.rho), float(mat_check.avg_rarity), rgc, furn_lv, float(gp_q.grade_heat_bonus)
	)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"fuel": fuel,
		"gp_fee": int(gp_q.gp_fee),
		"use_gp_kiln": bool(gp_q.use_gp_kiln),
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": v_req,
		"rho": float(mat_check.rho),
		"avg_rarity": float(mat_check.avg_rarity),
		"element": resolved_elem,
		"tied_elements": tied_elems,
		"eligible_variants": elig_variants,
		"affix_weights": affix_weights,
		"grade_cap": cap,
		"grade_heat": heat_s,
		"grade_probs": grade_probs_pre_crit(cap, heat_s, scarred),
		"crit_chance": crit_chance(c, sheet, opts) if op == OP_CUSTOM else 0.0,
		"origin_market": origin_market_of_structural(c, mat_check.units, min_r, str(opts.get("current_market", ""))),
	}


func _pay_fuel(c: Character, amount: int) -> int:
	return MoneyLedger.player_pay(_db, c, "", float(amount), "burn_craft") if (amount > 0 and c != null) else 0


func _charge_dan_lo_fee(c: Character, opts: Dictionary = {}) -> int:
	if _db == null or c == null or _db.count(GreatProjects.TABLE) == 0 or bool(opts.get("ignore_great_project", false)):
		return 0
	var res: Dictionary = GreatProjects.charge_per_use_perk_fee(
		_gd, _db, c, str(opts.get("place_id", c.location_id)), "dan_lo", true
	)
	return int(res.get("paid", 0)) if bool(res.get("ok", false)) else 0


## Resolves the [MoneyLedger] payee and cause for the 0.5x Master Refiner Commission artisan fee (Rule 7b, Rule 11):
## - Off-continent ([code]db.count(WorldEconomy.TABLE) == 0[/code]): [code]{payee: "", cause: "burn_craft"}[/code]
## - Held seat (active holding sect): [code]{payee: "sect:<holder_id>", cause: "refining_commission"}[/code]
## - Unheld in-market seat ([code]market_sect_of != ""[/code]): [code]{payee: "pool:<sect_id>", cause: "refining_commission"}[/code]
## - On-continent unheld off-market seat ([code]market_sect_of == ""[/code]): explicitly [code]{payee: "", cause: "burn_craft"}[/code]
##   (never passes [code]"pool:"[/code] under [code]"refining_commission"[/code]).
func commission_fee_payee(c: Character, place_id: String = "") -> Dictionary:
	var pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
	if _db == null or _db.count(WorldEconomy.TABLE) == 0:
		return {"payee": "", "cause": "burn_craft", "label": "burn_craft"}
	var holder_id: String = str(seat_commission_status(c, pid).get("holder_sect_id", ""))
	if holder_id != "":
		var sect: Dictionary = _db.get_record("sects", holder_id)
		if not sect.is_empty() and str(sect.get("status", "active")) == "active":
			return {
				"payee": "sect:%s" % holder_id,
				"cause": "refining_commission",
				"label": str(sect.get("name", holder_id))
			}
	var msect: String = MoneyLedger.market_sect_of(_db, pid)
	if msect != "":
		return {
			"payee": "pool:%s" % msect,
			"cause": "refining_commission",
			"label": str(_db.get_record("sects", msect).get("name", msect))
		}
	return {"payee": "", "cause": "burn_craft", "label": "burn_craft"}


func _consume_materials(units: Array) -> void:
	for u in units:
		var it: Dictionary = _db.get_record("items", str(u.id))
		if it.is_empty():
			continue
		it["qty"] = int(it.get("qty", 1)) - int(u.take)
		if int(it.qty) <= 0:
			_db.remove("items", str(it.id))


## Executes one Custom Artifact Forging attempt after validating all pre-flight gates via [method check].
## Enforces exact ADR-0002 draw order: [code]roll_success[/code] -> [code]roll_grade[/code] ->
## [code]roll_crit[/code] -> sorted F4-weighted [code]roll_affix_id[/code]/[code]roll_affix_val[/code].
## Fuel and materials are consumed whether the attempt succeeds or fails; refused attempts mutate nothing
## and draw zero values from [param rng].
## Returns [code]{ok, success, message, item_id, chance, roll, levels, fuel, grade, grade_pre_crit, crit, element, origin_market}[/code].
func refine(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, base_id: String, tier: int, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check(c, base_id, tier, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot refine")
	var fuel: int = int(ck.fuel)
	var use_gp_kiln: bool = bool(ck.get("use_gp_kiln", false))
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts) if (use_gp_kiln and int(ck.get("gp_fee", 0)) > 0) else 0
	_pay_fuel(c, fuel)
	var origin_mkt: String = str(ck.origin_market)
	_consume_materials(ck.materials)
	var op: String = str(opts.get("op", OP_CUSTOM))
	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = op
	sc_opts["rho"] = float(ck.rho)
	if not use_gp_kiln:
		sc_opts["ignore_great_project"] = true
	var chance: float = success_chance(c, sheet, tier, sc_opts).total
	var roll: float = rng.randf() * 100.0
	var out := {
		"ok": true,
		"success": roll < chance,
		"chance": chance,
		"roll": roll,
		"item_id": "",
		"levels": 0,
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"grade": -1,
		"grade_pre_crit": -1,
		"crit": false,
		"element": str(ck.element),
		"origin_market": origin_mkt
	}
	var msg: String
	if out.success:
		var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else has_forge_scarred(c)
		var g_res: Dictionary = roll_custom_grade(
			rng, int(ck.grade_cap), float(ck.grade_heat), float(ck.crit_chance), scarred
		)
		var final_grade: int = int(g_res.grade)
		if sheet != null and sheet.has_held_effect(EFFECT_HEAVENS_CRAFTSMANSHIP):
			var grades_max: int = maxi(0, _gd.artifacts_file().get("grades", []).size() - 1)
			final_grade = mini(grades_max, final_grade + 1)
		out["grade_pre_crit"] = int(g_res.grade_pre_crit)
		out["grade"] = final_grade
		out["crit"] = bool(g_res.crit)
		var art: Dictionary = _items.artifact(
			rng,
			tier,
			final_grade,
			str(ck.element) if str(ck.element) != "" else "none",
			base_id,
			str(opts.get("flavor_name", "")),
			ck.affix_weights
		)
		art["owner_id"] = c.id
		art["maker_id"] = c.id
		if bool(opts.get("bound", false)):
			art["bound"] = true
		if origin_mkt != "":
			art["origin_market"] = origin_mkt
		out.item_id = _db.add("items", art)
		msg = "Success (%.0f%% vs roll %.0f): %s [%s]." % [chance, roll, _items.describe(art), out.item_id]
	else:
		msg = "Failed (%.0f%% vs roll %.0f): the materials crack in the furnace." % [chance, roll]
	var fin: Dictionary = _finish_xp(
		c, cfg, fuel, msg, float(cfg.xp_base[tier]) * float(cfg.get("op_xp_mult", {}).get(op, 1.0)), out.success
	)
	out.levels = int(fin.levels)
	out.message = str(fin.message)
	return out


## Alias for [method refine] forcing [constant OP_CUSTOM].
func custom_forge(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, base_id: String, tier: int, opts: Dictionary = {}
) -> Dictionary:
	var c_opts: Dictionary = opts.duplicate()
	c_opts["op"] = OP_CUSTOM
	return refine(c, sheet, rng, base_id, tier, c_opts)


# --- Rule 6: 0-season learn_blueprint & Bind-on-Forge Named-Item Forging ----------------------


## 0-season free action to learn an owned [code]artifact_blueprint[/code] item (Rule 2, Rule 6, AC-AR-08).
## Consumes 0 seasons and 0 RNG draws; blocked by [code]event_waiting[/code]/[code]pending_mercy[/code],
## succeeds even when [code]season_time_used > 0.50[/code] (< 50% focus remaining).
## Adds [code]template[/code] to [member Character.known_blueprints] and profile [CodexStore]
## (via [code]opts.codex[/code] or [code]opts.codex_store[/code], strictly outside save slots).
## Refuses duplicates without consuming them; degrades removed templates to [code]value = 1[/code] + refused learn.
func learn_blueprint(c: Character, item_id: String, opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return _fail("event_waiting", "event_waiting", {"message": "Cannot learn blueprint while an event is pending."})
	if c == null or item_id == "":
		return _fail("invalid_blueprint", "invalid blueprint item", {"message": "Invalid blueprint item."})
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact_blueprint":
		return _fail(
			"invalid_blueprint",
			"item '%s' is not an owned artifact blueprint" % item_id,
			{"message": "Item is not an owned artifact blueprint."}
		)
	var tpl_id: String = str(item.get("template", ""))
	var tmpl: Dictionary = _gd.named_item(tpl_id)
	if tmpl.is_empty():
		item["value"] = 1
		return _fail(
			"removed_template",
			"blueprint references a removed or unknown template '%s'" % tpl_id,
			{"value": 1, "message": "This blueprint's design no longer exists (degraded to value 1)."}
		)
	if not _items.is_craftable_named(tpl_id):
		return _fail(
			"not_craftable",
			"unique or non-craftable artifact cannot be learned as a blueprint",
			{"message": "Unique or non-craftable artifact cannot be learned as a blueprint."}
		)
	if c.has_blueprint(tpl_id):
		return _fail(
			"already_known",
			"already known",
			{"message": "Blueprint '%s' is already known." % str(tmpl.get("name", tpl_id))}
		)
	c.learn_blueprint_id(tpl_id)
	var qty: int = int(item.get("qty", 1))
	if qty > 1:
		item["qty"] = qty - 1
	else:
		_db.remove("items", item_id)
	var cheated: bool = bool(opts.get("cheated", false))
	var tainted: bool = bool(opts.get("sandbox_tainted", false))
	var year: int = int(opts.get("year", 0))
	var codex_opt: Variant = opts.get("codex", null)
	var store_opt: Variant = opts.get("codex_store", null)
	if codex_opt is Codex:
		(codex_opt as Codex).record(Codex.BOOK_RECIPES, tpl_id, CodexStore.LEVEL_KNOWN, c, cheated, year, tainted)
	elif store_opt is CodexStore and Codex.can_write(c, cheated, tainted):
		(store_opt as CodexStore).record_blueprint(tpl_id, {"year": year, "life": c.name})
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"template": tpl_id,
		"seasons": 0,
		"message": "Learned blueprint: %s." % str(tmpl.get("name", tpl_id))
	}


## Pure pre-flight gate evaluator for Repeatable Named-Item Forging (Rule 6, AC-AR-08, AC-AR-09).
## Enforces [code]is_craftable_named[/code], [member Character.known_blueprints],
## [code]blueprint_min_tier[grade][/code], [code]tier <= c.realm_index[/code], stretch Khí Đạo level,
## structural [code]V_struct >= V_req[/code], decoupled [code]rarity >= 1[/code] element catalyst,
## and [code]fuel_named[/code] affordability. Never mutates WorldDB, character state, or RNG.
func check_named(
	c: Character, named_id: String, tier: int, sheet: StatSheet = null, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	var tmpl: Dictionary = _gd.named_item(named_id)
	if tmpl.is_empty():
		return _fail("unknown_template", "unknown named template '%s'" % named_id)
	if not _items.is_craftable_named(named_id):
		return _fail("not_craftable", "unique or non-craftable artifact cannot be forged")
	if not c.has_blueprint(named_id):
		return _fail("unknown_blueprint", "blueprint '%s' is not known" % named_id)
	var grade: int = int(tmpl.get("grade", 1))
	var base_id: String = str(tmpl.get("base", ""))
	if _gd.artifact_base(base_id).is_empty():
		return _fail("unknown_base", "unknown base '%s' on template '%s'" % [base_id, named_id])
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return _fail("invalid_tier", "tier must be 0..%d" % max_tier)
	var bp_min_tiers: Array = cfg.blueprint_min_tier
	var min_tier: int = int(bp_min_tiers[clampi(grade, 0, bp_min_tiers.size() - 1)])
	if tier < min_tier:
		return _fail("tier_below_blueprint_min", "blueprint requires at least Tier %d" % min_tier)
	if tier > c.realm_index:
		return _fail("realm_too_low", "a %s needs a %s refiner" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name])
	var req_lv: int = required_min_level(tier, OP_NAMED, grade)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return _fail(
			"skill_too_low",
			"needs Khí Đạo level %d (stretch min %d; you have %d)" % [req_lv, min_allowed, c.skill_level(skill())]
		)

	var target_elem: String = str(tmpl.get("element", ""))
	var mat_opts: Dictionary = opts.duplicate()
	mat_opts["grade"] = grade
	var mat_check: Dictionary = _resolve_catalyst_op_materials(c, OP_NAMED, tier, target_elem, mat_opts)
	if not bool(mat_check.ok):
		return _fail(str(mat_check.get("code", "invalid_material")), str(mat_check.reason))

	var fuel_opts: Dictionary = opts.duplicate()
	fuel_opts["op"] = OP_NAMED
	fuel_opts["bound"] = true
	fuel_opts["grade"] = grade
	var gp_k_chk: Dictionary = _gp_kiln_terms(c, false, opts)
	var fuel_gp: int = fuel_cost(base_id, tier, c, sheet, fuel_opts)
	var fuel_no_gp: int = fuel_gp
	if bool(gp_k_chk.active) and int(gp_k_chk.fee) > 0:
		var no_gp_opts: Dictionary = fuel_opts.duplicate()
		no_gp_opts["ignore_great_project"] = true
		fuel_no_gp = fuel_cost(base_id, tier, c, sheet, no_gp_opts)
	var gp_q: Dictionary = _quote_gp_kiln(c, gp_k_chk, fuel_gp, fuel_no_gp)
	var fuel: int = int(gp_q.fuel)
	var f_fail: Dictionary = _check_fuel(
		c, int(gp_q.total_lt), {"gp_fee": int(gp_q.gp_fee), "use_gp_kiln": bool(gp_q.use_gp_kiln)}
	)
	if not f_fail.is_empty():
		return f_fail
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"named_id": named_id,
		"base_id": base_id,
		"grade": grade,
		"element": target_elem,
		"fuel": fuel,
		"gp_fee": int(gp_q.gp_fee),
		"use_gp_kiln": bool(gp_q.use_gp_kiln),
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": int(mat_check.v_req),
		"rho": float(mat_check.rho),
		"avg_rarity": float(mat_check.avg_rarity),
		"origin_market": str(mat_check.origin_market),
	}


func _pick_catalyst_stack(c: Character, target_element: String, already_taken: Array) -> String:
	var req_elems: Array[String] = catalyst_elements_for(target_element)
	if req_elems.is_empty():
		return ""
	var used_by_id: Dictionary = {}
	for u in already_taken:
		var uid: String = str(u.get("id", ""))
		used_by_id[uid] = int(used_by_id.get(uid, 0)) + int(u.get("take", u.get("qty", 0)))
	var cands: Array = []
	for raw in _db.items_of(c.id):
		var it: Dictionary = raw
		if str(it.get("kind", "")) != "material":
			continue
		var tpl: String = str(it.get("template", ""))
		if tpl == "" or tpl == FORBIDDEN_MATERIAL_ID or int(it.get("qty", 1)) - int(used_by_id.get(str(it.id), 0)) <= 0:
			continue
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty() or int(mdef.get("rarity", 0)) < 1:
			continue
		var el: String = str(mdef.get("element", ""))
		if el != "" and (el == target_element or req_elems.has(el)):
			cands.append(
				{"id": str(it.id), "rarity": int(mdef.rarity), "val": int(mdef.get("base_value", 1)), "tpl": tpl}
			)
	if cands.is_empty():
		return ""
	cands.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if int(a.rarity) != int(b.rarity):
				return int(a.rarity) < int(b.rarity)
			if int(a.val) != int(b.val):
				return int(a.val) < int(b.val)
			return str(a.tpl) < str(b.tpl) if str(a.tpl) != str(b.tpl) else str(a.id) < str(b.id)
	)
	return str(cands[0].id)


## Executes one Repeatable Named-Item Forging attempt (Rule 6, AC-AR-08, AC-AR-09).
## Consumes strictly 1 RNG draw ([code]roll_success[/code]; Khí vận crit is disabled).
## On success, spawns [method ItemFactory.named_artifact] with permanent [code]bound: true[/code],
## [code]maker_id = c.id[/code], and Formula I [code]origin_market[/code] over [code]V_struct[/code] only.
## Refused attempts mutate nothing and draw zero values from [param rng].
func named_forge(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, named_id: String, tier: int, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_named(c, named_id, tier, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot forge named artifact")
	var fuel: int = int(ck.fuel)
	var origin_mkt: String = str(ck.origin_market)
	var use_gp_kiln: bool = bool(ck.get("use_gp_kiln", false))
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts) if (use_gp_kiln and int(ck.get("gp_fee", 0)) > 0) else 0
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)
	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = OP_NAMED
	sc_opts["grade"] = int(ck.grade)
	sc_opts["rho"] = float(ck.rho)
	if not use_gp_kiln:
		sc_opts["ignore_great_project"] = true
	var chance: float = success_chance(c, sheet, tier, sc_opts).total
	var roll: float = rng.randf() * 100.0
	var out := {
		"ok": true,
		"success": roll < chance,
		"chance": chance,
		"roll": roll,
		"item_id": "",
		"levels": 0,
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"v_struct": int(ck.v_struct),
		"v_cat": int(ck.v_cat),
		"rho": float(ck.rho),
		"origin_market": origin_mkt
	}
	var msg: String
	if out.success:
		var art: Dictionary = _items.named_artifact(named_id, tier, _db)
		art["owner_id"] = c.id
		art["maker_id"] = c.id
		art["bound"] = true
		if origin_mkt != "":
			art["origin_market"] = origin_mkt
		out.item_id = _db.add("items", art)
		msg = "Success (%.0f%% vs roll %.0f): %s [%s]." % [chance, roll, _items.describe(art), out.item_id]
	else:
		msg = "Failed (%.0f%% vs roll %.0f): the named billet cracks in the furnace." % [chance, roll]
	var fin: Dictionary = _finish_xp(
		c, cfg, fuel, msg, float(cfg.xp_base[tier]) * float(cfg.get("op_xp_mult", {}).get(OP_NAMED, 1.5)), out.success
	)
	out.levels = int(fin.levels)
	out.message = str(fin.message)
	return out


# --- Rule 7a: Personal Tier Raising (Thăng Giai) -----------------------------------------------


func _validate_tier_raise_target(c: Character, item_id: String) -> Dictionary:
	if c == null or item_id == "":
		return _fail("invalid_item", "invalid artifact id")
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact":
		return _fail("invalid_item", "item '%s' is not an owned artifact" % item_id)
	var raw_base: Variant = item.get("base", null)
	var base_id: String = str(raw_base) if raw_base != null else ""
	var base: Dictionary = _gd.artifact_base(base_id) if base_id != "" else {}
	if base.is_empty():
		return _fail("invalid_base", "artifact '%s' has no valid base" % item_id)
	if float(base.get("attack", 0.0)) <= 0.0 and float(base.get("defense", 0.0)) <= 0.0:
		return _fail("zero_stat_jewellery", "this artifact has no base attack or defense to scale by tier")
	var from_tier: int = int(item.get("tier", 0))
	if from_tier < 0 or from_tier >= config().difficulty.size() - 1:
		return _fail("max_tier", "artifact is already at maximum tier")
	var target_tier: int = from_tier + 1
	if target_tier > c.realm_index:
		return _fail(
			"realm_too_low",
			(
				"raising to %s requires a %s cultivator"
				% [_gd.artifact_tier(target_tier).name, _gd.realm(target_tier).name]
			)
		)
	var raw_elem: Variant = item.get("element", null)
	return {
		"ok": true,
		"item": item,
		"base_id": base_id,
		"from_tier": from_tier,
		"target_tier": target_tier,
		"grade": int(item.get("grade", 0)),
		"element": str(raw_elem) if raw_elem != null else ""
	}


func _resolve_catalyst_op_materials(
	c: Character, op: String, tier: int, target_elem: String, opts: Dictionary
) -> Dictionary:
	var cfg: Dictionary = config()
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, op, int(opts.get("grade", 0)))
	var sub: Dictionary = _resolve_submitted_units(c, tier, v_req, min_r, opts, target_elem)
	if not bool(sub.ok):
		return sub
	var val_opts: Dictionary = opts.duplicate()
	val_opts["min_rarity"] = min_r
	val_opts["v_req"] = v_req
	return validate_operation_materials(c, op, tier, sub.units, target_elem, val_opts)


## Pure pre-flight gate evaluator for Personal Tier Raising (Rule 7a, Formula F5, AC-AR-10).
## Validates focus/event gates, artifact eligibility (refusing 0/0 jewellery, Tier 4, null/unknown base),
## realm & Khí Đạo stretch level, structural materials + decoupled rarity >= 1 element catalyst, and fuel.
## Never mutates WorldDB, character state, or RNG.
func check_tier_raise(c: Character, item_id: String, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	var tgt: Dictionary = _validate_tier_raise_target(c, item_id)
	if not bool(tgt.ok):
		return tgt
	var base_id: String = str(tgt.base_id)
	var from_tier: int = int(tgt.from_tier)
	var target_tier: int = int(tgt.target_tier)
	var grade: int = int(tgt.grade)
	var target_elem: String = str(tgt.element)
	var req_lv: int = required_min_level(target_tier, OP_TIER_RAISE)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return _fail(
			"skill_too_low",
			(
				"raising to %s needs Khí Đạo level %d (stretch min %d; you have %d)"
				% [_gd.artifact_tier(target_tier).name, req_lv, min_allowed, c.skill_level(skill())]
			)
		)
	var mat_check: Dictionary = _resolve_catalyst_op_materials(c, OP_TIER_RAISE, target_tier, target_elem, opts)
	if not bool(mat_check.ok):
		return _fail(str(mat_check.get("code", "invalid_material")), str(mat_check.reason))
	var furn_lv: int = (
		int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	)
	var fuel_base: int = tier_raise_fuel_base(base_id, from_tier, grade)
	var gp_k_chk: Dictionary = _gp_kiln_terms(c, false, opts)
	var fuel_gp: int = tier_raise_fuel_from_inputs(
		base_id,
		from_tier,
		grade,
		c.linh_can.purity("hoa"),
		furn_lv,
		float(mat_check.rho),
		float(gp_k_chk.fuel_mult_gp)
	)
	var fuel_no_gp: int = (
		tier_raise_fuel_from_inputs(
			base_id, from_tier, grade, c.linh_can.purity("hoa"), furn_lv, float(mat_check.rho), 1.0
		)
		if (bool(gp_k_chk.active) and int(gp_k_chk.fee) > 0)
		else fuel_gp
	)
	var gp_q: Dictionary = _quote_gp_kiln(c, gp_k_chk, fuel_gp, fuel_no_gp)
	var fuel: int = int(gp_q.fuel)
	var f_fail: Dictionary = _check_fuel(
		c, int(gp_q.total_lt), {"gp_fee": int(gp_q.gp_fee), "use_gp_kiln": bool(gp_q.use_gp_kiln)}
	)
	if not f_fail.is_empty():
		return f_fail
	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = OP_TIER_RAISE
	sc_opts["rho"] = float(mat_check.rho)
	sc_opts["furnace_level_eff"] = furn_lv
	if not bool(gp_q.use_gp_kiln):
		sc_opts["ignore_great_project"] = true
	var chance_bd: Breakdown = success_chance(c, sheet, target_tier, sc_opts)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"base_id": base_id,
		"from_tier": from_tier,
		"to_tier": target_tier,
		"grade": grade,
		"element": target_elem,
		"fuel": fuel,
		"gp_fee": int(gp_q.gp_fee),
		"use_gp_kiln": bool(gp_q.use_gp_kiln),
		"fuel_base": fuel_base,
		"chance": chance_bd.total,
		"chance_breakdown": chance_bd,
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": int(mat_check.v_req),
		"rho": float(mat_check.rho),
		"avg_rarity": float(mat_check.avg_rarity),
	}


## Executes one Personal Tier Raising attempt (Rule 7a, Formula F5, AC-AR-10).
## Consumes strictly 1 RNG draw ([code]roll_success[/code]). On success, increments [code]tier[/code],
## sets permanent [code]bound: true[/code], recomputes [code]attack[/code]/[code]defense[/code]/[code]value[/code],
## and preserves [code]origin_market[/code], [code]maker_id[/code], [code]unique[/code], modifiers/Effects/arts/set,
## equip slot, and [code]natal_seasons[/code]. Safe failure consumes only materials/fuel and keeps the item intact.
func tier_raise(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_tier_raise(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot raise tier")
	var fuel: int = int(ck.fuel)
	var from_tier: int = int(ck.from_tier)
	var target_tier: int = int(ck.to_tier)
	var use_gp_kiln: bool = bool(ck.get("use_gp_kiln", false))
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts) if (use_gp_kiln and int(ck.get("gp_fee", 0)) > 0) else 0
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)
	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)
	var msg: String
	if succeeded:
		_items.apply_tier_raise(item, target_tier)
		msg = (
			"Success (%.0f%% vs roll %.0f): %s raised to %s."
			% [chance, roll, str(item.get("name", item_id)), _gd.artifact_tier(target_tier).name]
		)
	else:
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]
	var fin: Dictionary = _finish_xp(
		c,
		cfg,
		fuel,
		msg,
		float(cfg.xp_base[target_tier]) * float(cfg.get("op_xp_mult", {}).get(OP_TIER_RAISE, 1.0)),
		succeeded
	)
	return {
		"ok": true,
		"success": succeeded,
		"message": str(fin.message),
		"item_id": item_id,
		"from_tier": from_tier,
		"to_tier": target_tier,
		"tier": int(item.get("tier", from_tier)),
		"bound": bool(item.get("bound", false)),
		"chance": chance,
		"roll": roll,
		"levels": int(fin.levels),
		"xp_gained": float(fin.xp),
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"fuel_base": int(ck.fuel_base),
		"v_struct": int(ck.v_struct),
		"v_cat": int(ck.v_cat),
		"rho": float(ck.rho),
	}


# --- Rule 7b & W4: Option A Master Refiner Commission & Seat Gates -----------------------------


## Pure read of active [code]artifact_forge[/code] level at [param place_id] from WorldDB province
## records ([code]ADR-0008[/code], [method ProvinceBuildings.effective]), with fallback to sect HQ
## [code]halls.artifact_forge[/code] / [code]place.halls.artifact_forge[/code] when no province record exists.
func seat_artifact_forge_level(place_id: String) -> int:
	if place_id == "" or _db == null:
		return 0
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty():
		return 0
	var pid_v: String = str(place.get("province_id", ""))
	var prov: Dictionary = _db.get_record(Provinces.TABLE, pid_v) if pid_v != "" else {}
	if pid_v == "":
		for pv in _db.all(Provinces.TABLE):
			if str(pv.get("seat_place", "")) == place_id or Array(pv.get("places", [])).has(place_id):
				prov = pv
				break
	if not prov.is_empty():
		var seat_pid: String = str(prov.get("seat_place", ""))
		if seat_pid == place_id or (seat_pid == "" and Array(prov.get("places", [])).has(place_id)):
			var saw_forge: bool = false
			var total_lv: int = 0
			for raw_b in prov.get("buildings", []):
				if raw_b is Dictionary and str((raw_b as Dictionary).get("kind", "")) == ARTIFACT_FORGE_KIND:
					saw_forge = true
					total_lv += ProvinceBuildings.effective(_gd, raw_b as Dictionary)
			if saw_forge:
				return total_lv
	var raw_holder: String = str(place.get("holder", ""))
	if raw_holder == "":
		raw_holder = str(place.get("sect_id", ""))
	if raw_holder != "":
		var s: Dictionary = _db.get_record("sects", raw_holder)
		if (
			not s.is_empty()
			and str(s.get("hq_place_id", "")) == place_id
			and int(s.get("halls", {}).get(ARTIFACT_FORGE_KIND, 0)) > 0
		):
			return int(s.halls[ARTIFACT_FORGE_KIND])
	for s_any in _db.all("sects"):
		if (
			str(s_any.get("hq_place_id", "")) == place_id
			and int(s_any.get("halls", {}).get(ARTIFACT_FORGE_KIND, 0)) > 0
		):
			return int(s_any.halls[ARTIFACT_FORGE_KIND])
	return int(place.get("halls", {}).get(ARTIFACT_FORGE_KIND, 0))


static func _max_living_realm(living: Array, field: String, expected: String, exclude_player_id: String) -> int:
	var best: int = -1
	for raw_p in living:
		var p: Dictionary = raw_p
		if not bool(p.get("alive", true)) or bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		if (exclude_player_id != "" and str(p.get("id", "")) == exclude_player_id) or str(p.get(field, "")) != expected:
			continue
		best = maxi(best, maxi(0, int(p.get("realm_index", 0))))
	return best


## Computes deterministic [code]seat_holder_realm_index[/code] for Master Refiner Commissions (Rule 7b):
## (1) if held by an active sect ([code]place.holder[/code] / [code]place.sect_id[/code]), max [code]realm_index[/code]
##     over living non-player, non-beast members of that sect via [method WorldDB.living];
## (2) else (unheld seat or empty non-player holding-sect roster), max [code]realm_index[/code] over living
##     non-player, non-beast residents at [code]location_id == place_id[/code];
## (3) else [code]0[/code]. Strictly excludes [code]is_player == true[/code] in Clauses (1)-(2).
func seat_holder_realm_index(place_id: String, exclude_player_id: String = "") -> int:
	if place_id == "" or _db == null:
		return 0
	var place: Dictionary = _db.get_record("places", place_id)
	if place.is_empty():
		return 0
	var raw_holder: String = str(place.get("holder", ""))
	if raw_holder == "":
		raw_holder = str(place.get("sect_id", ""))
	var living: Array = _db.living()
	if raw_holder != "":
		var sect: Dictionary = _db.get_record("sects", raw_holder)
		if not sect.is_empty() and str(sect.get("status", "active")) == "active":
			var r_sect: int = _max_living_realm(living, "sect_id", raw_holder, exclude_player_id)
			if r_sect >= 0:
				return r_sect
	return maxi(0, _max_living_realm(living, "location_id", place_id, exclude_player_id))


## Evaluates Option A Master Refiner Commission seat availability and W4 refusal gates at [param place_id]
## (defaults to [member Character.location_id]). Authoritative pure evaluator shared by
## [method commission_tier_raise] and UI read queries ([code]ADR-0006[/code], [code]ADR-0008[/code]).
## Gate precedence once [code]forge_level >= 1[/code]:
## (1) Closed seat/sect/market -> [code]"seat_closed"[/code] (refuses ALL players);
## (2) Hostile controlling sect ([code]standing <= -30[/code]) -> [code]"sect_hostile"[/code] (refuses member AND non-member);
## (3) Embargoed ([code]openness == 0[/code]) -> [code]"seat_embargoed"[/code] for non-members (allowed for controlling-sect members).
## Returns [code]{allowed, refusal_reason, forge_level, seat_max_tier, seat_holder_realm_index, embargo_state, is_member, standing, holder_sect_id, controlling_sect_id}[/code].
func seat_commission_status(c: Character, place_id: String = "") -> Dictionary:
	var pid: String = place_id if place_id != "" else (c.location_id if c != null else "")
	var place: Dictionary = _db.get_record("places", pid) if (pid != "" and _db != null) else {}
	var forge_lv: int = seat_artifact_forge_level(pid)
	var holder_r: int = seat_holder_realm_index(pid, c.id if c != null else "")
	var seat_max_t: int = mini(config().difficulty.size() - 1, maxi(holder_r, forge_lv)) if forge_lv >= 1 else 0
	var holder_sect_id: String = str(place.get("holder", ""))
	if holder_sect_id == "":
		holder_sect_id = str(place.get("sect_id", ""))
	var controlling_sect_id: String = holder_sect_id
	var market_rec: Dictionary = {}
	if not place.is_empty():
		var rid: String = str(place.get("region_id", ""))
		if rid != "":
			var reg: Dictionary = _db.get_record("regions", rid)
			if _db.count(WorldEconomy.TABLE) > 0 and not reg.is_empty():
				var mid: String = WorldEconomy.market_of_region(_db, reg)
				if mid != "":
					market_rec = _db.get_record(WorldEconomy.TABLE, mid)
					if controlling_sect_id == "":
						controlling_sect_id = str(market_rec.get("sect_id", ""))
			if controlling_sect_id == "" and not reg.is_empty():
				controlling_sect_id = str(reg.get("holder", ""))
	var controlling_sect: Dictionary = _db.get_record("sects", controlling_sect_id) if controlling_sect_id != "" else {}
	var is_member: bool = controlling_sect_id != "" and c != null and c.sect_id == controlling_sect_id
	var standing_val: float = (
		SectMembers.new(_gd, _db).standing(controlling_sect_id, c.id)
		if (controlling_sect_id != "" and c != null)
		else 0.0
	)
	var hostile_thresh: float = float(_gd.file("sects_members").get("hostile_threshold", -30.0))

	var is_closed: bool = (
		(
			not place.is_empty()
			and (
				bool(place.get("closed", false))
				or str(place.get("market_state", "")).to_lower() == "closed"
				or str(place.get("status", "")).to_lower() == "closed"
			)
		)
		or (
			not controlling_sect.is_empty()
			and (
				str(controlling_sect.get("status", "active")) != "active"
				or str(controlling_sect.get("state", "")) == "Fallen"
				or bool(controlling_sect.get("closed", false))
			)
		)
		or (
			not market_rec.is_empty()
			and (bool(market_rec.get("closed", false)) or str(market_rec.get("status", "")).to_lower() == "closed")
		)
	)
	var is_embargoed: bool = (
		(
			not place.is_empty()
			and (bool(place.get("embargoed", false)) or str(place.get("market_state", "")).to_lower() == "embargoed")
		)
		or (not controlling_sect.is_empty() and int(controlling_sect.get("dials", {}).get("openness", 2)) <= 0)
	)
	var refusal_reason: String = (
		"no_artifact_forge"
		if (place.is_empty() or forge_lv < 1)
		else (
			"seat_closed"
			if is_closed
			else (
				"sect_hostile"
				if (controlling_sect_id != "" and standing_val <= hostile_thresh)
				else ("seat_embargoed" if (is_embargoed and not is_member) else "")
			)
		)
	)
	return {
		"allowed": refusal_reason == "",
		"refusal_reason": refusal_reason,
		"forge_level": forge_lv,
		"seat_max_tier": seat_max_t,
		"seat_holder_realm_index": holder_r,
		"embargo_state": "closed" if is_closed else ("embargoed" if is_embargoed else "open"),
		"is_member": is_member,
		"standing": standing_val,
		"holder_sect_id": holder_sect_id,
		"controlling_sect_id": controlling_sect_id,
	}


## Option A Master Refiner effective Khí Đạo level: [code]clamp(min_level[target_tier] - 2 + forge_level, 0, max_level)[/code].
func master_level(target_tier: int, forge_level: int) -> int:
	var cfg: Dictionary = config()
	var mins: Array = cfg.min_level
	return clampi(int(mins[clampi(target_tier, 0, mins.size() - 1)]) - 2 + maxi(0, forge_level), 0, int(cfg.max_level))


## Pure F1 Option A Master Refiner Commission success Breakdown (Rule 7b).
func commission_success_chance(target_tier: int, forge_level: int, rho: float = 1.0) -> Breakdown:
	var cfg: Dictionary = config()
	var per_lv_rs: float = (
		float(ProvinceBuildings.kind(_gd, ARTIFACT_FORGE_KIND).get("seat_stats", {}).get("refining_success", 3.0))
		if (_gd.registry != null and _gd.registry.has_file(ProvinceBuildings.FILE))
		else 3.0
	)
	return success_chance_from_inputs(
		effective_difficulty(target_tier, OP_COMMISSION),
		master_level(target_tier, forge_level),
		float(cfg.get("master_comprehension", 40.0)),
		float(cfg.get("master_kim_purity", 30.0)),
		float(cfg.get("master_hoa_purity", 20.0)),
		float(maxi(0, forge_level)) * per_lv_rs,
		rho,
		OP_COMMISSION
	)


## Pure pre-flight gate evaluator for Option A Master Refiner Commission Tier Raising (Rule 7b + W4).
## Allows Khí Đạo L = 0 cultivators while enforcing seat forge presence, W4 Closed/Hostile/Embargoed gates,
## [code]target_tier <= min(c.realm_index, seat_max_tier)[/code], structural materials + catalyst, and 1.50x fuel.
## Never mutates WorldDB, character state, or RNG.
func check_commission(c: Character, item_id: String, _sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	var tgt: Dictionary = _validate_tier_raise_target(c, item_id)
	if not bool(tgt.ok):
		return tgt
	var base_id: String = str(tgt.base_id)
	var from_tier: int = int(tgt.from_tier)
	var target_tier: int = int(tgt.target_tier)
	var grade: int = int(tgt.grade)
	var target_elem: String = str(tgt.element)
	var place_id: String = str(opts.get("place_id", c.location_id))
	var status: Dictionary = seat_commission_status(c, place_id)
	if not bool(status.allowed):
		var code: String = str(status.refusal_reason)
		return _fail(
			code, str(_COMMISSION_REFUSAL_MSGS.get(code, "commission refused at this seat")), {"seat_status": status}
		)
	var seat_max_t: int = int(status.seat_max_tier)
	if target_tier > seat_max_t:
		return _fail(
			"seat_tier_too_low", "seat master can only forge up to Tier %d" % seat_max_t, {"seat_status": status}
		)
	var mat_check: Dictionary = _resolve_catalyst_op_materials(c, OP_COMMISSION, target_tier, target_elem, opts)
	if not bool(mat_check.ok):
		return _fail(str(mat_check.get("code", "invalid_material")), str(mat_check.reason))
	var split: Dictionary = commission_fuel_breakdown(base_id, from_tier, grade)
	var f_fail: Dictionary = _check_fuel(
		c, int(split.total), {"fuel_base": int(split.base), "commission_fee": int(split.fee)}, "commission"
	)
	if not f_fail.is_empty():
		return f_fail
	var forge_lv: int = int(status.forge_level)
	var chance_bd: Breakdown = commission_success_chance(target_tier, forge_lv, float(mat_check.rho))
	var payee_info: Dictionary = commission_fee_payee(c, place_id)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"base_id": base_id,
		"from_tier": from_tier,
		"to_tier": target_tier,
		"grade": grade,
		"element": target_elem,
		"fuel": int(split.total),
		"fuel_base": int(split.base),
		"commission_fee": int(split.fee),
		"fee_payee": str(payee_info.payee),
		"fee_cause": str(payee_info.cause),
		"fee_payee_label": str(payee_info.label),
		"l_master": master_level(target_tier, forge_lv),
		"forge_level": forge_lv,
		"seat_max_tier": seat_max_t,
		"seat_holder_realm_index": int(status.seat_holder_realm_index),
		"seat_status": status,
		"chance": chance_bd.total,
		"chance_breakdown": chance_bd,
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": int(mat_check.v_req),
		"rho": float(mat_check.rho),
		"avg_rarity": float(mat_check.avg_rarity),
	}


## Executes one Option A Master Refiner Commission Tier Raising attempt (Rule 7b + W4, AC-AR-10).
## Consumes strictly 1 RNG draw ([code]roll_success[/code]), awards 0 Khí Đạo XP, charges 1.50x base fuel,
## sets permanent [code]bound: true[/code] on success, and keeps identical safe-failure protection.
func commission_tier_raise(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	var ck: Dictionary = check_commission(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot commission tier raise")
	var fuel_total: int = int(ck.fuel)
	var fuel_base: int = int(ck.fuel_base)
	var comm_fee: int = int(ck.commission_fee)
	var fee_payee: String = str(ck.get("fee_payee", ""))
	var fee_cause: String = str(ck.get("fee_cause", "burn_craft"))
	var from_tier: int = int(ck.from_tier)
	var target_tier: int = int(ck.to_tier)
	_pay_fuel(c, fuel_base)
	if comm_fee > 0:
		MoneyLedger.player_pay(_db, c, fee_payee, float(comm_fee), fee_cause)
	_consume_materials(ck.materials)
	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)
	var msg: String
	if succeeded:
		_items.apply_tier_raise(item, target_tier)
		msg = (
			"Commission succeeded (%.0f%% vs roll %.0f): %s raised to %s."
			% [chance, roll, str(item.get("name", item_id)), _gd.artifact_tier(target_tier).name]
		)
	else:
		msg = "Commission failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]
	var status: Dictionary = ck.seat_status
	return {
		"ok": true,
		"success": succeeded,
		"message": "Commission %d linh thạch (%d fuel + %d fee). " % [fuel_total, fuel_base, comm_fee] + msg,
		"item_id": item_id,
		"from_tier": from_tier,
		"to_tier": target_tier,
		"tier": int(item.get("tier", from_tier)),
		"bound": bool(item.get("bound", false)),
		"chance": chance,
		"roll": roll,
		"levels": 0,
		"xp_gained": 0.0,
		"fuel": fuel_total,
		"fuel_base": fuel_base,
		"commission_fee": comm_fee,
		"fee_payee": fee_payee,
		"fee_cause": fee_cause,
		"l_master": int(ck.l_master),
		"forge_level": int(ck.forge_level),
		"seat_max_tier": int(ck.seat_max_tier),
		"seat_holder_realm_index": int(ck.seat_holder_realm_index),
		"holder_sect_id": str(status.holder_sect_id),
		"controlling_sect_id": str(status.controlling_sect_id),
		"v_struct": int(ck.v_struct),
		"v_cat": int(ck.v_cat),
		"rho": float(ck.rho),
	}


# --- Rule 8: Affix Tempering Modes A & B (Tôi Luyện) -------------------------------------------


func _normalize_temper_mode(mode: String) -> String:
	var m: String = mode.to_lower()
	if m in [OP_TEMPER_A, "a", "reroll", "mode_a"]:
		return OP_TEMPER_A
	if m in [OP_TEMPER_B, "b", "elevate", "mode_b"]:
		return OP_TEMPER_B
	return ""


## Pure pre-flight gate evaluator for Affix Tempering Mode A ([constant OP_TEMPER_A]) and
## Mode B ([constant OP_TEMPER_B]) (Rule 8, Formula F6, AC-AR-12).
## Refuses named/unique artifacts, allows rolled jewellery, enforces structural-only materials ([code]V_cat = 0[/code]),
## Mode A 0-affix / 1-affix lock refusals, and Mode B universal [code]grade_cap <= min(4, tier + 2)[/code].
## Never mutates WorldDB, character state, or RNG.
func check_temper(
	c: Character, item_id: String, mode: String, sheet: StatSheet = null, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var op: String = _normalize_temper_mode(mode)
	if op == "":
		return _fail("invalid_mode", "unknown tempering mode '%s'" % mode)
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	if c == null or item_id == "":
		return _fail("invalid_item", "invalid artifact id")
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact":
		return _fail("invalid_item", "item '%s' is not an owned artifact" % item_id)
	var raw_named: Variant = item.get("named", null)
	if (raw_named != null and str(raw_named) != "") or bool(item.get("unique", false)):
		return _fail("named_item", "named artifacts cannot be tempered")
	var raw_base: Variant = item.get("base", null)
	var base_id: String = str(raw_base) if raw_base != null else ""
	if base_id == "" or _gd.artifact_base(base_id).is_empty():
		return _fail("invalid_base", "artifact '%s' has no valid base" % item_id)
	var tier: int = int(item.get("tier", 0))
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return _fail("invalid_tier", "tier must be 0..%d" % max_tier)
	if tier > c.realm_index:
		return _fail(
			"realm_too_low",
			"tempering %s requires a %s cultivator" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name]
		)
	var req_lv: int = required_min_level(tier, op)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return _fail(
			"skill_too_low",
			(
				"tempering %s needs Khí Đạo level %d (stretch min %d; you have %d)"
				% [_gd.artifact_tier(tier).name, req_lv, min_allowed, c.skill_level(skill())]
			)
		)

	var cur_grade: int = int(item.get("grade", 0))
	var grades_max: int = maxi(0, _gd.artifacts_file().get("grades", []).size() - 1)
	var affixes: Array = Array(item.get("affixes", []))
	var lock_index: int = -1
	var lock_affix_id: String = ""
	if op == OP_TEMPER_A:
		if affixes.is_empty():
			return _fail("no_affixes", "no affixes to temper — elevate grade first")
		var req_lock_id: String = str(opts.get("lock_affix_id", ""))
		var req_lock_idx: int = int(opts.get("lock_index", -1))
		if req_lock_id != "" or req_lock_idx >= 0:
			if affixes.size() <= 1:
				return _fail("cannot_lock_only_affix", "locking the only affix leaves nothing to re-roll")
			if req_lock_idx >= 0:
				if req_lock_idx >= affixes.size():
					return _fail("invalid_lock_affix", "lock_index %d out of range" % req_lock_idx)
				lock_index = req_lock_idx
				lock_affix_id = str((affixes[lock_index] as Dictionary).get("id", ""))
			else:
				for i in affixes.size():
					if str((affixes[i] as Dictionary).get("id", "")) == req_lock_id:
						lock_index = i
						lock_affix_id = req_lock_id
						break
				if lock_index < 0:
					return _fail("invalid_lock_affix", "affix '%s' is not present on item" % req_lock_id)
	else:
		if cur_grade >= grades_max:
			return _fail("max_grade", "already Cực phẩm")
		var tier_ceil: int = mini(grades_max, tier + 2)
		if cur_grade >= tier_ceil:
			return _fail("grade_cap_reached", "grade cap for this tier/skill is %d" % tier_ceil)

	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, op, cur_grade)
	var sub: Dictionary = _resolve_submitted_units(c, tier, v_req, min_r, opts)
	if not bool(sub.ok):
		return sub
	var val_opts: Dictionary = opts.duplicate()
	val_opts["min_rarity"] = min_r
	val_opts["v_req"] = v_req
	var mat_check: Dictionary = validate_operation_materials(c, op, tier, sub.units, "", val_opts)
	if not bool(mat_check.ok):
		return _fail(str(mat_check.get("code", "invalid_material")), str(mat_check.reason))

	var rgc: float = (
		float(opts["refine_grade_chance"])
		if opts.has("refine_grade_chance")
		else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	)
	var cap: int = (
		int(opts["grade_cap_override"])
		if opts.has("grade_cap_override")
		else grade_cap(tier, c.skill_level(skill()), float(mat_check.avg_rarity), rgc)
	)
	if op == OP_TEMPER_B and cur_grade >= cap:
		return _fail("grade_cap_reached", "grade cap for this tier/skill is %d" % cap, {"grade_cap": cap})

	var furn_lv: int = (
		int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	)
	var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else has_forge_scarred(c)
	var gp_k_chk: Dictionary = _gp_kiln_terms(c, false, opts)
	var gp_mult: float = float(gp_k_chk.fuel_mult_gp)
	var fuel_gp: int = (
		temper_a_fuel_from_inputs(
			base_id, tier, cur_grade, lock_index >= 0, scarred, c.linh_can.purity("hoa"), furn_lv, gp_mult
		)
		if op == OP_TEMPER_A
		else temper_b_fuel_from_inputs(
			base_id, tier, cur_grade, c.linh_can.purity("hoa"), furn_lv, float(mat_check.rho), gp_mult
		)
	)
	var fuel_no_gp: int = fuel_gp
	if bool(gp_k_chk.active) and int(gp_k_chk.fee) > 0:
		fuel_no_gp = (
			temper_a_fuel_from_inputs(
				base_id, tier, cur_grade, lock_index >= 0, scarred, c.linh_can.purity("hoa"), furn_lv, 1.0
			)
			if op == OP_TEMPER_A
			else temper_b_fuel_from_inputs(
				base_id, tier, cur_grade, c.linh_can.purity("hoa"), furn_lv, float(mat_check.rho), 1.0
			)
		)
	var gp_q: Dictionary = _quote_gp_kiln(c, gp_k_chk, fuel_gp, fuel_no_gp)
	var fuel: int = int(gp_q.fuel)
	var f_fail: Dictionary = _check_fuel(
		c, int(gp_q.total_lt), {"gp_fee": int(gp_q.gp_fee), "use_gp_kiln": bool(gp_q.use_gp_kiln)}
	)
	if not f_fail.is_empty():
		return f_fail

	var raw_elem: Variant = item.get("element", null)
	var elem_id: String = str(raw_elem) if raw_elem != null else ""
	var excluded_ids: Array = []
	if op == OP_TEMPER_A:
		if lock_affix_id != "":
			excluded_ids.append(lock_affix_id)
	else:
		for a in affixes:
			var aid: String = str((a as Dictionary).get("id", ""))
			if aid != "" and not excluded_ids.has(aid):
				excluded_ids.append(aid)
	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = op
	sc_opts["grade"] = cur_grade
	sc_opts["rho"] = float(mat_check.rho)
	sc_opts["furnace_level_eff"] = furn_lv
	if not bool(gp_q.use_gp_kiln):
		sc_opts["ignore_great_project"] = true
	var chance_bd: Breakdown = success_chance(c, sheet, tier, sc_opts)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"mode": op,
		"item_id": item_id,
		"base_id": base_id,
		"tier": tier,
		"grade": cur_grade,
		"target_grade": cur_grade + 1 if op == OP_TEMPER_B else cur_grade,
		"grade_cap": cap,
		"element": elem_id,
		"lock_index": lock_index,
		"lock_affix_id": lock_affix_id,
		"fuel": fuel,
		"gp_fee": int(gp_q.gp_fee),
		"use_gp_kiln": bool(gp_q.use_gp_kiln),
		"chance": chance_bd.total,
		"chance_breakdown": chance_bd,
		"affix_weights": compute_affix_weights(base_id, elem_id, mat_check.units, min_r, excluded_ids),
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": int(mat_check.v_req),
		"rho": float(mat_check.rho),
		"avg_rarity": float(mat_check.avg_rarity),
	}


## Executes one Affix Tempering Mode A (Re-temper Affixes) attempt (Rule 8, Formula F6, AC-AR-12).
## Strict ADR-0002 draw order: [code]roll_success[/code], then per unlocked slot sorted F4-weighted
## [code]roll_affix_id[/code] + [code]roll_affix_val[/code]. Preserves locked affix verbatim,
## keeps [code]Delta value == 0[/code] and [code]bound[/code]/[code]origin_market[/code] unchanged,
## and safe-fails cleanly.
func temper_reroll(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_temper(c, item_id, OP_TEMPER_A, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot temper affixes")
	var fuel: int = int(ck.fuel)
	var tier: int = int(ck.tier)
	var lock_index: int = int(ck.lock_index)
	var use_gp_kiln: bool = bool(ck.get("use_gp_kiln", false))
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts) if (use_gp_kiln and int(ck.get("gp_fee", 0)) > 0) else 0
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)
	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)
	var msg: String
	if succeeded:
		var old_affixes: Array = Array(item.get("affixes", []))
		var slot_count: int = old_affixes.size()
		var rolled: Array = _items.roll_weighted_affixes(
			rng, str(ck.base_id), str(ck.element), slot_count - (1 if lock_index >= 0 else 0), ck.affix_weights, tier
		)
		var next_affixes: Array = []
		var r_idx: int = 0
		for i in slot_count:
			if i == lock_index:
				next_affixes.append((old_affixes[i] as Dictionary).duplicate(true))
			elif r_idx < rolled.size():
				next_affixes.append(rolled[r_idx])
				r_idx += 1
		item["affixes"] = next_affixes
		msg = (
			"Success (%.0f%% vs roll %.0f): affixes re-tempered on %s." % [chance, roll, str(item.get("name", item_id))]
		)
	else:
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]
	var fin: Dictionary = _finish_xp(
		c, cfg, fuel, msg, float(cfg.xp_base[tier]) * float(cfg.get("op_xp_mult", {}).get(OP_TEMPER_A, 0.5)), succeeded
	)
	return {
		"ok": true,
		"success": succeeded,
		"message": str(fin.message),
		"item_id": item_id,
		"tier": tier,
		"grade": int(item.get("grade", 0)),
		"bound": bool(item.get("bound", false)),
		"lock_index": lock_index,
		"lock_affix_id": str(ck.lock_affix_id),
		"chance": chance,
		"roll": roll,
		"levels": int(fin.levels),
		"xp_gained": float(fin.xp),
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"v_struct": int(ck.v_struct),
		"rho": float(ck.rho),
	}


## Alias for [method temper_reroll] matching GDD Rule 2 action name.
func temper_affixes(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	return temper_reroll(c, sheet, rng, item_id, opts)


## Executes one Affix Tempering Mode B (Elevate Grade) attempt (Rule 8, Formula F6, AC-AR-12).
## Khí vận crit is strictly DISABLED (never draws [code]roll_crit[/code]; strictly [code]g -> g + 1[/code]).
## On success, increments grade by +1, sets permanent [code]bound: true[/code], recomputes stats/value,
## preserves existing affixes, and appends 1 distinct new affix (or 0 if custom pool is exhausted).
func temper_elevate(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_temper(c, item_id, OP_TEMPER_B, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot elevate grade")
	var fuel: int = int(ck.fuel)
	var tier: int = int(ck.tier)
	var from_grade: int = int(ck.grade)
	var target_grade: int = int(ck.target_grade)
	var use_gp_kiln: bool = bool(ck.get("use_gp_kiln", false))
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts) if (use_gp_kiln and int(ck.get("gp_fee", 0)) > 0) else 0
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)
	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)
	var added_affix: Dictionary = {}
	var masterwork_art: String = ""
	var msg: String
	if succeeded:
		item["grade"] = target_grade
		item["bound"] = true
		var added: Array = _items.roll_weighted_affixes(
			rng, str(ck.base_id), str(ck.element), 1, ck.affix_weights, tier
		)
		if not added.is_empty():
			added_affix = added[0]
			var next_affixes: Array = Array(item.get("affixes", [])).duplicate(true)
			next_affixes.append(added_affix)
			item["affixes"] = next_affixes
		_items.recompute_artifact_stats(item)
		# T1-06: Maintain fresh Grade 3/4 Masterwork Art parity on elevation (0 draws on caller rng).
		if target_grade >= 3 and (float(item.get("attack", 0.0)) > 0.0 or float(item.get("defense", 0.0)) > 0.0):
			var cur_arts: Array = Array(item.get("arts", [])).duplicate()
			if cur_arts.is_empty():
				var rolled_mw: String = _items.masterwork_authored_art(
					str(ck.base_id), str(ck.element), tier, target_grade, ItemFactory.masterwork_art_tag(item)
				)
				if rolled_mw != "":
					item["arts"] = [rolled_mw]
					masterwork_art = rolled_mw
			elif target_grade >= 4:
				var upgraded_arts: Array = []
				for ai in cur_arts.size():
					var aid: String = str(cur_arts[ai])
					if _items.art_source(aid) == "part_common":
						var up_mw: String = _items.masterwork_authored_art(
							str(ck.base_id),
							str(ck.element),
							tier,
							4,
							"%s:elev4:%d" % [ItemFactory.masterwork_art_tag(item), ai]
						)
						upgraded_arts.append(up_mw if up_mw != "" else aid)
					else:
						upgraded_arts.append(aid)
				item["arts"] = upgraded_arts
				masterwork_art = str(upgraded_arts[0]) if not upgraded_arts.is_empty() else ""
			else:
				masterwork_art = str(cur_arts[0])
		msg = (
			"Success (%.0f%% vs roll %.0f): %s elevated to %s."
			% [chance, roll, str(item.get("name", item_id)), _gd.artifact_grade(target_grade).name]
		)
	else:
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]
	var fin: Dictionary = _finish_xp(
		c, cfg, fuel, msg, float(cfg.xp_base[tier]) * float(cfg.get("op_xp_mult", {}).get(OP_TEMPER_B, 0.75)), succeeded
	)
	return {
		"ok": true,
		"success": succeeded,
		"message": str(fin.message),
		"item_id": item_id,
		"tier": tier,
		"from_grade": from_grade,
		"to_grade": target_grade,
		"grade": int(item.get("grade", from_grade)),
		"bound": bool(item.get("bound", false)),
		"added_affix": added_affix,
		"masterwork_art": masterwork_art,
		"chance": chance,
		"roll": roll,
		"levels": int(fin.levels),
		"xp_gained": float(fin.xp),
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"v_struct": int(ck.v_struct),
		"rho": float(ck.rho),
	}


## Alias for [method temper_elevate] matching GDD Rule 2 action name.
func elevate_grade(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	return temper_elevate(c, sheet, rng, item_id, opts)


## Pure pre-flight gate evaluator for Mode-A Masterwork Art Re-Attunement (`T1-06`).
## Validates an owned, non-named, combat-statted Grade 3–4 artifact (bound or unbound),
## checks materials & fuel, and resolves the base-archetype-matched candidate art pool.
## Never mutates WorldDB, character state, or RNG.
## Single authoritative eligibility predicate for Masterwork Art Re-Attunement (`R5-P3-02`):
## qualifying owned non-named, non-unique combat-statted artifacts at Grade 3-4 carrying a Masterwork Art
## (both bound and unbound owned artifacts qualify consistently across Refinery, QueryRefining, and RefiningWindow).
static func is_reattune_art_eligible(gd: GameData, item: Dictionary, realm_index: int = -1) -> bool:
	if item.is_empty():
		return false
	if str(item.get("kind", "artifact")) != "artifact":
		return false
	if str(item.get("named", "")) != "" or bool(item.get("unique", false)):
		return false
	var g: int = int(item.get("grade", 0))
	if g < 3 or g > 4:
		return false
	var tier_v: int = int(item.get("tier", 0))
	if realm_index >= 0 and tier_v > realm_index:
		return false
	var raw_base: Variant = item.get("base", item.get("base_id", null))
	var base_id: String = str(raw_base) if raw_base != null else ""
	if gd != null and base_id != "":
		var b_def: Dictionary = gd.artifact_base(base_id)
		if b_def.is_empty():
			return false
		if float(b_def.get("attack", 0.0)) <= 0.0 and float(b_def.get("defense", 0.0)) <= 0.0:
			return false
	else:
		if bool(item.get("is_zero_stat", false)):
			return false
	var arts_v: Array = Array(item.get("arts", []))
	var has_mw: bool = (
		(not arts_v.is_empty() and str(arts_v[0]).strip_edges() != "")
		or str(item.get("masterwork_art", "")).strip_edges() != ""
		or bool(item.get("has_masterwork_art", false))
	)
	return has_mw


func check_reattune_art(
	c: Character, item_id: String, sheet: StatSheet = null, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	if c == null or item_id == "":
		return _fail("invalid_item", "invalid artifact id")
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact":
		return _fail("invalid_item", "artifact '%s' is not owned" % item_id)
	if str(item.get("named", "")) != "" or bool(item.get("unique", false)):
		return _fail("named_item", "named artifacts cannot re-attune their masterwork art")
	var raw_base: Variant = item.get("base", null)
	var base_id: String = str(raw_base) if raw_base != null else ""
	var base_def: Dictionary = _gd.artifact_base(base_id) if base_id != "" else {}
	if base_def.is_empty():
		return _fail("invalid_base", "artifact '%s' has no valid base" % item_id)
	if float(base_def.get("attack", 0.0)) <= 0.0 and float(base_def.get("defense", 0.0)) <= 0.0:
		return _fail("zero_stat_jewellery", "only combat-statted masterwork artifacts carry a masterwork art")
	var cur_grade: int = int(item.get("grade", 0))
	if cur_grade < 3:
		return _fail("grade_too_low", "masterwork art re-attunement requires Grade 3 (Thượng phẩm) or higher")
	var tier: int = int(item.get("tier", 0))
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return _fail("invalid_tier", "tier must be 0..%d" % max_tier)
	if tier > c.realm_index:
		return _fail(
			"realm_too_low", "re-attuning a %s needs a %s refiner" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name]
		)
	var req_lv: int = required_min_level(tier, OP_REATTUNE_ART, cur_grade)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return _fail(
			"skill_too_low",
			(
				"re-attuning %s needs Khí Đạo level %d (stretch min %d; you have %d)"
				% [_gd.artifact_tier(tier).name, req_lv, min_allowed, c.skill_level(skill())]
			)
		)
	var raw_elem: Variant = item.get("element", null)
	var elem_id: String = str(raw_elem) if raw_elem != null else ""
	var pool: Array = _items.masterwork_art_pool(base_id, elem_id, cur_grade)
	if pool.is_empty():
		return _fail("no_masterwork_arts", "no eligible masterwork arts for this base and element")
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, OP_REATTUNE_ART, cur_grade)
	var sub: Dictionary = _resolve_submitted_units(c, tier, v_req, min_r, opts)
	if not bool(sub.ok):
		return sub
	var val_opts: Dictionary = opts.duplicate()
	val_opts["min_rarity"] = min_r
	val_opts["v_req"] = v_req
	var mat_check: Dictionary = validate_operation_materials(c, OP_REATTUNE_ART, tier, sub.units, "", val_opts)
	if not bool(mat_check.ok):
		return _fail(str(mat_check.get("code", "invalid_material")), str(mat_check.reason))
	var furn_lv: int = (
		int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	)
	var gp_k_chk: Dictionary = _gp_kiln_terms(c, false, opts)
	var gp_mult: float = float(gp_k_chk.fuel_mult_gp)
	var fuel_gp: int = reattune_art_fuel_from_inputs(
		base_id, tier, cur_grade, c.linh_can.purity("hoa"), furn_lv, gp_mult
	)
	var fuel_no_gp: int = fuel_gp
	if bool(gp_k_chk.active) and int(gp_k_chk.fee) > 0:
		fuel_no_gp = reattune_art_fuel_from_inputs(
			base_id, tier, cur_grade, c.linh_can.purity("hoa"), furn_lv, 1.0
		)
	var gp_q: Dictionary = _quote_gp_kiln(c, gp_k_chk, fuel_gp, fuel_no_gp)
	var fuel: int = int(gp_q.fuel)
	var f_fail: Dictionary = _check_fuel(
		c, int(gp_q.total_lt), {"gp_fee": int(gp_q.gp_fee), "use_gp_kiln": bool(gp_q.use_gp_kiln)}
	)
	if not f_fail.is_empty():
		return f_fail
	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = OP_REATTUNE_ART
	sc_opts["grade"] = cur_grade
	sc_opts["rho"] = float(mat_check.rho)
	sc_opts["furnace_level_eff"] = furn_lv
	if not bool(gp_q.use_gp_kiln):
		sc_opts["ignore_great_project"] = true
	var chance_bd: Breakdown = success_chance(c, sheet, tier, sc_opts)
	var cur_arts: Array = Array(item.get("arts", []))
	var cur_art: String = str(cur_arts[0]) if not cur_arts.is_empty() else ""
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"mode": OP_REATTUNE_ART,
		"item_id": item_id,
		"base_id": base_id,
		"tier": tier,
		"grade": cur_grade,
		"element": elem_id,
		"current_art": cur_art,
		"candidate_arts": pool,
		"fuel": fuel,
		"gp_fee": int(gp_q.gp_fee),
		"use_gp_kiln": bool(gp_q.use_gp_kiln),
		"chance": chance_bd.total,
		"chance_breakdown": chance_bd,
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": int(mat_check.v_req),
		"rho": float(mat_check.rho),
		"avg_rarity": float(mat_check.avg_rarity),
	}


## Executes one Mode-A Masterwork Art Re-Attunement attempt on a Grade 3–4 custom artifact (`T1-06`).
## Re-rolls `item["arts"]` from the base-archetype-matched pool (excluding the current art whenever
## >= 2 candidates exist), preserving `affixes`, `value`, `grade`, `tier`, `bound`, `origin_market`,
## and `maker_id`. Safe-fails cleanly on failure.
func reattune_masterwork_art(
	c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_reattune_art(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot re-attune masterwork art")
	var fuel: int = int(ck.fuel)
	var tier: int = int(ck.tier)
	var use_gp_kiln: bool = bool(ck.get("use_gp_kiln", false))
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts) if (use_gp_kiln and int(ck.get("gp_fee", 0)) > 0) else 0
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)
	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)
	var old_art: String = str(ck.get("current_art", ""))
	var new_art: String = old_art
	var msg: String
	if succeeded:
		var pool: Array = Array(ck.get("candidate_arts", [])).duplicate()
		if pool.size() > 1 and old_art != "":
			pool.erase(old_art)
		if not pool.is_empty():
			new_art = str(pool[rng.randi_range(0, pool.size() - 1)])
			item["arts"] = [new_art]
		msg = (
			"Success (%.0f%% vs roll %.0f): masterwork art re-attuned on %s."
			% [chance, roll, str(item.get("name", item_id))]
		)
	else:
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original masterwork art unharmed." % [chance, roll]
	var fin: Dictionary = _finish_xp(
		c, cfg, fuel, msg, float(cfg.xp_base[tier]) * float(cfg.get("op_xp_mult", {}).get(OP_REATTUNE_ART, 0.5)), succeeded
	)
	return {
		"ok": true,
		"success": succeeded,
		"message": str(fin.message),
		"item_id": item_id,
		"tier": tier,
		"grade": int(item.get("grade", 0)),
		"bound": bool(item.get("bound", false)),
		"old_art": old_art,
		"new_art": new_art,
		"chance": chance,
		"roll": roll,
		"levels": int(fin.levels),
		"xp_gained": float(fin.xp),
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"v_struct": int(ck.v_struct),
		"rho": float(ck.rho),
	}


# --- Rule 9 & Formula F7: Natal Treasure Nourishing (Ôn Dưỡng Bản Mệnh Pháp Bảo) ---------------


## Computes uncapped Natal Treasure percentage bonus [code]natal_k * sqrt(max(0, seasons / seasons_per_year))[/code]
## (Artifact Refining Formula F7, AC-AR-13a). Reads [code]natal_k[/code] from [code]crafting_refining.json[/code]
## and [code]seasons_per_year[/code] from [code]cultivation_rules.json[/code].
static func natal_bonus_pct(gd: GameData, seasons: int) -> float:
	if gd == null or seasons <= 0:
		return 0.0
	var k: float = float(gd.file("crafting_refining").get("natal_k", 0.0))
	if k <= 0.0:
		return 0.0
	return k * sqrt(float(seasons) / maxf(1.0, float(gd.cultivation_rules().get("seasons_per_year", 4))))


## Computes uncapped Natal Treasure combat multiplier [code]1 + natal_bonus_pct / 100[/code] for [param seasons]
## (Artifact Refining Formula F7).
static func natal_mult_for_seasons(gd: GameData, seasons: int) -> float:
	return 1.0 + natal_bonus_pct(gd, seasons) / 100.0


## Computes live uncapped Natal Treasure multiplier for [param c] (Formula F7).
## Returns [code]1.0[/code] when unattuned or paused ([member Character.natal_paused] == true).
static func natal_mult(gd: GameData, c: Character) -> float:
	return (
		1.0
		if (gd == null or c == null or c.natal_item_id == "" or c.natal_paused)
		else natal_mult_for_seasons(gd, c.natal_seasons)
	)


## Returns true when [param arr] contains an int or float value whose integer truncation equals [param target].
## Handles JSON-deserialized float-typed capability/id arrays safely.
static func arr_has_int(arr: Array, target: int) -> bool:
	for raw_v in arr:
		if typeof(raw_v) in [TYPE_INT, TYPE_FLOAT] and int(raw_v) == target:
			return true
	return false


## Computes effective lazy NPC Natal nourishment seasons from two-field storage
## ([code]natal_base_seasons[/code], [code]natal_anchor_season[/code], [code]natal_paused[/code],
## and Capability #3) at absolute season [param now_season] (npc-builds.md Rule 7 & F5, artifact-refining.md Rule 9).
static func natal_seasons_eff(rec: Dictionary, now_season: int) -> int:
	if str(rec.get("natal_item_id", "")) == "":
		return 0
	var base_s: int = maxi(0, int(rec.get("natal_base_seasons", 0)))
	var anchor: int = int(rec.get("natal_anchor_season", -1))
	if bool(rec.get("natal_paused", false)) or anchor < 0:
		return base_s
	return base_s + maxi(0, now_season - anchor) * (2 if arr_has_int(Array(rec.get("capabilities", [])), 3) else 1)


## Pure pre-flight gate evaluator for [method attune_natal] (Rule 2, Rule 9, AC-AR-13a).
## Refuses modal/mercy event waits, Group 3 focus < 50%, unowned/non-artifact items, already-attuned items,
## unequipped items, pure 0/0 jewellery ([code]attack <= 0 and defense <= 0[/code]), and unslotted/inactive
## extra items past [method EquipSlots.assign]'s active limit. Never mutates state or draws RNG.
func check_attune_natal(c: Character, item_id: String, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var ef_fail: Dictionary = _check_event_focus(c, opts)
	if not ef_fail.is_empty():
		return ef_fail
	if c == null or item_id == "":
		return _fail("invalid_item", "invalid artifact id")
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id:
		return _fail("invalid_item", "item '%s' is not owned" % item_id)
	if str(item.get("kind", "")) != "artifact":
		return _fail("not_artifact", "only artifacts can be attuned as a Natal Treasure")
	if c.natal_item_id == item_id:
		return _fail("already_attuned", "item '%s' is already your Natal Treasure" % item_id)
	if not c.equipped.has(item_id):
		return _fail("not_equipped", "artifact '%s' must be equipped before attuning" % item_id)
	if float(item.get("attack", 0.0)) <= 0.0 and float(item.get("defense", 0.0)) <= 0.0:
		return _fail("zero_combat_stats", "this artifact has no base attack or defense to nourish")
	var slots: Dictionary = EquipSlots.assign(
		c, _gd, _db, sheet if sheet != null else StatSheet.build_combat(c, _gd, _db, null)
	)
	if not (slots.slot_of as Dictionary).has(item_id) or (slots.unslotted as Array).has(item_id):
		return _fail("unslotted_item", "artifact '%s' is past your active extra slots and cannot be attuned" % item_id)
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"switching": c.natal_item_id != "",
		"previous_item_id": c.natal_item_id,
		"previous_seasons": c.natal_seasons
	}


## Attunes [param item_id] as [param c]'s Natal Treasure (Rule 9, AC-AR-13a). Consumes 0 RNG draws,
## sets [code]natal_item_id = item_id[/code], [code]natal_seasons = 0[/code], [code]natal_paused = false[/code],
## and arms [member Character.natal_attuned_this_season] so Step 9b skips the attunement season itself
## (zero off-by-one). Switching from an existing Natal Treasure resets tenure to 0 with +0 heart_demon.
func attune_natal(c: Character, sheet: StatSheet, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var ck: Dictionary = check_attune_natal(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return _refuse_ck(ck, "Cannot attune Natal Treasure")
	var switching: bool = bool(ck.switching)
	c.natal_item_id = item_id
	c.natal_seasons = 0
	c.natal_paused = false
	c.natal_attuned_this_season = true
	var label: String = str(_db.get_record("items", item_id).get("name", item_id))
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"switching": switching,
		"previous_item_id": str(ck.previous_item_id),
		"previous_seasons": int(ck.previous_seasons),
		"natal_seasons": 0,
		"natal_paused": false,
		"message":
		(
			"You attune %s as your Natal Treasure%s."
			% [label, "; the previous Natal bond resets to 0 seasons" if switching else ""]
		),
	}


## Breaks [param c]'s Natal Treasure bond (Rule 9, AC-AR-13a).
## Voluntary breaks (unequip, switch, sell, gift, discard) reset state with +0 heart_demon.
## Involuntary breaks (theft, destruction) reset state and add [code]natal_break_heart_demon[/code] (8) to [member Character.tam_ma].
static func break_natal_bond(gd: GameData, c: Character, involuntary: bool = false) -> Dictionary:
	if c == null or c.natal_item_id == "":
		return {"broken": false, "previous_item_id": "", "previous_seasons": 0, "heart_demon_added": 0.0}
	var prev_id: String = c.natal_item_id
	var prev_seasons: int = c.natal_seasons
	c.natal_item_id = ""
	c.natal_seasons = 0
	c.natal_paused = false
	c.natal_attuned_this_season = false
	var hd_added: float = 0.0
	if involuntary:
		var before_tm: float = c.tam_ma
		c.tam_ma = clampf(
			c.tam_ma + (float(gd.file("crafting_refining").get("natal_break_heart_demon", 0)) if gd != null else 0.0),
			0.0,
			100.0
		)
		hd_added = c.tam_ma - before_tm
	return {
		"broken": true, "previous_item_id": prev_id, "previous_seasons": prev_seasons, "heart_demon_added": hd_added
	}


## Handles removal of [param item_id] from [param c]'s possession or equipment (Rule 9, AC-AR-13a).
## On involuntary loss (theft/destruction), clears dangling equip references and inflicts [code]natal_break_heart_demon[/code]
## when [param item_id] is the attuned Natal Treasure.
static func handle_natal_item_removed(
	gd: GameData, c: Character, item_id: String, involuntary: bool = false
) -> Dictionary:
	if c == null or item_id == "":
		return {"broken": false, "previous_item_id": "", "previous_seasons": 0, "heart_demon_added": 0.0}
	if involuntary:
		c.equipped.erase(item_id)
		c.equip_slots.erase(item_id)
	return (
		break_natal_bond(gd, c, involuntary)
		if c.natal_item_id == item_id
		else {"broken": false, "previous_item_id": "", "previous_seasons": 0, "heart_demon_added": 0.0}
	)


static func _natal_step(
	ticked: bool, status: String, delta: int, seasons: int, paused: bool, hd: float = 0.0
) -> Dictionary:
	return {
		"ticked": ticked,
		"status": status,
		"delta": delta,
		"natal_seasons": seasons,
		"natal_paused": paused,
		"heart_demon_added": hd
	}


## Executes out-of-combat S0 Step 9b Natal Treasure nourishment tick for [param c] (Rule 9, AC-AR-13a, W4).
## Called strictly from [method GameSession._pass_season] Step 9b (and directly in unit tests).
## - Skips the attunement season when [member Character.natal_attuned_this_season] is set (zero off-by-one).
## - Pauses ([code]natal_paused = true[/code]) and freezes [code]natal_seasons[/code] when [method EquipSlots.assign]
##   leaves the Natal Treasure unslotted (e.g. negative [code]artifact_slots[/code] driving [code]extra_limit == 0[/code]).
## - Resumes automatically when a slot re-opens and ticks [code]+2[/code] with Capability #3 or [code]+1[/code] without.
## - Severs with [code]+natal_break_heart_demon[/code] if the attuned item was destroyed or lost from WorldDB.
static func step_natal_nourishment(gd: GameData, db: WorldDB, c: Character, sheet: StatSheet = null) -> Dictionary:
	if gd == null or db == null or c == null:
		return _natal_step(false, "none", 0, 0, false)
	if c.natal_item_id == "":
		c.natal_attuned_this_season = false
		c.natal_paused = false
		return _natal_step(false, "none", 0, 0, false)
	if c.natal_attuned_this_season:
		c.natal_attuned_this_season = false
		return _natal_step(false, "attuned_this_season", 0, c.natal_seasons, c.natal_paused)
	var item: Dictionary = db.get_record("items", c.natal_item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id:
		return _natal_step(
			false,
			"severed",
			0,
			0,
			false,
			float(handle_natal_item_removed(gd, c, c.natal_item_id, true).heart_demon_added)
		)
	if not c.equipped.has(c.natal_item_id):
		break_natal_bond(gd, c, false)
		return _natal_step(false, "unequipped", 0, 0, false)
	var slots: Dictionary = EquipSlots.assign(
		c, gd, db, sheet if sheet != null else StatSheet.build_combat(c, gd, db, null)
	)
	if not (slots.slot_of as Dictionary).has(c.natal_item_id) or (slots.unslotted as Array).has(c.natal_item_id):
		c.natal_paused = true
		return _natal_step(false, "paused", 0, c.natal_seasons, true)
	var was_paused: bool = c.natal_paused
	c.natal_paused = false
	var delta: int = 2 if c.has_capability(3) else 1
	c.natal_seasons += delta
	return _natal_step(true, "resumed" if was_paused else "active", delta, c.natal_seasons, false)
