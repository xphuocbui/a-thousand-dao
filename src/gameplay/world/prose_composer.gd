class_name ProseComposer
extends RefCounted
## Pure stateless lazy combinatorial prose composer for emergent NPC arcs, personal milestones,
## structured memories, co-location encounters, and macro-historical chronicle events
## (design/gdd/npc-agency-and-arcs.md Rule 11, AC-NA-21; ADR-0010; ADR-0017 2026-12-16 Addendum).
##
## Architectural invariants:
## - Zero WorldDB mutation and zero mutable `static var` state (ADR-0006, AC-GL-30).
## - Zero `session.rng` draws: every clause pick derives deterministically from
##   `RngUtils.keyed_index("prose:" + event_id + ":" + comp_id + ":" + slot_name, count)` (ADR-0002).
## - Zero `src/ui/` imports: interacts with the injected `loc` object via duck-typed method calls.
## - Live EN <-> VI (and `en_PSEUDO`) re-rendering strictly at read time from compact
##   `{comp_id, slots}` payloads persisted on event `data.prose`.

const OVERLAY_DOMAIN: String = "prose_composer"
const OVERLAY_ROOT: String = "res://assets/data/l10n"
const DEFAULT_FALLBACK_LOCALE: String = "en"
const PSEUDO_LOCALE: String = "en_PSEUDO"

const _REALM_ID_BY_INDEX := [
	"luyen_khi",
	"truc_co",
	"ket_dan",
	"nguyen_anh",
	"hoa_than",
]

const _ELEMENT_IDS := {
	"kim": true,
	"moc": true,
	"thuy": true,
	"hoa": true,
	"tho": true,
	"bang": true,
	"loi": true,
	"phong": true,
	"quang": true,
	"am": true,
}

const _RAW_ID_PREFIXES := [
	"arc_",
	"ruin_",
	"lin_",
	"war_",
	"iv_",
	"evt_",
	"ev_",
	"__new_person_",
]


const _CANON_ART_PREFIXES := [
	"azure", "crimson", "jade", "void", "starfall", "cloud", "frost", "thunder",
	"radiant", "obsidian", "gilded", "misty", "scarlet", "astral", "silent", "ninefold",
	"amber", "celestial", "verdant", "cobalt", "sovereign", "moonlit", "saffron", "iron",
]

const _CANON_ART_CORES := [
	"lotus", "dragon", "phoenix", "crane", "tiger", "river", "mountain", "gale",
	"moon", "sun", "pine", "plum", "willow", "wave", "peak", "spirit",
	"orchid", "bamboo", "tortoise", "aurora", "tempest", "ember", "mirror", "dawn",
]

const _CANON_ART_SUFFIXES := [
	"sword scripture", "palm canon", "breath sutra", "dao mantra",
	"soul method", "fist manual", "sabre form", "mind codex",
	"step art", "seal verse", "finger technique", "qi treatise",
	"spear classic", "blade scroll", "heart liturgy", "formation chart",
]

const _CANON_RELIC_PREFIXES := [
	"crimson", "azure", "starlight", "void", "frost", "thunder", "gilded", "moonlit",
	"obsidian", "spirit", "cloud", "celestial", "verdant", "dusk", "dawn", "ancient",
	"scarlet", "cobalt", "amber", "silvered", "sovereign", "radiant", "ebon", "mistborn",
]

const _CANON_RELIC_CORES := [
	"jade", "lotus", "phoenix", "dragon", "bronze", "crystal", "amber", "cinnabar",
	"silver", "coral", "crane", "tortoise", "bamboo", "pearl", "inkstone", "silk",
	"tiger", "plum", "pine", "moonstone", "obsidian", "orchid", "ivory", "jasper",
]

const _CANON_RELIC_SUFFIXES := [
	"mirror", "bell", "cauldron", "seal", "blade", "sword",
	"pagoda", "banner", "orb", "flute", "brush", "lamp",
	"fan", "gourd", "spear", "compass",
]

const _SETBACK_OUTCOMES := {
	"repelled": true,
	"scarred": true,
	"sought_protege": true,
	"setback": true,
	"fail": true,
	"failed": true,
	"loss": true,
	"avenge_failed": true,
	"elder_claim_repelled": true,
	"cauldron_ruined": true,
	"alchemy_setback": true,
	"pilgrimage_repelled": true,
}

const _SOMBER_OUTCOMES := {
	"lethal": true,
	"actor_died": true,
	"annihilation": true,
	"death": true,
	"slain": true,
}

const _SOMBER_MEM_KINDS := {
	"bereavement": true,
	"kin_slain": true,
	"master_slain": true,
	"disciple_slain": true,
	"spouse_died": true,
	"widowed": true,
	"sect_fall": true,
	"sect_shattered": true,
	"death": true,
	"death_duel": true,
	"betrayal": true,
}

## Memory/milestone kinds representing tribulation survival, breakthroughs, seclusion victories,
## or peaceful craft milestones that MUST NEVER receive bereavement/mourning codas (Cycle 4 C4-C).
const _NON_BEREAVEMENT_KINDS := {
	"tribulation_scar": true,
	"tribulation_breakthrough": true,
	"realm_breakthrough": true,
	"breakthrough": true,
	"seclusion_insight": true,
	"seclusion_breakthrough": true,
	"seclusion_trial": true,
	"enlightened": true,
	"holy_pilgrimage": true,
	"pilgrimage_holy_peak": true,
	"grand_concoction": true,
	"alchemy_grand_concoction": true,
	"forged_art": true,
	"forged_relic": true,
	"took_protege": true,
	"founded_clan": true,
	"prestige_gain": true,
}

## Locale-independent sky-framed opening/location indices excluded on sky/holy-peak cores (Cycle 4 C4-C).
const _SKY_GENERAL_OPENING_INDICES := {
	0: true,
	12: true,
}

## Calm/lull general opening indices excluded on violent clashes (wars, shatters, lethal duels, betrayals) (Cycle 7 C7-C).
const _CALM_LULL_GENERAL_OPENING_INDICES := {
	11: true,
	32: true,
	39: true,
}

## Non-alchemy craft opening indices (molten bronze, rare ores, talisman ink/paper) excluded on alchemy concoctions (Cycle 7 C7-C).
const _NON_ALCHEMY_CRAFT_OPENING_INDICES := {
	3: true,
	6: true,
	11: true,
}

## Somber coda indices assuming the actor died (wrong subject on widowed/bereavement) or martial carnage (Cycle 7 C7-C + Cycle 8).
const _NON_MOURNING_SOMBER_CODA_INDICES := {
	2: true,
	3: true,
	5: true,
	8: true,
	11: true,
	13: true,
	15: true,
	18: true,
	19: true,
}

## Personal-mortality / pill somber codas strictly excluded from non-personal place ruins & sect falls (`#11` `e249862`).
const _PERSONAL_MORTALITY_SOMBER_CODA_INDICES := {
	11: true,
	17: true,
}

const _NON_MOURNING_SOMBER_CODA_LEAD_INDICES := {
	13: true,
}

## Public-rumor crowd frame bank excluded on private personal events (`#6`).
const _PRIVATE_EVENT_COMP_IDS := {
	"memory_entry": true,
	"coloc_bond": true,
	"bond_formed": true,
	"milestone_intent": true,
	"milestone_outcome": true,
	"milestone_complete": true,
	"trait_shift": true,
	"trait_drift": true,
	"lineage_founded": true,
	"npc_event": true,
	"arc_stage": true,
	"tie_end": true,
}

## Great Power shift kinds strictly requiring negative/neutral vs non-negative codas (`#12` `e248386`).
const _DECLINE_GP_SHIFT_KINDS := {
	"top6_exit": true,
	"exited_top6": true,
	"sect_demoted": true,
	"sect_shattered": true,
	"sect_fall": true,
	"sect_dissolution": true,
	"sect_schism": true,
}

const _RISE_GP_SHIFT_KINDS := {
	"top6_enter": true,
	"entered_top6": true,
	"sect_promoted": true,
	"hegemon_change": true,
	"hegemon_changed": true,
}

## Water/harbor/ferry/wharf opening & frame indices excluded from mountain-gate / interior scenes (`L305`).
const _WATER_GENERAL_OPENING_INDICES := {
	28: true,
	40: true,
	44: true,
}

const _WATER_FRAME_PARTS_EXCLUDED := {
	1: {1: {2: true, 3: true}},
	2: {1: {3: true}},
	6: {1: {15: true}},
	8: {1: {7: true}},
	9: {1: {10: true}},
	10: {1: {10: true}},
	11: {1: {9: true}},
}

## Technique suffixes that must route to `forged_art` ("created"/"composed"), never `forged_relic` ("forged from ore") (`L252`).
const _TECHNIQUE_SUFFIX_PROBES := [
	"sword scripture", "palm canon", "breath sutra", "dao mantra", "soul method",
	"fist manual", "sabre form", "mind codex", "step art", "seal verse",
	"finger technique", "qi treatise", "spear classic", "blade scroll",
	"heart liturgy", "formation chart", "sword art", "palm method", "blade art",
	"đao thức", "kiếm pháp", "chưởng kinh", "chân kinh", "tâm pháp", "bí tịch",
	"quyền phổ", "thương pháp", "khẩu quyết", "trận đồ", "tâm kinh",
]

const _ALREADY_RUINED_PLACE_PREFIXES := [
	"ruined ", "ruins of ", "ruins in ", "ancient ruins of ", "ancient ruins in ",
	"phế ", "di tích ", "phế tích ", "tàn tích ", "di chỉ ",
]

## General opening indices referencing personal counsel that must not fire on impersonal macro/war events.
const _PERSONAL_ONLY_GENERAL_OPENING_INDICES := {
	5: true,
}

## Martial coda indices restricted off non-battle events (2 = "scorched earth", 3 = "healing-pill prices").
const _SCORCHED_EARTH_MARTIAL_CODA_IDX: int = 2
const _HEALING_PILL_MARTIAL_CODA_IDX: int = 3

## Non-fatal betrayal excluded somber codas (blood/boasts/bitter loss/spirit pill/ash/mortal breath/companions left behind).
const _NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS := {
	2: true,
	3: true,
	5: true,
	11: true,
	15: true,
	17: true,
	18: true,
}

## Personal duel/bond/betrayal events that must never wrap with sweeping geopolitical domain/grounds phrases.
const _PERSONAL_BOND_OR_DUEL_COMP_IDS := {
	"coloc_duel": true,
	"duel_win": true,
	"duel_spar": true,
	"duel_lethal": true,
	"coloc_bond": true,
	"bond_formed": true,
	"coloc_betrayal": true,
	"betrayal": true,
	"marriage": true,
	"dao_lu_bond": true,
	"tie_end": true,
	"memory_entry": true,
}

const _PERSONAL_EXCLUDED_LOC_INLINE_INDICES := {
	8: true,
}
const _PERSONAL_EXCLUDED_LOC_LEAD_INDICES := {
	10: true,
}
const _PERSONAL_EXCLUDED_SECT_INLINE_INDICES := {
	7: true,
}

## Sect wrapper indices referring to sect elders, excluded on ruin delves / pilgrimages / seclusion beats.
const _SECT_ELDERS_INLINE_INDICES := {
	3: true,
}
const _SECT_ELDERS_LEAD_INDICES := {
	4: true,
}

const _VIOLENT_COMP_IDS := {
	"war_declared": true,
	"sect_war": true,
	"sect_war_battle": true,
	"sect_shattered": true,
	"duel_lethal": true,
	"coloc_duel": true,
	"duel_win": true,
	"tick_duel_kill": true,
	"coloc_betrayal": true,
	"betrayal": true,
	"ht_fallen": true,
}

const _SKY_LOC_INLINE_INDICES := {
	7: true,
}

## Dynamic Vietnamese ruin/abode/remnant place-name prefixes translated cleanly in EN (Cycle 4 C4-C).
## Ordered longest-prefix-first so compound prefixes match before shorter bases; proper noun suffixes
## (personal/sect/region names) are preserved verbatim. VI locale leaves all names untouched.
const _VI_DYNAMIC_PLACE_PREFIXES := [
	["phế động phủ của ", "Ruined Abode of "], ["phế động phủ ở ", "Ruined Abode in "], ["phế động phủ ", "Ruined Abode of "],
	["động phủ cũ của ", "Former Abode of "], ["động phủ của ", "Cave Abode of "], ["động phủ ở ", "Cave Abode in "], ["động phủ ", "Cave Abode of "],
	["di tích cổ của ", "Ancient Ruins of "], ["di tích cổ ở ", "Ancient Ruins in "], ["di tích cổ ", "Ancient Ruins of "],
	["di tích của ", "Ruins of "], ["di tích ở ", "Ruins in "], ["di tích ", "Ruins of "],
	["phế tích của ", "Ruins of "], ["phế tích ở ", "Ruins in "], ["phế tích ", "Ruins of "],
	["tàn tích của ", "Ruins of "], ["tàn tích ở ", "Ruins in "], ["tàn tích ", "Ruins of "],
	["di chỉ của ", "Ruins of "], ["di chỉ ở ", "Ruins in "], ["di chỉ ", "Ruins of "],
	["cố địa của ", "Former Grounds of "], ["cố địa ở ", "Former Grounds in "], ["cố địa ", "Former Grounds of "],
	["bí cảnh của ", "Secret Realm of "], ["bí cảnh ở ", "Secret Realm in "], ["bí cảnh ", "Secret Realm of "],
	["phúc địa của ", "Blessed Land of "], ["phúc địa ở ", "Blessed Land in "], ["phúc địa ", "Blessed Land of "],
]
const _VI_DYNAMIC_PLACE_SUFFIXES := [
	[" phúc địa", " Blessed Land"], [" bí cảnh", " Secret Realm"], [" động phủ", " Cave Abode"],
	[" di tích cổ", " Ancient Ruins"], [" di tích", " Ruins"], [" phế tích", " Ruins"],
	[" tàn tích", " Ruins"], [" di chỉ", " Ruins"], [" cố địa", " Former Grounds"],
]

static var _stateless_doc_cache: Dictionary = {}

const _INTROVERTED_TRAITS := {
	"reclusive": true,
	"cautious": true,
	"paranoid": true,
	"stoic": true,
	"humble": true,
}

## Drawn/stalemate/truce war outcomes that must NEVER receive winner/conqueror codas (Cycle 11).
const _DRAWN_WAR_OUTCOMES := {
	"truce": true,
	"forced_truce": true,
	"treaty": true,
	"armistice": true,
	"peace": true,
	"pact": true,
	"draw": true,
	"stalemate": true,
	"exhaustion": true,
	"inconclusive": true,
	"withdrawn": true,
	"dissolved": true,
	"default": true,
	"": true,
}

const _VICTORY_WAR_OUTCOMES := {
	"victory": true,
	"won": true,
	"attacker_won": true,
	"defender_won": true,
	"conquest": true,
	"annihilation": true,
	"shattered": true,
	"crushed": true,
}

const _DRAWN_WAR_EXCLUDED_MARTIAL_CODAS := {
	2: true, 4: true, 6: true, 8: true, 23: true, 26: true, 31: true, 33: true,
}

const _DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS := {
	27: true,
}

## Combat duel events where solitude/sect-politics/empty-filler codas & inflections are barred (Cycle 11).
const _COMBAT_DUEL_COMP_IDS := {
	"coloc_duel": true,
	"duel_win": true,
	"duel_spar": true,
	"duel_lethal": true,
	"tick_duel_kill": true,
}

const _NON_DUEL_GUARDED_CODA_INDICES := {
	0: true, 4: true, 8: true, 9: true, 11: true, 17: true,
}

const _NON_DUEL_GUARDED_CODA_LEAD_INDICES := {
	6: true,
}

const _MACRO_COMP_IDS := {
	"dynamic_era_shift": true,
	"ruin_formed": true,
	"ruin_deepened": true,
	"great_power_shift": true,
	"sect_shattered": true,
	"sect_schism": true,
	"war_declared": true,
	"war_ended": true,
	"ht_ascended": true,
	"ht_fallen": true,
}

const _IMPERSONAL_MACRO_COMP_IDS := {
	"dynamic_era_shift": true,
	"ruin_formed": true,
	"ruin_deepened": true,
	"great_power_shift": true,
	"sect_shattered": true,
	"sect_schism": true,
	"war_declared": true,
	"war_ended": true,
	"sect_war": true,
	"sect_war_battle": true,
}

const _RUIN_CODA_ALLOWED_COMP_IDS := {
	"ruin_formed": true,
	"ruin_deepened": true,
	"sect_shattered": true,
	"sect_schism": true,
}

const _PEACEFUL_MILESTONE_KINDS := {
	"seclusion_trial": true,
	"seclusion_insight": true,
	"seclusion_breakthrough": true,
	"enlightened": true,
	"scarred": true,
	"alchemy_grand_concoction": true,
	"grand_concoction": true,
	"cauldron_ruined": true,
	"alchemy_setback": true,
	"pilgrimage_holy_peak": true,
	"holy_pilgrimage": true,
	"pilgrimage_repelled": true,
	"ruin_pilgrimage": true,
	"pilgrimage_insight": true,
	"forge_signature_art_or_relic": true,
	"forged_art": true,
	"forged_relic": true,
	"take_protege": true,
	"took_protege": true,
	"sought_protege": true,
	"found_branch_clan": true,
	"founded_clan": true,
	"prestige_gain": true,
}

const _MEMORY_EXCLUDED_GENERAL_OPENINGS := {
	10: true,
	17: true,
	20: true,
	21: true,
	25: true,
}

const _CAUSE_ELIGIBLE_COMP_IDS := {
	"coloc_duel": true,
	"duel_win": true,
	"duel_spar": true,
	"duel_lethal": true,
	"coloc_betrayal": true,
	"betrayal": true,
	"arc_stage": true,
	"arc_climax": true,
	"coloc_bond": true,
	"bond_formed": true,
	"milestone_intent": true,
	"milestone_outcome": true,
	"milestone_complete": true,
	"war_declared": true,
	"war_ended": true,
	"sect_schism": true,
	"sect_shattered": true,
	"npc_event": true,
}


## Returns `true` when [param ev] carries a valid lazy `ProseComposer` descriptor at
## `ev["data"]["prose"]` (or top-level `ev["prose"]`) with a non-empty `comp_id`.
static func has_composer_payload(ev: Dictionary) -> bool:
	if ev.is_empty():
		return false
	var prose: Dictionary = _extract_prose_payload(ev)
	return not prose.is_empty() and not str(prose.get("comp_id", "")).strip_edges().is_empty()


## Pure read-time expansion of a compact `(comp_id, slots)` descriptor into localized prose
## using [param loc]'s cached `prose_composer` Tier-2 overlay bank, seeded deterministically
## by [param event_id] (ADR-0002, ADR-0010, ADR-0017).
static func compose(
	loc, comp_id: String, slots: Dictionary, event_id: String, dedupe_ctx: Dictionary = {}
) -> String:
	return compose_for_locale(loc, comp_id, slots, event_id, "", dedupe_ctx)


## Pure read-time event wrapper: extracts `ev["data"]["prose"]`, resolves entity IDs
## (`actor_id`, `target_id`, `place_id`, `sect_id`, `other_sect_id`, `relic_id`/`item_id`)
## via read-only `db.peek_record(...)` lookups, and delegates to [method compose_for_locale].
## Never mutates [param ev] or [param db].
static func compose_event(
	loc, ev: Dictionary, db = null, locale_override: String = "", dedupe_ctx: Dictionary = {}
) -> String:
	if ev.is_empty():
		return ""
	var prose: Dictionary = _extract_prose_payload(ev)
	if prose.is_empty():
		return ""
	var comp_id: String = str(prose.get("comp_id", "")).strip_edges()
	if comp_id.is_empty():
		return ""
	var slots: Dictionary = _prepare_event_slots(ev, db)
	var eid: String = str(ev.get("id", prose.get("event_id", ""))).strip_edges()
	return compose_for_locale(loc, comp_id, slots, eid, locale_override, dedupe_ctx)


## Pure read-only helper translating runtime-generated Vietnamese ruin/abode/remnant place names
## into natural English when [param is_en] is true (e.g. `"Phế động phủ của Trịnh Hồng Tiên"` ->
## `"Ruined Abode of Trịnh Hồng Tiên"`), while preserving proper personal/sect/region names verbatim
## and leaving Vietnamese locale untouched (Cycle 4 C4-C).
static func localize_dynamic_place_name(raw_name: String, is_en: bool) -> String:
	var s: String = raw_name.strip_edges()
	if not is_en or s.is_empty():
		return raw_name
	var low_s: String = s.to_lower()
	for pair in _VI_DYNAMIC_PLACE_PREFIXES:
		var vi_pref: String = str(pair[0])
		var plen: int = vi_pref.length()
		if s.length() > plen and low_s.begins_with(vi_pref):
			var suffix: String = s.substr(plen).strip_edges()
			if not suffix.is_empty():
				return str(pair[1]) + suffix
	for spair in _VI_DYNAMIC_PLACE_SUFFIXES:
		var vi_suf: String = str(spair[0])
		var slen: int = vi_suf.length()
		if s.length() > slen and low_s.ends_with(vi_suf):
			var stem: String = s.substr(0, s.length() - slen).strip_edges()
			if not stem.is_empty():
				return stem + str(spair[1])
	return raw_name


## Pure read-only inline pass translating lingering Vietnamese fallback labels such as
## rogue tournament champion `(Tán Tu)` into English `(Rogue Cultivator)` at EN render boundaries
## while preserving bilingual glossary parentheticals and leaving VI locale untouched.
static func localize_inline_vi_terms_en(text: String) -> String:
	if text.is_empty():
		return text
	var out: String = text
	if out.contains("Tán Tu"):
		if out.contains("Tán Tu Liên Minh"):
			out = out.replace("Tán Tu Liên Minh", "Rogue Cultivator League")
		if out.contains("(Tán Tu)"):
			out = out.replace("(Tán Tu)", "(Rogue Cultivator)")
		if out.contains(", Tán Tu)"):
			out = out.replace(", Tán Tu)", ", Rogue Cultivator)")
		if out.strip_edges() == "Tán Tu":
			out = "Rogue Cultivator"
	var low_probe: String = out.to_lower()
	if low_probe.contains("gia tộc ") or low_probe.contains("chi tộc "):
		for vi_clan_pref in ["gia tộc ", "chi tộc "]:
			var plen: int = vi_clan_pref.length()
			var search_from: int = 0
			while search_from < out.length():
				var idx: int = out.to_lower().find(vi_clan_pref, search_from)
				if idx < 0:
					break
				var prev_ok: bool = true
				if idx > 0:
					var prev_ch: String = out.substr(idx - 1, 1)
					prev_ok = prev_ch in [" ", "\t", "\n", "(", "\"", "'", ":", ",", ";", "-", "—", "/"]
				var after_pos: int = idx + plen
				var next_ok: bool = after_pos < out.length()
				if next_ok:
					var next_ch: String = out.substr(after_pos, 1)
					next_ok = not (next_ch in [" ", "\t", "\n", ")", ".", ",", ";", ":", "!", "?", "—"])
				if prev_ok and next_ok:
					var en_pref: String = "House of "
					out = out.substr(0, idx) + en_pref + out.substr(after_pos)
					search_from = idx + en_pref.length()
				else:
					search_from = idx + 1
	# Localize lingering Vietnamese lineage suffixes ("Nhất Mạch", "Huyết Mạch", "Sư Môn", etc.) in EN (Cycle 7 C7-C).
	low_probe = out.to_lower()
	if (
		low_probe.contains(" nhất mạch")
		or low_probe.contains(" huyết mạch")
		or low_probe.contains(" sư môn")
		or low_probe.contains(" đạo thống")
		or low_probe.contains(" truyền thừa")
		or low_probe.contains(" thị thế gia")
		or low_probe.contains(" gia chi tộc")
		or low_probe.contains(" thị tông tộc")
	):
		const _VI_LINEAGE_SUFFIX_MAP := [
			[" thị thế gia", " Bloodline Clan"],
			[" gia chi tộc", " Branch Clan"],
			[" thị tông tộc", " Ancestral Clan"],
			[" nhất mạch", " Inheritance"],
			[" huyết mạch", " Bloodline"],
			[" sư môn", " Inheritance"],
			[" đạo thống", " Inheritance"],
			[" truyền thừa", " Inheritance"],
		]
		for lpair in _VI_LINEAGE_SUFFIX_MAP:
			var vi_suf: String = str(lpair[0])
			var en_suf: String = str(lpair[1])
			var slen: int = vi_suf.length()
			var s_from: int = 0
			while s_from < out.length():
				var s_idx: int = out.to_lower().find(vi_suf, s_from)
				if s_idx < 0:
					break
				var end_pos: int = s_idx + slen
				var end_ok: bool = (end_pos >= out.length())
				if not end_ok:
					var after_ch: String = out.substr(end_pos, 1)
					end_ok = after_ch in [" ", "\t", "\n", ")", ".", ",", ";", ":", "!", "?", "—", "\"", "'", "/"]
				if end_ok:
					out = out.substr(0, s_idx) + en_suf + out.substr(end_pos)
					s_from = s_idx + en_suf.length()
				else:
					s_from = s_idx + 1
	return out


