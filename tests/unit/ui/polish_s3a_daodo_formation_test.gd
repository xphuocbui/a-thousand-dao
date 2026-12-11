extends DaoTestSuite
## Stage 3A Polish Verification (`MP-19`, `MP-21` restyle, `MP-16` reroll, `MP-20` FormationBoard CB):
## - `DaoDoScreen`: localized 7,289-node search across EN (`"health"`, `"qi"`, `"pill toxicity"`),
##   VI (`"khí huyết"`, `"bạo kích"`, `"phòng thủ"`), capabilities, Cluster Masteries, automatic
##   locale-switch cache invalidation, `< Prev / Next >` + `Shift+Enter` wrap-around cycling,
##   node-class filter chips (`All / Notable / Keystone / Mastery / Cap`), and hover-card vertical
##   size reset + viewport-bounds clamping;
## - `WayGlimpseModal`: Rosewood campaign-table restyle (`UiSymbols` emblems, filigree rules, Bagua
##   watermark, corner flourishes, zero built-in `tooltip_text`) and 1x `reroll_requested` signal +
##   `refresh_view()` state update;
## - `FormationBoard`: warm Rosewood ground, compact `Plain Row` height & seal, and non-colour-only
##   geometric polarity shapes + Okabe-Ito colourblind palette.

static var _gd: GameData = null
static var _tree: DaoDoTree = null


static func _data() -> GameData:
	if _gd == null:
		_gd = TestFixtures.game_data()
		_tree = TestFixtures.tree()
	return _gd


func _make_loc(locale_code: String = "en") -> Loc:
	var gd: GameData = _data()
	var l := Loc.new(
		gd.file("l10n_config"),
		TranslationDomain.new(),
		Loc.DEFAULT_CATALOG_DIR,
		Loc.DEFAULT_OVERLAY_ROOT,
		gd
	)
	l.set_locale(locale_code)
	return l


func _make_dao_do_screen(l: Loc, vp_size: Vector2 = Vector2(1280, 720)) -> DaoDoScreen:
	var gd: GameData = _data()
	var s: DaoDoScreen = auto_free(DaoDoScreen.new())
	s.loc = l
	s.tree = _tree
	s.cfg = gd.file("ui_windows").get("dao_do", {})
	s.size = vp_size
	s.custom_minimum_size = vp_size
	s.node_reader = func(id: int, pending: Array) -> Dictionary:
		var nd: Dictionary = _tree.node(id)
		return {
			"id": id,
			"name": str(nd.get("name", "Mark #%d" % id)),
			"kind": str(nd.get("kind", "small")),
			"area": str(nd.get("area", "el:hoa")),
			"lines": "+4% attack",
			"open": false,
			"planned": pending.has(id),
			"route": [id],
			"cost": 1,
			"gains": {},
			"purity_now": {},
			"route_lines": [],
			"stats": ["+4% attack"],
			"scale": 1.0,
			"cap": int(nd.get("cap", 0)),
			"cap_name": "",
			"cap_desc": "",
			"effect": str(nd.get("effect", "")),
			"effect_rule": "",
			"closes": str(nd.get("closes", "")),
			"ok": true,
			"reason": "",
		}
	s.mastery_reader = func(cid: int, _pn: Array, _pm: Dictionary) -> Dictionary:
		var gid: String = DaoDoMastery.cluster_group(_tree, cid)
		if gid == "":
			return {}
		var gdef: Dictionary = DaoDoMastery.group(gd, gid)
		var opts_out: Array = []
		for raw_o in DaoDoMastery.group_options(gd, gid):
			if raw_o is Dictionary:
				var od: Dictionary = raw_o as Dictionary
				var oid: String = str(od.get("id", ""))
				var oname: String = l.resolve_optional_data("dao_do_masteries", oid, "name")
				if oname == "":
					oname = str(od.get("name", oid))
				var osum: String = l.resolve_optional_data("dao_do_masteries", oid, "desc")
				if osum == "":
					osum = str(od.get("summary", ""))
				opts_out.append({"id": oid, "name": oname, "summary": osum, "mod_lines": []})
		var gname: String = l.resolve_optional_data("dao_do_masteries", "group:" + gid, "name")
		if gname == "":
			gname = str(gdef.get("name", gid))
		return {
			"valid": true,
			"cluster_id": cid,
			"group_id": gid,
			"group_name": gname,
			"budget": 2,
			"remaining_after_plan": 2,
			"unlocked": true,
			"chosen_mastery_id": "",
			"planned_mastery_id": "",
			"options": opts_out,
		}
	add_child(s)
	s.show_view(
		{
			"open": [int(_tree.starts.values()[0])],
			"points": 10,
			"start": int(_tree.starts.values()[0]),
			"starts": [],
			"frontier": [],
			"next_points": "",
			"gate_open": false,
			"mastery_budget": 2,
			"mastery_remaining": 2,
			"unlocked_mastery_clusters": [],
			"masteries": {},
		},
		DaoDoScreen.TAB_DAO_DO,
		false
	)
	return s


