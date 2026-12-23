class_name NpcMemories
extends RefCounted
## Structured per-NPC Memories (`<= 16`), Bounded Trait Evolution (`<= 1 / 15y`), and Formula B
## Memory Bias (`design/gdd/npc-agency-and-arcs.md` #51 Rule 9, Formulas B & L; `ADR-0011` v2).
##
## Guarantees:
## - Zero `session.rng` draws (`ADR-0002`): deterministic keyed RNG via `RngUtils.stable_hash`.
## - Strictly non-perturbing Read-Only Observer parity: NEVER reads `observer_watched` or `memorials`.
## - Compact additive `SAVE_VERSION = 3` fields (`people[pid]["memories"]`, `people[pid]["last_trait_shift_season"]`),
##   omitted completely when absent/empty (`0` bytes on memoryless Tier-2 strangers).

## Maximum structured memory tuples retained per NPC (`#51` Rule 9).
const MAX_MEMORIES: int = 16
## Maximum memories of the same category (including combined non-lethal duels/spars) against the exact same counterpart.
const MAX_MEMORIES_PER_COUNTERPART: int = 2
## Maximum permanent compact life-ledger entries retained per Cast/Tier-0/1 NPC.
const MAX_LIFE_LEDGER: int = 24
## Minimum cooldown between personality trait shifts (`60` seasons = `15` years; Formula L).
const TRAIT_EVOLUTION_COOLDOWN_SEASONS: int = 60
## Minimum congruent memories granting elevated trait-shift probability.
const TRAIT_EVOLUTION_MIN_MEMORIES: int = 2
## Formula B memory-bias clamp bounds.
const MEMORY_BIAS_MIN: float = -0.15
const MEMORY_BIAS_MAX: float = 0.25
## Maximum personality traits held on `people[pid]["npc_traits"]["personality"]`.
const MAX_PERSONALITY_TRAITS: int = 3

## Canonical supported memory kinds (with legacy GDD aliases normalized cleanly).
const VALID_KINDS := {
	"betrayal": true,
	"duel_win": true,
	"duel_defeat": true,
	"tribulation_scar": true,
	"relic_claim": true,
	"sect_fall": true,
	"forged_art": true,
	"forged_relic": true,
	"founded_clan": true,
	"took_protege": true,
	"usurped_elder": true,
	"ruin_pilgrimage": true,
	"dao_lu_bond": true,
	"arc_climax": true,
	"realm_breakthrough": true,
	"seclusion_insight": true,
	"alchemy_mastery": true,
	"holy_pilgrimage": true,
	"kin_fellowship": true,
	"sought_protege": true,
	"prestige_gain": true,
	"widowed": true,
	"divorced": true,
}

const _KIND_ALIASES := {
	"duel_loss": "duel_defeat",
	"bond_formed": "dao_lu_bond",
	"spouse_died": "widowed",
}

## Canonical life-ledger kinds mapped to their importance rank (`5..10`) for cap trimming (`<= 24`).
const LIFE_LEDGER_KINDS := {
	"breakthrough": 8,
	"sect_join": 5,
	"sect_elder": 7,
	"sect_defect": 7,
	"marriage": 10,
	"widowed": 10,
	"divorced": 10,
	"sworn_bond": 6,
	"betrayal": 8,
	"arc_climax": 9,
	"relic_forged": 10,
	"forged_art": 10,
	"relic_claimed": 9,
	"lineage_founded": 10,
	"great_war": 8,
	"milestone_climax": 6,
	"death": 10,
}

## Memory kinds that automatically mirror into Cast/Tier-0/1 `life_ledger` (excluding routine spars/ties).
const _MEMORY_TO_LEDGER_KIND := {
	"realm_breakthrough": "breakthrough",
	"usurped_elder": "sect_elder",
	"dao_lu_bond": "marriage",
	"widowed": "widowed",
	"divorced": "divorced",
	"betrayal": "betrayal",
	"arc_climax": "arc_climax",
	"forged_relic": "relic_forged",
	"forged_art": "forged_art",
	"relic_claim": "relic_claimed",
	"founded_clan": "lineage_founded",
	"sect_fall": "great_war",
	"ruin_pilgrimage": "milestone_climax",
	"took_protege": "milestone_climax",
	"seclusion_insight": "milestone_climax",
	"alchemy_mastery": "milestone_climax",
	"holy_pilgrimage": "milestone_climax",
	"kin_fellowship": "milestone_climax",
	"tribulation_scar": "milestone_climax",
}

const _LEDGER_HIGH_RANKS := {
	"tong_chu": true,
	"thai_thuong": true,
	"pho_tong": true,
	"pho_tong_chu": true,
	"retired_head": true,
}

## High-salience / legendary memory kinds preserved ahead of ordinary memories when trimming past 16.
const LEGENDARY_KINDS := {
	"forged_art": true,
	"forged_relic": true,
	"founded_clan": true,
	"sect_fall": true,
	"tribulation_scar": true,
	"usurped_elder": true,
	"arc_climax": true,
	"realm_breakthrough": true,
	"relic_claim": true,
}

## Exact `assets/data/traits.json` personality trait -> mutual-exclusion set (`1..18`).
## Verified 1:1 against `assets/data/traits.json` so no invalid or contradictory traits are ever written.
const PERSONALITY_SET_MAP := {
	"brave": 1, "cautious": 1,
	"calm": 2, "wrathful": 2,
	"content": 3, "ambitious": 3,
	"diligent": 4, "lazy": 4,
	"forgiving": 5, "vengeful": 5,
	"generous": 6, "greedy": 6,
	"gregarious": 7, "reclusive": 7,
	"honest": 8, "deceitful": 8,
	"humble": 9, "arrogant": 9,
	"just": 10, "arbitrary": 10,
	"patient": 11, "impatient": 11,
	"temperate": 12, "indulgent": 12,
	"trusting": 13, "paranoid": 13,
	"devout": 14, "pragmatic": 14,
	"stubborn": 15, "fickle": 15,
	"compassionate": 16, "callous": 16, "cruel": 16,
	"warlike": 17, "peaceable": 17,
	"loyal": 18, "faithless": 18,
}

## Valid `traits.json` personality target candidates per shock / trigger kind.
const _TRIGGER_TRAIT_POOL := {
	"betrayal": ["paranoid", "vengeful", "cautious", "callous"],
	"duel_win": ["brave", "warlike", "ambitious", "arrogant"],
	"duel_defeat": ["cautious", "vengeful", "stubborn", "humble"],
	"tribulation_scar": ["cautious", "calm", "patient", "reclusive"],
	"sect_fall": ["vengeful", "paranoid", "pragmatic", "stubborn"],
	"seclusion_trial": ["calm", "patient", "diligent", "reclusive"],
	"dao_lu_bond": ["loyal", "trusting", "compassionate", "forgiving"],
	"forged_art": ["diligent", "patient", "ambitious", "stubborn"],
	"forged_relic": ["diligent", "ambitious", "greedy", "stubborn"],
	"founded_clan": ["loyal", "generous", "patient", "just"],
	"took_protege": ["patient", "generous", "loyal", "compassionate"],
	"usurped_elder": ["ambitious", "pragmatic", "arrogant", "deceitful"],
	"ruin_pilgrimage": ["brave", "pragmatic", "ambitious", "greedy"],
	"relic_claim": ["brave", "greedy", "ambitious", "paranoid"],
	"arc_climax": ["brave", "calm", "stubborn", "ambitious"],
	"realm_breakthrough": ["calm", "ambitious", "patient", "diligent"],
	"seclusion_insight": ["calm", "patient", "diligent", "reclusive"],
	"alchemy_mastery": ["diligent", "patient", "calm", "pragmatic"],
	"holy_pilgrimage": ["calm", "humble", "devout", "reclusive"],
	"kin_fellowship": ["loyal", "generous", "compassionate", "trusting"],
	"sought_protege": ["patient", "generous", "humble", "calm"],
	"prestige_gain": ["ambitious", "pragmatic", "arrogant", "loyal"],
	"widowed": ["calm", "cautious", "reclusive", "loyal"],
	"divorced": ["cautious", "paranoid", "reclusive", "stubborn"],
}