## Pure read-only inline pass replacing embedded runtime Vietnamese ruin/abode/remnant place names
## and rogue fallback terms inside already-assembled English chronicle sentences (zero mutation, fast O(1) bailout).
static func localize_inline_vi_places_en(text: String) -> String:
	if text.is_empty():
		return text
	var out: String = localize_inline_vi_terms_en(text)
	var low_probe: String = out.to_lower()
	if (
		not low_probe.contains("động phủ")
		and not low_probe.contains("di tích")
		and not low_probe.contains("phế tích")
		and not low_probe.contains("tàn tích")
		and not low_probe.contains("di chỉ")
		and not low_probe.contains("cố địa")
		and not low_probe.contains("bí cảnh")
		and not low_probe.contains("phúc địa")
	):
		return out
	for pair in _VI_DYNAMIC_PLACE_PREFIXES:
		var vi_pref: String = str(pair[0])
		var en_pref: String = str(pair[1])
		var plen: int = vi_pref.length()
		var search_from: int = 0
		while search_from < out.length():
			var idx: int = out.to_lower().find(vi_pref, search_from)
			if idx < 0:
				break
			var prev_ok: bool = true
			if idx > 0:
				var prev_ch: String = out.substr(idx - 1, 1)
				prev_ok = prev_ch in [" ", "\t", "\n", "(", "\"", "'", ":", ",", ";", "-", "—", "/"]
			var after_pos: int = idx + plen
			var next_ok: bool = after_pos < out.length()
			var next_ch: String = out.substr(after_pos, 1) if next_ok else ""
			var next_is_boundary: bool = (not next_ok) or (next_ch in [" ", "\t", "\n", ")", ".", ",", ";", ":", "!", "?", "—"])
			var next_is_upper: bool = next_ok and (not next_is_boundary) and (next_ch == next_ch.to_upper() and next_ch != next_ch.to_lower())
			# Compound Sino-Vietnamese suffix (e.g. "Địa Linh Phúc Địa" followed by lowercase prose/punctuation)
			# must translate as "... Blessed Land" without injecting a dangling "of ".
			if en_pref.ends_with(" of ") and idx > 0 and (next_is_boundary or not next_is_upper):
				var before_trim: String = out.substr(0, idx).strip_edges()
				var prev_word_ok: bool = false
				if not before_trim.is_empty():
					var lw_parts: PackedStringArray = before_trim.split(" ", false)
					if not lw_parts.is_empty():
						var lw0: String = str(lw_parts[lw_parts.size() - 1]).substr(0, 1)
						prev_word_ok = (lw0 == lw0.to_upper() and lw0 != lw0.to_lower())
				if prev_word_ok:
					var noun_only: String = en_pref.substr(0, en_pref.length() - 4) + (" " if vi_pref.ends_with(" ") else "")
					out = out.substr(0, idx) + noun_only + out.substr(after_pos)
					search_from = idx + noun_only.length()
					continue
			if next_ok:
				next_ok = not next_is_boundary
			if prev_ok and next_ok and next_is_upper:
				out = out.substr(0, idx) + en_pref + out.substr(after_pos)
				search_from = idx + en_pref.length()
			else:
				search_from = idx + 1
	return out


## Pure read-only helper masking dynamic entity proper names (`actor`, `target`, `place`, `sect`,
## `other_sect`, `item`, `lineage`) to canonical `<NAME>` / `<PLACE>` / `<SECT>` / `<ITEM>` /
## `<LINEAGE>` placeholders for genuine name-masked stem-entropy measurement (AC-NA-21).
static func mask_proper_names(
	text: String, slots: Dictionary, loc = null, locale_override: String = ""
) -> String:
	if text.is_empty():
		return ""
	var loc_obj: Object = _resolve_loc_provider(loc)
	var eff_locale_override: String = locale_override.strip_edges()
	var doc: Dictionary = _load_bank_doc(loc_obj, eff_locale_override)
	var records: Dictionary = doc.get("records", {}) as Dictionary if doc.get("records") is Dictionary else {}
	var defaults: Dictionary = _dict(records.get("defaults"))
	var req_lang: String = _effective_lang_code(loc_obj, eff_locale_override, doc)
	var tokens: Dictionary = _build_resolved_tokens(loc_obj, records, defaults, slots, eff_locale_override, req_lang == "en")
	return _apply_name_masks(text, tokens, defaults)


## Pure read-only event wrapper for [method mask_proper_names]: resolves entity display names
## from [param ev] and [param db] without mutating either.
static func mask_event_headline(
	text: String, loc, ev: Dictionary, db = null, locale_override: String = ""
) -> String:
	if text.is_empty() or ev.is_empty():
		return text
	var slots: Dictionary = _prepare_event_slots(ev, db)
	return mask_proper_names(text, slots, loc, locale_override)


static func _prepare_event_slots(ev: Dictionary, db = null) -> Dictionary:
	var prose: Dictionary = _extract_prose_payload(ev)
	var raw_slots_v: Variant = prose.get("slots", {})
	var slots: Dictionary = (raw_slots_v as Dictionary).duplicate(true) if raw_slots_v is Dictionary else {}
	var ev_data_v: Variant = ev.get("data", {})
	var ev_data: Dictionary = ev_data_v as Dictionary if ev_data_v is Dictionary else {}

	# Populate missing entity IDs from event-level arrays when omitted in compact slots.
	var people_arr: Array = Array(ev.get("people", [])) if ev.get("people") is Array else []
	if not _has_any_nonempty(slots, ["actor_name", "actor", "actor_id", "person_id", "lead_a", "lead_a_id", "lead_a_name", "founder_id", "founder", "survivor_id", "survivor", "winner_id", "winner", "a"]):
		if people_arr.size() >= 1:
			slots["actor_id"] = str(people_arr[0]).strip_edges()
	if not _has_any_nonempty(slots, ["target_name", "target", "target_id", "other_name", "other", "other_id", "partner_name", "partner", "partner_id", "lead_b", "lead_b_id", "lead_b_name", "foil_id", "foil", "fallen_id", "fallen", "loser_id", "loser", "protege_id", "protege", "b"]):
		if people_arr.size() >= 2:
			slots["target_id"] = str(people_arr[1]).strip_edges()

	var places_arr: Array = Array(ev.get("places", [])) if ev.get("places") is Array else []
	if not _has_any_nonempty(slots, ["place_name", "place", "place_id"]):
		if places_arr.size() >= 1:
			slots["place_id"] = str(places_arr[0]).strip_edges()
		elif str(ev_data.get("place_id", "")).strip_edges() != "":
			slots["place_id"] = str(ev_data.get("place_id", "")).strip_edges()

	var items_arr: Array = Array(ev.get("items", [])) if ev.get("items") is Array else []
	if not _has_any_nonempty(slots, ["item_name", "art_name", "relic_name", "item", "created_name", "relic_id", "item_id"]) and not (slots.get("name_parts") is Dictionary):
		if items_arr.size() >= 1:
			slots["relic_id"] = str(items_arr[0]).strip_edges()

	if not _has_any_nonempty(slots, ["sect_name", "sect", "sect_id", "parent_sect_name", "parent_sect", "parent_sect_id"]):
		var ev_sid: String = _first_nonempty(ev_data, ["parent_sect_name", "parent_sect", "parent_sect_id", "sect_id"])
		if ev_sid != "":
			if _is_raw_id(ev_sid):
				slots["sect_id"] = ev_sid
			else:
				slots["sect"] = ev_sid
	if not _has_any_nonempty(slots, ["other_sect_name", "other_sect", "other_sect_id", "splinter_sect_name", "splinter_sect", "splinter_sect_id"]):
		var ev_psid: String = _first_nonempty(ev_data, ["splinter_sect_name", "splinter_sect", "splinter_sect_id", "prev_sect_id"])
		if ev_psid != "":
			if _is_raw_id(ev_psid):
				slots["other_sect_id"] = ev_psid
			else:
				slots["other_sect"] = ev_psid

	# Preserve concrete Great Power shift kind when event data specifies a concrete shift (e.g. `sect_schism`)
	# even if compact slots stored `"default"` or omitted `kind`.
	var comp_id_norm: String = str(prose.get("comp_id", "")).strip_edges().to_lower()
	if comp_id_norm == "great_power_shift":
		var sk_slot: String = str(slots.get("kind", "")).strip_edges().to_lower()
		if sk_slot.is_empty() or sk_slot == "default":
			var ev_sk: String = str(ev_data.get("shift_kind", ev_data.get("kind", ""))).strip_edges().to_lower()
			if not ev_sk.is_empty() and ev_sk != "default":
				slots["kind"] = ev_sk
			elif bool(ev_data.get("is_hegemon_change", false)):
				slots["kind"] = "hegemon_change"
			elif bool(ev_data.get("is_top6", false)) and not bool(ev_data.get("was_top6", false)):
				slots["kind"] = "top6_enter"
			elif bool(ev_data.get("was_top6", false)) and not bool(ev_data.get("is_top6", false)):
				slots["kind"] = "top6_exit"

	# Carry event-level outcome / cause context / name_parts / lineage_parts / fallback_reason if omitted in slots.
	if not _has_any_nonempty(slots, ["outcome", "result"]):
		var ev_oc: String = str(ev_data.get("outcome", ev_data.get("fallback_reason", ""))).strip_edges()
		if ev_oc != "":
			slots["outcome"] = ev_oc
	if not slots.has("cause_kind") and ev_data.has("cause_key"):
		var ck_ev: String = str(ev_data.get("cause_key", "")).strip_edges()
		if ck_ev != "":
			slots["cause_kind"] = ck_ev
	for ck in ["hook_kind", "arc_kind", "tie_kind", "memory_trigger", "rival_reason", "cause_kind", "cause", "trigger_reason", "named_key", "ruin_name", "title", "winner_sect_id"]:
		if not slots.has(ck) and ev_data.has(ck):
			var cv: String = str(ev_data.get(ck, "")).strip_edges()
			if cv != "" or ck == "winner_sect_id":
				slots[ck] = cv
	if not slots.has("lethal") and ev_data.has("lethal"):
		slots["lethal"] = bool(ev_data.get("lethal", false))
	if not slots.has("upset") and ev_data.has("upset"):
		slots["upset"] = bool(ev_data.get("upset", false))
	if not slots.has("name_parts") and ev_data.get("name_parts") is Dictionary:
		slots["name_parts"] = (ev_data["name_parts"] as Dictionary).duplicate(true)
	if not slots.has("lineage_parts") and ev_data.get("lineage_parts") is Dictionary:
		slots["lineage_parts"] = (ev_data["lineage_parts"] as Dictionary).duplicate(true)

	# Read-only WorldDB resolution of entity IDs -> display names.
	if db != null and db is Object and (db as Object).has_method(&"peek_record"):
		var db_obj: Object = db as Object
		_resolve_db_person_into(db_obj, slots, "actor", ["actor_id", "person_id", "lead_a_id", "lead_a", "founder_id", "survivor_id", "winner_id", "a", "actor"])
		_resolve_db_person_into(db_obj, slots, "target", ["target_id", "other_id", "partner_id", "lead_b_id", "lead_b", "foil_id", "fallen_id", "loser_id", "protege_id", "b", "target", "other", "partner"])
		_resolve_db_record_into(db_obj, "places", slots, "place", ["place_id", "place"])
		_resolve_db_record_into(db_obj, "sects", slots, "sect", ["parent_sect_name", "parent_sect_id", "parent_sect", "sect_id", "sect"])
		_resolve_db_record_into(db_obj, "sects", slots, "other_sect", ["splinter_sect_name", "splinter_sect_id", "splinter_sect", "other_sect_id", "other_sect"])
		_resolve_db_item_into(db_obj, slots, ["relic_id", "item_id", "item"])
		# Also inherit realm from actor record if omitted in slots.
		if not slots.has("realm") and not slots.has("realm_index"):
			var aid: String = _first_nonempty(slots, ["actor_id", "person_id", "lead_a_id", "lead_a", "founder_id", "a"])
			if aid != "":
				var prec_v: Variant = db_obj.call(&"peek_record", "people", aid)
				if prec_v is Dictionary and not (prec_v as Dictionary).is_empty():
					slots["realm_index"] = int((prec_v as Dictionary).get("realm_index", 0))
	return slots


## Pure read-time composition with optional explicit [param locale_override] (used by read-only
## queries when caller requests a specific locale without mutating the active `Loc` singleton).
static func compose_for_locale(
	loc,
	comp_id: String,
	slots: Dictionary,
	event_id: String,
	locale_override: String = "",
	dedupe_ctx: Dictionary = {}
) -> String:
	var res: Dictionary = _compose_with_meta(loc, comp_id, slots, event_id, locale_override, dedupe_ctx)
	return str(res.get("text", ""))


## Pure read-only composition diagnostic returning the rendered prose together with the winning
## locale-invariant `echo_try` index, `seed_eid`, selected core/grammar templates, and wrap flags.
static func compose_debug_indices(
	loc,
	comp_id: String,
	slots: Dictionary,
	event_id: String,
	locale_override: String = "",
	dedupe_ctx: Dictionary = {}
) -> Dictionary:
	return _compose_with_meta(loc, comp_id, slots, event_id, locale_override, dedupe_ctx)


## Creates a fresh surface-scoped deterministic corpus recency memory dictionary
## (`"chronicle"`, `"biography"`, or `"watched_cast"`). Zero mutable static state (ADR-0006).
static func new_dedupe_ctx(surface: String = "chronicle") -> Dictionary:
	var sf: String = surface.strip_edges().to_lower()
	match sf:
		"biography":
			return {
				"surface": "biography",
				"max_coda_repeat": 1,
				"max_core_repeat": 1,
				"max_bt_repeat": 1,
				"max_inflect_repeat": 1,
				"max_open_repeat": 1,
				"max_cause_repeat": 1,
				"window_open": 16,
				"window_core": 24,
				"window_coda": 16,
				"window_cause": 24,
				"window_loc": 14,
				"max_5gram_repeat": 3,
				"recent_open_keys": [],
				"recent_core_keys": [],
				"recent_coda_keys": [],
				"recent_cause_keys": [],
				"recent_loc_keys": [],
				"seen_body_keys": {},
				"ngram_counts": {},
			}
		"watched_cast":
			return {
				"surface": "watched_cast",
				"max_coda_repeat": 1,
				"max_core_repeat": 1,
				"max_bt_repeat": 1,
				"max_inflect_repeat": 1,
				"max_open_repeat": 1,
				"max_cause_repeat": 1,
				"window_open": 20,
				"window_core": 28,
				"window_coda": 20,
				"window_cause": 32,
				"window_loc": 18,
				"max_5gram_repeat": 3,
				"watched_window_years": 10,
				"recent_open_keys": [],
				"recent_core_keys": [],
				"recent_coda_keys": [],
				"recent_cause_keys": [],
				"recent_loc_keys": [],
				"seen_body_keys": {},
				"ngram_counts": {},
			}
		_:
			return {
				"surface": "chronicle",
				"max_coda_repeat": 1,
				"max_core_repeat": 1,
				"max_bt_repeat": 1,
				"max_inflect_repeat": 1,
				"max_open_repeat": 1,
				"max_cause_repeat": 1,
				"window_open": 50,
				"window_core": 50,
				"window_coda": 50,
				"window_cause": 40,
				"window_loc": 24,
				"max_5gram_repeat": 2,
				"recent_open_keys": [],
				"recent_core_keys": [],
				"recent_coda_keys": [],
				"recent_cause_keys": [],
				"recent_loc_keys": [],
				"seen_body_keys": {},
				"ngram_counts": {},
			}


static func _push_ring_key(dedupe_ctx: Dictionary, arr_name: String, key: String, max_len: int) -> void:
	if key.is_empty() or max_len <= 0:
		return
	if not (dedupe_ctx.get(arr_name) is Array):
		dedupe_ctx[arr_name] = []
	var arr: Array = dedupe_ctx[arr_name] as Array
	arr.append(key)
	while arr.size() > max_len:
		arr.pop_front()


static func _commit_dedupe_selection(dedupe_ctx: Dictionary, res: Dictionary) -> void:
	if dedupe_ctx.is_empty() or res.is_empty():
		return
	var g_tpl: String = str(res.get("grammar_tpl", ""))
	var ck: String = str(res.get("coda_dedupe_key", ""))
	if ck != "" and g_tpl.contains("{coda}"):
		if not (dedupe_ctx.get("coda_counts") is Dictionary):
			dedupe_ctx["coda_counts"] = {}
		var cc: Dictionary = dedupe_ctx["coda_counts"] as Dictionary
		cc[ck] = int(cc.get(ck, 0)) + 1
		_push_ring_key(dedupe_ctx, "recent_coda_keys", ck, int(dedupe_ctx.get("window_coda", 16)))
	var clk: String = str(res.get("coda_lead_dedupe_key", ""))
	if clk != "" and g_tpl.contains("{coda_lead}"):
		if not (dedupe_ctx.get("coda_lead_counts") is Dictionary):
			dedupe_ctx["coda_lead_counts"] = {}
		var clc: Dictionary = dedupe_ctx["coda_lead_counts"] as Dictionary
		clc[clk] = int(clc.get(clk, 0)) + 1
	var core_k: String = str(res.get("core_dedupe_key", ""))
	if core_k != "":
		if not (dedupe_ctx.get("core_counts") is Dictionary):
			dedupe_ctx["core_counts"] = {}
		var crc: Dictionary = dedupe_ctx["core_counts"] as Dictionary
		crc[core_k] = int(crc.get(core_k, 0)) + 1
		_push_ring_key(dedupe_ctx, "recent_core_keys", core_k, int(dedupe_ctx.get("window_core", 24)))
	var open_k: String = str(res.get("open_dedupe_key", ""))
	if open_k != "" and g_tpl.contains("{open}"):
		if not (dedupe_ctx.get("open_counts") is Dictionary):
			dedupe_ctx["open_counts"] = {}
		var oc: Dictionary = dedupe_ctx["open_counts"] as Dictionary
		oc[open_k] = int(oc.get(open_k, 0)) + 1
		_push_ring_key(dedupe_ctx, "recent_open_keys", open_k, int(dedupe_ctx.get("window_open", 16)))
	var tids_c: Dictionary = res.get("template_ids", {}) as Dictionary if res.get("template_ids") is Dictionary else {}
	var fr_bi: int = int(tids_c.get("frame_bank_idx", -1))
	if g_tpl.contains("{frame}") and fr_bi >= 0:
		dedupe_ctx["last_frame_bank_idx"] = fr_bi
		_push_ring_key(dedupe_ctx, "recent_frame_keys", "fr:%d" % fr_bi, 2)
	else:
		dedupe_ctx["last_frame_bank_idx"] = -1
	var inf_k: String = str(res.get("inflect_dedupe_key", ""))
	if inf_k != "" and (g_tpl.contains("{inflect}") or g_tpl.contains("{inflect_cap}")):
		if not (dedupe_ctx.get("inflect_counts") is Dictionary):
			dedupe_ctx["inflect_counts"] = {}
		var ic: Dictionary = dedupe_ctx["inflect_counts"] as Dictionary
		ic[inf_k] = int(ic.get(inf_k, 0)) + 1
	var cause_k: String = str(res.get("cause_dedupe_key", ""))
	if cause_k != "" and g_tpl.contains("{cause}"):
		if not (dedupe_ctx.get("cause_counts") is Dictionary):
			dedupe_ctx["cause_counts"] = {}
		var csc: Dictionary = dedupe_ctx["cause_counts"] as Dictionary
		csc[cause_k] = int(csc.get(cause_k, 0)) + 1
		_push_ring_key(dedupe_ctx, "recent_cause_keys", cause_k, int(dedupe_ctx.get("window_cause", 24)))
	var loc_k: String = str(res.get("loc_rel_dedupe_key", ""))
	if loc_k != "":
		if not (dedupe_ctx.get("loc_rel_counts") is Dictionary):
			dedupe_ctx["loc_rel_counts"] = {}
		var lrc: Dictionary = dedupe_ctx["loc_rel_counts"] as Dictionary
		lrc[loc_k] = int(lrc.get(loc_k, 0)) + 1
		_push_ring_key(dedupe_ctx, "recent_loc_keys", loc_k, int(dedupe_ctx.get("window_loc", 14)))
	var body_k: String = str(res.get("body_dedupe_key", ""))
	if body_k != "":
		if not (dedupe_ctx.get("seen_body_keys") is Dictionary):
			dedupe_ctx["seen_body_keys"] = {}
		(dedupe_ctx["seen_body_keys"] as Dictionary)[body_k] = true
	var en_probe_ng: String = str(res.get("en_ngram_text", ""))
	if en_probe_ng != "":
		if not (dedupe_ctx.get("ngram_counts") is Dictionary):
			dedupe_ctx["ngram_counts"] = {}
		var ng_map: Dictionary = dedupe_ctx["ngram_counts"] as Dictionary
		for ng in _extract_5grams(en_probe_ng):
			ng_map[ng] = int(ng_map.get(ng, 0)) + 1


static func _compose_with_meta(
	loc,
	comp_id: String,
	slots: Dictionary,
	event_id: String,
	locale_override: String = "",
	dedupe_ctx: Dictionary = {}
) -> Dictionary:
	var cid: String = comp_id.strip_edges().to_lower()
	if cid.is_empty():
		return {}
	var loc_obj: Object = _resolve_loc_provider(loc)
	var eff_locale_override: String = locale_override.strip_edges()
	var doc: Dictionary = _load_bank_doc(loc_obj, eff_locale_override)
	var records: Dictionary = doc.get("records", {}) as Dictionary if doc.get("records") is Dictionary else {}
	if records.is_empty():
		return {}

	var is_pseudo: bool = _is_pseudo_active(loc_obj, eff_locale_override)
	var eff_eid: String = event_id.strip_edges()
	if eff_eid.is_empty():
		eff_eid = "anon:" + cid + ":" + _slots_signature(slots)

	var defaults: Dictionary = _dict(records.get("defaults"))
	var req_lang: String = _effective_lang_code(loc_obj, eff_locale_override, doc)
	var base_tokens: Dictionary = _build_resolved_tokens(loc_obj, records, defaults, slots, eff_locale_override, req_lang == "en")
	var cat: String = _theme_category(cid, base_tokens)

	if is_pseudo:
		var pseudo_res: Dictionary = _compose_single_try(
			loc_obj, records, defaults, base_tokens, slots, cid, cat, eff_eid, 0, true, {}, {}, dedupe_ctx
		)
		_commit_dedupe_selection(dedupe_ctx, pseudo_res)
		return pseudo_res

	# Locale-invariant word-echo & opener-grammar gate (P0-3, Cycle 6 C6-C): check BOTH EN and VI
	# for every candidate `echo_try`, advancing `echo_try` whenever EITHER locale triggers
	# `has_word_echo`, frame noun echo, stacked `as...as`/`while...while`, or dangling `while vowing...`
	# so EN and VI ALWAYS lock onto the exact same winning `echo_try` index.
	var peer_lang: String = "vi" if req_lang == "en" else ("en" if req_lang == "vi" else "")
	var peer_records: Dictionary = {}
	var peer_defaults: Dictionary = {}
	var peer_tokens: Dictionary = {}
	if not peer_lang.is_empty():
		var peer_doc: Dictionary = _load_bank_doc(loc_obj, peer_lang)
		if peer_doc.get("records") is Dictionary and not (peer_doc["records"] as Dictionary).is_empty():
			var peer_doc_loc: String = str(peer_doc.get("locale", "")).strip_edges().to_lower()
			if peer_doc_loc.is_empty() or peer_doc_loc.begins_with(peer_lang):
				peer_records = peer_doc["records"] as Dictionary
				peer_defaults = _dict(peer_records.get("defaults"))
				peer_tokens = _build_resolved_tokens(loc_obj, peer_records, peer_defaults, slots, peer_lang, peer_lang == "en")

	var best_res: Dictionary = {}
	var best_score: int = 999
	var seen_bodies: Dictionary = dedupe_ctx.get("seen_body_keys", {}) as Dictionary if dedupe_ctx.get("seen_body_keys") is Dictionary else {}
	var ng_counts: Dictionary = dedupe_ctx.get("ngram_counts", {}) as Dictionary if dedupe_ctx.get("ngram_counts") is Dictionary else {}
	var ng_cap: int = maxi(2, int(dedupe_ctx.get("max_5gram_repeat", 4))) if not dedupe_ctx.is_empty() else 0
	for echo_try in 12:
		var req_res: Dictionary = _compose_single_try(
			loc_obj, records, defaults, base_tokens, slots, cid, cat, eff_eid, echo_try, false, peer_records, peer_tokens, dedupe_ctx
		)
		if req_res.is_empty():
			return {}
		var req_txt: String = str(req_res.get("text", ""))
		var req_echo_probe: String = _strip_bilingual_paren(req_txt)
		var req_frame: String = str(req_res.get("frame_str", ""))
		var req_core: String = str(req_res.get("core_tpl", ""))
		var req_gram: String = str(req_res.get("grammar_tpl", ""))
		var req_body_k: String = str(req_res.get("body_dedupe_key", ""))
		var body_dup: bool = req_body_k != "" and seen_bodies.has(req_body_k)
		var hard_err: bool = (
			_has_frame_word_echo(req_frame)
			or _has_stacked_conjunction_or_dangling_opener(req_txt, req_frame, req_core, req_gram)
			or _has_chained_dash_participles(req_txt)
			or _has_double_through(req_txt)
			or _has_doubled_preposition_or_verb(req_echo_probe)
			or req_txt.to_lower().contains("quanh vùng nơi")
		)
		var soft_err: bool = has_word_echo(req_echo_probe)
		var en_ng_src: String = req_txt if req_lang == "en" else ""
		if not peer_records.is_empty():
			var peer_res: Dictionary = _compose_single_try(
				loc_obj, peer_records, peer_defaults, peer_tokens, slots, cid, cat, eff_eid, echo_try, false, records, base_tokens, dedupe_ctx
			)
			var peer_txt: String = str(peer_res.get("text", ""))
			if peer_lang == "en":
				en_ng_src = peer_txt
			var peer_echo_probe: String = _strip_bilingual_paren(peer_txt)
			var peer_frame: String = str(peer_res.get("frame_str", ""))
			var peer_core: String = str(peer_res.get("core_tpl", ""))
			var peer_gram: String = str(peer_res.get("grammar_tpl", ""))
			if (
				_has_frame_word_echo(peer_frame)
				or _has_stacked_conjunction_or_dangling_opener(peer_txt, peer_frame, peer_core, peer_gram)
				or _has_chained_dash_participles(peer_txt)
				or _has_double_through(peer_txt)
				or _has_doubled_preposition_or_verb(peer_echo_probe)
				or peer_txt.to_lower().contains("quanh vùng nơi")
			):
				hard_err = true
			if has_word_echo(peer_echo_probe):
				soft_err = true
		req_res["en_ngram_text"] = en_ng_src
		var ng_over: int = 0
		if ng_cap > 0 and en_ng_src != "" and not ng_counts.is_empty():
			for ng in _extract_5grams(en_ng_src):
				if int(ng_counts.get(ng, 0)) >= ng_cap:
					ng_over = 1
					break
		var cand_score: int = (8 if body_dup else 0) + (4 if hard_err else 0) + (2 if soft_err else 0) + ng_over
		if cand_score < best_score:
			best_score = cand_score
			best_res = req_res
		if cand_score == 0:
			_commit_dedupe_selection(dedupe_ctx, req_res)
			return req_res
	_commit_dedupe_selection(dedupe_ctx, best_res)
	return best_res


