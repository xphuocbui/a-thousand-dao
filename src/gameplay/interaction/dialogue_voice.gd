class_name DialogueVoice
extends RefCounted
## Deterministic, non-LLM voice selection and token interpolation for NPC Interaction & Dialogue (#30)
## and Multi-Locale Dialogue Register (#34 Rule 10, Formula F4, AC-L10N-13).
##
## Selects authored lines by [code]verb x result x attitude band x tone x seniority[/code]
## with a 5-step fallback chain ([code]person -> tone:band:seniority -> tone:band -> band -> generic[/code]),
## resolves all 12 [code]address_table[/code] rows across relational ([code]vi[/code], [code]zh_CN[/code],
## [code]zh_TW[/code]) and vocative-separated ([code]en[/code]) modes, capitalizes accented Vietnamese
## vowels at index 0 and after sentence boundaries ([code]". "[/code], [code]"? "[/code], [code]"! "[/code]),
## and interpolates tokens in a single non-recursive pass with zero leftover placeholders and zero
## [code]session.rng[/code] draws (ADR-0002, ADR-0006 — zero [code]Loc[/code] or [code]src/ui/[/code] imports).
##
## Usage:
## [codeblock]
## var reply: Dictionary = DialogueVoice.pick_line(gd, db, npc, player, "greet", "accept", {}, seed_val, season_idx, overlay_doc, locale_opts)
## print(reply.text)
## [/codeblock]

const _EventStore = preload("res://src/gameplay/events/event_store.gd")

## Data file id for interaction tuning knobs (attitude bands).
const INTERACTIONS_FILE := "npc_interactions"
## Data file id for the authored dialogue line library.
const LINES_FILE := "npc_dialogue_lines"
## Default tone when an NPC holds no mapped personality trait.
const DEFAULT_TONE := "courteous"
## Age threshold at which senior speakers use elder self-address (lão phu / lão thân).
const ELDER_AGE_MIN := 60
## Realm index at or above which senior speakers use high-realm self-address (bản tọa).
const HIGH_REALM_INDEX := 3

const _VI_LOW := "aàáảãạăằắẳẵặâầấẩẫậbcdđeèéẻẽẹêềếểễệfghiìíỉĩịjklmnoòóỏõọôồốổỗộơờớởỡợpqrstuùúủũụưừứửữựvwxyỳýỷỹỵz"
const _VI_UP := "AÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬBCDĐEÈÉẺẼẸÊỀẾỂỄỆFGHIÌÍỈĨỊJKLMNOÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢPQRSTUÙÚỦŨỤƯỪỨỬỮỰVWXYỲÝỶỸỴZ"
const _EN_VOCATIVE_DEFAULTS := {
	"hostile_or_haughty": {"vocative": ""},
	"master_to_disciple": {"vocative": "Đồ nhi"},
	"disciple_to_master": {"vocative": "Sư phụ"},
	"dao_lu": {"vocative_m": "My husband", "vocative_f": "My wife", "vocative_same": "Beloved", "vocative": "Beloved"},
	"ket_nghia_senior": {"vocative_m": "Hiền đệ", "vocative_f": "Hiền muội"},
	"ket_nghia_junior": {"vocative_m": "Huynh trưởng", "vocative_f": "Tỷ tỷ"},
	"same_sect_senior": {"vocative_m": "Sư đệ", "vocative_f": "Sư muội"},
	"same_sect_junior": {"vocative_m": "Sư huynh", "vocative_f": "Sư tỷ"},
	"same_sect_peer": {"vocative": "Đồng môn"},
	"senior": {"vocative": "Tiểu hữu"},
	"junior": {"vocative": "Tiền bối"},
	"peer": {"vocative": "Đạo hữu"},
}
const _REL_PLAIN := {
	"hostile_or_haughty": ["ngươi", "ta"],
	"master_to_disciple": ["đồ nhi", "vi sư"],
	"disciple_to_master": ["sư phụ", "đồ nhi"],
	"same_sect_peer": ["đồng môn", "tại hạ"],
	"junior": ["tiền bối", "vãn bối"],
	"peer": ["đạo hữu", "tại hạ"],
}
const _REL_GENDERED := {
	"dao_lu": ["phu quân", "ta"],
	"ket_nghia_senior": ["hiền đệ", "vi huynh"],
	"ket_nghia_junior": ["huynh trưởng", "tiểu đệ"],
	"same_sect_senior": ["sư đệ", "sư huynh"],
	"same_sect_junior": ["sư huynh", "sư đệ"],
}
const _VI_DEFAULT_TOKENS := {
	"history": "lặng lẽ tu hành",
	"place": "nơi này",
	"sect": "tán tu",
	"you": "đạo hữu",
	"self": "tại hạ",
	"vocative": "đạo hữu",
	"npc": "Đối phương",
	"player": "Tu sĩ",
	"realm": "Luyện Khí",
	"rumour": "một vài tin tức gần đây",
	"target": "người ấy",
	"item": "món đồ này",
	"amount": "0",
	"lesson": "một đoạn tâm đắc",
	"spouse": "bạn đời",
	"late_spouse": "cố nhân",
}
const _EN_DEFAULT_TOKENS := {
	"history": "cultivating in quiet seclusion",
	"place": "this place",
	"sect": "a rogue cultivator",
	"you": "you",
	"self": "I",
	"vocative": "Đạo hữu",
	"npc": "The other party",
	"player": "Cultivator",
	"realm": "Qi Refining",
	"rumour": "a few recent rumours",
	"target": "that person",
	"item": "this item",
	"amount": "0",
	"lesson": "a passage of cultivation insight",
	"spouse": "my Dao Companion",
	"late_spouse": "my late companion",
}
const _EN_REALM_FALLBACK := [
	"Qi Refining", "Foundation Establishment", "Core Formation", "Nascent Soul", "Deity Transformation"
]

static var _token_re: RegEx = null
const _WH_CACHE_META := "_dv_wh_name_by_key"
const _SPOUSE_GREET_BANDS := ["warm", "friendly", "neutral"]


## Returns the attitude band name ("hostile", "cold", "neutral", "warm", "friendly", or "close")
## for integer [param attitude] using [code]npc_interactions.json["knobs"]["attitude_bands"][/code].
static func attitude_band(gd: GameData, attitude: int) -> String:
	var bands: Array = (
		Array(Dictionary(gd.file(INTERACTIONS_FILE).get("knobs", {})).get("attitude_bands", []))
		if (gd != null and gd.registry.has_file(INTERACTIONS_FILE))
		else []
	)
	if bands.is_empty():
		bands = [[-100, "hostile"], [-29, "cold"], [-9, "neutral"], [10, "warm"], [30, "friendly"], [60, "close"]]
	var chosen: String = str(bands[0][1])
	for row in bands:
		if row is Array and (row as Array).size() >= 2 and attitude >= int((row as Array)[0]):
			chosen = str((row as Array)[1])
	return chosen


## Returns the speaker's voice tone ("courteous", "blunt", "haughty", "gentle", "sly", "pious", "wild", or "cold")
## from their first held personality trait in catalogue order (GDD Rule 16).
static func tone_of(gd: GameData, npc: Dictionary, raw_lines: Variant = null) -> String:
	var lines_doc: Dictionary = _lines_doc(gd, raw_lines)
	var tone_map: Dictionary = Dictionary(lines_doc.get("tone_by_trait", {}))
	if tone_map.is_empty() and gd != null and gd.registry.has_file(LINES_FILE):
		tone_map = Dictionary(gd.file(LINES_FILE).get("tone_by_trait", {}))
	var held_raw: Array = Array(Dictionary(npc.get("npc_traits", {})).get("personality", []))
	if held_raw.is_empty():
		return DEFAULT_TONE
	var held_set := {}
	for h in held_raw:
		var low: String = str(h).strip_edges().to_lower()
		if low != "":
			held_set[low] = true
	if gd != null and gd.registry.has_file(NpcTraits.FILE):
		for entry in Array(gd.file(NpcTraits.FILE).get("personality", [])):
			if not (entry is Dictionary):
				continue
			var tid: String = str(entry.get("id", "")).to_lower()
			var tname: String = str(entry.get("name", "")).to_lower()
			if ((tid != "" and held_set.has(tid)) or (tname != "" and held_set.has(tname))) and tone_map.has(tid):
				return str(tone_map[tid])
	for h in held_raw:
		var low: String = str(h).strip_edges().to_lower()
		if tone_map.has(low):
			return str(tone_map[low])
	return DEFAULT_TONE


