class_name FightLogRow
extends RefCounted
## One row of a fight's timeline log (ADR-0001: built only when the request turns the log on). The layout matches

enum Kind {
	PULSE,
	ART,
	HIT,
	TICK,
	QI_TICK,
	STACKS,
	STATUS,
	SOUL,
	CLEANSE,
	EFFECT,
	BANK,
	CULL,
	DOWN,
	STEP,
	EMPOWER,
	REFLECT,
	RETURN,
	FEED,
	ESCAPE,
	MOVEMENT,
	METER,
	TAL_WARD,
	PB_START,
	PB_INTERRUPT,
	FATIGUE,
	EVADE,
	RHYTHM,
	MISS
}

var kind: Kind
var t_ms: int
## "A" or "B": the side pulsing, firing, or (for a hit) attacking.
var side: String
## For a hit: art, basic or companion.
var hit_kind: StringName = &""
## For stacks and statuses: the side that received them.
var other: String = ""
## The art's id; for a basic attack, the hit kind; for a companion hit, comp_id when present else "companion";
var art_id: StringName = &""
## PULSE: hp, qi. ART: cost, hp, qi. HIT: d_in, dealt, dfn hp, dfn qi, att hp, att qi, [is_crit, ward_sh, body_sh, ward_drain].
## FATIGUE: damage, hp_after, total_fatigue. RHYTHM: state_code, prev_code. MISS: first_count.
var values: PackedFloat64Array = []
## Structured HIT autopsy fields populated from values[6..9] when present (Council P0-1).
var is_crit: bool = false
var ward_sh: float = 0.0
var body_sh: float = 0.0
var ward_drain: float = 0.0


## The row in the sim's plog layout: ["pulse", t, side, hp, qi], ["art", t, side, art, cost, hp, qi],
func to_array() -> Array:
	var out: Array = []
	match kind:
		Kind.PULSE:
			out = ["pulse", t_ms, side]
		Kind.ART:
			out = ["art", t_ms, side, str(art_id)]
		Kind.HIT:
			out = ["hit", t_ms, side, str(hit_kind), str(art_id)]
		Kind.TICK:
			out = ["tick", t_ms, side, str(art_id)]
		Kind.QI_TICK:
			out = ["qi_tick", t_ms, side, str(art_id)]
		Kind.STACKS:
			out = ["stacks", t_ms, side, other, str(art_id)]
		Kind.STATUS:
			out = ["status", t_ms, side, other, str(art_id)]
		Kind.SOUL:
			out = ["soul", t_ms, side, str(art_id)]
		Kind.CLEANSE:
			out = ["cleanse", t_ms, side]
		Kind.EFFECT:
			out = ["effect", t_ms, side, str(art_id)]
		Kind.BANK:
			out = ["bank", t_ms, side, str(art_id)]
		Kind.CULL:
			out = ["cull", t_ms, side]
		Kind.DOWN:
			out = ["down", t_ms, side, str(art_id)]
		Kind.ESCAPE:
			out = ["escape", t_ms, side, str(art_id)]
		Kind.STEP:
			out = ["step", t_ms, side, str(art_id)]
		Kind.MOVEMENT:
			out = ["movement", t_ms, side, str(art_id)]
		Kind.METER:
			out = ["meter", t_ms, side, str(art_id)]
		Kind.EMPOWER:
			out = ["empower", t_ms, side, str(art_id)]
		Kind.REFLECT:
			out = ["reflect", t_ms, side]
		Kind.RETURN:
			out = ["return", t_ms, side]
		Kind.FEED:
			out = ["feed", t_ms, side, str(art_id)]
		Kind.TAL_WARD:
			out = ["tal_ward", t_ms, side, str(art_id)]
		Kind.PB_START:
			out = ["pb_start", t_ms, side, str(art_id)]
		Kind.PB_INTERRUPT:
			out = ["pb_interrupt", t_ms, side, str(art_id)]
		Kind.FATIGUE:
			out = ["fatigue", t_ms, side]
		Kind.EVADE:
			out = ["evade", t_ms, side, str(hit_kind), str(art_id)]
		Kind.RHYTHM:
			out = ["rhythm", t_ms, side, str(art_id)]
		Kind.MISS:
			out = ["miss", t_ms, side, str(hit_kind), str(art_id)]
	for v in values:
		out.append(v)
	return out
