extends DaoTestSuite
## Unit tests for Lane 2B: EconomyWindow + WindowHost deep-linking + MapView MODE_GOODS cutout icons.
## Verifies ADR-0005 (zero built-in tooltip_text), ADR-0006 (pure presentation over GameQuery.economy_view),
## filters/search/sorting/dossier/markets tab, deep-link routing, province jump signal, and MapView goods decluttering.

static var _cached_gd: GameData = null


static func _small_gd() -> GameData:
	if _cached_gd != null:
		return _cached_gd
	var base: GameData = GameData.load_from("res://assets/data")
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	var cast: int = 0
	for n in Dictionary(base.file("world_history").get("living_cast_by_realm", {})).values():
		cast += int(n)
	wg["people"]["world_cultivators"] = cast + 20
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_cached_gd = gd
	return _cached_gd


func _session(seed_val: int = 6204) -> GameSession:
	return TestFixtures.cached_session(
		seed_val,
		{"mode": "roll", "name": "Thương Hội Thử", "gender": "male", "origin": "tan_tu"},
		_small_gd()
	)


static func _assert_no_builtin_tips(suite: DaoTestSuite, root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		var ctrl: Control = c as Control
		suite.assert_eq(ctrl.tooltip_text, "", "ADR-0005: Control %s must not use Control.tooltip_text" % ctrl.name)


func test_economy_window_renders_sample_view_filters_dossier_and_province_jump() -> void:
	var w: EconomyWindow = auto_free(EconomyWindow.new())
	add_child(w)
	var sv: Dictionary = EconomyWindow.sample_view()
	w.show_view(sv, "", false)

	assert_eq(w.kind(), "economy")
	assert_eq(w.active_tab(), "goods")
	assert_eq(w.visible_good_ids().size(), 4, "all 4 sample goods shown initially")
	assert_true(w.desired_width_px(1920.0) >= 820.0 and w.desired_width_px(1920.0) <= 920.0, "wide ledger width on 1080p+")
	assert_true(w.desired_width_px(1280.0) < 880.0, "compact width scales down gracefully on 720p")
	assert_true(w.desired_width_px(800.0) <= 768.0, "narrow viewport clamps within screen")
	_assert_no_builtin_tips(self, w)

	# Verify summary tiles exist
	for tile_name in ["SummaryWorldOutput", "SummaryMarkets", "SummarySpecialties", "SummaryPlayerMarket"]:
		assert_true(w.find_child(tile_name, true, false) != null, "summary tile %s rendered" % tile_name)

	# Category filters
	w.set_kind_filter("herb")
	assert_eq(w.visible_good_ids(), ["ngung_khi_thao"], "herb filter shows only herbs")
	w.set_kind_filter("ore")
	assert_eq(w.visible_good_ids(), ["xich_dong"], "ore filter shows only ores")
	w.set_kind_filter("beast")
	assert_eq(w.visible_good_ids(), ["yeu_dan"], "beast filter shows only beast goods")
	w.set_kind_filter("special")
	assert_eq(w.visible_good_ids(), ["thien_hoa_tinh"], "special filter shows only specials")
	w.set_kind_filter("all")
	assert_eq(w.visible_good_ids().size(), 4, "all filter restores full list")

	# Specialties Only filter
	w.set_specialties_only(true)
	assert_eq(w.visible_good_ids(), ["thien_hoa_tinh"], "specialties filter keeps only specialty goods")
	w.set_specialties_only(false)

	# Search filter (by id, name, element)
	w.set_search_text("xich_dong")
	assert_eq(w.visible_good_ids(), ["xich_dong"], "search matches id")
	w.set_search_text("hoa")
	assert_eq(w.visible_good_ids().size(), 2, "search matches element hoa (yeu_dan + thien_hoa_tinh)")
	w.set_search_text("")

	# Sort modes
	w.set_sort_by("output")
	assert_eq(w.visible_good_ids()[0], "ngung_khi_thao", "output sort puts highest output first (510 LT)")
	w.set_sort_by("local_price")
	assert_eq(w.visible_good_ids()[0], "thien_hoa_tinh", "local_price sort puts highest local price mult first (1.46x)")
	w.set_sort_by("rarity")
	assert_eq(w.visible_good_ids()[0], "thien_hoa_tinh", "rarity sort puts rarity 5 first")
	w.set_sort_by("name")
	assert_eq(w.visible_good_ids()[0], "ngung_khi_thao", "name sort orders alphabetically")

	# Dossier & Province jump signal
	w.select_good("xich_dong")
	var hero_ic: TextureRect = w.find_child("DossierHeroIcon", true, false) as TextureRect
	assert_true(hero_ic != null and hero_ic.texture != null, "dossier renders 64x64 backgroundless good icon")
	var title_lbl: Label = w.find_child("DossierTitle", true, false) as Label
	assert_true(title_lbl != null and title_lbl.text == "Xích Đồng", "dossier title matches selected good")
	var jumped: Array = []
	w.open_requested.connect(func(k: String, subj: String, sect: String): jumped.append([k, subj, sect]))
	var prov_btn: Button = w.find_child("ProvJump_12", true, false) as Button
	assert_true(prov_btn != null, "top producing province button rendered")
	prov_btn.pressed.emit()
	assert_eq(jumped, [["provinces", "12", ""]], "clicking top producing province emits open_requested('provinces', '12', '')")


func test_economy_window_markets_tab_and_deep_linking() -> void:
	var w: EconomyWindow = auto_free(EconomyWindow.new())
	add_child(w)
	var sv: Dictionary = EconomyWindow.sample_view()

	# Deep-link directly to good via show_view
	w.show_view(sv, "good:xich_dong", false)
	assert_eq(w.active_tab(), "goods")
	assert_eq(w.selected_good_id(), "xich_dong", "good:<id> deep-link selects Trade Goods tab & good")

	# Deep-link directly to market_id -> switches to Regional Markets tab
	w.select_focus("mk:2")
	assert_eq(w.active_tab(), "markets", "market_id deep-link selects Regional Markets tab")
	assert_eq(w.focused_market_id(), "mk:2", "focused_market_id tracks target market")
	assert_true(w.find_child("MarketCard_mk_1", true, false) != null, "mk:1 market card rendered")
	assert_true(w.find_child("MarketCard_mk_2", true, false) != null, "mk:2 market card rendered")
	assert_true(w.find_child("YouAreHereBadge", true, false) != null, "player market displays You are here badge")
	assert_true(w.find_child("ClassPrice_herb1", true, false) != null, "class price index pills rendered")
	_assert_no_builtin_tips(self, w)

	# Clicking a top-produced good chip on a market card jumps back to that good in Trade Goods tab
	var good_chip: Button = w.find_child("MarketGood_mk_2_yeu_dan", true, false) as Button
	assert_true(good_chip != null, "top produced good chip exists on market card")
	good_chip.pressed.emit()
	assert_eq(w.active_tab(), "goods", "clicking market good chip jumps to Trade Goods tab")
	assert_eq(w.selected_good_id(), "yeu_dan", "jumping from market selects the clicked good")

	# Deep-link market_id + sub_target good_id -> focuses that good!
	w.select_focus("mk:2", "thien_hoa_tinh")
	assert_eq(w.active_tab(), "goods", "market_id + sub_target good focuses Trade Goods tab")
	assert_eq(w.selected_good_id(), "thien_hoa_tinh", "sub_target good selected")
	assert_eq(w.focused_market_id(), "mk:2", "market context retained")


func test_economy_window_live_game_query_all_36_goods_and_window_host_history() -> void:
	var s := _session()
	var ev: Dictionary = GameQuery.economy_view(s)
	assert_eq(Array(ev.get("goods", [])).size(), 53, "live economy_view has all 53 raw trade goods (28 herbs + 25 materials)")

	var host: WindowHost = auto_free(WindowHost.new())
	var ew := EconomyWindow.new()
	host.register(ew)
	host.reader = func(k: String, _subj: String) -> Dictionary:
		return ev if k == "economy" else {}
	add_child(host)

	assert_true(host.has_kind("economy"), "WindowHost registered economy window")
	assert_true(host.open("economy", "good:xich_dong", ""), "WindowHost opens economy with good deep-link")
	assert_eq(host.current_kind(), "economy")
	assert_eq(ew.active_tab(), "goods")
	assert_eq(ew.selected_good_id(), "xich_dong", "WindowHost passes subject deep-link to EconomyWindow")
	assert_eq(ew.visible_good_ids().size(), 53, "all 53 live trade goods rendered in ledger")

	# Every single one of the 36 goods has a valid backgroundless texture
	for g_v in Array(ev.get("goods", [])):
		var g: Dictionary = g_v as Dictionary
		var gid: String = str(g.get("id", ""))
		var row_btn: Button = ew.find_child("GoodRow_" + gid, true, false) as Button
		assert_true(row_btn != null, "row rendered for %s" % gid)
		var ic: TextureRect = row_btn.find_child("GoodIcon", true, false) as TextureRect
		assert_true(ic != null and ic.texture != null, "non-null backgroundless icon texture for %s" % gid)

	# Season-end in-place refresh preserves active user selection instead of snapping back to initial deep-link
	ew.set_tab("markets")
	host.refresh()
	assert_eq(ew.active_tab(), "markets", "WindowHost.refresh() preserves active tab across season refresh")

	# Fresh open with a real market_id deep-link switches to Regional Markets tab
	var markets: Array = Array(ev.get("markets", []))
	assert_true(markets.size() >= 1, "live economy has regional markets")
	var first_mid: String = str((markets[0] as Dictionary).get("market_id", ""))
	assert_true(host.open("economy", first_mid, ""), "WindowHost opens economy focused on market_id")
	assert_eq(ew.active_tab(), "markets")
	assert_eq(ew.focused_market_id(), first_mid)
	_assert_no_builtin_tips(self, host)
	s.shutdown()


func test_map_view_goods_mode_icons_transparency_and_decluttering() -> void:
	var gd := _small_gd()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}
	var mv: MapView = auto_free(MapView.new())
	mv.size = Vector2(1920, 1080)
	mv.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	mv.set_accessibility(true, false)
	add_child(mv)

	# Verify backgroundless PNG texture resolution & actual alpha channel transparency
	for path in [
		"res://assets/icons/trade_goods/xich_dong.png",
		"res://assets/icons/trade_goods/class_herb1.png",
		"res://assets/icons/trade_goods/class_ore1.png",
		"res://assets/icons/trade_goods/class_beast1.png",
		"res://assets/icons/trade_goods/class_special1.png",
	]:
		var tex: Texture2D = MapView.good_icon_texture(path)
		assert_true(tex != null, "MapView resolves trade-good texture: %s" % path)
		var img: Image = tex.get_image()
		assert_true(img != null and not img.is_empty(), "texture image readable: %s" % path)
		assert_true(img.get_pixel(0, 0).a < 0.1, "corner pixel is transparent (backgroundless): %s" % path)

	# Populate live provinces goods & enter MODE_GOODS
	var s := _session()
	var provs: Array = GameQuery.provinces(s)
	var colours: Dictionary = {}
	var goods_map: Dictionary = {}
	var hue: Dictionary = MapView.goods_palette(false)
	for r in provs:
		var pid_i: int = int(r.id)
		var st: Dictionary = Dictionary(r.get("stats", {}))
		var g: String = str(st.get("main_good", ""))
		for k in hue:
			if g.begins_with(k):
				colours[pid_i] = Color(hue[k], 0.85 if str(r.get("kind", "")) == "settlement" else 0.45)
		var g_icon: String = str(st.get("main_good_icon", ""))
		if g_icon != "":
			goods_map[pid_i] = {
				"icon": g_icon,
				"good_id": str(st.get("main_good_item", "")),
				"class_id": g,
				"name": str(st.get("main_good_item_name", "")),
				"kind": str(r.get("kind", "")),
			}

	mv.set_province_colours(colours, MapView.MODE_GOODS)
	mv.set_province_goods(goods_map)
	assert_eq(mv.province_mode(), MapView.MODE_GOODS)
	assert_true(mv.province_goods().size() > 100, "province_goods populated for >100 provinces")

	# Far zoom plan: decluttered (zero overlapping icon rects) and valid sizes (16..36px)
	var far_plan: Array[Dictionary] = mv.goods_icon_draw_plan()
	assert_true(far_plan.size() >= 15, "far zoom draws visible decluttered trade-good icons (%d)" % far_plan.size())
	for i in far_plan.size():
		var ri: Rect2 = far_plan[i]["rect"] as Rect2
		assert_true(ri.size.x >= 15.9 and ri.size.x <= 36.1, "icon size stays within 16..36 px")
		assert_true(far_plan[i]["tex"] != null, "planned icon has resolved Texture2D")
		for j in range(i + 1, far_plan.size()):
			var rj: Rect2 = far_plan[j]["rect"] as Rect2
			assert_false(ri.intersects(rj), "decluttered goods icons never overlap on screen")

	# Returning to terrain mode clears goods icons cleanly
	mv.set_province_colours({}, MapView.MODE_TERRAIN)
	assert_eq(mv.province_mode(), MapView.MODE_TERRAIN)
	assert_true(mv.province_goods().is_empty(), "returning to terrain mode clears province_goods")
	assert_true(mv.goods_icon_draw_plan().is_empty(), "draw plan empty when not in MODE_GOODS")
	s.shutdown()


