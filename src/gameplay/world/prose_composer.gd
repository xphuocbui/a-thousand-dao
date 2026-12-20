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
]

const _CANON_ART_CORES := [
	"lotus", "dragon", "phoenix", "crane", "tiger", "river", "mountain", "gale",
	"moon", "sun", "pine", "plum", "willow", "wave", "peak", "spirit",
]

const _CANON_ART_SUFFIXES := [
	"sword scripture", "palm canon", "breath sutra", "dao mantra",
	"soul method", "fist manual", "sabre form", "mind codex",
	"step art", "seal verse", "finger technique", "qi treatise",
]

const _CANON_RELIC_PREFIXES := [
	"crimson", "azure", "starlight", "void", "frost", "thunder", "gilded", "moonlit",
	"obsidian", "spirit", "cloud", "celestial", "verdant", "dusk", "dawn", "ancient",
]

const _CANON_RELIC_CORES := [
	"jade", "lotus", "phoenix", "dragon", "bronze", "crystal", "amber", "cinnabar",
	"silver", "coral", "crane", "tortoise", "bamboo", "pearl", "inkstone", "silk",
]

const _CANON_RELIC_SUFFIXES := [
	"mirror", "bell", "cauldron", "seal", "blade", "sword",
	"pagoda", "banner", "orb", "flute", "brush", "lamp",
]

const _SETBACK_OUTCOMES := {
	"repelled": true,
	"scarred": true,
	"sought_protege": true,
	"setback": true,
	"fail": true,
	"failed": true,
	"loss": true,
}

