extends DaoTestSuite
## Lane 2A unit tests: ProvinceWindow & MarketWindow backgroundless trade-good icon integration.
## Verifies transparent RGBA trade-good cutouts, Stat_main_good flagship badge, Economy class &
## per-good cards, specialty badges, wilderness own_goods rendering, MarketWindow raw-good cutout
## routing (leaving non-raw items untouched), and World Economy navigation signals.


static func _assert_transparent_tex(tex: Texture2D, label: String) -> bool:
	if tex == null:
		return false
	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return false
	if img.is_compressed():
		img.decompress()
	var w: int = img.get_width()
	var h: int = img.get_height()
	if w <= 0 or h <= 0:
		return false
	# Backgroundless cutouts have transparent corners (alpha near 0)
	var c0: Color = img.get_pixel(0, 0)
	var c1: Color = img.get_pixel(w - 1, 0)
	var c2: Color = img.get_pixel(0, h - 1)
	var c3: Color = img.get_pixel(w - 1, h - 1)
	var min_a: float = minf(minf(c0.a, c1.a), minf(c2.a, c3.a))
	if min_a >= 0.05:
		push_warning("Expected transparent corner for %s, got min_a=%.3f" % [label, min_a])
		return false
	return true


func _enriched_province_view(is_wilderness: bool = false) -> Dictionary:
	var herb_g := {
		"id": "ngung_khi_thao",
		"name": "Ngưng Khí Thảo",
		"good_class": "herb1",
		"kind": "herb",
		"element": "moc",
		"rarity": 1,
		"value": 300.0,
		"own_value": 250.0,
		"from_wilds": 50.0,
		"unit_value": 15.0,
		"units_est": 20.0,
		"is_specialty": true,
		"icon": "res://assets/icons/trade_goods/ngung_khi_thao.png",
		"class_icon": "res://assets/icons/trade_goods/class_herb1.png",
	}
	var ore_g := {
		"id": "tinh_thiet",
		"name": "Tinh Thiết",
		"good_class": "ore1",
		"kind": "ore",
		"element": "kim",
		"rarity": 1,
		"value": 120.0,
		"own_value": 120.0,
		"from_wilds": 0.0,
		"unit_value": 20.0,
		"units_est": 6.0,
		"is_specialty": false,
		"icon": "res://assets/icons/trade_goods/tinh_thiet.png",
		"class_icon": "res://assets/icons/trade_goods/class_ore1.png",
	}
	var wild_g := {
		"id": "yeu_cot",
		"name": "Yêu Cốt",
		"good_class": "beast1",
		"kind": "beast",
		"element": "hoa",
		"rarity": 2,
		"value": 90.0,
		"own_value": 90.0,
		"from_wilds": 0.0,
		"unit_value": 30.0,
		"units_est": 3.0,
		"is_specialty": false,
		"icon": "res://assets/icons/trade_goods/yeu_cot.png",
		"class_icon": "res://assets/icons/trade_goods/class_beast1.png",
	}
	if is_wilderness:
		return {
			"id": 19,
			"key": "prov_wild_test",
			"region": 3,
			"region_id": "reg_test",
			"market_id": "mk:reg_test",
			"region_name": "Thử Vực",
			"holder_name": "",
			"kind": "wilderness",
			"seat_kind": "",
			"name": "Hoang Lâm",
			"name_han": "荒林",
			"gloss": "Wild Forest",
			"lore": "Untamed woods.",
			"tiles": 64,
			"land": {"temperate_forest": 1.0},
			"river_tiles": 2,
			"road_tiles": 0,
			"coast": false,
			"elev_mean": 180.0,
			"elev_max": 420.0,
			"places": [],
			"place_ids": {},
			"art_order": [-1],
			"passes_to": [{"province": "prov_a", "name": "Thanh Hà", "share": 0.6}, {"province": "prov_b", "name": "Lạc Thành", "share": 0.4}],
			"stats": {
				"population": 0.0,
				"capacity": 0.0,
				"development": 0,
				"access": null,
				"main_good": "beast1",
				"main_good_item": "yeu_cot",
				"main_good_item_name": "Yêu Cốt",
				"main_good_icon": "res://assets/icons/trade_goods/yeu_cot.png",
				"production": {},
				"own_output": {"beast1": 90.0, "herb1": 50.0},
				"production_goods": [wild_g],
				"own_goods": [wild_g, {
					"id": "ngung_khi_thao",
					"name": "Ngưng Khí Thảo",
					"good_class": "herb1",
					"kind": "herb",
					"element": "moc",
					"rarity": 1,
					"value": 50.0,
					"own_value": 50.0,
					"from_wilds": 0.0,
					"unit_value": 15.0,
					"units_est": 3.3,
					"is_specialty": false,
					"icon": "res://assets/icons/trade_goods/ngung_khi_thao.png",
					"class_icon": "res://assets/icons/trade_goods/class_herb1.png",
				}],
				"goods_by_class": {"beast1": [wild_g]},
				"secondary_goods": [],
				"secondary_good_items": [],
				"buildings": [],
				"slots": 0,
				"infrastructure": 0,
				"usage": 0,
			},
		}
	return {
		"id": 7,
		"key": "prov_test",
		"region": 3,
		"region_id": "reg_test",
		"market_id": "mk:reg_test",
		"region_name": "Thử Vực",
		"holder_name": "Thử Tông",
		"kind": "settlement",
		"seat_kind": "town",
		"name": "Thử Trấn",
		"name_han": "試鎮",
		"gloss": "Trial Town",
		"lore": "A town of trials.",
		"tiles": 90,
		"land": {"grassland": 0.7, "temperate_forest": 0.3},
		"river_tiles": 4,
		"road_tiles": 6,
		"coast": false,
		"elev_mean": 120.0,
		"elev_max": 300.0,
		"places": [],
		"place_ids": {},
		"art_order": [-1],
		"stats": {
			"population": 4.0,
			"capacity": 4.8,
			"development": 7,
			"access": 1.0,
			"infrastructure": 640,
			"infra_old": 0,
			"usage": 420,
			"main_good": "herb1",
			"main_good_item": "ngung_khi_thao",
			"main_good_item_name": "Ngưng Khí Thảo",
			"main_good_icon": "res://assets/icons/trade_goods/ngung_khi_thao.png",
			"production": {"herb1": 300.0, "ore1": 120.0},
			"own_output": {"herb1": 250.0, "ore1": 120.0},
			"production_goods": [herb_g, ore_g],
			"own_goods": [herb_g, ore_g],
			"goods_by_class": {"herb1": [herb_g], "ore1": [ore_g]},
			"secondary_goods": ["ore1"],
			"secondary_good_items": [
				{"id": "tinh_thiet", "name": "Tinh Thiết", "good_class": "ore1", "value": 120.0,
					"icon": "res://assets/icons/trade_goods/tinh_thiet.png", "is_specialty": false},
			],
			"buildings": [],
			"slots": 3,
		},
	}


