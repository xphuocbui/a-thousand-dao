extends DaoTestSuite
## Phase D, Lane D4 regression tests:
## 1. All 754 named items in assets/data/items_named.json have non-empty, canon-clean provenance stamps
##    in both l10n/en/items_named.json and l10n/vi/items_named.json (100% coverage).
## 2. All 50 combat formation diagrams in assets/data/crafting_diagrams.json have school-lineage origin
##    stamps in base JSON plus distinct EN and VI Tier-2 L10n overlays resolved via Loc.resolve_optional_data().
## 3. CharacterWindow renders FormationOrigin below FormationIdea and updates cleanly on locale switch.


func _make_loc(locale_code: String) -> Loc:
	var gd := game_data()
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), "res://assets/l10n/ui", "res://assets/data/l10n", gd)
	l.set_locale(locale_code)
	return l


func test_all_754_named_items_have_bilingual_provenance_stamps() -> void:
	var gd := game_data()
	var named_list: Array = Array(gd.file("items_named").get("named", []))
	assert_eq(named_list.size(), 754, "items_named.json contains 754 named items")

	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")
	var missing_en: Array[String] = []
	var missing_vi: Array[String] = []
	var bad_hygiene: Array[String] = []

	for raw_item in named_list:
		var item: Dictionary = raw_item as Dictionary
		var iid: String = str(item.get("id", "")).strip_edges()
		assert_false(iid.is_empty(), "named item has non-empty id")

		var en_prov: String = loc_en.resolve_optional_data("items_named", iid, "provenance").strip_edges()
		var vi_prov: String = loc_vi.resolve_optional_data("items_named", iid, "provenance").strip_edges()
		if en_prov.is_empty():
			missing_en.append(iid)
		if vi_prov.is_empty():
			missing_vi.append(iid)

		for pair in [["en", en_prov], ["vi", vi_prov]]:
			var lc: String = str(pair[0])
			var txt: String = str(pair[1])
			if txt.contains("[") or txt.contains("]"):
				bad_hygiene.append("%s:%s bracket" % [iid, lc])
			if txt.contains("Bắc Thần Minh Ước") or txt.contains("Cửu Châu"):
				bad_hygiene.append("%s:%s forbidden_alias" % [iid, lc])

	assert_eq(missing_en.size(), 0, "all 754 named items have EN provenance (missing: %s)" % ", ".join(missing_en.slice(0, 10)))
	assert_eq(missing_vi.size(), 0, "all 754 named items have VI provenance (missing: %s)" % ", ".join(missing_vi.slice(0, 10)))
	assert_eq(bad_hygiene.size(), 0, "zero square-bracket glosses or forbidden aliases (%s)" % ", ".join(bad_hygiene.slice(0, 10)))

	# Spot-check newly stamped Phase D4 non-set items via ItemCardView.resolve_card_provenance()
	for sample_id in [
		"nhat_nguyet_thuc_kinh",
		"blade-thousand-cut-sword",
		"fire-undying-ember-lantern",
		"ice-deep-freeze-ring",
		"s2a-a1-pear-blossom-frost-veil",
		"s2c-d14-cinnabar-furnace-gourd",
		"earth-strata-breaker-hammer",
	]:
		var card := {"header": {"named": sample_id}}
		var card_en: String = ItemCardView.resolve_card_provenance(card, loc_en)
		var card_vi: String = ItemCardView.resolve_card_provenance(card, loc_vi)
		assert_false(card_en.is_empty(), "%s resolves EN card provenance" % sample_id)
		assert_false(card_vi.is_empty(), "%s resolves VI card provenance" % sample_id)
		assert_true(card_en != card_vi, "%s EN and VI provenance are distinct" % sample_id)


func test_all_50_crafting_diagrams_have_school_lineage_origins_and_loc_resolution() -> void:
	var gd := game_data()
	var diagrams: Array = Array(Diagrams.cfg(gd).get("diagrams", []))
	assert_eq(diagrams.size(), 50, "crafting_diagrams.json contains 50 diagrams")

	var loc_en := _make_loc("en")
	var loc_vi := _make_loc("vi")

	for raw_d in diagrams:
		var d: Dictionary = raw_d as Dictionary
		var did: String = str(d.get("id", "")).strip_edges()
		assert_false(did.is_empty(), "diagram has non-empty id")

		var base_origin: String = str(d.get("origin", "")).strip_edges()
		var en_origin: String = loc_en.resolve_optional_data("crafting_diagrams", did, "origin").strip_edges()
		var vi_origin: String = loc_vi.resolve_optional_data("crafting_diagrams", did, "origin").strip_edges()

		assert_false(base_origin.is_empty(), "%s has non-empty base origin" % did)
		assert_false(en_origin.is_empty(), "%s has non-empty EN origin" % did)
		assert_false(vi_origin.is_empty(), "%s has non-empty VI origin" % did)
		assert_eq(en_origin, base_origin, "%s EN overlay origin matches base origin" % did)
		assert_true(en_origin != vi_origin, "%s EN and VI origins are distinct" % did)

		for txt in [base_origin, en_origin, vi_origin]:
			assert_false(txt.contains("[") or txt.contains("]"), "%s origin has no square-bracket gloss" % did)
			assert_false(txt.contains("Bắc Thần Minh Ước") or txt.contains("Cửu Châu"), "%s origin has no forbidden alias" % did)