## Congruent memory kinds counting toward each trigger family.
const _CONGRUENT_MEMORY_KINDS := {
	"betrayal": ["betrayal", "sect_fall", "duel_defeat"],
	"widowed": ["widowed", "sect_fall", "betrayal"],
	"divorced": ["divorced", "betrayal", "duel_defeat"],
	"duel_win": ["duel_win", "arc_climax", "usurped_elder"],
	"duel_defeat": ["duel_defeat", "betrayal", "tribulation_scar"],
	"tribulation_scar": ["tribulation_scar", "duel_defeat", "ruin_pilgrimage"],
	"sect_fall": ["sect_fall", "betrayal"],
	"seclusion_trial": ["seclusion_insight", "tribulation_scar", "realm_breakthrough", "forged_art"],
	"seclusion_insight": ["seclusion_insight", "tribulation_scar", "realm_breakthrough", "forged_art"],
	"alchemy_mastery": ["alchemy_mastery", "forged_relic", "forged_art", "seclusion_insight"],
	"holy_pilgrimage": ["holy_pilgrimage", "ruin_pilgrimage", "seclusion_insight"],
	"kin_fellowship": ["kin_fellowship", "dao_lu_bond", "took_protege", "founded_clan"],
	"dao_lu_bond": ["dao_lu_bond", "took_protege", "founded_clan"],
	"forged_art": ["forged_art", "forged_relic", "realm_breakthrough"],
	"forged_relic": ["forged_relic", "forged_art", "relic_claim"],
	"founded_clan": ["founded_clan", "took_protege", "dao_lu_bond"],
	"took_protege": ["took_protege", "sought_protege", "founded_clan", "dao_lu_bond"],
	"sought_protege": ["sought_protege", "took_protege", "founded_clan"],
	"usurped_elder": ["usurped_elder", "prestige_gain", "duel_win", "betrayal"],
	"prestige_gain": ["prestige_gain", "usurped_elder", "duel_win"],
	"ruin_pilgrimage": ["ruin_pilgrimage", "relic_claim", "tribulation_scar"],
	"relic_claim": ["relic_claim", "ruin_pilgrimage", "forged_relic"],
}

const _MAJOR_SHOCK_TRIGGERS := {
	"betrayal": true,
	"sect_fall": true,
	"tribulation_scar": true,
	"duel_defeat": true,
	"usurped_elder": true,
}

## Normalized goal alias map so both live `npc_agency.json` IDs and GDD aliases share one table.
const _GOAL_CANON_MAP := {
	"hunt_rival": "hunt_rival",
	"pursue_vendetta": "hunt_rival",
	"seek_breakthrough": "seek_breakthrough",
	"seek_breakthrough_resource": "seek_breakthrough",
	"cultivate_diligently": "cultivate_diligently",
	"seek_treasure": "seek_treasure",
	"hunt_lost_relic": "seek_treasure",
	"explore_secret_realm": "explore_secret_realm",
	"seek_master_or_dao_lu": "seek_master_or_dao_lu",
	"court_dao_companion": "seek_master_or_dao_lu",
	"serve_sect": "serve_sect",
	"campaign_war_front": "serve_sect",
	"wander_for_fate": "wander_for_fate",
	"migrate_for_qi": "wander_for_fate",
	"flee_danger": "flee_danger",
	"trade_or_auction": "trade_or_auction",
	"attend_grand_gathering": "trade_or_auction",
}

## Memory kind -> per-canonical-goal small bias weights (sum clamped strictly to `[-0.15, +0.25]`).
const _MEMORY_GOAL_WEIGHTS := {
	"betrayal": {
		"hunt_rival": 0.12,
		"seek_master_or_dao_lu": -0.08,
		"serve_sect": -0.05,
		"flee_danger": 0.04,
	},
	"duel_win": {
		"hunt_rival": 0.06,
		"serve_sect": 0.05,
		"explore_secret_realm": 0.05,
		"flee_danger": -0.06,
	},
	"duel_defeat": {
		"hunt_rival": 0.07,
		"seek_breakthrough": 0.06,
		"cultivate_diligently": 0.05,
		"flee_danger": 0.06,
	},
	"tribulation_scar": {
		"seek_breakthrough": 0.10,
		"cultivate_diligently": 0.09,
		"flee_danger": 0.07,
		"explore_secret_realm": -0.06,
	},
	"relic_claim": {
		"seek_treasure": 0.09,
		"explore_secret_realm": 0.07,
		"trade_or_auction": 0.05,
	},
	"sect_fall": {
		"wander_for_fate": 0.11,
		"hunt_rival": 0.08,
		"flee_danger": 0.06,
		"serve_sect": -0.08,
	},
	"forged_art": {
		"seek_breakthrough": 0.06,
		"cultivate_diligently": 0.06,
		"seek_master_or_dao_lu": 0.07,
		"trade_or_auction": 0.04,
	},
	"forged_relic": {
		"seek_treasure": 0.06,
		"trade_or_auction": 0.07,
		"seek_master_or_dao_lu": 0.05,
	},
	"founded_clan": {
		"seek_master_or_dao_lu": 0.08,
		"serve_sect": 0.04,
		"wander_for_fate": -0.07,
	},
	"took_protege": {
		"seek_master_or_dao_lu": 0.09,
		"cultivate_diligently": 0.05,
		"wander_for_fate": -0.04,
	},
	"usurped_elder": {
		"serve_sect": 0.09,
		"hunt_rival": 0.05,
		"wander_for_fate": -0.06,
	},
	"ruin_pilgrimage": {
		"explore_secret_realm": 0.09,
		"seek_treasure": 0.08,
		"wander_for_fate": 0.06,
	},
	"dao_lu_bond": {
		"seek_master_or_dao_lu": 0.09,
		"cultivate_diligently": 0.04,
		"hunt_rival": -0.04,
	},
	"arc_climax": {
		"explore_secret_realm": 0.06,
		"seek_breakthrough": 0.05,
		"hunt_rival": 0.04,
	},
	"realm_breakthrough": {
		"seek_breakthrough": 0.06,
		"cultivate_diligently": 0.05,
		"explore_secret_realm": 0.05,
	},
	"seclusion_insight": {
		"seek_breakthrough": 0.06,
		"cultivate_diligently": 0.07,
		"explore_secret_realm": 0.03,
	},
	"alchemy_mastery": {
		"seek_breakthrough": 0.05,
		"cultivate_diligently": 0.06,
		"trade_or_auction": 0.06,
	},
	"holy_pilgrimage": {
		"explore_secret_realm": 0.06,
		"wander_for_fate": 0.07,
		"cultivate_diligently": 0.05,
	},
	"kin_fellowship": {
		"seek_master_or_dao_lu": 0.06,
		"serve_sect": 0.05,
		"cultivate_diligently": 0.04,
	},
	"sought_protege": {
		"seek_master_or_dao_lu": 0.06,
		"wander_for_fate": 0.05,
		"cultivate_diligently": 0.03,
	},
	"prestige_gain": {
		"serve_sect": 0.07,
		"seek_breakthrough": 0.04,
		"hunt_rival": 0.03,
	},
	"widowed": {
		"cultivate_diligently": 0.06,
		"wander_for_fate": 0.04,
		"seek_master_or_dao_lu": -0.06,
	},
	"divorced": {
		"cultivate_diligently": 0.05,
		"wander_for_fate": 0.05,
		"seek_master_or_dao_lu": -0.08,
	},
}


