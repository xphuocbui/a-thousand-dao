class_name WikiData
extends RefCounted
## The in-game wiki's content (design/ux/wiki.md), read from the data files only: glossary terms (ui_terms.json),
## traits (traits.json: personality, callings, fate, gained), realms (cultivation_realms.json), elements
## (character_elements.json) and tie kinds (ui_windows.json tie_kinds). No session state is read, so a view can be
## built at any time. Keys: "term:<id>", "trait:<id>", "realm:<index>", "element:<id>", "tie:<kind>",
## "item:<kind>_<template>" (the item templates with a painted icon: artifact bases, herbs, materials, pills, talismans,
## treasures); a bare term id (from a tooltip) resolves to "term:<id>". Entries carry "icon" (a res:// path or "").

const TRAIT_GROUPS := [
	["personality", "Personality traits"],
	["callings", "Callings"],
	["upbringing", "Upbringing"],
	["talent", "Talents"],
	["path", "Paths"],
	["lifestyle", "Lifestyles"],
	["health", "Health traits"],
	["coping", "Coping"],
	["fate", "Fate traits"],
	["gained", "Gained traits"],
]
const TRAIT_INDEX_PATH := "res://assets/icons/traits/index.json"
## Item templates by kind: [kind, data file, list key, category title] (the items with a painted icon,
## tools/asset-pipeline/icons/gen_item_icons.py).
const ITEM_GROUPS := [
	["artifact", "items_artifacts", "bases", "Artifacts"],
	["pill", "items_recipes", "recipes", "Pills"],
	["herb", "items_herbs", "herbs", "Herbs"],
	["material", "items_materials", "materials", "Materials"],
	["talisman", "crafting_talismans", "talismans", "Talismans"],
	["treasure", "items_treasures", "treasures", "Treasures"]
]

## Wave 2 (W2-14) supplemental Wiki guides & glossary terms localized via assets/data/l10n/{vi,en}/ui_terms.json.
const SUPPLEMENTAL_GUIDES := [
	{
		"id": "controls_shortcuts",
		"title_po_key": "ui.wiki.controls_shortcuts",
		"title": "Controls & Shortcuts",
		"summary": "Full keyboard reference for the Continent Map, Combat playback, Events, and quick save/load.",
		"body": "Map & Windows: C Character · I Inventory · R Relationships · S Sect · V Province (Person Verbs in Character) · J Quests · K Rankings · N News · P Places · D Đạo Đồ · A Cave Abode · X Codex · F1 Wiki · F Refining · B Beasts & Insects · E World Economy · O Outliner.\nNavigation & Saves: + / - / 0 Map Zoom / Fit · Enter End Turn · Space Pause/Resume Auto-Stepper · F5 Quick-Save · F9 Quick-Load (disabled in One Life) · Ctrl+S Save Menu · Ctrl+L Load Menu · Ctrl+F Search/Filter.\nCombat: 1–4 Playback Speed · Space Pause/Resume · Enter Start/Continue · S Resolve/Skip · L Fight Log · M Mute Audio · , / . Step Pulse Back/Forward.\nEvents & Tooltips: 1–9 Pick Choice · Enter Confirm · Q Pin Tooltip · Esc Close/Back.",
	},
	{
		"id": "combat_belt_pills",
		"title": "Combat Belt Pills (Đan Đai)",
		"summary": "Bind recovery elixirs in Fight Prep to trigger automatically mid-battle at critical HP or Linh Lực thresholds.",
		"body": "Before entering a duel, tribulation, or quest fight, bind an eligible healing or qi-recovery pill to your Combat Belt in Fight Prep. Once triggered mid-battle when your threshold is crossed, the pill fires immediately — restoring vitality or spiritual power at the cost of normal pill toxicity.",
	},
	{
		"id": "dao_do_respec",
		"title": "Đạo Đồ Leaf Respec (Tẩy Mạch)",
		"summary": "Refund outer leaf nodes, prunable subtrees, Side-Tree ranks, Cluster Masteries, or Way nodes using Tẩy Mạch Đan or Spirit Stones.",
		"body": "Outer leaf nodes and prunable subtrees on the Đạo Đồ, technique or artifact Side-Trees, Cluster Masteries, and within-Way leaf nodes can be refunded without disconnecting the rest of your path. Spend Tẩy Mạch Đan (Meridian-Cleansing Pill; 1× per leaf or 1–3× for a subtree) or [[linh_thach|spirit stones]] to reclaim your points and re-route your build. Tẩy Tủy Đan is reserved strictly for spiritual root purity.",
	},
	{
		"id": "alchemy_spirit_fields",
		"title": "Alchemy Cauldron & Spirit Fields",
		"summary": "Tend Spirit Fields in your Cave Abode and brew breakthroughs or combat pills in the Alchemy Cauldron.",
		"body": "Your [[dong_phu|cave abode]] pairs Spirit Fields (Linh Điền) with an Alchemy Cauldron. Plant seeds in bulk with Plant All, harvest ripe aged herbs each [[mua|season]], and brew recipes singly or across multi-season batches while monitoring fire stability and pill toxicity.",
	},
	{
		"id": "closed_door_stepper",
		"title": "Closed-Door Auto-Stepper",
		"summary": "Advance multiple seasons smoothly during closed-door retreats, pausing automatically on events or bottlenecks.",
		"body": "Start a multi-season Closed-Door Retreat or multi-season crafting job to step through quiet [[mua|seasons]] automatically. Press Space at any time to pause or resume stepping, or Esc to halt; the stepper pauses on its own whenever an event, realm [[binh_canh|bottleneck]], or threat requires your decision.",
	},
	{
		"id": "cultivator_aging",
		"title": "Cultivator Aging (3-Stage Portrait Arc)",
		"summary": "Cultivators pass through Youth (<24), Prime (24 up to 92% lifespan), and Old (>=92% lifespan, sticky).",
		"body": "Every cultivator ages across three visual stages tied to [[tho_nguyen|lifespan]]: Youth under age 24, Prime from age 24 up to 92% of their current [[canh_gioi|realm]] lifespan, and Old once they reach 92% of their lifespan. Entering the Old stage is sticky — a later [[dot_pha|breakthrough]] extends lifespan but preserves the weathered elder visage.",
	},
]