func test_economy_window_textnorm_ime_safe_locale_format_and_empty_market_focus() -> void:
	var w: EconomyWindow = auto_free(EconomyWindow.new())
	add_child(w)
	var sv: Dictionary = EconomyWindow.sample_view()
	# Add a Vietnamese-diacritic good and a multi-region specialty + season-0 idle link test case.
	var goods: Array = Array(sv["goods"])
	goods.append({
		"id": "huyen_hoang_thach", "name": "Huyền Hoàng Thạch", "kind": "ore", "good_class": "ore2", "element": "tho",
		"rarity": 4, "unit_value": 180.0, "weight": 3.5,
		"icon": "res://assets/icons/trade_goods/xich_dong.png",
		"class_icon": "res://assets/icons/trade_goods/class_ore2.png",
		"is_specialty": true, "producing_regions": 4, "qualifying_regions": 2,
		"specialty_region_names": ["Trung Châu", "Bắc Minh"],
		"world_output": 1420.0, "world_stock": 2350.0,
		"avg_price_mult": 1.22, "local_price_mult": 1.18, "local_scarcity": 1.15, "local_stock": 42.5,
		"local_unit_price": 212.4,
		"min_market": {"market_id": "mk:1", "region_name": "Trung Châu", "price_mult": 1.05, "unit_price": 189.0},
		"max_market": {"market_id": "mk:2", "region_name": "Bắc Minh", "price_mult": 1.42, "unit_price": 255.6},
		"top_provinces": [], "market_prices": [], "used_in_crafts": [],
	})
	sv["goods"] = goods
	w.show_view(sv, "", false)

	# 1. TextNorm.fold() diacritic-insensitive search ("huyen hoang" matches "Huyền Hoàng Thạch")
	w.set_search_text("huyen hoang")
	assert_eq(w.visible_good_ids(), ["huyen_hoang_thach"], "TextNorm.fold() matches 'Huyền Hoàng Thạch' via 'huyen hoang'")
	w.set_search_text("xich dong")
	assert_eq(w.visible_good_ids(), ["xich_dong"], "TextNorm.fold() matches 'Xích Đồng' via 'xich dong'")
	w.set_search_text("")

	# 2. Vietnamese IME safety: text_changed must NOT detach or reparent _search
	var search_le: LineEdit = w.find_child("EconomySearch", true, false) as LineEdit
	assert_true(search_le != null and search_le.is_inside_tree(), "EconomySearch mounted in tree")
	var parent_before: Node = search_le.get_parent()
	var exit_count: Array[int] = [0]
	search_le.tree_exited.connect(func(): exit_count[0] += 1)
	search_le.text = "thien hoa"
	search_le.text_changed.emit("thien hoa")
	assert_eq(exit_count[0], 0, "IME safety: _on_search_changed must never detach _search from tree")
	assert_eq(search_le.get_parent(), parent_before, "IME safety: _search keeps exact same parent across search updates")
	assert_eq(w.visible_good_ids(), ["thien_hoa_tinh"], "in-place search filters ledger to Thiên Hỏa Tinh")

	# Esc / cancel_inline clears active search before closing the window
	assert_true(w.cancel_inline(), "cancel_inline consumes Esc to clear active search")
	assert_eq(w.search_query(), "", "search cleared by cancel_inline")
	assert_eq(w.visible_good_ids().size(), 5, "clearing search restores all 5 goods")
	assert_false(w.cancel_inline(), "second cancel_inline returns false so WindowHost may close window")

	# 3. Empty-market unattached province deep-link: select_focus("", "xich_dong")
	w.set_tab("markets")
	assert_eq(w.active_tab(), "markets")
	w.select_focus("", "xich_dong")
	assert_eq(w.active_tab(), "goods", "select_focus('', 'xich_dong') normalizes sub into target and opens Goods tab")
	assert_eq(w.selected_good_id(), "xich_dong", "select_focus('', 'xich_dong') selects flagship good")

	# 4. Selected row & active tab visual hierarchy (Art Bible §7.12)
	var sel_row: Button = w.find_child("GoodRow_xich_dong", true, false) as Button
	assert_true(sel_row != null, "selected row rendered")
	var seal_bar: ColorRect = sel_row.get_node_or_null("SelectedSealBar") as ColorRect
	assert_true(seal_bar != null and seal_bar.color.is_equal_approx(Illustrated.CINNABAR), "selected row has 4px Cinnabar left seal bar")
	var sel_sb: StyleBoxFlat = sel_row.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(sel_sb != null and sel_sb.bg_color.is_equal_approx(EconomyWindow.ROW_PAPER_SEL), "selected row uses #DFCCA0 recessed parchment fill")
	assert_true(sel_sb.border_color.is_equal_approx(Illustrated.GILT), "selected row uses #5E4316 gilt border (no #C9A25A brass on parchment)")
	var tab_goods: Button = w.find_child("Tab_goods", true, false) as Button
	var tab_pressed_sb: StyleBoxFlat = tab_goods.get_theme_stylebox(&"pressed") as StyleBoxFlat
	assert_true(tab_pressed_sb != null and tab_pressed_sb.bg_color.is_equal_approx(EconomyWindow.ROSEWOOD_ACTIVE), "active tab pressed fill stays lit ROSEWOOD_ACTIVE")
	assert_true(tab_goods.get_theme_color(&"font_pressed_color").is_equal_approx(Color("#FFF4DB")), "active tab pressed text uses bright #FFF4DB")

	# 5. Specialty major regions + specialty_region_names in dossier
	w.select_good("huyen_hoang_thach")
	var spec_reg_lbl: Label = w.find_child("SpecialtyRegionsLabel", true, false) as Label
	assert_true(spec_reg_lbl != null and spec_reg_lbl.text.contains("Trung Châu") or (spec_reg_lbl != null and spec_reg_lbl.text.contains("ui.economy.dossier.specialty_regions")), "specialty region names rendered in dossier")

	# 6. LocaleFormat formatting (EN vs VI separators)
	var l10n_cfg: Dictionary = _small_gd().file("l10n_config")
	var loc_en := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_en.set_locale("en")
	w.loc = loc_en
	assert_eq(w._fmt_lt(1420.0), "1,420", "EN LocaleFormat formats thousands with comma")
	assert_eq(w._fmt_lt(13.2), "13.2", "EN LocaleFormat formats decimals with period")
	assert_eq(w._fmt_mult(1.46), "1.46×", "EN LocaleFormat formats price mult with period")

	var loc_vi := Loc.new(l10n_cfg, TranslationDomain.new(), "res://assets/l10n/ui", "", _small_gd())
	loc_vi.set_locale("vi")
	w.loc = loc_vi
	assert_eq(w._fmt_lt(1420.0), "1.420", "VI LocaleFormat formats thousands with dot")
	assert_eq(w._fmt_lt(13.2), "13,2", "VI LocaleFormat formats decimals with comma")
	assert_eq(w._fmt_mult(1.46), "1,46×", "VI LocaleFormat formats price mult with comma")
	w.loc = loc_en

	# 7. Compact 720p mode: single-row SummaryStrip + MarketPricesTable hides Supply column
	w.compact = false
	w.show_view(sv, "good:xich_dong", false)
	assert_true(w.find_child("ColSupplyHeader", true, false) != null, "desktop MarketPricesTable shows Supply column")
	w.compact = true
	w.show_view(sv, "good:xich_dong", false)
	var strip: Control = w.find_child("SummaryStrip", true, false) as Control
	assert_true(strip is HBoxContainer, "compact SummaryStrip collapses to a single-row HBoxContainer")
	for tile_name in ["SummaryWorldOutput", "SummaryMarkets", "SummarySpecialties", "SummaryPlayerMarket"]:
		var pill: Control = w.find_child(tile_name, true, false) as Control
		assert_true(pill != null, "compact summary pill %s exists" % tile_name)
		assert_true(pill.custom_minimum_size.y >= 36.0 and pill.custom_minimum_size.y <= 44.0, "compact pill height in 36..44px range")
	assert_true(w.find_child("ColSupplyHeader", true, false) == null, "compact MarketPricesTable hides Supply column")

	# 8. ClassPrice tooltip uses human-readable class name & season 0 idle link uses ui.economy.link_idle_turn0
	var sv0: Dictionary = sv.duplicate(true)
	sv0["season"] = 0
	var mk0: Dictionary = (sv0["markets"] as Array)[0] as Dictionary
	((mk0["links"] as Array)[0] as Dictionary)["flow_lt"] = 0.0
	w.compact = false
	w.show_view(sv0, "markets", false)
	var cls_pill: Control = w.find_child("ClassPrice_herb1", true, false) as Control
	assert_true(cls_pill != null, "ClassPrice_herb1 rendered")
	var cls_tip: Dictionary = Dictionary(cls_pill.get_meta(TooltipLayer.META, {}))
	assert_true(str(cls_tip.get("title", "")) != "HERB1", "ClassPrice tooltip uses human-readable class name instead of raw HERB1")
	var lk_btn: Button = w.find_child("TradeLink_mk_1_mk_2", true, false) as Button
	assert_true(lk_btn != null and not lk_btn.text.contains("0 LT"), "season 0 idle link avoids 'Balanced · 0 LT'")
	_assert_no_builtin_tips(self, w)


