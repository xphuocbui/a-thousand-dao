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

const FORBIDDEN_MATERIAL_ID := "linh_thach_khoang"
const FURNACE_WORK_ID := "earth_fire_furnace"
const FURNACE_KEY := "w:earth_fire_furnace"
const ARTIFACT_FORGE_KIND := "artifact_forge"
const FOCUS_TIME_REQUIRED := 0.50

## Option A Master Refiner Commission fixed baseline attributes (artifact-refining.md Rule 7b).
const MASTER_KIM_PURITY := 30.0
const MASTER_HOA_PURITY := 20.0
const MASTER_COMPREHENSION := 40.0

## Canonical deterministic base-element tie-break order (artifact-refining.md Rule 5 / AC-AR-07).
const ELEMENT_TIE_ORDER: Array[String] = ["kim", "moc", "thuy", "hoa", "tho"]
## Variant elements eligible for Custom Forging convergence opt-in (artifact-refining.md Rule 5).
const FORGEABLE_VARIANTS: Array[String] = ["loi", "am", "hon_don", "bang", "quang", "phong"]

const _RHO_BONUS_OPS := [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION, OP_TEMPER_B]
const _CATALYST_OPS := [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION]
const _F4_ELEMENT_AFFIXES := {
	"kim": ["liet", "thiet_bich"],
	"hoa": ["liet", "linh"],
	"thuy": ["kien", "linh", "tinh_tam"],
	"moc": ["ho_than", "tu_khi", "duong_sinh"],
	"tho": ["kien", "thiet_bich", "ho_than"],
}
const _F4_KIND_AFFIXES := {
	"beast": ["ho_than", "liet", "kien"],
	"special": ["linh", "tu_khi", "phuc_duyen"],
}

var _gd: GameData
var _db: WorldDB
var _items: ItemFactory


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


## Returns crafting_refining.json content from GameData.
func config() -> Dictionary:
	return _gd.file("crafting_refining")


## Returns the Khí Đạo skill id (luyen_khi).
func skill() -> String:
	return str(config().skill)


## IEEE-754 epsilon-safe ceiling (minimum 1) used by all refining fuel and V_req formulas (F2/F5/F6).
static func ceil_pos(x: float) -> int:
	if is_nan(x) or x <= 0.0:
		return 1
	return maxi(1, int(ceil(x - 1e-6)))


## Resolves the character's effective active Earth-Fire Furnace (Địa Hỏa Lò) level at their home (Rule 4).
## Enforces all three caller pre-guards (at home, not left, level > 0) strictly before calling
## uncapped [method CaveAbode.eff_level]. Capability #14 (Portable Cave Abode) never applies.
static func furnace_level_eff(gd: GameData, db: WorldDB, c: Character) -> int:
	if gd == null or db == null or c == null:
		return 0
	if c.home_id == "" or c.location_id != c.home_id:
		return 0
	var place: Dictionary = db.get_record("places", c.home_id)
	if place.is_empty():
		return 0
	var qi: Dictionary = place.get("qi", {})
	if qi.is_empty():
		return 0
	var mine: Variant = qi.get("layer1", {}).get(c.id, {})
	if not (mine is Dictionary):
		return 0
	var entry: Variant = (mine as Dictionary).get(FURNACE_WORK_ID, {})
	if not (entry is Dictionary) or (entry as Dictionary).is_empty():
		return 0
	var ed: Dictionary = entry as Dictionary
	if bool(ed.get("left", false)):
		return 0
	var level: int = int(ed.get("level", 0))
	if level <= 0:
		return 0
	return CaveAbode.eff_level(gd, qi, c.id, FURNACE_KEY, level, 0)


## True when [param c] holds the [code]craft:refining[/code] trait edge (forge_scarred).
func has_forge_scarred(c: Character) -> bool:
	if c == null or c.npc_traits.is_empty():
		return false
	if not _gd.registry.has_file(NpcTraits.FILE):
		return false
	return NpcTraits.opened_hooks(_gd, {"npc_traits": c.npc_traits}).has("craft:refining")


# --- F1: Failure-divider success probability & Breakdown ---------------------------------------

## Computes effective difficulty [code]diff_eff[/code] in percentage points for [param op] at [param tier].
func effective_difficulty(tier: int, op: String = OP_CUSTOM, grade: int = 0) -> float:
	var cfg: Dictionary = config()
	var diffs: Array = cfg.difficulty
	var t: int = clampi(tier, 0, diffs.size() - 1)
	var base_d: float = float(diffs[t])
	match op:
		OP_NAMED:
			var offsets: Array = cfg.named_diff_offset
			var gi: int = clampi(grade, 0, offsets.size() - 1)
			return base_d + float(offsets[gi])
		OP_TEMPER_A:
			return base_d - float(cfg.temper_diff_relief)
		OP_TEMPER_B:
			return base_d + float(cfg.elevate_diff_step) * float(maxi(0, grade) + 1)
		_:
			return base_d


## Computes surplus structural mass success bonus [code]rho_bonus_pp[/code] (F1).
## Returns 0.0 on Custom Forging and Affix Tempering Mode A; applies on Named, Tier Raise, Commission, Mode B.
func rho_bonus_pp(op: String, rho: float) -> float:
	if not _RHO_BONUS_OPS.has(op):
		return 0.0
	if is_nan(rho) or rho <= 1.0:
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
	var safe_diff: float = 0.0 if is_nan(diff_eff) else diff_eff
	var safe_comp: float = 0.0 if is_nan(comprehension) else maxf(0.0, comprehension)
	var safe_kim: float = 0.0 if is_nan(kim) else maxf(0.0, kim)
	var safe_hoa: float = 0.0 if is_nan(hoa) else maxf(0.0, hoa)
	var rs_eff: float = 0.0 if is_nan(rs_total) else maxf(0.0, rs_total)

	b.base("difficulty", 100.0 - safe_diff)
	b.add("khi_dao", float(maxi(0, skill_lv)) * float(cfg.success_per_level))
	b.add("ngo_tinh", safe_comp * float(cfg.ngo_tinh_per_point))
	b.add("kim_purity", safe_kim * float(cfg.kim_success_per_purity))
	b.add("hoa_purity", safe_hoa * float(cfg.hoa_success_per_purity))

	var rb: float = rho_bonus_pp(op, rho)
	if rb > 0.0:
		b.add("rho_bonus", rb)

	if rs_eff > 0.0:
		var fail_pp: float = maxf(0.0, 100.0 - b.total)
		var divisor: float = 1.0 + rs_eff / 100.0
		var delta_pp: float = fail_pp - fail_pp / divisor
		b.add("refining_success", delta_pp)

	b.clamp_to(float(cfg.min_success), float(cfg.max_success))
	return b


## Computes F1 refining success chance (percentage points 5.0..95.0) as a structured [Breakdown].
## Optional [param opts]: [code]{op, grade, rho, diff_eff, furnace_level_eff, refining_success_total}[/code].
func success_chance(c: Character, sheet: StatSheet, tier: int, opts: Dictionary = {}) -> Breakdown:
	var cfg: Dictionary = config()
	var op: String = str(opts.get("op", OP_CUSTOM))
	var grade: int = int(opts.get("grade", 0))
	var rho: float = float(opts.get("rho", 1.0))
	var diff_eff: float = float(opts["diff_eff"]) if opts.has("diff_eff") else effective_difficulty(tier, op, grade)
	var furn_lv: int = int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	var rs_sheet: float = sheet.total("refining_success") if sheet != null else 0.0
	var gp_div: float = 0.0
	if not opts.has("refining_success_total") and _db != null and c != null and _db.count(GreatProjects.TABLE) > 0:
		var gp_pid: String = str(opts.get("place_id", c.location_id))
		gp_div = float(GreatProjects.seat_craft_bonus(_gd, _db, c, gp_pid, false).get("craft_divider_pts", 0.0))
	var rs_total: float = (
		float(opts["refining_success_total"])
		if opts.has("refining_success_total")
		else (rs_sheet + float(maxi(0, furn_lv)) * float(cfg.furnace_success_per_level) + gp_div)
	)
	var comp: float = sheet.effective("ngo_tinh", c) if sheet != null else float(c.base_stat("ngo_tinh"))
	return success_chance_from_inputs(
		diff_eff,
		c.skill_level(skill()),
		comp,
		c.linh_can.purity("kim"),
		c.linh_can.purity("hoa"),
		rs_total,
		rho,
		op
	)


## Computes F1 refining success probability [code]p_refine[/code] in [code][0.05, 0.95][/code].
func success_prob(c: Character, sheet: StatSheet, tier: int, opts: Dictionary = {}) -> float:
	return success_chance(c, sheet, tier, opts).total / 100.0


# --- F2 / F3: Asymptotic fuel cut, pre-crit grade expectations, & forging fuel -----------------

## Computes raw Fire purity + home Earth-Fire Furnace (+ optional `dan_lo` Unbound bonus) fuel cut input [code]fuel_cut_raw[/code] (F2).
func fuel_cut_raw(hoa_purity: float, furn_lv: int, gp_unbound_raw_bonus: float = 0.0) -> float:
	var cfg: Dictionary = config()
	var safe_hoa: float = 0.0 if is_nan(hoa_purity) else maxf(0.0, hoa_purity)
	return safe_hoa * float(cfg.hoa_fuel_cut_per_purity) + float(maxi(0, furn_lv)) * float(cfg.furnace_fuel_cut_per_level) + maxf(0.0, gp_unbound_raw_bonus)


## Computes F2 asymptotic fuel cut strictly below [code]fuel_cut_asym[/code] (0.40), including `dan_lo` Unbound bonus.
func fuel_cut(hoa_purity: float, furn_lv: int, gp_unbound_raw_bonus: float = 0.0) -> float:
	var cfg: Dictionary = config()
	var raw: float = fuel_cut_raw(hoa_purity, furn_lv, gp_unbound_raw_bonus)
	var half: float = float(cfg.fuel_cut_half)
	if raw <= 0.0 or half <= 0.0:
		return 0.0
	return float(cfg.fuel_cut_asym) * (raw / (raw + half))


## Computes F3 universal [code]grade_cap[/code] clamped to [code][0, min(max_grade, tier + 2)][/code].
func grade_cap(tier: int, skill_lv: int, avg_rarity: float, refine_grade_chance: float = 0.0) -> int:
	var cfg: Dictionary = config()
	var grades_max: int = maxi(0, _gd.artifacts_file().get("grades", []).size() - 1)
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var min_r: float = float(cfg.min_rarity[t])
	var lpg: int = maxi(1, int(cfg.levels_per_grade))
	var pts_per_cap: float = maxf(1.0, float(cfg.points_per_grade_cap))
	var rgc: float = 0.0 if is_nan(refine_grade_chance) else maxf(0.0, refine_grade_chance)
	var cap: int = 1 + (maxi(0, skill_lv) / lpg) + int(floor(avg_rarity - min_r + 0.5)) + int(floor(rgc / pts_per_cap))
	return clampi(cap, 0, mini(grades_max, t + 2))