const SUPPLEMENTAL_TERMS := [
	{
		"id": "combat_belt_pills",
		"title": "Combat Belt Pill (Đan Đai)",
		"summary": "A recovery pill armed in Fight Prep that activates automatically during combat.",
		"body": "Armed before battle in Fight Prep, a Combat Belt Pill triggers once during the duel when your threshold is reached, restoring vitality or spiritual power and adding its usual pill toxicity.",
	},
	{
		"id": "tay_mach",
		"title": "Meridian Cleansing / Leaf Respec (Tẩy Mạch)",
		"summary": "Refunding a connectivity-safe leaf node, subtree, Side-Tree rank, Cluster Mastery, or Way node.",
		"body": "Refund any outer leaf node, prunable subtree, Side-Tree rank, Cluster Mastery, or within-Way leaf node without breaking tree connectivity by paying Tẩy Mạch Đan (Meridian-Cleansing Pill) or [[linh_thach|spirit stones]].",
	},
	{
		"id": "linh_dien",
		"title": "Spirit Field (Linh Điền)",
		"summary": "Cultivated herb plots inside your Cave Abode where spirit herbs age each season.",
		"body": "Spirit herbs grow and accumulate years only while planted in your [[dong_phu|cave abode]] Spirit Field. Harvest ripe herbs to supply the Alchemy Cauldron.",
	},
	{
		"id": "closed_door_stepper",
		"title": "Closed-Door Auto-Stepper",
		"summary": "Multi-season automatic turn advancement with Space pause/resume and automatic event stops.",
		"body": "Steps through quiet [[mua|seasons]] during retreats or multi-season jobs; press Space to pause or resume, and it halts automatically for events or [[binh_canh|bottlenecks]].",
	},
	{
		"id": "cultivator_aging",
		"title": "3-Stage Cultivator Aging",
		"summary": "Youth (<24), Prime (24 to <92% lifespan), and sticky Old (>=92% lifespan).",
		"body": "Tracks cultivator appearance across Youth (<24), Prime (24 until 92% of realm [[tho_nguyen|lifespan]]), and sticky Old (>=92% lifespan, retained even after a later [[dot_pha|breakthrough]]).",
	},
	{
		"id": "dao_nguyen",
		"title": "Dao Source (Đạo Nguyên)",
		"summary": "The root node at the centre of your Đạo Đồ from which every Dao path radiates.",
		"body": "Every cultivator's [[dao_do|Đạo Đồ]] begins at the Dao Source (Đạo Nguyên). All allocated nodes must trace an unbroken path back to this root.",
	},
]


static func _supplemental_entry(list_data: Array, entry_id: String) -> Dictionary:
	for raw in list_data:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == entry_id:
			return raw as Dictionary
	return {}

static var _trait_index_loaded: bool = false
static var _trait_index: Dictionary = {}
static var _item_icon_cache: Dictionary = {}  # "kind|id" -> res:// path or "placeholder" (locale-independent)
static var _trait_icon_cache: Dictionary = {}  # trait_id -> res:// path or "placeholder" (locale-independent)
static var _cache_locale: String = ""
static var _categories_cache: Array = []
static var _view_cache: Dictionary = {}


## Flushes the locale-keyed WikiData article and category caches (called on [signal Loc.locale_changed]).
static func clear_cache() -> void:
	_cache_locale = ""
	_categories_cache.clear()
	_view_cache.clear()


## Returns the locale code currently populating the WikiData cache (for live-switch verification).
static func cached_locale() -> String:
	return _cache_locale


static func _ensure_cache_locale(loc_code: String) -> void:
	if _cache_locale != loc_code:
		_cache_locale = loc_code
		_categories_cache.clear()
		_view_cache.clear()


static func _glossary_entry(gd: GameData, term_id: String) -> Dictionary:
	if gd == null or gd.registry == null or not gd.registry.has_file("glossary"):
		return {}
	for raw_t in Array(gd.file("glossary").get("terms", [])):
		if raw_t is Dictionary and str((raw_t as Dictionary).get("id", "")) == term_id:
			return raw_t as Dictionary
	return {}


static func _resolve_ui_term_field(
	l: Loc, rec_id: String, field: String, base_rec: Dictionary, fallback: String
) -> String:
	if l == null:
		return fallback
	var resolved: String = l.resolve_data("ui_terms", rec_id, field, base_rec, "en")
	if resolved.is_empty() or resolved.begins_with("[MISSING:"):
		return fallback
	return resolved


static func _resolve_opt(l: Loc, domain: String, rec_id: String, field: String, fallback: String) -> String:
	if l == null or domain == "" or rec_id == "" or field == "":
		return fallback
	var hit: String = l.resolve_optional_data(domain, rec_id, field)
	return hit if hit != "" else fallback


static func _resolve_trait_tier_names(l: Loc, tid: String, fallback_names: Array) -> Array:
	if l == null or tid == "":
		return fallback_names
	var doc: Dictionary = l.load_overlay_document("traits")
	var recs: Variant = doc.get("records", {})
	if recs is Dictionary and (recs as Dictionary).has(tid):
		var rec: Variant = (recs as Dictionary)[tid]
		if rec is Dictionary and (rec as Dictionary).get("tier_names") is Array:
			var arr: Array = (rec as Dictionary)["tier_names"] as Array
			if not arr.is_empty():
				return arr
	return fallback_names


static func _resolve_trait_name(gd: GameData, l: Loc, tid: String) -> String:
	if tid == "":
		return ""
	var ov: String = _resolve_opt(l, "traits", tid, "name", "")
	if ov != "":
		return ov
	if gd != null:
		for g in TRAIT_GROUPS:
			for t in Array(gd.file("traits").get(str(g[0]), [])):
				if t is Dictionary and str((t as Dictionary).get("id", "")) == tid:
					return str((t as Dictionary).get("name", tid))
	return tid