func _make_province_window(v: Dictionary, is_compact: bool = false) -> ProvinceWindow:
	var w: ProvinceWindow = auto_free(ProvinceWindow.new())
	w.compact = is_compact
	add_child(w)
	w.show_view(v, "", false)
	return w


func test_province_trade_good_icon_helpers_resolve_cutout_and_class_fallback() -> void:
	assert_eq(ProvinceWindow.trade_good_icon_path("tinh_thiet", "ore1"), "res://assets/icons/trade_goods/tinh_thiet.png")
	assert_eq(ProvinceWindow.trade_good_icon_path("", "herb2"), "res://assets/icons/trade_goods/class_herb2.png")
	assert_eq(ProvinceWindow.trade_good_icon_path("", ""), "")

	var good_tex: Texture2D = ProvinceWindow.trade_good_icon_texture("ngung_khi_thao", "herb1")
	assert_true(_assert_transparent_tex(good_tex, "ngung_khi_thao"), "individual good icon loads as transparent RGBA Texture2D")

	var cls_tex: Texture2D = ProvinceWindow.trade_good_icon_texture("", "ore2")
	assert_true(_assert_transparent_tex(cls_tex, "class_ore2"), "class emblem loads as transparent RGBA Texture2D")

	var fallback_tex: Texture2D = ProvinceWindow.trade_good_icon_texture("nonexistent_good_xyz", "special1")
	assert_true(_assert_transparent_tex(fallback_tex, "fallback_special1"), "unknown good_id falls back to class icon")


