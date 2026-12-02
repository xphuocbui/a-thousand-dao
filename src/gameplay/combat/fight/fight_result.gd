class_name FightResult
extends RefCounted
## What a [Fight] returns (Combat AC-CB-06; ADR-0001 Key Interfaces). Slice 1 fills the winner, ending, time, both
## end states and the log; life costs and the deciding layer come with later slices.
## The log is [member log_rows], not [code]log[/code], which would shadow GDScript's [code]log()[/code].

enum Winner { A, B, DRAW }
enum Ending { KNOCKOUT, DRAW, FLIGHT }

var winner: Winner
var ending: Ending
## Which side(s) fled when an escape roll succeeded: "none", "a", "b", or "both" (spirit-beasts.md Rule 10).
var fled_side: String = "none"
## True when the time limit ended the fight (a DRAW).
var timed_out: bool = false
var t_ms: int
var seconds: float
var a_end: FighterEnd
var b_end: FighterEnd
## Combat AC-CB-06; -1 for a soul win, a draw or a flight (set by a later slice).
var deciding_layer: int = -1
## Empty unless the log was on.
var log_rows: Array[FightLogRow] = []
## Notes on the request (2026-11-26): a request tag the fight ignored, once each (Combat rule 26, AC-CB-104).
var notes: PackedStringArray = []
## M1 Talismans (story-004): per-side talisman firing tallies, Phu Bao charges used, blood-essence HP paid,
## and canonical non-fire reason strings (keys "A" and "B").
var talisman_usages: Dictionary = {}
var phu_bao_charges_used: Dictionary = {}
var blood_essence_hp_paid: Dictionary = {}
var talisman_non_fire_reasons: Dictionary = {}
## Lifespan years burned in combat per side (Effects GDD AC-EF-39, Burning Lifespan #2893; keys "A" and "B").
## Headless Fight never mutates Character.age; the caller applies these years after resolution.
var life_costs: Dictionary = {"A": 0.0, "B": 0.0}
## Track C R30 (Ngọc Đạo store_seen_art): last foe art id observed firing per side (keys "A" and "B").
var last_seen_foe_art_id: Dictionary = {"A": "", "B": ""}


## The sim's win code: "A", "B", "draw" (both down) or "time" (the limit).
func win_code() -> String:
	if timed_out:
		return "time"
	if ending == Ending.FLIGHT:
		return "flight"
	match winner:
		Winner.A:
			return "A"
		Winner.B:
			return "B"
	return "draw"
