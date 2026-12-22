class_name UiSymbols
extends RefCounted
## Pure UI inline symbol, realm crest, term-icon, and ornament registry backed by `assets/data/ui_symbols.json`.
## Zero gameplay/session/database imports (ADR-0006); all textures are cached lazily with zero per-frame allocation,
## and all paths are verified with [method ResourceLoader.exists] before use so broken paths never leak into BBCode.

const REGISTRY_PATH := "res://assets/data/ui_symbols.json"
const KIT_PATH := "res://assets/ui/kit.json"
const REALM_IDS := ["realm_luyen_khi", "realm_truc_co", "realm_ket_dan", "realm_nguyen_anh", "realm_hoa_than"]

const WINDOW_ICON_MAP := {
	"character": "win_character",
	"person": "win_character",
	"overview": "win_character",
	"inventory": "win_inventory",
	"bag": "win_inventory",
	"gear": "win_inventory",
	"relationships": "win_relationships",
	"ties": "win_relationships",
	"social": "win_relationships",
	"sect": "win_sect",
	"clan": "win_sect",
	"province": "win_provinces",
	"provinces": "win_provinces",
	"economy": "win_economy",
	"trade": "win_economy",
	"barter": "win_economy",
	"trade_goods": "win_economy",
	"quests": "win_quests",
	"quest": "win_quests",
	"journal": "win_quests",
	"rankings": "win_rankings",
	"leaderboard": "win_rankings",
	"news": "win_news",
	"chronicle": "win_news",
	"chronicles": "win_news",
	"places": "win_places",
	"place": "win_places",
	"world": "win_places",
	"travel": "win_places",
	"dao_do": "win_dao_do",
	"daodo": "win_dao_do",
	"abode": "win_abode",
	"cave_abode": "win_abode",
	"dong_phu": "win_abode",
	"codex": "win_codex",
	"thien_thu": "win_codex",
	"achievements": "win_codex",
	"beasts": "win_beasts",
	"beast": "win_beasts",
	"companions": "win_beasts",
	"insects": "win_beasts",
	"wiki": "win_wiki",
	"glossary": "win_wiki",
	"help": "win_wiki",
	"market": "bubble_market",
	"stall": "bubble_market",
	"refining": "building:artifact_forge",
	"alchemy": "sym_alchemy",
	"forge": "building:artifact_forge",
	"crafting": "building:artifact_forge",
	"talismans": "item:talisman_hoa_cau",
	"talisman": "item:talisman_hoa_cau",
	"auction": "sym_reward",
	"auction_house": "sym_reward",
	"tribulation": "sym_tribulation",
	"succession": "tp_than_hon",
	"reincarnation": "tp_than_hon",
	"karma": "tp_than_hon",
	"fight": "status_combat",
	"combat": "status_combat",
	"fight_prep": "status_combat",
	"event": "sym_event",
	"centre": "sym_event",
	"center": "sym_event",
	"world_legends": "badge_world_legends",
	"legends": "badge_world_legends",
	"character_finder": "badge_search_lens",
	"finder": "badge_search_lens",
	"observer": "seal_thien_dao",
	"biography": "badge_biography_scroll",
}

## Painted 128x128 RGBA UI icons for Observer Mode, God Mode (Thien Dao) & World Chronicle
## (`design/ux/observer-and-chronicle.md` Icon Registry, Art Bible §7.17 & §8.7).
const OBSERVER_UI_ICONS := {
	"badge_clock_pause": "res://assets/icons/ui/badge_clock_pause.png",
	"badge_clock_play": "res://assets/icons/ui/badge_clock_play.png",
	"badge_clock_step": "res://assets/icons/ui/badge_clock_step.png",
	"badge_clock_run_until": "res://assets/icons/ui/badge_clock_run_until.png",
	"badge_watch_star": "res://assets/icons/ui/badge_watch_star.png",
	"badge_watch_star_double": "res://assets/icons/ui/badge_watch_star_double.png",
	"badge_auto_pause_gear": "res://assets/icons/ui/badge_auto_pause_gear.png",
	"badge_world_legends": "res://assets/icons/ui/badge_world_legends.png",
	"seal_thien_dao": "res://assets/icons/ui/seal_thien_dao.png",
	"seal_sandbox": "res://assets/icons/ui/seal_sandbox.png",
	"badge_observer_eye": "res://assets/icons/ui/badge_observer_eye.png",
	"badge_biography_scroll": "res://assets/icons/ui/badge_biography_scroll.png",
	"badge_search_lens": "res://assets/icons/ui/badge_search_lens.png",
	"badge_war_banner": "res://assets/icons/ui/badge_war_banner.png",
	"badge_cat_death": "res://assets/icons/ui/badge_cat_death.png",
	"badge_cat_duel": "res://assets/icons/ui/badge_cat_duel.png",
	"badge_cat_relic": "res://assets/icons/ui/badge_cat_relic.png",
	"badge_cat_realm": "res://assets/icons/ui/badge_cat_realm.png",
	"badge_cat_bond": "res://assets/icons/ui/badge_cat_bond.png",
	"badge_cat_era": "res://assets/icons/ui/badge_cat_era.png",
	"badge_cat_travel": "res://assets/icons/ui/badge_cat_travel.png",
	"badge_cat_tribulation": "res://assets/icons/ui/badge_cat_tribulation.png",
	"badge_lock_brass": "res://assets/icons/ui/badge_lock_brass.png",
	"badge_warn_brass": "res://assets/icons/ui/badge_warn_brass.png",
	"badge_verdict_yes": "res://assets/icons/ui/badge_verdict_yes.png",
	"badge_verdict_no": "res://assets/icons/ui/badge_verdict_no.png",
	"badge_memorial_tablet": "res://assets/icons/ui/badge_memorial_tablet.png",
	"medal_observer_elite": "res://assets/icons/ui/medal_observer_elite.png",
}

