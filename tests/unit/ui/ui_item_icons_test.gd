extends DaoTestSuite
## Item icons (tools/asset-pipeline/icons/gen_item_icons.py): every item template the factory makes has its painted
## icon, a named legendary item shows its own, and a công pháp manual falls back to the generic cover.

static var _gd: GameData


static func _data() -> GameData:
	if _gd == null:
		_gd = GameData.load_from("res://assets/data")
	return _gd


func test_every_artifact_base_herb_material_and_pill_has_an_icon() -> void:
	var gd := _data()
	for b in Array(gd.file("items_artifacts").bases):
		assert_true(GameQuery.item_icon({"kind": "artifact", "base": str(b.id)}) != "", "artifact " + str(b.id))
	for pair in [["herb", "items_herbs", "herbs"], ["pill", "items_recipes", "recipes"]]:
		for t in Array(gd.file(str(pair[1]))[str(pair[2])]):
			assert_true(GameQuery.item_icon({"kind": str(pair[0]), "template": str(t.id)}) != "", "%s %s" % [pair[0], t.id])
	# Materials: every painted material resolves to its own PNG; unpainted M1 refining/beast materials cleanly return "" (PlaceholderArt).
	var painted_materials: int = 0
	for t in Array(gd.file("items_materials").materials):
		var path: String = GameQuery.item_icon({"kind": "material", "template": str(t.id)})
		var own: String = "res://assets/icons/items/material_%s.png" % str(t.id)
		if ResourceLoader.exists(own):
			assert_eq(path, own, "material %s shows its own painted icon" % str(t.id))
			painted_materials += 1
		else:
			assert_eq(path, "", "material %s has no icon yet: returns empty string for PlaceholderArt" % str(t.id))
	assert_true(painted_materials >= 13, "base painted material icons stay intact (%d)" % painted_materials)


func test_a_named_item_shows_its_own_icon_not_its_base() -> void:
	# A named item never borrows its base's icon: its own, or "" (PlaceholderArt) until it is painted (the world-depth
	# signature items, 2026-11-26; the placeholder rule for missing art).
	var gd := _data()
	for t in Array(gd.file("items_named").named):
		var path: String = GameQuery.item_icon({"kind": "artifact", "base": str(t.base), "named": str(t.id)})
		var own: String = "res://assets/icons/items/named_%s.png" % str(t.id)
		if ResourceLoader.exists(own):
			assert_eq(path, own, "%s shows its own icon" % t.id)
		else:
			assert_eq(path, "", "%s has no icon yet: the placeholder, not its base" % t.id)


func test_a_manual_without_an_element_gets_the_plain_cover() -> void:
	assert_true(GameQuery.item_icon({"kind": "cong_phap", "elements": []}).ends_with("cong_phap_.png"))


func test_a_technique_gets_its_type_s_icon_by_kind_element_and_tier() -> void:
	assert_true(GameQuery.tech_icon({"tech_id": "gen_1", "tech_kind": "main", "names": ["hoa"], "tier": 0}).ends_with("tech_main_hoa_low.png"))
	assert_true(GameQuery.tech_icon({"tech_id": "gen_2", "tech_kind": "secret", "names": ["kim"], "tier": 3}).ends_with("tech_secret_kim_high.png"))
	assert_true(GameQuery.tech_icon({"tech_id": "gen_3", "tech_kind": "main", "names": ["kim", "hoa"], "tier": 1}).ends_with("tech_main_multi_low.png"), "several elements: multi")
	assert_true(GameQuery.tech_icon({"tech_id": "gen_4", "tech_kind": "body", "names": [], "tier": 2}).ends_with("tech_body_body_high.png"))


func test_every_authored_technique_resolves_to_an_icon() -> void:
	for t in Array(_data().file("items_cong_phap").get("templates", [])):
		var tid: String = str(t.get("id", t.get("tech_id", "")))
		var path: String = GameQuery.tech_icon(t)
		assert_true(path != "", tid)
		var own: String = "res://assets/icons/techniques/tech_%s.png" % tid.replace("-", "_").to_lower()
		if ResourceLoader.exists(own):
			assert_eq(path, own, "authored technique %s resolves to its own icon, not generic fallback" % tid)