const _MACRO_COMP_IDS := {
	"dynamic_era_shift": true,
	"ruin_formed": true,
	"great_power_shift": true,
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
static func compose(loc, comp_id: String, slots: Dictionary, event_id: String) -> String:
	return compose_for_locale(loc, comp_id, slots, event_id, "")


## Pure read-time event wrapper: extracts `ev["data"]["prose"]`, resolves entity IDs
## (`actor_id`, `target_id`, `place_id`, `sect_id`, `other_sect_id`, `relic_id`/`item_id`)
## via read-only `db.peek_record(...)` lookups, and delegates to [method compose_for_locale].
## Never mutates [param ev] or [param db].
static func compose_event(loc, ev: Dictionary, db = null, locale_override: String = "") -> String:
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
	return compose_for_locale(loc, comp_id, slots, eid, locale_override)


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
	var tokens: Dictionary = _build_resolved_tokens(loc_obj, records, defaults, slots, eff_locale_override)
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

	if not _has_any_nonempty(slots, ["sect_name", "sect", "sect_id"]):
		var ev_sid: String = str(ev_data.get("sect_id", "")).strip_edges()
		if ev_sid != "":
			slots["sect_id"] = ev_sid

	# Carry event-level outcome / name_parts / lineage_parts / fallback_reason if omitted in slots.
	if not _has_any_nonempty(slots, ["outcome", "result"]):
		var ev_oc: String = str(ev_data.get("outcome", ev_data.get("fallback_reason", ""))).strip_edges()
		if ev_oc != "":
			slots["outcome"] = ev_oc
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
		_resolve_db_record_into(db_obj, "sects", slots, "sect", ["sect_id", "sect"])
		_resolve_db_record_into(db_obj, "sects", slots, "other_sect", ["other_sect_id", "other_sect"])
		_resolve_db_record_into(db_obj, "items", slots, "item", ["relic_id", "item_id", "item"])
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
	loc, comp_id: String, slots: Dictionary, event_id: String, locale_override: String = ""
) -> String:
	var cid: String = comp_id.strip_edges().to_lower()
	if cid.is_empty():
		return ""
	var loc_obj: Object = _resolve_loc_provider(loc)
	var eff_locale_override: String = locale_override.strip_edges()
	var doc: Dictionary = _load_bank_doc(loc_obj, eff_locale_override)
	var records: Dictionary = doc.get("records", {}) as Dictionary if doc.get("records") is Dictionary else {}
	if records.is_empty():
		return ""

	var is_pseudo: bool = _is_pseudo_active(loc_obj, eff_locale_override)
	var eff_eid: String = event_id.strip_edges()
	if eff_eid.is_empty():
		eff_eid = "anon:" + cid + ":" + _slots_signature(slots)

	var defaults: Dictionary = _dict(records.get("defaults"))
	var tokens: Dictionary = _build_resolved_tokens(loc_obj, records, defaults, slots, eff_locale_override)
	var cat: String = _theme_category(cid, tokens)

	# Dimension 3: Action Core (picked first so grammar knows whether {place}/{sect} are already embedded).
	var core_tpl: String = _select_core(records, cid, tokens, eff_eid)
	if core_tpl.is_empty():
		return ""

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
	var open_cat: String = "general" if cat == "setback" else cat
	var open_pool: Array = _merged_pools(_dict(records.get("openings")), open_cat, "general")
	var open_str: String = _pick_str(open_pool, eff_eid, cid, "open")
	var open_low: String = _lowercase_first(open_str)
	var frame_str: String = _build_frame_lead(records, eff_eid, cid)
	if frame_str.is_empty() and not open_str.is_empty():
		frame_str = open_str + ", "

	# Dimension 2: Motive / Trait / Realm / Memory inflection clause.
	var inflect_pool: Array = _build_inflection_pool(records, tokens)
	var inflect_str: String = _pick_str(inflect_pool, eff_eid, cid, "inflect")
	var inflect_cap: String = _capitalize_first(inflect_str)

	# Dimension 4: Strictly non-locational Resonance / Aftermath coda + lead-in coda.
	# Setbacks use dedicated setback codas (never triumphant craft/sect codas!).
	var coda_pool: Array = (
		_arr(_dict(records.get("codas")).get("setback"))
		if cat == "setback" and not _arr(_dict(records.get("codas")).get("setback")).is_empty()
		else _merged_pools(_dict(records.get("codas")), cat, "general")
	)
	var coda_str: String = _pick_str(coda_pool, eff_eid, cid, "coda")
	var coda_lead_pool: Array = (
		_arr(_dict(records.get("coda_leads")).get("setback"))
		if cat == "setback" and not _arr(_dict(records.get("coda_leads")).get("setback")).is_empty()
		else _merged_pools(_dict(records.get("coda_leads")), cat, "general")
	)
	var coda_lead_str: String = _pick_str(coda_lead_pool, eff_eid, cid, "coda_lead")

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
			elif RngUtils.keyed_index("prose:%s:%s:loc_or_sect" % [eff_eid, cid], 2) == 0:
				use_place_wrap = true
			else:
				use_sect_wrap = true
		elif has_p:
			use_place_wrap = true
		elif has_s:
			use_sect_wrap = true

	var loc_phrases: Dictionary = _dict(records.get("loc_phrases"))
	var sect_phrases: Dictionary = _dict(records.get("sect_phrases"))
	var loc_inline: String = _pick_str(_arr(loc_phrases.get("inline")), eff_eid, cid, "loc_in") if use_place_wrap else ""
	var loc_lead: String = _pick_str(_arr(loc_phrases.get("lead")), eff_eid, cid, "loc_ld") if use_place_wrap else ""
	var sect_inline: String = _pick_str(_arr(sect_phrases.get("inline")), eff_eid, cid, "sec_in") if use_sect_wrap else ""
	var sect_lead: String = _pick_str(_arr(sect_phrases.get("lead")), eff_eid, cid, "sec_ld") if use_sect_wrap else ""

	# Select sentence grammar strictly matching the active wrap (0 or 1 location/sect, NEVER 2).
	var grammars: Dictionary = _dict(records.get("grammars"))
	var is_macro: bool = _MACRO_COMP_IDS.has(cid)
	var g_pool: Array = []
	if use_place_wrap and not _arr(grammars.get("with_place")).is_empty():
		g_pool = _arr(grammars.get("with_place"))
	elif use_sect_wrap and not _arr(grammars.get("with_sect")).is_empty():
		g_pool = _arr(grammars.get("with_sect"))
	elif is_macro and not _arr(grammars.get("macro")).is_empty():
		g_pool = _arr(grammars.get("macro"))
	else:
		g_pool = _arr(grammars.get("base"))
	var grammar_tpl: String = _pick_str(g_pool, eff_eid, cid, "grammar")
	if grammar_tpl.is_empty():
		grammar_tpl = "{open}, {core}, {inflect}; {coda}."

	# Step A: Expand structural clause slots while preserving dynamic entity tokens.
	var clause_subs: Dictionary = {
		"frame": frame_str,
		"open": open_str,
		"open_low": open_low,
		"core": core_tpl,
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
	return _sanitize_prose(rendered, is_pseudo)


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
		var path: String = OVERLAY_ROOT.path_join(code).path_join(OVERLAY_DOMAIN + ".json")
		if FileAccess.file_exists(path):
			var raw: String = FileAccess.get_file_as_string(path)
			var parsed: Variant = JSON.parse_string(raw)
			if parsed is Dictionary and (parsed as Dictionary).get("records") is Dictionary:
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
	loc_obj: Object, records: Dictionary, defaults: Dictionary, slots: Dictionary, locale_override: String
) -> Dictionary:
	var actor: String = _clean_display_name(
		_first_nonempty(slots, ["actor_name", "actor", "lead_a_name", "lead_a", "founder_name", "founder", "survivor_name", "survivor", "winner_name", "winner", "a_name", "a"])
	)
	if actor.is_empty():
		actor = str(defaults.get("unknown_actor", "a wandering cultivator"))

	var target: String = _clean_display_name(
		_first_nonempty(slots, ["target_name", "target", "other_name", "other", "partner_name", "partner", "lead_b_name", "lead_b", "foil_name", "foil", "fallen_name", "fallen", "loser_name", "loser", "protege_name", "protege", "b_name", "b"])
	)

	var place: String = _clean_display_name(
		_first_nonempty(slots, ["place_name", "place", "place_id"])
	)

	var sect: String = _clean_display_name(
		_first_nonempty(slots, ["sect_name", "sect", "sect_id"])
	)

	var other_sect: String = _clean_display_name(
		_first_nonempty(slots, ["other_sect_name", "other_sect", "other_sect_id"])
	)

	# Localized forged art/relic name resolution (`name_parts`) takes top priority over raw strings (P1-4).
	var item: String = ""
	var np_v: Variant = slots.get("name_parts", null)
	if np_v is Dictionary and not (np_v as Dictionary).is_empty():
		item = _resolve_name_parts(records, np_v as Dictionary)
	if item.is_empty():
		item = _clean_display_name(
			_first_nonempty(slots, ["item_name", "art_name", "relic_name", "item", "created_name", "relic_id", "item_id"])
		)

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

	# Realm normalization & localization.
	var realm_id: String = _normalize_realm_id(slots.get("realm", slots.get("realm_index", null)))
	var realm_label: String = ""
	if not realm_id.is_empty():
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
	if title_val.is_empty() and not family_label.is_empty():
		title_val = family_label

	# Beat / stage normalization (1..4).
	var stage_num: int = _normalize_stage(slots.get("beat", slots.get("stage", 1)))
	var motive_id: String = str(slots.get("motive", "")).strip_edges().to_lower()
	var mem_kind: String = str(slots.get("mem_kind", "")).strip_edges().to_lower()
	var kind: String = str(
		slots.get("kind", slots.get("reason", slots.get("lineage_kind", slots.get("shift_kind", slots.get("ruin_kind", "")))))
	).strip_edges().to_lower()
	var reason: String = str(slots.get("reason", slots.get("fallback_reason", ""))).strip_edges().to_lower()
	var outcome: String = str(slots.get("outcome", slots.get("result", ""))).strip_edges().to_lower()
	var lethal_b: bool = bool(slots.get("lethal", false))
	var upset_b: bool = bool(slots.get("upset", false))
	var tie_kind: String = str(slots.get("tie_kind", "")).strip_edges().to_lower()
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
		"tie_kind": tie_kind,
		"name_part_kind": name_part_kind,
	}