## 12 circular carved-brass strategic map & observer medallions (256x256 RGBA, registered in `assets/ui/kit.json`).
const MEDALLION_UI_ICONS := {
	"medallion_battle_clash": "res://assets/icons/ui/medallion_battle_clash.png",
	"medallion_trade_flow": "res://assets/icons/ui/medallion_trade_flow.png",
	"medallion_prosperity": "res://assets/icons/ui/medallion_prosperity.png",
	"medallion_drama_climax": "res://assets/icons/ui/medallion_drama_climax.png",
	"medallion_breakthrough": "res://assets/icons/ui/medallion_breakthrough.png",
	"medallion_realm_power": "res://assets/icons/ui/medallion_realm_power.png",
	"medallion_divine_decree": "res://assets/icons/ui/medallion_divine_decree.png",
	"medallion_sect_politics": "res://assets/icons/ui/medallion_sect_politics.png",
	"medallion_legend_death": "res://assets/icons/ui/medallion_legend_death.png",
	"medallion_relic_spark": "res://assets/icons/ui/medallion_relic_spark.png",
	"medallion_auction_bell": "res://assets/icons/ui/medallion_auction_bell.png",
	"medallion_world_happenings": "res://assets/icons/ui/medallion_world_happenings.png",
}

## 12 wide painterly header & emergent-arc banners (960x260 RGBA, registered in `assets/ui/kit.json`).
const UI_BANNERS := {
	"thien_dao_header": "res://assets/art/ui_banners/thien_dao_header.png",
	"observer_chronicle_header": "res://assets/art/ui_banners/observer_chronicle_header.png",
	"observer_war_header": "res://assets/art/ui_banners/observer_war_header.png",
	"observer_economy_header": "res://assets/art/ui_banners/observer_economy_header.png",
	"arc_blood_vendetta": "res://assets/art/ui_banners/arc_blood_vendetta.png",
	"arc_forbidden_bond": "res://assets/art/ui_banners/arc_forbidden_bond.png",
	"arc_relic_scramble": "res://assets/art/ui_banners/arc_relic_scramble.png",
	"arc_mentor_betrayal": "res://assets/art/ui_banners/arc_mentor_betrayal.png",
	"arc_prodigy_rivalry": "res://assets/art/ui_banners/arc_prodigy_rivalry.png",
	"arc_sect_schism": "res://assets/art/ui_banners/arc_sect_schism.png",
	"arc_fallen_sect_revival": "res://assets/art/ui_banners/arc_fallen_sect_revival.png",
	"arc_hermit_inheritance": "res://assets/art/ui_banners/arc_hermit_inheritance.png",
}

## Maps emergent-arc family IDs (and common short aliases) to their painted 960x260 banner key.
const ARC_FAMILY_BANNER_MAP := {
	"blood_vendetta": "arc_blood_vendetta",
	"vendetta": "arc_blood_vendetta",
	"revenge": "arc_blood_vendetta",
	"forbidden_bond": "arc_forbidden_bond",
	"bond": "arc_forbidden_bond",
	"romance": "arc_forbidden_bond",
	"relic_scramble": "arc_relic_scramble",
	"relic": "arc_relic_scramble",
	"treasure_hunt": "arc_relic_scramble",
	"mentor_betrayal": "arc_mentor_betrayal",
	"betrayal": "arc_mentor_betrayal",
	"prodigy_rivalry": "arc_prodigy_rivalry",
	"rivalry": "arc_prodigy_rivalry",
	"sect_schism": "arc_sect_schism",
	"schism": "arc_sect_schism",
	"civil_war": "arc_sect_schism",
	"fallen_sect_revival": "arc_fallen_sect_revival",
	"sect_revival": "arc_fallen_sect_revival",
	"revival": "arc_fallen_sect_revival",
	"hermit_inheritance": "arc_hermit_inheritance",
	"inheritance": "arc_hermit_inheritance",
	"legacy": "arc_hermit_inheritance",
}

## Maps emergent-arc family IDs (and common short aliases) to their circular brass medallion key.
const ARC_FAMILY_MEDALLION_MAP := {
	"blood_vendetta": "medallion_battle_clash",
	"vendetta": "medallion_battle_clash",
	"revenge": "medallion_battle_clash",
	"forbidden_bond": "medallion_drama_climax",
	"bond": "medallion_drama_climax",
	"romance": "medallion_drama_climax",
	"relic_scramble": "medallion_relic_spark",
	"relic": "medallion_relic_spark",
	"treasure_hunt": "medallion_relic_spark",
	"mentor_betrayal": "medallion_drama_climax",
	"betrayal": "medallion_drama_climax",
	"prodigy_rivalry": "medallion_breakthrough",
	"rivalry": "medallion_breakthrough",
	"sect_schism": "medallion_sect_politics",
	"schism": "medallion_sect_politics",
	"civil_war": "medallion_sect_politics",
	"fallen_sect_revival": "medallion_sect_politics",
	"sect_revival": "medallion_sect_politics",
	"revival": "medallion_sect_politics",
	"hermit_inheritance": "medallion_relic_spark",
	"inheritance": "medallion_relic_spark",
	"legacy": "medallion_relic_spark",
}