static func _localized_tie_gloss(l: Loc, tie_id: String, raw_en: String, title_vi: String) -> String:
	var key: String = "ui.char.tie_kind." + tie_id
	var gloss: String = raw_en
	if l != null and l.has_key(key):
		gloss = l.t(key)
	if gloss.strip_edges().to_lower() == title_vi.strip_edges().to_lower():
		return ""
	return gloss


static func _han_viet_annotation(l: Loc, resolved_title: String, raw_vi: String) -> String:
	var vi: String = raw_vi.strip_edges()
	if vi == "":
		return ""
	if l != null and l.active_locale() == "vi":
		return ""
	if resolved_title.strip_edges().to_lower() == vi.to_lower():
		return ""
	return vi


static func _glossary_field(g: Dictionary, prefix: String, eff_locale: String, l: Loc) -> String:
	if g.is_empty():
		return ""
	var low: String = eff_locale.strip_edges().to_lower()
	var val: String = str(g.get(prefix + low, "")).strip_edges()
	if val.is_empty():
		var base_lang: String = low.get_slice("_", 0).get_slice("-", 0)
		if base_lang != "" and base_lang != low:
			val = str(g.get(prefix + base_lang, "")).strip_edges()
	if val.is_empty():
		val = str(g.get(prefix + "en", g.get(prefix + "vi", ""))).strip_edges()
	if not val.is_empty() and l != null and l.active_locale() == Loc.PSEUDO_LOCALE:
		val = l.pseudo_transform(val)
	return val


static func _localized_term_title(gd: GameData, term_id: String, raw_title: String, l: Loc) -> String:
	var term_key: String = "term." + term_id
	if l != null and l.has_key(term_key, "rich_header"):
		return l.t(term_key, {}, "rich_header")
	var g: Dictionary = _glossary_entry(gd, term_id)
	if not g.is_empty():
		var is_pseudo: bool = l != null and l.active_locale() == Loc.PSEUDO_LOCALE
		var eff: String = l.active_locale() if l != null else "en"
		if is_pseudo:
			eff = "en"
		var p: Dictionary = l.fmt.current_profile() if l != null else {}
		if bool(p.get("has_parenthetical_gloss", false)):
			var rf: String = str(g.get("en_rich_format", "")).strip_edges()
			if not rf.is_empty():
				return l.pseudo_transform(rf) if is_pseudo else rf
		var low: String = eff.strip_edges().to_lower()
		var loc_v: String = str(g.get(low, "")).strip_edges()
		if loc_v.is_empty():
			var base_lang: String = low.get_slice("_", 0).get_slice("-", 0)
			if base_lang != "" and base_lang != low:
				loc_v = str(g.get(base_lang, "")).strip_edges()
		if loc_v.is_empty():
			loc_v = str(g.get("en", g.get("vi", ""))).strip_edges()
		if not loc_v.is_empty():
			return l.pseudo_transform(loc_v) if is_pseudo else loc_v
	if l != null:
		var ov_title: String = _resolve_ui_term_field(l, term_id, "title", {}, "")
		if not ov_title.is_empty():
			return ov_title
	return raw_title


static func _load_trait_index() -> Dictionary:
	if not _trait_index_loaded:
		_trait_index_loaded = true
		if FileAccess.file_exists(TRAIT_INDEX_PATH):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(TRAIT_INDEX_PATH))
			if parsed is Dictionary:
				_trait_index = parsed.get("icons", {})
	return _trait_index


## The painted icon of item template [param kind]_[param id], or "placeholder" when its file is missing (the window
## then shows PlaceholderArt; entries that never have art, like terms and realms, carry "").
static func item_icon(kind: String, id: String) -> String:
	var cache_key: String = kind + "|" + id
	var cached: Variant = _item_icon_cache.get(cache_key)
	if cached is String:
		return cached as String
	var p: String = "res://assets/icons/items/%s_%s.png" % [kind, id]
	var res: String = p if ResourceLoader.exists(p) else "placeholder"  # should have art: the window shows the stripes
	_item_icon_cache[cache_key] = res
	return res


## The trait medallion of [param id] resolved via assets/icons/traits/index.json (falling back to traits/<id>.png),
## or "placeholder" when its file is missing.
static func trait_icon(id: String) -> String:
	var cached: Variant = _trait_icon_cache.get(id)
	if cached is String:
		return cached as String
	var idx: Dictionary = _load_trait_index()
	if idx.has(id):
		var rec: Variant = idx[id]
		if rec is Dictionary:
			var rel: String = str((rec as Dictionary).get("file", ""))
			if rel != "":
				var p_idx: String = "res://assets/icons/" + rel
				if ResourceLoader.exists(p_idx):
					_trait_icon_cache[id] = p_idx
					return p_idx
	var p: String = "res://assets/icons/traits/%s.png" % id
	var res: String = p if ResourceLoader.exists(p) else "placeholder"
	_trait_icon_cache[id] = res
	return res


## The view for [param key]: "" (the index) -> {index: true, categories}; an entry -> {key, category, title, name_vi,
## summary, body (segments), facts, links}; an unknown key -> {unknown: true, key}.
static func view(gd: GameData, key: String, loc_override: Loc = null) -> Dictionary:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var loc_code: String = l.active_locale() if l != null else "en"
	_ensure_cache_locale(loc_code)
	if key == "":
		return {"index": true, "categories": categories(gd, l), "locale": loc_code}
	if _view_cache.has(key):
		return (_view_cache[key] as Dictionary).duplicate(true)
	var built: Dictionary = _build_view(gd, key, l)
	built["locale"] = loc_code
	_view_cache[key] = built.duplicate(true)
	return built