static func _theme_category(cid: String, tokens: Dictionary) -> String:
	match cid:
		"arc_stage":
			var fam: String = str(tokens["family_id"])
			if fam in ["blood_vendetta", "mentor_betrayal", "prodigy_rivalry"]:
				return "martial"
			if fam == "forbidden_bond":
				return "bond"
			if fam in ["relic_scramble", "hermit_inheritance"]:
				return "craft"
			if fam in ["sect_schism", "fallen_sect_revival"]:
				return "sect"
			return "general"
		"arc_fallback":
			return "general"
		"milestone_intent":
			var mk: String = str(tokens["kind"])
			if mk in ["forge_signature_art_or_relic", "seclusion_trial"]:
				return "craft"
			if mk == "take_protege":
				return "bond"
			if mk in ["usurp_elder_seat", "found_branch_clan"]:
				return "sect"
			if mk == "ruin_pilgrimage":
				return "ruin"
			return "general"
		"milestone_outcome":
			var oc: String = str(tokens["outcome"])
			if _SETBACK_OUTCOMES.has(oc):
				return "setback"
			if oc in ["forged_art", "forged_relic", "seclusion_insight", "enlightened"]:
				return "craft"
			if oc == "took_protege":
				return "bond"
			if oc in ["usurped_elder", "usurped", "prestige_gain", "founded_clan"]:
				return "sect"
			if oc in ["ruin_pilgrimage", "pilgrimage_insight"]:
				return "ruin"
			var mk2: String = str(tokens["kind"])
			if mk2 in ["forge_signature_art_or_relic", "seclusion_trial"]:
				return "craft"
			if mk2 == "take_protege":
				return "bond"
			if mk2 in ["usurp_elder_seat", "found_branch_clan"]:
				return "sect"
			if mk2 == "ruin_pilgrimage":
				return "ruin"
			return "general"
		"memory_entry":
			var mkind: String = str(tokens["mem_kind"])
			if mkind == "":
				mkind = str(tokens["kind"])
			if mkind == "sought_protege":
				return "setback"
			if mkind in ["betrayal", "duel_win", "duel_loss", "duel_defeat", "tribulation_scar"]:
				return "martial"
			if mkind in ["bond_formed", "dao_lu_bond", "bereavement", "took_protege"]:
				return "bond"
			if mkind in ["forged_art", "forged_relic", "relic_claim", "seclusion_insight", "realm_breakthrough"]:
				return "craft"
			if mkind in ["sect_fall", "founded_clan", "usurped_elder", "prestige_gain"]:
				return "sect"
			if mkind == "ruin_pilgrimage":
				return "ruin"
			return "general"
		"trait_shift":
			return "general"
		"lineage_founded":
			return "sect"
		"coloc_duel", "coloc_betrayal":
			return "martial"
		"coloc_bond":
			return "bond"
		"dynamic_era_shift":
			return "era"
		"great_power_shift":
			return "sect"
		"ruin_formed":
			return "ruin"
		_:
			return "general"


