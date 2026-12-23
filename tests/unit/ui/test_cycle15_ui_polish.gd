extends DaoTestSuite
## Cycle 15 — Lane C15-3: Observer UI Live Locale Refresh (`bare_en_in_vi=0`) & Visual/Portrait Polish tests.
##
## Verifies:
## 1. Live EN -> VI -> EN locale switch on `WorldLegendsWindow` (`LegendsTitleLabel`, `LegendsCloseBtn`
##    tooltip) leaves 0 English `"World Legends"` strings in VI and restores EN cleanly.
## 2. Live EN -> VI -> EN locale switch on `MapScreen` refreshes `WorldLegendsButton` (text in 1080p
##    full rail, tooltip in 720p compact rail), `Z1SandboxMenuBtn` tooltip, `Z1SandboxSealBtn` tooltip,
##    and `_menu_dim` / `menu_box` z-order sits cleanly above `_observer_pulse_dock`.
## 3. `CharacterWindow` header renders localized `"Unrated"` (EN) / `"Chưa xếp hạng"` (VI) when
##    `power <= 0` (including `0` and `-1`), and renders `"Rating ..."` when `power > 0`.
## 4. `ObserverSpotlightStrip` fits 3-digit VI ages (`"Trưởng bối · 310 tuổi"`, `"Lão tông chủ · 120 tuổi"`,
##    `"Thiên kiêu · 299 tuổi"`) without ellipsis truncation at both 1280x720 and 1920x1080, AND resolves
##    distinct generic portraits across 4 adjacent cards sharing identical sex/realm/look/dress.
## 5. `MapView` clamps cluster badges cleanly above `_bottom_legend_rect`, assigns distinct non-grey
##    colors to named legend sects #10..#13 with CVD `dE76 >= 26.0` across all 13 CB colors, and
##    never silently drops a tightly packed realm's map label in `_ensure_realm_world_layout()`.
## 6. `LineageTreeCanvas` preserves strict 1:1 Subject portrait parity while resolving distinct faces
##    across non-subject relatives sharing identical generic `portrait_fields`.

const _MapView := preload("res://src/ui/map/map_view.gd")
const _MapScreenScene := preload("res://src/ui/greybox/map_screen.tscn")
const _WorldLegendsWindow := preload("res://src/ui/windows/world_legends_window.gd")
const _CharacterWindow := preload("res://src/ui/windows/character_window.gd")
const _ObserverSpotlightStrip := preload("res://src/ui/hud/observer_spotlight_strip.gd")
const _LineageTreeCanvas := preload("res://src/ui/widgets/lineage_tree_canvas.gd")


static var _gd_cached: GameData = null


static func _make_gd() -> GameData:
	if _gd_cached == null:
		var gd: GameData = TestFixtures.clone_game_data(["ui_hud"], TestFixtures.small_game_data())
		var hud_cfg: Dictionary = gd.file("ui_hud")
		var gb: Dictionary = Dictionary(hud_cfg.get("greybox", {})).duplicate(true)
		for k in ["far_layer", "near_layer", "place_sprites", "near_hi", "provinces_file", "province_ids_file"]:
			gb[k] = ""
		gb["terrain_shader"] = {}
		gb["alive"] = {}
		hud_cfg["greybox"] = gb
		gd.freeze()
		_gd_cached = gd
	return _gd_cached


static func _make_loc(locale_code: String) -> Loc:
	var gd: GameData = _make_gd()
	var cfg: Dictionary = gd.file("ui_hud")
	var l := Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