## Computes F3 continuous grade heat [code]s >= 1.0[/code] for Custom Forging (including optional `dan_lo` Master Kiln `grade_heat` bonus).
func grade_heat(tier: int, rho: float, avg_rarity: float, refine_grade_chance: float = 0.0, furn_lv: int = 0, gp_heat_bonus: float = 0.0) -> float:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var min_r: float = float(cfg.min_rarity[t])
	var rgc: float = 0.0 if is_nan(refine_grade_chance) else maxf(0.0, refine_grade_chance)
	var safe_rho: float = 1.0 if is_nan(rho) else maxf(1.0, rho)
	return (
		1.0
		+ float(cfg.rho_grade_k) * log(safe_rho)
		+ float(cfg.rarity_heat_k) * maxf(0.0, avg_rarity - min_r)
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
		var p: float = probs[g]
		e_val += p * float(grades[g].get("value_mult", 1.0))
		e_pow += p * float(grades[g].get("power_mult", 1.0))
	return {"e_mult_pre_crit": e_val, "e_power_pre_crit": e_pow, "probs": probs}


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
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var cap: int = grade_cap(tier, skill_lv, avg_rarity, refine_grade_chance)
	var heat_s: float = grade_heat(tier, rho, avg_rarity, refine_grade_chance, furn_lv, gp_heat_bonus)
	var ex: Dictionary = expected_grade_mults(cap, heat_s, forge_scarred)
	if bound:
		var fc_b: float = fuel_cut(hoa_purity, furn_lv)
		return ceil_pos(base_val * t_scale * float(ex.e_power_pre_crit) * float(cfg.personal_fuel_rate) * (1.0 - fc_b) * gp_fuel_mult)
	var fc_u: float = fuel_cut(hoa_purity, furn_lv, gp_unbound_raw_bonus)
	return ceil_pos(base_val * t_scale * float(ex.e_mult_pre_crit) * float(cfg.base_fuel_rate) * (1.0 - fc_u))


## Pure F2 Named-Item Forging fuel evaluator from explicit inputs (Bind-on-Forge, power_mult scaled).
func named_fuel_from_inputs(base_id: String, tier: int, grade: int, hoa_purity: float, furn_lv: int, gp_fuel_mult: float = 1.0) -> int:
	var cfg: Dictionary = config()
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var g_pow: float = float(_gd.artifact_grade(grade).get("power_mult", 1.0))
	var fc: float = fuel_cut(hoa_purity, furn_lv)
	return ceil_pos(base_val * t_scale * g_pow * float(cfg.named_fuel_mult) * (1.0 - fc) * gp_fuel_mult)


## Pure F5 base Tier Raising fuel ([code]fuel_raise_base[/code], evaluated at [code]fuel_cut = 0[/code])
## for raising [param base_id] at [param grade] from [param from_tier] to [code]from_tier + 1[/code].
func tier_raise_fuel_base(base_id: String, from_tier: int, grade: int) -> int:
	var cfg: Dictionary = config()
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t0: float = float(_gd.artifact_tier(from_tier).get("value_scale", 1.0))
	var t1: float = float(_gd.artifact_tier(from_tier + 1).get("value_scale", 1.0))
	var delta_base: float = maxf(1.0, base_val * (t1 - t0))
	var g_pow: float = float(_gd.artifact_grade(grade).get("power_mult", 1.0))
	return ceil_pos(float(cfg.raise_fuel_mult) * delta_base * g_pow)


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
	if gp_fuel_mult < 1.0 - 1e-12 and absf(rho_mult - 1.0) < 1e-9 and absf(float(cfg.raise_fuel_mult) - float(cfg.named_fuel_mult)) < 1e-9:
		var f_to: int = named_fuel_from_inputs(base_id, from_tier + 1, grade, hoa_purity, furn_lv, gp_fuel_mult)
		var f_from: int = named_fuel_from_inputs(base_id, from_tier, grade, hoa_purity, furn_lv, gp_fuel_mult)
		return maxi(1, f_to - f_from)
	var base_fuel: int = tier_raise_fuel_base(base_id, from_tier, grade)
	var fc: float = fuel_cut(hoa_purity, furn_lv)
	return ceil_pos(float(base_fuel) * rho_mult * (1.0 - fc) * gp_fuel_mult)


## Pure F5 Option A Master Refiner Commission fuel split ([code]{total, base, fee}[/code], at [code]fuel_cut = 0[/code]).
func commission_fuel_breakdown(base_id: String, from_tier: int, grade: int) -> Dictionary:
	var cfg: Dictionary = config()
	var base_fuel: int = tier_raise_fuel_base(base_id, from_tier, grade)
	var total: int = ceil_pos(float(base_fuel) * float(cfg.commission_fuel_mult))
	return {
		"total": total,
		"base": base_fuel,
		"fee": maxi(0, total - base_fuel),
	}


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
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var g_pow: float = float(_gd.artifact_grade(grade).get("power_mult", 1.0))
	var lock_mult: float = 1.0 if (not locked or forge_scarred) else float(cfg.lock_fuel_mult)
	var fc: float = fuel_cut(hoa_purity, furn_lv)
	return ceil_pos(float(cfg.temper_fuel_mult) * base_val * t_scale * g_pow * lock_mult * (1.0 - fc) * gp_fuel_mult)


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
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var g0_pow: float = float(_gd.artifact_grade(from_grade).get("power_mult", 1.0))
	var g1_pow: float = float(_gd.artifact_grade(from_grade + 1).get("power_mult", 1.0))
	var delta_pow: float = maxf(0.0, g1_pow - g0_pow)
	var fc: float = fuel_cut(hoa_purity, furn_lv)
	var rho_mult: float = 1.0 + float(cfg.get("rho_fuel_k", 0.0)) * maxf(0.0, rho - 1.0)
	return ceil_pos(float(cfg.elevate_fuel_mult) * base_val * t_scale * delta_pow * rho_mult * (1.0 - fc) * gp_fuel_mult)


## Pure expected post-crit market value [code]E[V_out][/code] for Custom Forging (Formula J verification).
func expected_custom_value_post_crit(
	base_id: String,
	tier: int,
	cap: int,
	heat_s: float,
	p_crit: float,
	forge_scarred: bool = false
) -> float:
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var grades: Array = _gd.artifacts_file().get("grades", [])
	var max_g: int = maxi(0, grades.size() - 1)
	var probs: PackedFloat64Array = grade_probs_pre_crit(cap, heat_s, forge_scarred)
	var pc: float = clampf(p_crit, 0.0, 1.0)
	var e_mult: float = 0.0
	for g in probs.size():
		var vm_no_crit: float = float(grades[g].get("value_mult", 1.0))
		var vm_crit: float = float(grades[mini(max_g, g + 1)].get("value_mult", 1.0))
		e_mult += probs[g] * ((1.0 - pc) * vm_no_crit + pc * vm_crit)
	return base_val * t_scale * e_mult


func _gp_kiln_terms(c: Character, is_unbound: bool, opts: Dictionary = {}) -> Dictionary:
	if _db == null or c == null or _db.count(GreatProjects.TABLE) == 0 or bool(opts.get("ignore_great_project", false)):
		return {"active": false, "perk_active": false, "fuel_mult_gp": 1.0, "unbound_fuel_cut_bonus": 0.0, "grade_heat_bonus": 0.0, "fee": 0, "holder_id": ""}
	var pid: String = str(opts.get("place_id", c.location_id))
	return GreatProjects.seat_craft_bonus(_gd, _db, c, pid, is_unbound)


## Computes F2/F5/F6 linh thạch fuel for one refining attempt.
## Supports both legacy 2-arg preview calls [code]fuel_cost(base_id, tier)[/code] and full character-aware calls.
## Optional [param opts]: [code]{op, bound, grade, from_tier, locked, rho, avg_rarity, furnace_level_eff, refine_grade_chance, forge_scarred}[/code].
func fuel_cost(base_id: String, tier: int, c: Character = null, sheet: StatSheet = null, opts: Dictionary = {}) -> int:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var op: String = str(opts.get("op", OP_CUSTOM))
	var furn_lv: int = int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else (furnace_level_eff(_gd, _db, c) if c != null else 0)
	var hoa: float = c.linh_can.purity("hoa") if c != null else 0.0
	var rho: float = float(opts.get("rho", 1.0))

	if op == OP_NAMED:
		var g: int = int(opts.get("grade", 1))
		var gp_n: Dictionary = _gp_kiln_terms(c, false, opts)
		return named_fuel_from_inputs(base_id, t, g, hoa, furn_lv, float(gp_n.fuel_mult_gp))
	if op == OP_TIER_RAISE:
		var from_t: int = int(opts.get("from_tier", maxi(0, t - 1)))
		var g_tr: int = int(opts.get("grade", 0))
		var gp_tr: Dictionary = _gp_kiln_terms(c, false, opts)
		return tier_raise_fuel_from_inputs(base_id, from_t, g_tr, hoa, furn_lv, rho, float(gp_tr.fuel_mult_gp))
	if op == OP_COMMISSION:
		var from_tc: int = int(opts.get("from_tier", maxi(0, t - 1)))
		var g_c: int = int(opts.get("grade", 0))
		return int(commission_fuel_breakdown(base_id, from_tc, g_c).total)
	if op == OP_TEMPER_A:
		var g_ta: int = int(opts.get("grade", 1))
		var locked: bool = bool(opts.get("locked", false))
		var scarred_ta: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else (has_forge_scarred(c) if c != null else false)
		var gp_ta: Dictionary = _gp_kiln_terms(c, false, opts)
		return temper_a_fuel_from_inputs(base_id, t, g_ta, locked, scarred_ta, hoa, furn_lv, float(gp_ta.fuel_mult_gp))
	if op == OP_TEMPER_B:
		var g_tb: int = int(opts.get("grade", 0))
		var gp_tb: Dictionary = _gp_kiln_terms(c, false, opts)
		return temper_b_fuel_from_inputs(base_id, t, g_tb, hoa, furn_lv, rho, float(gp_tb.fuel_mult_gp))

	var bound: bool = bool(opts.get("bound", false))
	var skill_lv: int = c.skill_level(skill()) if c != null else int(cfg.min_level[t])
	var avg_r: float = float(opts.get("avg_rarity", float(cfg.min_rarity[t])))
	var rgc: float = float(opts["refine_grade_chance"]) if opts.has("refine_grade_chance") else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else (has_forge_scarred(c) if c != null else false)
	var gp_c: Dictionary = _gp_kiln_terms(c, not bound, opts)
	return custom_fuel_from_inputs(base_id, t, bound, skill_lv, avg_r, rho, hoa, furn_lv, rgc, scarred, float(gp_c.fuel_mult_gp), float(gp_c.unbound_fuel_cut_bonus), float(gp_c.grade_heat_bonus))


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
			var gi: int = clampi(grade, 0, mults.size() - 1)
			return ceil_pos(base_v * float(mults[gi]))
		OP_TIER_RAISE, OP_COMMISSION:
			return ceil_pos(base_v * float(cfg.raise_mat_mult))
		OP_TEMPER_A:
			return ceil_pos(base_v * float(cfg.temper_mat_frac))
		OP_TEMPER_B:
			return ceil_pos(base_v * float(cfg.elevate_mat_mult))
		_:
			return int(v_mats[t])


## Computes nominal Khí Đạo level requirement for [param op] at [param tier] / [param grade].
## Personal refining permits stretch attempts at [code]max(0, req_level - 1)[/code] (Rule 5).
func required_min_level(tier: int, op: String = OP_CUSTOM, grade: int = 0) -> int:
	var cfg: Dictionary = config()
	var mins: Array = cfg.min_level
	var t: int = clampi(tier, 0, mins.size() - 1)
	var req: int = int(mins[t])
	if op == OP_NAMED:
		var bp_mins: Array = cfg.blueprint_min_level
		var gi: int = clampi(grade, 0, bp_mins.size() - 1)
		req = maxi(req, int(bp_mins[gi]))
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

	# Group qualifying stacks by template_id (cache template lookup across duplicate stacks)
	var by_tpl: Dictionary = {}
	var rejected_tpl: Dictionary = {}
	var total_avail: int = 0
	for raw in _db.items_of(c.id):
		var it: Dictionary = raw
		if it.get("kind", "") != "material":
			continue
		var tpl: String = str(it.get("template", ""))
		if tpl == "" or tpl == FORBIDDEN_MATERIAL_ID or rejected_tpl.has(tpl):
			continue
		var qty: int = int(it.get("qty", 1))
		if qty <= 0:
			continue
		if by_tpl.has(tpl):
			var grp: Dictionary = by_tpl[tpl]
			total_avail += qty * int(grp["base_value"])
			grp["total_qty"] = int(grp["total_qty"]) + qty
			(grp["stacks"] as Array).append(it)
			continue
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty():
			rejected_tpl[tpl] = true
			continue
		var r: int = int(mdef.get("rarity", 0))
		if r < min_r:
			rejected_tpl[tpl] = true
			continue
		var val: int = maxi(1, int(mdef.get("base_value", 1)))
		total_avail += qty * val
		by_tpl[tpl] = {
			"template": tpl,
			"rarity": r,
			"base_value": val,
			"total_qty": qty,
			"stacks": [it],
		}

	if total_avail < v_req:
		return {
			"ok": false,
			"units": [],
			"v_struct": 0,
			"v_req": v_req,
			"overshoot": 0,
			"max_rarity": 0,
			"missing": "%d more structural material value of rarity >= %d" % [v_req - total_avail, min_r],
		}

	# Sort templates by (rarity, base_value, template_id) ascending
	var templates: Array = by_tpl.values()
	templates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: int = int(a["rarity"])
		var rb: int = int(b["rarity"])
		if ra != rb:
			return ra < rb
		var va: int = int(a["base_value"])
		var vb: int = int(b["base_value"])
		if va != vb:
			return va < vb
		return str(a["template"]) < str(b["template"])
	)

	# Stage 1a: find lowest max rarity tier whose cumulative value >= v_req
	var max_r: int = 0
	var cum_val: int = 0
	var idx: int = 0
	var t_count: int = templates.size()
	while idx < t_count:
		var cur_r: int = int(templates[idx]["rarity"])
		while idx < t_count and int(templates[idx]["rarity"]) == cur_r:
			var g: Dictionary = templates[idx]
			cum_val += int(g["total_qty"]) * int(g["base_value"])
			idx += 1
		if cum_val >= v_req:
			max_r = cur_r
			break

	# Restrict candidates to rarity <= max_r
	var cands: Array = []
	for g in templates:
		if int(g["rarity"]) <= max_r:
			cands.append(g)

	# Stage 1b: exact bounded knapsack minimizing overshoot V_struct - V_req >= 0,
	# breaking equal-overshoot ties by ascending (rarity, base_value, template_id)
	var m: int = cands.size()
	var g_div: int = int(cands[0]["base_value"])
	for k in range(1, m):
		g_div = _gcd(g_div, int(cands[k]["base_value"]))

	var req_s: int = (v_req + g_div - 1) / g_div
	var vals := PackedInt32Array()
	var caps := PackedInt32Array()
	vals.resize(m)
	caps.resize(m)
	var max_v_s: int = 0
	for k in m:
		var vs: int = int(cands[k]["base_value"]) / g_div
		vals[k] = vs
		if vs > max_v_s:
			max_v_s = vs
		var need_k: int = (req_s + vs - 1) / vs
		caps[k] = mini(int(cands[k]["total_qty"]), need_k)

	var limit: int = req_s + max_v_s - 1
	var reached := PackedByteArray()
	var parent_tpl := PackedInt32Array()
	var count_k := PackedInt32Array()
	reached.resize(limit + 1)
	parent_tpl.resize(limit + 1)
	count_k.resize(limit + 1)
	reached.fill(0)
	parent_tpl.fill(-1)
	reached[0] = 1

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

	# Backtrack chosen unit counts per candidate template
	var counts := PackedInt32Array()
	counts.resize(m)
	counts.fill(0)
	var cur: int = best_sum
	while cur > 0:
		var tk: int = parent_tpl[cur]
		counts[tk] += 1
		cur -= vals[tk]

	# Stage 2: allocate chosen units across matching stacks in ascending (origin_market, item_id)
	var units: Array = []
	for k in m:
		var need_u: int = counts[k]
		if need_u <= 0:
			continue
		var stacks: Array = cands[k]["stacks"]
		stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var oa: String = str(a.get("origin_market", ""))
			var ob: String = str(b.get("origin_market", ""))
			if oa != ob:
				return oa < ob
			return str(a.get("id", "")) < str(b.get("id", ""))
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
		"missing": "",
	}


