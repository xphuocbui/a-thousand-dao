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
const ITEM_GROUPS := [["artifact", "items_artifacts", "bases", "Artifacts"], ["pill", "items_recipes", "recipes", "Pills"],
	["herb", "items_herbs", "herbs", "Herbs"], ["material", "items_materials", "materials", "Materials"],
	["talisman", "crafting_talismans", "talismans", "Talismans"], ["treasure", "items_treasures", "treasures", "Treasures"]]

static var _trait_index_loaded: bool = false
static var _trait_index: Dictionary = {}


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
	var p: String = "res://assets/icons/items/%s_%s.png" % [kind, id]
	return p if ResourceLoader.exists(p) else "placeholder"   # should have art: the window shows the stripes


## The trait medallion of [param id] resolved via assets/icons/traits/index.json (falling back to traits/<id>.png),
## or "placeholder" when its file is missing.
static func trait_icon(id: String) -> String:
	var idx: Dictionary = _load_trait_index()
	if idx.has(id):
		var rec: Variant = idx[id]
		if rec is Dictionary:
			var rel: String = str((rec as Dictionary).get("file", ""))
			if rel != "":
				var p_idx: String = "res://assets/icons/" + rel
				if ResourceLoader.exists(p_idx):
					return p_idx
	var p: String = "res://assets/icons/traits/%s.png" % id
	return p if ResourceLoader.exists(p) else "placeholder"


## The view for [param key]: "" (the index) -> {index: true, categories}; an entry -> {key, category, title, name_vi,
## summary, body (segments), facts, links}; an unknown key -> {unknown: true, key}.
static func view(gd: GameData, key: String) -> Dictionary:
	if key == "":
		return {"index": true, "categories": categories(gd)}
	var k: String = key if key.contains(":") else "term:" + key
	var kind: String = k.get_slice(":", 0)
	var id: String = k.substr(kind.length() + 1)
	match kind:
		"term":
			var t: Dictionary = gd.file("ui_terms").get("terms", {}).get(id, {})
			if not t.is_empty():
				return {"key": k, "category": "Term", "title": str(t.get("title", id)), "name_vi": "", "summary": str(t.get("summary", "")),
					"body": TooltipLayer.parse_body(str(t.get("body", ""))), "facts": [], "links": []}
		"wiki":
			var ui_t: Dictionary = gd.file("ui_terms")
			var w_entry: Dictionary = ui_t.get("wiki", {}).get(id, {})
			if w_entry.is_empty():
				w_entry = ui_t.get("terms", {}).get(id, {})
			if not w_entry.is_empty():
				return {
					"key": k,
					"category": "Guide",
					"title": str(w_entry.get("title", id)),
					"title_key": str(w_entry.get("title_key", "wiki.%s.title" % id)),
					"name_vi": str(w_entry.get("name_vi", "")),
					"summary": str(w_entry.get("summary", "")),
					"summary_key": str(w_entry.get("summary_key", "wiki.%s.summary" % id)),
					"body": TooltipLayer.parse_body(str(w_entry.get("body", ""))),
					"facts": Array(w_entry.get("facts", [])).duplicate(),
					"links": Array(w_entry.get("links", [])).duplicate(true),
				}
		"trait":
			for g in TRAIT_GROUPS:
				for t in Array(gd.file("traits").get(str(g[0]), [])):
					if str(t.get("id", "")) == id:
						return _trait_entry(gd, k, str(g[1]), t)
		"realm":
			var realms: Array = gd.realms()
			var i: int = int(id)
			if id.is_valid_int() and i >= 0 and i < realms.size():
				var r: Dictionary = realms[i]
				var band: Array = Ladder.band(gd, i)
				var facts: Array = ["Levels %d–%d" % [int(band[0]), int(band[1])]]
				if r.has("lifespan"):
					facts.append("Lifespan %s years" % str(r.lifespan))
				return {"key": k, "category": "Realm", "title": str(r.get("name", "")), "name_vi": str(r.get("name_han", "")),
					"summary": str(r.get("desc", r.get("description", ""))), "body": [], "facts": facts,
					"links": ([{"key": "realm:%d" % (i - 1), "title": "← " + str(realms[i - 1].name)}] if i > 0 else []) + ([{"key": "realm:%d" % (i + 1), "title": str(realms[i + 1].name) + " →"}] if i + 1 < realms.size() else [])}
		"formation":
			var d: Dictionary = Diagrams.record_of(gd, id)
			if not d.is_empty():
				return _formation_entry(gd, k, d)
		"element":
			var e: Dictionary = gd.element(id)
			if not e.is_empty():
				return {"key": k, "category": "Element", "title": gd.element_name(id), "name_vi": "", "summary": str(e.get("role_desc", "")),
					"body": [], "facts": [], "links": []}
		"item":
			for g in ITEM_GROUPS:
				if not id.begins_with(str(g[0]) + "_"):
					continue
				var tid: String = id.substr(str(g[0]).length() + 1)
				for t in Array(gd.file(str(g[1])).get(str(g[2]), [])):
					if str(t.get("id", "")) == tid:
						var facts: Array = []
						if t.has("base_value") or t.has("price"):
							facts.append("Value: %s linh thạch" % str(t.get("base_value", t.get("price", ""))))
						if str(t.get("element", "")) != "":
							facts.append("Element: " + gd.element_name(str(t.element)))
						return {"key": k, "category": str(g[3]).trim_suffix("s"), "title": str(t.get("name", tid)), "name_vi": "",
							"summary": str(t.get("desc", "")), "body": [], "facts": facts, "links": [], "icon": item_icon(str(g[0]), tid)}
		"tie":
			var tk: Array = Array(gd.file("ui_windows").get("tie_kinds", {}).get(id, []))
			if not tk.is_empty():
				var icon_p: String = str(tk[0]) if str(tk[0]).begins_with("res://") else ""
				return {"key": k, "category": "Tie", "title": str(tk[1]), "name_vi": str(tk[2]), "summary": "", "body": [],
					"facts": ["A tie between two people (NPC Relationships): see your relationships page."], "links": [], "icon": icon_p}
	return {"unknown": true, "key": k}