func test_tech_icon_normalizes_hyphens_and_case() -> void:
	var expected := "res://assets/icons/techniques/tech_red_sun_scripture.png"
	assert_eq(GameQuery.tech_icon({"id": "red-sun-scripture", "tech_kind": "main", "names": ["hoa"], "tier": 0}), expected)
	assert_eq(GameQuery.tech_icon({"tech_id": "Red-Sun-Scripture", "tech_kind": "main", "names": ["hoa"], "tier": 0}), expected)
	assert_eq(GameQuery.tech_icon({"tech_id": "red_sun_scripture", "tech_kind": "main", "names": ["hoa"], "tier": 0}), expected)


func test_cong_phap_manual_uses_tech_icon_when_tech_id_is_present() -> void:
	var authored := {"kind": "cong_phap", "tech_id": "red-sun-scripture", "tech_kind": "main", "names": ["hoa"], "tier": 0}
	assert_eq(GameQuery.item_icon(authored), "res://assets/icons/techniques/tech_red_sun_scripture.png",
		"authored cong_phap manual displays its painted technique icon")
	var generated := {"kind": "cong_phap", "tech_id": "gen_42", "tech_kind": "main", "names": ["hoa"], "tier": 0}
	assert_eq(GameQuery.item_icon(generated), "res://assets/icons/techniques/tech_main_hoa_low.png",
		"generated cong_phap manual with tech_id displays its typed technique icon")
	var plain := {"kind": "cong_phap", "elements": ["hoa"]}
	assert_true(GameQuery.item_icon(plain).ends_with("cong_phap_hoa.png"),
		"manual without tech_id keeps element cover fallback")


func test_effect_of_attaches_parent_art_id_and_art_icon_for_inline_art_effects() -> void:
	var gd := _data()
	assert_eq(GameQuery.art_icon("seed-of-spring"), "res://assets/icons/arts/art_seed_of_spring.png")
	assert_eq(GameQuery.art_icon("no-such-art-id"), "")
	for eid in ["seed-sow", "seed-bank"]:
		var info: Dictionary = GameQuery.effect_of(gd, eid)
		assert_eq(str(info.get("art_id", "")), "seed-of-spring", "%s maps to parent art seed-of-spring" % eid)
		assert_eq(str(info.get("art_icon", "")), "res://assets/icons/arts/art_seed_of_spring.png",
			"%s attaches installed parent art_icon" % eid)
	var unknown: Dictionary = GameQuery.effect_of(gd, "nonexistent-inline-effect")
	assert_false(unknown.has("art_id"), "unknown effect has no art_id")
	assert_false(unknown.has("art_icon"), "unknown effect has no art_icon")


func test_wood_element_icon_maps_to_buff_wood_and_all_element_icons_exist() -> void:
	var gd := _data()
	var icons: Dictionary = gd.file("ui_windows").get("illustrated", {}).get("element_icons", {})
	assert_eq(str(icons.get("moc", "")), "status/buff_wood.png", "Wood element maps to status/buff_wood.png, not buff_earth.png")
	for el in ["moc", "hoa", "tho", "kim", "thuy"]:
		var rel: String = str(icons.get(el, ""))
		assert_true(rel != "", "element %s has an icon mapping" % el)
		var full: String = "res://assets/icons/" + rel
		assert_true(ResourceLoader.exists(full) or FileAccess.file_exists(full), "element icon exists: %s" % full)


func test_game_query_art_icon_routes_missing_arts_to_empty_string() -> void:
	assert_eq(GameQuery.art_icon("seed-of-spring"), "res://assets/icons/arts/art_seed_of_spring.png")
	assert_eq(GameQuery.art_icon("nonexistent-art-slug"), "", "un-iconed art returns empty string rather than dangling path")
	var src: String = FileAccess.get_file_as_string("res://src/gameplay/session/game_query.gd")
	assert_false(src.contains("\"icon\": \"res://assets/icons/arts/art_%s.png\""),
		"GameQuery routes diagram/formation art icons through art_icon()")
