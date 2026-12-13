class_name FighterEnd
extends RefCounted
## One side's state when a fight ends (Combat AC-CB-06, ADR-0001 FightResult). Slice 1 fills the pools and tallies;

enum Wound { NONE, GRAVE, MORTAL }

var health: float
var health_max: float
var linh_luc: float
var linh_luc_base: float
var wound: Wound = Wound.NONE
var down: bool
## True if this side fell to or below broken_threshold (25% H_max) at any point in the fight (F6 Clean Victory check).
var crossed: bool = false
## Resources spent: linh lực paid for arts; damage dealt; fatigue taken; health healed; ward bills paid.
var spent: float
var dealt: float
var fatigue: float
var healed: float
var ward_paid: float
## First timestamp (ms) when linh lực fell below 5% of qi_max (-1 if never dry; Council P0-1).
var dry_at_ms: int = -1
## Firings per art, in slot order.
var fired: PackedInt32Array
## Kept counted chances at the end (2026-11-26; Playing Past the Break): id -> value 0-1, for the life state.
var meters: Dictionary = {}
