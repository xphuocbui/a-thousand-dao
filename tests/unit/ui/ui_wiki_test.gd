extends DaoTestSuite
## WikiData and WikiWindow (design/ux/wiki.md): the index counts match the data, a trait entry shows its boons and
## costs, highlighted words become links, a bare id resolves to a term, search dims in place, unknown keys.

static var _gd: GameData


static func _data() -> GameData:
	if _gd == null:
		_gd = GameData.load_from("res://assets/data")
	return _gd


func test_the_index_counts_match_the_data_files() -> void:
	var gd := _data()
	var cats: Dictionary = {}
	for c in WikiData.categories(gd):
		cats[str(c.id)] = Array(c.entries).size()
	var expected_terms: Dictionary = {}
	for tid in (gd.file("ui_terms").terms as Dictionary).keys():
		expected_terms[str(tid)] = true
	for sup in WikiData.SUPPLEMENTAL_TERMS:
		if sup is Dictionary and str((sup as Dictionary).get("id", "")) != "":
			expected_terms[str((sup as Dictionary).get("id", ""))] = true
	if gd.registry != null and gd.registry.has_file("glossary"):
		for raw_g in Array(gd.file("glossary").get("terms", [])):
			if not (raw_g is Dictionary):
				continue
			var g_rec: Dictionary = raw_g as Dictionary
			if not bool(g_rec.get("wiki_enabled", false)):
				continue
			var gid: String = str(g_rec.get("id", "")).strip_edges()
			if gid != "":
				expected_terms[gid] = true
	assert_eq(int(cats.terms), expected_terms.size())
	for g in ["personality", "callings", "fate", "gained"]:
		assert_eq(int(cats[g]), Array(gd.file("traits")[g]).size(), g)
	assert_eq(int(cats.realms), gd.realms().size())
	assert_eq(int(cats.elements), 5)
	assert_eq(int(cats.formations), Array(Diagrams.cfg(gd).diagrams).size(), "every combat formation has a page")
	assert_eq(str(WikiData.view(gd, "formation:tam_tai").category), "Formation")


func test_a_trait_entry_shows_boons_and_costs_in_the_game_s_words() -> void:
	var gd := _data()
	var t: Dictionary = gd.file("traits").personality[0]
	var v: Dictionary = WikiData.view(gd, "trait:" + str(t.id))
	assert_eq(str(v.title), str(t.name))
	var facts: String = "\n".join(Array(v.facts))
	assert_true(facts.contains("Boon: ") and facts.contains("Cost: "), facts)


func test_a_bare_id_resolves_to_a_term_and_its_words_are_links() -> void:
	var v: Dictionary = WikiData.view(_data(), "linh_thach")
	assert_eq(str(v.key), "term:linh_thach")
	assert_true(Array(v.body).any(func(seg): return seg is Dictionary), "highlighted words")
	var w: WikiWindow = auto_free(WikiWindow.new())
	add_child(w)
	w.show_view(v, "", false)
	var got: Array = []
	w.open_requested.connect(func(k: String, sub: String, _s: String): got.append(sub))
	var links: Array = w.body.find_children("*", "LinkButton", true, false)
	(links[0] as LinkButton).pressed.emit()
	assert_eq(got, ["linh_khi"], "the first highlighted word opens its entry")


func test_search_dims_non_matches_in_place() -> void:
	var w: WikiWindow = auto_free(WikiWindow.new())
	add_child(w)
	w.show_view(WikiData.view(_data(), ""), "", false)
	w._search.text = "linh thach"
	w._on_search(w._search.text)
	var full: int = 0
	var dim: int = 0
	for r in w._entry_rows:
		if (r[0] as Control).modulate.a >= 1.0:
			full += 1
		else:
			dim += 1
	assert_true(full >= 1 and dim > 10, "%d full, %d dimmed" % [full, dim])


