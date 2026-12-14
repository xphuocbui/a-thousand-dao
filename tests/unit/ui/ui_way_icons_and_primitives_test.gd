extends DaoTestSuite
## Unit tests for UI/UX Wave 1, Lane 1C:
## - `DaoWayIcons` 4-tier painted medallion cascade across all 301 Dao Ways (`R-8` / Art Bible §7.19)
## - `DaoWayIcons.icon_textures_unique()` collision-free uniqueness for same-category batches
## - `DaoWayIcons.node_texture()` packed `di-sheet-0..3.webp` AtlasTexture resolution for WayGraphView nodes
## - `TooltipLayer.clamp_rect_avoiding()` safe-rect clamping outside bottom-left zoom bars & minimaps (`R-9`)
## - `ItemCardView` + `TooltipLayer` shrink-wrap height on a typical weapon (`Phủ`) (`<= 24 px` empty tail, `R-9`)


static func _tex_signature(tex: Texture2D) -> String:
	if tex == null:
		return "null"
	if tex is AtlasTexture:
		var at := tex as AtlasTexture
		var apath: String = at.atlas.resource_path if at.atlas != null else ""
		return "atlas:%s|%s" % [apath, str(at.region)]
	return "res:%s|%d" % [tex.resource_path, tex.get_instance_id()]


func test_dao_way_icons_resolves_all_301_ways_with_zero_nulls_and_zero_sym_fallbacks() -> void:
	var gd: GameData = game_data()
	var dao_doc: Dictionary = gd.file("dao")
	var ways: Array = Array(dao_doc.get("ways", []))
	assert_eq(ways.size(), 301, "expected all 301 Dao Ways in assets/data/dao.json")

	var unique_keys: Dictionary = {}
	for raw_w in ways:
		var w: Dictionary = raw_w as Dictionary
		var wid: String = str(w.get("id", ""))
		var key: String = DaoWayIcons.icon_key(w, gd)
		assert_true(key != "", "DaoWayIcons.icon_key non-empty for way '%s'" % wid)
		assert_false(key.contains("sym_"), "DaoWayIcons never uses sym_* sticker for way '%s' (got %s)" % [wid, key])
		assert_false(
			key.contains("icons/symbols"),
			"DaoWayIcons never uses assets/icons/symbols/ for way '%s' (got %s)" % [wid, key]
		)
		var tex: Texture2D = DaoWayIcons.icon_texture(w, gd)
		assert_true(tex != null, "DaoWayIcons.icon_texture non-null for way '%s' (key=%s)" % [wid, key])
		assert_false(
			PlaceholderArt.is_placeholder(tex),
			"DaoWayIcons never falls back to PlaceholderArt for way '%s'" % wid
		)
		assert_false(
			tex.resource_path.contains("sym_"),
			"resolved Texture2D path must never be sym_* for way '%s' (%s)" % [wid, tex.resource_path]
		)
		# Determinism check
		assert_eq(DaoWayIcons.icon_key(w, gd), key, "icon_key is deterministic for way '%s'" % wid)
		assert_eq(
			_tex_signature(DaoWayIcons.icon_texture(w, gd)),
			_tex_signature(tex),
			"icon_texture is deterministic for way '%s'" % wid
		)
		unique_keys[key] = true

	assert_true(unique_keys.size() >= 100, "rich icon diversity across 301 Ways (got %d distinct keys)" % unique_keys.size())

	# Tier 1 hero & Tier 2 elemental root sanity checks
	assert_eq(
		DaoWayIcons.icon_key({"id": "kiem", "category": "arms"}, gd),
		"atlas:keystone_ten_thousand_swords_return_keystone",
		"Tier 1 hero override resolves kiem to Ten Thousand Swords Return keystone"
	)
	assert_eq(
		DaoWayIcons.icon_key({"id": "hoa", "category": "element"}, gd),
		"atlas:start_hoa_start",
		"Tier 2 element start resolves hoa to start_hoa_start"
	)
	assert_eq(
		DaoWayIcons.icon_key({"id": "dan", "category": "craft"}, gd),
		"atlas:note_pill_cauldron_notable",
		"Tier 1 hero override resolves dan to Alchemist's Heart keystone"
	)

	# accent_color safe parsing
	assert_eq(DaoWayIcons.accent_color({"accent": "#F06B3E"}), Color("#F06B3E"), "parses valid accent hex")
	assert_eq(DaoWayIcons.accent_color({}), DaoWayIcons.DEFAULT_ACCENT, "defaults safely on missing accent")
	assert_eq(
		DaoWayIcons.accent_color({"accent": "not_a_color"}),
		DaoWayIcons.DEFAULT_ACCENT,
		"defaults safely on invalid accent"
	)