## The index: every category with its entries ({key, title, name_vi, summary}).
static func categories(gd: GameData) -> Array:
	var out: Array = []
	var terms: Array = []
	var td: Dictionary = gd.file("ui_terms").get("terms", {})
	for id in td:
		terms.append({"key": "term:" + str(id), "title": str(td[id].get("title", id)), "name_vi": "", "summary": str(td[id].get("summary", ""))})
	out.append({"id": "terms", "title": "Terms", "entries": terms})
	for g in TRAIT_GROUPS:
		var rows: Array = []
		for t in Array(gd.file("traits").get(str(g[0]), [])):
			rows.append({"key": "trait:" + str(t.id), "title": str(t.get("name", t.id)), "name_vi": str(t.get("name_vi", "")),
				"summary": str(t.get("meaning", "")), "icon": trait_icon(str(t.id))})
		out.append({"id": str(g[0]), "title": str(g[1]), "entries": rows})
	var realms: Array = []
	var rl: Array = gd.realms()
	for i in rl.size():
		realms.append({"key": "realm:%d" % i, "title": str(rl[i].get("name", "")), "name_vi": "", "summary": ""})
	out.append({"id": "realms", "title": "Realms", "entries": realms})
	var els: Array = []
	for e in gd.element_cycle():
		els.append({"key": "element:" + str(e), "title": gd.element_name(e), "name_vi": "", "summary": str(gd.element(e).get("role_desc", ""))})
	out.append({"id": "elements", "title": "Elements", "entries": els})
	var ties: Array = []
	var tk: Dictionary = gd.file("ui_windows").get("tie_kinds", {})
	for k in tk:
		if str(k).begins_with("_"):
			continue
		var row: Array = Array(tk[k])
		var icon_p: String = str(row[0]) if not row.is_empty() and str(row[0]).begins_with("res://") else ""
		ties.append({"key": "tie:" + str(k), "title": str(row[1]), "name_vi": str(row[2]), "summary": "", "icon": icon_p})
	out.append({"id": "ties", "title": "Ties", "entries": ties})
	for g in ITEM_GROUPS:
		var items: Array = []
		for t in Array(gd.file(str(g[1])).get(str(g[2]), [])):
			if not (t is Dictionary) or str(t.get("id", "")) == "":
				continue
			items.append({"key": "item:%s_%s" % [str(g[0]), str(t.id)], "title": str(t.get("name", t.id)), "name_vi": "",
				"summary": str(t.get("desc", "")), "icon": item_icon(str(g[0]), str(t.id))})
		out.append({"id": "items_" + str(g[0]), "title": str(g[3]), "entries": items})
	# combat formations (Formations Part I; the catalogue in crafting_diagrams.json), by grade then name
	var forms: Array = []
	var cat: Array = Array(Diagrams.cfg(gd).get("diagrams", [])).duplicate()
	cat.sort_custom(func(a, b): return int(a.grade) < int(b.grade) or (int(a.grade) == int(b.grade) and str(a.name) < str(b.name)))
	for d in cat:
		forms.append({"key": "formation:" + str(d.id), "title": str(d.name), "name_vi": str(d.get("name_vi", "")), "summary": str(d.get("idea", ""))})
	out.append({"id": "formations", "title": "Formations (trận đồ)", "entries": forms})
	var guides: Array = []
	var wd: Dictionary = gd.file("ui_terms").get("wiki", {})
	for wid in wd:
		guides.append({
			"key": "wiki:" + str(wid),
			"title": str(wd[wid].get("title", wid)),
			"title_key": str(wd[wid].get("title_key", "wiki.%s.title" % str(wid))),
			"name_vi": str(wd[wid].get("name_vi", "")),
			"summary": str(wd[wid].get("summary", "")),
			"summary_key": str(wd[wid].get("summary_key", "wiki.%s.summary" % str(wid))),
		})
	if not guides.is_empty():
		out.append({"id": "guides", "title": "Guides", "entries": guides})
	return out


