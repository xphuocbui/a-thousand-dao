class_name ArtDef
extends RefCounted
## One slotted art as the fight engine reads it (ADR-0001; Combat GDD rule 13, Formulas A2, C, E). Read-only once
## loaded: a [Fight] never writes to it. Slices 1-3 carry these fields;
## [FighterProfileLoader] refuses art records that need a later slice (guards, steps, empowers).

## The art's id (the sim's art name).
var id: StringName
## Damage coefficient c_art; 0 for an art that only heals or restores.
var c: float = 0.0
## Cost share before cost_scale (the sim's pre-#44 cost share).
var cost: float = 0.0
## Cooldown in seconds.
var cd: float = 3.0
## Element, for scoped reads in later slices.
var element: StringName = &""
## Damage type of its hits (Combat Damage Types).
var dtype: StringName = &"phys"
## Multiplier on the fighter's M for this art.
var m_mult: float = 1.0
## Sub-hit shares (R23); empty means one hit at share 1.
var split: PackedFloat64Array = []
## Firings stored; spent ones come back together after the cooldown.
var charges: int = 1
## Healing coefficient (x U x health_mult); a heal that lands refunds the art's linh lực cost.
var heal: float = 0.0
## Share of maximum linh lực restored on firing.
var qi_restore: float = 0.0
## Share of health_max paid on firing, besides linh lực (Effects 6).
var hp_cost: float = 0.0
## Share of the hit that passes ward shields (R2), capped by bypass_cap.
var bypass: float = 0.0
## Conversion (Combat Damage Types): this share of each hit becomes [member convert_to] and meets that type's
## defence; 0 for none.
var convert_to: StringName = &""
var convert_share: float = 0.0
## Element stacks granted on firing (buff, to self) and on hit (debuff, to the target): count and duration in
## seconds; a duration of -1 lasts the fight (the sim's None). Count 0: none.
var buff_n: float = 0.0
var buff_dur: float = -1.0
var debuff_n: float = 0.0
var debuff_dur: float = -1.0
## Debuff batches cleansed from self on firing.
var cleanse: int = 0
## Statuses applied on hit (Status Catalogue).
var statuses: Array[StatusSpec] = []
## A soul art (Combat 24, E2): share of the target's pools removed, before rho and caps; 0 for none.
var soul_pct: float = 0.0
## An added Soul part (R11): this share of each hit meets soul resistance only.
var soul_part: float = 0.0
## An escape art: its base chance e_art (Combat rule 10, Formulas I); 0 is not an escape art.
var escape: float = 0.0
## A piece's movements (2026-11-26; Nine Shao): [{n, do (compiled actions), e (the pseudo Effect they run as)}];
## at firing the movement numbered [member movement_counter] + 1 plays, if this art has it.
var movements: Array = []
var movement_counter: String = ""
## The pool it is paid from (Combat 11, R12): qi, tam_ma or than_thuc.
var pool: StringName = &"qi"
## Formations rule 5: a diagram node's Modifier on this art, in points (0 outside a diagram): art speed added to the
## side's art speed, and art cost (−20 = 20 % cheaper; Diagrams clamps it at compile to its data bound).
var node_speed_pct: float = 0.0
var node_cost_pct: float = 0.0
## Guards (Combat 13): conditions that must all hold for the art to fire.
var guards: Array[EffectDef.CondDef] = []
## The technique (cong phap) that carries it, for fired_within group reads.
var group: String = ""
## Tags, for scoped reads and Silence; the same as Strings for Effect filters and reads.
var tags: Array[StringName] = []
var tags_s: Array = []
## The art's own context for scoped reads (the sim's art_ctx): dtype, element, tags, kind "art", art_id.
var ctx: Dictionary = {}
## Multi-step arts and empowers (slice 5; Combat 13, Effects 6): the steps tried in order, and the empowers checked
## on every firing.
var steps: Array = []
var empower: Array = []
## M1 Talismans (story-004): slotted combat talisman metadata (default neutral for non-talisman arts).
var is_talisman: bool = false
## Native realm tier 0..4 for talisman attack/cleanse scaling (-1 for non-talisman arts).
var talisman_tier: int = -1
## Per-fight stock cap usable_in_fight (-1 for unlimited non-talisman arts).
var talisman_stock: int = -1
## Precomputed cast-ward talisman shield HP (kim_cuong; W4_tal) and active duration in seconds.
var talisman_ward_s: float = 0.0
var talisman_ward_dur: float = 0.0
## Cleanse talisman strip share (0.50 on thanh_tam) and max cleansable curses removed per firing (1).
var talisman_cleanse_share: float = 0.0
var talisman_cleanse_curses: int = 0
## Template id for post-fight settlement usage tracking (e.g. "hoa_cau", "kim_cuong", "thanh_tam").
var talisman_template: String = ""
## True when slotted in free_slots[talisman] (sits outside the Combat Formation diagram).
var talisman_free_slot: bool = false
## Formation negative-polarity +art_cost_pct converted to a post-art_speed_pct cooldown multiplier.
var talisman_cost_cd_mult: float = 1.0
## Track C R4: non-talisman free slot kind ("talisman", "artifact_active", "escape", "pill", "feint", "palm"); "" = normal slot.
var free_slot_kind: String = ""


## A shallow copy (the sim's copy.copy): lists are shared, since compiled records are read-only.
func copy() -> ArtDef:
	var b := ArtDef.new()
	for prop in get_property_list():
		if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
			b.set(prop.name, get(prop.name))
	return b