const PLACE_KIND_MAP := {
	"sect": "win_sect",
	"sect_seat": "win_sect",
	"mountain": "win_sect",
	"peak": "win_sect",
	"market": "bubble_market",
	"trade_city": "bubble_market",
	"great_seat": "win_provinces",
	"city": "bubble_market",
	"town": "bubble_market",
	"abode": "bubble_abode",
	"cave": "bubble_abode",
	"ruin": "bubble_explore",
	"ruins": "bubble_explore",
	"wild": "bubble_explore",
	"wilds": "bubble_explore",
	"secret_realm": "bubble_explore",
	"dungeon": "bubble_explore",
	"village": "win_places",
	"settlement": "win_places",
}

static var _loaded: bool = false
static var _global_cb: bool = false
static var _symbols: Dictionary = {}
static var _cb_variants: Dictionary = {}
static var _term_icons: Dictionary = {}
static var _ornaments: Dictionary = {}
static var _medallions: Dictionary = {}
static var _banners: Dictionary = {}
static var _tex_cache: Dictionary = {}

static var _re_sym_colon: RegEx = null
static var _re_sym_under: RegEx = null
static var _re_tag_wrap: RegEx = null
static var _re_delta: RegEx = null
static var _re_keywords: Array = []  # Array of [RegEx, String]


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(REGISTRY_PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REGISTRY_PATH))
		if parsed is Dictionary:
			var d: Dictionary = parsed as Dictionary
			_symbols = Dictionary(d.get("symbols", {}))
			_cb_variants = Dictionary(d.get("cb_variants", {}))
			_term_icons = Dictionary(d.get("term_icons", {}))
			_ornaments = Dictionary(d.get("ornaments", {}))
	for k in OBSERVER_UI_ICONS:
		if not _symbols.has(k):
			_symbols[k] = OBSERVER_UI_ICONS[k]
	if FileAccess.file_exists(KIT_PATH):
		var kit_parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(KIT_PATH))
		if kit_parsed is Dictionary:
			var kd: Dictionary = kit_parsed as Dictionary
			var med_raw: Variant = kd.get("medallions", {})
			if med_raw is Dictionary:
				for mk in med_raw:
					var mv: Variant = (med_raw as Dictionary)[mk]
					var mp: String = str(mv.get("file", "")) if mv is Dictionary else str(mv)
					if mp != "":
						var mkey: String = str(mk).strip_edges().to_lower()
						_medallions[mkey] = mp
						if ResourceLoader.exists(mp):
							_symbols[mkey] = mp
			var ban_raw: Variant = kd.get("banners", {})
			if ban_raw is Dictionary:
				for bk in ban_raw:
					var bv: Variant = (ban_raw as Dictionary)[bk]
					var bp: String = str(bv.get("file", "")) if bv is Dictionary else str(bv)
					if bp != "":
						_banners[str(bk).strip_edges().to_lower()] = bp
	for mk in MEDALLION_UI_ICONS:
		var mp: String = str(MEDALLION_UI_ICONS[mk])
		if not _medallions.has(mk):
			_medallions[mk] = mp
		if not _symbols.has(mk) and ResourceLoader.exists(mp):
			_symbols[mk] = mp
	for bk in UI_BANNERS:
		if not _banners.has(bk):
			_banners[bk] = UI_BANNERS[bk]


static func _ensure_regexes() -> void:
	if _re_sym_colon != null:
		return
	_re_sym_colon = RegEx.new()
	_re_sym_colon.compile("\\{sym:([A-Za-z0-9_:\\-]+)\\}")
	_re_sym_under = RegEx.new()
	_re_sym_under.compile("\\{sym_([A-Za-z0-9_]+)\\}")
	_re_tag_wrap = RegEx.new()
	_re_tag_wrap.compile("\\{(good|bad|gold|b):([^{}]*)\\}")
	_re_delta = RegEx.new()
	_re_delta.compile("(?<![A-Za-z0-9])(\\+\\d+(?:[.,]\\d+)?%?|[-−]\\d+(?:[.,]\\d+)?%?|▲\\s*\\d*(?:[.,]\\d+)?%?|▼\\s*\\d*(?:[.,]\\d+)?%?|×\\d+(?:[.,]\\d+)?)")
	var specs: Array = [
		["linh\\s+thạch|spirit\\s+stone|\\blt\\b", "linh_thach"],
		["tu\\s+vi|cultivation", "tu_vi"],
		["thọ\\s+nguyên|lifespan", "tho_nguyen"],
		["danh\\s+vọng|renown", "renown"],
		["công\\s+hiến|contribution", "sect_contrib"],
		["khí\\s+huyết|\\bhp\\b|vitality|health", "sym_hp"],
		["linh\\s+lực|spiritual\\s+power|\\bqi\\b", "sym_qi"],
		["thần\\s+thức|divine\\s+sense", "sym_than_thuc"],
		["tâm\\s+ma|heart\\s+demon", "sym_heart_demon"],
		["đan\\s+độc|pill\\s+toxicity", "sym_dan_doc"],
		["khí\\s+vận|fortune", "tp_khi_van"],
		["ngộ\\s+tính|comprehension", "tp_ngo_tinh"],
		["căn\\s+cốt|physique", "tp_can_cot"],
		["thần\\s+hồn|\\bsoul\\b", "tp_than_hon"],
		["đạo\\s+tâm|dao\\s+heart", "tp_dao_tam"],
		["mị\\s+lực|presence", "tp_mi_luc"],
		["\\batk\\b|tấn\\s+công", "sym_atk"],
		["\\bdef\\b|phòng\\s+thủ", "sym_def"],
		["\\bmùa\\b|\\bseason\\b", "sym_time"],
	]
	_re_keywords = []
	for sp in specs:
		var re := RegEx.new()
		re.compile("(?i)(?:" + str(sp[0]) + ")")
		_re_keywords.append([re, str(sp[1])])