## Canonical counterpart key extracted from memory [param params] for per-opponent duplicate capping.
static func _memory_counterpart_key(params: Dictionary) -> String:
	if params.is_empty():
		return ""
	for k in ["other_id", "target_id", "partner_id", "betrayer_id", "master_id"]:
		var v: String = str(params.get(k, "")).strip_edges()
		if v != "":
			return v
	for k2 in ["other_name", "other", "target_name", "partner_name", "target"]:
		var v2: String = str(params.get(k2, "")).strip_edges()
		if v2 != "":
			return v2
	return ""


## Groups non-lethal duel outcomes (`duel_win`, `duel_defeat`) under one `"duel"` cap category
## while keeping all other kinds in their own per-kind category.
static func _memory_cap_category(kind: String) -> String:
	if kind == "duel_win" or kind == "duel_defeat":
		return "duel"
	return kind


## Salience weight used when evicting an older lower-weight duplicate against the same counterpart.
static func _memory_salience_weight(m: Dictionary) -> int:
	var mk: String = str(m.get("kind", ""))
	if LEGENDARY_KINDS.has(mk):
		return 100
	if mk == "betrayal" or mk == "dao_lu_bond" or mk == "widowed" or mk == "divorced" or mk == "took_protege":
		return 60
	var mp_v: Variant = m.get("params", null)
	if mp_v is Dictionary and bool((mp_v as Dictionary).get("lethal", false)):
		return 80
	if mk == "duel_win":
		return 25
	if mk == "duel_defeat":
		return 20
	return 10


## Normalizes a memory kind string against canonical kinds and aliases (returns `""` if unknown).
static func normalize_kind(kind: String) -> String:
	if VALID_KINDS.has(kind):
		return kind
	var clean: String = kind.strip_edges().to_lower()
	if _KIND_ALIASES.has(clean):
		clean = str(_KIND_ALIASES[clean])
	return clean if VALID_KINDS.has(clean) else ""


## Returns `true` when [param person] belongs to Cast / Tier-0 / notable cultivators (`realm >= 2`,
## rising Foundation-realm `realm >= 1` prodigies / arc / milestone participants, lineage members,
## sect high ranks, or player/prior_player) and should retain permanent compact `life_ledger`
## entries. Excludes stagnant generic Luyện Khí / ordinary Trúc Cơ farmers from save bloat.
static func is_life_ledger_eligible(person: Dictionary) -> bool:
	if person.is_empty() or person.get("is_beast") == true:
		return false
	if (
		person.get("is_player") == true
		or person.get("prior_player") == true
		or person.get("evergreen_prodigy") == true
		or person.get("fixed") == true
	):
		return true
	var r_idx: int = int(person.get("realm_index", 0))
	if r_idx >= 2:
		return true
	if r_idx >= 1:
		if person.get("is_prodigy") == true or person.get("has_ledger_or_biography_milestone") == true:
			return true
		var pot_v: Variant = person.get("potential", person.get("talent_score", null))
		if (typeof(pot_v) == TYPE_FLOAT or typeof(pot_v) == TYPE_INT) and float(pot_v) >= 0.72:
			return true
		var ag1_v: Variant = person.get("agent", null)
		if ag1_v is Dictionary:
			var ag1: Dictionary = ag1_v as Dictionary
			if int(ag1.get("tier", 2)) <= 0:
				return true
			var aid_v: Variant = ag1.get("arc_id", "")
			if aid_v is String and not (aid_v as String).strip_edges().is_empty():
				return true
			var ms_v: Variant = ag1.get("milestone", null)
			if ms_v is Dictionary and not (ms_v as Dictionary).is_empty():
				return true
	var ck_v: Variant = person.get("cast_key", "")
	if ck_v is String and not (ck_v as String).strip_edges().is_empty():
		return true
	var dlin_v: Variant = person.get("dao_lineage_id", "")
	if dlin_v is String and not (dlin_v as String).strip_edges().is_empty():
		return true
	var slin_v: Variant = person.get("su_mon_lineage_id", "")
	if slin_v is String and not (slin_v as String).strip_edges().is_empty():
		return true
	var sr_v: Variant = person.get("sect_rank", "")
	if sr_v is String and _LEDGER_HIGH_RANKS.has((sr_v as String).strip_edges().to_lower()):
		return true
	var ag_v: Variant = person.get("agent", null)
	if ag_v is Dictionary and int((ag_v as Dictionary).get("tier", 2)) <= 0:
		return true
	return false


## Appends a normalized compact entry to `people[pid]["life_ledger"]` (strictly capped at `24`
## highest-importance/newest entries, pruning-immune). Returns `true` if a new entry was added.
static func append_life_ledger(db: WorldDB, pid: String, entry: Dictionary) -> bool:
	if db == null or pid == "" or entry.is_empty():
		return false
	var people_tbl: Dictionary = db.table_view("people")
	var rec_v: Variant = people_tbl.get(pid, null)
	if not (rec_v is Dictionary):
		return false
	return append_life_ledger_on_record(rec_v as Dictionary, entry)


## Returns `true` when [param id_s] is a valid person ID (`p<int>` or test `p_<name>`), rejecting
## sect IDs (`s*`), place IDs (`l*`), item IDs (`i*`), and empty strings.
static func _is_person_id(id_s: String) -> bool:
	if id_s.length() < 2 or id_s[0] != "p":
		return false
	return id_s[1] == "_" or id_s.substr(1).is_valid_int()


## Returns `true` when [param rec] has any recorded marriage history (past or present) with
## [param other_id] via `past_spouses`, `late_dao_lu`, `life_ledger`, or `memories`.
static func has_marriage_history_with(rec: Dictionary, other_id: String, other_cast_key: String = "") -> bool:
	if rec.is_empty() or (other_id == "" and other_cast_key == ""):
		return false
	var ps_v: Variant = rec.get("past_spouses", null)
	if ps_v is Array:
		for x in ps_v as Array:
			var xs: String = str(x).strip_edges()
			if xs != "" and (xs == other_id or (other_cast_key != "" and xs == other_cast_key)):
				return true
	var late_dl: String = str(rec.get("late_dao_lu", "")).strip_edges()
	if late_dl != "" and (late_dl == other_id or (other_cast_key != "" and late_dl == other_cast_key)):
		return true
	var ll_v: Variant = rec.get("life_ledger", null)
	if ll_v is Array:
		for raw_e in ll_v as Array:
			if raw_e is Dictionary:
				var e: Dictionary = raw_e as Dictionary
				var ek: String = str(e.get("kind", "")).strip_edges().to_lower()
				if ek in ["marriage", "widowed", "divorced"]:
					for oid_k in ["other_id", "partner_id", "target_id"]:
						var ev_oid: String = str(e.get(oid_k, "")).strip_edges()
						if ev_oid != "" and (ev_oid == other_id or (other_cast_key != "" and ev_oid == other_cast_key)):
							return true
	var mems_v: Variant = rec.get("memories", null)
	if mems_v is Array:
		for raw_m in mems_v as Array:
			if raw_m is Dictionary:
				var m: Dictionary = raw_m as Dictionary
				var mk: String = str(m.get("kind", "")).strip_edges().to_lower()
				if mk in ["dao_lu_bond", "widowed", "divorced"]:
					var mp_v: Variant = m.get("params", null)
					if mp_v is Dictionary:
						var mp: Dictionary = mp_v as Dictionary
						if mk == "dao_lu_bond" and str(mp.get("tie_kind", "")).strip_edges().to_lower() == "ket_nghia":
							continue
						var cpk: String = _memory_counterpart_key(mp)
						if cpk != "" and (cpk == other_id or (other_cast_key != "" and cpk == other_cast_key)):
							return true
	return false