static func _select_core(records: Dictionary, cid: String, tokens: Dictionary, eff_eid: String) -> String:
	var pool: Array = []
	match cid:
		"arc_stage":
			var bank: Dictionary = _dict(records.get("cores_arc_stage"))
			var fam: String = str(tokens["family_id"])
			var stg: int = clampi(int(tokens["stage"]), 1, 4)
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
		"milestone_outcome":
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
			if oc != "" and bank_mo.has(oc):
				pool = _arr(bank_mo.get(oc))
			elif oc in ["setback", "fail", "failed", "loss"]:
				if mk2 == "usurp_elder_seat" and bank_mo.has("repelled"):
					pool = _arr(bank_mo.get("repelled"))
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
				var fkey: String = "forged_relic" if str(tokens["name_part_kind"]) == "relic" else "forged_art"
				pool = _arr(bank_mo.get(fkey)) if bank_mo.has(fkey) else _arr(bank_mo.get("default"))
			elif mk2 == "take_protege" and bank_mo.has("took_protege"):
				pool = _arr(bank_mo.get("took_protege"))
			elif mk2 == "usurp_elder_seat" and bank_mo.has("usurped_elder"):
				pool = _arr(bank_mo.get("usurped_elder"))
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
			pool = _arr(bank_me.get(mkind)) if (mkind != "" and bank_me.has(mkind)) else _arr(bank_me.get("default"))
		"trait_shift":
			var bank_ts: Dictionary = _dict(records.get("cores_trait_shift"))
			if not str(tokens["old_trait"]).is_empty() and bank_ts.has("with_old"):
				pool = _arr(bank_ts.get("with_old"))
			else:
				pool = _arr(bank_ts.get("default"))
		"lineage_founded":
			var bank_lf: Dictionary = _dict(records.get("cores_lineage_founded"))
			var lk: String = str(tokens["kind"])
			pool = _arr(bank_lf.get(lk)) if (lk != "" and bank_lf.has(lk)) else _arr(bank_lf.get("default"))
		"coloc_duel":
			var bank_cd: Dictionary = _dict(records.get("cores_coloc_duel"))
			var oc_d: String = str(tokens["outcome"])
			var dk: String = str(tokens["kind"])
			# Lethal killings MUST ALWAYS resolve to lethal prose (never neutral sparring or upset!).
			if (oc_d == "lethal" or bool(tokens["lethal"])) and bank_cd.has("lethal"):
				pool = _arr(bank_cd.get("lethal"))
			elif (oc_d == "upset" or bool(tokens["upset"])) and bank_cd.has("upset"):
				pool = _arr(bank_cd.get("upset"))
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
		"coloc_bond":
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
			if bk != "" and bank_cb.has(bk):
				pool = _arr(bank_cb.get(bk))
			elif bank_cb.has("friend"):
				pool = _arr(bank_cb.get("friend"))
			else:
				pool = _arr(bank_cb.get("default"))
		"coloc_betrayal":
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
			pool = _arr(bank_gp.get(gk)) if (gk != "" and bank_gp.has(gk)) else _arr(bank_gp.get("default"))
		"ruin_formed":
			var bank_rf: Dictionary = _dict(records.get("cores_ruin_formed"))
			var rfk: String = str(tokens["kind"])
			pool = _arr(bank_rf.get(rfk)) if (rfk != "" and bank_rf.has(rfk)) else _arr(bank_rf.get("default"))
		_:
			# Graceful fallback for any future or unknown comp_id.
			var bank_def: Dictionary = _dict(records.get("cores_arc_fallback"))
			pool = _arr(bank_def.get("default"))

	if pool.is_empty():
		return ""

	# If target is empty, prefer solo templates that don't require {target} whenever available.
	if str(tokens["target"]).is_empty():
		var solo_pool: Array = []
		for item_v in pool:
			var s: String = str(item_v)
			if not s.contains("{target}"):
				solo_pool.append(s)
		if not solo_pool.is_empty():
			pool = solo_pool

	return _pick_str(pool, eff_eid, cid, "core")