func test_province_stat_main_good_renders_flagship_icon_name_and_enriched_tooltip() -> void:
	for is_cmp in [false, true]:
		var w := _make_province_window(_enriched_province_view(false), is_cmp)
		var tile: PanelContainer = w.header.find_child("Stat_main_good", true, false) as PanelContainer
		assert_true(tile != null, "Stat_main_good exists (compact=%s)" % str(is_cmp))
		var ic: TextureRect = tile.find_child("TileIcon", true, false) as TextureRect
		assert_true(ic != null and ic.texture != null, "Stat_main_good has TileIcon Texture2D (compact=%s)" % str(is_cmp))
		assert_true(_assert_transparent_tex(ic.texture, "Stat_main_good"), "Stat_main_good icon is transparent backgroundless RGBA")
		var val_lbl: Label = tile.find_child("TileValue", true, false) as Label
		assert_eq(val_lbl.text, "Ngưng Khí Thảo", "Stat_main_good displays flagship good name")
		var tip: Dictionary = Dictionary(tile.get_meta(TooltipLayer.META, {}))
		assert_eq(str(tip.get("fact", "")), "Ngưng Khí Thảo", "tooltip fact carries flagship name")
		var joined_lines: String = "\n".join(Array(tip.get("lines", [])))
		assert_true(joined_lines.contains("Herbs, rarity 1–2"), "tooltip includes good class")
		assert_true(joined_lines.contains("Rarity 1"), "tooltip includes rarity")
		assert_true(joined_lines.contains("Specialty") or joined_lines.contains("specialty"), "tooltip notes regional specialty")

	# Legacy fixture without main_good_item falls back to good_name(main_good) and class emblem
	var legacy := _enriched_province_view(false)
	legacy["stats"].erase("main_good_item")
	legacy["stats"].erase("main_good_item_name")
	legacy["stats"].erase("main_good_icon")
	var w_leg := _make_province_window(legacy, false)
	var leg_tile: PanelContainer = w_leg.header.find_child("Stat_main_good", true, false) as PanelContainer
	assert_eq((leg_tile.find_child("TileValue", true, false) as Label).text, "Herbs, rarity 1–2", "legacy fixture falls back to good_name")
	var leg_ic: TextureRect = leg_tile.find_child("TileIcon", true, false) as TextureRect
	assert_true(leg_ic != null and _assert_transparent_tex(leg_ic.texture, "legacy_class_herb1"), "legacy fixture gets class emblem")