static func _wt(l: Loc, key: String, params: Dictionary = {}, fallback_tpl: String = "") -> String:
	if l != null:
		return l.t(key, params)
	var tpl: String = fallback_tpl if fallback_tpl != "" else key
	if params.is_empty() or not tpl.contains("{"):
		return tpl
	var out: String = tpl
	for pk in params.keys():
		out = out.replace("{" + str(pk) + "}", str(params[pk]))
	return out


static func _fmt_for(gd: GameData, l: Loc) -> LocaleFormat:
	if l != null and l.fmt != null:
		return l.fmt
	var cfg: Dictionary = (
		gd.file("l10n_config") if (gd != null and gd.registry != null and gd.registry.has_file("l10n_config")) else {}
	)
	return LocaleFormat.new(cfg, l, gd)


static func _realm_text(gd: GameData, l: Loc, realm_idx: int) -> String:
	var key: String = "realm.%d" % realm_idx
	if l != null and l.has_key(key):
		return l.t(key)
	var realms: Array = gd.realms() if gd != null else []
	if realm_idx >= 0 and realm_idx < realms.size() and realms[realm_idx] is Dictionary:
		return str((realms[realm_idx] as Dictionary).get("name", ""))
	return str(realm_idx)


static func _build_view(gd: GameData, key: String, l: Loc) -> Dictionary:
	var fmt: LocaleFormat = _fmt_for(gd, l)
	var k: String = key if key.contains(":") else "term:" + key
	var kind: String = k.get_slice(":", 0)
	var id: String = k.substr(kind.length() + 1)
	match kind:
		"term":
			var t: Dictionary = gd.file("ui_terms").get("terms", {}).get(id, {})
			if t.is_empty():
				t = _supplemental_entry(SUPPLEMENTAL_TERMS, id)
			var g_only: Dictionary = _glossary_entry(gd, id) if t.is_empty() else {}
			if not t.is_empty() or (not g_only.is_empty() and bool(g_only.get("wiki_enabled", false))):
				var title_s: String = _localized_term_title(gd, id, str(t.get("title", g_only.get("en", id))), l)
				var g: Dictionary = g_only if not g_only.is_empty() else _glossary_entry(gd, id)
				var eff: String = (
					("en" if l.active_locale() == Loc.PSEUDO_LOCALE else l.active_locale())
					if l != null
					else "en"
				)
				var sum_s: String = _glossary_field(g, "wiki_summary_", eff, l)
				if sum_s.is_empty():
					sum_s = _resolve_ui_term_field(l, id, "summary", t, str(t.get("summary", "")))
				var body_raw: String = _glossary_field(g, "wiki_body_", eff, l)
				if body_raw.is_empty():
					body_raw = _resolve_ui_term_field(l, id, "body", t, str(t.get("body", "")))
				return {
					"key": k,
					"category": HudReadouts.t_dyn("Terms", l),
					"title": title_s,
					"name_vi": "",
					"summary": sum_s,
					"body": TooltipLayer.parse_body(body_raw),
					"facts": [],
					"links": []
				}
		"wiki":
			var ui_t: Dictionary = gd.file("ui_terms")
			var w_entry: Dictionary = ui_t.get("wiki", {}).get(id, {})
			var rec_id: String = "wiki." + id
			if w_entry.is_empty():
				w_entry = _supplemental_entry(SUPPLEMENTAL_GUIDES, id)
			if w_entry.is_empty():
				w_entry = ui_t.get("terms", {}).get(id, {})
				rec_id = id
			if not w_entry.is_empty():
				var fallback_title: String = (
					_wt(l, str(w_entry.get("title_po_key", "")), {}, str(w_entry.get("title", id)))
					if str(w_entry.get("title_po_key", "")) != ""
					else str(w_entry.get("title", id))
				)
				var w_title: String = _resolve_ui_term_field(l, rec_id, "title", w_entry, fallback_title)
				var w_summary: String = _resolve_ui_term_field(
					l, rec_id, "summary", w_entry, str(w_entry.get("summary", ""))
				)
				var w_body_raw: String = _resolve_ui_term_field(
					l, rec_id, "body", w_entry, str(w_entry.get("body", ""))
				)
				return {
					"key": k,
					"category": HudReadouts.t_dyn("Guides", l),
					"title": w_title,
					"title_key": str(w_entry.get("title_key", "wiki.%s.title" % id)),
					"name_vi": str(w_entry.get("name_vi", "")),
					"summary": w_summary,
					"summary_key": str(w_entry.get("summary_key", "wiki.%s.summary" % id)),
					"body": TooltipLayer.parse_body(w_body_raw),
					"facts": Array(w_entry.get("facts", [])).duplicate(),
					"links": Array(w_entry.get("links", [])).duplicate(true),
				}
		"trait":
			for g in TRAIT_GROUPS:
				for t in Array(gd.file("traits").get(str(g[0]), [])):
					if str(t.get("id", "")) == id:
						return _trait_entry(gd, k, str(g[1]), t, l, fmt)
		"realm":
			var realms: Array = gd.realms()
			var i: int = int(id)
			if id.is_valid_int() and i >= 0 and i < realms.size():
				var r: Dictionary = realms[i]
				var band: Array = Ladder.band(gd, i)
				var facts: Array = [
					_wt(l, "ui.wiki.realm_levels", {"lo": int(band[0]), "hi": int(band[1])}, "Levels {lo}–{hi}")
				]
				if r.has("lifespan"):
					facts.append(_wt(l, "ui.wiki.realm_lifespan", {"years": str(r.lifespan)}, "Lifespan {years} years"))
				var r_title: String = _realm_text(gd, l, i)
				var links: Array = []
				if i > 0:
					links.append({"key": "realm:%d" % (i - 1), "title": "← " + _realm_text(gd, l, i - 1)})
				if i + 1 < realms.size():
					links.append({"key": "realm:%d" % (i + 1), "title": _realm_text(gd, l, i + 1) + " →"})
				return {
					"key": k,
					"category": HudReadouts.t_dyn("Realms", l),
					"title": r_title,
					"name_vi": str(r.get("name_han", "")),
					"summary": _resolve_opt(
						l, "cultivation_realms", str(r.get("id", "")), "desc", str(r.get("desc", r.get("description", "")))
					),
					"body": [],
					"facts": facts,
					"links": links
				}
		"formation":
			var d: Dictionary = Diagrams.record_of(gd, id)
			if not d.is_empty():
				return _formation_entry(gd, k, d, l)
		"element":
			var e: Dictionary = gd.element(id)
			if not e.is_empty():
				var el_title: String = fmt.element_display(id, "rich_header")
				return {
					"key": k,
					"category": HudReadouts.t_dyn("Elements", l),
					"title": el_title,
					"name_vi": "",
					"summary": _resolve_opt(l, "character_elements", id, "role_desc", str(e.get("role_desc", ""))),
					"body": [],
					"facts": [],
					"links": []
				}
		"item":
			for g in ITEM_GROUPS:
				if not id.begins_with(str(g[0]) + "_"):
					continue
				var tid: String = id.substr(str(g[0]).length() + 1)
				for t in Array(gd.file(str(g[1])).get(str(g[2]), [])):
					if str(t.get("id", "")) == tid:
						var facts: Array = []
						if t.has("base_value") or t.has("price"):
							facts.append(
								_wt(
									l,
									"ui.wiki.item_value",
									{"value": fmt.decompose_lt(float(t.get("base_value", t.get("price", 0))), "plain")},
									"Value: {value}"
								)
							)
						if str(t.get("element", "")) != "":
							facts.append(
								_wt(
									l,
									"ui.wiki.item_element",
									{"element": fmt.element_display(str(t.element), "rich_header")},
									"Element: {element}"
								)
							)
						var item_dom: String = str(g[1])
						var item_lore: String = (
							l.resolve_optional_data(item_dom, tid, "lore") if l != null else ""
						)
						var item_body: Array = [item_lore] if item_lore != "" else []
						return {
							"key": k,
							"category": _wt(l, "ui.wiki.cat_item_%s" % str(g[0]), {}, str(g[3]).trim_suffix("s")),
							"title": _resolve_opt(l, item_dom, tid, "name", str(t.get("name", tid))),
							"name_vi": "",
							"summary": _resolve_opt(l, item_dom, tid, "desc", str(t.get("desc", ""))),
							"lore": item_lore,
							"body": item_body,
							"facts": facts,
							"links": [],
							"icon": item_icon(str(g[0]), tid)
						}
		"tie":
			var tk: Array = Array(gd.file("ui_windows").get("tie_kinds", {}).get(id, []))
			if not tk.is_empty():
				var icon_p: String = str(tk[0]) if str(tk[0]).begins_with("res://") else ""
				return {
					"key": k,
					"category": HudReadouts.t_dyn("Ties", l),
					"title": str(tk[1]),
					"name_vi": _localized_tie_gloss(l, id, str(tk[2]), str(tk[1])),
					"summary": "",
					"body": [],
					"facts":
					[
						_wt(
							l,
							"ui.wiki.tie_fact",
							{},
							"A tie between two people (NPC Relationships): see your relationships page."
						)
					],
					"links": [],
					"icon": icon_p
				}
	return {"unknown": true, "key": k}