static func _asset_exists(p: String) -> bool:
	return p != "" and (ResourceLoader.exists(p) or FileAccess.file_exists(p))


static func _first_existing(candidates: Array[String]) -> String:
	for p in candidates:
		if _asset_exists(p):
			return p
	return ""


static func _load_texture(p: String) -> Texture2D:
	if p == "":
		return null
	if _tex_cache.has(p):
		return _tex_cache[p] as Texture2D
	var loaded: Texture2D = null
	if ResourceLoader.exists(p, "Texture2D"):
		loaded = load(p) as Texture2D
	if loaded == null and FileAccess.file_exists(p):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(p))
		if img != null and not img.is_empty():
			loaded = ImageTexture.create_from_image(img)
	if loaded != null:
		_tex_cache[p] = loaded
	return loaded


## Sets the global red-green colourblind flag honored by all [UiSymbols] helpers when [param cb] is omitted.
static func set_colourblind(on: bool) -> void:
	_global_cb = on


## True when global red-green colourblind mode is active.
static func is_colourblind() -> bool:
	return _global_cb


static func _resolve_cb(cb: Variant) -> bool:
	return (cb as bool) if cb is bool else _global_cb


## Resolves a static registry ID or dynamic prefixed ID (`elem:`, `realm:`, `trait:`, `building:`, `status:`,
## `buff:`, `debuff:`, `stance:`, `counter:`, `effect:`, `ward:`, `good:`, `item:`, `art:`, `tech:`, `insect:`,
## `place_kind:`, `gp:`) to a verified `res://` path, or `""` if missing. Honours colourblind swap when [param cb]
## is true (or when [param cb] is `null` and [method is_colourblind] is true).
static func path(id: String, cb: Variant = null) -> String:
	_ensure_loaded()
	var use_cb: bool = _resolve_cb(cb)
	var key: String = id.strip_edges().to_lower()
	if key == "":
		return ""
	if use_cb and _cb_variants.has(key):
		var cbp: String = str(_cb_variants[key])
		if _asset_exists(cbp):
			return cbp
	if _symbols.has(key):
		var sp: String = str(_symbols[key])
		return sp if _asset_exists(sp) else ""
	if _medallions.has(key):
		var mp: String = str(_medallions[key])
		return mp if _asset_exists(mp) else ""
	var colon: int = key.find(":")
	if colon > 0:
		var prefix: String = key.substr(0, colon)
		var raw_slug: String = key.substr(colon + 1).strip_edges()
		if raw_slug == "":
			return ""
		var slug: String = raw_slug.replace("-", "_")
		match prefix:
			"elem":
				return path("elem_" + slug, use_cb)
			"realm":
				if slug.is_valid_int():
					return path(realm_id(int(slug)), use_cb)
				var by_txt: String = realm_id_from_text(raw_slug)
				return path(by_txt if by_txt != "" else ("realm_" + slug), use_cb)
			"trait":
				return _first_existing(["res://assets/icons/traits/%s.png" % slug])
			"building":
				return _first_existing(["res://assets/icons/buildings/%s.png" % slug])
			"status":
				return _first_existing([
					"res://assets/icons/status/status_%s.png" % slug,
					"res://assets/icons/status/%s.png" % slug,
					"res://assets/icons/ui/status_%s.png" % slug,
				])
			"buff":
				return _first_existing([
					"res://assets/icons/status/buff_%s.png" % slug,
					"res://assets/icons/status/%s.png" % slug,
				])
			"debuff":
				return _first_existing([
					"res://assets/icons/status/debuff_%s.png" % slug,
					"res://assets/icons/status/%s.png" % slug,
				])
			"stance":
				return _first_existing(["res://assets/icons/status/stance_%s.png" % slug])
			"counter":
				return _first_existing(["res://assets/icons/status/counter_%s.png" % slug])
			"effect":
				return _first_existing(["res://assets/icons/status/effect_%s.png" % slug])
			"ward":
				return _first_existing([
					"res://assets/icons/wards/ward_%s.png" % slug,
					"res://assets/icons/wards/%s.png" % slug,
				])
			"good", "trade_good":
				return _first_existing([
					"res://assets/icons/trade_goods/%s.png" % slug,
					"res://assets/icons/trade_goods/class_%s.png" % slug,
				])
			"item":
				return _first_existing(["res://assets/icons/items/%s.png" % slug])
			"art":
				return _first_existing([
					"res://assets/icons/arts/art_%s.png" % slug,
					"res://assets/icons/arts/%s.png" % slug,
				])
			"tech":
				return _first_existing([
					"res://assets/icons/techniques/tech_%s.png" % slug,
					"res://assets/icons/techniques/%s.png" % slug,
				])
			"insect":
				return _first_existing(["res://assets/icons/insects/%s.png" % slug])
			"place_kind":
				var pk_id: String = str(PLACE_KIND_MAP.get(slug, "win_places"))
				return path(pk_id, use_cb)
			"gp":
				var bpath: String = _first_existing(["res://assets/icons/buildings/%s.png" % slug])
				return bpath if bpath != "" else path("prov_dev", use_cb)
			"tie":
				return path("tie_" + slug, use_cb)
			"win":
				var wid: String = window_icon_id(slug)
				return path(wid, use_cb) if wid != "" else ""
			"sym":
				var s1: String = path("sym_" + slug, use_cb)
				return s1 if s1 != "" else path(slug, use_cb)
	return ""