func test_province_economy_section_renders_class_icons_named_goods_specialty_and_signals() -> void:
	var w := _make_province_window(_enriched_province_view(false), false)
	var opened: Array = []
	w.open_requested.connect(func(k: String, sub: String, sec: String): opened.append([k, sub, sec]))

	# Class summary cards, icons, and proportion gauges
	for cid in ["herb1", "ore1"]:
		var card: PanelContainer = w.body.find_child("ClassProdCard_" + cid, true, false) as PanelContainer
		assert_true(card != null, "class production card rendered for %s" % cid)
		var cls_ic: TextureRect = card.find_child("ClassIcon_" + cid, true, false) as TextureRect
		assert_true(cls_ic != null and _assert_transparent_tex(cls_ic.texture, "ClassIcon_" + cid), "class icon transparent for %s" % cid)
		var gauge: ProgressBar = card.find_child("ClassShareGauge_" + cid, true, false) as ProgressBar
		assert_true(gauge != null, "proportion brass gauge rendered for %s" % cid)
	var herb_gauge: ProgressBar = w.body.find_child("ClassShareGauge_herb1", true, false) as ProgressBar
	var ore_gauge: ProgressBar = w.body.find_child("ClassShareGauge_ore1", true, false) as ProgressBar
	assert_near(herb_gauge.value, 1.0, 0.01, "largest class fills proportion gauge")
	assert_near(ore_gauge.value, 120.0 / 300.0, 0.01, "smaller class scales proportionally")

	# Named trade-good rows with backgroundless icon, units est, specialty badge, rich tooltip
	var herb_item: PanelContainer = w.body.find_child("TradeGoodItem_ngung_khi_thao", true, false) as PanelContainer
	assert_true(herb_item != null, "named good row rendered for ngung_khi_thao")
	var herb_ic: TextureRect = herb_item.find_child("GoodIcon", true, false) as TextureRect
	assert_true(herb_ic != null and _assert_transparent_tex(herb_ic.texture, "GoodIcon_herb"), "named good icon is backgroundless RGBA")
	assert_true(herb_item.find_child("SpecialtyBadge", true, false) != null, "specialty good displays SpecialtyBadge")
	assert_true((herb_item.find_child("GoodOutput", true, false) as Label).text.contains("≈20"), "named good row displays units_est")

	var ore_item: PanelContainer = w.body.find_child("TradeGoodItem_tinh_thiet", true, false) as PanelContainer
	assert_true(ore_item != null, "named good row rendered for tinh_thiet")
	assert_true(ore_item.find_child("SpecialtyBadge", true, false) == null, "non-specialty good omits SpecialtyBadge")

	var herb_btn: Button = w.body.find_child("TradeGoodRow_ngung_khi_thao", true, false) as Button
	assert_true(herb_btn != null and herb_btn.has_meta(TooltipLayer.META), "named good button registers TooltipLayer metadata")
	var tip_lines: String = "\n".join(Array(Dictionary(herb_btn.get_meta(TooltipLayer.META, {})).get("lines", [])))
	assert_true(tip_lines.contains("Unit value: 15"), "good tooltip shows unit value")
	assert_true(tip_lines.contains("From wilds: 50"), "good tooltip shows own vs wilds split")
	herb_btn.pressed.emit()
	assert_eq(opened, [["economy", "good:ngung_khi_thao", ""]], "clicking named good opens EconomyWindow focused on that good")

	# Secondary goods icon chips
	var sec_chips: HFlowContainer = w.body.find_child("SecondaryGoodsChips", true, false) as HFlowContainer
	assert_true(sec_chips != null, "secondary goods render as icon chips")
	var sec_chip: PanelContainer = sec_chips.find_child("SecondaryGoodChip_tinh_thiet", true, false) as PanelContainer
	assert_true(sec_chip != null, "secondary good chip rendered for tinh_thiet")
	var chip_ic: TextureRect = sec_chip.find_child("ChipIcon", true, false) as TextureRect
	assert_true(chip_ic != null and _assert_transparent_tex(chip_ic.texture, "ChipIcon"), "secondary chip uses transparent 18x18 icon")

	# OpenWorldEconomyBtn emits ("economy", market_id, main_good_item)
	var econ_btn: Button = w.body.find_child("OpenWorldEconomyBtn", true, false) as Button
	assert_true(econ_btn != null, "OpenWorldEconomyBtn rendered in Economy header")
	econ_btn.pressed.emit()
	assert_eq(opened[-1], ["economy", "mk:reg_test", "ngung_khi_thao"], "OpenWorldEconomyBtn passes market_id and main_good_item")

	# Existing section_text("economy") invariants still satisfied
	var econ_txt: String = w.section_text("economy")
	assert_true(econ_txt.contains("Production a season") and econ_txt.contains("50 from the wilds") and econ_txt.contains("Ngưng Khí Thảo"))


