class_name Fight
extends RefCounted
## Thin compatibility facade over the native C++ [code]FightCore[/code] combat runtime (ADR-0015 Stage 1 cutover).
##
## Preserves the black-box [Fight] API ([enum Order], combat constants, [member no_heal], [member tags],
## [member setup], [method run], [method log_rows]) while delegating execution to [method FightBackend.run].

## Who acts first when both sides act at the same moment. COIN: a coin from the fight's random stream at each pulse
## and each action step (ADR-0001 amended 2026-11-13). FIXED: side A first, for exact parity tests.
enum Order { COIN, FIXED }

const KIND_ART := &"art"
const KIND_BASIC := &"basic"
const KIND_COMPANION := &"companion"
const KIND_TRIGGER := &"trigger"
## How long fired arts stay in the fire log (the horizon of fired_within reads), matching the Python sim.
const FIRE_LOG_MS := 30000
## The layer mod keys, x1..x5.
const LAYER_KEYS := ["L1", "L2", "L3", "L4", "L5"]

## No healing in this fight (Combat Defence & Healing rule 19, e.g. Heavenly Tribulation waves).
var no_heal: bool = false
## The request's kept tags (REQUEST_TAGS, e.g. tribulation), read as tag.<name> (Combat rule 12, AC-CB-104).
var tags: Array = []
## Optional setup dictionary passed through to [method FightBackend.run] (merged with [member no_heal] and [member tags]).
var setup: Dictionary = {}

var _a: FighterProfile
var _b: FighterProfile
var _k: CombatConstants
var _seed: int
var _order: Order
var _log_enabled: bool
var _log: Array[FightLogRow] = []


## Configures a 1v1 fight between [param profile_a] and [param profile_b] with [param constants] and [param fight_seed].
func _init(profile_a: FighterProfile, profile_b: FighterProfile, constants: CombatConstants, fight_seed: int,
		order: Order = Order.COIN, log_enabled: bool = false) -> void:
	_a = profile_a
	_b = profile_b
	_k = constants
	_seed = fight_seed
	_order = order
	_log_enabled = log_enabled


## Runs the fight through [FightBackend] and stores any returned log rows for [method log_rows].
func run() -> FightResult:
	var eff_setup: Dictionary = setup.duplicate() if not setup.is_empty() else {}
	if no_heal:
		eff_setup["no_heal"] = true
	if not tags.is_empty():
		var merged_tags: Array = []
		var existing: Variant = eff_setup.get("tags", [])
		if existing is Array or existing is PackedStringArray:
			for tag in existing:
				merged_tags.append(tag)
		for tag in tags:
			if not merged_tags.has(tag):
				merged_tags.append(tag)
		eff_setup["tags"] = merged_tags
	var res: FightResult = FightBackend.run(_a, _b, _k, _seed, int(_order), eff_setup, _log_enabled)
	_log = res.log_rows if res != null else ([] as Array[FightLogRow])
	return res


## Returns the log rows from the last [method run] (empty if logging was disabled or [method run] has not completed).
func log_rows() -> Array[FightLogRow]:
	return _log