# A formation's page: its idea, each node's rule and the level it opens at, its links, its levels, the realm and Trận
# Pháp it needs, its reservation, and where it is learned (the sects that teach it, a manual, or later).
static func _formation_entry(gd: GameData, key: String, d: Dictionary) -> Dictionary:
	var facts: Array = ["Grade %d · %d nodes · %s" % [int(d.grade), Array(d.nodes).size(), ("one level" if int(d.get("max_level", 5)) <= 1 else "levels 1-%d" % int(d.get("max_level", 5)))],
		"Needs %s and Trận Pháp %d · holds %.0f %% of your linh lực" % [gd.realm_label(int(d.get("realm_min", 0)), 0), int(d.get("skill_min", 0)), float(d.get("reserve_share", 0.0)) * 100.0]]
	for i in Array(d.nodes).size():
		var nd: Dictionary = d.nodes[i]
		facts.append("Node %d (%s): %s%s" % [i + 1, {"+": "benefit", "-": "drawback", "?": "condition"}.get(str(nd.polarity), ""), Diagrams.rule_words(nd.rule, str(nd.polarity)),
			(" · opens at level %d" % int(nd.unlock)) if int(nd.get("unlock", 1)) > 1 else ""])
	for l in Array(d.get("links", [])):
		if str(l.kind) == "feed":
			facts.append("Feed %d → %d: %.1f s off the wait%s" % [int(l.from), int(l.to), float(l.seconds), (" · opens at level %d" % int(l.unlock)) if int(l.get("unlock", 1)) > 1 else ""])
	var t: Dictionary = Diagrams.teaching(gd)
	var where: Array = []
	var names := {}
	for s in Array(gd.file("world_history").get("sects", [])):
		names[str(s.key)] = str(s.name)
	for sk in t.get("sects", {}):
		for r in Array(t.sects[sk]):
			if str(r.id) == str(d.id):
				where.append(str(names.get(sk, sk)))
	var src: String = "Known to everyone (the starter)." if str(d.id) == str(Diagrams.cfg(gd).get("starter", "")) else (
		"Not obtainable yet: it comes with a special place or person." if Array(t.get("special", [])).has(str(d.id)) else (
		"Found only as a manual." if where.is_empty() else "Taught at: %s. Also found, rarely, as a manual." % ", ".join(where)))
	facts.append(src)
	return {"key": key, "category": "Formation", "title": str(d.name), "name_vi": str(d.get("name_vi", "")), "summary": str(d.get("idea", "")),
		"body": [], "facts": facts, "links": []}