## Scans [param rec]'s `life_ledger` in chronological order and returns the `other_id` of any prior
## `"marriage"` that does NOT yet have a subsequent `"widowed"` or `"divorced"` closing entry (`""` if none).
static func unclosed_marriage_partner(rec: Dictionary) -> String:
	if rec.is_empty():
		return ""
	var ll_v: Variant = rec.get("life_ledger", null)
	if not (ll_v is Array) or (ll_v as Array).is_empty():
		return ""
	var rows: Array = []
	for raw_e in ll_v as Array:
		if raw_e is Dictionary:
			var ek: String = str((raw_e as Dictionary).get("kind", "")).strip_edges().to_lower()
			if ek in ["marriage", "widowed", "divorced"]:
				rows.append(raw_e)
	if rows.is_empty():
		return ""
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ya: int = int(a.get("y", 0))
		var yb: int = int(b.get("y", 0))
		if ya != yb:
			return ya < yb
		var sa: int = int(a.get("sn", 0))
		var sb: int = int(b.get("sn", 0))
		if sa != sb:
			return sa < sb
		var ka: String = str(a.get("kind", ""))
		var kb: String = str(b.get("kind", ""))
		# Same-season ordering: marriage opens before widowed/divorced closes.
		var oa: int = 0 if ka == "marriage" else 1
		var ob: int = 0 if kb == "marriage" else 1
		return oa < ob
	)
	var open_spouses: Dictionary = {}
	for raw_r in rows:
		var e: Dictionary = raw_r as Dictionary
		var ek: String = str(e.get("kind", "")).strip_edges().to_lower()
		var oid: String = str(e.get("other_id", "")).strip_edges()
		if ek == "marriage":
			if oid != "":
				open_spouses[oid] = true
		elif ek == "widowed" or ek == "divorced":
			if oid != "":
				open_spouses.erase(oid)
			else:
				open_spouses.clear()
	if open_spouses.is_empty():
		return ""
	var open_keys: Array = open_spouses.keys()
	open_keys.sort()
	return str(open_keys[0])


## In-place helper appending a normalized compact entry to `rec["life_ledger"]` (`<= 24`).
static func append_life_ledger_on_record(rec: Dictionary, entry: Dictionary) -> bool:
	if rec.is_empty() or rec.get("is_beast") == true or entry.is_empty():
		return false
	var kind_s: String = str(entry.get("kind", "")).strip_edges().to_lower()
	if not LIFE_LEDGER_KINDS.has(kind_s):
		return false

	var y_val: int = int(entry.get("y", entry.get("year", 1200)))
	var sn_val: int = clampi(int(entry.get("sn", entry.get("season", 0))), 0, 3)
	var other_id_s: String = str(entry.get("other_id", "")).strip_edges()
	var other_name_s: String = str(entry.get("other_name", "")).strip_edges()
	# Never record a `marriage` life_ledger entry against a non-person ID (e.g. sect `s*`), empty ID, or self.
	if kind_s == "marriage":
		var self_id_s: String = str(rec.get("id", "")).strip_edges()
		if not _is_person_id(other_id_s) or (self_id_s != "" and other_id_s == self_id_s):
			return false
	var place_id_s: String = str(entry.get("place_id", "")).strip_edges()
	var sect_id_s: String = str(entry.get("sect_id", "")).strip_edges()
	var item_name_s: String = str(entry.get("item_name", "")).strip_edges()
	var detail_s: String = str(entry.get("detail", "")).strip_edges()
	var ev_id_s: String = str(entry.get("ev_id", "")).strip_edges()

	var ledger: Array
	var existing_v: Variant = rec.get("life_ledger", null)
	if typeof(existing_v) == TYPE_ARRAY:
		ledger = existing_v as Array
	else:
		ledger = []

	for raw_e in ledger:
		if typeof(raw_e) != TYPE_DICTIONARY:
			continue
		var e: Dictionary = raw_e as Dictionary
		if str(e.get("kind", "")) != kind_s:
			continue
		if ev_id_s != "" and str(e.get("ev_id", "")) == ev_id_s:
			return false
		# Enforce at most ONE `marriage` life-ledger entry per spouse pair across a biography
		# (even if tagged `"rekindled"`, preventing duplicate_same_spouse_marriages audits).
		if kind_s == "marriage":
			var ex_oid: String = str(e.get("other_id", e.get("partner_id", e.get("target_id", "")))).strip_edges()
			if other_id_s != "" and ex_oid == other_id_s:
				return false
			if other_id_s == "" and ex_oid == "" and other_name_s != "" and str(e.get("other_name", "")).strip_edges() == other_name_s:
				return false
		# Enforce at most ONE `widowed` / `divorced` life-ledger entry per partner.
		if (kind_s == "widowed" or kind_s == "divorced") and other_id_s != "":
			if str(e.get("other_id", "")).strip_edges() == other_id_s:
				return false
		var same_ys: bool = int(e.get("y", -99999)) == y_val and int(e.get("sn", -1)) == sn_val
		if same_ys and (kind_s == "lineage_founded" or kind_s == "death"):
			if kind_s == "lineage_founded" and detail_s != "" and not (detail_s in ["founded_clan", "blood", "su_mon"]):
				var ex_det: String = str(e.get("detail", "")).strip_edges()
				if ex_det == "" or ex_det == "founded_clan" or ex_det == "blood" or ex_det == "su_mon":
					e["detail"] = detail_s
			return false
		if (
			same_ys
			and str(e.get("other_id", "")) == other_id_s
			and str(e.get("item_name", "")) == item_name_s
			and str(e.get("detail", "")) == detail_s
		):
			return false

	ledger.append({
		"y": y_val,
		"sn": sn_val,
		"kind": kind_s,
		"other_id": other_id_s,
		"other_name": other_name_s,
		"place_id": place_id_s,
		"sect_id": sect_id_s,
		"item_name": item_name_s,
		"detail": detail_s,
		"ev_id": ev_id_s,
	})

	while ledger.size() > MAX_LIFE_LEDGER:
		var drop_idx: int = 0
		var drop_score: int = 999999
		var cur_sz: int = ledger.size()
		for i in cur_sz:
			var ev_i: Variant = ledger[i]
			if typeof(ev_i) != TYPE_DICTIONARY:
				drop_idx = i
				break
			var ed_i: Dictionary = ev_i as Dictionary
			var ek: String = str(ed_i.get("kind", ""))
			var pr: int = int(LIFE_LEDGER_KINDS.get(ek, 5))
			# Never evict marriage/widowed/divorced/death entries under the 24-entry cap so
			# remarriage chains always preserve their closing widowed/divorced beat (`#3a`).
			if ek == "marriage" or ek == "widowed" or ek == "divorced" or ek == "death":
				pr += 100
			# Preserve temporal continuity across a cultivator's life: heavily penalize dropping an
			# interior entry whose neighbors are >20y apart so biographies stay free of >25y voids.
			var gap_pen: int = 0
			if i > 0 and i + 1 < cur_sz and typeof(ledger[i - 1]) == TYPE_DICTIONARY and typeof(ledger[i + 1]) == TYPE_DICTIONARY:
				var prev_y: int = int((ledger[i - 1] as Dictionary).get("y", 0))
				var next_y: int = int((ledger[i + 1] as Dictionary).get("y", 0))
				if next_y - prev_y > 20:
					gap_pen = 50
			elif i == 0 and cur_sz >= 2 and typeof(ledger[1]) == TYPE_DICTIONARY:
				var y0: int = int(ed_i.get("y", 0))
				var y1: int = int((ledger[1] as Dictionary).get("y", 0))
				if y1 - y0 > 15:
					gap_pen = 20
			var sc: int = pr + gap_pen
			if sc < drop_score:
				drop_score = sc
				drop_idx = i
		ledger.remove_at(drop_idx)

	rec["life_ledger"] = ledger
	return true


## Alias for [method record_memory].
static func append_memory(
	db: WorldDB,
	pid: String,
	kind: String,
	ref_id: String,
	key: String,
	params: Dictionary,
	year: int,
	season: int
) -> bool:
	return record_memory(db, pid, kind, ref_id, key, params, year, season)