static func _build_frame_lead(records: Dictionary, eff_eid: String, cid: String) -> String:
	var banks: Array = _arr(records.get("frame_banks"))
	if banks.is_empty():
		return ""
	var weighted: Array = []
	for bv in banks:
		if not (bv is Dictionary):
			continue
		var bd: Dictionary = bv as Dictionary
		var parts_arr: Array = _arr(bd.get("parts"))
		if parts_arr.is_empty():
			continue
		var w: int = clampi(int(bd.get("weight", 1)), 1, 8)
		for _wi in w:
			weighted.append(bd)
	if weighted.is_empty():
		return ""
	var b_idx: int = RngUtils.keyed_index("prose:%s:%s:fbank" % [eff_eid, cid], weighted.size())
	if b_idx < 0 or b_idx >= weighted.size():
		b_idx = 0
	var chosen: Dictionary = weighted[b_idx] as Dictionary
	var parts_lists: Array = _arr(chosen.get("parts"))
	var words := PackedStringArray()
	for pi in parts_lists.size():
		var opts: Array = _arr(parts_lists[pi])
		if opts.is_empty():
			continue
		var p_idx: int = RngUtils.keyed_index("prose:%s:%s:fp%d" % [eff_eid, cid, pi], opts.size())
		if p_idx < 0 or p_idx >= opts.size():
			p_idx = 0
		var tok: String = str(opts[p_idx]).strip_edges()
		if not tok.is_empty():
			words.append(tok)
	if words.is_empty():
		return ""
	var join_str: String = str(chosen.get("join", " "))
	return " ".join(words) + join_str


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
		var f_parts: PackedStringArray = founder.split(" ", false)
		if not f_parts.is_empty():
			surname = str(f_parts[0])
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


static func _build_inflection_pool(records: Dictionary, tokens: Dictionary) -> Array:
	var pool: Array = []
	var m_bank: Dictionary = _dict(records.get("inflections_motive"))
	var t_bank: Dictionary = _dict(records.get("inflections_trait"))
	var r_bank: Dictionary = _dict(records.get("inflections_realm"))
	var mem_bank: Dictionary = _dict(records.get("inflections_memory"))

	var mid: String = str(tokens["motive_id"])
	if not mid.is_empty() and m_bank.has(mid):
		pool.append_array(_arr(m_bank.get(mid)))

	var tid: String = str(tokens["trait_id"])
	if not tid.is_empty() and t_bank.has(tid):
		pool.append_array(_arr(t_bank.get(tid)))

	var rid: String = str(tokens["realm_id"])
	if not rid.is_empty() and r_bank.has(rid):
		pool.append_array(_arr(r_bank.get(rid)))

	var mk: String = str(tokens["mem_kind"])
	if mk == "duel_defeat" and not mem_bank.has("duel_defeat"):
		mk = "duel_loss"
	elif mk == "dao_lu_bond" and not mem_bank.has("dao_lu_bond"):
		mk = "bond_formed"
	if not mk.is_empty() and mem_bank.has(mk):
		pool.append_array(_arr(mem_bank.get(mk)))

	if pool.size() < 6:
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


static func _pick_str(pool: Array, eff_eid: String, cid: String, slot_name: String) -> String:
	if pool.is_empty():
		return ""
	var key: String = "prose:%s:%s:%s" % [eff_eid, cid, slot_name]
	var idx: int = RngUtils.keyed_index(key, pool.size())
	if idx < 0 or idx >= pool.size():
		idx = 0
	return str(pool[idx]).strip_edges()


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