# --- AC-3: Pure material & pre-flight gate validation ------------------------------------------

## Validates an explicit material submission [param submitted] ([code][{id, take}][/code] or
## [code][{id, qty}][/code]) against gates (4d) forbidden ore, (4f) stack quantity / duplicate-ID
## over-allocation, and (4c) structural rarity & value [code]V_struct >= v_req[/code].
## Pure (zero WorldDB writes, zero RNG draws).
func validate_materials(
	c: Character,
	submitted: Array,
	v_req: int,
	min_r: int,
	allow_catalysts: bool = false
) -> Dictionary:
	var taken_by_id: Dictionary = {}
	var v_struct: int = 0
	var v_cat: int = 0
	var rarity_val_sum: float = 0.0
	var normalized: Array = []

	for raw in submitted:
		if not (raw is Dictionary):
			return {"ok": false, "code": "invalid_material", "reason": "material entry must be a Dictionary"}
		var entry: Dictionary = raw
		var iid: String = str(entry.get("id", ""))
		var take: int = int(entry.get("take", entry.get("qty", 0)))
		if take <= 0:
			return {"ok": false, "code": "invalid_qty", "reason": "material quantity must be positive (got %d for '%s')" % [take, iid]}
		if iid == "":
			return {"ok": false, "code": "invalid_material", "reason": "material entry missing item id"}
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty() or str(it.get("owner_id", "")) != c.id or str(it.get("kind", "")) != "material":
			return {"ok": false, "code": "invalid_material", "reason": "material stack '%s' is not an owned material" % iid}
		var tpl: String = str(it.get("template", ""))
		if tpl == FORBIDDEN_MATERIAL_ID:
			return {"ok": false, "code": "forbidden_material", "reason": "linh_thach_khoang cannot be used as a refining material"}
		var stack_qty: int = int(it.get("qty", 1))
		var accum: int = int(taken_by_id.get(iid, 0)) + take
		if accum > stack_qty:
			return {"ok": false, "code": "qty_exceeds_stack", "reason": "requested %d of '%s' exceeds owned stack quantity %d" % [accum, iid, stack_qty]}
		taken_by_id[iid] = accum

		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty():
			return {"ok": false, "code": "unknown_material", "reason": "unknown material template '%s'" % tpl}
		var r: int = int(mdef.get("rarity", 0))
		var unit_v: int = maxi(1, int(mdef.get("base_value", 1)))
		if r < min_r:
			if not allow_catalysts or r < 1:
				return {"ok": false, "code": "low_rarity_material", "reason": "materials for this tier require rarity >= %d (got rarity %d)" % [min_r, r]}
			v_cat += take * unit_v
		else:
			v_struct += take * unit_v
			rarity_val_sum += float(take * unit_v) * float(r)
		normalized.append({"id": iid, "take": take})

	if v_struct < v_req:
		return {
			"ok": false,
			"code": "insufficient_materials",
			"reason": "needs %d more structural material value of rarity >= %d" % [v_req - v_struct, min_r],
			"v_struct": v_struct,
			"v_cat": v_cat,
			"v_req": v_req,
		}

	var avg_r: float = rarity_val_sum / float(maxi(1, v_struct))
	var rho: float = float(v_struct) / float(maxi(1, v_req))
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"units": normalized,
		"v_struct": v_struct,
		"v_cat": v_cat,
		"v_req": v_req,
		"avg_rarity": avg_r,
		"rho": rho,
	}


## Computes F3 Khí vận crit probability [code]p_crit = clamp(eff(khi_van) * crit_per_khi_van, 0, crit_cap)[/code].
## Custom Forging only (disabled on Named Forging, Tier Raising, and Mode B).
func crit_chance(c: Character, sheet: StatSheet = null, opts: Dictionary = {}) -> float:
	var cfg: Dictionary = config()
	var kv: float = 0.0
	if opts.has("khi_van"):
		kv = float(opts["khi_van"])
	elif sheet != null and c != null:
		kv = sheet.effective("khi_van", c)
	elif c != null:
		kv = float(c.base_stat("khi_van"))
	if is_nan(kv):
		kv = 0.0
	return clampf(maxf(0.0, kv) * float(cfg.crit_per_khi_van), 0.0, float(cfg.crit_cap))


## Rolls Custom Forging grade and Khí vận crit in strict ADR-0002 draw order:
## (1) [code]roll_grade = rng.randf()[/code] over normalized [code]0..cap[/code] CDF with optional
## [code]forge_scarred[/code] clamp-upward [code]max(min(1, cap), rolled)[/code];
## (2) [code]roll_crit = rng.randf()[/code] (always drawn on Custom Forging success;
## [code]< p_crit[/code] steps [code]final_grade = min(max_grade, grade_pre_crit + 1)[/code]).
## Returns [code]{grade_pre_crit, grade, crit, roll_grade, roll_crit}[/code].
func roll_custom_grade(rng: RandomNumberGenerator, cap: int, heat_s: float, p_crit: float, forge_scarred: bool = false) -> Dictionary:
	var grades: Array = _gd.artifacts_file().get("grades", [])
	var max_g: int = maxi(0, grades.size() - 1)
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
	var final_g: int = mini(max_g, g_pre + 1) if is_crit else g_pre
	return {
		"grade_pre_crit": g_pre,
		"grade": final_g,
		"crit": is_crit,
		"roll_grade": u_grade,
		"roll_crit": u_crit,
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
	var mdef: Dictionary = _gd.material(template_id)
	return str(mdef.get("resource_kind", "ore"))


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
		var entry: Dictionary = raw
		var iid: String = str(entry.get("id", ""))
		var take: int = int(entry.get("take", entry.get("qty", 0)))
		if iid == "" or take <= 0:
			continue
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty():
			continue
		var tpl: String = str(it.get("template", ""))
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty():
			continue
		var r: int = int(mdef.get("rarity", 0))
		if r < min_r:
			continue
		var unit_v: int = maxi(1, int(mdef.get("base_value", 1)))
		var val: int = take * unit_v
		var el: String = str(mdef.get("element", ""))
		var rk: String = material_resource_kind(tpl)
		v_struct += val
		if el != "":
			elem_values[el] = int(elem_values.get(el, 0)) + val
		kind_values[rk] = int(kind_values.get(rk, 0)) + val
		entries.append({
			"id": iid,
			"template": tpl,
			"element": el,
			"resource_kind": rk,
			"value": val,
			"origin_market": str(it.get("origin_market", "")),
		})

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
		"entries": entries,
	}


## True iff [param c] holds variant root [param variant_id] and submitted structural shares
## [param elem_shares] satisfy its Custom Forging convergence requirement (Rule 5).
func can_converge_variant(c: Character, variant_id: String, elem_shares: Dictionary) -> bool:
	if c == null or not FORGEABLE_VARIANTS.has(variant_id):
		return false
	if not c.linh_can.has(variant_id):
		return false
	match variant_id:
		"loi":
			return float(elem_shares.get("hoa", 0.0)) >= 0.25 - 1e-9 and float(elem_shares.get("kim", 0.0)) >= 0.25 - 1e-9
		"am":
			return float(elem_shares.get("tho", 0.0)) >= 0.25 - 1e-9 and float(elem_shares.get("thuy", 0.0)) >= 0.25 - 1e-9
		"hon_don":
			var count: int = 0
			for e in ELEMENT_TIE_ORDER:
				if float(elem_shares.get(e, 0.0)) >= 0.20 - 1e-9:
					count += 1
			return count >= 3
		"bang":
			return float(elem_shares.get("thuy", 0.0)) >= 0.50 - 1e-9
		"quang":
			return float(elem_shares.get("hoa", 0.0)) >= 0.50 - 1e-9
		"phong":
			return true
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
func resolve_custom_element(c: Character, elem_values: Dictionary, elem_shares: Dictionary, opts: Dictionary = {}) -> Dictionary:
	var max_val: int = 0
	for e in ELEMENT_TIE_ORDER:
		var ev: int = int(elem_values.get(e, 0))
		if ev > max_val:
			max_val = ev

	var tied: Array[String] = []
	if max_val > 0:
		for e in ELEMENT_TIE_ORDER:
			if int(elem_values.get(e, 0)) == max_val:
				tied.append(e)

	var base_elem: String = ""
	if not tied.is_empty():
		var tb: String = str(opts.get("tie_break_elem", ""))
		if tied.size() > 1 and tb != "" and tied.has(tb):
			base_elem = tb
		else:
			base_elem = tied[0]

	var elig_variants: Array[String] = eligible_variant_elements(c, elem_shares)
	var variant_opt: String = str(opts.get("variant_elem", ""))
	if variant_opt != "":
		if not can_converge_variant(c, variant_opt, elem_shares):
			return {
				"ok": false,
				"code": "invalid_variant_convergence",
				"reason": "cannot converge variant element '%s' with current root and structural materials" % variant_opt,
				"element": base_elem,
				"tied_elements": tied,
				"eligible_variants": elig_variants,
			}
		return {
			"ok": true,
			"code": "",
			"reason": "",
			"element": variant_opt,
			"tied_elements": tied,
			"eligible_variants": elig_variants,
		}

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"element": base_elem,
		"tied_elements": tied,
		"eligible_variants": elig_variants,
	}


## Returns constituent element IDs matching [code]nguyen_to[/code] in F4 for [param chosen_element].
## Innate Wind ([code]phong[/code]) matches only [code]element == "phong"[/code] materials (giving
## [code]match_share = 0.0[/code] / 1.0x weight on the 5-element table while remaining eligible).
func nguyen_to_constituents(chosen_element: String) -> Array[String]:
	var out: Array[String] = []
	if chosen_element == "":
		return out
	if chosen_element == "phong":
		out.append("phong")
		return out
	if ELEMENT_TIE_ORDER.has(chosen_element):
		out.append(chosen_element)
		return out
	var vdef: Dictionary = _gd.variant(chosen_element)
	for req in Array(vdef.get("requires", [])):
		var rs: String = str(req)
		if rs != "" and not out.has(rs):
			out.append(rs)
	return out


## Computes F4 material-driven effective affix weight map [code]{affix_id: w_eff}[/code] over
## qualifying structural materials ([code]rarity >= min_r[/code]):
## [code]w_eff(a) = a.weight * (1 + affix_bias_k * match_share(a))[/code], gated at
## [code]>= affix_elem_share_min[/code] (0.25) per element and live [code]resource_kind[/code],
## counting each material entry at most once per affix. Ineligible affixes ([code]exclude_roles[/code],
## [code]element_bound[/code] when elementless, or [param excluded_affix_ids]) return [code]0.0[/code].
## Pure (zero WorldDB writes, zero RNG draws).
func compute_affix_weights(
	base_id: String,
	chosen_element: String,
	units: Array,
	min_r: int,
	excluded_affix_ids: Array = []
) -> Dictionary:
	var cfg: Dictionary = config()
	var bias_k: float = float(cfg.affix_bias_k)
	var share_min: float = float(cfg.affix_elem_share_min)
	var analysis: Dictionary = analyze_structural_materials(units, min_r)
	var v_struct: int = int(analysis.v_struct)
	var elem_shares: Dictionary = analysis.elem_shares
	var kind_shares: Dictionary = analysis.kind_shares
	var entries: Array = analysis.entries

	var active_elems: Dictionary = {}
	for el in elem_shares:
		if float(elem_shares[el]) >= share_min - 1e-9:
			active_elems[str(el)] = true
	var active_kinds: Dictionary = {}
	for rk in kind_shares:
		if float(kind_shares[rk]) >= share_min - 1e-9:
			active_kinds[str(rk)] = true

	var base: Dictionary = _gd.artifact_base(base_id)
	var base_roles: Array = base.get("roles", [])
	var nt_elems: Array[String] = nguyen_to_constituents(chosen_element)

	var weights: Dictionary = {}
	for raw_a in _gd.artifacts_file().get("affixes", []):
		var a: Dictionary = raw_a
		var aid: String = str(a.id)
		if excluded_affix_ids.has(aid):
			weights[aid] = 0.0
			continue
		if Array(a.get("exclude_roles", [])).any(func(r): return base_roles.has(r)):
			weights[aid] = 0.0
			continue
		if bool(a.get("element_bound", false)) and chosen_element == "":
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
					if el_s != "" and active_elems.has(el_s):
						var e_list: Array = _F4_ELEMENT_AFFIXES.get(el_s, [])
						if e_list.has(aid):
							matched = true
					if not matched:
						var rk_s: String = str(en.resource_kind)
						if active_kinds.has(rk_s):
							var k_list: Array = _F4_KIND_AFFIXES.get(rk_s, [])
							if k_list.has(aid):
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
	c: Character,
	units: Array,
	min_r: int,
	current_market_override: String = ""
) -> String:
	var take_by_id: Dictionary = {}
	for raw in units:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var iid: String = str(entry.get("id", ""))
		var take: int = int(entry.get("take", entry.get("qty", 0)))
		if iid == "" or take <= 0:
			continue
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
		var unit_v: int = maxi(1, int(mdef.get("base_value", 1)))
		var val: int = int(take_by_id[iid]) * unit_v
		if val > max_val:
			max_val = val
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
	var place: Dictionary = _db.get_record("places", c.location_id)
	if place.is_empty():
		return ""
	var rid: String = str(place.get("region_id", ""))
	if rid == "":
		return ""
	var reg: Dictionary = _db.get_record("regions", rid)
	if reg.is_empty():
		return ""
	return WorldEconomy.market_of_region(_db, reg)