## Returns the speaker's seniority relative to [param player]: "senior", "peer", or "junior".
## Respects master-disciple ties, same-sect rank ladder, and realm gap (GDD Rule 16, AC-NI-24).
static func seniority_of(gd: GameData, db: WorldDB, npc: Dictionary, player: Dictionary) -> String:
	var npc_id: String = str(npc.get("id", ""))
	var player_id: String = str(player.get("id", ""))
	if db != null and npc_id != "" and player_id != "":
		if Ties.master_of(db, player_id) == npc_id:
			return "senior"
		if Ties.master_of(db, npc_id) == player_id:
			return "junior"
	var npc_sect: String = str(npc.get("sect_id", ""))
	if npc_sect != "" and npc_sect == str(player.get("sect_id", "")):
		var ladder: Array = _rank_ladder(gd)
		var nr: int = ladder.find(str(npc.get("sect_rank", "")))
		var pr: int = ladder.find(str(player.get("sect_rank", "")))
		if nr >= 0 and pr >= 0 and nr != pr:
			return "senior" if nr > pr else "junior"
	var delta_r: int = int(npc.get("realm_index", 0)) - int(player.get("realm_index", 0))
	return "senior" if delta_r > 0 else ("junior" if delta_r < 0 else "peer")


## Resolves the canonical 12-row precedence ID (Formula F4, invariant across all locales):
## hostile_or_haughty, master_to_disciple, disciple_to_master, dao_lu, ket_nghia_senior,
## ket_nghia_junior, same_sect_senior, same_sect_junior, same_sect_peer, senior, junior, peer.
static func address_row_id(
	db: WorldDB, npc: Dictionary, player: Dictionary, band: String, tone: String, seniority: String
) -> String:
	if band == "hostile":
		return "hostile_or_haughty"
	var npc_id: String = str(npc.get("id", ""))
	var player_id: String = str(player.get("id", ""))
	if db != null and npc_id != "" and player_id != "":
		if Ties.master_of(db, player_id) == npc_id:
			return "master_to_disciple"
		if Ties.master_of(db, npc_id) == player_id:
			return "disciple_to_master"
		if Ties.has_pin(db, npc_id, player_id, "dao_lu"):
			return "dao_lu"
		if Ties.has_pin(db, npc_id, player_id, "ket_nghia"):
			var elder: bool = (
				seniority == "senior"
				or (seniority == "peer" and float(npc.get("age", 0)) >= float(player.get("age", 0)))
			)
			return "ket_nghia_senior" if elder else "ket_nghia_junior"
	if tone == "haughty" and seniority != "junior" and band != "close":
		return "hostile_or_haughty"
	var npc_sect: String = str(npc.get("sect_id", ""))
	if npc_sect != "" and npc_sect == str(player.get("sect_id", "")):
		return "same_sect_" + seniority
	return seniority if seniority in ["senior", "junior"] else "peer"


## Resolves the speaker's address forms from [code]address_table[/code] using the 12-row precedence
## rule across relational ([code]vi[/code], [code]zh_CN[/code], [code]zh_TW[/code]) and
## vocative-separated ([code]en[/code]) modes (GDD Rule 17, #34 Rule 10 & Formula F4, AC-NI-24, AC-L10N-13).
## Returns [code]{you, self, vocative, vocative_lead, row, address_mode}[/code].
static func address_forms(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	band: String,
	tone: String,
	seniority: String,
	raw_lines: Variant = null,
	locale_opts: Dictionary = {}
) -> Dictionary:
	var lines_doc: Dictionary = _lines_doc(gd, raw_lines)
	var tbl: Dictionary = Dictionary(lines_doc.get("address_table", {}))
	var mode: String = _address_mode(lines_doc, locale_opts)
	var row_id: String = address_row_id(db, npc, player, band, tone, seniority)
	var npc_female: bool = _is_female(npc)
	var player_female: bool = _is_female(player)
	if mode == "vocative_en":
		var entry: Dictionary = Dictionary(tbl.get(row_id, {}))
		var def_entry: Dictionary = Dictionary(_EN_VOCATIVE_DEFAULTS.get(row_id, {"vocative": "Đạo hữu"}))
		var vk: String = ("vocative_f" if player_female else "vocative_m") if _REL_GENDERED.has(row_id) else "vocative"
		if row_id == "dao_lu" and npc_female == player_female:
			vk = "vocative_same"
		var voc: String = str(entry.get(vk, entry.get("vocative", def_entry.get(vk, def_entry.get("vocative", "")))))
		return {
			"you": str(entry.get("you", "you")),
			"self": str(entry.get("self", "I")),
			"vocative": voc,
			"vocative_lead": (voc + ", ") if not voc.is_empty() else "",
			"row": row_id,
			"address_mode": mode
		}
	var pair: Dictionary
	if row_id == "dao_lu":
		var drec: Dictionary = Dictionary(tbl.get("dao_lu", {}))
		var gdef_dl: Array = _REL_GENDERED["dao_lu"]
		pair = _gendered_pair(drec, player_female, npc_female, gdef_dl[0], gdef_dl[1])
		if drec.has("you_m") or drec.has("you_f"):
			if npc_female == player_female and drec.has("you_same"):
				pair["you"] = str(drec["you_same"])
			elif tone in ["courteous", "pious", "cold"]:
				var ck_you: String = "you_f_courteous" if player_female else "you_m_courteous"
				if drec.has(ck_you):
					pair["you"] = str(drec[ck_you])
	elif _REL_GENDERED.has(row_id):
		var gdef: Array = _REL_GENDERED[row_id]
		pair = _gendered_pair(Dictionary(tbl.get(row_id, {})), player_female, npc_female, gdef[0], gdef[1])
	elif row_id == "senior":
		var srec: Dictionary = Dictionary(tbl.get("senior", {}))
		var self_str: String = str(srec.get("self", "ta"))
		var high_r: int = HIGH_REALM_INDEX
		if gd != null and not gd.realms().is_empty():
			var na_idx: int = gd.realm_index("nguyen_anh")
			high_r = na_idx if na_idx >= 0 else maxi(1, gd.realms().size() - 2)
		var v_band: String = str(npc.get("visual_age_band", "")).strip_edges().to_lower()
		if int(npc.get("realm_index", 0)) >= high_r:
			self_str = str(srec.get("self_high", "bản tọa"))
		elif float(npc.get("age", 0)) >= float(ELDER_AGE_MIN) and not (v_band in ["youth", "prime"]):
			self_str = str(srec.get("self_f_old", "lão thân")) if npc_female else str(srec.get("self_m_old", "lão phu"))
		pair = {"you": str(srec.get("you", "tiểu hữu")), "self": self_str}
	else:
		var pkey: String = row_id if _REL_PLAIN.has(row_id) else "peer"
		var pdef: Array = _REL_PLAIN[pkey]
		pair = _plain_pair(tbl.get(pkey, {}), pdef[0], pdef[1])
	var voc_rel: String = str(pair.get("you", ""))
	pair["vocative"] = voc_rel
	pair["vocative_lead"] = (_capitalize_start(voc_rel) + ", ") if not voc_rel.is_empty() else ""
	pair["row"] = row_id
	pair["address_mode"] = mode
	return pair