## Returns the cached [Texture2D] for symbol [param id] (honouring [param cb] or global colourblind state).
## When missing, returns [method PlaceholderArt.texture] if [param fallback_placeholder] is `true`, otherwise `null`.
static func tex(id: String, cb: Variant = null, fallback_placeholder: bool = false) -> Texture2D:
	var p: String = path(id, cb)
	if p == "":
		return PlaceholderArt.texture() if fallback_placeholder else null
	var loaded: Texture2D = _load_texture(p)
	if loaded == null and fallback_placeholder:
		return PlaceholderArt.texture()
	return loaded


## Returns the cached painted [Texture2D] for [param id], falling back cleanly to [method PlaceholderArt.texture]
## whenever the symbol or texture file is missing (never returning a raw Unicode dingbat string for chrome).
static func tex_or_placeholder(id: String, cb: Variant = null) -> Texture2D:
	return tex(id, cb, true)


## Returns the cached painted [Texture2D] for an Observer/Chronicle/Sandbox icon key, falling back cleanly
## to [method PlaceholderArt.texture] if missing.
static func observer_tex(id: String, cb: Variant = null) -> Texture2D:
	return tex_or_placeholder(id, cb)


## Returns the canonical list of all Observer/Chronicle/Sandbox UI icon keys registered in [UiSymbols].
static func observer_icon_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in OBSERVER_UI_ICONS:
		out.append(str(k))
	return out


## Returns the canonical list of all 12 circular brass strategic medallion IDs registered in [UiSymbols].
static func medallion_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in MEDALLION_UI_ICONS:
		out.append(str(k))
	return out


## Returns the canonical list of all 12 wide painterly UI header and emergent-arc banner IDs registered in [UiSymbols].
static func banner_ids() -> PackedStringArray:
	var out := PackedStringArray()
	for k in UI_BANNERS:
		out.append(str(k))
	return out


## Resolves a wide painterly banner [param banner_id] (e.g. `"thien_dao_header"`, `"arc_blood_vendetta"`) to a
## verified `res://assets/art/ui_banners/*.png` path, or `""` when missing.
static func banner_path(banner_id: String) -> String:
	_ensure_loaded()
	var key: String = banner_id.strip_edges().to_lower().replace("-", "_")
	if key == "":
		return ""
	if _banners.has(key):
		var bp: String = str(_banners[key])
		if _asset_exists(bp):
			return bp
	if not key.begins_with("arc_") and _banners.has("arc_" + key):
		var ap: String = str(_banners["arc_" + key])
		if _asset_exists(ap):
			return ap
	var direct: String = "res://assets/art/ui_banners/%s.png" % key
	if _asset_exists(direct):
		return direct
	return ""


## Returns the statically cached wide painterly [Texture2D] for [param banner_id], falling back cleanly to
## [param fallback_id] (default `"observer_chronicle_header"`) and [method PlaceholderArt.texture] if unavailable.
static func banner_tex(banner_id: String, fallback_id: String = "observer_chronicle_header") -> Texture2D:
	var p: String = banner_path(banner_id)
	if p == "" and fallback_id != "":
		p = banner_path(fallback_id)
	var loaded: Texture2D = _load_texture(p) if p != "" else null
	if loaded == null and fallback_id != "":
		var fp: String = banner_path(fallback_id)
		if fp != "" and fp != p:
			loaded = _load_texture(fp)
	if loaded == null and fallback_id != "":
		return PlaceholderArt.texture()
	return loaded


static func _normalize_arc_family_key(family_id: String) -> String:
	var key: String = family_id.strip_edges().to_lower().replace("-", "_").replace(" ", "_")
	if key.begins_with("arc_"):
		key = key.substr(4)
	return key


## Returns the statically cached wide painterly banner [Texture2D] for emergent arc family [param family_id]
## (e.g. `"blood_vendetta"`, `"sect_schism"`), falling back cleanly to `"observer_chronicle_header"`.
static func arc_family_banner_tex(family_id: String) -> Texture2D:
	var key: String = _normalize_arc_family_key(family_id)
	var mapped: String = str(ARC_FAMILY_BANNER_MAP.get(key, "arc_" + key if key != "" else ""))
	return banner_tex(mapped, "observer_chronicle_header")


## Returns the statically cached circular carved-brass medallion [Texture2D] for emergent arc family [param family_id],
## falling back cleanly to `"medallion_world_happenings"` and [method PlaceholderArt.texture] if unavailable.
static func arc_family_medallion_tex(family_id: String) -> Texture2D:
	var key: String = _normalize_arc_family_key(family_id)
	var med_id: String = str(ARC_FAMILY_MEDALLION_MAP.get(key, "medallion_drama_climax" if key != "" else "medallion_world_happenings"))
	var loaded: Texture2D = tex(med_id, null, false)
	if loaded != null:
		return loaded
	return tex_or_placeholder("medallion_world_happenings")


## Returns a shallow copy of all registered medallion paths (`id -> res:// path`) for test validation.
static func all_medallion_paths() -> Dictionary:
	_ensure_loaded()
	return _medallions.duplicate()


## Returns a shallow copy of all registered banner paths (`id -> res:// path`) for test validation.
static func all_banner_paths() -> Dictionary:
	_ensure_loaded()
	return _banners.duplicate()


