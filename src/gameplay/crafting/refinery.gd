class_name Refinery
extends RefCounted
## Artifact Refining (Luyện Chế Pháp Bảo / Khí Đạo): F1 failure-divider success odds,
## F2 asymptotic Fire + Earth-Fire Furnace fuel cuts, Unbound vs. Personal Soul-Imprint fuel,
## F3 universal grade_cap / heat / forge_scarred clamp / Khí vận crit, F4 material-driven affix
## weight bias & variant convergence, Rule 4 Cave Abode furnace pre-guards, Rule 6 repeatable
## blueprints & Bind-on-Forge Named-Item Forging, decoupled rarity >= 1 catalyst validation,
## decoupled pre-flight refusal gates (4a)-(4g), and two-stage minimal-overshoot knapsack auto-fill.
##
## Spec: design/gdd/artifact-refining.md (Rules 2-6, 10-11, Formulas F1-F4, F8).
## Data: crafting_refining.json (schema_version 2), items_artifacts.json, items_named.json,
## items_materials.json, map_resources.json, map_works.json.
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
const FOCUS_TIME_REQUIRED := 0.50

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
	var rs_total: float = (
		float(opts["refining_success_total"])
		if opts.has("refining_success_total")
		else (rs_sheet + float(maxi(0, furn_lv)) * float(cfg.furnace_success_per_level))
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

## Computes raw Fire purity + home Earth-Fire Furnace fuel cut input [code]fuel_cut_raw[/code] (F2).
func fuel_cut_raw(hoa_purity: float, furn_lv: int) -> float:
	var cfg: Dictionary = config()
	var safe_hoa: float = 0.0 if is_nan(hoa_purity) else maxf(0.0, hoa_purity)
	return safe_hoa * float(cfg.hoa_fuel_cut_per_purity) + float(maxi(0, furn_lv)) * float(cfg.furnace_fuel_cut_per_level)


## Computes F2 asymptotic fuel cut strictly below [code]fuel_cut_asym[/code] (0.40).
func fuel_cut(hoa_purity: float, furn_lv: int) -> float:
	var cfg: Dictionary = config()
	var raw: float = fuel_cut_raw(hoa_purity, furn_lv)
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


## Computes F3 continuous grade heat [code]s >= 1.0[/code] for Custom Forging.
func grade_heat(tier: int, rho: float, avg_rarity: float, refine_grade_chance: float = 0.0, furn_lv: int = 0) -> float:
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
	forge_scarred: bool = false
) -> int:
	var cfg: Dictionary = config()
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var cap: int = grade_cap(tier, skill_lv, avg_rarity, refine_grade_chance)
	var heat_s: float = grade_heat(tier, rho, avg_rarity, refine_grade_chance, furn_lv)
	var ex: Dictionary = expected_grade_mults(cap, heat_s, forge_scarred)
	var fc: float = fuel_cut(hoa_purity, furn_lv)
	if bound:
		return ceil_pos(base_val * t_scale * float(ex.e_power_pre_crit) * float(cfg.personal_fuel_rate) * (1.0 - fc))
	return ceil_pos(base_val * t_scale * float(ex.e_mult_pre_crit) * float(cfg.base_fuel_rate) * (1.0 - fc))


## Pure F2 Named-Item Forging fuel evaluator from explicit inputs (Bind-on-Forge, power_mult scaled).
func named_fuel_from_inputs(base_id: String, tier: int, grade: int, hoa_purity: float, furn_lv: int) -> int:
	var cfg: Dictionary = config()
	var base: Dictionary = _gd.artifact_base(base_id)
	var base_val: float = float(base.get("base_value", 0))
	var t_scale: float = float(_gd.artifact_tier(tier).get("value_scale", 1.0))
	var g_pow: float = float(_gd.artifact_grade(grade).get("power_mult", 1.0))
	var fc: float = fuel_cut(hoa_purity, furn_lv)
	return ceil_pos(base_val * t_scale * g_pow * float(cfg.named_fuel_mult) * (1.0 - fc))


## Computes F2 linh thạch fuel for one refining attempt.
## Supports both legacy 2-arg preview calls [code]fuel_cost(base_id, tier)[/code] and full character-aware calls.
## Optional [param opts]: [code]{op, bound, grade, rho, avg_rarity, furnace_level_eff, refine_grade_chance, forge_scarred}[/code].
func fuel_cost(base_id: String, tier: int, c: Character = null, sheet: StatSheet = null, opts: Dictionary = {}) -> int:
	var cfg: Dictionary = config()
	var t: int = clampi(tier, 0, cfg.min_rarity.size() - 1)
	var op: String = str(opts.get("op", OP_CUSTOM))
	var furn_lv: int = int(opts["furnace_level_eff"]) if opts.has("furnace_level_eff") else (furnace_level_eff(_gd, _db, c) if c != null else 0)
	var hoa: float = c.linh_can.purity("hoa") if c != null else 0.0

	if op == OP_NAMED:
		var g: int = int(opts.get("grade", 1))
		return named_fuel_from_inputs(base_id, t, g, hoa, furn_lv)

	var bound: bool = bool(opts.get("bound", false))
	var skill_lv: int = c.skill_level(skill()) if c != null else int(cfg.min_level[t])
	var avg_r: float = float(opts.get("avg_rarity", float(cfg.min_rarity[t])))
	var rho: float = float(opts.get("rho", 1.0))
	var rgc: float = float(opts["refine_grade_chance"]) if opts.has("refine_grade_chance") else (sheet.total("refine_grade_chance") if sheet != null else 0.0)
	var scarred: bool = bool(opts["forge_scarred"]) if opts.has("forge_scarred") else (has_forge_scarred(c) if c != null else false)
	return custom_fuel_from_inputs(base_id, t, bound, skill_lv, avg_r, rho, hoa, furn_lv, rgc, scarred)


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

	# Group qualifying stacks by template_id
	var by_tpl: Dictionary = {}
	var total_avail: int = 0
	for raw in _db.items_of(c.id):
		var it: Dictionary = raw
		if str(it.get("kind", "")) != "material":
			continue
		var tpl: String = str(it.get("template", ""))
		if tpl == "" or tpl == FORBIDDEN_MATERIAL_ID:
			continue
		var qty: int = int(it.get("qty", 1))
		if qty <= 0:
			continue
		var mdef: Dictionary = _gd.material(tpl)
		if mdef.is_empty():
			continue
		var r: int = int(mdef.get("rarity", 0))
		if r < min_r:
			continue
		var val: int = maxi(1, int(mdef.get("base_value", 1)))
		total_avail += qty * val
		if not by_tpl.has(tpl):
			by_tpl[tpl] = {
				"template": tpl,
				"rarity": r,
				"base_value": val,
				"total_qty": qty,
				"stacks": [it],
			}
		else:
			var grp: Dictionary = by_tpl[tpl]
			grp["total_qty"] = int(grp["total_qty"]) + qty
			(grp["stacks"] as Array).append(it)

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
	var heat_s: float = grade_heat(tier, float(mat_check.rho), float(mat_check.avg_rarity), rgc, furn_lv)
	var probs: PackedFloat64Array = grade_probs_pre_crit(cap, heat_s, scarred)
	var p_crit: float = crit_chance(c, sheet, opts) if op == OP_CUSTOM else 0.0
	var origin_mkt: String = origin_market_of_structural(c, mat_check.units, min_r, str(opts.get("current_market", "")))

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"fuel": fuel,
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
	c.linh_thach -= fuel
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
	c.linh_thach -= fuel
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