static func _srgb_to_lin_c(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


static func _cvd_lab(c: Color, is_prot: bool) -> Vector3:
	var lr: float = _srgb_to_lin_c(c.r)
	var lg: float = _srgb_to_lin_c(c.g)
	var lb: float = _srgb_to_lin_c(c.b)
	var sr: float
	var sg: float
	var sb: float
	if is_prot:
		sr = clampf(0.152286 * lr + 1.052583 * lg - 0.204868 * lb, 0.0, 1.0)
		sg = clampf(0.114503 * lr + 0.786281 * lg + 0.099216 * lb, 0.0, 1.0)
		sb = clampf(-0.003882 * lr - 0.048116 * lg + 1.051998 * lb, 0.0, 1.0)
	else:
		sr = clampf(0.367322 * lr + 0.860646 * lg - 0.227968 * lb, 0.0, 1.0)
		sg = clampf(0.280085 * lr + 0.672501 * lg + 0.047413 * lb, 0.0, 1.0)
		sb = clampf(-0.011820 * lr + 0.042940 * lg + 0.968881 * lb, 0.0, 1.0)
	var x: float = (sr * 0.4124564 + sg * 0.3575761 + sb * 0.1804375) / 0.95047
	var y: float = (sr * 0.2126729 + sg * 0.7151522 + sb * 0.0721750)
	var z: float = (sr * 0.0193339 + sg * 0.1191920 + sb * 0.9503041) / 1.08883
	var fx: float = pow(x, 1.0 / 3.0) if x > 0.008856 else 7.787 * x + 16.0 / 116.0
	var fy: float = pow(y, 1.0 / 3.0) if y > 0.008856 else 7.787 * y + 16.0 / 116.0
	var fz: float = pow(z, 1.0 / 3.0) if z > 0.008856 else 7.787 * z + 16.0 / 116.0
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


static func _tip_text(ctl: Control) -> String:
	if ctl == null or not ctl.has_meta(TooltipLayer.META):
		return ""
	var raw: Variant = ctl.get_meta(TooltipLayer.META)
	if raw is String:
		return str(raw)
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		return "%s %s" % [str(d.get("title", "")), str(d.get("summary", ""))]
	return str(raw)


func test_world_legends_live_locale_switch_en_vi_en() -> void:
	var loc: Loc = _make_loc("en")
	var wl: Control = auto_free(_WorldLegendsWindow.new())
	add_child(wl)
	wl.call(&"setup", loc)

	var title_lbl: Label = wl.find_child("LegendsTitleLabel", true, false) as Label
	var close_btn: Button = wl.find_child("LegendsCloseBtn", true, false) as Button
	assert_true(title_lbl != null, "LegendsTitleLabel mounted")
	assert_true(close_btn != null, "LegendsCloseBtn mounted")
	assert_true(title_lbl.text.contains("World Legends"), "EN title shows World Legends (got: %s)" % title_lbl.text)
	assert_true(_tip_text(close_btn).contains("World Legends"), "EN close tooltip shows World Legends")

	loc.set_locale("vi")
	assert_false(title_lbl.text.to_lower().contains("world legends"), "VI title has 0 bare EN 'world legends' (got: %s)" % title_lbl.text)
	assert_eq(title_lbl.text, "Thiên Hạ Sử Ký", "VI title switches live to Thiên Hạ Sử Ký")
	assert_false(_tip_text(close_btn).to_lower().contains("world legends"), "VI close tooltip has 0 bare EN 'world legends' (got: %s)" % _tip_text(close_btn))
	assert_eq(_tip_text(close_btn), "Đóng Thiên Hạ Sử Ký", "VI close tooltip switches live")

	loc.set_locale("en")
	assert_true(title_lbl.text.contains("World Legends"), "EN->VI->EN restores EN title")
	assert_true(_tip_text(close_btn).contains("World Legends"), "EN->VI->EN restores EN close tooltip")


func test_map_screen_live_locale_refresh_and_menu_z_order() -> void:
	var gd: GameData = _make_gd()
	var s := GameSession.new(gd, null, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	var r: Dictionary = s.new_game_with_world(
		6515, {"start_mode": "observer"}, TestFixtures.cached_small_world(6515, false), "observer"
	)
	assert_true(bool(r.get("ok", false)), "observer session booted")

	var screen: Control = auto_free(_MapScreenScene.instantiate() as Control)
	screen._args = PackedStringArray(["--ratings-off", "--locale=en"])
	screen.gd = gd
	screen.session = s
	screen.open_title_on_boot = false
	add_child(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	var loc: Loc = screen.call(&"_loc") as Loc
	assert_true(loc != null, "MapScreen loc available")

	var wl_btn: Button = screen.find_child("WorldLegendsButton", true, false) as Button
	var sb_menu_btn: Button = screen.find_child("Z1SandboxMenuBtn", true, false) as Button
	var sb_seal_btn: Button = screen.find_child("Z1SandboxSealBtn", true, false) as Button
	assert_true(wl_btn != null, "WorldLegendsButton mounted")
	assert_true(sb_menu_btn != null, "Z1SandboxMenuBtn mounted")
	assert_true(sb_seal_btn != null, "Z1SandboxSealBtn mounted")

	# Full rail EN -> VI -> EN
	screen.set("_rail_compact", false)
	loc.set_locale("en")
	assert_true(wl_btn.text.contains("World Legends"), "EN full rail shows World Legends (got: %s)" % wl_btn.text)
	assert_true(_tip_text(sb_menu_btn).contains("World Legends"), "EN sandbox menu tip mentions World Legends")

	loc.set_locale("vi")
	assert_false(wl_btn.text.to_lower().contains("world legends"), "VI full rail WorldLegendsButton has 0 EN (got: %s)" % wl_btn.text)
	assert_true(wl_btn.text.contains("Thiên Hạ Sử Ký"), "VI full rail WorldLegendsButton text localized")
	assert_false(_tip_text(sb_menu_btn).to_lower().contains("world legends"), "VI Z1SandboxMenuBtn tooltip has 0 EN (got: %s)" % _tip_text(sb_menu_btn))
	assert_true(_tip_text(sb_menu_btn).contains("Thiên Hạ Sử Ký"), "VI Z1SandboxMenuBtn tooltip localized")
	assert_eq(sb_seal_btn.text, "Tự Do", "VI Z1SandboxSealBtn text localized")

	# Compact 720p rail tooltip refresh
	screen.set("_rail_compact", true)
	loc.set_locale("en")
	assert_true(_tip_text(wl_btn).contains("World Legends"), "EN compact rail tooltip shows World Legends")
	loc.set_locale("vi")
	assert_false(_tip_text(wl_btn).to_lower().contains("world legends"), "VI compact rail tooltip has 0 EN (got: %s)" % _tip_text(wl_btn))
	assert_true(_tip_text(wl_btn).contains("Thiên Hạ Sử Ký"), "VI compact rail tooltip localized")

	# Modal backdrop & New Game dialog z-order strictly above World Pulse dock
	var menu_dim: Control = screen.get("_menu_dim") as Control
	var menu_ctl: Control = screen.get("_menu") as Control
	var pulse_dock: Control = screen.get("_observer_pulse_dock") as Control
	assert_true(menu_dim != null and menu_ctl != null and pulse_dock != null, "menu_dim, menu, pulse_dock mounted")
	var menu_box: Control = menu_ctl.get_parent() as Control
	assert_true(menu_dim.z_index > pulse_dock.z_index, "menu_dim z_index (%d) > pulse_dock (%d)" % [menu_dim.z_index, pulse_dock.z_index])
	assert_true(menu_box.z_index > menu_dim.z_index, "menu_box z_index (%d) > menu_dim (%d)" % [menu_box.z_index, menu_dim.z_index])


func test_character_window_unrated_replaces_rating_zero() -> void:
	var loc_en: Loc = _make_loc("en")
	var cw_en: CharacterWindow = auto_free(_CharacterWindow.new())
	cw_en.loc = loc_en
	cw_en.observer_mode = true
	cw_en.sandbox_mode = true
	add_child(cw_en)
	var view_zero := {
		"id": "p_unrated",
		"name": "Vũ Văn Nhật Minh",
		"alive": true,
		"is_player": false,
		"age": 116,
		"lifespan": 1000,
		"power": 0,
		"realm_index": 3,
		"realm_label": "Nascent Soul · Peak",
		"sect_name": "Thính Vũ Lâu",
		"cultivation": {"tu_vi": 0.0, "requirement": 100.0},
		"breakdowns": {},
	}
	cw_en.show_view(view_zero, "", false)
	var rg_en: Node = cw_en.find_child("HeaderRatingGroup", true, false)
	assert_true(rg_en != null, "HeaderRatingGroup mounted (EN)")
	var lbl_en: Label = null
	for ch in rg_en.get_children():
		if ch is Label:
			lbl_en = ch as Label
	assert_true(lbl_en != null, "Rating label present (EN)")
	assert_eq(lbl_en.text, "Unrated", "EN power==0 displays 'Unrated', never 'Rating 0'")

	var view_neg: Dictionary = view_zero.duplicate(true)
	view_neg["power"] = -1
	cw_en.show_view(view_neg, "", false)
	var rg_neg: Node = cw_en.find_child("HeaderRatingGroup", true, false)
	assert_eq((rg_neg.get_child(rg_neg.get_child_count() - 1) as Label).text, "Unrated", "EN power<0 displays 'Unrated'")

	var view_pos: Dictionary = view_zero.duplicate(true)
	view_pos["power"] = 1250
	cw_en.show_view(view_pos, "", false)
	var rg_pos: Node = cw_en.find_child("HeaderRatingGroup", true, false)
	var txt_pos: String = (rg_pos.get_child(rg_pos.get_child_count() - 1) as Label).text
	assert_true(txt_pos.contains("Rating") and txt_pos.contains("1,250"), "EN power>0 keeps Rating value (got: %s)" % txt_pos)

	loc_en.set_locale("vi")
	cw_en.show_view(view_zero, "", false)
	var rg_vi: Node = cw_en.find_child("HeaderRatingGroup", true, false)
	assert_eq((rg_vi.get_child(rg_vi.get_child_count() - 1) as Label).text, "Chưa xếp hạng", "VI power==0 displays 'Chưa xếp hạng'")


func test_spotlight_vi_three_digit_age_fits_and_adjacent_portraits_are_distinct() -> void:
	var loc_vi: Loc = _make_loc("vi")
	var strip: Control = auto_free(_ObserverSpotlightStrip.new())
	add_child(strip)
	strip.call(&"setup", loc_vi)

	var r_elder: String = loc_vi.t("ui.spotlight.reason.sect_elder", {"age": 310})
	var r_aging: String = loc_vi.t("ui.spotlight.reason.aging_sect_master", {"age": 120})
	var r_prod: String = loc_vi.t("ui.spotlight.reason.rising_prodigy", {"age": 299})
	var r_secl: String = loc_vi.t("ui.spotlight.reason.secluded_status", {"age": 310})
	for r_s in [r_elder, r_aging, r_prod, r_secl]:
		assert_true(r_s.contains("tuổi"), "VI spotlight reason keeps tuổi suffix (got: %s)" % r_s)

	var entries: Array = [
		{"pid": "sp_1", "name": "Ngũ Trấn Bắc", "alive": true, "sex": "m", "look": "prime", "dress": "thien_xu", "tier": "high", "realm_index": 3, "stage": 3, "age": 310, "sect_name": "Thiên Xu Tông", "reason": r_elder},
		{"pid": "sp_2", "name": "Vũ Thanh Tuyền", "alive": true, "sex": "m", "look": "prime", "dress": "thien_xu", "tier": "high", "realm_index": 3, "stage": 3, "age": 120, "sect_name": "Thiên Xu Tông", "reason": r_aging},
		{"pid": "sp_3", "name": "Hầu Chiêu Hoa", "alive": true, "sex": "m", "look": "prime", "dress": "thien_xu", "tier": "high", "realm_index": 3, "stage": 3, "age": 299, "sect_name": "Thiên Xu Tông", "reason": r_prod},
		{"pid": "sp_4", "name": "Phan Anh", "alive": true, "sex": "m", "look": "prime", "dress": "thien_xu", "tier": "high", "realm_index": 3, "stage": 3, "age": 310, "sect_name": "Thiên Xu Tông", "reason": r_secl},
	]
	strip.set("_compact_show_all", true)
	strip.call(&"refresh", entries, "")

	var font: Font = strip.get_theme_default_font()
	var wide_text_budget: float = _ObserverSpotlightStrip.CARD_WIDTH_WIDE - 44.0 - 26.0 - 20.0
	var compact_text_budget: float = _ObserverSpotlightStrip.CARD_WIDTH_COMPACT_PEEK - 36.0 - 22.0 - 20.0
	for r_s in [r_elder, r_aging, r_prod, r_secl]:
		var w_px: float = font.get_string_size(r_s, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x
		assert_true(w_px <= wide_text_budget, "1080p Spotlight fits '%s' (%.1f <= %.1f px)" % [r_s, w_px, wide_text_budget])
		assert_true(w_px <= compact_text_budget, "720p Spotlight fits '%s' (%.1f <= %.1f px)" % [r_s, w_px, compact_text_budget])

	var seen_keys: Dictionary = {}
	for e in entries:
		var card: Control = strip.find_child("SpotlightCard_" + str(e["pid"]), true, false) as Control
		assert_true(card != null, "card mounted for %s" % str(e["pid"]))
		var row: Control = card.find_child("MedallionRow", true, false) as Control
		var med: Control = row.get_child(0) as Control
		var pk: String = str(med.get_meta(&"portrait_key", ""))
		assert_true(pk != "", "card %s resolved a non-empty portrait_key" % str(e["pid"]))
		assert_false(seen_keys.has(pk), "card %s portrait_key '%s' must be unique across adjacent Spotlight cards" % [str(e["pid"]), pk])
		seen_keys[pk] = true


func test_map_view_badge_legend_clamp_extended_non_grey_sects_and_label_fallback() -> void:
	var mv: MapView = auto_free(_MapView.new())
	mv.size = Vector2(1280.0, 720.0)
	mv._grid_size = Vector2i(64, 48)
	add_child(mv)

	# 1. Cluster badge clamps cleanly ABOVE bottom legend bar rect.
	var leg_r := Rect2(360.0, 610.0, 560.0, 44.0)
	mv.set_safe_margins(16.0, 78.0, 240.0, 72.0)
	mv.set_bottom_legend_rect(leg_r)
	var br: Rect2 = mv._resolve_gsl_badge_rect(Vector2(780.0, 608.0), 14.0, 28.0, 15.0, [], [])
	assert_true(br.end.y <= leg_r.position.y - 3.9, "cluster badge end.y (%.1f) clears legend top (%.1f)" % [br.end.y, leg_r.position.y])
	assert_false(br.intersects(leg_r), "cluster badge must never intersect bottom legend bar")

	# 2. All 13 Sect Realms CB colors (9 core + 4 extended) achieve dE76 >= 26 under deut & prot,
	#    and named sect #10 ("Thái Nguyệt Sơn Trang") NEVER falls back to Minor Sects grey.
	var full_cb: Array[Color] = []
	full_cb.append_array(_MapView._SECT_REALM_CARTO_PALETTE_CB)
	full_cb.append_array(_MapView._SECT_REALM_EXT_PALETTE_CB)
	assert_eq(full_cb.size(), 13, "9 core + 4 extended CB colors = 13 named sect slots")
	for i in full_cb.size():
		for j in range(i + 1, full_cb.size()):
			var d_d: float = _cvd_lab(full_cb[i], false).distance_to(_cvd_lab(full_cb[j], false))
			var d_p: float = _cvd_lab(full_cb[i], true).distance_to(_cvd_lab(full_cb[j], true))
			assert_true(d_d >= 26.0, "13-color CB deut dE(%d,%d)=%.1f >= 26" % [i, j, d_d])
			assert_true(d_p >= 26.0, "13-color CB prot dE(%d,%d)=%.1f >= 26" % [i, j, d_p])

	var places_d: Dictionary = {}
	var legend_a: Array = []
	for k in range(1, 11):
		var sid: String = "thai_nguyet" if k == 10 else ("sect_%d" % k)
		var lbl: String = "Thái Nguyệt Sơn Trang" if k == 10 else ("Sect %d" % k)
		places_d["pl_%d" % k] = {
			"ref_id": sid,
			"pin_kind": "great_power" if k <= 6 else "sect_seat",
			"score": float(100 - k),
			"tint": Color("#6E7F4F"),
			"label": lbl,
			"tile": Vector2(10.0 + float(k) * 4.0, 20.0),
		}
		legend_a.append({"id": sid, "label": lbl, "color": Color("#6E7F4F"), "cb_color": Color("#6E7F4F"), "pin_kind": "great_power" if k <= 6 else "sect_seat"})
	mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "places": places_d, "legend": legend_a})
	var cols: Dictionary = mv.get_sect_realm_colours()
	assert_true(cols.has("thai_nguyet"), "sect #10 Thai Nguyet coloured")
	assert_false((cols["thai_nguyet"] as Color).is_equal_approx(_MapView._SECT_REALM_MINOR_COLOR), "sect #10 Thai Nguyet must NOT fall back to Minor Sects grey")
	var uniq_10: Dictionary = {}
	for sid_k in cols:
		uniq_10[(cols[sid_k] as Color).to_html(false).to_upper()] = true
	assert_eq(uniq_10.size(), 10, "all 10 named legend sects receive 10 distinct colors")

	# 3. Tightly packed overlapping realms never silently drop a map label.
	mv._realms = [
		{"key": "r_a", "name": "Băng Tâm Các", "raw_upper": "BĂNG TÂM CÁC", "centre": Vector2(30.0, 24.0), "width_tiles": 8.0, "span_min_x": 26.0, "span_max_x": 34.0, "span_min_y": 20.0, "span_max_y": 28.0},
		{"key": "r_b", "name": "Đông Nguyệt Sơn Trang", "raw_upper": "ĐÔNG NGUYỆT SƠN TRANG", "centre": Vector2(30.0, 24.0), "width_tiles": 8.0, "span_min_x": 26.0, "span_max_x": 34.0, "span_min_y": 20.0, "span_max_y": 28.0},
	]
	mv._realm_layout_cache_key = ""
	var plans: Array = mv._ensure_realm_world_layout(mv.get_theme_default_font())
	var keys_placed: Array[String] = []
	for pl in plans:
		keys_placed.append(str(pl.get("key", "")))
	assert_true(keys_placed.has("r_a") and keys_placed.has("r_b"), "packed overlapping realm Đông Nguyệt Sơn Trang never drops its label")


func test_lineage_tree_preserves_subject_parity_and_diversifies_relatives() -> void:
	var tree: Control = auto_free(_LineageTreeCanvas.new())
	tree.size = Vector2(720.0, 360.0)
	add_child(tree)

	var shared_pf := {
		"id": "p_subj",
		"sex": "m",
		"look": "prime",
		"dress": "thinh_vu",
		"tier": "high",
		"realm": 3,
		"age": 116,
	}
	var subj_expected_key: String = PortraitPicker.key_for(shared_pf)
	assert_true(subj_expected_key != "", "subject expected portrait key resolves")

	var mk_rel := func(rid: String, rname: String) -> Dictionary:
		var pf: Dictionary = shared_pf.duplicate(true)
		pf["id"] = rid
		return {"id": rid, "name": rname, "alive": true, "realm_index": 3, "sect_name": "Thính Vũ Lâu", "portrait_fields": pf}

	var dto := {
		"subject": {"id": "p_subj", "name": "Vũ Văn Nhật Minh", "alive": true, "realm_index": 3, "sect_name": "Thính Vũ Lâu", "portrait_fields": shared_pf.duplicate(true)},
		"blood": {
			"grandparents": [mk_rel.call("p_gp1", "Vũ Văn Ngọc Túy")],
			"parents": [mk_rel.call("p_par1", "Vũ Văn Sâm")],
			"children": [mk_rel.call("p_c1", "Vũ Văn Vũ"), mk_rel.call("p_c2", "Đường Thừa Ảnh")],
		},
		"su_mon": {
			"disciples": [mk_rel.call("p_d1", "Phi Ninh")],
		},
	}
	tree.call(&"set_lineage_tree", dto, _make_loc("en"))
	var descs: Array = tree.call(&"get_node_descriptors") as Array
	assert_eq(descs.size(), 6, "all 6 lineage nodes rendered")

	var seen_keys: Dictionary = {}
	var found_subj: bool = false
	for raw_d in descs:
		var d: Dictionary = raw_d as Dictionary
		var pk: String = str(d.get("portrait_key", ""))
		assert_true(pk != "", "node %s resolved non-empty portrait_key" % str(d["id"]))
		if bool(d.get("is_subject", false)):
			found_subj = true
			assert_eq(pk, subj_expected_key, "Subject portrait MUST preserve strict 1:1 parity with CharacterWindow header")
		assert_false(seen_keys.has(pk), "lineage node %s portrait_key '%s' must be unique across relatives" % [str(d["id"]), pk])
		seen_keys[pk] = true
	assert_true(found_subj, "subject node present")