## Resolves the verified `res://` path for ornament [param id] (supports both 1x/2x kit dicts and single-scale
## seals/watermarks such as `seal_jade`, `seal_vermilion`, and `watermark_bagua`), or `""` when missing.
static func ornament_path(id: String, one_x: bool = true) -> String:
	_ensure_loaded()
	var key: String = id.strip_edges().to_lower()
	if key == "" or not _ornaments.has(key):
		return ""
	var raw: Variant = _ornaments[key]
	var p: String = ""
	if raw is String:
		p = str(raw)
	elif raw is Dictionary:
		var entry: Dictionary = raw as Dictionary
		p = str(entry.get("1x" if one_x else "2x", entry.get("2x" if one_x else "1x", "")))
	return p if (p != "" and ResourceLoader.exists(p)) else ""


## Returns true when ornament [param id] is registered in `ui_symbols.json` and its texture exists on disk.
static func has_ornament(id: String) -> bool:
	return ornament_path(id, true) != ""


## Returns the cached [Texture2D] for ornament [param name] at 1x ([param one_x] true) or 2x scale.
static func ornament_tex(name: String, one_x: bool = true) -> Texture2D:
	var p: String = ornament_path(name, one_x)
	if p == "":
		return null
	if _tex_cache.has(p):
		return _tex_cache[p] as Texture2D
	var loaded: Texture2D = load(p) as Texture2D
	if loaded != null:
		_tex_cache[p] = loaded
	return loaded


## Alias of [method ornament_tex] returning the cached [Texture2D] for registered ornament [param id].
static func ornament_texture(id: String, one_x: bool = true) -> Texture2D:
	return ornament_tex(id, one_x)


## Returns the 5-tier Dota-2-medal-inspired portrait frame ornament (`frame_portrait_realm_0`..`4`) matching
## [param realm_index], falling back cleanly to `frame_portrait_hero` when [param realm_index] is negative or missing.
static func portrait_frame_for_realm(realm_index: int) -> Texture2D:
	if realm_index >= 0:
		var idx: int = clampi(realm_index, 0, 4)
		var tier_tex: Texture2D = ornament_texture("frame_portrait_realm_%d" % idx)
		if tier_tex != null:
			return tier_tex
	return ornament_texture("frame_portrait_hero")


## Maps canonical realm index `0..4` to its crest symbol ID (`realm_luyen_khi`..`realm_hoa_than`).
static func realm_id(realm_index: int) -> String:
	return REALM_IDS[clampi(realm_index, 0, REALM_IDS.size() - 1)]


## Maps a Vietnamese/English/Chinese realm name or slug to its canonical crest symbol ID, or `""` if unrecognised.
static func realm_id_from_text(text: String) -> String:
	var t: String = text.strip_edges().to_lower()
	if t == "":
		return ""
	if (
		t.contains("hóa thần") or t.contains("hoa than") or t.contains("hoa_than")
		or t.contains("deity") or t.contains("transformation")
	):
		return "realm_hoa_than"
	if (
		t.contains("nguyên anh") or t.contains("nguyen anh") or t.contains("nguyen_anh")
		or t.contains("nascent")
	):
		return "realm_nguyen_anh"
	if (
		t.contains("kết đan") or t.contains("ket dan") or t.contains("ket_dan")
		or t.contains("kim đan") or t.contains("kim dan") or t.contains("core formation") or t.contains("golden core")
	):
		return "realm_ket_dan"
	if (
		t.contains("trúc cơ") or t.contains("truc co") or t.contains("truc_co")
		or t.contains("foundation")
	):
		return "realm_truc_co"
	if (
		t.contains("luyện khí") or t.contains("luyen khi") or t.contains("luyen_khi")
		or t.contains("qi refining") or t.contains("qi condensation")
	):
		return "realm_luyen_khi"
	return ""


static func _nonneg_realm_num(raw: Variant) -> int:
	if (raw is int or raw is float) and float(raw) >= 0.0:
		return clampi(int(raw), 0, REALM_IDS.size() - 1)
	return -1


## Resolves the canonical realm index (`0..4`) from a UI view or entity dictionary [param d], checking numeric
## `realm_index`, nested `talisman_pouch.realm_index`, nested `portrait.realm` / `portrait.realm_index`, and localized
## text fields (`realm_label`, `realm`, `stage`) separately via [method realm_id_from_text]. Returns clamped
## [param fallback_realm] when `fallback_realm >= 0`, or `-1` when unknown (never silently coercing unknown realms to `0`).
static func realm_index_of(d: Dictionary, fallback_realm: int = -1) -> int:
	if not d.is_empty():
		if d.has("realm_index"):
			var ri: int = _nonneg_realm_num(d["realm_index"])
			if ri >= 0:
				return ri
		var pouch_raw: Variant = d.get("talisman_pouch", null)
		if pouch_raw is Dictionary:
			var pouch: Dictionary = pouch_raw as Dictionary
			if pouch.has("realm_index"):
				var pri: int = _nonneg_realm_num(pouch["realm_index"])
				if pri >= 0:
					return pri
		var portrait_raw: Variant = d.get("portrait", null)
		if portrait_raw is Dictionary:
			var portrait: Dictionary = portrait_raw as Dictionary
			for pk in ["realm", "realm_index"]:
				if portrait.has(pk):
					var pv: Variant = portrait[pk]
					var p_idx: int = _nonneg_realm_num(pv)
					if p_idx >= 0:
						return p_idx
					if pv is String or pv is StringName:
						var ps: String = str(pv).strip_edges()
						if ps.is_valid_int() and int(ps) >= 0:
							return clampi(int(ps), 0, REALM_IDS.size() - 1)
						var prid: String = realm_id_from_text(ps)
						if prid != "":
							var pt_idx: int = REALM_IDS.find(prid)
							if pt_idx >= 0:
								return pt_idx
		for tk in ["realm_label", "realm", "stage"]:
			if d.has(tk):
				var tv: Variant = d[tk]
				if tv is String or tv is StringName:
					var rid: String = realm_id_from_text(str(tv))
					if rid != "":
						var t_idx: int = REALM_IDS.find(rid)
						if t_idx >= 0:
							return t_idx
	return clampi(fallback_realm, 0, REALM_IDS.size() - 1) if fallback_realm >= 0 else -1