static func _effective_lang_code(loc_obj: Object, eff_locale_override: String, doc: Dictionary) -> String:
	var raw: String = eff_locale_override
	if raw.is_empty() and loc_obj != null and loc_obj.has_method(&"active_locale"):
		raw = str(loc_obj.call(&"active_locale"))
	if raw.is_empty():
		raw = str(doc.get("locale", ""))
	var low: String = raw.strip_edges().to_lower()
	if low.begins_with("en"):
		return "en"
	if low.begins_with("vi"):
		return "vi"
	return ""


static func _has_participle_leaving(text: String) -> bool:
	if text.is_empty():
		return false
	var low: String = text.to_lower()
	return low.contains("leaving ") or low.contains("để lại ")


static func _compose_single_try(
	loc_obj: Object,
	records: Dictionary,
	defaults: Dictionary,
	base_tokens: Dictionary,
	slots: Dictionary,
	cid: String,
	cat: String,
	eff_eid: String,
	echo_try: int,
	is_pseudo: bool,
	peer_records: Dictionary = {},
	peer_tokens: Dictionary = {},
	dedupe_ctx: Dictionary = {}
) -> Dictionary:
	var seed_eid: String = eff_eid if echo_try == 0 else ("%s:ec%d" % [eff_eid, echo_try])
	var tokens: Dictionary = base_tokens if echo_try == 0 else base_tokens.duplicate(false)

	# Dimension 3: Action Core (picked first so grammar knows whether {place}/{sect} are already embedded).
	var peer_place_s: String = str(peer_tokens.get("place", "")) if not peer_tokens.is_empty() else ""
	var core_pick: Dictionary = _select_core_with_meta(records, cid, tokens, seed_eid, dedupe_ctx, peer_place_s, peer_records)
	var core_tpl: String = str(core_pick.get("text", ""))
	var core_dedupe_key: String = str(core_pick.get("dedupe_key", ""))
	var core_orig_i: int = int(core_pick.get("orig_idx", -1))
	if core_tpl.is_empty():
		return {}
	var peer_core_tpl_for_checks: String = ""
	if not peer_records.is_empty():
		peer_core_tpl_for_checks = str(_select_core_with_meta(peer_records, cid, peer_tokens, seed_eid, dedupe_ctx, str(tokens.get("place", "")), records).get("text", ""))
	var core_has_fronted: bool = _core_has_fronted_clause(core_tpl) or _core_has_fronted_clause(peer_core_tpl_for_checks)

	# Ensure required entity tokens referenced by the chosen core template have clean non-empty fallbacks.
	if core_tpl.contains("{target}") and str(tokens["target"]).is_empty():
		tokens["target"] = _unknown_target_fallback(defaults, cid, tokens, slots)
	if core_tpl.contains("{item}") and str(tokens["item"]).is_empty():
		tokens["item"] = str(defaults.get("unknown_relic", "an ancient relic"))
	if core_tpl.contains("{lineage}") and str(tokens["lineage"]).is_empty():
		tokens["lineage"] = str(defaults.get("unknown_lineage", defaults.get("unknown_title", "a rising lineage")))
	if core_tpl.contains("{sect}") and str(tokens["sect"]).is_empty():
		tokens["sect"] = str(defaults.get("unknown_sect", "a neighboring sect"))
	if core_tpl.contains("{other_sect}") and str(tokens["other_sect"]).is_empty():
		tokens["other_sect"] = str(defaults.get("unknown_sect", "a rival sect"))
	if core_tpl.contains("{place}") and str(tokens["place"]).is_empty():
		tokens["place"] = str(defaults.get("unknown_place", "a distant valley"))
	if core_tpl.contains("{title}") and str(tokens["title"]).is_empty():
		tokens["title"] = str(tokens["lineage"]) if not str(tokens["lineage"]).is_empty() else str(defaults.get("unknown_title", "an unspoken vow"))
	if core_tpl.contains("{era}") and str(tokens["era"]).is_empty():
		tokens["era"] = str(defaults.get("unknown_era", "a turning age"))
	if core_tpl.contains("{new_trait}") and str(tokens["new_trait"]).is_empty():
		tokens["new_trait"] = str(defaults.get("unknown_trait", "hardened resolve"))

	# Dimension 1: Natural literary Opening & Combinatorial Frame Lead (ZERO bare particles!).
	var is_sky_or_peak_beat: bool = (
		str(tokens["outcome"]) == "holy_pilgrimage"
		or str(tokens["kind"]) == "pilgrimage_holy_peak"
		or str(tokens["mem_kind"]) == "holy_pilgrimage"
	)
	var is_violent_beat: bool = _is_violent_event(cid, tokens)
	var is_alchemy_beat: bool = (
		str(tokens["kind"]) in ["alchemy_grand_concoction", "grand_concoction", "cauldron_ruined", "alchemy_setback"]
		or str(tokens["outcome"]) in ["alchemy_grand_concoction", "grand_concoction", "cauldron_ruined", "alchemy_setback"]
		or str(tokens["mem_kind"]) in ["alchemy_grand_concoction", "grand_concoction"]
	)
	# Strictly forbidden on impersonal macro/ruin/sect/era events (never "showing keen presence of mind" on a ruin/era/war!).
	var is_impersonal_macro: bool = _IMPERSONAL_MACRO_COMP_IDS.has(cid) or (
		cid == "sect_succession" and _normalize_succession_kind(str(tokens["kind"]), str(tokens["outcome"]), str(slots.get("actor", slots.get("actor_name", "")))) == "vacant"
	)
	var is_private_ev: bool = _PRIVATE_EVENT_COMP_IDS.has(cid)
	var is_interior_or_mountain_scene: bool = (
		core_tpl.to_lower().contains("mountain gate")
		or core_tpl.to_lower().contains("sơn môn")
		or core_tpl.to_lower().contains("inner hall")
		or core_tpl.to_lower().contains("nội điện")
		or core_tpl.to_lower().contains("council hall")
		or core_tpl.to_lower().contains("nghị sự")
		or core_tpl.to_lower().contains("sanctum")
		or core_tpl.to_lower().contains("ancestral hall")
		or core_tpl.to_lower().contains("từ đường")
		or core_tpl.to_lower().contains("holy peak")
		or core_tpl.to_lower().contains("thánh sơn")
		or is_sky_or_peak_beat
		or cid == "sect_succession"
		or (not str(tokens.get("sect", "")).is_empty() and not core_tpl.contains("{place}"))
	)
	# Also detect mountain-gate / interior scene from peer core so EN & VI share 100% identical opener/frame pool!
	if not is_interior_or_mountain_scene and not peer_records.is_empty():
		var peer_core_probe: String = str(_select_core_with_meta(peer_records, cid, peer_tokens, seed_eid, dedupe_ctx, str(tokens.get("place", ""))).get("text", "")).to_lower()
		if (
			peer_core_probe.contains("mountain gate")
			or peer_core_probe.contains("sơn môn")
			or peer_core_probe.contains("inner hall")
			or peer_core_probe.contains("nội điện")
			or peer_core_probe.contains("council hall")
			or peer_core_probe.contains("nghị sự")
			or peer_core_probe.contains("sanctum")
			or peer_core_probe.contains("ancestral hall")
			or peer_core_probe.contains("từ đường")
			or peer_core_probe.contains("holy peak")
			or peer_core_probe.contains("thánh sơn")
		):
			is_interior_or_mountain_scene = true

	var open_cat: String = "bond" if cat == "social" else ("general" if cat == "setback" else cat)
	var open_pack: Dictionary = _merged_opening_pools_with_indices(
		_dict(records.get("openings")), open_cat, cid, is_sky_or_peak_beat, is_violent_beat, is_alchemy_beat, is_impersonal_macro, is_interior_or_mountain_scene
	)
	var open_pool: Array = open_pack["pool"] as Array
	var open_orig_indices: Array[int] = open_pack["indices"] as Array[int]
	var max_open_rep: int = int(dedupe_ctx.get("max_open_repeat", 0)) if not dedupe_ctx.is_empty() else 0
	var open_pick: Dictionary = _pick_str_deduped(
		open_pool, seed_eid, cid, "open", dedupe_ctx, "open_counts", open_cat, max_open_rep, open_orig_indices
	)
	var open_str: String = str(open_pick.get("text", ""))
	var open_dedupe_key: String = str(open_pick.get("dedupe_key", ""))
	var open_orig_i: int = int(open_pick.get("orig_idx", -1))
	var open_low: String = _lowercase_first(open_str)
	var frame_pick: Dictionary = _build_frame_lead_with_meta(records, seed_eid, cid, is_private_ev, is_interior_or_mountain_scene, dedupe_ctx)
	var frame_str: String = str(frame_pick.get("text", ""))
	var frame_bank_idx: int = int(frame_pick.get("bank_idx", -1))
	if frame_str.is_empty() and not open_str.is_empty():
		frame_str = open_str + ", "
		frame_bank_idx = -1

	# Dimension 2: Motive / Trait / Realm / Memory inflection clause.
	var inflect_str: String = ""
	var inflect_cap: String = ""
	var inflect_dedupe_key: String = ""
	var inflect_orig_i: int = -1
	var core_is_non_actor_succ: bool = (
		cid == "sect_succession"
		and not core_tpl.strip_edges().begins_with("{actor}")
	)
	if not is_impersonal_macro:
		var inflect_pool: Array = _build_inflection_pool(records, tokens, cid, core_is_non_actor_succ)
		var inflect_orig_indices: Array[int] = []
		for ii_init in inflect_pool.size():
			inflect_orig_indices.append(ii_init)
		var max_inf_rep: int = int(dedupe_ctx.get("max_inflect_repeat", 0)) if not dedupe_ctx.is_empty() else 0
		var inf_pool_tag: String = _inflection_pool_tag(tokens, cid)
		var inf_pick: Dictionary = _pick_str_deduped(
			inflect_pool, seed_eid, cid, "inflect", dedupe_ctx, "inflect_counts", inf_pool_tag, max_inf_rep, inflect_orig_indices
		)
		inflect_str = str(inf_pick.get("text", ""))
		inflect_dedupe_key = str(inf_pick.get("dedupe_key", ""))
		inflect_orig_i = int(inf_pick.get("orig_idx", -1))
		inflect_cap = _capitalize_first(inflect_str)

	# Dimension 4: Strictly non-locational Resonance / Aftermath coda + lead-in coda.
	# Mood-gated deterministically by locale-independent IDs so EN & VI share identical mood & index:
	# - Lethal/death/ruin/grief/shattered-sect -> somber codas (NEVER celebratory or internal-sect politics!)
	# - Setbacks -> setback codas (NEVER triumphant!)
	# - Reclusive/cautious/paranoid/stoic/humble traits -> guarded codas (NEVER extroverted!)
	# - Ruin & sect-fall codas strictly gated to ruin_formed / ruin_deepened / sect_shattered / sect_schism!
	# - Cultivation codas pull STRICTLY from codas.cultivation (NEVER merged with general social encounters!)
	var is_drawn_war: bool = _is_drawn_war_outcome(cid, tokens, slots)
	var is_combat_duel: bool = _COMBAT_DUEL_COMP_IDS.has(cid)
	var mood_cat: String = _coda_mood_category(cid, cat, tokens, slots)
	var coda_cat: String = "general" if (cat == "ruin" and not _RUIN_CODA_ALLOWED_COMP_IDS.has(cid)) else cat
	var codas_bank: Dictionary = _dict(records.get("codas"))
	var coda_leads_bank: Dictionary = _dict(records.get("coda_leads"))
	var is_mourning_beat: bool = _is_mourning_event(cid, tokens)
	var coda_pool_tag: String = mood_cat if (mood_cat != "" and not _arr(codas_bank.get(mood_cat)).is_empty()) else coda_cat
	var coda_pool: Array = _select_coda_bank_pool(codas_bank, mood_cat, coda_cat)
	var coda_orig_indices: Array[int] = []
	for ci_init in coda_pool.size():
		coda_orig_indices.append(ci_init)
	if is_combat_duel and mood_cat == "guarded" and coda_pool.size() > 1:
		var duel_g_codas: Array = []
		var duel_g_idx: Array[int] = []
		for dgi in coda_pool.size():
			if not _NON_DUEL_GUARDED_CODA_INDICES.has(coda_orig_indices[dgi]):
				duel_g_codas.append(coda_pool[dgi])
				duel_g_idx.append(coda_orig_indices[dgi])
		if not duel_g_codas.is_empty():
			coda_pool = duel_g_codas
			coda_orig_indices = duel_g_idx
	if is_drawn_war and coda_pool_tag == "martial" and coda_pool.size() > 1:
		var dw_codas: Array = []
		var dw_idx: Array[int] = []
		for dwi in coda_pool.size():
			if not _DRAWN_WAR_EXCLUDED_MARTIAL_CODAS.has(coda_orig_indices[dwi]):
				dw_codas.append(coda_pool[dwi])
				dw_idx.append(coda_orig_indices[dwi])
		if not dw_codas.is_empty():
			coda_pool = dw_codas
			coda_orig_indices = dw_idx
	var is_ruin_or_sect_fall: bool = (
		cid in ["ruin_formed", "ruin_deepened", "sect_shattered", "sect_schism"]
		or (cid == "great_power_shift" and str(tokens["kind"]) in ["sect_shattered", "sect_fall", "sect_dissolution"])
	)
	var is_non_fatal_betrayal: bool = (
		not bool(tokens["lethal"])
		and (
			cid in ["coloc_betrayal", "betrayal"]
			or (cid == "memory_entry" and str(tokens["mem_kind"]) in ["betrayal", "mentor_betrayal"])
		)
	)
	var is_non_lethal_non_death: bool = (
		not bool(tokens["lethal"])
		and not is_mourning_beat
		and not (cid == "memory_entry" and str(tokens["mem_kind"]) in ["death", "death_duel", "kin_slain", "master_slain", "disciple_slain"])
		and not (cid in ["coloc_duel", "duel_lethal"] and str(tokens["outcome"]) == "lethal")
	)
	if (is_mourning_beat or is_ruin_or_sect_fall or is_non_fatal_betrayal or is_non_lethal_non_death) and mood_cat == "somber" and coda_pool.size() > 1:
		var mourn_codas: Array = []
		var mourn_coda_indices: Array[int] = []
		for mci in coda_pool.size():
			var m_orig_c: int = coda_orig_indices[mci]
			if is_mourning_beat and _NON_MOURNING_SOMBER_CODA_INDICES.has(m_orig_c):
				continue
			if (is_ruin_or_sect_fall or is_non_lethal_non_death) and _PERSONAL_MORTALITY_SOMBER_CODA_INDICES.has(m_orig_c):
				continue
			if is_non_fatal_betrayal and _NON_FATAL_BETRAYAL_EXCLUDED_SOMBER_CODAS.has(m_orig_c):
				continue
			mourn_codas.append(coda_pool[mci])
			mourn_coda_indices.append(m_orig_c)
		if not mourn_codas.is_empty():
			coda_pool = mourn_codas
			coda_orig_indices = mourn_coda_indices

	# Direction-gate codas on `great_power_shift` (`#12` `e248386`) and `war_ended(exhaustion)`!
	var coda_dirs_bank: Dictionary = _dict(records.get("coda_directions"))
	var coda_lead_dirs_bank: Dictionary = _dict(records.get("coda_lead_directions"))
	var coda_dir_arr: Array = _select_coda_dir_pool(coda_dirs_bank, mood_cat, coda_cat)
	var coda_lead_dir_arr: Array = _select_coda_dir_pool(coda_lead_dirs_bank, mood_cat, coda_cat)
	var req_coda_mode: String = ""
	if cid == "great_power_shift":
		var gp_k: String = str(tokens["kind"])
		if _DECLINE_GP_SHIFT_KINDS.has(gp_k):
			req_coda_mode = "decline"
		elif _RISE_GP_SHIFT_KINDS.has(gp_k):
			req_coda_mode = "rise"
	elif cid == "war_ended" and str(tokens["outcome"]) == "exhaustion":
		req_coda_mode = "decline"
	if req_coda_mode != "" and coda_pool.size() > 1 and not coda_dir_arr.is_empty():
		var dir_strict: Array = []
		var dir_strict_idx: Array[int] = []
		var dir_non_opp: Array = []
		var dir_non_opp_idx: Array[int] = []
		for dci in coda_pool.size():
			var d_orig: int = coda_orig_indices[dci]
			var d_tag: String = str(coda_dir_arr[d_orig]) if d_orig < coda_dir_arr.size() else "neutral"
			if req_coda_mode == "decline":
				if d_tag == "negative":
					dir_strict.append(coda_pool[dci])
					dir_strict_idx.append(d_orig)
				if d_tag != "positive":
					dir_non_opp.append(coda_pool[dci])
					dir_non_opp_idx.append(d_orig)
			elif req_coda_mode == "rise":
				if d_tag == "positive":
					dir_strict.append(coda_pool[dci])
					dir_strict_idx.append(d_orig)
				if d_tag != "negative":
					dir_non_opp.append(coda_pool[dci])
					dir_non_opp_idx.append(d_orig)
		if req_coda_mode == "decline" and str(tokens["kind"]) in ["top6_exit", "exited_top6", "sect_demoted"] and not dir_strict.is_empty():
			coda_pool = dir_strict
			coda_orig_indices = dir_strict_idx
		elif not dir_non_opp.is_empty():
			coda_pool = dir_non_opp
			coda_orig_indices = dir_non_opp_idx
	# Context-gate martial codas ("scorched earth" off concessions/upsets/treaties/looted items;
	# "healing-pill prices" and broken-stone/border-patrol/ward-stone codas off looted items & non-combat betrayal)
	# identically across EN & VI.
	if coda_pool_tag == "martial" and coda_pool.size() > 2:
		var allow_scorched: bool = (
			cid in ["war_declared", "sect_shattered", "ruin_formed"]
			or (cid in ["coloc_duel", "duel_lethal"] and (bool(tokens["lethal"]) or str(tokens["outcome"]) == "lethal"))
		)
		var allow_pill_price: bool = (
			cid in ["war_declared", "sect_shattered", "ruin_formed"]
			or (cid in ["coloc_duel", "duel_lethal"] and (bool(tokens["lethal"]) or str(tokens["outcome"]) == "lethal"))
		)
		var allow_combat_aftermath: bool = (
			cid != "artifact_chronicle"
			and not (cid in ["coloc_betrayal", "betrayal"])
		)
		if not allow_scorched or not allow_pill_price or not allow_combat_aftermath:
			var filt_m_codas: Array = []
			var filt_m_indices: Array[int] = []
			for mki in coda_pool.size():
				var m_orig: int = coda_orig_indices[mki]
				if m_orig == _SCORCHED_EARTH_MARTIAL_CODA_IDX and not allow_scorched:
					continue
				if m_orig == _HEALING_PILL_MARTIAL_CODA_IDX and not allow_pill_price:
					continue
				if (m_orig in [14, 20, 21, 32, 34]) and not allow_combat_aftermath:
					continue
				filt_m_codas.append(coda_pool[mki])
				filt_m_indices.append(m_orig)
			if not filt_m_codas.is_empty():
				coda_pool = filt_m_codas
				coda_orig_indices = filt_m_indices
	# Block participle codas ("leaving ..." / "để lại ...") whenever the chosen opener, frame, core, or inflection
	# already carries a participle clause in EITHER EN or VI, preserving 100% EN<->VI index parity (Cycle 5 C5-C + Cycle 6 Wave 6B).
	var body_has_leaving: bool = (
		_has_participle_leaving(core_tpl)
		or _has_participle_leaving(inflect_str)
		or _has_participle_leaving(open_str)
		or _has_participle_leaving(frame_str)
	)
	if not body_has_leaving and not peer_records.is_empty():
		var peer_open_pack: Dictionary = _merged_opening_pools_with_indices(
			_dict(peer_records.get("openings")), open_cat, cid, is_sky_or_peak_beat, is_violent_beat, is_alchemy_beat, is_impersonal_macro, is_interior_or_mountain_scene
		)
		var peer_open_pool: Array = peer_open_pack["pool"] as Array
		var peer_open_idx: Array[int] = peer_open_pack["indices"] as Array[int]
		var peer_open_str: String = str(_pick_str_deduped(
			peer_open_pool, seed_eid, cid, "open", dedupe_ctx, "open_counts", open_cat, max_open_rep, peer_open_idx
		).get("text", ""))
		var peer_frame_str: String = str(_build_frame_lead_with_meta(peer_records, seed_eid, cid, is_private_ev, is_interior_or_mountain_scene, dedupe_ctx).get("text", ""))
		if _has_participle_leaving(peer_open_str) or _has_participle_leaving(peer_frame_str):
			body_has_leaving = true
		else:
			var peer_core_tpl: String = peer_core_tpl_for_checks
			if _has_participle_leaving(peer_core_tpl):
				body_has_leaving = true
			elif not is_impersonal_macro:
				var peer_inf_pool: Array = _build_inflection_pool(peer_records, peer_tokens, cid)
				var peer_inf_idx: Array[int] = []
				for pii in peer_inf_pool.size():
					peer_inf_idx.append(pii)
				var max_inf_rep_p: int = int(dedupe_ctx.get("max_inflect_repeat", 0)) if not dedupe_ctx.is_empty() else 0
				var peer_inf_str: String = str(_pick_str_deduped(
					peer_inf_pool, seed_eid, cid, "inflect", dedupe_ctx, "inflect_counts", _inflection_pool_tag(peer_tokens, cid), max_inf_rep_p, peer_inf_idx
				).get("text", ""))
				if _has_participle_leaving(peer_inf_str):
					body_has_leaving = true
	if body_has_leaving and coda_pool.size() > 1:
		var peer_coda_full: Array = _select_coda_bank_pool(_dict(peer_records.get("codas")), mood_cat, coda_cat) if not peer_records.is_empty() else []
		var filtered_codas: Array = []
		var filtered_coda_indices: Array[int] = []
		for ci in coda_pool.size():
			var orig_ci: int = coda_orig_indices[ci]
			var c_req: String = str(coda_pool[ci])
			var c_peer: String = str(peer_coda_full[orig_ci]) if orig_ci < peer_coda_full.size() else ""
			if not _has_participle_leaving(c_req) and not _has_participle_leaving(c_peer):
				filtered_codas.append(coda_pool[ci])
				filtered_coda_indices.append(orig_ci)
		if not filtered_codas.is_empty():
			coda_pool = filtered_codas
			coda_orig_indices = filtered_coda_indices
	var max_coda_rep: int = int(dedupe_ctx.get("max_coda_repeat", 0)) if not dedupe_ctx.is_empty() else 0
	var coda_pick: Dictionary = _pick_str_deduped(
		coda_pool, seed_eid, cid, "coda", dedupe_ctx, "coda_counts", coda_pool_tag, max_coda_rep, coda_orig_indices
	)
	var coda_str: String = str(coda_pick.get("text", ""))
	var coda_dedupe_key: String = str(coda_pick.get("dedupe_key", ""))
	var coda_chosen_i: int = int(coda_pick.get("idx", 0))
	var coda_orig_i: int = coda_orig_indices[coda_chosen_i] if (coda_chosen_i >= 0 and coda_chosen_i < coda_orig_indices.size()) else coda_chosen_i
	var coda_direction: String = str(coda_dir_arr[coda_orig_i]) if (coda_orig_i >= 0 and coda_orig_i < coda_dir_arr.size()) else "neutral"

	var coda_lead_pool_tag: String = mood_cat if (mood_cat != "" and not _arr(coda_leads_bank.get(mood_cat)).is_empty()) else coda_cat
	var coda_lead_pool: Array = _select_coda_bank_pool(coda_leads_bank, mood_cat, coda_cat)
	var coda_lead_orig_indices: Array[int] = []
	for cli_init in coda_lead_pool.size():
		coda_lead_orig_indices.append(cli_init)
	if is_mourning_beat and mood_cat == "somber" and coda_lead_pool.size() > 1:
		var mourn_cl: Array = []
		var mourn_cl_indices: Array[int] = []
		for mcli in coda_lead_pool.size():
			if not _NON_MOURNING_SOMBER_CODA_LEAD_INDICES.has(mcli):
				mourn_cl.append(coda_lead_pool[mcli])
				mourn_cl_indices.append(coda_lead_orig_indices[mcli])
		if not mourn_cl.is_empty():
			coda_lead_pool = mourn_cl
			coda_lead_orig_indices = mourn_cl_indices
	if is_combat_duel and mood_cat == "guarded" and coda_lead_pool.size() > 1:
		var dg_cl: Array = []
		var dg_cl_idx: Array[int] = []
		for dgli in coda_lead_pool.size():
			if not _NON_DUEL_GUARDED_CODA_LEAD_INDICES.has(coda_lead_orig_indices[dgli]):
				dg_cl.append(coda_lead_pool[dgli])
				dg_cl_idx.append(coda_lead_orig_indices[dgli])
		if not dg_cl.is_empty():
			coda_lead_pool = dg_cl
			coda_lead_orig_indices = dg_cl_idx
	if is_drawn_war and coda_lead_pool_tag == "martial" and coda_lead_pool.size() > 1:
		var dw_cl: Array = []
		var dw_cl_idx: Array[int] = []
		for dwli in coda_lead_pool.size():
			if not _DRAWN_WAR_EXCLUDED_MARTIAL_CODA_LEADS.has(coda_lead_orig_indices[dwli]):
				dw_cl.append(coda_lead_pool[dwli])
				dw_cl_idx.append(coda_lead_orig_indices[dwli])
		if not dw_cl.is_empty():
			coda_lead_pool = dw_cl
			coda_lead_orig_indices = dw_cl_idx
	if req_coda_mode != "" and coda_lead_pool.size() > 1 and not coda_lead_dir_arr.is_empty():
		var cl_strict: Array = []
		var cl_strict_idx: Array[int] = []
		var cl_non_opp: Array = []
		var cl_non_opp_idx: Array[int] = []
		for dli in coda_lead_pool.size():
			var dl_orig: int = coda_lead_orig_indices[dli]
			var dl_tag: String = str(coda_lead_dir_arr[dl_orig]) if dl_orig < coda_lead_dir_arr.size() else "neutral"
			if req_coda_mode == "decline":
				if dl_tag == "negative":
					cl_strict.append(coda_lead_pool[dli])
					cl_strict_idx.append(dl_orig)
				if dl_tag != "positive":
					cl_non_opp.append(coda_lead_pool[dli])
					cl_non_opp_idx.append(dl_orig)
			elif req_coda_mode == "rise":
				if dl_tag == "positive":
					cl_strict.append(coda_lead_pool[dli])
					cl_strict_idx.append(dl_orig)
				if dl_tag != "negative":
					cl_non_opp.append(coda_lead_pool[dli])
					cl_non_opp_idx.append(dl_orig)
		if req_coda_mode == "decline" and str(tokens["kind"]) in ["top6_exit", "exited_top6", "sect_demoted"] and not cl_strict.is_empty():
			coda_lead_pool = cl_strict
			coda_lead_orig_indices = cl_strict_idx
		elif not cl_non_opp.is_empty():
			coda_lead_pool = cl_non_opp
			coda_lead_orig_indices = cl_non_opp_idx
	if body_has_leaving and coda_lead_pool.size() > 1:
		var peer_cl_full: Array = _select_coda_bank_pool(_dict(peer_records.get("coda_leads")), mood_cat, coda_cat) if not peer_records.is_empty() else []
		var filtered_cl: Array = []
		var filtered_cl_indices: Array[int] = []
		for cli in coda_lead_pool.size():
			var orig_cli: int = coda_lead_orig_indices[cli]
			var cl_req: String = str(coda_lead_pool[cli])
			var cl_peer: String = str(peer_cl_full[orig_cli]) if orig_cli < peer_cl_full.size() else ""
			if not _has_participle_leaving(cl_req) and not _has_participle_leaving(cl_peer):
				filtered_cl.append(coda_lead_pool[cli])
				filtered_cl_indices.append(orig_cli)
		if not filtered_cl.is_empty():
			coda_lead_pool = filtered_cl
			coda_lead_orig_indices = filtered_cl_indices
	var coda_lead_pick: Dictionary = _pick_str_deduped(
		coda_lead_pool, seed_eid, cid, "coda_lead", dedupe_ctx, "coda_lead_counts", coda_lead_pool_tag, max_coda_rep, coda_lead_orig_indices
	)
	var coda_lead_str: String = str(coda_lead_pick.get("text", ""))
	var coda_lead_dedupe_key: String = str(coda_lead_pick.get("dedupe_key", ""))
	var coda_lead_orig_i: int = int(coda_lead_pick.get("orig_idx", -1))
	var coda_lead_direction: String = str(coda_lead_dir_arr[coda_lead_orig_i]) if (coda_lead_orig_i >= 0 and coda_lead_orig_i < coda_lead_dir_arr.size()) else "neutral"

	# Strict max-1 location/sect wrapper invariant (P1-6):
	# If core_tpl already mentions {place}, {sect}, or {other_sect}, NEVER wrap a second location/sect.
	# Otherwise, if BOTH place and sect are present, pick AT MOST ONE (never both!).
	var place_val: String = str(tokens["place"])
	var sect_val: String = str(tokens["sect"])
	var core_has_loc_or_sect: bool = (
		core_tpl.contains("{place}")
		or core_tpl.contains("{sect}")
		or core_tpl.contains("{other_sect}")
	)
	var use_place_wrap: bool = false
	var use_sect_wrap: bool = false
	if not core_has_loc_or_sect:
		var has_p: bool = not place_val.is_empty()
		var has_s: bool = not sect_val.is_empty()
		if has_p and has_s:
			if place_val == sect_val:
				use_place_wrap = true
			elif RngUtils.keyed_index("prose:%s:%s:loc_or_sect" % [seed_eid, cid], 2) == 0:
				use_place_wrap = true
			else:
				use_sect_wrap = true
		elif has_p:
			use_place_wrap = true
		elif has_s:
			use_sect_wrap = true

	# Dimension 5: Cause & Stakes phrase explaining WHY fights, betrayals, dramas, and wars happened!
	# Strictly honors the max-1 location/sect invariant (never injects a second {place}/{sect}).
	var cause_pick: Dictionary = _resolve_cause_phrase_with_meta(
		records, cid, tokens, core_tpl, use_place_wrap, use_sect_wrap, seed_eid, dedupe_ctx
	)
	var cause_str: String = str(cause_pick.get("text", ""))
	var cause_dedupe_key: String = str(cause_pick.get("dedupe_key", ""))
	var cause_orig_i: int = int(cause_pick.get("orig_idx", -1))
	var has_cause: bool = not cause_str.is_empty()
	if cause_str.contains("{place}") and not use_place_wrap:
		use_place_wrap = false
		use_sect_wrap = false
	elif cause_str.contains("{sect}") and not use_sect_wrap:
		use_place_wrap = false
		use_sect_wrap = false
	# Guard symmetrically across EN & VI against an item/relic name embedding `place_val` or `sect_val`.
	var item_val: String = str(tokens.get("item", ""))
	var peer_item_val: String = str(peer_tokens.get("item", "")) if not peer_tokens.is_empty() else ""
	var peer_place_val: String = str(peer_tokens.get("place", "")) if not peer_tokens.is_empty() else ""
	var peer_sect_val: String = str(peer_tokens.get("sect", "")) if not peer_tokens.is_empty() else ""
	var body_uses_item: bool = core_tpl.contains("{item}") or cause_str.contains("{item}")
	if body_uses_item:
		var item_embeds_loc: bool = (
			(not item_val.is_empty() and ((not place_val.is_empty() and item_val.contains(place_val)) or (not sect_val.is_empty() and item_val.contains(sect_val))))
			or (not peer_item_val.is_empty() and ((not peer_place_val.is_empty() and peer_item_val.contains(peer_place_val)) or (not peer_sect_val.is_empty() and peer_item_val.contains(peer_sect_val))))
		)
		if item_embeds_loc:
			use_place_wrap = false
			use_sect_wrap = false

	var loc_phrases: Dictionary = _dict(records.get("loc_phrases"))
	var sect_phrases: Dictionary = _dict(records.get("sect_phrases"))
	var is_personal_scene: bool = _PERSONAL_BOND_OR_DUEL_COMP_IDS.has(cid)
	var loc_in_pool: Array = _arr(loc_phrases.get("inline"))
	var loc_in_indices: Array[int] = []
	if (is_sky_or_peak_beat or is_personal_scene) and loc_in_pool.size() > 1:
		var filtered_loc_in: Array = []
		for li in loc_in_pool.size():
			if is_sky_or_peak_beat and _SKY_LOC_INLINE_INDICES.has(li):
				continue
			if is_personal_scene and _PERSONAL_EXCLUDED_LOC_INLINE_INDICES.has(li):
				continue
			filtered_loc_in.append(loc_in_pool[li])
			loc_in_indices.append(li)
		if not filtered_loc_in.is_empty():
			loc_in_pool = filtered_loc_in
	if loc_in_indices.is_empty():
		for li_all in loc_in_pool.size():
			loc_in_indices.append(li_all)
	var loc_in_pick: Dictionary = _pick_str_deduped(loc_in_pool, seed_eid, cid, "loc_in", dedupe_ctx, "loc_rel_counts", "loc_in", 2, loc_in_indices) if use_place_wrap else {"text": "", "orig_idx": -1, "dedupe_key": ""}
	var loc_inline: String = str(loc_in_pick.get("text", ""))
	var loc_in_orig_i: int = int(loc_in_pick.get("orig_idx", -1))
	var loc_in_dkey: String = str(loc_in_pick.get("dedupe_key", ""))
	var loc_ld_pool: Array = _arr(loc_phrases.get("lead"))
	var loc_ld_indices: Array[int] = []
	if is_personal_scene and loc_ld_pool.size() > 1:
		var filtered_loc_ld: Array = []
		for ldi in loc_ld_pool.size():
			if _PERSONAL_EXCLUDED_LOC_LEAD_INDICES.has(ldi):
				continue
			filtered_loc_ld.append(loc_ld_pool[ldi])
			loc_ld_indices.append(ldi)
		if not filtered_loc_ld.is_empty():
			loc_ld_pool = filtered_loc_ld
	if loc_ld_indices.is_empty():
		for ld_all in loc_ld_pool.size():
			loc_ld_indices.append(ld_all)
	var loc_ld_pick: Dictionary = _pick_str_deduped(loc_ld_pool, seed_eid, cid, "loc_ld", dedupe_ctx, "loc_rel_counts", "loc_ld", 2, loc_ld_indices) if use_place_wrap else {"text": "", "orig_idx": -1, "dedupe_key": ""}
	var loc_lead: String = str(loc_ld_pick.get("text", ""))
	var loc_ld_orig_i: int = int(loc_ld_pick.get("orig_idx", -1))
	var loc_ld_dkey: String = str(loc_ld_pick.get("dedupe_key", ""))
	var is_ruin_or_solo_delve: bool = (
		cid in ["ruin_formed", "ruin_deepened"]
		or (
			cid in ["milestone_intent", "milestone_outcome", "milestone_complete"]
			and (
				str(tokens["kind"]) in ["ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "seclusion_trial", "seclusion_insight"]
				or str(tokens["outcome"]) in ["ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "seclusion_insight", "enlightened"]
			)
		)
		or (
			cid == "memory_entry"
			and str(tokens["mem_kind"]) in ["ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "seclusion_trial", "seclusion_insight", "enlightened", "pilgrimage_insight"]
		)
	)
	var sect_in_pool: Array = _arr(sect_phrases.get("inline"))
	var sect_ld_pool: Array = _arr(sect_phrases.get("lead"))
	var sect_in_indices: Array[int] = []
	var sect_ld_indices: Array[int] = []
	if is_ruin_or_solo_delve or is_personal_scene:
		var filt_si: Array = []
		for si_idx in sect_in_pool.size():
			if is_ruin_or_solo_delve and _SECT_ELDERS_INLINE_INDICES.has(si_idx):
				continue
			if is_personal_scene and _PERSONAL_EXCLUDED_SECT_INLINE_INDICES.has(si_idx):
				continue
			filt_si.append(sect_in_pool[si_idx])
			sect_in_indices.append(si_idx)
		if not filt_si.is_empty():
			sect_in_pool = filt_si
	if is_ruin_or_solo_delve:
		var filt_sl: Array = []
		for sl_idx in sect_ld_pool.size():
			if not _SECT_ELDERS_LEAD_INDICES.has(sl_idx):
				filt_sl.append(sect_ld_pool[sl_idx])
				sect_ld_indices.append(sl_idx)
		if not filt_sl.is_empty():
			sect_ld_pool = filt_sl
	if sect_in_indices.is_empty():
		for si_all in sect_in_pool.size():
			sect_in_indices.append(si_all)
	if sect_ld_indices.is_empty():
		for sl_all in sect_ld_pool.size():
			sect_ld_indices.append(sl_all)
	var sect_in_pick: Dictionary = _pick_str_deduped(sect_in_pool, seed_eid, cid, "sec_in", dedupe_ctx, "loc_rel_counts", "sect_in", 2, sect_in_indices) if use_sect_wrap else {"text": "", "orig_idx": -1, "dedupe_key": ""}
	var sect_inline: String = str(sect_in_pick.get("text", ""))
	var sect_in_orig_i: int = int(sect_in_pick.get("orig_idx", -1))
	var sect_in_dkey: String = str(sect_in_pick.get("dedupe_key", ""))
	var sect_ld_pick: Dictionary = _pick_str_deduped(sect_ld_pool, seed_eid, cid, "sec_ld", dedupe_ctx, "loc_rel_counts", "sect_ld", 2, sect_ld_indices) if use_sect_wrap else {"text": "", "orig_idx": -1, "dedupe_key": ""}
	var sect_lead: String = str(sect_ld_pick.get("text", ""))
	var sect_ld_orig_i: int = int(sect_ld_pick.get("orig_idx", -1))
	var sect_ld_dkey: String = str(sect_ld_pick.get("dedupe_key", ""))

	# Select sentence grammar strictly matching the active wrap (0 or 1 location/sect, NEVER 2).
	var grammars: Dictionary = _dict(records.get("grammars"))
	var is_macro: bool = _MACRO_COMP_IDS.has(cid)
	var g_pool: Array = []
	if use_place_wrap:
		if has_cause and not _arr(grammars.get("with_place_caused")).is_empty():
			g_pool = _arr(grammars.get("with_place_caused"))
		elif not _arr(grammars.get("with_place")).is_empty():
			g_pool = _arr(grammars.get("with_place"))
	elif use_sect_wrap:
		if has_cause and not _arr(grammars.get("with_sect_caused")).is_empty():
			g_pool = _arr(grammars.get("with_sect_caused"))
		elif not _arr(grammars.get("with_sect")).is_empty():
			g_pool = _arr(grammars.get("with_sect"))
	elif is_macro and not _arr(grammars.get("macro")).is_empty():
		g_pool = _arr(grammars.get("macro"))
	elif has_cause and not _arr(grammars.get("base_caused")).is_empty():
		g_pool = _arr(grammars.get("base_caused"))
	else:
		g_pool = _arr(grammars.get("base"))
	if g_pool.is_empty():
		g_pool = _arr(grammars.get("base"))
	var grammar_orig_indices: Array[int] = []
	for g_init in g_pool.size():
		grammar_orig_indices.append(g_init)
	if is_impersonal_macro:
		var no_inflect_pool: Array = []
		var no_inflect_indices: Array[int] = []
		for g_i in g_pool.size():
			var gt_s: String = str(g_pool[g_i])
			if not gt_s.contains("{inflect}") and not gt_s.contains("{inflect_cap}"):
				no_inflect_pool.append(gt_s)
				no_inflect_indices.append(grammar_orig_indices[g_i])
		if not no_inflect_pool.is_empty():
			g_pool = no_inflect_pool
			grammar_orig_indices = no_inflect_indices
		elif not _arr(grammars.get("macro")).is_empty():
			g_pool = _arr(grammars.get("macro"))
			grammar_orig_indices = []
			for gm_i in g_pool.size():
				grammar_orig_indices.append(gm_i)
	var grammar_pick: Dictionary = _pick_str_with_idx(g_pool, seed_eid, cid, "grammar", grammar_orig_indices)
	var grammar_tpl: String = str(grammar_pick.get("text", ""))
	var grammar_idx: int = int(grammar_pick.get("orig_idx", -1))
	if grammar_tpl.is_empty():
		grammar_tpl = "{open}, {core}, {coda}." if is_impersonal_macro else "{open}, {core}, {inflect} — {coda}."
	# Single fronted clause invariant (Cycle 11): never prepend a temporal/scene opener or frame
	# when the chosen core already opens with a fronted participial/subordinate clause (EN<->VI symmetric).
	if core_has_fronted:
		var stripped_front: bool = false
		for fp_tok in ["{frame}", "{open}, ", "{open_low}, "]:
			if grammar_tpl.begins_with(fp_tok):
				grammar_tpl = grammar_tpl.substr(fp_tok.length())
				stripped_front = true
				break
		if stripped_front and grammar_tpl.begins_with("{core}"):
			core_tpl = _capitalize_first(core_tpl)

	# Universal zero-semicolon-fragment safeguard (EN & VI parity): never join any coda/inflection
	# fragment after `; ` (always use `, ` or ` — `, preserving max 2 trailing clauses).
	for semi_tok: String in ["; {coda}", "; {inflect}"]:
		if grammar_tpl.contains(semi_tok):
			var before_semi: String = grammar_tpl.get_slice(semi_tok, 0)
			var has_em_dash: bool = before_semi.contains(" — ")
			var ends_comma_clause: bool = (
				before_semi.ends_with(", {inflect}")
				or before_semi.ends_with(", {cause}")
				or core_tpl.contains(",")
			)
			var suffix_tok: String = semi_tok.substr(2)
			var join_tok: String = (" — " + suffix_tok) if (ends_comma_clause and not has_em_dash) else (", " + suffix_tok)
			grammar_tpl = grammar_tpl.replace(semi_tok, join_tok)

	# Step A: Expand structural clause slots while preserving dynamic entity tokens.
	var clause_subs: Dictionary = {
		"frame": frame_str,
		"open": open_str,
		"open_low": open_low,
		"core": core_tpl,
		"cause": cause_str,
		"inflect": inflect_str,
		"inflect_cap": inflect_cap,
		"coda": coda_str,
		"coda_lead": coda_lead_str,
		"loc_inline": loc_inline,
		"loc_lead": loc_lead,
		"sect_inline": sect_inline,
		"sect_lead": sect_lead,
	}
	var assembled: String = _substitute_once(grammar_tpl, clause_subs)

	# Step B: Apply Formula F3 pseudo-localization once before dynamic entity substitution.
	if is_pseudo and loc_obj != null and loc_obj.has_method(&"pseudo_transform"):
		assembled = str(loc_obj.call(&"pseudo_transform", assembled))

	# Step C: Single-pass non-recursive entity & concept token substitution.
	var entity_subs: Dictionary = {
		"actor": str(tokens["actor"]),
		"target": str(tokens["target"]),
		"place": str(tokens["place"]),
		"sect": str(tokens["sect"]),
		"other_sect": str(tokens["other_sect"]),
		"item": str(tokens["item"]),
		"lineage": str(tokens["lineage"]),
		"title": str(tokens["title"]),
		"era": str(tokens["era"]),
		"realm": str(tokens["realm_label"]),
		"new_trait": str(tokens["new_trait"]),
		"old_trait": str(tokens["old_trait"]),
		"element": str(tokens["element_label"]),
		"family": str(tokens["family_label"]),
	}
	var rendered: String = _substitute_once(assembled, entity_subs)

	# Step D: Hygiene pass — strip any accidental unfilled tokens, clean spacing & punctuation.
	var cleaned_out: String = _sanitize_prose(rendered, is_pseudo)
	var eff_loc_rel_idx: int = -1
	if grammar_tpl.contains("{loc_inline}"):
		eff_loc_rel_idx = loc_in_orig_i
	elif grammar_tpl.contains("{loc_lead}"):
		eff_loc_rel_idx = (100 + loc_ld_orig_i) if loc_ld_orig_i >= 0 else -1
	var eff_sect_rel_idx: int = -1
	if grammar_tpl.contains("{sect_inline}"):
		eff_sect_rel_idx = sect_in_orig_i
	elif grammar_tpl.contains("{sect_lead}"):
		eff_sect_rel_idx = (100 + sect_ld_orig_i) if sect_ld_orig_i >= 0 else -1
	var eff_open_idx: int = open_orig_i if (grammar_tpl.contains("{open}") or grammar_tpl.contains("{open_low}") or (grammar_tpl.contains("{frame}") and frame_bank_idx < 0)) else -1
	var eff_frame_idx: int = frame_bank_idx if grammar_tpl.contains("{frame}") else -1
	var eff_coda_idx: int = coda_orig_i if grammar_tpl.contains("{coda}") else -1
	var eff_coda_lead_idx: int = coda_lead_orig_i if grammar_tpl.contains("{coda_lead}") else -1
	var eff_inflect_idx: int = inflect_orig_i if (grammar_tpl.contains("{inflect}") or grammar_tpl.contains("{inflect_cap}")) else -1
	var eff_cause_idx: int = cause_orig_i if grammar_tpl.contains("{cause}") else -1
	var eff_coda_dir: String = (
		coda_direction if eff_coda_idx >= 0
		else (coda_lead_direction if eff_coda_lead_idx >= 0 else "")
	)
	var body_dedupe_key: String = "%s:%d:%d:%d" % [cid, core_orig_i, eff_inflect_idx, eff_cause_idx]
	var tpl_ids := {
		"comp_id": cid,
		"echo_try": echo_try,
		"grammar_idx": grammar_idx,
		"opener_idx": eff_open_idx,
		"frame_bank_idx": eff_frame_idx,
		"core_idx": core_orig_i,
		"coda_idx": eff_coda_idx,
		"coda_lead_idx": eff_coda_lead_idx,
		"inflect_idx": eff_inflect_idx,
		"cause_idx": eff_cause_idx,
		"loc_rel_idx": eff_loc_rel_idx,
		"sect_rel_idx": eff_sect_rel_idx,
		"coda_direction": eff_coda_dir,
	}
	var eff_loc_rel_dkey: String = ""
	if grammar_tpl.contains("{loc_inline}"):
		eff_loc_rel_dkey = loc_in_dkey
	elif grammar_tpl.contains("{loc_lead}"):
		eff_loc_rel_dkey = loc_ld_dkey
	elif grammar_tpl.contains("{sect_inline}"):
		eff_loc_rel_dkey = sect_in_dkey
	elif grammar_tpl.contains("{sect_lead}"):
		eff_loc_rel_dkey = sect_ld_dkey
	return {
		"text": cleaned_out,
		"echo_try": echo_try,
		"seed_eid": seed_eid,
		"frame_str": frame_str,
		"core_tpl": core_tpl,
		"grammar_tpl": grammar_tpl,
		"use_place_wrap": use_place_wrap,
		"use_sect_wrap": use_sect_wrap,
		"mood_cat": mood_cat,
		"coda_cat": coda_cat,
		"coda_direction": eff_coda_dir,
		"has_cause": has_cause,
		"coda_dedupe_key": coda_dedupe_key,
		"coda_lead_dedupe_key": coda_lead_dedupe_key,
		"core_dedupe_key": core_dedupe_key,
		"open_dedupe_key": open_dedupe_key,
		"inflect_dedupe_key": inflect_dedupe_key,
		"cause_dedupe_key": cause_dedupe_key,
		"loc_rel_dedupe_key": eff_loc_rel_dkey,
		"body_dedupe_key": body_dedupe_key,
		"template_ids": tpl_ids,
	}


# --- Internal Slot & Bank Resolution Helpers ----------------------------------


static func _extract_prose_payload(ev: Dictionary) -> Dictionary:
	var data_v: Variant = ev.get("data", null)
	if data_v is Dictionary:
		var p_v: Variant = (data_v as Dictionary).get("prose", null)
		if p_v is Dictionary:
			return p_v as Dictionary
	var top_v: Variant = ev.get("prose", null)
	if top_v is Dictionary:
		return top_v as Dictionary
	return {}


static func _resolve_loc_provider(loc: Variant) -> Object:
	if loc != null and loc is Object:
		return loc as Object
	if Engine.has_meta(&"_game_query_l10n_provider"):
		var ref_v: Variant = Engine.get_meta(&"_game_query_l10n_provider", null)
		if ref_v is WeakRef:
			var inst: Variant = (ref_v as WeakRef).get_ref()
			if inst != null and inst is Object:
				return inst as Object
	return null


static func _is_pseudo_active(loc_obj: Object, locale_override: String) -> bool:
	if locale_override == PSEUDO_LOCALE:
		return true
	if locale_override != "":
		return false
	if loc_obj != null and loc_obj.has_method(&"active_locale"):
		return str(loc_obj.call(&"active_locale")) == PSEUDO_LOCALE
	return false


static func _load_bank_doc(loc_obj: Object, locale_override: String) -> Dictionary:
	var backing_override: String = ""
	if locale_override == PSEUDO_LOCALE:
		backing_override = DEFAULT_FALLBACK_LOCALE
	elif locale_override != "":
		backing_override = locale_override

	if loc_obj != null and loc_obj.has_method(&"load_overlay_document"):
		var doc_v: Variant = (
			loc_obj.call(&"load_overlay_document", OVERLAY_DOMAIN, backing_override)
			if backing_override != ""
			else loc_obj.call(&"load_overlay_document", OVERLAY_DOMAIN)
		)
		if doc_v is Dictionary and not (doc_v as Dictionary).is_empty():
			return doc_v as Dictionary

	# Stateless direct JSON load fallback when no Loc provider is injected.
	var try_locales: Array[String] = []
	if backing_override != "":
		try_locales.append(backing_override)
		var base_lang: String = backing_override.to_lower().get_slice("_", 0).get_slice("-", 0)
		if base_lang != "" and not try_locales.has(base_lang):
			try_locales.append(base_lang)
	if not try_locales.has(DEFAULT_FALLBACK_LOCALE):
		try_locales.append(DEFAULT_FALLBACK_LOCALE)
	for code in try_locales:
		if _stateless_doc_cache.has(code):
			return _stateless_doc_cache[code] as Dictionary
		var path: String = OVERLAY_ROOT.path_join(code).path_join(OVERLAY_DOMAIN + ".json")
		if FileAccess.file_exists(path):
			var raw: String = FileAccess.get_file_as_string(path)
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
				_stateless_doc_cache[code] = parsed
				return parsed as Dictionary
	return {}


static func _resolve_optional_l10n(
	loc_obj: Object, domain: String, rec_id: String, field: String, locale_override: String
) -> String:
	if loc_obj == null or domain.is_empty() or rec_id.is_empty() or field.is_empty():
		return ""
	if locale_override != "" and locale_override != PSEUDO_LOCALE and loc_obj.has_method(&"load_overlay_document"):
		var doc_v: Variant = loc_obj.call(&"load_overlay_document", domain, locale_override)
		if doc_v is Dictionary:
			var recs_v: Variant = (doc_v as Dictionary).get("records", null)
			if recs_v is Dictionary and (recs_v as Dictionary).has(rec_id):
				var r_v: Variant = (recs_v as Dictionary)[rec_id]
				if r_v is Dictionary:
					var hit_o: String = str((r_v as Dictionary).get(field, "")).strip_edges()
					if not hit_o.is_empty() and not hit_o.begins_with("[MISSING:"):
						return hit_o
	if loc_obj.has_method(&"resolve_optional_data"):
		var hit: String = str(loc_obj.call(&"resolve_optional_data", domain, rec_id, field)).strip_edges()
		if not hit.is_empty() and not hit.begins_with("[MISSING:"):
			return hit
	return ""


static func _build_resolved_tokens(
	loc_obj: Object,
	records: Dictionary,
	defaults: Dictionary,
	slots: Dictionary,
	locale_override: String,
	is_en: bool = false
) -> Dictionary:
	var actor: String = _clean_display_name(
		_first_nonempty(slots, ["actor_name", "actor", "lead_a_name", "lead_a", "founder_name", "founder", "survivor_name", "survivor", "winner_name", "winner", "a_name", "a"])
	)
	if is_en and not actor.is_empty():
		actor = localize_inline_vi_terms_en(actor)
	if actor.is_empty():
		actor = str(defaults.get("unknown_actor", "a wandering cultivator"))

	var target: String = _clean_display_name(
		_first_nonempty(slots, ["target_name", "target", "other_name", "other", "partner_name", "partner", "lead_b_name", "lead_b", "foil_name", "foil", "fallen_name", "fallen", "loser_name", "loser", "protege_name", "protege", "b_name", "b"])
	)
	if is_en and not target.is_empty():
		target = localize_inline_vi_terms_en(target)

	var place: String = localize_dynamic_place_name(
		_clean_display_name(_first_nonempty(slots, ["place_name", "place", "place_id"])),
		is_en
	)

	var sect: String = _clean_display_name(
		_first_nonempty(slots, ["parent_sect_name", "parent_sect", "sect_name", "sect", "parent_sect_id", "sect_id"])
	)
	if is_en and not sect.is_empty():
		sect = localize_inline_vi_terms_en(sect)

	var other_sect: String = _clean_display_name(
		_first_nonempty(slots, ["splinter_sect_name", "splinter_sect", "other_sect_name", "other_sect", "splinter_sect_id", "other_sect_id"])
	)
	if is_en and not other_sect.is_empty():
		other_sect = localize_inline_vi_terms_en(other_sect)

	# Localized forged art/relic name resolution (`name_parts`) takes top priority over raw strings (P1-4),
	# followed by full locale-aware item/named-artifact/beast-drop resolution (`ItemFactory.localize_item_name`).
	var item: String = ""
	var np_v: Variant = slots.get("name_parts", null)
	if np_v is Dictionary and not (np_v as Dictionary).is_empty():
		item = _resolve_name_parts(records, np_v as Dictionary)
	if item.is_empty():
		var raw_item: String = _clean_display_name(
			_first_nonempty(slots, ["item_name", "art_name", "relic_name", "item", "created_name", "relic_id", "item_id"])
		)
		var named_k: String = str(slots.get("named_key", slots.get("named", ""))).strip_edges()
		if raw_item != "" or named_k != "":
			var loc_item: String = ItemFactory.localize_item_name(raw_item, loc_obj, locale_override, named_k)
			item = loc_item if loc_item != "" else raw_item
	if is_en and item.contains(" ("):
		item = strip_vi_item_paren_en(item)

	# Localized lineage name resolution (`lineage_parts`) takes top priority over legacy strings (P1-5).
	var lineage_val: String = ""
	var lp_v: Variant = slots.get("lineage_parts", null)
	if lp_v is Dictionary and not (lp_v as Dictionary).is_empty():
		lineage_val = _resolve_lineage_parts(records, lp_v as Dictionary, actor)
	if lineage_val.is_empty():
		lineage_val = _clean_display_name(
			_first_nonempty(slots, ["lineage_name", "created_name", "title", "arc_title"])
		)
		if _is_snake_slug(lineage_val):
			lineage_val = ""

	# Realm normalization & localization (canonical EN Realm 0 = "Qi Refining", Cycle 7 C7-C).
	var realm_id: String = _normalize_realm_id(slots.get("realm", slots.get("realm_index", null)))
	var realm_label: String = ""
	if not realm_id.is_empty():
		if is_en and realm_id == "luyen_khi":
			realm_label = str(_dict(records.get("realms")).get(realm_id, "Qi Refining"))
		else:
			realm_label = _resolve_optional_l10n(loc_obj, "cultivation_realms", realm_id, "name", locale_override)
			if realm_label.is_empty():
				realm_label = str(_dict(records.get("realms")).get(realm_id, ""))

	# Element normalization & localization (prevents raw "hoa"/"kim" leaks).
	var elem_id: String = str(slots.get("element", slots.get("root_element", ""))).strip_edges().to_lower()
	var elem_label: String = ""
	if not elem_id.is_empty():
		elem_label = _resolve_optional_l10n(loc_obj, "character_elements", elem_id, "name", locale_override)
		if elem_label.is_empty():
			elem_label = str(_dict(records.get("elements")).get(elem_id, ""))

	# Family normalization & localization.
	var family_id: String = str(slots.get("family", "")).strip_edges().to_lower()
	var family_label: String = ""
	if not family_id.is_empty():
		family_label = _resolve_optional_l10n(loc_obj, "npc_emergent_arcs", family_id, "name", locale_override)
		if family_label.is_empty():
			family_label = str(_dict(records.get("families")).get(family_id, ""))

	# Trait normalization & localization.
	var trait_id: String = str(slots.get("trait_tag", slots.get("new_trait", slots.get("trait_id", "")))).strip_edges().to_lower()
	var new_trait_label: String = ""
	if not trait_id.is_empty():
		new_trait_label = _resolve_optional_l10n(loc_obj, "traits", trait_id, "name", locale_override)
		if new_trait_label.is_empty():
			var raw_nt: String = str(slots.get("new_trait_name", "")).strip_edges()
			if not raw_nt.is_empty() and not _is_raw_id(raw_nt):
				new_trait_label = raw_nt
			else:
				new_trait_label = str(defaults.get("unknown_trait", "hardened resolve"))

	var old_trait_id: String = str(slots.get("old_trait", slots.get("old_trait_id", ""))).strip_edges().to_lower()
	var old_trait_label: String = ""
	if not old_trait_id.is_empty():
		old_trait_label = _resolve_optional_l10n(loc_obj, "traits", old_trait_id, "name", locale_override)
		if old_trait_label.is_empty():
			var raw_ot: String = str(slots.get("old_trait_name", "")).strip_edges()
			if not raw_ot.is_empty() and not _is_raw_id(raw_ot):
				old_trait_label = raw_ot

	# Era normalization & localization.
	var era_id: String = str(slots.get("archetype", slots.get("era_id", slots.get("era", "")))).strip_edges().to_lower()
	var era_label: String = str(_dict(records.get("eras")).get(era_id, ""))
	if era_label.is_empty():
		var raw_era: String = _clean_display_name(str(slots.get("era_name", slots.get("era", ""))))
		if not raw_era.is_empty() and not _is_snake_slug(raw_era):
			era_label = raw_era

	# Title / lineage name / arc title.
	var title_val: String = lineage_val
	if title_val.is_empty():
		title_val = _clean_display_name(
			_first_nonempty(slots, ["lineage_name", "title", "arc_title", "name"])
		)
	if _is_snake_slug(title_val):
		title_val = ""
	if not title_val.is_empty():
		title_val = _strip_outer_quotes(title_val)
	if title_val.is_empty() and not family_label.is_empty():
		title_val = family_label

	# Beat / stage normalization (1..4).
	var stage_num: int = _normalize_stage(slots.get("beat", slots.get("stage", 1)))
	var motive_id: String = str(slots.get("motive", "")).strip_edges().to_lower()
	var mem_kind: String = str(slots.get("mem_kind", "")).strip_edges().to_lower()
	var kind: String = str(
		slots.get("kind", slots.get("reason", slots.get("lineage_kind", slots.get("shift_kind", slots.get("ruin_kind", slots.get("cause", ""))))))
	).strip_edges().to_lower()
	var reason: String = str(slots.get("reason", slots.get("fallback_reason", ""))).strip_edges().to_lower()
	var outcome: String = str(slots.get("outcome", slots.get("result", ""))).strip_edges().to_lower()
	var lethal_b: bool = bool(slots.get("lethal", false))
	var upset_b: bool = bool(slots.get("upset", false))
	var tie_kind: String = str(slots.get("tie_kind", "")).strip_edges().to_lower()
	var hook_kind: String = str(slots.get("hook_kind", slots.get("arc_kind", ""))).strip_edges().to_lower()
	var cause_kind: String = str(
		slots.get("cause_kind", slots.get("cause", slots.get("rival_reason", slots.get("memory_trigger", slots.get("trigger_reason", "")))))
	).strip_edges().to_lower()
	var name_part_kind: String = ""
	if np_v is Dictionary:
		name_part_kind = str((np_v as Dictionary).get("k", (np_v as Dictionary).get("kind", ""))).strip_edges().to_lower()

	return {
		"actor": actor,
		"target": target,
		"place": place,
		"sect": sect,
		"other_sect": other_sect,
		"item": item,
		"lineage": lineage_val,
		"realm_id": realm_id,
		"realm_label": realm_label,
		"element_id": elem_id,
		"element_label": elem_label,
		"family_id": family_id,
		"family_label": family_label,
		"trait_id": trait_id,
		"new_trait": new_trait_label,
		"old_trait": old_trait_label,
		"era_id": era_id,
		"era": era_label,
		"title": title_val,
		"stage": stage_num,
		"motive_id": motive_id,
		"mem_kind": mem_kind,
		"kind": kind,
		"reason": reason,
		"outcome": outcome,
		"lethal": lethal_b,
		"upset": upset_b,
		"renewed_bond": bool(slots.get("renewed_bond", false)),
		"tie_kind": tie_kind,
		"already_ruined": bool(slots.get("already_ruined", false)),
		"hook_kind": hook_kind,
		"cause_kind": cause_kind,
		"name_part_kind": name_part_kind,
	}


static func _theme_category(cid: String, tokens: Dictionary) -> String:
	match cid:
		"arc_stage", "arc_climax":
			var fam: String = str(tokens["family_id"])
			if fam in ["blood_vendetta", "mentor_betrayal", "prodigy_rivalry"]:
				return "martial"
			if fam == "forbidden_bond":
				return "bond"
			if fam == "relic_scramble":
				return "craft"
			if fam == "hermit_inheritance":
				return "cultivation"
			if fam in ["sect_schism", "fallen_sect_revival"]:
				return "sect"
			return "general"
		"arc_fallback":
			return "general"
		"milestone_intent":
			var mk: String = str(tokens["kind"])
			if mk in ["forge_signature_art_or_relic", "alchemy_grand_concoction"]:
				return "craft"
			if mk in ["seclusion_trial", "seclusion_insight", "ruin_pilgrimage", "pilgrimage_holy_peak"]:
				return "cultivation"
			if mk == "take_protege":
				return "bond"
			if mk in ["usurp_elder_seat", "found_branch_clan", "claim_sect_elder_seat"]:
				return "sect"
			if mk == "avenge_fallen_kin":
				return "martial"
			return "general"
		"milestone_outcome", "milestone_complete":
			var oc: String = str(tokens["outcome"])
			if _SETBACK_OUTCOMES.has(oc):
				return "setback"
			if oc in ["forged_art", "forged_relic", "grand_concoction", "alchemy_grand_concoction", "relic_claim"]:
				return "craft"
			if oc in ["seclusion_insight", "seclusion_breakthrough", "seclusion_trial", "enlightened", "ruin_pilgrimage", "pilgrimage_insight", "holy_pilgrimage", "pilgrimage_holy_peak", "realm_breakthrough"]:
				return "cultivation"
			if oc == "took_protege":
				return "bond"
			if oc in ["usurped_elder", "usurped", "prestige_gain", "founded_clan", "claimed_elder_seat"]:
				return "sect"
			if oc == "avenged_kin":
				return "martial"
			var mk2: String = str(tokens["kind"])
			if mk2 in ["forge_signature_art_or_relic", "alchemy_grand_concoction"]:
				return "craft"
			if mk2 in ["seclusion_trial", "seclusion_insight", "enlightened", "ruin_pilgrimage", "pilgrimage_holy_peak", "holy_pilgrimage", "realm_breakthrough"]:
				return "cultivation"
			if mk2 == "take_protege":
				return "bond"
			if mk2 in ["usurp_elder_seat", "found_branch_clan", "claim_sect_elder_seat"]:
				return "sect"
			if mk2 == "avenge_fallen_kin":
				return "martial"
			return "general"
		"memory_entry":
			var mkind: String = str(tokens["mem_kind"])
			if mkind == "":
				mkind = str(tokens["kind"])
			if mkind == "sought_protege":
				return "setback"
			if mkind in ["betrayal", "duel_win", "duel_loss", "duel_defeat", "tribulation_scar", "avenged_kin", "great_war", "death_duel"]:
				return "martial"
			if mkind in ["bond_formed", "dao_lu_bond", "bereavement", "widowed", "spouse_died", "took_protege"]:
				return "bond"
			if mkind in ["forged_art", "forged_relic", "relic_claim", "grand_concoction", "alchemy_grand_concoction"]:
				return "craft"
			if mkind in ["seclusion_insight", "seclusion_trial", "enlightened", "realm_breakthrough", "ruin_pilgrimage", "pilgrimage_insight", "holy_pilgrimage", "pilgrimage_holy_peak"]:
				return "cultivation"
			if mkind in ["sect_fall", "founded_clan", "usurped_elder", "prestige_gain", "claimed_elder_seat", "sect_join", "sect_defect", "demoted"]:
				return "sect"
			if mkind == "death":
				return "general"
			return "general"
		"trait_shift", "trait_drift":
			return "general"
		"lineage_founded":
			return "sect"
		"coloc_duel", "duel_win", "duel_spar", "duel_lethal", "coloc_betrayal", "betrayal", "war_declared", "war_ended":
			return "martial"
		"coloc_bond", "bond_formed":
			var bk_s: String = str(tokens["outcome"])
			if bk_s.is_empty():
				bk_s = str(tokens["tie_kind"])
			if bk_s in ["friend", "friendship", "reconcile", "reconciliation"]:
				return "social"
			return "bond"
		"dynamic_era_shift", "ht_ascended", "ht_fallen":
			return "era"
		"great_power_shift", "sect_shattered", "sect_schism", "sect_succession":
			return "sect"
		"ruin_formed", "ruin_deepened":
			return "ruin"
		"artifact_chronicle":
			return "martial" if str(tokens["outcome"]) == "looted" else "craft"
		"tie_end":
			return "bond"
		"npc_event":
			return "setback" if _SETBACK_OUTCOMES.has(str(tokens["outcome"])) else "general"
		_:
			return "general"


static func _is_drawn_war_outcome(cid: String, tokens: Dictionary, slots: Dictionary = {}) -> bool:
	if cid != "war_ended":
		return false
	var oc: String = str(tokens.get("outcome", "")).strip_edges().to_lower()
	if slots.has("winner_sect_id"):
		return str(slots.get("winner_sect_id", "")).strip_edges().is_empty()
	if _VICTORY_WAR_OUTCOMES.has(oc):
		return false
	return _DRAWN_WAR_OUTCOMES.has(oc)


static func _coda_mood_category(cid: String, cat: String, tokens: Dictionary, slots: Dictionary = {}) -> String:
	var oc: String = str(tokens["outcome"])
	var mk: String = str(tokens["mem_kind"])
	var kd: String = str(tokens["kind"])
	if _is_drawn_war_outcome(cid, tokens, slots):
		return "stalemate"
	# Strictly gate bereavement/somber mourning codas OFF tribulation survival, thunder trials,
	# realm breakthroughs, and seclusion victory memories/milestones (Cycle 4 C4-C).
	var is_survival_or_victory: bool = (
		(cid == "memory_entry" and _NON_BEREAVEMENT_KINDS.has(mk))
		or (cid in ["milestone_outcome", "milestone_complete"] and _NON_BEREAVEMENT_KINDS.has(oc))
		or (cid in ["milestone_intent", "milestone_outcome", "milestone_complete"] and oc.is_empty() and _NON_BEREAVEMENT_KINDS.has(kd))
	)
	if is_survival_or_victory and not bool(tokens["lethal"]):
		var tid_s: String = str(tokens["trait_id"])
		if _INTROVERTED_TRAITS.has(tid_s) and not _MACRO_COMP_IDS.has(cid):
			return "guarded"
		return ""
	if cid == "memory_entry" and mk in ["duel_loss", "duel_defeat"]:
		return "setback"
	if cid == "memory_entry" and mk in ["betrayal", "mentor_betrayal"] and not bool(tokens["lethal"]):
		return "setback"
	if cid in ["coloc_betrayal", "betrayal"] and not bool(tokens["lethal"]):
		return "setback"
	if (
		bool(tokens["lethal"])
		or _SOMBER_OUTCOMES.has(oc)
		or (cid == "memory_entry" and _SOMBER_MEM_KINDS.has(mk))
		or (cid == "sect_succession" and kd == "sect_dissolution")
		or (cid == "great_power_shift" and kd in ["sect_shattered", "sect_fall", "sect_dissolution"])
		or cid in ["duel_lethal", "ruin_formed", "sect_shattered", "ht_fallen", "tie_end"]
	):
		return "somber"
	if cat == "setback" or _SETBACK_OUTCOMES.has(oc):
		return "setback"
	var tid: String = str(tokens["trait_id"])
	if _INTROVERTED_TRAITS.has(tid) and not _MACRO_COMP_IDS.has(cid):
		return "guarded"
	return ""


static func _resolve_cause_phrase(
	records: Dictionary,
	cid: String,
	tokens: Dictionary,
	core_tpl: String,
	use_place_wrap: bool,
	use_sect_wrap: bool,
	eff_eid: String
) -> String:
	return str(_resolve_cause_phrase_with_meta(records, cid, tokens, core_tpl, use_place_wrap, use_sect_wrap, eff_eid, {}).get("text", ""))


static func _resolve_cause_phrase_with_meta(
	records: Dictionary,
	cid: String,
	tokens: Dictionary,
	core_tpl: String,
	use_place_wrap: bool,
	use_sect_wrap: bool,
	eff_eid: String,
	dedupe_ctx: Dictionary
) -> Dictionary:
	if not _CAUSE_ELIGIBLE_COMP_IDS.has(cid):
		return {"text": "", "dedupe_key": ""}
	var plain_bank: Dictionary = _dict(records.get("cause_phrases"))
	if plain_bank.is_empty():
		return {"text": "", "dedupe_key": ""}

	var has_item: bool = not str(tokens["item"]).is_empty() and not core_tpl.contains("{item}")
	var core_has_loc_or_sect: bool = (
		core_tpl.contains("{place}") or core_tpl.contains("{sect}") or core_tpl.contains("{other_sect}")
	)
	var can_anchor_sect: bool = (
		not str(tokens["sect"]).is_empty() and not use_place_wrap and not use_sect_wrap and not core_has_loc_or_sect
	)
	var can_anchor_place: bool = (
		not str(tokens["place"]).is_empty() and not use_place_wrap and not use_sect_wrap and not core_has_loc_or_sect
	)
	var max_cause_rep: int = int(dedupe_ctx.get("max_cause_repeat", dedupe_ctx.get("max_coda_repeat", 0))) if not dedupe_ctx.is_empty() else 0

	# Prefer concrete item-anchored cause when an item is at stake (e.g. relic scramble / duel over relic).
	if has_item and (cid in ["coloc_duel", "duel_win", "duel_lethal", "coloc_betrayal", "betrayal", "arc_stage", "arc_climax"]):
		var item_pool: Array = _arr(records.get("cause_phrases_with_item"))
		if not item_pool.is_empty():
			var ip_idx: Array[int] = []
			for ii in item_pool.size(): ip_idx.append(ii)
			return _pick_str_deduped(item_pool, eff_eid, cid, "cause_item", dedupe_ctx, "cause_counts", "item", max_cause_rep, ip_idx)

	# Determine the canonical cause category from explicit event context slots first.
	var ckey: String = _infer_cause_key(cid, tokens, eff_eid)
	if ckey.is_empty():
		return {"text": "", "dedupe_key": ""}
	if can_anchor_sect and ckey in ["sect_standing", "border_claim", "sect_schism"]:
		var sect_pool: Array = _arr(records.get("cause_phrases_with_sect"))
		if not sect_pool.is_empty() and RngUtils.keyed_index("prose:%s:%s:c_anch" % [eff_eid, cid], 2) == 0:
			var sp_idx: Array[int] = []
			for si in sect_pool.size(): sp_idx.append(si)
			return _pick_str_deduped(sect_pool, eff_eid, cid, "cause_sect", dedupe_ctx, "cause_counts", "sect", max_cause_rep, sp_idx)
	if can_anchor_place and ckey in ["relic_claim", "border_claim", "ruin_delve"]:
		var place_pool: Array = _arr(records.get("cause_phrases_with_place"))
		if not place_pool.is_empty() and RngUtils.keyed_index("prose:%s:%s:c_anch" % [eff_eid, cid], 2) == 0:
			var pp_idx: Array[int] = []
			for pi in place_pool.size(): pp_idx.append(pi)
			return _pick_str_deduped(place_pool, eff_eid, cid, "cause_place", dedupe_ctx, "cause_counts", "place", max_cause_rep, pp_idx)

	var pool: Array = _arr(plain_bank.get(ckey))
	if pool.is_empty():
		return {"text": "", "dedupe_key": ""}
	var cp_idx: Array[int] = []
	for ci in pool.size(): cp_idx.append(ci)
	return _pick_str_deduped(pool, eff_eid, cid, "cause", dedupe_ctx, "cause_counts", ckey, max_cause_rep, cp_idx)


static func _infer_cause_key(cid: String, tokens: Dictionary, eff_eid: String) -> String:
	var fam: String = str(tokens["family_id"])
	# Peaceful beats NEVER receive generic conflict cause spam (Claude #3 / Neon #2):
	# 1) Bonds / Marriages / Dao Unions only carry a cause for explicit reconciliation or forbidden_bond arcs.
	if cid in ["coloc_bond", "bond_formed", "marriage", "dao_lu_bond"]:
		var b_oc_pre: String = str(tokens["outcome"])
		if b_oc_pre.is_empty():
			b_oc_pre = str(tokens["tie_kind"])
		if b_oc_pre.is_empty():
			b_oc_pre = str(tokens["kind"])
		if b_oc_pre in ["reconcile", "reconciliation"]:
			return ""
		if fam == "forbidden_bond":
			return "forbidden_bond"
		return ""

	# 2) Peaceful cultivation / craft / pilgrimage / forge / protege / lineage milestones omit conflict cause cleanly!
	if cid in ["milestone_intent", "milestone_outcome", "milestone_complete"]:
		var mk_p: String = str(tokens["kind"])
		var oc_p: String = str(tokens["outcome"])
		if _PEACEFUL_MILESTONE_KINDS.has(oc_p) or (oc_p.is_empty() and _PEACEFUL_MILESTONE_KINDS.has(mk_p)):
			return ""

	# 3) Breakthroughs & personal memories without explicit conflict cause omit cause cleanly.
	if cid in ["breakthrough", "memory_entry"]:
		return ""

	# Role-accurate betrayer causes (Cycle 6 C6-C): check BEFORE `explicit` / `hook_kind` so betrayer events
	# ALWAYS draw ambition / resentment / opportunism / standing / relic motives and NEVER draw the victim's
	# `blood_feud` ("demanding a life-for-life reckoning") or `forbidden_bond`!
	var memk_pre: String = str(tokens["mem_kind"])
	var oc_pre: String = str(tokens["outcome"])
	var is_betrayal_ev: bool = (
		cid in ["coloc_betrayal", "betrayal"]
		or fam == "mentor_betrayal"
		or memk_pre == "betrayal"
		or oc_pre in ["betrayal", "betrayed_by_ally"]
	)
	if is_betrayal_ev:
		if oc_pre == "grudge":
			var g_opts: Array[String] = ["rivalry", "sect_standing", "border_claim", "trade_dispute"]
			return g_opts[RngUtils.keyed_index("prose:%s:%s:ck" % [eff_eid, cid], g_opts.size())]
		if oc_pre == "theft":
			var t_opts: Array[String] = ["relic_claim", "trade_dispute", "betrayal_motive"]
			return t_opts[RngUtils.keyed_index("prose:%s:%s:ck" % [eff_eid, cid], t_opts.size())]
		var x_opts_pre: Array[String] = [
			"betrayal_motive",
			"betrayal_motive",
			"betrayal_motive",
			"sect_standing",
			"relic_claim",
			"trade_dispute",
		]
		return x_opts_pre[RngUtils.keyed_index("prose:%s:%s:ck" % [eff_eid, cid], x_opts_pre.size())]

	var explicit: String = str(tokens.get("cause_kind", ""))
	if explicit != "":
		if explicit.contains("blood") or explicit.contains("vendetta") or explicit.contains("feud") or explicit.contains("revenge") or explicit.contains("kin"):
			return "blood_feud"
		if explicit.contains("relic") or explicit.contains("item") or explicit.contains("treasure"):
			return "relic_claim"
		if explicit.contains("oath") or explicit.contains("betray") or explicit.contains("traitor"):
			return "broken_oath"
		if explicit.contains("border") or explicit.contains("land") or explicit.contains("territory"):
			return "border_claim"
		if explicit.contains("elder") or explicit.contains("sect") or explicit.contains("standing"):
			return "sect_standing"
		if explicit.contains("trade") or explicit.contains("auction") or explicit.contains("debt") or explicit.contains("tribute"):
			return "trade_dispute"
		if explicit.contains("war"):
			return "war_enemy"
		if explicit.contains("rival"):
			return "rivalry"

	match fam:
		"blood_vendetta":
			return "blood_feud"
		"forbidden_bond":
			return "forbidden_bond"
		"relic_scramble":
			return "relic_claim"
		"mentor_betrayal":
			return "betrayal_motive"
		"prodigy_rivalry":
			return "rivalry"
		"sect_schism":
			return "sect_schism"
		"fallen_sect_revival":
			return "sect_revival"
		"hermit_inheritance":
			return "inheritance"

	var hk: String = str(tokens.get("hook_kind", ""))
	if hk == "blood_feud":
		return "blood_feud"
	if hk == "war_enemy":
		return "war_enemy"
	if hk == "rival":
		return "rivalry"
	if hk == "sect_duty":
		return "sect_standing"
	if hk == "courtship":
		return "forbidden_bond"

	var mk: String = str(tokens["kind"])
	var oc_m: String = str(tokens["outcome"])
	if mk == "avenge_fallen_kin" or oc_m in ["avenged_kin", "avenge_failed"]:
		return "blood_feud"
	if mk in ["usurp_elder_seat", "claim_sect_elder_seat"] or oc_m in ["usurped_elder", "usurped", "repelled", "claimed_elder_seat", "elder_claim_repelled"]:
		return "sect_standing"

	if cid in ["war_declared", "war_ended"]:
		var wk: String = str(tokens["kind"])
		if wk == "compact_enforce":
			return ""
		if wk == "vendetta":
			return "blood_feud"
		if wk == "relic":
			return "relic_claim"
		return "border_claim"
	if cid == "sect_schism":
		# When core already names a concrete schism cause + splinter sect, avoid redundant cause phrase.
		var sck_n: String = _normalize_schism_kind(str(tokens["kind"]), explicit)
		if not str(tokens["other_sect"]).is_empty() and sck_n in ["doctrine", "succession", "elder_revolt"]:
			return ""
		return "sect_schism"
	if cid == "sect_shattered":
		return "sect_schism"
	if cid in ["coloc_duel", "duel_win", "duel_spar", "duel_lethal"]:
		if bool(tokens["lethal"]) or str(tokens["outcome"]) == "lethal" or cid == "duel_lethal":
			var l_opts: Array[String] = ["blood_feud", "broken_oath", "border_claim", "relic_claim", "war_enemy"]
			return l_opts[RngUtils.keyed_index("prose:%s:%s:ck" % [eff_eid, cid], l_opts.size())]
		var d_opts: Array[String] = ["duel_honor", "rivalry", "sect_standing", "border_claim", "relic_claim", "trade_dispute"]
		return d_opts[RngUtils.keyed_index("prose:%s:%s:ck" % [eff_eid, cid], d_opts.size())]
	if cid in ["arc_stage", "arc_climax"]:
		return "general"
	return ""


static func _select_core(records: Dictionary, cid: String, tokens: Dictionary, eff_eid: String) -> String:
	return str(_select_core_with_meta(records, cid, tokens, eff_eid, {}).get("text", ""))


static func _select_core_with_meta(
	records: Dictionary, cid: String, tokens: Dictionary, eff_eid: String, dedupe_ctx: Dictionary, peer_place: String = "", peer_records: Dictionary = {}
) -> Dictionary:
	var pool: Array = []
	var pool_subkey: String = cid
	match cid:
		"arc_stage", "arc_climax":
			var bank: Dictionary = _dict(records.get("cores_arc_stage"))
			var fam: String = str(tokens["family_id"])
			var stg: int = 4 if cid == "arc_climax" else clampi(int(tokens["stage"]), 1, 4)
			var k: String = "%s.%d" % [fam, stg]
			if fam != "" and bank.has(k):
				pool = _arr(bank.get(k))
			else:
				pool = _arr(bank.get("default.%d" % stg))
		"arc_fallback":
			var bank_fb: Dictionary = _dict(records.get("cores_arc_fallback"))
			var rk: String = str(tokens["outcome"])
			if rk.is_empty():
				rk = str(tokens["reason"])
			if rk.is_empty():
				rk = str(tokens["kind"])
			if rk == "actor_possessed":
				rk = "possessed"
			elif rk == "player_courting":
				rk = "courting"
			if rk != "" and bank_fb.has(rk):
				pool = _arr(bank_fb.get(rk))
			elif bank_fb.has("closure"):
				pool = _arr(bank_fb.get("closure"))
			else:
				pool = _arr(bank_fb.get("default"))
		"milestone_intent":
			var bank_mi: Dictionary = _dict(records.get("cores_milestone_intent"))
			var mk: String = str(tokens["kind"])
			pool = _arr(bank_mi.get(mk)) if (mk != "" and bank_mi.has(mk)) else _arr(bank_mi.get("default"))
		"milestone_outcome", "milestone_complete":
			var bank_mo: Dictionary = _dict(records.get("cores_milestone_outcome"))
			var mk2: String = str(tokens["kind"])
			var oc: String = str(tokens["outcome"])
			# Normalize canonical outcome aliases so every caller maps cleanly.
			if oc == "usurped":
				oc = "usurped_elder"
			elif oc == "enlightened":
				oc = "seclusion_insight"
			elif oc == "pilgrimage_insight":
				oc = "ruin_pilgrimage"
			elif oc == "alchemy_setback":
				oc = "cauldron_ruined"
			if oc != "" and bank_mo.has(oc):
				pool = _arr(bank_mo.get(oc))
			elif oc in ["setback", "fail", "failed", "loss"]:
				if mk2 == "usurp_elder_seat" and bank_mo.has("repelled"):
					pool = _arr(bank_mo.get("repelled"))
				elif mk2 == "claim_sect_elder_seat" and bank_mo.has("elder_claim_repelled"):
					pool = _arr(bank_mo.get("elder_claim_repelled"))
				elif mk2 == "avenge_fallen_kin" and bank_mo.has("avenge_failed"):
					pool = _arr(bank_mo.get("avenge_failed"))
				elif mk2 == "alchemy_grand_concoction" and bank_mo.has("cauldron_ruined"):
					pool = _arr(bank_mo.get("cauldron_ruined"))
				elif mk2 == "pilgrimage_holy_peak" and bank_mo.has("pilgrimage_repelled"):
					pool = _arr(bank_mo.get("pilgrimage_repelled"))
				elif mk2 == "seclusion_trial" and bank_mo.has("scarred"):
					pool = _arr(bank_mo.get("scarred"))
				elif mk2 == "take_protege" and bank_mo.has("sought_protege"):
					pool = _arr(bank_mo.get("sought_protege"))
				elif bank_mo.has("%s.setback" % mk2):
					pool = _arr(bank_mo.get("%s.setback" % mk2))
				elif bank_mo.has("repelled"):
					pool = _arr(bank_mo.get("repelled"))
				else:
					pool = _arr(bank_mo.get("default"))
			elif mk2 == "forge_signature_art_or_relic":
				var is_tech_item: bool = (str(tokens["name_part_kind"]) == "art") or _is_technique_name(str(tokens.get("item", "")))
				var fkey: String = "forged_art" if is_tech_item else ("forged_relic" if str(tokens["name_part_kind"]) == "relic" else "forged_art")
				pool = _arr(bank_mo.get(fkey)) if bank_mo.has(fkey) else _arr(bank_mo.get("default"))
			elif mk2 == "take_protege" and bank_mo.has("took_protege"):
				pool = _arr(bank_mo.get("took_protege"))
			elif mk2 == "usurp_elder_seat" and bank_mo.has("usurped_elder"):
				pool = _arr(bank_mo.get("usurped_elder"))
			elif mk2 == "claim_sect_elder_seat" and bank_mo.has("claimed_elder_seat"):
				pool = _arr(bank_mo.get("claimed_elder_seat"))
			elif mk2 == "avenge_fallen_kin" and bank_mo.has("avenged_kin"):
				pool = _arr(bank_mo.get("avenged_kin"))
			elif mk2 == "alchemy_grand_concoction" and bank_mo.has("grand_concoction"):
				pool = _arr(bank_mo.get("grand_concoction"))
			elif mk2 == "pilgrimage_holy_peak" and bank_mo.has("holy_pilgrimage"):
				pool = _arr(bank_mo.get("holy_pilgrimage"))
			elif mk2 == "found_branch_clan" and bank_mo.has("founded_clan"):
				pool = _arr(bank_mo.get("founded_clan"))
			elif mk2 == "seclusion_trial" and bank_mo.has("seclusion_insight"):
				pool = _arr(bank_mo.get("seclusion_insight"))
			elif mk2 != "" and bank_mo.has(mk2):
				pool = _arr(bank_mo.get(mk2))
			else:
				pool = _arr(bank_mo.get("default"))
		"memory_entry":
			var bank_me: Dictionary = _dict(records.get("cores_memory_entry"))
			var mkind: String = str(tokens["mem_kind"])
			if mkind.is_empty():
				mkind = str(tokens["outcome"])
			if mkind.is_empty():
				mkind = str(tokens["kind"])
			if mkind == "duel_defeat" and not bank_me.has("duel_defeat"):
				mkind = "duel_loss"
			elif mkind == "dao_lu_bond" and not bank_me.has("dao_lu_bond"):
				mkind = "bond_formed"
			elif mkind == "spouse_died" and bank_me.has("widowed"):
				mkind = "widowed"
			pool = _arr(bank_me.get(mkind)) if (mkind != "" and bank_me.has(mkind)) else _arr(bank_me.get("default"))
		"trait_shift", "trait_drift":
			var bank_ts: Dictionary = _dict(records.get("cores_trait_shift"))
			if not str(tokens["old_trait"]).is_empty() and bank_ts.has("with_old"):
				pool = _arr(bank_ts.get("with_old"))
			else:
				pool = _arr(bank_ts.get("default"))
		"lineage_founded":
			var bank_lf: Dictionary = _dict(records.get("cores_lineage_founded"))
			var lk: String = str(tokens["kind"])
			pool = _arr(bank_lf.get(lk)) if (lk != "" and bank_lf.has(lk)) else _arr(bank_lf.get("default"))
		"coloc_duel", "duel_win", "duel_spar", "duel_lethal":
			var bank_cd: Dictionary = _dict(records.get("cores_coloc_duel"))
			var oc_d: String = str(tokens["outcome"])
			if oc_d.is_empty():
				if cid == "duel_lethal":
					oc_d = "lethal"
				elif cid == "duel_spar":
					oc_d = "spar"
				elif cid == "duel_win":
					oc_d = "victory"
			var dk: String = str(tokens["kind"])
			# Lethal killings MUST ALWAYS resolve to lethal prose (never neutral sparring or upset!).
			if (oc_d == "lethal" or bool(tokens["lethal"])) and bank_cd.has("lethal"):
				pool = _arr(bank_cd.get("lethal"))
			elif (oc_d == "upset" or bool(tokens["upset"])) and bank_cd.has("upset"):
				pool = _arr(bank_cd.get("upset"))
			elif oc_d == "spar" and bank_cd.has("spar"):
				pool = _arr(bank_cd.get("spar"))
			elif oc_d == "victory" and bank_cd.has("victory"):
				pool = _arr(bank_cd.get("victory"))
			elif oc_d in ["nonlethal", "spar"] and bank_cd.has("nonlethal"):
				pool = _arr(bank_cd.get("nonlethal"))
			elif oc_d != "" and bank_cd.has(oc_d):
				pool = _arr(bank_cd.get(oc_d))
			elif dk != "" and bank_cd.has(dk):
				pool = _arr(bank_cd.get(dk))
			elif bank_cd.has("victory"):
				pool = _arr(bank_cd.get("victory"))
			else:
				pool = _arr(bank_cd.get("default"))
		"coloc_bond", "bond_formed":
			var bank_cb: Dictionary = _dict(records.get("cores_coloc_bond"))
			var bk: String = str(tokens["outcome"])
			if bk.is_empty():
				bk = str(tokens["tie_kind"])
			if bk.is_empty():
				bk = str(tokens["kind"])
			if bk == "ket_nghia":
				bk = "sworn"
			elif bk == "su_do":
				bk = "master_disciple"
			elif bk == "friendship":
				bk = "friend"
			elif bk == "reconciliation":
				bk = "reconcile"
			if bool(tokens.get("renewed_bond", false)) and bk in ["", "friend"] and bank_cb.has("renewed_bond"):
				pool = _arr(bank_cb.get("renewed_bond"))
			elif bk != "" and bank_cb.has(bk):
				pool = _arr(bank_cb.get(bk))
			elif bank_cb.has("friend"):
				pool = _arr(bank_cb.get("friend"))
			else:
				pool = _arr(bank_cb.get("default"))
		"coloc_betrayal", "betrayal":
			var bank_cx: Dictionary = _dict(records.get("cores_coloc_betrayal"))
			var xk: String = str(tokens["outcome"])
			if xk.is_empty():
				xk = str(tokens["kind"])
			if xk != "" and bank_cx.has(xk):
				pool = _arr(bank_cx.get(xk))
			elif bank_cx.has("betrayal"):
				pool = _arr(bank_cx.get("betrayal"))
			else:
				pool = _arr(bank_cx.get("default"))
		"dynamic_era_shift":
			var bank_de: Dictionary = _dict(records.get("cores_dynamic_era_shift"))
			var ek: String = str(tokens["era_id"])
			if ek.is_empty():
				ek = str(tokens["kind"])
			pool = _arr(bank_de.get(ek)) if (ek != "" and bank_de.has(ek)) else _arr(bank_de.get("default"))
		"great_power_shift":
			var bank_gp: Dictionary = _dict(records.get("cores_great_power_shift"))
			var gk: String = str(tokens["kind"])
			if gk == "hegemon_changed":
				gk = "hegemon_change"
			elif gk == "entered_top6":
				gk = "top6_enter"
			elif gk == "exited_top6":
				gk = "top6_exit"
			pool = _arr(bank_gp.get(gk)) if (gk != "" and bank_gp.has(gk)) else _arr(bank_gp.get("default"))
		"ruin_formed", "ruin_deepened":
			var bank_rf: Dictionary = _dict(records.get("cores_ruin_formed"))
			var is_ar: bool = bool(tokens.get("already_ruined", false)) or _is_already_ruined_place(str(tokens.get("place", ""))) or _is_already_ruined_place(peer_place)
			var rfk: String = "already_ruined" if (is_ar and bank_rf.has("already_ruined")) else ("ruin_deepened" if cid == "ruin_deepened" else str(tokens["kind"]))
			pool = _arr(bank_rf.get(rfk)) if (rfk != "" and bank_rf.has(rfk)) else _arr(bank_rf.get("default"))
		"sect_shattered":
			var bank_ss: Dictionary = _dict(records.get("cores_sect_shattered"))
			var ssk: String = str(tokens["kind"])
			pool = _arr(bank_ss.get(ssk)) if (ssk != "" and bank_ss.has(ssk)) else _arr(bank_ss.get("default"))
		"sect_schism":
			var bank_sc: Dictionary = _dict(records.get("cores_sect_schism"))
			var sck: String = _normalize_schism_kind(str(tokens["kind"]), str(tokens.get("cause_kind", "")))
			var has_splinter: bool = not str(tokens["other_sect"]).is_empty()
			if has_splinter:
				var sp_key: String = sck + "_splinter"
				if sck != "" and bank_sc.has(sp_key):
					pool = _arr(bank_sc.get(sp_key))
				elif bank_sc.has("default_splinter"):
					pool = _arr(bank_sc.get("default_splinter"))
			if pool.is_empty():
				pool = _arr(bank_sc.get(sck)) if (sck != "" and bank_sc.has(sck)) else _arr(bank_sc.get("default"))
		"sect_succession":
			var bank_su: Dictionary = _dict(records.get("cores_sect_succession"))
			var suk: String = _normalize_succession_kind(
				str(tokens["kind"]), str(tokens["outcome"]), str(tokens.get("actor", ""))
			)
			pool_subkey = "sect_succession:" + suk
			pool = _arr(bank_su.get(suk)) if (suk != "" and bank_su.has(suk)) else _arr(bank_su.get("default"))
		"war_declared":
			var bank_wd: Dictionary = _dict(records.get("cores_war_declared"))
			var wdk: String = str(tokens["kind"])
			pool = _arr(bank_wd.get(wdk)) if (wdk != "" and bank_wd.has(wdk)) else _arr(bank_wd.get("default"))
		"war_ended":
			var bank_we: Dictionary = _dict(records.get("cores_war_ended"))
			var wek: String = str(tokens["outcome"])
			if wek.is_empty():
				wek = str(tokens["kind"])
			var we_eff_k: String = wek if (wek != "" and bank_we.has(wek)) else "default"
			pool_subkey = "war_ended:" + we_eff_k
			pool = _arr(bank_we.get(we_eff_k))
		"ht_ascended":
			var bank_ha: Dictionary = _dict(records.get("cores_ht_ascended"))
			pool = _arr(bank_ha.get("default"))
		"ht_fallen":
			var bank_hf: Dictionary = _dict(records.get("cores_ht_fallen"))
			var hfk: String = str(tokens["kind"])
			pool = _arr(bank_hf.get(hfk)) if (hfk != "" and bank_hf.has(hfk)) else _arr(bank_hf.get("default"))
		"artifact_chronicle":
			var bank_ac: Dictionary = _dict(records.get("cores_artifact_chronicle"))
			var ack: String = str(tokens["outcome"])
			if ack.is_empty():
				ack = str(tokens["kind"])
			pool_subkey = "artifact_chronicle:" + ack
			pool = _arr(bank_ac.get(ack)) if (ack != "" and bank_ac.has(ack)) else _arr(bank_ac.get("default"))
		"npc_event":
			var bank_ne: Dictionary = _dict(records.get("cores_npc_event"))
			var nek: String = str(tokens["outcome"])
			if nek != "" and bank_ne.has(nek):
				pool = _arr(bank_ne.get(nek))
			else:
				pool = _arr(bank_ne.get("default"))
		"tie_end":
			var bank_te: Dictionary = _dict(records.get("cores_tie_end"))
			var tek: String = str(tokens["tie_kind"])
			var te_rsn: String = str(tokens.get("reason", "")).strip_edges().to_lower()
			var te_oc: String = str(tokens.get("outcome", "")).strip_edges().to_lower()
			if (te_rsn == "divorced" or te_oc == "divorced") and bank_te.has("divorced"):
				tek = "divorced"
			elif tek in ["sworn", "sworn_bond", "brother", "sibling"]:
				tek = "ket_nghia"
			elif tek in ["master_disciple", "mentor", "disciple", "teacher"]:
				tek = "su_do"
			elif tek in ["spouse", "dao_companion", "marriage", "dao_lu_bond"]:
				tek = "dao_lu"
			elif tek in ["friendship", "ally"]:
				tek = "friend"
			pool_subkey = "tie_end:" + (tek if (tek != "" and bank_te.has(tek)) else "default")
			pool = _arr(bank_te.get(tek)) if (tek != "" and bank_te.has(tek)) else _arr(bank_te.get("default"))
		_:
			# Graceful fallback for any future or unknown comp_id.
			var bank_def: Dictionary = _dict(records.get("cores_arc_fallback"))
			pool = _arr(bank_def.get("default"))

	if pool.is_empty():
		return {"text": "", "dedupe_key": ""}

	var orig_indices: Array[int] = []
	for pi_all in pool.size():
		orig_indices.append(pi_all)

	# Technique vs relic safeguard: ensure technique names never route to "forged from ore" relic prose (`L252`).
	if cid in ["milestone_outcome", "milestone_complete"] and str(tokens["outcome"]) == "forged_relic" and _is_technique_name(str(tokens.get("item", ""))):
		var bank_mo_tech: Dictionary = _dict(records.get("cores_milestone_outcome"))
		if bank_mo_tech.has("forged_art"):
			pool = _arr(bank_mo_tech.get("forged_art"))
			pool_subkey = "forged_art"
			orig_indices = []
			for ti_a in pool.size():
				orig_indices.append(ti_a)

	# Skip redundant "ruin of {place}" / "phế tích {place}" wording symmetrically across EN & VI
	# so both locales drop the exact same indices and keep 100% `core_idx` parity (Cycle 11).
	if cid in ["ruin_formed", "ruin_deepened"] and (bool(tokens.get("already_ruined", false)) or _is_already_ruined_place(str(tokens.get("place", ""))) or _is_already_ruined_place(peer_place)):
		var peer_bank_rf: Dictionary = _dict(peer_records.get("cores_ruin_formed")) if not peer_records.is_empty() else {}
		var rfk_p: String = "already_ruined" if peer_bank_rf.has("already_ruined") else ("ruin_deepened" if cid == "ruin_deepened" else str(tokens["kind"]))
		var peer_rf_pool: Array = _arr(peer_bank_rf.get(rfk_p)) if (rfk_p != "" and peer_bank_rf.has(rfk_p)) else _arr(peer_bank_rf.get("default"))
		var non_pref_pool: Array = []
		var non_pref_idx: Array[int] = []
		for ri in pool.size():
			var rt_low: String = str(pool[ri]).to_lower()
			var pr_low: String = str(peer_rf_pool[ri]).to_lower() if ri < peer_rf_pool.size() else ""
			if _is_redundant_ruin_core_tpl(rt_low) or _is_redundant_ruin_core_tpl(pr_low):
				continue
			non_pref_pool.append(pool[ri])
			non_pref_idx.append(orig_indices[ri])
		if not non_pref_pool.is_empty():
			pool = non_pref_pool
			orig_indices = non_pref_idx

	# If target is empty, prefer solo templates that don't require {target} whenever available.
	if str(tokens["target"]).is_empty():
		var solo_pool: Array = []
		var solo_indices: Array[int] = []
		for si in pool.size():
			var s: String = str(pool[si])
			if not s.contains("{target}"):
				solo_pool.append(s)
				solo_indices.append(si)
		if not solo_pool.is_empty():
			pool = solo_pool
			orig_indices = solo_indices

	var max_core_rep: int = int(dedupe_ctx.get("max_core_repeat", 0)) if not dedupe_ctx.is_empty() else 0
	return _pick_str_deduped(pool, eff_eid, cid, "core", dedupe_ctx, "core_counts", pool_subkey, max_core_rep, orig_indices)


static func _normalize_schism_kind(kind_s: String, cause_s: String) -> String:
	for raw in [kind_s, cause_s]:
		var s: String = raw.strip_edges().to_lower()
		if s.is_empty() or s == "default":
			continue
		if s in ["doctrine", "doctrinal", "ideology", "orthodoxy"] or s.contains("doctrin") or s.contains("ideolog"):
			return "doctrine"
		if s in ["succession", "leadership", "headship", "heir"] or s.contains("success") or s.contains("headship"):
			return "succession"
		if s in ["elder_revolt", "revolt", "coup", "elder_coup", "mutiny", "faction", "rebellion"] or s.contains("revolt") or s.contains("coup") or s.contains("mutin"):
			return "elder_revolt"
	return "default"


static func _normalize_succession_kind(kind_s: String, outcome_s: String, actor_s: String) -> String:
	var k: String = kind_s.strip_edges().to_lower()
	if k.is_empty():
		k = outcome_s.strip_edges().to_lower()
	if k in ["vacant", "sect_dissolution", "dissolution", "dissolved"] or actor_s.strip_edges().is_empty():
		return "vacant"
	if k in ["old_age", "death", "natural", "natural_death"]:
		return "natural"
	if k in ["duel", "tribulation", "slain", "combat", "war"]:
		return "violent"
	if k in ["coup", "rebellion", "revolt", "usurped"]:
		return "coup"
	return "default"


static func _build_frame_lead(records: Dictionary, eff_eid: String, cid: String) -> String:
	return str(_build_frame_lead_with_meta(records, eff_eid, cid, false, false).get("text", ""))


static func _build_frame_lead_with_meta(
	records: Dictionary, eff_eid: String, cid: String, is_private_ev: bool = false, is_interior_or_mountain: bool = false, dedupe_ctx: Dictionary = {}
) -> Dictionary:
	var banks: Array = _arr(records.get("frame_banks"))
	if banks.is_empty():
		return {"text": "", "bank_idx": -1}
	var exclude_rumor: bool = (cid == "memory_entry") or is_private_ev
	var weighted: Array = []
	for raw_bi in banks.size():
		var bv: Variant = banks[raw_bi]
		if not (bv is Dictionary):
			continue
		var bd: Dictionary = bv as Dictionary
		if exclude_rumor and (raw_bi == 0 or bool(bd.get("exterior_rumor", false))):
			continue
		var parts_arr: Array = _arr(bd.get("parts"))
		if parts_arr.is_empty():
			continue
		var w: int = clampi(int(bd.get("weight", 1)), 1, 8)
		for _wi in w:
			weighted.append({"bd": bd, "bank_idx": raw_bi})
	if weighted.is_empty():
		return {"text": "", "bank_idx": -1}
	var b_idx: int = RngUtils.keyed_index("prose:%s:%s:fbank" % [eff_eid, cid], weighted.size())
	if b_idx < 0 or b_idx >= weighted.size():
		b_idx = 0
	if not dedupe_ctx.is_empty() and weighted.size() > 1:
		var last_fr: int = int(dedupe_ctx.get("last_frame_bank_idx", -1))
		var rec_fr: Array = dedupe_ctx.get("recent_frame_keys", []) as Array if dedupe_ctx.get("recent_frame_keys") is Array else []
		var init_bi: int = int((weighted[b_idx] as Dictionary)["bank_idx"])
		if init_bi == last_fr or (not rec_fr.is_empty() and rec_fr.has("fr:%d" % init_bi)):
			var found_alt: int = -1
			var fallback_alt: int = -1
			for off in range(1, weighted.size()):
				var cand_w: int = (b_idx + off) % weighted.size()
				var cand_bi: int = int((weighted[cand_w] as Dictionary)["bank_idx"])
				if cand_bi != last_fr and fallback_alt < 0:
					fallback_alt = cand_w
				if cand_bi != last_fr and not rec_fr.has("fr:%d" % cand_bi):
					found_alt = cand_w
					break
			if found_alt >= 0:
				b_idx = found_alt
			elif fallback_alt >= 0:
				b_idx = fallback_alt
	var picked_w: Dictionary = weighted[b_idx] as Dictionary
	var chosen: Dictionary = picked_w["bd"] as Dictionary
	var orig_bank_idx: int = int(picked_w["bank_idx"])
	var water_parts_for_bank: Dictionary = _WATER_FRAME_PARTS_EXCLUDED.get(orig_bank_idx, {}) as Dictionary
	var parts_lists: Array = _arr(chosen.get("parts"))
	var words := PackedStringArray()
	for pi in parts_lists.size():
		var opts: Array = _arr(parts_lists[pi])
		if opts.is_empty():
			continue
		var eff_opts: Array = opts
		if is_interior_or_mountain and water_parts_for_bank.has(pi):
			var excl_set: Dictionary = water_parts_for_bank[pi] as Dictionary
			var filt: Array = []
			for oi in opts.size():
				if not excl_set.has(oi):
					filt.append(opts[oi])
			if not filt.is_empty():
				eff_opts = filt
		var p_idx: int = RngUtils.keyed_index("prose:%s:%s:fp%d" % [eff_eid, cid, pi], eff_opts.size())
		if p_idx < 0 or p_idx >= eff_opts.size():
			p_idx = 0
		var tok: String = str(eff_opts[p_idx]).strip_edges()
		if not tok.is_empty():
			words.append(tok)
	if words.is_empty():
		return {"text": "", "bank_idx": -1}
	var join_str: String = str(chosen.get("join", " "))
	return {"text": " ".join(words) + join_str, "bank_idx": orig_bank_idx}


static func _resolve_name_parts(records: Dictionary, np: Dictionary) -> String:
	var k_raw: String = str(np.get("k", np.get("kind", "art"))).strip_edges().to_lower()
	var is_relic: bool = (k_raw == "relic" or k_raw == "forged_relic")
	var prefixes: Array = _arr(records.get("relic_prefixes" if is_relic else "art_prefixes"))
	var cores: Array = _arr(records.get("relic_cores" if is_relic else "art_cores"))
	var suffixes: Array = _arr(records.get("relic_suffixes" if is_relic else "art_suffixes"))
	var canon_p: Array = _CANON_RELIC_PREFIXES if is_relic else _CANON_ART_PREFIXES
	var canon_c: Array = _CANON_RELIC_CORES if is_relic else _CANON_ART_CORES
	var canon_s: Array = _CANON_RELIC_SUFFIXES if is_relic else _CANON_ART_SUFFIXES

	var p_txt: String = _pick_name_part(prefixes, np.get("p", null), canon_p) if np.has("p") else ""
	var c_txt: String = _pick_name_part(cores, np.get("c", null), canon_c) if np.has("c") else ""
	var s_txt: String = _pick_name_part(suffixes, np.get("s", null), canon_s) if np.has("s") else ""

	# Guard against redundant word repetition (e.g., identical prefix & core or core already in suffix).
	if not c_txt.is_empty():
		var cl: String = c_txt.to_lower()
		if cl == p_txt.to_lower() or (not s_txt.is_empty() and s_txt.to_lower().contains(cl)):
			c_txt = ""

	var parts := PackedStringArray()
	var surname: String = _clean_display_name(str(np.get("surname", "")))
	if not surname.is_empty():
		parts.append(surname)
	if not p_txt.is_empty():
		parts.append(p_txt)
	if not c_txt.is_empty():
		parts.append(c_txt)
	if not s_txt.is_empty():
		parts.append(s_txt)
	return " ".join(parts).strip_edges()


static func _pick_name_part(table: Array, val: Variant, canon_slugs: Array) -> String:
	if table.is_empty() or val == null:
		return ""
	if val is int or val is float:
		var idx: int = posmod(int(val), table.size())
		return str(table[idx]).strip_edges()
	var s: String = str(val).strip_edges()
	if s.is_empty():
		return ""
	if s.is_valid_int():
		var idx2: int = posmod(int(s), table.size())
		return str(table[idx2]).strip_edges()
	var low: String = s.to_lower().replace("_", " ")
	for ci in mini(canon_slugs.size(), table.size()):
		if str(canon_slugs[ci]) == low:
			return str(table[ci]).strip_edges()
	for ti in table.size():
		if str(table[ti]).strip_edges().to_lower() == low:
			return str(table[ti]).strip_edges()
	var h_idx: int = RngUtils.keyed_index("np:" + low, table.size())
	return str(table[clampi(h_idx, 0, table.size() - 1)]).strip_edges()


static func _resolve_lineage_parts(records: Dictionary, lp: Dictionary, fallback_actor: String) -> String:
	var founder: String = _clean_display_name(str(lp.get("founder", fallback_actor)))
	var surname: String = _clean_display_name(str(lp.get("surname", "")))
	if surname.is_empty() and not founder.is_empty():
		surname = DaoLineages.extract_surname(founder)
	if founder.is_empty():
		founder = surname
	if founder.is_empty():
		return ""
	var lkind: String = str(lp.get("kind", lp.get("k", "blood"))).strip_edges().to_lower()
	var fmts: Array = _arr(records.get("lineage_blood_formats" if lkind == "blood" else "lineage_sumon_formats"))
	if fmts.is_empty():
		return founder
	var style_v: Variant = lp.get("style", 0)
	var f_idx: int = 0
	if style_v is int or style_v is float:
		f_idx = posmod(int(style_v), fmts.size())
	elif str(style_v).strip_edges().is_valid_int():
		f_idx = posmod(int(str(style_v).strip_edges()), fmts.size())
	else:
		f_idx = RngUtils.keyed_index("lin_style:%s:%s:%s" % [founder, lkind, str(style_v)], fmts.size())
	var tpl: String = str(fmts[clampi(f_idx, 0, fmts.size() - 1)]).strip_edges()
	return _substitute_once(tpl, {"founder": founder, "surname": surname}).strip_edges()


const _POSITIVE_BOND_KINDS := {
	"bond_formed": true,
	"dao_lu_bond": true,
	"sworn_brother": true,
	"sworn": true,
	"bonded_ally": true,
	"dao_companion": true,
	"dao_lu": true,
	"ket_nghia": true,
	"su_do": true,
	"disciple": true,
	"mentor": true,
	"master_disciple": true,
	"took_protege": true,
	"sought_protege": true,
	"saved_life": true,
	"shared_trial": true,
	"friend": true,
	"reconcile": true,
	"bereavement": true,
	"widowed": true,
	"spouse_died": true,
}

const _HOSTILE_TARGET_KINDS := {
	"betrayal": true,
	"duel_win": true,
	"duel_loss": true,
	"duel_defeat": true,
	"ambush": true,
	"rival": true,
	"enmity": true,
	"feud": true,
}


static func _unknown_target_fallback(
	defaults: Dictionary, cid: String, tokens: Dictionary, slots: Dictionary
) -> String:
	var mk: String = str(tokens.get("mem_kind", "")).strip_edges().to_lower()
	var bk: String = str(slots.get("bond_kind", slots.get("tie_kind", slots.get("kind", "")))).strip_edges().to_lower()
	var is_positive: bool = (
		cid == "coloc_bond"
		or cid == "milestone_take_protege"
		or _POSITIVE_BOND_KINDS.has(mk)
		or _POSITIVE_BOND_KINDS.has(bk)
		or (cid == "memory_entry" and not _HOSTILE_TARGET_KINDS.has(mk) and not _HOSTILE_TARGET_KINDS.has(bk))
	)
	if is_positive:
		var comp: String = str(defaults.get("unknown_companion", "")).strip_edges()
		if not comp.is_empty():
			return comp
		var unk_t: String = str(defaults.get("unknown_target", ""))
		if unk_t.contains("đối thủ") or unk_t.contains("vị"):
			return "một vị đạo hữu"
		return "a fellow cultivator"
	return str(defaults.get("unknown_target", "a rival cultivator"))


static func _apply_name_masks(text: String, tokens: Dictionary, defaults: Dictionary) -> String:
	var pairs: Array = []
	var def_actor: String = str(defaults.get("unknown_actor", ""))
	var def_target: String = str(defaults.get("unknown_target", ""))
	var def_companion: String = str(defaults.get("unknown_companion", ""))
	var def_place: String = str(defaults.get("unknown_place", ""))
	var def_sect: String = str(defaults.get("unknown_sect", ""))
	var def_relic: String = str(defaults.get("unknown_relic", ""))
	var def_lin: String = str(defaults.get("unknown_lineage", ""))

	var entries := [
		[str(tokens.get("actor", "")), "<NAME>", def_actor],
		[str(tokens.get("target", "")), "<NAME>", def_target],
		[str(tokens.get("place", "")), "<PLACE>", def_place],
		[str(tokens.get("sect", "")), "<SECT>", def_sect],
		[str(tokens.get("other_sect", "")), "<SECT>", def_sect],
		[str(tokens.get("item", "")), "<ITEM>", def_relic],
		[str(tokens.get("lineage", "")), "<LINEAGE>", def_lin],
	]
	for e in entries:
		var nm: String = str(e[0]).strip_edges()
		var mask_tok: String = str(e[1])
		var def_val: String = str(e[2])
		if nm.length() >= 2 and nm != def_val and (mask_tok != "<NAME>" or nm != def_companion):
			pairs.append({"name": nm, "mask": mask_tok})
	# Longest names first to prevent partial prefix masking collisions.
	pairs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var la: int = str(a["name"]).length()
		var lb: int = str(b["name"]).length()
		if la != lb:
			return la > lb
		return str(a["name"]) < str(b["name"])
	)
	var out: String = text
	for p in pairs:
		var nm2: String = str(p["name"])
		if out.contains(nm2):
			out = out.replace(nm2, str(p["mask"]))
	return out


static func _is_violent_event(cid: String, tokens: Dictionary) -> bool:
	if _VIOLENT_COMP_IDS.has(cid):
		return true
	if cid == "war_ended" and str(tokens["outcome"]) != "truce":
		return true
	if cid == "great_power_shift" and str(tokens["kind"]) in ["sect_shattered", "sect_fall"]:
		return true
	if cid == "memory_entry" and str(tokens["mem_kind"]) in ["death_duel", "great_war", "betrayal", "duel_win", "duel_loss", "duel_defeat"]:
		return true
	if cid == "sect_succession" and str(tokens["kind"]) in ["violent", "coup", "duel", "rebellion", "revolt", "slain", "combat", "war"]:
		return true
	if bool(tokens["lethal"]):
		return true
	return false


static func _is_mourning_event(cid: String, tokens: Dictionary) -> bool:
	if cid == "tie_end":
		return true
	if cid == "memory_entry":
		var mk: String = str(tokens["mem_kind"])
		if mk in ["widowed", "spouse_died", "bereavement"]:
			return true
	return false


static func _is_wedding_event(cid: String, tokens: Dictionary) -> bool:
	if cid in ["coloc_bond", "bond_formed", "marriage", "dao_lu_bond"]:
		var oc: String = str(tokens["outcome"])
		var tk: String = str(tokens["tie_kind"])
		var kd: String = str(tokens["kind"])
		if oc in ["dao_lu", "marriage", "spouse", "dao_lu_bond"] or tk in ["dao_lu", "marriage", "spouse", "dao_lu_bond"] or kd in ["dao_lu", "marriage", "spouse", "dao_lu_bond"]:
			return true
	if cid == "memory_entry" and str(tokens["mem_kind"]) == "dao_lu_bond":
		return true
	return false


static func _coda_starts_with_participle_en(coda_en: String) -> bool:
	var s: String = coda_en.strip_edges().to_lower()
	if s.is_empty():
		return false
	var words: PackedStringArray = s.replace(",", " ").replace(".", " ").split(" ", false)
	if words.is_empty():
		return false
	var w0: String = str(words[0])
	if w0.ends_with("ing") and w0.length() >= 4:
		return true
	if w0 in ["before", "while", "until", "without", "after"]:
		return true
	if words.size() >= 2 and w0.ends_with("ly"):
		var w1: String = str(words[1])
		if w1.ends_with("ing") and w1.length() >= 4:
			return true
	return false


static func _select_coda_bank_pool(bank: Dictionary, mood_cat: String, coda_cat: String) -> Array:
	if mood_cat != "" and not _arr(bank.get(mood_cat)).is_empty():
		return _arr(bank.get(mood_cat))
	# Cycle 7 C7-C Fix #3: cultivation codas pull STRICTLY from codas.cultivation (NEVER merged with social-encounter general codas!).
	if coda_cat == "cultivation" and not _arr(bank.get("cultivation")).is_empty():
		return _arr(bank.get("cultivation"))
	return _merged_pools(bank, coda_cat, "general")


static func _select_coda_dir_pool(dir_bank: Dictionary, mood_cat: String, coda_cat: String) -> Array:
	if dir_bank.is_empty():
		return []
	if mood_cat != "" and not _arr(dir_bank.get(mood_cat)).is_empty():
		return _arr(dir_bank.get(mood_cat))
	if coda_cat == "cultivation" and not _arr(dir_bank.get("cultivation")).is_empty():
		return _arr(dir_bank.get("cultivation"))
	return _merged_pools(dir_bank, coda_cat, "general")


static func _is_technique_name(item_name: String) -> bool:
	var low: String = item_name.strip_edges().to_lower()
	if low.is_empty():
		return false
	for suf in _TECHNIQUE_SUFFIX_PROBES:
		if low.contains(suf):
			return true
	return false


static func _is_already_ruined_place(place_name: String) -> bool:
	var low: String = place_name.strip_edges().to_lower()
	if low.is_empty():
		return false
	for pref in _ALREADY_RUINED_PLACE_PREFIXES:
		if low.begins_with(pref):
			return true
	return false


static func _is_redundant_ruin_core_tpl(low_tpl: String) -> bool:
	if low_tpl.is_empty(): return false
	for p in ["ruin of {place}", "ruin at {place}", "ruined grounds of {place}", "monument of ruin", "newly formed ruin", "fresh ruin", "permanent battlefield ruin", "into a permanent", "into an enduring", "into a haunted", "into a perilous", "into a grim", "into a scarred", "into a mythic", "into a legendary", "into a resonant", "into a forbidding", "into a lasting", "into a stark", "phế tích tại {place}", "phế tích {place}", "di tích tại {place}", "di tích {place}", "chứng tích đổ nát", "di tích mới", "phế tích mới", "biến {place} thành"]:
		if low_tpl.contains(p): return true
	return false


## Detects a fronted participial, prepositional, or subordinate clause at the start of an EN core
## template before the main clause so `ProseComposer` emits at most ONE fronted clause per sentence.
static func _core_has_fronted_clause(core_tpl: String) -> bool:
	var s: String = core_tpl.strip_edges().to_lower()
	if s.is_empty():
		return false
	var comma_pos: int = s.find(",")
	if comma_pos <= 0 or comma_pos > 96:
		return false
	var prefix: String = s.substr(0, comma_pos).strip_edges()
	var words: PackedStringArray = prefix.split(" ", false)
	if words.is_empty():
		return false
	var w0: String = str(words[0])
	if w0 in [
		"after", "when", "while", "before", "once", "since", "until",
		"beaten", "defeated", "battered", "exhausted", "bled", "broken", "crushed",
		"driven", "outmatched", "outnumbered", "forced", "stunned", "shaken", "scarred",
		"wounded", "cornered", "humiliated", "following", "bearing", "facing", "having",
		"seeing", "hearing", "watching", "amid", "amidst", "beside", "beyond", "behind",
		"beneath", "with", "without", "despite", "unable", "refusing", "rejecting",
		"proclaiming", "divided", "abandoned", "besieged", "turning", "honoring", "emerging",
	]:
		return true
	if w0.length() >= 5 and w0.ends_with("ing") and not prefix.contains("{actor}"):
		return true
	return false


static func _extract_5grams(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	if text.is_empty():
		return out
	var cleaned: String = (
		text.to_lower()
		.replace(".", " ")
		.replace(",", " ")
		.replace(";", " ")
		.replace(":", " ")
		.replace("—", " ")
		.replace("!", " ")
		.replace("?", " ")
		.replace("\"", " ")
		.replace("(", " ")
		.replace(")", " ")
	)
	var toks: PackedStringArray = cleaned.split(" ", false)
	if toks.size() < 5:
		return out
	for i in range(toks.size() - 4):
		out.append("%s %s %s %s %s" % [toks[i], toks[i + 1], toks[i + 2], toks[i + 3], toks[i + 4]])
	return out


static func _strip_outer_quotes(s: String) -> String:
	var out: String = s.strip_edges()
	var changed: bool = true
	while changed and out.length() >= 2:
		changed = false
		var first_ch: String = out.substr(0, 1)
		var last_ch: String = out.substr(out.length() - 1, 1)
		if (
			(first_ch == "'" and last_ch == "'")
			or (first_ch == "\"" and last_ch == "\"")
			or (first_ch == "“" and last_ch == "”")
			or (first_ch == "«" and last_ch == "»")
		):
			out = out.substr(1, out.length() - 2).strip_edges()
			changed = true
	return out


static func _inflection_pool_tag(tokens: Dictionary, cid: String) -> String:
	if _is_mourning_event(cid, tokens):
		return "mourning"
	if _is_wedding_event(cid, tokens):
		return "wedding"
	if cid == "sect_succession":
		return "succession"
	var tid: String = str(tokens["trait_id"])
	var mid: String = str(tokens["motive_id"])
	var rid: String = str(tokens["realm_id"])
	var mk: String = str(tokens["mem_kind"])
	return "%s|%s|%s|%s" % [mid, tid, rid, mk]


static func _build_inflection_pool(records: Dictionary, tokens: Dictionary, cid: String = "", suppress_realm: bool = false) -> Array:
	var pool: Array = []
	var m_bank: Dictionary = _dict(records.get("inflections_motive"))
	var t_bank: Dictionary = _dict(records.get("inflections_trait"))
	var r_bank: Dictionary = _dict(records.get("inflections_realm"))
	var mem_bank: Dictionary = _dict(records.get("inflections_memory"))

	# Cycle 7 C7-C Fix #3: Suppress realm-pressure & cold martial inflections on mourning, wedding, and handover events!
	if _is_mourning_event(cid, tokens):
		pool.append_array(_arr(mem_bank.get("bereavement")))
		var gd_arr: Array = _arr(t_bank.get("guarded_default"))
		for gi in [1, 2, 4, 7]:
			if gi < gd_arr.size():
				pool.append(gd_arr[gi])
		return pool

	if _is_wedding_event(cid, tokens):
		pool.append_array(_arr(mem_bank.get("bond_formed")))
		var td_arr: Array = _arr(t_bank.get("default"))
		for wi in [0, 1, 4, 8, 11, 14, 20]:
			if wi < td_arr.size():
				pool.append(td_arr[wi])
		return pool

	if cid == "sect_succession":
		var succ_kind: String = _normalize_succession_kind(str(tokens["kind"]), str(tokens["outcome"]), str(tokens["actor"]))
		pool.append_array(_arr(m_bank.get("serve_sect")))
		pool.append_array(_arr(m_bank.get("legacy")))
		var td_su: Array = _arr(t_bank.get("default"))
		for si in td_su.size():
			# Exclude index 13 ("without wasting a single motion") on sect handover events.
			if si == 13:
				continue
			pool.append(td_su[si])
		if not suppress_realm and succ_kind in ["violent", "coup"]:
			var rid_su: String = str(tokens["realm_id"])
			if not rid_su.is_empty() and r_bank.has(rid_su):
				pool.append_array(_arr(r_bank.get(rid_su)))
		return pool

	var mid: String = str(tokens["motive_id"])
	if not mid.is_empty() and m_bank.has(mid):
		pool.append_array(_arr(m_bank.get(mid)))

	var tid: String = str(tokens["trait_id"])
	if not tid.is_empty() and t_bank.has(tid) and not (tid == "reclusive" and _COMBAT_DUEL_COMP_IDS.has(cid)):
		pool.append_array(_arr(t_bank.get(tid)))

	var rid: String = str(tokens["realm_id"])
	if not rid.is_empty() and r_bank.has(rid):
		pool.append_array(_arr(r_bank.get(rid)))

	var mk: String = str(tokens["mem_kind"])
	if mk == "duel_defeat" and not mem_bank.has("duel_defeat"):
		mk = "duel_loss"
	elif mk == "dao_lu_bond" and not mem_bank.has("dao_lu_bond"):
		mk = "bond_formed"
	# Gate bereavement inflection off non-bereavement breakthroughs, tribulation survivals, and peaceful milestones.
	var oc: String = str(tokens["outcome"])
	var kd: String = str(tokens["kind"])
	var suppress_bereavement_inflect: bool = (
		mk == "bereavement"
		and cid != "memory_entry"
		and (_NON_BEREAVEMENT_KINDS.has(oc) or _NON_BEREAVEMENT_KINDS.has(kd))
	)
	if not mk.is_empty() and not suppress_bereavement_inflect and mem_bank.has(mk):
		pool.append_array(_arr(mem_bank.get(mk)))

	if pool.size() < 6:
		if _INTROVERTED_TRAITS.has(tid) and not _arr(t_bank.get("guarded_default")).is_empty():
			pool.append_array(_arr(t_bank.get("guarded_default")))
		else:
			pool.append_array(_arr(m_bank.get("default")))
			pool.append_array(_arr(t_bank.get("default")))
	return pool


static func _merged_pools(bank: Dictionary, cat: String, fallback_cat: String) -> Array:
	var out: Array = []
	if cat != "" and cat != fallback_cat and bank.has(cat):
		out.append_array(_arr(bank.get(cat)))
	if bank.has(fallback_cat):
		out.append_array(_arr(bank.get(fallback_cat)))
	return out


static func _merged_opening_pools(
	bank: Dictionary, cat: String, cid: String, exclude_sky_openings: bool = false
) -> Array:
	var pack: Dictionary = _merged_opening_pools_with_indices(bank, cat, cid, exclude_sky_openings, false, false)
	return pack["pool"] as Array


static func _merged_opening_pools_with_indices(
	bank: Dictionary,
	cat: String,
	cid: String,
	exclude_sky_openings: bool = false,
	exclude_calm_lulls: bool = false,
	exclude_non_alchemy_craft: bool = false,
	exclude_personal_counsel: bool = false,
	exclude_water_openings: bool = false
) -> Dictionary:
	var out: Array = []
	var indices: Array[int] = []
	var offset: int = 0
	if cat != "" and cat != "general" and bank.has(cat):
		var cat_arr: Array = _arr(bank.get(cat))
		for ci in cat_arr.size():
			if exclude_non_alchemy_craft and cat == "craft" and _NON_ALCHEMY_CRAFT_OPENING_INDICES.has(ci):
				continue
			out.append(cat_arr[ci])
			indices.append(ci)
		offset = cat_arr.size()
	var gen_arr: Array = _arr(bank.get("general"))
	for gi in gen_arr.size():
		if cid == "memory_entry" and _MEMORY_EXCLUDED_GENERAL_OPENINGS.has(gi):
			continue
		if exclude_sky_openings and _SKY_GENERAL_OPENING_INDICES.has(gi):
			continue
		if exclude_calm_lulls and _CALM_LULL_GENERAL_OPENING_INDICES.has(gi):
			continue
		if exclude_personal_counsel and _PERSONAL_ONLY_GENERAL_OPENING_INDICES.has(gi):
			continue
		if exclude_water_openings and _WATER_GENERAL_OPENING_INDICES.has(gi):
			continue
		out.append(gen_arr[gi])
		indices.append(offset + gi)
	return {"pool": out, "indices": indices}


static func _pick_str(pool: Array, eff_eid: String, cid: String, slot_name: String) -> String:
	return str(_pick_str_with_idx(pool, eff_eid, cid, slot_name).get("text", ""))


static func _pick_str_with_idx(
	pool: Array, eff_eid: String, cid: String, slot_name: String, orig_indices: Array[int] = []
) -> Dictionary:
	if pool.is_empty():
		return {"text": "", "orig_idx": -1}
	var key: String = "prose:%s:%s:%s" % [eff_eid, cid, slot_name]
	var idx: int = RngUtils.keyed_index(key, pool.size())
	if idx < 0 or idx >= pool.size():
		idx = 0
	var oi: int = orig_indices[idx] if idx < orig_indices.size() else idx
	return {"text": str(pool[idx]).strip_edges(), "orig_idx": oi}


## Locale-invariant deduped picker keyed purely by structural `(pool_tag, orig_idx)` integer index
## with sliding-window recency avoidance so EN and VI always pick the exact same clause index while
## preventing opener/body/coda reuse inside a biography, Top-50 headline feed, or watched-cast window.
static func _pick_str_deduped(
	pool: Array,
	eff_eid: String,
	cid: String,
	slot_name: String,
	dedupe_ctx: Dictionary,
	bucket_name: String,
	pool_tag: String,
	max_repeat: int,
	orig_indices: Array[int]
) -> Dictionary:
	if pool.is_empty():
		return {"text": "", "dedupe_key": "", "idx": -1, "orig_idx": -1}
	var key: String = "prose:%s:%s:%s" % [eff_eid, cid, slot_name]
	var base_idx: int = RngUtils.keyed_index(key, pool.size())
	if base_idx < 0 or base_idx >= pool.size():
		base_idx = 0
	if dedupe_ctx.is_empty() or max_repeat <= 0 or pool.size() <= 1:
		var o_i0: int = orig_indices[base_idx] if base_idx < orig_indices.size() else base_idx
		return {
			"text": str(pool[base_idx]).strip_edges(),
			"dedupe_key": "%s:%d" % [pool_tag, o_i0],
			"idx": base_idx,
			"orig_idx": o_i0,
		}
	var counts: Dictionary = dedupe_ctx.get(bucket_name, {}) as Dictionary if dedupe_ctx.get(bucket_name) is Dictionary else {}
	var ring_name: String = (
		"recent_coda_keys" if bucket_name == "coda_counts"
		else ("recent_core_keys" if bucket_name == "core_counts"
		else ("recent_open_keys" if bucket_name == "open_counts"
		else ("recent_cause_keys" if bucket_name == "cause_counts"
		else ("recent_loc_keys" if bucket_name == "loc_rel_counts" else ""))))
	)
	var ring_arr: Array = dedupe_ctx.get(ring_name, []) as Array if (ring_name != "" and dedupe_ctx.get(ring_name) is Array) else []
	var chosen_idx: int = base_idx
	var chosen_key: String = ""
	var chosen_orig_i: int = orig_indices[base_idx] if base_idx < orig_indices.size() else base_idx
	var found_under: bool = false
	var best_min_cnt: int = 999999
	var best_recency_pos: int = 999999
	for offset in pool.size():
		var cand_i: int = (base_idx + offset) % pool.size()
		var orig_i: int = orig_indices[cand_i] if cand_i < orig_indices.size() else cand_i
		var dkey: String = "%s:%d" % [pool_tag, orig_i]
		var used_cnt: int = int(counts.get(dkey, 0))
		var in_recent: bool = (not ring_arr.is_empty()) and ring_arr.has(dkey)
		if used_cnt < max_repeat and not in_recent:
			chosen_idx = cand_i
			chosen_key = dkey
			chosen_orig_i = orig_i
			found_under = true
			break
		var r_pos: int = ring_arr.find(dkey) if in_recent else -1
		if used_cnt < best_min_cnt or (used_cnt == best_min_cnt and r_pos < best_recency_pos):
			best_min_cnt = used_cnt
			best_recency_pos = r_pos
			chosen_idx = cand_i
			chosen_key = dkey
			chosen_orig_i = orig_i
	if not found_under and chosen_key.is_empty():
		chosen_orig_i = orig_indices[chosen_idx] if chosen_idx < orig_indices.size() else chosen_idx
		chosen_key = "%s:%d" % [pool_tag, chosen_orig_i]
	return {
		"text": str(pool[chosen_idx]).strip_edges(),
		"dedupe_key": chosen_key,
		"idx": chosen_idx,
		"orig_idx": chosen_orig_i,
	}


# --- WorldDB Read-Only Resolution Helpers -------------------------------------


static func _resolve_db_person_into(
	db_obj: Object, slots: Dictionary, out_key: String, cand_keys: Array[String]
) -> void:
	var existing_name: String = str(slots.get(out_key + "_name", "")).strip_edges()
	if not existing_name.is_empty() and not _is_raw_id(existing_name):
		slots[out_key] = existing_name
		return
	for k in cand_keys:
		var raw: String = str(slots.get(k, "")).strip_edges()
		if raw.is_empty():
			continue
		if not _is_raw_id(raw) and k != out_key + "_id":
			var probe_v: Variant = db_obj.call(&"peek_record", "people", raw)
			if probe_v is Dictionary and not (probe_v as Dictionary).is_empty():
				var pnm: String = str((probe_v as Dictionary).get("name", "")).strip_edges()
				if not pnm.is_empty():
					slots[out_key] = pnm
					return
			slots[out_key] = raw
			return
		var rec_v: Variant = db_obj.call(&"peek_record", "people", raw)
		if rec_v is Dictionary and not (rec_v as Dictionary).is_empty():
			var nm: String = str((rec_v as Dictionary).get("name", "")).strip_edges()
			if not nm.is_empty():
				slots[out_key] = nm
				return


static func _resolve_db_item_into(
	db_obj: Object, slots: Dictionary, cand_keys: Array[String]
) -> void:
	for k in cand_keys:
		var raw: String = str(slots.get(k, "")).strip_edges()
		if raw.is_empty():
			continue
		var rec_v: Variant = db_obj.call(&"peek_record", "items", raw)
		if rec_v is Dictionary and not (rec_v as Dictionary).is_empty():
			var irec: Dictionary = rec_v as Dictionary
			var nm: String = str(irec.get("name", "")).strip_edges()
			var nk: String = str(irec.get("named", irec.get("named_key", ""))).strip_edges()
			if nk != "" and str(slots.get("named_key", "")).strip_edges() == "":
				slots["named_key"] = nk
			if not slots.has("name_parts") and irec.get("name_parts") is Dictionary:
				slots["name_parts"] = (irec["name_parts"] as Dictionary).duplicate(true)
			if not nm.is_empty():
				slots["item"] = nm
				return
		if not _is_raw_id(raw) and str(slots.get("item", "")).strip_edges() == "":
			slots["item"] = raw
			return


## Frame-only lexical echo detector catching noun/stem echoes inside combinatorial `frame_banks`
## (e.g., `"ridge mist shifted along the ridge"`, `"pine fragrance curled through the pines"`)
## without any false positives on entity proper names (Cycle 6 C6-C).
static func _has_frame_word_echo(frame_str: String) -> bool:
	var s: String = frame_str.strip_edges()
	if s.is_empty():
		return false
	var cleaned: String = (
		s.to_lower()
		.replace(",", " ")
		.replace(".", " ")
		.replace(";", " ")
		.replace(":", " ")
		.replace("—", " ")
		.replace("-", " ")
	)
	var words: PackedStringArray = cleaned.split(" ", false)
	var seen_stems: Dictionary = {}
	for w in words:
		var ws: String = str(w)
		if ws.length() < 4:
			continue
		if ws in [
			"that", "with", "from", "into", "over", "when", "this", "their", "they", "them",
			"were", "have", "been", "will", "would", "could", "after", "before", "under",
			"across", "along", "while", "where", "about", "above", "below", "through", "past",
			"near", "around", "amid", "beside", "behind", "beyond", "between", "outside", "inside",
			"just", "even", "soon", "right", "shortly", "moment", "hour", "turn",
			"trong", "những", "người", "không", "chẳng", "trước", "giữa", "ngay", "đúng", "khi",
			"lúc", "khắp", "quanh", "ngoài", "trên", "dưới", "theo", "từng",
		]:
			continue
		var st: String = _word_echo_stem(ws)
		if st.length() >= 4:
			if seen_stems.has(st):
				return true
			seen_stems[st] = true
	return false


## Detects repeated `"through ... through"` prepositions within the same clause/sentence (ignoring em-dash breaks).
static func _has_double_through(text: String) -> bool:
	if text.is_empty():
		return false
	var low: String = text.to_lower()
	if low.count("through") < 2:
		return false
	for seg in low.replace(";", ".").replace("—", ".").replace("!", ".").replace("?", ".").split(".", false):
		var padded: String = " " + seg.replace(",", " ") + " "
		if padded.count(" through ") >= 2:
			return true
	return false


## Strips bilingual parenthetical glosses (e.g. `" (Lam Ngọc Bội)"`) before echo checking
## so EN & VI never diverge on `echo_try` solely from parenthetical name repetitions.
static func _strip_bilingual_paren(text: String) -> String:
	if not text.contains(" ("):
		return text
	var out: String = text
	var oi: int = out.find(" (")
	while oi >= 0:
		var ci: int = out.find(")", oi + 2)
		if ci < 0:
			break
		out = out.substr(0, oi) + out.substr(ci + 1)
		oi = out.find(" (", oi)
	return out


## Strips Vietnamese-diacritic parentheticals from EN item names (e.g. "Flag of the Ecliptic (Hoàng Đạo Kỳ)").
static func strip_vi_item_paren_en(text: String) -> String:
	if not text.contains(" ("):
		return text
	var re := RegEx.new()
	re.compile(" \\([^)]*[ăâđêôơưĂÂĐÊÔƠƯáàảãạấầẩẫậắằẳẵặéèẻẽẹếềểễệíìỉĩịóòỏõọốồổỗộớờởỡợúùủũụứừửữựýỳỷỹỵÁÀẢÃẠẤẦẨẪẬẮẰẲẴẶÉÈẺẼẸẾỀỂỄỆÍÌỈĨỊÓÒỎÕỌỐỒỔỖỘỚỜỞỠỢÚÙỦŨỤỨỪỬỮỰÝỲỶỸỴ][^)]*\\)")
	return re.sub(text, "", true).strip_edges()


## Detects EN/VI micro-grammar defects (`along...along`, `responding...responding`,
## `Hardly had...` without `when`, `for their own`, missing `the` before `Ruined Abode`).
static func _has_doubled_preposition_or_verb(text: String) -> bool:
	if text.is_empty():
		return false
	var low: String = text.to_lower()
	if low.contains("for their own"):
		return true
	if low.contains("hardly had ") and not low.contains(" when "):
		return true
	if low.contains("of ruined abode"):
		return true
	for seg in low.replace(";", ".").replace("!", ".").replace("?", ".").split(".", false):
		var padded: String = " " + seg.replace(",", " ").replace("—", " ") + " "
		if padded.count(" along ") >= 2:
			return true
		if padded.count(" responding ") >= 2:
			return true
		if padded.count(" ứng biến ") >= 2:
			return true
	return false


## Detects chained em-dash participial tails such as `"— balancing ambition ..., raising the price ..."`,
## adverb+`-ing` pairs, `"; -ing"` joins, or double `" — "` inside one sentence.
static func _has_chained_dash_participles(text: String) -> bool:
	if text.is_empty():
		return false
	if text.count(" — ") >= 2:
		return true
	var low: String = text.to_lower()
	if low.contains("; "):
		var semi_parts: PackedStringArray = low.split("; ", false)
		for spi in range(1, semi_parts.size()):
			var sw: PackedStringArray = str(semi_parts[spi]).strip_edges().split(" ", false)
			if not sw.is_empty():
				var s0: String = str(sw[0])
				if s0.length() >= 4 and s0.ends_with("ing"):
					return true
				if sw.size() >= 2 and s0.ends_with("ly") and str(sw[1]).length() >= 4 and str(sw[1]).ends_with("ing"):
					return true
				if s0 in ["guided", "backed", "driven", "held", "anchored", "spurred", "drawn", "forced", "pressed", "bound", "with", "without", "before", "while", "after", "through", "in", "for", "to", "until", "tending", "marking", "leaving", "drawing"]:
					return true
	if not text.contains("—") or not text.contains(","):
		return false
	var dash_pos: int = text.find(" — ")
	while dash_pos >= 0:
		var tail: String = text.substr(dash_pos + 3).strip_edges().to_lower()
		var end_i: int = tail.find(".")
		if end_i >= 0:
			tail = tail.substr(0, end_i)
		var comma_i: int = tail.find(", ")
		if comma_i > 0:
			var left_words: PackedStringArray = tail.substr(0, comma_i).strip_edges().split(" ", false)
			var right_words: PackedStringArray = tail.substr(comma_i + 2).strip_edges().split(" ", false)
			if not left_words.is_empty() and not right_words.is_empty():
				var lw_head: String = str(left_words[0])
				if lw_head.ends_with("ly") and left_words.size() >= 2:
					lw_head = str(left_words[1])
				var rw_head: String = str(right_words[0])
				if rw_head.ends_with("ly") and right_words.size() >= 2:
					rw_head = str(right_words[1])
				if lw_head.length() >= 4 and lw_head.ends_with("ing") and rw_head.length() >= 4 and rw_head.ends_with("ing"):
					return true
		dash_pos = text.find(" — ", dash_pos + 3)
	return false


## Detects stacked `"as ... as ..."` / `"while ... while ..."` subordinating conjunctions and
## dangling conjunction+participle/preposition joins such as `"while vowing ..."` or `"as after ..."`
## (Cycle 6 C6-C). Evaluated symmetrically across EN and peer locale so EN<->VI index parity holds.
static func _has_stacked_conjunction_or_dangling_opener(
	rendered_text: String, frame_str: String, core_tpl: String, grammar_tpl: String
) -> bool:
	var g_uses_frame: bool = grammar_tpl.contains("{frame}")
	if g_uses_frame and not frame_str.is_empty() and not core_tpl.is_empty():
		var f_low: String = frame_str.strip_edges().to_lower()
		var ends_conj: String = ""
		if f_low.ends_with(" as"):
			ends_conj = "as"
		elif f_low.ends_with(" while"):
			ends_conj = "while"
		elif f_low.ends_with(" when"):
			ends_conj = "when"
		if ends_conj != "":
			var c_low: String = core_tpl.strip_edges().to_lower()
			var c_words: PackedStringArray = c_low.replace(",", " ").split(" ", false)
			if not c_words.is_empty():
				var fw: String = str(c_words[0])
				if fw in [
					"after", "before", "with", "amid", "under", "beneath", "within", "without",
					"during", "through", "following", "despite", "while", "as", "when", "once",
					"until", "in", "on", "at", "by", "from", "behind", "beside", "beyond",
					"vowing", "refusing", "claiming", "stepping", "turning", "emerging", "citing",
					"proclaiming", "contesting", "seeking", "honoring", "bearing", "sweeping",
				]:
					return true
				if fw.ends_with("ing") and c_low.substr(0, mini(72, c_low.length())).contains(","):
					return true
			if ends_conj == "while" and c_low.contains(" while "):
				return true
			if ends_conj == "as" and _count_subordinating_as(c_low) >= 1:
				return true

	if rendered_text.is_empty():
		return false
	var low: String = (
		rendered_text.to_lower()
		.replace(",", " , ")
		.replace(";", " ; ")
		.replace(":", " : ")
		.replace("—", " — ")
		.replace(".", " . ")
	)
	var toks: PackedStringArray = low.split(" ", false)
	var while_cnt: int = 0
	for tok in toks:
		if str(tok) == "while":
			while_cnt += 1
			if while_cnt >= 2:
				return true
	if _count_subordinating_as(rendered_text.to_lower()) >= 2:
		return true
	return false


static func _count_subordinating_as(low_text: String) -> int:
	var padded: String = " " + (
		low_text
		.replace(",", " , ")
		.replace(";", " ; ")
		.replace(":", " : ")
		.replace("—", " — ")
		.replace(".", " . ")
	) + " "
	var toks: PackedStringArray = padded.split(" ", false)
	var cnt: int = 0
	for i in toks.size():
		if str(toks[i]) != "as":
			continue
		var prev_w: String = str(toks[i - 1]) if i > 0 else ""
		var next_w: String = str(toks[i + 1]) if i + 1 < toks.size() else ""
		var next2: String = str(toks[i + 2]) if i + 2 < toks.size() else ""
		# Exclude non-subordinating / predicative / idiomatic "as" (e.g. "as Sect Head", "as a ruin", "as one", "known as").
		if prev_w in ["known", "marked", "crowned", "served", "regarded", "treated", "confirmed", "ratified", "proclaimed", "elevated", "ascended", "rose", "stepped", "recognized", "acknowledged", "named", "hailed", "chosen", "installed", "such", "well", "far", "long", "much", "soon", "same"]:
			continue
		if next_w in ["a", "an", "one", "well", "if", "though", "sect", "new", "their", "his", "her", "its", "the"]:
			# Distinguish "as the new Sect Head" / "as the rightful" vs temporal "as the era..." / "as the bells..."
			if next_w == "the":
				if next2 in ["new", "rightful", "sole", "undisputed", "supreme", "confirmed", "first", "last", "next", "acting", "paramount"]:
					continue
			else:
				continue
		cnt += 1
	return cnt


## Pure static word-echo detector: catches lexical echoes like `"Echoing chimes echoed"` or
## `"Whispering winds whispered"` within a short word window (`<= 4` words apart), repeated
## 3-word phrases anywhere in the sentence, and repeated sky/peak atmospheric wrappers
## (`"beneath ... skies ... beneath ... skies"`, `"bầu trời ... bầu trời"`, etc.).
static func has_word_echo(text: String) -> bool:
	if text.is_empty():
		return false
	var cleaned: String = (
		text.to_lower()
		.replace(",", " ")
		.replace(".", " ")
		.replace(";", " ")
		.replace(":", " ")
		.replace("—", " ")
		.replace("!", " ")
		.replace("?", " ")
	)
	var sky_hits_en: int = cleaned.count("skies") + cleaned.count(" sky ")
	if cleaned.begins_with("sky ") or cleaned.ends_with(" sky"):
		sky_hits_en += 1
	if sky_hits_en >= 2:
		return true
	var sky_hits_vi: int = cleaned.count("bầu trời") + cleaned.count("vòm trời")
	if sky_hits_vi >= 2:
		return true
	if cleaned.count("holy peak") >= 2 or cleaned.count("thánh phong") >= 2 or cleaned.count("thánh sơn") >= 2:
		return true
	var words: PackedStringArray = cleaned.split(" ", false)
	var n_words: int = words.size()
	if n_words >= 6:
		var seen_tri: Dictionary = {}
		for ti in range(0, n_words - 2):
			var tri: String = "%s %s %s" % [words[ti], words[ti + 1], words[ti + 2]]
			if seen_tri.has(tri):
				return true
			seen_tri[tri] = true
		var last_beneath: int = -99
		for bi in n_words:
			if words[bi] == "beneath":
				if bi - last_beneath <= 10:
					return true
				last_beneath = bi
	var stems: Array[String] = []
	for w in words:
		var ws: String = str(w)
		if ws.length() < 4:
			stems.append("")
			continue
		if ws in [
			"that", "with", "from", "into", "over", "when", "this", "their", "they", "them",
			"were", "have", "been", "will", "would", "could", "after", "before", "under",
			"across", "along", "while", "where", "about", "above", "below", "through", "past",
			"near", "around", "amid", "beside", "behind", "beyond", "between", "outside", "inside",
			"within", "without", "toward", "against", "during", "until", "once",
			"trong", "những", "người", "không", "chẳng", "trước", "giữa", "ngay", "đúng",
			"khắp", "quanh", "ngoài", "trên", "dưới", "theo", "từng",
		]:
			stems.append("")
			continue
		stems.append(_word_echo_stem(ws))
	var unfrg_cnt: int = 0
	var scar_cnt: int = 0
	for i in stems.size():
		var si: String = stems[i]
		if si == "":
			continue
		if si == "unfrg":
			unfrg_cnt += 1
			if unfrg_cnt >= 2:
				return true
		elif si == "scar":
			scar_cnt += 1
			if scar_cnt >= 2:
				return true
		for j in range(i + 1, mini(stems.size(), i + 7)):
			if stems[j] == si:
				return true
	return false


static func _word_echo_stem(w: String) -> String:
	var s: String = w
	if s.begins_with("unforgiv"):
		return "unfrg"
	if s == "scar" or s == "scars" or s == "scarred" or s == "scarring":
		return "scar"
	if s.begins_with("solitar") or s.begins_with("solitud"):
		return "solit"
	if s.begins_with("silent") or s.begins_with("silenc"):
		return "silen"
	if s.begins_with("quiet"):
		return "quiet"
	if s.begins_with("shadow"):
		return "shado"
	if s == "mist" or s == "mists" or s == "misty":
		return "mist"
	if s == "ridge" or s == "ridged" or s == "ridges":
		return "ridg"
	if s == "crag" or s == "crags" or s == "craggy":
		return "crag"
	for suf in ["ing", "ed", "es", "er", "ly"]:
		if s.length() >= suf.length() + 4 and s.ends_with(suf):
			s = s.substr(0, s.length() - suf.length())
			break
	if s.length() >= 5 and s.ends_with("s") and not s.ends_with("ss"):
		s = s.substr(0, s.length() - 1)
	return s.substr(0, mini(5, s.length()))


static func _resolve_db_record_into(
	db_obj: Object, table: String, slots: Dictionary, out_key: String, cand_keys: Array[String]
) -> void:
	var existing_name: String = str(slots.get(out_key + "_name", "")).strip_edges()
	if not existing_name.is_empty() and not _is_raw_id(existing_name):
		slots[out_key] = existing_name
		return
	for k in cand_keys:
		var raw: String = str(slots.get(k, "")).strip_edges()
		if raw.is_empty():
			continue
		var rec_v: Variant = db_obj.call(&"peek_record", table, raw)
		if rec_v is Dictionary and not (rec_v as Dictionary).is_empty():
			var nm: String = str((rec_v as Dictionary).get("name", "")).strip_edges()
			if not nm.is_empty():
				slots[out_key] = nm
				return
		if not _is_raw_id(raw):
			slots[out_key] = raw
			return


# --- Text Substitution, Normalization & Hygiene -------------------------------


static func _substitute_once(template: String, params: Dictionary) -> String:
	if template.is_empty() or not template.contains("{") or params.is_empty():
		return template
	var parts := PackedStringArray()
	var n: int = template.length()
	var i: int = 0
	var seg_start: int = 0
	while i < n:
		var open_idx: int = template.find("{", i)
		if open_idx < 0:
			break
		var close_idx: int = template.find("}", open_idx + 1)
		if close_idx < 0:
			break
		var tok: String = template.substr(open_idx + 1, close_idx - open_idx - 1)
		if _is_token_ident(tok) and params.has(tok):
			if open_idx > seg_start:
				parts.append(template.substr(seg_start, open_idx - seg_start))
			parts.append(str(params[tok]))
			seg_start = close_idx + 1
			i = close_idx + 1
		else:
			i = open_idx + 1
	if seg_start < n:
		parts.append(template.substr(seg_start))
	return "".join(parts)


static func _is_token_ident(s: String) -> bool:
	if s.is_empty():
		return false
	for idx in s.length():
		var code: int = s.unicode_at(idx)
		var is_alnum: bool = (
			(code >= 48 and code <= 57)
			or (code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or code == 95
		)
		if not is_alnum:
			return false
	return true


static func _sanitize_prose(text: String, is_pseudo: bool = false) -> String:
	var s: String = text
	# Strip any accidental remaining {token} placeholders so none can ever leak to UI.
	while s.contains("{"):
		var oi: int = s.find("{")
		var ci: int = s.find("}", oi + 1)
		if ci < 0:
			s = s.substr(0, oi) + s.substr(oi + 1)
			break
		s = s.substr(0, oi) + s.substr(ci + 1)

	# Collapse repeated whitespace.
	s = s.replace("\t", " ").replace("\r", " ").replace("\n", " ")
	while s.contains("  "):
		s = s.replace("  ", " ")
	s = s.strip_edges()

	# Fix punctuation spacing and dangling separators.
	for pair in [
		[" ,", ","],
		[" .", "."],
		[" ;", ";"],
		[" :", ":"],
		[" !", "!"],
		[" ?", "?"],
		[" )", ")"],
		["( ", "("],
		["()", ""],
		[", ,", ","],
		[",,", ","],
		["; ;", ";"],
		[";;", ";"],
		[",.", "."],
		[";.", "."],
		[":.", "."],
		["— .", "."],
		["—.", "."],
		["—,", ","],
		[", —", " —"],
		["..", "."],
	]:
		var a: String = str(pair[0])
		var b: String = str(pair[1])
		while s.contains(a):
			s = s.replace(a, b)

	while s.contains("  "):
		s = s.replace("  ", " ")
	s = s.strip_edges()

	# Trim leading stray punctuation.
	var changed: bool = true
	while changed and not s.is_empty():
		changed = false
		for pref in [", ", "; ", ": ", "— ", "- ", ",", ";", ":"]:
			if s.begins_with(pref):
				s = s.substr(pref.length()).strip_edges()
				changed = true
				break

	if s.is_empty():
		return ""

	if not is_pseudo:
		for fix_pair in [
			["of Ruined Abode", "of the Ruined Abode"],
			["at Ruined Abode", "at the Ruined Abode"],
			["near Ruined Abode", "near the Ruined Abode"],
			["within Ruined Abode", "within the Ruined Abode"],
			["outside Ruined Abode", "outside the Ruined Abode"],
			["in Ruined Abode", "in the Ruined Abode"],
			["beside Ruined Abode", "beside the Ruined Abode"],
			["for their own", "as their own"],
		]:
			if s.contains(str(fix_pair[0])):
				s = s.replace(str(fix_pair[0]), str(fix_pair[1]))
		s = _capitalize_first(s)
		var last_ch: String = s.substr(s.length() - 1, 1)
		if not (last_ch in [".", "!", "?"]):
			s += "."
	return s


static func _capitalize_first(s: String) -> String:
	if s.is_empty():
		return ""
	return s.substr(0, 1).to_upper() + s.substr(1)


static func _lowercase_first(s: String) -> String:
	if s.is_empty():
		return ""
	return s.substr(0, 1).to_lower() + s.substr(1)


static func _normalize_realm_id(raw_v: Variant) -> String:
	if raw_v == null:
		return ""
	if raw_v is int or raw_v is float:
		var idx: int = clampi(int(raw_v), 0, _REALM_ID_BY_INDEX.size() - 1)
		return _REALM_ID_BY_INDEX[idx]
	var s: String = str(raw_v).strip_edges().to_lower()
	if s.is_empty():
		return ""
	if s.is_valid_int():
		var idx2: int = clampi(int(s), 0, _REALM_ID_BY_INDEX.size() - 1)
		return _REALM_ID_BY_INDEX[idx2]
	if s in _REALM_ID_BY_INDEX:
		return s
	return ""


static func _normalize_stage(raw_v: Variant) -> int:
	if raw_v is int or raw_v is float:
		return clampi(int(raw_v), 1, 4)
	var s: String = str(raw_v).strip_edges().to_lower()
	if s.begins_with("s") and s.substr(1).is_valid_int():
		return clampi(int(s.substr(1)), 1, 4)
	if s.is_valid_int():
		return clampi(int(s), 1, 4)
	return 1


static func _clean_display_name(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s.is_empty() or _is_raw_id(s):
		return ""
	return s


static func _is_raw_id(s: String) -> bool:
	if s.is_empty():
		return false
	if s.contains(" "):
		return false
	var low: String = s.to_lower()
	for pref in _RAW_ID_PREFIXES:
		if low.begins_with(pref):
			return true
	# Reject compact single-letter WorldDB IDs: p123, s01, s_01, l42, i7, e99, r3, t5.
	if s.length() >= 2:
		var head: String = s.substr(0, 1)
		if head in ["p", "s", "l", "i", "e", "r", "t", "m"]:
			var tail: String = s.substr(1)
			if tail.is_valid_int():
				return true
			if tail.begins_with("_") and tail.length() >= 2 and tail.substr(1).is_valid_int():
				return true
	# Reject bare lowercase element slugs when mistakenly placed in display slots.
	if s == low and _ELEMENT_IDS.has(low):
		return true
	return false


static func _is_snake_slug(s: String) -> bool:
	return not s.is_empty() and s.contains("_") and not s.contains(" ") and s == s.to_lower()


static func _first_nonempty(d: Dictionary, keys: Array[String]) -> String:
	for k in keys:
		if d.has(k):
			var v: String = str(d.get(k, "")).strip_edges()
			if not v.is_empty():
				return v
	return ""


static func _has_any_nonempty(d: Dictionary, keys: Array[String]) -> bool:
	return not _first_nonempty(d, keys).is_empty()


static func _slots_signature(slots: Dictionary) -> String:
	var ks: Array = slots.keys()
	ks.sort()
	var parts := PackedStringArray()
	for k in ks:
		parts.append("%s=%s" % [str(k), str(slots[k])])
	return "|".join(parts)


static func _dict(v: Variant) -> Dictionary:
	return v as Dictionary if v is Dictionary else {}


static func _arr(v: Variant) -> Array:
	return v as Array if v is Array else []