## Returns the list of base element IDs satisfying an element catalyst check for [param element]
## on Named Forging and Tier Raising (empty array for elementless [code]""[/code] or [code]"phong"[/code]).
func catalyst_elements_for(element: String) -> Array[String]:
	var out: Array[String] = []
	if element == "" or element == "phong":
		return out
	if ELEMENT_TIE_ORDER.has(element):
		out.append(element)
		return out
	var vdef: Dictionary = _gd.variant(element)
	for req in Array(vdef.get("requires", [])):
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
		var entry: Dictionary = raw
		var iid: String = str(entry.get("id", ""))
		var take: int = int(entry.get("take", entry.get("qty", 0)))
		if iid == "" or take <= 0:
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
	return {
		"ok": false,
		"code": "missing_element_catalyst",
		"reason": "requires at least one material (rarity >= 1) of element %s" % "/".join(req_elems),
		"matched_element": "",
	}


## Shared operation-aware material & catalyst validator (reused by Custom Forging, Named Forging,
## Tier Raising, and Affix Tempering). Enforces [code]V_cat == 0[/code] on Custom Forging and
## Affix Tempering, and decoupled [code]rarity >= 1[/code] catalysts strictly on Named Forging and
## Tier Raising without padding [code]V_struct[/code], [code]rho[/code], [code]avg_rarity[/code],
## or Formula I [code]origin_market[/code]. Pure (zero WorldDB writes, zero RNG draws).
func validate_operation_materials(
	c: Character,
	op: String,
	tier: int,
	submitted: Array,
	target_element: String = "",
	opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var grade: int = int(opts.get("grade", 0))
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[t])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(t, op, grade)
	var allow_catalysts: bool = _CATALYST_OPS.has(op)

	var mat_check: Dictionary = validate_materials(c, submitted, v_req, min_r, allow_catalysts)
	if not bool(mat_check.ok):
		return mat_check

	if allow_catalysts and target_element != "":
		var cat_check: Dictionary = validate_element_catalyst(target_element, mat_check.units)
		if not bool(cat_check.ok):
			return {
				"ok": false,
				"code": str(cat_check.code),
				"reason": str(cat_check.reason),
				"v_struct": int(mat_check.v_struct),
				"v_cat": int(mat_check.v_cat),
				"v_req": v_req,
			}

	var om: String = origin_market_of_structural(c, mat_check.units, min_r, str(opts.get("current_market", "")))
	var out: Dictionary = mat_check.duplicate()
	out["origin_market"] = om
	return out


## Pure pre-flight gate evaluator covering all decoupled gates (4a)-(4g) in precedence order.
## Never mutates WorldDB, character state, or RNG.
## Optional [param opts]: [code]{op, bound, grade, materials, event_waiting, pending_mercy, season_time_used, v_req, min_rarity, tie_break_elem, variant_elem, current_market, grade_cap_override, refine_grade_chance, forge_scarred, furnace_level_eff, khi_van}[/code].
## Returns [code]{ok, code, reason, fuel, materials, v_struct, v_cat, v_req, rho, avg_rarity, element, tied_elements, eligible_variants, affix_weights, grade_cap, grade_heat, grade_probs, crit_chance, origin_market}[/code].
func check(c: Character, base_id: String, tier: int, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var op: String = str(opts.get("op", OP_CUSTOM))
	var grade: int = int(opts.get("grade", 0))
	var bound: bool = bool(opts.get("bound", op in [OP_NAMED, OP_TIER_RAISE, OP_COMMISSION, OP_TEMPER_B]))

	# (4e) Blocking modal event / pending mercy decision -> Group 3 focus time (>= 0.50 remaining)
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting"}
	var stu: float = float(opts.get("season_time_used", c.season_time_used))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return {
			"ok": false,
			"code": "insufficient_focus_time",
			"reason": "not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0],
		}

	# Base design existence
	if _gd.artifact_base(base_id).is_empty():
		return {
			"ok": false,
			"code": "unknown_base",
			"reason": "unknown pháp bảo design '%s' (%s)" % [base_id, ", ".join(_gd.artifacts_file().bases.map(func(b): return b.id))],
		}

	# (4a) Tier bounds & realm gate
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return {"ok": false, "code": "invalid_tier", "reason": "tier must be 0..%d" % max_tier}
	if tier > c.realm_index:
		return {
			"ok": false,
			"code": "realm_too_low",
			"reason": "a %s needs a %s refiner" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name],
		}

	# (4b) Khí Đạo stretch-attempt level gate: L >= max(0, req_level - 1)
	if op != OP_COMMISSION:
		var req_lv: int = required_min_level(tier, op, grade)
		var min_allowed: int = maxi(0, req_lv - 1)
		if c.skill_level(skill()) < min_allowed:
			return {
				"ok": false,
				"code": "skill_too_low",
				"reason": "%s needs Khí Đạo level %d (stretch min %d; you have %d)" % [_gd.artifact_tier(tier).name, req_lv, min_allowed, c.skill_level(skill())],
			}

	# (4c), (4d), (4f) Material validation (explicit submission or two-stage knapsack auto-fill)
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, op, grade)
	var allow_catalysts: bool = _CATALYST_OPS.has(op)
	var mat_check: Dictionary
	var submitted_opt: Variant = opts.get("materials", null)
	if submitted_opt == null:
		var picked: Dictionary = pick_materials(c, tier, v_req, min_r)
		if not bool(picked.ok):
			return {"ok": false, "code": "insufficient_materials", "reason": "needs %s" % str(picked.missing)}
		mat_check = validate_materials(c, picked.units, v_req, min_r, false)
	else:
		if not (submitted_opt is Array):
			return {"ok": false, "code": "invalid_material", "reason": "materials must be an Array"}
		mat_check = validate_materials(c, submitted_opt as Array, v_req, min_r, allow_catalysts)
	if not bool(mat_check.ok):
		return {
			"ok": false,
			"code": str(mat_check.get("code", "invalid_material")),
			"reason": str(mat_check.reason),
		}

	# Variant convergence & element resolution (Custom Forging)
	var resolved_elem: String = ""
	var tied_elems: Array[String] = []
	var elig_variants: Array[String] = []
	var affix_weights: Dictionary = {}
	if op == OP_CUSTOM:
		var analysis: Dictionary = analyze_structural_materials(mat_check.units, min_r)
		var el_res: Dictionary = resolve_custom_element(c, analysis.elem_values, analysis.elem_shares, opts)
		if not bool(el_res.ok):
			return {
				"ok": false,
				"code": str(el_res.code),
				"reason": str(el_res.reason),
			}
		resolved_elem = str(el_res.element)
		tied_elems = el_res.tied_elements
		elig_variants = el_res.eligible_variants
		affix_weights = compute_affix_weights(base_id, resolved_elem, mat_check.units, min_r)

	# (4g) Spirit-stone fuel affordability
	var fuel_opts: Dictionary = opts.duplicate()
	fuel_opts["op"] = op
	fuel_opts["bound"] = bound
	fuel_opts["grade"] = grade
	fuel_opts["rho"] = float(mat_check.rho)
	fuel_opts["avg_rarity"] = float(mat_check.avg_rarity)
	var fuel: int = fuel_cost(base_id, tier, c, sheet, fuel_opts)
	if c.linh_thach < fuel:
		return {
			"ok": false,
			"code": "insufficient_fuel",
			"reason": "needs %d more linh thạch (fuel %d, you have %d)" % [fuel - c.linh_thach, fuel, c.linh_thach],
			"fuel": fuel,
		}

	var furn_lv: int = int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	var rgc: float = float(opts["refine_grade_chance"]) if opts.has("refine_grade_chance") else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else has_forge_scarred(c)
	var cap: int = int(opts["grade_cap_override"]) if opts.has("grade_cap_override") else grade_cap(tier, c.skill_level(skill()), float(mat_check.avg_rarity), rgc)
	var gp_k_chk: Dictionary = _gp_kiln_terms(c, not bound, opts)
	var heat_s: float = grade_heat(tier, float(mat_check.rho), float(mat_check.avg_rarity), rgc, furn_lv, float(gp_k_chk.grade_heat_bonus))
	var probs: PackedFloat64Array = grade_probs_pre_crit(cap, heat_s, scarred)
	var p_crit: float = crit_chance(c, sheet, opts) if op == OP_CUSTOM else 0.0
	var origin_mkt: String = origin_market_of_structural(c, mat_check.units, min_r, str(opts.get("current_market", "")))

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"fuel": fuel,
		"gp_fee": int(gp_k_chk.fee) if bool(gp_k_chk.active) else 0,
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
		"grade_probs": probs,
		"crit_chance": p_crit,
		"origin_market": origin_mkt,
	}


## Deducts spirit-stone fuel from [param c] via [method MoneyLedger.player_pay] under [code]"burn_craft"[/code]
## (on-continent books [code]burned["burn_craft"][/code] + [code]player_net[/code] with Formula H gap == 0;
## off-continent deducts [member Character.linh_thach] directly).
func _pay_fuel(c: Character, amount: int) -> int:
	if amount <= 0 or c == null:
		return 0
	return MoneyLedger.player_pay(_db, c, "", float(amount), "burn_craft")


func _charge_dan_lo_fee(c: Character, opts: Dictionary = {}) -> int:
	if _db == null or c == null or _db.count(GreatProjects.TABLE) == 0 or bool(opts.get("ignore_great_project", false)):
		return 0
	var pid: String = str(opts.get("place_id", c.location_id))
	var res: Dictionary = GreatProjects.charge_per_use_perk_fee(_gd, _db, c, pid, "dan_lo", true)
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
	var status: Dictionary = seat_commission_status(c, pid)
	var holder_id: String = str(status.get("holder_sect_id", ""))
	if holder_id != "":
		var sect: Dictionary = _db.get_record("sects", holder_id)
		if not sect.is_empty() and str(sect.get("status", "active")) == "active":
			return {
				"payee": "sect:%s" % holder_id,
				"cause": "refining_commission",
				"label": str(sect.get("name", holder_id)),
			}
	var msect: String = MoneyLedger.market_sect_of(_db, pid)
	if msect != "":
		var msect_rec: Dictionary = _db.get_record("sects", msect)
		return {
			"payee": "pool:%s" % msect,
			"cause": "refining_commission",
			"label": str(msect_rec.get("name", msect)),
		}
	return {"payee": "", "cause": "burn_craft", "label": "burn_craft"}


## Deducts submitted material units from [member _db], removing fully exhausted stacks.
func _consume_materials(units: Array) -> void:
	for u in units:
		var it: Dictionary = _db.get_record("items", str(u.id))
		if it.is_empty():
			continue
		var take: int = int(u.take)
		it["qty"] = int(it.get("qty", 1)) - take
		if int(it.qty) <= 0:
			_db.remove("items", str(it.id))