## Substitutes placeholders from [param subs] into [param template_text] in a single non-recursive pass.
## Accepts keys with or without braces (e.g. "{npc}" or "npc"), collapses empty [code]{vocative_lead}[/code]
## with zero orphan commas, and capitalizes accented Vietnamese/Latin letters at index 0 and after
## sentence boundaries ([code]". "[/code], [code]"? "[/code], [code]"! "[/code], and [code]": \""[/code]).
static func render(template_text: String, subs: Dictionary) -> String:
	if template_text.is_empty():
		return ""
	var norm_subs := {}
	for k in subs.keys():
		var ks: String = str(k)
		var bare: String = (
			ks.substr(1, ks.length() - 2) if (ks.begins_with("{") and ks.ends_with("}") and ks.length() >= 2) else ks
		)
		norm_subs[bare] = str(subs[k])
	var starts_with_addr: bool = (
		template_text.begins_with("{you}")
		or template_text.begins_with("{self}")
		or template_text.begins_with("{vocative}")
		or template_text.begins_with("{vocative_lead}")
	)
	var matches: Array[RegExMatch] = _get_token_re().search_all(template_text)
	var out: String = template_text
	if not matches.is_empty():
		var parts := PackedStringArray()
		var cursor: int = 0
		for m in matches:
			var s_idx: int = m.get_start()
			if s_idx > cursor:
				parts.append(template_text.substr(cursor, s_idx - cursor))
			var tok_name: String = m.get_string(1)
			parts.append(str(norm_subs[tok_name]) if norm_subs.has(tok_name) else m.get_string(0))
			cursor = m.get_end()
		if cursor < template_text.length():
			parts.append(template_text.substr(cursor))
		out = "".join(parts)
	if out.begins_with(", "):
		out = out.substr(2)
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.replace(", .", ".").replace(", ?", "?").replace(", !", "!").replace('", "', '"')
	if starts_with_addr and not out.is_empty():
		out = _capitalize_start(out)
	return _capitalize_sentence_boundaries(out)


## Selects and renders a deterministic authored reply line for [param verb_id] and [param result].
## Uses the 5-step fallback chain: 0=person, 1=tone:band:seniority, 2=tone:band, 3=band, 4=generic.
## Variant index is drawn via [method RngUtils.stable_hash] over [method TextNorm.to_nfc] so reloads
## always show the identical line with 0 [code]session.rng[/code] draws (AC-NI-23, AC-L10N-13).
## [param locale_opts] (optional, pure data/Callables — zero [code]Loc[/code] import):
## - [code]locale[/code]: String (e.g. "vi", "en", "zh_TW")
## - [code]address_mode[/code]: "relational" | "vocative_en"
## - [code]default_tokens[/code]: Dictionary of localized default token values
## - [code]fallback_empty[/code]: String template used when variant array is empty
## - [code]history_resolver[/code]: Callable(event_rec: Dictionary) -> String
## - [code]realm_resolver[/code]: Callable(realm_index: int, stage: int) -> String
## - [code]pre_attitude[/code]: int pre-action attitude (e.g. before repeat-greet gain)
## - [code]pre_band[/code]: String pre-action attitude band override (takes precedence over [code]pre_attitude[/code])
## - [code]pre_bond_row[/code]: String pre-mutation [method address_row_id] for bond proposals (e.g. [code]dao_lu[/code])
## - [code]force_spouse_greet[/code]: bool (optional test hook bypassing the ~35% [code]spouse_slot[/code] roll while keeping band/status gates)
## Returns [code]{text, key, fallback_level, variant, tone, seniority, band, forms, locale}[/code].
static func pick_line(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	verb_id: String,
	result: String,
	subs: Dictionary = {},
	seed_val: int = 0,
	season_idx: int = 0,
	raw_lines: Variant = null,
	locale_opts: Dictionary = {}
) -> Dictionary:
	var lines_doc: Dictionary = _lines_doc(gd, raw_lines)
	var mode: String = _address_mode(lines_doc, locale_opts)
	var locale_code: String = str(
		locale_opts.get("locale", lines_doc.get("locale", "en" if mode == "vocative_en" else "vi"))
	)
	var band: String = attitude_band(gd, int(npc.get("attitude", 0)))
	var pre_band_opt: String = str(locale_opts.get("pre_band", "")).strip_edges()
	if pre_band_opt != "":
		band = pre_band_opt
	elif locale_opts.has("pre_attitude"):
		band = attitude_band(gd, int(locale_opts["pre_attitude"]))
	var tone: String = tone_of(gd, npc, lines_doc)
	var seniority: String = seniority_of(gd, db, npc, player)
	var forms: Dictionary = address_forms(gd, db, npc, player, band, tone, seniority, lines_doc, locale_opts)
	# Pre-bond dao_lu senior softening (accept & dignified close/youthful refuse) — works both pre-pin and after live Ties.add_pinned("dao_lu").
	var effective_bond_row: String = str(locale_opts.get("pre_bond_row", "")).strip_edges()
	if effective_bond_row == "":
		if verb_id == "dao_lu" and str(forms.get("row", "")) == "dao_lu":
			effective_bond_row = _pre_dao_lu_row_id(db, npc, player, band, tone, seniority)
		else:
			effective_bond_row = str(forms.get("row", ""))
	var v_band: String = str(npc.get("visual_age_band", "")).strip_edges().to_lower()
	var soften_senior_dao_lu: bool = (
		verb_id == "dao_lu"
		and effective_bond_row == "senior"
		and (
			result == "accept"
			or (result == "refuse" and (band in ["friendly", "close"] or v_band in ["youth", "prime"]))
		)
	)
	if soften_senior_dao_lu:
		forms = forms.duplicate(false)
		if mode == "vocative_en":
			var p_voc: String = str(Dictionary(lines_doc.get("address_table", {})).get("peer", {}).get("vocative", "Đạo hữu"))
			forms["vocative"] = p_voc
			forms["vocative_lead"] = (p_voc + ", ") if not p_voc.is_empty() else ""
		else:
			var p_rec: Dictionary = Dictionary(lines_doc.get("address_table", {})).get("peer", {})
			var p_you: String = str(p_rec.get("you", "đạo hữu"))
			forms["you"] = p_you
			forms["self"] = "ta"
			forms["vocative"] = p_you
			forms["vocative_lead"] = (_capitalize_start(p_you) + ", ") if not p_you.is_empty() else ""
		forms["senior_softened"] = true
	var variants: Array = []
	var chosen_key: String = ""
	var fallback_level: int = 4
	var cast_key: String = str(npc.get("cast_key", ""))
	var has_person_lines: bool = false
	var spouse_ctx: Dictionary = _spouse_greeting_context(gd, db, npc, player, subs)
	var spouse_mode: String = str(spouse_ctx.get("mode", ""))
	var has_spouse_tok: bool = str(spouse_ctx.get("spouse", "")) != "" or _has_sub(subs, "spouse")
	var has_late_tok: bool = str(spouse_ctx.get("late_spouse", "")) != "" or _has_sub(subs, "late_spouse")
	var allow_spouse_greet: bool = (
		verb_id == "greet" and result == "accept" and (band in _SPOUSE_GREET_BANDS) and spouse_mode != ""
	)
	var who_key_sp: String = str(npc.get("id", cast_key))
	var use_spouse_greet: bool = (
		allow_spouse_greet
		and (
			bool(locale_opts.get("force_spouse_greet", false))
			or (
				RngUtils.keyed_index(
					TextNorm.to_nfc("spouse_slot|%d|%d|%s|%s" % [seed_val, season_idx, who_key_sp, verb_id]), 20
				)
				< 7
			)
		)
	)
	if cast_key != "":
		var p_verb: Dictionary = Dictionary(
			Dictionary(Dictionary(lines_doc.get("person_lines", {})).get(cast_key, {})).get(verb_id, {})
		)
		var sp_ck: String = str(spouse_ctx.get("spouse_cast_key", "")).strip_edges()
		if sp_ck != "" and spouse_mode == "married":
			var pair_key: String = "%s_married:%s" % [result, sp_ck]
			var sp_pair: Array = _filter_spouse_variants(
				p_verb.get(pair_key, []), has_spouse_tok, has_late_tok
			)
			if not sp_pair.is_empty():
				variants = sp_pair
				chosen_key = "person:%s:%s" % [cast_key, pair_key]
				fallback_level = 0
				has_person_lines = true
		if variants.is_empty() and spouse_mode == "widowed" and (verb_id != "greet" or result != "accept"):
			var wid_key: String = "%s_widowed" % result
			var wid_person: Array = _filter_spouse_variants(
				p_verb.get(wid_key, []), has_spouse_tok, has_late_tok
			)
			if not wid_person.is_empty():
				variants = wid_person
				chosen_key = "person:%s:%s" % [cast_key, wid_key]
				fallback_level = 0
				has_person_lines = true
		if variants.is_empty() and use_spouse_greet:
			var sp_person: Array = _filter_spouse_variants(
				p_verb.get("accept_" + spouse_mode, []), has_spouse_tok, has_late_tok
			)
			if not sp_person.is_empty():
				variants = sp_person
				chosen_key = "person:%s:%s" % [cast_key, spouse_mode]
				fallback_level = 0
				has_person_lines = true
		if variants.is_empty():
			var p_res: Array = _filter_spouse_variants(p_verb.get(result, []), has_spouse_tok, has_late_tok)
			if not p_res.is_empty():
				variants = p_res
				chosen_key = "person:%s" % cast_key
				fallback_level = 0
				has_person_lines = true

	# Living-world reactive dialogue (bond_lines & world_flag_lines) when live WorldDB context matches.
	var try_bond: bool = false
	var try_world: bool = false
	if bool(locale_opts.get("reactive_context", true)) and db != null and result == "accept":
		if verb_id == "greet":
			var who_key_r: String = str(npc.get("id", cast_key))
			var allow_reactive: bool = (
				(not has_person_lines)
				or (
					RngUtils.keyed_index(
						TextNorm.to_nfc("react_slot|%d|%d|%s|%s" % [seed_val, season_idx, who_key_r, verb_id]), 2
					)
					== 1
				)
			)
			try_bond = allow_reactive
			try_world = allow_reactive
		elif verb_id == "about" and not has_person_lines:
			try_bond = str(locale_opts.get("target_cast_key", "")).strip_edges() != ""
		elif verb_id == "news":
			if not _has_sub(subs, "rumour"):
				var who_key_n: String = str(npc.get("id", cast_key))
				try_world = (
					(not has_person_lines)
					or (
						RngUtils.keyed_index(
							TextNorm.to_nfc("react_slot|%d|%d|%s|%s" % [seed_val, season_idx, who_key_n, verb_id]), 2
						)
						== 1
					)
				)
	if try_bond:
		var bond_reply: Dictionary = pick_bond_reaction(
			gd, db, npc, player, verb_id, result, subs, seed_val, season_idx, lines_doc, locale_opts
		)
		if not bond_reply.is_empty():
			return bond_reply
	if try_world:
		var world_reply: Dictionary = pick_world_reaction(
			gd, db, npc, player, verb_id, result, subs, seed_val, season_idx, lines_doc, locale_opts
		)
		if not world_reply.is_empty():
			return world_reply
	if variants.is_empty():
		var res_map: Dictionary = Dictionary(Dictionary(lines_doc.get("lines", {})).get(verb_id, {})).get(result, {})
		var cands: Array = []
		if use_spouse_greet:
			cands.append(["%s:%s" % [spouse_mode, tone], 2])
			cands.append([spouse_mode, 3])
		cands.append(["%s:%s:%s" % [tone, band, seniority], 1])
		cands.append(["%s:%s" % [tone, band], 2])
		cands.append([band, 3])
		cands.append(["generic", 4])
		for cand in cands:
			var arr: Array = _filter_spouse_variants(res_map.get(str(cand[0]), []), has_spouse_tok, has_late_tok)
			if not arr.is_empty():
				variants = arr
				chosen_key = str(cand[0])
				fallback_level = int(cand[1])
				break
	var raw_text: String
	var variant_idx: int = 0
	if not variants.is_empty():
		var nfc_key: String = TextNorm.to_nfc(
			"%d|%d|%s|%s|%s|%s" % [seed_val, season_idx, str(npc.get("id", cast_key)), verb_id, result, chosen_key]
		)
		variant_idx = RngUtils.keyed_index(nfc_key, variants.size())
		raw_text = str(variants[variant_idx])
	else:
		chosen_key = "fallback_empty"
		raw_text = str(
			locale_opts.get(
				"fallback_empty",
				lines_doc.get(
					"fallback_empty", "{npc} gives a quiet nod." if mode == "vocative_en" else "{npc} khẽ gật đầu."
				)
			)
		)
	return _build_reply(
		gd,
		db,
		npc,
		player,
		lines_doc,
		locale_opts,
		raw_text,
		subs,
		chosen_key,
		fallback_level,
		variant_idx,
		{
			"band": band,
			"tone": tone,
			"seniority": seniority,
			"forms": forms,
			"locale": locale_code,
			"spouse_ctx": spouse_ctx,
		}
	)