func test_character_window_surfaces_localized_diagram_origin_and_switches_locale() -> void:
	var loc := _make_loc("en")
	var diag_id := "chu_thien"
	var expected_en: String = loc.resolve_optional_data("crafting_diagrams", diag_id, "origin")
	assert_false(expected_en.is_empty(), "chu_thien EN origin present")

	var win: CharacterWindow = auto_free(CharacterWindow.new())
	win.loc = loc
	var nodes: Array = [
		{"n": 1, "polarity": "+", "words": "+12% art speed", "pos": [0, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": "", "slot": -1},
		{"n": 2, "polarity": "+", "words": "+10% damage", "pos": [1, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": "", "slot": -1},
	]
	var cur_view := {
		"id": diag_id,
		"name": "Great Celestial Star Wheel",
		"name_vi": "Chu Thiên Tinh Đấu Đại Trận",
		"grade": 4,
		"level": 1,
		"level_eff": 1,
		"max_level": 5,
		"strength": 1.75,
		"nodes": nodes,
		"links": [{"kind": "feed", "a": 2, "b": 1, "seconds": 0.8, "bend": 0.2, "open": true, "unlock": 1}],
		"figure": [],
		"open_nodes": 2,
		"total_nodes": 2,
		"reserve_share": 0.05,
		"idea": "Seven stars on three orbits around the pole star.",
		"taught_by": "the highest formation-master sect's founder's hall",
	}
	var view := {
		"id": "p_diag",
		"name": "Lâm Phong",
		"alive": true,
		"realm_label": "Hóa Thần Sơ kỳ",
		"level": 1,
		"layer": 1,
		"sect": "Thiên Xu Tông",
		"rank": "Trưởng lão",
		"age": 120.0,
		"lifespan": 1200.0,
		"power": 5000,
		"provisional": false,
		"cultivation": {"tu_vi": 50.0, "requirement": 100.0, "rate": 12.0, "seasons_to_next": 5, "held": false, "top": false, "bottleneck": {}},
		"roots": {"tier": "Song linh căn", "speed": 1.2, "elements": [{"id": "hoa", "name": "Hỏa", "purity": 62.0, "grade": "Trung phẩm", "role": "attack"}], "variants": []},
		"talents": [{"id": "can_cot", "name": "Căn cốt", "value": 54.0, "grade": "Trung", "bonus": 2}],
		"vitals": [{"key": "health", "label": "Health", "value": 80.0, "max": 100.0}],
		"combat": [{"key": "block", "label": "Block", "value": 0.12}],
		"slots": [{"slot": "main", "index": 0, "tech": {}}],
		"known": [],
		"speed_label": "fire = x1.00",
		"gear": [],
		"crafts": [],
		"dao_do": {"open": 4, "unspent": 1},
		"fate": {"origin": "Tán tu", "background": "", "birth_mode": "thien_dinh", "perks": []},
		"breakdowns": {"rate": {"total": 12.0, "lines": ["rate = 12"]}, "lifespan": {"total": 1200.0, "lines": ["lifespan = 1200"]}},
		"formations": {
			"slots": 7,
			"set": diag_id,
			"lay": true,
			"current": cur_view,
			"fuel": 0,
			"stones": 1000,
			"reserved": 0.05,
			"reserve_cap": 0.9,
			"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
			"event_waiting": false,
			"known": [
				{"id": "", "name": "Plain Row", "name_vi": "", "set": false, "can": true, "reason": "", "view": {"nodes": []}},
				{"id": diag_id, "name": "Great Celestial Star Wheel", "name_vi": "Chu Thiên Tinh Đấu Đại Trận", "set": true, "can": true, "reason": "", "view": cur_view},
			],
			"pool": [],
		},
	}
	add_child(win)
	win.show_view(view, "", false)
	win.open_tab("combat")

	var origin_lbl: Label = win.find_child("FormationOrigin", true, false) as Label
	assert_object(origin_lbl).is_not_null()
	assert_eq(origin_lbl.text, expected_en, "FormationOrigin displays localized EN origin")

	var card_btn: Button = win.find_child("Formation_" + diag_id, true, false) as Button
	assert_object(card_btn).is_not_null()
	var card_tip_en: Dictionary = Dictionary(card_btn.get_meta(TooltipLayer.META, {}))
	assert_eq(str(card_tip_en.get("lore", "")), expected_en, "Formation card tooltip carries localized EN origin")

	loc.set_locale("vi")
	var expected_vi: String = loc.resolve_optional_data("crafting_diagrams", diag_id, "origin")
	assert_false(expected_vi.is_empty(), "chu_thien VI origin present")
	assert_true(expected_vi != expected_en, "chu_thien VI origin differs from EN")
	win.refresh_locale()

	var origin_lbl_vi: Label = win.find_child("FormationOrigin", true, false) as Label
	assert_object(origin_lbl_vi).is_not_null()
	assert_eq(origin_lbl_vi.text, expected_vi, "FormationOrigin updates to localized VI origin on locale switch")

	var card_btn_vi: Button = win.find_child("Formation_" + diag_id, true, false) as Button
	assert_object(card_btn_vi).is_not_null()
	var card_tip_vi: Dictionary = Dictionary(card_btn_vi.get_meta(TooltipLayer.META, {}))
	assert_eq(str(card_tip_vi.get("lore", "")), expected_vi, "Formation card tooltip updates to localized VI origin")
