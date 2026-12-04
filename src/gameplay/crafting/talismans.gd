class_name Talismans
extends RefCounted
## Talismans (Phù Lục / Phù Đạo): slip crafting engine implementing F1 failure-divider
## success odds with Soul Strength, Water ink-flow affinity, matching-element/variant purity,
## effective home Spirit-Brush Altar (CaveAbode.eff_level), and home-vs-sect facility
## non-stacking; F2 asymptotic spirit-stone ink with mixed penalty + discount, decoupled
## structural-substrate (V_struct) vs. elemental-catalyst (V_cat) validation, and deterministic
## smart-default picker; F4 dampened keep rolls and universal multi-stack deduction order;
## F6 mastery XP (xp_override, round_half_up, L9 cap), atomic MoneyLedger Formula H
## (`burn_craft`) conservation, Trade Goods Formula I `origin_market` inheritance, and
## 0-season `talisman_pattern` learning.
##
## Spec: design/gdd/talismans.md (#18, Core Rules 2-4, 6-8; Formulas F1, F2, F4, F6;
## Edge Cases; AC-TL-01..05, AC-TL-14a, AC-TL-14b, AC-TL-17).
## Data: assets/data/crafting_talismans.json (schema_version 2), map_works.json,
## items_materials.json, items_herbs.json, province_buildings.json.
##
## Usage:
## [codeblock]
## var t := Talismans.new(gd, db, items)
## var pv: Dictionary = t.preview_draw(c, sheet, "hoa_cau", 1)
## var r: Dictionary = t.draw(c, sheet, rng, "hoa_cau", 1)
## var lr: Dictionary = t.learn_pattern(c, pattern_item_id, {"codex": codex, "year": year})
## [/codeblock]

const CONFIG_FILE := "crafting_talismans"
const ALTAR_WORK_ID := "talisman_altar"
const ALTAR_KEY := "w:talisman_altar"
const HALL_KIND := "talisman_hall"
const FORBIDDEN_MATERIAL_ID := "linh_thach_khoang"
const FOCUS_TIME_REQUIRED := 0.50
const RESERVED_REASON_SEALING := "talisman_sealing"
const _EXCLUDED_ART_SOURCES := [
	"basic", "talisman", "artifact", "item", "common_arts", "formation",
	"companion", "beast", "insect", "ward", "heal", "escape",
]
const _EXCLUDED_ART_TAGS := [
	"basic", "talisman", "artifact", "formation", "companion",
	"escape", "heal", "ward", "suite",
]
const _SELF_SACRIFICE_ACTIONS := [
	"self_hit", "self_damage", "pay_hp", "hp_cost", "sacrifice",
	"self_sacrifice", "life_cost", "burn_lifespan",
]
const _CANONICAL_HV_ELEMENTS := [
	"kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am",
]
const _ENG_TO_HV_FALLBACK := {
	"fire": "hoa", "water": "thuy", "earth": "tho", "metal": "kim", "wood": "moc",
	"ice": "bang", "thunder": "loi", "lightning": "loi", "wind": "phong",
	"light": "quang", "dark": "am",
}

var _gd: GameData
var _db: WorldDB
var _items: ItemFactory


func _init(gd: GameData, db: WorldDB, items: ItemFactory) -> void:
	_gd = gd
	_db = db
	_items = items


## Returns `crafting_talismans.json` content from frozen [GameData].
func config() -> Dictionary:
	return _gd.file(CONFIG_FILE)


## Returns the Way of Talismans skill key (`phu_luc`).
func skill() -> String:
	return str(config().get("skill", "phu_luc"))


## Returns the talisman template definition by [param talisman_id], or `{}`.
func def(talisman_id: String) -> Dictionary:
	return Talismans.def_of(_gd, talisman_id)


## Returns the talisman template definition by [param talisman_id] from [param gd], or `{}`.
static func def_of(gd: GameData, talisman_id: String) -> Dictionary:
	if gd == null or talisman_id == "":
		return {}
	for t in gd.file(CONFIG_FILE).get("talismans", []):
		if str(t.get("id", "")) == talisman_id:
			return t
	return {}


## Deterministic half-up integer rounding (`floor(x + 0.5)`).
static func round_half_up(x: float) -> int:
	return int(floor(x + 0.5))


## IEEE-754 epsilon-safe ceiling (minimum 1) used by F2 ink calculations.
static func ceil_pos(x: float) -> int:
	if is_nan(x) or x <= 0.0:
		return 1
	return maxi(1, int(ceil(x - 1e-6)))


## Resolves the effective tier (`0..max_tier`) for template [param d] given requested [param tier].
## Fixed-tier templates always return their authored `fixed_tier`; scaled templates default to `0`
## when [param tier] < 0.
static func resolve_tier(d: Dictionary, tier: int = -1, max_tier: int = -1) -> int:
	if str(d.get("tier_mode", "scaled")) == "fixed" and d.get("fixed_tier", null) != null:
		var ft: int = int(d.fixed_tier)
		return clampi(ft, 0, max_tier) if max_tier >= 0 else maxi(0, ft)
	if tier < 0:
		return 0
	return clampi(tier, 0, max_tier) if max_tier >= 0 else maxi(0, tier)


## Unit base value of template [param d] at [param tier] (F2).
static func unit_value_of(gd: GameData, d: Dictionary, tier: int = -1) -> int:
	if d.is_empty():
		return 1
	var bv: float = float(d.get("base_value", 1))
	if str(d.get("tier_mode", "scaled")) == "fixed":
		return maxi(1, round_half_up(bv))
	var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else -1
	var eff_tier: int = resolve_tier(d, tier, max_r)
	var scales: Array = gd.file(CONFIG_FILE).get("talisman_value_scale", [1, 6, 35, 200, 1200])
	var idx: int = clampi(eff_tier, 0, maxi(0, scales.size() - 1))
	var sc: float = float(scales[idx]) if not scales.is_empty() else 1.0
	return maxi(1, round_half_up(bv * sc))


## Effective F1 difficulty `diff_eff` for template [param d] (or Phù Bảo when [param is_phu_bao] is true).
static func effective_difficulty(gd: GameData, d: Dictionary, tier: int = -1, is_phu_bao: bool = false) -> float:
	var cfg: Dictionary = gd.file(CONFIG_FILE)
	var step: float = float(cfg.get("tier_diff_step", 10))
	var max_r: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else -1
	if is_phu_bao:
		var pb: Dictionary = cfg.get("phu_bao", {})
		var raw_t: int = tier if tier >= 0 else int(pb.get("min_realm", 2))
		var eff_t: int = clampi(raw_t, 0, max_r) if max_r >= 0 else maxi(0, raw_t)
		return float(pb.get("base_difficulty", 55)) + step * float(eff_t) + float(pb.get("diff_offset", 15))
	var base_d: float = float(d.get("difficulty", 50))
	if str(d.get("tier_mode", "scaled")) == "scaled":
		return base_d + step * float(resolve_tier(d, tier, max_r))
	return base_d


# --- Facility, Root Affinity, & Trait Helpers -----------------------------------------------------

## Effective active home Spirit-Brush Altar (`talisman_altar`, Phù Án) level for [param c] (Rule 4, F1).
## Reads `max(0, CaveAbode.eff_level(gd, qi, c.id, "w:talisman_altar", level, 0))` when
## `at_home and not work.left` (`Active`, `Fading` while `level > 0`, and raise-in-progress `Building`
## at its existing level); returns `0` for initial L0->L1 `Building`, `Dormant`, `Left`, `Faded` to `0`,
## away-from-home, or negative stored level.
static func altar_level_eff(gd: GameData, db: WorldDB, c: Character) -> int:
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
	var ab: Variant = qi.get("abode", null)
	if ab is Dictionary and not (ab as Dictionary).is_empty():
		var abd: Dictionary = ab as Dictionary
		if str(abd.get("owner", "")) == c.id and str(abd.get("state", "open")) in ["left", "ruin"]:
			if not Dictionary(qi.get("residences", {})).has(c.id):
				return 0
	var mine: Variant = qi.get("layer1", {}).get(c.id, {})
	if not (mine is Dictionary):
		return 0
	var entry: Variant = (mine as Dictionary).get(ALTAR_WORK_ID, {})
	if not (entry is Dictionary) or (entry as Dictionary).is_empty():
		return 0
	var ed: Dictionary = entry as Dictionary
	if bool(ed.get("left", false)):
		return 0
	var level: int = int(ed.get("level", 0))
	if level <= 0:
		return 0
	return maxi(0, CaveAbode.eff_level(gd, qi, c.id, ALTAR_KEY, level, 0))


## Returns the seat `talisman_success` bonus already present on [param sheet] from a sect seat's
## `talisman_hall` (Rule 4 non-stacking).
static func seat_hall_talisman_success(gd: GameData, db: WorldDB, c: Character, sheet: StatSheet) -> float:
	if sheet != null and not sheet.is_numeric_mode():
		var from_sheet: float = 0.0
		for src_rec in sheet.sources("talisman_success"):
			if str(src_rec.get("source", "")).begins_with("Sect hall:"):
				from_sheet += float(src_rec.get("value", 0.0))
		if from_sheet > 0.0:
			return from_sheet
	if gd == null or db == null or c == null or c.sect_id == "" or not db.has_record("sects", c.sect_id):
		return 0.0
	var s: Dictionary = db.get_record("sects", c.sect_id)
	if c.location_id != str(s.get("hq_place_id", "")):
		return 0.0
	var halls: Dictionary = s.get("halls", {})
	var total_hall: float = 0.0
	for k in halls:
		var kd: Dictionary = ProvinceBuildings.kind(gd, str(k))
		var per: float = float(kd.get("seat_stats", {}).get("talisman_success", 0.0))
		if per > 0.0:
			total_hall += per * float(halls[k])
	return total_hall


## Constituent base elements for a variant element (union of `variant_parents` and `requires`).
static func variant_constituents(gd: GameData, element: String) -> Array[String]:
	var out: Array[String] = []
	if gd == null or element == "":
		return out
	var vp: Array = gd.attributes().get("linh_can", {}).get("variant_parents", {}).get(element, [])
	for e in vp:
		var es: String = str(e)
		if es != "" and not out.has(es):
			out.append(es)
	var vdef: Dictionary = gd.variant(element)
	if not vdef.is_empty():
		for e in vdef.get("requires", []):
			var es: String = str(e)
			if es != "" and not out.has(es):
				out.append(es)
	return out


## Matching-element purity `Elem_match` for [param element] (Rule 3, F1).
## Returns `0.0` for elementless designs; returns `max(0.0, purity(element))` for base elements;
## returns `max(0.0, purity(element), purity(constituent_1), ...)` for variant elements.
static func element_match_purity(gd: GameData, c: Character, element: String) -> float:
	if element == "" or c == null or c.linh_can == null:
		return 0.0
	var best: float = maxf(0.0, c.linh_can.purity(element))
	for base_e in variant_constituents(gd, element):
		best = maxf(best, c.linh_can.purity(base_e))
	return best


## True if an input item carrying [param item_elements] satisfies [param target_element]
## (exact match or constituent base element of a variant element).
static func input_matches_element(gd: GameData, item_elements: Array, target_element: String) -> bool:
	if target_element == "":
		return true
	var accepted: Array[String] = [target_element]
	for base_e in variant_constituents(gd, target_element):
		if not accepted.has(base_e):
			accepted.append(base_e)
	for raw_e in item_elements:
		var es: String = str(raw_e)
		if es != "" and accepted.has(es):
			return true
	return false


## True when [param c] holds the `craft:talismans` lifestyle edge (`calligrapher` / Thư Gia).
func has_calligrapher(c: Character) -> bool:
	if c == null or c.npc_traits.is_empty():
		return false
	if not _gd.registry.has_file(NpcTraits.FILE):
		return false
	return NpcTraits.opened_hooks(_gd, {"npc_traits": c.npc_traits}).has("craft:talismans")


# --- F1: Drawing & Sealing Success Breakdown ------------------------------------------------------

## Pure F1 success-chance evaluator from explicit numeric inputs, returning a structured [Breakdown]
## in percentage points (`min_success * 100 .. max_success * 100`, i.e. `5.0..95.0`).
## Floors negative root terms and negative `talisman_success_total` cleanly with zero NaN/div-by-0.
func success_chance_from_inputs(
	diff_eff: float,
	skill_lv: int,
	than_hon: float,
	thuy: float,
	elem_match: float,
	talisman_success_total: float
) -> Breakdown:
	var cfg: Dictionary = config()
	var b := Breakdown.new("Phù lục success %")
	var safe_diff: float = 0.0 if is_nan(diff_eff) else diff_eff
	var safe_lv: int = maxi(0, skill_lv)
	var safe_th: float = 0.0 if is_nan(than_hon) else than_hon
	var safe_thuy: float = 0.0 if is_nan(thuy) else maxf(0.0, thuy)
	var safe_elem: float = 0.0 if is_nan(elem_match) else maxf(0.0, elem_match)
	var safe_ts: float = 0.0 if is_nan(talisman_success_total) else maxf(0.0, talisman_success_total)

	var per_lv: float = float(cfg.get("skill_success_per_level", cfg.get("success_per_level", 6.0)))
	var th_neutral: float = float(cfg.get("than_hon_neutral", 50.0))
	var th_per_pt: float = float(cfg.get("than_hon_per_point", 0.2))
	var thuy_per_p: float = float(cfg.get("thuy_success_per_purity", 0.0008)) * 100.0
	var elem_per_p: float = float(cfg.get("elem_match_per_purity", 0.0015)) * 100.0

	b.base("difficulty", 100.0 - safe_diff)
	b.add("phu_dao_level", float(safe_lv) * per_lv)
	b.add("than_hon", (safe_th - th_neutral) * th_per_pt)
	if safe_thuy > 0.0:
		b.add("thuy_ink_affinity", safe_thuy * thuy_per_p)
	if safe_elem > 0.0:
		b.add("element_match", safe_elem * elem_per_p)

	var fail_raw_pp: float = maxf(0.0, 100.0 - b.total)
	if safe_ts > 0.0 and fail_raw_pp > 0.0:
		var divisor: float = 1.0 + safe_ts / 100.0
		var delta_pp: float = fail_raw_pp - fail_raw_pp / divisor
		b.add("talisman_success", delta_pp)

	var min_raw: float = float(cfg.get("min_success", 0.05))
	var max_raw: float = float(cfg.get("max_success", 0.95))
	var min_pct: float = min_raw * 100.0 if min_raw <= 1.0 else min_raw
	var max_pct: float = max_raw * 100.0 if max_raw <= 1.0 else max_raw
	b.clamp_to(min_pct, max_pct)
	return b


## Computes F1 talisman drawing (or Phù Bảo sealing) success chance in percentage points (`5.0..95.0`)
## as a structured [Breakdown]. Enforces CaveAbode `eff_level` and home-altar vs. sect-hall non-stacking.
## Optional [param opts]: `{is_phu_bao, diff_eff, element, sealed_element, thuy, elem_match, than_hon,
## skill_level, altar_level_eff, seat_hall_success, talisman_success_total}`.
func success_chance(
	c: Character,
	sheet: StatSheet,
	template_id: String,
	tier: int = -1,
	opts: Dictionary = {}
) -> Breakdown:
	var cfg: Dictionary = config()
	var d: Dictionary = def(template_id)
	var is_pb: bool = bool(opts.get("is_phu_bao", false))
	var diff_eff: float = (
		float(opts["diff_eff"])
		if opts.has("diff_eff")
		else effective_difficulty(_gd, d, tier, is_pb)
	)
	var elem: String = ""
	if opts.has("element"):
		elem = str(opts["element"])
	elif is_pb:
		elem = str(opts.get("sealed_element", ""))
	else:
		elem = str(d.get("element", ""))

	var skill_lv: int = int(opts["skill_level"]) if opts.has("skill_level") else (c.skill_level(skill()) if c != null else 0)
	var than_hon: float = (
		float(opts["than_hon"])
		if opts.has("than_hon")
		else (sheet.effective("than_hon", c) if (sheet != null and c != null) else (float(c.base_stat("than_hon")) if c != null else 50.0))
	)
	var thuy: float = (
		float(opts["thuy"])
		if opts.has("thuy")
		else (c.linh_can.purity("thuy") if (c != null and c.linh_can != null) else 0.0)
	)
	var elem_match: float = (
		float(opts["elem_match"])
		if opts.has("elem_match")
		else element_match_purity(_gd, c, elem)
	)

	var ts_total: float = 0.0
	if opts.has("talisman_success_total"):
		ts_total = float(opts["talisman_success_total"])
	else:
		var sheet_ts: float = sheet.total("talisman_success") if sheet != null else 0.0
		var altar_lv: int = maxi(0, int(opts["altar_level_eff"])) if opts.has("altar_level_eff") else altar_level_eff(_gd, _db, c)
		var altar_per_lv: float = float(cfg.get("altar_success_per_level", 4.0))
		var hall_already: float = (
			maxf(0.0, float(opts["seat_hall_success"]))
			if opts.has("seat_hall_success")
			else seat_hall_talisman_success(_gd, _db, c, sheet)
		)
		var altar_marginal: float = maxf(0.0, float(altar_lv) * altar_per_lv - hall_already)
		ts_total = sheet_ts + altar_marginal

	return success_chance_from_inputs(diff_eff, skill_lv, than_hon, thuy, elem_match, ts_total)


## Computes F1 success probability `p_draw` in `[0.05, 0.95]`.
func success_prob(
	c: Character,
	sheet: StatSheet,
	template_id: String,
	tier: int = -1,
	opts: Dictionary = {}
) -> float:
	return success_chance(c, sheet, template_id, tier, opts).total / 100.0


# --- F2: Asymptotic Spirit-Stone Ink, Altar Bonus Yield, & Fortune Crit ---------------------------

## Pure F2 ink-cost evaluator from explicit numeric inputs.
## Returns `{ink, base_ink, unit_value, yield_base, d_raw, discount, penalty_mult, ink_mult,
## altar_level_eff, thuy, talisman_ink_pct, breakdown}`.
func ink_cost_from_inputs(
	unit_val: int,
	yield_base: int,
	thuy: float,
	talisman_ink_pct: float,
	altar_lv_eff: int,
	d_raw_override: float = -1.0
) -> Dictionary:
	var cfg: Dictionary = config()
	var ink_frac: float = float(cfg.get("ink_frac", 0.625))
	var max_cut: float = float(cfg.get("max_ink_cut", 0.50))
	var thuy_k: float = float(cfg.get("thuy_ink_cut_per_purity", 0.0025))
	var altar_k: float = float(cfg.get("altar_ink_cut_per_level", 0.03))

	var safe_thuy: float = 0.0 if is_nan(thuy) else maxf(0.0, thuy)
	var safe_pct: float = 0.0 if is_nan(talisman_ink_pct) else talisman_ink_pct
	var safe_altar: int = maxi(0, altar_lv_eff)
	var d_raw: float = (
		maxf(0.0, d_raw_override)
		if d_raw_override >= 0.0
		else (safe_thuy * thuy_k + maxf(0.0, -safe_pct / 100.0) + float(safe_altar) * altar_k)
	)
	var discount: float = 0.0 if (d_raw <= 0.0 or max_cut <= 0.0) else (max_cut * d_raw / (d_raw + max_cut))
	var penalty_mult: float = 1.0 + maxf(0.0, safe_pct / 100.0)
	var ink_mult: float = (1.0 - discount) * penalty_mult
	var base_ink: float = ink_frac * float(maxi(1, unit_val)) * float(maxi(1, yield_base))
	var ink_val: int = ceil_pos(base_ink * ink_mult)

	var b := Breakdown.new("Spirit-stone ink (LT)")
	b.base("base_ink", base_ink)
	if discount > 0.0:
		b.mul("asymptotic_discount", 1.0 - discount)
	if penalty_mult > 1.0:
		b.mul("ink_penalty", penalty_mult)

	return {
		"ink": ink_val,
		"base_ink": base_ink,
		"unit_value": maxi(1, unit_val),
		"yield_base": maxi(1, yield_base),
		"d_raw": d_raw,
		"discount": discount,
		"penalty_mult": penalty_mult,
		"ink_mult": ink_mult,
		"altar_level_eff": safe_altar,
		"thuy": safe_thuy,
		"talisman_ink_pct": safe_pct,
		"breakdown": b,
	}


