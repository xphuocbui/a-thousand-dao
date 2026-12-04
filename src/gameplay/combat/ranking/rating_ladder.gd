class_name RatingLadder
extends RefCounted
## The calibrated rating ladders and anchors of Power Rankings (design/gdd/power-rankings.md Formulas A, C, E, G),
## read from assets/data/combat_rankings.json (written by tools/design/combat_sim/export_rankings_calibration.py).
##
## The rung rule (defined once, in the exporter; applied here the same way): rung k of realm r is the realm's typical
## reference fighter with g = 2^(k / (2 rung_div)): stage_mult, n_body and n_qi x g, block and body_block / g.
##
## Usage:
## [codeblock]
## var lad := RatingLadder.from_game_data(gd)
## var r: float = lad.rung_rating(1, 4)              # L_{1,4}
## var p: FighterProfile = lad.rung_profile(1, 4)    # the fighter at that rung
## var shown: int = lad.power_number(6500.0)          # Formulas E
## var prov: float = lad.provisional(1, 2, gd)        # Formulas G
## [/codeblock]

const DATA_FILE := "combat_rankings"
const REFERENCE_FILE := "combat_reference_fighters"

## The knobs and measured data as read (combat_rankings.json).
var data: Dictionary = {}
var k_min: int = 0
var k_max: int = 0
var rung_div: int = 1
var anchors: PackedFloat64Array = []
## Problems found while loading; empty when the ladder is usable.
var errors: PackedStringArray = []
var _ladders: Array = []          # PackedFloat64Array per realm, index k - k_min
var _typical: Array = []          # resolved typical fighter records per realm
var _power_base: PackedFloat64Array = []
var _k: CombatConstants
var _profiles: Dictionary = {}    # "r:k" -> FighterProfile (built on first use)
var _base_profiles: Dictionary = {}   # r: int -> FighterProfile (typical[r] loaded once)
var _base_names: Dictionary = {}      # r: int -> String (typical[r].name or "rung")


## Reads the ladder data, the typical fighters and the realms' power bases from [param gd].
static func from_game_data(gd: GameData) -> RatingLadder:
	var pb: Array = []
	for r in gd.realms():
		pb.append(float(r.power_base))
	return from_dict(gd.file(DATA_FILE), gd.file(REFERENCE_FILE).get("fighters", {}).get("typical", []), pb,
		CombatConstants.from_game_data(gd))


## For tests: a ladder from plain data (rung profiles need [param typical] and [param k]).
static func from_dict(d: Dictionary, typical: Array, power_base: Array, k: CombatConstants = null) -> RatingLadder:
	var lad := RatingLadder.new()
	lad.data = d
	lad.k_max = int(d.get("k_max", 0))
	lad.k_min = int(d.get("k_min", -lad.k_max))
	lad.rung_div = int(d.get("rung_div", 1))
	lad.anchors = PackedFloat64Array(d.get("anchors", []))
	for row in d.get("ladders", []):
		lad._ladders.append(PackedFloat64Array(row))
	lad._typical = typical
	lad._power_base = PackedFloat64Array(power_base)
	lad._k = k
	if lad._ladders.is_empty() or lad.anchors.is_empty():
		lad.errors.append("combat_rankings.json has no ladders or anchors (run export_rankings_calibration.py)")
	return lad


## Number of cultivation realms represented in the loaded ladders.
func realm_count() -> int:
	return _ladders.size()


## True iff the ladder has at least one populated realm rating array.
func has_ladders() -> bool:
	return not _ladders.is_empty()


## Number of typical reference fighter records loaded.
func typical_count() -> int:
	return _typical.size()


## True iff ladders and typical reference fighters are loaded without errors for every realm.
func is_ready_for_native() -> bool:
	return errors.is_empty() and not _ladders.is_empty() and _typical.size() >= _ladders.size()


## Realm [param r]'s ladder ratings, rung k at index k - k_min.
func ladder(r: int) -> PackedFloat64Array:
	return _ladders[r]


## L_{r,k}: the calibrated rating of rung [param k] of realm [param r].
func rung_rating(r: int, k: int) -> float:
	return _ladders[r][k - k_min]


## The rung nearest [param rating] on realm [param r]'s ladder (a warm search starts there; Formulas B).
func nearest_rung(r: int, rating: float) -> int:
	var lad: PackedFloat64Array = _ladders[r]
	var best := 0
	var best_d := INF
	for i in lad.size():
		var dd: float = absf(lad[i] - rating)
		if dd < best_d:
			best_d = dd
			best = i
	return best + k_min


## The fighter at rung [param k] of realm [param r] (the rung rule), loaded once and cached. Null with [member errors]
## when the record cannot load. Loads [code]_typical[r][/code] once per realm and shallow-clones the immutable
## [FighterProfile], updating only [code]id[/code], [code]stage_mult[/code], [code]n_body[/code], [code]n_qi[/code],
## [code]block[/code], and [code]body_block[/code].
func rung_profile(r: int, k: int) -> FighterProfile:
	var key := "%d:%d" % [r, k]
	if _profiles.has(key):
		return _profiles[key]
	if not _base_profiles.has(r):
		var base_rec: Dictionary = _typical[r] as Dictionary
		var base_name: String = str(base_rec.get("name", "rung"))
		_base_names[r] = base_name
		var loader := FighterProfileLoader.new(_k)
		var bp: FighterProfile = loader.from_sim_build(base_rec, base_name)
		errors.append_array(loader.errors)
		_base_profiles[r] = bp
	var base_p: FighterProfile = _base_profiles[r]
	if base_p == null:
		_profiles[key] = null
		return null
	var g: float = pow(2.0, float(k) / (2.0 * float(rung_div)))
	var p: FighterProfile = _clone_rung_profile(base_p, "%s@%d" % [str(_base_names[r]), k], g)
	_profiles[key] = p
	return p