## Executes one Custom Artifact Forging attempt after validating all pre-flight gates via [method check].
## Enforces exact ADR-0002 draw order: [code]roll_success[/code] -> [code]roll_grade[/code] ->
## [code]roll_crit[/code] -> sorted F4-weighted [code]roll_affix_id[/code]/[code]roll_affix_val[/code].
## Fuel and materials are consumed whether the attempt succeeds or fails; refused attempts mutate nothing
## and draw zero values from [param rng].
## Returns [code]{ok, success, message, item_id, chance, roll, levels, fuel, grade, grade_pre_crit, crit, element, origin_market}[/code].
func refine(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, base_id: String, tier: int, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check(c, base_id, tier, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot refine: %s." % str(ck.reason),
		}

	var fuel: int = int(ck.fuel)
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts)
	_pay_fuel(c, fuel)
	var origin_mkt: String = str(ck.origin_market)
	_consume_materials(ck.materials)

	var op: String = str(opts.get("op", OP_CUSTOM))
	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = op
	sc_opts["rho"] = float(ck.rho)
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
		"origin_market": origin_mkt,
	}

	var op_mult: float = float(cfg.get("op_xp_mult", {}).get(op, 1.0))
	var xp: float = float(cfg.xp_base[tier]) * op_mult
	if out.success:
		var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else has_forge_scarred(c)
		var g_res: Dictionary = roll_custom_grade(rng, int(ck.grade_cap), float(ck.grade_heat), float(ck.crit_chance), scarred)
		var final_grade: int = int(g_res.grade)
		out["grade_pre_crit"] = int(g_res.grade_pre_crit)
		out["grade"] = final_grade
		out["crit"] = bool(g_res.crit)

		var elem_str: String = str(ck.element)
		var elem_arg: String = elem_str if elem_str != "" else "none"
		var art: Dictionary = _items.artifact(
			rng,
			tier,
			final_grade,
			elem_arg,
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
		out.message = "Success (%.0f%% vs roll %.0f): %s [%s]." % [chance, roll, _items.describe(art), out.item_id]
	else:
		xp *= float(cfg.fail_xp_fraction)
		out.message = "Failed (%.0f%% vs roll %.0f): the materials crack in the furnace." % [chance, roll]

	out.levels = c.add_skill_xp(skill(), xp, float(cfg.xp_per_level), int(cfg.max_level))
	if out.levels > 0:
		out.message += " Khí Đạo rises to level %d." % c.skill_level(skill())
	out.message = "Fuel %d linh thạch. " % fuel + out.message
	return out


## Alias for [method refine] forcing [constant OP_CUSTOM].
func custom_forge(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, base_id: String, tier: int, opts: Dictionary = {}) -> Dictionary:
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
		return {
			"ok": false,
			"code": "event_waiting",
			"reason": "event_waiting",
			"message": "Cannot learn blueprint while an event is pending.",
		}
	if c == null or item_id == "":
		return {
			"ok": false,
			"code": "invalid_blueprint",
			"reason": "invalid blueprint item",
			"message": "Invalid blueprint item.",
		}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact_blueprint":
		return {
			"ok": false,
			"code": "invalid_blueprint",
			"reason": "item '%s' is not an owned artifact blueprint" % item_id,
			"message": "Item is not an owned artifact blueprint.",
		}

	var tpl_id: String = str(item.get("template", ""))
	var tmpl: Dictionary = _gd.named_item(tpl_id)
	if tmpl.is_empty():
		item["value"] = 1
		return {
			"ok": false,
			"code": "removed_template",
			"reason": "blueprint references a removed or unknown template '%s'" % tpl_id,
			"value": 1,
			"message": "This blueprint's design no longer exists (degraded to value 1).",
		}
	if not _items.is_craftable_named(tpl_id):
		return {
			"ok": false,
			"code": "not_craftable",
			"reason": "unique or non-craftable artifact cannot be learned as a blueprint",
			"message": "Unique or non-craftable artifact cannot be learned as a blueprint.",
		}
	if c.has_blueprint(tpl_id):
		return {
			"ok": false,
			"code": "already_known",
			"reason": "already known",
			"message": "Blueprint '%s' is already known." % str(tmpl.get("name", tpl_id)),
		}

	c.learn_blueprint_id(tpl_id)
	var qty: int = int(item.get("qty", 1))
	if qty > 1:
		item["qty"] = qty - 1
	else:
		_db.remove("items", item_id)

	var cheated: bool = bool(opts.get("cheated", false))
	var year: int = int(opts.get("year", 0))
	var codex_opt: Variant = opts.get("codex", null)
	var store_opt: Variant = opts.get("codex_store", null)
	if codex_opt is Codex:
		(codex_opt as Codex).record(Codex.BOOK_RECIPES, tpl_id, CodexStore.LEVEL_KNOWN, c, cheated, year)
	elif store_opt is CodexStore:
		if Codex.can_write(c, cheated):
			(store_opt as CodexStore).record_blueprint(tpl_id, {"year": year, "life": c.name})

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"template": tpl_id,
		"seasons": 0,
		"message": "Learned blueprint: %s." % str(tmpl.get("name", tpl_id)),
	}


## Pure pre-flight gate evaluator for Repeatable Named-Item Forging (Rule 6, AC-AR-08, AC-AR-09).
## Enforces [code]is_craftable_named[/code], [member Character.known_blueprints],
## [code]blueprint_min_tier[grade][/code], [code]tier <= c.realm_index[/code], stretch Khí Đạo level,
## structural [code]V_struct >= V_req[/code], decoupled [code]rarity >= 1[/code] element catalyst,
## and [code]fuel_named[/code] affordability. Never mutates WorldDB, character state, or RNG.
func check_named(c: Character, named_id: String, tier: int, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()

	# (4e) Blocking modal event / pending mercy -> Group 3 focus time (>= 0.50 remaining)
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting"}
	var stu: float = float(opts.get("season_time_used", c.season_time_used))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return {
			"ok": false,
			"code": "insufficient_focus_time",
			"reason": "not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0],
		}

	# Template existence & craftable repeatable check (rejects unique: true, grade 4, non-"craft")
	var tmpl: Dictionary = _gd.named_item(named_id)
	if tmpl.is_empty():
		return {"ok": false, "code": "unknown_template", "reason": "unknown named template '%s'" % named_id}
	if not _items.is_craftable_named(named_id):
		return {"ok": false, "code": "not_craftable", "reason": "unique or non-craftable artifact cannot be forged"}

	# Blueprint must be known by character
	if not c.has_blueprint(named_id):
		return {"ok": false, "code": "unknown_blueprint", "reason": "blueprint '%s' is not known" % named_id}

	var grade: int = int(tmpl.get("grade", 1))
	var base_id: String = str(tmpl.get("base", ""))
	if _gd.artifact_base(base_id).is_empty():
		return {"ok": false, "code": "unknown_base", "reason": "unknown base '%s' on template '%s'" % [base_id, named_id]}

	# (4a) Tier bounds, blueprint_min_tier[grade], and realm gate
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return {"ok": false, "code": "invalid_tier", "reason": "tier must be 0..%d" % max_tier}
	var bp_min_tiers: Array = cfg.blueprint_min_tier
	var min_tier: int = int(bp_min_tiers[clampi(grade, 0, bp_min_tiers.size() - 1)])
	if tier < min_tier:
		return {
			"ok": false,
			"code": "tier_below_blueprint_min",
			"reason": "blueprint requires at least Tier %d" % min_tier,
		}
	if tier > c.realm_index:
		return {
			"ok": false,
			"code": "realm_too_low",
			"reason": "a %s needs a %s refiner" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name],
		}

	# (4b) Khí Đạo stretch-attempt level gate: L >= max(0, max(min_level[tier], blueprint_min_level[grade]) - 1)
	var req_lv: int = required_min_level(tier, OP_NAMED, grade)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return {
			"ok": false,
			"code": "skill_too_low",
			"reason": "needs Khí Đạo level %d (stretch min %d; you have %d)" % [req_lv, min_allowed, c.skill_level(skill())],
		}

	# (4c), (4d), (4f) Structural materials + decoupled rarity >= 1 element catalyst
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, OP_NAMED, grade)
	var target_elem: String = str(tmpl.get("element", ""))
	var submitted_units: Array
	var submitted_opt: Variant = opts.get("materials", null)
	if submitted_opt == null:
		var picked: Dictionary = pick_materials(c, tier, v_req, min_r)
		if not bool(picked.ok):
			return {"ok": false, "code": "insufficient_materials", "reason": "needs %s" % str(picked.missing)}
		submitted_units = Array(picked.units).duplicate(true)
		if target_elem != "" and not bool(validate_element_catalyst(target_elem, submitted_units).ok):
			var cat_id: String = _pick_catalyst_stack(c, target_elem, submitted_units)
			if cat_id != "":
				submitted_units.append({"id": cat_id, "take": 1})
	else:
		if not (submitted_opt is Array):
			return {"ok": false, "code": "invalid_material", "reason": "materials must be an Array"}
		submitted_units = submitted_opt as Array

	var val_opts: Dictionary = opts.duplicate()
	val_opts["grade"] = grade
	val_opts["min_rarity"] = min_r
	val_opts["v_req"] = v_req
	var mat_check: Dictionary = validate_operation_materials(c, OP_NAMED, tier, submitted_units, target_elem, val_opts)
	if not bool(mat_check.ok):
		return {
			"ok": false,
			"code": str(mat_check.get("code", "invalid_material")),
			"reason": str(mat_check.reason),
		}

	# (4g) Spirit-stone fuel affordability (Bind-on-Forge power_mult scaled, rho_fuel_k = 0.0)
	var fuel_opts: Dictionary = opts.duplicate()
	fuel_opts["op"] = OP_NAMED
	fuel_opts["bound"] = true
	fuel_opts["grade"] = grade
	var fuel: int = fuel_cost(base_id, tier, c, sheet, fuel_opts)
	if c.linh_thach < fuel:
		return {
			"ok": false,
			"code": "insufficient_fuel",
			"reason": "needs %d more linh thạch (fuel %d, you have %d)" % [fuel - c.linh_thach, fuel, c.linh_thach],
			"fuel": fuel,
		}

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"named_id": named_id,
		"base_id": base_id,
		"grade": grade,
		"element": target_elem,
		"fuel": fuel,
		"materials": mat_check.units,
		"v_struct": int(mat_check.v_struct),
		"v_cat": int(mat_check.v_cat),
		"v_req": v_req,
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
		if tpl == "" or tpl == FORBIDDEN_MATERIAL_ID:
			continue
		var avail: int = int(it.get("qty", 1)) - int(used_by_id.get(str(it.id), 0))
		if avail <= 0:
			continue
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty() or int(mdef.get("rarity", 0)) < 1:
			continue
		var el: String = str(mdef.get("element", ""))
		if el != "" and (el == target_element or req_elems.has(el)):
			cands.append({"id": str(it.id), "rarity": int(mdef.rarity), "val": int(mdef.get("base_value", 1)), "tpl": tpl})
	if cands.is_empty():
		return ""
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) < int(b.rarity)
		if int(a.val) != int(b.val):
			return int(a.val) < int(b.val)
		if str(a.tpl) != str(b.tpl):
			return str(a.tpl) < str(b.tpl)
		return str(a.id) < str(b.id)
	)
	return str(cands[0].id)


## Executes one Repeatable Named-Item Forging attempt (Rule 6, AC-AR-08, AC-AR-09).
## Consumes strictly 1 RNG draw ([code]roll_success[/code]; Khí vận crit is disabled).
## On success, spawns [method ItemFactory.named_artifact] with permanent [code]bound: true[/code],
## [code]maker_id = c.id[/code], and Formula I [code]origin_market[/code] over [code]V_struct[/code] only.
## Refused attempts mutate nothing and draw zero values from [param rng].
func named_forge(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, named_id: String, tier: int, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_named(c, named_id, tier, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot forge named artifact: %s." % str(ck.reason),
		}

	var fuel: int = int(ck.fuel)
	var grade: int = int(ck.grade)
	var origin_mkt: String = str(ck.origin_market)
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts)
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)

	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = OP_NAMED
	sc_opts["grade"] = grade
	sc_opts["rho"] = float(ck.rho)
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
		"origin_market": origin_mkt,
	}

	var op_mult: float = float(cfg.get("op_xp_mult", {}).get(OP_NAMED, 1.5))
	var xp: float = float(cfg.xp_base[tier]) * op_mult
	if out.success:
		var art: Dictionary = _items.named_artifact(named_id, tier, _db)
		art["owner_id"] = c.id
		art["maker_id"] = c.id
		art["bound"] = true
		if origin_mkt != "":
			art["origin_market"] = origin_mkt
		out.item_id = _db.add("items", art)
		out.message = "Success (%.0f%% vs roll %.0f): %s [%s]." % [chance, roll, _items.describe(art), out.item_id]
	else:
		xp *= float(cfg.fail_xp_fraction)
		out.message = "Failed (%.0f%% vs roll %.0f): the named billet cracks in the furnace." % [chance, roll]

	out.levels = c.add_skill_xp(skill(), xp, float(cfg.xp_per_level), int(cfg.max_level))
	if out.levels > 0:
		out.message += " Khí Đạo rises to level %d." % c.skill_level(skill())
	out.message = "Fuel %d linh thạch. " % fuel + out.message
	return out


# --- Rule 7a: Personal Tier Raising (Thăng Giai) -----------------------------------------------

func _validate_tier_raise_target(c: Character, item_id: String) -> Dictionary:
	var cfg: Dictionary = config()
	if c == null or item_id == "":
		return {"ok": false, "code": "invalid_item", "reason": "invalid artifact id"}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact":
		return {"ok": false, "code": "invalid_item", "reason": "item '%s' is not an owned artifact" % item_id}
	var raw_base: Variant = item.get("base", null)
	var base_id: String = str(raw_base) if raw_base != null else ""
	if base_id == "" or _gd.artifact_base(base_id).is_empty():
		return {"ok": false, "code": "invalid_base", "reason": "artifact '%s' has no valid base" % item_id}
	var base: Dictionary = _gd.artifact_base(base_id)
	if float(base.get("attack", 0.0)) <= 0.0 and float(base.get("defense", 0.0)) <= 0.0:
		return {
			"ok": false,
			"code": "zero_stat_jewellery",
			"reason": "this artifact has no base attack or defense to scale by tier",
		}
	var from_tier: int = int(item.get("tier", 0))
	var max_tier: int = cfg.difficulty.size() - 1
	if from_tier < 0 or from_tier >= max_tier:
		return {"ok": false, "code": "max_tier", "reason": "artifact is already at maximum tier"}
	var target_tier: int = from_tier + 1
	if target_tier > c.realm_index:
		return {
			"ok": false,
			"code": "realm_too_low",
			"reason": "raising to %s requires a %s cultivator" % [_gd.artifact_tier(target_tier).name, _gd.realm(target_tier).name],
		}
	var raw_elem: Variant = item.get("element", null)
	var elem_id: String = str(raw_elem) if raw_elem != null else ""
	return {
		"ok": true,
		"item": item,
		"base_id": base_id,
		"from_tier": from_tier,
		"target_tier": target_tier,
		"grade": int(item.get("grade", 0)),
		"element": elem_id,
	}