func test_dao_do_localized_search_en_vi_caps_masteries_and_locale_invalidation() -> void:
	var l: Loc = _make_loc("en")
	var scr: DaoDoScreen = _make_dao_do_screen(l)
	await get_tree().process_frame

	# EN stat terms that previously returned 0 matches
	scr._on_search("health")
	assert_true(scr.search_matches().size() > 0, "EN 'health' matches vitality/health nodes")

	scr._on_search("qi")
	assert_true(scr.search_matches().size() > 0, "EN 'qi' matches linh_luc / qi nodes")

	scr._on_search("pill toxicity")
	assert_true(scr.search_matches().size() > 0, "EN 'pill toxicity' matches dan_doc nodes")

	# Capability name/desc search
	scr._on_search("Twin Arms")
	var cap_hits: Array = scr.search_matches()
	assert_true(cap_hits.size() > 0, "EN capability search matches 'Twin Arms in Harmony'")
	var found_cap_node: bool = false
	for nid in cap_hits:
		if int(_tree.node(int(nid)).get("cap", 0)) > 0:
			found_cap_node = true
			break
	assert_true(found_cap_node, "capability search hit includes an actual capability node")

	# Cluster Mastery group & option search
	scr._on_search("Kindling Surge")
	var mastery_hits: Array = scr.search_matches()
	assert_true(mastery_hits.size() > 0, "EN Cluster Mastery option search matches 'Kindling Surge'")

	# Locale switch invalidates search cache automatically (even without calling refresh_locale manually)
	var before_loc: String = scr._names_locale
	assert_eq(before_loc, "en", "search index built for EN")
	l.set_locale("vi")
	scr._on_search("bạo kích")
	assert_eq(scr._names_locale, "vi", "search cache invalidated and rebuilt automatically for VI")
	assert_true(scr.search_matches().size() > 0, "VI 'bạo kích' matches crit nodes")

	scr._on_search("phòng thủ")
	assert_true(scr.search_matches().size() > 0, "VI 'phòng thủ' matches defense nodes")

	scr._on_search("khí huyết")
	assert_true(scr.search_matches().size() > 0, "VI 'khí huyết' matches vitality nodes")

	# Explicit refresh_locale back to EN also clears and re-runs active search
	l.set_locale("en")
	scr._search.text = "Vitality"
	scr.refresh_locale()
	assert_eq(scr._names_locale, "en", "refresh_locale rebuilds cache for EN")
	assert_true(scr.search_matches().size() > 0, "EN 'Vitality' matches after refresh_locale")