## Computes F2 spirit-stone ink cost and itemized [Breakdown] for [param template_id] at [param tier].
## Optional [param opts]: `{thuy, talisman_ink_pct, altar_level_eff, d_raw}`.
func ink_cost(
	c: Character,
	sheet: StatSheet,
	template_id: String,
	tier: int = -1,
	opts: Dictionary = {}
) -> Dictionary:
	var d: Dictionary = def(template_id)
	var uv: int = unit_value_of(_gd, d, tier)
	var yb: int = maxi(1, int(d.get("yield_base", d.get("yield", 1))))
	var thuy: float = (
		float(opts["thuy"])
		if opts.has("thuy")
		else (c.linh_can.purity("thuy") if (c != null and c.linh_can != null) else 0.0)
	)
	var ink_pct: float = (
		float(opts["talisman_ink_pct"])
		if opts.has("talisman_ink_pct")
		else (sheet.total("talisman_ink_pct") if sheet != null else 0.0)
	)
	var altar_lv: int = (
		maxi(0, int(opts["altar_level_eff"]))
		if opts.has("altar_level_eff")
		else altar_level_eff(_gd, _db, c)
	)
	var d_raw_ov: float = float(opts["d_raw"]) if opts.has("d_raw") else -1.0
	return ink_cost_from_inputs(uv, yb, thuy, ink_pct, altar_lv, d_raw_ov)


## Convenience integer ink readout for [param talisman_id] (preserving 1-argument compatibility).
func ink(
	talisman_id: String,
	tier: int = -1,
	c: Character = null,
	sheet: StatSheet = null,
	opts: Dictionary = {}
) -> int:
	return int(ink_cost(c, sheet, talisman_id, tier, opts).ink)


## F2 dampened Spirit-Brush Altar bonus-yield chance `altar_level_eff / (altar_level_eff + altar_yield_k)`.
func altar_bonus_chance(altar_lv_eff: int) -> float:
	var lv: float = float(maxi(0, altar_lv_eff))
	if lv <= 0.0:
		return 0.0
	var k: float = maxf(1e-6, float(config().get("altar_yield_k", 10.0)))
	return lv / (lv + k)


## F2 Fortune (Khí vận) crit bonus-yield chance `clamp(khi_van * crit_per_khi_van, 0.0, crit_cap)`.
func crit_bonus_chance(khi_van: float) -> float:
	if is_nan(khi_van) or khi_van <= 0.0:
		return 0.0
	var cfg: Dictionary = config()
	return clampf(khi_van * float(cfg.get("crit_per_khi_van", 0.0015)), 0.0, float(cfg.get("crit_cap", 0.50)))


# --- Trade Goods Formula I: Inherited origin_market -----------------------------------------------

## Computes Trade Goods Formula I `origin_market` (`trade-goods.md:546-548` verbatim) over ALL
## consumed inputs as held (structural materials plus catalyst, including held herb potency):
## `argmax_i (V_i * q_i)`. Tie rules:
## 1. tied inputs sharing one non-empty `origin_market` -> that origin;
## 2. differing origins or any untagged tied input -> crafter's current market;
## 3. marketless region -> lexicographically smallest non-empty `origin_market` among tied inputs.
func origin_market_of_inputs(
	c: Character,
	mat_units: Array,
	cat_unit: Dictionary = {},
	current_market_override: String = ""
) -> String:
	var entries: Array = []
	for raw in mat_units:
		if not (raw is Dictionary):
			continue
		var entry: Dictionary = raw
		var iid: String = str(entry.get("id", ""))
		var take: int = int(entry.get("take", entry.get("qty", 0)))
		if iid == "" or take <= 0:
			continue
		var it: Dictionary = _db.get_record("items", iid) if _db != null else {}
		if it.is_empty():
			continue
		var unit_v: int = _input_unit_value(it)
		entries.append({
			"val": take * unit_v,
			"origin": str(it.get("origin_market", "")),
		})
	if not cat_unit.is_empty():
		var cid: String = str(cat_unit.get("id", ""))
		var ctake: int = int(cat_unit.get("take", cat_unit.get("qty", 1)))
		if cid != "" and ctake > 0:
			var cit: Dictionary = _db.get_record("items", cid) if _db != null else {}
			if not cit.is_empty():
				entries.append({
					"val": ctake * _input_unit_value(cit),
					"origin": str(cit.get("origin_market", "")),
				})

	if entries.is_empty():
		return _current_market_id(c, current_market_override)

	var max_val: int = 0
	for e in entries:
		if int(e.val) > max_val:
			max_val = int(e.val)
	if max_val <= 0:
		return _current_market_id(c, current_market_override)

	var tied_origins: Array[String] = []
	var has_untagged: bool = false
	for e in entries:
		if int(e.val) != max_val:
			continue
		var om: String = str(e.origin)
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


func _input_unit_value(it: Dictionary) -> int:
	var kind: String = str(it.get("kind", ""))
	if kind == "herb":
		return _items.herb_value(it) if _items != null else maxi(1, int(it.get("value", 1)))
	var mdef: Dictionary = _gd.material(str(it.get("template", "")))
	if not mdef.is_empty():
		return maxi(1, int(mdef.get("base_value", 1)))
	return maxi(1, int(it.get("value", 1)))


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


# --- Decoupled Substrate / Catalyst Validation & Smart-Default Picker -----------------------------

func _material_meta(it: Dictionary) -> Dictionary:
	var tpl: String = str(it.get("template", ""))
	var mdef: Dictionary = _gd.material(tpl)
	var r: int = int(mdef.get("rarity", it.get("rarity", 1))) if not mdef.is_empty() else int(it.get("rarity", 0))
	var bv: int = maxi(1, int(mdef.get("base_value", it.get("value", 1)))) if not mdef.is_empty() else maxi(1, int(it.get("value", 1)))
	var el: String = str(mdef.get("element", it.get("element", ""))) if not mdef.is_empty() else str(it.get("element", ""))
	return {"template": tpl, "rarity": r, "base_value": bv, "element": el, "known": not mdef.is_empty()}


func _herb_elements_of(it: Dictionary) -> Array:
	var hdef: Dictionary = _gd.herb(str(it.get("template", "")))
	if not hdef.is_empty():
		return ItemFactory.herb_elements(hdef)
	return ItemFactory.herb_elements(it)


## Normalizes `material_specs` (Array of `{id, qty/take}` dicts OR Array of String item IDs) into
## `[{id, take}]` preserving explicit submission errors.
static func _normalize_spec_list(raw: Variant) -> Dictionary:
	if raw == null:
		return {"ok": true, "entries": []}
	if not (raw is Array):
		return {"ok": false, "code": "invalid_material", "reason": "materials must be an Array"}
	var out: Array = []
	for item in raw as Array:
		if item is String:
			var sid: String = str(item)
			if sid == "":
				return {"ok": false, "code": "invalid_material", "reason": "material item id is empty"}
			out.append({"id": sid, "take": 1})
		elif item is Dictionary:
			var d: Dictionary = item as Dictionary
			var iid: String = str(d.get("id", d.get("item_id", "")))
			var take: int = int(d.get("take", d.get("qty", 1)))
			if iid == "":
				return {"ok": false, "code": "invalid_material", "reason": "material entry missing item id"}
			if take <= 0:
				return {"ok": false, "code": "invalid_qty", "reason": "material quantity must be positive (got %d for '%s')" % [take, iid]}
			out.append({"id": iid, "take": take})
		else:
			return {"ok": false, "code": "invalid_material", "reason": "unsupported material entry type"}
	return {"ok": true, "entries": out}


## Normalizes `catalyst_spec` (null / "" / String / `{id, qty/take}` / Array) into `[{id, take}]`.
static func _normalize_catalyst(raw: Variant) -> Dictionary:
	if raw == null:
		return {"ok": true, "entries": []}
	if raw is String:
		var sid: String = str(raw)
		return {"ok": true, "entries": [] if sid == "" else [{"id": sid, "take": 1}]}
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		if d.is_empty():
			return {"ok": true, "entries": []}
		var iid: String = str(d.get("id", d.get("item_id", "")))
		var take: int = int(d.get("take", d.get("qty", 1)))
		if iid == "":
			return {"ok": false, "code": "invalid_catalyst", "reason": "catalyst entry missing item id"}
		if take <= 0:
			return {"ok": false, "code": "invalid_catalyst", "reason": "catalyst quantity must be positive"}
		return {"ok": true, "entries": [{"id": iid, "take": take}]}
	if raw is Array:
		return _normalize_spec_list(raw)
	return {"ok": false, "code": "invalid_catalyst", "reason": "unsupported catalyst entry type"}