## Selects and renders a deterministic world-flag-reactive dialogue line from
## [code]npc_dialogue_lines.json["world_flag_lines"][/code] when active [EventStore] `"world"` flags
## match the entry's [code]requires_flags[/code], [code]forbidden_flags[/code], and optional
## [code]verbs[/code], [code]results[/code], [code]sect_keys[/code], [code]region_ids[/code], and
## [code]tones[/code] filters. Returns [code]{}[/code] when no entry matches (0 [code]session.rng[/code] draws).
static func pick_world_reaction(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	verb_id: String,
	result: String,
	subs: Dictionary = {},
	seed_val: int = 0,
	season_idx: int = 0,
	raw_lines: Variant = null,
	locale_opts: Dictionary = {}
) -> Dictionary:
	if db == null:
		return {}
	var lines_doc: Dictionary = _lines_doc(gd, raw_lines)
	var raw_wfl: Variant = lines_doc.get("world_flag_lines", null)
	if not (raw_wfl is Array) or (raw_wfl as Array).is_empty():
		return {}

	var npc_sect_key: String = _npc_sect_key(db, npc)
	var npc_reg_tokens: Dictionary = _npc_region_tokens(db, npc)
	var tone: String = tone_of(gd, npc, lines_doc)

	var matches: Array = []
	for raw_e in raw_wfl as Array:
		if (
			raw_e is Dictionary
			and not _entry_excludes_speaker(raw_e as Dictionary, npc)
			and _entry_matches_common(
				db, raw_e as Dictionary, verb_id, result, npc_sect_key, npc_reg_tokens, tone, season_idx, false, true
			)
		):
			matches.append(raw_e)

	if matches.is_empty():
		return {}

	var who_key: String = str(npc.get("id", npc.get("cast_key", "")))
	var idx: int = RngUtils.keyed_index(
		TextNorm.to_nfc("wfl|%d|%d|%s|%s|%s" % [seed_val, season_idx, who_key, verb_id, result]), matches.size()
	)
	var chosen: Dictionary = matches[idx] as Dictionary
	var chosen_id: String = _entry_id(chosen, idx)

	var reply: Dictionary = _build_reply(
		gd,
		db,
		npc,
		player,
		lines_doc,
		locale_opts,
		str(chosen.get("text", "")),
		subs,
		"world_flag:" + chosen_id,
		-1,
		idx,
		{"tone": tone}
	)
	reply["source"] = "world_flag"
	reply["reaction_id"] = chosen_id
	return reply