func test_dao_way_icons_unique_guarantees_five_distinct_textures_within_same_category() -> void:
	var gd: GameData = game_data()
	var ways: Array = Array(gd.file("dao").get("ways", []))
	var by_cat: Dictionary = {}
	for raw_w in ways:
		var w: Dictionary = raw_w as Dictionary
		var cat: String = str(w.get("category", ""))
		if not by_cat.has(cat):
			by_cat[cat] = []
		(by_cat[cat] as Array).append(w)

	assert_eq(by_cat.size(), 10, "expected all 10 dao.json categories")
	for cat in by_cat.keys():
		var batch: Array = (by_cat[cat] as Array).slice(0, 5)
		assert_eq(batch.size(), 5, "category '%s' has at least 5 Ways" % cat)
		var resolved: Dictionary = DaoWayIcons.icon_textures_unique(batch, gd)
		assert_eq(resolved.size(), 5, "icon_textures_unique returns 5 entries for category '%s'" % cat)
		var sigs: Dictionary = {}
		for raw_w in batch:
			var wid: String = str((raw_w as Dictionary).get("id", ""))
			var tex: Texture2D = resolved.get(wid, null) as Texture2D
			assert_true(tex != null, "non-null unique texture for '%s' in category '%s'" % [wid, cat])
			var sig: String = _tex_signature(tex)
			assert_false(
				sigs.has(sig),
				"duplicate texture signature '%s' within 5-Way batch of category '%s' (way '%s')" % [sig, cat, wid]
			)
			sigs[sig] = wid
		assert_eq(sigs.size(), 5, "5/5 distinct painted textures in category '%s'" % cat)


func test_dao_way_icons_node_texture_resolves_painted_atlas_medallions_for_way_graph() -> void:
	var gd: GameData = game_data()
	var kiem_way := {"id": "kiem", "category": "arms", "accent": "#D8C289", "theme_stats": ["attack_pct", "crit_chance_pct"]}
	var hoa_way := {"id": "hoa", "category": "element", "accent": "#F06B3E", "theme_stats": ["attack_pct"]}

	var test_nodes: Array = [
		{"id": 0, "kind": "start", "name": "Kiến Kiếm"},
		{"id": 15, "kind": "notable", "name": "Lợi Nhẫn", "effect": "Keen Edge"},
		{"id": 145, "kind": "capstone", "name": "Vạn Kiếm Quy Tông", "effect": "Ten Thousand Swords"},
		{"id": 146, "kind": "capstone", "name": "Độc Kiếm", "effect": "One Sword Only"},
		{"id": 11, "kind": "small", "name": "Kiếm Khí", "mods": [{"stat": "attack_pct", "val": 2.0}]},
		{"id": 1, "kind": "road", "name": "Kiếm Lộ"},
	]
	for way in [kiem_way, hoa_way]:
		for nd in test_nodes:
			var tex: Texture2D = DaoWayIcons.node_texture(nd, way, gd)
			assert_true(
				tex != null and tex is AtlasTexture,
				"node_texture returns AtlasTexture for %s/%s" % [str(way.id), str(nd.kind)]
			)
			var at := tex as AtlasTexture
			assert_true(at.atlas != null, "AtlasTexture has loaded di-sheet atlas for %s/%s" % [str(way.id), str(nd.kind)])
			assert_true(
				at.atlas.resource_path.contains("di-sheet-"),
				"AtlasTexture backed by di-sheet-*.webp (got %s)" % at.atlas.resource_path
			)
			assert_true(at.region.has_area(), "AtlasTexture region has non-zero area")