## Shallow-clones an immutable reference [FighterProfile] for a ladder rung, scaling only the 5 rung-rule scalars
## and setting [param rung_id] while sharing immutable arrays/dictionaries.
static func _clone_rung_profile(src: FighterProfile, rung_id: String, g: float) -> FighterProfile:
	var p := FighterProfile.new()
	p.id = rung_id
	p.realm = src.realm
	p.m = src.m
	p.n_body = src.n_body * g
	p.n_qi = src.n_qi * g
	p.crit = src.crit
	p.crit_mult = src.crit_mult
	p.evade = src.evade
	p.acc = src.acc
	p.body_shield = src.body_shield
	p.shields = src.shields
	p.wards = src.wards
	p.ward_pts = src.ward_pts
	p.ward_layer = src.ward_layer
	p.drain = src.drain
	p.block = src.block / g
	p.body_pts = src.body_pts
	p.body_block = src.body_block / g
	p.bs_mult = src.bs_mult
	p.resist = src.resist
	p.regen_bonus = src.regen_bonus
	p.hregen = src.hregen
	p.healing = src.healing
	p.cost_red = src.cost_red
	p.hp_pay = src.hp_pay
	p.gain_on_hit = src.gain_on_hit
	p.leech_qi = src.leech_qi
	p.leech_hp = src.leech_hp
	p.reserved = src.reserved
	p.stage_mult = src.stage_mult * g
	p.art_speed_pct = src.art_speed_pct
	p.basic_speed_pct = src.basic_speed_pct
	p.opening_haste_pct = src.opening_haste_pct
	p.ward_bill_pct = src.ward_bill_pct
	p.purity = src.purity
	p.stack_eff = src.stack_eff
	p.stack_dur = src.stack_dur
	p.stack_alias = src.stack_alias
	p.cleanse_pulse = src.cleanse_pulse
	p.cleanse_cost = src.cleanse_cost
	p.cleanse_share = src.cleanse_share
	p.divine_sense = src.divine_sense
	p.soul_res = src.soul_res
	p.x_soul = src.x_soul
	p.tam_ma = src.tam_ma
	p.timer_resist = src.timer_resist
	p.basic_coef_add = src.basic_coef_add
	p.arts = src.arts
	var cloned_alt: Array[ArtDef] = []
	for aa in src.alt_arts:
		cloned_alt.append(aa.copy() if aa != null else null)
	p.alt_arts = cloned_alt
	p.max_art_slots = src.max_art_slots
	p.feeds = src.feeds
	p.effects = src.effects
	p.counter_def = src.counter_def
	p.pill = src.pill
	p.meters = src.meters
	p.tech_layers = src.tech_layers
	p.tags = src.tags.duplicate()
	p.life = src.life.duplicate(true)
	p.always_by_key = src.always_by_key
	p.listeners = src.listeners
	p.layers = src.layers
	p.boss = src.boss
	p.diagram_always = src.diagram_always
	p.formation_standing = src.formation_standing
	p.base_lifespan = src.base_lifespan
	p.states = src.states
	p.state_start = src.state_start
	p.refusals = src.refusals
	p.companions = src.companions
	p.phu_bao = src.phu_bao
	p.phu_bao_guards = src.phu_bao_guards
	p.phu_bao_gate_conds = src.phu_bao_gate_conds
	return p


## Builds every rung of realm [param r] now. The cache fills lazily otherwise, which is not safe while worker threads
## read it: a season batch prebuilds the realms its panels use before it runs, on the main thread.
func prebuild(r: int) -> void:
	for k in range(k_min, k_max + 1):
		rung_profile(r, k)


## Formulas G: the ladder read at strength [param f] (rung k = rung_div log2 f), linear between rungs and clamped to
## the ladder's ends.
func rating_at_strength(r: int, f: float) -> float:
	var k: float = clampf(float(rung_div) * log(f) / log(2.0), float(k_min), float(k_max))
	var lo: int = floori(k)
	var hi: int = mini(lo + 1, k_max)
	var t: float = k - float(lo)
	return rung_rating(r, lo) * (1.0 - t) + rung_rating(r, hi) * t


## Formulas G: a provisional rating for realm [param r] at stage [param stage] (strength stage_mult squared).
func provisional(r: int, stage: int, gd: GameData) -> float:
	var sm: float = Ladder.stage_mult(gd, stage)
	return rating_at_strength(r, sm * sm)


## Formulas E: the shown power number for [param rating]: log-linear between the anchors, a realm's typical fighter
## showing exactly its power base; 3 significant figures, whole numbers below 100, at least 1.
func power_number(rating: float) -> int:
	var n: int = anchors.size()
	if n < 2 or _power_base.size() < n:
		return 1
	var rs := 0
	for r in range(n - 2, -1, -1):
		if anchors[r] <= rating:
			rs = r
			break
	var denom: float = anchors[rs + 1] - anchors[rs]
	if is_zero_approx(denom):
		return 1
	var raw: float = _power_base[rs] * pow(10.0, (rating - anchors[rs]) / denom)
	return maxi(1, roundi(round_3sf(raw)))


## [param x] rounded to 3 significant figures.
static func round_3sf(x: float) -> float:
	if x <= 0.0:
		return 0.0
	var e: int = floori(log(x) / log(10.0))
	var scale: float = pow(10.0, float(e - 2))
	return roundf(x / scale) * scale