func test_dao_do_search_prev_next_shift_enter_and_filter_chips() -> void:
	var l: Loc = _make_loc("en")
	var scr: DaoDoScreen = _make_dao_do_screen(l)
	await get_tree().process_frame

	var prev_btn: Button = scr.find_child("SearchPrevBtn", true, false) as Button
	var next_btn: Button = scr.find_child("SearchNextBtn", true, false) as Button
	assert_true(prev_btn != null and next_btn != null, "< Prev and Next > buttons exist in search bar")
	assert_true(prev_btn.disabled and next_btn.disabled, "nav buttons disabled when no search/filter active")

	# Filter-only browse: Keystone chip with empty search box
	scr.set_search_filter(DaoDoScreen.SEARCH_FILTER_KEYSTONE)
	var ks_matches: Array = scr.search_matches()
	assert_true(ks_matches.size() > 10, "Keystone filter chip finds keystones with empty query")
	for nid in ks_matches:
		assert_eq(str(_tree.node(int(nid)).get("kind", "")), "keystone", "Keystone filter restricts strictly to keystones")
	assert_false(prev_btn.disabled or next_btn.disabled, "nav buttons enabled when matches exist")

	# Capability filter chip
	scr.set_search_filter(DaoDoScreen.SEARCH_FILTER_CAPABILITY)
	var cap_matches: Array = scr.search_matches()
	assert_true(cap_matches.size() > 0, "Cap filter chip finds capability nodes")
	for nid in cap_matches:
		assert_true(int(_tree.node(int(nid)).get("cap", 0)) > 0, "Cap filter restricts strictly to capability nodes")

	# Mastery filter chip
	scr.set_search_filter(DaoDoScreen.SEARCH_FILTER_MASTERY)
	var mast_matches: Array = scr.search_matches()
	assert_true(mast_matches.size() > 0, "Mastery filter chip finds mastery cluster notables")

	# Next > / < Prev / Shift+Enter wrap-around cycling
	var n0: int = scr.next_match()
	assert_eq(scr.current_match_index(), 0, "first next_match lands on index 0")
	assert_eq(n0, int(mast_matches[0]))
	var n1: int = scr.next_match()
	assert_eq(scr.current_match_index(), 1, "second next_match lands on index 1")
	assert_eq(n1, int(mast_matches[1]))
	var back0: int = scr.prev_match()
	assert_eq(scr.current_match_index(), 0, "prev_match steps back to index 0")
	assert_eq(back0, int(mast_matches[0]))

	# Shift+Enter on search LineEdit wraps from index 0 back to last match
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	ev.shift_pressed = true
	scr._on_search_gui_input(ev)
	assert_eq(scr.current_match_index(), mast_matches.size() - 1, "Shift+Enter cycles backward with wrap-around")


func test_dao_do_hover_card_resets_height_and_clamps_inside_viewport() -> void:
	var l: Loc = _make_loc("en")
	var scr: DaoDoScreen = _make_dao_do_screen(l, Vector2(1280, 720))
	var tall_id: int = 999901
	var short_id: int = 999902
	scr.node_reader = func(id: int, _pending: Array) -> Dictionary:
		if id == tall_id:
			var long_stats: Array = []
			for i in 14:
				long_stats.append("+%d%% Fire Spiritual Power & Elemental Mastery Resonance Line %d" % [i + 5, i])
			return {
				"id": tall_id,
				"name": "Blazing Heaven Sovereign Keystone",
				"kind": "keystone",
				"area": "el:hoa",
				"open": false,
				"planned": false,
				"route": [1, 2, 3, 4],
				"cost": 4,
				"gains": {},
				"purity_now": {},
				"stats": long_stats,
				"scale": 1.25,
				"cap": 1,
				"cap_name": "Twin Arms in Harmony",
				"cap_desc": "Two magic treasures of the same kind work as a pair and amplify every flame strike across all realms.",
				"effect": "Sun That Never Sets",
				"effect_rule": "While your solar furnace burns, every strike ignites the heavens and extends burn stacks across the arena for many seasons.",
				"closes": "Cannot conceal breath while radiating solar majesty.",
				"route_net_stats": ["+20% Attack", "+15% Vitality", "+12% Fire Resist", "+8% Crit", "+6% Speed"],
				"ok": true,
				"reason": "",
			}
		return {
			"id": short_id,
			"name": "Đạo văn",
			"kind": "small",
			"area": "el:hoa",
			"open": false,
			"planned": false,
			"route": [short_id],
			"cost": 1,
			"gains": {},
			"purity_now": {},
			"stats": ["+4% Fire attack"],
			"scale": 1.0,
			"cap": 0,
			"effect": "",
			"closes": "",
			"ok": true,
			"reason": "",
		}
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Hover tall Keystone near bottom-right corner
	scr._show_card(tall_id, Vector2(1220, 680))
	await get_tree().process_frame
	await get_tree().process_frame
	var area: Vector2 = scr._floating_area()
	var tall_r: Rect2 = scr.hover_card_rect()
	assert_true(tall_r.position.x >= DaoDoScreen.CARD_MARGIN - 0.5, "tall card x >= margin")
	assert_true(tall_r.position.y >= DaoDoScreen.CARD_MARGIN - 0.5, "tall card y >= margin")
	assert_true(tall_r.end.x <= area.x - DaoDoScreen.CARD_MARGIN + 0.5, "tall card stays inside right bound")
	assert_true(tall_r.end.y <= area.y - DaoDoScreen.CARD_MARGIN + 0.5, "tall card never clips past bottom bound")
	assert_true(tall_r.size.y <= area.y - DaoDoScreen.CARD_MARGIN * 2.0 + 0.5, "tall card height bounded to viewport")

	# 2. Hover short small mark: vertical size must reset cleanly downward (no ~450px leftover void!)
	scr._show_card(short_id, Vector2(600, 300))
	await get_tree().process_frame
	await get_tree().process_frame
	var short_r: Rect2 = scr.hover_card_rect()
	assert_true(
		short_r.size.y < tall_r.size.y - 80.0,
		"short hover card resets vertical height cleanly (short=%.1f vs tall=%.1f)" % [short_r.size.y, tall_r.size.y]
	)
	assert_true(short_r.end.y <= area.y - DaoDoScreen.CARD_MARGIN + 0.5, "short card stays inside bottom bound")