func test_province_wilderness_renders_own_goods_with_icons_cleanly() -> void:
	var w := _make_province_window(_enriched_province_view(true), false)
	var opened: Array = []
	w.open_requested.connect(func(k: String, sub: String, sec: String): opened.append([k, sub, sec]))

	var stat_tile: PanelContainer = w.header.find_child("Stat_main_good", true, false) as PanelContainer
	assert_eq((stat_tile.find_child("TileValue", true, false) as Label).text, "Yêu Cốt")
	var stat_ic: TextureRect = stat_tile.find_child("TileIcon", true, false) as TextureRect
	assert_true(stat_ic != null and _assert_transparent_tex(stat_ic.texture, "wild_main_good"))

	var beast_card: PanelContainer = w.body.find_child("ClassProdCard_beast1", true, false) as PanelContainer
	assert_true(beast_card != null, "wilderness class card rendered for beast1")
	var beast_ic: TextureRect = beast_card.find_child("ClassIcon_beast1", true, false) as TextureRect
	assert_true(beast_ic != null and _assert_transparent_tex(beast_ic.texture, "wild_class_beast1"))

	var yeu_item: PanelContainer = w.body.find_child("TradeGoodItem_yeu_cot", true, false) as PanelContainer
	assert_true(yeu_item != null, "wilderness own_goods row rendered for yeu_cot")
	var yeu_ic: TextureRect = yeu_item.find_child("GoodIcon", true, false) as TextureRect
	assert_true(yeu_ic != null and _assert_transparent_tex(yeu_ic.texture, "wild_yeu_cot"))

	var econ_btn: Button = w.body.find_child("OpenWorldEconomyBtn", true, false) as Button
	assert_true(econ_btn != null, "wilderness Economy section also provides OpenWorldEconomyBtn")
	econ_btn.pressed.emit()
	assert_eq(opened, [["economy", "mk:reg_test", "yeu_cot"]])

	var txt: String = w.section_text("economy")
	assert_true(txt.contains("Thanh Hà  60 %") and txt.contains("Yêu Cốt"), "wilderness shows both own_goods and passes_to")