func test_tooltip_layer_clamp_rect_avoiding_shifts_card_above_zoom_bar_and_minimap() -> void:
	var vp := Vector2(1280.0, 720.0)
	var card_sz := Vector2(320.0, 240.0)
	var zoom_bar := Rect2(Vector2(16.0, 660.0), Vector2(260.0, 44.0))
	var minimap := Rect2(Vector2(1070.0, 520.0), Vector2(196.0, 186.0))

	# Bottom-left anchor colliding with zoom bar -> must shift cleanly above zoom_bar
	var anchor_bl := Vector2(40.0, 480.0)
	var pos_bl: Vector2 = TooltipLayer.clamp_rect_avoiding(card_sz, anchor_bl, vp, [zoom_bar], 12.0)
	var rect_bl := Rect2(pos_bl, card_sz)
	assert_false(
		rect_bl.intersects(zoom_bar),
		"bottom-left floating card (%s) must not intersect zoom bar (%s)" % [str(rect_bl), str(zoom_bar)]
	)
	assert_true(
		rect_bl.end.y <= zoom_bar.position.y,
		"bottom-left floating card end.y (%.1f) shifts cleanly above zoom_bar.y (%.1f)"
		% [rect_bl.end.y, zoom_bar.position.y]
	)
	assert_true(
		pos_bl.x >= 12.0 and pos_bl.y >= 12.0 and rect_bl.end.x <= vp.x - 12.0 and rect_bl.end.y <= vp.y - 12.0,
		"clamped bottom-left card stays inside viewport margins"
	)

	# Bottom-right anchor colliding with minimap -> must clear BOTH minimap and zoom bar
	var anchor_br := Vector2(960.0, 490.0)
	var pos_br: Vector2 = TooltipLayer.clamp_rect_avoiding(card_sz, anchor_br, vp, [zoom_bar, minimap], 12.0)
	var rect_br := Rect2(pos_br, card_sz)
	assert_false(rect_br.intersects(minimap), "bottom-right floating card clears minimap")
	assert_false(rect_br.intersects(zoom_bar), "bottom-right floating card clears zoom bar")
	assert_true(
		pos_br.x >= 12.0 and pos_br.y >= 12.0 and rect_br.end.x <= vp.x - 12.0 and rect_br.end.y <= vp.y - 12.0,
		"clamped bottom-right card stays inside viewport margins"
	)


func test_item_card_tooltip_shrink_wraps_phu_weapon_without_empty_parchment_tail() -> void:
	var gd: GameData = game_data()
	var hud_cfg: Dictionary = gd.file("ui_hud")
	LinkStyle.configure(Dictionary(hud_cfg.get("link_styles", {})))

	var items := ItemFactory.new(gd)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var phu: Dictionary = items.artifact(rng, 0, 0, "none", "phu")
	var item_card: Dictionary = ItemCard.build(gd, phu, {
		"icon": GameQuery.item_icon(phu),
		"art_icon_fn": Callable(GameQuery, "art_icon"),
		"value": 22,
		"equipped_slot": "weapon",
	})

	var layer: TooltipLayer = auto_free(TooltipLayer.new())
	layer.loc = TestFixtures.test_loc("en", gd)
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer.size = Vector2(1280.0, 720.0)
	add_child(layer)

	var src: Control = auto_free(Control.new())
	src.position = Vector2(180.0, 340.0)
	src.size = Vector2(120.0, 120.0)
	add_child(src)
	layer._root_source = src

	# Absent colourblind meta must not error or return true
	assert_false(layer._is_colourblind({}), "_is_colourblind safely handles absent colourblind metadata")

	layer.chain.open_keyboard("phu_tip", {
		"id": "phu_tip",
		"title": str(phu.get("name", "Phủ")),
		"icon": GameQuery.item_icon(phu),
		"item_card": item_card,
	})
	layer._sync()
	await get_tree().process_frame
	layer._place_all_if_dirty()
	await get_tree().process_frame
	layer._place_all_if_dirty()

	var card: Control = layer.view(0)
	assert_true(card != null, "Phủ item card tooltip built")
	var min_sz: Vector2 = card.get_combined_minimum_size()
	assert_true(
		card.size.y < 520.0,
		"Phủ weapon tooltip stays compact without ~605-650 px bloat (got %.1f px)" % card.size.y
	)
	assert_true(
		absf(card.size.y - min_sz.y) <= 24.0,
		"Phủ tooltip shrink-wraps within <= 24 px of combined minimum height (size=%.1f, min=%.1f)"
		% [card.size.y, min_sz.y]
	)
	var scroll: ScrollContainer = card.find_child("BodyScroll", true, false) as ScrollContainer
	assert_true(scroll != null, "BodyScroll exists")
	assert_eq(
		scroll.vertical_scroll_mode,
		ScrollContainer.SCROLL_MODE_DISABLED,
		"compact Phủ weapon card stays unscrollable"
	)
	var footer: Control = card.find_child("ItemCardFooter", true, false) as Control
	assert_true(footer != null, "ItemCardFooter rendered")
	var trailing_tail: float = (card.global_position.y + card.size.y) - (footer.global_position.y + footer.size.y)
	assert_true(
		trailing_tail <= 24.0,
		"empty trailing parchment below ItemCardFooter must be <= 24 px (got %.1f px)" % trailing_tail
	)