## Selects and renders a deterministic bond-reactive dialogue line from
## [code]npc_dialogue_lines.json["bond_lines"][/code] when the player holds a matching [Ties] bond
## with [code]target_cast_key[/code] (never triggering self-gossip when the speaker is the target).
## Injects [code]{target}[/code] with the target's display name unless already supplied in [param subs].
## Returns [code]{}[/code] when no entry matches (0 [code]session.rng[/code] draws).
static func pick_bond_reaction(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	verb_id: String,
	result: String,
	subs: Dictionary = {},
	seed_val: int = 0,
	season_idx: int = 0,
	raw_lines: Variant = null,
	locale_opts: Dictionary = {}
) -> Dictionary:
	if db == null:
		return {}
	var player_id: String = str(player.get("id", "")).strip_edges()
	if player_id == "":
		return {}
	var lines_doc: Dictionary = _lines_doc(gd, raw_lines)
	var raw_bl: Variant = lines_doc.get("bond_lines", null)
	if not (raw_bl is Array) or (raw_bl as Array).is_empty():
		return {}

	var tied_cast: Dictionary = {}
	for t_raw in db.ties_of(player_id):
		if not (t_raw is Dictionary):
			continue
		var td: Dictionary = t_raw as Dictionary
		var other_pid: String = str(td.get("b", "")) if str(td.get("a", "")) == player_id else str(td.get("a", ""))
		if other_pid == "" or other_pid == player_id:
			continue
		var prec: Dictionary = db.peek_record("people", other_pid)
		if prec.is_empty():
			continue
		var ck: String = str(prec.get("cast_key", "")).strip_edges()
		if ck != "" and not tied_cast.has(ck):
			tied_cast[ck] = {"person": prec, "tie": td, "pid": other_pid}
	if tied_cast.is_empty():
		return {}

	var npc_cast_key: String = str(npc.get("cast_key", "")).strip_edges()
	var npc_sect_key: String = _npc_sect_key(db, npc)
	var npc_reg_tokens: Dictionary = _npc_region_tokens(db, npc)
	var tone: String = tone_of(gd, npc, lines_doc)
	var filter_target_ck: String = str(locale_opts.get("target_cast_key", "")).strip_edges()
	var ties_cfg: Dictionary = Ties.cfg(gd) if (gd != null and Ties.enabled(gd)) else {}

	var matches: Array = []
	for raw_e in raw_bl as Array:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var target_ck: String = str(ed.get("target_cast_key", "")).strip_edges()
		if (
			target_ck == ""
			or target_ck == npc_cast_key
			or (filter_target_ck != "" and target_ck != filter_target_ck)
			or not tied_cast.has(target_ck)
		):
			continue
		if not _entry_matches_common(
			db, ed, verb_id, result, npc_sect_key, npc_reg_tokens, tone, season_idx, true, false
		):
			continue
		var bundle: Dictionary = tied_cast[target_ck] as Dictionary
		var tie_kinds: Array = Array(ed.get("tie_kinds", []))
		if tie_kinds.is_empty():
			continue
		if not _tie_matches_kinds(
			ties_cfg, bundle.tie as Dictionary, player_id, str(bundle.pid), tie_kinds, season_idx
		):
			continue
		matches.append({"entry": ed, "target_person": bundle.person})

	if matches.is_empty():
		return {}

	var who_key: String = str(npc.get("id", npc_cast_key))
	var idx: int = RngUtils.keyed_index(
		TextNorm.to_nfc("bl|%d|%d|%s|%s|%s" % [seed_val, season_idx, who_key, verb_id, result]), matches.size()
	)
	var picked: Dictionary = matches[idx] as Dictionary
	var chosen: Dictionary = picked.entry as Dictionary
	var target_person: Dictionary = picked.target_person as Dictionary
	var chosen_id: String = _entry_id(chosen, idx)

	var eff_subs: Dictionary = subs.duplicate(false)
	if not _has_sub(eff_subs, "target"):
		var t_name: String = str(target_person.get("name", "")).strip_edges()
		if t_name != "":
			eff_subs["{target}"] = t_name

	var reply: Dictionary = _build_reply(
		gd,
		db,
		npc,
		player,
		lines_doc,
		locale_opts,
		str(chosen.get("text", "")),
		eff_subs,
		"bond:" + chosen_id,
		-1,
		idx,
		{"tone": tone}
	)
	reply["source"] = "bond"
	reply["reaction_id"] = chosen_id
	reply["target_cast_key"] = str(chosen.get("target_cast_key", "")).strip_edges()
	return reply


## Selects a deterministic unshared regional rumour from
## [code]npc_dialogue_lines.json["regional_rumours"][/code] matching the speaker's region or sect,
## active [EventStore] `"world"` flags, and unfinished [code]story_id[/code] (if named).
## Returns [code]{id, text, place_cid, story_id, region_id}[/code] or [code]{}[/code] when none match.
static func pick_regional_rumour(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	season_idx: int = 0,
	exclude_ids: Array = [],
	raw_lines: Variant = null,
	seed_val: int = 0
) -> Dictionary:
	if db == null:
		return {}
	var lines_doc: Dictionary = _lines_doc(gd, raw_lines)
	var raw_rr: Variant = lines_doc.get("regional_rumours", null)
	if not (raw_rr is Array) or (raw_rr as Array).is_empty():
		return {}

	var excl_set: Dictionary = {}
	for ex in exclude_ids:
		var exs: String = str(ex).strip_edges()
		if exs != "":
			excl_set[exs] = true

	var npc_sect_key: String = _npc_sect_key(db, npc)
	var npc_reg_tokens: Dictionary = _npc_region_tokens(db, npc)

	var matches: Array = []
	for raw_e in raw_rr as Array:
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var rid_str: String = str(ed.get("id", "")).strip_edges()
		if rid_str == "" or excl_set.has(rid_str) or str(ed.get("text", "")).strip_edges() == "":
			continue
		var req_sect: String = str(ed.get("sect_key", "")).strip_edges()
		var req_reg: String = _norm_region_token(ed.get("region_id", null))
		var loc_match: bool = (
			(req_sect != "" and npc_sect_key == req_sect)
			or (req_reg != "" and npc_reg_tokens.has(req_reg))
			or (req_sect == "" and (req_reg == "" or req_reg == "0"))
		)
		if not loc_match:
			continue
		if not _world_flags_match(
			db, Array(ed.get("requires_flags", [])), Array(ed.get("forbidden_flags", [])), season_idx, false
		):
			continue
		var st_id: String = str(ed.get("story_id", "")).strip_edges()
		if st_id != "" and _is_story_closed(db, st_id):
			continue
		matches.append(ed)

	if matches.is_empty():
		return {}

	var who_key: String = str(npc.get("id", npc.get("cast_key", "")))
	var idx: int = RngUtils.keyed_index(
		TextNorm.to_nfc("rr|%d|%d|%s|%d" % [seed_val, season_idx, who_key, exclude_ids.size()]), matches.size()
	)
	var chosen: Dictionary = matches[idx] as Dictionary
	var out_reg: Variant = chosen.get("region_id", 0)
	if typeof(out_reg) == TYPE_FLOAT:
		out_reg = int(out_reg)
	return {
		"id": str(chosen.get("id", "")).strip_edges(),
		"text": str(chosen.get("text", "")).strip_edges(),
		"place_cid": int(chosen.get("place_cid", 0)) if chosen.get("place_cid", null) != null else 0,
		"story_id": str(chosen.get("story_id", "")).strip_edges(),
		"region_id": out_reg,
	}


static func _has_sub(subs: Dictionary, key: String) -> bool:
	return _get_sub(subs, key) != ""


static func _get_sub(subs: Dictionary, key: String) -> String:
	if subs.has(key):
		var v: String = str(subs[key]).strip_edges()
		if v != "":
			return v
	var braced: String = "{%s}" % key
	if subs.has(braced):
		var vb: String = str(subs[braced]).strip_edges()
		if vb != "":
			return vb
	return ""


static func _pre_dao_lu_row_id(
	db: WorldDB, npc: Dictionary, player: Dictionary, band: String, tone: String, seniority: String
) -> String:
	if band == "hostile":
		return "hostile_or_haughty"
	var npc_id: String = str(npc.get("id", ""))
	var player_id: String = str(player.get("id", ""))
	if db != null and npc_id != "" and player_id != "":
		if Ties.master_of(db, player_id) == npc_id:
			return "master_to_disciple"
		if Ties.master_of(db, npc_id) == player_id:
			return "disciple_to_master"
		if Ties.has_pin(db, npc_id, player_id, "ket_nghia"):
			var elder: bool = (
				seniority == "senior"
				or (seniority == "peer" and float(npc.get("age", 0)) >= float(player.get("age", 0)))
			)
			return "ket_nghia_senior" if elder else "ket_nghia_junior"
	if tone == "haughty" and seniority != "junior" and band != "close":
		return "hostile_or_haughty"
	var npc_sect: String = str(npc.get("sect_id", ""))
	if npc_sect != "" and npc_sect == str(player.get("sect_id", "")):
		return "same_sect_" + seniority
	return seniority if seniority in ["senior", "junior"] else "peer"