## The index: every category with its entries ({key, title, name_vi, summary}), cached per active locale.
static func categories(gd: GameData, loc_override: Loc = null) -> Array:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var loc_code: String = l.active_locale() if l != null else "en"
	_ensure_cache_locale(loc_code)
	if not _categories_cache.is_empty():
		return _categories_cache.duplicate(true)
	var out: Array = []
	var terms: Array = []
	var seen_terms: Dictionary = {}
	var td: Dictionary = gd.file("ui_terms").get("terms", {})
	var eff_cat: String = (
		("en" if l.active_locale() == Loc.PSEUDO_LOCALE else l.active_locale()) if l != null else "en"
	)
	for id in td:
		var sid: String = str(id).strip_edges()
		if sid == "" or seen_terms.has(sid):
			continue
		seen_terms[sid] = true
		var trec: Dictionary = td[id] as Dictionary
		var g_cat: Dictionary = _glossary_entry(gd, sid)
		var t_sum: String = _glossary_field(g_cat, "wiki_summary_", eff_cat, l)
		if t_sum.is_empty():
			t_sum = _resolve_ui_term_field(l, sid, "summary", trec, str(trec.get("summary", "")))
		terms.append(
			{
				"key": "term:" + sid,
				"title": _localized_term_title(gd, sid, str(trec.get("title", sid)), l),
				"name_vi": "",
				"summary": t_sum
			}
		)
	for sup_t in SUPPLEMENTAL_TERMS:
		var st_dict: Dictionary = sup_t as Dictionary
		var st_id: String = str(st_dict.get("id", "")).strip_edges()
		if st_id == "" or seen_terms.has(st_id):
			continue
		seen_terms[st_id] = true
		var g_sup: Dictionary = _glossary_entry(gd, st_id)
		var sup_sum: String = _glossary_field(g_sup, "wiki_summary_", eff_cat, l)
		if sup_sum.is_empty():
			sup_sum = _resolve_ui_term_field(l, st_id, "summary", st_dict, str(st_dict.get("summary", "")))
		terms.append(
			{
				"key": "term:" + st_id,
				"title": _localized_term_title(gd, st_id, str(st_dict.get("title", st_id)), l),
				"name_vi": "",
				"summary": sup_sum,
			}
		)
	if gd != null and gd.registry != null and gd.registry.has_file("glossary"):
		for raw_g in Array(gd.file("glossary").get("terms", [])):
			if not (raw_g is Dictionary):
				continue
			var g_rec: Dictionary = raw_g as Dictionary
			if not bool(g_rec.get("wiki_enabled", false)):
				continue
			var gid: String = str(g_rec.get("id", "")).strip_edges()
			if gid == "" or seen_terms.has(gid):
				continue
			seen_terms[gid] = true
			terms.append(
				{
					"key": "term:" + gid,
					"title": _localized_term_title(gd, gid, str(g_rec.get("en", gid)), l),
					"name_vi": "",
					"summary": _glossary_field(g_rec, "wiki_summary_", eff_cat, l),
				}
			)
	out.append({"id": "terms", "title": HudReadouts.t_dyn("Terms", l), "entries": terms})
	for g in TRAIT_GROUPS:
		var rows: Array = []
		for t in Array(gd.file("traits").get(str(g[0]), [])):
			var tr_id: String = str(t.id)
			var tr_title: String = _resolve_opt(l, "traits", tr_id, "name", str(t.get("name", tr_id)))
			rows.append(
				{
					"key": "trait:" + tr_id,
					"title": tr_title,
					"name_vi": _han_viet_annotation(l, tr_title, str(t.get("name_vi", ""))),
					"summary": _resolve_opt(l, "traits", tr_id, "summary", str(t.get("meaning", ""))),
					"icon": trait_icon(tr_id)
				}
			)
		out.append({"id": str(g[0]), "title": HudReadouts.t_dyn(str(g[1]), l), "entries": rows})
	var realms: Array = []
	var rl: Array = gd.realms()
	for i in rl.size():
		var r_title: String = (
			l.t("realm.%d" % i) if l != null and l.has_key("realm.%d" % i) else str(rl[i].get("name", ""))
		)
		realms.append({"key": "realm:%d" % i, "title": r_title, "name_vi": "", "summary": ""})
	out.append({"id": "realms", "title": HudReadouts.t_dyn("Realms", l), "entries": realms})
	var fmt: LocaleFormat = _fmt_for(gd, l)
	var els: Array = []
	for e in gd.element_cycle():
		var el_id: String = str(e)
		var el_title: String = fmt.element_display(el_id, "rich_header")
		els.append(
			{
				"key": "element:" + el_id,
				"title": el_title,
				"name_vi": "",
				"summary": _resolve_opt(l, "character_elements", el_id, "role_desc", str(gd.element(e).get("role_desc", "")))
			}
		)
	out.append({"id": "elements", "title": HudReadouts.t_dyn("Elements", l), "entries": els})
	var ties: Array = []
	var tk: Dictionary = gd.file("ui_windows").get("tie_kinds", {})
	for k in tk:
		if str(k).begins_with("_"):
			continue
		var row: Array = Array(tk[k])
		var icon_p: String = str(row[0]) if not row.is_empty() and str(row[0]).begins_with("res://") else ""
		ties.append(
			{
				"key": "tie:" + str(k),
				"title": str(row[1]),
				"name_vi": _localized_tie_gloss(l, str(k), str(row[2]), str(row[1])),
				"summary": "",
				"icon": icon_p
			}
		)
	out.append({"id": "ties", "title": HudReadouts.t_dyn("Ties", l), "entries": ties})
	for g in ITEM_GROUPS:
		var items: Array = []
		var item_dom: String = str(g[1])
		for t in Array(gd.file(item_dom).get(str(g[2]), [])):
			if not (t is Dictionary) or str(t.get("id", "")) == "":
				continue
			var it_id: String = str(t.id)
			items.append(
				{
					"key": "item:%s_%s" % [str(g[0]), it_id],
					"title": _resolve_opt(l, item_dom, it_id, "name", str(t.get("name", it_id))),
					"name_vi": "",
					"summary": _resolve_opt(l, item_dom, it_id, "desc", str(t.get("desc", ""))),
					"icon": item_icon(str(g[0]), it_id)
				}
			)
		out.append({"id": "items_" + str(g[0]), "title": HudReadouts.t_dyn(str(g[3]), l), "entries": items})
	# combat formations (Formations Part I; the catalogue in crafting_diagrams.json), by grade then name
	var forms: Array = []
	var cat: Array = Array(Diagrams.cfg(gd).get("diagrams", [])).duplicate()
	cat.sort_custom(
		func(a, b): return int(a.grade) < int(b.grade) or (int(a.grade) == int(b.grade) and str(a.name) < str(b.name))
	)
	for d in cat:
		var fid: String = str(d.id)
		var f_title: String = _resolve_opt(l, "crafting_diagrams", fid, "name", str(d.name))
		forms.append(
			{
				"key": "formation:" + fid,
				"title": f_title,
				"name_vi": _han_viet_annotation(l, f_title, str(d.get("name_vi", ""))),
				"summary": _resolve_opt(l, "crafting_diagrams", fid, "idea", str(d.get("idea", "")))
			}
		)
	out.append({"id": "formations", "title": HudReadouts.t_dyn("Formations", l), "entries": forms})
	var guides: Array = []
	var seen_guides: Dictionary = {}
	var controls_sup: Dictionary = _supplemental_entry(SUPPLEMENTAL_GUIDES, "controls_shortcuts")
	if not controls_sup.is_empty():
		var c_rec: String = "wiki.controls_shortcuts"
		var c_fb_title: String = _wt(l, "ui.wiki.controls_shortcuts", {}, str(controls_sup.get("title", "")))
		guides.append(
			{
				"key": "wiki:controls_shortcuts",
				"title": _resolve_ui_term_field(l, c_rec, "title", controls_sup, c_fb_title),
				"title_key": "wiki.controls_shortcuts.title",
				"name_vi": "",
				"summary": _resolve_ui_term_field(l, c_rec, "summary", controls_sup, str(controls_sup.get("summary", ""))),
				"summary_key": "wiki.controls_shortcuts.summary",
			}
		)
		seen_guides["controls_shortcuts"] = true
	var wd: Dictionary = gd.file("ui_terms").get("wiki", {})
	for wid in wd:
		var w_str: String = str(wid)
		if seen_guides.has(w_str):
			continue
		seen_guides[w_str] = true
		var wrec: Dictionary = wd[wid] as Dictionary
		var rec_key: String = "wiki." + w_str
		(
			guides
			. append(
				{
					"key": "wiki:" + w_str,
					"title": _resolve_ui_term_field(l, rec_key, "title", wrec, str(wrec.get("title", w_str))),
					"title_key": str(wrec.get("title_key", "wiki.%s.title" % w_str)),
					"name_vi": str(wrec.get("name_vi", "")),
					"summary": _resolve_ui_term_field(l, rec_key, "summary", wrec, str(wrec.get("summary", ""))),
					"summary_key": str(wrec.get("summary_key", "wiki.%s.summary" % w_str)),
				}
			)
		)
	for sup_g in SUPPLEMENTAL_GUIDES:
		var sg_dict: Dictionary = sup_g as Dictionary
		var sg_id: String = str(sg_dict.get("id", ""))
		if sg_id == "" or seen_guides.has(sg_id):
			continue
		seen_guides[sg_id] = true
		var sg_rec: String = "wiki." + sg_id
		guides.append(
			{
				"key": "wiki:" + sg_id,
				"title": _resolve_ui_term_field(l, sg_rec, "title", sg_dict, str(sg_dict.get("title", sg_id))),
				"title_key": "wiki.%s.title" % sg_id,
				"name_vi": "",
				"summary": _resolve_ui_term_field(l, sg_rec, "summary", sg_dict, str(sg_dict.get("summary", ""))),
				"summary_key": "wiki.%s.summary" % sg_id,
			}
		)
	if not guides.is_empty():
		out.append({"id": "guides", "title": HudReadouts.t_dyn("Guides", l), "entries": guides})
	_categories_cache = out.duplicate(true)
	return out