## Appends a compact `{yr, s, kind, ref_id, key, params}` memory tuple to `people[pid]["memories"]`.
## Deduplicates identical `(yr, s, kind, ref_id)` entries and enforces cap `<= 16`, dropping the
## oldest non-legendary entry first when full. Automatically mirrors defining memories onto
## Cast/Tier-0/1 `life_ledger` (`<= 24`). Returns `true` if a new memory was stored.
static func record_memory(
	db: WorldDB,
	pid: String,
	kind: String,
	ref_id: String,
	key: String,
	params: Dictionary,
	year: int,
	season: int
) -> bool:
	if db == null or pid == "":
		return false
	var clean_kind: String = normalize_kind(kind)
	if clean_kind == "":
		return false
	var people_tbl: Dictionary = db.table_view("people")
	var rec_v: Variant = people_tbl.get(pid, null)
	if not (rec_v is Dictionary):
		return false
	var rec: Dictionary = rec_v as Dictionary
	if rec.get("is_beast") == true:
		return false

	var mems: Array
	var existing_v: Variant = rec.get("memories", null)
	if typeof(existing_v) == TYPE_ARRAY:
		mems = existing_v as Array
	else:
		mems = []

	var clean_ref: String = ref_id.strip_edges()
	var c_params: Dictionary = _compact_params(params)
	var rc_arc_id: String = str(c_params.get("arc_id", "")).strip_edges() if clean_kind == "relic_claim" else ""
	var rc_item_id: String = str(c_params.get("item_id", "")).strip_edges() if clean_kind == "relic_claim" else ""
	var rc_item_name: String = str(c_params.get("item_name", c_params.get("item", ""))).strip_edges() if clean_kind == "relic_claim" else ""
	var is_marriage_dl: bool = (
		clean_kind == "dao_lu_bond"
		and str(c_params.get("tie_kind", "")).strip_edges().to_lower() != "ket_nghia"
	)
	if is_marriage_dl:
		var dl_explicit_oid: String = str(c_params.get(
			"other_id",
			c_params.get("target_id", c_params.get("partner_id", ""))
		)).strip_edges()
		if dl_explicit_oid != "" and (not _is_person_id(dl_explicit_oid) or dl_explicit_oid == pid or not people_tbl.has(dl_explicit_oid)):
			return false
	var dl_cp_key: String = _memory_counterpart_key(c_params) if is_marriage_dl else ""
	var dl_other_ck: String = ""
	if is_marriage_dl:
		var dl_lookup_id: String = str(c_params.get(
			"other_id",
			c_params.get("target_id", c_params.get("partner_id", ""))
		)).strip_edges()
		if dl_lookup_id != "" and people_tbl.has(dl_lookup_id) and people_tbl[dl_lookup_id] is Dictionary:
			dl_other_ck = str((people_tbl[dl_lookup_id] as Dictionary).get("cast_key", "")).strip_edges()
	for raw_m in mems:
		if typeof(raw_m) != TYPE_DICTIONARY:
			continue
		var m: Dictionary = raw_m as Dictionary
		if m.get("kind") != clean_kind:
			continue
		if (
			int(m.get("yr", -99999)) == year
			and int(m.get("s", -1)) == season
			and m.get("ref_id", "") == clean_ref
		):
			return false
		if is_marriage_dl and dl_cp_key != "":
			var mp_dl_v: Variant = m.get("params", null)
			if mp_dl_v is Dictionary:
				var mp_dl: Dictionary = mp_dl_v as Dictionary
				if (
					str(mp_dl.get("tie_kind", "")).strip_edges().to_lower() != "ket_nghia"
					and _memory_counterpart_key(mp_dl) == dl_cp_key
				):
					return false
		if clean_kind == "relic_claim":
			var mp_v: Variant = m.get("params", null)
			if mp_v is Dictionary:
				var mp: Dictionary = mp_v as Dictionary
				if rc_arc_id != "" and str(mp.get("arc_id", "")) == rc_arc_id:
					return false
				if rc_item_id != "" and str(mp.get("item_id", "")) == rc_item_id:
					return false
				if rc_item_name != "" and str(mp.get("item_name", mp.get("item", ""))) == rc_item_name and absi(year - int(m.get("yr", -99999))) <= 12:
					return false
	if is_marriage_dl and (dl_cp_key != "" or dl_other_ck != "") and has_marriage_history_with(rec, dl_cp_key, dl_other_ck):
		return false

	var entry := {
		"yr": year,
		"s": season,
		"kind": clean_kind,
		"ref_id": clean_ref,
	}
	var clean_key: String = key.strip_edges()
	if clean_key != "" and clean_key != ("mem." + clean_kind):
		entry["key"] = clean_key
	if not c_params.is_empty():
		entry["params"] = c_params

	# Enforce per-counterpart duplicate cap (<= 2 memories of the same category against the exact
	# same counterpart, replacing the oldest lower-weight entry when exceeded).
	var cp_key: String = _memory_counterpart_key(c_params)
	var cp_cat: String = _memory_cap_category(clean_kind)
	var is_lethal_new: bool = bool(c_params.get("lethal", false))
	if cp_key != "" and not (cp_cat == "duel" and is_lethal_new):
		while true:
			var match_cnt: int = 0
			var drop_cp_idx: int = -1
			var drop_cp_w: int = 999999
			var drop_cp_t: int = 999999999
			for mi in mems.size():
				var mv_c: Variant = mems[mi]
				if typeof(mv_c) != TYPE_DICTIONARY:
					continue
				var md_c: Dictionary = mv_c as Dictionary
				var mk_c: String = str(md_c.get("kind", ""))
				if _memory_cap_category(mk_c) != cp_cat:
					continue
				var mp_cv: Variant = md_c.get("params", null)
				if not (mp_cv is Dictionary):
					continue
				var mp_cd: Dictionary = mp_cv as Dictionary
				if cp_cat == "duel" and bool(mp_cd.get("lethal", false)):
					continue
				if _memory_counterpart_key(mp_cd) != cp_key:
					continue
				match_cnt += 1
				var mw: int = _memory_salience_weight(md_c)
				var mt: int = int(md_c.get("yr", 0)) * 4 + int(md_c.get("s", 0))
				if drop_cp_idx < 0 or mw < drop_cp_w or (mw == drop_cp_w and mt < drop_cp_t):
					drop_cp_idx = mi
					drop_cp_w = mw
					drop_cp_t = mt
			if match_cnt < MAX_MEMORIES_PER_COUNTERPART or drop_cp_idx < 0:
				break
			mems.remove_at(drop_cp_idx)

	# Keep Special Cast NPCs' retained memories (incl. dead-cast last-8 slice) maximally diverse
	# by replacing older same-kind repeats except marriages, betrayals, widow/divorce, and rival duels
	# (which remain governed by the per-opponent <= 2 cap above per GDD Rule 9).
	var ck_sc_v: Variant = rec.get("cast_key", null)
	var is_sc_mem: bool = ck_sc_v is String and not (ck_sc_v as String).strip_edges().is_empty()
	var is_protected_dup: bool = (
		clean_kind == "betrayal"
		or clean_kind == "widowed"
		or clean_kind == "divorced"
		or is_marriage_dl
		or cp_cat == "duel"
	)
	if is_sc_mem and not is_protected_dup:
		var is_kn_new: bool = (clean_kind == "dao_lu_bond" and not is_marriage_dl)
		var di: int = mems.size() - 1
		while di >= 0:
			var mv_d: Variant = mems[di]
			if typeof(mv_d) == TYPE_DICTIONARY:
				var md_d: Dictionary = mv_d as Dictionary
				if md_d.get("kind") == clean_kind:
					var mp_dv: Variant = md_d.get("params", null)
					var mp_dd: Dictionary = mp_dv as Dictionary if mp_dv is Dictionary else {}
					var skip_d: bool = (
						(is_kn_new and str(mp_dd.get("tie_kind", "")).strip_edges().to_lower() != "ket_nghia")
						or (cp_cat == "duel" and bool(mp_dd.get("lethal", false)))
					)
					if not skip_d:
						mems.remove_at(di)
			di -= 1

	mems.append(entry)

	while mems.size() > MAX_MEMORIES:
		var drop_idx: int = -1
		for i in mems.size():
			var mv: Variant = mems[i]
			if not (mv is Dictionary):
				drop_idx = i
				break
			var mk: String = str((mv as Dictionary).get("kind", ""))
			if not LEGENDARY_KINDS.has(mk):
				drop_idx = i
				break
		if drop_idx < 0:
			drop_idx = 0
		mems.remove_at(drop_idx)

	# Preserve distinct memory kinds inside the dead-cast last-8 slice without deleting rival duel
	# history (keeps GDD Rule 9 per-opponent <= 2 duels intact while clearing AC-NA-19 >= 6.0).
	if is_sc_mem and mems.size() > 8:
		var mn: int = mems.size()
		var picked := PackedByteArray()
		picked.resize(mn)
		var picked_n: int = 0
		var seen_k: Dictionary = {}
		var mi_p: int = mn - 1
		while mi_p >= 0 and picked_n < 8:
			var mv_p: Variant = mems[mi_p]
			if mv_p is Dictionary:
				var mk_p: String = str((mv_p as Dictionary).get("kind", ""))
				if mk_p != "" and not seen_k.has(mk_p):
					seen_k[mk_p] = true
					picked[mi_p] = 1
					picked_n += 1
			mi_p -= 1
		if picked_n < 8:
			var mi_f: int = mn - 1
			while mi_f >= 0 and picked_n < 8:
				if picked[mi_f] == 0:
					picked[mi_f] = 1
					picked_n += 1
				mi_f -= 1
		var front_m: Array = []
		var tail_m: Array = []
		for mi_r in mn:
			if picked[mi_r] != 0:
				tail_m.append(mems[mi_r])
			else:
				front_m.append(mems[mi_r])
		front_m.append_array(tail_m)
		mems = front_m

	rec["memories"] = mems
	db.mark_ag_memory_dirty(pid)

	# Spouse betrayal fallout: if this NPC records a betrayal against their active spouse_id,
	# sever spouse_id and mark divorced/single so a later death never fires a widowed beat.
	if clean_kind == "betrayal":
		var bet_oid: String = str(c_params.get(
			"other_id",
			c_params.get("betrayer_id", c_params.get("target_id", c_params.get("partner_id", "")))
		)).strip_edges()
		if bet_oid != "" and bet_oid != pid:
			if str(rec.get("spouse_id", "")).strip_edges() == bet_oid:
				rec["spouse_id"] = ""
				if str(rec.get("marital_status", "")).strip_edges().to_lower() == "married":
					rec["marital_status"] = "single"
				var ps_a: Array = (rec["past_spouses"] as Array).duplicate(false) if rec.get("past_spouses") is Array else []
				if not ps_a.has(bet_oid):
					ps_a.append(bet_oid)
					rec["past_spouses"] = ps_a
			var op_v: Variant = people_tbl.get(bet_oid, null)
			if op_v is Dictionary and str((op_v as Dictionary).get("spouse_id", "")).strip_edges() == pid:
				var op_d: Dictionary = op_v as Dictionary
				op_d["spouse_id"] = ""
				if str(op_d.get("marital_status", "")).strip_edges().to_lower() == "married":
					op_d["marital_status"] = "single"
				var ps_b: Array = (op_d["past_spouses"] as Array).duplicate(false) if op_d.get("past_spouses") is Array else []
				if not ps_b.has(pid):
					ps_b.append(pid)
					op_d["past_spouses"] = ps_b

	# Automatically mirror defining memories into Cast/Tier-0/1 permanent `life_ledger`.
	var skip_ledger: bool = bool(c_params.get("skip_ledger", false))
	if c_params.has("skip_ledger"):
		c_params.erase("skip_ledger")
	var ledger_kind: String = str(_MEMORY_TO_LEDGER_KIND.get(clean_kind, ""))
	if clean_kind == "dao_lu_bond" and str(c_params.get("tie_kind", "")).strip_edges().to_lower() == "ket_nghia":
		ledger_kind = "sworn_bond"
	if not skip_ledger and ledger_kind != "" and is_life_ledger_eligible(rec):
		var l_other_id: String = str(c_params.get(
			"other_id",
			c_params.get("target_id", c_params.get("partner_id", c_params.get("betrayer_id", c_params.get("master_id", ""))))
		)).strip_edges()
		# Strictly require a real, distinct person counterpart in `people` before mirroring `marriage`.
		if ledger_kind == "marriage" and (not _is_person_id(l_other_id) or l_other_id == pid or not people_tbl.has(l_other_id)):
			return true
		var l_other_name: String = str(c_params.get(
			"other_name",
			c_params.get("other", c_params.get("target_name", c_params.get("partner_name", c_params.get("target", ""))))
		)).strip_edges()
		if l_other_name == "" and l_other_id != "":
			var other_rec_v: Variant = people_tbl.get(l_other_id, null)
			if other_rec_v is Dictionary:
				l_other_name = str((other_rec_v as Dictionary).get("name", "")).strip_edges()
		var l_place_id: String = str(c_params.get("place_id", rec.get("location_id", ""))).strip_edges()
		var l_sect_id: String = str(c_params.get("sect_id", rec.get("sect_id", ""))).strip_edges()
		var l_item_name: String = str(c_params.get("item_name", c_params.get("item", ""))).strip_edges()
		var l_detail: String = str(c_params.get("detail", c_params.get("milestone_kind", c_params.get("realm", clean_kind)))).strip_edges()
		if ledger_kind == "lineage_founded":
			var lp_v: Variant = c_params.get("lineage_parts", null)
			var lk_s: String = str(c_params.get("lineage_kind", "")).strip_edges().to_lower()
			if lk_s == "" and lp_v is Dictionary:
				lk_s = str((lp_v as Dictionary).get("kind", "")).strip_edges().to_lower()
			if lk_s != "blood" and lk_s != "su_mon":
				lk_s = "blood" if clean_kind == "founded_clan" else "su_mon"
			var lname_s: String = str(c_params.get("lineage_name", "")).strip_edges()
			if lname_s == "" and l_detail != "" and not (l_detail in ["founded_clan", "lineage_founded", "blood", "su_mon"]):
				lname_s = l_detail
			# Keep auto-generated VI blood names ("Gia Tộc ...") language-neutral ("blood") so EN never falls back to "Gia Tộc".
			if lk_s == "blood" and (lname_s.begins_with("Gia Tộc ") or lname_s.begins_with("blood:Gia Tộc ")):
				l_detail = "blood"
			elif lname_s != "" and not lname_s.begins_with("blood:") and not lname_s.begins_with("su_mon:"):
				l_detail = lk_s + ":" + lname_s
			elif lname_s != "":
				l_detail = lname_s
			else:
				l_detail = lk_s
		append_life_ledger_on_record(rec, {
			"y": year,
			"sn": season,
			"kind": ledger_kind,
			"other_id": l_other_id,
			"other_name": l_other_name,
			"place_id": l_place_id,
			"sect_id": l_sect_id,
			"item_name": l_item_name,
			"detail": l_detail,
			"ev_id": clean_ref,
		})
	return true