## Validates explicit substrate [param material_specs] and optional [param catalyst_spec] against
## Rule 6 decoupled structural mass (`V_struct >= V_mat_talisman[tier]` counting strictly
## `kind == "material"` with `rarity >= min_rarity[tier]`, excluding `linh_thach_khoang`, `bound`,
## and `reserved`), catalyst cardinality (`<= 1`), and elemental satisfaction.
## Pure (zero WorldDB writes, zero RNG draws).
func validate_inputs(
	c: Character,
	template_id: String,
	tier: int = -1,
	material_specs: Variant = [],
	catalyst_spec: Variant = null,
	opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var d: Dictionary = def(template_id)
	var max_r_v: int = maxi(0, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else -1
	var eff_tier: int = resolve_tier(d, tier, max_r_v)
	var v_mats: Array = cfg.get("V_mat_talisman", [10, 55, 300, 1600, 9000])
	var min_rs: Array = cfg.get("min_rarity", [1, 2, 3, 4, 4])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else int(v_mats[clampi(eff_tier, 0, v_mats.size() - 1)])
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])
	var elem: String = str(opts["element"]) if opts.has("element") else str(d.get("element", ""))

	var norm_m: Dictionary = _normalize_spec_list(material_specs)
	if not bool(norm_m.ok):
		return {"ok": false, "code": norm_m.code, "reason": norm_m.reason, "v_struct": 0, "v_req": v_req, "v_cat": 0}
	var norm_c: Dictionary = _normalize_catalyst(catalyst_spec)
	if not bool(norm_c.ok):
		return {"ok": false, "code": norm_c.code, "reason": norm_c.reason, "v_struct": 0, "v_req": v_req, "v_cat": 0}

	var taken_by_id: Dictionary = {}
	var mat_units: Array = []
	var v_struct: int = 0
	var elem_satisfied: bool = (elem == "")

	for entry in norm_m.entries:
		var iid: String = str(entry.id)
		var take: int = int(entry.take)
		var it: Dictionary = _db.get_record("items", iid) if _db != null else {}
		if it.is_empty() or c == null or str(it.get("owner_id", "")) != c.id:
			return {"ok": false, "code": "invalid_material", "reason": "material '%s' is not owned by crafter" % iid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if bool(it.get("bound", false)):
			return {"ok": false, "code": "bound_item", "reason": "bound item '%s' cannot be used as crafting material" % iid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if bool(it.get("reserved", false)):
			return {"ok": false, "code": "reserved_item", "reason": "reserved item '%s' cannot be used as crafting material" % iid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		var kind: String = str(it.get("kind", ""))
		if kind == "herb":
			return {"ok": false, "code": "herb_in_substrate", "reason": "spirit herbs never count toward structural substrate value V_struct", "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if kind != "material":
			return {"ok": false, "code": "invalid_material", "reason": "item '%s' is not a material" % iid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		var meta: Dictionary = _material_meta(it)
		if str(meta.template) == FORBIDDEN_MATERIAL_ID:
			return {"ok": false, "code": "forbidden_material", "reason": "linh_thach_khoang cannot be used for talisman crafting", "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if not bool(meta.known):
			return {"ok": false, "code": "unknown_material", "reason": "unknown material template '%s'" % str(meta.template), "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if int(meta.rarity) < min_r:
			return {"ok": false, "code": "low_rarity_material", "reason": "structural materials require rarity >= %d (got rarity %d); below-min_rarity items never count toward V_struct" % [min_r, int(meta.rarity)], "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		var stack_qty: int = int(it.get("qty", 1))
		var accum: int = int(taken_by_id.get(iid, 0)) + take
		if accum > stack_qty:
			return {"ok": false, "code": "qty_exceeds_stack", "reason": "requested %d of '%s' exceeds stack quantity %d" % [accum, iid, stack_qty], "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		taken_by_id[iid] = accum
		v_struct += take * int(meta.base_value)
		if not elem_satisfied and input_matches_element(_gd, [str(meta.element)], elem):
			elem_satisfied = true
		mat_units.append({
			"id": iid,
			"take": take,
			"template": str(meta.template),
			"rarity": int(meta.rarity),
			"base_value": int(meta.base_value),
			"element": str(meta.element),
			"origin_market": str(it.get("origin_market", "")),
		})

	# Validate catalyst (at most 1 unit total; never contributes to V_struct)
	var cat_total_qty: int = 0
	for ce in norm_c.entries:
		cat_total_qty += int(ce.take)
	if cat_total_qty > 1:
		return {"ok": false, "code": "too_many_catalysts", "reason": "at most 1 elemental catalyst unit may be submitted (got %d)" % cat_total_qty, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}

	var cat_unit: Dictionary = {}
	var v_cat: int = 0
	if cat_total_qty == 1:
		var ce: Dictionary = norm_c.entries[0]
		var cid: String = str(ce.id)
		var cit: Dictionary = _db.get_record("items", cid) if _db != null else {}
		if cit.is_empty() or c == null or str(cit.get("owner_id", "")) != c.id:
			return {"ok": false, "code": "invalid_catalyst", "reason": "catalyst '%s' is not owned by crafter" % cid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if bool(cit.get("bound", false)):
			return {"ok": false, "code": "bound_item", "reason": "bound item '%s' cannot be used as catalyst" % cid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		if bool(cit.get("reserved", false)):
			return {"ok": false, "code": "reserved_item", "reason": "reserved item '%s' cannot be used as catalyst" % cid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		var cstack_qty: int = int(cit.get("qty", 1))
		var caccum: int = int(taken_by_id.get(cid, 0)) + 1
		if caccum > cstack_qty:
			return {"ok": false, "code": "qty_exceeds_stack", "reason": "catalyst '%s' exceeds available stack quantity %d" % [cid, cstack_qty], "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
		taken_by_id[cid] = caccum

		if elem == "":
			return {"ok": false, "code": "unneeded_catalyst", "reason": "elementless talisman does not accept an elemental catalyst", "v_struct": v_struct, "v_req": v_req, "v_cat": 0}

		var ckind: String = str(cit.get("kind", ""))
		if ckind == "material":
			var cmeta: Dictionary = _material_meta(cit)
			if str(cmeta.template) == FORBIDDEN_MATERIAL_ID:
				return {"ok": false, "code": "forbidden_material", "reason": "linh_thach_khoang cannot be used as catalyst", "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
			if not bool(cmeta.known):
				return {"ok": false, "code": "unknown_material", "reason": "unknown catalyst material '%s'" % str(cmeta.template), "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
			if int(cmeta.rarity) < 1 or int(cmeta.rarity) >= min_r:
				return {"ok": false, "code": "invalid_catalyst", "reason": "material catalyst must have rarity in 1..%d (qualifying materials belong in structural substrate)" % (min_r - 1), "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
			if not input_matches_element(_gd, [str(cmeta.element)], elem):
				return {"ok": false, "code": "catalyst_element_mismatch", "reason": "catalyst '%s' does not match required element '%s'" % [str(cmeta.template), elem], "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
			v_cat = int(cmeta.base_value)
			elem_satisfied = true
			cat_unit = {
				"id": cid,
				"take": 1,
				"kind": "material",
				"template": str(cmeta.template),
				"rarity": int(cmeta.rarity),
				"value": v_cat,
				"origin_market": str(cit.get("origin_market", "")),
			}
		elif ckind == "herb":
			if int(cit.get("plot", -1)) >= 0:
				return {"ok": false, "code": "planted_herb", "reason": "planted herb '%s' cannot be used as catalyst" % cid, "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
			var hels: Array = _herb_elements_of(cit)
			if not input_matches_element(_gd, hels, elem):
				return {"ok": false, "code": "catalyst_element_mismatch", "reason": "herb catalyst '%s' does not match required element '%s'" % [str(cit.get("template", "")), elem], "v_struct": v_struct, "v_req": v_req, "v_cat": 0}
			v_cat = _input_unit_value(cit)
			elem_satisfied = true
			cat_unit = {
				"id": cid,
				"take": 1,
				"kind": "herb",
				"template": str(cit.get("template", "")),
				"age": float(cit.get("age", 0.0)),
				"value": v_cat,
				"origin_market": str(cit.get("origin_market", "")),
			}
		else:
			return {"ok": false, "code": "invalid_catalyst", "reason": "catalyst must be a below-min_rarity material or an unplanted spirit herb", "v_struct": v_struct, "v_req": v_req, "v_cat": 0}

	if v_struct < v_req:
		return {
			"ok": false,
			"code": "insufficient_materials",
			"reason": "needs %d more structural material value of rarity >= %d (have %d / %d; catalysts never count toward V_struct)" % [v_req - v_struct, min_r, v_struct, v_req],
			"v_struct": v_struct,
			"v_req": v_req,
			"v_cat": v_cat,
		}
	if not elem_satisfied:
		return {
			"ok": false,
			"code": "missing_catalyst",
			"reason": "requires a matching '%s' structural material or 1 elemental catalyst" % elem,
			"v_struct": v_struct,
			"v_req": v_req,
			"v_cat": v_cat,
		}

	var origin_mkt: String = origin_market_of_inputs(c, mat_units, cat_unit, str(opts.get("current_market", "")))
	var warnings: Array[String] = []
	if v_struct > v_req:
		warnings.append("surplus_no_change")
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"materials": mat_units,
		"catalyst": cat_unit,
		"v_struct": v_struct,
		"v_req": v_req,
		"v_cat": v_cat,
		"surplus": v_struct - v_req,
		"origin_market": origin_mkt,
		"warnings": warnings,
	}


## Deterministic smart-default material & catalyst picker (Rule 6, AC-TL-04).
## Step 1: fills `V_struct >= V_mat_talisman[tier]` from qualifying `rarity >= min_rarity[tier]`
## materials ordered `(rarity asc, is_element_match desc, base_value asc, origin_market asc, item_id asc)`
## minimizing overshoot within the lowest sufficient rarity band.
## Step 2 (when `element != ""` and no Step-1 substrate carries `element`):
## (a) below-`min_rarity[tier]` matching material ordered `(rarity asc, base_value asc, origin_market asc, item_id asc)`;
## (b) unplanted matching spirit herb ordered strictly `(herb_value asc, age asc, origin_market asc, item_id asc)`;
## (c) qualifying-substrate fallback: seeds 1 cheapest matching qualifying substrate ordered
## `(rarity asc, base_value asc, origin_market asc, item_id asc)` into `V_struct` and refills only
## remaining `max(0, V_req - fallback.base_value)` via Step 1.
## Pure (zero WorldDB writes, zero RNG draws).
func smart_pick_inputs(
	c: Character,
	template_id: String,
	tier: int = -1,
	opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var d: Dictionary = def(template_id)
	var max_r_v: int = maxi(0, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else -1
	var eff_tier: int = resolve_tier(d, tier, max_r_v)
	var v_mats: Array = cfg.get("V_mat_talisman", [10, 55, 300, 1600, 9000])
	var min_rs: Array = cfg.get("min_rarity", [1, 2, 3, 4, 4])
	var v_req: int = int(opts["v_req"]) if opts.has("v_req") else int(v_mats[clampi(eff_tier, 0, v_mats.size() - 1)])
	var min_r: int = int(opts["min_rarity"]) if opts.has("min_rarity") else int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])
	var elem: String = str(opts["element"]) if opts.has("element") else str(d.get("element", ""))

	if c == null or _db == null:
		return {"ok": false, "code": "insufficient_materials", "reason": "no inventory available", "materials": [], "catalyst": {}, "v_struct": 0, "v_req": v_req, "v_cat": 0}

	var qual_mats: Array = []
	var cat_mats: Array = []
	var cat_herbs: Array = []

	for it in _db.items_of(c.id):
		if bool(it.get("bound", false)) or bool(it.get("reserved", false)):
			continue
		var kind: String = str(it.get("kind", ""))
		if kind == "material":
			var meta: Dictionary = _material_meta(it)
			if not bool(meta.known) or str(meta.template) == FORBIDDEN_MATERIAL_ID:
				continue
			var qty: int = int(it.get("qty", 1))
			if qty <= 0:
				continue
			var matches: bool = elem != "" and input_matches_element(_gd, [str(meta.element)], elem)
			var row := {
				"id": str(it.get("id", "")),
				"template": str(meta.template),
				"rarity": int(meta.rarity),
				"base_value": int(meta.base_value),
				"element": str(meta.element),
				"is_match": 1 if matches else 0,
				"qty": qty,
				"origin_market": str(it.get("origin_market", "")),
			}
			if int(meta.rarity) >= min_r:
				qual_mats.append(row)
			elif int(meta.rarity) >= 1 and matches:
				cat_mats.append(row)
		elif kind == "herb" and elem != "":
			if int(it.get("plot", -1)) >= 0:
				continue
			if not input_matches_element(_gd, _herb_elements_of(it), elem):
				continue
			cat_herbs.append({
				"id": str(it.get("id", "")),
				"kind": "herb",
				"template": str(it.get("template", "")),
				"age": float(it.get("age", 0.0)),
				"value": _input_unit_value(it),
				"origin_market": str(it.get("origin_market", "")),
			})

	# Step 1: fill V_struct >= v_req from qualifying substrates (rarity-first, element-match desc, value asc)
	var step1: Dictionary = _fill_structural_pool(qual_mats, v_req, elem, true)
	if not bool(step1.ok):
		return {
			"ok": false,
			"code": "insufficient_materials",
			"reason": "needs %d structural material value of rarity >= %d" % [v_req, min_r],
			"materials": [],
			"catalyst": {},
			"v_struct": int(step1.get("v_struct", 0)),
			"v_req": v_req,
			"v_cat": 0,
		}

	var chosen_mats: Array = step1.units
	var chosen_cat: Dictionary = {}
	var v_struct: int = int(step1.v_struct)
	var v_cat: int = 0
	var has_elem: bool = (elem == "") or bool(step1.has_elem)

	# Step 2: element satisfaction if Step 1 substrates did not carry `elem`
	if not has_elem:
		# Step 2(a): below-min_rarity matching material catalyst
		if not cat_mats.is_empty():
			cat_mats.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if int(a.rarity) != int(b.rarity):
					return int(a.rarity) < int(b.rarity)
				if int(a.base_value) != int(b.base_value):
					return int(a.base_value) < int(b.base_value)
				if str(a.origin_market) != str(b.origin_market):
					return str(a.origin_market) < str(b.origin_market)
				return str(a.id) < str(b.id)
			)
			var cm: Dictionary = cat_mats[0]
			v_cat = int(cm.base_value)
			chosen_cat = {
				"id": str(cm.id),
				"take": 1,
				"kind": "material",
				"template": str(cm.template),
				"rarity": int(cm.rarity),
				"value": v_cat,
				"origin_market": str(cm.origin_market),
			}
			has_elem = true
		# Step 2(b): unplanted matching spirit herb catalyst, strictly cheapest value first
		elif not cat_herbs.is_empty():
			cat_herbs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				if int(a.value) != int(b.value):
					return int(a.value) < int(b.value)
				if not is_equal_approx(float(a.age), float(b.age)):
					return float(a.age) < float(b.age)
				if str(a.origin_market) != str(b.origin_market):
					return str(a.origin_market) < str(b.origin_market)
				return str(a.id) < str(b.id)
			)
			var ch: Dictionary = cat_herbs[0]
			v_cat = int(ch.value)
			chosen_cat = {
				"id": str(ch.id),
				"take": 1,
				"kind": "herb",
				"template": str(ch.template),
				"age": float(ch.age),
				"value": v_cat,
				"origin_market": str(ch.origin_market),
			}
			has_elem = true
		# Step 2(c): qualifying-substrate fallback (seed 1 cheapest matching qualifying substrate, refill remainder)
		else:
			var matching_qual: Array = qual_mats.filter(func(m): return int(m.is_match) == 1)
			if not matching_qual.is_empty():
				matching_qual.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
					if int(a.rarity) != int(b.rarity):
						return int(a.rarity) < int(b.rarity)
					if int(a.base_value) != int(b.base_value):
						return int(a.base_value) < int(b.base_value)
					if str(a.origin_market) != str(b.origin_market):
						return str(a.origin_market) < str(b.origin_market)
					return str(a.id) < str(b.id)
				)
				var seed_m: Dictionary = matching_qual[0]
				var rem_v: int = maxi(0, v_req - int(seed_m.base_value))
				var seed_unit := {
					"id": str(seed_m.id),
					"take": 1,
					"template": str(seed_m.template),
					"rarity": int(seed_m.rarity),
					"base_value": int(seed_m.base_value),
					"element": str(seed_m.element),
					"origin_market": str(seed_m.origin_market),
				}
				if rem_v == 0:
					chosen_mats = [seed_unit]
					v_struct = int(seed_m.base_value)
					has_elem = true
				else:
					var rem_pool: Array = _pool_minus_one(qual_mats, str(seed_m.id))
					var refill: Dictionary = _fill_structural_pool(rem_pool, rem_v, elem, false)
					if bool(refill.ok):
						chosen_mats = _merge_unit_entries([seed_unit], refill.units)
						v_struct = int(seed_m.base_value) + int(refill.v_struct)
						has_elem = true

	if not has_elem:
		return {
			"ok": false,
			"code": "missing_catalyst",
			"reason": "no matching '%s' material or unplanted herb found" % elem,
			"materials": chosen_mats,
			"catalyst": {},
			"v_struct": v_struct,
			"v_req": v_req,
			"v_cat": 0,
		}

	var origin_mkt: String = origin_market_of_inputs(c, chosen_mats, chosen_cat, str(opts.get("current_market", "")))
	var warnings: Array[String] = []
	if v_struct > v_req:
		warnings.append("surplus_no_change")
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"materials": chosen_mats,
		"catalyst": chosen_cat,
		"v_struct": v_struct,
		"v_req": v_req,
		"v_cat": v_cat,
		"surplus": maxi(0, v_struct - v_req),
		"origin_market": origin_mkt,
		"warnings": warnings,
	}


func _pool_minus_one(pool: Array, item_id: String) -> Array:
	var out: Array = []
	var decremented: bool = false
	for m in pool:
		var copy: Dictionary = (m as Dictionary).duplicate()
		if not decremented and str(copy.id) == item_id:
			copy["qty"] = int(copy.qty) - 1
			decremented = true
			if int(copy.qty) <= 0:
				continue
		out.append(copy)
	return out


func _merge_unit_entries(base_units: Array, extra_units: Array) -> Array:
	var by_id: Dictionary = {}
	var order: Array[String] = []
	for src in [base_units, extra_units]:
		for raw in src:
			var u: Dictionary = (raw as Dictionary).duplicate()
			var iid: String = str(u.id)
			if by_id.has(iid):
				by_id[iid]["take"] = int(by_id[iid]["take"]) + int(u.take)
			else:
				by_id[iid] = u
				order.append(iid)
	var out: Array = []
	for iid in order:
		out.append(by_id[iid])
	return out


## Fills `V_struct >= v_req` from [param pool] in the lowest sufficient rarity band, prioritizing
## `(rarity asc, is_element_match desc, base_value asc, origin_market asc, item_id asc)` and
## minimizing overshoot.
func _fill_structural_pool(pool: Array, v_req: int, elem: String, prefer_match_in_band: bool) -> Dictionary:
	if v_req <= 0:
		return {"ok": true, "units": [], "v_struct": 0, "has_elem": (elem == "")}
	if pool.is_empty():
		return {"ok": false, "units": [], "v_struct": 0, "has_elem": false}

	# Determine lowest rarity band `max_r` whose cumulative total value covers `v_req`
	var rarities: Array[int] = []
	for m in pool:
		var r: int = int(m.rarity)
		if not rarities.has(r):
			rarities.append(r)
	rarities.sort()
	var max_r: int = -1
	var cum_val: int = 0
	for r in rarities:
		for m in pool:
			if int(m.rarity) == r:
				cum_val += int(m.qty) * int(m.base_value)
		if cum_val >= v_req:
			max_r = r
			break
	if max_r < 0:
		return {"ok": false, "units": [], "v_struct": cum_val, "has_elem": false}

	var band: Array = pool.filter(func(m): return int(m.rarity) <= max_r)
	band.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.rarity) != int(b.rarity):
			return int(a.rarity) < int(b.rarity)
		if int(a.is_match) != int(b.is_match):
			return int(a.is_match) > int(b.is_match)
		if int(a.base_value) != int(b.base_value):
			return int(a.base_value) < int(b.base_value)
		if str(a.origin_market) != str(b.origin_market):
			return str(a.origin_market) < str(b.origin_market)
		return str(a.id) < str(b.id)
	)

	# When `elem != ""` and an element-matching substrate exists in this rarity band, seed 1 cheapest
	# matching substrate at the lowest matching rarity (honoring `is_element_match desc`), then fill
	# the remainder with minimal overshoot.
	if prefer_match_in_band and elem != "":
		var first_match: Dictionary = {}
		for m in band:
			if int(m.is_match) == 1:
				first_match = m
				break
		if not first_match.is_empty():
			var seed_unit := {
				"id": str(first_match.id),
				"take": 1,
				"template": str(first_match.template),
				"rarity": int(first_match.rarity),
				"base_value": int(first_match.base_value),
				"element": str(first_match.element),
				"origin_market": str(first_match.origin_market),
			}
			var rem: int = maxi(0, v_req - int(first_match.base_value))
			if rem == 0:
				return {"ok": true, "units": [seed_unit], "v_struct": int(first_match.base_value), "has_elem": true}
			var rem_band: Array = _pool_minus_one(band, str(first_match.id))
			var sub: Dictionary = _min_overshoot_pick(rem_band, rem)
			if bool(sub.ok):
				return {
					"ok": true,
					"units": _merge_unit_entries([seed_unit], sub.units),
					"v_struct": int(first_match.base_value) + int(sub.v_struct),
					"has_elem": true,
				}

	var res: Dictionary = _min_overshoot_pick(band, v_req)
	if not bool(res.ok):
		return {"ok": false, "units": [], "v_struct": 0, "has_elem": false}
	var matched: bool = (elem == "")
	if not matched:
		for u in res.units:
			if input_matches_element(_gd, [str(u.element)], elem):
				matched = true
				break
	res["has_elem"] = matched
	return res


## Bounded knapsack minimal-overshoot picker over [param band] (already sorted in canonical
## Step 1 priority order). Groups stacks with identical `(rarity, is_match, base_value)` and
## allocates chosen units in ascending `(origin_market, item_id)` order.
func _min_overshoot_pick(band: Array, v_req: int) -> Dictionary:
	if v_req <= 0:
		return {"ok": true, "units": [], "v_struct": 0}
	if band.is_empty():
		return {"ok": false, "units": [], "v_struct": 0}

	var groups: Array = []
	var group_ix: Dictionary = {}
	var g_div: int = 0
	var max_v: int = 0
	for m in band:
		var r: int = int(m.rarity)
		var im: int = int(m.is_match)
		var bv: int = int(m.base_value)
		var key: String = "%d|%d|%d" % [r, im, bv]
		if not group_ix.has(key):
			group_ix[key] = groups.size()
			groups.append({"rarity": r, "is_match": im, "val": bv, "cap": 0, "stacks": []})
		var gi: int = int(group_ix[key])
		groups[gi]["cap"] = int(groups[gi]["cap"]) + int(m.qty)
		(groups[gi]["stacks"] as Array).append(m)
		g_div = _gcd(g_div, bv)
		if bv > max_v:
			max_v = bv

	g_div = maxi(1, g_div)
	var req_s: int = int(ceil(float(v_req) / float(g_div)))
	var limit: int = req_s + int(ceil(float(max_v) / float(g_div)))

	# Fallback to deterministic sorted greedy if DP state space would be excessively large
	if limit > 25000:
		return _greedy_pick(band, v_req)

	var reached := PackedByteArray()
	reached.resize(limit + 1)
	reached.fill(0)
	reached[0] = 1
	var parent_grp := PackedInt32Array()
	parent_grp.resize(limit + 1)
	parent_grp.fill(-1)
	var count_k := PackedInt32Array()
	count_k.resize(limit + 1)

	var best_sum: int = limit + 1
	for k in groups.size():
		var v: int = int(groups[k].val) / g_div
		var cap: int = int(groups[k].cap)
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
				parent_grp[s] = k
				if s >= req_s:
					best_sum = s
					break
		if best_sum == req_s:
			break

	if best_sum > limit:
		return {"ok": false, "units": [], "v_struct": 0}

	var counts := PackedInt32Array()
	counts.resize(groups.size())
	counts.fill(0)
	var cur: int = best_sum
	while cur > 0:
		var gk: int = parent_grp[cur]
		counts[gk] += 1
		cur -= int(groups[gk].val) / g_div

	var units: Array = []
	for k in groups.size():
		var need_u: int = counts[k]
		if need_u <= 0:
			continue
		var stacks: Array = groups[k].stacks
		stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if str(a.origin_market) != str(b.origin_market):
				return str(a.origin_market) < str(b.origin_market)
			return str(a.id) < str(b.id)
		)
		for st in stacks:
			if need_u <= 0:
				break
			var take: int = mini(int(st.qty), need_u)
			if take > 0:
				units.append({
					"id": str(st.id),
					"take": take,
					"template": str(st.template),
					"rarity": int(st.rarity),
					"base_value": int(st.base_value),
					"element": str(st.element),
					"origin_market": str(st.origin_market),
				})
				need_u -= take

	return {"ok": true, "units": units, "v_struct": best_sum * g_div}


func _greedy_pick(band: Array, v_req: int) -> Dictionary:
	var units: Array = []
	var sum_v: int = 0
	for st in band:
		if sum_v >= v_req:
			break
		var bv: int = int(st.base_value)
		var need_units: int = int(ceil(float(v_req - sum_v) / float(maxi(1, bv))))
		var take: int = mini(int(st.qty), need_units)
		if take > 0:
			units.append({
				"id": str(st.id),
				"take": take,
				"template": str(st.template),
				"rarity": int(st.rarity),
				"base_value": bv,
				"element": str(st.element),
				"origin_market": str(st.origin_market),
			})
			sum_v += take * bv
	return {"ok": sum_v >= v_req, "units": units, "v_struct": sum_v}


static func _gcd(a: int, b: int) -> int:
	var x: int = absi(a)
	var y: int = absi(b)
	while y != 0:
		var t: int = x % y
		x = y
		y = t
	return x


# --- Pure-Peek Preview & Pre-Flight Check ---------------------------------------------------------

## Pure-peek drawing preview (Pillar 2, ADR-0006): returns full F1 `Breakdown`, itemized F2 ink
## cost, smart-default or validated manual inputs, expected yield, warnings, and exact refusal
## `code`/`reason` without mutating `WorldDB`, `Character`, or `rng`.
func preview_draw(
	c: Character,
	sheet: StatSheet,
	template_id: String,
	tier: int = -1,
	opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var skill_id: String = skill()
	var d: Dictionary = def(template_id)
	var refusal_code: String = ""
	var refusal_reason: String = ""

	if bool(opts.get("look_only", false)) or bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		refusal_code = "look_only_lock"
		refusal_reason = "locked while a blocking decision is waiting"
	elif opts.has("season_time_used") and InteractionRules.focus_yield_share(float(opts.season_time_used)) + 1e-6 < FOCUS_TIME_REQUIRED:
		refusal_code = "focus_low"
		refusal_reason = "requires at least 50%% season focus remaining"
	elif c == null:
		refusal_code = "no_character"
		refusal_reason = "no character provided"
	elif d.is_empty():
		refusal_code = "unknown_talisman"
		refusal_reason = "unknown talisman '%s'" % template_id

	if d.is_empty():
		return {
			"ok": false,
			"code": refusal_code,
			"reason": refusal_reason,
			"template_id": template_id,
			"tier": 0,
			"materials": [],
			"catalyst": {},
			"warnings": [],
		}

	var max_r_t: int = maxi(0, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else 4
	var is_fixed: bool = str(d.get("tier_mode", "scaled")) == "fixed"
	var eff_tier: int = resolve_tier(d, tier, max_r_t)
	if refusal_code == "":
		if not is_fixed:
			var raw_tier: int = int(opts["tier"]) if opts.has("tier") else tier
			if raw_tier < -1 or raw_tier > max_r_t:
				refusal_code = "invalid_tier"
				refusal_reason = "tier %d is outside 0..%d" % [raw_tier, max_r_t]
			elif eff_tier > c.realm_index:
				refusal_code = "realm_too_low"
				refusal_reason = "%s T%d requires realm %d" % [str(d.get("name", template_id)), eff_tier, eff_tier]

	var min_lv_by_tier: Array = cfg.get("min_level_by_tier", [0, 2, 4, 6, 8])
	var tier_lv_req: int = int(min_lv_by_tier[clampi(eff_tier, 0, min_lv_by_tier.size() - 1)])
	var req_lv: int = int(d.get("min_level", 0)) if is_fixed else maxi(tier_lv_req, int(d.get("min_level", 0)))
	if refusal_code == "" and c.skill_level(skill_id) < req_lv:
		refusal_code = "skill_too_low"
		refusal_reason = "%s needs Phù Đạo level %d" % [str(d.get("name", template_id)), req_lv]

	if refusal_code == "" and bool(d.get("requires_pattern", false)) and not c.has_talisman_pattern(template_id):
		refusal_code = "pattern_required"
		refusal_reason = "%s requires learning its pattern first" % str(d.get("name", template_id))

	var success_bd: Breakdown = success_chance(c, sheet, template_id, eff_tier, opts)
	var ink_info: Dictionary = ink_cost(c, sheet, template_id, eff_tier, opts)
	var ink_req: int = int(ink_info.ink)
	var altar_lv: int = int(ink_info.altar_level_eff)
	var p_altar: float = altar_bonus_chance(altar_lv)
	var khi_van: float = (
		float(opts["khi_van"])
		if opts.has("khi_van")
		else (sheet.effective("khi_van", c) if (sheet != null and c != null) else (float(c.base_stat("khi_van")) if c != null else 0.0))
	)
	var p_crit: float = crit_bonus_chance(khi_van)
	var callig: bool = has_calligrapher(c)
	var yb: int = int(ink_info.yield_base)
	var allow_bonus: bool = bool(d.get("allow_bonus_yield", true))
	var exp_yield: float = float(yb) if not allow_bonus else (float(yb) + (1.0 if callig else 0.0) + p_altar + p_crit)

	var explicit_inputs: bool = (
		opts.has("material_ids")
		or opts.has("materials")
		or opts.has("catalyst_id")
		or opts.has("catalyst")
		or opts.has("catalyst_ids")
	)
	var mat_res: Dictionary
	if explicit_inputs:
		var raw_mats: Variant = opts.get("material_ids", opts.get("materials", []))
		var raw_cat: Variant = opts.get("catalyst_id", opts.get("catalyst", opts.get("catalyst_ids", null)))
		mat_res = validate_inputs(c, template_id, eff_tier, raw_mats, raw_cat, opts)
	else:
		mat_res = smart_pick_inputs(c, template_id, eff_tier, opts)

	if refusal_code == "" and not bool(mat_res.ok):
		refusal_code = str(mat_res.get("code", "insufficient_materials"))
		refusal_reason = str(mat_res.get("reason", "insufficient materials"))

	if refusal_code == "" and c.linh_thach < ink_req:
		refusal_code = "insufficient_ink"
		refusal_reason = "needs %d linh thạch of ink; you have %d" % [ink_req, c.linh_thach]

	return {
		"ok": refusal_code == "",
		"code": refusal_code,
		"reason": refusal_reason,
		"template_id": template_id,
		"tier": eff_tier,
		"success_breakdown": success_bd,
		"success_pct": success_bd.total,
		"p_draw": success_bd.total / 100.0,
		"ink": ink_req,
		"ink_info": ink_info,
		"ink_breakdown": ink_info.breakdown,
		"materials": Array(mat_res.get("materials", [])),
		"catalyst": Dictionary(mat_res.get("catalyst", {})),
		"v_struct": int(mat_res.get("v_struct", 0)),
		"v_req": int(mat_res.get("v_req", 0)),
		"v_cat": int(mat_res.get("v_cat", 0)),
		"surplus": int(mat_res.get("surplus", 0)),
		"origin_market": str(mat_res.get("origin_market", "")),
		"altar_level_eff": altar_lv,
		"p_altar": p_altar,
		"p_crit": p_crit,
		"calligrapher": callig,
		"yield_base": yb,
		"allow_bonus_yield": allow_bonus,
		"expected_yield": exp_yield,
		"warnings": Array(mat_res.get("warnings", [])),
	}


## Backward-compatible pre-flight check `{ok, code, reason}`.
func check(
	c: Character,
	talisman_id: String,
	tier: int = -1,
	sheet: StatSheet = null,
	opts: Dictionary = {}
) -> Dictionary:
	var pv: Dictionary = preview_draw(c, sheet, talisman_id, tier, opts)
	return {"ok": bool(pv.ok), "code": str(pv.code), "reason": str(pv.reason)}


# --- F6: Drawing Execution, Mastery XP, MoneyLedger Booking, & Pattern Learning -------------------

## Computes F6 Way of Talismans mastery XP for one attempt (`xp_override` replaces `xp_base[tier]`
## directly; `round_half_up`; `0` at `cur_level >= max_level`).
func xp_for_draw(
	d: Dictionary,
	tier: int,
	success: bool,
	cur_level: int,
	is_phu_bao: bool = false
) -> int:
	var cfg: Dictionary = config()
	var max_lv: int = int(cfg.get("max_level", 9))
	if cur_level >= max_lv:
		return 0
	var xp_base_arr: Array = cfg.get("xp_base", [25, 50, 100, 180, 280])
	var max_r_xp: int = maxi(0, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else -1
	var eff_t: int = resolve_tier(d, tier, max_r_xp)
	var xp_src: float = (
		float(d.xp_override)
		if (not is_phu_bao and d.get("xp_override", null) != null)
		else float(xp_base_arr[clampi(eff_t, 0, xp_base_arr.size() - 1)])
	)
	var pb_mult: float = float(cfg.get("phu_bao_xp_mult", 1.5)) if is_phu_bao else 1.0
	var outcome_mult: float = 1.0 if success else float(cfg.get("fail_xp_fraction", 0.5))
	return round_half_up(xp_src * pb_mult * outcome_mult)


## Executes one normal talisman batch draw (1 season; caller advances the season).
## Pre-flight refuses with 0 spend, 0 XP, 0 RNG draws when any gate fails.
## On resolution, executes strict ADR-0002 RNG order: (1) F1 success -> (2) altar_bonus_yield
## [drawn iff p_altar > 0 and allow_bonus_yield] -> (3) crit_bonus_yield [drawn iff p_crit > 0
## and allow_bonus_yield], books `ink_net` ONCE via `MoneyLedger.player_pay(..., "burn_craft")`,
## merges output stack by canonical `stack_key`, and awards F6 mastery XP.
func draw(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	template_id: String,
	tier: int = -1,
	opts: Dictionary = {}
) -> Dictionary:
	var pv: Dictionary = preview_draw(c, sheet, template_id, tier, opts)
	if not bool(pv.ok):
		return {
			"ok": false,
			"code": str(pv.code),
			"reason": str(pv.reason),
			"message": "Cannot draw: %s." % str(pv.reason),
			"preview": pv,
		}

	var cfg: Dictionary = config()
	var d: Dictionary = def(template_id)
	var eff_tier: int = int(pv.tier)
	var ink_req: int = int(pv.ink)
	var p_draw: float = float(pv.p_draw)
	var allow_bonus: bool = bool(pv.allow_bonus_yield)
	var callig: bool = bool(pv.calligrapher)
	var p_altar: float = float(pv.p_altar)
	var p_crit: float = float(pv.p_crit)
	var origin_mkt: String = str(pv.origin_market)

	# 1. Consume submitted structural materials and optional catalyst
	_consume_inputs(pv.materials, pv.catalyst)

	# 2. Deterministic RNG draws (ADR-0002): (1) F1 success -> (2) altar -> (3) crit
	var roll: float = rng.randf()
	var success: bool = roll < p_draw
	var altar_bonus: int = 0
	var crit_bonus: int = 0
	var callig_bonus: int = 0
	var qty_out: int = 0
	if success:
		if allow_bonus:
			callig_bonus = 1 if callig else 0
			altar_bonus = 1 if RngUtils.chance(rng, p_altar) else 0
			crit_bonus = 1 if RngUtils.chance(rng, p_crit) else 0
		qty_out = int(pv.yield_base) + callig_bonus + altar_bonus + crit_bonus

	# 3. Atomic Formula H ink burn via MoneyLedger.player_pay(..., "burn_craft") ONCE
	var fail_refund_frac: float = float(cfg.get("calligrapher_fail_refund", 0.50))
	var ink_fail_refund: int = int(floor(fail_refund_frac * float(ink_req))) if ((not success) and callig) else 0
	var ink_net: int = ink_req if success else maxi(1, ink_req - ink_fail_refund)
	MoneyLedger.player_pay(_db, c, "", ink_net, "burn_craft")

	# 4. Merge output stack by canonical 8-key stack_key on success
	var item_id: String = ""
	if success and qty_out > 0:
		item_id = _add_or_merge_talisman(c, template_id, qty_out, eff_tier, origin_mkt)

	# 5. Award F6 mastery XP
	var skill_id: String = skill()
	var cur_lv: int = c.skill_level(skill_id)
	var xp_gain: int = xp_for_draw(d, eff_tier, success, cur_lv, false)
	var levels_gained: int = c.add_skill_xp(
		skill_id,
		float(xp_gain),
		float(cfg.get("xp_per_level", 100)),
		int(cfg.get("max_level", 9))
	)

	var msg: String
	if success:
		msg = "Success (%.1f%% vs roll %.1f%%): %d × %s (T%d, %d LT ink)." % [
			p_draw * 100.0, roll * 100.0, qty_out, str(d.get("name", template_id)), eff_tier, ink_net
		]
	else:
		var refund_note: String = (" (%d LT saved by Calligrapher)" % ink_fail_refund) if ink_fail_refund > 0 else ""
		msg = "Failed (%.1f%% vs roll %.1f%%): ink blots and paper burns (%d LT burned%s)." % [
			p_draw * 100.0, roll * 100.0, ink_net, refund_note
		]
	if levels_gained > 0:
		msg += " Phù Đạo rises to level %d." % c.skill_level(skill_id)

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"success": success,
		"template_id": template_id,
		"tier": eff_tier,
		"qty": qty_out,
		"item_id": item_id,
		"origin_market": origin_mkt,
		"chance": p_draw * 100.0,
		"p_draw": p_draw,
		"roll": roll,
		"ink": ink_req,
		"ink_net": ink_net,
		"ink_fail_refund": ink_fail_refund,
		"altar_bonus": altar_bonus,
		"crit_bonus": crit_bonus,
		"calligrapher_bonus": callig_bonus,
		"xp_gain": xp_gain,
		"levels": levels_gained,
		"message": msg,
	}


## Learns an owned `talisman_pattern` consumable (0 seasons, Rule 6, AC-TL-14a).
## Records in [member Character.known_talisman_patterns] and optional Codex (`opts.codex`),
## refuses duplicates without consuming the item, and allows learning Phù Bảo patterns at any realm.
func learn_pattern(c: Character, item_id: String, opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("look_only", false)) or bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		return {
			"ok": false,
			"code": "look_only_lock",
			"reason": "look_only_lock",
			"seasons": 0,
			"message": "Cannot learn pattern while a blocking decision is pending.",
		}
	if c == null or item_id == "" or _db == null:
		return {
			"ok": false,
			"code": "invalid_pattern",
			"reason": "invalid talisman pattern item",
			"seasons": 0,
			"message": "Invalid talisman pattern item.",
		}
	var item: Dictionary = _db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "talisman_pattern":
		return {
			"ok": false,
			"code": "invalid_pattern",
			"reason": "item '%s' is not an owned talisman pattern" % item_id,
			"seasons": 0,
			"message": "Item is not an owned talisman pattern.",
		}
	if bool(item.get("reserved", false)):
		return {
			"ok": false,
			"code": "reserved_item",
			"reason": "reserved pattern cannot be consumed",
			"seasons": 0,
			"message": "Reserved pattern cannot be learned right now.",
		}

	var pat_id: String = str(item.get("template_id", item.get("template", "")))
	var is_pb: bool = bool(item.get("is_phu_bao_pattern", false))
	if pat_id == "":
		return {
			"ok": false,
			"code": "invalid_pattern",
			"reason": "pattern missing template_id",
			"seasons": 0,
			"message": "Pattern is missing a design id.",
		}
	if not is_pb and def(pat_id).is_empty():
		return {
			"ok": false,
			"code": "unknown_pattern",
			"reason": "unknown talisman design '%s'" % pat_id,
			"seasons": 0,
			"message": "Unknown talisman design '%s'." % pat_id,
		}
	if c.has_talisman_pattern(pat_id):
		return {
			"ok": false,
			"code": "already_known",
			"reason": "already known",
			"seasons": 0,
			"message": "Pattern '%s' is already known." % str(item.get("name", pat_id)),
		}

	c.learn_talisman_pattern_id(pat_id)
	var qty: int = int(item.get("qty", 1))
	if qty > 1:
		item["qty"] = qty - 1
	else:
		_db.remove("items", item_id)

	var cheated: bool = bool(opts.get("cheated", false))
	var year: int = int(opts.get("year", 0))
	var codex_opt: Variant = opts.get("codex", null)
	if codex_opt is Codex:
		(codex_opt as Codex).record_talisman_pattern(pat_id, c, cheated, year)
	elif opts.get("codex_store", null) is CodexStore:
		if Codex.can_write(c, cheated):
			(opts["codex_store"] as CodexStore).promote(Codex.BOOK_RECIPES, pat_id, CodexStore.LEVEL_KNOWN, {"year": year, "life": c.name})

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"pattern_id": pat_id,
		"is_phu_bao_pattern": is_pb,
		"seasons": 0,
		"message": "Learned talisman pattern: %s." % str(item.get("name", pat_id)),
	}


func _consume_inputs(mat_units: Array, cat_unit: Dictionary) -> void:
	var to_take: Dictionary = {}
	for raw in mat_units:
		var u: Dictionary = raw
		var iid: String = str(u.id)
		to_take[iid] = int(to_take.get(iid, 0)) + int(u.take)
	if not cat_unit.is_empty():
		var cid: String = str(cat_unit.id)
		to_take[cid] = int(to_take.get(cid, 0)) + int(cat_unit.get("take", 1))
	for iid in to_take:
		var it: Dictionary = _db.get_record("items", str(iid))
		if it.is_empty():
			continue
		var left: int = int(it.get("qty", 1)) - int(to_take[iid])
		if left <= 0:
			_db.remove("items", str(iid))
		else:
			it["qty"] = left


func _add_or_merge_talisman(c: Character, template_id: String, qty: int, tier: int, origin_market: String) -> String:
	var item: Dictionary = _items.talisman(template_id, qty, tier, origin_market, false, false)
	item["owner_id"] = c.id
	for existing in _db.items_of(c.id):
		if ItemFactory.can_stack(existing, item):
			existing["qty"] = int(existing.get("qty", 1)) + qty
			return str(existing.id)
	return _db.add("items", item)


# --- F4: Dampened Preservation Roll, Multi-Stack Deduction, & Check Hooks -------------------------

## F4 dampened preservation probability `p_keep = keep_raw / (keep_raw + keep_half_k)` where
## `keep_raw = max(0.0, sheet.total("talisman_keep_pct"))` (strictly < 1.0; subsumes Capability #13
## `+30` -> `23.08%`).
static func keep_chance(sheet: StatSheet, gd: GameData) -> float:
	if sheet == null or gd == null:
		return 0.0
	var keep_raw: float = maxf(0.0, sheet.total("talisman_keep_pct"))
	if keep_raw <= 0.0:
		return 0.0
	var half_k: float = maxf(1e-6, float(gd.file(CONFIG_FILE).get("keep_half_k", 100.0)))
	return keep_raw / (keep_raw + half_k)


## F4 per-use preservation roll via [method RngUtils.chance] (0 RNG draws when `p_keep <= 0.0`).
static func roll_keep(sheet: StatSheet, gd: GameData, rng: RandomNumberGenerator) -> bool:
	if rng == null:
		return false
	return RngUtils.chance(rng, keep_chance(sheet, gd))


## Deducts up to [param count] units of non-reserved, non-Phù-Bảo talismans matching
## ([param template_id], optional [param tier] >= 0) owned by [param owner_id] using the universal
## multi-stack deduction order (Rule 5a, AC-TL-07):
## `bound: true` first -> lexicographically smallest `origin_market` -> lowest `item_id`.
## Returns the number of units actually deducted.
static func deduct_stacks(
	db: WorldDB,
	owner_id: String,
	template_id: String,
	tier: int = -1,
	count: int = 1
) -> int:
	if db == null or owner_id == "" or template_id == "" or count <= 0:
		return 0
	var stacks: Array = []
	for it in db.items_of(owner_id):
		if str(it.get("kind", "")) != "talisman" or bool(it.get("is_phu_bao", false)) or bool(it.get("reserved", false)):
			continue
		if str(it.get("template", "")) != template_id:
			continue
		if tier >= 0 and int(it.get("tier", 0)) != tier:
			continue
		if int(it.get("qty", 0)) > 0:
			stacks.append(it)
	stacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ba: bool = bool(a.get("bound", false))
		var bb: bool = bool(b.get("bound", false))
		if ba != bb:
			return ba and not bb
		var oa: String = str(a.get("origin_market", ""))
		var ob: String = str(b.get("origin_market", ""))
		if oa != ob:
			return oa < ob
		return str(a.get("id", "")) < str(b.get("id", ""))
	)
	var rem: int = count
	var deducted: int = 0
	for st in stacks:
		if rem <= 0:
			break
		var have: int = int(st.get("qty", 1))
		var take: int = mini(have, rem)
		if take <= 0:
			continue
		if have - take <= 0:
			db.remove("items", str(st.id))
		else:
			st["qty"] = have - take
		rem -= take
		deducted += take
	return deducted


## Returns the unscaled event check stat key (`"flee_score"` for `than_hanh`, `"stealth"` for `an_than`)
## read from `crafting_talismans.json` `utility_spec`, or `""` if not an event utility.
static func event_utility_stat(gd: GameData, template_id: String) -> String:
	var d: Dictionary = def_of(gd, template_id)
	if d.is_empty():
		return ""
	var us: Variant = d.get("utility_spec", null)
	if us is Dictionary:
		return str((us as Dictionary).get("event_stat", ""))
	return ""


## Returns the unscaled event check bonus (`+20` for `than_hanh`, `+25` for `an_than`) read from
## `crafting_talismans.json` (`utility_spec.event_bonus` / top-level fallback). Never scaled by
## `talisman_power_pct` (Rule 5c, F7, AC-TL-11).
static func event_utility_bonus(gd: GameData, template_id: String) -> float:
	if gd == null or template_id == "":
		return 0.0
	var d: Dictionary = def_of(gd, template_id)
	if not d.is_empty():
		var us: Variant = d.get("utility_spec", null)
		if us is Dictionary and (us as Dictionary).has("event_bonus"):
			return float((us as Dictionary).event_bonus)
	var cfg: Dictionary = gd.file(CONFIG_FILE)
	if template_id == "than_hanh":
		return float(cfg.get("than_hanh_event_bonus", 20.0))
	if template_id == "an_than":
		return float(cfg.get("an_than_stealth_bonus", 25.0))
	return 0.0


## Consumes 1 unit of utility/breakthrough talisman [param template_id] owned by [param c]:
## evaluates F4 `p_keep` via [method roll_keep] (`0` RNG draws when `p_keep <= 0.0`), deducts
## unkept units via universal multi-stack deduction order ([method deduct_stacks]: `bound: true ->
## origin_market asc -> item_id asc`), and immediately reconciles Combat Pouch slotting via
## [method sync_slotted_loadout] so consuming the last unit of dual-use `than_hanh` auto-unslots
## it into terminal `"Exhausted"` (Rule 5c, AC-TL-07, AC-TL-10, AC-TL-11).
## Returns `{ok, used, template_id, name, kept, deducted, remaining_qty, auto_unslotted, reason}`.
static func consume_utility(
	c: Character,
	gd: GameData,
	db: WorldDB,
	sheet: StatSheet,
	rng: Variant,
	template_id: String,
	opts: Dictionary = {}
) -> Dictionary:
	if c == null or gd == null or db == null or template_id == "":
		return {
			"ok": false, "used": false, "template_id": template_id, "name": template_id,
			"kept": false, "deducted": 0, "remaining_qty": 0, "auto_unslotted": [],
			"reason": "missing_context",
		}
	var d: Dictionary = def_of(gd, template_id)
	var tname: String = str(d.get("name", template_id))
	var tier_filter: int = int(opts.get("tier", -1))
	var owned: int = owned_talisman_qty(db, c.id, template_id, tier_filter)
	if owned <= 0:
		return {
			"ok": false, "used": false, "template_id": template_id, "name": tname,
			"kept": false, "deducted": 0, "remaining_qty": 0, "auto_unslotted": [],
			"reason": "none_held",
		}
	var kept: bool = (rng is RandomNumberGenerator) and roll_keep(sheet, gd, rng as RandomNumberGenerator)
	var deducted: int = 0
	var unslotted: Array = []
	if not kept:
		deducted = deduct_stacks(db, c.id, template_id, tier_filter, 1)
		var sync_res: Dictionary = sync_slotted_loadout(db, c)
		unslotted = Array(sync_res.get("events", []))
	return {
		"ok": true,
		"used": true,
		"template_id": template_id,
		"name": tname,
		"kept": kept,
		"deducted": deducted,
		"remaining_qty": owned_talisman_qty(db, c.id, template_id, tier_filter),
		"auto_unslotted": unslotted,
		"reason": "",
	}


## Retired legacy auto-consumption check hook (Story 004 & Story 006).
## Combat talismans are slotted in Combat Pouch (`slot_combat_talisman`), breakthrough `pha_canh`
## is toggled explicitly on Breakthrough Preview (`breakthrough`), and Event Card `than_hanh` /
## `an_than` are explicit opt-in OFF-by-default toggles (`toggle_utility_talisman`).
## Always returns `[]` with zero mutations and zero RNG draws.
static func apply_for_check(
	_c: Character,
	_gd: GameData,
	_db: WorldDB,
	_sheet: StatSheet,
	_check_type: String,
	_evade: bool,
	_consume: bool,
	_rng: Variant = null
) -> Array:
	return []


# --- F5: Phù Bảo Sealing Whitelist, Atomic Escrow, Cancellation, & Orphan Sanitization ------------

## Returns the `phu_bao` sub-dictionary from frozen `crafting_talismans.json`.
func phu_bao_config() -> Dictionary:
	return config().get("phu_bao", {})


## Multi-season sealing duration (`2 / 3 / 4` seasons for Tiers `2 / 3 / 4`; F5).
func phu_bao_seasons_for(tier: int) -> int:
	var pb_cfg: Dictionary = phu_bao_config()
	var min_r: int = int(pb_cfg.get("min_realm", 2))
	var arr: Array = pb_cfg.get("seasons", [2, 3, 4])
	if arr.is_empty():
		return maxi(1, tier)
	var idx: int = clampi(tier - min_r, 0, arr.size() - 1)
	return maxi(1, int(arr[idx]))


## Per-charge base value `pb_unit_value = round_half_up(phu_bao.base_value * talisman_value_scale[tier])` (F5).
func phu_bao_unit_value(tier: int) -> int:
	var cfg: Dictionary = config()
	var pb_cfg: Dictionary = phu_bao_config()
	var scales: Array = cfg.get("talisman_value_scale", [1, 6, 35, 200, 1200])
	var idx: int = clampi(tier, 0, maxi(0, scales.size() - 1))
	var sc: float = float(scales[idx]) if not scales.is_empty() else 35.0
	return maxi(1, round_half_up(float(pb_cfg.get("base_value", 60)) * sc))


## Full 3-charge `V_q0 = pb_unit_value * phu_bao.charges` (`6,300 / 36,000 / 216,000` for T2/T3/T4; F5).
func phu_bao_full_value(tier: int) -> int:
	var pb_cfg: Dictionary = phu_bao_config()
	var charges: int = maxi(1, int(pb_cfg.get("charges", 3)))
	return phu_bao_unit_value(tier) * charges


## `ink_cut`-exempt Phù Bảo sealing ink cost `ceil(phu_bao_ink_frac * pb_unit_value * charges - 1e-6)`
## (`7,875 / 45,000 / 270,000` for Tiers `2 / 3 / 4`; F5).
func phu_bao_ink_cost(tier: int) -> int:
	var cfg: Dictionary = config()
	var pb_cfg: Dictionary = phu_bao_config()
	var ink_frac: float = float(cfg.get("phu_bao_ink_frac", 1.25))
	var charges: int = maxi(1, int(pb_cfg.get("charges", 3)))
	return ceil_pos(ink_frac * float(phu_bao_unit_value(tier)) * float(charges))


## Required structural substrate value `V_pb = round_half_up(V_mat_talisman[tier] * phu_bao.mat_mult)`
## (`1,200 / 6,400 / 36,000` for Tiers `2 / 3 / 4`; F5).
func phu_bao_v_req(tier: int) -> int:
	var cfg: Dictionary = config()
	var pb_cfg: Dictionary = phu_bao_config()
	var v_mats: Array = cfg.get("V_mat_talisman", [10, 55, 300, 1600, 9000])
	var idx: int = clampi(tier, 0, maxi(0, v_mats.size() - 1))
	var base_v: float = float(v_mats[idx]) if not v_mats.is_empty() else 300.0
	return maxi(1, round_half_up(base_v * float(pb_cfg.get("mat_mult", 4.0))))


## Smooth asymptotic Sealer Mastery Bonus `sealed_l4_pts` read from live sealer stats at `Drawn` (F5):
## `sealer_l4_raw = L * per_level + max(0.0, tp) * per_tp`;
## `sealed_l4_pts = round_half_up(asym * raw / (raw + half_k))`.
func phu_bao_sealed_l4_pts(skill_lv: int, talisman_power_pct: float) -> int:
	var pb_cfg: Dictionary = phu_bao_config()
	var per_lv: float = float(pb_cfg.get("sealer_l4_per_level", 2))
	var per_tp: float = float(pb_cfg.get("sealer_l4_per_tp", 0.25))
	var asym: float = float(pb_cfg.get("sealer_l4_asym", 40))
	var half_k: float = maxf(1e-6, float(pb_cfg.get("sealer_l4_half_k", 28.0)))
	var safe_tp: float = 0.0 if is_nan(talisman_power_pct) else maxf(0.0, talisman_power_pct)
	var raw: float = float(maxi(0, skill_lv)) * per_lv + safe_tp * per_tp
	if raw <= 0.0:
		return 0
	return round_half_up(asym * raw / (raw + half_k))


## `Sealing Exhaustion` duration (`4` full seasons on success, `2` on failure; F5).
func phu_bao_exhaustion_seasons(success: bool) -> int:
	var pb_cfg: Dictionary = phu_bao_config()
	var arr: Array = pb_cfg.get("exhaustion_seasons", [4, 2])
	if arr.size() >= 2:
		return maxi(0, int(arr[0] if success else arr[1]))
	return 4 if success else 2


## Enforces the Phù Bảo direct-hit-only sealable-art whitelist (talismans.md Rule 5d, F5, AC-TL-12b).
## Returns `{ok: bool, reason_key: String, reason: String}` so both engine and UI Tab 3 share one SSOT.
static func is_sealable_art(art_def: Variant) -> Dictionary:
	if not (art_def is Dictionary) or (art_def as Dictionary).is_empty():
		return {"ok": false, "reason_key": "unknown_art", "reason": "art definition is missing"}
	var ad: Dictionary = art_def as Dictionary
	var src: String = str(ad.get("source", "")).to_lower()
	if src != "" and _EXCLUDED_ART_SOURCES.has(src):
		return {
			"ok": false,
			"reason_key": "excluded_source_%s" % src,
			"reason": "arts from source '%s' cannot be sealed into a Phù Bảo" % src,
		}

	var kind: String = str(ad.get("kind", "")).to_lower()
	var aid: String = str(ad.get("id", "")).to_lower()
	var tags: Array[String] = []
	for raw_t in Array(ad.get("tags", [])):
		var ts: String = str(raw_t).to_lower()
		if ts != "" and not tags.has(ts):
			tags.append(ts)

	# 1. Soul attacks (primary or added Soul damage part, combat.md:919)
	var dtype: String = str(ad.get("dtype", ad.get("damage_type", ""))).to_lower()
	var conv: String = str(ad.get("convert", ad.get("convert_to", ""))).to_lower()
	if (
		float(ad.get("soul_pct", 0.0)) > 0.0
		or float(ad.get("soul_part", 0.0)) > 0.0
		or kind == "soul"
		or dtype == "soul"
		or conv == "soul"
		or tags.has("soul")
	):
		return {"ok": false, "reason_key": "excluded_soul", "reason": "soul attacks cannot be sealed into a Phù Bảo"}

	# 2. Body-cost / health-sacrifice arts (body_cost_share > 0 or hp_cost > 0)
	if float(ad.get("body_cost_share", 0.0)) > 0.0 or float(ad.get("hp_cost", 0.0)) > 0.0:
		return {"ok": false, "reason_key": "excluded_body_cost", "reason": "arts with body/health cost cannot be sealed into a Phù Bảo"}

	# 3. Escape, heal, and ward arts
	if float(ad.get("escape", 0.0)) > 0.0 or bool(ad.get("is_escape", false)) or kind == "escape" or tags.has("escape"):
		return {"ok": false, "reason_key": "excluded_escape", "reason": "escape arts cannot be sealed into a Phù Bảo"}
	if float(ad.get("c_heal", ad.get("heal", 0.0))) > 0.0 or kind == "heal" or tags.has("heal"):
		return {"ok": false, "reason_key": "excluded_heal", "reason": "healing arts cannot be sealed into a Phù Bảo"}
	if (
		bool(ad.get("is_ward", false))
		or ad.has("ward")
		or ad.has("s_tal")
		or kind in ["ward", "cast_ward", "standing_ward"]
		or tags.has("ward")
	):
		return {"ok": false, "reason_key": "excluded_ward", "reason": "ward arts cannot be sealed into a Phù Bảo"}

	# 4. Excluded source-like tags (basic, talisman, artifact, formation, companion)
	for bad_tag in ["basic", "talisman", "artifact", "formation", "companion"]:
		if tags.has(bad_tag) or kind == bad_tag:
			return {
				"ok": false,
				"reason_key": "excluded_%s" % bad_tag,
				"reason": "%s arts cannot be sealed into a Phù Bảo" % bad_tag,
			}

	# 5. Suite / group-dependent / second-pool arts
	var pool: String = str(ad.get("pool", "")).to_lower()
	if pool != "" and pool != "qi":
		return {
			"ok": false,
			"reason_key": "excluded_second_pool",
			"reason": "second-pool arts ('%s') cannot be sealed into a Phù Bảo" % pool,
		}
	if (
		bool(ad.get("suite", false))
		or bool(ad.get("is_suite", false))
		or bool(ad.get("group_dependent", false))
		or not Array(ad.get("movements", [])).is_empty()
		or tags.has("suite")
	):
		return {"ok": false, "reason_key": "excluded_suite", "reason": "suite/group-dependent arts cannot be sealed into a Phù Bảo"}

	# 6. Self-sacrifice Effects
	if bool(ad.get("self_sacrifice", false)) or tags.has("self_sacrifice"):
		return {"ok": false, "reason_key": "excluded_self_sacrifice", "reason": "self-sacrifice arts cannot be sealed into a Phù Bảo"}
	for raw_ef in Array(ad.get("effects", [])):
		if not (raw_ef is Dictionary):
			continue
		var ef: Dictionary = raw_ef as Dictionary
		if bool(ef.get("self_sacrifice", false)):
			return {"ok": false, "reason_key": "excluded_self_sacrifice", "reason": "arts with self-sacrifice Effects cannot be sealed into a Phù Bảo"}
		for raw_act in Array(ef.get("do", [])):
			if not (raw_act is Dictionary):
				continue
			var act: Dictionary = raw_act as Dictionary
			for k in act.keys():
				if _SELF_SACRIFICE_ACTIONS.has(str(k).to_lower()):
					return {"ok": false, "reason_key": "excluded_self_sacrifice", "reason": "arts with self-sacrifice Effects cannot be sealed into a Phù Bảo"}

	# 7. Standing Corpse Rot / Qi Disruption
	var standing_st: String = str(ad.get("standing_status", "")).to_lower()
	if (
		aid in ["corpse_rot", "qi_disruption"]
		or kind in ["corpse_rot", "qi_disruption"]
		or standing_st in ["corpse_rot", "qi_disruption"]
		or tags.has("corpse_rot")
		or tags.has("qi_disruption")
	):
		return {"ok": false, "reason_key": "excluded_standing_status", "reason": "standing Corpse Rot / Qi Disruption arts cannot be sealed into a Phù Bảo"}
	if bool(ad.get("standing", false)):
		return {"ok": false, "reason_key": "excluded_standing_status", "reason": "standing status arts cannot be sealed into a Phù Bảo"}

	# 8. Pure over_time and pure-curse arts
	var c_val: float = float(ad.get("c_art", ad.get("c", 0.0)))
	var has_hit_tag: bool = tags.has("hit")
	if bool(ad.get("pure_over_time", false)) or kind == "over_time" or (tags.has("over_time") and not has_hit_tag):
		return {"ok": false, "reason_key": "excluded_over_time", "reason": "pure over-time arts cannot be sealed into a Phù Bảo"}
	if bool(ad.get("pure_curse", false)) or kind == "curse" or (tags.has("curse") and c_val <= 0.0 and not has_hit_tag):
		return {"ok": false, "reason_key": "excluded_pure_curse", "reason": "pure curse arts cannot be sealed into a Phù Bảo"}

	# 9. Must carry >= 1 non-Soul direct hit damage part (c_art > 0)
	if is_nan(c_val) or c_val <= 0.0:
		return {"ok": false, "reason_key": "no_direct_hit", "reason": "only direct-hit combat arts (c_art > 0) may be sealed into a Phù Bảo"}

	return {"ok": true, "reason_key": "", "reason": ""}


## Extracts the canonical Hán-Việt `sealed_element` from [param art_def] (Rule 5d):
## reads the art's first authored element tag (mapping English combat elements to Hán-Việt),
## falling back to `art_def.element`, or `""` if elementless.
static func art_sealed_element(gd: GameData, art_def: Dictionary) -> String:
	var eng_to_hv: Dictionary = _ENG_TO_HV_FALLBACK.duplicate()
	if gd != null and gd.registry != null and gd.registry.has_file("combat_engine"):
		var se: Variant = gd.file("combat_engine").get("CHARACTER_MODS", {}).get("scope_element", {})
		if se is Dictionary:
			for hv_k in (se as Dictionary):
				var eng_v: String = str((se as Dictionary)[hv_k]).to_lower()
				if eng_v != "":
					eng_to_hv[eng_v] = str(hv_k).to_lower()
	for raw_t in Array(art_def.get("tags", [])):
		var ts: String = str(raw_t).to_lower()
		if _CANONICAL_HV_ELEMENTS.has(ts):
			return ts
		if eng_to_hv.has(ts):
			return str(eng_to_hv[ts])
	var el: String = str(art_def.get("element", "")).to_lower()
	if _CANONICAL_HV_ELEMENTS.has(el):
		return el
	if eng_to_hv.has(el):
		return str(eng_to_hv[el])
	return ""


## Resolves whether [param c] knows [param art_id] (unlocked ability of a known technique, or
## explicit `opts.art_def` for direct callers/fixtures) and returns `{known: bool, art_def: Dictionary}`.
func resolve_known_art(c: Character, art_id: String, opts: Dictionary = {}) -> Dictionary:
	if opts.has("art_def") and opts["art_def"] is Dictionary and not (opts["art_def"] as Dictionary).is_empty():
		var inline_def: Dictionary = (opts["art_def"] as Dictionary).duplicate(true)
		if str(inline_def.get("id", "")) == "" and art_id != "":
			inline_def["id"] = art_id
		return {"known": true, "art_def": inline_def}
	if c == null or art_id == "":
		return {"known": false, "art_def": {}}
	var lib_arts: Dictionary = {}
	if _gd != null and _gd.registry != null and _gd.registry.has_file("combat_library"):
		lib_arts = _gd.file("combat_library").get("arts", {})
	for tk in c.techniques:
		var td_v: Variant = c.techniques[tk]
		if not (td_v is Dictionary):
			continue
		var td: Dictionary = td_v as Dictionary
		var layer: int = int(td.get("layer", 1))
		var def_d: Dictionary = td.get("def", {}) as Dictionary if td.get("def", null) is Dictionary else {}
		var ab_list: Array = Array(def_d.get("abilities", td.get("abilities", [])))
		for ab in ab_list:
			if not (ab is Dictionary):
				continue
			var abd: Dictionary = ab as Dictionary
			var aid: String = str(abd.get("ability_id", abd.get("id", "")))
			if aid != art_id:
				continue
			if layer < int(abd.get("unlock_layer", 1)):
				continue
			if lib_arts.has(art_id) and lib_arts[art_id] is Dictionary:
				return {"known": true, "art_def": (lib_arts[art_id] as Dictionary).duplicate(true)}
			if abd.has("c_art") or abd.has("source") or abd.has("tags"):
				return {"known": true, "art_def": abd.duplicate(true)}
			return {"known": true, "art_def": {}}
	return {"known": false, "art_def": {}}


func _resolve_phu_bao_pattern(c: Character, tier: int, explicit_pattern: String = "") -> Dictionary:
	if c == null:
		return {"ok": false, "pattern_id": ""}
	if explicit_pattern != "":
		if not c.has_talisman_pattern(explicit_pattern):
			return {"ok": false, "pattern_id": explicit_pattern}
		for t_chk in [2, 3, 4]:
			if explicit_pattern.ends_with("_t%d" % t_chk) and t_chk != tier:
				return {"ok": false, "pattern_id": explicit_pattern}
		return {"ok": true, "pattern_id": explicit_pattern}
	for cand in ["phu_bao_t%d" % tier, "pb_t%d" % tier, "phu_bao"]:
		if c.has_talisman_pattern(cand):
			return {"ok": true, "pattern_id": cand}
	return {"ok": false, "pattern_id": "phu_bao_t%d" % tier}


## Pure-peek preview for multi-season Phù Bảo sealing (Pillar 2, ADR-0006, Rule 5d, F5).
## Validates all pre-flight gates without mutating `WorldDB`, `Character`, or `rng`.
func preview_seal_phu_bao(
	c: Character,
	sheet: StatSheet,
	tier: int,
	art_id: String,
	opts: Dictionary = {}
) -> Dictionary:
	var cfg: Dictionary = config()
	var pb_cfg: Dictionary = phu_bao_config()
	var min_realm: int = int(pb_cfg.get("min_realm", 2))
	var min_pb_lv: int = int(pb_cfg.get("min_level", 5))
	var min_lv_by_tier: Array = cfg.get("min_level_by_tier", [0, 2, 4, 6, 8])
	var min_rs: Array = cfg.get("min_rarity", [1, 2, 3, 4, 4])

	var refusal_code: String = ""
	var refusal_reason: String = ""

	if bool(opts.get("look_only", false)) or bool(opts.get("event_waiting", false)) or bool(opts.get("pending_mercy", false)):
		refusal_code = "look_only_lock"
		refusal_reason = "locked while a blocking decision is waiting"
	elif opts.has("season_time_used") and InteractionRules.focus_yield_share(float(opts.season_time_used)) + 1e-6 < FOCUS_TIME_REQUIRED:
		refusal_code = "focus_low"
		refusal_reason = "requires at least 50%% season focus remaining"
	var max_pb_r: int = maxi(min_realm, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else 4
	if c == null:
		refusal_code = "no_character"
		refusal_reason = "no character provided"
	elif bool(opts.get("enforce_player_only", true)) and not c.is_player:
		refusal_code = "player_only"
		refusal_reason = "only the player may seal a Phù Bảo"
	elif c.sealing_job != null:
		refusal_code = "sealing_already_active"
		refusal_reason = "a Phù Bảo sealing job is already in progress"
	elif c.sealing_exhaustion_seasons > 0:
		refusal_code = "sealing_exhausted"
		refusal_reason = "Sealing Exhaustion active (%d season(s) remaining)" % c.sealing_exhaustion_seasons
	elif c.realm_index < min_realm:
		refusal_code = "realm_too_low"
		refusal_reason = "Phù Bảo sealing requires Core Formation (realm %d+)" % min_realm
	elif tier < min_realm or tier > max_pb_r:
		refusal_code = "invalid_tier"
		refusal_reason = "Phù Bảo tier %d is outside %d..%d" % [tier, min_realm, max_pb_r]
	elif tier > c.realm_index:
		refusal_code = "realm_too_low"
		refusal_reason = "Tier %d Phù Bảo requires realm %d" % [tier, tier]

	var eff_tier: int = clampi(tier, min_realm, max_pb_r)
	var tier_lv_req: int = int(min_lv_by_tier[clampi(eff_tier, 0, min_lv_by_tier.size() - 1)])
	var req_lv: int = maxi(min_pb_lv, tier_lv_req)
	if refusal_code == "" and c != null and c.skill_level(skill()) < req_lv:
		refusal_code = "skill_too_low"
		refusal_reason = "Tier %d Phù Bảo sealing needs Phù Đạo level %d" % [eff_tier, req_lv]

	var pat_chk: Dictionary = _resolve_phu_bao_pattern(c, eff_tier, str(opts.get("pattern_id", "")))
	var pattern_id: String = str(pat_chk.pattern_id)
	if refusal_code == "" and not bool(pat_chk.ok):
		refusal_code = "pattern_required"
		refusal_reason = "Tier %d Phù Bảo requires learning its pattern first" % eff_tier

	var art_res: Dictionary = resolve_known_art(c, art_id, opts)
	var art_def: Dictionary = Dictionary(art_res.get("art_def", {}))
	var sealed_el: String = art_sealed_element(_gd, art_def) if not art_def.is_empty() else ""
	if refusal_code == "":
		if not bool(art_res.known) or art_def.is_empty():
			refusal_code = "art_not_known"
			refusal_reason = "sealed art '%s' is not a known art" % art_id
		else:
			var wl: Dictionary = is_sealable_art(art_def)
			if not bool(wl.ok):
				refusal_code = str(wl.reason_key)
				refusal_reason = str(wl.reason)

	var v_pb: int = phu_bao_v_req(eff_tier)
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])
	var ink_pb: int = phu_bao_ink_cost(eff_tier)
	var seasons_req: int = phu_bao_seasons_for(eff_tier)
	var v_q0: int = phu_bao_full_value(eff_tier)

	var mat_opts: Dictionary = opts.duplicate()
	mat_opts["v_req"] = v_pb
	mat_opts["min_rarity"] = min_r
	mat_opts["element"] = sealed_el

	var explicit_inputs: bool = (
		opts.has("material_ids")
		or opts.has("materials")
		or opts.has("catalyst_id")
		or opts.has("catalyst")
		or opts.has("catalyst_ids")
	)
	var mat_res: Dictionary
	if explicit_inputs:
		var raw_mats: Variant = opts.get("material_ids", opts.get("materials", []))
		var raw_cat: Variant = opts.get("catalyst_id", opts.get("catalyst", opts.get("catalyst_ids", null)))
		mat_res = validate_inputs(c, "", eff_tier, raw_mats, raw_cat, mat_opts)
	else:
		mat_res = smart_pick_inputs(c, "", eff_tier, mat_opts)

	if refusal_code == "" and not bool(mat_res.ok):
		refusal_code = str(mat_res.get("code", "insufficient_materials"))
		refusal_reason = str(mat_res.get("reason", "insufficient structural materials"))

	if refusal_code == "" and c != null and c.linh_thach < ink_pb:
		refusal_code = "insufficient_ink"
		refusal_reason = "needs %d linh thạch of escrowed ink; you have %d" % [ink_pb, c.linh_thach]

	var succ_opts: Dictionary = opts.duplicate()
	succ_opts["is_phu_bao"] = true
	succ_opts["sealed_element"] = sealed_el
	var success_bd: Breakdown = success_chance(c, sheet, "", eff_tier, succ_opts)
	var tp: float = sheet.total("talisman_power_pct") if sheet != null else 0.0
	var cur_lv: int = c.skill_level(skill()) if c != null else 0
	var preview_l4: int = phu_bao_sealed_l4_pts(cur_lv, tp)

	return {
		"ok": refusal_code == "",
		"code": refusal_code,
		"reason": refusal_reason,
		"tier": eff_tier,
		"sealed_art_id": art_id,
		"sealed_element": sealed_el,
		"pattern_id": pattern_id,
		"seasons": seasons_req,
		"ink": ink_pb,
		"v_req": v_pb,
		"v_struct": int(mat_res.get("v_struct", 0)),
		"v_cat": int(mat_res.get("v_cat", 0)),
		"surplus": int(mat_res.get("surplus", 0)),
		"materials": Array(mat_res.get("materials", [])),
		"catalyst": Dictionary(mat_res.get("catalyst", {})),
		"origin_market": str(mat_res.get("origin_market", "")),
		"success_breakdown": success_bd,
		"success_pct": success_bd.total,
		"p_draw": success_bd.total / 100.0,
		"sealed_l4_pts": preview_l4,
		"v_q0": v_q0,
		"exhaustion_success": phu_bao_exhaustion_seasons(true),
		"exhaustion_fail": phu_bao_exhaustion_seasons(false),
		"warnings": Array(mat_res.get("warnings", [])),
	}


## Starts a multi-season Phù Bảo sealing escrow (Rule 5d, F5, AC-TL-12a):
## splits exact submitted quantities into dedicated `reserved: true` (`reserved_reason: "talisman_sealing"`)
## item records, moves `ink_pb` from `c.linh_thach` into `sealing_job.reserved_ink` (0 `MoneyLedger` burn yet,
## ΔM == 0), and writes the persisted 8-field `c.sealing_job`.
func begin_sealing(
	c: Character,
	sheet: StatSheet,
	tier: int,
	art_id: String,
	opts: Dictionary = {}
) -> Dictionary:
	var pv: Dictionary = preview_seal_phu_bao(c, sheet, tier, art_id, opts)
	if not bool(pv.ok):
		return {
			"ok": false,
			"code": str(pv.code),
			"reason": str(pv.reason),
			"message": "Cannot begin sealing: %s." % str(pv.reason),
			"preview": pv,
		}

	var reserved_ids: Array = _split_and_reserve_inputs(c, Array(pv.materials), Dictionary(pv.catalyst))
	var ink_pb: int = int(pv.ink)
	c.linh_thach -= ink_pb
	c.sealing_job = {
		"tier": int(pv.tier),
		"sealed_art_id": art_id,
		"sealed_element": str(pv.sealed_element),
		"pattern_id": str(pv.pattern_id),
		"seasons_remaining": int(pv.seasons),
		"reserved_ink": ink_pb,
		"reserved_items": reserved_ids,
		"pending_resolution": false,
	}
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"sealing_job": Character.normalize_sealing_job(c.sealing_job),
		"preview": pv,
		"message": "Started sealing Tier %d Phù Bảo (%s): %d season(s), %d LT escrowed." % [
			int(pv.tier), art_id, int(pv.seasons), ink_pb
		],
	}


## Transitions an active `sealing_job` to `Cancelled` BEFORE `Drawn` (voluntary cancel or death hook):
## atomically restores `reserved_ink` to `c.linh_thach` (ΔM == 0), unflags `reserved: false` and re-merges
## `reserved_items` by canonical 8-key `stack_key`, clears `c.sealing_job = null`, burns 0 ink,
## and applies 0 `Sealing Exhaustion`.
func cancel_sealing(c: Character) -> Dictionary:
	if c == null or c.sealing_job == null or not (c.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_sealing_job",
			"reason": "no active sealing job",
			"restored_ink": 0,
			"restored_items": [],
			"message": "No active Phù Bảo sealing job to cancel.",
		}
	var job: Dictionary = c.sealing_job as Dictionary
	var restored_ink: int = maxi(0, int(job.get("reserved_ink", 0)))
	var reserved_ids: Array = Array(job.get("reserved_items", [])).duplicate()
	c.linh_thach += restored_ink
	job["reserved_ink"] = 0
	var restored_items: Array = unflag_and_remerge_reserved_items(_db, c.id, reserved_ids)
	c.sealing_job = null
	return {
		"ok": true,
		"code": "",
		"reason": "",
		"restored_ink": restored_ink,
		"restored_items": restored_items,
		"message": "Cancelled Phù Bảo sealing: restored %d LT and released reserved materials." % restored_ink,
	}


## Resolves a completed Phù Bảo `sealing_job` into `Drawn` -> `Succeeded | Failed` (Rule 5d, F5, AC-TL-12a).
## Reads LIVE sealer stats (`sheet`, `talisman_power_pct`, `phu_luc` level) at `Drawn`, restores `reserved_ink`
## to `c.linh_thach` FIRST, consumes `reserved_items`, burns `ink_net` ONCE via
## `MoneyLedger.player_pay(..., "burn_craft")`, clears `c.sealing_job = null`, awards F6 mastery XP,
## and applies `Sealing Exhaustion` (`4` full seasons on success, `2` on fail).
func resolve_sealing(
	c: Character,
	sheet: StatSheet,
	rng: RandomNumberGenerator,
	opts: Dictionary = {}
) -> Dictionary:
	if c == null or c.sealing_job == null or not (c.sealing_job is Dictionary):
		return {
			"ok": false,
			"code": "no_sealing_job",
			"reason": "no active sealing job",
			"message": "No active Phù Bảo sealing job to resolve.",
		}
	var job: Dictionary = (c.sealing_job as Dictionary).duplicate(true)
	var cfg: Dictionary = config()
	var max_pb_r: int = maxi(2, _gd.realms().size() - 1) if (_gd != null and not _gd.realms().is_empty()) else 4
	var tier: int = clampi(int(job.get("tier", 2)), 2, max_pb_r)
	var art_id: String = str(job.get("sealed_art_id", ""))
	var sealed_el: String = str(job.get("sealed_element", ""))
	var pattern_id: String = str(job.get("pattern_id", ""))
	var reserved_ink: int = maxi(0, int(job.get("reserved_ink", 0)))
	var reserved_ids: Array = Array(job.get("reserved_items", [])).duplicate()

	# Compute Trade Goods Formula I origin_market BEFORE consuming reserved items.
	var mat_entries: Array = []
	for raw_rid in reserved_ids:
		var rid: String = str(raw_rid)
		var rit: Dictionary = _db.get_record("items", rid) if _db != null else {}
		if not rit.is_empty():
			mat_entries.append({"id": rid, "take": maxi(1, int(rit.get("qty", 1)))})
	var origin_mkt: String = origin_market_of_inputs(c, mat_entries, {}, str(opts.get("current_market", "")))

	# 1. Restore escrowed reserved_ink FIRST and clear sealing_job (mandatory Formula H escrow order).
	c.linh_thach += reserved_ink
	c.sealing_job = null

	# 2. Consume reserved material/catalyst records.
	for raw_rid in reserved_ids:
		var rid: String = str(raw_rid)
		if _db != null and _db.has_record("items", rid):
			_db.remove("items", rid)

	# 3. Evaluate LIVE sealer stats at Drawn (F1 draw odds + smooth asymptotic sealed_l4_pts).
	var succ_opts: Dictionary = opts.duplicate()
	succ_opts["is_phu_bao"] = true
	succ_opts["sealed_element"] = sealed_el
	var success_bd: Breakdown = success_chance(c, sheet, "", tier, succ_opts)
	var p_draw: float = success_bd.total / 100.0
	var cur_lv: int = c.skill_level(skill())
	var live_tp: float = sheet.total("talisman_power_pct") if sheet != null else 0.0
	var sealed_l4: int = phu_bao_sealed_l4_pts(cur_lv, live_tp)
	var callig: bool = has_calligrapher(c)

	# 4. Deterministic F1 draw roll (ADR-0002; no altar/crit/calligrapher bonus yields on Phù Bảo).
	var roll: float = rng.randf()
	var success: bool = roll < p_draw

	# 5. Burn ink_net ONCE via MoneyLedger.player_pay(..., "burn_craft") (gap == 0).
	var fail_refund_frac: float = float(cfg.get("calligrapher_fail_refund", 0.50))
	var ink_fail_refund: int = int(floor(fail_refund_frac * float(reserved_ink))) if ((not success) and callig) else 0
	var ink_net: int = reserved_ink if success else maxi(1, reserved_ink - ink_fail_refund)
	if reserved_ink > 0:
		MoneyLedger.player_pay(_db, c, "", ink_net, "burn_craft")
	else:
		ink_net = 0

	# 6. Create 1 non-merging Phù Bảo instance on success.
	var item_id: String = ""
	if success:
		var pb_item: Dictionary = _items.phu_bao(tier, art_id, sealed_el, sealed_l4, c.id, {
			"origin_market": origin_mkt,
			"owner_id": c.id,
			"blind_auto_arm": true,
		})
		item_id = _db.add("items", pb_item)

	# 7. Award F6 mastery XP (is_phu_bao = true).
	var skill_id: String = skill()
	var xp_gain: int = xp_for_draw({}, tier, success, cur_lv, true)
	var levels_gained: int = c.add_skill_xp(
		skill_id,
		float(xp_gain),
		float(cfg.get("xp_per_level", 100)),
		int(cfg.get("max_level", 9))
	)

	# 8. Apply Sealing Exhaustion AFTER the final season tick has already completed (4 success / 2 fail).
	var exh_seasons: int = phu_bao_exhaustion_seasons(success)
	c.sealing_exhaustion_seasons = exh_seasons

	var msg: String
	if success:
		msg = "Sealed Tier %d Phù Bảo (%s, +%d L4, 3/3 charges, %d LT ink); Sealing Exhaustion: %d seasons." % [
			tier, art_id, sealed_l4, ink_net, exh_seasons
		]
	else:
		var refund_note: String = (" (%d LT saved by Calligrapher)" % ink_fail_refund) if ink_fail_refund > 0 else ""
		msg = "Phù Bảo sealing failed (%.1f%% vs roll %.1f%%): %d LT burned%s; +%d XP; Sealing Exhaustion: %d seasons." % [
			p_draw * 100.0, roll * 100.0, ink_net, refund_note, xp_gain, exh_seasons
		]
	if levels_gained > 0:
		msg += " Phù Đạo rises to level %d." % c.skill_level(skill_id)

	return {
		"ok": true,
		"code": "",
		"reason": "",
		"success": success,
		"tier": tier,
		"sealed_art_id": art_id,
		"sealed_element": sealed_el,
		"pattern_id": pattern_id,
		"sealed_l4_pts": sealed_l4,
		"item_id": item_id,
		"origin_market": origin_mkt,
		"chance": p_draw * 100.0,
		"p_draw": p_draw,
		"roll": roll,
		"ink": reserved_ink,
		"ink_net": ink_net,
		"ink_fail_refund": ink_fail_refund,
		"xp_gain": xp_gain,
		"levels": levels_gained,
		"exhaustion_seasons": exh_seasons,
		"message": msg,
	}


func _split_and_reserve_inputs(c: Character, mat_units: Array, cat_unit: Dictionary) -> Array:
	var to_take: Dictionary = {}
	var order: Array[String] = []
	for raw in mat_units:
		if not (raw is Dictionary):
			continue
		var u: Dictionary = raw as Dictionary
		var iid: String = str(u.get("id", ""))
		var take: int = int(u.get("take", u.get("qty", 0)))
		if iid == "" or take <= 0:
			continue
		if not to_take.has(iid):
			order.append(iid)
		to_take[iid] = int(to_take.get(iid, 0)) + take
	if not cat_unit.is_empty():
		var cid: String = str(cat_unit.get("id", ""))
		var ctake: int = int(cat_unit.get("take", cat_unit.get("qty", 1)))
		if cid != "" and ctake > 0:
			if not to_take.has(cid):
				order.append(cid)
			to_take[cid] = int(to_take.get(cid, 0)) + ctake

	var reserved_ids: Array = []
	for iid in order:
		var take: int = int(to_take[iid])
		var it: Dictionary = _db.get_record("items", iid)
		if it.is_empty() or take <= 0:
			continue
		var have: int = int(it.get("qty", 1))
		if take < have:
			it["qty"] = have - take
			var split_rec: Dictionary = it.duplicate(true)
			split_rec.erase("id")
			split_rec["qty"] = take
			split_rec["owner_id"] = c.id
			split_rec["reserved"] = true
			split_rec["reserved_reason"] = RESERVED_REASON_SEALING
			var new_id: String = _db.add("items", split_rec)
			reserved_ids.append(new_id)
		else:
			it["reserved"] = true
			it["reserved_reason"] = RESERVED_REASON_SEALING
			reserved_ids.append(iid)
	return reserved_ids


## Unflags `reserved = false` (erasing `reserved_reason`) on every valid item in [param item_ids] owned by
## [param owner_id] and re-merges stackable items into matching inventory stacks by canonical 8-key `stack_key`.
## Non-stackable items (including `is_phu_bao: true` and `herb` records) are unflagged in place.
static func unflag_and_remerge_reserved_items(db: WorldDB, owner_id: String, item_ids: Array) -> Array:
	var surviving: Array = []
	if db == null or owner_id == "":
		return surviving
	var seen: Dictionary = {}
	for raw_id in item_ids:
		var rid: String = str(raw_id)
		if rid == "" or seen.has(rid):
			continue
		seen[rid] = true
		var it: Dictionary = db.get_record("items", rid)
		if it.is_empty() or str(it.get("owner_id", "")) != owner_id:
			continue
		it["reserved"] = false
		it.erase("reserved_reason")
		var merged_into: String = ""
		if ItemFactory.is_stackable(it):
			for other in db.items_of(owner_id):
				var oid: String = str(other.get("id", ""))
				if oid == rid or oid == "":
					continue
				if ItemFactory.can_stack(other, it):
					other["qty"] = int(other.get("qty", 1)) + int(it.get("qty", 1))
					db.remove("items", rid)
					merged_into = oid
					break
		var final_id: String = merged_into if merged_into != "" else rid
		if not surviving.has(final_id):
			surviving.append(final_id)
	return surviving


## Load-time orphan sanitizer (talismans.md Rule 5d, AC-TL-18, ADR-0011):
## heals stray `reserved: true` talisman-sealing items and stray `reserved_ink > 0` when `sealing_job == null`,
## unflagging/re-merging items by `stack_key` and restoring stray ink onto `rec["linh_thach"]` (`gap == 0`).
## Idempotent. Returns `{restored_ink: int, sanitized_items: Array, warning: String}`.
static func sanitize_orphaned_sealing(db: WorldDB, rec: Dictionary, extra_stray_ink: int = 0) -> Dictionary:
	var out := {"restored_ink": 0, "sanitized_items": [], "warning": ""}
	if db == null or rec.is_empty():
		return out
	var pid: String = str(rec.get("id", ""))
	if pid == "":
		return out

	rec["sealing_job"] = Character.normalize_sealing_job(rec.get("sealing_job", null))
	var has_job: bool = rec["sealing_job"] is Dictionary
	var active_ids: Dictionary = {}
	if has_job:
		for raw_id in Array((rec["sealing_job"] as Dictionary).get("reserved_items", [])):
			active_ids[str(raw_id)] = true

	var stray_ink: int = 0
	if not has_job:
		stray_ink += maxi(0, int(rec.get("reserved_ink", 0))) + maxi(0, extra_stray_ink)
		if rec.has("reserved_ink"):
			rec.erase("reserved_ink")
		if stray_ink > 0:
			db.sync_purse(pid)
			rec["linh_thach"] = int(rec.get("linh_thach", 0)) + stray_ink
			db.put("people", rec)

	var orphan_ids: Array = []
	for it in db.items_of(pid):
		if not bool(it.get("reserved", false)):
			continue
		var iid: String = str(it.get("id", ""))
		if active_ids.has(iid):
			continue
		var reason: String = str(it.get("reserved_reason", ""))
		var is_sealing_orphan: bool = (
			reason == RESERVED_REASON_SEALING
			or (
				not has_job
				and reason == ""
				and not it.has("auction_id")
				and str(it.get("kind", "")) in ["material", "herb", "talisman"]
			)
		)
		if is_sealing_orphan:
			orphan_ids.append(iid)

	var restored_items: Array = []
	if not orphan_ids.is_empty():
		restored_items = unflag_and_remerge_reserved_items(db, pid, orphan_ids)

	if stray_ink > 0 or not orphan_ids.is_empty():
		var warn: String = "Sanitized orphaned talisman sealing state on '%s' (restored %d LT, unflagged %d item(s))." % [
			pid, stray_ink, orphan_ids.size()
		]
		out["restored_ink"] = stray_ink
		out["sanitized_items"] = restored_items
		out["warning"] = warn
	return out


## Additive idempotent SAVE_VERSION = 3 legacy talisman item migration (AC-TL-18, ADR-0011):
## migrates legacy scaled stacks (`hoa_cau`, `kim_cuong`, etc.) lacking `tier` to `tier = 0`,
## fixed-tier stacks (`than_hanh -> 1`, `an_than -> 1`, `suc_dia -> 2`, `pha_canh -> 2`) to their
## authored `fixed_tier`, preserves exact `qty`, coerces integer fields, and defaults `blind_auto_arm = true`
## on migrated/looted `is_phu_bao: true` instances. Returns the count of migrated item records.
static func migrate_legacy_talisman_items(gd: GameData, db: WorldDB, items_factory: ItemFactory) -> int:
	if gd == null or db == null:
		return 0
	const _INT_KEYS := [
		"tier", "rarity", "max_charges", "charges", "sealed_l4_pts",
		"qty", "quality", "v_q0", "value",
	]
	var max_t_mig: int = maxi(0, gd.realms().size() - 1) if (gd != null and not gd.realms().is_empty()) else 4
	var max_pb_mig: int = maxi(2, max_t_mig)
	var migrated: int = 0
	for it in db.all("items"):
		if str(it.get("kind", "")) != "talisman":
			continue
		for k in _INT_KEYS:
			if it.has(k) and typeof(it[k]) == TYPE_FLOAT:
				it[k] = int(it[k])
		if bool(it.get("is_phu_bao", false)):
			var changed_pb: bool = false
			var t_pb: int = clampi(int(it.get("tier", 2)), 2, max_pb_mig)
			if not it.has("tier") or typeof(it["tier"]) != TYPE_INT or int(it["tier"]) != t_pb:
				it["tier"] = t_pb
				changed_pb = true
			if not it.has("rarity") or typeof(it["rarity"]) != TYPE_INT:
				it["rarity"] = t_pb + 2
				changed_pb = true
			if not it.has("max_charges") or typeof(it["max_charges"]) != TYPE_INT:
				it["max_charges"] = maxi(1, int(it.get("max_charges", 3)))
				changed_pb = true
			elif int(it["max_charges"]) < 1:
				it["max_charges"] = 1
			if not it.has("charges") or typeof(it["charges"]) != TYPE_INT:
				it["charges"] = clampi(int(it.get("charges", int(it["max_charges"]))), 0, int(it["max_charges"]))
				changed_pb = true
			else:
				it["charges"] = clampi(int(it["charges"]), 0, int(it["max_charges"]))
			if not it.has("sealed_l4_pts") or typeof(it["sealed_l4_pts"]) != TYPE_INT:
				var def_l4: int = int(gd.file(CONFIG_FILE).get("phu_bao", {}).get("default_loot_l4_pts", 15))
				it["sealed_l4_pts"] = int(it.get("sealed_l4_pts", def_l4))
				changed_pb = true
			if not it.has("blind_auto_arm"):
				it["blind_auto_arm"] = true
				changed_pb = true
			else:
				it["blind_auto_arm"] = bool(it["blind_auto_arm"])
			if not it.has("default_guard"):
				it["default_guard"] = "own_health_pct <= 50"
				changed_pb = true
			if not it.has("qty") or typeof(it["qty"]) != TYPE_INT or int(it["qty"]) != 1:
				it["qty"] = 1
				changed_pb = true
			if not it.has("quality") or typeof(it["quality"]) != TYPE_INT:
				it["quality"] = 0
				changed_pb = true
			if not it.has("bound"):
				it["bound"] = false
				changed_pb = true
			if not it.has("reserved"):
				it["reserved"] = false
				changed_pb = true
			if not it.has("origin_market"):
				it["origin_market"] = ""
				changed_pb = true
			if items_factory != null:
				if not it.has("v_q0") or typeof(it["v_q0"]) != TYPE_INT or int(it.get("v_q0", 0)) <= 0:
					var pb_cfg: Dictionary = gd.file(CONFIG_FILE).get("phu_bao", {})
					var scales: Array = gd.file(CONFIG_FILE).get("talisman_value_scale", [1, 6, 35, 200, 1200])
					var sc: float = float(scales[clampi(t_pb, 0, scales.size() - 1)])
					it["v_q0"] = round_half_up(float(pb_cfg.get("base_value", 60)) * sc) * int(it["max_charges"])
					changed_pb = true
				if not it.has("value") or typeof(it["value"]) != TYPE_INT or int(it.get("value", 0)) <= 0:
					it["value"] = items_factory.phu_bao_value(it)
					changed_pb = true
			if changed_pb:
				migrated += 1
			continue

		var tpl: String = str(it.get("template", ""))
		var d: Dictionary = def_of(gd, tpl)
		var changed: bool = false
		var want_tier: int = 0
		if str(d.get("tier_mode", "scaled")) == "fixed" and d.get("fixed_tier", null) != null:
			want_tier = clampi(int(d.fixed_tier), 0, max_t_mig)
		elif it.has("tier") and it.get("tier", null) != null:
			want_tier = clampi(int(it["tier"]), 0, max_t_mig)
		else:
			want_tier = 0
		if not it.has("tier") or typeof(it["tier"]) != TYPE_INT or int(it["tier"]) != want_tier:
			it["tier"] = want_tier
			changed = true
		var qty_i: int = maxi(1, int(it.get("qty", 1)))
		if not it.has("qty") or typeof(it["qty"]) != TYPE_INT or int(it["qty"]) != qty_i:
			it["qty"] = qty_i
			changed = true
		if not it.has("quality") or typeof(it["quality"]) != TYPE_INT:
			it["quality"] = int(it.get("quality", 0))
			changed = true
		if not it.has("bound"):
			it["bound"] = false
			changed = true
		if not it.has("reserved"):
			it["reserved"] = false
			changed = true
		if not it.has("origin_market"):
			it["origin_market"] = ""
			changed = true
		if items_factory != null:
			if not it.has("value") or typeof(it["value"]) != TYPE_INT or int(it.get("value", 0)) <= 0:
				it["value"] = items_factory.talisman_value(it)
				changed = true
		if changed:
			migrated += 1
	return migrated


# ==============================================================================
# M1 Talismans Story 004: Combat Pouch Slotting, Lints, W4 Separation,
# Fight-Start Prep, Phù Bảo Combat Compile, & Post-Fight Settlement
# ==============================================================================

## Total non-reserved, non-Phù-Bảo units of ([param template_id], [param tier]) owned by [param owner_id]
## across all stacks (pooled across `bound` and `origin_market`).
static func owned_talisman_qty(db: WorldDB, owner_id: String, template_id: String, tier: int = -1) -> int:
	if db == null or owner_id == "" or template_id == "":
		return 0
	var total: int = 0
	for it in db.items_of(owner_id):
		if str(it.get("kind", "")) != "talisman" or bool(it.get("is_phu_bao", false)) or bool(it.get("reserved", false)):
			continue
		if str(it.get("template", "")) != template_id:
			continue
		if tier >= 0 and int(it.get("tier", 0)) != tier:
			continue
		total += maxi(0, int(it.get("qty", 0)))
	return total


## F4 per-fight stock cap: `base_stock + max(0, floor(talisman_stock))` (negative `talisman_stock` floors at `0`).
static func fight_stock_cap(sheet: StatSheet, gd: GameData) -> int:
	var base_stock: int = int(gd.file(CONFIG_FILE).get("base_stock", 3)) if gd != null else 3
	var extra: int = 0
	if sheet != null:
		extra = maxi(0, int(floor(sheet.total("talisman_stock"))))
	return maxi(1, base_stock + extra)


## F4 per-fight usable firing cap: `min(max(0, owned_qty), fight_stock_cap)`.
static func usable_in_fight(db: WorldDB, owner_id: String, template_id: String, tier: int,
		sheet: StatSheet, gd: GameData) -> int:
	var owned: int = owned_talisman_qty(db, owner_id, template_id, tier)
	return mini(maxi(0, owned), fight_stock_cap(sheet, gd))


## Maps a human/GDD default guard string into engine condition dictionaries.
static func parse_default_guard(guard_text: String) -> Array:
	var s: String = guard_text.strip_edges().to_lower()
	if s == "" or s == "none" or s == "always":
		return []
	if s.contains("cleansable"):
		return [{"read": "own.cleansable", "op": ">=", "value": 1.0}]
	if s.contains("spiritual") or s.contains("qi") or s.contains("linh"):
		var thr_q: float = _extract_guard_pct(s, 0.50)
		return [{"read": "own.qi_share", "op": "<=", "value": thr_q}]
	if s.contains("health") or s.contains("hp"):
		var thr_h: float = _extract_guard_pct(s, 0.50)
		return [{"read": "own.hp_share", "op": "<=", "value": thr_h}]
	return []


static func _extract_guard_pct(s: String, fallback: float) -> float:
	var re := RegEx.new()
	re.compile("(\\d+(?:\\.\\d+)?)")
	var m: RegExMatch = re.search(s)
	if m == null:
		return fallback
	var v: float = float(m.get_string(1))
	return v / 100.0 if v > 1.0 else v


## Slots a normal combat talisman ([param template_id], [param tier]) into [param c]'s Combat Pouch.
## Enforces Look-only lock (`opts.lock_active`), `tier <= c.realm_index` for scaled templates, unique template
## across ordinary + `free_slots[talisman]` combined, owned qty >= 1, and eligible category (`slotted_combat`
## or `dual_use_combat`). Returns `{ok, reason, slot}`.
static func slot_combat_talisman(db: WorldDB, c: Character, gd: GameData, template_id: String, tier: int,
		opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("lock_active", false)):
		return {"ok": false, "reason": "Look-only lock active: cannot edit Combat Pouch while a blocking event is pending."}
	if c == null or gd == null:
		return {"ok": false, "reason": "missing character or game data"}
	var d: Dictionary = def_of(gd, template_id)
	if d.is_empty():
		return {"ok": false, "reason": "unknown talisman template '%s'" % template_id}
	var cat: String = str(d.get("category", ""))
	if cat != "slotted_combat" and not bool(d.get("dual_use_combat", false)):
		return {"ok": false, "reason": "template '%s' cannot be slotted in Combat Pouch" % template_id}
	var is_fixed: bool = str(d.get("tier_mode", "scaled")) == "fixed"
	var max_t_sl: int = maxi(0, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	var eff_tier: int = int(d.get("fixed_tier", tier)) if is_fixed else tier
	if eff_tier < 0 or eff_tier > max_t_sl:
		return {"ok": false, "reason": "tier %d out of range 0..%d" % [eff_tier, max_t_sl]}
	if not is_fixed and eff_tier > c.realm_index:
		return {"ok": false, "reason": "scaled combat talisman tier %d exceeds wielder realm %d" % [eff_tier, c.realm_index]}
	for raw_st in c.slotted_talismans:
		if raw_st is Dictionary and str((raw_st as Dictionary).get("template", "")) == template_id:
			return {"ok": false, "reason": "duplicate template '%s' already slotted in loadout" % template_id}
	if db != null and not bool(opts.get("skip_owned_check", false)):
		if owned_talisman_qty(db, c.id, template_id, eff_tier) <= 0:
			return {"ok": false, "reason": "no owned units of %s (tier %d)" % [template_id, eff_tier]}
	var guard_spec: Array = []
	if opts.has("guard_spec") and opts["guard_spec"] is Array:
		guard_spec = (opts["guard_spec"] as Array).duplicate(true)
	else:
		var aspec: Dictionary = d.get("art_spec", {}) as Dictionary if d.get("art_spec") is Dictionary else {}
		guard_spec = parse_default_guard(str(aspec.get("default_guard", "")))
	var entry: Dictionary = Character.normalize_slotted_talisman({
		"template": template_id,
		"tier": eff_tier,
		"guard_spec": guard_spec,
		"free_slot": bool(opts.get("free_slot", false)),
	})
	c.slotted_talismans.append(entry)
	return {"ok": true, "reason": "", "slot": entry}


## Unslots a normal combat talisman by [param template_id]. Returns `{ok, removed, terminal_state}`.
static func unslot_combat_talisman(c: Character, template_id: String, reason: String = "manual") -> Dictionary:
	if c == null:
		return {"ok": false, "removed": false, "terminal_state": ""}
	var kept: Array = []
	var removed := false
	for raw_st in c.slotted_talismans:
		if raw_st is Dictionary and str((raw_st as Dictionary).get("template", "")) == template_id:
			removed = true
		else:
			kept.append(raw_st)
	c.slotted_talismans = kept
	var term: String = "Sold" if reason == "sold" else ("Exhausted" if reason == "exhausted" else "Unslotted")
	return {"ok": removed, "removed": removed, "terminal_state": term}


## Slots a Phù Bảo item ([param item_id]) into [param c]'s Combat Pouch.
## Enforces Look-only lock, max 1 Phù Bảo across ordinary + `free_slots[talisman]`, owned `is_phu_bao: true` item
## with `charges >= 1`. Returns `{ok, reason, slot}`.
static func slot_phu_bao(db: WorldDB, c: Character, item_id: String, opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("lock_active", false)):
		return {"ok": false, "reason": "Look-only lock active: cannot slot Phù Bảo while a blocking event is pending."}
	if c == null or db == null or item_id == "":
		return {"ok": false, "reason": "invalid character, database, or item_id"}
	if not c.slotted_phu_bao.is_empty() and str(c.slotted_phu_bao.get("item_id", "")) != "":
		return {"ok": false, "reason": "max 1 Phù Bảo may be slotted per loadout"}
	var it: Dictionary = db.get_record("items", item_id)
	if it.is_empty() or str(it.get("owner_id", "")) != c.id:
		return {"ok": false, "reason": "Phù Bảo item '%s' not owned by character" % item_id}
	if not bool(it.get("is_phu_bao", false)):
		return {"ok": false, "reason": "item '%s' is not a Phù Bảo" % item_id}
	if bool(it.get("reserved", false)):
		return {"ok": false, "reason": "reserved item cannot be slotted"}
	if int(it.get("charges", 0)) <= 0:
		return {"ok": false, "reason": "Phù Bảo has 0 charges remaining"}
	var guard_spec: Array = []
	if opts.has("guard_spec") and opts["guard_spec"] is Array:
		guard_spec = (opts["guard_spec"] as Array).duplicate(true)
	else:
		guard_spec = parse_default_guard(str(it.get("default_guard", "own_health_pct <= 50")))
	var baa: bool = bool(opts.get("blind_auto_arm", it.get("blind_auto_arm", true)))
	c.slotted_phu_bao = Character.normalize_slotted_phu_bao({
		"item_id": item_id,
		"guard_spec": guard_spec,
		"blind_auto_arm": baa,
		"free_slot": bool(opts.get("free_slot", false)),
	})
	return {"ok": true, "reason": "", "slot": c.slotted_phu_bao.duplicate(true)}


## Unslots [param c]'s Phù Bảo. Returns `{ok, removed, terminal_state}`.
static func unslot_phu_bao(c: Character, reason: String = "manual") -> Dictionary:
	if c == null or c.slotted_phu_bao.is_empty():
		return {"ok": false, "removed": false, "terminal_state": ""}
	c.slotted_phu_bao = {}
	var term: String = "Sold" if reason == "sold" else ("Exhausted" if reason == "exhausted" else "Unslotted")
	return {"ok": true, "removed": true, "terminal_state": term}


## Toggles persistent `blind_auto_arm` on [param c]'s slotted Phù Bảo (and mirrors onto the WorldDB item).
static func set_phu_bao_blind_auto_arm(db: WorldDB, c: Character, enabled: bool, opts: Dictionary = {}) -> Dictionary:
	if bool(opts.get("lock_active", false)):
		return {"ok": false, "reason": "Look-only lock active: cannot change Blind Auto-Arm while a blocking event is pending."}
	if c == null or c.slotted_phu_bao.is_empty():
		return {"ok": false, "reason": "no Phù Bảo slotted"}
	c.slotted_phu_bao["blind_auto_arm"] = enabled
	var iid: String = str(c.slotted_phu_bao.get("item_id", ""))
	if db != null and iid != "":
		var it: Dictionary = db.get_record("items", iid)
		if not it.is_empty():
			it["blind_auto_arm"] = enabled
	return {"ok": true, "blind_auto_arm": enabled}


## Reconciles slotted talismans and Phù Bảo against inventory after sales or external consumption,
## cleanly auto-unslotting emptied entries into terminal `"Sold"` or `"Exhausted"`.
static func sync_slotted_loadout(db: WorldDB, c: Character, sold_item_ids: Array = []) -> Dictionary:
	var events: Array = []
	if db == null or c == null:
		return {"events": events}
	var kept: Array = []
	for raw_st in c.slotted_talismans:
		if not (raw_st is Dictionary):
			continue
		var st: Dictionary = raw_st as Dictionary
		var tpl: String = str(st.get("template", ""))
		var tier: int = int(st.get("tier", 0))
		if owned_talisman_qty(db, c.id, tpl, tier) <= 0:
			var was_sold: bool = not sold_item_ids.is_empty()
			events.append({"kind": "talisman", "template": tpl, "tier": tier, "terminal_state": "Sold" if was_sold else "Exhausted"})
		else:
			kept.append(st)
	c.slotted_talismans = kept
	if not c.slotted_phu_bao.is_empty():
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var it: Dictionary = db.get_record("items", pb_id)
		if it.is_empty() or str(it.get("owner_id", "")) != c.id or int(it.get("charges", 0)) <= 0:
			var was_sold_pb: bool = sold_item_ids.has(pb_id)
			c.slotted_phu_bao = {}
			events.append({"kind": "phu_bao", "item_id": pb_id, "terminal_state": "Sold" if was_sold_pb else "Exhausted"})
	if not c.talisman_pouch.is_empty():
		var kept_pouch: Array = []
		for raw_p in c.talisman_pouch:
			if raw_p is String:
				var pid_item: String = str(raw_p)
				var pit: Dictionary = db.get_record("items", pid_item)
				if not pit.is_empty() and str(pit.get("owner_id", "")) == c.id and int(pit.get("qty", 0)) > 0:
					kept_pouch.append(pid_item)
				else:
					events.append({"kind": "talisman_pouch", "item_id": pid_item, "terminal_state": "Exhausted"})
			else:
				kept_pouch.append(raw_p)
		c.talisman_pouch = kept_pouch
	return {"events": events}


## F3 Talisman Art Lint (`cost_share = 0` amendment to Combat Formulas C):
## verifies `cost_share == 0`, `body_cost_share == 0`, `cooldown in [2, 12]`, and
## `c_art <= 1.0 * (1 + per_cost * talisman_equiv_cost_share) + per_cd * (cooldown - 1)`.
static func talisman_art_lint(c_art: float, cooldown: float, cost_share: float, body_cost_share: float, gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file(CONFIG_FILE) if gd != null else {}
	var eq_cost: float = float(cfg.get("talisman_equiv_cost_share", 0.05))
	var lib_c: Dictionary = gd.file("combat_library").get("constants", {}) if (gd != null and gd.registry.has_file("combat_library")) else {}
	var al: Array = Array(lib_c.get("art_lint", [24.0, 0.25]))
	var per_cost: float = float(al[0]) if al.size() > 0 else 24.0
	var per_cd: float = float(al[1]) if al.size() > 1 else 0.25
	var max_c: float = 1.0 * (1.0 + per_cost * eq_cost) + per_cd * (cooldown - 1.0)
	if absf(cost_share) > 1e-9 or absf(body_cost_share) > 1e-9:
		return {"ok": false, "max_c": max_c, "reason": "talisman art must have cost_share == 0 and body_cost_share == 0"}
	if cooldown < 2.0 - 1e-9 or cooldown > 12.0 + 1e-9:
		return {"ok": false, "max_c": max_c, "reason": "talisman cooldown %.2f outside [2.0, 12.0]" % cooldown}
	if c_art > max_c + 1e-9:
		return {"ok": false, "max_c": max_c, "reason": "c_art %.2f exceeds Talisman Art Lint %.2f" % [c_art, max_c]}
	return {"ok": true, "max_c": max_c, "reason": ""}


## F3 Talisman Ward Lint (`kappa_equiv = talisman_equiv_cost_share = 0.05`):
## verifies `sigma_equiv = s_tal / qi_units <= shield_per_cost * beta_w * kappa_equiv` (`0.1905`) and
## `V_w / C_w <= eps_0 * beta_w * alpha_cast` (`3.8125`).
static func talisman_ward_lint(s_tal: float, cooldown: float, duration: float, gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file(CONFIG_FILE) if gd != null else {}
	var eng_k: Dictionary = gd.file("combat_engine").get("K", {}) if (gd != null and gd.registry.has_file("combat_engine")) else {}
	var kappa_eq: float = float(cfg.get("talisman_equiv_cost_share", 0.05))
	var qi_units: float = float(eng_k.get("qi_units", 26.0))
	var sigma_eq: float = s_tal / maxf(1e-6, qi_units)
	var sigma_max: float = 3.81 * 1.0 * kappa_eq
	var t_ref: float = 30.0
	var casts: float = floor(t_ref / maxf(0.5, cooldown))
	var i_unit: float = 1.6   # reference incoming DPS per U_r
	var v_w: float = casts * minf(s_tal, i_unit * duration)
	var c_w: float = casts * kappa_eq * qi_units
	var ratio: float = v_w / maxf(1e-6, c_w)
	var ratio_max: float = 3.05 * 1.0 * 1.25
	if sigma_eq > sigma_max + 1e-9:
		return {"ok": false, "sigma_equiv": sigma_eq, "ratio": ratio, "reason": "sigma_equiv %.4f > %.4f" % [sigma_eq, sigma_max]}
	if ratio > ratio_max + 1e-9:
		return {"ok": false, "sigma_equiv": sigma_eq, "ratio": ratio, "reason": "V_w/C_w %.4f > %.4f" % [ratio, ratio_max]}
	return {"ok": true, "sigma_equiv": sigma_eq, "ratio": ratio, "reason": ""}


## F3 separated Layer-4 ward multipliers (`W4_standing`, `W4_shield`, `W4_tal_base`, `W4_tal`) with zero leak into
## `Common Ward`, zero illegal `W1`, and zero `talisman_power_pct` double-dip.
## Pass [param huyen_thuan_tier] = `-1` when `huyen_thuan_phu` is not armed.
static func compute_w4_layers(y4_other: float, ws_base: float, w235_over_wref: float, tp: float,
		huyen_thuan_tier: int, gd: GameData) -> Dictionary:
	var cfg: Dictionary = gd.file(CONFIG_FILE) if gd != null else {}
	var prep_pts_arr: Array = Array(cfg.get("prep_base_pts", [12, 16, 20, 25, 30]))
	var floor_mult: float = 1.0 + float(cfg.get("talisman_power_floor_pct", -50.0)) / 100.0
	var prep_tal_pts: float = 0.0
	var prep_pts_eff: float = 0.0
	if huyen_thuan_tier >= 0 and huyen_thuan_tier < prep_pts_arr.size():
		prep_tal_pts = float(prep_pts_arr[huyen_thuan_tier])
		prep_pts_eff = prep_tal_pts * maxf(floor_mult, 1.0 + tp / 100.0)
	var w4_standing: float = 1.0 + minf(150.0, maxf(0.0, y4_other)) / 100.0
	var w4_shield: float = 1.0 + minf(150.0, maxf(0.0, y4_other + prep_pts_eff)) / 100.0
	var w4_tal_base: float = 1.0 + minf(150.0, maxf(0.0, y4_other + prep_tal_pts)) / 100.0
	var w4_tal: float = 1.0 + minf(150.0, maxf(0.0, y4_other + prep_tal_pts + maxf(0.0, tp))) / 100.0
	var base_fac: float = maxf(0.1, 1.0 + ws_base / 100.0) * w235_over_wref
	return {
		"W4_standing": w4_standing,
		"W4_shield": w4_shield,
		"W4_tal_base": w4_tal_base,
		"W4_tal": w4_tal,
		"prep_pts_eff": prep_pts_eff,
		"prep_tal_pts": prep_tal_pts,
		"ws_standing_mult": base_fac * w4_standing,
		"ws_shield_mult": base_fac * w4_shield,
		"ws_tal_mult": base_fac * w4_tal,
		"neg_tp_mult": maxf(floor_mult, 1.0 + tp / 100.0) if tp < 0.0 else 1.0,
	}


## F3 cast-shield HP `S_tal` for `kim_cuong` (or any cast-ward talisman with `s_tal`).
static func compute_kim_cuong_shield(s_tal: float, tier: int, wielder_realm: int, stage_def: float,
		y4_other: float, ws_base: float, w235_over_wref: float, tp: float, huyen_thuan_tier: int,
		gd: GameData, u_table: Array = []) -> float:
	var u_arr: Array = u_table
	if u_arr.is_empty() and gd != null and gd.registry.has_file("combat_engine"):
		u_arr = Array(gd.file("combat_engine").get("U", [6.31, 15.85, 39.81, 100.0, 251.19]))
	if u_arr.is_empty():
		u_arr = [6.31, 15.85, 39.81, 100.0, 251.19]
	var t_clamped: int = clampi(tier, 0, u_arr.size() - 1)
	var stage_eff: float = stage_def if tier == wielder_realm else 1.0
	var s_tal_0: float = s_tal * float(u_arr[t_clamped]) * stage_eff
	var w4: Dictionary = compute_w4_layers(y4_other, ws_base, w235_over_wref, tp, huyen_thuan_tier, gd)
	return s_tal_0 * float(w4.ws_tal_mult) * float(w4.neg_tp_mult)


## Validates Fight-Start Preparation talisman selections (`offense_prep`, `defense_prep`) against `situation`,
## `tier <= c.realm_index`, `huyen_thuan_phu`'s `has_slotted_shield_ward` gate, and inventory ownership.
## In Blind fights (`situation == "blind"`), prep NEVER activates and NEVER consumes (`{ok: true, blind: true}`).
static func validate_fight_prep(db: WorldDB, c: Character, gd: GameData, fight_prep: Dictionary,
		has_shield_ward: bool) -> Dictionary:
	if fight_prep.is_empty() or c == null or gd == null:
		return {"ok": true, "blind": false, "offense": {}, "defense": {}}
	var sit: String = str(fight_prep.get("situation", "foreseen")).to_lower()
	if sit == "blind":
		return {"ok": true, "blind": true, "offense": {}, "defense": {}}
	# Refuse multiple offense or defense prep entries if passed as arrays of length > 1
	for list_k in ["offense_preps", "defense_preps"]:
		if fight_prep.has(list_k) and fight_prep[list_k] is Array and (fight_prep[list_k] as Array).size() > 1:
			return {"ok": false, "reason": "at most 1 Offense Prep and 1 Defense Prep talisman may be armed"}
	var off_res: Dictionary = {}
	var def_res: Dictionary = {}
	for pair in [["offense_prep", "prep_offense"], ["defense_prep", "prep_defense"]]:
		var raw: Variant = fight_prep.get(pair[0], null)
		if raw == null or (raw is Dictionary and (raw as Dictionary).is_empty()):
			continue
		if not (raw is Dictionary):
			return {"ok": false, "reason": "%s must be a Dictionary" % pair[0]}
		var pd: Dictionary = raw as Dictionary
		var tpl: String = str(pd.get("template", pd.get("id", "")))
		var tier: int = int(pd.get("tier", 0))
		var tdef: Dictionary = def_of(gd, tpl)
		if tdef.is_empty() or str(tdef.get("category", "")) != "fight_prep" or str(tdef.get("use", "")) != pair[1]:
			return {"ok": false, "reason": "'%s' is not a valid %s talisman" % [tpl, pair[1]]}
		if tier < 0 or tier > c.realm_index:
			return {"ok": false, "reason": "prep '%s' tier %d exceeds wielder realm %d" % [tpl, tier, c.realm_index]}
		var fp: Dictionary = tdef.get("fight_payload", {}) as Dictionary if tdef.get("fight_payload") is Dictionary else {}
		if str(fp.get("scope_gate", "")) == "has_slotted_shield_ward" and not has_shield_ward:
			return {"ok": false, "reason": "huyen_thuan_phu requires at least one slotted shield-payload ward (Common Ward does not qualify)"}
		if db != null and not bool(fight_prep.get("skip_owned_check", false)):
			if owned_talisman_qty(db, c.id, tpl, tier) <= 0:
				return {"ok": false, "reason": "no owned units of prep talisman '%s' (tier %d)" % [tpl, tier]}
		var entry := {"template": tpl, "tier": tier, "def": tdef, "payload": fp}
		if pair[0] == "offense_prep":
			off_res = entry
		else:
			def_res = entry
	return {"ok": true, "blind": false, "offense": off_res, "defense": def_res}


## Compiles a slotted Phù Bảo item record into the engine's `Build.phu_bao` combat spec (F5).
static func compile_phu_bao_spec(item: Dictionary, wielder: Character, sheet: StatSheet, gd: GameData,
		opts: Dictionary = {}) -> Dictionary:
	if item.is_empty() or not bool(item.get("is_phu_bao", false)) or gd == null:
		return {}
	var charges_left: int = int(item.get("charges", 0))
	if charges_left <= 0:
		return {}
	var cfg: Dictionary = gd.file(CONFIG_FILE)
	var pb_cfg: Dictionary = cfg.get("phu_bao", {})
	var max_pb_t: int = maxi(2, gd.realms().size() - 1) if not gd.realms().is_empty() else 4
	var pb_tier: int = clampi(int(item.get("tier", 2)), 2, max_pb_t)
	var sealed_art_id: String = str(item.get("sealed_art_id", ""))
	var sealed_art: Dictionary = opts.get("sealed_art_def", {}) as Dictionary if opts.get("sealed_art_def") is Dictionary else {}
	if sealed_art.is_empty() and sealed_art_id != "" and gd.registry.has_file("combat_library"):
		var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
		if lib_arts.has(sealed_art_id):
			sealed_art = lib_arts[sealed_art_id]
	var c_art_donor: float = float(sealed_art.get("c_art", opts.get("donor_c_art", 3.0)))
	var c_pb: float = clampf(
		float(pb_cfg.get("c_pb_base", 2.8)) + float(pb_cfg.get("c_pb_slope", 0.25)) * c_art_donor,
		float(pb_cfg.get("c_pb_min", 3.0)),
		float(pb_cfg.get("c_pb_max", 4.5))
	)
	var base_m_arr: Array = Array(pb_cfg.get("base_M", [45.0, 62.0, 80.0]))
	var base_m: float = float(base_m_arr[clampi(pb_tier - 2, 0, base_m_arr.size() - 1)])
	var l4_pts: int = int(item.get("sealed_l4_pts", pb_cfg.get("default_loot_l4_pts", 15)))
	var m_pb: float = base_m * (1.0 + float(l4_pts) / 100.0)
	var sealed_el_hv: String = str(item.get("sealed_element", ""))
	var eng_cm: Dictionary = gd.file("combat_engine").get("CHARACTER_MODS", {}) if gd.registry.has_file("combat_engine") else {}
	var scope_el: Dictionary = eng_cm.get("scope_element", {})
	var elem_type: Dictionary = gd.file("combat_engine").get("ELEM_TYPE", {}) if gd.registry.has_file("combat_engine") else {}
	var eng_el: String = str(scope_el.get(sealed_el_hv, sealed_el_hv)).to_lower()
	var final_dtype: String = str(opts.get("dtype", ""))
	if final_dtype == "":
		if eng_el != "" and elem_type.has(eng_el):
			final_dtype = str(elem_type[eng_el])
		elif str(sealed_art.get("kind", "phys")) == "elem" and eng_el != "":
			final_dtype = str(elem_type.get(eng_el, "elem"))
		else:
			final_dtype = "phys"
	# Compiled tags: ["talisman", "hit"] + [sealed_element] + final_damage_type_tags (deduplicated)
	var compiled_tags: Array = ["talisman", "hit"]
	if sealed_el_hv != "" and not compiled_tags.has(sealed_el_hv):
		compiled_tags.append(sealed_el_hv)
	if eng_el != "" and not compiled_tags.has(eng_el):
		compiled_tags.append(eng_el)
	if final_dtype != "" and not compiled_tags.has(final_dtype):
		compiled_tags.append(final_dtype)
	var wielder_realm: int = wielder.realm_index if wielder != null else pb_tier
	var gap: int = maxi(0, pb_tier - wielder_realm)
	var tp: float = sheet.total("talisman_power_pct") if sheet != null else 0.0
	var l_phu: int = wielder.skill_level(str(cfg.get("skill", "phu_luc"))) if wielder != null else 0
	var windup_ms: int = 0
	var qi_share: float = 0.0
	if gap >= 1:
		var w_min: float = float(pb_cfg.get("windup_min", 0.5))
		var w_base: float = float(pb_cfg.get("windup_base", 0.5))
		var w_gap: float = float(pb_cfg.get("windup_per_gap", 0.75))
		var windup_s: float = maxf(w_min, (w_base + w_gap * float(gap)) / (1.0 + maxf(0.0, tp) / 100.0))
		windup_ms = CombatConstants.ms(windup_s)
		var q_gap: float = float(pb_cfg.get("qi_per_gap", 0.12))
		var q_cap: float = float(pb_cfg.get("qi_cap", 0.35))
		var q_mit: float = float(pb_cfg.get("qi_mit_per_level", 10.0))
		qi_share = minf(q_cap, (q_gap * float(gap)) / (1.0 + (float(l_phu) * q_mit + maxf(0.0, tp)) / 100.0))
	var sit: String = str(opts.get("situation", "foreseen")).to_lower()
	var armed: bool = false
	var unarmed_reason: String = "Safety Latch SAFE"
	if sit == "blind":
		armed = bool(opts.get("blind_auto_arm", item.get("blind_auto_arm", true)))
		unarmed_reason = "Blind Auto-Arm OFF"
	else:
		armed = bool(opts.get("phu_bao_armed", false))
		unarmed_reason = "Safety Latch SAFE"
	var ready_cd: float = float(pb_cfg.get("ready_cd", 2.5))
	var guards: Array = []
	if opts.has("guard_spec") and opts["guard_spec"] is Array:
		guards = (opts["guard_spec"] as Array).duplicate(true)
	else:
		guards = parse_default_guard(str(item.get("default_guard", "own_health_pct <= 50")))
	return {
		"id": str(item.get("id", "phu_bao")),
		"tier": pb_tier,
		"c_pb": c_pb,
		"M_pb": m_pb,
		"dtype": final_dtype,
		"element": eng_el,
		"parts": [[1.0, final_dtype, eng_el]],
		"tags": compiled_tags,
		"armed": armed,
		"unarmed_reason": unarmed_reason,
		"ready_cd": ready_cd,
		"ready_cd_ms": CombatConstants.ms(ready_cd),
		"windup_ms": windup_ms,
		"qi_share": qi_share,
		"blood_ratio": float(pb_cfg.get("pb_blood_ratio", 0.50)),
		"uses_per_fight": mini(charges_left, int(pb_cfg.get("uses_per_fight", 1))),
		"guards": guards,
		"gate_conds": [],
		"neg_dmg_mult": 1.0,
		"in_formation": false,
	}


## Post-fight normal talisman `p_keep` settlement + universal multi-stack deduction + unconditional Phù Bảo charge
## decrement (0-charge burn-to-ash removal from WorldDB & unslot).
## RNG draw order (F4): (1) Offense Prep -> (2) Defense Prep -> (3) Slotted Combat ascending ordinary slots then
## `free_slots[talisman]` slots, then ascending firing index `1..fired`.
static func settle_post_fight(db: WorldDB, c: Character, gd: GameData, sheet: StatSheet, res: FightResult,
		side_label: String, fight_prep: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var out := {
		"ok": true,
		"skipped": false,
		"kept_count": 0,
		"consumed_count": 0,
		"deductions": [],
		"phu_bao_charges_used": 0,
		"phu_bao_charges_left": -1,
		"phu_bao_burned": false,
		"sync_events": [],
	}
	if db == null or c == null or gd == null or res == null:
		return out
	var sit: String = str(fight_prep.get("situation", "foreseen")).to_lower()
	var s_key: String = side_label.to_upper()
	# 1. Offense Prep -> 2. Defense Prep (never activated or consumed in Blind fights)
	if sit != "blind":
		var eff_preps: Dictionary = {}
		for pk in ["offense_prep", "defense_prep"]:
			var raw_p: Variant = fight_prep.get(pk, null)
			if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
				eff_preps[pk] = raw_p
		if not c.is_player and not c.talisman_pouch.is_empty() and (not eff_preps.has("offense_prep") or not eff_preps.has("defense_prep")):
			var has_sh_pouch: bool = FighterCompiler.has_slotted_shield_ward(c, gd, db, fight_prep)
			for raw_p in c.talisman_pouch:
				var pid_item: String = str((raw_p as Dictionary).get("item_id", (raw_p as Dictionary).get("id", ""))) if raw_p is Dictionary else str(raw_p)
				if pid_item == "":
					continue
				var pit: Dictionary = db.get_record("items", pid_item)
				if pit.is_empty() or str(pit.get("owner_id", "")) != c.id or bool(pit.get("reserved", false)) or bool(pit.get("is_phu_bao", false)) or int(pit.get("qty", 0)) <= 0:
					continue
				var ptpl: String = str(pit.get("template", ""))
				var ptier: int = int(pit.get("tier", 0))
				var ptdef: Dictionary = def_of(gd, ptpl)
				if ptdef.is_empty() or str(ptdef.get("category", "")) != "fight_prep" or ptier > c.realm_index:
					continue
				var puse: String = str(ptdef.get("use", ""))
				var pfp: Dictionary = ptdef.get("fight_payload", {}) as Dictionary if ptdef.get("fight_payload") is Dictionary else {}
				if puse == "prep_offense" and not eff_preps.has("offense_prep"):
					eff_preps["offense_prep"] = {"template": ptpl, "tier": ptier}
				elif puse == "prep_defense" and not eff_preps.has("defense_prep"):
					if str(pfp.get("scope_gate", "")) != "has_slotted_shield_ward" or has_sh_pouch:
						eff_preps["defense_prep"] = {"template": ptpl, "tier": ptier}
		for pk in ["offense_prep", "defense_prep"]:
			var raw_p: Variant = eff_preps.get(pk, null)
			if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
				var pd: Dictionary = raw_p as Dictionary
				var tpl_p: String = str(pd.get("template", pd.get("id", "")))
				var tier_p: int = int(pd.get("tier", 0))
				if tpl_p == "":
					continue
				if roll_keep(sheet, gd, rng):
					out["kept_count"] = int(out["kept_count"]) + 1
				else:
					var ded_p: int = deduct_stacks(db, c.id, tpl_p, tier_p, 1)
					out["consumed_count"] = int(out["consumed_count"]) + ded_p
					(out["deductions"] as Array).append({"source": pk, "template": tpl_p, "tier": tier_p, "deducted": ded_p})
	# 3. Slotted Combat talismans: ordinary slots first (ascending), then free_slots[talisman] (ascending), then firing index
	var usages: Array = Array(res.talisman_usages.get(s_key, [])).duplicate()
	usages.sort_custom(func(u1, u2):
		var f1: bool = bool(u1.get("free_slot", false))
		var f2: bool = bool(u2.get("free_slot", false))
		if f1 != f2:
			return not f1 and f2
		return int(u1.get("slot", 0)) < int(u2.get("slot", 0)))
	for u in usages:
		var fired_n: int = int(u.get("fired", 0))
		if fired_n <= 0:
			continue
		var tpl_u: String = str(u.get("template", ""))
		var tier_u: int = int(u.get("tier", -1))
		var unkept: int = 0
		for _fi in fired_n:
			if roll_keep(sheet, gd, rng):
				out["kept_count"] = int(out["kept_count"]) + 1
			else:
				unkept += 1
		if unkept > 0:
			var ded_u: int = deduct_stacks(db, c.id, tpl_u, tier_u, unkept)
			out["consumed_count"] = int(out["consumed_count"]) + ded_u
			(out["deductions"] as Array).append({"source": "slotted_combat", "template": tpl_u, "tier": tier_u, "deducted": ded_u})
	# 4. Phù Bảo charges decrement unconditionally (NEVER rolls p_keep); 0 charges burns to ash
	var pb_used: int = int(res.phu_bao_charges_used.get(s_key, 0))
	out["phu_bao_charges_used"] = pb_used
	if pb_used > 0 and not c.slotted_phu_bao.is_empty():
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var pb_it: Dictionary = db.get_record("items", pb_id)
		if not pb_it.is_empty() and bool(pb_it.get("is_phu_bao", false)):
			var left: int = maxi(0, int(pb_it.get("charges", 0)) - pb_used)
			pb_it["charges"] = left
			out["phu_bao_charges_left"] = left
			if left <= 0:
				db.remove("items", pb_id)
				c.slotted_phu_bao = {}
				out["phu_bao_burned"] = true
	var sync_r: Dictionary = sync_slotted_loadout(db, c, [])
	out["sync_events"] = sync_r.get("events", [])
	return out