func test_way_glimpse_modal_rosewood_restyle_and_reroll_signal() -> void:
	var l: Loc = _make_loc("en")
	var gd: GameData = _data()
	var modal: WayGlimpseModal = auto_free(WayGlimpseModal.new())
	modal.loc = l
	add_child(modal)

	var view0: Dictionary = WayGlimpseModal.sample_view(gd, ["kiem", "hoa", "thoi"])
	modal.open_modal(view0)
	await get_tree().process_frame

	# Rosewood craft: header emblem, badge icon, filigree rules, card emblems & watermarks
	var hdr_ic: TextureRect = modal.find_child("GlimpseHeaderEmblem", true, false) as TextureRect
	var badge_ic: TextureRect = modal.find_child("GlimpseBadgeIcon", true, false) as TextureRect
	assert_true(hdr_ic != null and hdr_ic.texture != null, "header renders painted Dao emblem")
	assert_true(badge_ic != null and badge_ic.texture != null, "header badge renders painted mark icon")
	assert_true(modal.find_child("GlimpseTopFiligree", true, false) != null, "top brass filigree divider present")
	assert_true(modal.find_child("GlimpseBottomFiligree", true, false) != null, "bottom brass filigree divider present")

	var card0: Control = modal.card_control("hoa")
	assert_true(card0 != null, "Fire Way card created")
	var card_emblem: TextureRect = card0.find_child("CardEmblemIcon", true, false) as TextureRect
	assert_true(card_emblem != null and card_emblem.texture != null, "Way card renders painted element/Dao emblem")
	assert_true(card0.find_child("CardOrnaments", true, false) != null, "Way card renders Bagua/corner ornaments")

	# Zero built-in tooltip_text on modal controls (ADR-0005)
	for ctl in modal.find_children("*", "Control", true, false):
		assert_eq((ctl as Control).tooltip_text, "", "zero built-in tooltip_text on %s" % ctl.name)

	# Reroll Glimpse button & signal contract
	var reroll_btn: Button = modal.reroll_button()
	assert_true(reroll_btn != null and reroll_btn.visible and not reroll_btn.disabled, "Reroll button visible & enabled when rerolls_used == 0")
	assert_eq(modal.rerolls_remaining(), 1, "1 reroll remaining initially")
	var reroll_hits: Array[int] = [0]
	modal.reroll_requested.connect(func(): reroll_hits[0] += 1)
	reroll_btn.pressed.emit()
	assert_eq(reroll_hits[0], 1, "clicking Reroll emits reroll_requested once")

	# After reroll commit: refresh_view with rerolls_used == 1 disables/hides reroll button
	var view1: Dictionary = WayGlimpseModal.sample_view(gd, ["moc", "thuy", "tho"])
	view1["rerolls_used"] = 1
	modal.refresh_view(view1)
	await get_tree().process_frame
	assert_eq(modal.rerolls_remaining(), 0, "0 rerolls remaining after rerolls_used == 1")
	assert_true(reroll_btn.disabled and not reroll_btn.visible, "Reroll button disabled/hidden once spent")
	reroll_btn.pressed.emit()
	assert_eq(reroll_hits[0], 1, "spent Reroll button does not emit reroll_requested again")