func _resolve_catalyst_op_materials(
	c: Character,
	op: String,
	tier: int,
	target_elem: String,
	opts: Dictionary
) -> Dictionary:
	var cfg: Dictionary = config()
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, op, int(opts.get("grade", 0)))
	var submitted_units: Array
	var submitted_opt: Variant = opts.get("materials", null)
	if submitted_opt == null:
		var picked: Dictionary = pick_materials(c, tier, v_req, min_r)
		if not bool(picked.ok):
			return {"ok": false, "code": "insufficient_materials", "reason": "needs %s" % str(picked.missing)}
		submitted_units = Array(picked.units).duplicate(true)
		if target_elem != "" and not bool(validate_element_catalyst(target_elem, submitted_units).ok):
			var cat_id: String = _pick_catalyst_stack(c, target_elem, submitted_units)
			if cat_id != "":
				submitted_units.append({"id": cat_id, "take": 1})
	else:
		if not (submitted_opt is Array):
			return {"ok": false, "code": "invalid_material", "reason": "materials must be an Array"}
		submitted_units = submitted_opt as Array

	var val_opts: Dictionary = opts.duplicate()
	val_opts["min_rarity"] = min_r
	val_opts["v_req"] = v_req
	return validate_operation_materials(c, op, tier, submitted_units, target_elem, val_opts)