## Returns the cached realm crest [Texture2D] for [param realm_index] (`0..4`).
static func realm_tex(realm_index: int) -> Texture2D:
	return tex(realm_id(realm_index))


## Maps a `ui_terms.json` term key or link kind to its canonical symbol ID, or `""` if none.
static func term_icon_id(term_key: String, kind: String = "") -> String:
	_ensure_loaded()
	var tk: String = term_key.strip_edges().to_lower()
	if tk != "" and _term_icons.has(tk):
		return str(_term_icons[tk])
	var kk: String = kind.strip_edges().to_lower()
	if kk != "" and _term_icons.has(kk):
		return str(_term_icons[kk])
	return ""


## Maps a window/screen kind slug (e.g. `"character"`, `"province"`, `"barter"`, `"tribulation"`) to its icon ID.
static func window_icon_id(win_kind: String) -> String:
	var k: String = win_kind.strip_edges().to_lower().replace("-", "_")
	if k == "":
		return ""
	if WINDOW_ICON_MAP.has(k):
		return str(WINDOW_ICON_MAP[k])
	if path("win_" + k) != "":
		return "win_" + k
	return ""


## Computes crisp inline icon pixel size for a given [param font_size] (`14..28` px, independent of `UiScale.factor()`).
static func icon_px(font_size: int) -> int:
	return clampi(roundi(float(font_size) * 1.15), 14, 28)


## Escapes `[` to `[lb]` so arbitrary localized or entity text can never inject BBCode tags.
static func escape_bbcode(s: String) -> String:
	return s.replace("[", "[lb]")


## Builds an inline `[img]` BBCode tag for symbol [param id] at [param px]×[param px], or `""` when missing.
static func bb(id: String, px: int = 18, cb: Variant = null) -> String:
	var p: String = path(id, cb)
	if p == "":
		return ""
	return "[img width=%d height=%d valign=center]%s[/img]" % [px, px, p]


## Returns WCAG-compliant positive semantic colour hex for parchment ([param on_paper]=true) or rosewood surfaces.
static func good_hex(on_paper: bool = true, cb: Variant = null) -> String:
	var use_cb: bool = _resolve_cb(cb)
	if on_paper:
		return "#1B5A8C" if use_cb else "#14523B"
	return "#5EC2F5" if use_cb else "#6BE87D"


## Returns WCAG-compliant negative semantic colour hex for parchment ([param on_paper]=true) or rosewood surfaces.
static func bad_hex(on_paper: bool = true, cb: Variant = null) -> String:
	var use_cb: bool = _resolve_cb(cb)
	if on_paper:
		return "#8F3500" if use_cb else "#84191B"
	return "#FF9E44" if use_cb else "#F07278"


## Returns Art Bible gilt/brass highlight hex (`#5E4316` gilt on parchment; `#C9A25A` brass on rosewood).
static func gilt_hex(on_paper: bool = true) -> String:
	return "#5E4316" if on_paper else "#C9A25A"


## Safely escapes `[` then expands `{sym:id}`, `{sym_id}`, `{good:...}`, `{bad:...}`, `{gold:...}`, and `{b:...}` tokens.
static func expand(raw: String, font_size: int = 15, on_paper: bool = true, cb: Variant = null) -> String:
	if raw == "":
		return ""
	_ensure_regexes()
	var use_cb: bool = _resolve_cb(cb)
	var px: int = icon_px(font_size)
	var out: String = escape_bbcode(raw)
	# Replace {sym:id} tokens (supports dynamic prefixes like {sym:elem:hoa})
	var m_col: RegExMatch = _re_sym_colon.search(out)
	while m_col != null:
		var sym_id: String = m_col.get_string(1)
		var repl: String = bb(sym_id, px, use_cb)
		out = out.substr(0, m_col.get_start()) + repl + out.substr(m_col.get_end())
		m_col = _re_sym_colon.search(out)
	# Replace L10N-safe {sym_id} tokens (tries sym_<id> first, then <id>)
	var m_und: RegExMatch = _re_sym_under.search(out)
	while m_und != null:
		var raw_id: String = m_und.get_string(1)
		var repl: String = bb("sym_" + raw_id, px, use_cb)
		if repl == "":
			repl = bb(raw_id, px, use_cb)
		out = out.substr(0, m_und.get_start()) + repl + out.substr(m_und.get_end())
		m_und = _re_sym_under.search(out)
	# Replace semantic formatting tags (innermost-first up to 3 passes for safe nesting)
	var g_hex: String = good_hex(on_paper, use_cb)
	var b_hex: String = bad_hex(on_paper, use_cb)
	var au_hex: String = gilt_hex(on_paper)
	for _pass in 3:
		var m_tag: RegExMatch = _re_tag_wrap.search(out)
		if m_tag == null:
			break
		while m_tag != null:
			var kind: String = m_tag.get_string(1)
			var inner: String = m_tag.get_string(2)
			var formatted: String = inner
			match kind:
				"good":
					formatted = "[color=%s]%s[/color]" % [g_hex, inner]
				"bad":
					formatted = "[color=%s]%s[/color]" % [b_hex, inner]
				"gold":
					formatted = "[color=%s]%s[/color]" % [au_hex, inner]
				"b":
					formatted = "[b]%s[/b]" % inner
			out = out.substr(0, m_tag.get_start()) + formatted + out.substr(m_tag.get_end())
			m_tag = _re_tag_wrap.search(out)
	return out