static func _wh_person_name(gd: GameData, cast_key: String) -> String:
	if cast_key == "" or gd == null or gd.registry == null or not gd.registry.has_file("world_history"):
		return ""
	var reg_id: int = gd.registry.get_instance_id()
	var name_map: Dictionary = {}
	var cached_v: Variant = gd.get_meta(_WH_CACHE_META) if gd.has_meta(_WH_CACHE_META) else null
	if cached_v is Dictionary and int((cached_v as Dictionary).get("reg_id", -1)) == reg_id:
		name_map = Dictionary((cached_v as Dictionary).get("map", {}))
	else:
		for raw_p in Array(gd.file("world_history").get("people", [])):
			if raw_p is Dictionary:
				var p: Dictionary = raw_p as Dictionary
				var k: String = str(p.get("key", p.get("cast_key", ""))).strip_edges()
				var nm: String = str(p.get("name", "")).strip_edges()
				if k != "" and nm != "":
					name_map[k] = nm
		gd.set_meta(_WH_CACHE_META, {"reg_id": reg_id, "map": name_map})
	return str(name_map.get(cast_key, ""))


static func _clean_late_spouse_label(db: WorldDB, raw_val: Variant) -> String:
	if raw_val == null:
		return ""
	if raw_val is Dictionary:
		return _clean_late_spouse_label(db, (raw_val as Dictionary).get("name", ""))
	var s: String = str(raw_val).strip_edges()
	if s == "":
		return ""
	if db != null:
		var rec: Dictionary = db.peek_record("people", s)
		if not rec.is_empty():
			var rnm: String = str(rec.get("name", "")).strip_edges()
			if rnm != "":
				return rnm
	var paren_idx: int = s.find(" (")
	if paren_idx > 0:
		s = s.substr(0, paren_idx).strip_edges()
	var low: String = s.to_lower()
	if low.begins_with("late wife "):
		s = s.substr(10).strip_edges()
	elif low.begins_with("late husband "):
		s = s.substr(13).strip_edges()
	elif low.begins_with("late "):
		return ""
	return s


static func _resolve_living_spouse(db: WorldDB, npc: Dictionary, player: Dictionary, subs: Dictionary = {}) -> Dictionary:
	var npc_id: String = str(npc.get("id", "")).strip_edges()
	var player_id: String = str(player.get("id", "")).strip_edges()
	if db != null and npc_id != "":
		if player_id != "" and Ties.has_pin(db, npc_id, player_id, "dao_lu"):
			return {"name": "", "cast_key": "", "is_player_spouse": true, "has_living_tie": true}
		var sp_id: String = Ties.dao_lu_of(db, npc_id)
		if sp_id != "" and sp_id != player_id:
			var sp_rec: Dictionary = db.peek_record("people", sp_id)
			if not sp_rec.is_empty() and bool(sp_rec.get("alive", false)):
				var sp_name: String = str(sp_rec.get("name", "")).strip_edges()
				var sp_ck: String = str(sp_rec.get("cast_key", "")).strip_edges()
				return {"name": sp_name, "cast_key": sp_ck, "is_player_spouse": false, "has_living_tie": true}
	var ms: String = str(npc.get("marital_status", "")).strip_edges().to_lower()
	if ms == "married":
		var sub_sp: String = _get_sub(subs, "spouse")
		if sub_sp != "":
			var sub_ck: String = _get_sub(subs, "spouse_cast_key")
			return {"name": sub_sp, "cast_key": sub_ck, "is_player_spouse": false, "has_living_tie": false}
	return {"name": "", "cast_key": "", "is_player_spouse": false, "has_living_tie": false}


static func _resolve_late_spouse_name(gd: GameData, db: WorldDB, npc: Dictionary, subs: Dictionary = {}) -> String:
	var sub_late: String = _get_sub(subs, "late_spouse")
	if sub_late != "":
		return sub_late
	var ldl: String = str(npc.get("late_dao_lu", "")).strip_edges()
	if ldl != "":
		if db != null:
			var rec: Dictionary = db.peek_record("people", ldl)
			if not rec.is_empty():
				var rnm: String = str(rec.get("name", "")).strip_edges()
				if rnm != "":
					return rnm
		if not ldl.begins_with("p_"):
			var wh_nm: String = _wh_person_name(gd, ldl)
			if wh_nm != "":
				return wh_nm
			if db != null:
				var found: Array = db.find("people", func(p: Dictionary) -> bool: return str(p.get("cast_key", "")) == ldl)
				if not found.is_empty():
					var fnm: String = str((found[0] as Dictionary).get("name", "")).strip_edges()
					if fnm != "":
						return fnm
	return _clean_late_spouse_label(db, npc.get("late_spouse", ""))


static func _spouse_greeting_context(
	gd: GameData, db: WorldDB, npc: Dictionary, player: Dictionary, subs: Dictionary = {}
) -> Dictionary:
	var living: Dictionary = _resolve_living_spouse(db, npc, player, subs)
	if bool(living.get("is_player_spouse", false)):
		return {"mode": "", "spouse": "", "spouse_cast_key": "", "late_spouse": ""}
	var ms: String = str(npc.get("marital_status", "")).strip_edges().to_lower()
	var sp_name: String = str(living.get("name", ""))
	if (ms == "married" or bool(living.get("has_living_tie", false))) and sp_name != "":
		return {
			"mode": "married",
			"spouse": sp_name,
			"spouse_cast_key": str(living.get("cast_key", "")),
			"late_spouse": "",
		}
	if ms in ["vowed_widow", "widowed_open", "widowed"]:
		var late_nm: String = _resolve_late_spouse_name(gd, db, npc, subs)
		if late_nm != "":
			return {"mode": "widowed", "spouse": "", "spouse_cast_key": "", "late_spouse": late_nm}
	return {"mode": "", "spouse": "", "spouse_cast_key": "", "late_spouse": ""}


static func _filter_spouse_variants(raw_arr: Variant, has_spouse: bool, has_late_spouse: bool) -> Array:
	if typeof(raw_arr) != TYPE_ARRAY:
		return []
	var out: Array = []
	for item in raw_arr as Array:
		var s: String = str(item)
		if s.strip_edges().is_empty():
			continue
		if s.contains("{spouse}") and not has_spouse:
			continue
		if s.contains("{late_spouse}") and not has_late_spouse:
			continue
		out.append(s)
	return out


static func _entry_id(chosen: Dictionary, idx: int) -> String:
	var chosen_id: String = str(chosen.get("id", str(idx))).strip_edges()
	return chosen_id if chosen_id != "" else str(idx)


## Entry ids already warned about for a malformed [code]exclude_cast_keys[/code] (one warning each).
static var _warned_bad_exclude: Dictionary = {}


## True when [param v] is an Array whose members are all Strings.
static func _exclude_cast_keys_valid(v: Variant) -> bool:
	if not (v is Array):
		return false
	for k in v as Array:
		if typeof(k) != TYPE_STRING:
			return false
	return true