## Pure pre-flight gate evaluator for Personal Tier Raising (Rule 7a, Formula F5, AC-AR-10).
## Validates focus/event gates, artifact eligibility (refusing 0/0 jewellery, Tier 4, null/unknown base),
## realm & Khí Đạo stretch level, structural materials + decoupled rarity >= 1 element catalyst, and fuel.
## Never mutates WorldDB, character state, or RNG.
func check_tier_raise(c: Character, item_id: String, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	# (4e) Blocking modal event / pending mercy -> Group 3 focus time (>= 0.50 remaining)
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting"}
	var stu: float = float(opts.get("season_time_used", c.season_time_used if c != null else 1.0))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return {
			"ok": false,
			"code": "insufficient_focus_time",
			"reason": "not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0],
		}

	var tgt: Dictionary = _validate_tier_raise_target(c, item_id)
	if not bool(tgt.ok):
		return tgt

	var base_id: String = str(tgt.base_id)
	var from_tier: int = int(tgt.from_tier)
	var target_tier: int = int(tgt.target_tier)
	var grade: int = int(tgt.grade)
	var target_elem: String = str(tgt.element)

	# (4b) Khí Đạo stretch-attempt level gate on target_tier
	var req_lv: int = required_min_level(target_tier, OP_TIER_RAISE)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return {
			"ok": false,
			"code": "skill_too_low",
			"reason": "raising to %s needs Khí Đạo level %d (stretch min %d; you have %d)" % [_gd.artifact_tier(target_tier).name, req_lv, min_allowed, c.skill_level(skill())],
		}

	# (4c), (4d), (4f) Structural materials + decoupled rarity >= 1 catalyst
	var mat_check: Dictionary = _resolve_catalyst_op_materials(c, OP_TIER_RAISE, target_tier, target_elem, opts)
	if not bool(mat_check.ok):
		return {
			"ok": false,
			"code": str(mat_check.get("code", "invalid_material")),
			"reason": str(mat_check.reason),
		}

	# (4g) Spirit-stone fuel affordability (F5, power_mult scaled, rho_fuel_k = 0.0, `dan_lo` fuel_mult_gp)
	var furn_lv: int = int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	var gp_tr: Dictionary = _gp_kiln_terms(c, false, opts)
	var fuel_base: int = tier_raise_fuel_base(base_id, from_tier, grade)
	var fuel: int = tier_raise_fuel_from_inputs(base_id, from_tier, grade, c.linh_can.purity("hoa"), furn_lv, float(mat_check.rho), float(gp_tr.fuel_mult_gp))
	if c.linh_thach < fuel:
		return {
			"ok": false,
			"code": "insufficient_fuel",
			"reason": "needs %d more linh thạch (fuel %d, you have %d)" % [fuel - c.linh_thach, fuel, c.linh_thach],
			"fuel": fuel,
		}

	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = OP_TIER_RAISE
	sc_opts["rho"] = float(mat_check.rho)
	sc_opts["furnace_level_eff"] = furn_lv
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
func tier_raise(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_tier_raise(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot raise tier: %s." % str(ck.reason),
		}

	var fuel: int = int(ck.fuel)
	var from_tier: int = int(ck.from_tier)
	var target_tier: int = int(ck.to_tier)
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts)
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)

	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)

	var op_mult: float = float(cfg.get("op_xp_mult", {}).get(OP_TIER_RAISE, 1.0))
	var xp: float = float(cfg.xp_base[target_tier]) * op_mult
	var msg: String
	if succeeded:
		item["tier"] = target_tier
		item["bound"] = true
		_items.recompute_artifact_stats(item)
		msg = "Success (%.0f%% vs roll %.0f): %s raised to %s." % [chance, roll, str(item.get("name", item_id)), _gd.artifact_tier(target_tier).name]
	else:
		xp *= float(cfg.fail_xp_fraction)
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]

	var levels: int = c.add_skill_xp(skill(), xp, float(cfg.xp_per_level), int(cfg.max_level))
	if levels > 0:
		msg += " Khí Đạo rises to level %d." % c.skill_level(skill())
	msg = "Fuel %d linh thạch. " % fuel + msg
	return {
		"ok": true,
		"success": succeeded,
		"message": msg,
		"item_id": item_id,
		"from_tier": from_tier,
		"to_tier": target_tier,
		"tier": int(item.get("tier", from_tier)),
		"bound": bool(item.get("bound", false)),
		"chance": chance,
		"roll": roll,
		"levels": levels,
		"xp_gained": xp,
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

	var prov: Dictionary = {}
	var pid_v: String = str(place.get("province_id", ""))
	if pid_v != "":
		prov = _db.get_record(Provinces.TABLE, pid_v)
	else:
		for pv in _db.all(Provinces.TABLE):
			if str(pv.get("seat_place", "")) == place_id or Array(pv.get("places", [])).has(place_id):
				prov = pv
				break

	if not prov.is_empty():
		var seat_pid: String = str(prov.get("seat_place", ""))
		var is_seat: bool = (seat_pid == place_id) or (seat_pid == "" and Array(prov.get("places", [])).has(place_id))
		if is_seat:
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
		if not s.is_empty() and str(s.get("hq_place_id", "")) == place_id:
			var h_lv: int = int(s.get("halls", {}).get(ARTIFACT_FORGE_KIND, 0))
			if h_lv > 0:
				return h_lv
	for s_any in _db.all("sects"):
		if str(s_any.get("hq_place_id", "")) == place_id:
			var h_lv2: int = int(s_any.get("halls", {}).get(ARTIFACT_FORGE_KIND, 0))
			if h_lv2 > 0:
				return h_lv2

	return int(place.get("halls", {}).get(ARTIFACT_FORGE_KIND, 0))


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
	var active_holder: String = ""
	if raw_holder != "":
		var sect: Dictionary = _db.get_record("sects", raw_holder)
		if not sect.is_empty() and str(sect.get("status", "active")) == "active":
			active_holder = raw_holder

	var living: Array = _db.living()
	if active_holder != "":
		var found_member: bool = false
		var max_r_sect: int = 0
		for raw_p in living:
			var p: Dictionary = raw_p
			if not bool(p.get("alive", true)):
				continue
			if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
				continue
			if exclude_player_id != "" and str(p.get("id", "")) == exclude_player_id:
				continue
			if str(p.get("sect_id", "")) == active_holder:
				var r: int = maxi(0, int(p.get("realm_index", 0)))
				if not found_member or r > max_r_sect:
					max_r_sect = r
					found_member = true
		if found_member:
			return max_r_sect

	var found_res: bool = false
	var max_r_res: int = 0
	for raw_p in living:
		var p: Dictionary = raw_p
		if not bool(p.get("alive", true)):
			continue
		if bool(p.get("is_player", false)) or bool(p.get("is_beast", false)):
			continue
		if exclude_player_id != "" and str(p.get("id", "")) == exclude_player_id:
			continue
		if str(p.get("location_id", "")) == place_id:
			var r: int = maxi(0, int(p.get("realm_index", 0)))
			if not found_res or r > max_r_res:
				max_r_res = r
				found_res = true
	return max_r_res if found_res else 0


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
	var exclude_pid: String = c.id if c != null else ""
	var holder_r: int = seat_holder_realm_index(pid, exclude_pid)
	var max_tier: int = config().difficulty.size() - 1
	var seat_max_t: int = mini(max_tier, maxi(holder_r, forge_lv)) if forge_lv >= 1 else 0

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
	var standing_val: float = SectMembers.new(_gd, _db).standing(controlling_sect_id, c.id) if (controlling_sect_id != "" and c != null) else 0.0
	var hostile_thresh: float = float(_gd.file("sects_members").get("hostile_threshold", -30.0))

	var is_closed: bool = false
	if not place.is_empty():
		if bool(place.get("closed", false)) or str(place.get("market_state", "")).to_lower() == "closed" or str(place.get("status", "")).to_lower() == "closed":
			is_closed = true
	if not controlling_sect.is_empty():
		if str(controlling_sect.get("status", "active")) != "active" or str(controlling_sect.get("state", "")) == "Fallen" or bool(controlling_sect.get("closed", false)):
			is_closed = true
	if not market_rec.is_empty():
		if bool(market_rec.get("closed", false)) or str(market_rec.get("status", "")).to_lower() == "closed":
			is_closed = true

	var is_embargoed: bool = false
	if not place.is_empty():
		if bool(place.get("embargoed", false)) or str(place.get("market_state", "")).to_lower() == "embargoed":
			is_embargoed = true
	if not controlling_sect.is_empty():
		var openness: int = int(controlling_sect.get("dials", {}).get("openness", 2))
		if openness <= 0:
			is_embargoed = true

	var embargo_state: String = "closed" if is_closed else ("embargoed" if is_embargoed else "open")

	var allowed: bool = true
	var refusal_reason: String = ""
	if place.is_empty() or forge_lv < 1:
		allowed = false
		refusal_reason = "no_artifact_forge"
	elif is_closed:
		allowed = false
		refusal_reason = "seat_closed"
	elif controlling_sect_id != "" and standing_val <= hostile_thresh:
		allowed = false
		refusal_reason = "sect_hostile"
	elif is_embargoed and not is_member:
		allowed = false
		refusal_reason = "seat_embargoed"

	return {
		"allowed": allowed,
		"refusal_reason": refusal_reason,
		"forge_level": forge_lv,
		"seat_max_tier": seat_max_t,
		"seat_holder_realm_index": holder_r,
		"embargo_state": embargo_state,
		"is_member": is_member,
		"standing": standing_val,
		"holder_sect_id": holder_sect_id,
		"controlling_sect_id": controlling_sect_id,
	}


## Option A Master Refiner effective Khí Đạo level: [code]clamp(min_level[target_tier] - 2 + forge_level, 0, max_level)[/code].
func master_level(target_tier: int, forge_level: int) -> int:
	var cfg: Dictionary = config()
	var mins: Array = cfg.min_level
	var t: int = clampi(target_tier, 0, mins.size() - 1)
	return clampi(int(mins[t]) - 2 + maxi(0, forge_level), 0, int(cfg.max_level))


## Pure F1 Option A Master Refiner Commission success Breakdown (Rule 7b).
func commission_success_chance(target_tier: int, forge_level: int, rho: float = 1.0) -> Breakdown:
	var l_master: int = master_level(target_tier, forge_level)
	var per_lv_rs: float = 3.0
	if _gd.registry != null and _gd.registry.has_file(ProvinceBuildings.FILE):
		per_lv_rs = float(ProvinceBuildings.kind(_gd, ARTIFACT_FORGE_KIND).get("seat_stats", {}).get("refining_success", 3.0))
	var rs_master: float = float(maxi(0, forge_level)) * per_lv_rs
	return success_chance_from_inputs(
		effective_difficulty(target_tier, OP_COMMISSION),
		l_master,
		MASTER_COMPREHENSION,
		MASTER_KIM_PURITY,
		MASTER_HOA_PURITY,
		rs_master,
		rho,
		OP_COMMISSION
	)


## Pure pre-flight gate evaluator for Option A Master Refiner Commission Tier Raising (Rule 7b + W4).
## Allows Khí Đạo L = 0 cultivators while enforcing seat forge presence, W4 Closed/Hostile/Embargoed gates,
## [code]target_tier <= min(c.realm_index, seat_max_tier)[/code], structural materials + catalyst, and 1.50x fuel.
## Never mutates WorldDB, character state, or RNG.
func check_commission(c: Character, item_id: String, _sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	# (4e) Blocking modal event / pending mercy -> Group 3 focus time (>= 0.50 remaining)
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting"}
	var stu: float = float(opts.get("season_time_used", c.season_time_used if c != null else 1.0))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return {
			"ok": false,
			"code": "insufficient_focus_time",
			"reason": "not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0],
		}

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
		var reason_msg: String = "commission refused at this seat"
		match code:
			"no_artifact_forge":
				reason_msg = "no active artifact forge here"
			"seat_closed":
				reason_msg = "seat forge is closed to all cultivators"
			"sect_hostile":
				reason_msg = "holding sect is hostile and refuses commission"
			"seat_embargoed":
				reason_msg = "seat is embargoed to non-members"
		return {
			"ok": false,
			"code": code,
			"reason": reason_msg,
			"seat_status": status,
		}

	var seat_max_t: int = int(status.seat_max_tier)
	if target_tier > seat_max_t:
		return {
			"ok": false,
			"code": "seat_tier_too_low",
			"reason": "seat master can only forge up to Tier %d" % seat_max_t,
			"seat_status": status,
		}

	# Structural materials + decoupled rarity >= 1 catalyst (same as Personal Tier Raise)
	var mat_check: Dictionary = _resolve_catalyst_op_materials(c, OP_COMMISSION, target_tier, target_elem, opts)
	if not bool(mat_check.ok):
		return {
			"ok": false,
			"code": str(mat_check.get("code", "invalid_material")),
			"reason": str(mat_check.reason),
		}

	var split: Dictionary = commission_fuel_breakdown(base_id, from_tier, grade)
	var fuel_total: int = int(split.total)
	if c.linh_thach < fuel_total:
		return {
			"ok": false,
			"code": "insufficient_fuel",
			"reason": "needs %d more linh thạch (commission %d, you have %d)" % [fuel_total - c.linh_thach, fuel_total, c.linh_thach],
			"fuel": fuel_total,
			"fuel_base": int(split.base),
			"commission_fee": int(split.fee),
		}

	var forge_lv: int = int(status.forge_level)
	var l_master: int = master_level(target_tier, forge_lv)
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
		"fuel": fuel_total,
		"fuel_base": int(split.base),
		"commission_fee": int(split.fee),
		"fee_payee": str(payee_info.payee),
		"fee_cause": str(payee_info.cause),
		"fee_payee_label": str(payee_info.label),
		"l_master": l_master,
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
func commission_tier_raise(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var ck: Dictionary = check_commission(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot commission tier raise: %s." % str(ck.reason),
		}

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
		item["tier"] = target_tier
		item["bound"] = true
		_items.recompute_artifact_stats(item)
		msg = "Commission succeeded (%.0f%% vs roll %.0f): %s raised to %s." % [chance, roll, str(item.get("name", item_id)), _gd.artifact_tier(target_tier).name]
	else:
		msg = "Commission failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]
	msg = "Commission %d linh thạch (%d fuel + %d fee). " % [fuel_total, fuel_base, comm_fee] + msg

	var status: Dictionary = ck.seat_status
	return {
		"ok": true,
		"success": succeeded,
		"message": msg,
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
	if m == OP_TEMPER_A or m == "a" or m == "reroll" or m == "mode_a":
		return OP_TEMPER_A
	if m == OP_TEMPER_B or m == "b" or m == "elevate" or m == "mode_b":
		return OP_TEMPER_B
	return ""


## Pure pre-flight gate evaluator for Affix Tempering Mode A ([constant OP_TEMPER_A]) and
## Mode B ([constant OP_TEMPER_B]) (Rule 8, Formula F6, AC-AR-12).
## Refuses named/unique artifacts, allows rolled jewellery, enforces structural-only materials ([code]V_cat = 0[/code]),
## Mode A 0-affix / 1-affix lock refusals, and Mode B universal [code]grade_cap <= min(4, tier + 2)[/code].
## Never mutates WorldDB, character state, or RNG.
func check_temper(c: Character, item_id: String, mode: String, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var op: String = _normalize_temper_mode(mode)
	if op == "":
		return {"ok": false, "code": "invalid_mode", "reason": "unknown tempering mode '%s'" % mode}

	# (4e) Blocking modal event / pending mercy -> Group 3 focus time (>= 0.50 remaining)
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting"}
	var stu: float = float(opts.get("season_time_used", c.season_time_used if c != null else 1.0))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return {
			"ok": false,
			"code": "insufficient_focus_time",
			"reason": "not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0],
		}

	if c == null or item_id == "":
		return {"ok": false, "code": "invalid_item", "reason": "invalid artifact id"}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "artifact":
		return {"ok": false, "code": "invalid_item", "reason": "item '%s' is not an owned artifact" % item_id}

	var raw_named: Variant = item.get("named", null)
	var named_id: String = str(raw_named) if raw_named != null else ""
	if named_id != "" or bool(item.get("unique", false)):
		return {"ok": false, "code": "named_item", "reason": "named artifacts cannot be tempered"}

	var raw_base: Variant = item.get("base", null)
	var base_id: String = str(raw_base) if raw_base != null else ""
	if base_id == "" or _gd.artifact_base(base_id).is_empty():
		return {"ok": false, "code": "invalid_base", "reason": "artifact '%s' has no valid base" % item_id}

	var tier: int = int(item.get("tier", 0))
	var max_tier: int = cfg.difficulty.size() - 1
	if tier < 0 or tier > max_tier:
		return {"ok": false, "code": "invalid_tier", "reason": "tier must be 0..%d" % max_tier}
	if tier > c.realm_index:
		return {
			"ok": false,
			"code": "realm_too_low",
			"reason": "tempering %s requires a %s cultivator" % [_gd.artifact_tier(tier).name, _gd.realm(tier).name],
		}

	# (4b) Khí Đạo stretch-attempt level gate
	var req_lv: int = required_min_level(tier, op)
	var min_allowed: int = maxi(0, req_lv - 1)
	if c.skill_level(skill()) < min_allowed:
		return {
			"ok": false,
			"code": "skill_too_low",
			"reason": "tempering %s needs Khí Đạo level %d (stretch min %d; you have %d)" % [_gd.artifact_tier(tier).name, req_lv, min_allowed, c.skill_level(skill())],
		}

	var cur_grade: int = int(item.get("grade", 0))
	var grades_max: int = maxi(0, _gd.artifacts_file().get("grades", []).size() - 1)
	var affixes: Array = Array(item.get("affixes", []))
	var lock_index: int = -1
	var lock_affix_id: String = ""

	if op == OP_TEMPER_A:
		if affixes.is_empty():
			return {"ok": false, "code": "no_affixes", "reason": "no affixes to temper — elevate grade first"}
		var req_lock_id: String = str(opts.get("lock_affix_id", ""))
		var req_lock_idx: int = int(opts.get("lock_index", -1))
		if req_lock_id != "" or req_lock_idx >= 0:
			if affixes.size() <= 1:
				return {"ok": false, "code": "cannot_lock_only_affix", "reason": "locking the only affix leaves nothing to re-roll"}
			if req_lock_idx >= 0:
				if req_lock_idx >= affixes.size():
					return {"ok": false, "code": "invalid_lock_affix", "reason": "lock_index %d out of range" % req_lock_idx}
				lock_index = req_lock_idx
				lock_affix_id = str((affixes[lock_index] as Dictionary).get("id", ""))
			else:
				for i in affixes.size():
					if str((affixes[i] as Dictionary).get("id", "")) == req_lock_id:
						lock_index = i
						lock_affix_id = req_lock_id
						break
				if lock_index < 0:
					return {"ok": false, "code": "invalid_lock_affix", "reason": "affix '%s' is not present on item" % req_lock_id}
	else:
		if cur_grade >= grades_max:
			return {"ok": false, "code": "max_grade", "reason": "already Cực phẩm"}
		var tier_ceil: int = mini(grades_max, tier + 2)
		if cur_grade >= tier_ceil:
			return {"ok": false, "code": "grade_cap_reached", "reason": "grade cap for this tier/skill is %d" % tier_ceil}

	# Structural materials ONLY (V_cat = 0)
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(cfg.min_rarity[tier])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else required_v_struct(tier, op, cur_grade)
	var submitted_units: Array
	var submitted_opt: Variant = opts.get("materials", null)
	if submitted_opt == null:
		var picked: Dictionary = pick_materials(c, tier, v_req, min_r)
		if not bool(picked.ok):
			return {"ok": false, "code": "insufficient_materials", "reason": "needs %s" % str(picked.missing)}
		submitted_units = Array(picked.units).duplicate(true)
	else:
		if not (submitted_opt is Array):
			return {"ok": false, "code": "invalid_material", "reason": "materials must be an Array"}
		submitted_units = submitted_opt as Array

	var val_opts: Dictionary = opts.duplicate()
	val_opts["min_rarity"] = min_r
	val_opts["v_req"] = v_req
	var mat_check: Dictionary = validate_operation_materials(c, op, tier, submitted_units, "", val_opts)
	if not bool(mat_check.ok):
		return {
			"ok": false,
			"code": str(mat_check.get("code", "invalid_material")),
			"reason": str(mat_check.reason),
		}

	var rgc: float = float(opts["refine_grade_chance"]) if opts.has("refine_grade_chance") else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	var cap: int = int(opts["grade_cap_override"]) if opts.has("grade_cap_override") else grade_cap(tier, c.skill_level(skill()), float(mat_check.avg_rarity), rgc)
	if op == OP_TEMPER_B and cur_grade >= cap:
		return {"ok": false, "code": "grade_cap_reached", "reason": "grade cap for this tier/skill is %d" % cap, "grade_cap": cap}

	var furn_lv: int = int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else furnace_level_eff(_gd, _db, c)
	var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else has_forge_scarred(c)
	var gp_tmp: Dictionary = _gp_kiln_terms(c, false, opts)
	var fuel: int
	if op == OP_TEMPER_A:
		fuel = temper_a_fuel_from_inputs(base_id, tier, cur_grade, lock_index >= 0, scarred, c.linh_can.purity("hoa"), furn_lv, float(gp_tmp.fuel_mult_gp))
	else:
		fuel = temper_b_fuel_from_inputs(base_id, tier, cur_grade, c.linh_can.purity("hoa"), furn_lv, float(mat_check.rho), float(gp_tmp.fuel_mult_gp))

	if c.linh_thach < fuel:
		return {
			"ok": false,
			"code": "insufficient_fuel",
			"reason": "needs %d more linh thạch (fuel %d, you have %d)" % [fuel - c.linh_thach, fuel, c.linh_thach],
			"fuel": fuel,
		}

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

	var affix_weights: Dictionary = compute_affix_weights(base_id, elem_id, mat_check.units, min_r, excluded_ids)

	var sc_opts: Dictionary = opts.duplicate()
	sc_opts["op"] = op
	sc_opts["grade"] = cur_grade
	sc_opts["rho"] = float(mat_check.rho)
	sc_opts["furnace_level_eff"] = furn_lv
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
		"chance": chance_bd.total,
		"chance_breakdown": chance_bd,
		"affix_weights": affix_weights,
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
func temper_reroll(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_temper(c, item_id, OP_TEMPER_A, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot temper affixes: %s." % str(ck.reason),
		}

	var fuel: int = int(ck.fuel)
	var tier: int = int(ck.tier)
	var lock_index: int = int(ck.lock_index)
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts)
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)

	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)

	var op_mult: float = float(cfg.get("op_xp_mult", {}).get(OP_TEMPER_A, 0.5))
	var xp: float = float(cfg.xp_base[tier]) * op_mult
	var msg: String
	if succeeded:
		var old_affixes: Array = Array(item.get("affixes", []))
		var slot_count: int = old_affixes.size()
		var unlocked_count: int = slot_count - (1 if lock_index >= 0 else 0)
		var rolled: Array = _items.roll_weighted_affixes(rng, str(ck.base_id), str(ck.element), unlocked_count, ck.affix_weights)
		var next_affixes: Array = []
		var r_idx: int = 0
		for i in slot_count:
			if i == lock_index:
				next_affixes.append((old_affixes[i] as Dictionary).duplicate(true))
			elif r_idx < rolled.size():
				next_affixes.append(rolled[r_idx])
				r_idx += 1
		item["affixes"] = next_affixes
		msg = "Success (%.0f%% vs roll %.0f): affixes re-tempered on %s." % [chance, roll, str(item.get("name", item_id))]
	else:
		xp *= float(cfg.fail_xp_fraction)
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]

	var levels: int = c.add_skill_xp(skill(), xp, float(cfg.xp_per_level), int(cfg.max_level))
	if levels > 0:
		msg += " Khí Đạo rises to level %d." % c.skill_level(skill())
	msg = "Fuel %d linh thạch. " % fuel + msg
	return {
		"ok": true,
		"success": succeeded,
		"message": msg,
		"item_id": item_id,
		"tier": tier,
		"grade": int(item.get("grade", 0)),
		"bound": bool(item.get("bound", false)),
		"lock_index": lock_index,
		"lock_affix_id": str(ck.lock_affix_id),
		"chance": chance,
		"roll": roll,
		"levels": levels,
		"xp_gained": xp,
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"v_struct": int(ck.v_struct),
		"rho": float(ck.rho),
	}


## Alias for [method temper_reroll] matching GDD Rule 2 action name.
func temper_affixes(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}) -> Dictionary:
	return temper_reroll(c, sheet, rng, item_id, opts)


## Executes one Affix Tempering Mode B (Elevate Grade) attempt (Rule 8, Formula F6, AC-AR-12).
## Khí vận crit is strictly DISABLED (never draws [code]roll_crit[/code]; strictly [code]g -> g + 1[/code]).
## On success, increments grade by +1, sets permanent [code]bound: true[/code], recomputes stats/value,
## preserves existing affixes, and appends 1 distinct new affix (or 0 if custom pool is exhausted).
func temper_elevate(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var cfg: Dictionary = config()
	var ck: Dictionary = check_temper(c, item_id, OP_TEMPER_B, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot elevate grade: %s." % str(ck.reason),
		}

	var fuel: int = int(ck.fuel)
	var tier: int = int(ck.tier)
	var from_grade: int = int(ck.grade)
	var target_grade: int = int(ck.target_grade)
	var gp_fee_paid: int = _charge_dan_lo_fee(c, opts)
	_pay_fuel(c, fuel)
	_consume_materials(ck.materials)

	var chance: float = float(ck.chance)
	var roll: float = rng.randf() * 100.0
	var succeeded: bool = roll < chance
	var item: Dictionary = _db.get_record("items", item_id)
	var added_affix: Dictionary = {}

	var op_mult: float = float(cfg.get("op_xp_mult", {}).get(OP_TEMPER_B, 0.75))
	var xp: float = float(cfg.xp_base[tier]) * op_mult
	var msg: String
	if succeeded:
		item["grade"] = target_grade
		item["bound"] = true
		var added: Array = _items.roll_weighted_affixes(rng, str(ck.base_id), str(ck.element), 1, ck.affix_weights)
		if not added.is_empty():
			added_affix = added[0]
			var next_affixes: Array = Array(item.get("affixes", [])).duplicate(true)
			next_affixes.append(added_affix)
			item["affixes"] = next_affixes
		_items.recompute_artifact_stats(item)
		msg = "Success (%.0f%% vs roll %.0f): %s elevated to %s." % [chance, roll, str(item.get("name", item_id)), _gd.artifact_grade(target_grade).name]
	else:
		xp *= float(cfg.fail_xp_fraction)
		msg = "Failed (%.0f%% vs roll %.0f): materials cracked; original treasure unharmed." % [chance, roll]

	var levels: int = c.add_skill_xp(skill(), xp, float(cfg.xp_per_level), int(cfg.max_level))
	if levels > 0:
		msg += " Khí Đạo rises to level %d." % c.skill_level(skill())
	msg = "Fuel %d linh thạch. " % fuel + msg
	return {
		"ok": true,
		"success": succeeded,
		"message": msg,
		"item_id": item_id,
		"tier": tier,
		"from_grade": from_grade,
		"to_grade": target_grade,
		"grade": int(item.get("grade", from_grade)),
		"bound": bool(item.get("bound", false)),
		"added_affix": added_affix,
		"chance": chance,
		"roll": roll,
		"levels": levels,
		"xp_gained": xp,
		"fuel": fuel,
		"gp_fee": gp_fee_paid,
		"v_struct": int(ck.v_struct),
		"rho": float(ck.rho),
	}


## Alias for [method temper_elevate] matching GDD Rule 2 action name.
func elevate_grade(c: Character, sheet: StatSheet, rng: RandomNumberGenerator, item_id: String, opts: Dictionary = {}) -> Dictionary:
	return temper_elevate(c, sheet, rng, item_id, opts)


# --- Rule 9 & Formula F7: Natal Treasure Nourishing (Ôn Dưỡng Bản Mệnh Pháp Bảo) ---------------

## Computes uncapped Natal Treasure percentage bonus [code]natal_k * sqrt(max(0, seasons / seasons_per_year))[/code]
## (Artifact Refining Formula F7, AC-AR-13a). Reads [code]natal_k[/code] from [code]crafting_refining.json[/code]
## and [code]seasons_per_year[/code] from [code]cultivation_rules.json[/code].
static func natal_bonus_pct(gd: GameData, seasons: int) -> float:
	if gd == null:
		return 0.0
	var cr: Dictionary = gd.file("crafting_refining")
	var k: float = float(cr.get("natal_k", 0.0))
	if k <= 0.0 or seasons <= 0:
		return 0.0
	var spy: float = maxf(1.0, float(gd.cultivation_rules().get("seasons_per_year", 4)))
	return k * sqrt(float(seasons) / spy)


## Computes uncapped Natal Treasure combat multiplier [code]1 + natal_bonus_pct / 100[/code] for [param seasons]
## (Artifact Refining Formula F7).
static func natal_mult_for_seasons(gd: GameData, seasons: int) -> float:
	return 1.0 + natal_bonus_pct(gd, seasons) / 100.0


## Computes live uncapped Natal Treasure multiplier for [param c] (Formula F7).
## Returns [code]1.0[/code] when unattuned or paused ([member Character.natal_paused] == true).
static func natal_mult(gd: GameData, c: Character) -> float:
	if gd == null or c == null or c.natal_item_id == "" or c.natal_paused:
		return 1.0
	return natal_mult_for_seasons(gd, c.natal_seasons)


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
	var nid: String = str(rec.get("natal_item_id", ""))
	if nid == "":
		return 0
	var base_s: int = maxi(0, int(rec.get("natal_base_seasons", 0)))
	if bool(rec.get("natal_paused", false)):
		return base_s
	var anchor: int = int(rec.get("natal_anchor_season", -1))
	if anchor < 0:
		return base_s
	var caps: Array = Array(rec.get("capabilities", []))
	var cap3_mult: int = 2 if arr_has_int(caps, 3) else 1
	return base_s + maxi(0, now_season - anchor) * cap3_mult


## Pure pre-flight gate evaluator for [method attune_natal] (Rule 2, Rule 9, AC-AR-13a).
## Refuses modal/mercy event waits, Group 3 focus < 50%, unowned/non-artifact items, already-attuned items,
## unequipped items, pure 0/0 jewellery ([code]attack <= 0 and defense <= 0[/code]), and unslotted/inactive
## extra items past [method EquipSlots.assign]'s active limit. Never mutates state or draws RNG.
func check_attune_natal(c: Character, item_id: String, sheet: StatSheet = null, opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {"ok": false, "code": "event_waiting", "reason": "event_waiting"}
	var stu: float = float(opts.get("season_time_used", c.season_time_used if c != null else 1.0))
	if not InteractionRules.has_focus_time(stu, FOCUS_TIME_REQUIRED):
		return {
			"ok": false,
			"code": "insufficient_focus_time",
			"reason": "not enough season focus remaining (< 50%%; %.0f%% left)" % [maxf(0.0, 1.0 - stu) * 100.0],
		}
	if c == null or item_id == "":
		return {"ok": false, "code": "invalid_item", "reason": "invalid artifact id"}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id:
		return {"ok": false, "code": "invalid_item", "reason": "item '%s' is not owned" % item_id}
	if str(item.get("kind", "")) != "artifact":
		return {"ok": false, "code": "not_artifact", "reason": "only artifacts can be attuned as a Natal Treasure"}
	if c.natal_item_id == item_id:
		return {"ok": false, "code": "already_attuned", "reason": "item '%s' is already your Natal Treasure" % item_id}
	if not c.equipped.has(item_id):
		return {"ok": false, "code": "not_equipped", "reason": "artifact '%s' must be equipped before attuning" % item_id}
	if float(item.get("attack", 0.0)) <= 0.0 and float(item.get("defense", 0.0)) <= 0.0:
		return {"ok": false, "code": "zero_combat_stats", "reason": "this artifact has no base attack or defense to nourish"}
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, _gd, _db, null)
	var slots: Dictionary = EquipSlots.assign(c, _gd, _db, sh)
	if not (slots.slot_of as Dictionary).has(item_id) or (slots.unslotted as Array).has(item_id):
		return {"ok": false, "code": "unslotted_item", "reason": "artifact '%s' is past your active extra slots and cannot be attuned" % item_id}
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"switching": c.natal_item_id != "",
		"previous_item_id": c.natal_item_id,
		"previous_seasons": c.natal_seasons,
	}


## Attunes [param item_id] as [param c]'s Natal Treasure (Rule 9, AC-AR-13a). Consumes 0 RNG draws,
## sets [code]natal_item_id = item_id[/code], [code]natal_seasons = 0[/code], [code]natal_paused = false[/code],
## and arms [member Character.natal_attuned_this_season] so Step 9b skips the attunement season itself
## (zero off-by-one). Switching from an existing Natal Treasure resets tenure to 0 with +0 heart_demon.
func attune_natal(c: Character, sheet: StatSheet, item_id: String, opts: Dictionary = {}) -> Dictionary:
	var ck: Dictionary = check_attune_natal(c, item_id, sheet, opts)
	if not bool(ck.ok):
		return {
			"ok": false,
			"code": str(ck.get("code", "")),
			"reason": str(ck.reason),
			"message": "Cannot attune Natal Treasure: %s." % str(ck.reason),
		}
	var prev_id: String = str(ck.previous_item_id)
	var prev_seasons: int = int(ck.previous_seasons)
	var switching: bool = bool(ck.switching)
	c.natal_item_id = item_id
	c.natal_seasons = 0
	c.natal_paused = false
	c.natal_attuned_this_season = true
	var label: String = str(_db.get_record("items", item_id).get("name", item_id))
	var suffix: String = "; the previous Natal bond resets to 0 seasons" if switching else ""
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"item_id": item_id,
		"switching": switching,
		"previous_item_id": prev_id,
		"previous_seasons": prev_seasons,
		"natal_seasons": 0,
		"natal_paused": false,
		"message": "You attune %s as your Natal Treasure%s." % [label, suffix],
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
		var hd_penalty: float = float(gd.file("crafting_refining").get("natal_break_heart_demon", 0)) if gd != null else 0.0
		var before_tm: float = c.tam_ma
		c.tam_ma = clampf(c.tam_ma + hd_penalty, 0.0, 100.0)
		hd_added = c.tam_ma - before_tm
	return {
		"broken": true,
		"previous_item_id": prev_id,
		"previous_seasons": prev_seasons,
		"heart_demon_added": hd_added,
	}


## Handles removal of [param item_id] from [param c]'s possession or equipment (Rule 9, AC-AR-13a).
## On involuntary loss (theft/destruction), clears dangling equip references and inflicts [code]natal_break_heart_demon[/code]
## when [param item_id] is the attuned Natal Treasure.
static func handle_natal_item_removed(gd: GameData, c: Character, item_id: String, involuntary: bool = false) -> Dictionary:
	if c == null or item_id == "":
		return {"broken": false, "previous_item_id": "", "previous_seasons": 0, "heart_demon_added": 0.0}
	if involuntary:
		c.equipped.erase(item_id)
		c.equip_slots.erase(item_id)
	if c.natal_item_id != item_id:
		return {"broken": false, "previous_item_id": "", "previous_seasons": 0, "heart_demon_added": 0.0}
	return break_natal_bond(gd, c, involuntary)


## Executes out-of-combat S0 Step 9b Natal Treasure nourishment tick for [param c] (Rule 9, AC-AR-13a, W4).
## Called strictly from [method GameSession._pass_season] Step 9b (and directly in unit tests).
## - Skips the attunement season when [member Character.natal_attuned_this_season] is set (zero off-by-one).
## - Pauses ([code]natal_paused = true[/code]) and freezes [code]natal_seasons[/code] when [method EquipSlots.assign]
##   leaves the Natal Treasure unslotted (e.g. negative [code]artifact_slots[/code] driving [code]extra_limit == 0[/code]).
## - Resumes automatically when a slot re-opens and ticks [code]+2[/code] with Capability #3 or [code]+1[/code] without.
## - Severs with [code]+natal_break_heart_demon[/code] if the attuned item was destroyed or lost from WorldDB.
static func step_natal_nourishment(gd: GameData, db: WorldDB, c: Character, sheet: StatSheet = null) -> Dictionary:
	if gd == null or db == null or c == null:
		return {"ticked": false, "status": "none", "delta": 0, "natal_seasons": 0, "natal_paused": false, "heart_demon_added": 0.0}
	if c.natal_item_id == "":
		c.natal_attuned_this_season = false
		c.natal_paused = false
		return {"ticked": false, "status": "none", "delta": 0, "natal_seasons": 0, "natal_paused": false, "heart_demon_added": 0.0}
	if c.natal_attuned_this_season:
		c.natal_attuned_this_season = false
		return {
			"ticked": false,
			"status": "attuned_this_season",
			"delta": 0,
			"natal_seasons": c.natal_seasons,
			"natal_paused": c.natal_paused,
			"heart_demon_added": 0.0,
		}
	var item: Dictionary = db.get_record("items", c.natal_item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id:
		var brk: Dictionary = handle_natal_item_removed(gd, c, c.natal_item_id, true)
		return {
			"ticked": false,
			"status": "severed",
			"delta": 0,
			"natal_seasons": 0,
			"natal_paused": false,
			"heart_demon_added": float(brk.heart_demon_added),
		}
	if not c.equipped.has(c.natal_item_id):
		break_natal_bond(gd, c, false)
		return {
			"ticked": false,
			"status": "unequipped",
			"delta": 0,
			"natal_seasons": 0,
			"natal_paused": false,
			"heart_demon_added": 0.0,
		}
	var sh: StatSheet = sheet if sheet != null else StatSheet.build_combat(c, gd, db, null)
	var slots: Dictionary = EquipSlots.assign(c, gd, db, sh)
	if not (slots.slot_of as Dictionary).has(c.natal_item_id) or (slots.unslotted as Array).has(c.natal_item_id):
		c.natal_paused = true
		return {
			"ticked": false,
			"status": "paused",
			"delta": 0,
			"natal_seasons": c.natal_seasons,
			"natal_paused": true,
			"heart_demon_added": 0.0,
		}
	var was_paused: bool = c.natal_paused
	c.natal_paused = false
	var delta: int = 2 if c.has_capability(3) else 1
	c.natal_seasons += delta
	return {
		"ticked": true,
		"status": "resumed" if was_paused else "active",
		"delta": delta,
		"natal_seasons": c.natal_seasons,
		"natal_paused": false,
		"heart_demon_added": 0.0,
	}