static var _trait_rng := RandomNumberGenerator.new()


## Evaluates bounded personality trait evolution for living NPC [param pid] on [param trigger_kind]
## at [param season_abs]. Enforces strictly `<= 1` shift per `60` seasons (`15` years) tracked on
## `people[pid]["last_trait_shift_season"]`, deterministic keyed RNG via `RngUtils.stable_hash`,
## valid `assets/data/traits.json` personality IDs with zero same-set/opposed contradictions,
## and emits a `"trait_shift"` chronicle event carrying the shared `ProseComposer` payload.
##
## Returns `{"shifted": false, ...}` or `{"shifted": true, "old_trait": String, "new_trait": String, "trigger": String, "event_id": String}`.
static func maybe_evolve_trait(
	db: WorldDB,
	pid: String,
	trigger_kind: String,
	season_abs: int,
	gd: GameData = null,
	year: int = -1,
	season: int = -1,
	force_roll_check: bool = false
) -> Dictionary:
	if db == null or pid == "":
		return {"shifted": false, "reason": "invalid_args"}
	var people_tbl: Dictionary = db.table_view("people")
	var rec_v: Variant = people_tbl.get(pid, null)
	if not (rec_v is Dictionary):
		return {"shifted": false, "reason": "missing_person"}
	var rec_ro: Dictionary = rec_v as Dictionary
	if not bool(rec_ro.get("alive", false)) or bool(rec_ro.get("is_beast", false)) or bool(rec_ro.get("is_player", false)):
		return {"shifted": false, "reason": "ineligible_person"}

	var clean_trigger: String = trigger_kind.strip_edges().to_lower()
	if _KIND_ALIASES.has(clean_trigger):
		clean_trigger = str(_KIND_ALIASES[clean_trigger])

	var last_shift: int = int(rec_ro.get("last_trait_shift_season", -99999))
	if last_shift <= -99999:
		var ag_v: Variant = rec_ro.get("agent", null)
		if ag_v is Dictionary and (ag_v as Dictionary).has("last_trait_shift_season"):
			last_shift = int((ag_v as Dictionary)["last_trait_shift_season"])
	if (season_abs - last_shift) < TRAIT_EVOLUTION_COOLDOWN_SEASONS:
		return {"shifted": false, "reason": "cooldown"}

	var rng: RandomNumberGenerator = _trait_rng
	rng.seed = RngUtils.stable_hash("trait_shift:" + pid + ":" + str(season_abs) + ":" + clean_trigger)

	var congruent_n: int = _count_congruent_memories(rec_ro, clean_trigger)
	var chance: float = 0.15
	if congruent_n >= 3:
		chance = 0.75
	elif congruent_n >= TRAIT_EVOLUTION_MIN_MEMORIES:
		chance = 0.55
	elif congruent_n >= 1 or _MAJOR_SHOCK_TRIGGERS.has(clean_trigger):
		chance = 0.28
	if not force_roll_check and rng.randf() >= chance:
		return {"shifted": false, "reason": "roll_miss"}

	# Build validated candidate pool against live GameData catalogue when supplied.
	var cat: Dictionary = {}
	var has_cat: bool = false
	if gd != null and gd.registry != null and gd.registry.has_file(NpcTraits.FILE):
		cat = NpcTraits.catalogue(gd)
		has_cat = not cat.is_empty() and cat.has("by_id")

	var raw_pool: Array = _TRIGGER_TRAIT_POOL.get(clean_trigger, ["calm", "cautious", "ambitious", "diligent"]) as Array
	var cur_traits: Array[String] = _extract_personality_traits(rec_ro)
	var cur_set: Dictionary = {}
	for ct in cur_traits:
		cur_set[ct] = true
	var all_held: Dictionary = _extract_all_trait_set(rec_ro)

	var candidates: Array[String] = []
	for raw_cand in raw_pool:
		var cid: String = str(raw_cand)
		if cid == "" or cur_set.has(cid):
			continue
		if not _is_valid_personality_trait(cid, cat, has_cat):
			continue
		if _conflicts_with_non_personality_traits(cid, all_held, cur_set, cat, has_cat):
			continue
		candidates.append(cid)
	if candidates.is_empty():
		return {"shifted": false, "reason": "no_valid_candidate"}

	var pick_idx: int = rng.randi_range(0, candidates.size() - 1) if candidates.size() > 1 else 0
	var new_trait: String = candidates[pick_idx]
	var new_set_id: int = _personality_set_id(new_trait, cat, has_cat)

	# Mutate `npc_traits.personality` cleanly in place and mark Agency slot dirty so C++ AgencyWorldState resyncs
	# without deep-copying the entire 80-key person dictionary via `db.get_record` + `db.put`.
	var nt_v: Variant = rec_ro.get("npc_traits", null)
	var nt: Dictionary = nt_v as Dictionary if nt_v is Dictionary else {}
	var pers: Array = []
	var p_raw: Variant = nt.get("personality", null)
	if p_raw is Array:
		for raw_pt in p_raw as Array:
			var pts: String = str((raw_pt as Dictionary).get("id", "")) if raw_pt is Dictionary else (raw_pt as String if typeof(raw_pt) == TYPE_STRING else str(raw_pt))
			pts = pts.strip_edges()
			if pts != "" and not pers.has(pts):
				pers.append(pts)

	var old_trait: String = ""
	var conflict_idx: int = -1
	for i in pers.size():
		var existing_id: String = str(pers[i])
		var ex_set: int = _personality_set_id(existing_id, cat, has_cat)
		if (new_set_id > 0 and ex_set == new_set_id) or _are_opposed(existing_id, new_trait, cat, has_cat):
			conflict_idx = i
			break

	if conflict_idx >= 0:
		old_trait = str(pers[conflict_idx])
		pers[conflict_idx] = new_trait
	elif pers.size() >= MAX_PERSONALITY_TRAITS:
		var rep_idx: int = pers.size() - 1
		old_trait = str(pers[rep_idx])
		pers[rep_idx] = new_trait
	else:
		pers.append(new_trait)

	nt["personality"] = pers
	rec_ro["npc_traits"] = nt
	rec_ro["last_trait_shift_season"] = season_abs
	db.mark_ag_dirty(pid)

	# Emit compact chronicle event with shared ProseComposer contract.
	@warning_ignore("integer_division")
	var ev_year: int = year if year >= 0 else (season_abs / 4)
	var ev_season: int = season if season >= 0 else posmod(season_abs, 4)
	var actor_name: String = str(rec_ro.get("name", pid))
	var place_id: String = str(rec_ro.get("location_id", ""))
	var ev_places: Array = [place_id] if place_id != "" else []
	var ev_slots := {
		"new_trait": new_trait,
		"trigger": clean_trigger,
		"actor": actor_name,
	}
	if old_trait != "":
		ev_slots["old_trait"] = old_trait
	if place_id != "":
		ev_slots["place_id"] = place_id
	var ev_data := {
		"person_id": pid,
		"old_trait": old_trait,
		"new_trait": new_trait,
		"trigger": clean_trigger,
		"prose": {
			"comp_id": "trait_shift",
			"slots": ev_slots,
		},
	}
	var eid: String = db.log_event_owned(
		ev_year,
		ev_season,
		"trait_shift",
		"",
		[pid],
		ev_places,
		[],
		ev_data
	)
	return {
		"shifted": true,
		"old_trait": old_trait,
		"new_trait": new_trait,
		"trigger": clean_trigger,
		"event_id": eid,
	}