func test_realm_frame_apertures_and_panel_aperture_clip_reparenting() -> void:
	for r in range(5):
		var ap: Vector4 = Illustrated.realm_frame_aperture(r)
		assert_true(
			ap.x > 0.0 and ap.z < 1.0 and ap.x < ap.z,
			"realm %d aperture horizontal bounds valid (%s)" % [r, str(ap)]
		)
		assert_true(
			ap.y > 0.0 and ap.w < 1.0 and ap.y < ap.w,
			"realm %d aperture vertical bounds valid (%s)" % [r, str(ap)]
		)
	var ap0: Vector4 = Illustrated.realm_frame_aperture(0)
	var ap1: Vector4 = Illustrated.realm_frame_aperture(1)
	var ap3: Vector4 = Illustrated.realm_frame_aperture(3)
	var ap4: Vector4 = Illustrated.realm_frame_aperture(4)
	assert_eq(ap0, Vector4(0.05, 0.04, 0.95, 0.96), "realm 0 widened aperture matches bezel tuck")
	assert_eq(ap1, Vector4(0.07, 0.05, 0.93, 0.94), "realm 1 widened aperture matches bezel tuck")
	assert_eq(ap3, Vector4(0.09, 0.105, 0.91, 0.93), "realm 3 widened aperture matches bezel tuck")
	assert_eq(ap4, Vector4(0.08, 0.15, 0.92, 0.92), "realm 4 widened aperture matches bezel tuck")
	assert_true(ap4.y > ap0.y, "higher realm crown reserves deeper top margin (ap4.y=%.2f > ap0.y=%.2f)" % [ap4.y, ap0.y])
	assert_eq(Illustrated.realm_frame_aperture(-1), ap0, "negative realm_index falls back to realm 0 aperture")

	var img := Image.create(128, 192, false, Image.FORMAT_RGB8)
	var ptex := ImageTexture.create_from_image(img)
	var host: PanelContainer = auto_free(Illustrated.portrait_frame(ptex, Vector2(96.0, 112.0)))
	var ov: TextureRect = Illustrated.attach_realm_portrait_frame(host, 4)
	assert_true(ov != null and ov.visible, "realm 4 portrait frame overlay attached and visible")
	assert_eq(ov.get_index(), host.get_child_count() - 1, "overlay sits as last child of host")
	assert_true(
		host.get_theme_stylebox(&"panel") is StyleBoxEmpty,
		"PanelContainer outer panel cleared to transparent StyleBoxEmpty"
	)
	var ap_host: Control = host.get_node_or_null("PortraitApertureHost") as Control
	assert_true(ap_host != null, "PortraitApertureHost created under PanelContainer host")
	var ap_clip: Control = ap_host.get_node_or_null("PortraitApertureClip") as Control
	assert_true(ap_clip != null and ap_clip.clip_contents, "PortraitApertureClip exists with clip_contents enabled")
	assert_near(ap_clip.anchor_left, ap4.x, 0.001, "realm 4 clip anchor_left")
	assert_near(ap_clip.anchor_top, ap4.y, 0.001, "realm 4 clip anchor_top")
	assert_near(ap_clip.anchor_right, ap4.z, 0.001, "realm 4 clip anchor_right")
	assert_near(ap_clip.anchor_bottom, ap4.w, 0.001, "realm 4 clip anchor_bottom")
	var bg: ColorRect = ap_clip.get_node_or_null("PortraitApertureBg") as ColorRect
	assert_true(bg != null and bg.get_index() == 0, "dark PortraitApertureBg sits at index 0 inside PortraitApertureClip")
	assert_eq(bg.color, Color("#1A110B"), "PortraitApertureBg uses #1A110B backing")
	var art: TextureRect = ap_clip.get_node_or_null("Art") as TextureRect
	assert_true(art != null, "Art preserved inside PortraitApertureClip")
	assert_eq(art.stretch_mode, TextureRect.STRETCH_KEEP_ASPECT_COVERED, "Art retains STRETCH_KEEP_ASPECT_COVERED")
	assert_true(host.get_node_or_null("Art") == null, "Art reparented out of host direct children")

	# Re-attaching a different realm updates anchors in place without duplicating PortraitApertureHost
	Illustrated.attach_realm_portrait_frame(host, 1)
	var host_count: int = 0
	for ch in host.get_children():
		if ch.name == "PortraitApertureHost":
			host_count += 1
	assert_eq(host_count, 1, "switching realm does not duplicate PortraitApertureHost")
	assert_eq(ap_host.get_child_count(), 1, "switching realm does not duplicate PortraitApertureClip")
	assert_near(ap_clip.anchor_left, ap1.x, 0.001, "realm 1 updated anchor_left")
	assert_near(ap_clip.anchor_top, ap1.y, 0.001, "realm 1 updated anchor_top")
	assert_near(ap_clip.anchor_right, ap1.z, 0.001, "realm 1 updated anchor_right")
	assert_near(ap_clip.anchor_bottom, ap1.w, 0.001, "realm 1 updated anchor_bottom")
	assert_true(ap_clip.get_node_or_null("Art") == art, "Art remains intact after realm switch")
	assert_eq(ov.get_index(), host.get_child_count() - 1, "overlay stays last child after realm switch")
	assert_eq(int(host.get_meta("realm_frame_index", -1)), 1, "realm_frame_index metadata updated to 1")

	# Reverting to realm_index = -1 clears stale realm_frame_index meta and faded toggle updates modulate cleanly
	Illustrated.attach_realm_portrait_frame(host, 4)
	assert_eq(int(host.get_meta("realm_frame_index", -1)), 4, "realm_frame_index set to 4 before generic revert")
	Illustrated.attach_realm_portrait_frame(host, -1, "PortraitHeroFrameOverlay", true)
	assert_false(host.has_meta("realm_frame_index"), "realm_index = -1 clears stale realm_frame_index metadata")
	assert_true(ov.modulate.a < 0.9, "faded = true dims frame overlay modulate")
	assert_true(ap_clip.modulate.a < 0.9, "faded = true dims PortraitApertureClip modulate")
	Illustrated.attach_realm_portrait_frame(host, -1, "PortraitHeroFrameOverlay", false)
	assert_eq(ov.modulate, Color.WHITE, "faded = false restores frame overlay Color.WHITE")
	assert_eq(ap_clip.modulate, Color.WHITE, "faded = false restores PortraitApertureClip Color.WHITE")


