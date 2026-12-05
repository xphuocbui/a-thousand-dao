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

## Complete lowercase-to-uppercase map covering all 26 ASCII letters + all 67 lowercase non-ASCII
## Vietnamese letters (66 accented vowels + đ) for index-0 and post-sentence capitalization.
const _VI_CAP_FIRST := {
	"a": "A", "à": "À", "á": "Á", "ả": "Ả", "ã": "Ã", "ạ": "Ạ",
	"ă": "Ă", "ằ": "Ằ", "ắ": "Ắ", "ẳ": "Ẳ", "ẵ": "Ẵ", "ặ": "Ặ",
	"â": "Â", "ầ": "Ầ", "ấ": "Ấ", "ẩ": "Ẩ", "ẫ": "Ẫ", "ậ": "Ậ",
	"b": "B", "c": "C", "d": "D", "đ": "Đ",
	"e": "E", "è": "È", "é": "É", "ẻ": "Ẻ", "ẽ": "Ẽ", "ẹ": "Ẹ",
	"ê": "Ê", "ề": "Ề", "ế": "Ế", "ể": "Ể", "ễ": "Ễ", "ệ": "Ệ",
	"f": "F", "g": "G", "h": "H",
	"i": "I", "ì": "Ì", "í": "Í", "ỉ": "Ỉ", "ĩ": "Ĩ", "ị": "Ị",
	"j": "J", "k": "K", "l": "L", "m": "M", "n": "N",
	"o": "O", "ò": "Ò", "ó": "Ó", "ỏ": "Ỏ", "õ": "Õ", "ọ": "Ọ",
	"ô": "Ô", "ồ": "Ồ", "ố": "Ố", "ổ": "Ổ", "ỗ": "Ỗ", "ộ": "Ộ",
	"ơ": "Ơ", "ờ": "Ờ", "ớ": "Ớ", "ở": "Ở", "ỡ": "Ỡ", "ợ": "Ợ",
	"p": "P", "q": "Q", "r": "R", "s": "S", "t": "T",
	"u": "U", "ù": "Ù", "ú": "Ú", "ủ": "Ủ", "ũ": "Ũ", "ụ": "Ụ",
	"ư": "Ư", "ừ": "Ừ", "ứ": "Ứ", "ử": "Ử", "ữ": "Ữ", "ự": "Ự",
	"v": "V", "w": "W", "x": "X",
	"y": "Y", "ỳ": "Ỳ", "ý": "Ý", "ỷ": "Ỷ", "ỹ": "Ỹ", "ỵ": "Ỵ",
	"z": "Z",
}

const _EN_VOCATIVE_DEFAULTS := {
	"hostile_or_haughty": {"vocative": ""},
	"master_to_disciple": {"vocative": "Đồ nhi"},
	"disciple_to_master": {"vocative": "Sư phụ"},
	"dao_lu": {"vocative": "Đạo lữ"},
	"ket_nghia_senior": {"vocative_m": "Hiền đệ", "vocative_f": "Hiền muội"},
	"ket_nghia_junior": {"vocative_m": "Huynh trưởng", "vocative_f": "Tỷ tỷ"},
	"same_sect_senior": {"vocative_m": "Sư đệ", "vocative_f": "Sư muội"},
	"same_sect_junior": {"vocative_m": "Sư huynh", "vocative_f": "Sư tỷ"},
	"same_sect_peer": {"vocative": "Đồng môn"},
	"senior": {"vocative": "Tiểu hữu"},
	"junior": {"vocative": "Tiền bối"},
	"peer": {"vocative": "Đạo hữu"},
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
}

const _EN_REALM_FALLBACK := [
	"Qi Refining",
	"Foundation Establishment",
	"Core Formation",
	"Nascent Soul",
	"Deity Transformation",
]

static var _token_re: RegEx = null