# A formation's page: its idea, each node's rule and the level it opens at, its links, its levels, the realm and Trận
# Pháp it needs, its reservation, and where it is learned (the sects that teach it, a manual, or later).
static func _formation_entry(gd: GameData, key: String, d: Dictionary, l: Loc) -> Dictionary:
	var max_lvl: int = int(d.get("max_level", 5))
	var levels_s: String = (
		_wt(l, "ui.wiki.formation.one_level", {}, "one level")
		if max_lvl <= 1
		else _wt(l, "ui.wiki.formation.levels_range", {"max": max_lvl}, "levels 1-{max}")
	)
	var realm_s: String = _realm_text(gd, l, int(d.get("realm_min", 0)))
	var reserve_pct: int = int(roundf(float(d.get("reserve_share", 0.0)) * 100.0))
	var facts: Array = [
		_wt(
			l,
			"ui.wiki.formation.grade_nodes",
			{"grade": int(d.grade), "nodes": Array(d.nodes).size(), "levels": levels_s},
			"Grade {grade} · {nodes} nodes · {levels}"
		),
		_wt(
			l,
			"ui.wiki.formation.needs_reserves",
			{"realm": realm_s, "skill": int(d.get("skill_min", 0)), "pct": reserve_pct},
			"Needs {realm} and Trận Pháp {skill} · holds {pct} % of your linh lực"
		),
	]
	for i in Array(d.nodes).size():
		var nd: Dictionary = d.nodes[i]
		var pol: String = str(nd.polarity)
		var pol_s: String = ""
		match pol:
			"+":
				pol_s = _wt(l, "ui.wiki.formation.polarity_benefit", {}, "benefit")
			"-":
				pol_s = _wt(l, "ui.wiki.formation.polarity_drawback", {}, "drawback")
			"?":
				pol_s = _wt(l, "ui.wiki.formation.polarity_condition", {}, "condition")
		var unl: int = int(nd.get("unlock", 1))
		var unl_s: String = (
			_wt(l, "ui.wiki.formation.opens_at_level", {"level": unl}, " · opens at level {level}") if unl > 1 else ""
		)
		facts.append(
			_wt(
				l,
				"ui.wiki.formation.node_line",
				{"num": i + 1, "polarity": pol_s, "rule": Diagrams.rule_words(nd.rule, pol, 1.0, l), "unlock": unl_s},
				"Node {num} ({polarity}): {rule}{unlock}"
			)
		)
	for lnk in Array(d.get("links", [])):
		if str(lnk.kind) == "feed":
			var lnk_unl: int = int(lnk.get("unlock", 1))
			var lnk_unl_s: String = (
				_wt(l, "ui.wiki.formation.opens_at_level", {"level": lnk_unl}, " · opens at level {level}")
				if lnk_unl > 1
				else ""
			)
			facts.append(
				_wt(
					l,
					"ui.wiki.formation.feed_line",
					{
						"from": int(lnk.from),
						"to": int(lnk.to),
						"seconds": "%.1f" % float(lnk.seconds),
						"unlock": lnk_unl_s
					},
					"Feed {from} → {to}: {seconds} s off the wait{unlock}"
				)
			)
	var t: Dictionary = Diagrams.teaching(gd)
	var where: Array = []
	var names := {}
	for s in Array(gd.file("world_history").get("sects", [])):
		names[str(s.key)] = str(s.name)
	for sk in t.get("sects", {}):
		for r in Array(t.sects[sk]):
			if str(r.id) == str(d.id):
				where.append(_resolve_opt(l, "world_history", "sect." + str(sk), "name", str(names.get(sk, sk))))
	var src: String = ""
	if str(d.id) == str(Diagrams.cfg(gd).get("starter", "")):
		src = _wt(l, "ui.wiki.formation.src_starter", {}, "Known to everyone (the starter).")
	elif Array(t.get("special", [])).has(str(d.id)):
		src = _wt(
			l,
			"ui.wiki.formation.src_special",
			{},
			"Obtained only through a fated site, high-rank sect teaching, or rare auction."
		)
	elif where.is_empty():
		src = _wt(l, "ui.wiki.formation.src_manual_only", {}, "Found only as a manual.")
	else:
		src = _wt(
			l,
			"ui.wiki.formation.src_taught_at",
			{"sects": ", ".join(where)},
			"Taught at: {sects}. Also found, rarely, as a manual."
		)
	facts.append(src)
	var fid: String = str(d.id)
	var f_title: String = _resolve_opt(l, "crafting_diagrams", fid, "name", str(d.name))
	return {
		"key": key,
		"category": _wt(l, "ui.wiki.cat_formation", {}, "Formation"),
		"title": f_title,
		"name_vi": _han_viet_annotation(l, f_title, str(d.get("name_vi", ""))),
		"summary": _resolve_opt(l, "crafting_diagrams", fid, "idea", str(d.get("idea", ""))),
		"body": [],
		"facts": facts,
		"links": []
	}