func test_formation_board_rosewood_plain_row_and_cb_polarity_indicators() -> void:
	var l: Loc = _make_loc("en")
	var fb: FormationBoard = auto_free(FormationBoard.new())
	fb.loc = l
	fb.size = Vector2(360, 180)
	add_child(fb)

	# Warm Rosewood lacquer instead of flat #140E0B void
	assert_true(FormationBoard.BOARD != Color("#140E0B"), "FormationBoard upgraded from flat #140E0B void")

	# Plain Row compacts excessive empty height and identifies as plain row
	fb.custom_minimum_size = Vector2(0, 148)
	fb.show_view({
		"plain": true,
		"name": "Plain Row",
		"nodes": [
			{"n": 1, "polarity": "", "words": "Plain", "pos": [0, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": ""},
			{"n": 2, "polarity": "", "words": "Plain", "pos": [1, 0], "open": true, "unlock": 1, "art": "", "art_name": "", "icon": ""},
		],
		"links": [],
		"figure": [],
	})
	assert_true(fb.is_plain_row(), "plain view detected as Plain Row")
	assert_true(fb.custom_minimum_size.y <= 108.0, "Plain Row compacts vertical height (got %.1f)" % fb.custom_minimum_size.y)

	# Distinct non-colour geometric shapes for +, -, ?
	assert_eq(FormationBoard.polarity_shape("+"), "diamond", "Benefit polarity uses distinct diamond shape")
	assert_eq(FormationBoard.polarity_shape("-"), "square", "Drawback polarity uses distinct square shape")
	assert_eq(FormationBoard.polarity_shape("?"), "circle", "Condition polarity uses distinct circle shape")

	# Standard vs colourblind Okabe-Ito polarity palette
	fb.set_colourblind(false)
	var std_plus: Dictionary = fb.polarity_badge_info("+")
	var std_minus: Dictionary = fb.polarity_badge_info("-")
	assert_eq(std_plus["color"], FormationBoard.POL["+"], "standard + uses green POL")
	assert_eq(std_minus["color"], FormationBoard.POL["-"], "standard - uses red POL")

	fb.set_colourblind(true)
	var cb_plus: Dictionary = fb.polarity_badge_info("+")
	var cb_minus: Dictionary = fb.polarity_badge_info("-")
	var cb_cond: Dictionary = fb.polarity_badge_info("?")
	assert_true(bool(cb_plus["colourblind"]), "CB flag active on polarity badge info")
	assert_eq(cb_plus["color"], FormationBoard.POL_CB["+"], "CB + uses Okabe-Ito sky-blue")
	assert_eq(cb_minus["color"], FormationBoard.POL_CB["-"], "CB - uses Okabe-Ito vermilion")
	assert_eq(cb_cond["color"], FormationBoard.POL_CB["?"], "CB ? uses Okabe-Ito rose-purple")
	assert_true(cb_plus["color"] != std_plus["color"], "CB + differs from standard green")
	assert_true(cb_minus["color"] != std_minus["color"], "CB - differs from standard red")
	assert_true(cb_plus["shape"] != cb_minus["shape"], "+ and - use distinct non-colour shapes")