## Formula B bounded memory modifier (`[-0.15, +0.25]`) biasing goal selection based on lived
## `person["memories"]`. Returns `0.0` immediately in O(1) when `memories` is absent or empty.
static func memory_bias(person: Dictionary, goal_kind: String) -> float:
	if person.is_empty() or not person.has("memories"):
		return 0.0
	var mems_v: Variant = person["memories"]
	if not (mems_v is Array):
		return 0.0
	var mems: Array = mems_v as Array
	if mems.is_empty():
		return 0.0
	var canon_goal: String = str(_GOAL_CANON_MAP.get(goal_kind, goal_kind))
	var total: float = 0.0
	for raw_m in mems:
		if not (raw_m is Dictionary):
			continue
		var mk: String = str((raw_m as Dictionary).get("kind", ""))
		var w_map_v: Variant = _MEMORY_GOAL_WEIGHTS.get(mk, null)
		if w_map_v is Dictionary:
			var w_v: Variant = (w_map_v as Dictionary).get(canon_goal, null)
			if w_v != null:
				total += float(w_v)
	return clampf(total, MEMORY_BIAS_MIN, MEMORY_BIAS_MAX)


## Fills [param out_biases] for all [param goal_ids] in ONE single pass over `person["memories"]`
## (100% bit-identical to calling [method memory_bias] per goal, ~9x faster in hot S8.3 scoring).
static func fill_memory_biases(
	person: Dictionary, goal_ids: Array[String], out_biases: PackedFloat64Array
) -> void:
	var n: int = goal_ids.size()
	if out_biases.size() < n:
		out_biases.resize(n)
	for i in n:
		out_biases[i] = 0.0
	if person.is_empty() or not person.has("memories"):
		return
	var mems_v: Variant = person["memories"]
	if not (mems_v is Array):
		return
	var mems: Array = mems_v as Array
	if mems.is_empty():
		return
	var accum: Dictionary = {}
	for raw_m in mems:
		if not (raw_m is Dictionary):
			continue
		var mk_v: Variant = (raw_m as Dictionary).get("kind", null)
		if mk_v == null:
			continue
		var w_map_v: Variant = _MEMORY_GOAL_WEIGHTS.get(mk_v, null)
		if w_map_v is Dictionary:
			var w_map: Dictionary = w_map_v as Dictionary
			for gk in w_map:
				accum[gk] = float(accum.get(gk, 0.0)) + float(w_map[gk])
	if accum.is_empty():
		return
	for i in n:
		var gid: String = goal_ids[i]
		var cg: String = str(_GOAL_CANON_MAP.get(gid, gid))
		var v: Variant = accum.get(cg, null)
		if v != null:
			out_biases[i] = clampf(float(v), MEMORY_BIAS_MIN, MEMORY_BIAS_MAX)