func test_market_window_routes_raw_goods_to_cutout_icons_and_keeps_other_items_unchanged() -> void:
	# Unit checks on _trade_good_cutout_path
	assert_eq(
		MarketWindow._trade_good_cutout_path({"kind": "herb", "template_id": "ngung_khi_thao", "icon": "res://assets/icons/items/herb_ngung_khi_thao.png"}),
		"res://assets/icons/trade_goods/ngung_khi_thao.png",
		"herb with template_id resolves to trade_goods cutout"
	)
	assert_eq(
		MarketWindow._trade_good_cutout_path({"kind": "material", "icon": "res://assets/icons/items/material_tinh_thiet.png", "item": {"kind": "material"}}),
		"res://assets/icons/trade_goods/tinh_thiet.png",
		"material resolves by parsing material_<id>.png from icon"
	)
	assert_eq(
		MarketWindow._trade_good_cutout_path({"kind": "herb", "icon": "res://assets/icons/items/herb_hoa_linh_chi.png"}),
		"res://assets/icons/trade_goods/hoa_linh_chi.png",
		"herb resolves by parsing herb_<id>.png from icon"
	)
	assert_eq(
		MarketWindow._trade_good_cutout_path({"kind": "material", "item": {"kind": "material", "template": "han_ngoc"}}),
		"res://assets/icons/trade_goods/han_ngoc.png",
		"material resolves from nested item.template"
	)
	# Non-raw items MUST stay untouched (empty cutout path -> stays on assets/icons/items/)
	assert_eq(MarketWindow._trade_good_cutout_path({"kind": "artifact", "template_id": "tinh_thiet", "icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png"}), "")
	assert_eq(MarketWindow._trade_good_cutout_path({"kind": "pill", "icon": "res://assets/icons/items/pill_hoi_xuan_dan.png"}), "")
	assert_eq(MarketWindow._trade_good_cutout_path({"kind": "cong_phap", "icon": "res://assets/icons/items/cong_phap_kim.png"}), "")
	assert_eq(MarketWindow._trade_good_cutout_path({"kind": "talisman", "icon": "res://assets/icons/items/talisman_pha_canh.png"}), "")
	assert_eq(MarketWindow._trade_good_cutout_path({"kind": "beast_egg", "icon": "res://assets/icons/items/material_yeu_dan.png"}), "")

	# Full MarketWindow rendering check with both raw goods (herb + material) and non-raw items
	var v: Dictionary = MarketWindow.sample_view("plain", false)
	v["buy"].append({
		"id": "herb_1",
		"name": "Ngưng Khí Thảo",
		"kind": "herb",
		"rarity": 1,
		"tier": 0,
		"qty": 8,
		"price": 18,
		"breakdown": {"label": "Buy price", "total": 18.0, "steps": [{"label": "Base", "op": "=", "value": 18.0, "after": 18.0}]},
		"is_raw": true,
		"shelf_protected": false,
		"origin_market": "Lạc Hà",
		"weight_unit": 1,
		"icon": "res://assets/icons/items/herb_ngung_khi_thao.png",
		"text": "Basic qi-condensing herb.",
		"item": {"kind": "herb", "template": "ngung_khi_thao", "qty": 8},
	})
	var w: MarketWindow = auto_free(MarketWindow.new())
	w.cfg = game_data().file("ui_windows")
	add_child(w)
	w.show_view(v, "buy", false)

	# Raw material row uses TradeGoodIconSlot with transparent bg (no dark square!) and transparent RGBA texture
	var mat_row: Button = w.find_child("MarketRow_buy_mat_1", true, false) as Button
	assert_true(mat_row != null)
	var mat_slot: PanelContainer = mat_row.find_child("TradeGoodIconSlot", true, false) as PanelContainer
	assert_true(mat_slot != null, "raw material row uses backgroundless TradeGoodIconSlot")
	assert_eq(str(mat_slot.get_meta(&"trade_good_icon_path", "")), "res://assets/icons/trade_goods/tinh_thiet.png")
	var mat_sb: StyleBoxFlat = mat_slot.get_theme_stylebox(&"panel") as StyleBoxFlat
	assert_true(mat_sb != null and is_equal_approx(mat_sb.bg_color.a, 0.0), "raw trade-good slot has transparent background (no dark square)")
	var mat_pic: TextureRect = mat_slot.find_child("ItemIconTexture", true, false) as TextureRect
	assert_true(mat_pic != null and _assert_transparent_tex(mat_pic.texture, "market_tinh_thiet"))

	# Raw herb row also uses TradeGoodIconSlot
	var herb_row: Button = w.find_child("MarketRow_buy_herb_1", true, false) as Button
	assert_true(herb_row != null)
	var herb_slot: PanelContainer = herb_row.find_child("TradeGoodIconSlot", true, false) as PanelContainer
	assert_true(herb_slot != null, "raw herb row uses backgroundless TradeGoodIconSlot")
	assert_eq(str(herb_slot.get_meta(&"trade_good_icon_path", "")), "res://assets/icons/trade_goods/ngung_khi_thao.png")

	# Non-raw pill and cong_phap rows keep standard dark-wood framed icons (NO TradeGoodIconSlot)
	var pill_row: Button = w.find_child("MarketRow_buy_pill_1", true, false) as Button
	assert_true(pill_row != null and pill_row.find_child("TradeGoodIconSlot", true, false) == null, "pill keeps standard item icon slot")
	var manual_row: Button = w.find_child("MarketRow_buy_m_r18", true, false) as Button
	assert_true(manual_row != null and manual_row.find_child("TradeGoodIconSlot", true, false) == null, "cong_phap keeps standard item icon slot")

	# Selected pane preview for raw material also uses TradeGoodIconSlot
	w.select_item("mat_1", "buy")
	var sel_pane: Control = w.find_child("SelectedPane", true, false) as Control
	assert_true(sel_pane != null and sel_pane.find_child("TradeGoodIconSlot", true, false) != null, "Selected pane preview renders backgroundless cutout for raw good")

	# MarketWorldEconomyBtn in StatusRow emits open_requested("economy", market_id, "")
	var opened: Array = []
	w.open_requested.connect(func(k: String, sub: String, sec: String): opened.append([k, sub, sec]))
	var econ_btn: Button = w.find_child("MarketWorldEconomyBtn", true, false) as Button
	assert_true(econ_btn != null, "MarketWorldEconomyBtn rendered in MarketWindow header")
	assert_true(econ_btn.theme_type_variation != &"CommitButton", "MarketWorldEconomyBtn is secondary (not CommitButton)")
	econ_btn.pressed.emit()
	assert_eq(opened, [["economy", "mk:lac_ha", ""]], "MarketWorldEconomyBtn opens EconomyWindow with market_id")