## Schema check for a dialogue-lines document: returns one message per [code]world_flag_lines[/code] entry whose
## [code]exclude_cast_keys[/code] is present but not an Array of Strings.
static func validate_exclude_cast_keys(doc: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var raw: Variant = doc.get("world_flag_lines", [])
	if not (raw is Array):
		return problems
	for i in (raw as Array).size():
		var e: Variant = (raw as Array)[i]
		if e is Dictionary and (e as Dictionary).has("exclude_cast_keys"):
			if not _exclude_cast_keys_valid((e as Dictionary)["exclude_cast_keys"]):
				problems.append("world_flag_lines[%d] %s: exclude_cast_keys must be an Array of Strings" % [i, str((e as Dictionary).get("id", "?"))])
	return problems


## True when [param ed] lists the speaking [param npc]'s [code]cast_key[/code] in
## [code]exclude_cast_keys[/code] (such a line is never picked for that speaker).
static func _entry_excludes_speaker(ed: Dictionary, npc: Dictionary) -> bool:
	var ex_v: Variant = ed.get("exclude_cast_keys", null)
	if ex_v == null:
		return false
	if not _exclude_cast_keys_valid(ex_v):
		# Malformed data: warn once per entry and fail closed (never pick a line whose exclusion we cannot read).
		var wid: String = str(ed.get("id", "?"))
		if not _warned_bad_exclude.has(wid):
			_warned_bad_exclude[wid] = true
			push_warning("npc_dialogue_lines: %s exclude_cast_keys must be an Array of Strings" % wid)
		return true
	var ck: String = str(npc.get("cast_key", "")).strip_edges()
	if ck == "":
		return false
	for k in ex_v as Array:
		if str(k).strip_edges() == ck:
			return true
	return false


static func _entry_matches_common(
	db: WorldDB,
	ed: Dictionary,
	verb_id: String,
	result: String,
	npc_sect_key: String,
	npc_reg_tokens: Dictionary,
	tone: String,
	season_idx: int,
	use_speaker_sects: bool,
	require_non_empty_flags: bool
) -> bool:
	if str(ed.get("text", "")).strip_edges() == "":
		return false
	var verbs: Array = Array(ed.get("verbs", []))
	if not verbs.is_empty() and not verbs.has(verb_id):
		return false
	var results: Array = Array(ed.get("results", []))
	if not results.is_empty() and not results.has(result):
		return false
	var sect_keys: Array = Array(
		ed.get("speaker_sect_keys", ed.get("sect_keys", [])) if use_speaker_sects else ed.get("sect_keys", [])
	)
	if not sect_keys.is_empty() and (npc_sect_key == "" or not sect_keys.has(npc_sect_key)):
		return false
	var reg_ids: Array = Array(ed.get("region_ids", []))
	if not reg_ids.is_empty() and not _region_list_matches(reg_ids, npc_reg_tokens):
		return false
	var tones: Array = Array(ed.get("tones", []))
	if not tones.is_empty() and not tones.has(tone):
		return false
	return _world_flags_match(
		db,
		Array(ed.get("requires_flags", [])),
		Array(ed.get("forbidden_flags", [])),
		season_idx,
		require_non_empty_flags
	)


static func _build_reply(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	lines_doc: Dictionary,
	locale_opts: Dictionary,
	raw_text: String,
	subs: Dictionary,
	chosen_key: String,
	fallback_level: int,
	variant_idx: int,
	ctx: Dictionary = {}
) -> Dictionary:
	var mode: String = _address_mode(lines_doc, locale_opts)
	var locale_code: String = str(
		ctx.get("locale", locale_opts.get("locale", lines_doc.get("locale", "en" if mode == "vocative_en" else "vi")))
	)
	var tone: String = str(ctx.get("tone", ""))
	if tone == "":
		tone = tone_of(gd, npc, lines_doc)
	var band: String = str(ctx.get("band", ""))
	if band == "":
		band = attitude_band(gd, int(npc.get("attitude", 0)))
	var seniority: String = str(ctx.get("seniority", ""))
	if seniority == "":
		seniority = seniority_of(gd, db, npc, player)
	var forms: Dictionary = (
		ctx["forms"] as Dictionary
		if ctx.has("forms")
		else address_forms(gd, db, npc, player, band, tone, seniority, lines_doc, locale_opts)
	)
	var spouse_ctx: Dictionary = (
		ctx["spouse_ctx"] as Dictionary
		if ctx.has("spouse_ctx") and ctx["spouse_ctx"] is Dictionary
		else _spouse_greeting_context(gd, db, npc, player, subs)
	)
	var full_subs: Dictionary = _default_tokens(gd, db, npc, player, forms, lines_doc, locale_opts, spouse_ctx)
	for k in subs.keys():
		var ks: String = str(k)
		full_subs[ks if (ks.begins_with("{") and ks.ends_with("}")) else ("{" + ks + "}")] = str(subs[k])
	return {
		"text": render(raw_text, full_subs),
		"key": chosen_key,
		"fallback_level": fallback_level,
		"variant": variant_idx,
		"tone": tone,
		"seniority": seniority,
		"band": band,
		"forms": forms,
		"locale": locale_code,
	}


static func _npc_sect_key(db: WorldDB, npc: Dictionary) -> String:
	var sid: String = str(npc.get("sect_id", "")).strip_edges() if db != null else ""
	return str(db.peek_record("sects", sid).get("key", "")).strip_edges() if sid != "" else ""


static func _norm_region_token(val: Variant) -> String:
	if val == null:
		return ""
	if typeof(val) == TYPE_INT or typeof(val) == TYPE_FLOAT:
		return str(int(val))
	var s: String = str(val).strip_edges()
	if s.is_valid_int():
		return str(int(s))
	return s


static func _npc_region_tokens(db: WorldDB, npc: Dictionary) -> Dictionary:
	var tokens: Dictionary = {}
	if db == null:
		return tokens
	var loc_id: String = str(npc.get("location_id", "")).strip_edges()
	if loc_id == "":
		return tokens
	var pl: Dictionary = db.peek_record("places", loc_id)
	if pl.is_empty():
		return tokens
	var raw_rid: Variant = pl.get("region_id", null)
	if raw_rid != null:
		var s_rid: String = str(raw_rid).strip_edges()
		if s_rid != "":
			tokens[s_rid] = true
			var norm_rid: String = _norm_region_token(raw_rid)
			if norm_rid != "":
				tokens[norm_rid] = true
			var reg: Dictionary = db.peek_record("regions", s_rid)
			if not reg.is_empty() and reg.has("continent_id") and reg["continent_id"] != null:
				tokens[str(int(reg["continent_id"]))] = true
	if pl.has("region") and pl["region"] != null:
		var sr: String = _norm_region_token(pl["region"])
		if sr != "":
			tokens[sr] = true
	return tokens


static func _region_list_matches(reg_ids: Array, npc_reg_tokens: Dictionary) -> bool:
	if npc_reg_tokens.is_empty():
		return false
	for r in reg_ids:
		var tok: String = _norm_region_token(r)
		if tok != "" and npc_reg_tokens.has(tok):
			return true
		var raw_s: String = str(r).strip_edges()
		if raw_s != "" and npc_reg_tokens.has(raw_s):
			return true
	return false


static func _world_flags_match(
	db: WorldDB, req_flags: Array, forb_flags: Array, season_idx: int, require_non_empty: bool
) -> bool:
	var req_count: int = 0
	for rf_v in req_flags:
		var rf: String = str(rf_v).strip_edges()
		if rf == "":
			continue
		req_count += 1
		if not _EventStore.has_flag(db, "world", rf, season_idx):
			return false
	if require_non_empty and req_count == 0:
		return false
	for ff_v in forb_flags:
		var ff: String = str(ff_v).strip_edges()
		if ff != "" and _EventStore.has_flag(db, "world", ff, season_idx):
			return false
	return true


static func _tie_matches_kinds(
	ties_cfg: Dictionary, rec: Dictionary, player_id: String, target_pid: String, tie_kinds: Array, season_idx: int
) -> bool:
	var pin: Dictionary = Dictionary(rec.get("pin", {}))
	var feud: Dictionary = Dictionary(rec.get("feud", {}))
	var soft: Dictionary = Dictionary(rec.get("soft", {}))
	var soft_kind: String = str(soft.get("kind", ""))
	for raw_tk in tie_kinds:
		var tk: String = str(raw_tk).strip_edges()
		if tk == "":
			continue
		if tk in Ties.PINNED:
			if pin.has(tk):
				return true
		elif tk == "master":
			if str(pin.get("su_do", "")) == target_pid:
				return true
		elif tk == "disciple":
			if str(pin.get("su_do", "")) == player_id:
				return true
		elif tk == "feud":
			if not feud.is_empty():
				return true
		elif tk in Ties.SOFT:
			if soft_kind == tk:
				if not ties_cfg.is_empty():
					if Ties.soft_level(ties_cfg, rec, season_idx) > 0:
						return true
				elif tk == "enmity":
					for h in Dictionary(soft.get("dir", {})).values():
						if h is Dictionary and int((h as Dictionary).get("s", 0)) > 0:
							return true
				elif int(soft.get("s", 0)) > 0:
					return true
		elif tk == "debt":
			if not ties_cfg.is_empty():
				if Ties.debt_s(ties_cfg, rec, season_idx) > 0:
					return true
			elif int(Dictionary(rec.get("debt", {})).get("s", 0)) > 0:
				return true
		elif tk == "favour":
			if str(rec.get("favour", "")) != "":
				return true
	return false


static func _is_story_closed(db: WorldDB, story_def_id: String) -> bool:
	if db == null or story_def_id == "":
		return false
	if not _EventStore.has_world_story_started(db, story_def_id):
		return false
	for active_rec in _EventStore.active_stories(db, "", true):
		if active_rec is Dictionary and str((active_rec as Dictionary).get("story_id", "")) == story_def_id:
			return false
	return true


static func _get_token_re() -> RegEx:
	if _token_re == null:
		_token_re = RegEx.new()
		_token_re.compile("\\{([A-Za-z0-9_]+)\\}")
	return _token_re


static func _address_mode(lines_doc: Dictionary, locale_opts: Dictionary) -> String:
	var explicit: String = str(locale_opts.get("address_mode", "")).strip_edges()
	if not explicit.is_empty():
		return explicit
	var doc_mode: String = str(lines_doc.get("address_mode", "")).strip_edges()
	return doc_mode if not doc_mode.is_empty() else "relational"


static func _lines_doc(gd: GameData, raw_lines: Variant) -> Dictionary:
	if raw_lines is Dictionary:
		return raw_lines as Dictionary
	return gd.file(LINES_FILE) if (gd != null and gd.registry.has_file(LINES_FILE)) else {}


static func _rank_ladder(gd: GameData) -> Array:
	if gd != null and gd.registry.has_file("world_generation"):
		var ladder: Array = Array(Dictionary(gd.file("world_generation").get("sects", {})).get("rank_ladder", []))
		if not ladder.is_empty():
			return ladder
	return ["ngoai_mon", "noi_mon", "truong_lao", "tong_chu"]


static func _is_female(person: Dictionary) -> bool:
	var g: String = str(person.get("gender", person.get("sex", "male"))).strip_edges().to_lower()
	return g == "female" or g == "f"


static func _plain_pair(entry: Variant, default_you: String, default_self: String) -> Dictionary:
	var d: Dictionary = entry as Dictionary if entry is Dictionary else {}
	return {"you": str(d.get("you", default_you)), "self": str(d.get("self", default_self))}


static func _gendered_pair(
	entry: Dictionary, player_female: bool, npc_female: bool, default_you: String, default_self: String
) -> Dictionary:
	return {
		"you": str(entry.get("you_f" if player_female else "you_m", entry.get("you", default_you))),
		"self": str(entry.get("self_f" if npc_female else "self_m", entry.get("self", default_self))),
	}


static func _default_tokens(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	forms: Dictionary,
	lines_doc: Dictionary = {},
	locale_opts: Dictionary = {},
	spouse_ctx: Dictionary = {}
) -> Dictionary:
	var mode: String = _address_mode(lines_doc, locale_opts)
	var base_defaults: Dictionary = _EN_DEFAULT_TOKENS if mode == "vocative_en" else _VI_DEFAULT_TOKENS
	var doc_defaults: Dictionary = Dictionary(lines_doc.get("default_tokens", {}))
	var opt_defaults: Dictionary = Dictionary(locale_opts.get("default_tokens", {}))
	var def_for := func(k: String) -> String:
		if opt_defaults.has(k) and not str(opt_defaults[k]).is_empty():
			return str(opt_defaults[k])
		if doc_defaults.has(k) and not str(doc_defaults[k]).is_empty():
			return str(doc_defaults[k])
		return str(base_defaults.get(k, ""))
	var r_idx: int = int(npc.get("realm_index", 0))
	var r_stage: int = int(npc.get("stage", 0))
	var realm_str: String = ""
	var realm_resolver: Variant = locale_opts.get("realm_resolver", Callable())
	if realm_resolver is Callable and (realm_resolver as Callable).is_valid():
		realm_str = str((realm_resolver as Callable).call(r_idx, r_stage))
	elif mode == "vocative_en":
		if gd != null and r_idx >= 0 and r_idx < gd.realms().size():
			realm_str = str(gd.realm(r_idx).get("name_en", ""))
		if realm_str.is_empty():
			if r_idx >= 0 and r_idx < _EN_REALM_FALLBACK.size():
				realm_str = str(_EN_REALM_FALLBACK[r_idx])
			elif gd != null and r_idx >= 0 and r_idx < gd.realms().size():
				realm_str = str(gd.realm(r_idx).get("name", ""))
	elif gd != null and not gd.realms().is_empty():
		realm_str = gd.realm_label(r_idx, r_stage)
	if realm_str.is_empty():
		realm_str = def_for.call("realm")
	var place_name: String = ""
	var sect_name: String = ""
	var history_line: String = def_for.call("history")
	var hist_resolver: Variant = locale_opts.get("history_resolver", Callable())
	if db != null:
		var loc_id: String = str(npc.get("location_id", player.get("location_id", "")))
		if loc_id != "":
			place_name = str(db.get_record("places", loc_id).get("name", ""))
		var sid: String = str(npc.get("sect_id", ""))
		if sid != "":
			sect_name = str(db.get_record("sects", sid).get("name", ""))
		var nid: String = str(npc.get("id", ""))
		if nid != "":
			var evs: Array = db.events_of(nid)
			if not evs.is_empty():
				var last_ev: Dictionary = evs[-1]
				var raw_h: String = (
					str(
						(
							(hist_resolver as Callable).call(last_ev)
							if (hist_resolver is Callable and (hist_resolver as Callable).is_valid())
							else last_ev.get("text", "")
						)
					)
					. strip_edges()
				)
				if not raw_h.is_empty():
					history_line = raw_h.trim_suffix(".")
	var npc_name: String = str(npc.get("name", "")).strip_edges()
	var player_name: String = str(player.get("name", "")).strip_edges()
	var sp_name: String = str(spouse_ctx.get("spouse", "")).strip_edges()
	var late_sp_name: String = str(spouse_ctx.get("late_spouse", "")).strip_edges()
	return {
		"{you}": str(forms.get("you", def_for.call("you"))),
		"{self}": str(forms.get("self", def_for.call("self"))),
		"{vocative}": str(forms.get("vocative", def_for.call("vocative"))),
		"{vocative_lead}": str(forms.get("vocative_lead", "")),
		"{npc}": npc_name if not npc_name.is_empty() else def_for.call("npc"),
		"{player}": player_name if not player_name.is_empty() else def_for.call("player"),
		"{realm}": realm_str,
		"{place}": place_name if not place_name.is_empty() else def_for.call("place"),
		"{sect}": sect_name if not sect_name.is_empty() else def_for.call("sect"),
		"{history}": history_line,
		"{rumour}": def_for.call("rumour"),
		"{target}": def_for.call("target"),
		"{item}": def_for.call("item"),
		"{amount}": def_for.call("amount"),
		"{lesson}": def_for.call("lesson"),
		"{spouse}": sp_name if not sp_name.is_empty() else def_for.call("spouse"),
		"{late_spouse}": late_sp_name if not late_sp_name.is_empty() else def_for.call("late_spouse"),
	}


static func _cap_char(ch: String) -> String:
	var pos: int = _VI_LOW.find(ch)
	return _VI_UP.substr(pos, 1) if pos >= 0 else ch


static func _capitalize_start(s: String) -> String:
	return s if s.is_empty() else (_cap_char(s.substr(0, 1)) + s.substr(1))


static func _capitalize_sentence_boundaries(s: String) -> String:
	if s.length() < 3:
		return s
	var n: int = s.length()
	var chars := PackedStringArray()
	chars.resize(n)
	for i in n:
		chars[i] = s.substr(i, 1)
	for i in n:
		var ch: String = chars[i]
		var target_idx: int = -1
		if (ch == "." or ch == "?" or ch == "!") and i + 2 < n and chars[i + 1] == " ":
			target_idx = i + 3 if (chars[i + 2] == '"' and i + 3 < n) else i + 2
		elif ch == ":" and i + 3 < n and chars[i + 1] == " " and chars[i + 2] == '"':
			target_idx = i + 3
		if target_idx >= 0:
			chars[target_idx] = _cap_char(chars[target_idx])
	return "".join(chars)