static func _fmt_mod_row(gd: GameData, r: Dictionary) -> String:
	var s: String = gd.format_mod(str(r.get("stat", "")), float(r.get("value", 0.0)))
	var scope: Array = Array(r.get("scope", []))
	if not scope.is_empty():
		var parts: Array = []
		for sc in scope:
			parts.append(str(sc))
		s += " [%s]" % ", ".join(parts)
	return s


static func _trait_entry(gd: GameData, key: String, group: String, t: Dictionary) -> Dictionary:
	var facts: Array = []
	for b in Array(t.get("boon", [])):
		facts.append("Boon: " + _fmt_mod_row(gd, b))
	for c in Array(t.get("cost", [])):
		facts.append("Cost: " + _fmt_mod_row(gd, c))
	for r in Array(t.get("rows", [])):
		facts.append(_fmt_mod_row(gd, r))
	var tiers: Array = Array(t.get("tiers", []))
	var tnames: Array = Array(t.get("tier_names", []))
	var tnames_vi: Array = Array(t.get("tier_names_vi", []))
	for i in tiers.size():
		var td: Dictionary = tiers[i]
		var parts: Array = []
		var t_adds: Dictionary = td.get("talent", {})
		for stat_k in t_adds:
			parts.append(gd.format_mod(str(stat_k), float(t_adds[stat_k])))
		for r in Array(td.get("rows", [])):
			parts.append(_fmt_mod_row(gd, r))
		if str(td.get("world_price", "")) != "":
			parts.append("price: " + str(td.world_price))
		var tlabel: String = str(tnames[i]) if i < tnames.size() else "Tier %d" % (i + 1)
		if i < tnames_vi.size() and str(tnames_vi[i]) != "":
			tlabel += " (%s)" % str(tnames_vi[i])
		facts.append("Tier %d — %s: %s" % [i + 1, tlabel, ", ".join(parts)])
	var tags: Dictionary = t.get("tags", {})
	var more: Array = []
	var less: Array = []
	for tag in tags:
		(more if float(tags[tag]) >= 1.0 else less).append(str(tag))
	if not more.is_empty() or not less.is_empty():
		facts.append("Leans: %s%s" % [", ".join(more), ("; less " + ", ".join(less)) if not less.is_empty() else ""])
	if t.has("set"):
		facts.append("Personality set %d" % int(t.set))
	if str(t.get("pair", "")) != "":
		facts.append("Pair: " + str(t.pair))
	if str(t.get("world_price", "")) != "":
		facts.append("The world's price: " + str(t.world_price))
	if str(t.get("trigger", "")) != "":
		facts.append("Gained by: " + str(t.trigger).replace("_", " "))
	if str(t.get("grade", "")) != "":
		facts.append("Grade: " + str(t.grade))
	var links: Array = []
	var tid: String = str(t.get("id", ""))
	if str(t.get("opposed", "")) != "":
		links.append({"key": "trait:" + str(t.opposed), "title": "Opposed: " + str(t.opposed)})
	for pair in Array(gd.file("traits").get("opposed_v2", [])):
		if pair is Array and (pair as Array).size() == 2:
			if str(pair[0]) == tid:
				links.append({"key": "trait:" + str(pair[1]), "title": "Opposed: " + str(pair[1])})
			elif str(pair[1]) == tid:
				links.append({"key": "trait:" + str(pair[0]), "title": "Opposed: " + str(pair[0])})
	return {"key": key, "category": group.trim_suffix("s"), "title": str(t.get("name", tid)), "name_vi": str(t.get("name_vi", "")),
		"summary": str(t.get("meaning", "")), "body": [], "facts": facts, "links": links, "icon": trait_icon(tid)}