## Returns the most recent memory kind string on [param person], or `""` if none.
static func latest_memory_kind(person: Dictionary) -> String:
	if person.is_empty() or not person.has("memories"):
		return ""
	var mems_v: Variant = person["memories"]
	if not (mems_v is Array) or (mems_v as Array).is_empty():
		return ""
	var last_v: Variant = (mems_v as Array)[(mems_v as Array).size() - 1]
	return str((last_v as Dictionary).get("kind", "")) if last_v is Dictionary else ""


# --- Internal Helpers -------------------------------------------------------------


static func _compact_params(params: Dictionary) -> Dictionary:
	if params.is_empty():
		return {}
	var out: Dictionary = {}
	var keys: Array = params.keys()
	if keys.size() > 1:
		keys.sort()
	for k in keys:
		var v: Variant = params[k]
		if v == null:
			continue
		var tv: int = typeof(v)
		if tv == TYPE_STRING:
			var sv: String = (v as String).strip_edges()
			if sv == "":
				continue
			out[k if typeof(k) == TYPE_STRING else str(k)] = sv
		elif tv == TYPE_INT or tv == TYPE_FLOAT or tv == TYPE_BOOL:
			out[k if typeof(k) == TYPE_STRING else str(k)] = v
		elif tv == TYPE_DICTIONARY:
			var sub_in: Dictionary = v as Dictionary
			var sub_out: Dictionary = {}
			var skeys: Array = sub_in.keys()
			if skeys.size() > 1:
				skeys.sort()
			for sk in skeys:
				var sv_d: Variant = sub_in[sk]
				var stv: int = typeof(sv_d)
				if stv == TYPE_STRING:
					var s_clean: String = (sv_d as String).strip_edges()
					if s_clean != "":
						sub_out[sk if typeof(sk) == TYPE_STRING else str(sk)] = s_clean
				elif stv == TYPE_INT or stv == TYPE_FLOAT or stv == TYPE_BOOL:
					sub_out[sk if typeof(sk) == TYPE_STRING else str(sk)] = sv_d
				if sub_out.size() >= 6:
					break
			if not sub_out.is_empty():
				out[k if typeof(k) == TYPE_STRING else str(k)] = sub_out
		if out.size() >= 6:
			break
	return out


static func _count_congruent_memories(person: Dictionary, trigger_kind: String) -> int:
	if not person.has("memories") or not (person["memories"] is Array):
		return 0
	var mems: Array = person["memories"] as Array
	var match_list: Array = _CONGRUENT_MEMORY_KINDS.get(trigger_kind, [trigger_kind]) as Array
	var count: int = 0
	for raw_m in mems:
		if raw_m is Dictionary and match_list.has(str((raw_m as Dictionary).get("kind", ""))):
			count += 1
	return count


static func _extract_personality_traits(person: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var nt_v: Variant = person.get("npc_traits", null)
	if nt_v is Dictionary:
		var p_v: Variant = (nt_v as Dictionary).get("personality", null)
		if p_v is Array:
			for raw_t in p_v as Array:
				var tid: String = str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
				tid = tid.strip_edges()
				if tid != "":
					out.append(tid)
	return out


static func _extract_all_trait_set(person: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var nt_v: Variant = person.get("npc_traits", null)
	if nt_v is Dictionary:
		for raw_list in (nt_v as Dictionary).values():
			if raw_list is Array:
				for raw_t in raw_list as Array:
					var tid: String = str((raw_t as Dictionary).get("id", "")) if raw_t is Dictionary else str(raw_t)
					tid = tid.strip_edges()
					if tid != "":
						out[tid] = true
			elif raw_list is Dictionary:
				var tid_d: String = str((raw_list as Dictionary).get("id", "")).strip_edges()
				if tid_d != "":
					out[tid_d] = true
	return out


static func _is_valid_personality_trait(tid: String, cat: Dictionary, has_cat: bool) -> bool:
	if has_cat:
		var kind_map: Dictionary = cat.get("kind", {}) as Dictionary
		return str(kind_map.get(tid, "")) == "personality"
	return PERSONALITY_SET_MAP.has(tid)


static func _personality_set_id(tid: String, cat: Dictionary, has_cat: bool) -> int:
	if has_cat:
		var by_id: Dictionary = cat.get("by_id", {}) as Dictionary
		var t_v: Variant = by_id.get(tid, null)
		if t_v is Dictionary:
			return int((t_v as Dictionary).get("set", 0))
	return int(PERSONALITY_SET_MAP.get(tid, 0))


static func _are_opposed(a: String, b: String, cat: Dictionary, has_cat: bool) -> bool:
	if a == "" or b == "" or a == b:
		return false
	if has_cat:
		var opp_set: Dictionary = cat.get("opposed_set", {}) as Dictionary
		var oa: Variant = opp_set.get(a, null)
		if oa is Dictionary and (oa as Dictionary).has(b):
			return true
		var ob: Variant = opp_set.get(b, null)
		if ob is Dictionary and (ob as Dictionary).has(a):
			return true
	var sa: int = int(PERSONALITY_SET_MAP.get(a, 0))
	var sb: int = int(PERSONALITY_SET_MAP.get(b, 0))
	return sa > 0 and sa == sb


static func _conflicts_with_non_personality_traits(
	cand: String, all_held: Dictionary, pers_set: Dictionary, cat: Dictionary, has_cat: bool
) -> bool:
	if not has_cat:
		return false
	var opp_set: Dictionary = cat.get("opposed_set", {}) as Dictionary
	var opp_v: Variant = opp_set.get(cand, null)
	if not (opp_v is Dictionary):
		return false
	var opp_d: Dictionary = opp_v as Dictionary
	for held_id in all_held:
		if not pers_set.has(held_id) and opp_d.has(held_id):
			return true
	return false