func test_an_unknown_key_says_so() -> void:
	assert_true(bool(WikiData.view(_data(), "trait:nope").get("unknown", false)))


func test_items_have_their_own_entries_with_their_painted_icons() -> void:
	var gd := _data()
	var herbs: Array = []
	for c in WikiData.categories(gd):
		if str(c.id) == "items_herb":
			herbs = Array(c.entries)
	assert_eq(herbs.size(), Array(gd.file("items_herbs").herbs).size(), "every herb is in the wiki")
	assert_true(herbs.all(func(e): return str(e.icon).ends_with(".png")), "and each has its painted icon")
	var v: Dictionary = WikiData.view(gd, str(herbs[0].key))
	assert_false(bool(v.get("unknown", false)), str(herbs[0].key))
	assert_true(str(v.icon).ends_with(".png") and str(v.summary) != "", "the entry carries the icon and the description")


func test_an_entry_whose_art_is_missing_asks_for_the_placeholder() -> void:
	assert_eq(WikiData.item_icon("herb", "no_such_herb"), "placeholder", "art that should exist but does not: the stripes")
	assert_eq(WikiData.trait_icon("no_such_trait"), "placeholder")


func test_an_entry_shows_the_contents_pane_with_its_category_open() -> void:
	var gd := _data()
	var v: Dictionary = WikiData.view(gd, "linh_thach")
	v["nav"] = WikiData.categories(gd)
	var w: WikiWindow = auto_free(WikiWindow.new())
	add_child(w)
	w.show_view(v, "", false)
	var pane: Node = w.find_child("Contents", true, false)
	assert_true(pane != null, "the Contents pane beside the article")
	var opened: Array = pane.find_children("Nav_*", "Button", true, false).filter(func(b): return (b as Button).text.begins_with("▾"))
	assert_eq(opened.size(), 1, "only the entry's own category is open")
	var article: Node = w.find_child("Article", true, false)
	assert_true(article != null and article.find_child("Body", true, false) != null, "the article holds the text")


func test_v2_trait_categories_appear_with_medallions_and_active_contents_highlight() -> void:
	var gd := _data()
	var cats: Dictionary = {}
	for c in WikiData.categories(gd):
		cats[str(c.id)] = c
	for g in ["upbringing", "talent", "path", "lifestyle", "health", "coping"]:
		assert_true(cats.has(g), "missing v2 trait category: " + g)
		assert_eq(Array(cats[g].entries).size(), Array(gd.file("traits")[g]).size(), g)
	# Live medallions from assets/icons/traits/index.json resolve cleanly for v2 traits
	for tid in ["sect_raised", "quick_minded", "pill_fed", "poet", "old_wound", "cold_detachment"]:
		assert_true(WikiData.trait_icon(tid).ends_with(".png"), "live medallion for " + tid)
	# Tiered talent entry exposes its meaning and tier facts
	var tv: Dictionary = WikiData.view(gd, "trait:quick_minded")
	assert_false(bool(tv.get("unknown", false)))
	assert_true(str(tv.get("summary", "")) != "", "v2 trait meaning fills summary")
	assert_true("\n".join(Array(tv.facts)).contains("Tier 1"), str(tv.facts))
	# Contents pane highlights the active section and updates on click
	var w: WikiWindow = auto_free(WikiWindow.new())
	add_child(w)
	w.show_view(WikiData.view(gd, ""), "", false)
	assert_eq(w.active_category(), "terms", "first category starts highlighted on the index")
	var nav_up: Button = w.find_child("Nav_upbringing", true, false) as Button
	assert_true(nav_up != null, "Upbringing sits in CONTENTS")
	nav_up.pressed.emit()
	assert_eq(w.active_category(), "upbringing", "clicking a category highlights it in CONTENTS")
	assert_true(bool(nav_up.get_meta("active_category", false)), "active category metadata set on button")
	assert_false(w.shows_scroll_cue(), "bottom fade caret stays suppressed when scrollbars carry overflow")