static func _fmt_mod_row(r: Dictionary, fmt: LocaleFormat) -> String:
	var s: String = fmt.format_mod(str(r.get("stat", "")), float(r.get("value", 0.0)))
	var scope: Array = Array(r.get("scope", []))
	if not scope.is_empty():
		var parts: Array = []
		for sc in scope:
			parts.append(str(sc))
		s += " [%s]" % ", ".join(parts)
	return s


static func _trait_entry(
	gd: GameData, key: String, group: String, t: Dictionary, l: Loc, fmt: LocaleFormat
) -> Dictionary:
	var facts: Array = []
	for b in Array(t.get("boon", [])):
		facts.append(_wt(l, "ui.wiki.trait.boon", {"mod": _fmt_mod_row(b, fmt)}, "Boon: {mod}"))
	for c in Array(t.get("cost", [])):
		facts.append(_wt(l, "ui.wiki.trait.cost", {"mod": _fmt_mod_row(c, fmt)}, "Cost: {mod}"))
	for r in Array(t.get("rows", [])):
		facts.append(_fmt_mod_row(r, fmt))
	var tid: String = str(t.get("id", ""))
	var tiers: Array = Array(t.get("tiers", []))
	var tnames: Array = _resolve_trait_tier_names(l, tid, Array(t.get("tier_names", [])))
	var tnames_vi: Array = Array(t.get("tier_names_vi", []))
	for i in tiers.size():
		var td: Dictionary = tiers[i]
		var parts: Array = []
		var t_adds: Dictionary = td.get("talent", {})
		for stat_k in t_adds:
			parts.append(fmt.format_mod(str(stat_k), float(t_adds[stat_k])))
		for r in Array(td.get("rows", [])):
			parts.append(_fmt_mod_row(r, fmt))
		if str(td.get("world_price", "")) != "":
			parts.append(_wt(l, "ui.wiki.trait.price", {"price": str(td.world_price)}, "price: {price}"))
		var tlabel: String = (
			str(tnames[i]) if i < tnames.size() else _wt(l, "ui.wiki.trait.tier_num", {"n": i + 1}, "Tier {n}")
		)
		if i < tnames_vi.size():
			var tvi: String = _han_viet_annotation(l, tlabel, str(tnames_vi[i]))
			if tvi != "":
				tlabel += " (%s)" % tvi
		facts.append(
			_wt(
				l,
				"ui.wiki.trait.tier_line",
				{"n": i + 1, "label": tlabel, "effects": ", ".join(parts)},
				"Tier {n} — {label}: {effects}"
			)
		)
	var tags: Dictionary = t.get("tags", {})
	var more: Array = []
	var less: Array = []
	for tag in tags:
		(more if float(tags[tag]) >= 1.0 else less).append(str(tag))
	if not more.is_empty() or not less.is_empty():
		var less_s: String = (
			_wt(l, "ui.wiki.trait.leans_less", {"less": ", ".join(less)}, "; less {less}")
			if not less.is_empty()
			else ""
		)
		facts.append(
			_wt(l, "ui.wiki.trait.leans", {"more": ", ".join(more), "less_part": less_s}, "Leans: {more}{less_part}")
		)
	if t.has("set"):
		facts.append(_wt(l, "ui.wiki.trait.personality_set", {"n": int(t.set)}, "Personality set {n}"))
	if str(t.get("pair", "")) != "":
		facts.append(_wt(l, "ui.wiki.trait.pair", {"pair": str(t.pair)}, "Pair: {pair}"))
	if str(t.get("world_price", "")) != "":
		facts.append(_wt(l, "ui.wiki.trait.world_price", {"price": str(t.world_price)}, "The world's price: {price}"))
	if str(t.get("trigger", "")) != "":
		facts.append(
			_wt(l, "ui.wiki.trait.gained_by", {"trigger": str(t.trigger).replace("_", " ")}, "Gained by: {trigger}")
		)
	if str(t.get("grade", "")) != "":
		facts.append(_wt(l, "ui.wiki.trait.grade", {"grade": str(t.grade)}, "Grade: {grade}"))
	var links: Array = []
	if str(t.get("opposed", "")) != "":
		var opp_id: String = str(t.opposed)
		links.append(
			{
				"key": "trait:" + opp_id,
				"title": _wt(l, "ui.wiki.trait.opposed", {"id": _resolve_trait_name(gd, l, opp_id)}, "Opposed: {id}")
			}
		)
	for pair in Array(gd.file("traits").get("opposed_v2", [])):
		if pair is Array and (pair as Array).size() == 2:
			if str(pair[0]) == tid:
				var opp1: String = str(pair[1])
				links.append(
					{
						"key": "trait:" + opp1,
						"title": _wt(l, "ui.wiki.trait.opposed", {"id": _resolve_trait_name(gd, l, opp1)}, "Opposed: {id}")
					}
				)
			elif str(pair[1]) == tid:
				var opp0: String = str(pair[0])
				links.append(
					{
						"key": "trait:" + opp0,
						"title": _wt(l, "ui.wiki.trait.opposed", {"id": _resolve_trait_name(gd, l, opp0)}, "Opposed: {id}")
					}
				)
	var tr_title: String = _resolve_opt(l, "traits", tid, "name", str(t.get("name", tid)))
	return {
		"key": key,
		"category": HudReadouts.t_dyn(group, l),
		"title": tr_title,
		"name_vi": _han_viet_annotation(l, tr_title, str(t.get("name_vi", ""))),
		"summary": _resolve_opt(l, "traits", tid, "summary", str(t.get("meaning", ""))),
		"body": [],
		"facts": facts,
		"links": links,
		"icon": trait_icon(tid)
	}