## Returns the attitude band name ("hostile", "cold", "neutral", "warm", "friendly", or "close")
## for integer [param attitude] using [code]npc_interactions.json["knobs"]["attitude_bands"][/code].
static func attitude_band(gd: GameData, attitude: int) -> String:
	var bands: Array = []
	if gd != null and gd.registry.has_file(INTERACTIONS_FILE):
		bands = Array(Dictionary(gd.file(INTERACTIONS_FILE).get("knobs", {})).get("attitude_bands", []))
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
	var nt: Dictionary = Dictionary(npc.get("npc_traits", {}))
	var held_raw: Array = Array(nt.get("personality", []))
	if held_raw.is_empty():
		return DEFAULT_TONE
	var held_set := {}
	for h in held_raw:
		var low: String = str(h).strip_edges().to_lower()
		if low != "":
			held_set[low] = true
	if gd != null and gd.registry.has_file(NpcTraits.FILE):
		var traits_doc: Dictionary = gd.file(NpcTraits.FILE)
		for entry in Array(traits_doc.get("personality", [])):
			if not (entry is Dictionary):
				continue
			var tid: String = str(entry.get("id", "")).to_lower()
			var tname: String = str(entry.get("name", "")).to_lower()
			if (tid != "" and held_set.has(tid)) or (tname != "" and held_set.has(tname)):
				if tone_map.has(tid):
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
	var player_sect: String = str(player.get("sect_id", ""))
	if npc_sect != "" and npc_sect == player_sect:
		var ladder: Array = _rank_ladder(gd)
		var nr: int = ladder.find(str(npc.get("sect_rank", "")))
		var pr: int = ladder.find(str(player.get("sect_rank", "")))
		if nr >= 0 and pr >= 0 and nr != pr:
			return "senior" if nr > pr else "junior"
	var delta_r: int = int(npc.get("realm_index", 0)) - int(player.get("realm_index", 0))
	if delta_r > 0:
		return "senior"
	if delta_r < 0:
		return "junior"
	return "peer"