func test_map_view_goods_plan_cache_specialty_pip_and_far_zoom_hover_tooltip() -> void:
	var gd := _small_gd()
	var cfg: Dictionary = gd.file("ui_hud").get("greybox", {}).duplicate(true)
	cfg["far_layer"] = ""
	cfg["near_layer"] = ""
	cfg["place_sprites"] = ""
	cfg["near_hi"] = ""
	cfg["terrain_shader"] = {}
	var mv: MapView = auto_free(MapView.new())
	mv.size = Vector2(1920, 1080)
	mv.setup(ContinentGrid.from_continent(gd), cfg, 4.0)
	mv.set_accessibility(true, false)
	add_child(mv)

	var s := _session()
	var provs: Array = GameQuery.provinces(s)
	var colours: Dictionary = {}
	var goods_map: Dictionary = {}
	var hue: Dictionary = MapView.goods_palette(false)
	var spec_pid: int = 0
	for r in provs:
		var pid_i: int = int(r.id)
		var st: Dictionary = Dictionary(r.get("stats", {}))
		var g: String = str(st.get("main_good", ""))
		for k in hue:
			if g.begins_with(k):
				colours[pid_i] = Color(hue[k], 0.85 if str(r.get("kind", "")) == "settlement" else 0.45)
		var g_icon: String = str(st.get("main_good_icon", ""))
		if g_icon != "":
			var mark_spec: bool = spec_pid == 0 and str(r.get("kind", "")) == "settlement"
			if mark_spec:
				spec_pid = pid_i
			goods_map[pid_i] = {
				"icon": g_icon,
				"good_id": str(st.get("main_good_item", "")),
				"class_id": g,
				"name": str(st.get("main_good_item_name", "")),
				"kind": str(r.get("kind", "")),
				"is_specialty": mark_spec,
				"output_lt": 1420.0 if mark_spec else 120.0,
				"region_name": "Trung Châu",
				"class_label": ProvinceWindow.good_name(g) if g != "" else "",
			}
	assert_true(spec_pid > 0, "selected a real settlement province as specialty test target")

	mv.set_province_colours(colours, MapView.MODE_GOODS)
	mv.set_province_goods(goods_map)

	# 1. Cached draw plan invariance: repeated stationary calls trigger ZERO extra rebuilds
	var rebuilds_before: int = mv.goods_plan_rebuild_count()
	var plan1: Array[Dictionary] = mv.goods_icon_draw_plan()
	assert_eq(mv.goods_plan_rebuild_count(), rebuilds_before + 1, "first plan call builds cache once")
	var plan2: Array[Dictionary] = mv.goods_icon_draw_plan()
	var plan3: Array[Dictionary] = mv.goods_icon_draw_plan()
	assert_eq(mv.goods_plan_rebuild_count(), rebuilds_before + 1, "stationary repeated calls hit cache with ZERO rebuilds")
	assert_eq(plan1.size(), plan2.size(), "cached plan preserves identical item count")
	assert_eq(plan2.size(), plan3.size(), "cached plan stable across calls")

	# Verify specialty flag is preserved in cached draw plan
	var found_spec_in_plan: bool = false
	for item in plan1:
		if int(item.get("province_id", 0)) == spec_pid:
			found_spec_in_plan = bool(item.get("is_specialty", false))
			break
	assert_true(found_spec_in_plan, "specialty settlement province carries is_specialty=true in cached draw plan")

	# Pan invalidates cache and triggers exactly one rebuild
	mv._center += Vector2(2.0, 1.0)
	mv.goods_icon_draw_plan()
	assert_eq(mv.goods_plan_rebuild_count(), rebuilds_before + 2, "panning invalidates cache and rebuilds once")

	# 2. Goods mode hover tooltip at FAR zoom (near_weight < 0.5)
	mv.zoom_fit()
	assert_true(mv.near_weight() < 0.5, "verified MapView is at far zoom")
	var tip_direct: Dictionary = mv.goods_hover_tooltip(spec_pid)
	assert_true(str(tip_direct.get("title", "")) != "", "goods hover tooltip has province title")
	assert_true(str(tip_direct.get("fact", "")).contains("✦"), "specialty province hover fact shows specialty badge")
	assert_true(str(tip_direct.get("summary", "")).contains("Trung Châu"), "hover summary includes region name")
	var tip_lines: Array = Array(tip_direct.get("lines", []))
	assert_eq(tip_lines.size(), 2, "hover tooltip carries seasonal output + click-to-open lines")

	# Simulate mouse motion at far zoom over spec_pid's inner point
	if mv._prov_at.has(spec_pid):
		var at_tile: Vector2 = mv._prov_at[spec_pid] as Vector2
		var local_pos: Vector2 = mv._origin() + at_tile * mv.tile_scale()
		if mv.province_at(local_pos) == spec_pid:
			var mm := InputEventMouseMotion.new()
			mm.position = local_pos
			mv._gui_input(mm)
			var meta_tip: Variant = mv.get_meta(TooltipLayer.META, null)
			assert_true(meta_tip is Dictionary, "far-zoom Goods mode hover registers structured Dictionary tip on MapView")
			var td: Dictionary = meta_tip as Dictionary
			assert_eq(str(td.get("id", "")), "prov_goods_%d" % spec_pid, "far-zoom hover resolves exact province goods tooltip")
	s.shutdown()