## Builds an inline `[img]` + escaped text BBCode snippet with optional [param color_hex].
static func stat_bb(
	id: String, text: String, font_size: int = 15, color_hex: String = "", cb: Variant = null
) -> String:
	var icon: String = bb(id, icon_px(font_size), cb)
	var escaped: String = escape_bbcode(text)
	var styled: String = ("[color=%s]%s[/color]" % [color_hex, escaped]) if color_hex != "" else escaped
	return ("%s %s" % [icon, styled]) if icon != "" else styled


## Paradox-style line decorator: delegates explicit `{sym:...}`/`{sym_*}` lines to [method expand], otherwise escapes
## BBCode, colours signed delta tokens (`+12%`, `-50`, `▲`, `▼`, `×1.25`), and prepends at most one matching stat icon.
static func auto_decorate_line(line: String, font_size: int = 14, on_paper: bool = true, cb: Variant = null) -> String:
	if line == "":
		return ""
	var use_cb: bool = _resolve_cb(cb)
	if (
		line.contains("{sym:") or line.contains("{sym_")
		or line.contains("{good:") or line.contains("{bad:")
		or line.contains("{gold:") or line.contains("{b:")
	):
		return expand(line, font_size, on_paper, use_cb)
	_ensure_regexes()
	var g_hex: String = good_hex(on_paper, use_cb)
	var b_hex: String = bad_hex(on_paper, use_cb)
	var escaped: String = escape_bbcode(line)
	# Detect leading/prominent resource or stat keyword (at most 1 icon so breakdown lines stay crisp, never cluttered)
	var lower_line: String = line.to_lower()
	var matched_id: String = ""
	for pair in _re_keywords:
		var kw_re: RegEx = pair[0] as RegEx
		if kw_re.search(lower_line) != null:
			matched_id = str(pair[1])
			break
	# Colour signed numeric deltas & trend arrows before prepending any [img] tag
	var out: String = ""
	var cursor: int = 0
	for m in _re_delta.search_all(escaped):
		var start_i: int = m.get_start()
		var end_i: int = m.get_end()
		out += escaped.substr(cursor, start_i - cursor)
		var tok: String = m.get_string(1)
		var col_hex: String = ""
		if tok.begins_with("+") or tok.begins_with("▲"):
			col_hex = g_hex
		elif tok.begins_with("-") or tok.begins_with("−") or tok.begins_with("▼"):
			col_hex = b_hex
		elif tok.begins_with("×"):
			var num_str: String = tok.substr(1).replace(",", ".")
			if num_str.is_valid_float():
				var v: float = float(num_str)
				if v > 1.0:
					col_hex = g_hex
				elif v < 1.0:
					col_hex = b_hex
		out += ("[color=%s]%s[/color]" % [col_hex, tok]) if col_hex != "" else tok
		cursor = end_i
	out += escaped.substr(cursor)
	if matched_id != "":
		var icon: String = bb(matched_id, icon_px(font_size), use_cb)
		if icon != "":
			return "%s %s" % [icon, out]
	return out


## Lightweight inline icon + [Label] chip for headers, tabs, and compact stat rows.
static func inline_chip(
	id: String, text: String, px: int = 18, cb: Variant = null, font_size: int = 0, text_col: Variant = null
) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 4)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = tex_or_placeholder(id, cb) if id.strip_edges() != "" else null
	if t != null:
		var tr := TextureRect.new()
		tr.texture = t
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		tr.custom_minimum_size = Vector2(px, px)
		tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(tr)
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if font_size > 0:
		l.add_theme_font_size_override(&"font_size", font_size)
	if text_col is Color:
		l.add_theme_color_override(&"font_color", text_col)
	row.add_child(l)
	row.accessibility_name = text
	return row


## Returns a shallow copy of the static `symbols` map (`id -> res:// path`) for test validation.
static func all_symbol_paths() -> Dictionary:
	_ensure_loaded()
	return _symbols.duplicate()


## Returns a shallow copy of the `cb_variants` map (`id -> res:// path`) for test validation.
static func all_cb_paths() -> Dictionary:
	_ensure_loaded()
	return _cb_variants.duplicate()


## Returns a deep copy of the scaled 1x/2x `ornaments` map (`name -> {1x, 2x}`) for test validation.
static func all_ornaments() -> Dictionary:
	_ensure_loaded()
	var out: Dictionary = {}
	for k in _ornaments:
		if _ornaments[k] is Dictionary:
			out[k] = (_ornaments[k] as Dictionary).duplicate(true)
	return out


## Returns a shallow copy of every registered ornament (`id -> res:// path`), including single-scale seals and watermarks.
static func all_ornament_paths(one_x: bool = true) -> Dictionary:
	_ensure_loaded()
	var out: Dictionary = {}
	for k in _ornaments:
		var ks: String = str(k)
		var raw: Variant = _ornaments[k]
		if raw is String:
			out[ks] = str(raw)
		elif raw is Dictionary:
			var entry: Dictionary = raw as Dictionary
			out[ks] = str(entry.get("1x" if one_x else "2x", entry.get("2x" if one_x else "1x", "")))
	return out