func test_realm_index_of_and_responsive_stat_grid_480px_breakpoint() -> void:
	assert_eq(UiSymbols.realm_index_of({}), -1, "realm_index_of({}) returns -1 without coercing unknown realm to 0")
	assert_eq(UiSymbols.realm_index_of({"realm_index": 3}), 3, "realm_index_of reads explicit realm_index 3")

	var items: Array = [
		{"label": "A", "value": "1"},
		{"label": "B", "value": "2"},
		{"label": "C", "value": "3"},
		{"label": "D", "value": "4"},
	]
	var grid: GridContainer = auto_free(Illustrated.responsive_stat_grid(null, items, 460.0, 115.0, 4))
	assert_eq(grid.columns, 2, "4-item strip at 460 px folds cleanly to 2 columns via h_gap + 480 px breakpoint")


func test_game_query_player_includes_top_level_realm_index() -> void:
	var s: GameSession = cached_session()
	var p0: Dictionary = GameQuery.player(s)
	assert_true(p0.has("realm_index"), "GameQuery.player includes top-level realm_index key")
	assert_eq(int(p0["realm_index"]), s.player.realm_index, "GameQuery.player realm_index matches session.player")
	s.player.realm_index = 4
	var p4: Dictionary = GameQuery.player(s)
	assert_eq(int(p4["realm_index"]), 4, "GameQuery.player realm_index reflects breakthrough to realm 4")


func test_window_icon_map_gives_succession_distinct_tp_than_hon_icon() -> void:
	assert_eq(UiSymbols.window_icon_id("succession"), "tp_than_hon", "succession maps to distinct tp_than_hon icon")
	assert_eq(UiSymbols.window_icon_id("reincarnation"), "tp_than_hon", "reincarnation maps to tp_than_hon")
	assert_eq(UiSymbols.window_icon_id("karma"), "tp_than_hon", "karma maps to tp_than_hon")
	assert_eq(UiSymbols.window_icon_id("dao_do"), "win_dao_do", "dao_do retains win_dao_do")
	assert_true(
		UiSymbols.window_icon_id("succession") != UiSymbols.window_icon_id("dao_do"),
		"succession and dao_do window icons must remain distinct"
	)
	assert_true(UiSymbols.tex(UiSymbols.window_icon_id("succession")) != null, "succession icon texture loads cleanly")