## Resolves the canonical 12-row precedence ID (Formula F4, invariant across all locales):
## hostile_or_haughty, master_to_disciple, disciple_to_master, dao_lu, ket_nghia_senior,
## ket_nghia_junior, same_sect_senior, same_sect_junior, same_sect_peer, senior, junior, peer.
static func address_row_id(
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	band: String,
	tone: String,
	seniority: String
) -> String:
	var npc_id: String = str(npc.get("id", ""))
	var player_id: String = str(player.get("id", ""))

	if band == "hostile":
		return "hostile_or_haughty"

	if db != null and npc_id != "" and player_id != "":
		if Ties.master_of(db, player_id) == npc_id:
			return "master_to_disciple"
		if Ties.master_of(db, npc_id) == player_id:
			return "disciple_to_master"
		if Ties.has_pin(db, npc_id, player_id, "dao_lu"):
			return "dao_lu"
		if Ties.has_pin(db, npc_id, player_id, "ket_nghia"):
			var elder: bool = seniority == "senior" or (seniority == "peer" and float(npc.get("age", 0)) >= float(player.get("age", 0)))
			return "ket_nghia_senior" if elder else "ket_nghia_junior"

	if tone == "haughty" and seniority != "junior" and band != "close":
		return "hostile_or_haughty"

	var npc_sect: String = str(npc.get("sect_id", ""))
	var player_sect: String = str(player.get("sect_id", ""))
	if npc_sect != "" and npc_sect == player_sect:
		if seniority == "senior":
			return "same_sect_senior"
		if seniority == "junior":
			return "same_sect_junior"
		return "same_sect_peer"

	if seniority == "senior":
		return "senior"
	if seniority == "junior":
		return "junior"
	return "peer"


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
		var voc: String = ""
		if row_id in ["ket_nghia_senior", "ket_nghia_junior", "same_sect_senior", "same_sect_junior"]:
			var vk: String = "vocative_f" if player_female else "vocative_m"
			voc = str(entry.get(vk, entry.get("vocative", def_entry.get(vk, ""))))
		else:
			voc = str(entry.get("vocative", def_entry.get("vocative", "")))
		var you_en: String = str(entry.get("you", "you"))
		var self_en: String = str(entry.get("self", "I"))
		return {
			"you": you_en,
			"self": self_en,
			"vocative": voc,
			"vocative_lead": (voc + ", ") if not voc.is_empty() else "",
			"row": row_id,
			"address_mode": mode,
		}

	# Relational mode (vi, zh_CN, zh_TW)
	var pair: Dictionary = {}
	match row_id:
		"hostile_or_haughty":
			pair = _plain_pair(tbl.get("hostile_or_haughty", {}), "ngươi", "ta")
		"master_to_disciple":
			pair = _plain_pair(tbl.get("master_to_disciple", {}), "đồ nhi", "vi sư")
		"disciple_to_master":
			pair = _plain_pair(tbl.get("disciple_to_master", {}), "sư phụ", "đồ nhi")
		"dao_lu":
			pair = _plain_pair(tbl.get("dao_lu", {}), "đạo lữ", "ta")
		"ket_nghia_senior":
			pair = _gendered_pair(Dictionary(tbl.get("ket_nghia_senior", {})), player_female, npc_female, "hiền đệ", "vi huynh")
		"ket_nghia_junior":
			pair = _gendered_pair(Dictionary(tbl.get("ket_nghia_junior", {})), player_female, npc_female, "huynh trưởng", "tiểu đệ")
		"same_sect_senior":
			pair = _gendered_pair(Dictionary(tbl.get("same_sect_senior", {})), player_female, npc_female, "sư đệ", "sư huynh")
		"same_sect_junior":
			pair = _gendered_pair(Dictionary(tbl.get("same_sect_junior", {})), player_female, npc_female, "sư huynh", "sư đệ")
		"same_sect_peer":
			pair = _plain_pair(tbl.get("same_sect_peer", {}), "đồng môn", "tại hạ")
		"senior":
			var srec: Dictionary = Dictionary(tbl.get("senior", {}))
			var you_str: String = str(srec.get("you", "tiểu hữu"))
			var self_str: String = str(srec.get("self", "ta"))
			var high_realm_idx: int = HIGH_REALM_INDEX
			if gd != null and not gd.realms().is_empty():
				var na_idx: int = gd.realm_index("nguyen_anh")
				high_realm_idx = na_idx if na_idx >= 0 else maxi(1, gd.realms().size() - 2)
			if int(npc.get("realm_index", 0)) >= high_realm_idx:
				self_str = str(srec.get("self_high", "bản tọa"))
			elif float(npc.get("age", 0)) >= float(ELDER_AGE_MIN):
				self_str = str(srec.get("self_f_old", "lão thân")) if npc_female else str(srec.get("self_m_old", "lão phu"))
			pair = {"you": you_str, "self": self_str}
		"junior":
			pair = _plain_pair(tbl.get("junior", {}), "tiền bối", "vãn bối")
		_:
			pair = _plain_pair(tbl.get("peer", {}), "đạo hữu", "tại hạ")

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
	var norm_subs: Dictionary = {}
	for k in subs.keys():
		var ks: String = str(k)
		var bare: String = ks.substr(1, ks.length() - 2) if (ks.begins_with("{") and ks.ends_with("}") and ks.length() >= 2) else ks
		norm_subs[bare] = str(subs[k])

	var starts_with_addr: bool = (
		template_text.begins_with("{you}")
		or template_text.begins_with("{self}")
		or template_text.begins_with("{vocative}")
		or template_text.begins_with("{vocative_lead}")
	)

	var re: RegEx = _get_token_re()
	var matches: Array[RegExMatch] = re.search_all(template_text)
	var out: String = ""
	if matches.is_empty():
		out = template_text
	else:
		var parts := PackedStringArray()
		var cursor: int = 0
		for m in matches:
			var s_idx: int = m.get_start()
			var e_idx: int = m.get_end()
			if s_idx > cursor:
				parts.append(template_text.substr(cursor, s_idx - cursor))
			var tok_name: String = m.get_string(1)
			if norm_subs.has(tok_name):
				parts.append(str(norm_subs[tok_name]))
			else:
				parts.append(m.get_string(0))
			cursor = e_idx
		if cursor < template_text.length():
			parts.append(template_text.substr(cursor))
		out = "".join(parts)

	# Clean up any accidental orphan leading commas or double spaces when {vocative}/{vocative_lead} == "".
	if out.begins_with(", "):
		out = out.substr(2)
	while out.contains("  "):
		out = out.replace("  ", " ")
	out = out.replace(", .", ".").replace(", ?", "?").replace(", !", "!").replace("\", \"", "\"")

	if starts_with_addr and not out.is_empty():
		out = _capitalize_start(out)
	out = _capitalize_sentence_boundaries(out)
	return out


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
	var locale_code: String = str(locale_opts.get("locale", lines_doc.get("locale", "en" if mode == "vocative_en" else "vi")))
	var band: String = attitude_band(gd, int(npc.get("attitude", 0)))
	var tone: String = tone_of(gd, npc, lines_doc)
	var seniority: String = seniority_of(gd, db, npc, player)
	var forms: Dictionary = address_forms(gd, db, npc, player, band, tone, seniority, lines_doc, locale_opts)

	var variants: Array = []
	var chosen_key: String = ""
	var fallback_level: int = 4

	var cast_key: String = str(npc.get("cast_key", ""))
	var has_person_lines: bool = false
	if cast_key != "":
		var pl: Dictionary = Dictionary(lines_doc.get("person_lines", {}))
		var p_verb: Dictionary = Dictionary(Dictionary(pl.get(cast_key, {})).get(verb_id, {}))
		var p_res: Variant = p_verb.get(result, [])
		if typeof(p_res) == TYPE_ARRAY and not (p_res as Array).is_empty():
			variants = p_res as Array
			chosen_key = "person:%s" % cast_key
			fallback_level = 0
			has_person_lines = true

	# Living-world reactive dialogue (bond_lines & world_flag_lines) when live WorldDB context matches.
	if bool(locale_opts.get("reactive_context", true)) and db != null and result == "accept":
		if verb_id == "greet":
			var who_key_r: String = str(npc.get("id", cast_key))
			var allow_reactive: bool = (not has_person_lines) or (RngUtils.keyed_index(TextNorm.to_nfc("react_slot|%d|%d|%s|%s" % [seed_val, season_idx, who_key_r, verb_id]), 2) == 1)
			if allow_reactive:
				var bond_reply: Dictionary = pick_bond_reaction(gd, db, npc, player, verb_id, result, subs, seed_val, season_idx, lines_doc, locale_opts)
				if not bond_reply.is_empty():
					return bond_reply
				var world_reply: Dictionary = pick_world_reaction(gd, db, npc, player, verb_id, result, subs, seed_val, season_idx, lines_doc, locale_opts)
				if not world_reply.is_empty():
					return world_reply
		elif verb_id == "about" and not has_person_lines:
			if str(locale_opts.get("target_cast_key", "")).strip_edges() != "":
				var about_bond: Dictionary = pick_bond_reaction(gd, db, npc, player, verb_id, result, subs, seed_val, season_idx, lines_doc, locale_opts)
				if not about_bond.is_empty():
					return about_bond
		elif verb_id == "news" and not has_person_lines:
			var has_explicit_rumour: bool = (subs.has("rumour") and str(subs["rumour"]).strip_edges() != "") \
				or (subs.has("{rumour}") and str(subs["{rumour}"]).strip_edges() != "")
			if not has_explicit_rumour:
				var news_world: Dictionary = pick_world_reaction(gd, db, npc, player, verb_id, result, subs, seed_val, season_idx, lines_doc, locale_opts)
				if not news_world.is_empty():
					return news_world

	if variants.is_empty():
		var res_map: Dictionary = Dictionary(Dictionary(lines_doc.get("lines", {})).get(verb_id, {})).get(result, {})
		var candidates: Array = [
			["%s:%s:%s" % [tone, band, seniority], 1],
			["%s:%s" % [tone, band], 2],
			[band, 3],
			["generic", 4],
		]
		for cand in candidates:
			var k: String = str(cand[0])
			var arr: Variant = res_map.get(k, [])
			if typeof(arr) == TYPE_ARRAY and not (arr as Array).is_empty():
				variants = arr as Array
				chosen_key = k
				fallback_level = int(cand[1])
				break

	var raw_text: String = ""
	var variant_idx: int = 0
	if not variants.is_empty():
		var who_key: String = str(npc.get("id", cast_key))
		var nfc_key: String = TextNorm.to_nfc("%d|%d|%s|%s|%s|%s" % [seed_val, season_idx, who_key, verb_id, result, chosen_key])
		variant_idx = RngUtils.keyed_index(nfc_key, variants.size())
		raw_text = str(variants[variant_idx])
	else:
		chosen_key = "fallback_empty"
		var default_empty: String = "{npc} gives a quiet nod." if mode == "vocative_en" else "{npc} khẽ gật đầu."
		raw_text = str(locale_opts.get("fallback_empty", lines_doc.get("fallback_empty", default_empty)))

	var full_subs: Dictionary = _default_tokens(gd, db, npc, player, forms, lines_doc, locale_opts)
	for k in subs.keys():
		var ks: String = str(k)
		var tok: String = ks if (ks.begins_with("{") and ks.ends_with("}")) else ("{" + ks + "}")
		full_subs[tok] = str(subs[k])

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
		if not (raw_e is Dictionary):
			continue
		var ed: Dictionary = raw_e as Dictionary
		var raw_text: String = str(ed.get("text", "")).strip_edges()
		if raw_text == "":
			continue
		var verbs: Array = Array(ed.get("verbs", []))
		if not verbs.is_empty() and not verbs.has(verb_id):
			continue
		var results: Array = Array(ed.get("results", []))
		if not results.is_empty() and not results.has(result):
			continue
		if not _world_flags_match(db, Array(ed.get("requires_flags", [])), Array(ed.get("forbidden_flags", [])), season_idx, true):
			continue
		var sect_keys: Array = Array(ed.get("sect_keys", []))
		if not sect_keys.is_empty() and (npc_sect_key == "" or not sect_keys.has(npc_sect_key)):
			continue
		var reg_ids: Array = Array(ed.get("region_ids", []))
		if not reg_ids.is_empty() and not _region_list_matches(reg_ids, npc_reg_tokens):
			continue
		var tones: Array = Array(ed.get("tones", []))
		if not tones.is_empty() and not tones.has(tone):
			continue
		matches.append(ed)

	if matches.is_empty():
		return {}

	var who_key: String = str(npc.get("id", npc.get("cast_key", "")))
	var nfc_key: String = TextNorm.to_nfc("wfl|%d|%d|%s|%s|%s" % [seed_val, season_idx, who_key, verb_id, result])
	var idx: int = RngUtils.keyed_index(nfc_key, matches.size())
	var chosen: Dictionary = matches[idx] as Dictionary
	var chosen_id: String = str(chosen.get("id", str(idx))).strip_edges()
	if chosen_id == "":
		chosen_id = str(idx)

	var reply: Dictionary = _render_authored_reply(
		gd, db, npc, player, lines_doc, locale_opts, tone,
		str(chosen.get("text", "")), subs, "world_flag:" + chosen_id, -1, idx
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
		var raw_text: String = str(ed.get("text", "")).strip_edges()
		if raw_text == "":
			continue
		var target_ck: String = str(ed.get("target_cast_key", "")).strip_edges()
		if target_ck == "" or target_ck == npc_cast_key:
			continue
		if filter_target_ck != "" and target_ck != filter_target_ck:
			continue
		if not tied_cast.has(target_ck):
			continue
		var verbs: Array = Array(ed.get("verbs", []))
		if not verbs.is_empty() and not verbs.has(verb_id):
			continue
		var results: Array = Array(ed.get("results", []))
		if not results.is_empty() and not results.has(result):
			continue
		var speaker_sects: Array = Array(ed.get("speaker_sect_keys", ed.get("sect_keys", [])))
		if not speaker_sects.is_empty() and (npc_sect_key == "" or not speaker_sects.has(npc_sect_key)):
			continue
		var reg_ids: Array = Array(ed.get("region_ids", []))
		if not reg_ids.is_empty() and not _region_list_matches(reg_ids, npc_reg_tokens):
			continue
		var tones: Array = Array(ed.get("tones", []))
		if not tones.is_empty() and not tones.has(tone):
			continue
		var req_flags: Array = Array(ed.get("requires_flags", []))
		var forb_flags: Array = Array(ed.get("forbidden_flags", []))
		if (not req_flags.is_empty() or not forb_flags.is_empty()) and not _world_flags_match(db, req_flags, forb_flags, season_idx, false):
			continue
		var bundle: Dictionary = tied_cast[target_ck] as Dictionary
		var tie_kinds: Array = Array(ed.get("tie_kinds", []))
		if tie_kinds.is_empty():
			continue
		if not _tie_matches_kinds(ties_cfg, bundle.tie as Dictionary, player_id, str(bundle.pid), tie_kinds, season_idx):
			continue
		matches.append({"entry": ed, "target_person": bundle.person})

	if matches.is_empty():
		return {}

	var who_key: String = str(npc.get("id", npc_cast_key))
	var nfc_key: String = TextNorm.to_nfc("bl|%d|%d|%s|%s|%s" % [seed_val, season_idx, who_key, verb_id, result])
	var idx: int = RngUtils.keyed_index(nfc_key, matches.size())
	var picked: Dictionary = matches[idx] as Dictionary
	var chosen: Dictionary = picked.entry as Dictionary
	var target_person: Dictionary = picked.target_person as Dictionary
	var chosen_id: String = str(chosen.get("id", str(idx))).strip_edges()
	if chosen_id == "":
		chosen_id = str(idx)

	var eff_subs: Dictionary = subs.duplicate(false)
	var has_target: bool = (eff_subs.has("target") and str(eff_subs["target"]).strip_edges() != "") \
		or (eff_subs.has("{target}") and str(eff_subs["{target}"]).strip_edges() != "")
	if not has_target:
		var t_name: String = str(target_person.get("name", "")).strip_edges()
		if t_name != "":
			eff_subs["{target}"] = t_name

	var reply: Dictionary = _render_authored_reply(
		gd, db, npc, player, lines_doc, locale_opts, tone,
		str(chosen.get("text", "")), eff_subs, "bond:" + chosen_id, -1, idx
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
		if rid_str == "" or excl_set.has(rid_str):
			continue
		var txt: String = str(ed.get("text", "")).strip_edges()
		if txt == "":
			continue
		var req_sect: String = str(ed.get("sect_key", "")).strip_edges()
		var req_reg_raw: Variant = ed.get("region_id", null)
		var req_reg: String = _norm_region_token(req_reg_raw)
		var loc_match: bool = false
		if req_sect != "" and npc_sect_key == req_sect:
			loc_match = true
		if req_reg != "" and npc_reg_tokens.has(req_reg):
			loc_match = true
		if req_sect == "" and (req_reg == "" or req_reg == "0"):
			loc_match = true
		if not loc_match:
			continue
		if not _world_flags_match(db, Array(ed.get("requires_flags", [])), Array(ed.get("forbidden_flags", [])), season_idx, false):
			continue
		var st_id: String = str(ed.get("story_id", "")).strip_edges()
		if st_id != "" and _is_story_closed(db, st_id):
			continue
		matches.append(ed)

	if matches.is_empty():
		return {}

	var who_key: String = str(npc.get("id", npc.get("cast_key", "")))
	var nfc_key: String = TextNorm.to_nfc("rr|%d|%d|%s|%d" % [seed_val, season_idx, who_key, exclude_ids.size()])
	var idx: int = RngUtils.keyed_index(nfc_key, matches.size())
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


static func _render_authored_reply(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	lines_doc: Dictionary,
	locale_opts: Dictionary,
	tone: String,
	raw_text: String,
	subs: Dictionary,
	chosen_key: String,
	fallback_level: int,
	variant_idx: int
) -> Dictionary:
	var mode: String = _address_mode(lines_doc, locale_opts)
	var locale_code: String = str(locale_opts.get("locale", lines_doc.get("locale", "en" if mode == "vocative_en" else "vi")))
	var band: String = attitude_band(gd, int(npc.get("attitude", 0)))
	var seniority: String = seniority_of(gd, db, npc, player)
	var forms: Dictionary = address_forms(gd, db, npc, player, band, tone, seniority, lines_doc, locale_opts)
	var full_subs: Dictionary = _default_tokens(gd, db, npc, player, forms, lines_doc, locale_opts)
	for k in subs.keys():
		var ks: String = str(k)
		var tok: String = ks if (ks.begins_with("{") and ks.ends_with("}")) else ("{" + ks + "}")
		full_subs[tok] = str(subs[k])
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
	if db == null:
		return ""
	var sid: String = str(npc.get("sect_id", "")).strip_edges()
	if sid == "":
		return ""
	return str(db.peek_record("sects", sid).get("key", "")).strip_edges()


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


static func _world_flags_match(db: WorldDB, req_flags: Array, forb_flags: Array, season_idx: int, require_non_empty: bool) -> bool:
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
	ties_cfg: Dictionary,
	rec: Dictionary,
	player_id: String,
	target_pid: String,
	tie_kinds: Array,
	season_idx: int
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
	if not doc_mode.is_empty():
		return doc_mode
	return "relational"


static func _lines_doc(gd: GameData, raw_lines: Variant) -> Dictionary:
	if raw_lines != null and typeof(raw_lines) == TYPE_DICTIONARY:
		return raw_lines as Dictionary
	if gd != null and gd.registry.has_file(LINES_FILE):
		return gd.file(LINES_FILE)
	return {}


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
	var d: Dictionary = entry as Dictionary if typeof(entry) == TYPE_DICTIONARY else {}
	return {"you": str(d.get("you", default_you)), "self": str(d.get("self", default_self))}


static func _gendered_pair(entry: Dictionary, player_female: bool, npc_female: bool, default_you: String, default_self: String) -> Dictionary:
	var you_key: String = "you_f" if player_female else "you_m"
	var self_key: String = "self_f" if npc_female else "self_m"
	return {
		"you": str(entry.get(you_key, entry.get("you", default_you))),
		"self": str(entry.get(self_key, entry.get("self", default_self))),
	}


static func _default_tokens(
	gd: GameData,
	db: WorldDB,
	npc: Dictionary,
	player: Dictionary,
	forms: Dictionary,
	lines_doc: Dictionary = {},
	locale_opts: Dictionary = {}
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
				var last_ev: Dictionary = evs[-1] as Dictionary
				if hist_resolver is Callable and (hist_resolver as Callable).is_valid():
					var resolved_h: String = str((hist_resolver as Callable).call(last_ev)).strip_edges()
					if not resolved_h.is_empty():
						history_line = resolved_h.trim_suffix(".")
				else:
					var raw_h: String = str(last_ev.get("text", "")).strip_edges()
					if not raw_h.is_empty():
						history_line = raw_h.trim_suffix(".")
	if place_name.is_empty():
		place_name = def_for.call("place")
	if sect_name.is_empty():
		sect_name = def_for.call("sect")

	var npc_name: String = str(npc.get("name", "")).strip_edges()
	if npc_name.is_empty():
		npc_name = def_for.call("npc")
	var player_name: String = str(player.get("name", "")).strip_edges()
	if player_name.is_empty():
		player_name = def_for.call("player")

	return {
		"{you}": str(forms.get("you", def_for.call("you"))),
		"{self}": str(forms.get("self", def_for.call("self"))),
		"{vocative}": str(forms.get("vocative", def_for.call("vocative"))),
		"{vocative_lead}": str(forms.get("vocative_lead", "")),
		"{npc}": npc_name,
		"{player}": player_name,
		"{realm}": realm_str,
		"{place}": place_name,
		"{sect}": sect_name,
		"{history}": history_line,
		"{rumour}": def_for.call("rumour"),
		"{target}": def_for.call("target"),
		"{item}": def_for.call("item"),
		"{amount}": def_for.call("amount"),
		"{lesson}": def_for.call("lesson"),
	}


## Capitalizes the first character of [param s] across ASCII and all 67 lowercase Vietnamese letters.
static func _capitalize_start(s: String) -> String:
	if s.is_empty():
		return s
	var ch: String = s.substr(0, 1)
	if _VI_CAP_FIRST.has(ch):
		return str(_VI_CAP_FIRST[ch]) + s.substr(1)
	return s


## Capitalizes the first letter immediately following sentence boundaries (". ", "? ", "! ", and ': "').
static func _capitalize_sentence_boundaries(s: String) -> String:
	if s.length() < 3:
		return s
	var chars := PackedStringArray()
	chars.resize(s.length())
	for i in s.length():
		chars[i] = s.substr(i, 1)
	var i: int = 0
	var n: int = chars.size()
	while i < n:
		var ch: String = chars[i]
		if (ch == "." or ch == "?" or ch == "!") and i + 2 < n and chars[i + 1] == " ":
			var target_idx: int = i + 2
			if chars[target_idx] == "\"" and target_idx + 1 < n:
				target_idx += 1
			if _VI_CAP_FIRST.has(chars[target_idx]):
				chars[target_idx] = str(_VI_CAP_FIRST[chars[target_idx]])
		elif ch == ":" and i + 3 < n and chars[i + 1] == " " and chars[i + 2] == "\"":
			var q_idx: int = i + 3
			if _VI_CAP_FIRST.has(chars[q_idx]):
				chars[q_idx] = str(_VI_CAP_FIRST[chars[q_idx]])
		i += 1
	return "".join(chars)
